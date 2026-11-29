# Fair view (ADR 0016): sight range, camera fit, wide zoom, rebalance
- Date: 2026-11-29
- Made by: orchestrator for fair-view (coders, tester, reviewer, playtester, balancer)
- What: [ADR 0016](../../decisions/0016-fair-view-vision-range.md) built: sight 100 m as a sim rule (`sim/world/vision.gd`), guns reach 110 m, bots fight at 40-70 m, the camera fits one world rectangle on every screen, wide zoom, sight ring, edge arrows, hit-direction arc; the duel arena made point-symmetric; M3 gun +12 % pen
- Source / licence: own work
- Status: for David (APPROVALS A2)

## Screenshots (playtester, Xvfb software render; 1280 px wide)

| File | What |
|---|---|
| [uw_default.png](uw_default.png) | 3440x1440, default zoom: same ground top-to-bottom as 1080p, the ultrawide only adds terrain at the sides |
| [fhd_default.png](fhd_default.png) | 1920x1080, default zoom (rectangle 130 x 88 m), sight ring |
| [uw_far.png](uw_far.png) | 3440x1440, far zoom (rectangle 310 x 210 m): whole sight circle and arena |
| [fhd_far.png](fhd_far.png) | 1920x1080, far zoom; same rectangle (arena south edge at 78.5 % vs 78.1 % of the height) |
| [duel_arrow.png](duel_arrow.png) | edge arrow "90 m" for an enemy in sight but off screen (before the fix round made it bigger) |
| [duel_hit_dir.png](duel_hit_dir.png) | hit-direction arc after a hit from an unseen shooter at 106 m |

The green circle in the ultrawide shots is the reload ring following the real mouse (test seam), not a game bug.

## Playtest (Claude playtester, godot MCP live session)

- The bot is drawn before it fires: first seen at 99.7 m, shots at 88 / 70 / 45 m, all while drawn. It never fired
  out of sight. (Fix round: bots now fire at most at `fire_range_m` 60-70 m.)
- Zoom steps from far to close are monotonic (5.9 -> 18.1 px/m at 1080p); the far view shows the whole arena.
- Edge arrow and hit-direction arc work; same rectangle on 3440x1440 and 1920x1080 at default and far zoom.
- Real GPU (GTX 1080 Ti, 3440x1440, X11, vsync off): default zoom ~150-280 fps, far zoom ~138-278 fps
  (frame time 3.6-7.2 ms); with vsync it holds 120.

## Camera numbers (coder)

6 m hull at the screen centre:

| Zoom | 3440x1440 | 2560x1440 | 1920x1080 | 1920x1200 | 1440x1080 (4:3) |
|---|---|---|---|---|---|
| close (85 x 57 m) | 145 px | 145 px | 108 px | 111 px | 86 px |
| default (130 x 88 m) | 94 px | 94 px | 71 px | 72 px | 56 px |
| far (310 x 210 m) | 40 px | 40 px | 30 px | 30 px | 23 px (team markers take over) |

Reach from the own tank at default zoom, 16:9, cursor at the edge: east/west 101 m, north 106 m, south 74 m (RMB:
126 / 116 / 89 m). With a centred cursor 16:9 shows about +-65 m east-west and +-44 m north-south.

## Balance (balancer, ~5000 duels; raw results `/data/art/work/balance/fair-view/` outside git)

Baseline after the range change (commit 398a935) vs P2 (+12 % M3 pen, applied):

| Batch (seed) | n | Baseline | With P2 +12 % | Shots < 40 / 40-70 / > 70 m (P2) |
|---|---|---|---|---|
| pz4h vs m4_75 head-on (1) | 200 | pz 90.5 % [86-94], TTK 22.8 s | **pz 42.0 % [35-49]**, TTK 24.5 s | 0 / 84 / 16 |
| pz4h vs m4_75 flank (1001) | 200 | pz 48.0 %, seat 0 83 % | **pz 55.0 % [48-62]**, seat 0 43 % | 0 / 84 / 16 |
| m4 mirror `--swap off` (7001) | 400 | seat 0 52.1 % [47-57] | seat 0 48.9 % [43-54] | 0 / 88 / 12 |
| m4 hard vs normal (2001) | 100 | hard 99 % | hard 94 % | 0 / 88 / 12 |
| ladder easy < normal < hard (3001) | 60 each | 100 / 100 / 100 % | 90 / 100 / 100 % | |

P2 sweep (head-on / flank pz4h win %, n = 200 each): now 90.5 / 48; +8 % 65 / 75; +10 % 46.5 / 61; **+12 % 42 / 55**;
+15 % 17.5 / 54.5; +20 % 17.5 / 17. It is a cliff (M4 pen ~84 mm at 50 m vs Pz IV H hull front 81 mm effective),
so +12 % (table 92 / 84 / 76 / 69 / 62 mm at 0 / 50 / 100 / 150 / 200 m) is the only step with both starts in
40-60 %.

Against the targets (with P2): same tier 40-60 % met; TTK 15-40 s met; hull majority met (90-99 %); chip < 15 %
met; mirror seat 45-55 % met; ladder met; fights at 40-70 m met (84-88 % of shots); shots at unseen targets 0;
**ricochet 10-25 % missed** (0-6 % between same-tier mediums; 34-44 % only against the hard bot's angling);
hit rate 89-96 % at 50 m (bots rarely miss).

Diagnosis of the close fights before P2: the M4 flanked (its gun could not pen the Pz IV front), lost sight behind
the centre houses, search drove it into the enemy and engage never backed off. P2 removes the trigger; the
balancer's back-off rule (`min_range_frac` 0.7) went in as a safety net.

## Fix round (applied)

- Sight made symmetric (architect): one line test whoever looks; fuzz test over 600 poses around obstacle corners and
  a wreck. Different `vision_m` may stay one-way by design.
- M3 +12 % pen (P2); back-off `brain.min_range_frac` 0.7; flank hysteresis; easy `engage_range_m` 52.
- Bot fire cap `levels.*.fire_range_m` (new): the playtester saw a normal bot fire at 88 m. A 70 m cap made the M4 win
  75 % head-on and left 20 % flank timeouts (the Pz IV's edge is its pen at 70-90 m), so the orchestrator set
  60 / 90 / 90 (head-on sweep at +12 %: cap 70 -> pz 25 %, 80 -> 33 %, 90 -> 52 %, none -> 43 %). With +8 / +10 %
  pen and cap 70, pz head-on was 89 / 25 %: the pen cliff, not a slope.
- View: enemy engine loops muted while unseen (shots stay audible, gunfire carries); own hits on an unseen enemy show
  a generic "HIT" only; no hit arc for allies' hits; turret box offset (B018) drawn; edge arrow 44 px with 20 px text;
  the validator checks the far rectangle >= 2 x `vision.default_m`.

## Confirmation (final data)

| Batch (seed) | n | Result | TTK median | Shots < 40 / 40-70 / > 70 m | Notes |
|---|---|---|---|---|---|
| pz4h vs m4_75 head-on (1) | 200 | **pz 50.5 %**, seat 0 47.5 % | 22.5 s | 0 / 83 / 17 | hull 98.6 % of pz hits; first sight 2.1 s |
| pz4h vs m4_75 flank (1001) | 200 | **pz 55 %**, seat 0 43 % | 22.3 s | 20 / 63 / 17 | no timeouts |
| m4 mirror `--swap off` (6001) | 100 | seat 0 50 % of decided | 28.2 s | 0 / 88 / 12 | **34 mutual kills**; ricochet 5 % |
| m4 hard vs normal (3001) | 40 | hard 97.5 % | 28.6 s | 0 / 88 / 12 | |
| m4 normal vs easy (3001) | 40 | normal 100 % | 28.1 s | 0 / 87 / 13 | |

Shots at an unseen target: 0 in every batch. Determinism: `--runs 3 --seed 7` twice byte-identical. Tester PASS
(determinism over 5400 ticks incl. command replay, vision borders, grazing lines, max range, B018 offset).

Open (BUGS B027-B031): pen/partial cliff, ricochets 0-6 %, 90 %+ hit rate, mutual kills, the residual "wider screen
shows more in-sight enemies without moving the mouse".
