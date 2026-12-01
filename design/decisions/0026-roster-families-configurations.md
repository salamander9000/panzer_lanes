# 0026. Roster direction: chassis families per tier with configurations; US/UK; prototypes to ~1955
- Status: Accepted (first step; lineups, abilities and numbers will be tuned)
- Date: 2026-11-30
- Decided by: David (with a roster discussion: [ROSTER_PROPOSAL](../ROSTER_PROPOSAL.md)) + architect
- Area: game
- Amends: [ADR 0019](0019-progression-tiers-upgrades-caps.md), [0009](0009-sides-allies-vs-germany.md), [0021](0021-crew-levels-abilities.md), [0008](0008-call-ins.md)

## Context
David worked out a roster, ability and team-vision proposal in a separate discussion
([design/ROSTER_PROPOSAL.md](../ROSTER_PROPOSAL.md)) and wants it as the first step, knowing that abilities,
call-ins and numbers will change.

## Decision
- **The roster proposal is the draft roster** for tiers 0-5: lineups, roles, suggested E per configuration, call-in
  direction and team vision. It replaces the historian's draft grid in `data/rosters/`. Where the proposal says
  "open" or "candidate", it stays open.
- **One chassis family, one tier.**
  - A family includes its TD, heavy and support derivatives (e.g. the Pz IV family at tier 2: short 75 / long 75 /
    105 medium, engineer, Jagdpanzer IV, Brummbär).
  - A higher tier is always a new chassis.
- **Buying and configurations.**
  - You buy a **family**; you get its stock configuration.
  - Other configurations are bought **inside the family** like upgrades and swapped at the HQ for free: guns, and
    conversions with their own role, model and E. Conversions cost more.
  - Team caps check the **active configuration's role**.
  - The gun line, armour kit and engine upgrades of [ADR 0019](0019-progression-tiers-upgrades-caps.md) stay, per
    configuration where they apply.
  - Owned tanks of earlier tiers stay usable: switch at the HQ.
- **Shared Q per role** (light Sprint, medium Smoke Screen, heavy Brace, TD Ambush, support Repair Aura).
  **E is per configuration**, from the proposal's E vocabulary.
- **Sides**: Allies are **US / UK** for now. The USSR may return later as a separate nation. Germany vs US/UK
  ([ADR 0009](0009-sides-allies-vs-germany.md) amendment).
- **Era**: tiers 0-3 are 1940-45 service vehicles, with game fits labelled. Tiers 4-5 may use paper designs and
  early Cold War prototypes **up to ~1955**, labelled "prototype" or "postwar" in the shop (e.g. US T34 heavy,
  FV4005, Centurion 95 mm CS).
- **No playable halftracks** (AI waves keep them). No wheeled player vehicles proposed.
- **Damage fairness goal**: a healthy tank of a low tier should not die to one ordinary hit, even a large howitzer
  penetration. Calibre alone gives no one-shot. Balance target, checked by batches.
- **Team vision**: the team shares the union of its spotting by default ([ADR 0016](0016-fair-view-vision-range.md)).
  **Blinded is personal**: the blinded player can't see distant enemies even when teammates spot them, and their
  own spotting contribution drops. Teammates are not affected. The crew skill "Relay" is to be redefined.
- **Call-ins direction** (Phase 4, revises [ADR 0008](0008-call-ins.md)):
  - from tier 2, scouts choose one reusable call-in module at the HQ in an inventory slot; other roles buy
    single-use call-ins;
  - candidates: AT rocket run, fragmentation bombs with a brief **Tracked** status, artillery with suppression, a
    radio-disruption **Silence** that blocks only new external call-ins / recon, and a recon flyby;
  - all telegraphed, with a recovery immunity window.
- **Roster size target**: design for up to 10v10. Tiers 2-4 aim for at least 8 meaningful configurations per side;
  gaps stay gaps rather than filler. This is a roster target, not a change to team sizes or caps.

## Alternatives
- Each tank as a separate purchase (the first ADR 0019 reading): no family identity, more buys.
- Keep the USSR now: more models before the first match loop.

## Consequences
- **Data**: `data/rosters/` is rewritten to families and configurations; the schema gets families, configurations,
  conversions and E per configuration.
- **Sandbox (Phase 2)**: tier 2 Pz IV and Sherman families with their gun configurations. The Pz IV 105 game fit
  and E per configuration go into the sandbox data. Conversions (Jagdpanzer IV, M10, ...) need new models
  (Phase 3 content).
- **Open, from the proposal's checklist**:
  - the tier 3 holes and candidates (T40/M9, Avenger);
  - which advanced Sherman variants (Jumbo, Firefly, M36) are worth including;
  - E for the tier 4 guns; the two Tiger I presets;
  - how engineer / recovery tanks fight;
  - unlock pacing and caps for 10v10; T5 rarity.

## Amendment (2026-11-30, David)
Wave units ("creeps") may be half-tracks, armoured cars and trucks; the no-halftrack rule is for player vehicles only.
The AT wave unit is a gun half-track (251/22, T48 GMC), not a towed gun.

## Amendment (2026-11-30, David): tiers 0-2 content round
- **Order:** all tier 0-2 tanks go into the game before the balance pass ("we need first all tanks in game, then we
  can start balancing"); the match loop (Phase 3) is built in parallel.
- **Greybox first:** each tank is playable in the sandbox as a greybox with real hit boxes as soon as its data
  exists; its model replaces the greybox later, tier by tier.
- **Autocannons and MGs** (Pz II / Luchs 20 mm, Stuart twin .50) fire from a **magazine**: hold to fire a clip of
  fast, low-damage shots, then a long magazine reload.
- **Left out of this round:** the support configurations (Pz III / Pz IV engineer, Matilda Scorpion, M32) until
  support builds exist (ROADMAP 3.5); the T40/M9 candidate; the Sherman extras (Jumbo, Firefly, M36).
- **Open tops** (M10) get no special rule, only a low roof armour value.

## Amendment (2026-12-01, David): own-role conversions are their own tanks
Reverses "one chassis family, one tier, including its TD and recovery derivatives". Every conversion with its own
role and hull is a **separate family** (own tank in the shop, own price, own gun line and configurations): Jagdpanzer
IV, Brummbär, M10 now (StuG III already is); later M36 Jackson (tier 3, with the tier 3 content), M32, Bergepanther and
other recovery / TD conversions. Engineer variants that keep the tank's hull (Pz III / Pz IV engineer) stay
configurations inside their family. Models stay as built ([ADR 0038](0038-conversion-models-as-family-variants.md):
parts in the parent's variants glb); only data, rosters, shop and bots change. Tiers stay as in the roster unless the
split task finds a reason.
