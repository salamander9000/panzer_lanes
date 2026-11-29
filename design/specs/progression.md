# Progression, economy and the match

- Status: ready for Phase 2 (roadmap 2.1-2.7); Phase 3 parts marked "later". Numbers below are first guesses for
  data (`"source": "estimated"`), not code.
- Decisions: [ADR 0007](../decisions/0007-roles-tiers-modules-inventory.md), [0009](../decisions/0009-sides-allies-vs-germany.md), [0012](../decisions/0012-match-length.md), [0016](../decisions/0016-fair-view-vision-range.md) (sight, distances), [0018](../decisions/0018-hull-down-smaller-target.md)

## Goal

A 15-20 min match vs bots that David wants to replay: push a lane behind AI waves, fight tanks at 40-70 m, earn
gold, tier up once or twice, buy a module or two and a few items, take the depot, kill the HQ. Simple to read: gold
for being where the fight is, no last-hitting, nothing to memorise.

## Match setup

- Teams of 2-4 (`MatchSetup` seats), bots fill empty seats. Phase 2 plays 2v2 and 3v3.
- **Asymmetry model for Phase 2: A** (team = side roster: Germany vs Allies), plus `mirror` mode (both teams use one
  side's roster) for balance batches. The final choice is roadmap 2.8, after David has played Phase 2
  ([ADR 0009](../decisions/0009-sides-allies-vs-germany.md)).
- Before the match each seat picks a **role** (Phase 2: medium or tank destroyer) and starts at tier 1 of that role.
- Win: destroy the enemy HQ. No timer in Phase 2 (batches report match length).

## Roles and tiers

Data: `data/rosters/<side>.json` -> per role an ordered list of tiers, each a list of tank ids (more than one = a
choice at that tier). Tier gates and prices: `data/economy.json`.

**Phase 2 content** (2 roles x 2 tiers per side; the historian checks the lines and fills the data):

| Side | Role | Tier 1 | Tier 2 |
|---|---|---|---|
| Germany | medium | Pz IV G (exists) | Panther G |
| Germany | TD | StuG III G | Jagdpanzer IV (L/70) |
| Allies | medium | M4 Sherman (75) (exists) | M4A3 (76) W |
| Allies | TD | M10 | M36 |

- Same tier on both sides is tuned to 40-60 % in duels; cross-tier is not tuned (it is what you pay for).
- Casemate TDs (StuG, Jagdpanzer IV) aim with the hull (`gun_arc_deg`); the M10 / M36 have open turrets that turn
  slowly. The roof armour of open turrets matters only from Phase 3 (call-ins).
- **Later**: scout and heavy roles, tier 3 (Tiger I, Tiger II, Panther, Jagdpanther, T-34-85, Firefly, IS-2, M26,
  SU-100, ...), Soviet and British options at a tier ([GDD roles table](../GDD.md#roles-and-tiers)).

## Gold

All values in `data/economy.json`.

- **Waves**: gold for every enemy wave unit destroyed within `wave_share_radius_m` (first guess 120 m) of you,
  split among the allied tanks in that radius. No last-hit needed.
- **Kills**: the victim's **bounty** goes to the killer; tanks that dealt damage in the last `assist_window_s` (15 s)
  share `assist_share` (50 % of the bounty, split). Bounty = `bounty_base + bounty_worth_mult * worth`, where worth
  = tank tier price + modules + items held, so killing the rich player pays for a comeback.
- **Depots**: every `depot_tick_s` each held depot pays `depot_income` to every tank of the holding team.
- **Passive**: `passive_per_s` to every tank, slowly rising with the match clock (`passive_growth_per_min`).
- **Target pacing** (prototype): an average player can afford tier 2 soon after it unlocks (~6 min) plus one module.
  Batches report the gold curve per player.

## Shop

At your HQ (inside `shop_radius_m`); held depots as shops are "later". Key B opens it (only in range); shop
commands are discrete sim commands (`buy_module`, `buy_item`, `sell_item`, `tier_up`, `switch_role`), validated by
the sim (range, gold, gates), logged like every other command.

1. **Tier up**: next tier in your role. Gated by `tier_unlock_min` (tier 2 at 6 min) and the price. You appear in
   the new tank at the HQ with full HP. Modules don't carry over and are refunded at `module_refund` (60 %).
2. **Modules** (tank-specific, `data/modules.json` + `modules` list per tank): 3 slots per tank, each module 2 levels.
   Phase 2 set, all plain stat changes:
   - **Engine**: +speed, +acceleration.
   - **Turret drive**: +traverse.
   - **Gun laying**: less dispersion and faster dispersion recovery.
   - **APCR rounds**: more penetration near, falling off faster with range (the `apcr` ammo block in the gun data;
     a toggle key switches AP / APCR).
   - Later: Schürzen, extra track links, long gun variants, HE.
3. **Inventory items** (generic, `data/items.json`, 4 slots, keys 1-4):
   - **Smoke**: a smoke area at your tank that blocks sight (a sim LOS rule) for a few seconds.
   - **Repair kit**: heals X HP over a few seconds, cancelled when you are hit.
   - **Binoculars**: +sight range while standing still, after a short delay.
   - Later: mines, AA MG, spall liner, call-ins ([call_ins](call_ins.md)).
4. **Role switch** at the HQ: pick the highest unlocked tier of another role that you can afford. Modules are
   refunded.

## Death and respawn

Respawn at your HQ after `respawn_s[tier]` (first guess 10 s at tier 1, 15 s at tier 2). You keep tank, modules,
items and gold; the killer gets the bounty. The wreck stays as an obstacle (existing rule).

## Waves

- Every `wave_interval_s` (first guess 30 s) each HQ sends a wave along each lane path.
- **Phase 2 units**, with their own data in `data/units/` and the same combat rules (armour, hit height, sight):
  - **Armoured car**: Sd.Kfz. 222 / M8 Greyhound; fast, light, small gun.
  - **Half-track**: Sd.Kfz. 251 / M3; MG only, so it hurts only other waves and open-topped vehicles.
  - **Towed AT gun**: PaK 40 / 57 mm M1, every 3rd wave. It drives as a tow, stops when an enemy is in sight, deploys
    in `deploy_s` and is then a static, low, fragile gun with a narrow arc.
- Waves grow with the clock (`wave_growth`: +1 unit every N minutes, cap).
- **Wave brain** (sim/ai, simple):
  - Follow the lane path.
  - When an enemy is in sight and in range, stop and shoot it. Priority: enemy wave units, then towers, then tanks.
  - Resume the path when nothing is in sight.
- Wave units give gold, not bounty.

## Depots and HQ

- **Depot** (one per lane per side half):
  - **Capture:** only your team's tanks within `capture_radius_m` for `capture_s`. Contested pauses it; leaving lets
    it decay. Wave units don't capture.
  - **Effects:** heals allied tanks in its radius (`depot_heal_per_s`) and pays team income.
  - **Defence:** one AT bunker, a static gun with sight and armour from data, which shoots the holder's enemies.
- **HQ**:
  - Big HP, two AT bunkers. It can only be damaged once its side's depot is lost (prototype rule, data switch
    `hq_needs_depot`, so it can be turned off).
  - Destroying it wins.
  - The shop and respawn are at the HQ.

## Map (Phase 2)

- `data/maps/lanes_01.json`: ~600 x 300 m. One **main lane** (road with hedges, houses, low walls) and one **flank
  route** (open fields, sparse cover), joining at each HQ.
- One depot per side on the main lane. HQ at each end. Lane paths as polylines.
- Spawn points and shop radius near the HQ.
- Cover spaced for 40-70 m fights; mirrored for fairness (like `duel_arena`); greybox first.

## View (game/)

- **HUD:** gold, match clock, your tier and role.
- **Shop panel (B):**
  - Tier up shows the next tank with its key numbers.
  - Modules show their level.
  - Items show the slots.
  - Greyed out with the reason: gold, gate, out of range.
- **Inventory bar:** slots 1-4 with cooldown rings.
- **Minimap:** lanes, depots (owner colour, capture progress), HQs, allies and waves; enemies only while your team
  sees them.
- **World:** capture ring and progress at depots; respawn timer; kill feed with bounty; gold pop-ups.

## Bots (match brain)

- **Lane choice:** spread by role (data).
- **Waves:** follow its lane's waves and fight what the waves meet.
- **Retreat:** to the depot or HQ to heal below `retreat_hp_frac`.
- **Shop:** buy from a build per role in `data/ai/builds.json` when at the HQ; tier up when gold and clock allow.
- **Depots:** capture or contest the nearest depot when its lane is pushed.
- **Focus:** focus the lowest-HP visible enemy in range.
- **Fairness:** the same sight, commands and shop rules as players. The duel brain stays in charge of the actual
  tank fight.

## Sim additions

- **Typed entities next to tanks:** `UnitState` for wave units, static guns (bunkers, AT guns) and HQ/depot
  buildings, in deterministic id order.
- **`MatchState` gains:** gold per seat, the clock, depots, HQs, waves, and items in effect (smoke areas).
- **New events:** `gold`, `bounty`, `capture_progress`, `captured`, `wave_spawned`, `unit_destroyed`, `bought`,
  `tier_up`, `respawn`, `hq_destroyed`, and `match_ended` (also closes B009 in [BUGS](../BUGS.md)).
- **Vision:** smoke areas block line of sight in `Vision`; binoculars change the viewer's range.

## Tests

- **Gold:** wave share split, assist window edges, bounty formula and clamps, depot ticks, passive growth.
- **Shop:** buy and refuse (gold, range, gate); tier up and refund; switch role.
- **Items:** smoke blocks LOS for its duration; the repair kit cancels when hit; binoculars range and delay.
- **Waves:** spawn on schedule and growth; follow the path; AT gun deploy; target priority.
- **Depots and HQ:**
  - capture, contest, decay;
  - heal in radius;
  - HQ immune while its depot is held, if the switch is on;
  - `match_ended` on HQ death.
- **Respawn:** timer by tier.
- **Determinism:** a whole 3v3 bot match twice gives identical event log and hash, and a different seed differs.

## Batch metrics (`tools/batch.sh match`)

- Win rate per side (and per seat in mirror mode); match length.
- Per player: gold curve and tier-up times.
- Kills by role; depot holding time.
- Snowball: gold lead at 8 min against win %.
- Wave kills per side.
- Targets: [ai_and_balance](ai_and_balance.md#balance-targets-first).

## Open

- Asymmetry model, final (roadmap 2.8).
- Tiers for 40-min matches ([QUESTIONS](../QUESTIONS.md) Q2).
- Depot shops and respawns (later).

## As built

(filled in by the implementing orchestrator)
