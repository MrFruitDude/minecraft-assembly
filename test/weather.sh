#!/bin/sh
# test/t_weather.s against test/weather_ref.py, with the real temperature of decorate.s
set -e
cd "$(dirname "$0")/.."
b=build/t_weather/o; mkdir -p $b
o=""
for s in test/t_weather test/harness src/rt src/weather src/rng src/jmath src/pack src/blocks src/decorate src/density src/noise; do
  clang -arch arm64 -I src/inc -c $s.s -o $b/$(basename $s).o; o="$o $b/$(basename $s).o"
done
clang -arch arm64 -Wl,-dead_strip -Wl,-undefined,dynamic_lookup $o -o $b/run -lz -framework Foundation
python3 test/weather_ref.py write
$b/run
python3 test/weather_ref.py
rm -f build/t_weather/cases.bin build/t_weather/made.bin
