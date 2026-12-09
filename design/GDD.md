# Game design document

The game as currently decided. Why each decision was taken: the [ADRs](decisions/README.md). How a feature works
in detail: the [specs](specs/README.md). Numbers live in `data/`, never here.

## Pitch

**Panzer Lanes** is an arcade WW2 tank MOBA. You drive one tank, WASD for the hull and the mouse for the turret,
and every shot is a real shell that can penetrate, chip or bounce depending on where and at what angle it hits.
With a small team (2-4 per side, bots fill the seats) you push lanes behind AI vehicle waves, capture depots and
destroy the enemy HQ. During the match you earn gold, tier up your tank within its role, buy modules for it and fill
an inventory with items and call-ins. Easy to learn, with angling, flanking and teamwork as the depth.

Inspiration: *Battle Tanks* (Warcraft III custom map: 5v5 lanes, buy weapons and bigger tanks, control points),
*World of Tanks* (armour angling), *Battlerite* (WASD + mouse aim from above). Closest existing game: *Steel Swarm:
APOCALYPSE* (sci-fi tank MOBA); our difference is historical tanks, armour that matters and Battle Tanks-style
progression.

## Decisions

| # | Decision | ADR |
|---|----------|-----|
| 1 | Godot 4.7 + GDScript; own repo, separate from hotf | [0001](decisions/0001-godot-separate-repo.md) |
| 2 | Deterministic command-driven sim on a 2D plane, fixed 30 Hz tick; game layer only renders | [0002](decisions/0002-deterministic-command-sim.md) |
| 3 | All numbers in data; historical baseline, tuned for fun | [0003](decisions/0003-numbers-in-data-history-then-fun.md) |
| 4 | Elevated follow camera, fixed north-up | [0004](decisions/0004-elevated-follow-camera.md) |
| 5 | Tank controls: W/S throttle, A/D hull turn, mouse turret | [0005](decisions/0005-tank-controls-mouse-turret.md) |
| 6 | Armour faces from geometry, damage curve instead of a hard wall, one HP pool | [0006](decisions/0006-armour-faces-damage-curve.md) |
| 7 | Roles x tiers; tier up + modules + inventory; progression resets each match | [0007](decisions/0007-roles-tiers-modules-inventory.md) |
| 8 | Call-ins (artillery, airstrike, AT-plane overwatch), scouts' signature, telegraphed, hit roofs | [0008](decisions/0008-call-ins.md) |
| 9 | Allies (US, UK, USSR) vs Germany, late war, no fixed theatre; asymmetry model open | [0009](decisions/0009-sides-allies-vs-germany.md) |
| 10 | Stylised low-poly ("not too low") from our own Blender builder; no humans | [0010](decisions/0010-stylised-low-poly-own-builder.md) |
| 11 | Player vs AI first, AI-vs-AI batches for balance, LAN later (host-authoritative), 2-4 per side | [0011](decisions/0011-vs-ai-first-lan-later.md) |
| 12 | Match length target ~40 min (prototype 15-20) | [0012](decisions/0012-match-length.md) |
| 13 | Lean process: worktree per task, verification levels, public repo licence rules | [0013](decisions/0013-lean-process-public-repo.md) |
| 14 | Low walls cover hulls close behind them; shells of one tick resolve together | [0014](decisions/0014-low-cover-and-shell-resolution.md) |
| 15 | The hull is the main target (per-shell hit height); cross-tier duels not tuned before Phase 2 | [0015](decisions/0015-hull-is-the-main-target.md) |
| 16 | Fair view: sight range in the sim (50 m since [ADR 0045](decisions/0045-short-range-is-the-game-scale-flat-penetration.md)), gun range <= sight, fights at 20-45 m, camera fits one world area on every screen | [0016](decisions/0016-fair-view-vision-range.md) |
| 17 | Tank models are reference-driven (blueprint planes, fresh-critic rounds), with edge highlights | [0017](decisions/0017-reference-driven-tank-models.md) |
| 18 | ~~Hull-down means a smaller target~~ (superseded by 32) | [0018](decisions/0018-hull-down-smaller-target.md) |
| 19 | Start light, buy any unlocked tier (skip allowed), team role caps, tiers 0-5; gun / kit / engine upgrades per tank | [0019](decisions/0019-progression-tiers-upgrades-caps.md) |
| 20 | Ballistic shells for every gun; arcing HEAT; roof hits | [0020](decisions/0020-ballistic-shells-heat.md) |
| 21 | Crew levels with skill picks; Q role + E tank abilities; blinded and smoke | [0021](decisions/0021-crew-levels-abilities.md) |
| 22 | Support role builds emplacements, repairs; AA with call-ins | [0022](decisions/0022-support-role-builds.md) |
| 23 | One armour set per tank (front / side / rear / roof) for hull and turret | [0023](decisions/0023-one-armour-set-per-tank.md) |
| 24 | Upgrades can change the model (hull variants from kits, turret variants from guns) | [0024](decisions/0024-upgrades-change-the-model.md) |
| 32 | Readable damage curve (100/90/80/70 %, chip 10 %), HE always >= 30 %, no hull-down | [0032](decisions/0032-readable-damage-curve-no-hull-down.md) |
| 29 | Maps by team size: lanes_02 (5v5, two parallel lanes split by two cliff walls hiding an inner route; the match default until lanes_03 v2, ADR 0062) and lanes_01 (5v5, kept to compare), front_01 (8v8-10v10, 3 lanes + supply / repair / observation objectives) | [0029](decisions/0029-maps-by-team-size.md) |
| 31 | Map file carries terrain (water blocks tanks only, cliffs block everything), lanes and objectives; repair yards heal; maps are generated with a point-symmetric skeleton, per-side detail allowed under a fairness check ([0056](decisions/0056-fair-mirrored-skeleton-per-side-map-detail.md), `tools/maps/`) | [0031](decisions/0031-map-terrain-objectives-schema.md) |
| 34 | Match units in the sim: waves (kinematic, team-sight brain), bunkers / HQ as their map obstacle, HQ gated by its depot, respawn at the HQ | [0034](decisions/0034-match-units-in-the-sim.md) |
| 26 | Roster: chassis families per tier with configurations; Germany vs US/UK; prototypes to ~1955 at tiers 4-5 | [0026](decisions/0026-roster-families-configurations.md) |
| 40 | Stat items (flat and percent bonuses, recipes, 6 shared slots, caps); accepted with the changes of 50 | [0040](decisions/0040-stat-items-and-recipes.md) |
| 42 | Match pacing: respawn grows with match time, stronger waves while you hold the enemy depot, HQ heals like a fountain | [0042](decisions/0042-match-pacing-respawn-super-waves-fountain.md) |
| 43 | Small fights first: skirmish 2v2 / 3v3 without waves, the fight fits the screen (range presets), manual aim stays; the match loop is parked until the fight is fun at team size | [0043](decisions/0043-small-fights-first-fight-fits-the-screen.md) |
| 44 | HUD themes: map table / radio and faction skins, switchable in the settings | [0044](decisions/0044-hud-themes-map-table-and-faction.md) |
| 45 | Short range is the game's scale: sight ~50 m, gun ranges 35-50 m by class, flat penetration per gun; match at this scale (3v3, Waves off / light / normal, spawn protection) | [0045](decisions/0045-short-range-is-the-game-scale-flat-penetration.md) |
| 48 | HUD round 2: HP bars only, stats on Alt, leashed aim, own damage only, crew picks on C | [0048](decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md) |
| 47 | The data holds the game-scale numbers; range presets short / medium / long are multipliers 1 / 1.4 / 2.0 over it (comparison only) | [0047](decisions/0047-data-at-game-scale-presets-as-multipliers.md) |
| 33 | Magazine guns: hold to fire a clip at a fixed interval, then a magazine reload; a partly used clip is kept | [0033](decisions/0033-magazine-guns.md) |
| 50 | Progression overhaul (step 1 and items built 2026-12-03): tiers by gold without timers, tank upgrades unlocked by XP in that tank + a small gold fee (hull steps, guns, ammunition), sell tanks at 60 %, farm income, gun power and DPS by tier, flat ricochet chance by class on front hits | [0050](decisions/0050-progression-overhaul.md) |
| 51 | Artillery mode (to build): the howitzer versions of the StuG, Pz IV, Brummbär, Sherman and Churchill deploy with E, cannot drive, shell a point up to ~100 m away in a high arc with HE splash; every shot reveals them; no impact marker | [0051](decisions/0051-artillery-mode-on-howitzer-tanks.md) |
| 52 | Damage by face: front 100 %, side 120 %, rear 150 % (roof 115 %); a three-level item lowers all damage taken by 10 / 20 / 30 %; depots do not heal, only the HQ; super wave units differ by paint, not a ring | [0052](decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md) |
| 55 | Healing at a heal point a little behind the HQ (not at the HQ); the camera kick only for hits from enemy tanks; no purposeless low obstacles; the parallel-lanes map is reworked from a proposal (bigger, bending lanes, more routes) | [0055](decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md) |
| 62 | lanes_03 v2 is the Match default (900 x 460 m, forest blocks, winding flank tracks, 2 x 2 m tree hit box): a front line of 4 pillboxes per team gates the depots of its half (a depot cannot be captured while they live; they never flip); tank shells deal less to some structures (`tank_damage_mult`); pillboxes and HQ AT bunkers scale every 5 min | [0062](decisions/0062-front-line-pillboxes-structure-scaling-lanes03-v2.md) |

## The player's tank

- **Driving**: arcade tank handling: quick acceleration, hull turns on the spot, reverse at a lower speed, no
  strafing, no gears. Heavier tanks turn and accelerate slower. [controls_camera](specs/controls_camera.md)
- **Turret**: follows the mouse at the tank's traverse speed; casemate tank destroyers have a limited gun arc and aim
  with the hull.
- **Gun**: left click fires a visible shell that follows a real arc: fast guns fly flat, slow HEAT guns lob over cover and can hit roofs ([ADR 0020](decisions/0020-ballistic-shells-heat.md)); reload per gun; better guns are upgrades. No friendly fire: shells pass through your own tanks, waves and structures ([ADR 0034 amendment](decisions/0034-match-units-in-the-sim.md#amendment-2026-12-01-david-no-friendly-fire)). Autocannons and MGs (Pz II / Luchs 20 mm, Stuart twin .50) fire from a magazine: hold to fire a clip of fast, low-damage rounds, then a long magazine reload ([ADR 0033](decisions/0033-magazine-guns.md)).
- **Armour**: one set per tank, front / side / rear plus roof, used for hull and turret alike ([ADR 0023](decisions/0023-one-armour-set-per-tank.md)). Angling raises effective armour; too much
  angle shows the side. A hit does 100 % of its damage on the front, 120 % on the side, 150 % on the rear (roof 115 %; a glancing
  side hit counts as front; [ADR 0052](decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md)). Your hull outline shows how strong you are toward each visible enemy.
  **Bounce chance** (built 2026-12-03, [ADR 0050](decisions/0050-progression-overhaul.md)): an AP / HEAT shell that hits the front (or glances off an angled side) bounces with a flat chance by class (heavy 20 %, casemate TD 15 %, medium 10 %, light and turreted TD 5 %), lower when the gun overpenetrates (x armour / pen), never below half; items add to it or take it from your targets, the heavies' **Brace** (Q) adds +25 points for 4 s; at most 45 %. HE never bounces. The reticle readout shows it (`· 12 % bounce`), the Alt plates `BNC`. The geometric ricochet (impact angle above 70 deg) stays.
  [tank_combat](specs/tank_combat.md)
- **HP**: one pool per tank. Penetration = full damage; below it damage falls in clear steps (90 % pen -> 90 % damage, 80 % -> 70 %, 70 % -> 40 %, less = a 10 % scratch); HE always does at least 30 %; a bounce does none ([ADR 0032](decisions/0032-readable-damage-curve-no-hull-down.md)).

## Roles and tiers

Tiers 0-5 from 1940 to 1945, with labelled prototypes up to ~1955 at tiers 4-5 ([ADR 0019](decisions/0019-progression-tiers-upgrades-caps.md),
[ADR 0026](decisions/0026-roster-families-configurations.md); draft lineups: [ROSTER_PROPOSAL](ROSTER_PROPOSAL.md)). You buy a
**chassis family** per tier and its **configurations** inside it (mainly guns). Conversions with their own role, such as
the StuG III, Jagdpanzer IV, Brummbär or M10, are tanks of their own ([ADR 0026 amendment](decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks)):
- Everyone starts in a tier 0 light tank (Pz II or M3 Stuart).
- At the HQ you buy **any tank of any tier you can afford, in any role** (no tier timers, [ADR 0050](decisions/0050-progression-overhaul.md)), and you may skip tiers.
- Team caps per role keep the mix sane (per 5 players about 1 heavy, 1 TD, 2 medium, 1 light or support; tier 5 at
  most 1).

Roles: **light/scout** (sight, speed, later call-ins), **medium** (all-rounder, wave clear), **heavy** (front line),
**TD** (big guns, fragile up close), **support** (builds AT emplacements, sandbags and tank traps; repairs; AA when
planes come, [ADR 0022](decisions/0022-support-role-builds.md)). Draft grid: [progression](specs/progression.md#tiers).

Inside each tank you upgrade, with **tank XP** earned while fighting in that tank plus a small gold fee, at the HQ
([ADR 0050](decisions/0050-progression-overhaul.md), [progression_overhaul](specs/progression_overhaul.md)):
- the **hull**: 2-3 steps in order (armour, HP, sometimes a speed cost), the first fitted on purchase;
- the **gun**: the stock gun, the tank's own upgrade gun and sidegrades, e.g. Pz IV: short 7.5 cm (HE, HEAT unlock), long 75, 10.5 cm howitzer;
- the **round** per gun: 1-2 special rounds (tungsten, HVAP, APDS, HEAT) that trade damage for penetration, chosen at the HQ.

Kits and engines are gone (speed comes from items). An owned tank you are not driving can be sold for 60 % of its price
and fees (its XP and upgrades are lost).

A well-upgraded tank beats a fresh one of the next tier, while the next tier has the higher ceiling. The **crew**
levels up, and you pick one of 2-3 skills each level. Each tank has two **abilities**: Q for the role (e.g. smoke,
ambush) and E for the tank (e.g. the vision-port shot that blinds the target) ([ADR 0021](decisions/0021-crew-levels-abilities.md),
[crew_abilities](specs/crew_abilities.md)).

## In-match economy

- **Gold** from waves near you (no last-hit timing), kills and assists, depots held, a small passive income. **Crew
  XP** comes separately, from fighting.
- **Bounty** of a tank grows with what it is worth (tank + upgrades), so killing the rich player pays for a comeback.
- **Spend** at your HQ: a **new tank** (any tier, gold and caps permitting), **upgrades** for the current tank (hull
  steps, guns, rounds: tank XP + a gold fee), **inventory items** (6 shared slots: stat items with flat or percent bonuses that combine into bigger items, plus consumables; [ADR 0040](decisions/0040-stat-items-and-recipes.md); built 2026-12-03: 11 components, 3 recipes with a level II, the three-level Spall liners (-10 / -20 / -30 % damage taken), caps per stat, sold at half price, they stay with you and count toward your bounty; since step 2 also Deflector plates, Better gunsight optics, Hardened steel and Gun crew drill (I-II), [ricochet items](specs/progression_overhaul.md#ricochet-items), [as built](specs/progression_overhaul.md#step-3-match-items-sim-2026-12-03)). Earlier tanks and their upgrades stay yours: switch back at the HQ
  for free, or sell one for 60 % of price + fees ([ADR 0036](decisions/0036-match-economy-and-shop.md), [0050](decisions/0050-progression-overhaul.md)); the crew carries over.
- Income comes mostly from fighting (waves, kills, assists) and depots; the passive income is 1 gold per second.
- Death: respawn at the HQ after a timer that grows with the match clock; you keep tank, upgrades, crew and items. Your HQ heals you like a fountain ([ADR 0042](decisions/0042-match-pacing-respawn-super-waves-fountain.md)); on a map with a heal point a little behind the HQ ([ADR 0055](decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md)) that spot is the fountain and the HQ ring itself does not heal.

## Call-ins

Scouts' signature abilities (cooldown, upgradable); others can buy one-off call-ins at a higher price. Always
telegraphed to the target (circle, siren, plane shadow), hit roof armour, countered by an AA item and by moving.
Artillery barrage, airstrike run, AT-plane overwatch. Allies have more and better call-ins (air superiority).
[call_ins](specs/call_ins.md)

## The map and match

- **Match default: `lanes_03`** (v2, [ADR 0062](decisions/0062-front-line-pillboxes-structure-scaling-lanes03-v2.md)): two bending wave lanes, an island chain of cliffs, forest blocks and
  clearings between them, winding forest flank tracks with loops along the edges, a heal point behind each HQ. Each team has a
  **front line** of 4 pillboxes forward of its depots (one by each lane, one in each inner gate): a depot cannot be captured while
  the front pillboxes of its half live; they never flip. Front pillboxes take half damage from tank shells (waves deal full), HQ AT
  bunkers 0.75; pillboxes and HQ AT bunkers grow every 5 min (4 steps). `lanes_02` and `lanes_01` stay selectable.
- Small team map (5v5, `lanes_02`): **two parallel lanes** that fork out of each HQ, split by two cliff walls that hide a third, inner route
  (a sneak / flank route, no waves; openings to both lanes at mid and at each HQ end, David 2026-12-02) to
  switch lanes (`lanes_02`, like the WC3 mod *Battleships*; [ADR 0029](decisions/0029-maps-by-team-size.md) amendment
  2026-12-01; `lanes_01` with its crossing road and field route is kept to compare), a capturable **depot** per lane
  side (team income, XP, super waves, later shop and respawn point; it does not heal, only the HQ does, ADR 0052), an **HQ** with defences at each end.
- **AI waves** of vehicles with roles and identical numbers per slot on both sides (fast car, armoured car, autocannon half-track, AT half-track, light siege, rocket heavy siege that outranges pillboxes with team vision, [ADR 0063](decisions/0063-wave-roles-siege-autocannons.md); supply trucks out of the waves for now, [ADR 0043](decisions/0043-small-fights-first-fight-fits-the-screen.md)) spawn on a
  timer and grow over time; while a team holds the enemy's depot on a lane, its waves there are stronger
  ([ADR 0042](decisions/0042-match-pacing-respawn-super-waves-fountain.md)).
- Win by destroying the enemy HQ. Prototype ~15-20 min; target ~40 min.

## Sides

Allies (US, UK; the USSR maybe later as its own nation) vs Germany, 1940-45 across the tiers (prototypes to ~1955 at the top); maps can be Italy, the east, Normandy. Both sides cover every role; each
has a doctrine (Germany: thicker fronts, more penetration, slower and dearer, strong TDs, weaker call-ins; Allies:
cheaper, faster, better traverse, more call-ins; Soviet heavies and big-gun assault guns). Whether each team is one
roster (recommended), each player picks a nation, or everything is buyable is open until Phase 2; rosters are data
so the choice is a config switch. [ADR 0009](decisions/0009-sides-allies-vs-germany.md)

## Look and sound

Stylised low-poly, "not too low": clean shapes, readable silhouettes, one shared palette, consistent bevels, our own
Blender builder from a spec per tank. The look comes from lighting, shadows and effects (muzzle flash, smoke, dust,
tracers, sparks, burning wrecks). No humans: waves are vehicles. The first "finished" tanks set the quality bar.
[art_style](specs/art_style.md). Sound: CC0 / CC BY only (public repo). The own crew calls out events (our TTS voices, German for German tanks, English for Allied; one line at a time); reference sets from games David owns stay local only ([ADR 0061](decisions/0061-crew-voices-local-reference-sets.md), [crew_voice](specs/crew_voice.md)).

## Players

David vs bots first (also the balance tool: AI-vs-AI batches). LAN later: host-authoritative, 2-4 per side, bots
fill seats; a LAN party or David with his son. [ai_and_balance](specs/ai_and_balance.md), [architecture](specs/architecture.md)
