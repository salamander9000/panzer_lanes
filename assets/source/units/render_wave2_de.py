"""Close-up renders of the German ADR 0063 wave units (task wave-models) + polygon projections for the drawing overlay.

    blender -b --factory-startup -P assets/source/units/render_wave2_de.py -- --glbs <dir> --out <dir> [--ids a,b] [--samples 12]

Per id: front34, rear34, side, top, wreck, pose_l / pose_r (traverse extremes of the data arc), <id>_projection.json
(world polygons of the live mesh without TeamMarker, for overlay_wave2_de.py). Model-only images (safe to publish);
the drawing overlays are made by overlay_wave2_de.py into scratch. Unbaked or baked glbs both load (Blender preview
material of the bake).
"""
import argparse,json,math,sys
from pathlib import Path
from types import SimpleNamespace
import bpy
from mathutils import Vector
HERE=Path(__file__).resolve().parent;ROOT=HERE.parents[2];sys.path[:0]=[str(HERE.parent/'tanks'),'/data/hotf/tools'];import render_views as rv
IDS=['kubelwagen','sdkfz251_17','sdkfz251_9','maultier_pzw42']
ARC={'kubelwagen':360,'sdkfz251_17':360,'sdkfz251_9':90,'maultier_pzw42':120}
p=argparse.ArgumentParser();p.add_argument('--glbs',type=Path,default=ROOT/'assets/models/units');p.add_argument('--out',type=Path,required=True);p.add_argument('--ids',default=','.join(IDS));p.add_argument('--samples',type=int,default=12)
A=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []);A.out.mkdir(parents=True,exist_ok=True)
rv.A=SimpleNamespace(device='CPU',samples=A.samples);rv.setup_render();S=bpy.context.scene;S.cycles.max_bounces=3

def clear():
 for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
def load(uid):
 old=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(A.glbs/(uid+'.glb')));obs={o.name.split('.')[0]:o for o in set(bpy.data.objects)-old}
 for o in obs.values():o.rotation_mode='XYZ'
 obs['Wreck'].hide_render=True;return obs
def shot(name,eye,target,span,w,h,ortho=True,kind='approval'):
 for o in list(bpy.data.objects):
  if o.type in ('LIGHT','CAMERA'):bpy.data.objects.remove(o,do_unlink=True)
 rv.world_light(kind,rv.key_azimuth(eye,rear=eye[1]<0));cam=rv.camera();cam.data.type='ORTHO' if ortho else 'PERSP';cam.data.ortho_scale=span;rv.look_at(cam,Vector(eye),Vector(target));rv.render(str(A.out/(name+'.png')),w,h)
for uid in [x for x in A.ids.split(',') if x]:
 clear();obs=load(uid);s=json.loads((HERE/'specs'/(uid+'.json')).read_text());L=s['footprint_m'][1];span=L*1.25;t=(0,0,.9)
 polys=[]
 for o in obs.values():
  if o.type!='MESH' or o.name in ('Wreck','TeamMarker'):continue
  vv=[tuple(round(c,4) for c in o.matrix_world@v.co) for v in o.data.vertices];polys.extend([[vv[k] for k in f.vertices] for f in o.data.polygons])
 (A.out/(uid+'_projection.json')).write_text(json.dumps(polys,separators=(',',':')))
 rv.ground()
 shot(uid+'_front34',(-L*1.6,L*1.45,L*1.05),t,span,800,520)
 shot(uid+'_rear34',(L*1.6,-L*1.45,L*1.05),t,span,800,520)
 shot(uid+'_side',(L*3,0,1.0),(0,0,1.0),span,800,360)
 shot(uid+'_top',(0,0,L*3),(0,0,0),span,640,640)
 pivot=obs.get('Turret',obs.get('Gun'));half=ARC[uid]/2;yaw=95 if half>=180 else half
 for nm,y in [('pose_l',yaw),('pose_r',-yaw)]:
  pivot.rotation_euler.z=math.radians(y);shot(uid+'_'+nm,(-L*1.6,L*1.45,L*1.05),t,span,560,360)
 pivot.rotation_euler.z=0
 for o in obs.values():o.hide_render=(o.type=='MESH' and o.name!='Wreck')
 obs['Wreck'].hide_render=False;shot(uid+'_wreck',(-L*1.6,L*1.45,L*1.05),(0,0,.5),span,560,360)
print('RENDER WAVE2 DE DONE')
