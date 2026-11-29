# 0007. Roles x tiers; tier up + modules + inventory; progression resets each match
- Status: Accepted (tier-up and modules superseded by 0019)
- Date: 2026-11-28
- Decided by: David
- Area: game

## Context
David: "a few distinct roles and more tiers, and you upgrade your tank and buy stuff" (Battle Tanks inspiration).

## Decision
- Four roles (scout, medium, heavy, tank destroyer; support later), each a line of tiers on both sides.
- Three gold sinks: **tier up** (next tank in your role, at the HQ), **modules** (tank-specific, e.g. long gun,
  Schürzen, engine, turret drive, APCR/HE), **inventory items** (generic, 4 slots to start: smoke, repair kit,
  binoculars, mines, call-ins, AA).
- Tiers open with the match clock (and cost gold), so nobody has a Tiger at minute 4.
- Switching role at the HQ allowed; modules partly refunded.
- Everything resets each match; no permanent stat upgrades.
- Detail: [specs/progression.md](../specs/progression.md).

## Alternatives
- Battle Tanks' free choice of any vehicle each purchase: less role identity. - One tank per match, upgraded only: less excitement.

## Consequences
- Bounty grows with tank worth (comeback). 40-min matches may need 4-5 tiers.

## Amendment (2026-11-30)
The tier-up rule (next tank in your role) and the stat modules are replaced by
[ADR 0019](0019-progression-tiers-upgrades-caps.md): start light, buy any unlocked tier, skip tiers, team caps,
real gun and armour-kit upgrades. Inventory items stay. Crew and abilities: [ADR 0021](0021-crew-levels-abilities.md).
