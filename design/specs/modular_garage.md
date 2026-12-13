# Modular garage

Status: **as built** (task `modular-garage`). A **visual experiment only**, not a decided game feature: no `sim/`, no `data/`
changes, no gameplay, shop or balance. It shows what unrestricted hull / turret / gun mixing of the existing models looks like
(an idea for arcade progression; if David wants it as a feature it needs a design and an ADR of its own).

The playable follow-up, the **modular progression playground (Phase A)**, is described [below](#phase-a-modular-progression-playground-as-built);
its design is the [modular progression spec](modular_progression.md) ([ADR 0064](../decisions/0064-modular-progression-playground.md)). The free-mix scene on this page stays as it is and
opens from the playground ("Free mix (old demo)").

## Scene and launch

`res://game/garage/garage.tscn` (script `game/garage/garage.gd`, `GarageScene`; the model assembly is `game/garage/garage_builder.gd`,
`GarageBuilder`). It boots on its own, independent of the match / sim.

```bash
tools/play.sh res://game/garage/garage.tscn            # fullscreen on the real desktop
tools/play.sh --windowed res://game/garage/garage.tscn
tools/shot.sh res://game/garage/garage.tscn 30 /tmp/opencode/garage.png -- --garage=light,heavy,heavy --garage-faction=allies --garage-spin=off
```

## Slots and mounting

Only the base `assets/models/tanks/<id>.glb` scenes are used (never `_variants.glb`). Their node contract (`Hull` > `Turret` >
`Gun` > `Muzzle`, `TrackL`, `TrackR`, `WheelsL`, `WheelsR`) is in [art_style.md](art_style.md). All parts keep their real scale.

| Slot | Comes from the source tank's | Mounted at |
|------|------------------------------|------------|
| Hull | `Hull` mesh with its tracks, wheels and every other hull child except the turret | the origin (hull centre on the ground) |
| Turret | `Turret` mesh (not its gun) | the **hull tank's own** `Turret` node transform (local to its `Hull`) |
| Gun | `Gun` mesh with its `Muzzle` | the **turret tank's own** `Gun` node transform (local to its `Turret`) |

The hull model's own turret and the turret model's own gun are removed, so there is always exactly one of each. Every one of the
27 combinations per faction is allowed, independently and live; no restriction, no auto-replacement, no warning. A Pz II turret
on a Tiger hull is tiny (the joke). Nothing is checked for fit: guns can clip into turrets or hulls.

## Options

One shared option per role, on both sides (the label is the Axis tank's role and tier, read from `data/tanks/`; the name of the
source tank shown underneath, "from <name>", follows the faction):

| Option | Axis | Allies |
|--------|------|--------|
| Light · Tier 0 | `pz2` | `stuart` |
| Medium · Tier 2 | `pz4h` | `m4_75` |
| Heavy · Tier 3 | `tiger1` | `pershing` |

The pairing by role is code (`GarageScene.FACTIONS`); the name, role and tier shown are read from the tank data (`DataDB`).
The faction toggle swaps every slot to its same-role counterpart and keeps the selected options (Axis Tiger hull + Pz II turret +
Pz II gun <-> Allies Pershing hull + Stuart turret + Stuart gun); it is cosmetic (the models' own paint).
**Default:** Axis, Heavy hull + Light turret + Light gun. All six models have separable `Turret` / `Gun` nodes, so no stand-ins
were needed.

## Controls

| Input | Action |
|-------|--------|
| 1 / 2 / 3 | hull light / medium / heavy |
| Q / W / E | turret light / medium / heavy |
| A / S / D | gun light / medium / heavy |
| F | faction Axis <-> Allies |
| R | reset to the default |
| Space | auto-rotate (turntable, on at start) |
| left mouse drag | rotate (sideways) and tilt (up / down, clamped) |
| wheel | zoom (clamped) |
| Esc | quit |

The panel on the left (title, faction, HULL / TURRET / GUN rows of three buttons, Reset, Auto-rotate, a one-line readout, a key
hint) uses a 22 px font and containers, so it scales with the project's stretch settings (checked at 1920x1080; 3440x1440
scales 1.33x). The tank is centred in the part of the screen right of the panel.

Screenshot arguments (after `--`): `--garage=<hull>,<turret>,<gun>` (each a role `light|medium|heavy` or a tank id of the six;
an id also sets the faction), `--garage-faction=axis|allies`, `--garage-yaw=<degrees>`, `--garage-spin=off`.

## Tests

`tests/unit/test_modular_garage.gd`: default mix; all 27 combinations on both factions (the hull / turret / gun meshes are the
source models' own meshes, one turret and one gun, muzzle and tracks present); the mount transforms; faction toggle keeps the
roles; reset; no-op selections; shared labels and equal role / tier across the factions.

## Limitations

- Not wired into the main menu; launched by path only.
- The turret keeps the pivot of the hull model, so a tall turret on a low hull (or the reverse) can float or sink slightly.
- No collision / fit checks, no camouflage / variant parts (`_variants.glb`), no team plate, no motion or firing.

## Phase A: modular progression playground (as built)

Task `modular-playground` (2026-12-13). A standalone, playable garage for the modular progression idea: five independently tiered
slots, capacity, gold, ownership, pending vs equipped, saves. **Not in the match**: no match, shop, bot or combat change; the stats
are abstract arcade numbers (no calibres, armour or weapon figures) and are not used by any fight. No balance work: every number is a
first guess marked `estimated`.

### Launch

```bash
tools/play.sh res://game/garage/playground.tscn             # fullscreen on the real desktop
tools/play.sh --windowed res://game/garage/playground.tscn
tools/shot.sh res://game/garage/playground.tscn 30 /tmp/opencode/pg.png -- --pg-mode=demo --pg-build=hull:heavy:3,gun:medium:1 --pg-spin=off
```

Arguments after `--`: `--pg-faction=axis|allies`, `--pg-mode=sandbox|demo`,
`--pg-build=hull:<family>:<tier>,turret:..,gun:..,engine:standard:<t>,radio:standard:<t>,casemate:0|1` (any subset; sets the pending
build), `--pg-apply`, `--pg-spin=off`, `--pg-yaw=<deg>`.

### Files

| What | Where |
|------|-------|
| Rules (pure, deterministic, `RefCounted`) | `sim/garage/modular_playground.gd` (`ModularPlayground`) |
| Numbers | `data/garage/playground.json` (own loader, not `DataDB`; schema in [data/README](../../data/README.md#garageplaygroundjson-modular-playground); checked by `tools/validate_data.sh`) |
| Scene (renders and forwards clicks only) | `game/garage/playground.tscn`, `game/garage/playground.gd` (`ModularPlaygroundScene`) |
| Model per faction / family / tier, stand-in flags, casemate proxy look | `data/view/garage_playground.json` |
| Casemate proxy mount | `GarageBuilder.build_casemate` (additive in `game/garage/garage_builder.gd`) |
| Tests | `tests/sim/test_modular_playground.gd` (rules, on the frozen copy `tests/fixtures/garage/playground.json`), `tests/unit/test_modular_playground_scene.gd` (scene) |

### Rules as built

- **Slots**: hull, turret, gun (families light / medium / heavy), engine, radio (one family `standard` each; engine and gun / radio
  are provisional placeholders). Tiers T0-T5 per family. T0 of every family is the free starter, owned from the start.
- **Capacity (CP)**: the hull provides CP, rising with tier, more for heavier families; turret, gun, engine and radio cost CP.
  Over capacity is a reason on the pending build, not a block, so a swap at capacity can edit several slots and apply them at once.
- **Stats**: protection = 0.65 x hull + 0.35 x turret (or casemate) (`rules.protection_weights`); HP = hull + turret / casemate
  (additive); mobility = hull mobility (falls with tier, steepest for heavy) + engine bonus; vision and turn from the turret /
  casemate; firepower from the gun, utility from the radio.
- **Light turret forbids a heavy gun** (`rules.incompatible`): the heavy gun family is greyed out with the reason while a light
  turret is pending, and the light turret is greyed out while a heavy gun is pending; nothing is replaced or bought automatically.
- **Casemate**: an integrated casemate is a toggle on the turret slot, only on medium / heavy hulls; its family and tier follow the
  hull automatically; it costs no gold and fewer CP than the matching turret (never 0). Owned turrets stay owned; while the casemate
  is on, an unowned pending turret is not bought (on apply the equipped turret entry falls back to the highest owned tier of that
  family, so switching the casemate off later never equips an unpaid turret). Orchestrator choice; see open points.
- **Ownership and gold**: buying tier t when tier m is the highest owned costs the prices of m+1..t together (cumulative) and grants
  all of them; lower tiers stay owned, re-equipping an owned tier is free, nothing is ever sold automatically.
- **Modes**: *Sandbox* (everything owned, free) and *Demo budget* (`rules.demo_budget` = 3000 gold, only T0 owned). Each mode keeps
  its own state; switching modes loses nothing. *Reset* resets the current mode.
- **Pending vs equipped**: every click edits the pending build, previewed live on the model and in the stat compare
  (equipped -> pending, coloured deltas). *Apply* is atomic: it validates the whole pending build incl. gold, then buys every
  unowned part and equips it, or changes nothing. Its label says exactly what happens ("Apply (free)", "Apply & buy: N gold");
  when invalid it is disabled with the reasons as text. *Revert* resets pending to equipped.
- **Saves**: *Save build* stores the pending build under a typed name or "Build N" (session counter); *Recall* loads it into
  pending (no purchase until Apply); *Delete*. Session only, shared by both modes.
- **Faction** Axis / Allies is cosmetic only (models and paint); it is not part of the build or the sim.

### Screen

Left panel: the five slots (family buttons, T0-T5 buttons showing equipped / pending / owned / free / cumulative price / blocked, a
visible reason line under the slot, the casemate toggle on the turret row; engine / radio say "no visual part"). Right panel: mode,
gold, CP bar (pending and equipped, red when over), stat compare, reasons, purchase summary, Apply / Revert / Reset, saves (the
panel scrolls on 1080p). Top bar: faction, auto-spin, "Free mix (old demo)". Centre: the turntable model of the pending build, fitted
to the free middle area; a caption names hull / turret / gun models and marks stand-ins. Keys: F faction, Space spin, Enter apply,
Backspace revert, Esc quit; drag rotates / tilts, wheel zooms. Checked at 1920x1080 and 3440x1440.

### Models and stand-ins

Only existing base models (no new models, never `_variants.glb`, `pz4g` instead of `pz4h`). Hull, turret and gun each use the model
of their own family and tier; `*` = stand-in, labelled "(stand-in)" in the slot row and the caption:

| Faction | Family | T0 | T1 | T2 | T3 | T4 | T5 |
|---------|--------|----|----|----|----|----|----|
| Axis | light | pz2 | pz2* | luchs | luchs* | luchs* | luchs* |
| Axis | medium | pz3* | pz3 | pz4g | panther | panther* | panther* |
| Axis | heavy | tiger1* | tiger1* | tiger1* | tiger1 | tiger1* | tiger1* |
| Allies | light | stuart | stuart* | m24 | m24* | m24* | m24* |
| Allies | medium | crusader* | crusader | m4_75 | comet | comet* | comet* |
| Allies | heavy | matilda2* | matilda2 | churchill | pershing | pershing* | pershing* |

**Casemate proxy**: no casemate model exists per hull (the StuG III's casemate is part of its hull mesh), so the casemate is the hull
without its turret plus a flat-coloured sloped wedge sized from the hull's turret footprint with the gun out of its front, labelled
"Casemate: proxy, no casemate model" (look values in `data/view/garage_playground.json` > `casemate`).

### Limitations and open points

- Tiers T4-T5 and most T0 / T1 slots are stand-ins; the model only changes when the stand-in model changes.
- The casemate proxy is crude (tall on Allied hulls). Engine and radio have no visual part.
- Gun, engine and radio are provisional placeholders (no family design); no combat meaning of any stat.
- Open for the architect / David: whether the casemate's turret fallback on apply (above) is the wanted rule.
