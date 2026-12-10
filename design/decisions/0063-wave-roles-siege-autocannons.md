# 0063. Wave roles: fast car, autocannon half-track, light and heavy siege; identical numbers per slot

- Status: Accepted (roster and rules David's; every number a first guess for the balancer)
- Date: 2026-12-09
- Decided by: David (chat 2026-12-09)
- Area: game
- Amends: [ADR 0034](0034-match-units-in-the-sim.md) (wave make-up), [0045](0045-short-range-is-the-game-scale-flat-penetration.md) / [0016](0016-fair-view-vision-range.md) (a second case of reach past own sight), STATUS "No new models for now" (wave units, after the play check)

## Context
David (2026-12-09): "creep waves - I do not think they are balanced at all; we need to probably add some models, maybe
do siege creep (SPG), maybe some smaller ones like motorcycle and jeep. Machineguns are not enough, they should have
autocannons, at least 20 mm, then maybe some small guns and SPG that will have splash and do additional damage to bunkers."

What the data showed: the MG half-tracks (pen 14, damage 4) cannot hurt any tank or structure; the German armoured car
(Sd.Kfz. 222: pen 26 / damage 20) is half the Allied one (M8: 48 / 40, part of B274); only the AT half-track hurts a
pillbox, so on `lanes_03` v2 waves park just outside the front pillboxes and bot matches do not end (STATUS, Maps).

## Decision
- **Wave slots have roles, and both sides use identical numbers per slot.** Only model, paint and sound differ.
- **Roster** (stand-in models first; real models only for slots that survive David's play check):

| Slot | Germany | Allies | When | Role |
|---|---|---|---|---|
| `fast` | Kübelwagen (MG 34) | Willys jeep (.50) | every wave | first to arrive, soaks structure fire, cheap gold |
| `armoured_car` | Sd.Kfz. 222 | M8 Greyhound | every wave | line unit |
| `autocannon` (replaces the MG half-track) | Sd.Kfz. 251/17 (2 cm Flak 38) | M15A1 (37 mm + twin .50) | every wave, grows with time | clears waves, chips light tanks and sides; magazine bursts |
| `at_halftrack` | Sd.Kfz. 251/22 | T48 GMC | every 3rd wave | the real threat to tanks |
| `light_siege` | Sd.Kfz. 251/9 "Stummel" (7.5 cm L/24) | M3 75 mm HMC (the T30 HMC; renamed in game, the Allied roster has a T30 heavy) | every 3rd wave, offset from the AT half-track | HE with splash, bonus vs structures |
| `heavy_siege` | Panzerwerfer 42 "Maultier" (on the `opel_blitz` model + half-track rear) | 4.5 in rocket truck (T27 "Xylophone" type, on the `gmc_cckw` model) | from minute ~8-10 | rocket salvo: wide scatter, big splash, heavy bonus vs structures, weak vs one tank |

- **Siege outranges the pillboxes, but only with someone else's vision.** Siege weapons reach ~60-65 m, their own
  sight is ~40-45 m (pillboxes shoot 50 m). A siege unit fires past its own sight only at a target its team sees (a
  tank, another wave unit); alone it must drive into the pillbox's range to see it. A pillbox stays blind beyond 50 m,
  so the defenders have to go out and kill the siege unit. This is the second case of reach past sight after the
  deployed howitzer (ADR 0051).
- **Moderate threat to tanks:** autocannons chip light tanks and sides, the AT half-track stays the danger, siege HE
  hurts a clump; a direct siege hit on a tank is weak.
- **New unit-weapon capabilities** (data keys, no numbers in code): a damage factor against structures
  (`structure_damage_mult`), HE splash on wave shells (the artillery splash path), magazine / salvo fire with per-round
  scatter, a weapon range longer than the unit's sight (team vision), target priority per role, and time bands in the
  wave `composition` (from / until match time).
- **Player SPGs stay separate:** Wespe, Hummel, Priest and Sexton are planned player tanks (IDEAS, ADR 0051), so no
  wave unit uses them. No Soviet vehicles (no Soviet tanks in the game), hence no Katyusha.
- **Order:** sim + data with stand-ins, a lane-vs-lane wave batch (`tools/batch.sh waves`, mirror check 50/50), a
  balancer pass, David's play check, then models (modeller + critic).

## Alternatives
- Historical numbers per side (20 mm vs 37 mm) balanced by hp / cost: harder to balance; David chose identical.
- Siege must come into pillbox range: weaker push; David chose outrange-with-vision.
- Grille / T19 HMC as heavy siege: one big shell, the Grille looks like the player SPGs. Katyusha: no Soviet side.
- Motorcycles in the fast slot: dropped for the jeep / Kübelwagen.

## Consequences
- Waves can push structures, which should help bot matches end on `lanes_03` v2 (re-batch after the balancer pass);
  risk of snowballing waves, measured by the wave batch before David plays.
- Truck slot stays out of the waves (ADR 0043); the truck models are reused as heavy-siege bases.
- About 8 new models after the play check (Kübelwagen, jeep, 251/17, M15A1, 251/9, M3 75 mm HMC, Maultier, rocket CCKW).

## Amendment (2026-12-10, orchestrator, as built)
- Built as decided, with stand-in models (task `wave-roles`, [as built](../specs/progression.md#wave-roles-adr-0063)).
- Balancer pass changed two first guesses (numbers in data, not a new decision): the heavy siege comes **from 7 min**
  (`from_s` 420, first one wave 10 at 8:00 with light waves) instead of ~8-10, because at 9 min it arrived after the
  light siege had already done the work; the light siege's bonus vs structures is x4 (was x3).
- `caliber_mm` may differ per side (no sim rule reads a unit gun's caliber; it only picks the shot sound).


## Amendment (2026-12-10, David: models now)
- David (2026-12-10): "create models for them, so you can tell them better apart". The eight wave units get real models
  **now**, before his play check (A57), instead of after it: the STATUS "no new models" exception now applies to these
  eight (Kübelwagen, Willys jeep, Sd.Kfz. 251/17, M15A1, Sd.Kfz. 251/9, M3 75 mm HMC, Panzerwerfer 42 "Maultier",
  4.5 in rocket CCKW). Task `wave-models`: own builder (`assets/source/units/wave2_de.py` / `wave2_us.py`), two new
  bake groups `units_de2` / `units_us2` with their super paint; the stand-in `scale` / `tint` entries go away. A slot
  David later drops keeps its model unused.
