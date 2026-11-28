# Bot duel (2026-11-29, task `bot-wiring`)

Duel vs the duel bot (seat 1) chosen in the start panel: still target | bot easy | bot normal (default) | bot hard.
How it is built: [controls_camera as built](../../specs/controls_camera.md#as-built).

| Shot | What |
|------|------|
| [01_start_panel.png](01_start_panel.png) | Start panel with the Opponent row (bot normal) |
| [02_bot_debug_t90.png](02_bot_debug_t90.png) | F3 overlay at tick 90: `bot normal \| cover \| fire block: reload`, orange "bot aim" marker on the player |
| [03_bot_debug_t300.png](03_bot_debug_t300.png) | Same at tick 300: `engage` |
| [04_pause_menu.png](04_pause_menu.png) | Pause menu: Opponent selector (restarts the duel), match seed |

Playtest (Claude playtester, scripted shots + headless harness; the live MCP session failed to start, BUGS B010): 18
scripted bot runs (easy / normal / hard, head-on / flank, idle and charging player) ended without stuck events or bot
errors; the bot turns, leads and hits, goes to cover while reloading and retreats when hurt; vs an idle player it
stays at ~120 m (BUGS B009). Not driven by hand: F3 key, R, the pause-menu switch (covered by GUT tests).
Map: `wall_mid` removed (B2 of the [first duel batch](../2026-11-28_first_duel_batch/README.md)).
