# For David: everything to look at

One place for every image or video David should look at (git-ignored, so it may hold third-party references).
Newest first. Each folder: numbered files, look at `01_*` first. Approvals: [design/APPROVALS.md](../design/APPROVALS.md).
New folders use topic first, timestamp last; see [folder naming](../design/process/ASSETS.md#where-things-go).
Existing folder paths stay unchanged.

| Folder | What | Approval |
|---|---|---|
| `match_core_2026-12-01/` | Match core on lanes_01 (Mode Match): HUD with clock / next wave / HQ bars / depots and the first wave (01), waves fighting mid-lane (02), "HQ immune" while bunkers hit you (03), enemy depot taken (04; its pillbox ring was still red, fixed after the shot), respawn countdown next to the wreck (05); playtest logs in `logs/` | A18 pending |
| `models_t0_2026-11-30/` | Tier 0 models. Pz II Ausf. F (`pz2_*`, round 1, critic pending): vs Bovington photos (01), close-ups (02, 03), game camera default / far (04, 05), blueprint overlay (06), 20 mm vs designed 37 mm (07), poses (08), lineup with the Pz IV G and M4 (`pz2_lineup.png`) | pending David |
| `tanks_t0_t2_greybox_2026-11-30/` | Tier 0-2 tanks as greyboxes: start panel with every T0-T2 family and greyed "later" items (01, 02), Pz II 20 mm magazine ring + ALT card (03), StuG III casemate arc + hit boxes (04), Matilda CS Smoke Shell cloud (05) | A17 |
| `audio_trial_2026-11-30/` | Free Prunus tank pack and Minetest CC0 mortar-shot alternatives versus the current audio. Open `01_listen.html`; opt-in trial instructions included. Originals/default preserved; no perceptual improvement claimed. | Audio audition; pending David |
| `2026-11-30_audio_research_gpt/` | Sound research: current cues versus six cannon/ricochet previews; engine/tracks and armour source links (downloads blocked). Open `01_listen.html` to compare. GPT workers only; no game changes or perceptual validation. | Listening shortlist; pending David |
| `2026-11-30_sandbox_bots/` | Sandbox bots (2.6): bot hull-down behind a new fight-band wall (01, 02), 105 bot spinning in flank (03, bug fixed after the shot), 105 bot pushing after lobs (04) | A15 pending |
| `2026-11-30_wave_units/` | Eight wave vehicles beside the Pz IV G and M4A1 at the game camera (01), German close-ups (02), US close-ups (03), photo comparisons (04; /22 uses labelled wartime evidence), native R1/R2 comparison (05). Two fresh critics, one fix round; all eight ready for David, T48 barrel read caveat. Assets only; match integration pending. | A13 approved |
| `2026-11-30_maps/` | Maps to drive around (greybox): top-down plans front_01 (00) and lanes_01 (00b); start panel Map choice (01), far zoom at the blue HQ (02), bridge (03), north ford (04), canyon (05; rock colour after the fix 09), repair ring healing (06), minimap with a seen enemy (07), lanes_01 + duel_arena (08) | A12 pending |
| `2026-11-30_feedback_view/` | Screen feedback (David's list): forward chevron ahead of the hull nose (01, far 01b); hit numbers on the target / own tank + hit log at the right: PEN dealt and taken (02a), PARTIAL (02b, with ALT cards), CHIP at far zoom (02c); ALT stat cards, mixed green / yellow faces (03, 03b all green, point blank); smaller reticle + reload ring at 1080p (04a) and 3440x1440 (04b); the spread-preview variants around a house corner: A cone (05a), B risk (05b), C chance % (05c), D band (05d), B + C all clear (05e); fog with house shadows (06, far 06b); after the fix round: clearer chevron with ALT cards (07), fog (08) | A11 pending: pick a spread variant |
| `2026-11-30_sandbox/` | Tank sandbox (2.5): loadout panel (01), Pz IV short 75 + Schürzen with F4 boxes (02), M4 T23 (03), smoke + Q cooldown + locked E (04), Quick Lay active + status row (05), BLINDED tag after a Vision Port Shot (06), level-up cards + XP bar (07), blinded overlay (08, injected status) | A10 pending |
| `2026-11-30_view_fixes/` | B066: at 3440x1440 an in-sight enemy at the right screen edge is drawn with its HP bar, no arrow (01); off screen = arrow only (02). B067 F4 hit-box overlay (green hull, magenta turret, yellow pivot / muzzle): pz4g base fits the model (03); Schürzen boxes wider than the drawn tank, skirts not drawn yet (04, B071); short 75 drawn with the L/48 (05, B071); m4_75 greybox base (06) and T23 (07) | Info (no approval) |
| `2026-11-30_map_sizes/` | Larger 8v8–10v10 front: three wave lanes, six depots and paired supply/repair/observation sites (01); unchanged 5v5 lanes_01 comparison (02) | Shaped proposal; pending David's six layout/objective choices |
| `2026-11-30_map_schematic/` | Simple minimap-style version of the lanes_01 idea: village main lane, S-shaped field flank, two depots and defended HQs (01) | Layout proposal; pending David |
| `2026-11-30_ballistics/` | Ballistics: L/24 arc over a hedge (01), aim line blocked by a house (02), spread ellipse standing (03) vs driving (04), flat L/48 duel (05) | A8 pending |
| `2026-11-30_structures/` | First AT gun bunker, pillbox, sandbag wall and Czech hedgehogs beside both tanks (01); close-ups (02), real references (03), native default-camera crop (04), side/top/wreck (05), gun extremes (06), rear access (07). Two fresh critics; all four ready for David. | A9 pending |
| `2026-11-30_map_proposal/` | First match map suggestion: 600 x 300 m road, open-field flank, depots, HQs, cover and sight ranges (01) | Layout proposal; pending David |
| `2026-11-30_model_variants/` | Upgrade variants: Pz IV G guns L/24 / L/43 / L/48, front kit, Schürzen (01); M4 T23 76 mm, 105, M4A2 hull, side plates (02), M4A2 vs photos and drawing (03), T23 vs photos (04) | A7 pending |
| `2026-11-30_view_fairness/` | Wide screens show no extra enemies (edge arrow at the shared rectangle, ultrawide vs 1080p), HULL-DOWN tag (enemy, own), YOU WIN banner near the top | A2 pending |
| `2026-11-30_m4_75_model/` | M4A1 Sherman (75) model vs museum photos, vs Pz IV G style, blueprint, game views | A6 pending |
| `2026-11-30_pz4g_in_game/` | Pz IV G in the duel, new scene light (before / after) | A5 pending |
| `2026-11-30_pz4g_polish/` | Pz IV G polish: flat turret front, edge highlights | A4 (changes done) |
| `2026-11-29_pz4g_model/` | Pz IV G model vs your reference, photos, blueprint | A4 |
| `2026-11-29_fair_view/` | Fair view: same area on ultrawide and 1080p, edge arrow, hit direction | A2 |
