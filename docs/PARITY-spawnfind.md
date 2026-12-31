# Where a life begins without a bed (`src/spawnfind.s`)

Sources: `horizon-client/src/world_spawn.rs` (`PlayerSpawnFinder`, `level_respawn_pos`), `game/world/initial_spawn.rs`
(`spawn_finder`, `search_spawn`, `player_fits`, `fixup_spawn_height`), `horizon-gameplay/src/initial_spawn.rs`.

A new player, and one who died without a bed or an anchor, stands in a free column of the square around the world's spawn. The rule
`respawn_radius` (10) is half its side; the world border makes it smaller. Up to 1024 columns are tried, each once, from a random one on.
One will do when it has ground with a full top, no water above it and room for a player. If none will, it is the spawn itself: up out of
what is solid, then down to the ground. In adventure mode there is no search.

    _spf_step(PL*, const f64 spawn[3], SPF* or 0) -> w0    1: PL_POS and PL_PREV are the place
                                                          0: they are in a column whose chunk has to be lit first; call again then
    _spf_reset()       the world is left                  _spf_radius   i32, the rule

`main.s` calls it when the world is ready. After a 0 it waits for that chunk as for a new world's first.

Test: `test/t_spawnfind.s`, with the places of Horizon's own tests; in the game `test/e2e_rules.py`.

- **Test builds** stay in the spawn's own column, for many scripts count on it. `SPAWN_RADIUS=1` in the environment turns the search on.
- The random start is drawn from the level's random as in Horizon. The draws before it are not the same, so neither is the column.
- Not built: the search under a ceiling (`has_ceiling`): the world's spawn is in the Overworld here. Guests of a shared world do not use it yet.
- Beside a border so small that the spawn lies outside it, Horizon moves the fallback inside; here it stays at the spawn.
