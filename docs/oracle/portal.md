# Fixture wanted by portal.s: where a Nether portal leads

No new Rust. Horizon's example `world_probe` (crate `horizon-world`) has the program already, and
`tools/portal_cases.py gen` has written the cases with the generator of Horizon's own parity harness and a fixed seed.

With `RES` = the prepared resources folder and `F` = `build/fixtures2/blocks`, as in `docs/oracle/blocks.md`:

    world_probe portal_travel_fixture RES F/portal.jsonl F/portal.txt

In `tools/oracle2/run.sh` that is one more family in `blocks()`: `portal) program=portal_travel_fixture ;;` and `portal` in the
list above it. If `world_probe` is still there from the last run, nothing has to be built: the run takes seconds.

1728 cases, 52 MB in, well under 1 MB out:

| Cases | What |
|---|---|
| 260 | items, mobs, arrows, boats and minecarts: entry rectangle, place in it, exit that is found or built, arrival |
| 2 | a lowered `logical_height` |
| 140 | the same with a player's boxes, half of them close to the frame |
| 200 | several portals equally far away |
| 1126 | frames: `PortalShape` on both axes, broken, too large, occupied |

If a case panics, tell me its number and I drop it. The files hold state ids and block names only and stay in `build/`.
`portal.jsonl` may be deleted once `portal.txt` is there and packed (`tools/portal_cases.py pack`).
