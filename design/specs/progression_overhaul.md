# Progression overhaul: tiers by gold, tank upgrades by XP, items, ricochet chance, gun power

- Status: **step 1 built** (live data on the upgrade trees, shop tree, bots, 2026-12-03, [as built](#steps-1e-1h-tu-flip-data-flip-shop-tree-bots-loadouts-2026-12-03)); step 3 (items) built; steps 2 and 4 open. Rules decided by David 2026-12-03, [ADR 0050](../decisions/0050-progression-overhaul.md).
  **Every number in this document is a first guess that can and WILL change in balancing.** The numbers are starting
  values for `data/`; once a step is built, `data/` is the truth and the tables here are history.
- Replaces parts of: [progression](progression.md) (tier unlocks on the clock, kits / engines / gold-priced gun lines,
  refunds), [ADR 0040](../decisions/0040-stat-items-and-recipes.md) (items; kept, with the changes below),
  [crew_abilities](crew_abilities.md) (Brace only).
- Inputs: the baseline of today's data ([progression_baseline_2026-12-03](../reviews/progression_baseline_2026-12-03/README.md)),
  historian research on the real hulls and guns (summarised per step in the tables below), the code map in
  [Code touchpoints](#code-touchpoints).
- Draft numbers and the calculator: `design/proposals/tools/progression_draft_data.py` (data) and
  `progression_draft.py` (regenerates [the tables below](#draft-numbers) and David's page
  `review/progression_overhaul_2026-12-03/01_techtree.html`). Use the calculator for quick what-ifs; it is not the sim.

## Goal

Buying a new tier feels like a clear step up, but not overpowering. Inside a tier the tank grows: you start on an early
hull (and often the previous tier's gun) and unlock better hulls, guns and ammunition by fighting in that tank. Every
gun choice is a real choice (calibre, shell type or way of use), never "the same gun with 5 mm more penetration".
Gold comes mostly from fighting (waves and kills), not from waiting. Armour stays readable: a flat ricochet chance by
tank class that bigger guns reduce.

## Rules (decided)

### 1. Three layers of progression

| Layer | Paid with | Kept on a tank change | Notes |
|---|---|---|---|
| **Tier** (a new tank) | gold | the old tank stays owned (switch back for free at the HQ) | no tier timers; any tier, any role, caps as today |
| **Tank upgrades** (hull steps, guns, ammunition) | **XP earned in that tank** to unlock + a **small gold fee** to fit | they belong to that tank | linear hull line; gun line with options; ammunition per gun |
| **Items** | gold | yes, they stay with the player | 6 shared slots, recipes, caps |

- **No tier timers.** `tier_unlock_min` goes away (or all zeros); the shop gates a tank only by gold and the team caps.
  The pacing comes from prices and income ([Economy](#6-economy)).
- **Tank XP:** each owned tank (family) has its own XP. It is earned while driving that tank from the **same events and
  amounts as crew XP** (damage, kills, assists, wave kills, depot captures; `data/crew.json xp`). Crew XP, levels and
  skills stay exactly as they are (crew is a separate topic for later).
- **An upgrade** needs its XP and its gold at once, bought at the HQ (one shop action). XP is spent (it is a currency
  per tank, not a threshold). "Mainly you need to unlock it": the gold fee is small (8-40 % of the tank price per step).
- **Selling a tank** (new): at the HQ, sell an owned tank that is not the one you are in, for **60 %** of its price plus
  60 % of every gold fee paid on it. Its XP and upgrades are lost. You cannot sell your last tank. A free tier 0
  starter counts as 600 gold for its **bounty worth** (`economy.json free_tank_price`) but sells for 60 % of its fees only (else selling and
  re-buying it for 0 would print gold).
- **Bounty worth** = tank price + fees paid on that tank (+ items, as ADR 0040 says).

### 2. The upgrade tree of a tank

- **Hull steps** (2-3, linear, the first is fitted on purchase): each step sets the armour (front / side / rear / roof),
  the **HP** (90 % / 100 % / 110 % of the tank's nominal HP) and, where the real vehicle was heavier, a speed penalty.
  A step may change the model (`model.hull`) and the hit box (`shape`). Today's front / side **kits are folded into hull
  steps** (Schürzen, bolted plates, appliqué), so there is no separate front-or-side kit choice.
- **Guns:** the stock gun, then an **upgrade** (the tank's own gun, usually the next tier's) and **options** (sidegrades:
  howitzer, autocannon, high-penetration gun). Each gun is bought once and swapped at the HQ for free. **A gun step must
  change the calibre, the shell type or the way the gun is used**; two marks of the same gun are one gun (L/43 and L/48
  are both "long 7.5 cm").
- Guns that change the E ability stay **configurations** as today (ADR 0026); a gun that does not can be a plain
  entry of the configuration's gun line.
- **Ammunition:** a gun may have 1-2 unlockable special rounds (tungsten core, discarding sabot, HVAP, HEAT). Special
  rounds trade damage for penetration, so they are a choice, not a strict upgrade. The round is **chosen at the HQ**
  (no new combat key); it is the gun's loaded ammunition until changed.
- **Engines are dropped** as upgrades (speed comes from items). *Architect's extra, David may veto.*
- **History is a guide, not a cage.** Steps are tagged real / prototype / field modification / invented in the data
  (`labels` or a `source` note). Invented steps are allowed (David 2026-12-03).
- A fully upgraded tier N tank is roughly a match for a fresh tier N+1 tank; the next tier has the higher ceiling.
- The **Churchill VII** hull (152 mm) stays as the Churchill's last hull step, priced as a big investment
  (David). The Sherman Jumbo is left out for now.

### 3. Gun power and DPS by tier

- **Damage per shot follows gun power:** about the square root of the shot's muzzle energy, anchored at the Sherman
  75 mm = 100 (from the historians' shell weights and velocities). HE and HEAT guns keep their damage by filler.
- **Exception by design (David):** the **76 mm hits harder, the 17-pounder penetrates more** (76: 140 damage / 108 pen;
  17-pdr: 115 / 150). Same for the 3-inch M7 against the 17-pdr on the M10.
- **DPS band by the gun's tier:** **22 / 27 / 34 / 43** for tiers 0-3 (+25 % per tier). The reload of a gun is derived
  from it: `reload = damage / band` (howitzers 0.85 of the band, the short 7.5 cm 0.95; a magazine gun's full clip
  cycle hits the band). David: "there is not much change in DPS between T1 and T3"; testing decides whether +25 % is
  enough.
- **The tank shares the reload:** light x1.1, heavy x1.15, turreted TD x0.9, others x1.0 (a `reload_mult` on the tank or
  the role). *Architect's extra, David may veto.*
- **Short 7.5 cm L/24** (Pz III N, Pz IV, StuG): default round is a plain HE shell (110 damage, pen 55, never bounces,
  at least 30 % damage); its HEAT round (pen 90, 95 damage) is an unlock. Its arc is flattened enough to hit fronts;
  roof hits stay mostly with the real howitzers.
- New guns: **3.7 cm FlaK 43 L/89** for the Luchs (8-round clips, invented fit, David; real on the Ostwind and Möbelwagen), **17-pounder** (Sherman Firefly
  option, M10 Achilles), **3.7 cm** for the Pz III, **2-pounder** for the Crusader, **6-pounder** for the Matilda (trial
  turret) and Churchill, **QF 75 / 77 mm** gun data split where needed.

### 4. Ricochet chance

- **Flat chance by class** for a shell that hits the **front**: heavy 20 %, casemate TD 15 %, medium 10 %, light and
  turreted TD 5 %. "Front" = the front face, or a glancing hit on an angled side: the same cases that get the front
  damage multiplier today (`face_bonus_max_angle_deg`).
- **Overmatch:** the chance is multiplied by `armour / pen` (effective mm of the hit / the shell's penetration), never
  above 1. Twice the penetration, half the bounces.
- **Floor:** a tank's chance never drops below **half its own chance** (class + items + Brace), whatever the overmatch
  and the attacker's optics.
- Final: `chance = clamp(max(own x min(1, armour / pen) - attacker_optics, own / 2), 0, 45 %)`, where
  `own = class + item points + Brace`.
- **HE never bounces.** A bounce does no damage (as today). The existing geometric ricochet (impact angle above
  `ricochet_deg`) stays.
- **One conditional rng draw** per AP / HEAT front hit, only when the chance is above 0 (no draw at 0, so existing
  seeds and hashes stay valid while the feature is off).
- Everything that predicts a hit result shows or weighs the chance: the aim readout ("12 % bounce") (shown in the always-on reticle readout; ADR 0048 amendment 2026-12-03, corrected the same day), Alt plates,
  threat cue, armour outline, and the bots (expected damage x (1 - chance) instead of refusing a predicted ricochet). As built the armour outline, the threat cue and the sandbox readout do not show it (no room without a redesign; [prediction sites](#prediction-sites-hud), B-row in [BUGS](../BUGS.md)).
- **Brace** (heavy Q): **+25 ricochet points for 4 s** (replaces today's "partial hits -25 %").

### 5. Items

[ADR 0040](../decisions/0040-stat-items-and-recipes.md) as proposed, with David's changes:
- **6 shared slots** (repair kits and binoculars use them too); flat and percent items; flat bonuses first, then
  percent; a cap per stat.
- **Components** for armour, HP, penetration, damage, own ricochet chance (Deflector plates), **target's ricochet chance
  (Better gunsight optics, new)**, speed, turret traverse, reload.
- **Recipes:** two components + a recipe price make a combined item with a small extra; a combined item has one more
  expensive level. **Gun crew drill = Ready rack + Better gunsight optics** (not turret drive), so turret traverse is in
  one combined item only (Tuned running gear).
- Items stay with the player through death and tank changes, count toward the bounty, sell for `sell_frac`.
- **Damage-reduction item** (David 2026-12-03, [ADR 0052](../decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md)):
  three levels, 10 / 20 / 30 % less damage taken overall (on top of the face multipliers front 100 % / side 120 % /
  rear 150 %). The first item with a third level; price and place in the recipes are step 3's first guesses.

### 6. Economy

- **Farm for it:** passive income drops to a small base (1 gold per second); waves near you and kills pay much more
  (wave gold x3.5, bounty x2.2). Same total for an average player as today, about a third for one who avoids fights.
- **Pacing targets** (average player, trading the old tank in or not): tier 1 at minute 3-4, tier 2 at 8-9, tier 3 at
  13-15. Prices are set from a gold-curve batch.
- First-guess tank prices: tier 1 800-1000, tier 2 1300-1800, tier 3 2800-3400 (German tier 3 a little dearer).
- Fees for a whole tree: about half the tank's price; the Churchill VII hull and the Jagdpanther's 1943 hull are a
  deliberate big investment.
- Upgrade costs by step size (XP for tier 0 / 1 / 2 / 3; gold as a share of the tank price; tier 0 tanks use 600 as
  the price): small 15 / 25 / 30 / 50 XP + 8 %; medium 25 / 45 / 60 / 90 + 12 %; large 40 / 70 / 90 / 140 + 15 %;
  special 80 / 130 / 170 / 260 + 40 %. Ammunition is a small step. Today a seat earns about 25 XP per minute at tiers
  0-2 and 55 at tier 3, and keeps a tank 4-8 minutes.

### 7. Abilities

Q stays defensive (Sprint, Smoke screen, Brace, Ambush, Repair aura); only Brace changes ([§4](#4-ricochet-chance)).
**E is open** (David): candidates for later are crippling shots for mediums (port / track / turret / engine), a shot
that cannot bounce for TDs, call-ins for lights. Not part of this overhaul. The Stabilizer is weak and is to be
replaced by one of the immobilising / blinding / slowing shots (David 2026-12-03). The howitzer configurations' E is
Deploy ([artillery](artillery.md)).

### Architect's extras (David may veto each)

HP per hull step; tank reload share by class; engines dropped; kits folded into hull steps; the Luchs starts on
tungsten rounds (its 2 cm cannot hurt tier 2 tanks otherwise); the Brummbär's HEAT round (its only unlock besides
hulls); German tier 3 prices a little higher; ammunition chosen at the HQ only.

## Build order

One gameplay layer between two of David's play checks (STATUS process notes). Each step is one orchestrator task in
its own worktree, ends with the GUT suite, `validate_data`, doc links, the batches named, and David playing.

| Step | Task | What | Depends on |
|---|---|---|---|
| 0 | `batch-tools` (can run beside 1) | Batch tool: random / mirrored starts so duel win rates are probabilities; per-tank XP and time per tier; gold by source and unspent gold per minute; result by face; ricochet count by cause; take `match_batch_xp.patch` from the baseline. Plus the open investigation "why Germany never wins" (STATUS backlog 2): find seat / tick-order or bot-build causes before numbers are tuned | none |
| 1 | `tank-upgrades` | Tank XP per owned tank; hull steps, gun lines and ammunition in the tank and gun files (new schema, validator, README); shop actions for upgrades with XP + gold, ammo choice, **sell tank**; tier timers off; income shift; the new gun numbers and reloads, the short 75 HE default, the reload share; shop Upgrades tab as a tree; bots buy upgrades (plans in `data/ai/builds.json`); kits / engines retired | 0 helps, not required |
| 2 | `ricochet-chance` | The chance rule, the conditional draw, the `shell_hit` event field (`ricochet_chance`, `cause` geometric / chance), every prediction site, bot expected damage, Brace rework | 1 (uses the hull steps' class) |
| 3 | `match-items` | Shared per-tank stat modifier layer (flat, then percent, capped) applied when composing; item kinds for stats and recipes; combine and level-up shop actions; 6 slots in data, controls, HUD and shop; bots buy items | 1, 2 (ricochet items) |
| 4 | `balance-overhaul` | Balancer passes on the new data against the targets below; numbers only | 1-3 |

Data written in step 1 starts from the [draft numbers](#draft-numbers). Steps 1-3 only make sure the numbers load and
behave; tuning is step 4 (David: "no balancing while features are being built"). Step 4 may tune **vision** as well
as penetration and armour (David 2026-12-03), and its match batches run on `lanes_02`, the map David plays.

### Step 1 in sub-steps (architect, 2026-12-03)

Step 1 is too big for one task. Each sub-step lands on `main` with today's data still working (new keys optional, an
implicit single hull, ammunition = the gun's `default_ammo`); the data flips last.

| Sub-step | Task | What | After |
|---|---|---|---|
| 1.0 | `pin-tests` | Tests that pin live numbers (`test_shop`, `test_economy`, `test_data_economy`, `test_tier3_tanks`, the real-tank parts of `test_loadouts`, the plan tests of `test_match_bot`) move to fixtures / `EconomyTestUtil.edited_db`, so the flip does not break them | none |
| 1a | `tu-schema` | Schema and validator for hull steps, gun-line entries with XP + fee, ammunition entries (id, kind, name, pen, damage, cost), the tank sell fraction, optional `tier_unlock_min`, the new bot plan steps; **all** `data_db.gd` edits of step 1; `data/README.md`; fixtures; a converter from `progression_draft_data.py` to `data/` (not run on live data yet) | 1.0 |
| 1b-1d | `tu-sim` | Hull and ammunition layers in `TankDef.compose`, the loadout keys `hull` / `ammo` (hashed only when set), the reload share; tank XP in `OwnedFamily` and its awards; shop actions (upgrade with XP + fee, ammunition choice, sell tank, reason `xp`), tier timers off, worth and bounty with fees, the income shift | 1a |
| 1e, 1g, 1h | `tu-view-bots` | Shop Upgrades tab as a tree; bots buy upgrades (`bot_shopper.gd`, `data/ai/builds.json`); sandbox loadout panel and the batch `--loadout` keys know hulls and ammunition | `tu-sim` |
| 1f | `tu-content` | The converter run on all 20 tanks and the guns (new files `qf17`, `flak43_37`, the Luchs 2 cm), reloads, the short 7.5 cm on HE, HVAP as a round and the Sherman 76 on Stabilizer, kits and engines retired, model stand-ins listed in BUGS, hashes re-pinned | all above |

### Decisions taken for the build (2026-12-03)

- **No new models** (David): every step tagged "new model part" is data only; `VariantAssembly` already draws the
  nearest barrel of the turret in use when a gun has no part. Roof kits, the Tiger bow plate and the Super Pershing
  armour change numbers, not the model. The M36B1 hull uses the Sherman hull part that is already in the same file.
- **HVAP** (David): an unlockable round on the 76 mm and 90 mm. The Sherman `gun_76` configuration's E becomes the
  Stabilizer (weak, to be replaced when E abilities are redone, [§7](#7-abilities)). Today's `ammo.apcr` table of
  those guns becomes the round.
- **Ammunition has an id and a kind** (architect): a gun can carry two rounds of the same kind (AP and tungsten);
  `Armour.resolve` keeps keying on the kind (`he`, `heat`), the HUD shows the round's name.
- **A gun that changes E** (a configuration) costs XP + a fee like every gun (architect).
- **Income** (architect): "wave gold x3.5, bounty x2.2" multiply today's whole values (`wave_gold.*`, `bounty_base`
  and `bounty_worth_mult`).
- **Tier 0 starters** (price 0) use 600 as the price for fees, selling and bounty. A seat set up on a later hull
  step owns the steps before it.
- **`pz4h`** (duel-only reference tank without configurations) stays as it is; hull steps are optional in the schema.
- **Armour in the data** is plate mm + slope; the draft tables are effective mm. The converter keeps each face's
  slope and writes `mm = effective x cos(slope)`.
- **Hull steps carry what kits carry today:** armour, roof, HP, speed / acceleration, `shape` overrides (Schürzen
  width), `model.hull`, `model_parts`.

## Testing

### Rules (GUT, per step)

- **Tank XP:** earned only by the active tank, from each XP source; kept when you switch away and back; lost on sale;
  never shared with the crew pool (crew XP unchanged, existing crew tests still pass); hashed.
- **Shop:** an upgrade is refused without XP (`xp` reason), without gold (`gold`), out of HQ range, out of order
  (hull 3 before hull 2, ammo before its gun); buying spends both; equip / ammo switch free at the HQ; sell returns
  `floor(0.6 x (price + fees))`, refuses the active and the last tank; no tier
  gate by time any more (the old timer tests change to "a tank of any tier is buyable with gold").
- **Composition:** each hull step sets armour, roof, HP, mobility and model / shape as data says; recomposing on a hull
  purchase keeps the HP fraction (as `_equip` does today); ammo choice changes `default_ammo` and the readouts.
- **Ricochet:** chance 0 = no draw (state hash identical to a run without the feature); front-only (side square hit,
  rear, roof never); overmatch scaling and the half floor at the boundaries (pen = armour, pen = 2x, 3x); HE never;
  Brace adds; optics subtract but never below the floor; cap 45 %; same seed = same bounces.
- **Items:** stacking order (flat, then percent), each cap, recipe combine (components consumed, price), level 2,
  carried through death and tank change, bounty worth, 6 slots.
- **Data:** validator errors for every new key (wrong types, `requires` loops, ammo without its gun, hull steps out of
  order, missing XP / price). Tests that pin live numbers (`test_loadouts.gd`, `test_shop.gd`, `test_economy.gd`,
  `test_data_economy.gd`, `test_tier3_tanks.gd`, bot tests with gold and time) are updated in the same task, preferably
  to fixtures, so a later rebalance does not break them.

### Balance targets (step 4; the batch tool of step 0 first)

All targets are first guesses too.
- **Same tier, same role, fresh vs fresh:** 40-60 % in mirrored-start duels; time-to-kill ratio within 1.25.
- **Same tank, fully upgraded vs fresh:** >= 75 % for the upgraded one.
- **Fully upgraded tier N vs fresh tier N+1:** 40-55 % for the upgraded one (draft numbers: 0.7-0.8 time ratio, so the
  next tier is too strong now).
- **Fully upgraded tier N+1 vs fully upgraded tier N:** >= 70 %.
- **Roles:** heavies and casemate TDs win head-on against mediums of their tier; mediums and lights win from the flank.
- **Sides:** Germany vs Allies 40-60 % in skirmish and match batches (today 0 % of decided matches).
- **Pacing:** median tier 1 / 2 / 3 at 3-4 / 8-9 / 13-15 min in 3v3 match batches; a full tree in 7-10 minutes of
  driving one tank; unspent gold at minute 20 below 1000.
- **Ricochets:** 5-20 % of front hits for heavies, fewer for others; never the reason a fight takes more than 1.5x
  the calculated time.

## Data schema

Step 1a (`tu-schema`) fixed these keys; the validator (`sim/data/data_db.gd`) checks them, `data/README.md` has the
reference tables, the fixture `tests/fixtures/data_valid/tanks/allies/test_tree.json` (+ `guns/test_gun_a.json`) has
one full tree. **Every key is optional**: a data set without them validates and plays exactly as before. Why the
forms were chosen: [ADR 0053](../decisions/0053-tank-upgrade-tree-data-form.md).

**Provenance tag** (`tag`, on hull steps, gun-line entries, configurations and rounds): `real` | `prototype` |
`field_mod` | `invented` (the draft's real / proto / field / inv). The older configuration `labels` stay as they are.

**A tank is "a tree tank"** when its file has `hulls`. Then every non-stock gun-line entry and every non-stock built
configuration must carry `xp` + `fee`, and every round listed on a gun line too. A tank without `hulls` may still use
`xp` / `fee` / `slot` / `tag` / `ammo` anywhere (each checked), it is just not forced to.

### Tank family (tank file, top level)

| Key | Type | Default | Meaning |
|---|---|---|---|
| `hulls` | array of 2-3 hull steps | absent = one implicit hull = the family's own fields | the linear hull line; step 1 is fitted on purchase and owned with the tank; owning step k means owning 1..k |
| `reload_mult` | float > 0 | 1 | the tank's share of the reload (light 1.1, heavy 1.15, turreted TD 0.9, others 1): multiplies the gun's `reload_s` (a magazine gun: the magazine reload, not `interval_s`) |

The top-level `armour`, `hp`, `mobility`, `shape` stay required and **are hull step 1** (the converter writes step 1's
values there; step 1 normally carries no stats of its own).

**Hull step** (one element of `hulls`):

| Key | Type | Meaning |
|---|---|---|
| `id` (req) | snake case str, unique in the list | the loadout / shop / bot key (`tu-sim`: loadout `hull`) |
| `name` (req) | str | shown in the shop ("Ausf. G, bolted 30 mm") |
| `tag` (req) | provenance tag | real / prototype / field_mod / invented |
| `xp`, `fee` | int >= 1, int >= 0 | **required on steps 2+, forbidden on step 1** (it costs nothing): XP of this tank spent + gold paid, in one shop action |
| `armour` | full armour block (`front` / `side` / `rear` `{mm, slope_deg}`, `roof_mm`) | **steps 2+ only** (step 1 is the family's own top-level fields: the validator refuses `armour` / `hp` / `mobility` on it); replaces the family's armour; absent = the family's |
| `hp` | int >= 1 | steps 2+ only; replaces the family's `hp`; absent = the family's |
| `mobility` | `{speed_mult?, accel_mult?, turn_mult?, traverse_mult?}`, each > 0 | steps 2+ only; multipliers on the family's mobility (the heavier real vehicle's speed penalty, the old kits' Schürzen cost) |
| `shape` | `{hull?, turret?, muzzle?}` partial overrides (keys as a configuration's `shape`) | Schürzen hull width, a new nose |
| `model` | `{hull?: str\|null, turret?: str\|null}` | model variant names (view only) |
| `model_parts` | strs | parts of the variants glb shown with this step (the old kits' `model_parts`) |
| `note`, `refs`, `source`, `estimated`, `historical` | free | |

A step is **absolute, not cumulative**: each step's values replace the family's, never stack on the step before (step 3
repeats a part or a shape it keeps from step 2). In composition the hull step takes the place of the old kit layer:
family -> configuration -> gun -> **hull step** -> engine (until it retires) -> crew. A configuration's own `armour` /
`hp` / `armour_add` / `mobility` are an error in a tree tank (two layers would fight over the plates; no shipped
configuration uses them).

### Gun line (`configurations[].guns[]`, and the legacy `upgrades.guns[]`) and configurations

(The legacy `upgrades.guns[]` form and gold-priced entries were removed by `cleanup-old-paths`: every non-stock entry needs `xp` + `fee`, `price` is optional and ignored.)

New optional keys on a **gun-line entry** `{gun, price, stock?, requires?}` and on a **built configuration** (a gun
that changes E, ADR 0026):

| Key | Type | Meaning |
|---|---|---|
| `xp`, `fee` | int >= 1, int >= 0 | unlock cost on this tank; always both or neither; **never on a stock entry / the stock configuration** (fitted on purchase); in a tree tank required on every other entry and configuration. The cost of a configuration sits on the configuration, its own stock gun entry stays free |
| `slot` | `stock` \| `upgrade` \| `option` | the shop's tree: `stock` (only on the stock entry / configuration), `upgrade` (the tank's own next gun; **at most one per tank**, counted over its configurations and all their gun-line entries), `option` (sidegrades); absent = `stock` on stock entries, else `option` |
| `tag` | provenance tag | |
| `reload_mult` (configurations only) | float > 0 | overrides the family's `reload_mult` for this configuration (absent = the family's) |
| `ammo` (entries only) | array of `{id, xp, fee}` | the rounds this tank can unlock for this gun, in shop order; `id` is a **firable** round of the gun file (kind `ap` / `heat`, or `he` with `pen_mm`), never its default round (that one is loaded and free); no duplicates; `xp` int >= 1, `fee` int >= 0 both required |

`price` stays required and valid until the flip (`tu-content` sets non-stock prices to the fee; `tu-sim` stops reading
it). `requires` keeps its meaning (an entry of the same line; loops are errors). An entry with no `ammo` = only the
default round on this tank. Ammunition costs live on the tank because they scale with its price (the same gun on a tier
1 and a tier 3 tank costs differently).

### Ammunition (gun file `ammo`, `default_ammo`)

`ammo` is an object **round id -> round**; `default_ammo` names the id loaded at the start (absent = `ap`).

| Key | Type | Meaning |
|---|---|---|
| (the id) | snake case | `ap`, `he`, `heat` and `apcr` are today's ids; new ids such as `apds`, `apc`, `ap_tungsten`; **`smoke` is reserved** (the smoke-shell ability's `shell.ammo`) |
| `kind` | `ap` \| `he` \| `heat` | what `Armour.resolve` keys on (`he` never ricochets and splashes, `heat` uses its own ricochet angle, `ap` the rest). Absent = the id when the id is `ap` / `he` / `heat`; `apcr` = `ap` (tungsten / HVAP rounds behave as AP, as today); **required for any other id**; an id that is a kind name cannot have another kind |
| `pen_mm` | float > 0 | flat penetration (ADR 0045). A round without it cannot be fired (`he` without it, as today) |
| `damage_mult` | float > 0 | damage = the gun's `damage` x this (kept as a multiplier: one gun damage to tune, items that add damage % reach every round; the converter writes `round(draft round damage / gun damage, 3)`) |
| `name` | str | display name ("Tungsten-core shot", "HVAP M93"); absent = the kind in capitals |
| `tag` | provenance tag | |
| `splash_radius_m` | float > 0 | `he` kind only (unused, as today) |
| `pen_mm_table_ref`, `note` | | reference only |

Rules: at least one firable round (kind `ap` / `heat`, or `he` with `pen_mm`); `default_ammo` is an id of `ammo`, of a
firable round; ids unique (JSON keys). The E ability HVAP keeps reading the round with id `apcr`; the converter
keeps that id for tungsten / HVAP rounds, so the HVAP ability works on every gun that has one.

### Economy (`economy.json`)

| Key | Type | Default | Meaning |
|---|---|---|---|
| `tier_unlock_min` | as today | absent or all zeros = no tier timers | retired: a validator error since `cleanup-old-paths` (the timer code is gone) |
| `tank_sell_frac` | 0..1 | absent = tanks cannot be sold | sell an owned, not active, not last tank for `floor(frac x (price + fees paid on it))` |
| `free_tank_price` | int >= 0 | 0 | the price a tier 0 starter (price 0) counts as for the bounty worth (600); **not** for the sale (a free starter sells for its fees only); fees are already in the data |

The income shift is values only (`passive`, `wave_gold`, `bounty_*`), no new keys.

### Bot plans (`ai/builds.json shop`)

A **short policy per role**, not per-tank plans (the bots stay correct when trees change):
- `shop.upgrades.<role>` = an ordered list of kinds, walked in order, **each occurrence buys one step**: today's
  `engine`, `kit_front`, `kit_side` (valid until kits and engines retire) plus `hull` (the active tank's next hull
  step), `gun` (the gun the plan step names, else the line's `upgrade` entry or configuration; then equip it), `ammo`
  (the next round in the fitted gun's `ammo` list; then load it). Example `"medium": ["hull", "gun", "ammo", "hull"]`.
- A plan step may pin a gun: `{family, config?, gun?}`; `gun` must be on the line of that configuration (the stock
  configuration when `config` is absent).
- How the bots walk it (XP refusals waited out, saving, upgrade trips): [As built tu-flip](#steps-1e-1h-tu-flip-data-flip-shop-tree-bots-loadouts-2026-12-03).

### Example: one full tree (fixture form)

```json
{
  "id": "test_tree", "...": "the family keys as before (armour / hp / mobility / shape = hull step 1)",
  "reload_mult": 1.0,
  "hulls": [
    {"id": "early", "name": "Early hull", "tag": "real"},
    {"id": "applique", "name": "Appliqué patches", "tag": "real", "xp": 40, "fee": 180, "hp": 600,
     "armour": {"front": {"mm": 44, "slope_deg": 56}, "side": {"mm": 45, "slope_deg": 0}, "rear": {"mm": 38, "slope_deg": 5}, "roof_mm": 20},
     "model_parts": ["side_plates"], "shape": {"hull": {"width_m": 2.82}}, "mobility": {"speed_mult": 0.97, "accel_mult": 0.95}},
    {"id": "late", "name": "Late 47 deg hull", "tag": "real", "xp": 80, "fee": 260, "hp": 660,
     "armour": {"front": {"mm": 51, "slope_deg": 56}, "side": {"mm": 45, "slope_deg": 0}, "rear": {"mm": 38, "slope_deg": 5}, "roof_mm": 20},
     "model": {"hull": "m4a2"}}
  ],
  "configurations": [
    {"id": "gun_75", "name": "75 mm", "role": "medium", "price": 0, "stock": true, "slot": "stock", "abilities": {"E": "stabilizer"},
     "guns": [
       {"gun": "test_gun_a", "price": 0, "stock": true, "slot": "stock", "tag": "real",
        "ammo": [{"id": "ap_tungsten", "xp": 40, "fee": 120}]},
       {"gun": "test_gun_b", "price": 220, "xp": 120, "fee": 220, "slot": "option", "tag": "real", "requires": null}]},
    {"id": "gun_76", "name": "76 mm", "role": "medium", "price": 180, "xp": 80, "fee": 180, "slot": "upgrade", "tag": "real",
     "abilities": {"E": "hvap"}, "guns": [{"gun": "test_gun_heat", "price": 0, "stock": true}]}
  ]
}
```

Gun `test_gun_a` with two rounds of one kind:

```json
"default_ammo": "ap",
"ammo": {
  "ap": {"pen_mm": 80, "damage_mult": 1.0, "name": "AP shot", "tag": "real"},
  "ap_tungsten": {"kind": "ap", "name": "Tungsten-core shot", "pen_mm": 112, "damage_mult": 0.9, "tag": "real"}
}
```

(The fixture's exact numbers are in the files; these show the form.)

## Code touchpoints

From the code map (2026-12-03; line numbers drift). Checked against the code the same day; corrections:
- `Match._equip`, `def_key`, `_recompose` are in **`sim/core/match.gd`** (not `sim/match/`).
- `Shop.ACTIONS` is an unused list; the real dispatch is the three `match action:` blocks in `Shop.check`, `price`
  and `execute`.
- `Crew.add_xp` returns early when crew XP is off or the crew is at its level cap: tank XP needs its own award
  function and event (`tank_xp`), called next to the crew awards in `shells.gd` (damage, kill / assist), `units.gd`
  (wave kill) and `depots.gd` (capture).
- `TankState.hash_into` hashes the loadout strings unconditionally: hash new keys only when set, to keep
  `GOLDEN_SPREAD_ZERO_HASH` (`tests/sim/test_shells.gd`, fixture data). `PINNED_HASH` (`tests/sim/test_match_bot.gd`,
  live data) is re-pinned.
- `TankDef._apply_configuration` already applies armour, HP, shape, mobility and model per configuration: the hull
  layer can reuse it.
- `armour.json overmatch_ratio` already exists (the geometric ricochet guard): name the new ricochet keys differently.
  Wave units and structures (`Shells._damage_unit`) have no class: the ricochet chance does not apply to them.
- The fixtures have no `economy.json` or `items.json`; `test_data_db.gd` pins the fixture file count.
- `tools/batch.gd --start random` picks a named start, never a position: mirrored / jittered starts need a hook in
  the match setup.

The map as first written:
- **Tier timers:** `sim/economy/economy_rules.gd` (`tier_unlock_ticks`), `economy.gd` `tier_unlocked` /
  `tier_unlock_in_s`, `shop.gd` `_check_buy_tank` (the only gate) and `tank_offers`, `sim/ai/bot_shopper.gd`
  `reserve_gold`, `game/ui/economy_hud.gd` (toast), `shop_panel.gd` / `shop_model.gd` (countdown), validator, tests.
- **Shop and ownership:** `Shop.ACTIONS` / `Shop.check` / `Shop.execute` (`sim/economy/shop.gd`), `Match._equip`
  (`sim/match/match.gd`), `TankEconomy` + `OwnedFamily` (per seat, hashed): tank XP and hull / ammo ownership belong in
  `OwnedFamily`. Worth and bounty: `Economy.worth_of`, `bounty_of`.
- **Composition:** `TankDef.compose` (`sim/tank/tank_def.gd`): family -> configuration -> gun -> kit -> engine -> crew.
  Hull steps replace the kit layer; ammunition sets `default_ammo`. Defs are shared between seats with the same
  `def_key`: per-tank modifiers must not mutate a shared def. `_recompose` (crew pick) does not update `max_hp`.
- **Hits:** `Shells._apply_hit` (`sim/combat/shells.gd`): spawn protection -> pen (+ spread draw) -> damage (+ spread
  draw) -> `Armour.resolve` (pure) -> `Abilities.modify_damage` (Brace) -> hp -> `shell_hit`. The target's role is
  `target.def.role`. The new draw goes after the existing draws and only when the chance is above 0. Prediction sites:
  `Armour.expected` / `expected_vs_tank` / `expected_per_face`, `ShotPreview` (`predict_hit`, `_unit_result`,
  `predict_structure_hit`), `BotUnitGun`, `DuelBot._evaluate` / `_with_lob` and its fire gate (refuses a predicted
  ricochet today), HUD `hud.gd` aim preview, `armour_outline.gd`, `threat_cue.gd`, `tank_stats.gd`, `info_plates.gd`,
  `sandbox_settings.gd`.
- **XP:** `sim/crew/crew.gd` (`on_damage`, `on_kill`; wave kills in `units.gd`, depots in `depots.gd`): add the tank
  XP next to each crew XP award.
- **Modifiers today:** none shared. Compose-time multipliers (configuration, kit, engine, crew, `pen_mult`, range
  presets) and per-tick `AbilityMods` (not hashed, strongest-of). The item layer sits in `compose` after the hull step
  and before `apply_crew`; timed ability buffs stay in `AbilityMods`. `GunDef` has no per-tank damage or shell-speed
  multiplier yet.
- **Items** (the state **before step 3**; see [Step 3 match-items](#step-3-match-items-sim-2026-12-03) for what was built: kind `stat`, 6 slots, `StatMods`):
  `sim/economy/items.gd` and `item_def.gd` knew two kinds; slots were 4 in `items.json`, `controls.json item_keys`,
  `PlayerController.queue_item`; the HUD defaulted to 6.
- **Bots:** shop plans in `data/ai/builds.json` run by `sim/ai/bot_shopper.gd` (driven from `match_bot.gd`); fire and
  flank choices in `duel_bot.gd`.
- **Validator / docs:** `sim/data/data_db.gd` schemas (tank, gun, kit, engine, configuration, economy, items, AI shop),
  `data/README.md` sections of the same names, `tests/fixtures/data_valid/` copies.

## Open (ask David when it matters)

- Should XP unlock away from the HQ, with only the gold fee paid at the HQ? (Draft: both at the HQ in one action.)
- Should a tank's XP be shared a little with the next tank of the same family line (no such lines today)?
- Ammunition switch in the field (a key) instead of only at the HQ?
- E abilities per role.
- Crew skills next to tank upgrades ("another talk").

## Historical basis (short)

Researched by two historians on 2026-12-03 (sources: Jentz / Doyle Panzer Tracts, Spielberger, panzerworld MM5
tables, Hunnicutt, Zaloga, British Ordnance Board graphs via panzer-war.com, tanks-encyclopedia, afvdatabase,
theshermantank, Wikipedia de / en). The step notes in the tables say what is real. Things to remember:
- **No real armour step:** Tiger I (production plates never changed), Jagdpanther (80 mm built, 100 mm only on paper),
  Matilda II (78 mm every mark), Chaffee (never changed), Stuart (front 26 -> 43 mm effective across the family),
  Sherman 47 degree hull (91 -> 94 mm effective, the real step up is the Jumbo), M10 (the boss plates were never made).
- **Real steps:** Pz II c-C + bolted plates; Pz III F / H / J / L; StuG B / F/8 / G; Pz IV F / G / H; Jagdpanzer IV
  60 -> 80 mm; Brummbär series 1 had the heavier nose (heavier, less reliable); Panther VK 30.02 (M) 60 mm glacis ->
  D / A 80 -> G thicker sides; Churchill Mk I-VI all 102 mm front -> Mk X appliqué -> Mk VII 152; Cromwell 64 / 76 /
  101 -> Comet; Pershing T25 76 mm -> T26 102 -> field-armoured Super Pershing; M36 on the M10 hull -> M36B1 on the
  Sherman hull.
- **Ammunition steps exist on almost every gun:** German Pzgr 39 -> Pzgr 40 tungsten; British AP -> APCBC -> APDS
  (6-pdr 1944, 17-pdr / 77 mm 1944); US APC -> HVAP (76 / 90 mm late 1944); the L/24's HEAT in three generations.
- **Data files to correct** (flagged, not changed): `kwk40_l48` muzzle velocity 790 (sources 750; MM5 treats the L/43 and
  L/48 as one gun), `kwk36_l45_37` shell mass, `kwk42_l70` APCR (two sources), `qf2_40` pen table looks low
  (OB: 66 / 52 at 0 / 500 yd), `crusader.json` historical hull front 40 mm is the turret mantlet (hull ~30 mm sloped).
- The full research reports are in the architect session of 2026-12-03; ask the `historian` for refs per step when
  writing the data.

## Draft numbers

<!-- generated:start (design/proposals/tools/progression_draft.py; edit the data file, then rerun) -->

**Every number below is a first guess that can and WILL change in balancing.**

#### Guns

Base values; the tank's reload share comes on top (light x1.1, heavy x1.15, turreted TD x0.9). Reload = damage / DPS band of the gun's tier (howitzers 0.85 of the band, short 75 0.95). Today's values in brackets.

| Gun | Shell | Damage | Reload s | DPS | Pen | Magazine | Unlockable ammunition (pen / damage) |
|---|---|---|---|---|---|---|---|
| 2 cm KwK 38 autocannon `kwk38_20` | AP | 18 | 5.9 (5.5) | 22 | 38 (35) | 10 x 0.25 s | Tungsten-core rounds: 52 / 16 |
| 2 cm KwK 38 (Luchs, tungsten rounds) `kwk38_20l` | AP | 16 (18) | 3.7 (5.5) | 27 | 52 (35) | 10 x 0.25 s |  |
| 3.7 cm FlaK 43 L/89 `flak43_37` | AP | 40 | 7.7 | 34 | 55 | 8 x 0.25 s | Tungsten-core rounds: 72 / 36 |
| 3.7 cm KwK 36 `kwk36_37` | AP | 45 (58) | 2.0 (3.0) | 22 | 42 (36) |  | Tungsten-core shot: 58 / 40 |
| 37 mm M6 `m6_37` | AP | 52 (55) | 2.4 (2.5) | 22 | 40 (64) |  | Capped AP (M51): 54 / 50 |
| Twin .50 MG `m2_twin50` | AP | 11 | 5.3 (4.5) | 22 | 24 (22) | 14 x 0.13 s |  |
| 2-pounder `qf2` | AP | 52 (60) | 2.4 (2.8) | 22 | 45 (58) |  | High-velocity shot: 62 / 48 |
| 5 cm KwK 39 (long) `kwk39_50` | AP | 75 (78) | 2.8 (3.0) | 27 | 70 (74) |  | Tungsten-core shot: 95 / 65 |
| 6-pounder `qf6` | AP | 90 (85) | 3.3 (3.6) | 27 | 75 (100) |  | Discarding sabot: 120 / 75 |
| Short 7.5 cm (L/24) `kwk37_75` | HE (HEAT) | 110 (120) | 4.3 (5.0) | 26 | 55 (100) |  | HEAT (hollow charge): 90 / 95 |
| 3-inch howitzer `qf3in_how` | HE | 140 | 6.1 (5.0) | 23 | 40 |  |  |
| 10.5 cm StuH 42 `stuh42` | HE | 200 | 6.9 (7.0) | 29 | 50 |  | HEAT: 100 / 150 |
| Long 7.5 cm (L/48) `kwk40_75` | AP | 120 (100) | 3.5 (3.8) | 34 | 105 (117) |  | Tungsten-core shot: 130 / 105 |
| 75 mm M3 `m3_75` | AP | 100 | 2.9 (3.5) | 34 | 80 (88) |  | HVAP T45: 112 / 90 (prototype) |
| QF 75 mm `qf75` | AP | 100 | 2.9 (3.8) | 34 | 80 (88) |  |  |
| 76 mm M1A1 `m1a1_76` | AP | 140 (100) | 4.1 (4.0) | 34 | 108 |  | HVAP M93: 135 / 125 |
| 3-inch M7 `m7_3in` | AP | 140 (100) | 4.1 (4.0) | 34 | 108 |  | HVAP M93: 135 / 125 |
| 17-pounder `qf17` | AP | 115 | 3.4 | 34 | 150 |  | Discarding sabot: 185 / 100 |
| 105 mm howitzer `how105` | HE | 200 | 6.9 (7.0) | 29 | 50 |  | HEAT: 100 / 150 |
| 95 mm howitzer `qf95_how` | HE | 180 | 6.2 (6.5) | 29 | 45 |  | HEAT: 105 / 135 |
| 15 cm StuH 43 `stuh43` | HE | 280 | 9.7 (7.0) | 29 | 50 (60) |  | HEAT (hollow charge): 120 / 200 |
| 7.5 cm L/70 `kwk42_75` | AP | 150 (100) | 3.5 (4.2) | 43 | 150 (151) |  | Tungsten-core shot: 185 / 130 |
| 77 mm HV `qf77` | AP | 135 (100) | 3.1 (3.8) | 44 | 140 (143) |  | Discarding sabot: 178 / 120 |
| 8.8 cm L/56 `kwk36_88` | AP | 160 | 3.7 (6.0) | 43 | 135 (133) |  | Tungsten-core shot: 168 / 140 |
| 90 mm M3 `m3_90` | AP | 170 | 4.0 (5.5) | 42 | 140 (143) |  | HVAP: 195 / 150 |
| 8.8 cm L/71 `pak43_88` | AP | 200 (160) | 4.7 (6.0) | 43 | 200 (224) |  |  |

#### Tier 0 tanks

**Panzer II** `pz2` (Germany, light, free starter, ricochet 5 %, roof 10 mm; whole tree 95 XP + 290 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Early hull (Ausf. C) | 25 / 15 / 15 | 360 | included | real | Rounded nose, 15 mm plates; game value above the real plate |
| Hull 2: Bolted 20 mm plates | 35 / 15 / 15 | 400 | 15 + 50 | real | The 1940 retrofit; about the same front as the Ausf. F |
| Hull 3: Extra plates on the Ausf. F | 45 / 20 / 15 | 440 | 25 + 70 | invented | Invented, modelled on the 1940 retrofit |
| Gun (starts with): 2 cm KwK 38 autocannon | dmg 18, reload 6.5 s, pen 38, AP | | included | real | Burst of 10 rounds, then a long reload |
| Ammo for the 2 cm KwK 38 autocannon: Tungsten-core rounds | pen 52, dmg 16, AP | | 15 + 50 | real | |
| Gun (option): 3.7 cm KwK 36 | dmg 45, reload 2.2 s, pen 42, AP | | 25 + 70 | invented | Single shots; fictional fit (already in the game) |
| Ammo for the 3.7 cm KwK 36: Tungsten-core shot | pen 58, dmg 40, AP | | 15 + 50 | real | |

**Stuart** `stuart` (Allies, light, free starter, ricochet 5 %, roof 13 mm; whole tree 80 XP + 240 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: M2A4 hull | 26 / 20 / 20 | 360 | included | real | 1940 light tank, 25 mm plates |
| Hull 2: M3 hull | 36 / 25 / 25 | 400 | 15 + 50 | real | 38 mm front |
| Hull 3: M5A1 sloped hull | 45 / 25 / 25 | 440 | 25 + 70 | real | The model the game has now |
| Gun (starts with): 37 mm M6 | dmg 52, reload 2.6 s, pen 40, AP | | included | real | Single shots |
| Ammo for the 37 mm M6: Capped AP (M51) | pen 54, dmg 50, AP | | 15 + 50 | real | |
| Gun (option): Twin .50 MG | dmg 11, reload 5.8 s, pen 24, AP | | 25 + 70 | invented | Long bursts, low penetration: lights, sides, wave units |

#### Tier 1 tanks

**Panzer III** `pz3` (Germany, medium, 900 gold, ricochet 10 %, roof 12 mm; whole tree 215 XP + 570 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Ausf. F hull | 35 / 30 / 25 | 450 | included | real | 30 mm all round |
| Hull 2: Ausf. J hull | 55 / 30 / 40 | 500 | 25 + 70 | real | 50 mm front |
| Hull 3: Ausf. L, spaced plates + Schürzen | 65 / 38 / 40 | 550 | 45 + 110 | real | 50 + 20 spaced; side skirts shown |
| Gun (starts with): 3.7 cm KwK 36 | dmg 45, reload 2.0 s, pen 42, AP | | included | real, new model part | The gun the early Pz III really had |
| Ammo for the 3.7 cm KwK 36: Tungsten-core shot | pen 58, dmg 40, AP | | 25 + 70 | real | |
| Gun (upgrade): 5 cm KwK 39 (long) | dmg 75, reload 2.8 s, pen 70, AP | | 25 + 70 | real | The tank's own gun |
| Ammo for the 5 cm KwK 39 (long): Tungsten-core shot | pen 95, dmg 65, AP | | 25 + 70 | real | |
| Gun (option): Short 7.5 cm (L/24) | dmg 110, reload 4.3 s, pen 55, HE | | 45 + 110 | real | Ausf. N: slow heavy shell, arcs |
| Ammo for the Short 7.5 cm (L/24): HEAT (hollow charge) | pen 90, dmg 95, HEAT | | 25 + 70 | real | |

**StuG III** `stug3` (Germany, tank destroyer (casemate), 1000 gold, ricochet 15 %, roof 14 mm; whole tree 255 XP + 720 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Ausf. B hull | 50 / 30 / 30 | 450 | included | real | 50 mm front |
| Hull 2: Ausf. F/8, bolted 30 mm | 80 / 30 / 40 | 500 | 45 + 120 | real | 50 + 30 |
| Hull 3: Ausf. G, cast mantlet + Schürzen | 85 / 38 / 40 | 550 | 45 + 120 | real | Side skirts shown |
| Gun (starts with): Short 7.5 cm (L/24) | dmg 110, reload 4.3 s, pen 55, HE | | included | real | The 1940 assault gun |
| Ammo for the Short 7.5 cm (L/24): HEAT (hollow charge) | pen 90, dmg 95, HEAT | | 25 + 80 | real | |
| Gun (upgrade): Long 7.5 cm (L/48) | dmg 120, reload 3.5 s, pen 105, AP | | 45 + 120 | real | A tier 2 gun on a tier 1 hull: the StuG's point |
| Ammo for the Long 7.5 cm (L/48): Tungsten-core shot | pen 130, dmg 105, AP | | 25 + 80 | real | |
| Gun (option): 10.5 cm StuH 42 | dmg 200, reload 6.9 s, pen 50, HE | | 45 + 120 | real | Howitzer: high arc, roofs and structures |
| Ammo for the 10.5 cm StuH 42: HEAT | pen 100, dmg 150, HEAT | | 25 + 80 | real | |

**Crusader** `crusader` (Allies, medium, 800 gold, ricochet 10 %, roof 10 mm; whole tree 170 XP + 400 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Mk I hull | 35 / 25 / 25 | 450 | included | real | 30 mm sloped front |
| Hull 2: Mk II hull | 45 / 25 / 28 | 500 | 25 + 60 | real | Thicker front plates |
| Hull 3: Mk III + plates round the racks | 50 / 30 / 28 | 550 | 25 + 60 | real | Fast, never well armoured |
| Gun (starts with): 2-pounder | dmg 52, reload 2.4 s, pen 45, AP | | included | real, new model part | Mk I / II gun |
| Ammo for the 2-pounder: High-velocity shot | pen 62, dmg 48, AP | | 25 + 60 | real | |
| Gun (upgrade): 6-pounder | dmg 90, reload 3.3 s, pen 75, AP | | 25 + 60 | real | Mk III gun |
| Ammo for the 6-pounder: Discarding sabot | pen 120, dmg 75, AP | | 25 + 60 | real | |
| Gun (option): 3-inch howitzer | dmg 140, reload 6.1 s, pen 40, HE | | 45 + 100 | real | Close support howitzer |

**Matilda II** `matilda2` (Allies, heavy, 1000 gold, ricochet 20 %, roof 20 mm; whole tree 210 XP + 600 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Soft-steel pilot hull | 55 / 50 / 45 | 580 | included | invented | The A12 pilots were mild steel; the lower value is invented |
| Hull 2: Production hull | 78 / 65 / 55 | 650 | 45 + 120 | real | 78 mm, every mark |
| Hull 3: Field plates and track links | 85 / 65 / 55 | 720 | 25 + 80 | field mod | Real practice, thickness invented |
| Gun (starts with): 2-pounder | dmg 52, reload 2.8 s, pen 45, AP | | included | real | Fast, weak |
| Ammo for the 2-pounder: High-velocity shot | pen 62, dmg 48, AP | | 25 + 80 | real | |
| Gun (upgrade): 6-pounder | dmg 90, reload 3.8 s, pen 75, AP | | 45 + 120 | prototype, new model part | Trial turret with the 6-pounder (built once) |
| Ammo for the 6-pounder: Discarding sabot | pen 120, dmg 75, AP | | 25 + 80 | real | |
| Gun (option): 3-inch howitzer | dmg 140, reload 7.0 s, pen 40, HE | | 45 + 120 | real | Close support howitzer |

#### Tier 2 tanks

**Panzer IV** `pz4g` (Germany, medium, 1500 gold, ricochet 10 %, roof 12 mm; whole tree 300 XP + 1020 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Ausf. F hull | 55 / 30 / 20 | 540 | included | real | 50 mm front |
| Hull 2: Ausf. G, bolted 30 mm | 80 / 30 / 20 | 600 | 60 + 180 | real | 50 + 30 |
| Hull 3: Ausf. H, track links + Schürzen | 88 / 38 / 20 | 660 | 60 + 180 | real | 80 mm single plate; skirts shown |
| Gun (starts with): Short 7.5 cm (L/24) | dmg 110, reload 4.3 s, pen 55, HE | | included | real | The infantry-support gun of the early Pz IV |
| Ammo for the Short 7.5 cm (L/24): HEAT (hollow charge) | pen 90, dmg 95, HEAT | | 30 + 120 | real | |
| Gun (upgrade): Long 7.5 cm (L/48) | dmg 120, reload 3.5 s, pen 105, AP | | 30 + 120 | real | The tank's own gun |
| Ammo for the Long 7.5 cm (L/48): Tungsten-core shot | pen 130, dmg 105, AP | | 30 + 120 | real | |
| Gun (option): 105 mm howitzer | dmg 200, reload 6.9 s, pen 50, HE | | 60 + 180 | invented | 10.5 cm game fit (already in the game) |
| Ammo for the 105 mm howitzer: HEAT | pen 100, dmg 150, HEAT | | 30 + 120 | real | |

**Sherman** `m4_75` (Allies, medium, 1500 gold, ricochet 10 %, roof 20 mm; whole tree 420 XP + 1360 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Early hull, weak hatch hoods | 60 / 38 / 38 | 540 | included | real | Real plate is 91 effective; the game value stands in for the hood weak spots |
| Hull 2: Appliqué patches | 78 / 45 / 38 | 600 | 30 + 120 | real | 1943 kits over hoods and ammo racks |
| Hull 3: Late 47° hull | 91 / 45 / 38 | 660 | 60 + 180 | real | No hoods, large hatches |
| Gun (starts with): 75 mm M3 | dmg 100, reload 2.9 s, pen 80, AP | | included | real | Fast general-purpose gun |
| Ammo for the 75 mm M3: HVAP T45 | pen 112, dmg 90, AP | | 30 + 120 | prototype | |
| Gun (upgrade): 76 mm M1A1 | dmg 140, reload 4.1 s, pen 108, AP | | 60 + 180 | real | Hits harder, slower; the 17-pounder is the penetration choice |
| Ammo for the 76 mm M1A1: HVAP M93 | pen 135, dmg 125, AP | | 30 + 120 | real | |
| Gun (option): 105 mm howitzer | dmg 200, reload 6.9 s, pen 50, HE | | 60 + 180 | real | Howitzer |
| Ammo for the 105 mm howitzer: HEAT | pen 100, dmg 150, HEAT | | 30 + 120 | real | |
| Gun (option): 17-pounder | dmg 115, reload 3.4 s, pen 150, AP | | 90 + 220 | real, new model part | Firefly: more penetration, less damage than the 76 |
| Ammo for the 17-pounder: Discarding sabot | pen 185, dmg 100, AP | | 30 + 120 | real | |

**Jagdpanzer IV** `jagdpanzer_iv` (Germany, tank destroyer (casemate), 1700 gold, ricochet 15 %, roof 20 mm; whole tree 240 XP + 880 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Early hull, 60 mm | 75 / 35 / 20 | 540 | included | real | Jan-May 1944 |
| Hull 2: Late hull, 80 mm | 95 / 35 / 20 | 600 | 60 + 200 | real | From May 1944 |
| Hull 3: Schürzen | 95 / 43 / 20 | 660 | 30 + 140 | real | Side skirts |
| Gun (starts with): Long 7.5 cm (L/48) | dmg 120, reload 3.5 s, pen 105, AP | | included | real |  |
| Ammo for the Long 7.5 cm (L/48): Tungsten-core shot | pen 130, dmg 105, AP | | 30 + 140 | real | |
| Gun (upgrade): 7.5 cm L/70 | dmg 150, reload 3.5 s, pen 150, AP | | 90 + 260 | real, new model part | Panzer IV/70: the Panther's gun, 930 built |
| Ammo for the 7.5 cm L/70: Tungsten-core shot | pen 185, dmg 130, AP | | 30 + 140 | real | |

**Brummbär** `brummbaer` (Germany, heavy, 1800 gold, ricochet 20 %, roof 20 mm; whole tree 150 XP + 580 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Light nose (later series) | 100 / 45 / 25 | 680 | included | real |  |
| Hull 2: Heavy bolted nose (first series) | 115 / 45 / 25 | 750 | 60 + 220 | real | Costs speed |
| Hull 3: Extra casemate plates | 125 / 50 / 25 | 830 | 60 + 220 | invented | Invented; costs more speed |
| Gun (starts with): 15 cm StuH 43 | dmg 280, reload 11.2 s, pen 50, HE | | included | real | One gun only; an XP step fits the lighter mount (faster reload) |
| Ammo for the 15 cm StuH 43: HEAT (hollow charge) | pen 120, dmg 200, HEAT | | 30 + 140 | real | |

**Luchs** `luchs` (Germany, light, 1300 gold, ricochet 5 %, roof 13 mm; whole tree 210 XP + 660 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Production hull | 30 / 20 / 20 | 430 | included | real |  |
| Hull 2: 20 mm field plates | 40 / 20 / 20 | 480 | 30 + 100 | field mod | 4th Panzer Division |
| Hull 3: Leopard-style sloped front | 48 / 25 / 20 | 530 | 60 + 160 | prototype | From the cancelled VK 16.02 |
| Gun (starts with): 2 cm KwK 38 (Luchs, tungsten rounds) | dmg 16, reload 4.1 s, pen 52, AP | | included | real | Starts on the tungsten rounds the Pz II has to unlock |
| Gun (upgrade): 5 cm KwK 39 (long) | dmg 75, reload 3.1 s, pen 70, AP | | 30 + 100 | prototype | Planned for vehicle 101 onward: single heavy shots |
| Ammo for the 5 cm KwK 39 (long): Tungsten-core shot | pen 95, dmg 65, AP | | 30 + 100 | real | |
| Gun (option): 3.7 cm FlaK 43 L/89 | dmg 40, reload 8.5 s, pen 55, AP | | 30 + 100 | invented, new model part | Invented fit (the FlaK 43 armed the Ostwind and Möbelwagen): 8-round clips |
| Ammo for the 3.7 cm FlaK 43 L/89: Tungsten-core rounds | pen 72, dmg 36, AP | | 30 + 100 | real | |

**Chaffee** `m24` (Allies, light, 1300 gold, ricochet 5 %, roof 13 mm; whole tree 120 XP + 360 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Lightened hull | 35 / 22 / 19 | 430 | included | invented | Invented: the real M24 never changed |
| Hull 2: Standard hull | 42 / 22 / 19 | 480 | 30 + 100 | invented | Invented middle step |
| Hull 3: Front add-on plates | 50 / 25 / 19 | 530 | 60 + 160 | invented | The real hull's effective value |
| Gun (starts with): 75 mm M3 | dmg 100, reload 3.2 s, pen 80, AP | | included | real | Its only wartime gun; the choice is in the ammunition |
| Ammo for the 75 mm M3: HVAP T45 | pen 112, dmg 90, AP | | 30 + 100 | prototype | |

**M10** `m10` (Allies, tank destroyer, 1700 gold, ricochet 5 %, roof 8 mm; whole tree 240 XP + 880 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Production hull | 66 / 22 / 22 | 540 | included | real |  |
| Hull 2: Plates on the hull bosses | 80 / 30 / 22 | 600 | 60 + 200 | invented | The bosses are real, the plates were never made |
| Hull 3: Turret roof kit | 80 / 30 / 22 | 660 | 30 + 140 | real, new model part | Roof 8 -> 20 mm against arcing shells |
| Gun (starts with): 3-inch M7 | dmg 140, reload 3.7 s, pen 108, AP | | included | real |  |
| Ammo for the 3-inch M7: HVAP M93 | pen 135, dmg 125, AP | | 30 + 140 | real | |
| Gun (upgrade): 17-pounder | dmg 115, reload 3.1 s, pen 150, AP | | 90 + 260 | real, new model part | Achilles: penetration over damage |
| Ammo for the 17-pounder: Discarding sabot | pen 185, dmg 100, AP | | 30 + 140 | real | |

**Churchill** `churchill` (Allies, heavy, 1800 gold, ricochet 20 %, roof 19 mm; whole tree 410 XP + 1660 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Mk III hull | 102 / 76 / 51 | 720 | included | real | 102 mm on every mark before the VII |
| Hull 2: Mk X appliqué | 115 / 85 / 51 | 800 | 60 + 220 | real | Thickness of the real plates not found |
| Hull 3: Mk VII hull | 152 / 95 / 51 | 880 | 170 + 720 | real | Expensive on purpose; costs speed |
| Gun (starts with): QF 75 mm | dmg 100, reload 3.3 s, pen 80, AP | | included | real |  |
| Gun (option): 6-pounder | dmg 90, reload 3.8 s, pen 75, AP | | 60 + 220 | real, new model part | Anti-tank option: sabot rounds out-penetrate the 75 |
| Ammo for the 6-pounder: Discarding sabot | pen 120, dmg 75, AP | | 30 + 140 | real | |
| Gun (option): 95 mm howitzer | dmg 180, reload 7.1 s, pen 45, HE | | 60 + 220 | real | Close support howitzer |
| Ammo for the 95 mm howitzer: HEAT | pen 105, dmg 135, HEAT | | 30 + 140 | real | |

#### Tier 3 tanks

**Panther** `panther` (Germany, medium, 2800 gold, ricochet 10 %, roof 16 mm; whole tree 370 XP + 1460 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Prototype hull (VK 30.02) | 105 / 45 / 40 | 680 | included | prototype | 60 mm glacis |
| Hull 2: Ausf. D hull | 139 / 45 / 40 | 750 | 90 + 340 | real | 80 mm glacis |
| Hull 3: Ausf. G, thicker sides + Schürzen | 139 / 58 / 40 | 830 | 90 + 340 | real |  |
| Gun (starts with): 7.5 cm L/70 | dmg 150, reload 3.5 s, pen 150, AP | | included | real |  |
| Ammo for the 7.5 cm L/70: Tungsten-core shot | pen 185, dmg 130, AP | | 50 + 220 | real | |
| Gun (option): 105 mm howitzer | dmg 200, reload 6.9 s, pen 50, HE | | 90 + 340 | invented, new model part | 10.5 cm game fit (planned) |
| Ammo for the 105 mm howitzer: HEAT | pen 100, dmg 150, HEAT | | 50 + 220 | real | |

**Comet** `comet` (Allies, medium, 2600 gold, ricochet 10 %, roof 22 mm; whole tree 330 XP + 1250 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Cromwell-level front | 75 / 30 / 30 | 680 | included | real | 64-76 mm |
| Hull 2: Comet hull | 90 / 32 / 30 | 750 | 50 + 210 | real |  |
| Hull 3: Appliqué front | 105 / 40 / 32 | 830 | 90 + 310 | real | As on the up-armoured Cromwells |
| Gun (starts with): 77 mm HV | dmg 135, reload 3.1 s, pen 140, AP | | included | real |  |
| Ammo for the 77 mm HV: Discarding sabot | pen 178, dmg 120, AP | | 50 + 210 | real | |
| Gun (option): 95 mm howitzer | dmg 180, reload 6.2 s, pen 45, HE | | 90 + 310 | real, new model part | As on the Cromwell VI |
| Ammo for the 95 mm howitzer: HEAT | pen 105, dmg 135, HEAT | | 50 + 210 | real | |

**Tiger I** `tiger1` (Germany, heavy, 3400 gold, ricochet 20 %, roof 25 mm; whole tree 420 XP + 1870 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Pre-series hull, thin sides | 110 / 60 / 80 | 860 | included | invented | Sides from the VK 36.01; the front value is invented |
| Hull 2: Production hull | 125 / 80 / 80 | 950 | 90 + 410 | real | Game blend of the 100 mm hull and 120 mm mantlet |
| Hull 3: Henschel's bow plate | 140 / 80 / 80 | 1040 | 140 + 510 | prototype, new model part | Proposed in 1943, rejected |
| Gun (starts with): 8.8 cm L/56 | dmg 160, reload 4.3 s, pen 135, AP | | included | real |  |
| Ammo for the 8.8 cm L/56: Tungsten-core shot | pen 168, dmg 140, AP | | 50 + 270 | real | |
| Gun (option): 7.5 cm L/70 | dmg 150, reload 4.0 s, pen 150, AP | | 90 + 410 | prototype, new model part | Proposed Rheinmetall turret: more penetration, a little less damage |
| Ammo for the 7.5 cm L/70: Tungsten-core shot | pen 185, dmg 130, AP | | 50 + 270 | real | |

**Pershing** `pershing` (Allies, heavy, 3200 gold, ricochet 20 %, roof 25 mm; whole tree 520 XP + 2280 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: T25 hull | 109 / 60 / 45 | 810 | included | prototype | 76 mm sloped, 40 built |
| Hull 2: T26 / M26 hull | 147 / 70 / 51 | 900 | 90 + 380 | real | 102 mm sloped |
| Hull 3: Field armour (Super Pershing) | 160 / 70 / 51 | 990 | 140 + 480 | field mod, new model part | Welded boiler plates, 1945 |
| Gun (starts with): 76 mm M1A1 | dmg 140, reload 4.7 s, pen 108, AP | | included | prototype, new model part | Ordered for the T25, never fitted |
| Ammo for the 76 mm M1A1: HVAP M93 | pen 135, dmg 125, AP | | 50 + 260 | real | |
| Gun (upgrade): 90 mm M3 | dmg 170, reload 4.6 s, pen 140, AP | | 50 + 260 | real | The tank's own gun |
| Ammo for the 90 mm M3: HVAP | pen 195, dmg 150, AP | | 50 + 260 | real | |
| Gun (option): 105 mm howitzer | dmg 200, reload 7.9 s, pen 50, HE | | 90 + 380 | real, new model part | M45 close support version |
| Ammo for the 105 mm howitzer: HEAT | pen 100, dmg 150, HEAT | | 50 + 260 | real | |

**Jagdpanther** `jagdpanther` (Germany, tank destroyer (casemate), 3200 gold, ricochet 15 %, roof 20 mm; whole tree 490 XP + 2300 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: Hull on the prototype chassis | 105 / 45 / 40 | 720 | included | invented | Invented: no weaker Jagdpanther existed |
| Hull 2: Production hull | 139 / 50 / 40 | 800 | 90 + 380 | real | 80 mm sloped |
| Hull 3: 1943 specification hull | 165 / 60 / 40 | 880 | 260 + 1280 | prototype | Paper design, 100 mm sloped; expensive |
| Gun (starts with): 7.5 cm L/70 | dmg 150, reload 3.5 s, pen 150, AP | | included | invented, new model part | Invented on this hull |
| Ammo for the 7.5 cm L/70: Tungsten-core shot | pen 185, dmg 130, AP | | 50 + 260 | real | |
| Gun (upgrade): 8.8 cm L/71 | dmg 200, reload 4.7 s, pen 200, AP | | 90 + 380 | real | The best gun in tier 3 |

**M36** `m36` (Allies, tank destroyer, 3000 gold, ricochet 5 %, roof 8 mm; whole tree 290 XP + 1320 gold)

| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |
|---|---|---|---|---|---|
| Hull 1: M10 hull | 66 / 22 / 22 | 680 | included | real |  |
| Hull 2: Sherman hull (M36B1) | 94 / 38 / 38 | 750 | 90 + 360 | real, new model part | 187 built |
| Hull 3: Turret roof kit | 94 / 38 / 38 | 830 | 50 + 240 | real, new model part | Roof 8 -> 20 mm against arcing shells |
| Gun (starts with): 3-inch M7 | dmg 140, reload 3.7 s, pen 108, AP | | included | prototype, new model part | 76 mm class, prototype on this hull |
| Ammo for the 3-inch M7: HVAP M93 | pen 135, dmg 125, AP | | 50 + 240 | real | |
| Gun (upgrade): 90 mm M3 | dmg 170, reload 3.6 s, pen 140, AP | | 50 + 240 | real | The tank's own gun |
| Ammo for the 90 mm M3: HVAP | pen 195, dmg 150, AP | | 50 + 240 | real | |

#### Calculated duel check (square-on, every shot hits the front, ricochet averaged in)

Cell = German time to kill / Allied time to kill in seconds, fresh vs fresh | fully upgraded vs fully upgraded.

| Tier 0 | Stuart |
|---|---|
| Panzer II | 18 / 18 \| 20 / 23 |

| Tier 1 | Crusader | Matilda II |
|---|---|---|
| Panzer III | 20 / 22 \| 17 / 20 | 54 / 25 \| 36 / 23 |
| StuG III | 17 / 26 \| 14 / 26 | 22 / 31 \| 24 / 30 |

| Tier 2 | Sherman | Chaffee | M10 | Churchill |
|---|---|---|---|---|
| Panzer IV | 22 / 14 \| 21 / 20 | 13 / 16 \| 14 / 22 | 26 / 15 \| 18 / 18 | 90 / 16 \| 42 / 26 |
| Jagdpanzer IV | 14 / 17 \| 14 / 20 | 10 / 19 \| 10 / 26 | 14 / 15 \| 14 / 18 | 24 / 20 \| 24 / 30 |
| Brummbär | 22 / 35 \| 34 / 27 | 11 / 38 \| 11 / 38 | 34 / 18 \| 34 / 25 | 90 / 40 \| 90 / 53 |
| Luchs | 26 / 12 \| 32 / 12 | 14 / 13 \| 12 / 16 | 32 / 11 \| 22 / 11 | 356 / 13 \| 349 / 16 |

| Tier 3 | Comet | Pershing | M36 |
|---|---|---|---|
| Panther | 14 / 16 \| 18 / 19 | 21 / 24 \| 28 / 23 | 14 / 18 \| 18 / 18 |
| Tiger I | 17 / 22 \| 20 / 28 | 26 / 33 \| 32 / 32 | 17 / 26 \| 20 / 25 |
| Jagdpanther | 14 / 19 \| 18 / 25 | 21 / 28 \| 24 / 28 | 14 / 22 \| 18 / 22 |

Fully upgraded lower tier vs fresh next tier (time to kill, lower tier first):

| Lower tier, fully upgraded | Next tier, fresh | Seconds |
|---|---|---|
| Stuart | Panzer III | 23 / 22 |
| Panzer II | Crusader | 19 / 19 |
| Panzer III | Sherman | 20 / 14 |
| Crusader | Panzer IV | 20 / 17 |
| StuG III | Sherman | 14 / 17 |
| Matilda II | Panzer IV | 23 / 39 |
| Panzer IV | Comet | 21 / 16 |
| Sherman | Panther | 20 / 14 |
| Jagdpanzer IV | Pershing | 21 / 24 |
| M10 | Jagdpanther | 19 / 14 |
| Churchill | Tiger I | 53 / 30 |
| Brummbär | Pershing | 45 / 38 |

<!-- generated:end -->

## As built

(filled by each step)

### Step 0 `batch-tools` (2026-12-03)

Tools and an investigation; no numbers changed.

- **Duel:** `--jitter off|on|M,DEG` (on = 8 m / 20 deg; a seeded start offset per start place from a generator
  decorrelated from the match seed, `MatchSetup.start_jitter_*`, off by default so seeds and hashes are unchanged) and
  `--pairs on|off` (runs 2k / 2k+1 share seed and layout, the tanks swap seats). Lines: `results_by_face` (pen /
  partial / chip / ricochet per part and face), `ricochet_by_cause` (`cause` of the hit event, `geometric` until
  `ricochet-chance` adds it); summary: a's share with a Wilson 95 % interval, seat-0 share, pair counts. Same tank vs
  itself with jitter: 45-55 %; different tanks stay decided by data (m4_75 vs pz4h: 46 of 50 pairs to the M4).
- **Match:** per seat XP by reason / tier / family and time by family / tier (one mapping function,
  `MatchBatch.xp_source`: `crew_xp` until the run sees `tank_xp`, then `tank_xp` by family), gold by source per minute
  (wave, bounty, assist, depot, other, passive) and unspent gold per minute; summary per side: XP per minute by tier
  and family, gold per minute by source, unspent gold by minute and at minute 20.
- Keys and options: [ai_and_balance "As built"](ai_and_balance.md). The balance targets above can now be measured.
- **Why Germany never wins:** numbers, not a bug ([report](../reviews/germany_never_wins_2026-12-03/README.md), B274):
  the wave armoured car, Pz II vs Stuart at tier 0, tier 3 and the German TDs; no seat, tick-order, team or map-side
  bias. Measured before ADR 0052 and the new upgrade tree.

### Step 1.0 `pin-tests` (2026-12-03)

Test-only: no data, sim or game change. Tests that pinned live tank, gun, price and economy numbers no longer read
them from `res://data`:

- **Frozen data:** `tests/fixtures/data_snapshot/` was a copy of `data/` at 80c16f0 (before the overhaul; since `cleanup-old-paths` a copy at 62d5982, [below](#cleanup-of-the-old-paths-cleanup-old-paths-2026-12-04)), kept in step
  with the schema, never with the tuning ([its README](../../tests/fixtures/data_snapshot/README.md)). `tu-schema`
  updates it by hand when a key becomes required or is renamed, like `data_valid/`.
- **Helpers** (`tests/sim/economy_test_util.gd`): `EconomyTestUtil.snapshot_db()`, `snapshot_edited_db(mutate)`,
  `snapshot_edited_load(mutate)` for rule tests; `load_db()` / `edited_db()` / `edited_load()` stay the live data, for
  content tests only, which carry a `# live data on purpose: <why>` comment and assert structure (ids, relations,
  values > 0, counts derived from the data). Scratch copies go to a per-process `user://pl_tests_<pid>/` folder
  (`SimTestUtil.tmp_path`), so parallel suites in different worktrees no longer delete each other's copies (B266).
- **Retiring tests** (history: removed by `cleanup-old-paths`, [below](#cleanup-of-the-old-paths-cleanup-old-paths-2026-12-04)) kept passing on the snapshot and carried `# retires with <feature> (progression overhaul 1)`, feature
  one of `kits`, `engines`, `tier timers`, `gold gun lines`, `the old pen tables` (`grep -rn "retires with" tests`);
  some add `: <rule to re-home>`. The step that removes a feature deletes or rewrites those tests knowingly.
- **Moved:** `test_economy`, `test_data_economy`, `test_shop`, `test_tier3_tanks` (numbers), the real-tank parts of
  `test_loadouts`, the plan / gold / think-stagger tests of `test_match_bot` (the stagger pins became the snapshot's
  `STAGGER_OFF_HASH` / `STAGGER_ON_HASH`; `PINNED_HASH` stays on live data and is re-pinned by whoever changes data),
  and live numbers in `test_ability_hud`, `test_sandbox_settings`, `test_shop_view`, `test_shot_predict`,
  `test_variant_assembly`, `test_flat_pen`, `test_match`, `test_match_core`, `test_ballistics`. Split tests keep the
  exact numbers in a snapshot twin and a structural check on live data.
- **Proof:** the full suite on a scratch copy of `data/` with prices x1.3, HP x1.1, gun damage / reload / pen changed,
  the short 7.5 cm on HE, tier timers at 0, wave gold x3.5, bounty x2.2 and every kit and engine removed failed 67
  tests before this step; after it only `test_pinned_match_hash` fails there (by design).
- The sandbox tests reach the duel scene's private `_db` after `_ready` to use the snapshot (`duel.gd` loads
  `res://data` itself); see B268.

### Step 1a `tu-schema` (2026-12-03)

- **Schema and validator:** the keys of [Data schema](#data-schema) in `sim/data/data_db.gd` (one helper block after
  `_check_configuration`; round checks in the reference pass), reference tables in `data/README.md`, the reasons in
  [ADR 0053](../decisions/0053-tank-upgrade-tree-data-form.md). Live `data/` unchanged; `tests/fixtures/data_snapshot/`
  unchanged (no key became required). Extra rules beyond the first draft of the section: step 1 carries no armour / hp /
  mobility, at most one `upgrade` slot per tank, an unlockable round must be firable, round id `smoke` is reserved.
- **Fixture:** `tests/fixtures/data_valid/tanks/allies/test_tree.json` (not in a roster) + a second AP round
  `ap_tungsten` on `guns/test_gun_a.json`; tests in `tests/unit/test_data_upgrade_tree.gd` (one per error).
- **Converter** `tools/progression_convert.py` (`python3 tools/progression_convert.py [--in data] [--out
  out/progression_data] [--keep-kits] [--in-place] [--self-test]`; tests `python3 tools/progression_convert_test.py`,
  not part of `tools/test.sh`). Writes a full copy of the input with the draft numbers: gun damage / reload / magazine /
  default round / unlockable rounds (ids `apcr` for tungsten and HVAP, `apds`, `apc`, `ap_hv`, `heat`; the short 7.5 cm
  defaults to a new `he` round), three new gun files from templates with the historian's figures (`qf17`, `flak43_37`,
  `kwk38_l55_20_luchs`), per tank `price`, `reload_mult`, `hulls` (`hull_1..3`; step 1's armour / hp written to the top
  level; `mm = round(effective x cos(slope))`; the two roof kits 20 mm; kit `model_parts` / `shape` / `model` / speed
  multipliers on the steps the draft marks `have`, accumulated), gun lines (xp / fee / slot / tag, `price` = fee; new
  guns enter the stock configuration's line; a new stock gun demotes the old one to the upgrade; the Luchs' stock gun is
  replaced; Sherman `gun_76` E -> `stabilizer`), the economy (no `tier_unlock_min`, `tank_sell_frac` 0.6,
  `free_tank_price` 600, passive 1 / s, wave gold x3.5, bounty x2.2; skipped when `tank_sell_frac` is already set) and
  removes `upgrades.kits` / `engines` (unless `--keep-kits`). Keeps every key it does not own, idempotent, only clears
  an output dir it created (marker `.progression_convert`), writes `data/` only with `--in-place`. Its report
  `CONVERT_REPORT.md` lists the model stand-ins (21), what to check by hand (stale configuration names / notes /
  muzzles after a stock-gun change, stale `pen_mm_table_ref`) and what it does not do. Output validated green
  (108 files); `pz4h` and `kwk40_l43` untouched.
- **Left for the next tasks:** `tu-sim`: map round id -> kind before `Armour.resolve` and every `== "he"` / `"heat"`
  check (`duel_bot`, `shot_preview`, HUD, `tank_stats`, `sandbox_settings`); `GunDef` reads `kind` / `name`; a missing
  hull-step key falls back to the family (step 1), not the step before; `tier_unlock_min` absent must mean no timers;
  stop reading gun-line `price`; the HVAP E ability reads round `apcr`, which is now a paid unlock on the 76 / 90 mm
  (Pershing keeps E `hvap`: decide whether the ability needs the round owned). `tu-view-bots`: the `upgrade` slot is a
  configuration on some tanks (Sherman 76) and a gun entry on others (Pz III 5 cm); bot plans' non-stock `config`
  steps need XP after the flip: rewrite them as `gun` pins + `shop.upgrades` kinds. `tu-content`: run the converter,
  work through `CONVERT_REPORT.md` (stand-ins to BUGS, stale names / notes / muzzles, `ai/builds.json`,
  `view/duel.json default_loadouts`, the short 7.5 cm's flatter arc, the words-only speed penalties of the Brummbär
  and Churchill VII hulls), retire the kit / engine files, re-pin `PINNED_HASH`.

### Steps 1b-1d tu-sim (2026-12-03)

#### Part A (economy)

Sim only (`sim/economy/*`, `crew.gd`, `units.gd`, `depots.gd`); live `data/` unchanged and plays, hashes and logs exactly as before.
Part B (composition, hull steps, ammunition choice, loadout keys, reload share, round kinds) is the other half of this step ([below](#part-b-composition-and-tree-shop)).

- **Rules** (`EconomyRules.from_db`): `tier_unlock_min` optional; absent or all zeros = `tier_timers` false (then `tier_unlock_ticks`
  is six zeros, `Economy.tier_unlocked` true for tiers 0..5, `tier_unlock_in_s` 0.0). New `tank_sell_frac` (absent = -1.0, tanks cannot be
  sold; the sale is computed in integers with `tank_sell_permille`), `free_tank_price` (absent = 0), and the derived **`tank_xp_on`**: true when
  any tank file (sorted id order) has `xp` on a hull step, a configuration, a gun-line entry or a round of an entry's `ammo`. Without it no
  award, no `tank_xp` event and no hashed XP: live data is bit-identical (orchestrator's decision, 2026-12-03; [ADR 0054](../decisions/0054-tank-xp-switch-and-sale-worth.md)).
- **Tank XP** (`sim/economy/tank_xp.gd`, `TankXp`): `award` adds `crew.json xp[kind] * scale` to the **active family's**
  `OwnedFamily.xp` and sends `tank_xp {tank, family, amount, reason, xp}` (`xp` = the family total after). Independent of `crew_xp` and of the
  crew level cap; never touches crew XP. Needs `crew.json` (its `xp` amounts). Called from `Crew.on_damage` (HP actually removed, enemies only) and `Crew.on_kill` (kill XP, assist XP
  for the other enemies in `target.econ.damagers` within the crew's `assist_window_s`, id order) **before** their `crew_xp` early return, from
  `Units.destroy` (wave kill) and `Depots._flip` (capture). Order found: `Shells._apply_hit` calls `Economy.on_hit` (fills `damagers`) before
  `Crew.on_damage`; `Shells.step_all` calls `Crew.on_kill` after the whole phase; `Economy._pay_bounty` clears `damagers` later in
  `Match.step` step 6, so the economy record is complete and still there at kill time (`shells.gd` needed no change).
- **XP path per entry** (`Shop`): a configuration or gun-line entry with `xp` (+ `fee`) costs that tank XP of the active family + the fee in
  gold; its `price` is ignored. Every XP check is `OwnedFamily.has_xp(cost)`: `xp + XP_EPS >= cost` with a float tolerance of 1e-6 (not a game
  number), so accumulated damage fractions like 99.99999999 pay an upgrade of 100; spending is `xp = max(xp - cost, 0)`. New pure `Shop.xp_cost`; `Shop.price` returns the fee for such an entry. New reason **`xp`**, tested right
  before `gold`: configuration `unknown, planned, owned, xp, gold, cap`; gun `unknown, owned, requires, xp, gold`. Execute spends both and adds
  the fee to `OwnedFamily.fees_paid`; entries without `xp` cost their gold `price` as before (and do not touch `fees_paid`). `bought` gains
  `xp` (tank XP spent), `fee` (gold fee of an XP entry, 0 otherwise) and `family` on the tank / upgrade actions (`price` stays the gold spent).
  **The event log gains these keys on every data set**, old data included (xp 0, fee 0); the state hash does not change.
- **`sell_tank`** (`shop_id` = family): reasons `not_match, dead, out_of_range`, then `unknown` (no `tank_sell_frac`, or no such family),
  `not_owned`, `active`, `last` (`last` is a guard only, unreachable in play: the active family is always owned, so `active` answers first;
  a test corrupts the record to reach it). Value `Shop.tank_sale_value = floor(tank_sell_frac * Economy.family_sale_worth)`, where the sale base is the
  **real `price`** (0 for a free starter, so it sells for its fees only: selling a free tank and re-buying it for 0 would print gold otherwise)
  + `fees_paid` + old-path prices; execute pays it, erases the family (XP,
  upgrades and fees are lost; buying it again starts fresh) and sends `sold {tank, action, kind, id, family, gold_gained, gold, xp_lost}` (no
  `bought`). `Shop.price` is the negative value. The def does not change; caps count active tanks only, so nothing changes there.
- **Worth** (bounty; `Economy.family_worth(state, t, family)`): base (the tank `price`, or `free_tank_price` when the price is 0) + `fees_paid` + the
  `price` of every owned old-path upgrade (configurations / gun-line entries without `xp`, kits, engines). `worth_of` = the active family's;
  `bounty_of` unchanged in form. **The sale uses `Economy.family_sale_worth`**: the same, but the base is the real `price` (`free_tank_price` is
  a bounty / worth base only, never money back).
- **Offers**: `upgrade_offers` entries gain `xp`, `fee`, `slot` (data, else `stock` / `option`), `tag`; `price` of an XP entry is its fee; the
  dictionary gains `tank_xp`. `tank_offers` entries gain `sell_value` (0 unless owned, not active and sellable) and `sell_reason`.
- **`OwnedFamily`** gains `xp: float`, `fees_paid: int` and, as placeholders for part B, `hull_step: int`, `rounds: Array[String]` (keys
  `"<configuration>/<gun>/<round>"`), `gun_ammo: Dictionary` (`"<configuration>/<gun>"` -> round id). They are hashed only when one is not its
  default (`has_tree_state`, a `"tree"` marker then all fields, dictionary keys sorted), so `GOLDEN_SPREAD_ZERO_HASH`, `PINNED_HASH`,
  `STAGGER_OFF_HASH` / `STAGGER_ON_HASH` did not move.
- **Bots**: a refusal `xp` is skipped like any non-gold refusal in `_upgrade_action`; bots did not buy XP entries yet (they do since `tu-flip`, [below](#steps-1e-1h-tu-flip-data-flip-shop-tree-bots-loadouts-2026-12-03)). The `reserve_gold`
  behaviour without timers that part A first described is superseded: see [Tier timers off in live data](#tier-timers-off-in-live-data-timers-off-2026-12-03).
- **Tests**: `tests/sim/test_tank_xp.gd`, `tests/sim/test_shop_tree.gd`, `tests/sim/test_bot_no_timers.gd`,
  `tests/unit/test_economy_rules_tree.gd`; data helper `EconomyTestUtil.tree_db` (snapshot with `pz2` XP entries, no timers, sell 0.6, free 600).
- **Left for part B / later:** the hull, round and ammo shop actions and their `xp` costs, `hull_step` / `rounds` / `gun_ammo` writers,
  the `upgrade_offers` hull line and rounds, stopping to read the gun-line `price` of XP entries in the validator, the UI of `sell_tank` / `xp`
  (`tu-view-bots`: `game/ui` reads `tier_unlock_ticks` in `economy_hud.gd`, which stays six zeros without timers).

#### Part B (composition and tree shop)

Sim only again (`sim/tank`, `sim/combat`, `sim/ai`, `sim/economy`, `sim/core/match.gd`); live `data/` unchanged and plays, hashes and logs exactly as before
(`GOLDEN_SPREAD_ZERO_HASH`, `PINNED_HASH`, `STAGGER_OFF_HASH`, `STAGGER_ON_HASH` did not move; `tu-flip` re-pinned `PINNED_HASH` with the flip).

- **Round id -> kind** (`GunDef`): `ammo` is keyed by **round id**. `AmmoDef` has `id`, `kind` (data `kind`; else the id when it is `ap` / `he` / `heat`; `apcr`
  and any unknown id fall back to `ap`, the validator requires `kind` for other ids; `GunDef.round_kind_of_data`) and `name` (data `name`, else the kind in
  capitals). `GunDef.kind_of(round_id)` (a round the gun has: its kind; else the id when it is a kind name, `smoke` stays `smoke`, anything else `ap`) and
  `round_name(round_id)`. `ammo_def` / `pen_of` / `base_damage` take the round id; **"" (the new default) = the loaded round (`default_ammo`)**, it was `ap`
  before (identical on live data: every gun's loaded round is its only or its `ap` round with multiplier 1). `Armour.resolve` still takes a **kind**; `Armour.expected`
  (`expected_vs_tank`, `expected_per_face`) takes a round id and maps it. Shells keep carrying the **round id** in `shell.ammo` (events, hash); the kind is looked up
  through `shell.gun`. Sites mapped: `Armour.expected`, `Shells._hit_tank` and `_damage_unit`, `ShotPreview.predict_hit` / `_unit_result`, `BotUnitGun.structure_hit_damage`,
  `DuelBot` (the HE fire gate and `_shot_falls_short`: `gun.kind_of()`). Left as is on purpose: the HVAP E ability keeps reading the round `apcr`
  (`Abilities`, `DuelBot.AMMO_APCR`), `Gun.update` / `UnitFire` set `shell.ammo` to a round id, `game/` goes through `Armour.expected` (no behaviour breaks for any round
  id; the HUD labels `hud.gd ammo_label`, `tank_cluster.gd ammo_label` and `sandbox_settings.gd` still print the upper-cased id: `tu-view-bots` should show `round_name`).
- **Loadout keys** `hull` and `ammo` (`TankConfigs.LOADOUT_KEYS`, `loadout_problems(t, loadout, tank_ids, guns)`): `""` or absent = step 1 / the default round. Problems: a
  hull id not in the tank's `hulls` (or a tank without hulls), a round that is neither the fitted gun's default (needs the optional `guns` dictionary id -> data,
  `TankDef.check_loadout` and the validator's `default_loadouts` pass it) nor in that gun-line entry's `ammo`. `TankDef.loadout` has both keys (default ""); `batch.gd`
  follows through `LOADOUT_KEYS` (no change needed). New helpers `TankConfigs.hulls`, `hull_index`, `entry_rounds`.
- **Composition order** (mobile and deployed def alike): family -> configuration -> gun -> **hull step** -> kit -> engine -> crew. A step **replaces** the family's
  `armour` (whole block), `hp`; multiplies `mobility` (the configuration's `_apply_mobility`, shared); lays `shape` over `shape.hull / turret / muzzle` after the gun's
  `shape_override` and before the kit's; sets `model.hull` / `model.turret` and appends `model_parts` before a still-fitted kit's. A key the step does not set stays the
  family's (and the configuration's), **never the step before's**. Work on a copy: db data and shared defs are never mutated. **Reload share**: the configuration's
  `reload_mult`, else the family's, else 1, multiplies `reload_s` (the magazine reload of a magazine gun; the deployed gun: the block's `reload_mult` x the tank's).
  **Ammo**: the loadout round becomes `default_ammo` (the deployed gun only if it has the round). A step's `shape.muzzle.barrel_length_m` wins like a configuration's (B105).
- **`Match.def_key`** appends `|hull=<id>` / `|ammo=<id>` only when set; `_recompose` / `_equip` / `_sync_deploy_defs` already pass the whole seat loadout to both defs, the HP
  fraction is kept (`_equip`). The `equipped` event's `loadout` has `hull` / `ammo` only when set (old logs stay identical). **Hash**: `TankState.hash_into` adds the hull and
  ammo strings only when non-empty; the per-seat state is `OwnedFamily.hull_step` / `rounds` / `gun_ammo` (hashed under part A's `tree` marker). `OwnedFamily.last` carries 6 keys
  now (still 4 hashed).
- **Shop** (`ACTIONS` / `KINDS` current):
  - `buy_upgrade` **`hull`** (`shop_id` = a step id): reasons in order `unknown` (no such step, or a tank without hulls), `owned` (index <= `hull_step`), `requires` (not the
    next step), `deployed`, `xp`, `gold`. Spends XP + fee (`fees_paid += fee`), `hull_step` = index, loadout `hull` = id (fitted at once; the highest owned step is always the fitted one,
    no going back), `full_hp` false.
  - `buy_upgrade` **`ammo`** (`shop_id` = a round id of the fitted gun, or `"<gun>/<round>"` for another gun of the active configuration's line): `unknown` (gun not on the line, or the round
    not in that entry's `ammo` list), `owned` (the gun's default round, or already in `rounds`), `requires` (the gun is not owned), `deployed` (only the fitted gun), `xp`, `gold`. The fitted
    gun's round is loaded at once (loadout `ammo`, `gun_ammo["<cfg>/<gun>"]`); another gun's is only owned (no `equipped`).
  - **`equip_ammo`** (free; `shop_id` a round id of the fitted gun, `""` = default): `unknown`, `not_owned`, `owned` (already loaded), `deployed`. The default round is the empty loadout key.
  - Swapping a gun or configuration (`equip_gun`, `equip_config`, `buy_upgrade` gun / configuration) loads that gun's remembered round (`OwnedFamily.round_for_gun`: `gun_ammo` while still
    owned, else the default). `switch_tank` restores `fam.last` (hull and ammo included); `buy_tank` starts on step 1, the default round.
  - **`deployed`** (artillery mode) is answered **inside `Shop.check`** at its place in the order (not by `Abilities.shop_refusal`, which stays for tank / gun / configuration changes
    and before `unknown`); `Shop._deploy_blocked` = the Deploy status exists (deploying, deployed, packing). A hull change is refused while not mobile (it changes HP / the hit box).
  - A gun-line entry's `price` is never read when it has `xp`; hull steps and rounds have no `price` at all (`price()` returns the fee, `xp_cost` the XP).
  - `Economy.setup_tank`: a seat set up on hull step k owns steps 1..k (`hull_step` = k - 1); a seat set up with a round other than the default owns and has it loaded.
  - Events: `bought` for hull / ammo with `{kind, id, family, xp, fee, price (= fee)}` (`id` = the sent `shop_id`); `equip_ammo` sends `bought` with price 0, `xp` 0, `fee` 0 like every equip; `equipped`
    follows when the def changed.
- **`upgrade_offers`** (existing fields unchanged) adds: `hulls: [{kind: "hull", id, name, tag, step (1-based), xp, fee, owned, fitted, next, action ("buy_upgrade" / "" once owned), reason}]`
  (empty without hulls), top-level `hull` (fitted step id, "" without hulls) and `ammo` (round id loaded in the fitted gun), and on **every gun entry** `rounds: [{kind: "ammo", id, shop_id,
  name, round_kind, pen, damage, xp, fee, owned, loaded, default, action ("buy_upgrade" / "equip_ammo" for the fitted gun's owned rounds / "" for an owned round of a gun that is not fitted), reason}]`,
  the default round first (free, owned). `shop_id` = what `buy_upgrade` / `equip_ammo` sends: the plain round id for the fitted gun, `"<gun>/<round>"` for another gun of the line. `pen` is the data
  `pen_mm`, `damage` = gun damage x the round's multiplier, `name` = data name else the kind in capitals.
- **Splash XP**: `Shells._hit_tank` serves direct hits and splash, so a blast calls `Crew.on_damage` and, for a kill, `Crew.on_kill` (after the phase): `TankXp` pays damage XP (for the HP removed) and kill XP
  (`tests/sim/test_splash_xp.gd`); no code change was needed.
- **Tests**: `tests/unit/test_compose_tree.gd` (kinds, hull layer and fallback, reload share, deployed def, ammo, loadout checks, `def_key`), `tests/sim/test_hull_ammo.gd` (reasons, spending, HP fraction, rounds
  per gun, deployed refusal, switch, setup ownership, sale, shared defs, offers, a scripted match run twice), `tests/sim/test_splash_xp.gd`; helpers `EconomyTestUtil.hull_db` (`tree_db` + hulls and rounds on `pz2`)
  and `fixture_edited_db`.
- **For `tu-view-bots`**: the panel reads `hulls` and each gun's `rounds` from `upgrade_offers`; a round click sends `buy_upgrade` kind `ammo` with `shop_id`, or `equip_ammo`; the label of the loaded round is
  `GunDef.round_name(loadout ammo or default)`; bot plans `hull` / `gun` / `ammo` use the same actions (`Shop.check(..., remote: true)` answers `xp` / `gold` / `requires`); sandbox / batch loadouts may
  now carry `hull=` and `ammo=` (`TankConfigs.LOADOUT_KEYS`). **For `tu-content`**: a converted tank keeps `loadout.ammo` ids from its gun file; the E ability HVAP still needs a round with id `apcr` on the
  fitted gun (it is a paid unlock on the 76 / 90 mm: the ability does not check ownership); re-pin `PINNED_HASH` when the data flips.
- **Still the old path** (all removed since by [`cleanup-old-paths`](#cleanup-of-the-old-paths-cleanup-old-paths-2026-12-04)): kits and engines (their shop kinds, `upgrades.kits` / `engines`, their offers), gold gun lines and gold-priced configurations (entries without `xp`).
- **Where a per-seat stat modifier layer (items) fits**: in `compose` right after the hull step and the kit / engine, before `apply_crew`, as a pure function of `(def, modifiers)` applied to the
  freshly composed copy; the modifiers come from the seat (`Match._seats[i]`, like `crew_ranks`) and enter `def_key` only when non-empty (as hull / ammo do), so seats without items still share defs
  and an upgrade makes a new def (`_recompose`) instead of mutating a shared one. Flat then percent then caps are applied to the numbers of the copy (`max_hp`, `plates`, `roof_mm`, `gun.pen_mult` /
  `damage`, `gun.reload_s`, speeds, traverse) in that order.
- **Splash only for HE-kind rounds** (decided, fix round): `Shells._splashes` also needs `shell.gun.kind_of(shell.ammo) == "he"`; a deployed gun loaded with a listed HEAT / AP round makes its direct
  hit (with its own kind) and no `splash_hit` (`tests/sim/test_splash.gd`).
- **Same def, different key and hash (harmless)**: `hull: ""` and `hull: "<step 1 id>"` (and `ammo: ""` and the default round's id) compose the same def, but `def_key` and the state hash differ, so those two seats do not share a def.
  `last.hull` / `last.ammo` of an `OwnedFamily` are not hashed themselves: `hull_step` / `gun_ammo` cover them.
- **Open**: (1) `Abilities.shop_refusal` does not list hull / ammo (the shop answers them), so a panel must use the offer's `reason`. (2) A tank change keeps nothing but `last` per family: the remembered round of a gun lives in `gun_ammo`.

### Tier timers off in live data (`timers-off`, 2026-12-03)

(History: the timer code this section describes was removed by `cleanup-old-paths`, [below](#cleanup-of-the-old-paths-cleanup-old-paths-2026-12-04).)

An early piece of `tu-content`, after David's play ("timer for buying tank is still there"). No price, income or other number changed.

- **Data:** `data/economy.json` no longer has `tier_unlock_min` (key removed rather than zeroed: the sim already reads absent as no
  timers, the tree fixture `EconomyTestUtil.tree_db` does the same, and nothing is left to tune; it is also dropped from `estimated`).
  Every tier can be bought from the start when gold and the team caps allow it. (The frozen snapshot of the time kept its timers.)
- **UI** (`game/ui`): with `EconomyRules.tier_timers` false the shop's tier row labels read just "Tier N" (no "open", no "unlocks in
  m:ss") and the economy HUD sends no "Tier N unlocked" toast. The timer code paths stayed for data with timers (the snapshot tests) until `cleanup-old-paths` removed them.
- **Bots** (`BotShopper.reserve_gold(state, gold)`): reserving the plan tank's price at all times stopped every item buy and halved the
  upgrades (3-run 3v3 lanes_02 light/short 12 min: items 24 -> 0, upgrades 21 -> 9). Without timers the bot now reserves only once its
  gold plus the passive income of `shop_save_window_s` reaches that price; with timers nothing changes. After the fix: items 38,
  upgrades 30, tank buys 33 (35 with timers), first tank (all tier 1) at 110-239 s (183-290 s with timers), tier 2 median 503 / 589 s
  (allies / germany; 480 / 659 with timers), 15 of 18 seats reach tier 2 in 12 min (17 of 18), unspent gold median 1075 at the end
  (980), no `shop_refused`. The bots' plans buy tier 1 before tier 2 and no tier 3 inside 12 minutes; pacing waits for the data flip
  and the balance step. Test: `tests/sim/test_bot_no_timers.gd`, `tests/unit/test_shop_view.gd`
  (`test_without_tier_timers_no_tier_notice_and_no_tier_countdown`).
- **For `tu-view-bots`:** the timer branches in `shop_panel.gd` (`_update_tanks`), `economy_hud.gd` (`_tier_flags`, tier notice),
  `shop_model.gd` (`reason_text` tier_locked, `newly_unlocked`) and `hud.json` (`tier_notice`, `tier_locked` texts) can go when the
  snapshot tests retire; `reserve_gold` uses passive income only (not depots or kills), a cautious estimate.

### Steps 1e-1h `tu-flip` (data flip, shop tree, bots, loadouts; 2026-12-03)

The planned sub-steps `tu-view-bots` and `tu-content` in one landing: the live data plays the upgrade trees.

- **1f, the flip** (`python3 tools/progression_convert.py --in-place`, its report kept outside `data/`): every tank but `pz4h` has 2-3 hull
  steps (`hull_1..3`), XP + fee gun lines (`slot`, `tag`, rounds), the draft gun damage / reload / reload share, three new gun files (`qf17`,
  `flak43_37`, `kwk38_l55_20_luchs`), prices, `tank_sell_frac` 0.6, `free_tank_price` 600, the income shift. `data/kits/` and `data/engines/`
  are deleted; the old code paths and the `retires with` tests stay (they run on the snapshot). Converter fixes: speed penalties and the M36B1
  hull model come from tables in the converter, a re-run keeps kit-derived step keys, its tests read the snapshot.
- **Hand checks** (decided by the orchestrator, all values `estimated` where not real):
  - the six configurations named for their old stock gun are renamed for the line ("3.7 cm KwK 36 -> 5 cm KwK 39 L/60", "2-pdr -> 6-pdr",
    "2 cm KwK 38 -> 3.7 cm FlaK 43", "76 mm -> 90 mm M3", "7.5 cm KwK 42 L/70 -> 8.8 cm PaK 43/3 L/71", "M36 Jackson (3-inch -> 90 mm M3)");
  - muzzles: a configuration's `shape.muzzle` beats every gun of its line (B105), so it was removed where it described the old gun (pz3,
    pershing, jagdpanther, m36) and the gun files carry the length (`kwk36_l45_37` 1.87, `kwk42_l70` 5.26, `kwk39_l60` 3.2); the cases the schema
    cannot express (no per-entry muzzle) are a BUGS row;
  - Sherman `gun_76` and Pershing `gun_90` carry E `stabilizer` (placeholder): no tank carries E `hvap`; HVAP is the round `apcr` on `m1a1_76`
    and `m3_90`; the Panther keeps `kwk_105_pz4` as an option entry of `long_75` (the planned `howitzer_105` configuration is removed);
  - the short 7.5 cm (`kwk37_l24`, default round `he`): `shell_speed_mps` 110 -> 140, `gravity_mult` 8.6 -> 6.5 (leaves at about 8 deg instead
    of 17, no longer lobs over a wall; the bots still treat it as a lob gun);
  - speed penalties: Brummbaer hull 2 `speed_mult` 0.95, hull 3 0.90, Churchill VII (hull 3) 0.90. The Brummbaer's "lighter mount, faster
    reload" XP step is left out (no data key). Its `deployed` block is multipliers (0.6 damage, 1.5 reload): deployed reload 9.7 x 1.15 x 1.5 = 16.7 s;
  - notes that quoted old reloads / damage / "HEAT-only" were rewritten; stale `pen_mm_table_ref` tables are marked old references.
- **Model stand-ins:** no new models; `tests/unit/test_model_stand_ins.gd` assembles every tank x configuration x gun x hull step (145
  loadouts, 51 on the nearest barrel) and checks barrel and muzzle; it found and fixed two muzzle offsets in `game/view/variant_assembly.gd`
  (casemate stand-ins, the Jagdpanther's L/70). The stand-in list is a BUGS row (art leftovers).
- **1e, shop tree** (`game/ui/upgrade_tree.gd` view model, `shop_panel.gd`, texts and sizes `hud.json shop.tree` / `shop.sell`): the Upgrades
  tab lists hull steps, configurations (when more than one), the guns of the active configuration with their rounds indented, then the old kit /
  engine buttons (snapshot data). Columns: name | numbers (hull: effective F / S / R and HP with the change against the step before, speed
  penalty, from `TankDef.compose` per step; gun: damage, reload incl. the reload share, pen; round: pen, damage) | tag | "XP have / cost" | gold
  | state (Fitted / Loaded, owned = Equip / Load, Buy, or grey with the sim's reason in words). A click sends `buy_upgrade` / `equip_gun` /
  `equip_config` / `equip_ammo`. Header "Tank XP N". Tanks tab: "Sell: N gold" under owned tanks not driven, second click within `confirm_s`
  sends `sell_tank`. HUD: the loaded round by `GunDef.round_name` (B283), "TANK XP N" in the cluster's crew-pick slot (a waiting pick wins),
  an "upgrade ready" toast once per upgrade when XP and gold allow it (checked with `remote` so it also comes away from the HQ), toasts for
  `xp` / `active` / `last` / `sold`. Enemy plates already showed the enemy's loaded round.
- **1h, loadouts:** the sandbox / start panel has Hull and Round selectors for tree tanks (kit / engine rows only for families that still
  have them); `SandboxSettings.Seat` carries `hull` / `ammo` (before, `--loadout-player hull=` was dropped). `--loadout-a full|fresh|hull=..|ammo=..`
  in `tools/batch.sh duel` and `full` in the duel CLI; `full` = last hull step + the line's `upgrade` gun + its default round
  (`TankConfigs.full_loadout` / `resolve_full`, pure helpers), explicit keys win.
- **1g, bots** (`sim/ai/bot_shopper.gd`, `data/ai/builds.json shop.upgrades`): after the plan tank, the role's list is walked (light `gun, ammo,
  hull, hull`; medium / td `hull, gun, ammo, hull`; heavy `hull, hull, gun, ammo`), each occurrence one purchase; the first candidate
  `Shop.check` accepts is bought; one refused for `xp` / `requires` / `owned` / `cap` / `deployed` is skipped (waited out, never sent), one short
  of gold is saved for. The reserve rule of `timers-off` is unchanged. **Upgrade trips** (`BotShopper.trip_ready`, used by `match_bot.gd`):
  a bot also drives back when a hull / gun / round upgrade is buyable. Bots never deploy (no bot rule; no upgrade while the Deploy status is on).
- **Hashes:** `PINNED_HASH` re-pinned once after the rebase on `match-items` (-9199138395688246768 -> -8700885221322307137); the snapshot's
  stagger hashes did not move.
- **Tests:** `test_model_stand_ins`, `test_upgrade_tree`, `test_loadout_tree`, `test_bot_upgrades`, `test_items_hull_steps` (stat items with
  hull steps: HP fraction, armour caps, Alt plate, items kept through a sale); live-data tests assert structure.
- **First batches (report only, no tuning; David's page and notes: `review/progression_overhaul_2026-12-03/`):**
  - match, lanes_02 3v3 light waves short range, 20 min, 6 runs: median tier 1 / 2 / 3 at 3.2 / 12.4 / 16.3 min (35 / 29 / 5 of 36 seats;
    Germany 3.6 / 14.1 / 19.7 with 1 seat at tier 3) against the 3-4 / 8-9 / 13-15 target: tier 2 waits on tank XP more than on gold. Upgrades
    per seat (hull / ammo / gun / configuration) Allies 2.2 / 1.2 / 0.4 / 0.3, Germany 2.4 / 1.9 / 0.7 / 0.5; stat items 4.9 / 5.6. Gold per
    seat-minute about 365: passive 16-17 %, depots about a third, waves + bounty + assist 51 %. Unspent gold at minute 20 about 970 (median).
    Kills Allies 47 / Germany 31. No match ended (HQ never hit; the old lanes_01 baseline timed out too); 0 `shop_refused`, 0 bot errors.
  - duels (`--jitter on --pairs on --runs 40`, head-on): full vs fresh of the same tank 100 % (target >= 75 %); pz2 full vs pz3 fresh 40 % (on
    target); pz4g fresh vs m4_75 fresh 0 %: the Pz IV G's stock short 7.5 cm HE (pen 55) pens none of 156 front hits on the M4 and HEAT still
    loses (B-row); panther fresh beats pershing fresh 100 % but panther full loses to pershing full 12 %; tiger1 vs churchill stalls (4
    time-outs). The tables are in the balance step's input (`out/` of the task, summarised here).
- **Left for the old-path cleanup task:** the kit / engine code paths (`TankDef` kit / engine layers, `Shop` kinds `kit_*` / `engine`,
  `upgrades.kits` / `engines` in the validator, their offers and panel buttons, `DataDB._load_kits` / `_load_engines`), gold-priced gun lines and
  configurations, the tier-timer branches (`economy_rules`, `shop_panel` / `shop_model` / `economy_hud`, `hud.json tier_notice`), the bot
  kinds `engine` / `kit_*`, and every test tagged `retires with` with `tests/fixtures/data_snapshot/` rules re-homed.

### Step 3 `match-items` (sim, 2026-12-03)

Draft by the implementer; the UI and the bots' item plans are separate tasks. The tank-upgrade parts of `shop.gd` / `bot_shopper.gd` are `tu-flip`'s.

- **Data** (`data/items.json`, all estimated; the form is in [data/README.md](../../data/README.md)): `slots` 6; new kind `stat` (passive) in three forms: component
  (`price`), combined item (`components` x2 + `recipe_price`), level item (`from` + `level` 2 / 3 + `level_price`; `next` on the lower level is optional and checked).
  `ItemDef.price` of a stat item is its **full price**, derived once by `EconomyRules` (component price; recipe + components; level price + lower level), so worth,
  bounty and sale use it. Top-level `caps`. Items: the 11 components of 350, Spall liners I-III (400 / 700 / 1000, the damage-reduction item of
  [ADR 0052](../decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md), no recipe yet), Assault kit, Tank hunter's rounds and Tuned running gear
  (recipe 300, level II 900 each). Hardened steel, Deflector plates, Better gunsight optics and Gun crew drill came with `ricochet-chance`
  ([below](#ricochet-items); until then `ricochet_own` / `ricochet_target` were reserved names the validator refused).
- **Layer** (`sim/tank/stat_mods.gd`, `StatMods`): built from the seat's sorted item ids, applied by `TankDef.compose(..., deployed, items)` **after the hull step, kit and
  engine and before `apply_crew`**, on the fresh copy (compose builds new data and a new `GunDef`; nothing shared is touched). Per stat and value: `(base + flat) * (1 + pct)`,
  then the cap against the tank's own value (positive: `min(new, base * (1 + cap))`; `reload` / `damage_taken` negative: `max(new, base * (1 + cap))`), never below 0.
  Armour: every face and the roof (slope unchanged), per face. HP: `roundi`, at least 1. Speed: flat in m/s on the forward top speed, reverse and acceleration scale by the
  same ratio. Hull turn: flat in deg/s on the standing rate, the moving rate scales by the ratio; traverse in deg/s. Reload, damage, shell speed: on the composed gun (the
  deployed gun too). Pen: `GunDef.pen_add_mm`, `pen_pct`, `pen_capped`, `pen_cap_frac`, evaluated in the one place `GunDef.pen_of` per round (the cap is against that round's own
  pen), so shells, previews, HUD and bots all see the boosted value; unchanged bit for bit with no items.
- **Damage taken**: `TankDef.damage_taken_mult` (1.0 without items). `Shells._hit_tank` (direct hit and splash) does `damage = roundi(damage * mult)` right after Brace
  (`Abilities.modify_damage`), only when the mult is not 1.0. Predictions that include it: `Armour.expected` (so `expected_vs_tank`, `expected_per_face`, tank stats, the
  armour outline, threat cue, `DuelBot` through `expected`) and `ShotPreview.predict_hit`. Not applied (Brace is not either): wave-unit hits (units carry no items); every other prediction goes through `Armour.expected`.
- **Match**: the seat keeps `"items"` = sorted ids of the carried stat items (absent when none). `def_key` appends `|items=<ids>` only when non-empty; `_compose_seat`
  passes it to both the mobile and the deployed def. After a `buy_item` / `sell_item`, `Match._sync_items` compares the carried list with the seat's, recomposes
  (`_recompose`) and keeps the HP fraction like `_equip` (`clampi(roundi(frac * max), 1, max)`, a changed max hp cancels a running repair kit with reason `swap`); a reload in progress
  carries over as a fraction of the new reload time. A tank change (`_equip`) and a respawn keep the items (the seat keeps them). No new hashed state: the slot ids are hashed already.
- **Shop** (no new action): `Shop.item_plan(rules, econ, id)` -> `{cost, consumes}`. A combined / level item costs its recipe / level price + the plan of every part not held;
  a part held (lowest slot of that id) is consumed and costs nothing; missing parts are planned the same way, recursively. `Shop.price("buy_item")` is that cost. Reasons in
  order `unknown, owned, gold, slots_full`: `owned` = the item is carried **or a higher level of its line is carried**; `slots_full` only when empty slots + consumed slots < 1.
  Execute empties the consumed slots, then the item goes to the lowest empty slot; `bought` has `consumed` (slot indices) when there were some. `sell_item` pays `floor(full price * sell_frac)`.
  `item_offers` entries gain `full_price`, `cost`, `consumes`, `stats`, `components`, `from`, `next`, `level` (`price` = full price); `inventory` entries gain `level` and `stats`.
- **Worth**: `Economy.worth_of` (bounty) = family worth + the full price of every carried stat item. Repair kits and binoculars did not count and still do not. `family_sale_worth`
  (the tank sale) does not include items.
- **Choices**: a stat item at most once; a combined item stacks with its own components (sum, then cap); buying the whole recipe from nothing is allowed (DotA style); a flat bonus on a
  low value is cap-limited (Track links: +8 mm on a 10 mm roof gives +3 mm, the cap 30 %); levels replace the lower level's bonus (absolute numbers). Spall liners have no recipe yet.
- **Hashes**: `GOLDEN_SPREAD_ZERO_HASH` and the stagger hashes (snapshot) unchanged; `PINNED_HASH` re-pinned (slots 4 -> 6 in the live data, hashed).
- **Tests**: `tests/unit/test_stat_mods.gd` (stacking, caps, pen per round, shared data, deployed, full prices, validator), `tests/sim/test_stat_items.gd` (shop, recipes, slots, sell,
  hp fraction, death / tank change, deployed in a match, damage taken per face and splash, worth, offers, determinism); `EconomyTestUtil.items_db` / `stat_items`.
- **Bots (2026-12-03)**: `ai/builds.json` `shop.stat_items` = `{role: [goal ids]}` (the plan role of the bot; first guesses, estimated; validator `_check_ai_stat_items`: stat items only, no duplicates).
  `BotShopper._item_action` buys the `items` consumables as before, then `_stat_item_action`: the first goal not *covered* (carried, a higher level of it, or an item built from it: its parts
  count as done) is the one worked on; the bot buys it when `Shop.check` allows it and the gold above `reserve_gold` pays `Shop.price`, else the cheapest affordable missing part (component,
  lower level; recursive), else it waits (later goals do not jump the queue); a goal refused for another reason (`slots_full`) is skipped. Items stay behind the tank and the upgrades in
  `next_action`. Tests: `tests/sim/test_bot_stat_items.gd`.
- **UI** (part B): shop Items tab (`shop_panel.gd` `_rebuild_items_page` / `_update_items`, helpers in `shop_model.gd`: `item_sections`, `effect_text`, `item_state`, ...): one row per
  recipe (part + part -> combined -> level II), the parts without a recipe by stat, the Spall liners chain, consumables, then the inventory (six cells, click sells, value shown).
  Effect text comes from `stats` with templates in `data/view/hud.json shop.items`; the footer shows what this tank pays now ("650 gold, uses Sandbags"), "in slot N", "higher level owned",
  "slots full", "need N more". HUD: six cluster slots with short names (`hud_layout.json cluster.items.short_names`) and level pips; the Alt overlay has an "ITEMS" bonus block (a compact block at the left screen edge above the item rail since ADR 0058, [Dock HUD](controls_camera.md#dock-hud-shop-redesign-2026-12-06)) (plain
  sum per stat, before caps); the HP bar, the stat strip and the enemy Alt plate read the composed def, so they show the boosted values. `controls.json item_keys` 1-6; pressing a stat
  item's key is silent (`item_refused.passive` is ""; this also silences the old Binoculars toast). Tests: `tests/unit/test_shop_items_view.gd`, `test_hud_layout.gd`, `test_shop_view.gd`.
- **Left**: the four ricochet items (`ricochet-chance`); the bots' item rule (see the fix round); B286-B289.

#### Step 3 fix round (2026-12-03)

- `Match._sync_items` does not rescale `reload_left_s` between two rounds of a magazine burst (`mag_left > 0` on a magazine gun: the wait is `mag_interval_s`, no item changes it); the
  magazine reload and a single-shot reload keep their fraction of the new `reload_s`. The deploy swap (`_swap_deploy_def`) still rescales in every state (unchanged).
- `ShotPreview.predict_hit` applies `damage_taken` (doc and test). `EconomyRules.stat_caps` is gone: `StatMods` reads the caps from the data, the one source. `ItemDef.MAX_CHAIN_DEPTH`
  names the chain guard. The validator refuses `components: [x, x]`. `_check_buy_item` gates `owned` on `passive or stat`.
- **Bots**: `ai/builds.json shop.stat_items_reserve_plan_tank` (optional bool, absent = false = the old rule; live true): a stat item is bought only from the gold above the full price of the plan
  tank the bot waits for (`BotShopper._save_cost`), from the first tick. Consumables keep the normal rule. Batch (4 runs 3v3 lanes_02 light short 15 min, seed 1): 24 of 24 seats reach tier 2
  (mean first tier-2 time 584 s, median 559 s; before: 18 of 24 with stat items), but stat items nearly vanish (1 bought in 24 seats), because a bot always has a next plan tank to
  save for. The bot items need a softer rule (e.g. reserve only for the next tank of tiers 1-2, or only within a gold window of it) in the balance step.

### Step 2 ricochet-chance (2026-12-03)

#### Rule, draw and events

Stage 1 (sim rule, draw, events, prediction outputs; items, Brace, HUD and bots are later stages). [Section 4](#4-ricochet-chance) is the rule; as built:

- **Data** (`rules/armour.json`, all optional, **absent = off**: empty table, chance always 0, no draw, so data without the keys keeps every hash; fractions, 0.20 = 20 %):
  `ricochet_chance_by_class` {heavy 0.20, td_casemate 0.15, medium 0.10, light 0.05, td 0.05, support 0.10}, `ricochet_chance_floor_frac` 0.5, `ricochet_chance_max` 0.45. `support` (the
  engineer / howitzer configurations) is not in David's table: 0.10 is an assumption, listed in `estimated` with the rest. Validator: table keys = `DataDB.ROLES` + `td_casemate`, values and
  the two scalars in [0, 1]. `ArmourRules` reads them (`ricochet_chance_by_class`, `ricochet_chance_floor_frac`, `ricochet_chance_max`).
- **Class** (`ArmourRules.class_chance(role, casemate)`): key `<role>_casemate` when the tank is a casemate and the table has it (the casemate TD), else the role (a casemate heavy, the
  Brummbaer, is a heavy); 0 when the table has no such key.
- **Front** (`ArmourRules.counts_as_front(face, h_rad)`): the front face, or a side / rear hit at or above `face_bonus_max_angle_rad`; the exact cases `face_mult` gives the front multiplier
  (`face_mult` now calls it, behaviour unchanged). Square side / rear and the roof: never.
- **Pure helpers** (`Armour`, next to `resolve`, which is unchanged): `ricochet_chance(own, effective_mm, pen, optics, rules)` = `clamp(max(own * min(1, eff / pen) - optics, own * floor_frac), 0, max)`
  (0 when `own <= 0`; `pen <= 0` = no overmatch); `own_ricochet(def, rules, extra = 0.0)` = class chance + `TankDef.ricochet_add` + `extra`;
  `hit_ricochet_chance(res, pen, face, h_rad, ammo_kind, own, optics, rules)`: 0 for `he`, for a result that is already a geometric `ricochet`, and for a hit that is not a front hit.
- **Fields** (default 0; Brace and the items below set them): `TankDef.ricochet_add` (own points from items, `ricochet_own`), `GunDef.ricochet_optics` (points removed from the target's chance,
  `ricochet_target`), `AbilityMods.ricochet_add` (Brace). No code copies a `TankDef` / `GunDef`: `TankDef.compose` builds new ones, so nothing had to be carried over.
- **Draw** (`Shells._hit_tank`, direct hits only): after the pen spread draw, the damage spread draw and `Armour.resolve`, and only when the chance is above 0, **one** `state.rng.randf() < chance`; on a
  success the result becomes `ricochet`, damage `roundi(base_damage * ricochet_damage_mult * face_mult)` (0 today), before `Abilities.modify_damage` / `after_hit` and the crew XP, which see `ricochet`.
  The chance uses the **drawn** pen and `res.effective_mm`; `own` = class + `def.ricochet_add` + the target's `mods.ricochet_add`; `optics` = the shooter's gun `ricochet_optics`. A geometric
  `ricochet` from `resolve` is decided first and makes no draw. HE (direct or splash), splash (no draws at all), wave units and structures (`_damage_unit`: no class) never draw.
- **Events**: `shell_hit` on a tank gains `ricochet_chance` (the chance that applied, 0.0 when none) and, on a ricochet, `cause` `geometric` (the angle rule) or `chance` (the draw). A wave unit /
  structure `shell_hit` gains `ricochet_chance` 0.0 and `cause: "geometric"` on a ricochet. `splash_hit` unchanged. Events are not in the state hash. `tools/duel_batch.gd` already counts
  `ricochet_by_cause` from `cause` (a ricochet without one counted as `geometric`): no change needed.
- **Predictions** (sim only): `Armour.expected(..., own_extra = 0.0)` gains `ricochet_chance` (the round's nominal pen, `gun.ricochet_optics`, `own_ricochet(tank, rules, own_extra)`); `damage` stays the
  damage if the shot does not bounce. `expected_vs_tank` and `expected_per_face` pass `target.mods.ricochet_add` (Brace shows); `expected_per_face` shows 0 for a face turned away (`visible`
  false: its h of 90 deg would count as glancing), a glancing visible side shows the chance. `ShotPreview.predict_hit` gains `ricochet_chance` (the shooter's prepared round, target mods and the
  shooter's optics included); `predict_unit_hit` / `predict_structure_hit` (`_unit_result`) 0.0.
- **Hashes**: `GOLDEN_SPREAD_ZERO_HASH` and the stagger hashes (snapshot, no keys) unchanged. `PINNED_HASH` (live data, the table on) **did not move**: the 60 s all-bot match has no AP / HEAT front hit on a tank, so no draw is made (checked: `test_pinned_match_hash` passes unchanged). A
  4-run duel (`pz4h` vs `m4_75`, headon) shows `ricochets by cause: chance`.
- **Tests**: `tests/sim/test_ricochet_chance.gd` (class lookup, front rule and the exact border, overmatch scaling and the half floor, optics, the cap, HE / geometric / splash / units / structures never,
  one draw, same seed same bounces, a statistical check, items / Brace / optics in the hit, predictions, the shipped keys and the validator).

#### Brace

Stage 2 (task `ricochet-chance`, sim + data; the bot condition and the HUD text are the other coders'). Heavy Q is now **+25 ricochet points for 4 s**: `data/abilities.json`
`brace.params` = `{duration_s: 4, ricochet_add: 0.25}` (the `partial_damage_mult` key is gone from the live data). `AbilityMods.compute` sets `m.ricochet_add = max(m.ricochet_add,
params.ricochet_add)` (strongest-of: a second Brace status does not add to the first); `Armour.own_ricochet` adds it to the class chance and the item points, the overall maximum
0.45 and the optics floor then apply in `Armour.ricochet_chance` as for any hit. `Shells._hit_tank`, `Armour.expected_vs_tank` / `expected_per_face` and `ShotPreview.predict_hit`
already read `target.mods.ricochet_add` (stage 1), so the draw and every prediction show it. Damage results are no longer scaled by Brace (a splash never drew a ricochet, so
a braced tank takes the same splash).
**Legacy path**: `AbilityMods` still reads `partial_damage_mult` when the key is present (`Abilities.modify_damage`, partials x0.75), commented `legacy (snapshot data)`:
`tests/fixtures/data_snapshot/abilities.json` keeps the old params and the two stagger hashes in `test_match_bot.gd` run on it; remove the branch with the other old paths.
**Validator** (`DataDB._ABILITY_PARAMS.brace`): `duration_s` plus `ricochet_add` (fraction, optional) and / or `partial_damage_mult` (fraction, optional); one of the two is required.
The AI condition `front_threat` {`recent_s`, `front_arc_deg`} has its schema line in `AI_ABILITY_CONDITIONS`.

#### Ricochet items

`StatMods` implements `ricochet_own` (added to `TankDef.ricochet_add` of the composed def) and `ricochet_target` (added to `GunDef.ricochet_optics` of the composed gun; the deployed
def goes through the same compose, so the deployed gun has it too); `StatMods.RESERVED` is gone, both are in `STATS`. **Flat only** (`StatMods.FLAT_ONLY`: a `pct` is a validator
error), values are fractions of chance (0.04 = 4 points). **Absolute caps** (`StatMods.ABSOLUTE`, the one exception to the relative cap rule because the tank's own value is 0):
`new = clamp(base + flat, 0, cap)`; `caps.ricochet_own` 0.15, `caps.ricochet_target` 0.10 in `data/items.json` (estimated). The overall chance maximum stays in armour.json.
Items (all estimated; component 350, recipe 300, level II 900 over level I like the others):

| Id | Form | Effect |
|---|---|---|
| `deflector_plates` | component | `ricochet_own` +0.04 |
| `gunsight_optics` ("Better gunsight optics") | component | `ricochet_target` +0.04 |
| `hardened_steel` / `hardened_steel_2` | `extra_plating` + `deflector_plates` / level II | armour +10 % / +16 %, `ricochet_own` +0.06 / +0.10 |
| `gun_crew_drill` / `gun_crew_drill_2` | `ready_rack` + `gunsight_optics` / level II | reload -8 % / -13 %, `ricochet_target` +0.06 / +0.10 |

The draft's "the gun settles 15 % faster" is **not built**: `StatMods` has no stat for the aim settle / bloom recovery and none was invented (open: a design decision).
Tests: `tests/sim/test_ricochet_items.gd` (stat layer, absolute caps, validator, the hit and prediction with items and Brace, determinism, recipes, the shipped numbers).
**Hashes**: `GOLDEN_SPREAD_ZERO_HASH`, the stagger hashes and `PINNED_HASH` (live data, the 60 s all-bot match) did not move with the Brace and item data (checked with `test_match_bot`: 31 pass).

#### Prediction sites (HUD)

Every place that predicts a hit shows the ricochet chance from the sim's prediction (`ricochet_chance` of `Armour.expected*` / `ShotPreview.predict_hit`), in whole percent, **only above 0** (data without the table looks exactly as before). The view holds no rule: `game/` prints what the sim returns. Texts are data (`data/view/hud.json`, `hud_layout.json`).

| Site | What it shows |
|---|---|
| Reticle readout (`SpreadPreview.result_text`, `spread_preview.texts.bounce`) | the suffix `" · %d %% bounce"` after a pen / partial / chip number: `PEN 118 % · 96 · 12 % bounce`, `74 % · 31 · 10 % bounce`, `CHIP · 6 · 45 % bounce`. A geometric `RICOCHET` keeps its text; units and structures have chance 0 (no suffix). Colour and place unchanged; the text is rebuilt when the chance changes (`Hud._aim_key_of`, now a `Vector4i`). |
| Alt plate (`InfoPlates.content`, `info_plates.bounce_label` / `bounce_format`) | a third group on the PEN / DMG row, `BNC 14 %`: an **ally's own** front chance (class + items + Brace), an **enemy's** front chance **against your gun** (round, optics, its Brace; square-on). Absent at 0. |
| Own stats in the tank cluster (`TankCluster._poll_stats`, `cluster.stats.labels.bounce`) | the same `BNC 20 %` part between DMG and speed, the own chance (Brace included). |
| `TankStats.of` | `bounce` (what the plate shows), `bounce_own`, and per face `bounce` (your gun against that face square-on; 0 off the front). |
| Sandbox tank readout (`SandboxSettings.tank_readout`) | `, bounce N %` at the end of the first line (own class + item chance, `Armour.own_ricochet`), only above 0; not folded into the armour line, which would overflow the 1080p pause menu (`test_ui_pixels`). Since 2026-12-06 (B296, [ADR 0057](../decisions/0057-david-answers-2026-12-06.md)). |
| Hit log (`HitFeedback.log_line`, `hit_marker.texts.bounce`) | a ricochet with event `cause` `chance` reads `BOUNCE`, a geometric one `RICOCHET`. The floating marker, effects, camera kick and sounds are the same ricochet cue for both. |
| Shop Items tab / Alt "ITEMS" block (`ShopModel.effect_parts`, `shop.items.effects`) | `ricochet_own` `+4 % own bounce`, `ricochet_target` `-4 % target bounce` (`flat_scale` 100 / -100: the stats are fractions, the target stat takes points off the tanks you hit); item slot short names Deflect / Optics / Steel / Drill (`cluster.items.short_names`). |
| Armour outline | a small `N %` label beside the nose while the enemy that sets the front strip's colour has a chance above 0 against the own front (`Armour.expected_per_face` `ricochet_chance`, Brace included; `outline.bounce_format` / `bounce_label`); absent at 0, for side and rear, with no enemy in sight, or when dead. Since 2026-12-06 (B296). |
| Threat cue | a small `N %` at each chevron's tip: the chance this gun's shell bounces off the face it hits (`ThreatCue.verdict_for` `bounce`; `threat_cue.bounce_*`); absent at 0. Since 2026-12-06 (B296). |

#### Bots

Stage 2 (task `ricochet-chance`, `sim/ai/` + `data/ai/abilities.json`); details in [ai_and_balance "Bots and the ricochet chance"](ai_and_balance.md#bots-and-the-ricochet-chance-progression-overhaul-step-2).

- `DuelBot._evaluate` / `_with_lob` return `ricochet_chance` and a `hit_dmg` of `damage x (1 - ricochet_chance)`; the fire gate, `_best_frac` and the flank gain read it, so a front shot on a
  tank with a chance is worth less (HE and wave units never have a chance). `result` stays the plate's geometric result: a predicted `ricochet` is refused as before, a chance bounce never is.
- The target's own chance is read like the HUD shows it: class and items from its def, its Brace points copied from the visible enemy onto the bot's ghost (`_see_target_mods`); my own Brace
  counts in the angling score (`_prepare_self_ghost`). No rng.
- Brace: `data/ai/abilities.json` `brace` = `{when: front_threat, recent_s: 2.0, front_arc_deg: 35}` (first guesses, `estimated`); `BotAbilities` `front_threat`: the nearest visible enemy is in
  fire range within `front_arc_deg` of the bot's heading and the bot was hit, or an enemy in sight was seen firing, within `recent_s`.
- Chance keys absent: every `hit_dmg` is the old value (x 1.0), so the stagger hashes and `GOLDEN_SPREAD_ZERO_HASH` do not move.

#### Verification (Full, 2026-12-04)

Tester PASS (suite 2414 / 2414, old hashes unchanged, byte-identical repeat batches, 45 deg border, one draw only, cap / floor probes; 100 000 direct hits: M4 -> Tiger 19.96 % at 20 %,
Tiger -> M4 5.04 % at the 5 % floor). Reviewer: no must-fix (doc fixes and the validator's flat > 0 check done; B297, B299). Playtester (Claude, Xvfb): readout, Alt plate, hit log, Brace 20 -> 45 % all
as described. Batches (100 runs, head-on, jittered, paired, before = 1b0c040): front hits bounced Tiger 19.2 %, Churchill 19.4 % (23.5 % with Brace), casemate Jagdpanzer IV 15.1 %, M4 4.9 %,
Stuart / Luchs 3.7 / 2.7 %; median time to kill x1.01 / x1.14 / x1.01 (target: 5-20 % for heavies, fewer for others, never above x1.5: met). Evidence: `review/ricochet_2026-12-03/`, A45.
Leftovers: B296-B299.

### Cleanup of the old paths (`cleanup-old-paths`, 2026-12-04)

A refactor: the code and tests of what the overhaul replaced are removed; live data plays, hashes and logs as before.

- **New frozen snapshot:** `tests/fixtures/data_snapshot/` is now a copy of `data/` at **62d5982** (the new format: hull steps, XP + fee
  gun lines, rounds; no kits, engines, tier timers; Brace `ricochet_add`), replacing the pre-overhaul copy of 80c16f0 ([its
  README](../../tests/fixtures/data_snapshot/README.md)). Same rules as before: kept in step with the schema by hand, never refreshed from
  retuned data. Every rule test that ran on the old copy runs on it with its declared numbers updated; the snapshot's
  `STAGGER_ON_HASH` / `STAGGER_OFF_HASH` were re-pinned once (code unchanged, data changed). `PINNED_HASH` and `GOLDEN_SPREAD_ZERO_HASH`
  did not move. The `retires with` tags are gone: the rules they named that still exist were moved onto the new path (hull steps, XP + fee
  gun upgrades, rounds) before the old tests were deleted (net -28 test functions in this step). `tools/progression_convert_test.py` reads its
  old-format input from `git archive 80c16f0 data`.
- **Tier timers:** `EconomyRules.tier_unlock_ticks` / `tier_timers`, `Economy.tier_unlocked` / `tier_unlock_in_s`, the `tier_locked` reason,
  `unlock_in_s` in `tank_offers`, the timer branch of `BotShopper.reserve_gold` (the no-timer rule of `timers-off` is now the only rule), the
  shop panel's "open / unlocks in" labels, `ShopModel.newly_unlocked` / `mmss`, the economy HUD's tier toast and the `hud.json` texts
  `tier_notice` / `tier_locked` are gone. `tier_unlock_min` in an economy file is a validator error ("retired (tier timers were removed by
  the progression overhaul, ADR 0050)"). The sentence about the key in `data/economy.json`'s `note` is left for the balance task (live file).
- **Kits and engines:** the `DataDB` loaders, schemas and checks, the kit and engine layers of `TankDef.compose`, the loadout keys `kit` /
  `engine` (`LOADOUT_KEYS`, `def_key`, the `equipped` event's `loadout`), the shop actions `equip_kit` / `equip_engine` and `buy_upgrade` kinds
  kit / engine (now `unknown`), their offers, worth and `OwnedFamily` lists, the bot kinds `engine` / `kit_front` / `kit_side`, the sandbox /
  loadout panel / shop panel rows and `hud.json` texts, and the tools' kit loops and `--keep-kits` are gone. Retired with a clear validator
  error ("retired (kits and engines were removed by the progression overhaul, ADR 0050; their contents are hull steps)"): a `kits/` or
  `engines/` folder, `upgrades.kits` / `engines`, `exclude_kits` / `exclude_engines`, the three bot kinds and the loadout keys `kit=` / `engine=`
  (also in `tools/batch.sh`). **State hash:** `TankState.hash_into` and `OwnedFamily.hash_into` still feed the constant empty values the
  retired slots always had, so every state hash stays comparable; the `equipped` event's `loadout` and the duel batch lines lost the
  always-empty `kit` / `engine` keys. The `pz4h` sandbox readout no longer prints "Kit: no kit" / "Engine: no engine upgrade".
  `TankConfigs.family_ids` stays: the modeller scripts in `assets/source/tanks/` (`look_shots.gd`, `check_variants.gd`, `check_textures.gd`)
  still call it for kit loops on the removed `data/kits/` (BUGS row).
- **Gold gun lines** (step 4): `Shop.config_price` / `gun_price` / `gun_entry` / `_gold_of` / `_has_xp_entry`, the gold branches for entries
  without `xp`, `TankXp.config_has_xp` / `gun_has_xp`, the old-path sums of `Economy` worth (worth = base + `fees_paid` + items), and the
  `upgrades.guns` form (`TankConfigs.list`, validator) are gone. Every non-stock built configuration / gun-line entry needs `xp` + `fee` on
  every tank; `upgrades` in a tank file is an error ("retired (gold gun lines were removed ..., use configurations with xp + fee)"). The
  `price` key on configurations and gun-line entries is optional and never read (live tank files still carry it: B316). `pz4h`, the
  duel-only tank without configurations, keeps the implicit configuration. **Stays** (not old paths): `EconomyRules.tank_xp_on` and
  `OwnedFamily.has_tree_state`, so data without any `xp` still plays and hashes as before tank XP.
- **Old Brace and leftovers** (step 5): `AbilityMods.partial_damage_mult` and `Abilities.modify_damage` (a validator error now:
  "retired (Brace adds ricochet points since ADR 0050; use ricochet_add)"; `ricochet_add` required), the `demolition_shot` params line,
  the dead `legacy_ids` entry `apcr_burst` (the `legacy_ids` mechanism stays for the E-ability redesign), the obsolete
  `--spread-preview=` argument, the stale `GunDef` header and the shop's `button_w_px` / `button_h_px` texts. `Shop.ACTIONS` / `KINDS` went
  with step 3. **Stays:** the `hvap` E ability and its `apcr` plumbing (abilities are redesigned later), `data/guns/kwk40_l43.json`
  (research notes, named by the art spec), the one-off converter `tools/progression_convert.py`, the round-level `splash_radius_m` key
  (validated, not read by the sim: B317).
- **Proof and counts:** before any change, fixed-seed runs on 62d5982 were recorded (`tools/batch.sh duel` pz4g-m4_75, pz4h-m4_75 with
  `--jitter on --pairs on`, panther-pershing with `--loadout-a full`, 20 runs each, seed 1; a 2-run 8-minute 3v3 `lanes_02` match;
  `validate_data.sh`). After each step the same commands ran on the step's code with the start commit's data held fixed (a scratch
  worktree: the task's code, every data file not changed by the task restored to 62d5982): every match line byte-identical, every duel
  line identical except the always-empty `loadout_a/b.kit` / `engine` keys, the validator summary without "0 kits, 0 engines";
  `PINNED_HASH` and `GOLDEN_SPREAD_ZERO_HASH` unchanged throughout. Suite 2460 -> 2440 tests; code lines sim -723 / +240,
  game -259 / +45.

