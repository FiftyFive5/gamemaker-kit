---
name: gm-autotest
description: >
  This skill should be used to run a GameMaker game automatically and see the result: "test the game yourself",
  "run the game and take a screenshot", "does it compile", "build from the command line", "Igor", "smoke test",
  "automated tests for my GameMaker game", "check that this did not break anything", "measure the FPS",
  "compare performance before and after", or after a larger GML change on a machine that has GameMaker installed.
metadata:
  version: "0.1.0"
---

# Let the game test itself

`gm.py test` builds a copy of the project with GameMaker's own command-line builder, plays a scripted scenario
in it and brings back a log, pass/fail results and screenshots. Use it to find compile errors and crashes
before the user has to, and look at the screenshots yourself.

Requirements: Windows or macOS, GameMaker installed and signed in once, and at least one script asset in the
project (it is the template for the test scripts). It opens a real game window, so **ask before the first run**
on the user's machine. `--build-only` opens nothing and is safe to use as a compile check.

## Write a scenario

Scenarios are `.gml` files in a `tests/` folder next to the `.yyp`. GameMaker ignores that folder, so nothing
ends up in the released game.

```gml
// tests/smoke.gml
gmtest_scenario("smoke", function() {
    gmtest_until(function() { return instance_exists(obj_player); }, 300, "player appears");
    gmtest_shot("start");
    gmtest_do(function() { global.test_x = obj_player.x; });
    gmtest_hold(vk_right, 30);
    gmtest_check(function() { return obj_player.x > global.test_x; }, "player walks right");
    gmtest_shot("walked");
});
```

| Step | Does |
|---|---|
| `gmtest_wait(frames)` | nothing for a while |
| `gmtest_do(fn, [label])` | runs code once: jump to a room, give money, open a menu |
| `gmtest_until(fn, timeout, label)` | waits until `fn` returns true; fails after `timeout` frames |
| `gmtest_check(fn, label)` | records a pass or a failure and carries on |
| `gmtest_shot(name)` | saves the screen, GUI included |
| `gmtest_tap(key)` / `gmtest_hold(key, frames)` | presses a keyboard key |
| `gmtest_fps_start()` / `gmtest_fps_stop(label)` | logs average, worst 1% and minimum `fps_real` |
| `gmtest_log(text)` | writes to the log; call it inside `gmtest_do` |

The functions passed in are **not** bound to an instance and cannot see local variables from outside. Reach
objects with `with (obj_x)` or `obj_x.variable`, and keep test values in `global.`.

## Run it

```bash
python3 gm.py test <project> --build-only                  # compile check
python3 gm.py test <project>                               # scenario "smoke"
python3 gm.py test <project> --scenario smoke,shop,boss    # several, one build
python3 gm.py test <project> --run-only --scenario boss    # reuse the last build
python3 gm.py test <project> --rev HEAD                    # a git revision instead of the files on disk
```

Exit code 0 means every scenario passed. Copy, build cache and results stay in `~/.gmtest/<project>/` and are
overwritten by the next run; `--out DIR` puts the results somewhere else.

What it protects:
- The project itself is only read. The test module is added to the copy.
- The game runs in its own save area, and every scenario starts like a fresh install. The module closes the game
  if it finds itself anywhere else. The runner also compares the real save files before and after.
- A crash is written to the log instead of opening a dialog. A frozen game is closed after `--stall` seconds, and
  only the process the runner started is ever closed.

## Working method

1. Start with one smoke scenario that reaches real gameplay. It catches more than ten clever ones. A successful
   build proves little: endless recursion and unset variables only show when the code runs.
2. Drive the game through its own functions (`shop_buy("sword")`) rather than simulated clicks. Never use
   `window_mouse_set`: it moves the user's real cursor.
3. **Open every screenshot.** A scenario can pass while the screen is black.
4. Test the losing path too. Game over, empty lists and destroyed targets are where crashes hide.
5. For a bug, write the scenario that shows it first, then fix it.
6. Fix the random seed (`random_set_seed(7)`) in scenarios that compare numbers.
7. For performance, compare the same scenario on the same machine before and after, and report both. The default
   is a VM build; use `--yyc` for release numbers.

If a run fails before the scenario starts, or to record a trailer with this setup, read
`references/builds-and-recording.md`.
