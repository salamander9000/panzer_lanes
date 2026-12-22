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
on a Tiger hull is tiny (the joke). Since 2026-12-15 parts are fitted by mesh contact so nothing floats
([Visual joins](#visual-joins-garagefit-2026-12-15)); guns can still clip into turrets or hulls.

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
- The turret keeps the pivot of the hull model, so a tall turret on a low hull (or the reverse) can sink slightly (floating is
  fixed since 2026-12-15, [Visual joins](#visual-joins-garagefit-2026-12-15)).
- No collision checks, no camouflage / variant parts (`_variants.glb`), no team plate, no motion or firing.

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
| Art per faction / slot / family / tier (starter, hull, turret, gun, casemate; variant part names, labels), Allied olive list, casemate proxy look | `data/view/garage_playground.json` |
| Art resolver (entries, assembly, Allied olive override, caption) | `game/garage/garage_art.gd` (`GarageArt`) |
| Part mounting (base and `_variants.glb` parts), casemate proxy | `GarageBuilder.build_parts` / `build_casemate_parts` (additive in `game/garage/garage_builder.gd`; the old `build` / `build_casemate` stay for the free-mix demo) |
| Allied olive albedo atlases (garage only) | `assets/textures/tanks/<id>/<id>_albedo_olive.png` (churchill, comet, crusader, matilda2), script `assets/source/textures/garage_allied_olive.py` |
| Tests | `tests/sim/test_modular_playground.gd` (rules, on the frozen copy `tests/fixtures/garage/playground.json`), `tests/unit/test_modular_playground_scene.gd` (scene), `tests/unit/test_garage_art.gd` (art resolver) |

### Rules as built

- **Slots**: hull, turret, gun (families light / medium / heavy, plus autocannon / howitzer: see the follow-up), engine, radio (one family `standard` each; engine and gun / radio
  are provisional placeholders). Tiers T0-T5. **Since 2026-12-14 (ADR 0065) T0 is one shared starter per slot** (the light family's T0;
  the other families start at T1): see [Single starter and live component art](#single-starter-and-live-component-art-2026-12-14).
- **Capacity (CP)**: the hull provides CP, rising with tier, more for heavier families; turret, gun, engine and radio cost CP.
  Over capacity is a reason on the pending build, not a block, so a swap at capacity can edit several slots and apply them at once.
- **Stats**: protection = 0.65 x hull + 0.35 x turret (or casemate) (`rules.protection_weights`); HP = hull + turret / casemate
  (additive); mobility = hull mobility (falls with tier, steepest for heavy) + engine bonus; vision and turn from the turret /
  casemate; firepower from the gun, utility from the radio.
- **Compatibility** (`rules.incompatible`, a deny-list of mount / gun pairs; follow-up below): e.g. a light turret cannot carry a
  heavy gun. A blocked family is greyed out with the reason while the other part is pending, in both directions; nothing is replaced
  or bought automatically.
- **Casemate**: an integrated casemate is a toggle on the turret slot, only on medium / heavy hulls; its family and tier follow the
  hull automatically; it costs no gold and fewer CP than the matching turret (never 0). Owned turrets stay owned; while the casemate
  is on, an unowned pending turret is not bought (on apply the equipped turret entry falls back to the highest owned tier of that
  family, so switching the casemate off later never equips an unpaid turret). Orchestrator choice; see open points.
- **Ownership and gold**: buying tier t when tier m is the highest owned costs the prices of m+1..t together (cumulative) and grants
  all of them; lower tiers stay owned, re-equipping an owned tier is free, nothing is ever sold automatically.
- **Modes**: *Sandbox* (everything owned, free) and *Demo budget* (`rules.demo_budget` = 3000 gold, only the starters owned). Each mode keeps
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

*Superseded on 2026-12-14 by [live component art](#single-starter-and-live-component-art-2026-12-14); kept as the Phase A history.*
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

### Gun families (follow-up, 2026-12-14)

Task `garage-families`. David liked Phase A and wanted more gun options: **howitzers** and **autocannons**; each turret gets its own use.
Garage preview only: no match, shop, bot, combat or `DataDB` change. Both are fictional arcade families, independent of the other
three, T0-T5 each, with the same per-tier keys (`price`, `cp`, `firepower`; first guesses, `estimated`, no calibres / mm / rates of
fire anywhere in data or UI). T0 of each was a free owned starter (replaced on 2026-12-14 by the one shared starter); ownership, cumulative tier pricing, free lower-tier re-equip and
"nothing is ever sold" apply to each family on its own.

| Gun family | `desc` (data, shown in the UI) | cp / price (first guess) |
|------------|---------------------------------|---------------------------|
| light | Quick, light shots | as before |
| medium | All-rounder | as before |
| heavy | Hard hits, slow reload | as before |
| autocannon | Rapid bursts, low damage per hit | cp 3..10 (between the light and the medium gun), price like the medium gun |
| howitzer | Slow arcing shells with splash | cp 7..20 (about the heavy gun's +1), price a little above the heavy gun |

Every hull / turret / gun / engine / radio family also has a `desc` (turrets: light "Fast traverse; only mount for autocannons", medium
"Flexible: carries light, medium or heavy guns, less CP than heavy", heavy "Toughest; carries heavy guns and howitzers"). The single
`firepower` stat cannot express rate of fire or splash, so those live in the `desc` only.

**Compatibility (experimental, data-driven: `rules.incompatible`)**: which gun a mount carries. The mount is the turret family, or
`casemate` when the casemate is on (then the kept turret family does not decide).

| Mount \ gun | light | medium | heavy | autocannon | howitzer |
|-------------|-------|--------|-------|------------|----------|
| light turret | yes | yes | no | **yes** | no |
| medium turret | yes | yes | yes | no | no |
| heavy turret | yes | yes | yes | no | **yes** |
| casemate (medium / heavy hull) | yes | yes | yes | no | **yes** |

So the autocannon is the light turret's exclusive gun; the howitzer wants a heavy turret or a casemate; the medium turret's reason to
exist is heavy-gun access for less CP than the heavy turret (its CP is below the heavy turret's at every tier, data unchanged).
Each denied pair has its own reason text and two hints in the data (`fix_gun`: what to change on the gun side, e.g. "Pick a light turret
first"; `fix_mount`: "Switch the gun first"). `ModularPlayground.gun_allowed(mount, gun)` / `mount_kind(build)` expose the table.

**UI behaviour**: blocked choices are greyed out with a visible reason and a hint **before** anything is bought, in both directions, and
nothing is ever replaced, re-equipped or bought automatically:

- gun families blocked by the pending mount (light turret: heavy, howitzer; medium: autocannon, howitzer; heavy: autocannon; casemate on: autocannon);
- turret families blocked by the pending gun (autocannon: medium, heavy; howitzer: light, medium; heavy gun: light), and the casemate
  toggle blocked on with an autocannon pending, or blocked **off** with a howitzer pending when the kept turret is not heavy
  ("Casemate cannot be turned off: ... Switch the gun first");
- there is always a path between two valid builds by single clicks, via an intermediate gun if needed (tested by a reachability
  search over turret x gun x casemate); a build that cannot be reached by clicks (a recalled save, a hull change under a casemate:
  the light hull button is blocked while the casemate is on, as before) shows its reasons in the slot notes, the build check and the
  Apply note and cannot be applied; recall buys nothing.
- every slot has a **desc line** and a **cost line** under it for the pending part: equipped / free (sandbox) / owned / gold to buy and
  whether it is affordable (gold left) or NOT ENOUGH, its CP and the change against the equipped part, and whether the whole build
  then fits the capacity (`build 12/14 CP fits` / `OVER capacity`), plus `BLOCKED: reason` for a blocked option. While the mouse
  rests on a family or tier button the cost line describes that option instead (and so does its tooltip); `slot_desc`, `slot_cost`,
  `hover_option`, `clear_hover` are the scene's API for it. Apply stays atomic: disabled with the reasons when invalid, unaffordable or
  over capacity.
- **Layout**: the gun slot has five family choices: three on the title row for hull and turret, but the gun's five wrap into two rows
  of three (Light Medium Heavy / Autocannon Howitzer) under the "GUN" title, 18 px labels, no clipping at 1920x1080 and 3440x1440. At
  1080p the left panel now scrolls to reach engine / radio (3440x1440 shows everything).

Stand-in models (new rows of the table above; all `stand_in`, labelled "(stand-in)"; the gun mesh of a base model is mounted on the
chosen turret, no new models):

| Faction | Family | T0-T2 | T3-T5 |
|---------|--------|-------|-------|
| Axis | autocannon | pz2* | luchs* |
| Axis | howitzer | wespe* | wespe* |
| Allies | autocannon | stuart* | stuart* |
| Allies | howitzer | m7_priest* | m7_priest* |

Tests: `tests/sim/test_modular_playground.gd` (mount x gun table in both blocking directions, reasons / hints, casemate + howitzer,
casemate off blocked, hull change under a casemate, click reachability, independent ownership and cost, no accidental purchase, saves
with the new families, data checks and validator rejections) and `tests/unit/test_modular_playground_scene.gd` (five buttons inside
the panel in two rows, descs, blocked buttons and their reasons, cost lines, recall of an incompatible build, stand-ins per faction).

### Single starter and live component art (2026-12-14)

Task `garage-art-live`, on [ADR 0065](../decisions/0065-modular-visual-progression.md) and the art proposals
([hulls](../proposals/modular_hulls.md), [turrets](../proposals/modular_turrets.md), [weapons](../proposals/modular_weapon_art.md),
[casemates](../proposals/modular_casemates.md)). Garage only: match, shop, bots, `DataDB` and the free-mix demo are unchanged.

**One starter per slot (rules, `sim/garage/modular_playground.gd`).** `rules.starter_family` (`light` for hull, turret and gun) is
the only family with a T0; that T0 is the slot's shared starter (Panzer II / Stuart look). Every other hull / turret / gun family and
both casemate families have T0 `null` and branch at T1; engine and radio keep their single family. Consequences:

- `(non-starter family, 0)` is not a part: hard reason `no_tier0` ("Medium hull starts at T1; T0 is the shared starter",
  `missing_part_text`), `option_status` blocked, never priced. No free T0 swap between families.
- Ownership stays "highest owned tier per family"; for a family without a T0, 0 means nothing owned. Buying family F up to t costs
  F's tiers m+1..t (from nothing: T1..t) and grants them; the starter is never lost; re-equipping it is free; slots are independent
  (a medium hull T1 costs its T1 only and keeps the starter turret and gun). Demo starts with the starters (+ engine / radio T0) owned;
  sandbox owns everything. Capacity, compatibility, Apply / Revert and saves work as before; the starter turret is a light mount and
  the starter gun a light gun, so a heavy gun or a howitzer needs a medium / heavy turret first (and capacity from a bigger hull).
- Casemate apply fallback: when the turret family under a casemate has no owned tier that exists, the equipped turret falls back to
  the starter turret.
- Old saves with a non-starter T0 show the reason per slot and cannot be applied; recall buys nothing.
- Helpers for the UI (which holds no rule): `starter_family`, `has_part`, `tier_for_family` (a family button at T0 selects that
  family's T1, at T1+ keeps the tier), `family_for_tier`, `missing_part_text`.
- UI: the T0 button of every tiered slot reads "Starter" and always selects the starter; a non-starter T0 never looks free or buyable.

**Live component art (view, `GarageArt` + `data/view/garage_playground.json`; T1-T3 complete, task `garage-art-complete`; T4 complete, task `garage-t4`, [ADR 0071](../decisions/0071-garage-t4-game-design-models.md); T5 complete, task `garage-t5`, [ADR 0073](../decisions/0073-garage-t5-game-design-models.md)).** Each slot uses
its own art, independent of the others; entries name a base model or a part of `<model>_variants.glb` (`part` = the node name, `art_id` =
the December 14 audit (local `review/modular_asset_audit/scripts/labels.json`) id). `gx_*` = **garage-only game-design models**
(`assets/models/tanks/gx_*.glb`, built for the garage, not in the match, no `data/tanks` file; their names end "(game design)"; `gx_*_cm` =
a whole casemate tank, hull + superstructure in one glb): every T1-T5 entry of both factions is real art, no `stand_in` / `label` /
wedge proxy and no tier repeats another, nor is a recolour / rename / scaled copy of another tier or of the other faction's entry (different Mesh resources, and
a triangle count differing by > 10 % OR the size-normalised AABB proportions, each axis / the longest axis, by > 3 % on some axis, so a uniformly
scaled copy fails; a casemate pair needs this on its hull or its superstructure; `tests/unit/test_garage_art_complete.gd`; which tiers count as complete is the one constant
`COMPLETE_MAX_TIER` in `tests/unit/garage_tiers.gd`, now 5). No placeholder is left (0 of 136 assignments); the labelled stand-ins and the casemate wedge stay in the code
as the fallback for missing art and are tested through a synthetic placeholder tier; the art ids of T0-T4 are pinned in `tests/unit/garage_art_contract.gd`.

| Faction | Slot | Starter | Light T1-T3 | Medium T1-T3 | Heavy T1-T3 | Autocannon T1-T3 | Howitzer T1-T3 |
|---|---|---|---|---|---|---|---|
| Axis | hull | pz2 | gx_pz2_patrol, luchs, gx_ax_scout | pz3, pz4g, panther | gx_ax_heavy1, gx_ax_heavy2, tiger1 | - | - |
| Axis | turret | pz2 | pz2.T02, luchs, luchs.T02 | pz3, pz4g, panther | gx_ax_heavy1, gx_ax_heavy2, tiger1 | - | - |
| Axis | gun | pz2 | pz2.G01, pz3, luchs.G02 | pz4g.G02, pz4g, panther | stug3, tiger1, panther.G02 | gx_pz2_patrol.G_ax1, luchs, gx_pz2_patrol.G_ax3 | pz3.G01, stug3.G03, pz4g.G05 |
| Axis | casemate (hull family) | - | - | stug3, jagdpanzer_iv (`pz4g` parts), jagdpanther (`panther` parts) | gx_ax_heavy1_cm, gx_ax_heavy2_cm, gx_tiger1_cm | - | - |
| Allies | hull | stuart | gx_stuart_patrol, m24, gx_al_scout | crusader, m4_75, comet | matilda2, churchill, pershing | - | - |
| Allies | turret | stuart | gx_stuart_patrol, m24, m4_75.T02 | crusader, m4_75, comet | matilda2, churchill, pershing | - | - |
| Allies | gun | stuart | matilda2, crusader, m24 | m4_75, comet, m4_75.G01 | m4_75.G05, pershing, m4_75.G03 | stuart.G01, gx_stuart_patrol.G_al2, gx_stuart_patrol.G_al3 | crusader.G01, churchill.G02, m4_75.G04 |
| Allies | casemate (hull family) | - | - | gx_crusader_cm, gx_m4_75_cm, gx_comet_cm | gx_matilda2_cm, gx_churchill_cm, gx_pershing_cm | - | - |

T4 (task `garage-t4`, [ADR 0071](../decisions/0071-garage-t4-game-design-models.md)): ten new garage-only models, one per faction and
family plus the two casemates; the hull, turret and gun of a family come from the same model, the T4 autocannon / howitzer are `Gun_*`
parts of the light / heavy model's `_variants.glb`. Original fictional designs on approved period-inspired themes (silhouette inspiration
only); per-model notes in `design/models/gx_t4_*/README.md`.

| Faction | Light (hull, turret, gun) | Medium (hull, turret, gun) | Heavy (hull, turret, gun) | Autocannon | Howitzer | Casemate medium / heavy |
|---|---|---|---|---|---|---|
| Axis | `gx_ax_light4` "Luchs II" (compact) | `gx_ax_medium4` "Standard medium" (E 50-inspired) | `gx_ax_heavy4` "Fortress heavy" (Tiger II-inspired) | `gx_ax_light4` `Gun_gx_ac_ax4` | `gx_ax_heavy4` `Gun_gx_how_ax4` | `gx_ax_medium4_cm` (rear casemate on the E 50-style hull) / `gx_ax_heavy4_cm` (Jagdtiger-inspired) |
| Allies | `gx_al_light4` "Ranger light" (Walker Bulldog-inspired) | `gx_al_medium4` "Vanguard medium" (Centurion-inspired) | `gx_al_heavy4` "Bastion heavy" (T29-inspired) | `gx_al_light4` `Gun_gx_ac_al4` | `gx_al_heavy4` `Gun_gx_how_al4` | `gx_al_medium4_cm` / `gx_al_heavy4_cm` (fictional derivatives of those hulls) |

The Allied T4 models are baked directly in the unified olive (not in `allied_paint.ids`).

T5 (task `garage-t5`, [ADR 0073](../decisions/0073-garage-t5-game-design-models.md)): ten more garage-only models with the same split, on looks David picked next to real photos (2026-12-22). Notes per
model, sources and known leftovers: `design/models/gx_t5_*/README.md`.

| Faction | Light (hull, turret, gun) | Medium (hull, turret, gun) | Heavy (hull, turret, gun) | Autocannon | Howitzer | Casemate medium / heavy |
|---|---|---|---|---|---|---|
| Axis | `gx_ax_light5` "Falke light" | `gx_ax_medium5` "Adler medium" | `gx_ax_heavy5` "Behemoth heavy" (short second gun beside the long one) | `gx_ax_light5` `Gun_gx_ac_ax5` (long twin) | `gx_ax_heavy5` `Gun_gx_how_ax5` (short, ribbed) | `gx_ax_medium5_cm` "Adler casemate" / `gx_ax_heavy5_cm` "Behemoth casemate" |
| Allies | `gx_al_light5` "Kestrel light" | `gx_al_medium5` "Sentinel medium" | `gx_al_heavy5` "Titan heavy" | `gx_al_light5` `Gun_gx_ac_al5` (three-barrel bundle) | `gx_al_heavy5` `Gun_gx_how_al5` (long stepped sleeve) | `gx_al_medium5_cm` "Sentinel casemate" / `gx_al_heavy5_cm` "Rampart casemate" (own hull, two belts a side) |

The autocannon guns of the patrol models are the variants-glb parts `Gun_gx_ac_ax1` / `Gun_gx_ac_ax3` of `gx_pz2_patrol` and `Gun_gx_ac_al2` /
`Gun_gx_ac_al3` of `gx_stuart_patrol`. A casemate follows the hull (family + tier) and replaces hull and turret with one real model, the chosen
gun on its own mount: Axis medium T1 StuG III (the whole `stug3`), T2 Jagdpanzer IV (`pz4g` `Hull_jagdpanzer_iv` + `Turret_jagdpanzer_iv`), T3
Jagdpanther (`panther` `Hull_jagdpanther` + `Turret_jagdpanther`); every other T1-T5 casemate is its `gx_*_cm` model. The garage-only models carry no kits (`GarageKits` finds no tank data for them).

Mounting: a turret (base or variant) sits on the chosen hull's turret ring; the gun goes on the chosen turret's mount (the gun part
posed for that turret variant, else the base `Gun` node) with its own muzzle; the matched conversion superstructures keep their own
transform.

**Kits (as built, `GarageKits`, B382).** The cosmetic `Kit_*` parts (skirts, track links, front plates, stowage) are drawn like the match
draws them ([ADR 0025](../decisions/0025-model-variants-parts-glb.md)), but the garage has no hull steps, so it shows the kits the match
draws *on the shown variant of the same model*: from `data/tanks` it takes, for every tank with a model (`data/view/models.json`), the union
of the `model_parts` of its hull steps per (model, hull variant) and (model, turret variant) (the variant a step draws = its `model.hull` /
`model.turret`, else its configuration's, else the base one). A kit attaches to the garage's `Hull` / `Turret` with its glb transform only when
its extras `for` and `attach` match the shown variant of the model that node comes from (a Pz IV skirt never lands on a Tiger hull; a Pz IV
turret on a Tiger hull brings its turret skirt) and the shown hull / turret part has no `no_kit_parts` entry for it (the Jagdpanzer IV casemate has
its hull skirt, no turret skirt). Only the part the kit sits on is checked, unlike the match, which skips a kit when the hull *or* the
turret variant lists it: the garage mixes parts of different models, so a kit never depends on the part on the other node. Kit nodes carry `garage_source` (model id), `garage_art_id` and `garage_kit`, so the Allied olive pass
repaints them; a wedge proxy keeps the hull's kits, a model without a variants glb or kits changes nothing. `kits.enabled` in
`data/view/garage_playground.json` switches it off. Today: pz4g base (track links, front plates, hull skirt + turret skirt), the Jagdpanzer IV
hull skirt, pz3 hull + turret skirts, Panther / StuG III hull skirts, Luchs front plates (turret plate per turret variant), Sherman side plates (+ track links on
the M4A2 hull).

**Unified Allied olive (garage only).** For Allies, the UK models (churchill, comet, crusader, matilda2) get a duplicated body
material with `<id>_albedo_olive.png` (HSV quantile transfer onto the Sherman olive median, markings and weathering kept,
tracks untouched; stuart, m24, pershing and m7_priest already measure as the same olive, no file); the shared match materials are
never modified (tested). The Allied wedge proxy uses the olive (`allied_paint.proxy_color`).

### Visual joins (GarageFit, 2026-12-15)

Task `garage-seams` ([ADR 0066](../decisions/0066-garage-visual-joins.md), bug B383). Mixed parts are mounted at another model's
pivot, so a gun's mantlet often floated 5-16 cm in front of the turret (up to ~60 cm for the Panther gun). After mounting, every
`GarageBuilder` build (`build`, `build_parts`, `build_casemate`, `build_casemate_parts`) runs `GarageFit.fit_tank`
(`game/garage/garage_fit.gd`, view only), on the actual triangles, in this order:

1. **Turret / superstructure / wedge on the hull**: if its seat (bottom 15 cm) does not touch the hull, it drops along -Y by the
   smallest ray gap, ending 1 cm inside the deck. Never raised; a deliberately sunk ring stays.
2. **Mantlet (B383)**: if the gun's mantlet wings overhang the turret's width (measured just behind the turret face at the wings'
   height, works on open turrets), only the wings are narrowed on a duplicated mesh: x' = sign(x)(r + (|x| - r)k) beyond the barrel
   radius r, k floored at 0.5. Barrel, length, calibre and muzzle are unchanged; no part is scaled uniformly, so size contrasts stay.
3. **Gun on turret / casemate**: if its seat (the mantlet wings, else the rear 0.9 m of the barrel) does not touch, it slides back
   along its own +Z by the smallest ray gap, ending 1 cm inside (cap 0.8 m); a gun already sunk stays (recorded as `gun_buried`
   beyond 1 m, e.g. the Priest / Wespe howitzers and the Sherman 90 mm, whose rear reaches far behind their pivot). Mantlet
   measures are taken in the gun's own frame; a mount turned more than 60 deg skips narrowing (`mantlet_rotated`).

The root meta `garage_fit` records the drop, slide, mantlet k, burial and fallbacks (`mantlet_no_slice`, `gun_buried`, ...);
results and narrowed meshes are memoised per mesh / mount key (a repeat swap costs ~7 ms); `GarageFit.enabled`
switches it off (before/after renders). Shared imported meshes and materials are never modified (the Allied olive keeps working on a
narrowed gun). Tests: `tests/unit/test_garage_seams.gd` enumerates everything in the view data (`garage_seam_combos.gd`), so future
T0-T5 entries are covered: every turret on every hull, every compatible turret x gun (`rules.incompatible`), every casemate and
wedge x allowed gun, the 54 free-mix builds; contact = seat gap and whole-mesh triangle distance <= 2 cm, muzzle >= 5 cm
in front, no capped move. Evidence and the report (1148 rows on 2026-12-16 with T4: 338 turret on hull, 386 gun on turret, 370 casemate, 54 free mix):
`tools/garage_side_views.sh` (`--csv-only` headless, ~1.5 min) -> `review/garage_seams/`; `--tier=<n>` restricts the CSV and sheet to the builds with a part of that tier (the new-tier evidence: its mixed older / newer rows and casemates, ~40 s CSV-only, ~5 min with the sheet; the full CSV takes ~2.5 min). Known leftovers: B386.

### Limitations and open points

- T0-T5 are complete. The `gx_*` models are
  garage-only game-design art, not yet the match's models.
- The casemate proxy (only a fallback now) is crude (tall on Allied hulls). Engine and radio have no visual part.
- Gun, engine and radio are provisional placeholders (no family design); no combat meaning of any stat. The compatibility table of the
  gun families is experimental (David's request 2026-12-14); the autocannon / howitzer numbers are first guesses.
- Open for the architect / David: whether the casemate's turret fallback on apply (above) is the wanted rule.
