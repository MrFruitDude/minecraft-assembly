# skin.s, skinui.s: skins and capes

`skin.s` says who looks how and fetches the pictures. `skinui.s` ties it to `entmodel.s`, `gui.s` and `tablist.s`. Ported from Horizon's `horizon-client-render/src/skins.rs` and `horizon-client/src/game/network/remote/skins.rs`.

## Wiring: `build/patches/skin.patch`

`patch -p1 < build/patches/skin.patch`, and `skin skinui` into MODS.

| File | Change |
|---|---|
| gui.s | `_gui_at` (pixels of a place in the atlas), `_gui_skinfn`; figure in the inventory and heads in slots ask it |
| tablist.s | faces ask `_gui_skinfn` |
| play.s | `_play_gone_fn`, called before a list entry is freed, so that an NPC keeps its look |
| auth.s | `_auth_profile_fn` gets the answer of `/minecraft/profile`, which auth.s fetches already |
| remote.s | an avatar's metadata: 16 hidden layers, 15 left-handed |
| main.s | `_skinui_init` after `_pw_init`; `_skinui_frame` first in `Lframe` and `Ltitle`; `_skin_reset` on leaving a world or a server |

## What is asked, and of whom

| Request | Host | When |
|---|---|---|
| a picture | `textures.minecraft.net`, path `/texture/...` only | a profile that is being drawn names it |
| the services' addresses, then the public keys | the addresses Horizon has, HTTPS | a player's textures have to be checked |
| a profile by name or by id | the service named there | a player head in sight has a name or an id alone |

Every request is a plain GET without cookies, tokens or anything about the account that plays. A redirect is followed only within the same scheme, host and port (`http.s`); Horizon follows others too. An address on another host, with a user in it or another path voids the whole profile, as in Horizon. HTTP addresses are asked over HTTPS.

Textures of players must be signed with one of the keys. Those of heads need no signature, nor do the player's own.

## Limits

| | |
|---|---|
| picture | skin 64 x 64 or 64 x 32, cape scaled into 64 x 32, not interlaced; answer at most 4 MiB |
| kept in memory | 1024 pictures, 1024 profiles (8 MiB of keys), 256 profiles looked up (10 minutes), 256 of NPCs |
| at a time | 16 downloads and 16 lookups; at most 8 finished ones taken in per frame |
| after a failure | default skin, next try after 60 s |
| on the GPU | 128 skins and capes of bodies, 8 new ones a frame; 128 in the GUI's atlas |

Nothing is written to disk. Until a picture is there, and whenever one fails, the default skin of the UUID shows (18 of them, slim and wide).

## Exports

| Call | |
|---|---|
| `_skinui_init()`, `_skinui_frame()` | all that main.s needs, with `_skin_reset()` |
| `_skinui_tex(w0 0 player, 1 own, 2 head, x1)` -> x0 SR*, w1 slim | a place in the GUI's atlas |
| `_skin_player(const u64 uuid[2], w1 own, SO*)` | a player by the list entry |
| `_skin_head(w0 tag type or STK_*, x1, w2 length, SO*)`, `_skin_head_nbt(NV*, SO*)`, `_skin_head_item(SK*, SO*)` | the `profile` component |
| `_skin_keep(PI*)` | an entry about to go |
| `_skin_account(json, len, 0)`, `_skin_account_post(json, len)` | own skin and cape, main thread / any thread |
| `_skin_frame()`, `_skin_reset()`, `_skin_busy()`, `_skin_init()` | |

SO is at the top of `skin.s`.

## Tested

`sh build/t_skin/run.sh` (`test/t_skin.s`, `test/skin_mock.py`): 63 cases against a server on 127.0.0.1 with noise pictures and keys made there: old and new skins, slim, capes, signatures (missing, forged, of another value), eight kinds of foreign address, broken pictures, answers and profiles, heads by property, name, id and texture, retry. The server also checks that nothing else was asked, nothing twice, and no unknown header. 0 failures.

`sh build/t_entmodel/skin.sh` (`test/t_entskin.s`): places and uploads, arms, 200 people for 128 places, the cape against `test/cape_ref.py` within 0.0002 blocks. 0 failures.

In the running game with painted pictures from a local server: a second player on a local Horizon server shows its painted skin from both sides and its cape, wears elytra and leggings over it, and the own slim skin is on the arm and in the inventory. The names came by the encrypted login; the mock was asked for each picture once. Checked by eye. The player list shows no heads there: vanilla draws them on encrypted connections only.

No request ever went to Mojang's servers, so the real services are untested.

## Simplified or missing

- No cache on disk. No interlaced PNG.
- Own skin outside a server's list only in a run in which auth.s fetched the profile.
- Mannequins have the default skin of their UUID: `remote.s` does not store their profile.
- The elytra's picture counts for whether a profile is complete, as in Horizon; wings are not drawn yet.
- The figure in the inventory has no cape. A cape does not know gliding. When frames skip ticks it swings from the last place known.
