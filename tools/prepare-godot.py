#!/usr/bin/env python3
"""Register the native extension and import assets for a direct game launch."""

import argparse
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--godot", default="godot", help="Path to the Godot executable")
    mode.add_argument(
        "--register-only",
        action="store_true",
        help="Register the extension so you can run the import from your shell",
    )
    args = parser.parse_args()

    project = Path(__file__).resolve().parents[1] / "frontends/godot"
    cache = project / ".godot"
    cache.mkdir(exist_ok=True)
    # Godot 4.7.2 must load this extension at startup, before the import scan.
    registry = cache / "extension_list.cfg"
    entries = registry.read_text(encoding="utf-8").splitlines() if registry.exists() else []
    entry = "res://revolution.gdextension"
    if entry not in entries:
        registry.write_text("\n".join([*entries, entry]) + "\n", encoding="utf-8")
    if args.register_only:
        print("Native extension registered in", registry)
        return

    print("Importing Godot assets for", project, flush=True)
    try:
        result = subprocess.run(
            [args.godot, "--headless", "--path", str(project), "--editor", "--import"],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            encoding="utf-8",
            errors="replace",
            timeout=120,
        )
    except FileNotFoundError:
        sys.exit(
            "Python could not launch Godot. Pass its executable path with --godot.\n"
            "If godot already works in your shell, the extension is registered. Run:\n"
            "  godot --headless --path frontends/godot --editor --import"
        )
    except subprocess.TimeoutExpired:
        sys.exit("Godot import timed out after 120 seconds.")

    # Godot can report missing resources or compilation errors with exit status zero.
    if result.returncode or any(
        line.lstrip().startswith(("ERROR:", "SCRIPT ERROR:"))
        for line in result.stdout.splitlines()
    ):
        sys.stderr.write(result.stdout)
        sys.exit("Godot import failed. Build the native extension and resolve the errors above.")
    print("Godot assets ready.")


if __name__ == "__main__":
    main()
