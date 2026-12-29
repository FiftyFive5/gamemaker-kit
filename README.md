# gamemaker-kit

A Claude plugin for making games in GameMaker.

Made by **Arda** ([@FiftyFive5](https://github.com/FiftyFive5)), built with Claude.

AI agents write GML well enough, but they break GameMaker projects in a predictable way: they write `.yy` files
from memory. The `.yy` format is undocumented and changes between IDE releases, so a template that worked for one
version produces "project is later than this release", silently ignored events, or a project that will not open.

gamemaker-kit is built on one rule — **the project is the template**. Every new object, event, script or sprite
is cloned from an asset of the same type in your own project, and the scaffolding script refuses to write
anything it cannot reproduce in your project's exact file layout. A checker then runs automatically after every
edit.

## Install

In Claude Code:

```
/plugin marketplace add FiftyFive5/gamemaker-kit
/plugin install gamemaker-kit@gamemaker-kit
```

or in one step (Claude Code 2.1.275+):

```
/plugin install gamemaker-kit --marketplace FiftyFive5/gamemaker-kit
```

## Highlights

- **A playable game in one command** — `gm.py starter` adds a two-player (one keyboard or gamepads) top-down
  or platformer prototype with a framing camera, pause, saves, and juice you can feel on the first button press.
- **Levels as text** — draw rooms with `#`, `P`, `M`… in a script; no Room Editor needed.
- **Project map** — one HTML page with every object, sprite thumbnail, event, room, script and unused asset.
- **Automatic play-tests** — `gm.py test` builds a copy of your game, plays small scenarios in it, takes
  screenshots, measures FPS and catches crashes, without touching your project or your real saves.
- **Hordes** — flow-field pathfinding and crowd separation for hundreds of enemies, with breakable walls.
- **Rename everywhere** — folders, `.yy` references, room instances, collision events and GML in one go.
- **Aseprite import** — every animation tag becomes its own sprite with the right speed.
- **Localization** — pull on-screen text into a CSV, translate, and switch language with `lang_set("tr")`.

## What's inside

### Skills

| Skill | Use it for |
|---|---|
| `gamemaker-assets` | Creating and editing objects, events, scripts, sprites and `.yyp` registrations safely |
| `gm-starter` | One-command playable starter game, drop-in systems (input, juice, save, level, camera, fade), text levels |
| `gm-project-tools` | Project map, unused assets, rename everywhere, Aseprite/folder import, localization |
| `gml-code` | Writing and debugging GML: `with`/`other`, Create timing, event order, Draw vs Draw GUI, reading error messages |
| `gml-systems` | State machines, top-down and platformer movement, camera, save/load, audio, pause, room transitions |
| `game-feel` | Screen shake, hit stop, squash and stretch, hit flash, particles, floating text, easing |
| `local-coop-input` | Action-based input layer, shared keyboard, gamepad hot-plugging, rebinding, shared camera, split screen |
| `gm-autotest` | Play-testing the real game from the command line: scenarios, screenshots, FPS, crash logs, recording footage |
| `gm-hordes` | Hundreds of enemies: flow field, separation, breakable walls, keeping the frame rate |
| `pixellab-topdown` | Consistent top-down pixel art with PixelLab: references, one sample first, quality gate, credit budget |
| `gm-performance` | Debugger and profiler, the usual causes of lag and leaks, texture groups, YYC |
| `steam-release` | Steamworks extension setup, achievements, Valve's timeline and fees, a full pre-release checklist |

### Scripts (Python 3.8+, standard library; sprites need Pillow)

```bash
S=skills/gamemaker-assets/scripts
python3 $S/gm.py info        MyGame/
python3 $S/gm.py new-object  MyGame/ obj_enemy --events Create,Step,Draw,Collision:obj_wall --sprite spr_enemy
python3 $S/gm.py add-event   MyGame/ obj_enemy Alarm0 DrawGUI KeyPress:space
python3 $S/gm.py new-script  MyGame/ scr_helpers
python3 $S/gm.py new-sprite  MyGame/ spr_enemy_walk --sheet walk.png --frame-w 32 --frame-h 32 --origin bottom-centre
python3 $S/gm.py starter     MyGame/ --genre platformer        # then drag obj_game into the first room
python3 $S/gm.py add-system  MyGame/ input juice camera
python3 $S/gm.py map         MyGame/                           # writes MyGame/project-map.html
python3 $S/gm.py unused      MyGame/ [--remove a,b]
python3 $S/gm.py rename      MyGame/ obj_maymun obj_monkey
python3 $S/gm.py import-aseprite MyGame/ monkey.json --prefix spr_monkey
python3 $S/gm.py import-folder   MyGame/ art/ --fps 10
python3 $S/gm.py extract-strings MyGame/ --langs tr [--apply]
python3 $S/gm.py build-lang      MyGame/
python3 $S/gm.py test            MyGame/ [--scenario smoke]        # builds and plays MyGame/tests/*.gml
python3 $S/check_project.py  MyGame/
```

`gm.py` writes all files first and registers the asset in the `.yyp` last, so an interrupted run never leaves a
registered asset with missing files. Add `--dry-run` to preview.

`check_project.py` reports unparseable files, missing or mismatched files, unknown parent folders, events without
code files, unregistered asset folders, and assets whose format differs from the rest of their type.

### Hook

After Claude writes a `.yy`, `.yyp` or `.gml` file inside a GameMaker project, the checker runs automatically and
reports errors back to Claude. It is silent when the project is clean and ignores files outside GameMaker
projects. It needs `python3` on the PATH (on Windows, install Python from python.org and tick "Add to PATH").
Edits made through a remote shell instead of Claude's file tools do not trigger it; the skills tell Claude to run
the checker itself in that case.

### Agent

`gml-reviewer` reads changed GML with fresh eyes against twelve classic GameMaker traps and the project's own
conventions, and reports *Will break / Likely bug / Style* findings. It never edits files.

## Tips

- Close the project in the GameMaker IDE before letting Claude edit files, or choose **Reload** when the IDE
  notices the change. Saving from the IDE overwrites the changes on disk.
- If your project has no asset of the kind you need yet, create one empty one in the IDE first. The scripts ask
  for this rather than guess the format.
- Rooms, tilesets, fonts and sounds are best edited in the IDE.

## Compatibility

Targets GameMaker 2.3 and later (the JSON-based project format), including the 2024+ releases. Because the format
is read from your own project, it does not depend on a specific IDE version. GameMaker Studio 1.x and 2.2
projects are not supported. `gm.py test` needs an installed GameMaker runtime and a signed-in licence; it has been
run on macOS, while the Windows path is written but not yet tested. Steam facts in `steam-release` were checked in
October 2026; Valve's rules change, so the skill re-checks them when web search is available.

## Author

Created and maintained by Arda ([@FiftyFive5](https://github.com/FiftyFive5)). The tools and lessons here come from
making real GameMaker games together with Claude.

## License

MIT © 2026 Arda
