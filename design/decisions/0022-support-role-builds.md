# 0022. Support role: builds emplacements, repairs; AA when planes arrive
- Status: Accepted
- Date: 2026-11-30
- Decided by: David (idea: "build towers, bunkers with AT guns for defence, AA guns") + architect
- Area: game

## Context
David wants a support role "even earlier" than call-ins, to "help repair / defend from airstrikes", and suggested
building towers: bunkers with AT guns or AA guns.

## Decision
- **Support is a role from the first match loop**, with its own vehicles per tier. Draft: Sd.Kfz. 251 Pionier /
  Bergepanther, M32 ARV / Sherman Dozer / Churchill AVRE; the historian proposes the lines.
- It **builds** from a small menu. Each build has a gold cost, a build time, a cap per player and slow decay unless
  the support stays near:
  - **AT gun emplacement**: a static gun with a narrow arc and its own sight. It counts as a unit for gold and
    sight.
  - **Sandbag wall**: new low cover for hull-down ([ADR 0018](0018-hull-down-smaller-target.md)).
  - **Tank traps**: block movement, not shots.
  - **AA emplacement**: shoots down or weakens airstrikes, and hits light vehicles and waves. It comes with
    call-ins.
- **Abilities**: Q = repair aura (role); E per tank (e.g. smoke, tow).
- Support counts against the composition caps ([ADR 0019](0019-progression-tiers-upgrades-caps.md)).

## Alternatives
- Support only with call-ins (flak first): no job before planes.

## Consequences
- Static player-owned units in the sim; the same machinery as depot and HQ bunkers.
- Bots get "fortify" builds.
