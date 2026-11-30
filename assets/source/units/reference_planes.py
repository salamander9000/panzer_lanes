"""Local-only reference setup. Run BEFORE modelling, then again after build with -- --overlay.
The explicit affine calibration is in each unit's spec; drawings must be in the local cache.
Writes scratch .blend files, never the shipping GLB. Orthographic audit projects the exported mesh.
"""
from pathlib import Path
import sys,json,bpy
from mathutils import Vector
HERE=Path(__file__).resolve().parent; ROOT=HERE.parents[2]
sys.path.insert(0,'/data/hotf/tools');import art_paths as ap
W=ap.work('panzer_lanes/wave_units'); C=ap.cache('wave_units')
for path in sorted((HERE/'specs').glob('*.json')):
 s=json.loads(path.read_text());uid=s['unit_id'];bpy.ops.wm.read_factory_settings(use_empty=True)
 polys=[]
 if '--overlay' in sys.argv:
  bpy.ops.import_scene.gltf(filepath=str(ROOT/'assets/models/units'/(uid+'.glb')))
  for o in bpy.context.scene.objects:
   if o.type!='MESH':continue
   if o.name=='Wreck':o.hide_viewport=True;continue
   if o.name=='TeamMarker':continue
   vv=[tuple(o.matrix_world@v.co) for v in o.data.vertices]
   polys.extend([[vv[k] for k in f.vertices] for f in o.data.polygons])
 if polys:(W/(uid+'_projection.json')).write_text(json.dumps(polys,separators=(',',':')))
 for view in ['top','side','front']:
  d=s['views'][view];ox,oy=d['origin_px'];sx,sy=d['px_per_m'];img=bpy.data.images.load(str(C/uid/(view+'.png')));w,h=img.size
  def pos(x,y):
   a=(ox-x)/sx;b=(oy-y)/sy
   return (b,a,-.01) if view=='top' else (1.6,a,b) if view=='side' else (a,-4,b)
  # bottom-left, bottom-right, top-right, top-left in image UV order.
  pts=[pos(x,y) for x,y in [(0,h),(w,h),(w,0),(0,0)]];mesh=bpy.data.meshes.new(view);mesh.from_pydata(pts,[],[(0,1,2,3)]);mesh.update();uv=mesh.uv_layers.new()
  for j,xy in enumerate([(0,0),(1,0),(1,1),(0,1)]):uv.data[j].uv=xy
  ob=bpy.data.objects.new('BP_'+view,mesh);bpy.context.collection.objects.link(ob);ob.hide_select=True;mat=bpy.data.materials.new(view);mat.use_nodes=True;t=mat.node_tree.nodes.new('ShaderNodeTexImage');t.image=img;bs=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED');mat.node_tree.links.new(t.outputs[0],bs.inputs['Base Color']);mesh.materials.append(mat)
 bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(W/(uid+'_planes.blend')))
