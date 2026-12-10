"""Drawing overlay of the German ADR 0063 wave units (scratch output only; the sheets are licence-unknown previews).

    python3 assets/source/units/overlay_wave2_de.py <projection dir> <out dir>

Reads <id>_projection.json (render_wave2_de.py: world polygons of the live mesh, TeamMarker and Wreck excluded) and the
spec's `views` block (sheet in /data/art/cache/wave_models/, per view crop, origin_px = ground / centre point,
px_per_m, front_right = the side or top view has the vehicle's front on the right). Draws the projected model
silhouette in red on the sheet crop (light-blue fill) and reports, per view, the distance from every silhouette-edge
pixel to the nearest dark drawing pixel (p50 / p95 cm): a rough art-scale check, the drawing lines include hatching
and parts the model leaves off.
"""
import json,sys
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFilter,ImageChops
HERE=Path(__file__).resolve().parent;C=Path('/data/art/cache/wave_models')
def cheb(dark,n=40):
 """Chessboard distance (px) to the nearest dark pixel, capped at n (numpy only)."""
 d=np.full((dark.height,dark.width),n,float);m=dark
 for i in range(n):
  d[(np.asarray(m)>0)&(d==n)]=i;m=m.filter(ImageFilter.MaxFilter(3))
 return d
src,out=Path(sys.argv[1]),Path(sys.argv[2]);out.mkdir(parents=True,exist_ok=True);report={}
for spec in sorted((HERE/'specs').glob('*.json')):
 s=json.loads(spec.read_text())
 if s.get('module')!='wave2_de' or not (src/(s['unit_id']+'_projection.json')).exists():continue
 uid=s['unit_id'];polys=json.loads((src/(uid+'_projection.json')).read_text());V=s['views'];sheet=Image.open(C/V['sheet']).convert('RGB');parts=[];report[uid]={}
 for view in ['side','top','front']:
  if view not in V:continue
  v=V[view];x0,y0,x1,y1=v['crop'];im=sheet.crop((x0,y0,x1,y1));ox,oy=v['origin_px'][0]-x0,v['origin_px'][1]-y0;k=v['px_per_m'];fr=1 if v.get('front_right') else -1
  def P(p):
   x,y,z=p
   if view=='side':return (ox+fr*y*k,oy-z*k)
   if view=='top':return (ox+fr*y*k,oy+fr*x*k)  # seen from above: front left -> vehicle right up
   return (ox-x*k,oy-z*k)  # front view: looking at the nose, vehicle right on the viewer's left
  mask=Image.new('L',im.size);d=ImageDraw.Draw(mask)
  for f in polys:d.polygon([P(p) for p in f],fill=255)
  edge=ImageChops.subtract(mask,mask.filter(ImageFilter.MinFilter(3)))
  dist=cheb(im.convert('L').point(lambda a:255 if a<110 else 0))
  e=np.asarray(edge)>0;dd=dist[e]/k*100 if e.any() else np.array([0.])
  report[uid][view]={'p50_cm':round(float(np.percentile(dd,50)),1),'p95_cm':round(float(np.percentile(dd,95)),1),'px_per_m':k}
  vis=im.copy();vis.paste(Image.new('RGB',im.size,'#88cbe1'),mask=mask.point(lambda a:int(a*.22)));vis.paste(Image.new('RGB',im.size,'#d01828'),mask=edge)
  vis=vis.resize((vis.width*2,vis.height*2),Image.LANCZOS);parts.append(vis)
 W=max(p.width for p in parts);H=sum(p.height for p in parts)+22*len(parts);sh=Image.new('RGB',(W,H),'white');d=ImageDraw.Draw(sh);y=0
 for p,view in zip(parts,[x for x in ['side','top','front'] if x in V]):
  r=report[uid][view];d.text((4,y+4),'%s %s  red = projected model silhouette  edge->drawing line p50 %.1f cm / p95 %.1f cm (art-scale preview sheet %s)'%(uid,view,r['p50_cm'],r['p95_cm'],V['sheet']),fill='black');sh.paste(p,(0,y+22));y+=p.height+22
 sh.save(out/(uid+'_overlay.png'))
(out/'overlay_report.json').write_text(json.dumps(report,indent=1));print(json.dumps(report))
