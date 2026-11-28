# 0002. Deterministic command-driven sim on a 2D plane, fixed 30 Hz tick
- Status: Accepted
- Date: 2026-11-28
- Decided by: architect
- Area: tech

## Context
We need AI-vs-AI batches for balance (thousands of fights, headless, fast) and later LAN multiplayer. Both want the
rules separate from rendering and driven by inputs that can be replayed. hotf proved the sim/game split.

## Decision
- `sim/` holds all rules: pure GDScript `RefCounted` classes, no nodes, no Godot physics, no clock reads, seeded RNG.
- Fixed tick 30 Hz; the view interpolates between ticks.
- The world is a **2D plane (x, z)** with heights where they matter (shell height, hull/turret height, low walls).
  Own simple collision: circles and oriented boxes, polygons for map obstacles.
- **Everything is a command** per tick (throttle, steer, turret aim point, fire, use item, buy, call-in target).
  Player input, bots and later LAN clients all produce commands; the sim consumes them.
- Same data + seed + command stream => identical event log and state hash (tested).

## Alternatives
- Godot physics (RigidBody/VehicleBody): realistic feel for free, but not deterministic, node-bound, slow headless.
- Full 3D sim: needed only for terrain-height ballistics; not worth it for an arcade game.

## Consequences
- Batches run headless at many times real time; LAN = host runs the sim, clients send commands and get snapshots.
- Driving feel must be tuned by hand in the sim (no physics engine).
