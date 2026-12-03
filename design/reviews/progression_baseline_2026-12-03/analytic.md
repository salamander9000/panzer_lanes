# Part 1: analytic tables (no sim; from data/ at main)

Damage curve [[1.0, 1.0], [0.9, 0.9], [0.8, 0.7], [0.7, 0.4]], chip 0.10, HE floor 0.30, face mult {'front': 0.8, 'side': 1.15, 'rear': 1.15, 'roof': 1.15}, pen spread +-10 %. Square-on = horizontal impact angle 0, so the effective plate is mm / cos(slope); no tank here ricochets square-on (the steepest slope is 60 deg < 70). "dps" = damage x ammo mult / reload; magazine guns over the full cycle ((rounds-1) x interval + reload).

## 1a. Every built tank / configuration / gun

| tier | tank | config (gun) | role | price tank+cfg | HP | front eff mm (mm@deg) | side eff | rear eff | roof | gun dmg | reload s | dps | pen mm | ammo | arcing | shell m/s | range m |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | pz2 (G) | gun_20* (kwk38_l55_20) | light | 0+0 | 400 | 36 (35@10) | 15 (15@5) | 15 (15@10) | 10 | 18 | 5.5 | 23.2 | 35 | ap |  | 330 | 35 |
| 0 | pz2 (G) | gun_37 (kwk36_l45_37) | light | 0+300 | 400 | 36 (35@10) | 15 (15@5) | 15 (15@10) | 10 | 58 | 3.0 | 19.3 | 36 | ap |  | 235 | 45 |
| 0 | stuart (A) | gun_37* (m6_37) | light | 0+0 | 400 | 45 (32@45) | 25 (25@0) | 27 (25@20) | 13 | 55 | 2.5 | 22.0 | 64 | ap |  | 270 | 45 |
| 0 | stuart (A) | twin_50 (m2hb_twin) | light | 0+250 | 400 | 45 (32@45) | 25 (25@0) | 27 (25@20) | 13 | 11 | 4.5 | 24.9 | 22 | ap |  | 290 | 35 |
| 1 | pz3 (G) | gun_50* (kwk39_l60) | medium | 900+0 | 500 | 62 (60@15) | 30 (30@5) | 46 (45@10) | 12 | 78 | 3.0 | 26.0 | 74 | ap |  | 265 | 50 |
| 1 | pz3 (G) | short_75 (kwk37_l24) | medium | 900+400 | 500 | 62 (60@15) | 30 (30@5) | 46 (45@10) | 12 | 120 | 5.0 | 24.0 | 100 | heat | yes | 110 | 40 |
| 1 | stug3 (G) | short_75* (kwk37_l24) | td | 1000+0 | 500 | 82 (80@14) | 30 (30@6) | 41 (40@10) | 16 | 120 | 5.0 | 24.0 | 100 | heat | yes | 110 | 40 |
| 1 | stug3 (G) | long_75 (kwk40_l48) | td | 1000+400 | 500 | 82 (80@14) | 30 (30@6) | 41 (40@10) | 16 | 100 | 3.8 | 26.3 | 117 | ap |  | 250 | 50 |
| 1 | stug3 (G) | stuh_42 (stuh42_105) | td | 1000+500 | 500 | 82 (80@14) | 30 (30@6) | 41 (40@10) | 16 | 200 | 7.0 | 28.6 | 50 | he | yes | 95 | 40 |
| 1 | crusader (A) | gun_57* (qf6_57) | medium | 800+0 | 500 | 50 (45@25) | 25 (25@0) | 28 (28@10) | 10 | 85 | 3.6 | 23.6 | 100 | ap |  | 250 | 50 |
| 1 | crusader (A) | cs_3in (qf3in_how) | medium | 800+450 | 500 | 50 (45@25) | 25 (25@0) | 28 (28@10) | 10 | 140 | 5.0 | 28.0 | 40 | he | yes | 85 | 40 |
| 1 | matilda2 (A) | gun_40* (qf2_40) | heavy | 1000+0 | 650 | 76 (75@10) | 65 (65@0) | 57 (55@15) | 20 | 60 | 2.8 | 21.4 | 58 | ap |  | 240 | 45 |
| 1 | matilda2 (A) | cs_3in (qf3in_how) | heavy | 1000+500 | 650 | 76 (75@10) | 65 (65@0) | 57 (55@15) | 20 | 140 | 5.0 | 28.0 | 40 | he | yes | 85 | 40 |
| 2 | brummbaer (G) | howitzer_150* (stuh43_150) | heavy | 2300+0 | 750 | 131 (100@40) | 41 (40@10) | 25 (25@10) | 20 | 280 | 7.0 | 40.0 | 60 | he | yes | 80 | 40 |
| 2 | jagdpanzer_iv (G) | long_75* (kwk40_l48) | td | 2200+0 | 600 | 93 (60@50) | 31 (30@15) | 21 (20@20) | 20 | 100 | 3.8 | 26.3 | 117 | ap |  | 250 | 50 |
| 2 | luchs (G) | gun_20* (kwk38_l55_20) | light | 1500+0 | 480 | 31 (30@17) | 20 (20@5) | 20 (20@10) | 13 | 18 | 5.5 | 23.2 | 35 | ap |  | 330 | 35 |
| 2 | luchs (G) | gun_50 (kwk39_l60) | light | 1500+400 | 480 | 31 (30@17) | 20 (20@5) | 20 (20@10) | 13 | 78 | 3.0 | 26.0 | 74 | ap |  | 265 | 50 |
| 2 | pz4g (G) | short_75* (kwk37_l24) | medium | 1500+0 | 600 | 81 (80@9) | 30 (30@5) | 20 (20@10) | 11 | 120 | 5.0 | 24.0 | 100 | heat | yes | 110 | 40 |
| 2 | pz4g (G) | long_75 (kwk40_l48) | medium | 1500+400 | 600 | 81 (80@9) | 30 (30@5) | 20 (20@10) | 11 | 100 | 3.8 | 26.3 | 117 | ap |  | 250 | 50 |
| 2 | pz4g (G) | howitzer_105 (kwk_105_pz4) | medium | 1500+500 | 600 | 81 (80@9) | 30 (30@5) | 20 (20@10) | 11 | 200 | 7.0 | 28.6 | 50 | he | yes | 90 | 40 |
| 2 | pz4h (G) [not in roster] | stock* (kwk40_l48) | medium | 0+0 | 600 | 81 (80@9) | 30 (30@5) | 20 (20@10) | 12 | 100 | 3.8 | 26.3 | 117 | ap |  | 250 | 50 |
| 2 | churchill (A) | gun_75* (qf75) | heavy | 1500+0 | 800 | 152 (152@0) | 95 (95@0) | 51 (51@0) | 19 | 100 | 3.8 | 26.3 | 88 | ap |  | 200 | 45 |
| 2 | churchill (A) | cs_95 (qf95_how) | heavy | 1500+500 | 800 | 152 (152@0) | 95 (95@0) | 51 (51@0) | 19 | 180 | 6.5 | 27.7 | 45 | he | yes | 95 | 40 |
| 2 | m10 (A) | gun_3in* (m7_3in) | td | 2200+0 | 600 | 70 (40@55) | 24 (22@25) | 23 (22@20) | 8 | 100 | 4.0 | 25.0 | 108 | ap |  | 250 | 50 |
| 2 | m24 (A) | gun_75* (m3_75) | light | 1500+0 | 480 | 50 (25@60) | 22 (22@12) | 20 (19@20) | 13 | 100 | 3.5 | 28.6 | 88 | ap |  | 200 | 45 |
| 2 | m4_75 (A) | gun_75* (m3_75) | medium | 1500+0 | 600 | 91 (51@56) | 40 (40@0) | 40 (40@5) | 20 | 100 | 3.5 | 28.6 | 88 | ap |  | 200 | 45 |
| 2 | m4_75 (A) | gun_76 (m1a1_76) | medium | 1500+600 | 600 | 91 (51@56) | 40 (40@0) | 40 (40@5) | 20 | 100 | 4.0 | 25.0 | 108 (+apcr 190) | ap |  | 250 | 50 |
| 2 | m4_75 (A) | howitzer_105 (m4_105) | medium | 1500+500 | 600 | 91 (51@56) | 40 (40@0) | 40 (40@5) | 20 | 200 | 7.0 | 28.6 | 50 | he | yes | 90 | 40 |
| 3 | jagdpanther (G) | gun_88* (pak43_3_l71) | td | 3200+0 | 800 | 139 (80@55) | 48 (45@20) | 46 (40@30) | 20 | 160 | 6.0 | 26.7 | 224 | ap |  | 315 | 50 |
| 3 | panther (G) | long_75* (kwk42_l70) | medium | 2400+0 | 750 | 139 (80@55) | 48 (45@20) | 46 (40@30) | 16 | 100 | 4.2 | 23.8 | 151 | ap |  | 295 | 50 |
| 3 | tiger1 (G) | gun_88* (kwk36_l56) | heavy | 3200+0 | 950 | 101 (100@9) | 80 (80@0) | 80 (80@5) | 25 | 160 | 6.0 | 26.7 | 133 | ap |  | 240 | 50 |
| 3 | comet (A) | gun_77* (qf77_hv) | medium | 2400+0 | 750 | 76 (76@0) | 30 (30@0) | 30 (30@0) | 20 | 100 | 3.8 | 26.3 | 143 | ap |  | 250 | 50 |
| 3 | m36 (A) | gun_90* (m3_90) | td | 3200+0 | 750 | 70 (40@55) | 24 (22@25) | 23 (22@20) | 8 | 170 | 5.5 | 30.9 | 143 (+apcr 263) | ap |  | 255 | 50 |
| 3 | pershing (A) | gun_90* (m3_90) | heavy | 3200+0 | 900 | 147 (102@46) | 65 (65@0) | 52 (51@10) | 25 | 170 | 5.5 | 30.9 | 143 (+apcr 263) | ap |  | 255 | 50 |

(* = stock configuration/gun. Tank kits (`armour_add`): see data/kits; not in the matrices.)

### Nominal dps by tier, stock guns

| tier | tank (stock gun) | dps | dmg | reload | pen |
|---|---|---|---|---|---|
| 0 | pz2 | 23.2 | 18 | 5.5 | 35 |
| 0 | stuart | 22.0 | 55 | 2.5 | 64 |
| 1 | pz3 | 26.0 | 78 | 3.0 | 74 |
| 1 | stug3 | 24.0 | 120 | 5.0 | 100 |
| 1 | crusader | 23.6 | 85 | 3.6 | 100 |
| 1 | matilda2 | 21.4 | 60 | 2.8 | 58 |
| 2 | brummbaer | 40.0 | 280 | 7.0 | 60 |
| 2 | jagdpanzer_iv | 26.3 | 100 | 3.8 | 117 |
| 2 | luchs | 23.2 | 18 | 5.5 | 35 |
| 2 | pz4g | 24.0 | 120 | 5.0 | 100 |
| 2 | churchill | 26.3 | 100 | 3.8 | 88 |
| 2 | m10 | 25.0 | 100 | 4.0 | 108 |
| 2 | m24 | 28.6 | 100 | 3.5 | 88 |
| 2 | m4_75 | 28.6 | 100 | 3.5 | 88 |
| 3 | jagdpanther | 26.7 | 160 | 6.0 | 224 |
| 3 | panther | 23.8 | 100 | 4.2 | 151 |
| 3 | tiger1 | 26.7 | 160 | 6.0 | 133 |
| 3 | comet | 26.3 | 100 | 3.8 | 143 |
| 3 | m36 | 30.9 | 170 | 5.5 | 143 |
| 3 | pershing | 30.9 | 170 | 5.5 | 143 |

## 1b. Gun vs FRONT, square-on, same tier, stock guns (every shot hits)

Cells: result / dmg per shot (nominal pen; mean with +-10 % pen spread in brackets) / shots to kill (nominal; with spread) / TTK s (first shot at 0).  r = pen / effective mm.


### Tier 0

| attacker (gun, pen, dmg, reload) | defender (HP, front eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |
|---|---|---|---|---|---|---|
| pz2 (kwk38_l55_20, 35, 18, 5.5s) | stuart (400 HP, 45) | 0.77 | partial | 9 (9) | 45 (47) | 32.0 |
| stuart (m6_37, 64, 55, 2.5s) | pz2 (400 HP, 36) | 1.80 | pen | 44 (44) | 10 (10) | 22.5 |

### Tier 1

| attacker (gun, pen, dmg, reload) | defender (HP, front eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |
|---|---|---|---|---|---|---|
| pz3 (kwk39_l60, 74, 78, 3.0s) | crusader (500 HP, 50) | 1.49 | pen | 62 (62) | 9 (9) | 24.0 |
| pz3 (kwk39_l60, 74, 78, 3.0s) | matilda2 (650 HP, 76) | 0.97 | partial | 61 (60) | 11 (11) | 30.0 |
| stug3 (kwk37_l24, 100, 120, 5.0s) | crusader (500 HP, 50) | 2.01 | pen | 96 (96) | 6 (6) | 25.0 |
| stug3 (kwk37_l24, 100, 120, 5.0s) | matilda2 (650 HP, 76) | 1.31 | pen | 96 (96) | 7 (7) | 30.0 |
| crusader (qf6_57, 100, 85, 3.6s) | pz3 (500 HP, 62) | 1.61 | pen | 68 (68) | 8 (8) | 25.2 |
| crusader (qf6_57, 100, 85, 3.6s) | stug3 (500 HP, 82) | 1.21 | pen | 68 (68) | 8 (8) | 25.2 |
| matilda2 (qf2_40, 58, 60, 2.8s) | pz3 (500 HP, 62) | 0.93 | partial | 45 (44) | 12 (12) | 30.8 |
| matilda2 (qf2_40, 58, 60, 2.8s) | stug3 (500 HP, 82) | 0.70 | partial | 20 (15) | 25 (33) | 67.2 |

### Tier 2

| attacker (gun, pen, dmg, reload) | defender (HP, front eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |
|---|---|---|---|---|---|---|
| pz4g (kwk37_l24, 100, 120, 5.0s) | m4_75 (600 HP, 91) | 1.10 | pen | 96 (96) | 7 (7) | 30.0 |
| pz4g (kwk37_l24, 100, 120, 5.0s) | m10 (600 HP, 70) | 1.43 | pen | 96 (96) | 7 (7) | 30.0 |
| pz4g (kwk37_l24, 100, 120, 5.0s) | m24 (480 HP, 50) | 2.00 | pen | 96 (96) | 5 (5) | 20.0 |
| pz4g (kwk37_l24, 100, 120, 5.0s) | churchill (800 HP, 152) | 0.66 | chip | 10 (16) | 80 (51) | 395.0 |
| jagdpanzer_iv (kwk40_l48, 117, 100, 3.8s) | m4_75 (600 HP, 91) | 1.28 | pen | 80 (80) | 8 (8) | 26.6 |
| jagdpanzer_iv (kwk40_l48, 117, 100, 3.8s) | m10 (600 HP, 70) | 1.68 | pen | 80 (80) | 8 (8) | 26.6 |
| jagdpanzer_iv (kwk40_l48, 117, 100, 3.8s) | m24 (480 HP, 50) | 2.34 | pen | 80 (80) | 6 (6) | 19.0 |
| jagdpanzer_iv (kwk40_l48, 117, 100, 3.8s) | churchill (800 HP, 152) | 0.77 | partial | 49 (47) | 17 (18) | 60.8 |
| brummbaer (stuh43_150, 60, 280, 7.0s) | m4_75 (600 HP, 91) | 0.66 | partial | 67 (73) | 9 (9) | 56.0 |
| brummbaer (stuh43_150, 60, 280, 7.0s) | m10 (600 HP, 70) | 0.86 | partial | 184 (182) | 4 (4) | 21.0 |
| brummbaer (stuh43_150, 60, 280, 7.0s) | m24 (480 HP, 50) | 1.20 | pen | 224 (224) | 3 (3) | 14.0 |
| brummbaer (stuh43_150, 60, 280, 7.0s) | churchill (800 HP, 152) | 0.39 | partial | 67 (67) | 12 (12) | 77.0 |
| luchs (kwk38_l55_20, 35, 18, 5.5s) | m4_75 (600 HP, 91) | 0.38 | chip | 1 (1) | 600 (600) | 459.5 |
| luchs (kwk38_l55_20, 35, 18, 5.5s) | m10 (600 HP, 70) | 0.50 | chip | 1 (1) | 600 (600) | 459.5 |
| luchs (kwk38_l55_20, 35, 18, 5.5s) | m24 (480 HP, 50) | 0.70 | partial | 6 (4) | 80 (116) | 56.5 |
| luchs (kwk38_l55_20, 35, 18, 5.5s) | churchill (800 HP, 152) | 0.23 | chip | 1 (1) | 800 (800) | 614.5 |
| m4_75 (m3_75, 88, 100, 3.5s) | pz4g (600 HP, 81) | 1.09 | pen | 80 (80) | 8 (8) | 24.5 |
| m4_75 (m3_75, 88, 100, 3.5s) | jagdpanzer_iv (600 HP, 93) | 0.94 | partial | 75 (75) | 8 (9) | 24.5 |
| m4_75 (m3_75, 88, 100, 3.5s) | brummbaer (750 HP, 131) | 0.67 | chip | 8 (17) | 94 (45) | 325.5 |
| m4_75 (m3_75, 88, 100, 3.5s) | luchs (480 HP, 31) | 2.81 | pen | 80 (80) | 6 (6) | 17.5 |
| m10 (m7_3in, 108, 100, 4.0s) | pz4g (600 HP, 81) | 1.33 | pen | 80 (80) | 8 (8) | 28.0 |
| m10 (m7_3in, 108, 100, 4.0s) | jagdpanzer_iv (600 HP, 93) | 1.16 | pen | 80 (80) | 8 (8) | 28.0 |
| m10 (m7_3in, 108, 100, 4.0s) | brummbaer (750 HP, 131) | 0.83 | partial | 60 (60) | 13 (13) | 48.0 |
| m10 (m7_3in, 108, 100, 4.0s) | luchs (480 HP, 31) | 3.44 | pen | 80 (80) | 6 (6) | 20.0 |
| m24 (m3_75, 88, 100, 3.5s) | pz4g (600 HP, 81) | 1.09 | pen | 80 (80) | 8 (8) | 24.5 |
| m24 (m3_75, 88, 100, 3.5s) | jagdpanzer_iv (600 HP, 93) | 0.94 | partial | 75 (75) | 8 (9) | 24.5 |
| m24 (m3_75, 88, 100, 3.5s) | brummbaer (750 HP, 131) | 0.67 | chip | 8 (17) | 94 (45) | 325.5 |
| m24 (m3_75, 88, 100, 3.5s) | luchs (480 HP, 31) | 2.81 | pen | 80 (80) | 6 (6) | 17.5 |
| churchill (qf75, 88, 100, 3.8s) | pz4g (600 HP, 81) | 1.09 | pen | 80 (80) | 8 (8) | 26.6 |
| churchill (qf75, 88, 100, 3.8s) | jagdpanzer_iv (600 HP, 93) | 0.94 | partial | 75 (75) | 8 (9) | 26.6 |
| churchill (qf75, 88, 100, 3.8s) | brummbaer (750 HP, 131) | 0.67 | chip | 8 (17) | 94 (45) | 353.4 |
| churchill (qf75, 88, 100, 3.8s) | luchs (480 HP, 31) | 2.81 | pen | 80 (80) | 6 (6) | 19.0 |

### Tier 3

| attacker (gun, pen, dmg, reload) | defender (HP, front eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |
|---|---|---|---|---|---|---|
| panther (kwk42_l70, 151, 100, 4.2s) | comet (750 HP, 76) | 1.99 | pen | 80 (80) | 10 (10) | 37.8 |
| panther (kwk42_l70, 151, 100, 4.2s) | pershing (900 HP, 147) | 1.03 | pen | 80 (79) | 12 (12) | 46.2 |
| panther (kwk42_l70, 151, 100, 4.2s) | m36 (750 HP, 70) | 2.17 | pen | 80 (80) | 10 (10) | 37.8 |
| tiger1 (kwk36_l56, 133, 160, 6.0s) | comet (750 HP, 76) | 1.75 | pen | 128 (128) | 6 (6) | 30.0 |
| tiger1 (kwk36_l56, 133, 160, 6.0s) | pershing (900 HP, 147) | 0.91 | partial | 116 (113) | 8 (8) | 42.0 |
| tiger1 (kwk36_l56, 133, 160, 6.0s) | m36 (750 HP, 70) | 1.91 | pen | 128 (128) | 6 (6) | 30.0 |
| jagdpanther (pak43_3_l71, 224, 160, 6.0s) | comet (750 HP, 76) | 2.95 | pen | 128 (128) | 6 (6) | 30.0 |
| jagdpanther (pak43_3_l71, 224, 160, 6.0s) | pershing (900 HP, 147) | 1.53 | pen | 128 (128) | 8 (8) | 42.0 |
| jagdpanther (pak43_3_l71, 224, 160, 6.0s) | m36 (750 HP, 70) | 3.21 | pen | 128 (128) | 6 (6) | 30.0 |
| comet (qf77_hv, 143, 100, 3.8s) | panther (750 HP, 139) | 1.03 | pen | 80 (79) | 10 (10) | 34.2 |
| comet (qf77_hv, 143, 100, 3.8s) | tiger1 (950 HP, 101) | 1.41 | pen | 80 (80) | 12 (12) | 41.8 |
| comet (qf77_hv, 143, 100, 3.8s) | jagdpanther (800 HP, 139) | 1.03 | pen | 80 (79) | 10 (11) | 34.2 |
| pershing (m3_90, 143, 170, 5.5s) | panther (750 HP, 139) | 1.03 | pen | 136 (134) | 6 (6) | 27.5 |
| pershing (m3_90, 143, 170, 5.5s) | tiger1 (950 HP, 101) | 1.41 | pen | 136 (136) | 7 (7) | 33.0 |
| pershing (m3_90, 143, 170, 5.5s) | jagdpanther (800 HP, 139) | 1.03 | pen | 136 (134) | 6 (6) | 27.5 |
| m36 (m3_90, 143, 170, 5.5s) | panther (750 HP, 139) | 1.03 | pen | 136 (134) | 6 (6) | 27.5 |
| m36 (m3_90, 143, 170, 5.5s) | tiger1 (950 HP, 101) | 1.41 | pen | 136 (136) | 7 (7) | 33.0 |
| m36 (m3_90, 143, 170, 5.5s) | jagdpanther (800 HP, 139) | 1.03 | pen | 136 (134) | 6 (6) | 27.5 |

## 1b. Gun vs SIDE, square-on, same tier, stock guns (every shot hits)

Cells: result / dmg per shot (nominal pen; mean with +-10 % pen spread in brackets) / shots to kill (nominal; with spread) / TTK s (first shot at 0).  r = pen / effective mm.


### Tier 0

| attacker (gun, pen, dmg, reload) | defender (HP, side eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |
|---|---|---|---|---|---|---|
| pz2 (kwk38_l55_20, 35, 18, 5.5s) | stuart (400 HP, 25) | 1.40 | pen | 21 (21) | 20 (20) | 10.0 |
| stuart (m6_37, 64, 55, 2.5s) | pz2 (400 HP, 15) | 4.25 | pen | 63 (63) | 7 (7) | 15.0 |

### Tier 1

| attacker (gun, pen, dmg, reload) | defender (HP, side eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |
|---|---|---|---|---|---|---|
| pz3 (kwk39_l60, 74, 78, 3.0s) | crusader (500 HP, 25) | 2.96 | pen | 90 (90) | 6 (6) | 15.0 |
| pz3 (kwk39_l60, 74, 78, 3.0s) | matilda2 (650 HP, 65) | 1.14 | pen | 90 (90) | 8 (8) | 21.0 |
| stug3 (kwk37_l24, 100, 120, 5.0s) | crusader (500 HP, 25) | 4.00 | pen | 138 (138) | 4 (4) | 15.0 |
| stug3 (kwk37_l24, 100, 120, 5.0s) | matilda2 (650 HP, 65) | 1.54 | pen | 138 (138) | 5 (5) | 20.0 |
| crusader (qf6_57, 100, 85, 3.6s) | pz3 (500 HP, 30) | 3.32 | pen | 98 (98) | 6 (6) | 18.0 |
| crusader (qf6_57, 100, 85, 3.6s) | stug3 (500 HP, 30) | 3.32 | pen | 98 (98) | 6 (6) | 18.0 |
| matilda2 (qf2_40, 58, 60, 2.8s) | pz3 (500 HP, 30) | 1.93 | pen | 69 (69) | 8 (8) | 19.6 |
| matilda2 (qf2_40, 58, 60, 2.8s) | stug3 (500 HP, 30) | 1.92 | pen | 69 (69) | 8 (8) | 19.6 |

### Tier 2

| attacker (gun, pen, dmg, reload) | defender (HP, side eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |
|---|---|---|---|---|---|---|
| pz4g (kwk37_l24, 100, 120, 5.0s) | m4_75 (600 HP, 40) | 2.50 | pen | 138 (138) | 5 (5) | 20.0 |
| pz4g (kwk37_l24, 100, 120, 5.0s) | m10 (600 HP, 24) | 4.12 | pen | 138 (138) | 5 (5) | 20.0 |
| pz4g (kwk37_l24, 100, 120, 5.0s) | m24 (480 HP, 22) | 4.45 | pen | 138 (138) | 4 (4) | 15.0 |
| pz4g (kwk37_l24, 100, 120, 5.0s) | churchill (800 HP, 95) | 1.05 | pen | 138 (137) | 6 (6) | 25.0 |
| jagdpanzer_iv (kwk40_l48, 117, 100, 3.8s) | m4_75 (600 HP, 40) | 2.92 | pen | 115 (115) | 6 (6) | 19.0 |
| jagdpanzer_iv (kwk40_l48, 117, 100, 3.8s) | m10 (600 HP, 24) | 4.82 | pen | 115 (115) | 6 (6) | 19.0 |
| jagdpanzer_iv (kwk40_l48, 117, 100, 3.8s) | m24 (480 HP, 22) | 5.20 | pen | 115 (115) | 5 (5) | 15.2 |
| jagdpanzer_iv (kwk40_l48, 117, 100, 3.8s) | churchill (800 HP, 95) | 1.23 | pen | 115 (115) | 7 (7) | 22.8 |
| brummbaer (stuh43_150, 60, 280, 7.0s) | m4_75 (600 HP, 40) | 1.50 | pen | 322 (322) | 2 (2) | 7.0 |
| brummbaer (stuh43_150, 60, 280, 7.0s) | m10 (600 HP, 24) | 2.47 | pen | 322 (322) | 2 (2) | 7.0 |
| brummbaer (stuh43_150, 60, 280, 7.0s) | m24 (480 HP, 22) | 2.67 | pen | 322 (322) | 2 (2) | 7.0 |
| brummbaer (stuh43_150, 60, 280, 7.0s) | churchill (800 HP, 95) | 0.63 | partial | 97 (97) | 9 (9) | 56.0 |
| luchs (kwk38_l55_20, 35, 18, 5.5s) | m4_75 (600 HP, 40) | 0.88 | partial | 18 (17) | 34 (35) | 24.0 |
| luchs (kwk38_l55_20, 35, 18, 5.5s) | m10 (600 HP, 24) | 1.44 | pen | 21 (21) | 29 (29) | 17.5 |
| luchs (kwk38_l55_20, 35, 18, 5.5s) | m24 (480 HP, 22) | 1.56 | pen | 21 (21) | 23 (23) | 16.0 |
| luchs (kwk38_l55_20, 35, 18, 5.5s) | churchill (800 HP, 95) | 0.37 | chip | 2 (2) | 400 (400) | 304.5 |
| m4_75 (m3_75, 88, 100, 3.5s) | pz4g (600 HP, 30) | 2.92 | pen | 115 (115) | 6 (6) | 17.5 |
| m4_75 (m3_75, 88, 100, 3.5s) | jagdpanzer_iv (600 HP, 31) | 2.83 | pen | 115 (115) | 6 (6) | 17.5 |
| m4_75 (m3_75, 88, 100, 3.5s) | brummbaer (750 HP, 41) | 2.17 | pen | 115 (115) | 7 (7) | 21.0 |
| m4_75 (m3_75, 88, 100, 3.5s) | luchs (480 HP, 20) | 4.38 | pen | 115 (115) | 5 (5) | 14.0 |
| m10 (m7_3in, 108, 100, 4.0s) | pz4g (600 HP, 30) | 3.59 | pen | 115 (115) | 6 (6) | 20.0 |
| m10 (m7_3in, 108, 100, 4.0s) | jagdpanzer_iv (600 HP, 31) | 3.48 | pen | 115 (115) | 6 (6) | 20.0 |
| m10 (m7_3in, 108, 100, 4.0s) | brummbaer (750 HP, 41) | 2.66 | pen | 115 (115) | 7 (7) | 24.0 |
| m10 (m7_3in, 108, 100, 4.0s) | luchs (480 HP, 20) | 5.38 | pen | 115 (115) | 5 (5) | 16.0 |
| m24 (m3_75, 88, 100, 3.5s) | pz4g (600 HP, 30) | 2.92 | pen | 115 (115) | 6 (6) | 17.5 |
| m24 (m3_75, 88, 100, 3.5s) | jagdpanzer_iv (600 HP, 31) | 2.83 | pen | 115 (115) | 6 (6) | 17.5 |
| m24 (m3_75, 88, 100, 3.5s) | brummbaer (750 HP, 41) | 2.17 | pen | 115 (115) | 7 (7) | 21.0 |
| m24 (m3_75, 88, 100, 3.5s) | luchs (480 HP, 20) | 4.38 | pen | 115 (115) | 5 (5) | 14.0 |
| churchill (qf75, 88, 100, 3.8s) | pz4g (600 HP, 30) | 2.92 | pen | 115 (115) | 6 (6) | 19.0 |
| churchill (qf75, 88, 100, 3.8s) | jagdpanzer_iv (600 HP, 31) | 2.83 | pen | 115 (115) | 6 (6) | 19.0 |
| churchill (qf75, 88, 100, 3.8s) | brummbaer (750 HP, 41) | 2.17 | pen | 115 (115) | 7 (7) | 22.8 |
| churchill (qf75, 88, 100, 3.8s) | luchs (480 HP, 20) | 4.38 | pen | 115 (115) | 5 (5) | 15.2 |

### Tier 3

| attacker (gun, pen, dmg, reload) | defender (HP, side eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |
|---|---|---|---|---|---|---|
| panther (kwk42_l70, 151, 100, 4.2s) | comet (750 HP, 30) | 5.03 | pen | 115 (115) | 7 (7) | 25.2 |
| panther (kwk42_l70, 151, 100, 4.2s) | pershing (900 HP, 65) | 2.32 | pen | 115 (115) | 8 (8) | 29.4 |
| panther (kwk42_l70, 151, 100, 4.2s) | m36 (750 HP, 24) | 6.22 | pen | 115 (115) | 7 (7) | 25.2 |
| tiger1 (kwk36_l56, 133, 160, 6.0s) | comet (750 HP, 30) | 4.43 | pen | 184 (184) | 5 (5) | 24.0 |
| tiger1 (kwk36_l56, 133, 160, 6.0s) | pershing (900 HP, 65) | 2.05 | pen | 184 (184) | 5 (5) | 24.0 |
| tiger1 (kwk36_l56, 133, 160, 6.0s) | m36 (750 HP, 24) | 5.48 | pen | 184 (184) | 5 (5) | 24.0 |
| jagdpanther (pak43_3_l71, 224, 160, 6.0s) | comet (750 HP, 30) | 7.47 | pen | 184 (184) | 5 (5) | 24.0 |
| jagdpanther (pak43_3_l71, 224, 160, 6.0s) | pershing (900 HP, 65) | 3.45 | pen | 184 (184) | 5 (5) | 24.0 |
| jagdpanther (pak43_3_l71, 224, 160, 6.0s) | m36 (750 HP, 24) | 9.23 | pen | 184 (184) | 5 (5) | 24.0 |
| comet (qf77_hv, 143, 100, 3.8s) | panther (750 HP, 48) | 2.99 | pen | 115 (115) | 7 (7) | 22.8 |
| comet (qf77_hv, 143, 100, 3.8s) | tiger1 (950 HP, 80) | 1.79 | pen | 115 (115) | 9 (9) | 30.4 |
| comet (qf77_hv, 143, 100, 3.8s) | jagdpanther (800 HP, 48) | 2.99 | pen | 115 (115) | 7 (7) | 22.8 |
| pershing (m3_90, 143, 170, 5.5s) | panther (750 HP, 48) | 2.99 | pen | 195 (195) | 4 (4) | 16.5 |
| pershing (m3_90, 143, 170, 5.5s) | tiger1 (950 HP, 80) | 1.79 | pen | 195 (195) | 5 (5) | 22.0 |
| pershing (m3_90, 143, 170, 5.5s) | jagdpanther (800 HP, 48) | 2.99 | pen | 195 (195) | 5 (5) | 22.0 |
| m36 (m3_90, 143, 170, 5.5s) | panther (750 HP, 48) | 2.99 | pen | 195 (195) | 4 (4) | 16.5 |
| m36 (m3_90, 143, 170, 5.5s) | tiger1 (950 HP, 80) | 1.79 | pen | 195 (195) | 5 (5) | 22.0 |
| m36 (m3_90, 143, 170, 5.5s) | jagdpanther (800 HP, 48) | 2.99 | pen | 195 (195) | 5 (5) | 22.0 |

## 1c. Non-stock guns vs the front, same layout (square-on, every shot hits)

| attacker gun | vs | r | result | dmg (spread-mean) | shots | TTK s |
|---|---|---|---|---|---|---|
| kwk40_l48 | m4_75 | 1.28 | pen | 80 (80) | 8 | 26.6 |
| kwk40_l48 | m24 | 2.34 | pen | 80 (80) | 6 | 19.0 |
| kwk40_l48 | churchill | 0.77 | partial | 49 (47) | 17 | 60.8 |
| kwk40_l48 | comet | 1.54 | pen | 80 (80) | 10 | 34.2 |
| kwk37_l24 | m4_75 | 1.10 | pen | 96 (96) | 7 | 30.0 |
| kwk37_l24 | m24 | 2.00 | pen | 96 (96) | 5 | 20.0 |
| kwk37_l24 | churchill | 0.66 | chip | 10 (16) | 80 | 395.0 |
| kwk37_l24 | comet | 1.32 | pen | 96 (96) | 8 | 35.0 |
| kwk39_l60 | crusader | 1.49 | pen | 62 (62) | 9 | 24.0 |
| kwk39_l60 | matilda2 | 0.97 | partial | 61 (60) | 11 | 30.0 |
| kwk39_l60 | stuart | 1.64 | pen | 62 (62) | 7 | 18.0 |
| kwk37_l24 | crusader | 2.01 | pen | 96 (96) | 6 | 25.0 |
| kwk37_l24 | matilda2 | 1.31 | pen | 96 (96) | 7 | 30.0 |
| kwk37_l24 | stuart | 2.21 | pen | 96 (96) | 5 | 20.0 |
| kwk36_l45_37 | stuart | 0.80 | partial | 32 (31) | 13 | 36.0 |
| kwk36_l45_37 | crusader | 0.73 | partial | 22 (19) | 23 | 66.0 |
| kwk38_l55_20 | stuart | 0.77 | partial | 9 (9) | 45 | 32.0 |
| kwk38_l55_20 | crusader | 0.70 | partial | 6 (4) | 84 | 62.8 |
| m1a1_76 | pz4g | 1.33 | pen | 80 (80) | 8 | 28.0 |
| m1a1_76 | panther | 0.77 | partial | 50 (49) | 15 | 56.0 |
| m1a1_76 | tiger1 | 1.07 | pen | 80 (80) | 12 | 44.0 |
| m3_75 | pz4g | 1.09 | pen | 80 (80) | 8 | 24.5 |
| m3_75 | panther | 0.63 | chip | 8 (8) | 94 | 325.5 |
| m3_75 | tiger1 | 0.87 | partial | 67 (66) | 15 | 49.0 |

## 1d. Roof hit (arcing guns), horizontal factor 30 deg from vertical, plate = roof_mm (slope 0)

| gun (pen, dmg) | defender | roof mm | result | dmg | shots | TTK s |
|---|---|---|---|---|---|---|
| kwk37_l24 (100, 120) | churchill | 19 | pen | 138 | 6 | 25.0 |
| kwk37_l24 (100, 120) | m4_75 | 20 | pen | 138 | 5 | 20.0 |
| kwk37_l24 (100, 120) | m24 | 13 | pen | 138 | 4 | 15.0 |
| kwk37_l24 (100, 120) | pershing | 25 | pen | 138 | 7 | 30.0 |
| kwk37_l24 (100, 120) | tiger1 | 25 | pen | 138 | 7 | 30.0 |
| kwk37_l24 (100, 120) | panther | 16 | pen | 138 | 6 | 25.0 |
| kwk_105_pz4 (50, 200) | churchill | 19 | pen | 230 | 4 | 21.0 |
| kwk_105_pz4 (50, 200) | m4_75 | 20 | pen | 230 | 3 | 14.0 |
| kwk_105_pz4 (50, 200) | m24 | 13 | pen | 230 | 3 | 14.0 |
| kwk_105_pz4 (50, 200) | pershing | 25 | pen | 230 | 4 | 21.0 |
| kwk_105_pz4 (50, 200) | tiger1 | 25 | pen | 230 | 5 | 28.0 |
| kwk_105_pz4 (50, 200) | panther | 16 | pen | 230 | 4 | 21.0 |
| stuh43_150 (60, 280) | churchill | 19 | pen | 322 | 3 | 14.0 |
| stuh43_150 (60, 280) | m4_75 | 20 | pen | 322 | 2 | 7.0 |
| stuh43_150 (60, 280) | m24 | 13 | pen | 322 | 2 | 7.0 |
| stuh43_150 (60, 280) | pershing | 25 | pen | 322 | 3 | 14.0 |
| stuh43_150 (60, 280) | tiger1 | 25 | pen | 322 | 3 | 14.0 |
| stuh43_150 (60, 280) | panther | 16 | pen | 322 | 3 | 14.0 |
| qf75 (88, 100) | churchill | 19 | pen | 115 | 7 | 22.8 |
| qf75 (88, 100) | m4_75 | 20 | pen | 115 | 6 | 19.0 |
| qf75 (88, 100) | m24 | 13 | pen | 115 | 5 | 15.2 |
| qf75 (88, 100) | pershing | 25 | pen | 115 | 8 | 26.6 |
| qf75 (88, 100) | tiger1 | 25 | pen | 115 | 9 | 30.4 |
| qf75 (88, 100) | panther | 16 | pen | 115 | 7 | 22.8 |

## 1e. Which guns hurt each front (r >= 1 = full pen), tier 2 and 3 fronts, all guns, nominal pen

| gun (pen, dmg) | churchill 152 | m4_75 91 | m10 70 | m24 50 | comet 76 | pershing 147 | m36 70 | pz4g 81 | jagdpanzer_iv 93 | brummbaer 131 | luchs 31 | panther 139 | tiger1 101 | jagdpanther 139 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| m2hb_twin (22, 11) | c 1 | c 1 | c 1 | c 1 | c 1 | c 1 | c 1 | c 1 | c 1 | c 1 | p 4 | c 1 | c 1 | c 1 |
| kwk38_l55_20 (35, 18) | c 1 | c 1 | c 1 | p 6 | c 1 | c 1 | c 1 | c 1 | c 1 | c 1 | P 14 | c 1 | c 1 | c 1 |
| kwk36_l45_37 (36, 58) | c 5 | c 5 | c 5 | p 21 | c 5 | c 5 | c 5 | c 5 | c 5 | c 5 | P 46 | c 5 | c 5 | c 5 |
| qf3in_how (40, 140) | p 34 | p 34 | p 34 | p 78 | p 34 | p 34 | p 34 | p 34 | p 34 | p 34 | P 112 | p 34 | p 34 | p 34 |
| qf95_how (45, 180) | p 43 | p 43 | p 43 | p 130 | p 43 | p 43 | p 43 | p 43 | p 43 | p 43 | P 144 | p 43 | p 43 | p 43 |
| m4_105 (50, 200) | p 48 | p 48 | p 72 | P 160 | p 48 | p 48 | p 72 | p 48 | p 48 | p 48 | P 160 | p 48 | p 48 | p 48 |
| stuh42_105 (50, 200) | p 48 | p 48 | p 72 | P 160 | p 48 | p 48 | p 72 | p 48 | p 48 | p 48 | P 160 | p 48 | p 48 | p 48 |
| kwk_105_pz4 (50, 200) | p 48 | p 48 | p 72 | P 160 | p 48 | p 48 | p 72 | p 48 | p 48 | p 48 | P 160 | p 48 | p 48 | p 48 |
| qf2_40 (58, 60) | c 5 | c 5 | p 37 | P 48 | p 28 | c 5 | p 37 | p 22 | c 5 | c 5 | P 48 | c 5 | c 5 | c 5 |
| stuh43_150 (60, 280) | p 67 | p 67 | p 184 | P 224 | p 150 | p 67 | p 184 | p 117 | p 67 | p 67 | P 224 | p 67 | p 67 | p 67 |
| m6_37 (64, 55) | c 4 | p 18 | p 40 | P 44 | p 35 | c 4 | p 40 | p 29 | c 4 | c 4 | P 44 | c 4 | c 4 | c 4 |
| kwk39_l60 (74, 78) | c 6 | p 45 | P 62 | P 62 | p 61 | c 6 | P 62 | p 57 | p 42 | c 6 | P 62 | c 6 | p 31 | c 6 |
| qf75 (88, 100) | c 8 | p 77 | P 80 | P 80 | P 80 | c 8 | P 80 | P 80 | p 75 | c 8 | P 80 | c 8 | p 67 | c 8 |
| m3_75 (88, 100) | c 8 | p 77 | P 80 | P 80 | P 80 | c 8 | P 80 | P 80 | p 75 | c 8 | P 80 | c 8 | p 67 | c 8 |
| qf6_57 (100, 85) | c 7 | P 68 | P 68 | P 68 | P 68 | c 7 | P 68 | P 68 | P 68 | p 41 | P 68 | p 31 | p 67 | p 31 |
| kwk37_l24 (100, 120) | c 10 | P 96 | P 96 | P 96 | P 96 | c 10 | P 96 | P 96 | P 96 | p 57 | P 96 | p 43 | p 95 | p 43 |
| m1a1_76 (108, 100) | p 35 | P 80 | P 80 | P 80 | P 80 | p 41 | P 80 | P 80 | P 80 | p 60 | P 80 | p 50 | P 80 | p 50 |
| m7_3in (108, 100) | p 35 | P 80 | P 80 | P 80 | P 80 | p 41 | P 80 | P 80 | P 80 | p 60 | P 80 | p 50 | P 80 | p 50 |
| kwk40_l43 (110, 100) | p 38 | P 80 | P 80 | P 80 | P 80 | p 44 | P 80 | P 80 | P 80 | p 63 | P 80 | p 53 | P 80 | p 53 |
| kwk40_l48 (117, 100) | p 49 | P 80 | P 80 | P 80 | P 80 | p 55 | P 80 | P 80 | P 80 | p 71 | P 80 | p 62 | P 80 | p 62 |
| kwk36_l56 (133, 160) | p 109 | P 128 | P 128 | P 128 | P 128 | p 116 | P 128 | P 128 | P 128 | P 128 | P 128 | p 122 | P 128 | p 122 |
| m3_90 (143, 170) | p 128 | P 136 | P 136 | P 136 | P 136 | p 132 | P 136 | P 136 | P 136 | P 136 | P 136 | P 136 | P 136 | P 136 |
| qf77_hv (143, 100) | p 75 | P 80 | P 80 | P 80 | P 80 | p 78 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 |
| kwk42_l70 (151, 100) | p 79 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 | P 80 |
| pak43_3_l71 (224, 160) | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 | P 128 |

(P = penetration, p = partial, c = chip, R = ricochet, number = damage per hit incl. front face mult 0.8, spread off.)
