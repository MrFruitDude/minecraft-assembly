#!/bin/sh
# One survival life from nothing in the test build: a tree, crafting, stone, furnace, chest, two zombies, a meal,
# death, getting everything back, save, quit and start again. Every step is checked by numbers from the game.
#   make build/minecraft-asm-harness && test/e2e_survival.sh [SEED]
# Pictures, the world and the log of every command go to build/e2e_survival. Exit 0: every check passed.
# It looks for a tree and level ground in the new world itself (e2e_places.py). E2E_BIN names another build to play, E2E_OUT another folder.
set -u
cd "$(dirname "$0")/.."
root=$PWD
out=${E2E_OUT:-$root/build/e2e_survival}
mkdir -p "$out"
# a copy, so that a build going on at the same time does not change the game under the test
cp "${E2E_BIN:-build/minecraft-asm-harness}" "$out.bin" || exit 2
E2E_BIN=$out.bin PYTHONDONTWRITEBYTECODE=1 python3 test/e2e_survival.py "$out" "${1:-42}"
code=$?
rm -f "$out.bin"
exit $code
