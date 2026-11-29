# Progression, economy and the match

- Status: ready for the tier 2 sandbox (roadmap Phase 2: tank upgrades); ready for the match loop (Phase 3) except
  the parts marked "later". Numbers below are first guesses for data (`"source": "estimated"`), not code.
- Decisions: [ADR 0019](../decisions/0019-progression-tiers-upgrades-caps.md) (tiers, upgrades, caps), [0021](../decisions/0021-crew-levels-abilities.md) (crew, abilities), [0022](../decisions/0022-support-role-builds.md) (support), [0020](../decisions/0020-ballistic-shells-heat.md) (arcing guns), [0009](../decisions/0009-sides-allies-vs-germany.md), [0012](../decisions/0012-match-length.md), [0016](../decisions/0016-fair-view-vision-range.md)
- Crew and abilities in detail: [crew_abilities](crew_abilities.md).

## Goal

A match where every few minutes there is a real decision:
- upgrade the tank you have, or save for the next tier, or skip a tier;
- which gun or armour kit;
- which crew skill;
- which role the team still needs.

It should stay easy to read: gold for being where the fight is, no last-hitting, no armour tables to memorise. A
well-upgraded tank beats a fresh tank of the next tier, but the next tier has the higher ceiling.

## Tiers

Tiers 0-5, from 1940 to 1945 (ADR 0009 amendment). Tank lists are data (`data/rosters/<side>.json`: tier -> role ->
tank ids). The historian checks and fills the grid; `?` marks suggestions.

| Tier | Germany | Allies (US / UK / USSR) |
|---|---|---|
| 0 | Pz II (light) | M3 Stuart (light), Crusader (light / cruiser) |
| 1 | Pz III (medium), Pz 38(t)? (light), Marder? (TD), Sd.Kfz. 251 Pionier? (support) | Matilda II (heavy), Cromwell? (medium), T-34-76? (medium), M5 Stuart? (light) |
| 2 | Pz IV (medium), StuG III (TD), Puma? (light), Bergepanther? (support) | M4 Sherman (medium), Churchill (heavy), M10 (TD), M32 ARV / Sherman Dozer? (support) |
| 3 | Panther (medium), Tiger I (heavy), Jagdpanzer IV? (TD) | Comet (medium), Pershing (medium / heavy), M36 Jackson (TD), M24 Chaffee? (light), T-34-85? |
| 4 | Tiger II (heavy), Jagdpanther (TD) | IS-2 (heavy), Super Pershing?, Firefly?, SU-100? |
| 5 (rare) | Jagdtiger (TD), Maus? / E-100? (prototype) | IS-3?, Tortoise?, T95? (prototype) |

- **Roles**: light/scout, medium, heavy, TD, support. Every role continues up the tiers where history allows. Gaps
  may be filled with variants or game-made versions (`"source": "game"`).
- **Unlock**: `tier_unlock_min` per tier on the match clock. First guesses for a ~40 min match: 0, 4, 9, 15, 22 and
  30 min. Prototype matches of 15-20 min stop at tier 2-3.
- **Price** per tank (`price`) rises steeply by tier; tier 5 is very expensive.

## Buying tanks

- Everyone starts in a **tier 0 light tank** (pick one of the side's tier 0 tanks).
- At the HQ shop you can buy **any tank of an unlocked tier, in any role**. Skipping tiers is allowed.
- A new tank starts **stock**:
  - its own default gun, no kit, standard engine;
  - full HP, at the HQ.
- The old tank's upgrades are refunded at `upgrade_refund` (60 %). The crew carries over ([crew_abilities](crew_abilities.md)).
- **Team composition caps** (`data/economy.json` `caps`, by team size): first guess per 5 players 1 heavy, 1 TD,
  2 medium, 1 light-or-support; tier 5 at most 1 per team; light and medium uncapped at tier 0-1. A tank over the cap
  is greyed out with the reason. Caps count tanks currently owned, including dead players waiting to respawn.

## Upgrades inside a tank

Each tank's data lists its upgrade options (`upgrades` in `data/tanks/...`). Their items live in `data/guns/` (guns),
`data/kits/` (armour kits) and `data/engines/` (engines). All are bought with gold at the HQ.

- **Guns**:
  - A **line** in order (e.g. Pz IV: 7.5 cm KwK 37 L/24 HEAT, arcing -> KwK 40 L/43 -> KwK 40 L/48), plus
    **sidegrades** where they change the style (e.g. M4: 75 mm M3 -> 76 mm M1, or the 105 mm M4 howitzer with
    HEAT, arcing).
  - Owned guns can be swapped at the HQ for free.
  - Guns may be invented for balance (`"source": "game"`); the model builder makes the barrel.
- **Armour kit**, one slot, pick **front** or **side**:
  - front: bolted plates, spare track links, sandbags; adds mm to the front faces;
  - side: Schürzen, side plates; adds mm to the side faces, and later more vs HE/HEAT.
  - Each adds weight: -speed / -acceleration (data). Swap at the HQ (the other kit is refunded).
- **Engine**: one or two levels: +speed, +acceleration, a small +turn rate.
- **Visible on the model**: the gun barrel, the kit parts (Schürzen, plates, sandbags), and engine deck changes
  where they exist ([art_style](art_style.md)).
- **Elite vs next tier** (batch targets):
  - **elite tier N vs stock tier N+1**: 55-65 % for the elite tank;
  - **elite tier N+1 vs elite tier N**: >= 70 %;
  - **stock vs elite of the same tank**: >= 75 % for elite.

## Gold

All values in `data/economy.json`.

- **Waves**: gold for every enemy wave unit destroyed within `wave_share_radius_m` (120 m) of you, split among the
  allied tanks in that radius. No last-hit needed.
- **Kills**:
  - the victim's **bounty** goes to the killer;
  - tanks that dealt damage within `assist_window_s` (15 s) share `assist_share` (50 % of the bounty).
  - Bounty = `bounty_base + bounty_worth_mult * worth`, where worth = tank price + upgrades owned.
- **Depots**: each held depot pays every tank of the holding team `depot_income` every `depot_tick_s`.
- **Passive**: `passive_per_s`, rising slowly with the clock.
- **Pacing target** (prototype, 15-20 min): tier 1 soon after it unlocks; a gun upgrade or a tier 2 tank by ~10 min.
  Batches report the gold curve per player.

## Shop

At your HQ (inside `shop_radius_m`); depot shops come later. B opens it, only in range. Shop actions are discrete sim
commands, validated by the sim (range, gold, gates, caps) and logged:
- `buy_tank`
- `buy_upgrade`
- `equip_gun`
- `equip_kit`
- `buy_item`
- `sell_item`

Shop panel tabs: **Tanks**, a tier x role grid with lock reasons; **Upgrades** for this tank (guns line and
sidegrades, kit, engine); **Items**.

## Inventory items

Generic, 4 slots, keys 1-4 (`data/items.json`):
- **Repair kit**: heals over a few seconds, cancelled when hit.
- **Binoculars**: +sight while standing still, after a short delay.
- **Mines** (later).
- **Call-ins** (later, [call_ins](call_ins.md)).

Smoke is an ability now ([crew_abilities](crew_abilities.md)).

## Support builds

Detail: [ADR 0022](../decisions/0022-support-role-builds.md).

- **Who builds**: support tanks only, from a build menu (keys 5-8, or the ability wheel). Data:
  `data/builds.json` gives cost, build time, HP, cap per player and decay.
- **What**:
  - an AT gun emplacement: a static gun with arc, sight and armour;
  - a sandbag wall: low cover;
  - tank traps: block movement only;
  - an AA emplacement (later, with call-ins).
- **Build rules**: placement on free ground in sight of the builder, not inside the enemy half's depot radius.
- **Gold**: destroying an emplacement gives gold like a wave unit.

## Death and respawn

You respawn at your HQ after `respawn_s[tier]` (first guess 8 s at tier 0, up to 25 s at tier 5). You keep tank,
upgrades, crew, items and gold. The killer gets the bounty. The wreck stays as an obstacle (existing rule).

## Waves

Every `wave_interval_s` (30 s) each HQ sends a wave along each lane path. Units live in `data/units/` and use the
same combat rules (armour, ballistics, sight):
- **Armoured car**: Sd.Kfz. 222 / M8 Greyhound.
- **Half-track**: Sd.Kfz. 251 / M3, MG only; hurts waves and open tops.
- **Towed AT gun**: PaK 40 / 57 mm M1, every 3rd wave. It drives as a tow, stops when an enemy is in sight and
  deploys in `deploy_s`.

Waves grow with the clock (`wave_growth`) and get later-war units in later tiers' time bands. The **wave brain**
(sim/ai) is simple:
- follow the lane path;
- stop and shoot when an enemy is in sight and in range;
- target priority: wave units, then emplacements, then tanks.

Waves give gold, not bounty.

## Depots and HQ

- **Depot** (one per lane per side half):
  - **Capture**: only your tanks within `capture_radius_m` for `capture_s`; contested pauses it, leaving decays it.
  - **Effects**: heals allies (`depot_heal_per_s`), pays income.
  - **Defence**: one AT bunker.
- **HQ**: big HP and two AT bunkers. It can only be damaged once its side's depot on that lane is lost (data switch
  `hq_needs_depot`). The shop and respawn are at the HQ. Destroying it wins.

## Map (Phase 3)

- `data/maps/lanes_01.json`: ~600 x 300 m.
- **Lanes**: one main lane (road, hedges, houses, low walls) and one flank route (open fields), joining at each HQ.
- **Points**: depots and HQs; lane paths as polylines; spawn and shop radius at the HQ.
- **Cover**: spaced for 40-70 m fights; heights per obstacle (ADR 0020); mirrored for fairness; greybox first.

## View (game/)

- **HUD**: gold, match clock, tier, crew level; Q/E and 1-4 with cooldowns.
- **Shop panel**: as above.
- **Minimap**: lanes, depots (owner, capture progress), HQs, allies, emplacements, waves. Enemies show only while
  your team sees them.
- **World**: capture ring, respawn timer, kill feed with bounty, gold and XP pop-ups.

## Bots (match brain)

- **Build data** (`data/ai/builds.json`): which tank to buy at which gold and tier, the upgrade order, crew skill
  picks, ability use and support builds.
- **Lanes and fights**: lane choice by role. They follow their waves and retreat to heal below `retreat_hp_frac`.
- **Depots and targets**: capture and contest depots; focus the lowest-HP visible enemy.
- **Fairness**: the same sight, commands, caps and shop rules as players. The duel brain still runs the tank
  fight; arcing guns aim through the shared ballistic helper.

## Sim additions

- **Tank composition**: `TankDef` built from base data plus equipped gun, kit, engine and crew modifiers. It is
  rebuilt at the HQ and deterministic.
- **Typed entities**: `UnitState` for waves, emplacements, bunkers and HQ / depot buildings, in deterministic id
  order.
- **`MatchState` gains**: gold, XP and level per seat, the clock, depots, HQs, waves, emplacements, smoke areas and
  statuses.
- **New events**:
  - economy: `gold`, `bounty`, `xp`, `level_up`;
  - shop: `bought`, `equipped`;
  - match: `capture_progress`, `captured`, `wave_spawned`, `unit_destroyed`, `built`, `respawn`, `hq_destroyed`,
    `match_ended` (closes B009 in [BUGS](../BUGS.md));
  - abilities: `ability_used`, `status_applied`, `status_ended`.

## Tests

- **Shop**:
  - buy, refuse (gold, range, gate, cap), skip a tier;
  - refunds; gun swap;
  - kit front vs side changes the face mm and the speed.
- **Gold**: wave share split, assist window edges, bounty formula, depot ticks, passive growth.
- **Support**: build placement rules, decay, caps.
- **Waves**: schedule and growth, path following, AT gun deploy, target priority.
- **Depots and HQ**: capture, contest, decay, heal, HQ immunity switch, `match_ended`.
- **Respawn**: timer by tier.
- **Determinism**: a whole 3v3 bot match twice gives an identical log and hash; a different seed differs.

## Batch metrics (`tools/batch.sh match`)

- **Outcome**: win rate per side (per seat in mirror mode), match length.
- **Per player**: gold and XP curves; tank buys (tier, time, skipped tiers); upgrades bought.
- **Teams**: role mix and cap hits; kills by role and tier; depot holding time.
- **Snowball**: gold lead at 8 min against the win rate.
- **Duel batches**: elite vs stock and elite N vs stock N+1 ([targets](#upgrades-inside-a-tank)).

## Open

- Asymmetry model, final ([QUESTIONS](../QUESTIONS.md) Q1).
- Depot shops and respawns (later).
- Exact unlock times after the first match batches.

## As built

(filled in by the implementing orchestrator)
