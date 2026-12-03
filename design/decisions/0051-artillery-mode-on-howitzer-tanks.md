# 0051. Artillery mode: the howitzer versions of tanks we have can deploy and shell at long range

- Status: Accepted (rules); every number is a first guess for balancing
- Date: 2026-12-03
- Decided by: David (idea 2026-12-02, [IDEAS](../IDEAS.md); carrier choice "option A", no new models, 2026-12-03); details: architect
- Area: game
- Amends: [ADR 0016](0016-fair-view-vision-range.md) (gun range no longer than sight), [0032](0032-readable-damage-curve-no-hull-down.md) (no splash)

## Context
David wants artillery SPGs with an arty mode: mobile they are normal howitzers, deployed they cannot move and shell
bunkers, the HQ and "campers" behind walls from far away. No new models are built now, so the Wespe / Hummel / Priest /
Sexton have to wait. The howitzer versions of five tanks have complete model parts, and four of them carry an E
ability ("Demolition shot") that does nothing in the sim.

## Decision
- **Carriers (option A):** artillery mode is the **E ability "Deploy"** of the howitzer configurations we have:
  StuG III 10.5 cm StuH 42, Panzer IV 10.5 cm, Brummbär 15 cm, Sherman 105 mm, Churchill 95 mm (it loses Smoke
  Shell). Demolition shot is removed. Dedicated SPG tanks in the support role come when models are built again.
- **Mobile:** unchanged, a normal howitzer at the howitzer range.
- **Deployed:** E while standing still deploys (a few seconds), E again packs up. Deployed, the tank cannot drive (it
  can pivot slowly), the gun reaches about **100 m** with a high arc and has a minimum range, the shell lands on the
  aimed ground point (no snapping to tanks) and does **HE splash** in a small radius. Per-shell damage is moderate
  and the reload longer than mobile.
- **Reveal:** each deployed shot shows the tank to the enemy team (world and minimap) for a few seconds, whatever
  the distance and cover. **No impact telegraph** (David): the warning is the reveal, the visible shell and its
  flight time.
- **Past sight:** a deployed gun may reach past the tank's own sight; what the team sees makes it an aimed shot
  (amends ADR 0016; the rule "gun range no longer than sight" stays for every mobile gun).
- **Splash** exists only on deployed shots for now, so mobile howitzers play as before. Call-in shells
  ([call_ins](../specs/call_ins.md)) reuse the same damage path later.
- **Camera:** while deployed the default zoom and the aim leash fit the gun's range.
- **Bots do not deploy.** They react: leave a shelled area, and a light or medium goes for a revealed gun. Bunkers
  cannot answer a deployed gun (that is the siege purpose).
- **Later, not now:** sight by role (also a balance lever: "when we do not want to play with penetration / armour
  numbers, we can adjust vision", David 2026-12-03), a cap per team, SPG tanks of their own.

Rules, data keys, numbers, build order and tests: [artillery](../specs/artillery.md).

## Alternatives
- Own support-role tanks now (StuH 42, Sherman 105 as their own families): more roster work, collides with the gun
  trees of [ADR 0050](0050-progression-overhaul.md).
- Wespe / Hummel / Priest named over the wrong models: misleading on screen.
- An impact marker on the ground: David decided against it.

## Consequences
- Sim: a deploy status, a deployed gun (a second composed definition, so every reader of the gun keeps working), a
  high-arc solution with a minimum range, splash damage through the same gates as a shell hit, a reveal state read
  by `Vision`. New state is hashed only when set, so old seeds stay valid.
- The victim can be hit from off screen again; the reveal and the shell's flight are the answer. Needs David's play.
- Thick-armoured carriers (Brummbär) are hard to hunt: a balance question for later.
