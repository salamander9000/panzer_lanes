class_name MatchState
extends RefCounted
## All mutable state of one match. Callers (view, bots, tests) read it; only [Match] changes it.

var tick: int = 0
## The match's single random stream (seeded from the match seed; two draws per shot, plus one for a random start).
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Tanks by id (= seat index). Dead tanks stay in the array with `alive == false`.
var tanks: Array[TankState] = []
var shells: Array[ShellState] = []
var wrecks: Array[WreckState] = []
var map: MapDef = null
var next_shell_id: int = 0
## Collision pairs in contact at the end of the last tick (sorted keys), so `collision` events fire on contact begin.
var contacts: Array[String] = []
## Name of the start scenario in use (resolved when the start was `random`).
var start_name: String = ""
## Smoke clouds in the order they were made (ids ascending) and the next id.
var smokes: Array[SmokeArea] = []
var next_smoke_id: int = 0
## Setup switches (hashed): abilities usable at all; crew XP earned (the duel sandbox sets crew levels directly).
var abilities_enabled: bool = true
var crew_xp: bool = false
## Typed `data/abilities.json` (not state, not hashed): [Vision], [Gun] and [Shells] read the status numbers from it. Null
## in a hand-built state: no ability effects.
var ability_rules: AbilityRules = null
## Typed `data/crew.json` (not state, not hashed). Null in a hand-built state: no crew XP, offers or picks.
var crew_rules: CrewRules = null


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(tick)
	ctx.put_int(rng.seed)
	ctx.put_int(rng.state)
	ctx.put_int(next_shell_id)
	ctx.put_string(start_name)
	ctx.put_int(next_smoke_id)
	ctx.put_bool(abilities_enabled)
	ctx.put_bool(crew_xp)
	ctx.put_int(smokes.size())
	for sm in smokes:
		sm.hash_into(ctx)
	ctx.put_int(tanks.size())
	for t in tanks:
		t.hash_into(ctx)
	ctx.put_int(shells.size())
	for s in shells:
		s.hash_into(ctx)
	ctx.put_int(wrecks.size())
	for w in wrecks:
		w.hash_into(ctx)
	ctx.put_int(contacts.size())
	for c in contacts:
		ctx.put_string(c)
