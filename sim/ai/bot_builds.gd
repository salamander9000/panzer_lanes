class_name BotBuilds
extends RefCounted
## Crew skill choices of the bots (`data/ai/builds.json`: skill preference per role, implemented skills only).

## The offered skill that comes first in [param role]'s build list ([param builds] = `db.ai("builds")["builds"]`); none of
## the offers listed -> the first offer; no offers -> `""`. `scout` counts as `light`.
static func pick(builds: Dictionary, role: String, offers: Array[String]) -> String:
	if offers.is_empty():
		return ""
	var list: Array = builds.get(_role_key(role), [])
	for skill: String in list:
		if offers.has(skill):
			return skill
	return offers[0]


## Skill ranks of a bot crew that made [param picks] picks: round-robin through the role's build list, one rank per pick,
## rank caps respected (the length of the skill's rank arrays in `crew.json`), skills with `implemented: false` skipped.
## Fewer ranks when the whole list is at its caps. E.g. medium [fast_loader, steady_aim, snap_lay], 5 picks ->
## fast_loader 2, steady_aim 2, snap_lay 1. Used by `--crew-level N` (N - 1 picks).
static func build_ranks(db: DataDB, role: String, picks: int) -> Dictionary:
	var ranks := {}
	var skills: Dictionary = db.crew().get("skills", {})
	var list: Array = db.ai("builds").get("builds", {}).get(_role_key(role), [])
	var left := picks
	while left > 0:
		var progressed := false
		for skill: String in list:
			if left <= 0:
				break
			if not skills.has(skill) or not bool(skills[skill].get("implemented", true)):
				continue
			if int(ranks.get(skill, 0)) >= max_rank(db, skill):
				continue
			ranks[skill] = int(ranks.get(skill, 0)) + 1
			left -= 1
			progressed = true
		if not progressed:
			break
	return ranks


## Highest rank of crew skill [param skill] (the length of its rank arrays in `crew.json`; 0 when unknown).
static func max_rank(db: DataDB, skill: String) -> int:
	var s: Dictionary = db.crew().get("skills", {}).get(skill, {})
	var cap := -1
	for key: String in s.get("ranks", {}):
		var n := (s["ranks"][key] as Array).size()
		cap = n if cap < 0 else mini(cap, n)
	return maxi(cap, 0)


static func _role_key(role: String) -> String:
	return "light" if role == "scout" else role
