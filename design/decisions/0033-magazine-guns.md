# 0033. Magazine guns (autocannons and MGs)
- Status: Accepted
- Date: 2026-11-30
- Decided by: David + orchestrator
- Area: sim
- Amends: [ADR 0026](0026-roster-families-configurations.md) (2026-11-30 "tiers 0-2 content round" amendment: the autocannon / MG rule it states)

## Context
The T0 / T2 light tanks fire autocannons and machine guns (Pz II and Luchs 20 mm, Stuart twin .50). A one-shot gun with a
short reload would play like a small cannon; David wants them to feel different: hold the button, a burst of fast, weak shots,
then a long wait. The sim had only "one shot per reload".

## Decision
- A gun may have `"magazine": {"rounds": int >= 2, "interval_s": > 0}`. Then `reload_s` is the **magazine reload**: the time to
  refill the whole clip after its last round. `interval_s` is below `reload_s` (validator).
- With `fire` held and the gun ready, one round goes every `interval_s` until the clip is empty; the last round starts the
  magazine reload `reload_s`, and the clip is full again when it ends.
- A part-used clip is kept: there is **no manual reload** (letting go of the trigger does not refill anything).
- `damage` and every `ammo.*.pen_mm` are **per round**. Every round is a full shot: two rng draws, dispersion bloom, its own
  prepared-shot / ambush consumption (a prepared shot goes with the next round only).
- Crew `reload_mult` scales the magazine reload, not the interval.
- Guns without `magazine` are unchanged (same event log, same state hash; the clip is hashed only for magazine guns).
- Real data (rate of fire, magazine size) goes under the gun's `historical`.

## Alternatives considered
- **A fast single-shot reload** (a 0.4 s reload): no burst, no wait; it reads as a rapid cannon and cannot be told from one.
- **Continuous fire with heat** (shoot freely until it overheats): a second resource to show and balance, and no clean place
  for crew reload skills and prepared shots. The clip is the same idea with rules the sim already has.

## Consequences
- `TankState.mag_left` (rounds left; 0 while the magazine reloads), `GunDef.mag_rounds` / `mag_interval_s`; the HUD reload
  ring shows the magazine reload and "n/N" rounds left.
- The bots hold the trigger while the usual fire gates hold and stop when they fail (aim, no pen / ricochet).
- Balance numbers (rounds, interval, damage per round, reload) are first guesses until the balance pass.

## Amendment (2026-12-01, David)
Kept as built: a partly used clip is kept and the magazine reloads only when empty ("leave it as is, fine for now").
