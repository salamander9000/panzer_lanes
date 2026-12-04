#!/usr/bin/env python3
"""Tests of tools/progression_convert.py (run: python3 tools/progression_convert_test.py). Reads the pre-overhaul data
(`data/` at commit 80c16f0, extracted from git history into a temp dir: `data/` was converted in place by tu-content, so the live data
is no longer a converter input), writes only to a temp dir."""
import os
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import progression_convert as pc  # noqa: E402


class ConvertTest(unittest.TestCase):
	OLD_DATA_COMMIT = "80c16f0"

	@classmethod
	def setUpClass(cls):
		cls.draft = pc.load_draft(pc.DRAFT_PATH)
		cls._tmp = tempfile.TemporaryDirectory()
		archive = subprocess.run(["git", "-C", pc.ROOT, "archive", cls.OLD_DATA_COMMIT, "data"], check=True, capture_output=True).stdout
		subprocess.run(["tar", "-x", "-C", cls._tmp.name], input=archive, check=True)
		cls.src = os.path.join(cls._tmp.name, "data")
		cls.c = pc.convert(cls.draft, cls.src)

	@classmethod
	def tearDownClass(cls):
		cls._tmp.cleanup()

	def test_idempotent_and_input_untouched(self):
		self.assertEqual(pc.self_test(self.draft, self.src, False, ""), 0)

	def test_second_run_changes_nothing(self):
		with tempfile.TemporaryDirectory() as tmp:
			pc.write_out(self.c, tmp, False)
			c2 = pc.convert(self.draft, tmp)
			self.assertEqual(pc.changed_files(c2), [])

	def test_hull_steps_and_armour(self):
		t = self.c.files["tanks/allies/m4_75.json"]
		self.assertEqual([h["id"] for h in t["hulls"]], ["hull_1", "hull_2", "hull_3"])
		self.assertNotIn("xp", t["hulls"][0])
		self.assertEqual(t["armour"]["front"]["mm"], round(60 * 0.5592))   # 60 effective at 56 degrees
		self.assertEqual(t["hulls"][2]["model"], {"hull": "m4a2"})
		self.assertNotIn("kits", t.get("upgrades", {}))

	def test_luchs_step_3_is_data_only(self):
		h = self.c.files["tanks/germany/luchs.json"]["hulls"][2]
		self.assertNotIn("model_parts", h)
		self.assertNotIn("mobility", h)

	def test_gun_line(self):
		pz3 = self.c.files["tanks/germany/pz3.json"]
		line = pz3["configurations"][0]["guns"]
		self.assertEqual([e["gun"] for e in line], ["kwk36_l45_37", "kwk39_l60"])
		self.assertTrue(line[0]["stock"] and "xp" not in line[0])
		self.assertEqual(line[1]["slot"], "upgrade")
		self.assertEqual(pz3["gun"], "kwk36_l45_37")
		luchs = self.c.files["tanks/germany/luchs.json"]
		self.assertEqual(luchs["configurations"][0]["guns"][0]["gun"], "kwk38_l55_20_luchs")

	def test_rounds(self):
		g = self.c.files["guns/kwk37_l24.json"]
		self.assertEqual(g["default_ammo"], "he")
		self.assertEqual(g["ammo"]["he"]["pen_mm"], 55)
		self.assertEqual(g["ammo"]["heat"]["pen_mm"], 90)
		self.assertEqual(g["ammo"]["heat"]["damage_mult"], round(95 / 110, 3))
		self.assertEqual(self.c.files["guns/m1a1_76.json"]["ammo"]["apcr"]["kind"], "ap")

	def test_prepare_out_safety(self):
		with tempfile.TemporaryDirectory() as tmp:
			src = os.path.join(tmp, "in")
			os.makedirs(src)
			foreign = os.path.join(tmp, "foreign")
			os.makedirs(foreign)
			with open(os.path.join(foreign, "keep.txt"), "w") as f:
				f.write("precious")
			with self.assertRaises(SystemExit):
				pc.prepare_out(src, foreign)                    # not empty, no marker: refused
			self.assertTrue(os.path.isfile(os.path.join(foreign, "keep.txt")))
			with self.assertRaises(SystemExit):
				pc.prepare_out(src, src)                        # the input itself: refused
			for d in (os.path.join(tmp, "absent"), os.path.join(tmp, "empty")):
				if d.endswith("empty"):
					os.makedirs(d)
				pc.prepare_out(src, d)                          # absent / empty: fine, marker written
				self.assertTrue(os.path.isfile(os.path.join(d, pc.MARKER)))
			stale = os.path.join(tmp, "absent", "stale.json")
			with open(stale, "w") as f:
				f.write("{}")
			pc.prepare_out(src, os.path.join(tmp, "absent"))    # holds the marker: cleared
			self.assertFalse(os.path.exists(stale))

	def test_report_sections(self):
		txt = pc.report_text(self.c)
		for h in ("## Model stand-ins", "## To check by hand", "## Not done by the converter"):
			self.assertIn(h, txt)
		self.assertIn("pz3 `gun_50`", txt)
		self.assertNotIn("costs speed", txt.lower(), "the speed penalties are data now (HULL_SPEED)")

	def test_speed_penalties_and_m36_hull_model(self):
		bb = self.c.files["tanks/germany/brummbaer.json"]["hulls"]
		self.assertEqual([h.get("mobility", {}).get("speed_mult") for h in bb], [None, 0.95, 0.90])
		self.assertIn("mobility.speed_mult", bb[1]["estimated"])
		self.assertEqual(self.c.files["tanks/allies/churchill.json"]["hulls"][2]["mobility"], {"speed_mult": 0.90})
		m36 = self.c.files["tanks/allies/m36.json"]["hulls"]
		self.assertEqual([h.get("model") for h in m36], [None, {"hull": "m4a1"}, {"hull": "m4a1"}])

	def test_economy_note_gets_the_income_sentence_once(self):
		self.assertIn(pc.ECON_NOTE, self.c.files["economy.json"]["note"])
		self.assertEqual(self.c.files["economy.json"]["note"].count(pc.ECON_NOTE), 1)

	def test_rerun_on_flipped_live_data_keeps_the_visual_content(self):
		# the kit files are gone from data/: a re-run must not drop what the kits gave the hull steps
		live = pc.convert(self.draft, os.path.join(pc.ROOT, "data"))
		self.assertEqual(pc.changed_files(live), [])
		self.assertEqual(live.files["tanks/allies/m4_75.json"]["hulls"][2]["model"], {"hull": "m4a2"})

	def test_hull_step_1_carries_no_stats(self):
		for p, t in self.c.files.items():
			if p.startswith("tanks/") and "hulls" in t:
				for k in ("armour", "hp", "mobility", "xp", "fee"):
					self.assertNotIn(k, t["hulls"][0], p)

	def test_economy_guard(self):
		e = self.c.files["economy.json"]
		self.assertNotIn("tier_unlock_min", e)
		self.assertEqual(e["tank_sell_frac"], self.draft.SELL_FRAC)
		self.assertEqual(e["bounty_base"], 220)


if __name__ == "__main__":
	unittest.main()
