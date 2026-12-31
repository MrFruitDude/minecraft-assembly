#!/bin/sh
# The whole check round of the game, one client at a time:
#   sh test/round.sh [NAME...]
# Builds all three versions of the source that tools/freeze.sh copied (BUILD=0 goes on with the last build and skips
# what has passed on it). The player versions are put in place only when everything has passed.
# Stops when less than MIN_MB is free. Worlds are deleted when their check has passed.
cd "$(dirname "$0")/.." || exit 2
MIN_MB=${MIN_MB:-2048}
O=$PWD/build/round; mkdir -p "$O"
bad=0
room() {
  free=$(df -m / | awk 'NR==2{print $4}')
  [ "$free" -ge "$MIN_MB" ] || { echo "round: only $free MB free, stopping before $1"; exit 3; }
}
one() {
  n=$1; shift
  case " $WANT " in '  ') ;; *" $n "*) ;; *) return ;; esac
  grep -qx "$n" "$O/passed" 2>/dev/null && return
  room "$n"
  s=$(date +%s)
  if "$@" > "$O/$n.log" 2>&1; then r=ok; echo "$n" >> "$O/passed"; rm -rf "$O/$n/world"; else r=FAILED; bad=1; fi
  echo "$n $r $(( $(date +%s) - s ))s, $free MB free: $(tail -1 "$O/$n.log" | cut -c1-110)"
  [ $r = ok ] || grep -E 'FAIL|NOT OK|failed|Traceback|error' "$O/$n.log" | head -8 | cut -c1-220
}
WANT="$*"
# Avoid walking every agent's output when there is already room for the round.
if [ "$(df -m / | awk 'NR==2{print $4}')" -lt 6144 ]; then python3 -B tools/squeeze.py --young build; fi
# A refreshed snapshot invalidates a queued resume. Keep the marker until the new game is ready.
[ -f "$O/want-build" ] && BUILD=1
if [ "${BUILD:-1}" = 1 ]; then
  touch "$O/want-build" || exit 1
  room build
  T=$O/tree; [ -d "$T/src" ] || { echo 'round: run tools/freeze.sh first'; exit 1; }
  # A snapshot can contain edits made while the previous objects were being built.
  # Rebuild every variant on a new round. A resumed round still reuses the exact binaries.
  make -B -C "$T" -j4 build/minecraft-asm-harness build/minecraft-asm build/minecraft-asm-local > "$O/build.log" 2>&1 ||
    { grep -E 'error|Undefined|"_|No rule' "$O/build.log" | head -20; exit 1; }
  cp "$T/build/minecraft-asm-harness" "$O/game" || exit 1
  : > "$O/passed" || exit 1
  rm -f "$O/want-build" || exit 1
fi
# A new data pack is asked for with `touch build/round/want-pack`: made first, so that all tests see one pack
if [ -f "$O/want-pack" ]; then
  room pack
  cp -p build/pack/26.4.1.pack "$O/pack.before" && rm -f "$O/want-pack"
  if make pack > "$O/pack.log" 2>&1; then echo 'pack: made again, the old one is build/round/pack.before'; else echo 'pack: FAILED, see build/round/pack.log'; tail -4 "$O/pack.log"; fi
fi
E2E_BIN=$O/game; export E2E_BIN
one survival sh "$O/t/test/"e2e_survival.sh
# a build that cannot do that much is not worth the queue's time
[ -n "$WANT" ] || grep -qx survival "$O/passed" || { echo 'round: stopping, survival failed'; exit 1; }
one iron     python3 -B "$O/t/test/"e2e_iron.py "$O/iron"
if grep -q _stream_light_jobs "$O/tree/src/stream.s"; then one relight python3 -B "$O/t/test/"e2e_relight.py "$O/relight"; fi
one suggest  python3 -B "$O/t/test/"e2e_suggest.py
one commands python3 -B "$O/t/test/"e2e_commands.py "$O/commands"
if grep -q " fishing " "$O/tree/Makefile"; then one fishing python3 -B "$O/t/test/"e2e_fishing.py "$O/fishing"; fi
one blocks1  python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks1" bed fill
one blocks2  python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks2" hold hives
one blocks3  python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks3" power basic steps
one blocks4  python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks4" odds
one blocks5  python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks5" trees bigtrees grow
one blocks6  python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks6" dispense adventure crafter
if grep -q " trial" "$O/tree/Makefile"; then one blocks7 python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks7" spawner; fi
if grep -q " cmdblock" "$O/tree/Makefile"; then one blocks8 python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks8" command; fi
if grep -q " strblock" "$O/tree/Makefile"; then one blocks9 python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks9" structure; fi
if grep -q " blkuse " "$O/tree/Makefile"; then one blocks10 python3 -B "$O/t/test/"e2e_blocks.py "$O/blocks10" campfire handy; fi
if grep -q " sculk" "$O/tree/Makefile"; then one sculk python3 -B "$O/t/test/"e2e_blocks.py "$O/sculk" sculk; fi
one vehicle  python3 -B "$O/t/test/"e2e_vehicle.py "$O/vehicle"
if grep -q " mount " "$O/tree/Makefile"; then one mount python3 -B "$O/t/test/"e2e_mount.py "$O/mount"; fi
one villager python3 -B "$O/t/test/"e2e_villager.py "$O/villager"
if grep -q " vilbrain " "$O/tree/Makefile"; then
  one viljobs  python3 -B "$O/t/test/"e2e_villagerjobs.py "$O/viljobs"
  one vilfolk  python3 -B "$O/t/test/"e2e_villagerfolk.py "$O/vilfolk"
  one vilfarm  python3 -B "$O/t/test/"e2e_villagerfarm.py "$O/vilfarm"
fi
if grep -q _iu_cure_fn "$O/tree/src/itemuse.s"; then one vilcure python3 -B "$O/t/test/"e2e_villagercure.py "$O/vilcure"; fi
if grep -q "set DIMS_OPEN, [13]" "$O/tree/src/dimension.s"; then one nether python3 -B "$O/t/test/"e2e_nether.py "$O/nether"; fi
if grep -q "set DIMS_OPEN, 3" "$O/tree/src/dimension.s"; then one end python3 -B "$O/t/test/"e2e_end.py "$O/end"; fi
if grep -q "set DIMS_OPEN, 3" "$O/tree/src/dimension.s"; then one fight python3 -B "$O/t/test/"e2e_fight.py "$O/fight"; fi
if grep -q " gateway" "$O/tree/Makefile"; then one gateway python3 -B "$O/t/test/"e2e_gateway.py "$O/gateway"; fi
if grep -q " postgen" "$O/tree/Makefile"; then one marks python3 -B "$O/t/test/"e2e_marks.py "$O/marks"; fi
one names python3 -B "$O/t/test/"e2e_names.py "$O/names"
if grep -q " hanging" "$O/tree/Makefile"; then one hanging python3 -B "$O/t/test/"e2e_hanging.py "$O/hanging"; fi
if grep -q _bolt_channel "$O/tree/src/lightning.s"; then one lightning python3 -B "$O/t/test/"e2e_lightning.py "$O/lightning"; fi
if grep -q _passive_village_fn "$O/tree/src/passive.s"; then one viltown python3 -B "$O/t/test/"e2e_villagervillage.py "$O/viltown"; fi
if grep -q _vil_trades_read "$O/tree/src/alive.s"; then
  one vil_raid python3 -B "$O/t/test/"e2e_villagerraid.py "$O/vil_raid"
  one vil_rest python3 -B "$O/t/test/"e2e_villagerrest.py "$O/vil_rest"
  one vil_town python3 -B "$O/t/test/"e2e_villagertown.py "$O/vil_town"
  one vil_trader python3 -B "$O/t/test/"e2e_villagertrader.py "$O/vil_trader"
  one vil_days python3 -B "$O/t/test/"e2e_villagerdays.py "$O/vil_days"
fi
if grep -q _bg_by_hand "$O/tree/src/blkgame.s"; then one advance python3 -B "$O/t/test/"e2e_advance.py "$O/advance"; fi
one stats    python3 -B "$O/t/test/"e2e_stats.py "$O/stats"
[ -f "$O/t/test/e2e_work.py" ] && one work python3 -B "$O/t/test/"e2e_work.py "$O/work"
if grep -q animal_land "$O/tree/Makefile"; then
  JOBS=1; export JOBS
  one bees     python3 -B "$O/t/test/"e2e_animal_land.py "$O/bees" bee
  one foxes    python3 -B "$O/t/test/"e2e_animal_land.py "$O/foxes" fox
  one pandas   python3 -B "$O/t/test/"e2e_animal_land.py "$O/pandas" panda
  if grep -q " animal_land_bear" "$O/tree/Makefile"; then
    one goats python3 -B "$O/t/test/"e2e_animal_land.py "$O/goats" goat
    one parrots python3 -B "$O/t/test/"e2e_animal_land.py "$O/parrots" parrot
    one turtles python3 -B "$O/t/test/"e2e_animal_land.py "$O/turtles" turtle
    one bears python3 -B "$O/t/test/"e2e_animal_land.py "$O/bears" bear
  fi
  one water    python3 -B "$O/t/test/"e2e_animal_water.py "$O/water"
fi
if grep -q " raiders " "$O/tree/Makefile"; then
  if grep -q " cspawn " "$O/tree/Makefile"; then one spawners python3 -B "$O/t/test/"e2e_spawners.py "$O/spawners"; fi
  one raid     python3 -B "$O/t/test/"e2e_raid.py "$O/raid"
  one ravager  python3 -B "$O/t/test/"e2e_ravager.py "$O/ravager"
  if grep -q Lfinalize_own "$O/tree/src/spawn.s"; then one evoker python3 -B "$O/t/test/"e2e_evoker.py "$O/evoker"; fi
fi
if grep -q "set DIMS_OPEN, 3" "$O/tree/src/dimension.s"; then one dragon python3 -B "$O/t/test/"e2e_dragon.py "$O/dragon"; fi
if grep -q "set DIMS_OPEN, 3" "$O/tree/src/dimension.s"; then one fightkill python3 -B "$O/t/test/"e2e_fightkill.py "$O/fightkill"; fi
if grep -q "_gc_turn" "$O/tree/src/gamecmd.s"; then one guestfile python3 -B "$O/t/test/"guestfile.py "$O/tree/build/tobj" "$O/guestfile"; fi
if grep -q " warden" "$O/tree/Makefile"; then one warden python3 -B "$O/t/test/"e2e_warden.py "$O/warden"; fi
if grep -q "bl _dim_send" "$O/tree/src/gamecmd.s"; then one sendent python3 -B "$O/t/test/"e2e_sendent.py "$O/sendent"; fi
if grep -q "_lead_shears" "$O/tree/src/blkgame.s"; then one lead python3 -B "$O/t/test/"e2e_lead.py "$O/lead"; fi
if grep -q " mapfind" "$O/tree/Makefile"; then one vil_map python3 -B "$O/t/test/"e2e_villagermap.py "$O/vil_map"; fi
if grep -q _mw_search "$O/tree/src/locate.s"; then one say python3 -B "$O/t/test/"e2e_say.py "$O/say"; fi
if grep -q " bundle " "$O/tree/Makefile"; then one bundle python3 -B "$O/t/test/"e2e_bundle.py "$O/bundle"; fi
if grep -q " mapfind" "$O/tree/Makefile"; then one wait python3 -B "$O/t/test/"e2e_wait.py "$O/wait"; fi
if grep -q " rulesui" "$O/tree/Makefile"; then one gamerules python3 -B "$O/t/test/"e2e_gamerules.py "$O/gamerules"; fi
if grep -q " opui" "$O/tree/Makefile"; then one opblocks python3 -B "$O/t/test/"e2e_opblocks.py "$O/opblocks"; one opblocks2 python3 -B "$O/t/test/"e2e_opblocks.py "$O/opblocks2" transfer running; fi
if [ -f "$O/t/test/remote.sh" ] && grep -q " locator" "$O/tree/Makefile"; then one offline sh "$O/t/test/"remote.sh "$O/offline" "$O/tree"; fi
if grep -q " border " "$O/tree/Makefile"; then one border python3 -B "$O/t/test/"e2e_border.py "$O/border"; fi
one view     python3 -B "$O/t/test/"e2e_view.py "$O/view"
one stand    python3 -B "$O/t/test/"e2e_stand.py "$O/stand"
one soul     python3 -B "$O/t/test/"e2e_soul.py "$O/soul"
one bounce   python3 -B "$O/t/test/"e2e_bounce.py "$O/bounce"
if grep -q " packui" "$O/tree/Makefile"; then one packs python3 -B "$O/t/test/"e2e_packs.py "$O/packs"; fi
if grep -q "FN _rm_fail" "$O/tree/src/remote.s"; then one packask python3 -B "$O/t/test/"e2e_packask.py "$O/packask"; fi
[ -f "$O/t/test/e2e_packtoast.py" ] && one packtoast python3 -B "$O/t/test/"e2e_packtoast.py "$O/packtoast"
if grep -q " mountmenu" "$O/tree/Makefile"; then one horse tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_horse.py "$O/horse"; fi
one menus    python3 -B "$O/t/test/"e2e_menus.py "$O/menus"
if grep -q "FN _rm_sign" "$O/tree/src/remote.s"; then one sign tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_sign.py "$O/sign"; fi
one remote1  tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_remote.py "$O/remote1" items attributes cooldowns spears
one remote2  tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_remote.py "$O/remote2" border screens
one remote3  tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_remote.py "$O/remote3" riding
one remote4  tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_remote.py "$O/remote4" mobs maps others
one transfer python3 -B "$O/t/test/"e2e_transfer.py "$O/transfer"
one books    tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_bookedit.py "$O/books"
one chatlink tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_chatlink.py "$O/chatlink"
one bed      tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_bed.py "$O/bed"
one totem    tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_totem.py "$O/totem"
one creative tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_creative.py "$O/creative"
one needle   tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B "$O/t/test/"e2e_needle.py "$O/needle"
one server   tools/mpserver/start.sh --name game --seed 5 --distance 8 -- env E2E_SERVER_ROOT="$O" python3 -B "$O/t/test/"e2e_server.py
if [ $bad = 0 ] && [ -z "$WANT" ]; then
  cp -p "$O/tree/build/minecraft-asm" "$O/tree/build/minecraft-asm-local" build/
  echo 'round: all passed, player versions in place'
fi
exit $bad
