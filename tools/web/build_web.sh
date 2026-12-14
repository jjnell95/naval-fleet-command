#!/usr/bin/env bash
# The stock Godot 4.7.2 web runtime stays in docs/play. Rebuild only the
# game, model and portrait packs and the loader's versioned size table.
# Set GODOT to use a different path to the editor. No templates needed.
set -euo pipefail
cd "$(dirname "$0")/../.."
export GODOT="${GODOT:-godot}"

"$GODOT" --headless --path . --import --quit
python3 tools/web/split_pack.py
