#!/usr/bin/env python3
"""Converter: progression-overhaul draft numbers -> data files (design/specs/progression_overhaul.md, "Data schema").

Reads design/proposals/tools/progression_draft_data.py and an input data dir, writes a full copy of the data dir with
the draft applied (hull steps, gun lines, rounds, reloads, prices, economy). Re-runnable and idempotent: it owns only
the keys it writes and keeps every other key. Files whose content does not change are copied byte for byte.

  tools/progression_convert.py                      # data/ -> out/progression_data/ (then: tools/validate_data.sh out/progression_data)
  tools/progression_convert.py --in-place           # rewrite data/ itself (only the files that change)
  tools/progression_convert.py --self-test          # idempotence + input untouched
Options: --in DIR --out DIR --keep-kits --report-file PATH --draft PATH --guns-from DIR (json overrides for the three new guns)
"""
import argparse
import copy
import importlib.util
import json
import math
import os
import re
import shutil
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DRAFT_PATH = os.path.join(ROOT, "design", "proposals", "tools", "progression_draft_data.py")
SENTENCE = "Progression overhaul draft numbers (design/specs/progression_overhaul.md), converted by tools/progression_convert.py."

# draft gun key -> gun file id (never rename files); how105 depends on the tank's side
GUN_FILE = {
	"kwk38_20": "kwk38_l55_20", "kwk38_20l": "kwk38_l55_20_luchs", "flak43_37": "flak43_37", "kwk36_37": "kwk36_l45_37",
	"m6_37": "m6_37", "m2_twin50": "m2hb_twin", "qf2": "qf2_40", "kwk39_50": "kwk39_l60", "qf6": "qf6_57",
	"kwk37_75": "kwk37_l24", "qf3in_how": "qf3in_how", "stuh42": "stuh42_105", "kwk40_75": "kwk40_l48", "m3_75": "m3_75",
	"qf75": "qf75", "m1a1_76": "m1a1_76", "m7_3in": "m7_3in", "qf17": "qf17",
	"how105": {"germany": "kwk_105_pz4", "allies": "m4_105"},
	"qf95_how": "qf95_how", "stuh43": "stuh43_150", "kwk42_75": "kwk42_l70", "qf77": "qf77_hv", "kwk36_88": "kwk36_l56",
	"m3_90": "m3_90", "pak43_88": "pak43_3_l71",
}
NEW_GUNS = ["kwk38_l55_20_luchs", "flak43_37", "qf17"]
# a new stock gun that REPLACES the old stock gun (the old one is not kept as an option)
REPLACES = {"kwk38_l55_20_luchs": "kwk38_l55_20"}
TAG = {"real": "real", "proto": "prototype", "field": "field_mod", "inv": "invented"}
SLOT = {"stock": "stock", "main": "upgrade", "side": "option"}
# configurations whose E ability changes (spec "Decisions taken for the build": HVAP is a round now)
CONFIG_E = {("m4_75", "gun_76"): "stabilizer"}
# visual content of "have" hull steps: tank -> {step number: kits added at that step} (accumulated over the have steps)
KIT_STEPS = {
	"pz3": {3: ["pz3_schuerzen"]}, "stug3": {3: ["stug3_schuerzen"]},
	"pz4g": {2: ["pz4_front_plates"], 3: ["pz4_schuerzen"]},
	"m4_75": {2: ["m4_side_applique"], 3: ["m4_front_applique"]},
	"jagdpanzer_iv": {3: ["pz4_schuerzen"]}, "luchs": {2: ["luchs_front_plate"]},
	"panther": {3: ["panther_schuerzen"]}, "churchill": {3: []},   # churchill: the model is already the Mk VII
}
ROOF_KIT_STEPS = {("m10", 3): 20, ("m36", 3): 20}   # "Turret roof kit" steps: roof mm
# speed penalties the draft names only in words ("costs speed"): (tank, step number) -> `mobility.speed_mult` of the step (absolute, on the
# family's mobility; first guesses, written `estimated`; David / orchestrator 2026-12-03)
HULL_SPEED = {("brummbaer", 2): 0.95, ("brummbaer", 3): 0.90, ("churchill", 3): 0.90}
# hull steps whose model is a part that already exists in the tank's variants glb (spec "Decisions taken for the build": the M36B1 hull is the
# Sherman hull part `Hull_m4a1` of m4_75_variants.glb); a step is absolute, so the roof-kit step repeats it. The hit box stays the family's.
HULL_MODEL = {("m36", 2): {"hull": "m4a1"}, ("m36", 3): {"hull": "m4a1"}}
ECON_NOTE = ("Progression overhaul draft income (2026-12-03, tools/progression_convert.py; first guesses): passive 1 gold per second flat, wave_gold x3.5, bounty_base 220 and "
	"bounty_worth_mult 0.22 (x2.2); worth = the price of the active family (free_tank_price for a free tier 0 starter) + the fees paid on it + the prices of old-path upgrades; "
	"tank_sell_frac 0.6 (an owned, not active, not last tank sells for 60 % of its real price + fees paid, a free starter for its fees only); free_tank_price 600.")
INCOME = {"wave_gold": 3.5, "bounty_base": 2.2, "bounty_worth_mult": 2.2}


# --- templates of the three new guns (historian's numbers, 2026-12-03; game values come from the draft) -----------------
def _new_gun_templates() -> dict:
	return {
		"qf17": {
			"id": "qf17", "name": "Ordnance QF 17-pounder (76.2 mm)", "caliber_mm": 76, "reload_s": 3.4, "shell_speed_mps": 280,
			"max_range_m": 50, "damage": 115, "arcing": False, "barrel_length_m": 4.5, "min_elevation_deg": -5, "max_elevation_deg": 20,
			"default_ammo": "ap",
			"dispersion": {"base_deg": 0.35, "moving_add_deg": 2.0, "turret_turn_add_deg": 1.0, "recovery_s": 1.5},
			"ammo": {
				"ap": {"pen_mm": 150, "pen_mm_table_ref": {"0": 173, "50": 162, "100": 151, "150": 137, "200": 127}, "damage_mult": 1.0},
				"apds": {"pen_mm": 185, "pen_mm_table_ref": {"0": 258, "50": 241, "100": 222, "150": 203, "200": 186}, "damage_mult": 0.87}},
			"historical": {
				"muzzle_velocity_mps": 884,
				"muzzle_velocity_note": "APCBC Mk 1/3 2,900 ft/s (884 m/s; Bird & Livingston); other tables give 2,950 ft/s (900 m/s) and Wikipedia's infobox 930 m/s. APDS 3,950 ft/s (1,204 m/s). HE 1,800 ft/s (550 m/s).",
				"barrel_length_calibres": 55, "barrel_length_m": 4.19, "pen_mm_by_m": {"500": 140, "1000": 131},
				"plate": "30 deg from vertical (British method, APCBC; the 100 / 1500 / 2000 m values were not found)",
				"pen_mm_by_m_note": "140 / 131 mm at 500 / 1000 m from Wikipedia '17pdr SP Achilles'. Bird & Livingston calculated 90 deg table (APCBC): 174 / 170 / 163 / 156 / 150 / 143 / 137 / 132 / 126 mm at 100 / 250 / 500 / 750 / 1000 / 1250 / 1500 / 1750 / 2000 m.",
				"apds": {"mass_kg": 3.5, "muzzle_velocity_mps": 1204, "pen_mm_by_m_30deg": {"500": 209, "1000": 192},
					"pen_mm_by_m_90deg": {"100": 275, "500": 256, "1000": 233, "1500": 213, "2000": 194},
					"note": "30 deg: Wikipedia '17pdr SP Achilles'. 90 deg: Bird & Livingston p.60. Conflicting: Bovington 187 mm at 500 yd, Jane's 1981-82 231 mm at 1000 yd. Issued from about June-July 1944, ~6 % of the load, less accurate than APCBC."},
				"other_ammo": {"APCBC": {"mass_kg": 7.7, "round_kg": 17.0},
					"HE": {"mass_kg": 6.1, "filler_kg": 0.48, "note": "a good HE round only from late 1944"}},
				"vertical_conversion": "game_mm = round(pen_vs_30deg / cos(30 deg)) = x1.155; table rows partly interpolated from the 90 deg curve (est.). Reference only.",
				"range_scale": 10, "rate_of_fire_rpm": "10 practical, 20 cyclic (Wikipedia)", "reload_s": 6.0,
				"reload_note": "real ~10 rpm = 6 s (est.). Game 3.4 s from the DPS band.", "elevation_deg": [-5, 20],
				"elevation_note": "Firefly -5 deg documented; +20 not verified; no Achilles figure found.",
				"ammo_stowage": "Firefly 77 rounds; Achilles 50",
				"barrel_note": "4.19 m (55 cal) incl. muzzle brake; Firefly gun overhang ~1.9 m vs 1.3 m for the 76 mm."},
			"source": "historical",
			"refs": [
				"Wikipedia 'Ordnance QF 17-pounder' (en): 76.2x583R, 55 cal 4.19 m, MV 2,900 / 3,050 / 3,950 ft/s, APCBC 7.7 kg, APDS shot 3.5 kg, 10 rpm practical; Bird & Livingston 'WWII Ballistics: Armor and Gunnery' (2001) p.60",
				"Wikipedia '17pdr SP Achilles' (en): APCBC 140 / 131 mm and APDS 209 / 192 mm at 500 / 1000 m, 30 deg; 50 rounds",
				"Wikipedia 'Sherman Firefly' (en): 77 rounds; Fletcher 'Sherman Firefly' (Osprey 2008) p.19, 29-30",
				"Wikipedia 'Cruiser Mk VIII Challenger' (en): Firefly depression limited to 5 deg"],
			"estimated": ["reload_s", "shell_speed_mps", "max_range_m", "damage", "barrel_length_m", "max_elevation_deg",
				"dispersion.base_deg", "dispersion.moving_add_deg", "dispersion.turret_turn_add_deg", "dispersion.recovery_s",
				"ammo.ap.pen_mm", "ammo.ap.pen_mm_table_ref", "ammo.apds.pen_mm", "ammo.apds.pen_mm_table_ref", "ammo.apds.damage_mult",
				"historical.reload_s"],
			"note": "Gun of the Sherman Firefly and the 17pdr SP Achilles (invented unlock on the M10). Default round APCBC; APDS unlock issued in small numbers from mid-1944. Game pen 150 is ~10 % under the 30 deg conversion, APDS 185 ~25 % under (draft tuning). Game speed 280 = 884 m/s x0.316 (as m1a1_76 / qf77_hv). barrel_length_m 4.5: m1a1_76's 4.2 + ~0.3 m longer tube and brake. Elevation is the Firefly's.",
		},
		"flak43_37": {
			"id": "flak43_37", "name": "3.7 cm FlaK 43 L/89", "caliber_mm": 37, "reload_s": 7.7, "shell_speed_mps": 250, "max_range_m": 35,
			"damage": 40, "arcing": False, "barrel_length_m": 2.7, "min_elevation_deg": -10, "max_elevation_deg": 20, "default_ammo": "ap",
			"magazine": {"rounds": 8, "interval_s": 0.25},
			"dispersion": {"base_deg": 0.5, "moving_add_deg": 2.5, "turret_turn_add_deg": 1.2, "recovery_s": 1.5},
			"ammo": {"ap": {"pen_mm": 55, "damage_mult": 1.0}, "apcr": {"kind": "ap", "pen_mm": 72, "damage_mult": 0.9}},
			"historical": {
				"muzzle_velocity_mps": 790, "muzzle_velocity_note": "PzGr 18 AP tracer 790 m/s (0.700 kg; NavWeaps); HE 820 m/s (0.644 kg).",
				"barrel_length_calibres": 57, "barrel_length_m": 2.106, "overall_length_m": 3.3,
				"barrel_note": "Bore L/57 (2.106 m); 'L/89' is the overall gun length (3.3 m).",
				"pen_mm_by_m": {"100": 36, "800": 24},
				"plate": "30 deg from vertical (German '60 deg Auftreffwinkel'; reading, not stated)",
				"pen_mm_by_m_note": "Flak 18/36/37 PzGr 18 AP (same cartridge). x1.155 = 42 / 28 mm vertical; game 55 is ~+30 %. No Flak PzGr 40 figure found; the KwK 36 PzGr 40 gives 64 mm @30 = 74 vertical, which the game 72 matches.",
				"rate_of_fire_rpm": "250 cyclic, 150-180 practical", "magazine": "8-round clips from a fixed tray (Lone Sentry)",
				"reload_s": 2.5, "reload_note": "real clip change ~2-3 s (est.); game 7.7 s from the DPS band.", "elevation_deg": [-10, 90],
				"elevation_note": "Ostwind -10 / +90; game max 20 as other light-turret autocannons.",
				"ammo_stowage": "Ostwind 1,000 (or 400-1000); Mobelwagen 416"},
			"source": "historical",
			"refs": [
				"Wikipedia '3.7 cm Flak 43' (en): 37x263B, 250 / 180 rpm, 790-820 m/s, 8-round clips, -10 / +90 deg, 2.106 m barrel",
				"Lone Sentry 'German 3.7 cm Flak 43' (U.S. Ordnance Catalog, via web.archive.org): 8-round clips, 250 / 150 rpm",
				"NavWeaps 'Germany 3.7 cm/57 (1.5\") Flak M43': 2.106 m barrel, overall 3.3 m, PzGr 18 0.700 kg 790 m/s",
				"Wikipedia '3.7 cm Flak 18/36/37' (en) and 'Flak 18' (de): AP 36 mm at 100 m, 24 mm at 800 m",
				"Tank Encyclopedia 'Flakpanzer IV (3.7 cm Flak 43) Ostwind' (Pz Tracts 12-1)"],
			"estimated": ["reload_s", "shell_speed_mps", "max_range_m", "damage", "barrel_length_m", "min_elevation_deg", "max_elevation_deg",
				"magazine.rounds", "magazine.interval_s", "dispersion.base_deg", "dispersion.moving_add_deg", "dispersion.turret_turn_add_deg",
				"dispersion.recovery_s", "ammo.ap.pen_mm", "ammo.apcr.pen_mm", "ammo.apcr.damage_mult", "historical.reload_s"],
			"note": "Invented fit in the Luchs turret; real on the Ostwind and Mobelwagen. 8-round clips 0.25 s apart, then the 7.7 s magazine reload (draft). Default PzGr 18 AP; the apcr unlock stands in for a PzGr 40. Game speed 250 = 790 m/s x0.316. barrel_length_m 2.7 from the pivot (est.).",
		},
	}


def _luchs_gun(base: dict) -> dict:
	"""kwk38_l55_20_luchs: a copy of the Pz II gun file with the historian's overlay (the Luchs fires the PzGr 40 by default)."""
	g = copy.deepcopy(base)
	g["id"] = "kwk38_l55_20_luchs"
	g["name"] = "2 cm KwK 38 L/55 (Luchs, Pzgr 40 tungsten rounds)"
	g["ammo"] = {"ap": {"name": "Tungsten-core rounds (PzGr 40)", "pen_mm": 52,
		"pen_mm_table_ref": {"0": 46, "50": 23, "100": 12}, "damage_mult": 1.0}}
	h = g.setdefault("historical", {})
	h["muzzle_velocity_mps"] = 1050
	h["muzzle_velocity_note"] = "PzGr 40 tungsten-core (100 g) 1,050 m/s; PzGr 39 (148 g) 780 m/s"
	h["pen_mm_by_m"] = {"100": 40, "500": 20}
	h["plate"] = "30 deg from vertical"
	h["ammo_stowage"] = "Luchs 320-330 rounds (mostly PzGr 39; the PzGr 40 was scarce)"
	g["estimated"] = [e for e in g.get("estimated", []) if not e.startswith("ammo.ap.pen_mm.")]
	g["note"] = ("The Luchs' 2 cm gun with the PzGr 40 tungsten round as its default (the Pz II's kwk38_l55_20 starts on AP and unlocks "
		"tungsten). The real Luchs carried mostly PzGr 39: a game-first choice. Pen 52 ~+13 % over the PzGr 40 conversion at 100 m (46). "
		"Shell speed 330 as kwk38_l55_20.")
	return g


# --- helpers --------------------------------------------------------------------------------------------------------------
def rnd(x: float) -> int:
	return int(math.floor(x + 0.5))


def dumps(obj) -> str:
	return json.dumps(obj, indent=2, ensure_ascii=False) + "\n"


def load_draft(path: str):
	spec = importlib.util.spec_from_file_location("progression_draft_data", path)
	mod = importlib.util.module_from_spec(spec)
	spec.loader.exec_module(mod)
	return mod


def snake(s: str) -> str:
	return re.sub(r"[^a-z0-9]+", "_", s.lower()).strip("_")


def gun_file_id(key: str, side: str) -> str:
	v = GUN_FILE[key]
	return v[side.lower()] if isinstance(v, dict) else v


def round_id(name: str, shell: str, notes: list) -> str:
	if shell == "heat":
		return "heat"
	n = name.lower()
	if "tungsten" in n or "hvap" in n:
		return "apcr"
	if "discarding sabot" in n:
		return "apds"
	if "capped ap" in n:
		return "apc"
	if "high-velocity shot" in n:
		return "ap_hv"
	rid = snake(name)
	notes.append("round id derived from the name '%s': %s" % (name, rid))
	return rid


def add_estimated(obj: dict, keys: list) -> None:
	est = obj.setdefault("estimated", [])
	for k in keys:
		if k not in est:
			est.append(k)


class Ctx:
	def __init__(self, draft, files: dict, keep_kits: bool, guns_from: str):
		self.d = draft
		self.files = files            # relpath -> parsed json (working copies)
		self.orig = {k: copy.deepcopy(v) for k, v in files.items()}
		self.keep_kits = keep_kits
		self.guns_from = guns_from
		self.notes = []               # guesses / things to look at
		self.log = []                 # per-item summary lines
		self.standins = []            # lines of the report section "Model stand-ins"
		self.checks = []              # lines of "To check by hand" (detected during the conversion)
		self.notdone = []             # lines of "Not done by the converter" (detected)
		self.income_shifted = False
		self.kit_missing = False

	def check(self, s: str) -> None:
		if s not in self.checks:
			self.checks.append(s)

	def not_done(self, s: str) -> None:
		if s not in self.notdone:
			self.notdone.append(s)

	def note(self, s: str) -> None:
		if s not in self.notes:
			self.notes.append(s)


# --- guns -----------------------------------------------------------------------------------------------------------------
def convert_guns(c: Ctx) -> None:
	d = c.d
	templates = _new_gun_templates()
	override = {}
	if c.guns_from:
		for gid in NEW_GUNS:
			p = os.path.join(c.guns_from, gid + ".json")
			if os.path.isfile(p):
				with open(p, encoding="utf-8") as f:
					override[gid] = json.load(f)
	# the new files, only when missing
	for gid in NEW_GUNS:
		path = "guns/%s.json" % gid
		if path in c.files:
			continue
		if gid in override:
			g = override[gid]
		elif gid == "kwk38_l55_20_luchs":
			base = c.files.get("guns/kwk38_l55_20.json")
			if base is None:
				c.note("cannot create guns/%s.json: template guns/kwk38_l55_20.json missing" % gid)
				continue
			g = _luchs_gun(base)
		else:
			g = copy.deepcopy(templates[gid])
		g["source"] = g.get("source", "estimated")
		c.files[path] = g
		c.log.append("new gun file guns/%s.json (%s)" % (gid, "from --guns-from" if gid in override else "from the template table"))
	# the numbers of every gun in the map
	for key, gd in d.GUNS.items():
		v = GUN_FILE[key]
		for gid in (sorted(set(v.values())) if isinstance(v, dict) else [v]):
			path = "guns/%s.json" % gid
			g = c.files.get(path)
			if g is None:
				c.note("gun file %s missing (draft key %s): skipped" % (path, key))
				continue
			convert_gun(c, key, gd, gid, g)


def _table_at(table: dict, x: float):
	"""Value of a pen_mm_table_ref ({"0": mm, "50": mm, ...}) at game distance x (linear), None for an empty table."""
	pts = sorted((float(k), float(v)) for k, v in table.items())
	if not pts:
		return None
	if x <= pts[0][0]:
		return pts[0][1]
	for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
		if x <= x1:
			return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
	return pts[-1][1]


def convert_gun(c: Ctx, key: str, gd: dict, gid: str, g: dict) -> None:
	dmg = gd["dmg"]
	old_default, old_reload, old_damage = g.get("default_ammo", "ap"), g.get("reload_s"), g.get("damage")
	old_note = g.get("note", "")
	old_pens = {rid: (r.get("pen_mm"), r.get("pen_mm_table_ref")) for rid, r in g.get("ammo", {}).items()}
	g["damage"] = dmg
	g["reload_s"] = gd["reload"]
	est = ["damage", "reload_s"]
	if gd.get("mag"):
		n, iv = gd["mag"]
		g["magazine"] = {"rounds": n, "interval_s": iv}
		est += ["magazine.rounds", "magazine.interval_s"]
	rounds = g.get("ammo", {})
	default_id = gd["shell"]
	new_rounds = {}
	# default round first, then the existing others in their order, then the draft's new ones
	dflt = rounds.get(default_id, {})
	dflt["pen_mm"] = gd["pen"]
	dflt["damage_mult"] = 1.0
	new_rounds[default_id] = dflt
	est += ["ammo.%s.pen_mm" % default_id, "ammo.%s.damage_mult" % default_id]
	for rid, r in rounds.items():
		if rid not in new_rounds:
			new_rounds[rid] = r
	ids = []
	for (name, pen, rd, shell, status) in gd.get("ammo", []):
		rid = round_id(name, shell, c.notes)
		r = new_rounds.get(rid, {})
		if rid not in ("ap", "he", "heat"):
			r["kind"] = shell
		r["name"] = name
		r["tag"] = TAG[status]
		r["pen_mm"] = pen
		r["damage_mult"] = round(rd / dmg, 3)
		new_rounds[rid] = r
		est += ["ammo.%s.pen_mm" % rid, "ammo.%s.damage_mult" % rid]
		ids.append(rid)
	g["ammo"] = new_rounds
	g["default_ammo"] = default_id
	# detect what the conversion made stale (reported in "To check by hand")
	for rid, (open_, table) in old_pens.items():
		if table and rid in new_rounds and new_rounds[rid].get("pen_mm") is not None:
			ref25 = _table_at(table, 25.0)
			new_pen = new_rounds[rid]["pen_mm"]
			if ref25 and abs(new_pen - ref25) / ref25 > 0.2:
				c.check("`guns/%s.json` round `%s`: `pen_mm` is now %s but `pen_mm_table_ref` still holds the old table (about %d at 25 m); "
					"the table is reference only, but it no longer matches" % (gid, rid, new_pen, round(ref25)))
	if old_default != default_id:
		c.check("`guns/%s.json`: the default round changed from `%s` to `%s`; its `note` (and the tank notes that mention it) may still describe "
			"the old one (e.g. \"HEAT-only\")" % (gid, old_default, default_id))
	for label, old in (("reload", old_reload), ("damage", old_damage)):
		if old is not None and re.search(r"%s\w*[ =:]*%s\b" % (label, re.escape(str(old))), old_note) and str(old) != str(gd["reload" if label == "reload" else "dmg"]):
			c.check("`guns/%s.json`: the `note` quotes the old %s %s (now %s)" % (gid, label, old, gd["reload" if label == "reload" else "dmg"]))
	# keep key order sensible: ammo stays where it was (dict assignment keeps position); default_ammo likewise
	add_estimated(g, est)
	note = g.get("note", "")
	if SENTENCE not in note:
		g["note"] = (note + " " if note else "") + SENTENCE
	c.log.append("gun %s (%s): damage %s, reload %.1f s, default %s pen %s%s%s" % (
		gid, key, dmg, gd["reload"], default_id, gd["pen"],
		", magazine %dx%.2f" % tuple(gd["mag"]) if gd.get("mag") else "",
		", rounds " + ", ".join(ids) if ids else ""))


# --- tanks ----------------------------------------------------------------------------------------------------------------
def find_tank_path(c: Ctx, tid: str):
	for p in sorted(c.files):
		if p.startswith("tanks/") and c.files[p].get("id") == tid:
			return p
	return None


def kit_effects(c: Ctx, tid: str, step_no: int, draft_steps: list) -> dict:
	"""Accumulated visual content of hull step step_no (1-based) from the kits of the 'have' steps up to it."""
	kits = []
	if draft_steps[step_no - 1][5] != "have":
		return {}                  # a `data` / `new` step shows nothing of its own (steps are absolute)
	for i in range(1, step_no + 1):
		if draft_steps[i - 1][5] == "have":
			for k in KIT_STEPS.get(tid, {}).get(i, []):
				if k not in kits:
					kits.append(k)
	out = {}
	parts, shape, model, speed, accel = [], {}, {}, None, None
	for k in kits:
		kd = c.files.get("kits/%s.json" % k)
		if kd is None:
			c.kit_missing = True
			if not any(f.startswith("kits/") for f in c.files):
				continue   # no kit files at all (retired after the flip): the caller keeps the old step's visual content
			c.note("%s step %d: kit %s missing in the data dir, its visual content is skipped" % (tid, step_no, k))
			continue
		for p in kd.get("model_parts", []):
			if p not in parts:
				parts.append(p)
		for blk, vals in kd.get("shape_override", {}).items():
			shape.setdefault(blk, {}).update(vals)
		model.update(kd.get("model", {}))
		if "speed_mult" in kd:
			speed = (speed or 1.0) * kd["speed_mult"]
		if "accel_mult" in kd:
			accel = (accel or 1.0) * kd["accel_mult"]
	mob = {}
	if speed is not None:
		mob["speed_mult"] = round(speed, 4)
	if accel is not None:
		mob["accel_mult"] = round(accel, 4)
	if mob:
		out["mobility"] = mob
	if shape:
		out["shape"] = shape
	if model:
		out["model"] = model
	if parts:
		out["model_parts"] = parts
	return out


HULL_OWNED = ["id", "name", "tag", "xp", "fee", "armour", "hp", "mobility", "shape", "model", "model_parts", "estimated", "note"]


def convert_hulls(c: Ctx, dt: dict, t: dict) -> None:
	tid = dt["id"]
	d = c.d
	base_arm = t["armour"]
	steps_in = dt["hull"]
	existing = t.get("hulls", [])
	hulls = []
	for i, (name, front, side, rear, status, model, cls, note) in enumerate(steps_in):
		no = i + 1
		eff = {"front": front, "side": side, "rear": rear}
		arm = {}
		for face in ("front", "side", "rear"):
			slope = base_arm[face]["slope_deg"]
			arm[face] = {"mm": max(1, rnd(eff[face] * math.cos(math.radians(slope)))), "slope_deg": slope}
		arm["roof_mm"] = ROOF_KIT_STEPS.get((tid, no), dt["roof"])
		hp = d.hp_at(dt, i)
		if no == 1:
			for face in ("front", "side", "rear"):
				base_arm[face]["mm"] = arm[face]["mm"]
			base_arm["roof_mm"] = arm["roof_mm"]
			t["hp"] = hp
		step = {"id": "hull_%d" % no, "name": name, "tag": TAG[status]}
		if no > 1:
			xp, fee = d.cost(dt, cls)
			step["xp"], step["fee"] = xp, fee
			step["armour"] = arm
			step["hp"] = hp
			c.kit_missing = False
			step.update(kit_effects(c, tid, no, steps_in))
			old_step = existing[i] if i < len(existing) else {}
			if c.kit_missing:   # the kit files are gone (retired after the flip): keep the visual content of an earlier conversion
				for k in ("mobility", "shape", "model", "model_parts"):
					if k not in step and k in old_step:
						step[k] = copy.deepcopy(old_step[k])
			if (tid, no) in HULL_SPEED:
				step.setdefault("mobility", {})["speed_mult"] = HULL_SPEED[(tid, no)]
				step["estimated"] = ["mobility.speed_mult"]
			if (tid, no) in HULL_MODEL:
				step.setdefault("model", {}).update(HULL_MODEL[(tid, no)])
		if note:
			step["note"] = note
		# keep the keys this converter does not own from an earlier conversion / hand edits
		old = existing[i] if i < len(existing) else {}
		merged = {k: step[k] for k in HULL_OWNED if k in step}
		for k, v in old.items():
			if k not in HULL_OWNED:
				merged[k] = v
		hulls.append(merged)
		if note and re.search(r"speed", note, re.I) and "speed_mult" not in merged.get("mobility", {}):
			c.not_done("**%s hull step %d \"%s\"**: the draft note says \"%s\"; no `mobility` was written (the draft gives no number)." % (tid, no, name, note))
		# stand-ins
		if model == "new" and (tid, no) in HULL_MODEL:
			c.standins.append("- **%s hull step %d \"%s\"**: no new model; `model.hull` is wired to the existing variants part `Hull_%s` (the Sherman hull; the turret keeps the M10 ring "
				"height, the hit box stays the M10 hull's)." % (tid, no, name, HULL_MODEL[(tid, no)]["hull"]))
		elif model == "new":
			c.standins.append("- **%s hull step %d \"%s\"**: the draft wants a new model part; shown instead: %s." % (
				tid, no, name, "no visible change (numbers only; e.g. the roof raise is not drawn)" if "roof kit" in name.lower()
				else "the family's base hull (the nearest existing hull part of the variants glb, see `VariantAssembly`)"
				+ ("; the spec says the M36B1 hull uses the Sherman hull part that is already in the same file: wire `model.hull` if it exists" if tid == "m36" else "")))
		elif model == "have" and (no not in KIT_STEPS.get(tid, {})):
			c.standins.append("- **%s hull step %d \"%s\"**: the draft marks the model `have` but no kit is mapped to it: nothing visual is written." % (
				tid, no, name))
			c.note("%s hull step %d is a 'have' step without a kit mapping" % (tid, no))
		elif model == "have" and not KIT_STEPS[tid][no]:
			c.log.append("%s hull step %d: model already is this hull, nothing added" % (tid, no))
	t["hulls"] = hulls
	rm = d.RELOAD_ROLE[dt["role"]]
	if rm != 1:
		t["reload_mult"] = rm
	if dt["price"]:
		t["price"] = dt["price"]
	add_estimated(t, ["hulls"] + (["reload_mult"] if rm != 1 else []) + (["price"] if dt["price"] else []))
	if not c.keep_kits:
		up = t.get("upgrades")
		if up is not None:
			up.pop("kits", None)
			up.pop("engines", None)
			if not up:
				del t["upgrades"]
				if "upgrades" in t.get("estimated", []):
					t["estimated"].remove("upgrades")
		for cfg in t.get("configurations", []):
			cfg.pop("exclude_kits", None)
			cfg.pop("exclude_engines", None)
	c.log.append("%s: %d hull steps (front mm %s), hp %s, price %s%s" % (
		tid, len(hulls), "/".join(str(base_arm["front"]["mm"]) if i == 0 else str(h["armour"]["front"]["mm"]) for i, h in enumerate(hulls)),
		"/".join(str(d.hp_at(dt, i)) for i in range(3)), t.get("price"), ", reload_mult %s" % rm if rm != 1 else ""))


def find_entry(c: Ctx, cfgs: list, stock_cfg: dict, gid: str):
	"""('entry'|'cfg', config, entry) or None; the stock configuration's line first."""
	for cfg in [stock_cfg] + [x for x in cfgs if x is not stock_cfg]:
		for e in cfg.get("guns", []):
			if e["gun"] == gid:
				if cfg is not stock_cfg and e.get("stock"):
					return ("cfg", cfg, e)
				return ("entry", cfg, e)
	return None


def order_entry(e: dict) -> dict:
	front = ["gun", "price", "stock", "requires"]
	tail = ["xp", "fee", "slot", "tag", "ammo"]
	out = {k: e[k] for k in front if k in e}
	for k, v in e.items():
		if k not in front and k not in tail:
			out[k] = v
	for k in tail:
		if k in e:
			out[k] = e[k]
	return out


def set_cost(obj: dict, xp, fee, slot: str, tag: str, price_too: bool = True) -> None:
	obj["xp"], obj["fee"], obj["slot"], obj["tag"] = xp, fee, slot, tag
	if price_too:
		obj["price"] = fee


def convert_gun_line(c: Ctx, dt: dict, t: dict) -> None:
	tid = dt["id"]
	d = c.d
	cfgs = [x for x in t.get("configurations", []) if not x.get("planned")]
	if not cfgs:
		c.note("%s has no built configuration: gun line not converted" % tid)
		return
	stock_cfg = next((x for x in cfgs if x.get("stock")), None)
	if stock_cfg is None:
		c.note("%s has no stock configuration: gun line not converted" % tid)
		return
	stock_cfg["slot"] = "stock"
	for (ftid, cid), e_id in CONFIG_E.items():
		if ftid == tid:
			for x in cfgs:
				if x["id"] == cid:
					x.setdefault("abilities", {})["E"] = e_id
					if "hvap" in str(x.get("note", "")).lower():
						c.check("**%s `%s`**: E is now `%s` but the configuration `note` still talks about the HVAP ability / the M93 `ammo.apcr` table." % (tid, cid, e_id))
					c.log.append("%s: configuration %s E -> %s" % (tid, cid, e_id))
	draft_ids = [gun_file_id(g[0], dt["side"]) for g in dt["guns"]]
	touched = set()
	line_txt = []
	for (key, slot, status, model, cls, note) in dt["guns"]:
		gid = gun_file_id(key, dt["side"])
		tag, slot_id = TAG[status], SLOT[slot]
		xp, fee = d.cost(dt, cls) if cls else (None, None)
		rounds = []
		axp, afee = d.cost(dt, d.AMMO_COST)
		for (rname, _p, _d, rshell, _s) in d.GUNS[key].get("ammo", []):
			rounds.append({"id": round_id(rname, rshell, c.notes), "xp": axp, "fee": afee})
		if note and re.search(r"faster reload", note, re.I):
			c.not_done("**%s gun %s**: the draft note says \"%s\"; the XP step for a faster reload has no data (no key for it)." % (tid, gid, note))
		loc = find_entry(c, cfgs, stock_cfg, gid)
		entry = None
		changed_stock = False
		if slot == "stock":
			stock_entry = next((e for e in stock_cfg["guns"] if e.get("stock")), None)
			if loc is not None and loc[0] == "entry" and loc[1] is stock_cfg and loc[2] is stock_entry:
				entry = stock_entry
			elif loc is None and gid in REPLACES and stock_entry is not None and stock_entry["gun"] == REPLACES[gid]:
				stock_entry["gun"] = gid
				entry = stock_entry
				changed_stock = True
				c.log.append("%s: stock gun %s replaced by %s (not kept as an option)" % (tid, REPLACES[gid], gid))
			elif loc is not None and loc[0] == "entry" and loc[1] is stock_cfg:
				entry = loc[2]       # an option today: promote it
				changed_stock = True
			elif loc is None:
				entry = {"gun": gid, "price": 0, "stock": True, "requires": None}
				stock_cfg["guns"].insert(0, entry)
				changed_stock = True
				c.log.append("%s: %s added as the new stock gun of %s" % (tid, gid, stock_cfg["id"]))
			else:
				c.note("%s: draft stock gun %s sits on non-stock configuration %s: skipped" % (tid, gid, loc[1]["id"]))
				continue
			if stock_entry is not None and stock_entry is not entry:     # demote the old stock gun
				stock_entry["stock"] = False
				stock_entry["price"] = 0
				stock_entry.setdefault("requires", None)
				if stock_entry["gun"] not in draft_ids:
					oxp, ofee = d.cost(dt, "medium")
					set_cost(stock_entry, oxp, ofee, "option", "real")
					del stock_entry["tag"]   # no draft status for it
					c.note("%s: the old stock gun %s is not in the draft: kept as an option, cost class medium (%d XP + %d)" % (
						tid, stock_entry["gun"], oxp, ofee))
			entry["stock"] = True
			entry["price"] = 0
			entry["requires"] = None
			entry.pop("xp", None)
			entry.pop("fee", None)
			entry["slot"] = "stock"
			entry["tag"] = tag
			t["gun"] = gid
			if changed_stock:
				c.check("**%s `%s`** (name \"%s\"%s): its stock gun is now `%s`; the name / note / `shape.muzzle` / E may still describe the old gun." % (
					tid, stock_cfg["id"], stock_cfg.get("name", ""),
					", `shape.muzzle` %s" % json.dumps(stock_cfg["shape"]["muzzle"]) if stock_cfg.get("shape", {}).get("muzzle") else "", gid))
		else:
			if loc is None:
				entry = {"gun": gid, "price": fee, "requires": None}
				stock_cfg["guns"].append(entry)
				set_cost(entry, xp, fee, slot_id, tag)
				planned_how = [x["id"] for x in t.get("configurations", []) if x.get("planned") and re.search(r"howitzer|cs_", x["id"])]
				if planned_how and c.files.get("guns/%s.json" % gid, {}).get("arcing"):
					c.check("**%s**: `%s` was added as an option entry of `%s`, next to the planned configuration `%s` (E `demo_shot` is not on the entry)." % (
						tid, gid, stock_cfg["id"], planned_how[0]))
				c.log.append("%s: %s added as a %s of %s" % (tid, gid, slot_id, stock_cfg["id"]))
			elif loc[0] == "cfg":
				set_cost(loc[1], xp, fee, slot_id, tag)
				entry = loc[2]
				touched.add(loc[1]["id"])
			else:
				entry = loc[2]
				if entry.get("stock"):
					c.note("%s: draft says %s is not stock but it is the stock entry of %s: skipped" % (tid, gid, loc[1]["id"]))
					continue
				set_cost(entry, xp, fee, slot_id, tag)
		if rounds:
			entry["ammo"] = rounds
		else:
			entry.pop("ammo", None)
		# put the entry back in canonical key order
		for cfg in cfgs:
			cfg["guns"] = [order_entry(e) if e is entry else e for e in cfg["guns"]]
		line_txt.append("%s[%s%s]" % (gid, slot_id, " +" + "/".join(r["id"] for r in rounds) if rounds else ""))
		if model == "new":
			c.standins.append("- **%s gun %s (draft %s)**: the draft wants a new model part `Gun_%s[_<turret variant>]`; shown instead: the nearest "
				"existing barrel of the turret in use (`VariantAssembly._closest_gun` by barrel length), the muzzle on the sim's point." % (tid, gid, key, gid))
		elif model == "have" and gid in NEW_GUNS:
			c.standins.append("- **%s gun %s (draft %s)**: the draft marks it `have` (an existing barrel) but the file id is new, so there is no `Gun_%s` "
				"part: the nearest existing barrel of the turret in use is shown." % (tid, gid, key, gid))
	# built configurations / entries the draft does not mention
	for cfg in cfgs:
		if not cfg.get("stock") and "xp" not in cfg:
			c.note("%s: built configuration %s (gun %s) is not in the draft: left untouched" % (tid, cfg["id"], cfg["guns"][0]["gun"] if cfg.get("guns") else "?"))
		for e in cfg.get("guns", []):
			if not e.get("stock") and "xp" not in e and not (cfg is not stock_cfg and e.get("stock")):
				if cfg is stock_cfg:
					c.note("%s: gun entry %s of %s is not in the draft: left untouched" % (tid, e["gun"], cfg["id"]))
	c.log.append("%s gun line: %s" % (tid, ", ".join(line_txt)))
	for cfg in cfgs:
		if cfg is not stock_cfg and cfg.get("xp"):
			c.log.append("%s configuration %s: %s, %d XP + %d" % (tid, cfg["id"], cfg["slot"], cfg["xp"], cfg["fee"]))


def convert_tanks(c: Ctx) -> None:
	for dt in c.d.TANKS:
		p = find_tank_path(c, dt["id"])
		if p is None:
			c.note("draft tank %s has no file in the data dir: skipped" % dt["id"])
			continue
		t = c.files[p]
		if t.get("tier") != dt["tier"]:
			c.note("%s: file tier %s differs from the draft tier %s (the draft's is used for XP costs)" % (dt["id"], t.get("tier"), dt["tier"]))
		convert_hulls(c, dt, t)
		convert_gun_line(c, dt, t)


# --- economy --------------------------------------------------------------------------------------------------------------
def convert_economy(c: Ctx) -> None:
	e = c.files.get("economy.json")
	if e is None:
		c.note("economy.json missing: skipped")
		return
	d = c.d
	if "tank_sell_frac" not in e:
		c.income_shifted = True
		e["passive"] = {"tick_s": 1, "base": 1, "add": 0, "add_every_s": e.get("passive", {}).get("add_every_s", 300), "max": 1}
		e["wave_gold"] = {k: rnd(v * INCOME["wave_gold"]) for k, v in e["wave_gold"].items()}
		e["bounty_base"] = rnd(e["bounty_base"] * INCOME["bounty_base"])
		e["bounty_worth_mult"] = round(e["bounty_worth_mult"] * INCOME["bounty_worth_mult"], 4)
	e["tank_sell_frac"] = d.SELL_FRAC
	e["free_tank_price"] = d.T0_FEE_BASE
	e.pop("tier_unlock_min", None)
	note = str(e.get("note", ""))
	if "tier_unlock_min" in note and "is left out" not in note:
		c.check("`economy.json` `note` still explains `tier_unlock_min` (the key is removed).")
	if c.income_shifted and ECON_NOTE not in note:
		e["note"] = (note + " " + ECON_NOTE).strip()
	est = e.get("estimated", [])
	if "tier_unlock_min" in est:
		est.remove("tier_unlock_min")
	add_estimated(e, ["tank_sell_frac", "free_tank_price"])
	c.log.append("economy: tier_unlock_min removed, tank_sell_frac %s, free_tank_price %s, income shift %s" % (
		d.SELL_FRAC, d.T0_FEE_BASE, "applied (tank_sell_frac was absent)" if c.income_shifted else "skipped (tank_sell_frac present: already converted)"))


# --- io -------------------------------------------------------------------------------------------------------------------
def read_dir(src: str) -> tuple:
	files, raw, other = {}, {}, []
	for dp, _dn, fn in os.walk(src):
		for f in sorted(fn):
			full = os.path.join(dp, f)
			rel = os.path.relpath(full, src).replace(os.sep, "/")
			if f.endswith(".json"):
				with open(full, "rb") as fh:
					b = fh.read()
				raw[rel] = b
				files[rel] = json.loads(b.decode("utf-8"))
			elif f not in (MARKER, "CONVERT_REPORT.md"):      # the tool's own leftovers are not data
				other.append(rel)
	return files, raw, other


def convert(draft, src: str, keep_kits: bool = False, guns_from: str = "") -> Ctx:
	files, raw, other = read_dir(src)
	c = Ctx(draft, files, keep_kits, guns_from)
	c.raw, c.other, c.src = raw, other, src
	convert_guns(c)
	convert_tanks(c)
	convert_economy(c)
	return c


def changed_files(c: Ctx) -> list:
	out = []
	for p, v in c.files.items():
		if p not in c.orig or json.dumps(v) != json.dumps(c.orig[p]):
			out.append(p)
	return sorted(out)


NOT_DONE_FIXED = [
	"`ai/builds.json` plans and `shop.upgrades`, and `view/duel.json` `default_loadouts` are not migrated (they may still name kits, engines or guns that moved).",
	"The short 7.5 cm's flatter arc (`gravity_mult` / `shell_speed_mps` of `kwk37_l24`) is not changed; the draft only describes it in words.",
]


def report_text(c: Ctx) -> str:
	def lines(items, empty):
		return "\n".join(items) if items else empty

	kits = sorted(p for p in c.files if p.startswith("kits/"))
	engines = sorted(p for p in c.files if p.startswith("engines/"))
	notdone = list(sorted(set(c.notdone))) + NOT_DONE_FIXED
	if not c.keep_kits and (kits or engines):
		notdone.append("%d kit and %d engine files are left on disk (families no longer list them; `tu-content` decides when to delete them)." % (len(kits), len(engines)))
	elif c.keep_kits:
		notdone.append("`--keep-kits`: the families still list their kits and engines.")
	head = ("# Progression overhaul conversion report\n\nGenerated by `tools/progression_convert.py`. `tu-content` works through it: stand-ins go "
		"into BUGS, the other two lists are hand work.\n\n")
	return (head
		+ "## Model stand-ins\n\nNo new models (David, 2026-12-03): every step or gun the draft marks `new` is data only, and the model shows the "
		"stand-in named.\n\n" + lines(sorted(set(c.standins)), "(none)")
		+ "\n\n## To check by hand\n\nThe conversion changed numbers under text that still describes the old state.\n\n" + lines(
			["- " + x for x in c.checks], "(none)")
		+ "\n\n## Not done by the converter\n\n" + "\n".join("- " + x for x in notdone) + "\n")


def write_out(c: Ctx, dst: str, in_place: bool) -> list:
	changed = changed_files(c)
	if not in_place:
		for rel in list(c.raw) + c.other:
			os.makedirs(os.path.dirname(os.path.join(dst, rel)) or dst, exist_ok=True)
			if rel in changed:
				continue
			if rel in c.raw:
				with open(os.path.join(dst, rel), "wb") as fh:
					fh.write(c.raw[rel])
			else:
				shutil.copyfile(os.path.join(c.src, rel), os.path.join(dst, rel))
	for rel in changed:
		full = os.path.join(dst, rel)
		os.makedirs(os.path.dirname(full), exist_ok=True)
		with open(full, "w", encoding="utf-8") as fh:
			fh.write(dumps(c.files[rel]))
	return changed


MARKER = ".progression_convert"


def prepare_out(src: str, dst: str) -> None:
	"""Make dst an empty output dir. Only a dir that is absent, empty or holds our marker file is cleared; anything else is refused."""
	s, d = os.path.realpath(src), os.path.realpath(dst)
	if d == s or s.startswith(d + os.sep) or d == ROOT or ROOT.startswith(d + os.sep):
		sys.exit("refusing to clear output dir %s (it is, contains or equals the input / repository)" % dst)
	if os.path.exists(d):
		if not os.path.isdir(d):
			sys.exit("output path %s exists and is not a directory" % dst)
		if os.listdir(d) and not os.path.isfile(os.path.join(d, MARKER)):
			sys.exit("refusing to clear %s: it is not empty and has no %s marker (not written by this tool)" % (dst, MARKER))
		shutil.rmtree(d)
	os.makedirs(d)
	with open(os.path.join(d, MARKER), "w", encoding="utf-8") as fh:
		fh.write("output dir of tools/progression_convert.py: cleared and rewritten on every run\n")


def print_summary(c: Ctx, changed: list, dst: str) -> None:
	print("== progression_convert: %s -> %s" % (c.src, dst))
	print("files changed or new: %d" % len(changed))
	for p in changed:
		print("  " + ("NEW " if p not in c.orig else "    ") + p)
	print("-- details")
	for line in c.log:
		print("  " + line)
	if c.notes:
		print("-- guesses / problems (%d)" % len(c.notes))
		for n in c.notes:
			print("  ! " + n)
	print("-- report: %d model stand-ins, %d to check by hand, %d not done (see CONVERT_REPORT.md / --report-file / --standins)" % (
		len(set(c.standins)), len(c.checks), len(set(c.notdone)) + len(NOT_DONE_FIXED) + 1))


def dir_digest(path: str) -> dict:
	out = {}
	for dp, _dn, fn in os.walk(path):
		for f in fn:
			full = os.path.join(dp, f)
			with open(full, "rb") as fh:
				out[os.path.relpath(full, path)] = fh.read()
	return out


def self_test(draft, src: str, keep_kits: bool, guns_from: str) -> int:
	before = dir_digest(src)
	tmp = tempfile.mkdtemp(prefix="progconv_", dir="/tmp/opencode" if os.path.isdir("/tmp/opencode") else None)
	try:
		o1, o2 = os.path.join(tmp, "o1"), os.path.join(tmp, "o2")
		os.makedirs(o1)
		c1 = convert(draft, src, keep_kits, guns_from)
		write_out(c1, o1, False)
		os.makedirs(o2)
		c2 = convert(draft, o1, keep_kits, guns_from)
		ch2 = write_out(c2, o2, False)
		a, b = dir_digest(o1), dir_digest(o2)
		ok = True
		if a != b:
			ok = False
			for k in sorted(set(a) | set(b)):
				if a.get(k) != b.get(k):
					print("SELF-TEST: second run differs: " + k)
		if ch2:
			ok = False
			print("SELF-TEST: second run reports changed files: %s" % ch2)
		if dir_digest(src) != before:
			ok = False
			print("SELF-TEST: the input dir was modified")
		print("self-test: %s (%d files in the first run's output, %d changed by run 1, %d by run 2)" % (
			"OK idempotent, input untouched" if ok else "FAILED", len(a), len(changed_files(c1)), len(ch2)))
		return 0 if ok else 1
	finally:
		shutil.rmtree(tmp, ignore_errors=True)


def main() -> int:
	ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	ap.add_argument("--in", dest="src", default=os.path.join(ROOT, "data"))
	ap.add_argument("--out", default=os.path.join(ROOT, "out", "progression_data"))
	ap.add_argument("--in-place", action="store_true", help="write into the input dir (only changed files)")
	ap.add_argument("--keep-kits", action="store_true", help="keep upgrades.kits / engines and exclude_* keys")
	ap.add_argument("--draft", default=DRAFT_PATH)
	ap.add_argument("--guns-from", default="", help="dir with <gun id>.json overrides for the new guns (used only when the file is created)")
	ap.add_argument("--report-file", "--standins-file", dest="report_file", default="",
		help="where to write the report (default <out>/CONVERT_REPORT.md; in place: stdout only)")
	ap.add_argument("--standins", action="store_true", help="also print the report")
	ap.add_argument("--self-test", action="store_true")
	a = ap.parse_args()
	draft = load_draft(a.draft)
	if a.self_test:
		return self_test(draft, a.src, a.keep_kits, a.guns_from)
	c = convert(draft, a.src, a.keep_kits, a.guns_from)
	dst = a.src if a.in_place else a.out
	if not a.in_place:
		prepare_out(a.src, dst)
	changed = write_out(c, dst, a.in_place)
	sp = a.report_file or ("" if a.in_place else os.path.join(dst, "CONVERT_REPORT.md"))
	if sp:
		with open(sp, "w", encoding="utf-8") as fh:
			fh.write(report_text(c))
	print_summary(c, changed, dst)
	if a.standins or not sp:
		print(report_text(c))
	return 0


if __name__ == "__main__":
	sys.exit(main())
