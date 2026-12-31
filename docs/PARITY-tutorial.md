# Tutorial: src/tutorial.s

Reference: `game/interface/tutorial.rs` and `Slide` of `toasts.rs` in horizon-client.

## Ported
- The five steps (move and look around, find a tree, punch it, open the inventory, make planks), what ends each, the waiting times and the hints with their bars.
- What was done before counts at the first tick of a step: items held, worn or in the other hand, blocks mined, planks crafted.
- Whoever is not in survival has no steps after the first.
- The step is `tutorialStep` in options.txt, written at every change. It is read when a world or a server is entered.
- The hint about other players, once (`joinedFirstServer`): on a server or in a world open to the LAN. It stays for 8000 ms.
- The toasts: the slide of 600 ms, slots side by side that no other toast has, one to several lines, the smoothed bar, both sounds, F1.

## Different
- Items are looked at each tick instead of when they arrive. The first tick of each step looks at them anyway, so the outcome is the same.
- The falling bar has the colour `0xFF550000`, as Horizon writes it. Horizon's batch and ours take the low byte as red, so it is dark blue.
- Without a text in the language files the key is shown. Horizon has English texts in its source for that; we keep none.
- A hint that finds 8 others in the list waits for room.
- Test builds have no tutorial unless `MCASM_TUTORIAL` is set, or its toasts would be in everybody's pictures.

## Missing
- A gamepad's stick as movement, and mods that change or stop a toast.
- `_tut_social` has no caller yet: the social screen (`social.s`) should call it when it opens.

## Tests
- `sh test/tutorial_run.sh`: the state machine against the numbers in tutorial.rs, its own four tests, the slide and the bars worked out by hand.
- `test/e2e_tutorial.py`: the steps in the real test build. Turning the head is not in it, because a script sets the direction.
- Mining on a server (the calls in play.s) has only been assembled, not played.
