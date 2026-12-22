extends RefCounted
## Which tiers of the modular garage have their own art (design/specs/modular_garage.md "Single starter and live component art"), the one place
## the garage tests read it from. No class_name: use `preload("res://tests/unit/garage_tiers.gd")`.
##
## THE SWITCH: [constant COMPLETE_MAX_TIER]. T1..COMPLETE_MAX_TIER are complete (real art in every slot of both factions, no repeat, not a
## recolour or scaled copy of another tier or of the other faction: tests/unit/test_garage_art_complete.gd); every tier above it keeps the labelled
## placeholders. T1-T5 are complete (5): no placeholder is left in the data.
##
## The placeholder code paths (labelled stand-ins, the casemate wedge proxy) stay in the game whether or not the data still has a placeholder:
## tests of them use [method placeholder_view], a copy of the view data with a synthetic placeholder tier, never the data's own tiers.

const COMPLETE_MAX_TIER: int = 5
## The highest tier the garage has (T0 starter .. T5).
const MAX_TIER: int = 5
## The tier that is a placeholder in [method placeholder_view].
const PLACEHOLDER_TIER: int = MAX_TIER
const STAND_IN_LABEL: String = "stand-in: later tier, art not built"
## faction -> slot -> family -> the model that stands in (the placeholders T5 had before its own art).
const STAND_INS: Dictionary = {
	"axis": {
		"hull": {"light": "luchs", "medium": "panther", "heavy": "tiger1"},
		"turret": {"light": "luchs", "medium": "panther", "heavy": "tiger1"},
		"gun": {"light": "luchs", "medium": "panther", "heavy": "tiger1", "autocannon": "luchs", "howitzer": "wespe"},
	},
	"allies": {
		"hull": {"light": "m24", "medium": "comet", "heavy": "pershing"},
		"turret": {"light": "m24", "medium": "comet", "heavy": "pershing"},
		"gun": {"light": "m24", "medium": "comet", "heavy": "pershing", "autocannon": "stuart", "howitzer": "m7_priest"},
	},
}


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


## True while at least one tier is still a placeholder.
static func has_placeholders() -> bool:
	return COMPLETE_MAX_TIER < MAX_TIER


## A deep copy of the view data [param view] whose [constant PLACEHOLDER_TIER] is a placeholder: every hull / turret / gun entry a labelled
## stand-in ([constant STAND_INS]), every casemate the wedge `{proxy: true}`. All other tiers are [param view]'s own.
static func placeholder_view(view: Dictionary) -> Dictionary:
	var out: Dictionary = view.duplicate(true)
	for faction: String in STAND_INS:
		var fac: Dictionary = out["factions"][faction]
		for slot: String in STAND_INS[faction]:
			for family: String in STAND_INS[faction][slot]:
				var model := str(STAND_INS[faction][slot][family])
				fac[slot][family][PLACEHOLDER_TIER] = {"model": model, "art_id": model, "stand_in": true, "label": STAND_IN_LABEL}
		for family: String in fac["casemate"]:
			fac["casemate"][family][PLACEHOLDER_TIER] = {"proxy": true}
	return out
