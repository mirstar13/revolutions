#!/usr/bin/env bash
# From the repository root. Godot can report script errors with exit status zero.
set -euo pipefail
log=$(mktemp)
trap 'rm -f "$log"' EXIT
run() {
    timeout 90s godot --headless --path frontends/godot "$@" 2>&1 | tee "$log"
    if grep -Eq '(^|[[:space:]])(SCRIPT )?ERROR:' "$log"; then return 1; fi
}
python3 tools/prepare-godot.py
for suite in "$@"; do
    run --fixed-fps 60 --script "${suite}.gd"
done
