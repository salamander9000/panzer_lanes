"""Render exported units with the tank approval rig and a native-1440p game-camera lineup crop."""
from pathlib import Path
import sys,math,json
from types import SimpleNamespace
import bpy
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
HERE=Path(__file__).resolve().parent;ROOT=HERE.parents[2];sys.path[:0]=[str(HERE.parent/'tanks'),'/data/hotf/tools'];import art_paths as ap,render_views as rv
W=ap.work('panzer_lanes/wave_units/renders');S=bpy.context.scene
IDS=['sdkfz222','sdkfz251_1','sdkfz251_22','opel_blitz','m8_greyhound','m3_halftrack','t48_gmc','gmc_cckw'];rv.A=SimpleNamespace(device='CPU',samples=12);rv.setup_render();S.cycles.max_bounces=3

def clear():
 for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
def load(uid):
 old=set(bpy.data.objects);p=ROOT/'assets/models'/('units' if uid in IDS else 'tanks')/(uid+'.glb');bpy.ops.import_scene.gltf(filepath=str(p));objects={o.name.split('.')[0]:o for o in set(bpy.data.objects)-old};
 for o in objects.values():o.rotation_mode='XYZ'
 if 'Wreck' in objects:objects['Wreck'].hide_render=True
 return objects

def render(name,eye,target,span,w,h,kind='approval'):
 for o in list(bpy.data.objects):
  if o.type in ('LIGHT','CAMERA'):bpy.data.objects.remove(o,do_unlink=True)
 rv.world_light(kind,rv.key_azimuth(eye));cam=rv.camera();cam.data.type='ORTHO';cam.data.ortho_scale=span;rv.look_at(cam,Vector(eye),Vector(target));rv.render(str(W/(name+'.png')),w,h);return cam

only=next((x for x in sys.argv if x in IDS),None)
for uid in IDS:
 if only and uid!=only:continue
 clear();obs=load(uid);rv.ground();s=json.loads((HERE/'specs'/(uid+'.json')).read_text());span=s['footprint_m'][1]*1.15;target=(0,0,1.0)
 render(uid+'_front34',(-10,9,6.3),target,span,680,440)
 render(uid+'_side',(20,0,1.09),target,span,464,264)
 # rotate long axis in top view to horizontal, no severe cropping of wheels
 render(uid+'_top',(0,0,21),(0,0,0),span*1.03,430,430)
 for o in obs.values():o.hide_render=(o.type=='MESH' and o.name!='Wreck')
 render(uid+'_wreck',(-10,9,6.3),(0,0,.62),span,420,248)
 if 'Gun' in obs:
  for o in obs.values():o.hide_render=o.name=='Wreck'
  for nm,yaw,el in [('yawL_up',95 if 'Turret' in obs else 14,13),('yawR_down',-95 if 'Turret' in obs else -14,-5)]:
   node=obs.get('Turret',obs['Gun']);node.rotation_euler.z=math.radians(yaw);obs['Gun'].rotation_euler.x=math.radians(el);render(uid+'_'+nm,(-10,9,6.3),target,span,420,256)
# All ten in one actual perspective at default follow-camera settings; no model rescaling.
clear();coords={}; lineup=['pz4g',*IDS[:4],'m4_75',*IDS[4:]]
for j,uid in enumerate(lineup):
 obs=load(uid);root=next(o for o in obs.values() if o.parent is None);root.location=(((j%5)-2)*11,5 if j<5 else -5,0);root.rotation_euler.z=math.radians(115);coords[uid]=root.location.copy()
rv.ground();rv.world_light('ingame');cam=rv.camera();cfg=json.loads((ROOT/'data/view/camera.json').read_text())['follow'];rect=cfg['zoom_rects_m']['default'];pitch=math.radians(cfg['pitch_deg']);fov=math.radians(cfg['fov_deg']);dist=max(rect[1]/2*(math.sin(pitch)/math.tan(fov/2)+math.cos(pitch)),rect[0]/2/(2560/1440*math.tan(fov/2))+rect[1]/2*math.cos(pitch));focus=Vector((0,0,cfg['focus_height_m']));rv.look_at(cam,focus+Vector((0,-math.cos(pitch),math.sin(pitch)))*dist,focus);cam.data.type='PERSP';cam.data.sensor_fit='VERTICAL';cam.data.angle_y=fov
rv.render(str(W/'lineup.png'),2560,1440,((1280-540)/2560,(1280+540)/2560,(720-164)/1440,(720+164)/1440));S.render.use_border=False;coords={uid:world_to_camera_view(S,cam,p) for uid,p in coords.items()};(W/'labels.json').write_text(json.dumps({u:[round(p.x*2560-740),round((1-p.y)*1440-556)] for u,p in coords.items()}));print('RENDER SET COMPLETE')
