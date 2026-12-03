# 0055. Heal point behind the HQ, hit kick only from tanks, parallel-lanes map rework

- Status: Accepted (direction); the map layout is chosen by David from a proposal
- Date: 2026-12-03
- Decided by: David (play feedback)
- Area: game
- Amends: [ADR 0042](0042-match-pacing-respawn-super-waves-fountain.md) (the HQ fountain), [0048](0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md) (hit cue), [0029](0029-maps-by-team-size.md) (lanes_02)

## Context
David after playing the parallel-lanes map (2026-12-03): "When creeps are shooting at you, your vision should not
shake, only from enemy tanks." "On the map are some low obstacles, hedgehog, sandbags etc. They serve no purpose other
than basically block you from movement." "We also need to make the parallel lanes map nicer, it is rough. Better than
before, but still really early development." "On the map you should not have healing and HQ at one place. I think both
Battleships and Battle Tanks have healing a little bit behind." "Add more ways to get around, not just straight lines.
The map can be even bigger, no problem there."

## Decision
- **Hit kick only from tanks.** The camera kick of the "you got hit" cue plays only for hits by enemy tanks; hits by
  wave units and structures keep the quieter cues (flash, direction, sound, HP bar).
- **A heal point behind the HQ.** Healing moves from the HQ's own ring to a separate place a little behind it (away
  from the front), as in *Battleships* and *Battle Tanks*. The HQ keeps the shop and the respawn. Bots heal there.
- **Low obstacles with no purpose go.** Hedgehogs, sandbags and the like that only stop movement are removed from the
  map or placed only where they deliberately shape a route (shells fly over them since [ADR 0032](0032-readable-damage-curve-no-hull-down.md),
  so they give no cover).
- **The parallel-lanes map is reworked:** bigger where it helps, lanes that bend instead of two straight lines, more
  ways round (connections, loops, flank routes), a nicer and more finished look with the world kit. David picks the
  layout from a proposal with plans before anything is built (he wants to refine ideas first). The map was built by
  another session; this session takes it over with David's request.

## Alternatives
- Give low obstacles their cover back (hull-down): removed by ADR 0032 as unreadable.
- Tanks crush low obstacles: asked in the map proposal.

## Consequences
- Sim: the fountain is tied to a heal objective instead of the HQ ring (map data + rules); bots' heal target moves.
- A longer way home to heal on top of depots not healing ([ADR 0052](0052-face-damage-reduction-item-depots-super-wave-paint.md)).
- A bigger map means longer drives (David: "no problem"); artillery at ~100 m must be considered in the lane spacing.

## Amendment (2026-12-03, David): two wave lanes, ways around, a little asymmetry
"I want to keep 2 lanes where creeps are coming from, but have there ways around! Also inside the cliff, make it a
little bit asymmetrical, take inspiration from W3 maps in Battleships." The rework keeps exactly two wave lanes; the
routes round them and through the inner area between them are the point; the map is not a perfect mirror (asymmetry
mainly in the inner area, the side routes and the dressing), while drive times and objective distances stay equal for
both teams. This relaxes "maps are generated point-symmetric" ([ADR 0031](0031-map-terrain-objectives-schema.md)) to
"fair, with a symmetric skeleton".
