# Why Germany never wins in bot batches: measurements (2026-12-03, balancer, read-only)

Copy of the project at /data/art/work/panzer_lanes/germany_inv/proj (taken from pl-batch-tools before the coder's changes). Defaults: `--level normal --range short`.
Match runs: `--bots 3v3 --waves light --range short --minutes 20 --seed 1 --jobs 3` (scripts: match.sh, duel.sh, ana.py, probe_lanes.gd, probe_ana.py, q*.sh).
Raw lines: out/base, out/stag, out/uswap. Tables: duel_table.md (duels), ana.py output reproduced in the report.

## Commands
- duel: `tools/batch.sh duel --a A --b B --runs 100 --seed 1 --start headon --level normal --swap off|on`
- mirror: `match --roster mirror --mirror-side germany|allies --runs 8`; sides: `match --roster sides --swap on --runs 12` (also `--waves off` 12, `--swap off` 8, `--map lanes_02` 8)
- stagger: same in proj_stag with `brain.think_stagger: true`; unit swap: proj_uswap with `rules/match.json sides.germany <-> sides.allies` (+ `side` field of the 6 wave units); car swap: only `armoured_car`.
- skirmish: `skirmish --teams 3v3 --runs 6 --seed 1 --tier 2|0|1`
- lane probe (throw-away tools/probe_lanes.gd): 3v3 sides, light waves, 14 min, mean position every 15 s; lanes_02 seeds 1, 2, 3; lanes_01 seed 1.

## Key numbers (3v3 lanes_01, light waves, 20 min; kills = tank kills per team per run)
| batch | n | HQ kills | Allies kills | Germany kills | G-A kills per run (paired) | Germany ahead / behind |
|---|---|---|---|---|---|---|
| sides, swap on | 12 | 0 | 14.4+-2.2 | 4.7+-1.1 | -9.8+-2.7 | 0 / 12 |
| sides, swap off (Germany always team 0) | 8 | 0 | 14.2+-2.5 | 5.6+-2.3 | -8.6+-4.0 | 0 / 7 |
| sides, waves off | 12 | 0 | 31.4+-3.5 | 17.2+-1.5 | -14.2+-4.7 | 0 / 12 |
| sides, light, lanes_02 | 8 | 0 | 10.9+-1.6 | 6.4+-2.1 | -4.5+-2.5 | 1 / 6 |
| sides, stagger ON | 12 | 0 | 16.0+-2.7 | 5.9+-1.1 | -10.1+-2.4 | 0 / 12 |
| sides, all wave units swapped | 12 | 0 | 9.8+-2.3 | 7.1+-1.3 | -2.7+-2.9 | 3 / 7 |
| sides, only armoured car swapped | 12 | 0 | 8.6+-1.6 | 7.4+-0.8 | -1.2+-1.6 | 4 / 7 |
| mirror germany (team 0 vs team 1) | 8 | 0 | - | team0 6.2 / team1 8.5 | team0-team1 -2.2+-2.7 | |
| mirror allies | 8 | 0 | - | team0 6.2 / team1 4.4 | team0-team1 +1.9+-1.9 | |
(Team index: sides swap on team0-team1 -0.1+-6.4; no team/map-side bias. Side bias identical swapped or not.)
All 100+ match runs here timed out (0 HQ kills, 0 decided) - Germany "never wins" is also "nobody wins" with 3v3 light waves.

## Per family K/D (sum of all sides batches; waves off, 12 runs)
Pz II 29 kills / 153 deaths (0.19) vs Stuart 144 / 39 (3.69). From tier 1 up the families are near parity:
pz3 0.97 vs crusader 1.04; pz4g 0.86 / brummbaer 1.07 vs m4_75 1.28 / churchill 1.62; stug3 0.45, jagdpanzer_iv 0.53 (vs m10 0.85); tier 3 mostly <10 deaths per side (pershing 3.44, panther 0.38).
Light waves 20 runs: pz2 10 kills / 139 deaths; stuart 91 / 27. Pz II = 39-43 % of all German deaths.
Kill gap waves off split: tier 0 (Stuart-Pz II) about 9.6 kills per run of the 14.2; tier >= 1 about 4.6.
Gold (waves off, per seat): passive 3898 both; bounty G 1454 / A 2129; assist 730 / 982; depot 1032 / 1348. Germany T2 median 689 s vs 523 s Allies (light 724-734 vs 499-547); T3 reached by 28-16 of 36 (G) vs 35-27 (A).

## Duels (head-on, seat effect, 100 each, seed 1): see duel_table.md
Mirror seat-0 share (decided only): pz4g 49 % [37-62], m4_75 51 % [40-61], stuart 57 % [45-68], pz2 52 % [41-62]: no seat effect with stagger off.
Mutual kills are common in mirrors (pz4g 43 %, stuart 31 %, m4 15 %, pz2 13 %).
m4_75 vs pz4h: m4_75 wins 100/100 whichever seat (TTK 41.3 s, always) - at the short range the Pz IV H loses completely (hits dealt 80 per hit vs 87, pz4h in 'retreat' 40 % of the time, m4 in cover 24 %). The earlier "m4_75 seat 1 wins 73 %" is not reproduced (it was a different range scale).
Stuart beats Pz II 100/100 in either seat. 
Stagger ON: pz4g mirror seat 0 33 % [24-43] (was 49), stuart mirror seat 0 68 % [58-77] (was 57), m4 mirror 49 %; mutual kills pz4g 43 -> 15, stuart 31 -> 10, m4 15 -> 3. Cross pairings unchanged. In sides matches stagger changes nothing (G-A -10.1 vs -9.8).

## lanes_02 (8 runs 3v3 light): runs, no errors (bot errors 0, shop_refused 0); shop works (repair kits 84, engine/gun upgrades); tier-ups T1 ~220, T2 ~555-580, T3 974-1043 s (faster than lanes_01); depot captures 4 in 8 runs (first captures 118-743 s), only depot_e_n (north lane); HQ hp end 2945 in one run; 0 HQ kills; stuck 10.3 per run (lanes_01 10.7). Allies still ahead (10.9 vs 6.4), gap smaller than lanes_01 and not significant (-4.5+-2.5).
Lane use: every seat of every team follows lane 0 on both maps (3v3 roles medium/heavy/td -> lane_by_role [0]); lane 0 of lanes_02 = lane_north (z=-75) for both teams (team 1 walks it reversed), probe: 283/320, 298/322, 296/319 alive samples with z < -30, 0 samples with z > 30 in 3 seeds x 6 seats. South lane carries waves only. Stuck points: 21 over 3 probes, 11 within 25 m of (-105,-72) = depot_w_n approach (wall_w_n1 (-100,-56), traps_depot_w_n (-118,-91), bld_depot_w_n (-130,-88)), 2 near (108,-75) (the east twin), others on the north lane between. lanes_01: all six on the village road.
