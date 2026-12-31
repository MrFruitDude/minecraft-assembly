#!/bin/sh
# Builds build/pack/26.4.1.pack from the player's own Minecraft install. See docs/PARITY-pack.md.
exec python3 -I "$(dirname "$0")/build.py" "$@"
