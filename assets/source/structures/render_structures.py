"""Reproducible Cycles CPU evidence of exported GLBs, using tank approval lighting.
Run headless from any directory; intermediates outside git. Sheets: compose_review.py.
"""
import argparse
import json
import math
from pathlib import Path
import sys
from types import SimpleNamespace
import bpy
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

HERE=Path(__file__).resolve().parent
REPO=HERE.parents[2]
sys.path.insert(0,str(REPO/"assets/source/tanks"))
sys.path.insert(0,"/data/hotf/tools")
import art_paths as ap
import render_views as rv

IDS=["at_gun_bunker","pillbox","sandbag_wall","tank_traps"]
WORK=ap.work("panzer_lanes/structures")/"renders"
S=bpy.context.scene


def clear():
    for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)


def load(id, tank=False):
    old=set(bpy.data.objects)
    path=REPO/("assets/models/tanks" if tank else "assets/models/structures")/(id+".glb")
    bpy.ops.import_scene.gltf(filepath=str(path))
    obs=list(set(bpy.data.objects)-old)
    roots=[o for o in obs if o.parent is None]
    for o in obs:
        o.rotation_mode="XYZ"
        if o.name.split(".")[0]=="Wreck":o.hide_render=True
    return roots,obs


def render(path, eye, target, scale, w=640,h=440,kind="approval"):
    for o in [x for x in bpy.data.objects if x.type in ("LIGHT","CAMERA")]:bpy.data.objects.remove(o)
    rv.world_light(kind,rv.key_azimuth(eye))
    cam=rv.camera()
    cam.data.type="ORTHO";cam.data.ortho_scale=scale
    rv.look_at(cam,Vector(eye),Vector(target))
    rv.render(str(path),w,h)
    return cam


def main():
    WORK.mkdir(parents=True,exist_ok=True)
    rv.A=SimpleNamespace(samples=24,device="CPU");rv.setup_render()
    only_bunker="--only-bunker" in sys.argv
    for id in (["pillbox","sandbag_wall"] if "--only-fixes" in sys.argv else ["pillbox"] if "--only-pillbox" in sys.argv else ["at_gun_bunker"] if only_bunker else IDS):
        out=REPO/"design/models"/id;out.mkdir(parents=True,exist_ok=True)
        clear();roots,obs=load(id);rv.ground()
        size=10.4 if id=="at_gun_bunker" else 7.4 if id=="tank_traps" else 5.7
        target=(0,.1,.8 if id=="at_gun_bunker" else .5)
        render(WORK/(id+"_front34.png"),(-10,13,10),target,size,720,500)
        if id in ("pillbox","at_gun_bunker"):
            render(WORK/(id+"_rear34.png"),(10,-13,8),target,size,720,500)
        render(WORK/(id+"_side.png"),(20,0,1.1),(0,0,1),size,560,330)
        render(WORK/(id+"_top.png"),(0,0,25),(0,0,0),size,560,420)
        for o in obs:o.hide_render=o.name.split(".")[0]!="Wreck"
        render(WORK/(id+"_wreck.png"),(-10,13,10),target,size,560,380)
        if id=="at_gun_bunker":
            for o in obs:o.hide_render=o.name.split(".")[0]=="Wreck"
            gun=next(o for o in obs if o.name.split(".")[0]=="Gun")
            for name,yaw,el in [("left_up",25,12),("right_down",-25,-5)]:
                gun.rotation_euler=(math.radians(el),0,math.radians(yaw))
                render(WORK/(id+"_"+name+".png"),(-10,13,10),target,size,560,380)
    # Same world / scale / camera, tank imports are existing untouched shipped binaries.
    clear();labels=[]
    lineup=[("at_gun_bunker",(-8,5,0)),("pillbox",(0,5,0)),("sandbag_wall",(7,5,0)),
            ("tank_traps",(-8,-5,0)),("pz4g",(0,-5,0)),("m4_75",(7,-5,0))]
    for id,pos in lineup:
        roots,obs=load(id,id in ["pz4g","m4_75"])
        for root in roots:root.location+=Vector(pos)
        labels.append((id,pos))
    rv.ground()
    cam=render(WORK/"lineup.png",(-15,26,28),(0,0,.5),29,1600,1000)
    coords={}
    for id,pos in labels:
        p=world_to_camera_view(S,cam,Vector(pos))
        coords[id]=[p.x*1600,(1-p.y)*1000]
    (WORK/"labels.json").write_text(json.dumps(coords))
    # Native 1440p follow-camera crop: no upscaling. Default 130x88 m fitted rectangle,
    # distance computed from perspective corners just like game/view follow camera.
    clear()
    for id,pos in lineup:
        roots,obs=load(id,id in ["pz4g","m4_75"])
        for root in roots:root.location+=Vector(pos);root.rotation_euler.z=math.pi
    rv.ground();rv.world_light("ingame")
    cam=rv.camera();c=json.loads((REPO/"data/view/camera.json").read_text())["follow"]
    pitch=math.radians(c["pitch_deg"]);fov=math.radians(c["fov_deg"])
    # corner depths include camera's forward component: fit all rectangle corners
    rect=c["zoom_rects_m"]["default"];aspect=2560/1440
    distance=max(rect[1]/2*(math.sin(pitch)/math.tan(fov/2)+math.cos(pitch)),
                 rect[0]/2/(aspect*math.tan(fov/2))+rect[1]/2*math.cos(pitch))
    focus=Vector((0,0,c["focus_height_m"]))
    rv.look_at(cam,focus+Vector((0,-math.cos(pitch),math.sin(pitch)))*distance,focus)
    cam.data.type="PERSP";cam.data.sensor_fit="VERTICAL";cam.data.angle_y=fov
    rv.render(str(WORK/"native.png"),2560,1440,((1280-650)/2560,(1280+650)/2560,(720-320)/1440,(720+320)/1440))
    (WORK/"camera.json").write_text(json.dumps({"distance_m":distance,"pitch":55,"source_frame_px":[2560,1440],
         "crop_px":[1300,640],"upscaled":False,"rect_m":rect},indent=2))


if __name__=="__main__":main()
