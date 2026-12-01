# 0041. Match bots: a match brain over the duel brain, shop plans, 5v5 seats
- Status: Accepted (first slice; David may overrule any point, see APPROVALS)
- Date: 2026-12-01
- Decided by: orchestrator (task `match-bots`, roadmap 3.7 and the tool half of 3.8)
- Area: sim/ai, data/ai, tools, game
- Builds on: [ADR 0016](0016-fair-view-vision-range.md) (fair view), [ADR 0034](0034-match-units-in-the-sim.md) (match units, no friendly fire amendment), [ADR 0036](0036-match-economy-and-shop.md) (economy, shop)

## Context
The match loop (match core, economy, shop) ran with at most one tank per side. A full match needs nine bots that play
like players: lanes, waves, depots, retreat, shopping within the caps, and the duel fight that already exists. The specs
([ai_and_balance](../specs/ai_and_balance.md#match-brain-phase-2-3-draft), [progression](../specs/progression.md#bots-match-brain))
only sketch the brain; the choices below fill it in.

## Decision
- **Two layers.** `MatchBot` (`sim/ai/match_bot.gd`) owns the strategy (mode, goal, shop) and wraps one `DuelBot`, which
  keeps the tank fight (target tracking, angling, cover, flank, gunnery, abilities, crew picks). The match brain steers the
  duel bot through opt-in hooks (goal override that keeps the duel's gunnery, lowest-HP focus, a shared per-team view cache,
  soft obstacles for allies). With the hooks off the duel is byte-identical.
- **Modes**: `advance` (behind the own wave front on its lane, the lead capped early), `units` (shoot wave vehicles and
  structures when no tank is near), `fight` (an enemy tank seen within `fight_m`: the duel brain drives), `capture`,
  `assault` (HQ bunkers, then the HQ while it can be damaged), `defend` (own depot being taken, own HQ losing HP),
  `recall` / `heal`, `shop`, `dead`. A team **push** (a numbers lead from the kill feed) lets the bots leave the waves.
- **Roles and lanes by team slot** (data `ai/match.json`): medium, heavy, TD, medium, light; the human is slot 0. Lane by
  role (road: medium, heavy, TD; field: medium, light), each bot on its own lateral offset.
- **Shop plans in data** (`ai/builds.json` `shop`): per side and role an ordered list of `{family, config}` steps, interim
  steps where the role has no tank yet at a tier (e.g. Germany heavy: Pz III, then Pz IV + Brummbaer). A `cap` refusal
  falls back by `fallback_roles` and the bot keeps its new role. Bots only send shop requests `Shop.check` accepts (0
  refused in every run); one request per team slot tick so teammates never race for a capped slot.
- **Heal where the rules heal**: a recalling bot goes to a depot its team holds (depots heal); the HQ does not heal
  (no new rule), so there it uses a repair kit, shops and goes back out. Whether the HQ should heal is a question for David.
- **Fair play**: bots read their own tank, their team's sight (`Vision`), public state (clock, depot owners and progress,
  structure and HQ HP bars, alive counts from the kill feed), their own gold and the shop queries; nothing hidden.
- **Seats**: `MatchSeats` interleaves the teams (seat 0 = the player, seat 1 = the first opponent, as in the 1v1 match);
  `lanes_01` gets five `hq` places per team (B127). The start panel has Teams 1v1 / 3v3 / 5v5 (default 5v5 in Match).
- **Batch**: `tools/batch.sh match` runs NvN all-bot matches with per-run JSON lines and a summary, in parallel with
  `--jobs`. It only reports; no balance numbers were changed.

## Consequences
- The bots play the loop, but in the first batches the **matches stall**: both teams brawl at the centre where the lanes
  meet, defenders respawn in 8-15 s next to two AT bunkers, and gold piles up with nothing left to buy. The levers
  (respawn time, HQ / bunker numbers, a gold sink via [ADR 0040](0040-stat-items-and-recipes.md), HQ heal) are design and
  balance decisions, left to the architect / David (B159). Two bot-side attempts are built and switched off by data
  (`siege_after_s`, `late_push_*` in `ai/match.json`): going past the wave front when the lane is clear, and a lower push
  threshold late; in 8-run batches neither made an HQ fall (32 / 32 time-outs). Scratch experiments: an HQ open all match
  (`hq_needs_depot` false) still took 0 damage in 8 runs; respawn x3 gave 1 HQ kill in 8. A 5v2 push does end a match.
- **No friendly fire** (ADR 0034 amendment, David) was built in this task: shells pass through own tanks, wave vehicles and
  living structures, so the bots have no ally-in-the-line check.
- A pinned 5v5 match hash exists, on live data: data or bot changes re-pin it.
- Bot cost: a headless 5v5 runs at about 80 ticks/s (a 20 minute match takes ~7 min of wall time).
