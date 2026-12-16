"""Check the ordinary native files using a separate CLI process and actor views."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile


def verify(cli, folder):
    for stage in ("filed", "pending", "published"):
        path = folder / f"incident-{stage}.db"
        subprocess.run([cli, "replay", "--save", path], check=True)

        def query(command, *args):
            result = subprocess.run(
                [cli, command, "--save", path, *args],
                check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            )
            return json.loads(result.stdout)

        actor = query("inspect", "--actor", "4")
        notice = actor["civic"].get("notice", {})
        if bool(notice) != (stage != "filed") or ("publication" in notice) != (stage == "published"):
            raise ValueError(f"{stage} has the wrong public lifecycle")
        if "private testimony" in str(actor) or "developer_" in str(actor):
            raise ValueError("private testimony or references visible to Ivo")
        if stage != "published":
            continue
        publication = notice["publication"]
        if publication["finding"] != "ExitConfirmed" or publication["change_bp"] != -12:
            raise ValueError("unexpected ruling or plaza reaction")
        with tempfile.TemporaryDirectory() as output:
            report = Path(output) / "hall.html"
            subprocess.run([cli, "developer-report", "--save", path, "--out", report], check=True)
            data = json.loads(report.read_text(encoding="utf-8").split('id="campaign-data">')[1].split('</script>')[0])
        events = {event["id"]: event for event in data["events"]}

        def unique(kind):
            event, = (e for e in events.values() if kind in e["kind"])
            return event

        def causes(event):
            return [events[i] for i in event["causes"]]

        posted = unique("FindingPublished")
        decision, = causes(posted)
        assignment, = causes(decision)
        returns = causes(assignment)
        if decision != unique("ReviewDecided") or assignment != unique("ReviewOpened"):
            raise ValueError("missing civic authority")
        if [r["participants"] for r in returns] != [[103, 33], [102, 33]]:
            raise ValueError("wrong return authors or recipient")
        outcome, = causes(returns[0])
        if outcome["kind"]["EncounterChanged"]["action"] != "Escaped" or causes(returns[1]) != [outcome]:
            raise ValueError("unrelated statements")
        claims = [c for c in data["snapshot"]["reports"] if "Salt House" in c["subject"]]
        if [c["developer_about"] for c in claims] != [r["id"] for r in [*returns, posted]]:
            raise ValueError("missing report provenance")
        changes = [e for e in events.values() if "SupportShifted" in e["kind"] and causes(e) == [posted]]
        if len(changes) != 1 or changes[0]["kind"]["SupportShifted"] != {"organization": 1, "points": -12}:
            raise ValueError("support shift on wrong cause")
        legends = data["legends"]
        for person, memory in (("103", "HelpedToSafety"), ("102", "ForcedToRetreat")):
            if {"peer": 1, "kind": memory, "cause": outcome["id"]} not in legends["memories"][person]:
                raise ValueError("missing memory in Legends")
        if posted["id"] not in legends["institutions"]["3"] or outcome["id"] not in legends["locations"]["101"]:
            raise ValueError("missing institutional or site history")
    print("Civic receipts, assignment, decision, report, memories and support verified.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--cli", type=Path, default=Path("target/debug/sim-cli" + (".exe" if os.name == "nt" else "")))
    options = parser.parse_args()
    verify(options.cli.resolve(strict=True), options.folder)
