# 0016. Fair view: sight range is a sim rule, the camera fits one world area on every screen
- Status: Accepted
- Date: 2026-11-29
- Decided by: David (middle fight distance; "someone with a big screen must not have an advantage") + architect
- Area: game

## Context
In the first played duel David saw only ~30 m around his tank, while the bot engaged at 70-85 m and guns reached
200 m: he was shot from "3 screens away". He chose the middle distance (fights at 40-70 m, max ~100 m) on the
condition that a bigger or wider screen gives no advantage.

## Decision
- **Sight is a sim rule.** Every tank has a sight range (`vision_m`, tank data with a default in `rules/sim.json`,
  first guess 100 m; scouts more later), and `high` obstacles and wrecks block line of sight (amended David 2026-12-01: wrecks no longer block sight; they still block movement and low shells). Enemies outside sight
  are not drawn and cannot be targeted by bots. The player can still fire blind; shells fly to the gun's max range.
  Later fog of war / spotting ([QUESTIONS](../QUESTIONS.md) Q3) builds on this rule.
- **Gun range no longer than sight.** `max_range_m` is about the sight range (first guess 100-110 m). Bots
  engage at ~40-70 m. Penetration tables stay keyed by game metres (`range_scale` 10).
- **The camera fits one world area.** On every aspect ratio and resolution the camera fits the same world rectangle
  around the camera target, at every zoom level. It fits the rectangle rather than filling the screen, so the
  rectangle is always fully visible. Extra screen area, such as the sides of an ultrawide, shows terrain and allies,
  never enemies outside sight.
- **Wide zoom** (David, 2026-11-29). The mouse wheel zooms from close, where tanks are big and readable, out to a
  rectangle at least 200 m across, so you can see past the whole sight circle. This is for situational awareness
  and to cancel any screen-size advantage: everyone can zoom out to the same rectangle. Zoom never changes sight.
  When zoomed out, tanks keep a minimum on-screen size with team-coloured markers, and the HUD stays readable.
- **Look-ahead toward the cursor** (RMB further) lets every screen see out to the sight range in the aimed
  direction at the default zoom.
- **Off-screen indicators.** Enemies in sight but outside the screen get an edge arrow, and hits taken from an
  unseen shooter show a direction indicator.
  - Amended 2026-11-30 (B031, David): the edge applies at the shared world rectangle of the camera fit, not at the
    screen edge. An enemy outside that rectangle is shown only as an edge arrow, so a wider screen shows no extra
    enemies. It still shows extra terrain and allies.

## Alternatives
- Zoom far out (fights at 50-120 m, tiny tanks); shrink the fight (25-50 m, max ~60 m): see the decision
  conversation, David picked the middle.
- Clamp ultrawide to a 16:9 horizontal FOV (the first camera did this): it took away vertical view on wide screens
  and still let screen size decide what you see.

## Consequences
- Fairness does not depend on hardware: what matters (enemy visibility, range) is decided in the sim, which is also
  what LAN needs.
- Guns' `max_range_m` and bot ranges change in data; the duel arena may need more cover in the new fight band.
- [controls_camera](../specs/controls_camera.md) and [tank_combat "Scale"](../specs/tank_combat.md#scale-arcade)
  follow this ADR.

## Amendment (2026-11-30, David): show what is on screen
The B031 rule (enemies outside the shared rectangle shown only as arrows) is **withdrawn**. In play it felt wrong:
an enemy visible at the screen edge was hidden. Every enemy in your team's sight that is on your screen is drawn;
edge arrows are only for enemies in sight but off screen. Fairness rests on the sim's sight range and the same zoom
limits for everyone: a wide screen sees a bit more width at the default zoom, and anyone can zoom out to see the
whole sight circle.

## Amendment (2026-11-30, David): darker fog of war
What your team cannot see is visibly **darker** on screen: the area outside the team's sight (100 m circles cut by
line-of-sight shadows behind high obstacles) is dimmed, so you know where you actually see. The shape comes from the
sim's sight rule (one model), the view only draws it.
As built (2026-11-30, feedback-view, decided by: orchestrator): `VisionShape` (pure sim helper) builds the shape, `FogView`
dims everything outside it with a soft edge (`data/view/fog.json`, on by default, `--fog=off`); the sight ring is hidden while
the fog is drawn; smoke is cut approximately. Details: [controls_camera](../specs/controls_camera.md#screen-feedback-2026-11-30-davids-sandbox-feedback-approvals-a10---a11).

## Amendment (2026-12-03, David): a deployed gun may reach past sight
"Gun range no longer than sight" stays for every mobile gun. A howitzer tank in **artillery mode**
([ADR 0051](0051-artillery-mode-on-howitzer-tanks.md)) reaches about 100 m, past its own 50 m sight; what its team sees
makes the shot an aimed one, and each shot reveals the shooter. The validator checks the gun's `deployed` range
separately. Sight by role (heavies see short, lights far) is parked; David keeps it as a balance lever.
