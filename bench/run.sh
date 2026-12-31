#!/bin/sh
# Runs the benchmark and writes JSON to build/bench/results.
#   bench/run.sh micro|asm|horizon           nothing visible
#   bench/run.sh vanilla|horizon-windowed    opens game windows: also needs --windows
#   bench/run.sh all [--windows]             everything (without --windows: what needs no window)
#   bench/run.sh check                       checks the vanilla setup without starting the game
#   --dry                                    short run, marked as preliminary
# Run bench/setup.sh once before.
set -e
cd "$(dirname "$0")/.."
parts=""; windows=0; dry=0
for a in "$@"; do case $a in
  --windows) windows=1;; --dry) dry=1;;
  all) parts="micro asm horizon"; all=1;;
  micro|asm|horizon|vanilla|horizon-windowed|check) parts="$parts $a";;
  *) sed -n '2,10p' "$0"; exit 2;;
esac; done
[ -n "$parts" ] || { sed -n '2,10p' "$0"; exit 2; }
[ "${all:-0}$windows" = 11 ] && parts="$parts horizon-windowed vanilla"
for py in python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  "$py" -c 'import sys; sys.exit(sys.version_info < (3, 11))' 2>/dev/null && break; py=
done
[ -n "$py" ] || { echo "Python 3.11 or newer is needed" >&2; exit 1; }
export PYTHONDONTWRITEBYTECODE=1
mkdir -p build/bench/logs
failed=""
for p in $parts; do
  case $p in vanilla|horizon-windowed)
    [ $windows = 1 ] || { echo "$p opens game windows. Add --windows when nobody needs the screen." >&2; exit 2; };; esac
  if [ $dry = 1 ]; then m="--forks 3 --rounds 4 --warm 3000 --preliminary"; w="--repeats 1 --preliminary"; else m=; w=; fi
  echo "== $p"
  ok=1
  case $p in
    micro) "$py" bench/micro.py $m || ok=0;;
    asm) "$py" bench/whole.py asm $w || ok=0;;
    horizon) "$py" bench/whole.py horizon $w || ok=0;;
    horizon-windowed) "$py" bench/whole.py horizon --windowed $w || ok=0;;
    vanilla) "$py" bench/whole.py vanilla $w || ok=0;;
    check) "$py" bench/whole.py vanilla --check || ok=0;;
  esac
  [ $ok = 1 ] || failed="$failed $p"
done
"$py" bench/table.py > build/bench/results/table.md && cat build/bench/results/table.md
[ -z "$failed" ] || { echo "FAILED:$failed. The table shows older results for these, if any." >&2; exit 1; }
