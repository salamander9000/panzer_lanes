"""Project reimported GLB polygons onto the three calibrated blueprint planes. Scratch only."""
from pathlib import Path
import sys,json
from PIL import Image,ImageDraw,ImageFilter,ImageChops
HERE=Path(__file__).resolve().parent;sys.path.insert(0,'/data/hotf/tools');import art_paths as ap
W=ap.work('panzer_lanes/wave_units');C=ap.cache('wave_units');results=[]
for spec in sorted((HERE/'specs').glob('*.json')):
 s=json.loads(spec.read_text());uid=s['unit_id'];polys=json.loads((W/(uid+'_projection.json')).read_text());parts=[]
 for view in ['top','side','front']:
  im=Image.open(C/uid/(view+'.png')).convert('RGB');mask=Image.new('L',im.size);d=ImageDraw.Draw(mask);v=s['views'][view];ox,oy=v['origin_px'];sx,sy=v['px_per_m']
  for f in polys:
   pts=[(ox-sx*(y if view!='front' else x),oy-sy*(x if view=='top' else z)) for x,y,z in f];d.polygon(pts,fill=255)
  line=ImageChops.subtract(mask,mask.filter(ImageFilter.MinFilter(3)));im.paste(Image.new('RGB',im.size,'#88cbe1'),mask=mask.point(lambda x:x*.18));im.paste(Image.new('RGB',im.size,'#bd2937'),mask=line);im.thumbnail((360,200));parts.append(im)
 sheet=Image.new('RGB',(sum(p.width for p in parts)+8,max(p.height for p in parts)+24),'white');d=ImageDraw.Draw(sheet);d.text((3,3),uid+'   top / side / front :: red = projected GLB silhouette',fill='#222222');x=0
 for p in parts:sheet.paste(p,(x,24));x+=p.width+4
 sheet.save(W/(uid+'_overlay.png'));results.append(sheet)
for k in [0,1]:
 rr=results[k*4:k*4+4];sheet=Image.new('RGB',(max(im.width for im in rr),sum(im.height for im in rr)), '#e5e5e5');y=0
 for im in rr:sheet.paste(im,(0,y));y+=im.height
 sheet.save(W/('orthocheck%d.jpg'%k),quality=93)
