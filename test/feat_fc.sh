#!/bin/sh
# sh test/feat_fc.sh    all of Horizon's fc_*.bin against our features (docs/PARITY-features.md). About ten seconds, needs no slot.
cd "$(dirname "$0")/.." || exit 1
R=$PWD; W=$R/build/t_fc; mkdir -p "$W/build/fixtures2" "$W/build/t_feat"
[ -f build/fixtures2/fc_case.bin ] || { echo 'SKIP: no build/fixtures2/fc_*.bin'; exit 0; }
sh test/t_feat.sh t_feat_cases && sh test/t_feat.sh t_feat_solo || exit 1
# t_feat_cases knows the other family's names: a folder in which fc_ is called f2_
for p in case:cases names:names states:states; do ln -sf "$R/build/fixtures2/fc_${p%%:*}.bin" "$W/build/fixtures2/f2_${p#*:}.bin"; done
[ -e "$W/build/pack" ] || ln -s "$R/build/pack" "$W/build/pack"
bad=0
(cd "$W" && python3 -I "$R/test/feat_cases.py" make && "$R/build/t_feat/t_feat_cases" && python3 -I "$R/test/feat_cases.py" cmp > cmp.txt; grep total cmp.txt; python3 -I "$R/test/feat_bees.py") || bad=1
grep ', bad ' "$W/cmp.txt" | grep -v 'bees\|bad 0;' && bad=1    # the bees are the line above
build/t_feat/t_feat_solo && python3 -I test/feat_solo.py || bad=1
rm -f build/t_fc/solo.bin build/t_fc/chunks.bin build/t_fc/build/t_feat/out.bin
[ $bad = 0 ] && echo 'fc: all equal'; exit $bad
