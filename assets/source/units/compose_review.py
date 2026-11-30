"""Compose submitted model-only JPGs and LOCAL-ONLY reference comparisons. No museum pixels enter git."""
from pathlib import Path
import sys,json,shutil
from PIL import Image,ImageDraw,ImageFont,ImageOps
HERE=Path(__file__).resolve().parent;ROOT=HERE.parents[2];sys.path.insert(0,'/data/hotf/tools');import art_paths as ap
W=ap.work('panzer_lanes/wave_units');R=W/'renders';C=ap.cache('wave_units');V=Path('/data/panzer_lanes/review/2026-11-30_wave_units');V.mkdir(parents=True,exist_ok=True)
IDS=['sdkfz222','sdkfz251_1','sdkfz251_22','opel_blitz','m8_greyhound','m3_halftrack','t48_gmc','gmc_cckw'];N=['Sd.Kfz. 222','Sd.Kfz. 251/1 D','Sd.Kfz. 251/22 D','Opel Blitz 3t','M8 Greyhound','M3A1 Half-track','T48 GMC','GMC CCKW-353'];names=dict(zip(IDS,N));names.update(pz4g='Pz IV G',m4_75='M4A1 (75)');roles=['Recon  /  20 mm','Carrier  /  MG','Gun carrier  /  PaK 40','Supply  /  4 × 2','Recon  /  37 mm','Carrier  /  .50 ring','Gun carrier  /  57 mm','Supply  /  6 × 6'];sites=['Kubinka Tank Museum','Collings Foundation','US Ordnance ETO Report 308 (1945)','Overloon · cargo bed uncovered','Military History Museum, Vienna','Swabian Farmers & Technology Museum','Patriot Museum, Kubinka','Planes of Fame · closed cab / uncovered'];K='#162521';FG='#eef0db';SUB='#a9b9a6';ACC='#dfb36f';sans='/usr/share/fonts/truetype/dejavu/DejaVuSans';
def text(im,xy,t,size=17,fill=FG,bold=False,anchor=None):ImageDraw.Draw(im).text(xy,t,font=ImageFont.truetype(sans+('-Bold' if bold else '')+'.ttf',size),fill=fill,anchor=anchor)
def header(w,h,n,title,sub):
 im=Image.new('RGB',(w,h),K);text(im,(24,12),'PANZER LANES   /   MODEL STUDIES     •     '+n,12,ACC,True);text(im,(22,32),title,29,FG,True);text(im,(24,71),sub,15,SUB);return im
def picture(uid,k):return Image.open(R/(uid+'_'+k+'.png')).convert('RGB')
def fit(im,xy,size,sheet):
 im=ImageOps.contain(im,size);sheet.paste(im,(int(xy[0]+(size[0]-im.width)/2),int(xy[1]+(size[1]-im.height)/2)))
for uid in IDS:
 out=ROOT/'design/models'/uid;out.mkdir(parents=True,exist_ok=True);picture(uid,'front34').save(out/'closeup_front34.jpg',quality=90,subsampling=0)
 hasgun=uid not in ['gmc_cckw','opel_blitz'];tiles=[('side','Broadside'),('top','Plan'),('wreck','Wreck')]+([('yawL_up','Traverse + / elevation +'),('yawR_down','Traverse − / elevation −')] if hasgun else []);sheet=header(1024,573 if hasgun else 330,'INSPECTION',names[uid],'Orthographic views and replacement wreck'+('  •  illustrative art poses, not simulation limits' if hasgun else ''))
 for j,(k,title) in enumerate(tiles):
  x=12+(j%3)*339;y=98+j//3*238;fit(picture(uid,k),(x,y),(326,196),sheet);text(sheet,(x+7,y+199),title,15)
 sheet.save(out/'inspection.jpg',quality=90,subsampling=0)
# Camera crop deliberately kept one rendered pixel to one evidence pixel.
pic=Image.open(R/'lineup.png');s=header(pic.width,452,'01   /   SCALE','Lane wave lineup','Default 55° follow camera  •  native crop from 2560 × 1440  •  unchanged tank at the left of each row');s.paste(pic,(0,99));
for uid,(x,y) in json.loads((R/'labels.json').read_text()).items():
 label=names[uid];text(s,(x,99+y+36),label,14,FG,True,'mt')
text(s,(20,431),'ROUND 2     /     Germany above  •  US below     /     Blender camera match; not an integrated game screenshot.',12,SUB);s.save(V/'01_lineup_with_tanks.png')
for k,group in enumerate([IDS[:4],IDS[4:]]):
 s=header(1200,974,'0'+str(k+2)+'   /   FORM',('Germany' if k==0 else 'United States')+'  ·  wave vehicles','Front three-quarter  /  tank approval sun and sky  /  framed for detail, not equal scale')
 for j,uid in enumerate(group):
  x=18+j%2*592;y=102+j//2*431;pic=picture(uid,'front34');pic.thumbnail((574,370));s.paste(pic,(x,y));text(s,(x+3,y+378),names[uid],21,FG,True);text(s,(x+3,y+405),roles[IDS.index(uid)],14,SUB)
 s.save(V/('02_germany_closeups.png' if k==0 else '03_allies_closeups.png'))
s=header(1570,1208,'04   /   IDENTIFICATION','Model against reference','Left: own geometry. Right: preserved vehicles. The 251/22 uses an exact wartime photo plus a museum PaK 40 inset.')
for j,uid in enumerate(IDS):
 x=18+(j//4)*780;y=103+j%4*274;pic=picture(uid,'front34');fit(pic,(x,y),(369,210),s);p=Image.open(C/(uid+'.jpg'));fit(p if j!=2 else Image.open(C/'eto308.png'),(x+380,y),(373,210),s)
 if j==2:
  q=ImageOps.contain(p,(99,77));s.paste(q,(x+754-q.width,y+209-q.height))
 text(s,(x+4,y+215),names[uid],19,FG,True);text(s,(x+381,y+217),sites[j],13,ACC,False);text(s,(x+4,y+244),roles[j],13,SUB)
s.save(V/'04_vs_photos.png')
# Optional before/after: source pixels are pasted directly (never enlarged).
# Read the R1 audit; do not overwrite it if this compositor is run again.
before=W/'round1/renders'
if (before/'lineup.png').exists():
 panel=Image.new('RGB',(630,396),'#192520');dr=ImageDraw.Draw(panel)
 dr.text((12,7),'Wave readability | 1:1 crops | straight-ahead guns, same camera and light',fill='white')
 for j,r in enumerate([before,R]):
  scene=Image.open(r/'lineup.png');coords=json.loads((r/'labels.json').read_text());y=34+j*180
  dr.text((8,y),'R1' if j==0 else 'R2',fill='#e6bf95')
  for row,group in enumerate([IDS[1:4],IDS[5:]]):
   for idx,uid in enumerate(group):
    x0,y0=coords[uid]
    panel.paste(scene.crop((x0-80,y0-55,x0+82,y0+23)),(38+idx*183,y-5+row*82))
 panel.save(V/'05_native_wave_comparison.png')
