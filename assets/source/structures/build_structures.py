"""Own deterministic structure builder. Shared tank geometry / bevel / edge palette / export API.

blender -b --factory-startup -P assets/source/structures/build_structures.py -- [--out DIRECTORY]
Never calls tank main(), never writes tank source or textures. +Y forward in Blender = Godot -Z.
"""
import argparse
import copy
import json
import math
from pathlib import Path
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
sys.path.insert(0, str(REPO / "assets/source/tanks"))
sys.path.insert(0, "/data/hotf/tools")
import art_paths as ap
import build_tank as bt
from export_clean import foreign_props_stripped  # noqa: E402
import build_m4_75 as deterministic

WORK = ap.work("panzer_lanes/structures")
SPECS = json.loads((HERE / "specs/structures.json").read_text())
IDS = [k for k in SPECS if not k.startswith("_")]


def bevel(self, faces, w, segs=1, angle=30):
    bmesh.ops.recalc_face_normals(self.bm, faces=list(faces))
    self.bm.normal_update()  # shared base's primitive boxes otherwise miss bevels
    return deterministic.bevel_sorted(self, faces, w, segs, angle)


bt.Node.bevel = bevel


def box(n, c, s, paint="concrete", b=.035, m=None):
    concrete=paint in ("concrete","concrete_dark")
    faces=n.box(c, s, paint, m=m, bevel=min(b,.006) if concrete else b)
    if concrete:
        # Construction joins must not receive the tank's bright worn-metal edge line.
        for f in faces:f[n.edge_layer()]=0
    return faces


def mute_join(n, faces, predicate):
    for f in faces:
        if f.is_valid and predicate(f.calc_center_median()):
            f[n.edge_layer()]=0


def segment(n, a, b, width, thick, paint="wood_dark", bevel_w=.018):
    d = Vector(b)-Vector(a)
    return box(n, (0, 0, d.length/2), (width, thick, d.length), paint, bevel_w, bt.axis_frame(a, d))


def bag(n, x, y, z, size, i=0, yaw=0, burnt=False):
    # broad octagonal pillow outline, flattened end faces; not spheres or rigid bricks
    sx, sy, sz = size
    if not burnt:
        # Width/depth only: fixed course heights and bases avoid grounding/support gaps.
        sx*=1+(((i*17)%11)-5)*.008
        sy*=1+(((i*13)%11)-5)*.008
        yaw+=(((i*7)%9)-4)*.004
    poly = [(-.39*sx,-.5*sy),(.39*sx,-.5*sy),(.5*sx,-.29*sy),(.5*sx,.29*sy),
            (.39*sx,.5*sy),(-.39*sx,.5*sy),(-.5*sx,.29*sy),(-.5*sx,-.29*sy)]
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw,4,"Z")
    paints = ["sandbag", "sandbag", "sandbag", "olive_drab_worn"]
    p = (["rubber","steel_dark","sandbag","sandbag","olive_drab_worn","rubber"][i%6]
         if burnt else paints[i % 4])
    rings = [([(a*.83,b*.83) for a,b in poly],0),
             (poly,sz*.32),(poly,sz*.65),
             ([(a*.84,b*.84) for a,b in poly],sz)]
    n.loft(rings,m,p,p,p)


def casemate(body, gun, s):
    w,d = s["footprint_m"]
    # compact 667-derived fighting room, thick rear and side shell; no fake painted-on slot
    box(body,(0,-.6,.12),(3.64,4.5,.24),"concrete_dark",.06)
    box(body,(-2.52,-.32,.905),(1.36,4.2,1.81),b=.06)
    box(body,(2.52,-.32,.905),(1.36,4.2,1.81),b=.06)
    # rear door is real opening, recessed steel door sits just behind it
    box(body,(-1.9,-2.91,.905),(2.6,.98,1.81),b=.07)
    box(body,(1.55,-2.91,.905),(3.3,.98,1.81),b=.07)
    box(body,(-.48,-2.97,.91),(.91,.09,1.74),"steel_dark",.025)
    box(body,(-.48,-3.03,.88),(.045,.025,1.4),"metal_worn",.008)
    box(body,(-.13,-3.04,.95),(.13,.05,.045),"metal_worn",.008)
    # wide splayed embrasure front cheeks; front lowest sill stays visible from above
    box(body,(0,2.78,.39),(3.7,1.24,.78),b=.08)
    for sign in [-1,1]:
        poly=[(sign*1.23,1.78),(sign*1.82,3.4),(sign*3.18,3.4),(sign*3.18,1.78)]
        if sign>0: poly.reverse()
        f=body.loft([(poly,0),(poly,1.81)],paints="concrete",cap0="concrete",cap1="concrete")
        body.bevel(f,.045)
    # roof stops over the slit, instead of covering the whole barrel in the game view
    poly=[(-3.2,-3.4),(3.2,-3.4),(3.2,3.4),(1.82,3.4),(1.32,2.18),
          (-1.32,2.18),(-1.82,3.4),(-3.2,3.4)]
    f=body.loft([(poly,1.81),(poly,2.65)],paints="concrete",cap0="concrete_dark",cap1="concrete")
    f=body.bevel(f,.075)
    mute_join(body,f,lambda c:c.z<1.9)
    # understated shuttering lines / roof ventilation and spare timber at rear
    box(body,(1.94,-1.95,2.69),(.5,.52,.08),"concrete_dark",.02)
    for x in [1.8,1.94,2.08]:
        box(body,(x,-1.95,2.735),(.055,.36,.018),"grille",.0)
    for z in [.60,1.10,1.58]:
        for sign in [-1,1]:
            box(body,(sign*3.201,-.32,z),(.007,4.02,.012),"concrete_dark",0)
    for i in range(4):
        box(body,(-1.28+i*.22,-1.91,.28),(.19,1.4,.16),"wood_dark",.018)
    # pedestal below pivot (fixed Body); elevating Gun has cylinder jacket, breech and bore
    body.cyl((0,1.81,.22),(0,1.81,1.14),.23,12,"steel_dark")
    box(gun,(0,-.35,0),(.37,.72,.34),"dunkelgelb",.045)
    gun.cyl((0,-.13,0),(0,.65,0),.16,16,"dunkelgelb")
    gun.cyl((0,.55,0),(0,s["gun_length_m"],0),.082,16,"dunkelgelb",False,r1=.064)
    # thick lip and recessed open bore, not black decal on a closed tube
    gun.lathe([(.064,2.56),(.073,2.59),(.073,2.65),(.037,2.65),(.037,2.51)],
              bt.axis_frame((0,0,0),(0,1,0)),16,"steel_dark","steel_dark","grille")
    gun.cyl((-.12,-.15,.17),(-.12,.67,.17),.055,10,"steel_dark")


def pillbox(body, s):
    r=s["radius_m"]-.06
    poly=[(r*math.cos(i*math.pi/3),r*math.sin(i*math.pi/3)) for i in range(6)]
    # Rear access is cut through the LOWER solid too: a ground-level 0.82m channel.
    ry=poly[4][1]
    lower=poly[:5]+[(-.41,ry),(-.41,ry+.88),(.41,ry+.88),(.41,ry)]+poly[5:]
    f=body.loft([(lower,0),(lower,.92)],paints="concrete",cap0="concrete_dark",cap1="concrete")
    f=body.bevel(f,.025)
    mute_join(body,f,lambda c:c.z>.85)
    for i in range(6):
        a=Vector((*poly[i],0));b=Vector((*poly[(i+1)%6],0))
        mid=(a+b)/2; t=(b-a).normalized(); inward=Vector((-t.y,t.x,0))
        m=bt.frame(mid+inward*.18,t,inward,(0,0,1))
        if i==4:  # rear low access doorway
            for sign in [-1,1]:
                box(body,(sign*.66,0,1.17),(.50,.36,.50),b=.025,m=m)
            box(body,(0,.66,.67),(.80,.06,1.34),"grille",.005,m=m)
        else:
            for sign in [-1,1]:
                box(body,(sign*.66,0,1.17),(.50,.36,.50),b=.025,m=m)
            box(body,(0,.10,1.16),(.75,.08,.35),"grille",.008,m=m)
            box(body,(0,.10,.96),(.84,.36,.10),"concrete_dark",.02,m=m)
        box(body,(0,0,1.57),(1.84,.36,.30),b=.025,m=m)
    roof=[(x*1.033,y*1.033) for x,y in poly]
    f=body.loft([(roof,1.7),(roof,1.93)],paints="concrete",cap0="concrete_dark",cap1="concrete")
    f=body.bevel(f,.045)
    mute_join(body,f,lambda c:c.z<1.75)


def sandbags(body,s):
    sx,sy,sz=s["bag_m"]
    for row in range(s["rows"]):
        z=row*sz
        # slight battered wall: courses move towards centre as height increases
        if row%2:
            for i in range(15):
                bag(body,(i-7)*.27,0,z,(.52,.26,sz),i+row,math.pi/2)
        else:
            for j in range(2):
                for i in range(s["columns"]):
                    bag(body,(i-3.5)*sx,(j-.5)*.27,z,(sx-.012,sy-.008,sz),i+j+row)


def hedgehog(body,centre,s,yaw=0,fallen=False):
    L=s["bar_length_m"];a=s["angle_leg_m"];t=s["steel_thickness_m"]
    centre=Vector(centre)
    rot=Matrix.Rotation(yaw,4,"Z")
    dirs=[Vector((1,0,1)).normalized(),Vector((-1,0,1)).normalized(),Vector((0,1,0))]
    for k,d in enumerate(dirs):
        m=Matrix.Translation(centre)@rot@bt.axis_frame((0,0,0),d)
        p="steel_dark" if not fallen else "rubber"
        box(body,(-a/2+t/2,0,0),(t,a,L),p,.008,m)
        box(body,(0,-a/2+t/2,0),(a,t,L),p,.008,m)
    box(body,centre,(.31,.27,.30),"track_steel",.02)
    # large gusset plate and four bolt heads, readable shape not rivet noise
    for sign in [-1,1]:
        box(body,(centre.x,centre.y+sign*.145,centre.z),(.36,.025,.3),"track_steel",.01)
        for x in [-.1,.1]:
            body.cyl((centre.x+x,centre.y+sign*.158,centre.z-.07),
                     (centre.x+x,centre.y+sign*.181,centre.z-.07),.027,6,"metal_worn")


def wreck(n,s):
    w,d=s["footprint_m"]
    if s["kind"]=="bags":
        for i in range(24):
            x=-1.73+(i%8)*.49+(((i*17)%11)-5)*.026
            y=((i//8)-1)*.27+(((i*13)%9)-4)*.065
            yaw=(((i*19)%31)-15)*.047
            # Most sacks grounded; four upper sacks partly sink into supported pairs.
            z=.055+.009*(i%5) if i in (9,12,17,20) else 0
            # Different compressed heights avoid coplanar top faces on overlapping sacks.
            h=.10+.0035*(i%7)
            bag(n,x,y,z,(.50*(.94+(i%5)*.025),.28,h),i,yaw,True)
        return
    if s["kind"]=="hedgehogs":
        for i,x in enumerate(s["centres_x"]):
            # snapped low piles, recognisable steel not intact crosses merely recoloured
            for k in range(3):
                a=(x-.56+k*.2,-.58+k*.3,.03);b=(x+.49-k*.12,.47-k*.21,.17+k*.08)
                segment(n,a,b,.16,.07,"rubber",.008)
        return
    if s["kind"]=="hex":
        r=s["radius_m"]*.94
        outline=[]
        ring=[Vector((r*math.cos(i*math.pi/3),r*math.sin(i*math.pi/3))) for i in range(6)]
        for i,a in enumerate(ring):
            b=ring[(i+1)%6];outline.append(tuple(a))
            if i in (1,4):
                outline.extend([tuple(a.lerp(b,.36)),tuple(a.lerp(b,.50)*.78),tuple(a.lerp(b,.64))])
        remnants=[(tuple(ring[0]*.87),tuple(ring[1]*.87),.91),
                  (tuple(ring[1]*.87),tuple(ring[2]*.87),.63)]
    else:
        # Three clearly missing edge bites, rather than an intact rectangular tray.
        outline=[(-.46*w,-.44*d),(-.08*w,-.44*d),(-.02*w,-.31*d),(.07*w,-.43*d),
                 (.45*w,-.43*d),(.45*w,-.09*d),(.32*w,-.03*d),(.46*w,.08*d),
                 (.43*w,.43*d),(.09*w,.43*d),(.02*w,.31*d),(-.08*w,.44*d),
                 (-.44*w,.44*d),(-.44*w,.08*d),(-.32*w,.02*d),(-.45*w,-.07*d)]
        remnants=[((-2.65,-2.45),(-2.65,-.90),1.02),
                  ((-2.65,-2.45),(-1.20,-2.45),.74)]
    n.loft([(outline,0),(outline,.18)],paints="concrete_dark",cap0="concrete_dark",cap1="concrete_dark")
    for a,b,h in remnants:
        av=Vector((*a,0));bv=Vector((*b,0));along=(bv-av).normalized()
        normal=along.cross(Vector((0,0,1)))
        profile=[(0,.14),((bv-av).length,.14),((bv-av).length,h*.66),
                 ((bv-av).length*.70,h*.74),((bv-av).length*.49,h*.65),
                 ((bv-av).length*.28,h),(0,h*.93)]
        n.loft([(profile,-.16),(profile,.16)],bt.frame(av,along,(0,0,1),normal),
               "concrete_dark","concrete_dark","concrete")
    for i in range(12):
        x=((i*7)%11/10-.5)*w*.78;y=((i*3)%13/12-.5)*d*.77
        m=Matrix.Translation((x,y,.16))@Matrix.Rotation((i*29%90-45)*.025,4,"Z")
        # Five-sided chunks with skewed fractured crowns; no manufactured bevels.
        sx=.40+(i%3)*.14;sy=.30+(i%4)*.07;h=.20+(i%3)*.13
        ring=[(-sx,-sy),(.45*sx,-sy),(sx,-.25*sy),(.64*sx,sy),(-.78*sx,.65*sy)]
        pts=[m@Vector((xx,yy,0)) for xx,yy in ring]
        pts += [m@Vector((xx*.82+.05,yy*.87,h*(.65+((i+j)%4)*.13))) for j,(xx,yy) in enumerate(ring)]
        n.convex(pts,"rubber" if i%5==0 else ("concrete" if i%3==0 else "concrete_dark"))
    for i in range(4):
        segment(n,(-w*.3+i*.38,.3,.3),(-w*.2+i*.43,1.1,.65),.032,.032,"steel_dark",.004)
    if s["kind"]=="casemate":
        segment(n,(0,1.4,.45),(.36,3.4,.18),.14,.14,"rubber",.015)


def concrete_value_breakup(ob):
    """Shared low wall darkening/value breakup, not a new texture or per-asset colour."""
    me=ob.data;col=me.color_attributes.get("Col")
    if col is None:return
    for loop in me.loops:
        p=me.vertices[loop.vertex_index].co
        low=max(0.,min(1.,(1.6-p.z)/1.6))
        broad=.5+.5*math.sin(p.x*1.7+p.y*.8)*math.sin(p.y*1.3-p.x*.5)
        factor=1-low*(.08+.10*broad)
        c=col.data[loop.index].color
        col.data[loop.index].color=(c[0]*factor,c[1]*factor,c[2]*factor,c[3])


def build(asset_id,out):
    for o in list(bpy.data.objects): bpy.data.objects.remove(o,do_unlink=True)
    bt.PAINTS.clear()
    s=SPECS[asset_id]
    cfg=copy.deepcopy(json.loads((REPO/"assets/source/tanks/palette.json").read_text()))
    cfg["swatches"].update(json.loads((HERE/"palette_additions.json").read_text())["swatches"])
    pal=bt.Palette(cfg)
    img=bt.save_png(pal.image(),"structure_palette",str(WORK/"structure_palette.png"))
    mats={"tank_palette":bt.make_material("structure_palette",img,False)}
    nodes={k:bt.Node(k) for k in ["Body","TeamMarker","Wreck"]}
    body=nodes["Body"]
    if s["kind"]=="casemate":
        nodes["Gun"]=bt.Node("Gun")
        casemate(body,nodes["Gun"],s)
    elif s["kind"]=="hex": pillbox(body,s)
    elif s["kind"]=="bags": sandbags(body,s)
    else:
        for i,x in enumerate(s["centres_x"]):hedgehog(body,(x,0,.81),s,(i-1)*.12)
    marker=nodes["TeamMarker"]
    box(marker,s["marker"],(.62,.40,.028),"team_blue",.018)
    wreck(nodes["Wreck"],s)
    obs={}
    for k,n in nodes.items():
        deterministic.canonical_order(n.bm)
        obs[k]=bt.finalize(n,pal,{"base":"concrete"},"soft",mats)
        if s["kind"] in ("hex","casemate") and k in ("Body","Wreck"):
            concrete_value_breakup(obs[k])
    root=bpy.data.objects.new(asset_id,None);bpy.context.scene.collection.objects.link(root)
    for o in obs.values(): o.parent=root
    if "Gun" in obs:
        obs["Gun"].location=s["gun_pivot"]
        obs["Gun"]["traverse_deg"]=s["traverse_deg"]
        obs["Gun"]["elevation_deg"]=s["elevation_deg"]
        m=bpy.data.objects.new("Muzzle",None);bpy.context.scene.collection.objects.link(m)
        m.parent=obs["Gun"];m.location=(0,s["gun_length_m"],0)
    extras={"structure_id":asset_id,"footprint_m":s["footprint_m"],"height_m":s["height_m"],
            "units":"metres","front_axis":"-Z","axis_front":"-Z","origin":"footprint_center_ground",
            "footprint_convention":"ground body X,Z; excludes barrel projection",
            "wreck_policy":"import_structures.gd hides Wreck; select live XOR wreck"}
    for k,v in extras.items():root[k]=v;obs["Body"][k]=v
    obs["Wreck"]["variant"]="wreck";obs["Wreck"]["default_visible"]=False
    obs["Wreck"].hide_render=True  # glTF ignores this: explicit importer is authoritative
    obs["TeamMarker"]["palette_entry"]="team_blue"
    dg=bpy.context.evaluated_depsgraph_get();counts={}
    for k,o in obs.items():
        ev=o.evaluated_get(dg);me=ev.to_mesh();me.calc_loop_triangles();counts[k]=len(me.loop_triangles);ev.to_mesh_clear()
    # Shared exporter API/options, no timestamps or nondeterministic generator content.
    opts=dict(filepath=str(out),export_format="GLB",export_apply=True,export_yup=True,
              export_extras=True,export_vertex_color="NAME",export_vertex_color_name="Col",
              export_all_vertex_colors=False,export_cameras=False,export_lights=False,
              export_animations=False,export_image_format="AUTO",export_materials="EXPORT")
    props=bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    with foreign_props_stripped():  # B327: no mcp-for-blender props in the glb
        bpy.ops.export_scene.gltf(**{k:v for k,v in opts.items() if k in props})
    return {"id":asset_id,"triangles":counts,"intact":sum(v for k,v in counts.items() if k!="Wreck"),
            "wreck":counts["Wreck"],"footprint_m":s["footprint_m"]}


if __name__=="__main__":
    argv=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    p=argparse.ArgumentParser();p.add_argument("--out",type=Path,default=REPO/"assets/models/structures")
    a=p.parse_args(argv);a.out.mkdir(parents=True,exist_ok=True)
    report=[build(i,a.out/(i+".glb")) for i in IDS]
    (WORK/"build_report.json").write_text(json.dumps(report,indent=2)+"\n")
    print("STRUCTURE_REPORT",json.dumps(report))
