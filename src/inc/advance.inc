; Advancements: the numbers of src/advance.s, for every module that reports an event to it. TR_* is the order of TRIGGERS and OP_*
; that of OPS in tools/pack/advance.py, which compiles the row mcasm/advancements; test/t_advance.s compares them.
.ifndef ADVANCE_INC
.set ADVANCE_INC, 1

.set TR_INVENTORY_CHANGED, 0
.set TR_RECIPE_UNLOCKED, 1
.set TR_IMPOSSIBLE, 2
.set TR_TICK, 3
.set TR_LOCATION, 4
.set TR_PLAYER_KILLED_ENTITY, 5
.set TR_ENTITY_KILLED_PLAYER, 6
.set TR_KILL_MOB_NEAR_SCULK_CATALYST, 7
.set TR_KILLED_BY_ARROW, 8
.set TR_PLAYER_HURT_ENTITY, 9
.set TR_ENTITY_HURT_PLAYER, 10
.set TR_CONSUME_ITEM, 11
.set TR_USED_TOTEM, 12
.set TR_SHOT_CROSSBOW, 13
.set TR_USING_ITEM, 14
.set TR_FILLED_BUCKET, 15
.set TR_ENCHANTED_ITEM, 16
.set TR_ITEM_DURABILITY_CHANGED, 17
.set TR_BREWED_POTION, 18
.set TR_VILLAGER_TRADE, 19
.set TR_PLAYER_INTERACTED_WITH_ENTITY, 20
.set TR_THROWN_ITEM_PICKED_UP_BY_ENTITY, 21
.set TR_THROWN_ITEM_PICKED_UP_BY_PLAYER, 22
.set TR_PLAYER_SHEARED_EQUIPMENT, 23
.set TR_BRED_ANIMALS, 24
.set TR_TAME_ANIMAL, 25
.set TR_SUMMONED_ENTITY, 26
.set TR_CURED_ZOMBIE_VILLAGER, 27
.set TR_FISHING_ROD_HOOKED, 28
.set TR_PLACED_BLOCK, 29
.set TR_ITEM_USED_ON_BLOCK, 30
.set TR_ALLAY_DROP_ITEM_ON_BLOCK, 31
.set TR_ENTER_BLOCK, 32
.set TR_SLIDE_DOWN_BLOCK, 33
.set TR_BEE_NEST_DESTROYED, 34
.set TR_TARGET_HIT, 35
.set TR_LIGHTNING_STRIKE, 36
.set TR_CHANNELED_LIGHTNING, 37
.set TR_RECIPE_CRAFTED, 38
.set TR_CRAFTER_RECIPE_CRAFTED, 39
.set TR_PLAYER_GENERATES_CONTAINER_LOOT, 40
.set TR_CHANGED_DIMENSION, 41
.set TR_NETHER_TRAVEL, 42
.set TR_FALL_FROM_HEIGHT, 43
.set TR_RIDE_ENTITY_IN_LAVA, 44
.set TR_LEVITATION, 45
.set TR_FALL_AFTER_EXPLOSION, 46
.set TR_EFFECTS_CHANGED, 47
.set TR_CONSTRUCT_BEACON, 48
.set TR_SLEPT_IN_BED, 49
.set TR_HERO_OF_THE_VILLAGE, 50
.set TR_AVOID_VIBRATION, 51
.set TR_STARTED_RIDING, 52
.set TR_SPEAR_MOBS, 53
.set TR_COUNT, 54

.set OP_END, 0
.set OP_ALL, 1
.set OP_ANY, 2
.set OP_NOT, 3
.set OP_ON, 4
.set OP_THIS, 5
.set OP_VEHICLE, 6
.set OP_PASSENGER, 7
.set OP_LOOKING_AT, 8
.set OP_TYPE, 9
.set OP_BABY, 10
.set OP_DIST, 11
.set OP_EQUIP, 12
.set OP_LOCATION, 13
.set OP_STEPPING, 14
.set OP_VARIANT, 15
.set OP_BOLT, 16
.set OP_Y, 17
.set OP_DIM, 18
.set OP_BIOME, 19
.set OP_STRUCTURE, 20
.set OP_SMOKEY, 21
.set OP_STATE, 22
.set OP_OFFSET, 23
.set OP_ITEM, 24
.set OP_DAMAGE_IS, 25
.set OP_COMPONENT, 26
.set OP_HAS_COMPONENT, 27
.set OP_ENCH, 28
.set OP_NUM, 29
.set OP_SPAN, 30
.set OP_DTAG, 31
.set OP_BLOCKED, 32
.set OP_START, 33
.set OP_TO, 34
.set OP_RECIPE, 35
.set OP_INGREDIENTS, 36
.set OP_LOOT, 37
.set OP_EFFECTS, 38
.set OP_VICTIMS, 39
.set OP_EACH, 40
.set OP_ITEMS, 41
.set OP_PAIR, 42
.set OP_COUNT, 43

; header of the row, in words
.set AH_MAGIC, 0
.set AH_NADV, 4
.set AH_ADV, 8          ; word offset of AD[]
.set AH_NCRIT, 12
.set AH_CRIT, 16        ; of CR[]
.set AH_NTRIG, 20
.set AH_TRIG, 24        ; starts, members: criteria by trigger
.set AH_NITEM, 32
.set AH_ITEM, 36        ; starts, members: inventory_changed by the item of the first predicate; list AH_NITEM takes any
.set AH_NREC, 44
.set AH_REC, 48         ; starts, members: recipe_unlocked by recipe
.set AH_NROOT, 56
.set AH_ROOT, 60        ; root advancements
.set AH_WORDS, 64
.set AH_QUIET, 68        ; set of recipes that give no toast
.set AH_LIT, 72         ; states: lit campfires
.set AH_SNOW, 76        ; states: powder snow
; AD: an advancement, 64 bytes. Sorted by the bytes of the id
.set AD_NAME, 0         ; pack string
.set AD_PARENT, 4       ; index + 1, 0 = a root
.set AD_CRIT, 8         ; first criterion; they are sorted by name
.set AD_NCRIT, 12
.set AD_REQ, 16         ; word offset: groups, then for each {n, criteria...}
.set AD_XP, 20
.set AD_RECIPES, 24     ; word offset {n, recipes...}, 0 = none
.set AD_FLAGS, 28       ; ADF_*
.set AD_ICON, 32        ; item
.set AD_ICONCOMP, 36    ; word offset {NBT type, bytes, word offset of the payload}, 0 = none
.set AD_TITLE, 40       ; translation keys
.set AD_DESC, 44
.set AD_BACK, 48        ; background texture of a root, or 0
.set AD_X, 52           ; u32 column
.set AD_Y, 56           ; f32 row
.set AD_KIDS, 60        ; word offset {n, advancements...}
.set AD_SIZE, 64
.set ADV_QUEUE, 2048        ; events _adv_queue holds, a power of two
.set ADF_DISPLAY, 1
.set ADF_HIDDEN, 2
.set ADF_TOAST, 4
.set ADF_ANNOUNCE, 8
.set ADF_FRAME, 4       ; shift: 0 task, 1 challenge, 2 goal
; CR: a criterion
.set CR_NAME, 0
.set CR_ADV, 4
.set CR_TRIG, 8         ; u8 TR_*, u8 1 = a location that asks for nothing but the biome or the dimension
.set CR_ARG, 12         ; word offset of the program, 0 = always; the recipe for recipe_unlocked
.set CR_SIZE, 16
.endif
