# Abilities, crew and upgrades — first-step proposal

**2026-11-30 · Discussion draft, not canon, data, or an implementation brief.**
David asked for a base step with plenty left to refine. Nothing here approves a candidate vehicle, new slot,
munition, economy rule or status implementation. **Every proposed gameplay number is an explicitly
first-guess estimate**, including percentages, prices, timings, caps and batch targets; none is a historical claim.
Numbers quoted as **existing** describe today's files, not newly approved balance.

## 1. What is settled, what exists, what this suggests

| Layer | Starting point |
|---|---|
| Adopted direction | [ADR 0026](../decisions/0026-roster-families-configurations.md) and [roster](../ROSTER_PROPOSAL.md): families at one tier, configurations inside them, shared role Q, configuration E, US/UK vs Germany, labelled prototypes; candidates remain candidates. |
| Other adopted constraints | [Progression](../decisions/0019-progression-tiers-upgrades-caps.md), [ballistics](../decisions/0020-ballistic-shells-heat.md), [crew](../decisions/0021-crew-levels-abilities.md), [support](../decisions/0022-support-role-builds.md), [one armour set](../decisions/0023-one-armour-set-per-tank.md), [visible upgrades](../decisions/0024-upgrades-change-the-model.md). |
| Existing data | Four tank files, seven gun files, four kits, two engines; only Pz IV G and Sherman have upgrade lists. The roster JSON still contains the older historian grid at this reading. It is not evidence that removed Soviet/halftrack configurations return. |
| New suggestions below | Exact ability effects, status interactions, crew offers, upgrade envelopes and Phase 4 payloads. These need review and reconciliation before any implementation. |
| Open configurations | T40/M9, Avenger, extra Shermans, and open E choices below are **candidate packages**, not gap-filling approvals. |

Read alongside [GDD](../GDD.md), [crew spec](../specs/crew_abilities.md),
[progression spec](../specs/progression.md), [call-ins spec](../specs/call_ins.md),
[combat/HEAT](../specs/tank_combat.md#ballistics-and-heat) and [data conventions](../../data/README.md).
Follow [balance/readability before history](../decisions/0003-numbers-in-data-history-then-fun.md).

**Non-negotiable boundaries:** one front/side/rear/roof armour set for both hit boxes; turret-facing still
selects turret-hit faces. Physical shells hit the first obstacle/tank entered; ordinary penetration,
ricochet and [face damage](../decisions/0006-armour-faces-damage-curve.md) apply as adopted direction:
the face multiplier amendment is **not yet present in current armour JSON**, not a shipped feature.
Accuracy buffs never remove [hull-down's extra vertical spread](../decisions/0018-hull-down-smaller-target.md).
No guaranteed howitzer one-shot: test healthy starters and large late guns, not just same-tier targets.
No extra combat keys: Q, E, left-click and inventory 1–4; construction and choices use clickable menus.

## 2. Shared handling recommendations

- Q unlocks at crew level 1; E at 3. Cooldowns start **on successful activation**, including prepared shots,
  construction reservations and Ambush arming; they continue during effects, death and HQ visits.
  Invalid requests cost nothing. Missing compatible ammunition is invalid, not a free alternative munition.
- Recommended anti-bypass: each seat retains both slot and effect cooldowns across families; a new Q/E must wait
  for the longer remaining slot/effect timer. Equivalent Q/E smoke also shares a smoke-use lock until the
  originating effect's cooldown ends. HQ role/configuration changes end personal buffs and
  preparations, never reset timers; placed smoke/accepted strikes persist. These are new recommendations.
- Single-shot preparations expire after their window; the next **actually fired shell** consumes the preparation
  even on a miss, bounce or wall. HVAP instead has two charges: each actually fired shell consumes one;
  both share the activation's 10 s expiry. Failed firing attempts consume neither preparation nor charges.
  No instant reload. Only one E preparation; no banking shots by swapping guns.
- Multipliers compose from the normal stat, not previous ticks. Same named effects do not stack; timed
  personal buffs do not refresh themselves. Crew is passive, not a new active button.
- Normal team spotting is the union of eligible friendly spotters. LOS, smoke and concealment are tested per
  spotter, not from every recipient: valid team spotting still enables indirect fire behind the recipient's cover.
  The viewer's personal blindness mask applies to that union. Sight never expands the camera's shared world rectangle,
  shell max range, or knowledge behind cover. [Fair-view rules](../decisions/0016-fair-view-vision-range.md) stay.

## 3. Q — role identity

All rows use the common cooldown start and unlock rules above. Durations include no hidden grace period.

| Role / Q | Proposed effect and duration | Cooldown / unlock | Counterplay; player cue | Bot use; overlaps |
|---|---|---|---|---|
| Light / Sprint | 5 s: forward/reverse speed ×1.25, acceleration ×1.40; cannot fire either gun. No turn bonus. | 24 s / L1 | Chase the exit, lead the fast target; dust stripe, crossed-out fire reticle and timer. | Escape below 35% HP or cross exposed ground; never start with a planned shot. Fighting Withdrawal overlaps by taking the stronger mobility multiplier, not multiplying both. |
| Medium / Smoke Screen | At activation point: radius 12 m, forms in 0.5 s, lasts 6 s after forming; mutual sight block, not physical cover. | 30 s / L1 | Flank cloud, blind-fire, wait; cloud footprint/forming ring and Q timer. | Break a losing exchange or shield a crossing; avoid screening an ally's good shot. Same smoke lock as E smoke; Repair Aura still needs LOS. |
| Heavy / Brace | 4 s: armour results classified **partial** deal ×0.75 damage; normal face multiplier still applies. No change to pen classification. | 25 s / L1 | Flank, wait, or obtain full penetrations; shield icon, distinctive partial-hit flash. | Use against a visible loaded threat expected to partial. **Only partial-hit damage changes; full-penetration, chip and ricochet damage remain unchanged.** No armour boost or invulnerability. Suppression can still apply. |
| TD / Ambush | Arm stationary for 2 s; then up to 10 s concealment: eligible enemy spotters must be within 60 m and have LOS. First breaking shot gets dispersion ×0.80. Hull movement/turn or firing breaks it. | 28 s / L1 | Close, flank, recon with valid nearby LOS, or blind-fire; own shimmer/arming bar, no hidden-enemy outline. | Set before an expected lane approach, not while fleeing. Turret aim allowed; a shot still has hull-down spread. Being seen by one valid spotter reveals to that team. |
| Support / Repair Aura | 6 s, radius 18 m, LOS required; repairs living allied tanks including self for 1% recipient max HP/s. Cannot overheal or repair structures. | 35 s / L1 | Focus support, separate allies, block LOS; green radius, repair ticks and timer visible to recipients. | Use when total missing ally HP in range exceeds 15% of own max HP. Multiple auras use strongest rate only; repair kit/crew regen use strongest heal rate, not a burst stack. |

Stationary means speed ≤0.2 m/s and hull turn ≤1°/s; exceeding either breaks Observe/Ambush immediately.
Smoke has a 6 m close-sight allowance only when **both** endpoints are inside the same cloud and clear of
solid cover; no sight across a cloud boundary. Proposed geometry needs edge tests, not visual guesses.

## 4. E — complete vocabulary

Each E unlocks at L3; cooldown starts on activation. Names are UI labels, not historical equipment promises.
“Dispersion” means the cone before the unchanged hull-down multiplier; no shot is made perfectly accurate.

| Code / E | Concrete proposal: effect, duration/window; cooldown | Counterplay; UI; bot intent |
|---|---|---|
| OB / Observe | Stationary: +25 m own spotting for 8 s; moving/hull-turn breaks; 24 s CD. | Cover, smoke, approach from another route; extended sight ring + binocular timer; bot watches a useful lane, no hidden-target search. |
| ST / Stabilizer | For 6 s, movement-added dispersion ×0.25, bloom recovery time ×0.75; 24 s CD. | Force hull/turret turns, angle or use cover; moving reticle ring + timer; bot uses during an already planned firing pass. No pen/reload bonus. |
| MF / Moving Fire | Same numeric effect as ST, different configuration label; 24 s CD. | Same counters/cue; shared effect identity prevents ST/MF swap bypass. |
| QL / Quick Lay | For 5 s, bloom recovery time ×0.50; no base-dispersion or traverse change; 20 s CD. | Keep it manoeuvring, exploit casemate arc; shrinking bloom ring + timer; bot uses after a turn with a shot ready soon. |
| VP / Vision Port Shot | Next shot within 6 s: dispersion ×0.80. Full or partial **front-face** impact blinds for 3 s; chip, ricochet, side/rear/roof do not; 30 s CD. | Angle to bounce, conceal, or survive with near sight; prepared-shot eye icon, victim periscope overlay. Bot needs a currently visible frontal target. No tiny port hitbox. |
| PR / Precision Shot | Next shot within 6 s: dispersion ×0.60, normal ammo/damage; 24 s CD. | Move unpredictably, hide, force hurried fire; fine reticle + preparation timer; bot spends on a useful visible target, not known invulnerable front. |
| HV / HVAP | Next **2** shots within 10 s use the fitted gun's existing `ammo.apcr` table; normal reload, no extra damage modifier; 40 s CD. | Angle/cover or disengage; “HVAP 2/1” and expiry. Bot uses only if expected APCR result improves over AP. No compatible table = disabled; never synthetic APCR. |
| SD / Smoke Dischargers | Radius 9 m at self; forms 0.3 s, persists 5 s after forming; 28 s CD. | Same mutual-smoke counters; small cloud icon/timer; bot disengages/repositions. Shares smoke lock with Q, not double smoke on mediums. |
| SS / Smoke Shell | **Pending utility projectile:** aimed within 70 m, 0.8 s launch preparation, physical flight/obstacle collision, no damage; impact cloud radius 10 m for 6 s; 32 s CD. | Formation warning at impact, leave cloud; utility arc reticle, no enemy snap through fog; bot screens a visible crossing. Not an invented HE/AP ammo profile; interim QL. |
| FW / Fighting Withdrawal | For 5 s reverse speed/acceleration ×1.50, capped at own forward top speed; forward unchanged; 24 s CD. | Cut exit, track or flank; reverse chevrons + timer; bot backs out while keeping front toward threat. Sprint uses strongest modifier only. |
| DE / Demolition Shot | Next shot within 8 s: damage ×1.50 **only to emplacements**, after normal armour/face result; no bonus vs tanks, waves, depot/HQ core; 28 s CD. | Leave firing arc, interpose cover, pressure reload; bunker reticle + timer; bot uses on a visible structure. Existing loaded ammo, not free HE/blast. |
| RC / Rapid Construction | Next legal build begun within 10 s takes ×0.60 normal build time; no price/cap/placement change; 40 s CD. | Attack builder/site; construction progress bar and fast-build icon; bot reserves when defending a known objective. No new build key or instant emplacement. |
| RA / Recovery Assist | Choose allied tank under cursor within 15 m and LOS; for 5 s ally reverse speed/acceleration ×1.30 and self ×1.15; 30 s CD. | Separate/block line, track; linked retreat chevrons. Recipient must enable “accept recovery assist” in UI; default off. Bot assists a willing retreating ally. No forced towing/heal; breaks beyond 20 m or lost LOS. |
| SA / Steady Advance | For 7 s while speed ≤40% normal forward maximum: movement-added dispersion ×0.35; otherwise no benefit; 26 s CD. | Flank slow advance, force turns; slow-advance reticle/speed tick; bot uses on deliberate pushes. Doesn't erase turret bloom or grant penetration. |
| SG / Secondary Gun | **Pending Maus 75 mm data:** E fires one secondary shell along current turret aim with ordinary dispersion/armour/face checks; 12 s CD, main reload unaffected. | Cover/angle, punish slow hull; separate E reload pip; bot fires at visible useful targets. Disabled until gun/muzzle data exists; interim PR. Sprint's firing prohibition applies. |

**Ammo audit:** only [M1A1 76](../../data/guns/m1a1_76.json) has `apcr` today (200/180/150 mm
at game 0/50/100 m, existing estimates). M3 75, both KwK 40s and KwK 36 have AP only;
KwK 37 and M4 105 have HEAT only. There are no smoke-shell, secondary-gun or call-in payload files.
Future SS/SG/payload numbers below are **explicit new-data proposals**, not compatibility claims.
The old Sherman file's family-wide `apcr_burst` and suggestion of a fallback game APCR profile are obsolete
against the configuration direction: propose ST on 75, HV only on supported 76, DE on 105. No edits here.

### Every roster configuration mapped

Role fixes Q: L=light, M=medium, H=heavy, D=TD, S=support. Codes refer to the complete E table.
All not-yet-built vehicles need gun/shape data even when E is ammo-independent.
**C** = candidate inclusion; **E?** = new suggestion for an open E, not adopted.

| Tier / side | Configuration (role) → E | Availability / configuration note |
|---|---|---|
| 0 Germany | Panzer II 20 mm (L) → OB; fictional 37 mm (L) → OB | Both roster loadouts; no live gun/tank data yet. |
| 0 Allies | Stuart 37 mm (L) → ST; fictional twin .50 turret (L) → ST | Starter MG still needs useful side/rear game-armour performance, not a hidden ignore-armour rule. |
| 1 Germany | Panzer III 50 mm (M) → VP; short 75 (M) → QL; engineer (S) → RC | Engineer is game conversion; armament unresolved. |
| 1 Germany | StuG III short 75 (D) → QL; long 75 (D) → SD; StuH 42 105 (D) → DE | All Q Ambush; gun, mount and model data pending. |
| 1 Allies | Crusader 57 mm (M) → QL; 3-inch CS (M) → QL | CS is not granted smoke/HE ammo implicitly. |
| 1 Allies | Matilda II 40 mm (H) → SA; 3-inch CS (H) → SS; Scorpion (S) → RC | SS pending utility projectile; interim QL. |
| 1 Allies | Lee-derived T40/M9 3-inch (D), **C** → FW **E?** | Tracked prototype, not halftrack; inclusion still open. |
| 2 Germany | Panzer IV short 75 (M) → QL; long 75 L/43 and L/48 (M) → VP | Existing guns; L/43→L/48 is one configuration's gun step, not two meaningful roster choices. |
| 2 Germany | Panzer IV 105 game fit (M) → DE; engineer (S) → RC | 105 and conversion not in current gun lists; don't borrow M4 105 silently. |
| 2 Germany | Jagdpanzer IV long 75 (D) → SD; Brummbär 150 (H) → DE | New upper structures; neither a new-tier family. |
| 2 Germany | Luchs 20 mm (L) → OB; proposed 50 mm (L) → FW | Distinct chassis from starter; exact 50 mm turret/history verification pending. |
| 2 Allies | Sherman 75 (M) → ST; 76 (M) → HV; 105 (M) → DE | Only 76 currently APCR-compatible; all three guns exist. |
| 2 Allies | Sherman-derived M10 3-inch (D) → FW; M32 (S) → RA | 3-inch M7 is not M1A1 76; recovery cannon fit unresolved/fictional if used. |
| 2 Allies | Churchill VII 75 (H) → SA; VIII 95 CS (H) → SS | SS pending; interim QL. |
| 2 Allies | M24 Chaffee 75 (L) → ST | Its M6 gun is not automatically the Sherman's M3 data. |
| 2 Allies | Sherman Jumbo 75 (M), **C** → SA **E?**; Jumbo 76 (M), **C** → HV **E?** | Role suggestions not settled. Jumbo 76 HV only if explicitly fitted `m1a1_76`; otherwise disabled/interim PR. |
| 2 Allies | Firefly 17-pdr (M), **C** → PR **E?**; M36 Jackson 90 (D), **C** → FW **E?** | No new APDS/HVAP invented; these remain T2 if included. |
| 3 Germany | Panther long 75 (M) → VP; 105 game fit (M) → DE; Bergepanther (S) → RA | Recovery armament unresolved; not a second repair aura. |
| 3 Germany | Jagdpanther 88 (D) → FW | Panther family, not T4. |
| 3 Germany | Tiger I 88 gunfighter (H) → QL; breakthrough (H) → SD | Candidate differentiation: gunfighter buys aim handling, breakthrough buys front kit/mobility; same gun. Merge if this does not create distinct play. |
| 3 Allies | Comet 77 (M) → MF; Pershing 90 (H) → HV; Pershing engineer (S) → RA | **Pershing HV pending/disabled:** no 90 mm APCR data today; compatible interim PR using its eventual normal gun. Engineer fictional. |
| 3 Allies | Avenger 17-pdr (D), **C** → PR **E?** | Inclusion/model cost open; do not imply approved APCR or APDS. |
| 4 Germany | E 50 88 (M) → VP; 105 howitzer game fit (M) → DE | Paper chassis/game-designed weapons. |
| 4 Germany | Tiger II long 88 (H) → QL; fictional 105 assault (H) → DE | No 105 one-shot entitlement. |
| 4 Germany | Jagdtiger 128 (D) → PR; Tiger II engineer (S) → RA | Both inside Tiger II family; engineer fictional. |
| 4 Germany | VK 16.02 50 (L) → SD; fictional 75 (L) → OB | Canceled design, game realization. |
| 4 Allies | Centurion 17-pdr (M) → PR; proposed 95 CS (M) → DE | 95 CS unproduced proposal. |
| 4 Allies | FV4005 183 (D) → PR **E?** | Open E suggestion; Centurion family, postwar prototype. |
| 4 Allies | US T29 105 (H) → QL **E?**; T34 120 (H) → PR **E?**; T30 155 (H) → DE **E?** | Open E suggestions, all one US heavy family; damage fairness applies to all. |
| 4 Allies | US heavy-family engineer (S) → RA **E?**; Hellcat M18 76 (L) → OB | Fictional engineer; historical TD intentionally game scout. M18 HV not added. |
| 5 Germany | Maus 128 + secondary 75 (H) → SG; E 100 fixed 150 siege casemate (D) → DE | SG pending/interim PR; siege conversion fictional; T5 lineup remains a rare-capstone draft. |
| 5 Allies | T28/T95 fixed 105 (H) → SD; Tortoise 32-pdr (D) → PR | Prototype/non-combat labels; neither returns at another tier. |

No new scout purchase at T1/T3/T5; older scouts remain usable. T3 roster holes remain holes, not invented
configuration approvals. Pending HV/SS/SG configurations show a disabled reason and the **proposed interim E**
in the shop, not a dead button after purchase. Even interim ordinary guns require their own future data.

## 5. Crew — five members, choices not a shopping list

Keep the spec's levels 1–10, one chosen rank per level-up, maximum rank 3 per skill; crew persists between tanks.
For conservative example budgets, count only earned transitions: **L6 = 5 picks, L10 = 9 picks**.
Whether L1 grants a starting pick is unspecified; recommend no free L1 pick (needs reconciliation).
Every value in a rank column is the **total at that rank**, not an additional compounding percentage.

| Member | Skill | Rank 1 / 2 / 3 totals | Meaning / guardrail |
|---|---|---|---|
| Loader | Fast Loader (FL) | reload −4 / −8 / −12% | All guns; no ammo or damage bonus. |
| Loader | Drill (DR) | QL/PR preparation benefit lasts +1 / +2 / +3 s | QL active duration or PR shot window only; does not improve VP/HV uptime. |
| Gunner | Steady Aim (AI) | base dispersion −5 / −10 / −15% | Hull-down multiplier unchanged; not total bloom. |
| Gunner | Snap Lay (SN) | bloom recovery time −8 / −16 / −24% | No free traverse; with QL, minimum recovery time 40% normal. |
| Driver | Smooth Driving (SM) | movement-added dispersion −5 / −10 / −15% | ST/MF/SA use strongest reduction, not multiplied reductions. |
| Driver | Mobility (MO) | speed +2 / +4 / +6%; hull turn +3 / +6 / +9% | Does not alter turret traverse; Sprint uses modified base. |
| Commander | Eagle Eye (EE) | own spotting +4 / +8 / +12 m | Still LOS-limited; no camera/range increase or blindness bypass. |
| Commander | Field Repairs (FR) | out-of-combat heal 0.15 / 0.30 / 0.45% max HP/s | Begins 8 s after last damage dealt/taken; strongest healing source only; no overheal. |
| Radio operator | Relay, **redefined** (RE) | accepted own external request delay −0.2 / −0.4 / −0.6 s | Never reduces target's minimum 3 s warning. No sharing unlock, extra sight, global enemy data or warning from a hidden launcher. |
| Radio operator | Signal Discipline (SI), **Phase 4 only** | incoming Silence continuous-contact cap −10 / −20 / −30% | Own 3 s cap becomes 2.7 / 2.4 / 2.1 s; shorter contacts remain shorter. Recovery immunity unchanged; no effect on other statuses or enemy information. |

Signal Discipline replaces the inert earlier-warning suggestion with a bounded gameplay benefit. Public warning
direction/countdowns and accessibility cues stay baseline for everyone, not something a crew pick buys.
Both radio skills require Phase 4 external systems and are excluded from offers until those systems exist.

**Deterministic offers recommendation:** sorted non-maxed skill IDs → seeded, without-replacement draw of 3
(2 if only 2 eligible; 1 only if pool exhausted). Persistent seed/offer index, saved offer and one pending
pick; no reroll on death/HQ swap. Timeout 12 s takes the first offer. Queue level-ups rather than replacing an
unanswered offer. Bots rank offered skills by build preference, stable ID tie-break. These are proposal details,
not claims that the current spec implements them. Level choices are clicked; no new combat keys.

Example builds are **goals, not guaranteed draws**; each row fits nine picks and rank caps.
Take offered substitutes when the desired skill is absent; the L6 checkpoint spends exactly five picks.

| Role | Build goal | L6 checkpoint (5) | L10 goal (9) / play |
|---|---|---|---|
| Light | Forward observer | EE2, MO2, SI1 | EE3, MO3, SI2, RE1; reach positions, resist external disruption. |
| Light | Moving flanker | SM2, MO2, FL1 | SM3, MO3, FL3; fire while relocating, Sprint remains non-firing. |
| Medium | Lane gunfighter | FL2, AI2, SN1 | FL3, AI3, SN3; reload/aim, not guaranteed penetration. |
| Medium | Mobile screen | SM2, MO2, SI1 | SM3, MO3, SI3; support a crossing without extra smoke charges. |
| Heavy | Angled anchor | FR2, FL2, SI1 | FR3, FL3, SI3; hold, resist disruption, disengage to repair; Brace still partial-only. |
| Heavy | Deliberate gunfighter | AI2, SN2, FL1 | AI3, SN3, FL3; wins good shots, still vulnerable to flanks. |
| TD | Ambush marksman | AI2, FL2, EE1 | AI3, FL3, EE3; choose a firing lane, no sight through cover. |
| TD | Relocating casemate | MO2, SN2, FL1 | MO3, SN3, FL3; turn/reposition without expanding gun arc. |
| Support | Frontline mechanic | FR2, MO2, SI1 | FR3, MO3, SI3; survive to repair/build, no aura stacking. |
| Support | Defensive observer | EE2, SI2, RE1 | EE3, SI3, RE3; spot and coordinate; RE useful only with external item access. |

At L10 there are 30 possible ranks but only nine earned picks; no example assumes every skill at rank 3.
Rows containing SI/RE are Phase 4 goals; earlier, spend those picks on offered, unmaxed AI/FL/SN instead,
still one rank per pick and at most three per skill. Neither radio skill is a required early-game pick.
Offers should show final rank totals, applicable abilities and “no compatible effect yet” before choosing.

## 6. Upgrades — investment without silently adding slots

**Existing anchor, not a proposed migration:** Pz IV/Sherman family price 1500; Pz IV L/43 costs 400 then L/48
600 (1000 total); Sherman 76 costs 600 or 105 sidegrade 500. Under the proposed configuration accounting,
400 unlocks Pz IV long-75 with L/43 included; only the 600 L/48 purchase is an internal gun step.
Sherman 76/105 entry costs include their gun, each with zero existing internal steps. These reinterpret the
legacy gun lists without adding a second charge. Engines cost 250 each and give speed ×1.05,
acceleration ×1.10, hull turn ×1.05. Only one engine level exists for each. Pz IV live duel gun is L/48
despite L/24 being shop stock. No Pz IV 105 data yet.

| Existing kit | Legacy stored additions | Proposed one-set translation **for review**, not a new rule |
|---|---|---|
| Pz IV front, 250 | hull front +10, turret front +5; speed/accel ×0.97/0.95 | One whole-tank **front +10 mm**; do not sum to +15 or retain separate faces. |
| Pz IV Schürzen, 300 | hull/turret side +10; ×0.95/0.90 | One whole-tank **side +10 mm**; no second spaced-HEAT layer. |
| Sherman front, 300 | hull/turret front +5; ×0.95/0.95 | One whole-tank **front +5 mm**. |
| Sherman side, 250 | hull side +10; ×0.97/0.95 | One whole-tank **side +10 mm**, now including turret hits. |

That explicit translation follows ADR 0023's semantics; choosing blended base armour is a separate migration.
No arithmetic merge of hull/turret blocks; preserve their historical values as references.

### Candidate role/tier envelopes

“Gun steps” counts **paid linear improvements after a configuration's stock gun**, not configurations, sidegrades,
or a demand for invented barrels. A zero is valid. Actual gun fits require review; never sell fake history.
Dash = no new family/configuration of that role proposed; older tanks do not gain a tier.

| Role | T0 / T1 / T2 / T3 / T4 / T5 paid gun steps | Front/side kit addition at available tiers (mm) | Engine levels / effect per level |
|---|---|---|---|
| Light | 0 / — / 1 / — / 1 / — | T0 +5/+5; T2 +5/+10; T4 +10/+10 | 1 at T0; up to 2 at T2/T4: speed +4%, accel +10%, turn +4%. |
| Medium | — / 1 / 1 Pz IV long-75, 0 other existing Pz IV/Sherman gun configs / 1 / 1 / — | T1 +5/+5; T2 existing kit values; T3 +10/+10; T4 +15/+10 | 1 at T1/T2, up to 2 T3/T4; +5%/+10%/+5%. Existing T2 remains its anchor. |
| Heavy | — / 0 / 1 / 1 / 1 / 1 | T1 +5/+5; T2 +10/+10; T3 +15/+10; T4 +20/+15; T5 +25/+20 | 1 through T3, up to 2 T4/T5; speed +3%, accel +10%, turn +3%. |
| TD | — / 1 / 1 / 1 / 1 / 1 | T1 +5/+5; T2 +10/+5; T3 +10/+10; T4 +15/+10; T5 +20/+15 | 1 through T2, up to 2 T3–5; +4%/+10%/+4%; no gun-arc bonus. |
| Support | — / 0 / 0 / 0 / 0 / — | T1 +5/+5; T2 +5/+10; T3 +10/+10; T4 +15/+10 | 1 through T2, up to 2 T3/T4; +4%/+10%/+4%; no faster build from engine. |

Each configuration equips **one kit: front OR side**, never both; rear/roof unchanged. New generic kit penalties:
front speed/accel ×0.97/0.95, side ×0.95/0.90; keep existing named kit penalties until reviewed.
Second engine level totals are additive relative to stock, not repeated compounding. Support guns remain an
open armament decision: zero paid steps is not an approval of a fictional cannon.

| Spend / target | Proposed first-guess envelope |
|---|---|
| Price reference | B = that family's stock purchase price; not current treasury or active configuration value. Absolute future prices in the worked example below are illustrative only. |
| Configuration entry | Distinct gun configuration/sidegrade typically 0.30–0.45B, including its stock gun; zero extra charge for that included gun. Existing Pz IV long-75 entry is 400 (0.27B), Sherman 76/105 entries 600/500 (0.40/0.33B). |
| Internal gun steps | After configuration entry, typically 0.25B then 0.35B per paid improvement where proposed. Existing Pz IV long-75 has one, L/48 at 600 (0.40B); entry + step total 1000 (0.67B) is an explicit outlier to test, not silently normalized. No existing Sherman internal step. |
| Conversions | 0.50–0.75B inside owned family; include stock weapon, role, model and E. Do not charge both conversion and its included gun. |
| Kits / engines | Front or side 0.15–0.20B; engine level 1 = 0.17B, level 2 = 0.25B. Total intended elite investment roughly 0.8–1.2B beyond stock, depending on line/conversion. |
| Duel targets, combat roles | Elite N beats stock N+1 in 55–65%; elite N+1 beats elite N ≥70%; same-config elite beats stock ≥75%. Start same-role and mirrored seats, equal crew, no call-ins; also report flank/hull-down and timeouts. Not a universal light-v-heavy promise. |
| Support / scout targets | Use objective matches too: repairs/build uptime, spotting survival, wave pressure, cost-to-impact; don't force a support to beat a gunfighter in an empty duel. Missing adjacent-role roster cells remain untested, not invented. |

### Worked purchase alternative — illustrative, not a validated matchup

Equal neutral crew, no Q/E or call-ins; every future Panther value and combat assumption here is a
**first-guess illustration**, not live data or a batch result. Hold range at 50 m for the armour arithmetic.

| | Elite T2 Pz IV long-75 | Illustrative future stock T3 Panther |
|---|---|---|
| Itemized investment | Family 1500 + long-config/L/43 entry 400 + internal L/48 600 + front kit 250 + engine 250 = **3000**. Each gun purchase counted once. | Assumed family/long-75 stock configuration **3000**, gun included, no kit or engine upgrade. |
| HP / gun | Existing 600 HP; L/48 damage 100, reload 3.8 s, pen 111 mm at 50 m, base dispersion 0.35°, bloom recovery 1.5 s. | Assumed 750 HP; damage 130, reload 5.2 s, pen 120 mm at 50 m, base dispersion 0.45°, recovery 1.8 s: more HP and damage/pen per shot, slower cadence/settling. |
| Kit / armour result | Illustratively retain legacy hull's 80 mm @9° as the future whole-set front; kit makes it 90 mm. At 45° hull angle effective armour rises ~115→129 mm: Panther's 120 mm shot changes from full to partial (~87% damage before the unchanged front multiplier). | Assume effective front 140 mm square-on, side 60 mm: Pz IV's 111 mm shot is partial frontally but full against a square side. These are game assumptions, not new historical armour claims. |
| Mobility / opportunities | Existing tuning and kit give forward ~10.69 m/s, acceleration ~4.70 m/s², standing hull turn ~57.75°/s; use faster cadence/settling to seek side shots. | Assume 9.5 m/s, 4.0 m/s², 45°/s; keep front toward the threat and use HP/harder single shots to deny that flank. |

With these assumptions, Pz IV side penetrations deal 115 after face scaling: seven hits defeat 750 HP
(22.8 s from an already loaded first hit, **if every shot lands**). Panther front hits against the angled,
kit-equipped Pz IV deal about 91: seven hits defeat 600 HP (31.2 s under the same idealized timing).
That explains a possible older-elite advantage **after earning a flank**, not a head-on win guarantee;
turning, misses, cover and hull-down spread can reverse it. An owner who already spent 1500 on Pz IV
chooses another 1500 of investment now versus saving 3000 for Panther; no garage refund is assumed.
The next-tier elite must have the higher ceiling: an illustrative paid Panther gun step at 750 might reach
150 damage, 140 mm pen and 4.4 s reload, now fully penetrating that ~129 mm front for 120 damage
(five hits, 17.6 s if all land), with its own kit/engine still available. Those estimates illustrate potential,
not proof of the ≥70% next-tier-elite batch target; neither gun/kit migration nor that matchup is approved.

**Beyond millimetres/speed — approval-needed alternatives, not new canonical slots:**

| Candidate fitting | Proposed effect / price | Readability and trade-off |
|---|---|---|
| Optics package | stationary own sight +10 m after 2 s; 0.15B | Visible periscope/binocular mount, sight-ring change; no camera/range/cover/smoke bypass. Would compete with an engine choice, not silently add slot four. |
| Turret drive package | traverse +15%, turret-turn-added dispersion +10%; 0.18B | Visible drive cover and faster turning, reticle explains bloom; casemate alternative is bloom recovery −10%, **not** extra arc. Candidate engine-choice replacement. |
| Grousers | acceleration +15%, hull turn +8%, top speed −3%; 0.15B | Visible track extensions; no invented terrain subsystem. Candidate engine-choice replacement, not a stackable extra engine. |

Gun/turret/hull/conversion changes must be visible and have matching shape overrides when silhouette changes
(e.g. Sherman T23 turret, front kit's M4A2-style hull). A larger visible turret is a larger target, not decorative
invulnerability; armour remains one set. Label fictional fits/conversions and prototypes in shop and model briefs.
**Unresolved economy conflict:** retained owned families + free HQ configuration swaps (ADR 0026) versus old
60% upgrade refunds on tank replacement/kit swapping (progression spec). Do not silently grant both ownership
and repeat refunds. Recommendation for review: retained purchases stay owned with no automatic refund; any
sale/refund requires a separately defined destructive sale. Cross-config kit/engine ownership remains to specify.
Caps check the active configuration's role, including its respawn reservation, not every stored garage family.
The spec's old “owned tanks” cap wording and build keys 5–8 need reconciliation; use the existing mouse/menu.

## 7. Phase 4 call-ins — inventory, not a third ability

Adopted direction: from T2 a scout chooses **one reusable module at HQ in one of slots 1–4**; other roles buy
single-use items. Proposed prices: reusable 0.60B, one-off 0.25B using current family's B. Switching to non-scout
disables the reusable module; a second cannot be equipped. All roles' one-offs share a 45 s request lock.
Reusable and one-off requests share that lock; reusable payload cooldown below also persists across module
swaps, role changes and death. No request while externally Silenced; already accepted missions continue.

Target via existing inventory key + click/drag (line orientation), at most 150 m from requester. Ground points,
not hidden enemy IDs: blind orders allowed, bots need current team-visible targets. No bonus enemy icons,
AA coordinates or hit-position intelligence from a request; unseen hits give generic feedback only.
Every accepted strike has a **target-team-visible/audible warning even in fog** (warning of danger, not its
requester's location). No invisible pre-warning damage. Below are **new estimated payload data candidates**.

| Payload / module CD | Proposed footprint, warning and damage | Counterplay / AA / bot intent |
|---|---|---|
| AT rocket run / 65 s | 50×12 m line, 4 s warning then 2 s pass; 4 physical rockets, each base 70 damage / 90 mm pen; no splash. | Exit sideways, cover absorbs trajectory, normal entry face/angle checks (roof only if actually entered); AA can remove unreleased rockets. Bot attacks a visible armoured cluster. |
| Fragmentation bomb string / 70 s | 45×14 m line, 4 s warning; 3 bombs 0.6 s apart; base 60 damage / 15 mm pen direct, non-direct blast base 20 at centre tapering to zero at 5 m. Tracked 1 s within 3 m and unblocked blast LOS. | Leave lane, solid cover blocks blast, root recovery prevents refresh. AA before release; bot targets visible waves, never assumes a hidden tank position. |
| Artillery / 60 s | Radius 12 m; 4 s warning, 4 physical shells over 3 s at seeded points; base 70 damage / 25 mm pen direct, blast base 20 fading to zero at 4 m. Unblocked blast within 6 m applies Suppressed 2 s. | Move/cover, attack requester when actually spotted. Ground artillery not intercepted by AA; bot zones a currently seen contested approach, not a global hidden cluster. |
| Radio disruption drop / 75 s | Radius 15 m; 4 s warning then an 8 s patch; entering applies external-only Silence for remaining patch contact, maximum 3 s continuous effect. No damage or sight. | Leave patch; after Silence recovery immunity prevents immediate reapplication. AA can destroy delivery plane before release. Bot uses against a **seen** scout, not inferred inventories/cooldowns. |
| Recon flyby / 55 s | 4 s audible/corridor warning; 100×24 m corridor crossed in 8 s. Spotting radius 35 m around aircraft's moving ground projection. | Cover/smoke and Ambush still restrict its LOS/range; no top-down through-cover reveal. AA ends spotting immediately on kill; no residual reveal. Bot scans a known contested route, no hidden-target steering. |

Direct and blast are alternatives per victim per projectile, never double-counted. Blast proposals need their
own low-penetration armour/face query (fragmentation blast 5 mm, artillery blast 10 mm), no HP subtraction bypass;
use physical impact-to-target path,
not forced roof/angle-zero damage. All damage receives normal result and face multipliers. No firing-reveal
rule that globally reveals an otherwise unseen tank. These payloads require a later combat/call-ins spec.

**AA first guess:** aircraft 100 HP; AA emplacement 25 damage/s, 50 m range, 1 s acquisition; portable AA item
10 damage/s, 35 m range. Deterministic shots, no random “cancel strike” roll. One plane per mission; shot down
before release cancels unreleased payloads, not bombs/rockets already flying. Recon loses its spotting as soon
as destroyed. Delivery run spends at least 3 s exposed before release; route geometry matters. AA targets
aircraft inside its own air-sensor range, not global requests, and doesn't reveal enemy ground units.
Recon contributes to normal team union only while each target satisfies LOS/concealment; **personal blindness
masks that shared view too**. No persistent aircraft-revealed enemy arrows through fog.

## 8. Status contract candidates — agency before combos

All statuses need deterministic expiry/events and clear timers. No same-status duration stacking or refresh;
strongest magnitude applies. Recovery immunity starts **when the effect ends**, applies across every source,
and blocks rejected reapplications without consuming/refreshing immunity. No full stun is proposed.

| Status | Proposed effect / limit | Stacking, immunity, cue |
|---|---|---|
| Blinded, personal | 3 s; own spotting capped at 20 m; player's entire received team/recon enemy view masked beyond 20 m. Near enemies still require a valid spot/LOS rule. Move/aim/fire remain usable. | No refresh; 6 s immunity after expiry; periscope overlay + near ring. Teammates keep their own view; victim still contributes eligible near spotting. |
| Tracked | 1 s: no translation or hull turn; turret aim/fire/Q/E remain available (no movement from buffs). | No refresh per bomb; 5 s recovery immunity; broken-track icon/timer. No incidental long module-damage system. |
| Suppressed | 2 s: dispersion ×1.20, turret traverse ×0.80; hull mobility, firing/reload and abilities unchanged. | No refresh; 4 s immunity; concussed reticle/traverse icon, no screen blackout. |
| Silence, external only | Contact-based, up to 3 s: denies **new external call-in/recon requests** only. | No refresh beyond limit; 5 s immunity after leaving/expiry; crossed-radio on inventory. Guns, local Q/E, repairs, building, passive union sight and ordered missions all work. |
| Smoke | Area lifetime from source; mutual LOS block with the defined 6 m same-cloud allowance. Physical shells unaffected. | Overlapping clouds union their blocked space, not duration; leaving restores eligibility immediately. Visible cloud/footprint, no debuff immunity. |
| Ambushed | Up to 10 s after arming; per-spotter concealment range cap 60 m plus ordinary LOS. Move/hull-turn/fire breaks. | No stack or immunity; receiving damage also breaks as a recommendation; own shimmer, enemies get no silhouette before valid spotting. |

**Anti-lock recommendation:** Blinded, Tracked and Suppressed share one adverse-control channel: while one is
active, reject the other two; after it ends, 3 s shared recovery blocks all three, alongside their longer individual
immunities. Existing shells still deal normal damage. Silence may overlap because it never removes local agency.
This intentionally sacrifices some combos; it prevents alternating blind→root→suppression chains in 10v10.
No ability or crew rank shortens recovery immunity; Phase 4 Signal Discipline only shortens Silence's contact cap.
Smoke can obscure combat but cannot immobilize or prohibit fire.

## 9. Review questions — recommended answers, not decisions

| # | Question requiring reconciliation | Recommended starting answer |
|---|---|---|
| 1 | Exact E assignments, open roster candidates and missing ammo? | Trial the mapping above; only M1A1 76 gets live HVAP. Pershing HVAP, smoke projectile and Maus secondary stay pending with explicit interim E. Keep candidate inclusion/T3 holes open. |
| 2 | Personal blindness vs obsolete spec “team loses its spotting,” Relay and recon? | Follow ADR 0026: reduced near contribution, personal shared-view mask, normal team union; redefine Relay as bounded request handling. Replace contradictory spec wording before implementation. |
| 3 | Can control effects chain, and should VP need an actual tiny vision-port hit? | Use the shared recovery channel; front full/partial hits qualify without weak-spot micro-aiming. Trial 3 s personal blind, not a global reveal denial. |
| 4 | Do HQ swaps/death reset cooldowns or generate refunds on retained ownership? | No timer resets. Retained family/config purchases do not automatically refund; define sales and cross-config ownership separately before changing economy. |
| 5 | What is the crew pick budget and offer model? | Nine earned picks from L1→10, no starter pick, three seeded eligible offers; keep builds as goals. Amend spec explicitly if a tenth starting pick is desired. |
| 6 | How far do upgrades branch, and do fittings add slots? | Start with existing T2 lines and one-set kits; later role/tier envelopes are ceilings, not content mandates. Optics/drive/grousers need approval as competing choices, not extra slots. |
| 7 | What replaces the old call-in/roof/overwatch rules, and how do scouts carry modules? | Phase 4 inventory module from T2, singles for others; test the five payloads above with physical armour/face checks, AA and LOS-limited recon. No automatic angle-zero roof hits or hidden “fires = globally revealed” rule. |
| 8 | How do support armaments, Tiger presets and large guns prove worthwhile/fair? | Keep fictional combat fits explicit and unapproved; compare objective contribution and model cost, merge Tiger presets if cosmetic. Require starter-survival and elite-v-stock batches before approving payload/gun damage. |

**Before implementation:** reconcile crew/progression/call-in/combat specs, then approve data schemas and
numbers with honest `source`/`estimated` markers; update GDD/ROADMAP/STATUS only after decisions. Later tests
must cover exact duration/immunity boundaries, simultaneous impacts, swapped cooldowns, incompatible ammo,
one-set kit migration, team/recon blindness, smoke/cover edges, deterministic offers and no howitzer auto-kill.
This document alone changes none of those systems.
