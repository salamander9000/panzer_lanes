# Pz IV G in game + new scene lighting (2026-11-30)

- Task: `pz4g-in-game` (roadmap 4.1 / 4.4 first piece, [ADR 0017](../../decisions/0017-reference-driven-tank-models.md)).
- What: the `pz4g` model replaces the greybox boxes in the duel (default German tank now), with turret yaw, gun
  recoil, track scroll, hull pitch / bob, muzzle flash at the Muzzle node, a dust trail, a charred wreck pose; the
  scene light follows the art_style recipe (sun from the west-south-west, sky ambient, AgX, SSAO). As built:
  [art_style](../../specs/art_style.md#as-built), numbers in `data/view/models.json` and `data/view/world.json` `light`.
- Shots: Claude playtester on Xvfb (software Vulkan), 1280x720.

**Look at these first:** `01_before_light.png` (main before: greybox tank, flat light) vs `02_after_light.png` (same
view after). Shots 02-04 were taken before the shadow fix round (saw-tooth shadow edges, square dust puffs); see
"Fix round" below.

| File | What |
|---|---|
| `01_before_light.png` | Before: greybox, old flat light, default zoom |
| `02_after_light.png` | After: pz4g model, new light, same view |
| `03_close.png` | Close zoom: model with blue ground + turret-roof team plate, dust trail, enemy M4 (greybox) |
| `04_far.png` | Far zoom: whole arena, HUD team markers |
| `05_wreck.png` | pz4g wreck (HUD hidden): charred, turret offset / tilted, smoke |
| `06_motion.png` | Firing: muzzle flash at the barrel tip, turret turning |
| `07_after_shadow_fix.png` | After the fix round, default zoom (coder shot, Xvfb, 1920x1080 scaled to 1280x720) |

## Findings

- Motion: turret yaw, recoil (~0.15 m, back in ~0.4 s), per-side track scroll (opposite sides on a pivot turn) and
  dust verified; hull pitch / bob not judgeable from the top-down camera. No runtime errors.
- Team identity: blue / red ground plate kept, small plate on the turret roof; far-zoom HUD markers unchanged.
- Lighting: better than before (more depth, roof / wall shadows read as height, greybox world still reads, no colour
  changes needed). Flaw: stair-stepped shadow edges (fixed in the fix round, see below).
- Turret vs hull from the top-down game camera at close / default zoom: same camo and tone, the turret separates
  mainly by the roof plate and barrel ([B036](../../BUGS.md)).
- Far zoom: the tank is ~20 px and the HUD team marker covers it, so the optional outline (`models.json` `outline`)
  stays off; tested on: a faint rim, no gain.
- Balance sanity: `tools/batch.sh duel --a pz4g --b m4_75 --runs 100 --seed 1 --start headon --level normal`:
  pz4g 53 %, m4_75 47 % (target 40-60 %).

## Fix round

- Shadows: the sun's shadow range now follows the camera distance (x 1.6, capped by `shadow_max_distance_m`), 4 PSSM
  splits placed on the visible ground, bias / blend keys in `world.json` `light`; `project.godot` directional shadow
  map 4096, soft filter quality 3. Saw-tooth gone at close and far, slight roughness at default (8192 was cleaner but
  cost ~35 fps).
- Particles: dust, muzzle smoke and bursts are soft round billboard puffs (one shared radial texture). A black disc at
  the exhaust (unemitted particles of a continuous `CPUParticles3D` drawn at the emitter) was fixed with
  `preprocess = lifetime`; checked on the real GPU. Side effect: a wreck's smoke column is full at once.

## Performance (real GPU, GTX 1080 Ti, 3440x1440, X11, `--disable-vsync`)

| | default zoom (0.5) | far zoom (1.0) |
|---|---|---|
| before (main, greybox, old light) | ~277 fps | ~282 fps |
| after, first build | ~193 fps | ~194 fps |
| after the shadow fix (4096, filter 3) | ~173 fps | ~181 fps |

Above 120 Hz with headroom (frame time ~5.8 ms). SSAO and the shadow pass are the cost.
