class_name CrushClass
extends RefCounted
## One class of `rules/scenery.json crush.classes` (ADR 0070): how a tank hull flattens an obstacle of that class, by weight and speed. Typed and read-only; the rule that
## uses it is [method Scenery.resolve_ram] (design/specs/destructible_scenery.md "Round 3").

var id: StringName = &""
## A hull lighter than this (t) can never break or damage the obstacle: it is solid to it.
var min_weight_t: float = 0.0
## Momentum (weight_t x approach speed x (1 + crush)) at which the obstacle breaks. 0 = it yields to any hull (fence, small tree): no momentum rule, [member keep] is the speed factor.
var break_momentum: float = 0.0
## Momentum below which a ram does nothing; from here to [member break_momentum] it takes hit points ([method chip_frac]).
var chip_momentum: float = 0.0
## The share of the obstacle's hit points one ram just under [member break_momentum] takes (`chip_max_frac`); a ram at [member chip_momentum] takes nothing, in between it grows linearly.
var chip_max_frac: float = 0.0
## The speed factor of a hull that breaks the obstacle: [member keep_min] at `break_momentum`, [member keep_max] at twice that. For a yield class the fixed [member keep].
var keep_min: float = 1.0
var keep_max: float = 1.0
var keep: float = 1.0


## From the class dictionary of the rules file (validated by DataDB).
static func from_dict(class_id: StringName, d: Dictionary) -> CrushClass:
	var c := CrushClass.new()
	c.id = class_id
	c.min_weight_t = float(d["min_weight_t"])
	c.break_momentum = float(d["break_momentum"])
	if c.break_momentum > 0.0:
		c.chip_momentum = float(d["chip_momentum"])
		c.chip_max_frac = float(d["chip_max_frac"])
		c.keep_min = float(d["keep_min"])
		c.keep_max = float(d["keep_max"])
		c.keep = c.keep_min
	else:
		c.keep = float(d["keep"])
		c.keep_min = c.keep
		c.keep_max = c.keep
	return c


## True when every hull breaks it on contact (no momentum rule).
func yields() -> bool:
	return break_momentum <= 0.0


## The speed factor of a hull with momentum [param momentum] that breaks the obstacle (momentum >= break_momentum): `keep_min` -> `keep_max` over break_momentum .. 2 x break_momentum,
## then the tank's [param crush_keep] gives back that share of the loss: `1 - (1 - keep) x (1 - crush_keep)`.
func keep_for(momentum: float, crush_keep: float) -> float:
	var k := keep
	if break_momentum > 0.0:
		var s := clampf((momentum - break_momentum) / break_momentum, 0.0, 1.0)
		k = lerpf(keep_min, keep_max, s)
	return 1.0 - (1.0 - k) * (1.0 - crush_keep)


## The share of the obstacle's full hit points a ram with [param momentum] takes (chip_momentum <= momentum < break_momentum): `chip_max_frac x (M - chip) / (break - chip)`, so a ram at the chip
## momentum scratches nothing, one just under the break momentum takes `chip_max_frac` (about half: two good rams break it) and a slow bump costs little.
func chip_frac(momentum: float) -> float:
	if break_momentum <= chip_momentum:
		return 0.0
	return chip_max_frac * clampf((momentum - chip_momentum) / (break_momentum - chip_momentum), 0.0, 1.0)
