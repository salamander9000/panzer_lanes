# Specs

Feature designs: rules, contracts, data keys, tests. The [GDD](../GDD.md) says what the game is; a spec says how a
feature works precisely enough to build it. Each spec has a **Status** line (`draft` / `ready` / `as built`) and an
**As built** section that the implementing orchestrator fills in (what was simplified, what differs).

| Spec | What | Status | Phase |
|------|------|--------|-------|
| [architecture.md](architecture.md) | sim/game split, tick, commands, state, events, folders, LAN later | ready | 0-1 |
| [tank_combat.md](tank_combat.md) | movement, turret, shells, hit faces, armour, damage curve, feedback | ready | 1 |
| [controls_camera.md](controls_camera.md) | input mapping, camera, HUD for the duel | ready | 1 |
| [ai_and_balance.md](ai_and_balance.md) | bot brain levels, batch tool, metrics, scenarios | ready (duel), draft (match) | 1-3 |
| [progression.md](progression.md) | tiers 0-5, buying tanks, caps, upgrades (guns, kits, engines), gold, shop, items, support builds, waves, depots, HQ, match bots | ready | 2-4 |
| [progression_overhaul.md](progression_overhaul.md) | tiers by gold, tank upgrades by XP + gold, selling, items, ricochet chance, gun power by tier; draft numbers and build order | ready to build | 3 |
| [artillery.md](artillery.md) | artillery mode (Deploy) on the howitzer tanks: deployed gun, high arc, splash, reveal, camera, bot reactions | ready to build | 3 |
| [crew_abilities.md](crew_abilities.md) | crew XP, levels, skill picks; Q/E abilities; blinded, smoke, ambush statuses | ready | 2-3 |
| [crew_voice.md](crew_voice.md) | crew voice lines of the own tank (view only): sets (ours + local-only references), callouts, cap, language by nation, Settings | as built | 3 |
| [destructible_scenery.md](destructible_scenery.md) | breakable trees / wall spans / houses (opt-in `breakable`, `rules/scenery.json`), lanes_03 centre opened + two villages (prototype) | as built (prototype) | 3 |
| [call_ins.md](call_ins.md) | artillery, airstrike, AT-plane overwatch, AA, spotting | draft | 3 |
| [art_style.md](art_style.md) | look, tank builder spec format, effects, quality bar | draft | 4 |
| [modular_garage.md](modular_garage.md) | standalone visual demo scene: mix hull / turret / gun of existing tank models freely (not a decided game feature) | as built | - |
| [modular_progression.md](modular_progression.md) | independent component progression, ownership vs equipped capacity, garage play checks | prototype design | A |
