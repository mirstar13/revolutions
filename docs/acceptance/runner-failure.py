"""Exercise the actual review's preflight failure and archive without starting Godot."""

from pathlib import Path
import os
import subprocess
import sys
import tempfile
import zipfile


def main():
    root = Path(__file__).resolve().parents[2]
    with tempfile.TemporaryDirectory() as folder:
        temp = Path(folder)
        result = subprocess.run(
            [sys.executable, "tools/review-atmosphere.py", "--integrated", "--godot", str(temp / "absent.exe")],
            cwd=root, env=dict(os.environ, TMPDIR=folder, TEMP=folder, TMP=folder),
            capture_output=True, text=True,
        )
        if result.returncode != 1:
            raise RuntimeError(result.stdout + result.stderr)
        archive, = temp.glob("velin-m27h-*.zip")
        with zipfile.ZipFile(archive) as bundle:
            summary = bundle.read("summary.txt").decode()
            assert bundle.testzip() is None
            assert "commit PASS" in summary and "godot FAILED" in summary
            assert "FileNotFoundError" in summary and "commit.log" in bundle.namelist()
            for step in ("build", "import", "incident", "district-day", "probe-1", "probe-2", "probe-3"):
                assert step + " MISSING" in summary, summary
        print("Missing executable returned failure with summary and intact ZIP")


if __name__ == "__main__":
    main()
