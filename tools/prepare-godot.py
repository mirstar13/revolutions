#!/usr/bin/env python3
"""Register only this project's native extension before its first headless import.

Godot 4.7.2 + godot-rust 0.5.6 aborts when first loading the extension in the
filesystem scan. Startup loading passes. Preserve any pre-existing registrations.
"""
from pathlib import Path

project = Path(__file__).resolve().parents[1] / "frontends/godot"
cache = project / ".godot"
cache.mkdir(exist_ok=True)
registry = cache / "extension_list.cfg"
entries = registry.read_text().splitlines() if registry.exists() else []
entry = "res://revolution.gdextension"
if entry not in entries:
    registry.write_text("\n".join([*entries, entry]) + "\n")
print("Registered native extension in", registry)
