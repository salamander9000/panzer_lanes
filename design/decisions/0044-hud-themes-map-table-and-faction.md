# 0044. HUD themes: E map table / radio and F faction skins, switchable in the settings
- Status: Accepted
- Date: 2026-12-01
- Decided by: David
- Area: game | art

## Context
David found the HUD "messy and too cartoony". Two mockup rounds: A clean military / B WW2 period (A27), then four WW2
themes C-F on the same regrouped layout (A28, `review/hud_mockups_ww2_2026-12-01/`, design note
[hud_redesign_ww2](../concepts/hud_redesign_ww2_2026-12-01/README.md)).

## Decision
- Build **E (command map table / radio)** and **F (faction skins: German panzer grey + white stencil, Allied olive
  drab + crate stencil)** as HUD themes, **switchable in the in-game settings** (Esc menu). F follows the side you play.
- Both use the **regrouped layout** of round 1 ([hud_redesign](../concepts/hud_redesign_2026-12-01/README.md)): one
  bottom-centre tank cluster, one top strip, one message slot, minimap bottom right with one feed, hit log and crew
  overview on Alt, colours with one meaning each, corner panels inside a centred 16:9 frame on ultrawide (default changed to the screen edges, the frame kept as an option: [ADR 0058 amendment 2026-12-08](0058-match-ui-side-drawer-shop-dock-hud.md)).
- The theme is a skin layer (fonts, panel textures, colours, icon style) over one layout, so more themes can follow.
- Fonts SIL OFL (or Apache 2.0 with its licence file), textures our own or CC0; credits in `CREDITS.md`.
- The HUD build is no longer on hold ([ADR 0043](0043-small-fights-first-fight-fits-the-screen.md) listed it); the HQ
  shop gets the skin now, its layout rework waits until the match loop returns.

## Alternatives
C tank interior, D field manual (the critic's picks), A clean military, B WW2 period: not chosen.

## Consequences
Task `hud-themes`: theme system and settings switch first, then the regrouped layout on top of the info plates and
threat cue from `fight-readability`.
