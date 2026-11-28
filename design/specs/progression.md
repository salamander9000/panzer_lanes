# Progression, economy and the match

- Status: draft (Phase 2-3; numbers are placeholders for data)
- Decisions: [ADR 0007](../decisions/0007-roles-tiers-modules-inventory.md), [0009](../decisions/0009-sides-allies-vs-germany.md), [0012](../decisions/0012-match-length.md)

## Roles and lines

Data: `data/rosters/<side>.json` -> per role an ordered list of tiers, each a list of tank ids (more than one =
choice at that tier, e.g. Allied medium tier 3: T-34-85 / M4A3E8 / Firefly).

| Role | Tier 1 | Tier 2 | Tier 3 (draft) |
|---|---|---|---|
| Germany scout | Pz II Luchs | Pz 38(t) / Puma | ? |
| Germany medium | Pz III J | Pz IV H | Panther G |
| Germany heavy | Pz IV H (armoured variant?) | Tiger I | Tiger II |
| Germany TD | StuG III G | Jagdpanzer IV | Jagdpanther |
| Allies scout | M3 Stuart | M5 / T-70 | M24 Chaffee |
| Allies medium | M4 (75) / T-34-76 | M4A3 (76) | T-34-85 / M4A3E8 / Firefly |
| Allies heavy | Churchill | KV-1 | IS-2 / M26 |
| Allies TD | M10 / SU-85 | M36 / SU-100 | SU-152 |

Phase 2 uses 2 roles x 2 tiers (medium, TD). Historian to check the lines.

## Gold

- Waves: gold for every enemy wave unit destroyed within `share_radius` of you (split among nearby allies), no
  last-hit needed.
- Kills: the tank's **bounty** to the killer; assists (damage in the last `assist_window_s`) share a part.
- Bounty = `base + worth * k`, clamped between `worth / 100` and `worth / 33` style limits (Battle Tanks model);
  worth = tank + modules + items.
- Depots: team income per held depot every `depot_tick_s`.
- Passive income per second; grows slowly with the match clock.

## Shop (at the HQ; later at held depots)

Three sinks:

1. **Tier up**: next tier in your role, gated by `tier_unlock_min` (match clock, e.g. tier 2 at 5 min, tier 3 at
   12 min in the prototype) and price. Done at the HQ; you respawn/appear in the new tank. Modules for the old tank
   are refunded at `module_refund` (e.g. 60 %) when they don't carry over.
2. **Modules** (per tank, from data): e.g. long gun (Pz IV short -> long is a tier thing, but e.g. 76 mm on the M4A3),
   Schürzen (side armour vs HE / AT rifles), engine (speed/accel), turret drive (traverse), improved optics (spotting,
   dispersion), APCR / HE ammo, extra track links (front armour bonus). 2 levels each, 3-4 slots per tank.
3. **Inventory items** (generic, 4 slots): smoke launcher, repair kit, binoculars (spotting), mines, AA MG (vs
   planes), spall liner (less damage from partial pens), call-ins (one-off), fire extinguisher (later).

Role switch at the HQ: choose a tier-1 (or the tier your clock allows) tank of another role; modules refunded.

## Death and respawn

Respawn at the HQ after `respawn_s(tier)`; you keep tank, modules, items, gold. The killer gets the bounty.

## Waves

Every `wave_interval_s` per lane: e.g. 2 armoured cars + 1 half-track; every 3rd wave a towed AT gun that stops and
deploys; later light tanks. Waves grow with the clock (`wave_growth`). Waves follow the lane path and fight what is
in range (simple brain, same combat rules, their own armour and guns in data).

## Depots and HQ

- **Depot**: capture by having only your tanks in its radius for `capture_s` (contested = paused; leaving = decays).
  Effects: heals allies in radius, team income, later shop and respawn point. Defended by one AT bunker.
- **HQ**: big HP, its own defences (AT bunkers, pillboxes); destroying it wins. Can't be damaged while its lane's
  depot is held by the defender (prototype rule, maybe).

## Map (Phase 2)

One main lane + one flank route per side; depot in the middle of each side's half; HQ at each end; greybox
buildings, walls, hedges; size ~600 x 300 m. Data: `data/maps/<id>.json` (obstacles, lane paths, depot and HQ
positions, spawn points).

## Open

- Asymmetry model A/B/C ([ADR 0009](../decisions/0009-sides-allies-vs-germany.md)).
- How many tiers for 40-min matches.
- Whether modules carry over on tier up (simpler: no, refunded).
