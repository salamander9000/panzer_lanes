# 0034. Match units in the sim: waves, structures, depots, respawn
- Status: Accepted (first slice; economy and match bots build on it)
- Date: 2026-12-01
- Decided by: orchestrator (task `match-core`, roadmap 3.1 / 3.2 / 3.3)
- Area: sim, data
- Builds on: [ADR 0031](0031-map-terrain-objectives-schema.md), [ADR 0029](0029-maps-by-team-size.md), [ADR 0026](0026-roster-families-configurations.md)

## Context
Phase 3 needs AI waves, bunkers, depots, an HQ to destroy and respawn, deterministic like the tanks, without
changing the duel / sandbox (and its pinned hashes) and so that gold and match bots can plug in next.

## Decision
- **Match mode** is a setup switch (`MatchSetup.match_rules`); off = the old sim, bit for bit (new state is hashed
  only in match mode). Numbers: `data/rules/match.json` and one file per unit kind in `data/units/`.
- **One typed `UnitState`** (`sim/units/`) for wave vehicles and structures (AT bunker, pillbox, HQ) in
  `MatchState.units`, own id space, ascending ids (structures first, then wave vehicles in spawn order).
  `DepotState` holds depot owner and capture progress. Events name `unit` vs `tank`; kill events carry
  `killer_tank` / `killer_unit` so the economy can pay out.
- **Structures are their map obstacle**: an objective and the obstacle with the same id; shells stopped by that
  obstacle damage it (one flat plate per kind). A destroyed structure stays as rubble. A depot's bunker is the
  nearest same-team bunker and changes team with the depot. The HQ takes damage only while one of its side's
  depots is lost (`hq_needs_depot`); its death ends the match and freezes `Match.step`.
- **Wave vehicles are kinematic** along the lane polyline (no physics among units, nobody overtakes, tanks are pushed
  out of them). Their weapons are inline gun blocks typed by `GunDef`, fired by `sim/units/unit_fire.gd` as normal
  shells (owner -1, `owner_unit` set), so armour and damage are the tanks' code. Dead vehicles are ghosts for a few
  seconds, then removed (no wrecks). Units never hit their own team.
- **Wave brain** (`sim/ai/wave_brain.gd`) targets only what its team sees: waves > bunkers > HQ (when damageable) >
  tanks, nearest then lowest id; it thinks every 0.5 s. Units are viewers for their team's vision and fog.
- **Respawn** reuses the tank's `TankState` (same id, def, crew) at its team's spawn after `respawn_s[tier]`; the
  old wreck stays a separate `WreckState`.

## Consequences
- Gold, XP and shop read the existing events; match bots send tank commands as today.
- Both HQs dying in one tick is a draw (`MatchState.DRAW`), decided after the shell phase, so shell order never
  picks a winner.
- Later-war wave units by time band and friendly fire on units are open; see
  [progression As built](../specs/progression.md#as-built).

## Amendment (2026-12-01, David): no friendly fire
No friendly fire anywhere: shells pass through every friendly tank, wave unit and structure (they still hit
enemies, walls, houses and the ground). Closes B112. Bots no longer need an ally-in-the-line check.
