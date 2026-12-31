#!/bin/sh
# The menus of the test build with keys and mouse: three new worlds with name, mode and seed, Save and Quit, opening
# them again, and dragging stacks in the inventory. Every step is checked by numbers and by the files.
#   make build/minecraft-asm-harness && test/e2e_menus.sh
# Pictures, the world and the log of every command go to build/e2e_menus. Exit 0: every check passed.
# E2E_BIN names another build to play, E2E_OUT another folder.
set -u
cd "$(dirname "$0")/.."
root=$PWD
out=${E2E_OUT:-$root/build/e2e_menus}
mkdir -p "$out"
# a copy, so that a build going on at the same time does not change the game under the test
cp "${E2E_BIN:-build/minecraft-asm-harness}" "$out.bin" || exit 2
E2E_BIN=$out.bin PYTHONDONTWRITEBYTECODE=1 python3 test/e2e_menus.py "$out"
code=$?
rm -f "$out.bin"
exit $code
