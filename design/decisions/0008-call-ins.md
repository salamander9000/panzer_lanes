# 0008. Call-ins: artillery, airstrike, AT-plane overwatch
- Status: Accepted
- Date: 2026-11-28
- Decided by: David
- Area: game

## Context
David: scouts/light tanks can call in airstrikes, artillery and AT-plane overwatch.

## Decision
- Scouts' signature abilities (cooldown, upgradable in the shop); other roles can buy one-off call-ins at a higher price.
- Artillery barrage (area, delay), airstrike run (line), AT-plane overwatch (a plane circles for a while and dives
  on spotted or firing enemy tanks).
- Always telegraphed to the target (circle, siren, plane shadow) so they can be dodged; they hit roof armour
  (heavies fear them); countered by an AA item (later a flak vehicle).
- Allies have more and better call-ins (air superiority). Detail: [specs/call_ins.md](../specs/call_ins.md).

## Alternatives
- Call-ins for everyone equally: scouts lose their identity. - No telegraph: unfun deaths.

## Consequences
- Needs spotting/fog rules so 'spotted' means something (Phase 3).

## Amendment (2026-11-30, David): direction for Phase 4
From tier 2, scouts pick one reusable call-in module at the HQ in an inventory slot; other roles buy single-use
call-ins. Candidates: AT rocket run, fragmentation bombs (brief Tracked status), artillery with suppression, radio
disruption (Silence: no new external call-ins / recon), recon flyby; telegraphed, with recovery immunity. The
call-ins spec is revised in Phase 4 ([ADR 0026](0026-roster-families-configurations.md)).
