# 0009. Allies (US, UK, USSR) vs Germany, late war; asymmetry model open
- Status: Accepted (asymmetry model open; amended 2026-11-30: US/UK, era to ~1955 at tiers 4-5)
- Date: 2026-11-28
- Decided by: David
- Area: game

## Context
David leans to asymmetric sides and wants Soviets on the Allied side for heavy tanks. Open: is each team one nation
roster, can each player pick a nation, or can anyone buy any tank?

## Decision
- Sides: Allies (US, UK, USSR) vs Germany, 1943-45. No fixed theatre; maps can be Italy, the east, Normandy.
- Both sides cover every role with the same number of tiers; each has a doctrine (Germany: armour, penetration,
  slow, expensive, strong TDs, weaker call-ins; Allies: cheap, fast, better traverse, more call-ins, Soviet heavies).
- **Open until after Phase 2**: A) team = side roster (recommended), B) each player picks a nation, mixed teams,
  C) everything buyable. Rosters are data (`side -> tank ids per role and tier`), so the choice is a config switch.
- A mirror mode (same side vs itself) exists for balance tests.

## Alternatives
- Symmetric sides: easy balance, less character.

## Consequences
- Allies get more choice per role than Germany; balance by role, not tank for tank.

## Amendment (2026-11-30, David)
The tiers span the whole war, **1940-45** (tier 0: Pz II, Crusader, Stuart; tier 5: late heavies and a few
prototypes), not only 1943-45 ([ADR 0019](0019-progression-tiers-upgrades-caps.md)).

## Amendment (2026-11-30, David): US/UK, era to ~1955 at the top
Playable Allies are **US / UK** for now; the USSR may come back later as a separate nation. Tiers 0-3 are 1940-45
service vehicles; tiers 4-5 may use paper designs and early Cold War prototypes up to ~1955, labelled in the shop
([ADR 0026](0026-roster-families-configurations.md)).
