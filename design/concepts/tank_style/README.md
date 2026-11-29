# tank_style
- Date: 2026-11-29
- Made by: artist for tank-model-g
- What: target look for the tank models: David's reference image, a small style board, style analysis
- Source / licence: links only; every image is third-party and stays outside git (`/data/art/cache/style/`, `/data/art/work/panzer_lanes/style_board/`)
- Status: reference only

## David's reference

- Thumbnail he gave: <https://encrypted-tbn0.gstatic.com/images?q=tbn:ANd9GcTcZDI-FWL1sH11ZOwyOViCPBfz0NN7S2F3-8hiKT33qA&s=10>
  (688x445, cache `david_ref_01.jpg`).
- Bigger copy (1072x694, cache `david_ref_01_hi.jpg`), found by Yandex reverse search: a Blender viewport screenshot
  posted on polycount, "Show your 3D Prints!" p. 4 (<https://polycount.com/discussion/comment/2792291>), 2022-06-08.
  The same model is sold as an STL, "Tank Panzer 4 High Detail" on Cults3D
  (<https://cults3d.com/fr/mod%C3%A8le-3d/art/panzer-4-high-detail-tank>, author: unknown, check; with a photo of the print).
  Licence: unknown, check. Proportion and style reference only.

## Style analysis (David's reference)

1. Subject: Pz IV Ausf. F2 / early G (long 7.5 cm, ball-shaped single-chamber muzzle brake, no skirts), untextured grey clay in the Blender viewport.
2. Proportions: **realistic, not chunky or exaggerated**; it reads as a Pz IV because the real proportions are kept: long low hull,
   tall boxy superstructure, narrow turret with sloped sides set behind the middle, cupola at the turret rear, long gun.
3. Bevels: small (a few cm), on plate edges only; the plates stay crisp boxes. The silhouette comes from the plate layout, not from rounding.
4. Kept: every plate of the stepped front (nose, flat glacis, vertical driver plate with visor and ball MG), bolted add-on plates,
   turret side hatches and vision ports, stowage bin, cupola with vision blocks, side engine louvres, headlights, fenders with
   their angled front ends, tow hooks.
5. Dropped: rivets and bolts are there only as a few blocks, no weld seams, no tools, no Zimmerit, no crew.
6. Running gear is the strongest read: 8 rubber-tyred road wheels in 4 visible leaf-spring bogies, hub caps with bolts,
   4 return rollers, a big **spoked sprocket with lightening holes**, a spoked idler. Wheels ~16-24 segments.
7. Tracks: individual links with guide horns, heavily scalloped edge (not a smooth belt): the track's toothed outline is a big part of the look.
8. Colour / shading: none, uniform grey viewport material with Blender's default studio light and cavity-less shading;
   no texture, no edge highlights, no wear, no camo, no markings.
9. Density: mid-high poly; my estimate 60-150k triangles (the individual links and spoked wheels dominate). Our budget
   is ~3-8k, so we keep the *shapes* (plate layout, wheel/sprocket silhouettes, scalloped track edge) and fake the rest.
10. Camera: three-quarter **front-left** (we see the front and the tank's left side), yaw ~40 deg from the nose axis towards the
    left side, pitch ~25 deg down, perspective about 40 deg horizontal FOV (~50 mm full-frame equivalent), ~10 m from the hull
    centre; the tank fills ~95 % of the frame width. Use this for the "David angle" approval render.
11. Take-away for us: real proportions first, crisp plates with small bevels, a real running gear and toothed tracks visible
    (no skirts hiding them); paint and palette are ours (art spec), not the reference's grey.

## Style board (same family: faithful proportions, game-ready low/mid poly)

Images in `/data/art/work/panzer_lanes/style_board/` (not in git):

- `sf_barkingdogo_pz4e_low.jpg`: "Panzerkampfwagen IV Ausf.E | Low Poly Version", barking_dogo, Sketchfab, CC BY, 27.7k tris:
  closest match: real proportions, crisp plates, flat grey, full running gear. <https://sketchfab.com/3d-models/panzerkampfwagen-iv-ausfe-low-poly-version-0b2a7fcef04f47bd97ce8a77182f63de>
- `sf_unrevealed_lowpoly_pz4.jpg`: "Low Poly: Panzer IV", unrevealed_studios, Sketchfab, Editorial, 20.8k: simple flat panzer grey,
  chunky wheels and tracks, still a clear Pz IV. <https://sketchfab.com/3d-models/low-poly-panzer-iv-pz-kpfw-iv-08c0783823b543e895765e7757e64288>
- `sf_kadopl_german_3.jpg`: "WW2 German Low Poly Tanks #3", kadopl, Sketchfab, licence unknown, check, 13k for the set: shows how
  little is needed at game distance (Pz IV reads from plates + wheels). <https://sketchfab.com/3d-models/ww2-german-low-poly-tanks-3-c9d3a1a8c5b542a18b7bd3273f40f258>
- `sf_kadopl_german_1u.jpg`: "WW2 Low Poly German Tanks #1 Updated", kadopl, Sketchfab, Editorial, 26.7k: same family with
  hand-painted wear and markings, a possible paint target. <https://sketchfab.com/3d-models/ww2-low-poly-german-tanks-1-updated-7b65c68fa33e46cdace40cc9b96f47bd>
- `sf_stecki_toon_tiger.jpg`: "Toon German Tiger I Tank", stecki, Sketchfab, Standard (paid), 30k: the limit; exaggerated toon
  proportions are *not* what David's reference shows, listed as the counter-example.
- `cults_pz4_high_detail.jpg`: David's reference model (render + printed photo) from the Cults3D page above.
