"""Check the ordinary native files using a separate CLI process and actor views."""
import argparse
from contextlib import closing
import hashlib
import json
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import tempfile


def check_rejection(cli, folder, godot):
    """A matching checksum cannot legitimize an edited account or permit replacement."""
    with tempfile.TemporaryDirectory() as output:
        copy = Path(output) / "edited.db"
        shutil.copyfile(folder / "incident-corroborated.db", copy)
        with closing(sqlite3.connect(copy)) as db:
            world = json.loads(db.execute("SELECT data FROM snapshots WHERE id=1").fetchone()[0])
            testimony, = (c for c in world["claims"] if c["source"] == 1 and "private testimony" in c["subject"])
            testimony["assertion"] = "Invented account"
            data = json.dumps(world, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
            db.execute("UPDATE snapshots SET data=? WHERE id=1", (data,))
            db.execute("UPDATE metadata SET digest=? WHERE id=1", (hashlib.sha256(data).hexdigest(),))
            db.commit()
        edited = copy.read_bytes()
        for args in (["replay"], ["run", "--campaign", "velin", "--days", "0"]):
            result = subprocess.run([cli, *args, "--save", copy], capture_output=True)
            if result.returncode == 0 or b"report disagrees with evidence" not in result.stderr:
                raise ValueError("the altered account escaped the evidence check")
            if copy.read_bytes() != edited:
                raise ValueError("rejection changed the edited file")

        if godot:
            root = Path(__file__).resolve().parents[1]
            args = [godot, "--headless", "--path", root / "frontends/godot",
                    "--fixed-fps", "60", "--quit-after", "600",
                    "--script", root / "docs/aftermath/rollback.gd", "--",
                    (folder / "incident-pending.db").resolve(), copy.resolve()]
            probe = subprocess.run(args, timeout=90, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            print(probe.stdout.decode("utf-8", errors="replace"))
            if (probe.returncode or b"ERROR:" in probe.stdout or copy.read_bytes() != edited
                    or b"Pending review survived a rejected load and settled once" not in probe.stdout):
                raise ValueError("the live adapter did not preserve the pending case")


def verify(cli, folder, godot):
    notices = {}
    for stage in ("filed", "pending", "account", "corroborated", "published"):
        signed = stage in ("account", "corroborated")
        public = stage in ("corroborated", "published")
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
        notices[stage] = notice
        if bool(notice) != (stage != "filed") or ("publication" in notice) != public:
            raise ValueError(f"{stage} has the wrong public lifecycle")
        if "private testimony" in str(actor) or "developer_" in str(actor) or "account_offer" in actor["civic"]:
            raise ValueError("private testimony or references visible to Ivo")
        mira = query("inspect", "--actor", "1")
        if ("account_offer" in mira["civic"]) != (stage == "pending"):
            raise ValueError(f"{stage} has the wrong opportunity to file")
        own = [c for c in mira["reports"] if "private testimony" in c["subject"]]
        if len(own) != int(signed) or any(c["source"] != 1 for c in own):
            raise ValueError("Mira should only see her own private receipt")
        if not public:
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
        assignment, *other = causes(decision)
        returns = causes(assignment)
        if decision != unique("ReviewDecided") or assignment != unique("ReviewOpened"):
            raise ValueError("missing civic authority")
        if [r["participants"] for r in returns] != [[103, 33], [102, 33]]:
            raise ValueError("wrong return authors or recipient")
        outcome, = causes(returns[0])
        if outcome["kind"]["EncounterChanged"]["action"] != "Escaped" or causes(returns[1]) != [outcome]:
            raise ValueError("unrelated statements")
        if len(other) != int(signed) or any(
            r["participants"] != [1, 33] or causes(r) != [outcome, assignment]
            or r["kind"]["TestimonyReceived"]["account"] != "CalledThrough"
            for r in other
        ):
            raise ValueError("wrong corroboration")
        claims = [c for c in data["snapshot"]["reports"] if "Salt House" in c["subject"]]
        if [c["developer_about"] for c in claims] != [r["id"] for r in [*returns, *other, posted]]:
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
    if notices["pending"] != notices["account"] or notices["published"] != notices["corroborated"]:
        raise ValueError("private account changed the public case or support")
    check_rejection(cli, folder, godot)
    print("Civic receipts, assignment, decision, report, memories and support verified.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--cli", type=Path, default=Path("target/debug/sim-cli" + (".exe" if os.name == "nt" else "")))
    parser.add_argument("--godot", help="Also test failed slot replacement in the imported game")
    options = parser.parse_args()
    verify(options.cli.resolve(strict=True), options.folder, options.godot)
