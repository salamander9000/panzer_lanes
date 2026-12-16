extends RefCounted
## Which tiers of the modular garage have their own art (design/specs/modular_garage.md "Single starter and live component art"), the one place
## the garage tests read it from. No class_name: use `preload("res://tests/unit/garage_tiers.gd")`.
##
## THE SWITCH: [constant COMPLETE_MAX_TIER]. T1..COMPLETE_MAX_TIER are complete (real art in every slot of both factions, no repeat, not a
## recolour or scaled copy of another tier or of the other faction: tests/unit/test_garage_art_complete.gd); every tier above it keeps the labelled
## placeholders. T1-T4 are complete (4); flip it to 5 in the commit that puts the T5 entries into data/view/garage_playground.json (then no
## placeholder is left and the wedge / stand-in tests that use [method first_placeholder] need a synthetic placeholder).

const COMPLETE_MAX_TIER: int = 4
## The highest tier the garage has (T0 starter .. T5).
const MAX_TIER: int = 5


## The complete tiers, 1..[constant COMPLETE_MAX_TIER].
static func complete_tiers() -> Array[int]:
	var out: Array[int] = []
	for t in range(1, COMPLETE_MAX_TIER + 1):
		out.append(t)
	return out


## The tiers above the complete ones (placeholders), COMPLETE_MAX_TIER + 1 .. [constant MAX_TIER]; empty once every tier is complete.
static func placeholder_tiers() -> Array[int]:
	var out: Array[int] = []
	for t in range(COMPLETE_MAX_TIER + 1, MAX_TIER + 1):
		out.append(t)
	return out


## The lowest tier that is still a placeholder (for tests that need a wedge casemate or a labelled stand-in); [constant MAX_TIER] once
## everything is complete (then such a test has nothing to look at: see [method has_placeholders]).
static func first_placeholder() -> int:
	return mini(COMPLETE_MAX_TIER + 1, MAX_TIER)


## True while at least one tier is still a placeholder.
static func has_placeholders() -> bool:
	return COMPLETE_MAX_TIER < MAX_TIER
