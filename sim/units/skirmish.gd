class_name Skirmish
extends RefCounted
## The kill score of a skirmish (ADR 0043, design/specs/progression.md "Skirmish"). Stateless; the state is [member MatchState.kills]
## and [member MatchState.kill_target], the numbers are `data/rules/skirmish.json`.
##
## Every `tank_destroyed` of the shell phase whose killer is a tank of the other team counts one kill for the killer's team (a team
## kill, a unit kill or no killer counts for nobody). After the whole phase, so that two tanks that kill each other in the same tick both
## count: a team with `kill_target` kills or more has won; both at once, the higher count wins and equal counts are a draw. Sets
## [member MatchState.winner] (`0` / `1`, or [constant MatchState.DRAW]) and emits `match_ended {winner, draw, reason: "kill_score",
## kills: [team 0, team 1], target}` once; [method Match.step] does nothing after that.


## Counts the kills of the events from index [param from] (the shell phase) and decides the match. Call once per tick in match mode of a skirmish.
static func after_shell_phase(state: MatchState, events: Array[SimEvent], from: int) -> void:
	if state.winner >= 0:
		return
	for i in range(from, events.size()):
		var e := events[i]
		if e.type != &"tank_destroyed":
			continue
		var by := int(e.data["by"])
		if by < 0:
			continue
		var killer_team := state.tanks[by].team
		if killer_team != state.tanks[int(e.data["tank"])].team:
			state.kills[killer_team] += 1
	var a := state.kills[0]
	var b := state.kills[1]
	if a < state.kill_target and b < state.kill_target:
		return
	var draw := a == b
	state.winner = MatchState.DRAW if draw else (0 if a > b else 1)
	events.append(SimEvent.new(state.tick, &"match_ended", {"winner": -1 if draw else state.winner, "draw": draw,
			"reason": "kill_score", "kills": [a, b], "target": state.kill_target}))
