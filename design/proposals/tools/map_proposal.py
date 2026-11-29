#!/usr/bin/env python3
"""Check and plot the unapproved map proposal; never writes game data.

Run from the worktree: python3 design/proposals/tools/map_proposal.py --plot
Pillow is used only for the plot (matplotlib is not installed on this machine).
"""

from __future__ import annotations

import argparse
import json
import math
import re
from pathlib import Path
from typing import Any

Point = tuple[float, float]
ROOT = Path(__file__).resolve().parents[3]
DEFAULT_JSON = ROOT / "design/proposals/lanes_01_draft.json"
DEFAULT_PLOT = Path("/data/panzer_lanes/review/2026-11-30_map_proposal/01_plan.png")


def point(value: Any) -> Point:
	"""Validate a finite JSON coordinate."""
	assert isinstance(value, list) and len(value) == 2, value
	assert all(type(v) in (int, float) and math.isfinite(v) for v in value), value
	return float(value[0]), float(value[1])


def cross(a: Point, b: Point, c: Point) -> float:
	return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])


def polygon(obstacle: dict[str, Any]) -> list[Point]:
	if obstacle["kind"] == "poly":
		return [point(p) for p in obstacle["points"]]
	x, z = point(obstacle["center"])
	w, d = point(obstacle["size"])
	t = math.radians(obstacle["heading_deg"])
	return [(x + u * math.cos(t) - v * math.sin(t),
		z + u * math.sin(t) + v * math.cos(t))
		for u, v in [(-w / 2, -d / 2), (w / 2, -d / 2),
			(w / 2, d / 2), (-w / 2, d / 2)]]


def edges(points: list[Point]) -> list[tuple[Point, Point]]:
	return list(zip(points, points[1:] + points[:1]))


def inside(p: Point, poly: list[Point]) -> bool:
	signs = [cross(a, b, p) for a, b in edges(poly)]
	return all(s >= -1e-8 for s in signs) or all(s <= 1e-8 for s in signs)


def point_segment(p: Point, a: Point, b: Point) -> float:
	dx, dz = b[0] - a[0], b[1] - a[1]
	den = dx * dx + dz * dz
	if den == 0:
		return math.dist(p, a)
	t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / den))
	return math.dist(p, (a[0] + t * dx, a[1] + t * dz))


def segment_distance(a: Point, b: Point, c: Point, d: Point) -> float:
	if cross(a, b, c) * cross(a, b, d) <= 0 and cross(c, d, a) * cross(c, d, b) <= 0:
		if (max(min(a[0], b[0]), min(c[0], d[0])) <= min(max(a[0], b[0]), max(c[0], d[0]))
			and max(min(a[1], b[1]), min(c[1], d[1])) <= min(max(a[1], b[1]), max(c[1], d[1]))):
			return 0.0
	return min(point_segment(a, c, d), point_segment(b, c, d),
		point_segment(c, a, b), point_segment(d, a, b))


def segment_polygon(a: Point, b: Point, poly: list[Point]) -> float:
	if inside(a, poly) or inside(b, poly):
		return 0.0
	return min(segment_distance(a, b, c, d) for c, d in edges(poly))


def length(points: list[Point]) -> float:
	return sum(math.dist(a, b) for a, b in zip(points, points[1:]))


def fingerprint(poly: list[Point]) -> tuple[Point, ...]:
	return tuple(sorted((round(x, 6), round(z, 6)) for x, z in poly))


def check(data: dict[str, Any], filename: Path) -> None:
	"""Check current base schema and proposal geometry, not Phase 3 gameplay."""
	assert data["id"] == filename.stem
	assert isinstance(data["name"], str) and data["name"]
	assert data["source"] == "estimated"
	lo, hi = point(data["bounds"]["min"]), point(data["bounds"]["max"])
	assert lo == (-300, -150) and hi == (300, 150)
	in_bounds = lambda p: all(lo[i] <= p[i] <= hi[i] for i in (0, 1))
	obstacles = data["obstacles"]
	ids: set[str] = set()
	shapes: list[tuple[str, str, list[Point]]] = []
	for o in obstacles:
		assert isinstance(o["id"], str) and o["id"] and o["id"] not in ids
		assert not o["id"].startswith("wreck_")
		ids.add(o["id"])
		assert o["kind"] in ("box", "poly") and o["height"] in ("low", "high")
		assert "height_m" not in o, "Numeric height is future, not current schema"
		if o["kind"] == "box":
			assert min(point(o["size"])) > 0
			assert type(o["heading_deg"]) in (int, float)
		poly = polygon(o)
		assert len(poly) >= 3 and all(in_bounds(p) for p in poly)
		signs = [cross(poly[i - 1], poly[i], poly[(i + 1) % len(poly)]) for i in range(len(poly))]
		assert all(s > 0 for s in signs) or all(s < 0 for s in signs), "Strict convexity"
		shapes.append((o["id"], o["height"], poly))
	for oid, height, poly in shapes:
		assert any(height == h and fingerprint([(-x, -z) for x, z in poly]) == fingerprint(q)
			for _, h, q in shapes), f"No point-symmetric twin: {oid}"
	assert data["starts"]
	for seats in data["starts"].values():
		assert {s["team"] for s in seats} == {0, 1}
		for seat in seats:
			p = point(seat["pos"])
			assert in_bounds(p) and type(seat["heading_deg"]) in (int, float)
			assert all(not inside(p, q) for _, _, q in shapes)
		assert point(seats[0]["pos"]) == tuple(-v for v in seats[1]["pos"])
		assert (seats[0]["heading_deg"] + 180) % 360 == seats[1]["heading_deg"]
	proposal = data["proposal"]
	assert proposal["status"] == "draft_for_discussion_not_approved"
	assert len(proposal["paths"]) == 2 and len(proposal["depots"]) == 2
	paths = {p["id"]: [point(v) for v in p["points"]] for p in proposal["paths"]}
	margin = proposal["clearance_probe_radius_m"]
	for name, pts in paths.items():
		assert all(in_bounds(p) for p in pts)
		assert pts == [(-x, -z) for x, z in reversed(pts)]
		assert pts[0] == (-260, 0) and pts[-1] == (260, 0) and (0, 0) in pts
		for i, (a, b) in enumerate(zip(pts, pts[1:])):
			assert a != b
			for c, d in list(zip(pts, pts[1:]))[i + 2:]:
				assert segment_distance(a, b, c, d) > 0, "Self-intersecting path"
		nearest = min(segment_polygon(a, b, q)
			for a, b in zip(pts, pts[1:]) for _, _, q in shapes)
		assert nearest >= margin, (name, nearest)
		print(f"{name}: {length(pts):.2f} m; half {length(pts) / 2:.2f} m; "
			f"{length(pts) / proposal['reference_medium_speed_mps']:.2f} s full; "
			f"min obstacle clearance {nearest:.2f} m")
	speed = proposal["reference_medium_speed_mps"]
	field = paths["field"]
	pocket_index = field.index((-150.0, -95.0))
	mid_index = field.index((0.0, 0.0))
	for label, distance in (
		("HQ to depot, main", math.dist(paths["main"][0], paths["main"][1])),
		("HQ to first field pocket", length(field[:pocket_index + 1])),
		("field pocket to mid", length(field[pocket_index:mid_index + 1])),
	):
		print(f"travel {label}: {distance:.2f} m / {distance / speed:.2f} s at {speed} m/s")
	assert all(z < 0 for _, z in paths["field"][1:4])
	assert all(z > 0 for _, z in paths["field"][5:-1])
	assert {(w["team"], w["path"], w["direction"]) for w in proposal["wave_polylines"]} == {
		(0, "main", "forward"), (1, "main", "reverse"),
		(0, "field", "forward"), (1, "field", "reverse")}
	future: list[tuple[str, list[Point]]] = []
	def box(oid: str, pos: list[float], size: list[float]) -> None:
		future.append((oid, polygon({"kind": "box", "center": pos, "size": size, "heading_deg": 0})))
	for hq in proposal["hqs"]:
		box(hq["id"], hq["pos"], hq["footprint_size_m"])
		for i, p in enumerate(hq["bunkers"]):
			box(f"{hq['id']}_bunker{i}", p, proposal["bunker_footprint_size_m"])
	for depot in proposal["depots"]:
		assert abs(depot["building_pos"][1]) - depot["footprint_size_m"][1] / 2 >= proposal["road_width_m"] / 2 + 1
		box(depot["id"], depot["building_pos"], depot["footprint_size_m"])
		box(depot["id"] + "_bunker", depot["bunker"], proposal["bunker_footprint_size_m"])
	for oid, poly in future:
		assert all(in_bounds(p) for p in poly)
		assert all(min(segment_polygon(a, b, q) for a, b in edges(poly)) > 0
			for _, _, q in shapes), oid
		assert any(fingerprint([(-x, -z) for x, z in poly]) == fingerprint(q) for _, q in future), oid
		# HQ is an endpoint target, not a drive-through route waypoint.
		if "_bunker" in oid or oid.startswith("depot"):
			assert min(segment_polygon(a, b, poly) for pts in paths.values()
				for a, b in zip(pts, pts[1:])) >= margin, oid
	for hq in proposal["hqs"]:
		spawn, radius = point(hq["spawn"]), hq["spawn_radius_m"]
		assert math.dist(spawn, point(hq["pos"])) + radius <= hq["shop_radius_m"]
		assert all(lo[i] + radius <= spawn[i] <= hi[i] - radius for i in (0, 1))
		assert min(segment_polygon(spawn, spawn, q) for _, q in future) >= radius
		assert min(segment_polygon(spawn, spawn, q) for _, _, q in shapes) >= radius
		connector = [point(p) for p in hq["wave_connector_to_path"]]
		assert connector[0] == point(hq["wave_spawn"])
		assert min(point_segment(connector[-1], a, b)
			for a, b in zip(paths["field"], paths["field"][1:])) < 1e-8
		assert min(segment_polygon(*connector, q) for _, _, q in shapes) >= margin
		assert min(segment_polygon(*connector, q) for _, q in future) >= margin
	for candidate in proposal["support_candidates"]:
		p = point(candidate["pos"])
		assert in_bounds(p)
		assert min(segment_polygon(p, p, q) for _, _, q in shapes) >= margin
		assert min(segment_polygon(p, p, q) for _, q in future) >= margin
		assert all(math.dist(p, point(d["pos"])) > d["capture_radius_m"] for d in proposal["depots"])
		assert any(point(c["pos"]) == (-p[0], -p[1]) for c in proposal["support_candidates"])
	for zone in proposal["fight_zones"]:
		a, b = (point(p) for p in zone["firing_points"])
		distance = math.dist(a, b)
		assert 40 <= distance <= 70
		assert all(segment_polygon(a, b, q) > 0 for _, h, q in shapes if h == "high")
		for pos, wall_id in zip((a, b), zone["walls"]):
			wall = next(o for o in obstacles if o["id"] == wall_id)
			# Reference hull faces +/-x; turret traverses toward opposing position.
			gap = abs(pos[0] - wall["center"][0]) - wall["size"][0] / 2 - proposal["reference_hull_size_m"][0] / 2
			assert math.isclose(gap, zone["expected_gap_to_wall_m"], abs_tol=1e-8)
			assert all(segment_polygon(pos, pos, q) > math.hypot(3, 1.5) for _, _, q in shapes)
		print(f"fight {zone['id']}: {distance:.2f} m centre separation; hull/wall gap {gap:.2f} m")
	# Regression checks for the geometry helper: crossing, parallel and contained.
	assert segment_distance((0, 0), (2, 0), (1, -1), (1, 1)) == 0
	assert segment_distance((0, 0), (2, 0), (0, 3), (2, 3)) == 3
	assert segment_polygon((0, 0), (0, 0), [(-1, -1), (1, -1), (1, 1), (-1, 1)]) == 0
	rotated = polygon({"kind": "box", "center": [0, 0], "size": [4, 2], "heading_deg": 90})
	assert all(math.dist(p, q) < 1e-8 for p, q in zip(rotated, [(1, -2), (1, 2), (-1, 2), (-1, -2)]))
	print(f"PASS: base-schema checks; {len(shapes)} symmetric obstacles; 2 simple symmetric paths; "
		"4 directed wave polylines; future footprints/spawns/connectors; 6 support candidates; 3 fight pairs.")


def plot(data: dict[str, Any], output: Path) -> None:
	"""Draw the own-work plan from JSON; all distances are metres."""
	from PIL import Image, ImageDraw, ImageFont
	scale, left, top = 2.5, 100, 150
	image = Image.new("RGB", (1700, 1200), "#faf8f1")
	draw = ImageDraw.Draw(image)
	font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
	font = ImageFont.truetype(font_path, 17)
	small = ImageFont.truetype(font_path, 15)
	title = ImageFont.truetype(font_path, 28)
	subtitle = ImageFont.truetype(font_path, 20)
	def xy(p: Any) -> tuple[float, float]:
		return left + (p[0] + 300) * scale, top + (p[1] + 150) * scale
	def text(p: Any, value: str, fill: str = "#222222", offset: tuple[int, int] = (0, 0)) -> None:
		x, y = xy(p)
		draw.text((x + offset[0], y + offset[1]), value, font=small, fill=fill,
			stroke_width=2, stroke_fill="#faf8f1")
	def ring(p: Any, r: float, color: str, width: int = 2) -> None:
		x, y = xy(p)
		draw.ellipse((x - r * scale, y - r * scale, x + r * scale, y + r * scale), outline=color, width=width)
	def square(p: Any, size: Any, color: str, outline: str = "#333333") -> None:
		x, y = xy(p)
		w, h = size[0] * scale / 2, size[1] * scale / 2
		draw.rectangle((x - w, y - h, x + w, y + h), fill=color, outline=outline, width=2)
	proposal = data["proposal"]
	draw.text((100, 25), "LANES 01  |  VILLAGE ROAD + S-FIELD", font=title, fill="#25392d")
	draw.text((100, 70), "DRAFT — pending David. Proposal only: no gameplay or Phase 3 schema implemented.", font=subtitle, fill="#9a3e30")
	draw.text((100, 105), "600 × 300 m  •  point-symmetric  •  [x,z] metres  •  north = −z  •  grid = 50 m", font=font, fill="#444444")
	draw.rectangle((*xy((-300, -150)), *xy((300, 150))), fill="#e5ead6", outline="#5e6e55", width=3)
	for x in range(-300, 301, 50):
		draw.line([xy((x, -150)), xy((x, 150))], fill="#c3cbb6")
		text((x, -150), str(x), offset=(-12, -25))
	for z in range(-150, 151, 50):
		draw.line([xy((-300, z)), xy((300, z))], fill="#c3cbb6")
		text((-300, z), str(z), offset=(-48, -8))
	for p in proposal["sight_circle_centers"]:
		ring(p, proposal["sight_reference_m"], "#bdc8bd")
	for path in proposal["paths"]:
		points = [xy(p) for p in path["points"]]
		if path["id"] == "main":
			draw.line(points, fill="#d3c3a5", width=round(proposal["road_width_m"] * scale))
			draw.line(points, fill="#916243", width=4)
		else:
			for a, b in zip(points, points[1:]):
				distance = math.dist(a, b)
				for i in range(0, int(distance), 22):
					t, u = i / distance, min((i + 13) / distance, 1)
					draw.line([(a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])),
						(a[0] + u * (b[0] - a[0]), a[1] + u * (b[1] - a[1]))], fill="#267b8e", width=5)
	for o in data["obstacles"]:
		color = "#97704f" if o["height"] == "high" else "#39844b" if o["id"].startswith("hedge") else "#72777a"
		draw.polygon([xy(p) for p in polygon(o)], fill=color, outline="#4b5148")
	for hq in proposal["hqs"]:
		color = "#315d9c" if hq["team"] == 0 else "#a74739"
		ring(hq["pos"], hq["shop_radius_m"], color)
		ring(hq["spawn"], hq["spawn_radius_m"], color, 3)
		square(hq["pos"], hq["footprint_size_m"], color)
		for p in hq["bunkers"]:
			square(p, proposal["bunker_footprint_size_m"], "#242b34")
		draw.line([xy(p) for p in hq["wave_connector_to_path"]], fill="#267b8e", width=2)
		text(hq["pos"], "HQ W" if hq["team"] == 0 else "HQ E", offset=(-25, 22))
		text(hq["pos"], f"shop r{hq['shop_radius_m']:g} / spawn r{hq['spawn_radius_m']:g}", offset=(-65, 66))
		text(hq["spawn"], "spawn", offset=(-20, -33))
	for depot in proposal["depots"]:
		color = "#315d9c" if depot["team"] == 0 else "#a74739"
		ring(depot["pos"], depot["capture_radius_m"], color, 3)
		square(depot["building_pos"], depot["footprint_size_m"], "#b99132")
		square(depot["bunker"], proposal["bunker_footprint_size_m"], "#242b34")
		text(depot["pos"], f"D {'W' if depot['team'] == 0 else 'E'} · r{depot['capture_radius_m']:g}", offset=(-35, -50))
	for zone in proposal["fight_zones"]:
		a, b = zone["firing_points"]
		draw.line([xy(a), xy(b)], fill="#b96383", width=3)
		for p in (a, b):
			ring(p, 2, "#a53963", 3)
		text(zone["center"], f"{zone['id']}: {math.dist(a, b):.1f} m", offset=(-30, 65))
	for c in proposal["support_candidates"]:
		x, y = xy(c["pos"])
		star = [(x + math.sin(i * math.pi / 5) * (10 if i % 2 == 0 else 4),
			y - math.cos(i * math.pi / 5) * (10 if i % 2 == 0 else 4)) for i in range(10)]
		draw.polygon(star, fill="#a07916", outline="#5c4d26")
		text(c["pos"], c["id"], offset=(11, -13))
	text((-200, -106), "WEST FIELD POCKET", "#267b8e")
	text((72, 104), "EAST FIELD POCKET", "#267b8e", (0, 20))
	text((-8, -53), "Central crossing", "#4b4552")
	text((-8, -44), "open bypass off-path", "#4b4552")
	main, field = proposal["paths"]
	draw.text((100, 925), "ROUTES / WAVES", font=subtitle, fill="#25392d")
	draw.text((100, 959), f"Brown solid: main {length([point(p) for p in main['points']]):.0f} m  |  teal dashed: SINGLE S-field "
		f"{length([point(p) for p in field['points']]):.0f} m. Both carry opposing waves; not movement rails.", font=font, fill="#333333")
	draw.text((100, 991), "Brown blocks: high houses / barns (sight blockers)   •   grey: low walls   •   green: low hedges (NO sight blocking)", font=font, fill="#333333")
	draw.text((100, 1023), "Blue/red: HQ, shop and spawn rings / depot capture rings   •   black squares: AT bunkers   •   gold stars: support candidates", font=font, fill="#333333")
	draw.text((100, 1055), "Pink: measured 40–70 m wall firing pairs. Light circles: 100 m sight UPPER BOUNDS, not visibility through houses.", font=font, fill="#333333")
	draw.text((100, 1100), "No rivers, bridges, ridges or height gameplay. Sparse farm cover lets field tanks disengage; no guaranteed safe retreat.", font=font, fill="#555555")
	draw.text((100, 1132), "All coordinates/radii estimated. House-lobbing needs checked numeric height + trajectory; current high/low class proves nothing.", font=font, fill="#9a3e30")
	output.parent.mkdir(parents=True, exist_ok=True)
	image.save(output)
	print(f"Plan: {output}")
	canonical = DEFAULT_JSON.parent / "map_lanes_01.md"
	if canonical.exists():
		def absolute_reference(match: re.Match[str]) -> str:
			label, target = match.groups()
			path, separator, anchor = target.partition("#")
			repo_path = (canonical.parent / path).resolve().relative_to(ROOT)
			return f"{label} ({Path('/data/panzer_lanes') / repo_path}{separator}{anchor})"
		mirror = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", absolute_reference, canonical.read_text())
		mirror_path = output.parent / "02_proposal.md"
		mirror_path.write_text("<!-- Generated evidence mirror; edit canonical design/proposals/map_lanes_01.md. -->\n\n" + mirror)
		print(f"Text mirror (relative links replaced by absolute plain references): {mirror_path}")


def main() -> None:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("--json", type=Path, default=DEFAULT_JSON)
	parser.add_argument("--plot", action="store_true")
	parser.add_argument("--output", type=Path, default=DEFAULT_PLOT)
	args = parser.parse_args()
	data = json.loads(args.json.read_text())
	check(data, args.json)
	if args.plot:
		plot(data, args.output)


if __name__ == "__main__":
	main()
