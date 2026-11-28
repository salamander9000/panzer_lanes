# Data conventions

All numbers of the game live here as JSON, loaded by `sim/data/data_db.gd` (`DataDB`) and checked by
`tools/validate_data.sh`. Why: [ADR 0003](../design/decisions/0003-numbers-in-data-history-then-fun.md).

## Folders (planned)

| Path | What |
|------|------|
| `rules/sim.json` | tick rate, collision, general constants |
| `rules/armour.json` | damage curve, ricochet, overmatch, caps ([tank_combat](../design/specs/tank_combat.md#damage)) |
| `tanks/<side>/<id>.json` | one tank: role, tier, side, nation, mobility, shapes, armour, gun id, module slots, price |
| `guns/<id>.json` | reload, shell speed, damage, penetration table, ammo, dispersion |
| `ai/difficulty.json`, `ai/builds.json` | bot profiles and shop builds |
| `maps/<id>.json` | obstacles, spawns, lanes, depots, HQs |
| `rosters/<side>.json` | role -> tiers -> tank ids |
| `modules.json`, `items.json`, `call_ins.json`, `waves.json`, `economy.json` | Phase 2-3 |

## Rules

- Units: metres, seconds, m/s, degrees (converted to radians on load), mm for armour and penetration.
- Every file (or entry) has `"source"`: `"historical"` (with `refs`), `"estimated"`, `"game"` (tuned for fun), or
  lists the estimated keys under `"estimated": [...]`.
- **History next to game values**: where a game value differs from history, keep the real one under `historical`:

```json
{
  "id": "pz4h",
  "name": "Panzer IV Ausf. H",
  "side": "germany", "nation": "germany", "role": "medium", "tier": 2,
  "armour": {
    "hull":   {"front": {"mm": 80, "slope_deg": 15}, "side": {"mm": 30, "slope_deg": 0}, "rear": {"mm": 20, "slope_deg": 10}, "roof_mm": 12},
    "turret": {"front": {"mm": 50, "slope_deg": 10}, "side": {"mm": 30, "slope_deg": 25}, "rear": {"mm": 30, "slope_deg": 15}, "roof_mm": 10}
  },
  "historical": {"armour": "same as game", "max_speed_kmh": 38},
  "source": "historical",
  "refs": ["<source>"],
  "estimated": ["armour.turret.rear.slope_deg"]
}
```

  (Values in this example are illustrative, not checked; the historian fills the real ones.)
- Penetration tables are keyed by **game** distance in metres; the historical table and the `range_scale` used to
  map it stay in `historical` ([tank_combat](../design/specs/tank_combat.md#data-mapping-from-history)).
- Ids: lowercase snake case, unique per folder; references by id are checked by the validator.
- No comments in JSON; explanations go in a `"note"` field or the spec.
- A historical baseline exists in hotf: `/data/hotf/data/weapons/guns.json` (pen tables by real distance vs 30 deg
  plates) and `/data/hotf/data/units/` (`armor_mm` with `slope_deg`). Copy with their refs.
