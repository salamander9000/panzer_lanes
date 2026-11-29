# 0027. Arcade gravity plus a per-gun gravity multiplier for arcing guns
- Status: Accepted
- Date: 2026-11-30
- Decided by: orchestrator (task `ballistics`, roadmap 2.2; B042)
- Area: game data
- Builds on: [ADR 0020](0020-ballistic-shells-heat.md)

## Context
B042 set the targets. Arcing guns (`kwk37_l24` at 110 m/s, `m4_105` at 90 m/s game speed) must peak at 6 m or more
when firing at 80-100 m, so they clear a house. Flat guns (200-250 m/s) must peak at 1 m or less at 100 m. Any single
gravity fails one of the two targets. With one shared g, the arcing guns need about 65-85 m/s² while the flat guns
allow at most about 30 m/s². The other fix is to slow the arcing guns to about 60 m/s, which doubles the time of
flight (1.4 s at 90 m) and makes them nearly useless against moving tanks.

## Decision
- `rules/sim.json` `ballistics.gravity_mps2` = 20 (arcade scale, estimated). Every gun uses it.
- Optional per-gun `gravity_mult` (default 1.0) scales it for that gun's shells: `kwk37_l24` 3.5 (g 70) and `m4_105`
  3.0 (g 60), both estimated. The real speed order stays the same.
- The reading of the target is a peak of at least 6 m at 90 m, the middle of 80-100 m. At 80 m the L/24 peaks at
  about 5 m. Meeting 6 m at 80 m would need g about 85, and at the real 20° elevation limit the L/24 would then fall
  short of `max_range_m` 110.
- Results (muzzle 2.06 m, aim 0.9 m):
  - L/24: 7.8 m peak at 90 m, 0.85 s flight, 116 m reach at 20°.
  - 105: 10.0 m peak, 1.06 s flight, 130 m reach at 35°.
  - Flat guns at 100 m: at most 0.18 m above the line of sight (`m3_75`).
- There is still one ballistic model (`Ballistics`). `gravity_mult` is a gun parameter like the shell speed.

## Alternatives
- Lower the arcing guns' speeds to about 60 m/s with one gravity. This keeps the physics honest, but the flight time
  is far too long for an arcade duel.
- Raise every flat gun's speed to about 290-330 m/s with one high gravity. This changes the lead and the feel of
  every tuned gun.

## Consequences
- A test reads the real data and asserts both B042 targets, so a data change that breaks them fails the suite.
- New arcing guns (call-ins, SPGs) set their own `gravity_mult`.
