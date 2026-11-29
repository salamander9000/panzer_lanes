class_name CrewState
extends RefCounted
## The crew of one tank: level, XP, chosen skill ranks and the open level-up offer. Part of [TankState]; hashed.
## The abilities code reads `level` (unlocks); the XP / offer / pick rules are [Crew]'s.

var level: int = 1
## XP towards the next level (fractional XP accumulates).
var xp: float = 0.0
## Skill id -> rank (1..max rank); skills without a rank are absent.
var ranks: Dictionary = {}
## The open offer (skill ids), empty when none.
var offers: Array[String] = []
## Tick the open offer times out (first offer is taken); -1 when none.
var offer_deadline_tick: int = -1
## Level-ups waiting for an offer (one offer is open at a time).
var pending_levels: int = 0
## Attacker tank id -> tick it last damaged this tank (the assist record; only kept when the match has crew XP).
var damagers: Dictionary = {}


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(level)
	ctx.put_float(xp)
	var keys: Array = ranks.keys()
	keys.sort()
	ctx.put_int(keys.size())
	for k: String in keys:
		ctx.put_string(k)
		ctx.put_int(int(ranks[k]))
	ctx.put_int(offers.size())
	for o in offers:
		ctx.put_string(o)
	ctx.put_int(offer_deadline_tick)
	ctx.put_int(pending_levels)
	var ids: Array = damagers.keys()
	ids.sort()
	ctx.put_int(ids.size())
	for id: int in ids:
		ctx.put_int(id)
		ctx.put_int(int(damagers[id]))
