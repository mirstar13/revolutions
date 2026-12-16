#!/usr/bin/env python3
"""Replay every ordinary campaign export and check what two actors can see."""

import argparse
import json
import os
from pathlib import Path
import subprocess


DISCOVERY = ["Discover"]
ACTIVE = [*DISCOVERY, "Begin"]
OPEN = [*ACTIVE, "Repelled"]
ESCAPE = [*OPEN, "Escaped"]
OVERRUN = [*ACTIVE, "Overrun"]

STAGES = {
    "opening": [],
    "notice": DISCOVERY,
    "issued": ACTIVE,
    "active": ACTIVE,
    "seal": OPEN,
    "escape": ESCAPE,
    "work": ESCAPE,
    "overrun": OVERRUN,
    "departure": OVERRUN,
}


def verify(cli, folder):
    for stage, expected in STAGES.items():
        path = folder / f"incident-{stage}.db"
        print(f"Checking {path.name}", flush=True)
        subprocess.run([cli, "replay", "--save", path], check=True)

        def query(actor, command, *args):
            result = subprocess.run(
                [cli, command, "--save", path, "--actor", str(actor), *args],
                check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            )
            return json.loads(result.stdout)

        def actions(actor, person):
            events = query(actor, "history", "--entity", f"person:{person}")
            return [
                change["action"]
                for event in events
                if isinstance(event["kind"], dict)
                if (change := event["kind"].get("EncounterChanged")) and change["encounter"] == 41
            ]

        view = query(1, "inspect")
        shift = view["shift"]
        if shift["phase"] != (expected[-1] if expected else None) or bool(expected) != bool(shift.get("report")):
            raise ValueError(f"{stage} has the wrong phase or knowledge")
        if actions(1, 1) != expected or actions(1, 103) != expected[1:]:
            raise ValueError(f"{stage} has the wrong Mira or Mara history")
        if actions(4, 103) or "shift" in query(4, "inspect") or query(4, "history", "--entity", "location:101"):
            raise ValueError(f"{stage} disclosed the incident or seal to Ivo")
        issued = [(item["id"], item["place"]) for item in view["inventory"].get("issued", [])]
        if issued != ([(211, {"Issued": 1})] if "Begin" in expected else []):
            raise ValueError(f"{stage} has unexpected custody")
        seals = [item["broken"] for item in view.get("furniture", []) if item["id"] == "sluice.seal"]
        local = stage in {"issued", "active", "seal", "escape", "overrun"}
        if seals != ([stage in {"seal", "escape"}] if local else []):
            raise ValueError(f"{stage} has an unexpected local fixture")
    print("All nine incident replays and actor projections matched.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="directory used for VELIN_INCIDENT_DIR")
    parser.add_argument("--cli", type=Path, default=Path("target/debug/sim-cli" + (".exe" if os.name == "nt" else "")))
    options = parser.parse_args()
    verify(options.cli.resolve(strict=True), options.folder)
