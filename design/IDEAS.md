# Ideas inbox

Anyone adds ideas here as `raw`; the architect shapes them (`shaped` -> ROADMAP / spec, or `parked` / `rejected`
with the reason).

| Idea | From | State | Notes |
|------|------|-------|-------|
| Support role: artillery SPGs (Wespe, M7 Priest, Sturmtiger), flak (Wirbelwind, M16), repair | architect | raw | Phase 3+; artillery from above can be annoying, maybe items first |
| Track hits (short slow) | architect | raw | Phase 3 candidate, no long immobilisation |
| [Abilities, crew, upgrades and call-ins: worked options](proposals/abilities_upgrades.md) | David 2026-11-30 / GPT proposal | raw | Non-canonical base for ROADMAP 2.4 and the later match loop; concrete first guesses and recommended review questions, not approved mechanics |
| Maps: Italian village, eastern steppe, Normandy bocage | David | raw | no fixed theatre |
| [First match map: `lanes_01` layout proposal](proposals/map_lanes_01.md) | David 2026-11-30 ("give suggestions on map") | raw | Roadmap 3.1 discussion draft only: point-symmetric road and open-field flank, two depots, HQ defences; plan in `review/2026-11-30_map_proposal/01_plan.png`; awaiting David's layout choices, not implementation approval |
| Destructible houses / walls | architect | raw | new routes like Steel Swarm; heavy for the sim |
| Pings for bot teammates (attack here, defend, help) | architect | raw | Phase 2-3 |
| Mirror mode (same side both teams) | architect | shaped | needed for balance tests anyway |
| [Long-term roster, call-ins and team vision proposal](ROSTER_PROPOSAL.md) | David 2026-11-29 | shaped | Adopted 2026-11-30 as the first-step roster: [ADR 0026](decisions/0026-roster-families-configurations.md), ROADMAP 2.1b / 3.6; numbers and abilities still to tune |
| Random spread on penetration (and maybe damage), e.g. +-10-20 % per shot from the match rng | David 2026-11-30 | built, default 0 (2.2: `armour.pen_spread_frac` / `damage_spread_frac`, batch `--pen-spread` / `--damage-spread`; sandbox switch "pen spread" (+-10 %, `view/duel.json sandbox_pen_spread_frac`) in 2.5; comparison in 2.6) | Smooths the pen / partial cliff (B027) and makes armour a felt probability. Build as data knobs `armour.pen_spread_frac` / `damage_spread_frac`, default 0, in task `ballistics` (2.2); balancer compares 0 / 10 / 20 %; sandbox pause-menu switch; decide after David plays (amend ADR 0006 then) |
| [Map size by team size](proposals/map_sizes.md): `lanes_01` for 5v5; `front_01` for 8v8–10v10 | David 2026-11-30 / GPT proposal | shaped | Unapproved comparison: unchanged small map, 900 × 600 m three-lane front, six depots plus paired supply dumps, repair yards and observation posts; schematics in `review/2026-11-30_map_sizes/`, six questions for David |
