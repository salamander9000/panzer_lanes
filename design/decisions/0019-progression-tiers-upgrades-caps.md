# 0019. Progression: start light, buy any unlocked tier, upgrade inside each tank, team caps
- Status: Accepted
- Date: 2026-11-30
- Decided by: David + architect (shaping)
- Area: game
- Supersedes: the "tier up = next tank in your role" part of [ADR 0007](0007-roles-tiers-modules-inventory.md)

## Context
David (2026-11-30):
- "upgrade your tank + it would give you option to different guns"; armour (front or side) and engine upgrades.
- "better upgraded older tier is better than fresh next tier. But fresh tier has better potential."
- "all start with light and then they can select each tier what they want. Also they can skip tiers ... restrictions
  on how many they can have per tier, like only 1 heavy per 5 players, 1 TD and 2 medium."
- Tiers 0-5, tier 5 expensive and rare.

## Decision
- **Tiers 0-5**, eras from 1940 to 1945 (draft grid in [progression](../specs/progression.md#tiers)):
  - tier 0: Pz II, M3 Stuart, Crusader;
  - tier 2: Pz IV, M4, Churchill;
  - tier 3: Tiger I, Panther, Comet, Pershing, M36;
  - tiers 4-5: Tiger II, IS-2, Super Pershing, Jagdtiger, ... and late prototypes, rare and expensive.
- **Start**: everyone starts in a tier 0 light tank.
- **Buying a tank** at the HQ:
  - Any tank of an unlocked tier on your side, in any role: light/scout, medium, heavy, TD, support.
  - **Skipping tiers is allowed.** Tiers unlock with the match clock, and each tank has a price.
  - A new tank starts **stock**. Upgrades of the old tank are refunded in part. The **crew carries over**
    ([ADR 0021](0021-crew-levels-abilities.md)).
- **Team composition caps per role**, scaled by team size (data). First guess per 5 players: 1 heavy, 1 TD, 2 medium,
  1 light or support. Tier 5: at most 1 per team. The shop shows why a tank is greyed out.
- **Upgrades inside each tank** (bought with gold, per tank in data):
  - **Guns**: a line (e.g. Pz IV 7.5 cm L/24 HEAT -> L/43 -> L/48) plus sidegrades with a different style (e.g. the
    M4's 105 mm howitzer). Guns you own can be swapped at the HQ. Guns may be invented for balance (`"source":
    "game"`), since we model them ourselves.
  - **Armour kit**: pick one, front (bolted plates, track links, sandbags) or side (Schürzen, side plates). It adds
    weight, so it costs a little speed.
  - **Engine**: speed and acceleration.
- **Balance rule** (batch target): a fully upgraded ("elite") tier N tank beats a stock tier N+1 tank in most duels,
  but an elite tier N+1 clearly beats an elite tier N.
- **Asymmetry model**: team = side roster for now ([ADR 0009](0009-sides-allies-vs-germany.md), Q1 stays open).
  The light/scout role continues up the tiers.

## Alternatives
- Tier up only within your role (ADR 0007): less freedom, no skipping.
- Free stat modules: less character than real guns and kits.

## Consequences
- More tanks to model (two to four per tier and side). The models need gun and kit variants
  ([ADR 0017](0017-reference-driven-tank-models.md)).
- The shop needs caps and gates, and bots need build data for which tank to buy and which upgrades.
- Matches of ~40 min have room for 6 tiers. Prototype matches stop at tier 2-3.

## Amendment (2026-11-30, David): families and configurations
You buy a **chassis family** per tier (one family, one tier, incl. its TD / heavy / support derivatives). Its other
**configurations** (guns, conversions with their own role, model and E) are bought inside it and swapped at the HQ
for free; caps check the active configuration's role; owned earlier tanks stay usable. No playable halftracks.
Draft lineups: [ROSTER_PROPOSAL](../ROSTER_PROPOSAL.md), rules: [ADR 0026](0026-roster-families-configurations.md).
