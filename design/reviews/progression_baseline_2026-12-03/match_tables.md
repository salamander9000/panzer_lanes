# Part 3: lane match economy and XP (3v3, lanes_01, waves light, 20 min, normal bots)

Runs: 16 (1, 2, 3, 4, 5, 6, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110), seats: 96. Outcomes: {'timeout': 16}. End reasons {'timeout': 16}.

Cells: median (p25-p75) over seats.

## Gold earned since start (cumulative; = gold + spent - start gold), per seat

| group | n seats | min 3 | min 5 | min 8 | min 12 | min 16 | min 20 |
|---|---|---|---|---|---|---|---|
| all | 96 | 688 (602-780) | 1142 (1042-1318) | 2082 (1887-2344) | 3372 (3129-3853) | 4996 (4605-5706) | 6622 (6058-7492) |
| germany | 48 | 610 (569-678) | 1051 (984-1151) | 1940 (1827-2100) | 3210 (3060-3384) | 4710 (4456-5086) | 6286 (5906-6660) |
| allies | 48 | 782 (726-869) | 1303 (1120-1430) | 2334 (2067-2450) | 3846 (3358-4031) | 5694 (4895-5982) | 7406 (6566-7858) |
| role heavy | 32 | 724 (637-784) | 1172 (1086-1323) | 2214 (2023-2359) | 3514 (3354-3955) | 5412 (4989-5868) | 7206 (6592-7721) |
| role medium | 32 | 722 (610-866) | 1204 (1111-1446) | 2272 (1950-2453) | 3673 (3228-3968) | 5524 (4887-5913) | 7090 (6530-7692) |
| role td | 32 | 623 (578-705) | 1048 (962-1139) | 1930 (1813-2067) | 3132 (2991-3259) | 4528 (4321-4685) | 5958 (5702-6290) |

Income rate (gold / min) between marks, all seats median: min 0-3: 229; min 3-5: 225; min 5-8: 306; min 8-12: 320; min 12-16: 404; min 16-20: 394

## Gold sources over the whole 20 min (per seat, gold events + passive)

| source | median (p25-p75) per seat | share of total | per-minute median |
|---|---|---|---|
| wave | 702 (478-826) | 10 % | 35.1 |
| bounty | 515 (204-1142) | 10 % | 25.8 |
| assist | 276 (132-531) | 5 % | 13.8 |
| depot | 1190 (1190-1190) | 18 % | 59.5 |
| passive | 3898 (3898-3898) | 57 % | 194.9 |
| **total** | 6622 (6058-7492) | | 331.1 |

## Unspent gold (gold held at the minute mark) and gold at the end

| min 3 | min 5 | min 8 | min 12 | min 16 | min 20 | end |
|---|---|---|---|---|---|---|
| 938 (852-1030) | 357 (258-518) | 1188 (1014-1391) | 1067 (584-1840) | 1762 (1201-2415) | 2230 (1481-2869) | 2230 (1481-2869) |

## Tier-ups (first tank of that tier bought, seconds), and what is bought

- germany (48 seats): T1: 242 (208-267) s (reached 48/48); T2: 706 (622-775) s (reached 48/48); T3: 1086 (1028-1110) s (reached 21/48)
- allies (48 seats): T1: 220 (203-232) s (reached 48/48); T2: 539 (509-706) s (reached 48/48); T3: 982 (953-1012) s (reached 34/48)
- all (96 seats): T1: 223 (206-255) s (reached 96/96); T2: 650 (535-739) s (reached 96/96); T3: 1001 (968-1086) s (reached 55/96)

Final tank (tank_end) count: {'ger/panther': 16, 'all/comet': 16, 'all/pershing': 16, 'ger/jagdpanzer_iv': 16, 'all/m10': 14, 'ger/brummbaer': 11, 'ger/tiger1': 5, 'all/m36': 2}
Upgrades bought (all seats, 96 seats): {'configuration:long_75': 32, 'engine:crusader_governor_open': 28, 'engine:pz3_hl120_tune': 19, 'configuration:gun_76': 16, 'engine:m4_r975_tune': 2, 'kit:m4_front_applique': 1}
Items bought: {'repair_kit': 108}
Seats that bought no upgrade: 25; no item: 34
Tank purchases per seat (median): 3.0 ; first purchases (median s): 223 (206-255)
Purchase paths: 
  - pz3 > pz4g > panther: 16
  - crusader > m4_75 > comet: 16
  - matilda2 > churchill > pershing: 16
  - stug3 > jagdpanzer_iv: 16
  - crusader > m10: 14
  - pz3 > brummbaer: 11
  - pz3 > brummbaer > tiger1: 5
  - crusader > m10 > m36: 2

## Crew XP (instrumented copy: crew_xp events)

Crew XP earned cumulative at minute (median per seat): 
| min 3 | min 5 | min 8 | min 12 | min 16 | min 20 |
|---|---|---|---|---|---|
| 99 (36-158) | 134 (56-216) | 191 (119-326) | 261 (170-494) | 411 (246-672) | 569 (352-878) |

XP per minute of play, over the whole match: median 28.5 (17.6-43.9) ; crew level at end 4 (3-5)

| source | XP per seat (median, p25-p75) | share of all XP | XP / min mean |
|---|---|---|---|
| damage | 318 (181-457) | 53 % | 16.49 |
| kill | 100 (50-250) | 25 % | 7.63 |
| assist | 75 (25-125) | 13 % | 4.14 |
| wave_kill | 50 (30-70) | 8 % | 2.52 |
| depot_capture | 0 (0-0) | 1 % | 0.19 |

XP per minute of play by tier of the tank held (xp earned while holding a tier-T tank / minutes held; seats that held it)

| tier | seats | minutes held (median) | XP/min median (p25-p75) | XP/min mean | damage | kill | assist | wave_kill | depot_capture (XP/min mean, by source) |
|---|---|---|---|---|---|---|---|---|---|
| T0 | 96 | 3.7 | 25.1 (11.1-50.0) | 30.2 | 10.3 | 10.9 | 7.8 | 1.2 | 0.0 |
| T1 | 96 | 6.7 | 20.8 (13.6-32.1) | 21.4 | 11.6 | 4.6 | 2.4 | 2.8 | 0.0 |
| T2 | 96 | 7.6 | 32.2 (19.7-45.1) | 33.3 | 19.4 | 7.5 | 3.5 | 2.6 | 0.3 |
| T3 | 51 | 3.4 | 54.0 (38.9-80.0) | 60.7 | 37.3 | 13.1 | 5.3 | 4.0 | 1.0 |

(minutes held include time dead and in the shop/recall; the tier is the tank held at the moment of the XP event.)

## Match-level

| metric | value |
|---|---|
| match length s | 1200 (1200-1200) |
| first shot s / first tank hit s | 63 (63-63) / 66 (66-66) |
| runs with a depot capture | 4 / 16 (first at 1149 (1061-1152) s) |
| HQ destroyed | 0 / 16 |
| HQ hp at end (team 0 / team 1) | 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000; 3000/3000 |
| kills per run (all tanks) | 18 (16-20) |
| deaths per seat (20 min) | 4 (2-5) |
| deaths to wave units / structures per seat | 1 (0-1) |
| gold lead at min 8 (team0 - team1) | -1238, 1654, -596, 675, -1272, 995, -1300, 980, -856, 336, -569, 269, -1568, 513, -567, 765 |
| germany: kills / deaths / assists / dmg dealt per seat (median) | 2 / 5 / 3 / 2656 |
| germany: total kills / deaths in all runs | 82 / 270 |
| allies: kills / deaths / assists / dmg dealt per seat (median) | 5 / 2 / 7 / 4676 |
| allies: total kills / deaths in all runs | 211 / 104 |
| side kills allies vs germany (sum) | 211 vs 82 |
| team kills allied wins of kill exchange | 16 / 16 runs |

## Snowball (gold lead at min 8 vs kills at end), runs: 16
Leader at min 8 also has more kills at 20 min: 16 / 16 (no match ended, so there is no win to predict).
