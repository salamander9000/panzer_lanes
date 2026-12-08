# 0058. Match UI: side-drawer shop (C), corner-dock HUD (B), Alt never covers the fight, 1080p first-class

- Status: Accepted
- Date: 2026-12-06
- Decided by: David (pick on A50, [mockups](../concepts/shop_redesign_2026-12-06/README.md))
- Area: game / ui
- Amends: [ADR 0044](0044-hud-themes-map-table-and-faction.md), [ADR 0048](0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md)

## Context
`shop-redesign` step 1 showed three directions for the shop and the match HUD as one look: A requisition catalogue
(full-screen sheet), B workshop bay (full-screen tank with callouts; HUD as a bottom-left dock), C field ledger (a
right-hand drawer; HUD as one right-hand column). David liked all three, A and B most, but in a match a full-screen
shop hides the fight, especially when you only want to check a price or XP in the field.

## Decision
- **Match shop = C, the side drawer.** It opens anywhere; away from the HQ it is view-only (every buy greyed with
  the reason, B288), buying stays at the HQ. The Upgrades tab is C's list (the architect's pick; A's node tree is
  too cramped at 1080).
- **Match HUD = B, the corner dock** (bottom left, items on the left edge, bottom centre free). C's single right
  column put too much in one corner.
- **Alt must never cover the fight** (players press it mid-fight to check an enemy). What Alt shows **above the
  tanks** (the plates) and **next to the reticle** stays exactly as today. Only the item bonuses block becomes
  compact and sits by the dock at the screen edge.
- **Aim and reticle stay unchanged**; the mockups' reticle changes are dropped. David briefs a separate agent if he
  wants them changed.
- **1080p is first-class:** every match screen is judged at 1920x1080 first (readable, nothing clipped, nothing over
  the fight), then 3440x1440.
- A and B are kept for an out-of-match **garage** for release (tank catalogue / tech trees, a workshop bay with
  upgrade swaps and a "versus" target): [IDEAS](../IDEAS.md).

## Alternatives
- A or B in the match: immersive, but they take the whole screen.
- C's HUD column: everything in one corner.

## Amendment 2026-12-08: HUD at the real screen corners by default (David)
David, playing on his 3440x1440 ultrawide: the dock belongs in the real bottom-left corner, not in the corner of a
1080p-sized band. The HUD width setting (`hud/width`, ADR 0044) now defaults to **screen edges**
(`data/view/hud_themes.json width_default`); the centred **16:9 frame** stays as a choice on the Settings page.
Corner parts (dock, item rail, HQ plates, minimap, feed, Alt bonuses) sit at the screen edges; centred parts (clock
and depots, message slot, pause menu) stay centred and keep their size. As built:
[controls_camera](../specs/controls_camera.md).
