# lanes_03 v2 live phase: why the front pillboxes do not fall, and what moves them (balancer, 2026-12-08)

Worktree `pl-lanes03-v2-proposal` (uncommitted v2 state), read-only; every variant was a throw-away light copy (deleted). Scripts, raw lines and diagnostics:
`/data/art/work/panzer_lanes/lanes03v2_balance/r3/` (`diag_front.gd` = my wave-front / death-zone logger, `sweep.sh`, `table.py`, `diag_*.json`, `*_3v3.jsonl`).

**Setup of every batch:** `tools/batch.sh match --map lanes_03 --bots 3v3 --runs 4 --seed 1 --minutes 25 --jobs 4`, roster sides (Germany vs Allies, swapped in odd runs), 4 runs per row = **n = 4, a sample, not statistics**
(runs 0 and 2 have Germany as team 0, runs 1 and 3 Allies). The sim is deterministic and a data change that never matters to the run (e.g. pillbox hp when no pillbox ever falls) gives byte-identical runs: that is why hp 1750 and 1200 show the same siege counters.
I did not run 5v5 (the coder's 5v5 had one fall at 24.6 min; 3v3 as briefed).

## 1. Short answer
- **hp alone cannot reach the target.** 1750 and 1200: 0/4 falls in 25 min; 900: 1/4 (17.6 min); 600: 2/4 (12.2 and 15.8 min); no depot ever unlocked or captured, all 16 runs time out. The bots almost never attack a front pillbox (12 group attacks in 4 x 25 min, 1.5 per team per match), so lowering hp mostly changes nothing.
- **The bot's siege logic is the bottleneck, not the pillbox numbers.** `gate_group_min` 2 -> 1 multiplies attacks by 8 (12 -> 96) and, with hp 600, makes **4/4 runs lose a front pillbox, median 11.3 min (9.6 / 9.7 / 12.9 / 15.4), 2.25 kills and 0.5 depot unlocks per run, first depot capture at 24 min**.
  Adding "stay at the front" knobs (fewer shop trips, lower recall) gives 3.5 kills and 1 unlock per run, best runs 7.9 and 9.1 min, but a wide spread (7.9 .. 21.1 min).
- **No configuration ended a match** (0 of 52 runs): after the first fall a depot needs the second pillbox (inner), a capture and then the HQ bunker pair and the HQ. The 6-10 min first fall is nearly in reach (best runs 7.7-9.6 min, median 11-12 min); a 15-20 min match end is not, with any of these.
- Needs David only for: anything beyond hp 600 and the bot knob (see 5 and 6). Everything I recommend now is hp (his lever) and a bot knob.

## 2. Diagnosis (live batch + my own logger, 3v3 25 min, seeds 1 and 2, new map vs the old lanes_03 from commit 59bef53 with the same sim and data)
Forward x = metres toward the enemy (the front pillboxes of the enemy stand at +108 / +120, the centre is 0, the enemy depots +170).

| | new v2 map (seed 1 / 2) | old lanes_03 (seed 1 / 2) |
|---|---|---|
| dominant side's wave front (armed vehicle furthest forward per lane, every 10 s from min 3): median / p90 / max | **+47 / +79 / 101** and **+46 / +79 / 95** | +110 / +233 / 285 and +110 / +229 / 285 |
| share of the time that front is beyond +60 / beyond +90 | **32 % / 3 %**, 28 % / 2 % | 74 % / 61 %, 80 % / 65 % |
| the loser's front (median) | -73 / -65 (it stays on its own half, behind its own pillbox line) | -120 / -130 |
| wave vehicles of the dominant side killed by: waves / tanks / structures | 343 / 73 / **68** front pillbox; 326 / 80 / **76** | 242 / 88 / 22 pillbox + 40 AT bunker; 263 / 106 / 26 + 56 |
| where those died (victim team's forward x): own half < -60 / centre / enemy half >= +60 | 41 / 228 / **215**; 59 / 233 / 190 | 6 / 69 / 317; 0 / 42 / 409 (nearly all of them at the depots and the HQ bunkers, x 90-240) |
| damage the waves did to a front pillbox in 25 min (all attackers' units) | 382-422 hp on one lane pillbox, 146 on the other | n/a |

Findings:
1. **Not a stall at the centre.** The dominant (Allied) waves pass the centre and reach +45 .. +80 within 3-5 min, **just outside the lane pillbox's 50 m range** (pillbox (-108, -143) is ~16 m off the lane, so its range covers the lane up to x about -61, forward +61), and stay there: 30 % of the time beyond +60, almost never beyond +90.
   On the old map the same side's waves stood at +110 for 75 % of the time and reached the HQ bunkers (+210..+240).
2. **The pillbox is the anchor, the defender's fresh waves do the killing.** About 70 % of the dominant waves' deaths are wave-vs-wave (326-343 each match, 80 % for the other side); the pillbox itself kills 68-76 of them (32-40 % of the deaths in the +60 zone, 14-16 % of all). The attacker's waves arrive piecemeal from 500+ m away, the defender's from 50-110 m: its waves plus a 25 dps pillbox win every trade at the range edge.
   Both sides cancel there, but 63 m deeper on the attacker's side than on the old map.
3. **Waves cannot hurt a front pillbox.** Armour 60: MG half-tracks 0, the German car 2/s, the M8 13.6/s, only the AT half-track (every 3rd wave, one per lane) 25-27/s, and it dies on arrival. 382-422 hp of wave damage per pillbox in 25 minutes against 1750 +15 %/5 min. Of the 60 pillbox kills in the whole sweep 6 were finished by a wave unit (they only appear at hp <= 900).
4. **Tanks: sieges barely start, and the first possible moment is late.** Tier 1 guns (pen 42-45) only chip armour 60 and the bots will not shoot it; tier 2 (pen 80+) arrives at **6.4-10.4 min, median 7.7 min** (n = 23 purchases in the base runs; 6.0 min on the old map), tier 3 at 7.9-19.7 min (median 14.3).
   The team plan needs `gate_group_min` = 2 eligible bots (alive, not on a recall / shop trip, fit, hurting the pillbox, within 130 m of the staging point) at the same time; in a 3v3 that is two of three. Mode shares per bot over 25 min: advance 38-70 %, **trip 4-30 %, recall 3-29 %**, dead 0-14 %, gather + assault 0-9 %.
   Per team and match: 5.4 plans started, 1.5 attacks (43 / 12 in 4 runs x 2 teams): 31 of 43 plans never reached the attack phase (no gather time-outs or aborts, so the target died / the plan ended with fewer than 2 eligible bots left).
5. **The coder's retreat diagnosis is right but second-order.** With `gate_group_min` 1 there are 8x more attacks, yet at hp 900 only 3 of 4 runs lose a pillbox (14-17 min): a T2 pair does ~28 hp/s (T3 15-20 each, tank x0.5), the pillbox 25 hp/s on one tank at a time, a bot recalls at 35 % hp (about 18 s), the damage stays but +15 %/5 min scaling takes a share back, and a healed bot needs 2-3 min to be back (the fountain is 340 m behind).
6. **Allies siege, Germany does not**: 43 of the 54 tank kills of a pillbox in the whole sweep (13 batches, 52 runs) are by Allied tanks, and 13 of the 14 depots that unlocked were German ones (Allied waves win the lanes: M8 14/s on armour 60 against the 222's 2/s). A balance side effect of waves + armour 60, flagged, not addressed here.

## 3. HP sweep (`front_pillbox.json hp`, everything else as in the worktree; scaling, tank x0.5, bot data unchanged)
| variant | runs with a fall | first fall per run (min) | median (min, of falls) | pillbox kills/run | depots unlocked/run | depot captures | group sieges started / attacks | HQ ended | kills by Allies |
|---|---|---|---|---|---|---|---|---|---|
| base (hp 1750) | 0/4 | -, -, -, - | - | 0.00 | 0.00 | 0 | 43 / 12 | 0/4 | 0/0 |
| hp 1200 | 0/4 | -, -, -, - | - | 0.00 | 0.00 | 0 | 43 / 12 | 0/4 | 0/0 |
| hp 900 | 1/4 | -, -, 17.6, - | 17.6 | 0.25 | 0.00 | 0 | 44 / 12 | 0/4 | 0/0 |
| hp 600 | 2/4 | 15.8, -, 12.2, - | 14.0 | 0.50 | 0.00 | 0 | 44 / 12 | 0/4 | 2/2 |

With the bot data unchanged. 3v3, 25 min, seed 1, 4 runs. `kills by Allies` = pillbox kills by tanks that were Allied (of the tank kills).

## 4. Levers (all at hp 900 unless noted; same seeds)
| variant | runs with a fall | first fall per run (min) | median (min, of falls) | pillbox kills/run | depots unlocked/run | depot captures | group sieges started / attacks | HQ ended | kills by Allies |
|---|---|---|---|---|---|---|---|---|---|
| 900 + group_min 1 | 3/4 | 15.4, 16.7, 14.2, - | 15.4 | 1.00 | 0.25 | 0 | 145 / 96 | 0/4 | 4/4 |
| 900 + stay (trips 300 s, recall .2, retreat .12) | 3/4 | -, 12.8, 18.4, 18.7 | 18.4 | 1.25 | 0.00 | 0 | 64 / 34 | 0/4 | 3/5 |
| 900 + hp_pct 0 | 2/4 | 15.8, -, 12.3, - | 14.0 | 0.50 | 0.00 | 0 | 46 / 16 | 0/4 | 2/2 |
| 900 + tank x0.75 | 2/4 | 15.8, -, 12.2, - | 14.0 | 0.75 | 0.00 | 0 | 45 / 17 | 0/4 | 2/3 |
| 900 + AT every wave | 2/4 | -, -, 18.5, 12.1 | 15.3 | 0.75 | 0.25 | 0 | 43 / 18 | 0/4 | 2/2 |
| 600 + group_min 1 | 4/4 | 9.6, 12.9, 9.7, 15.4 | 11.3 | 2.25 | 0.50 | 1 | 126 / 86 | 0/4 | 7/8 |
| 900 + armour 45 | 1/4 | -, 15.0, -, - | 15.0 | 0.50 | 0.25 | 0 | 56 / 17 | 0/4 | 2/2 |
| 600 + group1 + stay | 4/4 | 14.8, 9.1, 21.1, 7.9 | 12.0 | 3.50 | 1.00 | 2 | 139 / 106 | 0/4 | 8/12 |
| 400 + group1 + stay | 4/4 | 14.6, 9.0, 14.4, 7.7 | 11.7 | 3.75 | 1.25 | 5 | 135 / 103 | 0/4 | 11/14 |

(`stay` = `shop_trip_gap_s` 300, `levels.normal.recall_hp_frac` 0.2, `difficulty retreat_hp_frac` 0.12; `group_min 1` = `brain.gate_group_min` 1; every row keeps scaling, tank x0.5, damage 50 / 2 s, pen 150 except where named.)

Reading (n = 4; a one-run difference is noise, trajectories diverge once a pillbox falls):
- **`tank_damage_mult` 0.75 and `hp_pct` 0 are only effective-hp knobs.** x0.75 at hp 900 (effective 1200) and hp_pct 0 reproduce the hp-600 runs nearly to the second (950 / 734 s vs 945 / 731 s), because they change what a pillbox takes from the same sieges. They cannot add sieges. If hp 600 is not enough they are the next two steps (about -35 % effective hp each) but they are David's.
- **AT half-track every wave** (wave strength): 2/4 falls (12.1 and 18.5 min), 1 unlock, damage by units still small: it does not change the equilibrium (the waves still die at the range edge). Costs a stronger wave everywhere: not recommended.
- **Armour 45** (T1 guns can hurt): 1/4 falls: no gain visible. The limit is not the gun class alone but the group rule and the shop / heal trips.
- **Bot: `gate_group_min` 1** is the strongest single knob: 12 -> 96 attacks, falls 3/4 at hp 900 (14-17 min), 4/4 at hp 600 (9.6-15.4 min).
- **Bot: stay at the front** (`shop_trip_gap_s` 120 -> 300, `levels.normal.recall_hp_frac` 0.35 -> 0.20, difficulty `retreat_hp_frac` 0.25 -> 0.12; global knobs: they change every fight): attacks x3 (34), 3/4 falls at hp 900 (12.8-18.7 min) and, combined with group 1, the most kills and unlocks. Costs more bot deaths (not measured: no tank-death count here).

## 5. Recommendation
1. **hp 600** (the front pillbox; scaling 300 s / 4 / 15 % as is, tank x0.5, damage 50 / 2 s, pen 150, armour 60 unchanged): David's lever, no other approved value touched.
2. **`data/ai/match.json brain.gate_group_min` 2 -> 1** (bot knob): a lone siege-capable tank starts the plan; with hp 600 it gives 4/4 first falls at 9.6-15.4 min in 3v3 (median 11.3), best case 7.9 min.
3. Optional, bot only: the "stay" knobs (global) or, better, a siege-specific version: **no shop trip while the bot is a plan member; a member's recall threshold lower (e.g. 0.20) only while the plan is in `attack`.** (Needs the coder; the data keys do not exist: `recall_hp_frac` is global. My test of the global keys is the upper bound: 3.5 kills and 1 unlock per run.)
4. **Going below 600 hp does not help**: hp 400 with the same bot knobs gives the same picture (first falls 7.7 / 9.0 / 14.4 / 14.6 min, median 11.7; 3.75 kills and 1.25 unlocks per run, 5 captures, the first at 16 min), so the first fall is limited by *when a siege can start* (tier 2 guns at 6.4-10.4 min, median 7.7, plus gather) and by the bots' availability, not by pillbox hp. That also makes tank x0.75 / hp_pct 0 (effective-hp knobs) useless for the median. A median <= 10 min needs the siege to start earlier or run longer, see 5.3 and 5.5.
5. Untested but the next candidates if 10 min median is a must (all except the bot items need David): T1 guns able to hurt it *together with* `gate_group_min` 1 (armour 45 alone did nothing; the combination was not run), earlier tier 2 (price / XP of tier 2), or fewer needed kills.
6. **A match end in 10-20 min is out of reach with these knobs**: one depot needs two pillbox kills, a capture (10 s in the ring, first captures at 20-24 min), then the HQ bunker pair (hp 700, tank x0.75, scaling) and 3000 hp. If David wants matches of 15-20 min the structural options (all his): unlock a depot with the lane pillbox alone (the inner gate becomes optional), or let the HQ be damaged once any front pillbox of the enemy fell (instead of a captured depot), or lower the HQ hp. I did not test them.

## 6. What needs David
- Nothing for 1-2 above (hp is his lever, `gate_group_min` is a bot knob).
- Needs David: `tank_damage_mult` 0.75, `hp_pct` 0 (equivalent to hp -35 % each), wave strength (AT every wave), armour (45 did nothing), the unlock / HQ rules in 5.6, and the Allied-side advantage in pillbox sieges (2.6).
