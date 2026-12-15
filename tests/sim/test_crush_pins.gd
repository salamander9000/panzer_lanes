extends GutTest
## Maps without destructible scenery must not notice round 3 (ADR 0070: spatial index, crush rule, bots): bot matches on the frozen data snapshot give the state hashes the
## code **before** the round-3 sim work gave (taken from the unchanged `main` checkout, 900 ticks, seed 11, 3v3 `normal` bots on the lanes maps, 1v1 duel bots on the duel arena,
## 2v2 skirmish bots). A change that moves one of them is a behaviour change of the rules: check it is meant, then re-pin.

const PINS := {
	"lanes_01": 8931651359940168744,
	"lanes_02": -1248953928154062966,
	"duel_arena": 6605148494193947207,
	"skirmish_01": 5888125201319730115,
}


func after_each() -> void:
	EconomyTestUtil.cleanup()


func _hash_of(map_id: String) -> int:
	var db := EconomyTestUtil.snapshot_db()
	var setup: MatchSetup
	if map_id == "duel_arena":
		setup = MatchSetup.new()
		setup.map_id = map_id
		setup.start = "headon"
		setup.add_seat(0, "pz4h")
		setup.add_seat(1, "m4_75")
	elif map_id == "skirmish_01":
		setup = SkirmishSeats.make_setup(db, map_id, 2, ["germany", "allies"], "", 2, 3)
	else:
		setup = MatchSeats.make_setup(db, map_id, 3, ["germany", "allies"])
	var m := Match.new(db, setup, 11)
	var bots: Array = []
	for seat in m.state.tanks.size():
		bots.append(MatchBot.new(db, m, seat, "normal") if map_id.begins_with("lanes") else DuelBot.new(db, m, seat, "normal"))
	for n in 900:
		var commands: Dictionary = {}
		for b in bots:
			commands[b.seat_id] = b.command_for_tick(m)
		m.step(commands)
	return m.state_hash()


func test_lanes_01_hash_is_unchanged() -> void:
	assert_eq(_hash_of("lanes_01"), PINS["lanes_01"])


func test_lanes_02_hash_is_unchanged() -> void:
	assert_eq(_hash_of("lanes_02"), PINS["lanes_02"])


func test_duel_arena_hash_is_unchanged() -> void:
	assert_eq(_hash_of("duel_arena"), PINS["duel_arena"])


func test_skirmish_01_hash_is_unchanged() -> void:
	assert_eq(_hash_of("skirmish_01"), PINS["skirmish_01"])
