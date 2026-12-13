# Modular garage

Status: **as built** (task `modular-garage`). A **visual experiment only**, not a decided game feature: no `sim/`, no `data/`
changes, no gameplay, shop or balance. It shows what unrestricted hull / turret / gun mixing of the existing models looks like
(an idea for arcade progression; if David wants it as a feature it needs a design and an ADR of its own).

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
