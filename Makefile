# The modules that are in the game. Files in src/ that are still being written join when they are wired up.
MODS := aead assets audio auth blocks font gate gfx http jmath jobs json level light locator main mesher \
        nbt noise pack player ray rng rt save saveset sounds stream textures win world \
        blockent blkuse blockplace blocktick combat entity fluidtick item itement loot menu mining model recipe redstone survive vitals \
        client entmodel gui options screens text alive aicore path hostile passive spawn entsave entworld dimension portal portalent gateway ticket postgen projectile explode soundev \
        biomecol density remote net netbuf netcrypt play chunkwire lists wstate tablist command gamecmd snbt ambient blkgame score deathmsg entname complink language mountmenu packui sewalk book bookwire suggest scorecmd stats particle partwire weather sky clouds lightning beams vehicle mobride lead spear skeltrap animal_land_skelhorse mount skin skinui villager \
        worldgen vterrain climate surface carver decorate feat_cave feat_end feat_eval feat_leaf feat_misc feat_nether feat_ore feat_pset feat_surv feat_tdec feat_tree template structure jigsaw pieces grow endportal boss itemuse fishing work bundle maps mapfind gamemode glide mobench stand display hanging mobgear dragon endfight warden elder animal_land_ops animal_land animal_land_bee animal_land_fox animal_land_panda animal_land_goat animal_land_parrot animal_land_turtle animal_land_bear animal_land_mooshroom animal_land_ocelot animal_land_armadillo animal_land_sniffer animal_land_wolfarmor mobstep animal_water animal_water_brain animal_water_axolotl animal_water_dolphin animal_water_frog servenet serve servechunk serveent lanfind locate advcmd advance toast view raid raiders cspawn trader illager vilbrain vilfolk vilfarm overlay sculk respack mip tiles rpload rplang srvpack itemwire attrwire ridewire border cracks nbtree datacmd func predicate compres trial cmdblock strblock sulfur advui advown advwire chatlink spawnfind lodgen lod whgeo wormhole whway whcross rthw rtmend rtlamp rtplant
SRC  := $(MODS:%=src/%.s)
OBJ  := $(SRC:src/%.s=build/obj/%.o)
INC  := src/inc/contract.inc src/inc/macros.inc src/inc/parity.inc src/inc/blk.inc src/inc/ui.inc src/inc/sound.inc src/inc/worldgen.inc src/inc/lod.inc src/inc/wormhole.inc src/inc/whcross.inc src/inc/whway.inc src/inc/feature.inc src/inc/feat2.inc src/inc/featpriv.inc src/inc/treepriv.inc src/inc/structure.inc src/inc/piecetab.inc src/inc/endportal.inc src/inc/score.inc src/inc/stats.inc src/inc/statweak.inc src/inc/attrweak.inc src/inc/command.inc src/inc/sky.inc src/inc/beams.inc src/inc/cart.inc src/inc/raid.inc src/inc/ge.inc src/inc/sculkweak.inc src/inc/advance.inc src/inc/advweak.inc src/inc/respack.inc src/inc/mip.inc src/inc/srvpack.inc src/inc/toast.inc src/inc/nbtree.inc src/inc/maps.inc src/inc/bookedit.inc src/inc/dialog.inc src/inc/fish.inc src/inc/mapdraw.inc src/inc/portal.inc src/inc/skelhorse.inc src/inc/bundle.inc src/inc/needle.inc src/inc/tiplines.inc src/inc/rules.inc src/aicore.s src/entity.s src/dragon.s src/passive.s src/animal_land.s src/animal_land_ops.s src/animal_water.s src/animal_water_brain.s src/animal_water_axolotl.s src/villager.s src/vilbrain.s src/play.s src/vehicle.s
LIBS := -lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security

# The Azure app that players sign in with: make MSA_CLIENT_ID=<guid>. Never another project's id.
MSA_CLIENT_ID ?= 5f975797-0e81-42c8-b5e7-2a420626f9e6
$(shell mkdir -p build/gen; printf '.asciz "%s"\n' '$(MSA_CLIENT_ID)' > build/gen/client_id.new; cmp -s build/gen/client_id.new build/gen/client_id.inc || cp build/gen/client_id.new build/gen/client_id.inc)

# The data pack is made from the player's own Minecraft install, once. `make pack` makes it again.
PACK := build/pack/26.4.1.pack
all: build/minecraft-asm $(PACK)
$(PACK):
	tools/pack/build.sh
pack:
	tools/pack/build.sh

build/minecraft-asm: $(OBJ)
	clang -arch arm64 -Wl,-dead_strip $(OBJ) -o $@ $(LIBS)

build/obj/%.o: src/%.s $(INC) $(wildcard src/shaders/*.metal)
	@mkdir -p build/obj
	clang -arch arm64 -I src/inc -I build/gen -c $< -o $@

# For automated tests only: no ownership gate, and it refuses to open a window.
TOBJ := $(SRC:src/%.s=build/tobj/%.o)
build/minecraft-asm-harness: $(TOBJ)
	clang -arch arm64 -Wl,-dead_strip $(TOBJ) -o $@ $(LIBS)
build/tobj/%.o: src/%.s $(INC) $(wildcard src/shaders/*.metal)
	@mkdir -p build/tobj
	clang -arch arm64 -Wa,-defsym,HARNESS=1 -I src/inc -I build/gen -c $< -o $@

# Interim build for your own Mac until the Azure app is approved: the official Minecraft jar installed
# here stands in for the Microsoft sign-in. It proves an install, not a purchase, so do not distribute it.
LOBJ := $(SRC:src/%.s=build/lobj/%.o)
local: build/minecraft-asm-local $(PACK)
build/minecraft-asm-local: $(LOBJ)
	clang -arch arm64 -Wl,-dead_strip $(LOBJ) -o $@ $(LIBS)
build/lobj/%.o: src/%.s $(INC) $(wildcard src/shaders/*.metal)
	@mkdir -p build/lobj
	clang -arch arm64 -Wa,-defsym,LOCAL_INSTALL=1 -I src/inc -I build/gen -c $< -o $@

run: build/minecraft-asm $(PACK)
	build/minecraft-asm

.PHONY: all pack run local clean
clean:
	rm -rf build/obj build/tobj build/lobj build/minecraft-asm*
# build/t_* stays: build/t_vitals/first holds recordings that cannot be made again.
