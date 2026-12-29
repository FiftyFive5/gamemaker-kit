---
name: pixellab-topdown
description: >
  This skill should be used when making consistent top-down pixel art with PixelLab (its MCP tools or website)
  for a game: "make a building sprite", "top-down tileset", "these sprites do not match", "the perspective is
  wrong", "it came out isometric", "generate icons", "make level 2 and 3 of this building", "keep the same
  style", or before spending PixelLab generations on a batch of assets.
metadata:
  version: "0.1.0"
---

# Consistent top-down art with PixelLab

A single good sprite is easy. Fifty that look like one game is the hard part, and most mismatches come from
camera angle, scale and missing references, not from the model. Tools and prices change: read a tool's own help
(`search_help(tool="...")`, free) before its first use, and never invent parameters.

## Before the first image

Write a one-page style note in the project and follow it every time:

- **Camera.** Pick one per kind of asset and write down the exact wording (below).
- **Scale.** How many pixels tall is a person? Derive doors, floors and vehicles from that.
  Canvas size = size wanted in the world ÷ draw scale. Never fix a wrong size by scaling the sprite.
- **Light.** One direction for everything, for example upper left.
- **Shadows.** Either the game draws ground shadows or the sprites contain them, not both.
- **Palette and outline**, taken from sprites that already look right.
- **Two or three reference sprites** per category, chosen by looking at them.

## The camera is the usual culprit

| Wanted | Wording that works |
|---|---|
| Straight down (floors, vehicles, turrets) | `seen from straight overhead, camera pointing vertically down, only the top surface is visible, no front wall, no horizon` |
| Classic RPG buildings (roof and front) | `high top-down RPG view, camera facing north, roof and front wall visible, no side walls, not isometric` |

"3/4 view" on its own drifts towards isometric. View presets are tilted, so for a truly vertical view give a
straight-down sprite as style reference as well. Quick check: a round tank on the ground should look almost
circular from above; the flatter the ellipse, the lower the camera.

## Workflow

1. Look at the existing sprites next to where the new one will stand. If one already does the job, stop.
2. Choose the tool (next table) and pass a **real sprite from the game** as reference.
3. Prompt in this order: camera, subject, materials, two to four concrete parts with their position, light,
   outline, exclusions (`transparent background, no ground, no cast shadow, no text`).
4. Generate **one**. Open it, compare it with its reference at the same scale, and place it on a screenshot of the
   game.
5. List what is wrong. Repair small faults instead of generating again.
6. Only batch the rest after that one is approved. Tell the user the cost first.

If the same prompt fails twice, do not send it a third time. Decide whether camera, reference, canvas or tool is at
fault and change only that.

| Job | Tool to try first |
|---|---|
| New building or prop | `create_image_pro` with style and reference images |
| Must match one style closely | `create_image_pro_from_style` |
| Level 2, damaged, lit version | `edit_image` on the approved level 1 |
| Object that sits on existing ground | `create_map_object` with a crop of the real map |
| Set of small icons | `create_1_direction_object` with several item descriptions in one call |
| Ground and transitions | `create_topdown_tileset`, `create_tiles_pro` |
| Roads | `create_path_tiles` |
| Replace one area | `inpaint_image` |
| Stray pixels, palette, outline | `pixelart_workbench`, `correct_pixelart`, `reduce_colors` |
| Loop from one picture | `animate_image` with the first frame as last frame |

## Prompts that keep things together

Upgrade:
```
Same building, same position, same size, same camera and same colours. Keep every existing part unchanged.
Only add: [new parts and where]. No ground, no cast shadow.
```
Damage:
```
Same object, same outline and camera, but damaged: [where]. Keep the undamaged parts identical.
```
Animation:
```
Only [part] moves: [motion]. Everything else stays completely still. Fixed camera.
```

- Generate upgrades by editing the previous level. A fresh image per level gives three different buildings.
- Words such as "simple", "clean" or "large readable shapes" remove detail. Leave them out if the game is detailed.
- Describe a reference's role when the tool allows it: `materials and outline only, do not copy its shape`.
- A reference much smaller than the canvas has little effect. Put several sprites side by side on one image.

## Accept or reject

- [ ] Same camera as its neighbours, and a person fits through the door
- [ ] Light from the agreed side; no ground patch or shadow baked in
- [ ] Clean transparent edge: no blur, half-transparent fringe or loose pixels
- [ ] Not cut off at the canvas edge
- [ ] No fake letters or extra objects
- [ ] Readable at the zoom the player really uses
- [ ] Levels and states share canvas size, origin and base
- [ ] Animation: still parts are still, and the last frame leads back to the first

Import with `gm.py new-sprite` or `import-folder`. Note the tool, job id and references of every accepted sprite,
so that a matching one can be made months later.

Generated fonts may lack characters such as ğ, ş, ı and İ. For translated games, see the sprite font recipe in
`gml-systems` → `references/display.md`. Stores may ask you to declare AI-generated art; see `steam-release`.
