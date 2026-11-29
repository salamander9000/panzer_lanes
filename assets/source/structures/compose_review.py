"""Pillow composition only. Reference pixels go ONLY into ignored /data/panzer_lanes/review.
Run with system python3 after render_structures.py. No third-party images in model folders.
"""
from pathlib import Path
import json
import sys
from PIL import Image, ImageDraw, ImageFont, ImageOps
sys.path.insert(0,"/data/hotf/tools")
import art_paths as ap

REPO=Path(__file__).resolve().parents[3]
WORK=ap.work("panzer_lanes/structures")
R=WORK/"renders"
REVIEW=Path("/data/panzer_lanes/review/2026-11-30_structures")
REF=ap.cache("structures")
IDS=["at_gun_bunker","pillbox","sandbag_wall","tank_traps"]
FONT=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",18)
SMALL=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",14)
BG=(30,34,36);WHITE=(236,232,218)


def page(w,h,title):
    im=Image.new("RGB",(w,h),BG);ImageDraw.Draw(im).text((18,12),title,font=FONT,fill=WHITE);return im


def fit(im,path,rect,label="",up=True):
    src=Image.open(path).convert("RGB")
    x,y,w,h=rect
    if up or src.width>w or src.height>h:src=ImageOps.contain(src,(w,h))
    im.paste(src,(x+(w-src.width)//2,y+(h-src.height)//2))
    if label:ImageDraw.Draw(im).text((x+8,y+5),label,font=SMALL,fill=WHITE,stroke_width=2,stroke_fill=BG)


def main():
    REVIEW.mkdir(parents=True,exist_ok=True)
    line=page(1600,1050,"First world structures | intact, same scale and tank approval light | pending David")
    line.paste(Image.open(R/"lineup.png"),(0,44))
    d=ImageDraw.Draw(line)
    for id,(x,y) in json.loads((R/"labels.json").read_text()).items():
        d.text((int(x)-50,int(y)+64),id,font=FONT,fill=WHITE,stroke_width=2,stroke_fill=BG)
    line.save(REVIEW/"01_lineup_with_tanks.png")
    close=page(1440,1080,"Structure close-ups | exported GLBs | Cycles / AgX / shared tank approval light")
    for i,id in enumerate(IDS):
        fit(close,R/(id+"_front34.png"),((i%2)*720,45+(i//2)*510,720,500),id)
    close.save(REVIEW/"02_closeups.png")
    refs=page(1800,1280,"Proportion references ONLY | not replicas | all photos/drawings outside git")
    for i,id in enumerate(IDS):
        y=48+i*300
        fit(refs,R/(id+"_front34.png"),(0,y,650,290),id)
        if i==0:
            fit(refs,REF/"bunker_photo.jpg",(650,y,600,290),"R667 Ruquet | DennisPeeters / public domain")
            fit(refs,REF/"regelbau667_plan.png",(1250,y,530,290),"667 plan | Bunkerinfo / unknown, check")
        elif i==1:
            fit(refs,REF/"pillbox_plan.png",(650,y,600,290),"FW3/22 section | hexagon + five ports")
            ImageDraw.Draw(refs).multiline_text((1270,y+70),"Wall length ~1.8 m (published).\nModel roof 3.8 x 3.34 m.\nGeneric bulletproof type, not Tobruk.\nPhoto download unavailable in first pass.",font=SMALL,fill=WHITE,spacing=12)
        elif i==2:
            fit(refs,REF/"sandbag_plan.jpg",(650,y,600,290),"US War Department FM5-15 (1944), fig11")
            fit(refs,REF/"pak40_photo.jpg",(1250,y,530,290),"Wartime gun emplacement context | Bundesarchiv")
        else:
            fit(refs,REF/"hedgehog_photo.jpg",(650,y,600,290),"Czech angle-iron hedgehog | photo, proportions only")
            ImageDraw.Draw(refs).multiline_text((1270,y+70),"3 orthogonal angle irons, 2.1 m long.\nModel leg 0.18 m vs nominal0.14 m.\nThree obstacles per buildable group.\nNo downloaded or traced meshes.",font=SMALL,fill=WHITE,spacing=12)
    refs.save(REVIEW/"03_vs_references.png")
    native=page(1340,750,"Native default camera | 2560x1440 source, 1300x640 crop | NOT enlarged")
    fit(native,R/"native.png",(20,48,1300,640),up=False)
    ImageDraw.Draw(native).text((20,708),"Pitch55, FOV40, fitted 130x88 m rectangle; game light. No Godot structure integration yet.",font=SMALL,fill=WHITE)
    native.save(REVIEW/"04_native_default_camera.png")
    checks=page(1600,1100,"Technical views | side / top / wreck | front is Godot -Z")
    for i,id in enumerate(IDS):
        y=45+i*260
        fit(checks,R/(id+"_side.png"),(0,y,520,250),id+" side")
        fit(checks,R/(id+"_top.png"),(530,y,520,250),"top")
        fit(checks,R/(id+"_wreck.png"),(1060,y,520,250),"wreck only")
    checks.save(REVIEW/"05_side_top_wreck.png")
    poses=page(1120,430,"AT bunker | +25 traverse / +12 elevation; -25 traverse / -5 elevation")
    fit(poses,R/"at_gun_bunker_left_up.png",(0,45,560,380))
    fit(poses,R/"at_gun_bunker_right_down.png",(560,45,560,380))
    poses.save(REVIEW/"06_gun_extremes.png")
    rear=page(1440,560,"Rear access | pillbox doorway cut through lower shell to ground | final fix round")
    fit(rear,R/"pillbox_rear34.png",(0,45,720,500),"pillbox rear")
    fit(rear,R/"at_gun_bunker_rear34.png",(720,45,720,500),"AT bunker rear")
    rear.save(REVIEW/"07_rear_access.png")
    for id in IDS:
        out=REPO/"design/models"/id
        for view in ["front34","side","top","wreck"]:
            Image.open(R/(id+"_"+view+".png")).convert("RGB").save(out/("closeup_front34.jpg" if view=="front34" else view+".jpg"),quality=90)
        # One small model-only technical sheet for each folder, no refs.
        if id=="at_gun_bunker":poses.save(out/"gun_extremes.png")
        if id in ("pillbox","at_gun_bunker"):
            Image.open(R/(id+"_rear34.png")).convert("RGB").save(out/"closeup_rear34.jpg",quality=90)
    # Audit copy of the submitted first stage. Final fix round replaces review but never this folder.
    if "--audit-round1" in sys.argv:
        audit=WORK/"round1";audit.mkdir(exist_ok=True)
        import shutil
        for p in REVIEW.glob("*.png"):shutil.copy2(p,audit/p.name)


if __name__=="__main__":main()
