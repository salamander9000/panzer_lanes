# Roster, abilities and team vision proposal

> **Note (2026-12-01):** conversions with their own role and hull are now **their own families** (own tank, price and
> configurations), not configurations of the chassis family: Jagdpanzer IV, Brummbär, M10 (built), M32, M36,
> Bergepanther, Jagdpanther, Jagdtiger, FV4005 (planned)
> ([ADR 0026 amendment 2026-12-01](decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks)).
> Engineer variants that keep the hull stay configurations. The tables below still show the older grouping;
> [data/rosters](../data/rosters/germany.json) is the current list.

**Date:** 2026-11-29  
**Status:** **Adopted as the first-step draft roster** (David, 2026-11-30; [ADR 0026](decisions/0026-roster-families-configurations.md)):
US/UK only for now, prototypes up to ~1955 at tiers 4-5 (labelled), families bought per tier with configurations
inside. Lineups, abilities, call-ins and every number will be tuned; "open" and "candidate" items stay open. The
[roster JSON](../data/rosters/germany.json) is rewritten from this.

**How to read it:** “Direction” records what David settled in the discussion, not what the game ships.
Roster tables capture the latest surviving lineups. Gun fits and E abilities are suggested loadouts unless noted;
**candidate** means inclusion is still open. T5 is a proposal, not a separately finalized lineup.

## Roster direction

- Design the long-term roster to work even at **10v10**. This is a roster design target, not authorization to
  change implemented team sizes or caps. In core tiers, especially **T2–T4**, aim for **at least eight meaningful
  configurations per side**, not eight unique models and not a hard maximum. T1 introduces role branches;
  T0 is deliberately tiny and rare T5 is deliberately smaller. Gaps below the core target are real gaps,
  not reasons to pad the grid.
- Let each family branch only as far as the choices justify. A different gun, playstyle, or equipment-plus-E
  package can count. Tiny historical differences (e.g. L/43 vs L/48) and generic armour/engine stat adjustments
  don't automatically count. No requirement for three builds per tank.
- **One chassis family, one tier**, including its TD and recovery derivatives. A higher-tier purchase gets
  a genuinely new chassis, not a resold variant. Older owned or unlocked tanks remain usable; buying equipment
  or call-in upgrades never changes a chassis's tier.
- No playable halftracks; keep driving consistent across the roster. Wheels weren't explicitly banned, but no
  wheeled player vehicle is proposed here. This is about player tanks, not a change to AI waves.
- Latest playable Allied direction is **US/UK, no USSR roster**. History inspires the designs, but play comes
  first. Label invented fits and conversions as fiction; distinguish canceled designs and prototypes from
  service vehicles. Early Cold War prototypes are a **proposed extension**, not a silent change to 1940–45.
- Share running gear and builders where possible, but budget real modelling work for different turrets,
  casemates and hulls. See [visible upgrades](decisions/0024-upgrades-change-the-model.md) and the
  [model variants workflow](decisions/0025-model-variants-parts-glb.md).

**Damage direction:** A healthy T0 should not automatically die to one ordinary direct howitzer hit, even on
a penetration. Tune projectile speed, reload, direct damage and blast together; a long reload doesn't excuse an
automatic one-shot. This is a balance goal, not a hard damage-cap rule. Calibre alone confers no one-shot
privilege on late weapons either. Tier placement, numeric balance and ability effects remain tunable.

## Shared Q, configurable E

| Role | Shared Q | Intended effect |
|---|---|---|
| Light / scout | Sprint | Temporary speed and acceleration boost; can't fire while active. |
| Medium | Smoke Screen | Local sight screen; shells pass through. |
| Heavy | Brace | Reduces partial-penetration damage, not invulnerability. |
| Tank destroyer (TD) | Ambush | Stationary concealment; moving or firing breaks it. |
| Support | Repair Aura | Nearby allied repair. |

**E** is the suggested signature of a tank or configuration; variants can share it or swap it. No extra
gun-cycling buttons. Effects, cooldowns, crew-level gates and numbers are not locked. In the tables,
**Vision Port Shot** is the suggested blinding shot; see [team vision](#team-vision-and-blindness) for what
“blinded” means here. Compare the current [crew and abilities spec](specs/crew_abilities.md).

### Suggested E vocabulary

These are reusable gameplay effects, not claims that every represented vehicle had historical equipment
with the same capabilities. “Demo Shot” below means “Demolition Shot.”

| E | Suggested effect |
|---|---|
| Observe | Extend spotting while stationary; moving ends it. No seeing through cover. |
| Stabilizer / Moving Fire | Temporarily reduce moving inaccuracy; no change to penetration or reload. |
| Quick Lay | Temporarily recover accuracy faster after manoeuvring or turning the hull. |
| Vision Port Shot | Prepare an aimed shot that can briefly blind on a qualifying frontal hit. Exact hit requirements remain open. |
| Precision Shot | Prepare a lower-dispersion shot, without a blindness effect. |
| HVAP | Limited enhanced-penetration shots, requiring compatible gun/ammo data; not guaranteed penetration. |
| Smoke Dischargers | Local mutual sight screen for disengaging or relocating; shells still pass through. |
| Smoke Shell | Place smoke at an aimed location rather than only around the tank. Avoid redundant Q/E smoke effects. |
| Fighting Withdrawal | Temporarily improve reverse mobility to leave a firing position. |
| Demolition Shot | Enhanced emplacement damage, not additional tank damage. |
| Rapid Construction | Accelerate the next construction job. |
| Recovery Assist | Help a nearby willing ally withdraw; movement assistance, not a second repair aura or forced displacement. |
| Steady Advance | Temporarily improve moving accuracy for a slow frontline vehicle. |
| Secondary Gun | Fire the Maus's secondary 75 mm without resetting the main gun's reload; a proposed new mechanic. |

## T0 — Starter lights

Settled starter direction: two chassis and four loadouts total. Both tanks have Q Sprint.

| Side | Family | Loadout | Suggested E |
|---|---|---|---|
| Germany | Panzer II | 20 mm autocannon | Observe |
| Germany | Panzer II | 37 mm cannon (**fictional fit**) | Observe |
| Allies | Stuart | 37 mm cannon | Stabilizer |
| Allies | Stuart | Turreted twin .50 Browning (**fictional fit**) | Stabilizer |

Observe extends vision while stationary; Stabilizer improves moving accuracy. The twin .50 must have useful
play against other starters, including side/rear opportunities under game armour, rather than being helpless.
No Crusader or BT-7 at T0.

## T1 — First role branches

| Side | Family | Loadout | Role | Suggested E |
|---|---|---|---|---|
| Germany | Panzer III | 50 mm | Medium | Vision Port Shot |
| Germany | Panzer III | Short 75 mm | Medium | Quick Lay |
| Germany | Panzer III | Engineer (**game conversion**) | Support | Rapid Construction |
| Germany | StuG III | Short 75 mm | TD | Quick Lay |
| Germany | StuG III | Long 75 mm | TD | Smoke Dischargers |
| Germany | StuG III | StuH 42, 105 mm assault howitzer | TD | Demo Shot |
| Allies | Crusader | 57 mm / 6-pdr | Medium | Quick Lay |
| Allies | Crusader | 3-inch CS | Medium | Quick Lay |
| Allies | Matilda II | 40 mm / 2-pdr | Heavy | Steady Advance (moving accuracy) |
| Allies | Matilda II | 3-inch CS | Heavy | Smoke Shell |
| Allies | Matilda II | Scorpion | Support | Rapid Construction |
| Allies | Lee-derived | T40/M9 GMC, 3-inch (76 mm) tracked prototype (**candidate**) | TD | Open; Fighting Withdrawal suggested |

Six German configurations; five Allied plus one candidate. T40/M9 would replace the removed SU-76. It is a
fully tracked Lee-based prototype, **not** the M3 GMC halftrack. Marder was replaced by StuG for roster/model
reasons, not because of its controls: Marder is fully tracked. Sd.Kfz. 251 and other playable halftracks are
excluded. All three StuG-family loadouts use Q Ambush for now. No new scout chassis at T1; T0 scouts stay
usable. Early heavy asymmetry (Allied Matilda, no German heavy) is intentional and needs playtesting.

## T2 — Main roster opens up

| Side | Family | Loadout | Role | Suggested E |
|---|---|---|---|---|
| Germany | Panzer IV | Short 75 mm | Medium | Quick Lay |
| Germany | Panzer IV | Long 75 mm (L/43 and L/48 count as one choice) | Medium | Vision Port Shot |
| Germany | Panzer IV | 105 mm howitzer (**game fit**) | Medium | Demo Shot |
| Germany | Panzer IV | Engineer (**game conversion**) | Support | Rapid Construction |
| Germany | Panzer IV | Jagdpanzer IV, long 75 mm | TD | Smoke Dischargers |
| Germany | Panzer IV | Brummbär, 150 mm | Heavy (game role) | Demo Shot |
| Germany | Luchs | 20 mm | Light | Observe |
| Germany | Luchs | 50 mm (proposed fit; game realization) | Light | Fighting Withdrawal |
| Allies | Sherman | 75 mm | Medium | Stabilizer |
| Allies | Sherman | 76 mm | Medium | HVAP |
| Allies | Sherman | 105 mm howitzer | Medium | Demo Shot |
| Allies | Sherman-derived | M10, 3-inch | TD | Fighting Withdrawal |
| Allies | Sherman-derived | M32 recovery vehicle (cannon fit **fictional** if needed) | Support | Recovery Assist |
| Allies | Churchill | 75 mm (VII) | Heavy | Steady Advance |
| Allies | Churchill | 95 mm CS (VIII) | Heavy | Smoke Shell |
| Allies | Chaffee | M24, 75 mm | Light | Stabilizer |

**Eight base choices each.** David placed **both Luchs and M24 Chaffee at T2, not T3**. Chaffee takes the
Allied scout slot instead of re-tiering Stuart. No Soviet T-34/76; Cromwell isn't required by this lineup.
Despite the Panzer II designation, Luchs uses the distinct VK 13.03 chassis, not a refitted T0 Panzer II F.
Its proposed 50 mm armament should not be presented as a production fit or wholly invented concept; exact
turret design and prototype/build status need verification before art or data work.

**Additional Sherman-family candidates:** Jumbo 75/76, Firefly 17-pdr, and M36 Jackson 90 mm belong here if
included. None returns as a T3/T4 purchase. Inclusion, balance and how many meaningful choices to count
remain open; these aren't automatically added to the eight base choices.

**Model and history notes:**

- The short 75 is historical on Panzer IV F/F1. If retaining the exact late G chassis for it, label that
  pairing as a game fit. Don't use “G” as if every family gun fit were historically correct for it.
- Sherman 76 needs a different turret and large-hatch hull for a faithful fit. The historical 105 fit used
  a welded hull rather than the existing M4A1 cast hull: choose an extra hull or label the game abstraction.
  M10 and M32 need different upper structures even if their family tooling is shared.

## T3 — Core choice gaps remain

> **Built 2026-12-02/03** (task tier3-tanks, [progression](specs/progression.md#tier-3-tanks-data-2026-12-02), models
> in [art_style](specs/art_style.md#tier-3-models-2026-12-03)): ids `tiger1` (replaces `tiger_i`), `panther`,
> `jagdpanther`, `comet`, `pershing`, `m36`, **one stock configuration each** (long 75, 88, 77, 90 mm). Still planned:
> the Panther 105 mm fit, the Tiger breakthrough preset, the Pershing engineer, the Bergepanther, the Avenger.
> The M36 (no slot in the table below) is built at T3 as its own family, as the note at the top says.

| Side | Family | Loadout | Role | Suggested E |
|---|---|---|---|---|
| Germany | Panther | Long 75 mm | Medium | Vision Port Shot |
| Germany | Panther | 105 mm (**game fit**) | Medium | Demo Shot |
| Germany | Panther | Bergepanther recovery vehicle (cannon fit **fictional** if needed) | Support | Recovery Assist |
| Germany | Panther | Jagdpanther, 88 mm | TD | Fighting Withdrawal |
| Germany | Tiger I | 88 mm gunfighter preset | Heavy | Quick Lay |
| Germany | Tiger I | 88 mm breakthrough preset (equipment + E) | Heavy | Smoke Dischargers |
| Allies | Comet | 77 mm (sole medium family here) | Medium | Moving Fire (Stabilizer-style movement dispersion; game abstraction) |
| Allies | Pershing | 90 mm | Heavy | HVAP |
| Allies | Pershing | Engineer (**fictional conversion**) | Support | Recovery Assist |
| Allies | Avenger | British 17-pdr (**candidate**) | TD | Open |

Germany has **six** choices, assuming the two Tiger I presets play meaningfully differently; merge them if the
difference is cosmetic or just small stat changes. David rejected the IV/70 here because Jagdpanzer IV already
belongs to T2; Jagdpanther takes the slot.

Allies have **three plus one candidate**, not eight. Avenger is a possible replacement for SU-100, not
separately approved; confirm the choice, historical fit and model cost. No T-34/85, T-34/100, SU-122 or SU-100;
no Sherman, Jumbo, M36 or AVRE slot here. Neither side buys a new light at T3; keep T2 scouts viable. Leave
the core-choice shortfall open rather than inventing filler.

## T4 — Latest lineup, subject to era policy

| Side | Family | Loadout | Role | Suggested E |
|---|---|---|---|---|
| Germany | E 50 | 88 mm (paper chassis, game-designed fit) | Medium | Vision Port Shot |
| Germany | E 50 | 105 mm howitzer (**game fit**) | Medium | Demo Shot |
| Germany | Tiger II | Long 88 mm | Heavy | Quick Lay |
| Germany | Tiger II | 105 mm assault (**fictional fit**) | Heavy | Demo Shot |
| Germany | Tiger II | Jagdtiger, 128 mm | TD | Precision Shot |
| Germany | Tiger II | Engineer (**fictional conversion**) | Support | Recovery Assist |
| Germany | VK 16.02 Leopard | 50 mm (canceled design, game realization) | Light | Smoke Dischargers |
| Germany | VK 16.02 Leopard | 75 mm (**fictional conversion**) | Light | Observe |
| Allies | Centurion | 17-pdr | Medium | Precision Shot |
| Allies | Centurion | 95 mm CS (unproduced proposal; game realization) | Medium | Demo Shot |
| Allies | Centurion | FV4005, 183 mm (1950s prototype) | TD | Open |
| Allies | US T29/T30/T34 | T29, 105 mm | Heavy | Open |
| Allies | US T29/T30/T34 | T34, 120 mm (late-1940s US prototype) | Heavy | Open |
| Allies | US T29/T30/T34 | T30, 155 mm | Heavy | Open |
| Allies | US T29/T30/T34 | Engineer (**fictional conversion**) | Support | Recovery Assist suggested |
| Allies | Hellcat | M18, 76 mm (historical TD; game scout) | Light | Observe |

**Eight configurations and three chassis families per side.** Jagdtiger stays T4, never T5 in this proposal;
no Panther II. T-44, IS-2 and ISU-152 leave the Allied lineup. M36 isn't a new T4 chassis; FV4005 belongs to
the Centurion family. The American T34 heavy is not the Soviet T-34. The US T34 and FV4005 especially
require an explicit decision on extending beyond WWII; check cutoff and labels for the entire lineup.

Hellcat uses Q Sprint: fragile, fast flanker and call-in scout, with no promise of frontal penetration against
T4 heavies. T30 and FV4005 large guns are subject to the same damage fairness goal, not guaranteed one-shots.

## T5 — Rare capstone proposal, not finalized

| Side | Family | Loadout | Role | Suggested E |
|---|---|---|---|---|
| Germany | Maus | 128 mm + coaxial 75 mm (prototype) | Heavy | Secondary Gun |
| Germany | E 100 | Fixed 150 mm siege casemate (**fictional conversion** of real E 100 project) | TD | Demo Shot |
| Allies | T28/T95 | Fixed 105 mm (prototype; game heavy) | Heavy | Smoke Dischargers |
| Allies | Tortoise | 32-pdr / 94 mm (prototype) | TD | Precision Shot |

Two choices per side, all families new to T5. Label prototype or non-combat status; no IS-3 or re-tiered
Jagdtiger. Maus's proposed secondary shot does not reset the main reload. Keep very large guns fair. A
tentative one-T5-per-team limit is a discussion point, not a locked rule; how rarity scales to 10v10 is open.

## Call-ins — Suggested from T2

Scouts choose **one reusable call-in module at HQ**, using an existing inventory slot (keys 1–4). Other roles
buy single-use items. No replacement for Q or E, no new key. This is a proposed revision to the
[call-ins spec](specs/call_ins.md) and [ADR 0008](decisions/0008-call-ins.md).

| Choice | Suggested effect and counterplay |
|---|---|
| AT rocket run | Directional run against armour; roof hits use ordinary armour checks, no guaranteed penetration. |
| Fragmentation bomb string | Wave clear, low tank damage; a near hit briefly applies **Tracked**: no driving or hull turning, but the turret can still aim and fire. |
| Artillery | Modest damage and suppression/concussion (worse aim and slower traverse), not a prolonged full stun. |
| Radio disruption drop | **Silence** blocks new requests for external call-ins or external recon only. It leaves local Q/E, guns, repairs and building usable. |
| Recon flyby | Temporary spotting along a moving corridor, shared with the team; not a global reveal. |

Telegraph all strikes and give a fair response window. Bombs don't refresh the same root with each impact;
allow brief crowd-control recovery immunity so effects can't chain indefinitely. No firm timings or numbers.
Silence doesn't cancel strikes already ordered, passive team vision, or recon already in progress. The radio
drop is loosely inspired by Window/chaff: real chaff creates radar clutter, not wideband radio jamming.
External-only Silence is a gameplay abstraction.

## Team vision and blindness

**David clarified:** The entire team shares the union of friendly spotting by default. It does not require
proximity or a crew skill. Recon aircraft are temporary team spotters: enemies return to fog of war when
there is no other friendly spotter and recon loses them. How cover, smoke and AA interact with recon is open.

Vision-port blindness is a **personal restriction**: the affected player can't see distant enemies even if
teammates spot them, and the affected tank's own normal spotting contribution is reduced. The player can
still move and fire. Teammates aren't blinded and still get their normal shared view. Neither team spotting
nor recon bypasses the affected player's restriction. Exact near range, duration and ally UI are open.

The current Relay crew skill's baseline sharing function is obsolete **within this proposal**. Decide what
remains of Relay in review; don't edit canon here. Reconcile with [ADR 0016](decisions/0016-fair-view-vision-range.md)
and the [crew and abilities spec](specs/crew_abilities.md).

## Historical pointers

These references help identify the vehicles and date the proposed exceptions. They are not completed data research
or validation of game stats or model fits.

| Vehicle | Pointer |
|---|---|
| FV4005 | [The Tank Museum](https://tankmuseum.org/article/the-fv4005) identifies the Centurion hull and dates the requirement to November 1950, trials to 1955, and cancellation to 1957. |
| T40/M9 GMC | [T40/M9 overview](https://en.wikipedia.org/wiki/T40/M9_tank_destroyer) identifies the fully tracked M3 Lee medium-tank hull, 3-inch M1918 gun and single 1942 prototype. |
| US T34 heavy | [T34 overview](https://en.wikipedia.org/wiki/T34_heavy_tank) identifies the shared T29/T30 chassis and 1947 pilot deliveries. |
| Luchs | [Development overview](https://tankhistoria.com/wwii/luchs/) distinguishes the new reconnaissance chassis and proposed 50 mm armament from production vehicles. |
| Centurion 95 mm | [Army Guide](https://army-guide.com/eng/product.php?printmode=1&prodID=903) lists the unproduced Mk 4 close-support proposal; our model and values still need defining. |

## Review and reconciliation checklist

- [ ] Reconcile before changing the game or canonical docs: the playable US/UK direction and exact era
  cutoff/labels against [ADR 0009](decisions/0009-sides-allies-vs-germany.md); families, older tank access and
  lineup against [progression](specs/progression.md) and [ADR 0019](decisions/0019-progression-tiers-upgrades-caps.md).
- [ ] Resolve T3's core-choice holes and Avenger candidate; review the T1 T40/M9 candidate and early-heavy
  asymmetry. Pick which advanced T2 Sherman variants are worth including and balance them within that tier.
- [ ] Decide E for the new T4 heavy guns and FV4005; check every config's gun/ammo compatibility. HVAP needs
  a supported gun and ammo table: don't leave Sherman 75/105 with a dead APCR button. Prove the two Tiger I
  presets are meaningful, or merge them.
- [ ] Decide how engineer/recovery tanks participate in combat and where armament is fictional. Verify
  historical designations, fit and model assumptions before making data/art changes; this isn't a source audit.
- [ ] Specify Q/E behavior, crew gates, cooldowns, inventory and UI; reconcile team vision, Relay, blindness,
  call-in availability and counterplay. Test early howitzer survivability and large-gun fairness before
  settling damage numbers.
- [ ] Revisit unlock pacing and team caps for 10v10, including T5 rarity, only after reconciliation. Nothing
  here changes current limits or authorizes implementation.
