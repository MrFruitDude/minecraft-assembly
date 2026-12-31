# Recordings wanted by vilbrain.s, vilfolk.s and villager.s

Recorded and compared on 2026-12-29: 46 of 47 scenes and all trades are the same (`docs/PARITY-villager.md`). No player data needed.

## 1. vil_trace.txt.gz: villagers and golems, tick by tick (most useful)
The input for Horizon's `mob_ai_probe` is ready: `docs/oracle/villager.scn`, 47 scenes (written by `test/vil_scn.py`): the first
19 are Horizon's own from `tools/test_mob_ai_parity.py`, the others are a small village at different times of the day, one
villager over a whole day, every kind of work place, lost beds and work places, blows, a zombie, children and golems.

Wanted is only the probe's own text, unchanged (`== name`, then its lines), gzipped with `-n`. No packing: `test/` converts it.

- Please run every scene **on its own** and append its text to the compressed file: all together are about 100,000 lines
  of up to 900 bytes, 85 MB as plain text per dump, which would break run.sh's limit of 100 MB. The largest single one
  (`vwhole_day`) is about 20 MB; compressed the file should be about 8 MB (animal_land: 16 MB became 1.4).
- A scene that does not run is left out and named. Known to panic: two villagers who throw food to each other
  (`meeting.thrown`); I avoided food, `villager_breed*` are Horizon's own.
- In parts is fine, scenes 0 to 25 first. If the size is a problem, leave out `vwhole_day`.

## 2. vil_trade.bin: restocking, demand and prices over many days (small)
`merchant::Trader` called directly, no world. Little-endian, no header.
```
for seed in 1..=64:
    r = LegacyRandom::new(seed); t = Trader::default(); time = 0
    four offers for emeralds (max stack 64), result anything, uses 0, demand 0:
        cost 1, 4, 20, 64;  max_uses 12, 16, 3, 1;  price_multiplier 0.05, 0.2, 0.05, 0.2
    for step in 0..200:
        time += 1 + r.next_int(if step % 10 == 9 { 40000 } else { 6000 })
        for each offer: uses = min(max_uses, uses + r.next_int(max_uses + 1))
        day = time / 24000
        should = t.should_restock(time, day); if should { t.restock(time) }
        reputation = r.next_int(151) - 50
        hero = if r.next_int(3) == 0 { Some(r.next_int(5)) } else { None }
        update_special_prices(&mut t.offers, reputation, hero)
        write the record
```
Record, 112 bytes: `i64 time; i64 last_restock; i64 check_day; i32 restocks_today; i32 should; i32 reputation; i32 hero (-1 none);`
then for each offer `i32 uses; i32 demand; i32 special_price_diff; i32 cost_a_count()`; then `u64 the random's state after the step`.
