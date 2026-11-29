#!/bin/zsh
# Open the bundled game's overview in the default browser.
cd -- "$(dirname -- "$0")" || exit 1
exec python3 tools/preview.py --overview
