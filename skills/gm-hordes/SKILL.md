---
name: gm-hordes
description: >
  This skill should be used when a GameMaker game needs many moving enemies or units at once: "hundreds of
  zombies", "horde", "swarm", "crowd", "enemies overlap / stack on top of each other", "mp_potential_step is
  slow", "mp_grid_path for every enemy lags", "flow field", "pathfinding for many units", "tower defense path",
  "enemies get stuck in walls", "enemies should attack walls when the path is blocked".
metadata:
  version: "0.1.0"
---

# Hundreds of enemies without the lag

One path per enemy and one collision check per pair of enemies are what make crowds slow. Two ideas remove both:

- **Flow field:** calculate the distance to the goal once for every grid cell. Each enemy just steps to the
  neighbouring cell with the lowest distance, so 10 and 1,000 enemies cost the same to route.
- **Bucketed separation:** sort enemies into grid cells and push each one only away from those in the cells
  around it.

Install the ready-made version (usage is at the top of the script):

```bash
python3 gm.py add-system <project> horde
```

In the kit's own test, 800 agents squeezing through one gap averaged about 240 `fps_real` in a VM build on a Mac
laptop, with drawing left out. Measure in the user's game (`gm-autotest`) rather than quoting that number.

## Using it

- Agents are **structs in an array**, not instances. Draw them from one object. Keep instances for the few things
  that need collision events. Under a hundred enemies, plain instances are usually fine.
- Make the cell at least as wide as the largest agent. Separation only looks at adjacent cells.
- `horde_step(h, dt)` wants a fixed time step. With a variable frame rate, collect time and run whole steps:

```gml
acc = min(acc + delta_time / 1000000, 0.1);          // the cap avoids a spiral after a hitch
while (acc >= 1 / 60) { horde_step(horde, 1 / 60); acc -= 1 / 60; }
```

- Call `horde_set_cost` whenever a wall is built or destroyed. The field is rebuilt at most twice a second.
- To remove dead agents, loop **backwards** and use `array_delete`.

## Costs are design tools

| Cell | Cost | Effect |
|---|---|---|
| Rock, water | 0 | never entered |
| Road | 1 | preferred |
| Grass, mud | 2–6 | used when it is clearly shorter |
| Breakable wall | 30–200 | walked around if a way exists, otherwise the weakest spot is attacked |

Set breakable walls with `horde_set_wall`. Agents stop in front of one and report its cell in `agent.wall`
(-1 otherwise); damage that wall, and call `horde_set_cost` when it falls. Raise the cost with the wall's health,
and enemies choose the weakest section on their own.

For enemy types with different tastes, build one field per type, not per enemy.

## Traps

1. **What the player looks at must not change the outcome.** It is tempting to simulate off-screen fights at a
   lower rate or without separation. Crowds then hit harder or softer depending on the camera, and balance tests
   lie. Skip drawing and effects off screen, never rules.
2. **A longer time step belongs to one agent only.** If some agents run every third step with `dt * 3`, keep that
   in its own variable. Overwriting `dt` speeds up everything processed afterwards.
3. **Pushing moves agents into walls.** After adding the push, check the target cell. Drop the push first and the
   step second, and give agents that are already inside a wall a way out. The script does all three.
4. **Diagonal steps cut corners** unless both straight neighbours are free as well.
5. **Separate the dice.** Effects that call `random()` change the sequence gameplay sees. Use an own generator for
   gameplay if results must be repeatable from a seed.
6. **Draw events draw.** Advancing animation, rolling dice or playing sound there ties the game to the frame rate.
7. **Test with a full crowd**, a completely closed map and a goal that disappears.

## When it is still slow

Profile first (`gm-performance`). Then, in order: copy the values the inner loop needs into plain arrays instead of
reading structs; recalculate separation in turns (`HORDE_THINK`); cap the neighbours looked at
(`HORDE_NEIGHBOURS`); reuse arrays instead of creating them each step; reject by `abs(dx)` before calling `sqrt`.
After each change, check that the same seed still gives the same result.
