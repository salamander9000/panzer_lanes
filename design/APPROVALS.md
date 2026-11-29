# Approvals

Things David must look at or play, with evidence paths. State: `pending`, `approved`, `rejected (<why>)`,
`changes (<what>)`.

| ID | What | Evidence | Date | State |
|----|------|----------|------|-------|
| A1 | Design direction: GDD, ADRs 0001-0013, specs | [GDD](GDD.md), [ADRs](decisions/README.md) | 2026-11-28 | approved in conversation (plan v1) |
| A2 | Duel vs bot (easy/normal/hard) with the fair view (ADR 0016): you see the bot before it can shoot (sight 100 m, ring around your tank), it fights at 40-70 m, mouse wheel zooms from close out to the whole sight circle (same area on every screen), edge arrows and a hit-direction arc; plus driving, aiming, controls A/B, sound (play `tools/play.sh`; F1 scheme, F2 camera, Esc menu, R restart, F3 bot debug; feel knobs in `data/view/*.json`) | [fair view](reviews/2026-11-29_fair_view/README.md), [review shots](reviews/2026-11-28_target_practice/README.md), [bot duel](reviews/2026-11-29_bot_duel/README.md), [controls_camera as built](specs/controls_camera.md#as-built) | 2026-11-29 | pending |
| A3 | Quality bar: Pz IV H model (main 6856 tris vs simpler variant 3572); look at `game_view_compare.png` first, then the close-ups | [design/models/pz4h](models/pz4h/README.md) | 2026-11-29 | rejected (David 2026-11-29: does not resemble a Pz IV; use a Pz IV G without skirts) |
| A4 | Pz IV G model (reference-driven, blueprint-plane method, 11.8k tris): side-by-side sheets with the references in `/data/art/work/panzer_lanes/pz4g/final/` (look at `01_compare_reference.png` first), model-only copies in the repo | [design/models/pz4g](models/pz4g/README.md) | 2026-11-29 | changes (David 2026-11-30: "looks good enough"; fix: turret front is a flat plate, only the sides slope; add edge highlights so flat vs angled plates read). Changes done 2026-11-30, pending David's final look: `/data/art/work/panzer_lanes/pz4g/polish/01_before_after.png` first |
| A5 | Pz IV G in game + new scene lighting: the model replaces the greybox in the duel (default German tank) with turret, recoil, track scroll, wreck; new light (sun from the side, sky ambient, AgX, SSAO); look at `01_before_light.png` vs `02_after_light.png`, then `07_after_shadow_fix.png`, or play `tools/play.sh` | [review](reviews/2026-11-30_pz4g_in_game/README.md), [art_style as built](specs/art_style.md#as-built) | 2026-11-30 | pending |
