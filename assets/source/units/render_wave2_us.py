"""Review renders of the US wave2 units (task wave-models), the tank approval rig of render_views.py.

    blender -b --factory-startup -P assets/source/units/render_wave2_us.py -- --out <dir> [--build <dir of new glbs>]
        [--ids willys_jeep,m15a1,m3_75_hmc,cckw_rocket] [--lineup] [--samples 12] [--ortho]

Per id: front34, rear34, side, top, wreck (+ for armed units the pose extremes of the data arc: yaw left / right with
elevation up / down). --lineup: the four new models beside the existing US wave units and m4_75 at one ortho scale,
side and three-quarter. --ortho: Workbench silhouettes (side / top / front) for the drawing overlay, with a JSON of
the projected polygons (overlay_wave2_us.py). The existing glbs are read from assets/models, the new ones from
--build (default assets/models/units). Wreck hidden on the live views.
"""
from pathlib import Path
import sys, math, json, argparse
from types import SimpleNamespace
import bpy
from mathutils import Vector
HERE = Path(__file__).resolve().parent; ROOT = HERE.parents[2]
sys.path[:0] = [str(HERE.parent / 'tanks')]
import render_views as rv

NEW = ['willys_jeep', 'm15a1', 'm3_75_hmc', 'cckw_rocket']
OLD = ['m8_greyhound', 'm3_halftrack', 't48_gmc', 'gmc_cckw']
ARC = {'willys_jeep': (180, 13, -5), 'm15a1': (180, 13, -5), 'm3_75_hmc': (45, 22, -9), 'cckw_rocket': (60, 20, -5)}  # data arc half, art elev / depr

a = argparse.ArgumentParser()
a.add_argument('--out', required=True); a.add_argument('--build', default=str(ROOT / 'assets/models/units'))
a.add_argument('--ids', default=','.join(NEW)); a.add_argument('--lineup', action='store_true'); a.add_argument('--ortho', action='store_true')
a.add_argument('--samples', type=int, default=12); a.add_argument('--skip-views', action='store_true')
A = a.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
OUT = Path(A.out); OUT.mkdir(parents=True, exist_ok=True)
rv.A = SimpleNamespace(device='CPU', samples=A.samples); S = bpy.context.scene


def clear():
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)


def load(uid):
	old = set(bpy.data.objects)
	p = Path(A.build) / (uid + '.glb') if uid in NEW else ROOT / 'assets/models' / ('tanks' if uid in ('m4_75', 'pz4g') else 'units') / (uid + '.glb')
	bpy.ops.import_scene.gltf(filepath=str(p))
	obs = {o.name.split('.')[0]: o for o in set(bpy.data.objects) - old}
	for o in obs.values():
		o.rotation_mode = 'XYZ'
	if 'Wreck' in obs:
		obs['Wreck'].hide_render = True
	return obs


def render(name, eye, target, span, w, h):
	for o in list(bpy.data.objects):
		if o.type in ('LIGHT', 'CAMERA'):
			bpy.data.objects.remove(o, do_unlink=True)
	rv.world_light('approval', rv.key_azimuth(eye)); cam = rv.camera(); cam.data.type = 'ORTHO'; cam.data.ortho_scale = span
	rv.look_at(cam, Vector(eye), Vector(target)); rv.render(str(OUT / (name + '.png')), w, h); return cam


def views(uid):
	clear(); obs = load(uid); rv.ground(); L = {'willys_jeep': 3.36, 'cckw_rocket': 6.92}.get(uid, 6.18); span = L * 1.25; t = (0, 0, .9)
	render(uid + '_front34', (-10, 9, 6.3), t, span, 900, 600)
	render(uid + '_rear34', (10, -9, 6.3), t, span, 900, 600)
	render(uid + '_side', (20, 0, 1.0), t, span, 900, 420)
	render(uid + '_top', (0, 0.001, 21), (0, 0, 0), span, 700, 700)
	for o in obs.values():
		o.hide_render = (o.type == 'MESH' and o.name != 'Wreck')
	render(uid + '_wreck', (-10, 9, 6.3), (0, 0, .6), span, 700, 420)
	for o in obs.values():
		o.hide_render = o.name == 'Wreck'
	yaw, el, de = ARC[uid]
	node = obs.get('Turret', obs['Gun'])
	poses = [('poseL_up', 90, el), ('poseR_down', -90, de), ('pose180', 180, 0)] if yaw >= 180 else [('poseL_up', yaw, el), ('poseR_down', -yaw, de)]
	for nm, y, e in poses:
		node.rotation_euler.z = math.radians(y); obs['Gun'].rotation_euler.x = math.radians(e)
		render(uid + '_' + nm, (-10, 9, 6.3), t, span, 700, 460)
		render(uid + '_' + nm + '_top', (0, 0.001, 21), (0, 0, 0), span, 600, 600)
	node.rotation_euler.z = 0; obs['Gun'].rotation_euler.x = 0


def lineup():
	clear(); ids = ['m4_75', *OLD, *NEW]; x = 0.0; pos = {}
	widths = {}
	for uid in ids:
		obs = load(uid); root = next(o for o in obs.values() if o.parent is None)
		pos[uid] = root
	# place along X with 1.2 m gaps (vehicles facing -X in the side view: rotate so +Y forward points to -X)
	order = ids; xs = 0.0
	for uid in order:
		root = pos[uid]; L = {'m4_75': 5.9, 'willys_jeep': 3.36, 'cckw_rocket': 6.92, 'gmc_cckw': 6.92, 'm8_greyhound': 5.0}.get(uid, 6.18)
		root.rotation_euler.z = math.radians(90); root.location = (xs + L / 2, 0, 0); xs += L + 1.2
	rv.ground(); total = xs
	cx = total / 2
	render('lineup_side', (cx, -40, 1.4), (cx, 0, 1.4), total * 1.02, 2400, 420)
	render('lineup_34', (cx - 14, -26, 16), (cx, 0, 1.0), total * .95, 2400, 760)
	(OUT / 'lineup_order.json').write_text(json.dumps(order))


def ortho(uid):
	"""Workbench flat silhouettes + projected polygons for the overlay."""
	clear(); obs = load(uid)
	yaw = json.loads((HERE / 'specs' / (uid + '.json')).read_text()).get('views', {}).get('pose_gun_yaw', 0)
	obs.get('Turret', obs['Gun']).rotation_euler.z = math.radians(yaw); bpy.context.view_layer.update()
	polys = {}
	for o in obs.values():
		if o.type != 'MESH' or o.name in ('Wreck', 'TeamMarker'):
			continue
		vv = [tuple(o.matrix_world @ v.co) for v in o.data.vertices]
		polys[o.name.split('.')[0]] = [[vv[k] for k in f.vertices] for f in o.data.polygons]
	(OUT / (uid + '_projection.json')).write_text(json.dumps(polys, separators=(',', ':')))


rv.setup_render(); S.cycles.max_bounces = 3
for uid in A.ids.split(','):
	if A.ortho:
		ortho(uid)
	if not A.skip_views:
		views(uid)
if A.lineup:
	lineup()
print('RENDER WAVE2 US DONE')
