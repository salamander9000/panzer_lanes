"""Own deterministic wave miniatures. Blender +Y = game -Z. See README for dimensions and references."""
import argparse,importlib,json,math,sys
from pathlib import Path
import bpy,bmesh
from mathutils import Vector,Matrix
HERE=Path(__file__).resolve().parent;ROOT=HERE.parents[2]
sys.path[:0]=[str(HERE),str(HERE.parent/'tanks'),'/data/hotf/tools']
import art_paths as ap,build_tank as bt,build_pz4g as pz,build_m4_75 as det
W=ap.work('panzer_lanes/wave_units'); TEX=ROOT/'assets/textures/tanks'
def bevel(self,fs,w,segs=1,angle=30):
 if w:
  bmesh.ops.recalc_face_normals(self.bm,faces=list(fs));self.bm.normal_update()
 return det.bevel_sorted(self,fs,w,segs,angle)
bt.Node.bevel=bevel

def box(n,c,d,p='base',b=.015):return n.box(c,d,p,bevel=b)
def cyl(n,a,b,r,p='steel_dark',seg=12,r1=None):return n.cyl(a,b,r,seg,p,r1=r1)
def rod(n,a,b,r=.022,p='steel_dark'):return cyl(n,a,b,r,p,8)
def cube_segment(n,a,b,w,h,p):
 v=Vector(b)-Vector(a);n.box((0,0,v.length/2),(w,h,v.length),p,m=bt.axis_frame(a,v),bevel=.007)
def loft(n,rings,p='base',b=.016):return n.bevel(pz.loft3(n,rings,p),b)
def plate(n,pts,offset,p='base',b=.009):loft(n,[pts,[tuple(Vector(a)+Vector(offset)) for a in pts]],p,b)
def frame(n,x1,x2,y1,y2,z,h,p='base'):
 for x in [x1,x2]:box(n,(x,(y1+y2)/2,z),(.055,y2-y1,h),p,.009)
 for y in [y1,y2]:box(n,((x1+x2)/2,y,z),(x2-x1,.055,h),p,.009)
def hood(n,sections,paint='base'):
 rings=[]
 for y,b,z,m,h,t,roof in sections:rings.append([(-b,y,z),(b,y,z),(m,y,h),(t,y,roof),(-t,y,roof),(-m,y,h)])
 loft(n,rings,paint)
def wheel(n,x,y,z,r,width,p='base_plain',heavy=True):
 sign=1 if x>0 else -1;m=bt.axis_frame((x-sign*width/2,y,z),(sign,0,0));segs=16 if heavy else 12
 if not heavy:
  n.lathe([(r*.77,0),(r,width*.18),(r,width*.76),(r*.86,width),(r*.55,width-.009),(r*.30,width+.031),(r*.26,width+.050)],m,12,['rubber','rubber','rubber',p,p,'steel_dark'],p,'steel_dark',phase=0);return
 # rounded shoulder and deep-stepped wheel dish, same palette as tank wheels
 n.lathe([(r*.70,0),(r*.91,.008),(r,width*.19),(r,width*.77),(r*.91,width),(r*.66,width+.004),(r*.64,width-.012),(r*.54,width-.022),(r*.37,width+.003),(r*.24,width+.008),(r*.17,width+.055)],m,segs,['rubber','rubber','rubber','rubber','rubber','rubber_light',p,p,p,'steel_dark'],'steel_dark','steel_dark',phase=0)
 if heavy:
  for i in range(6):
   a=2*math.pi*i/6;yy=y+math.cos(a)*r*.44;zz=z+math.sin(a)*r*.44;xx=x+sign*(width/2-.014);cyl(n,(xx,yy,zz),(xx+sign*.012,yy,zz),.026,'steel_dark',6)
def wheelguards(n,s,x,y,r,width,p='base',long=0):
 # rolled fender over the exposed rubber, not a floating rectangular track plate
 a=[(y+(r+.09)*math.cos(t),(r+.09)*math.sin(t)+r) for t in [math.radians(v) for v in range(18,164,18)]]
 f=pz.strip_x(n,a,.045,x-width/2,x+width/2,p);n.bevel(f,.010)
def lamp(n,x,y,z):
 rod(n,(x,y,z-.16),(x,y,z),.026,'base_plain');cyl(n,(x,y-.08,z),(x,y+.065,z),.09,'base_plain',12,.099);cyl(n,(x,y+.064,z),(x,y+.078,z),.077,'metal_worn',12)
def marks(n,s,x,y,z,side=True):
 # stencil mounted on flat side of stowage or cargo board, plane normal outwards
 if side:
  xf=bt.frame((x,y,z),(0,1,0),(0,0,1),(1,0,0));si=1 if x>0 else -1
 else:xf=bt.frame((x,y,z),(1,0,0),(0,1,0),(0,0,1));si=1
 if s['unit_id'].startswith(('sd','opel')):
  for col,l,w,offset in [('white',.31,.095,0),('black',.265,.047,.003)]:
   n.box((0,0,offset*si),(w,l,.004),col,m=xf);n.box((0,0,(offset+.003)*si),(l,w,.004),col,m=xf)
 else:
  star=[((.245 if i%2==0 else .10)*math.sin(i*math.pi/5),(.245 if i%2==0 else .10)*math.cos(i*math.pi/5)) for i in range(10)]
  n.prism(star,.004*si,xf,'white','white')
def grill(n,x,y,z,w,d,axis='roof'):
 if axis=='roof':
  box(n,(x,y,z),(w,d,.024),'grille',.008)
  for i in range(7):box(n,(x,y-d*.42+i*d*.14,z+.019),(w*.94,.025,.020),'base_plain',.004)
 else:
  box(n,(x,y,z),(w,.03,d),'grille',.014)
  for i in range(9):box(n,(x-w*.44+i*w*.11,y+.021,z),(.025,.026,d*.91),'base_plain',0)
def shell(n,poly,z0,z1,scale=.94):
 poly=list(poly);rim=[(x*scale,y*scale,z1) for x,y in poly];lower=[(x,y,z0) for x,y in poly];inside=[(x*.91,y*.91,z1-.008) for x,y,_ in rim];floor=[(x*.87,y*.87,z0+.048) for x,y in poly]
 f=pz.loft3(n,[lower,rim,inside,floor],'base');n.bevel(f,.012)
 for face in f:
  if face.is_valid and face.calc_center_median().z<z0+.052:face.material_index=bt.pid('olive_drab_dark')
def cars(B,T,G,s):
 is222=s['kind']=='car222';hood(B,s['sections']);rx,ry,rz=s['ring'];tip=s['tip'];gx,gy,gz=s['gun'];
 for sign in [-1,1]:
  if is222:
   for y in s['axles']:wheelguards(B,s,sign*.82,y,.445,.35)
   plate(B,[(sign*.10,1.19,1.49),(sign*.38,1.19,1.49),(sign*.38,1.24,1.42),(sign*.10,1.24,1.42)],(0,.022,.017),'glass',0)
   box(B,(sign*.24,1.191,1.508),(.32,.086,.035),'base_plain',.007)
   box(T,(sign*.675,-.06,.15),(.055,.25,.07),'grille',.009)
   # sloped-sided external stowage and two clasp straps
   box(B,(sign*.83,-.15,.77),(.31,.83,.43),'base',.024)
   for y in [-.43,.13]:box(B,(sign*.985,y,.77),(.021,.04,.38),'base_plain',.005)
   marks(B,s,sign*.994,-.18,.77);lamp(B,sign*.74,1.97,1.05)
  else:
   # M8 plan: the outer corners terminate inside the full-width fender station.
   rings=[]
   for y,z,outer in s['front_fender_y_z_outer']:
    rings.append([(sign*.70,y,z),(sign*outer,y,z),(sign*outer,y,z-.055),(sign*.70,y,z-.055)])
   loft(B,rings,b=.014)
   box(B,(sign*.98,-1.27,1.16),(.55,1.94,.29),'base',.025);box(B,(sign*1.12,.48,.99),(.285,.98,.54),'base',.025);marks(B,s,sign*1.264,.45,.99);lamp(B,sign*.86,2.09,1.10)
   box(B,(sign*.42,1.44,1.47),(.37,.24,.08),'base_plain',.021)
   box(B,(sign*.42,1.55,1.49),(.26,.034,.036),'glass',.003)
  grill(B,sign*(.35 if is222 else .48),-1.61,1.404 if not is222 else 1.45,.50 if not is222 else .34,.62 if not is222 else .35)
 if not is222:
  box(B,(0,-2.39,.71),(.72,.22,.12),'steel_dark',.02)
  # two hooded front hatches, tow eyes, two-piece fender deck and tool handles
  for a in [-1,1]:
   q=[(a*.15,1.32,1.555),(a*.68,1.32,1.555),(a*.65,1.77,1.306),(a*.15,1.77,1.306)];plate(B,q,(0,.015,.011),'base_plain',.007)
   box(B,(a*.42,1.39,1.551),(.28,.103,.079),'olive_drab_dark',.012)
   box(B,(a*.42,1.445,1.553),(.21,.018,.035),'glass',.002)
   rod(B,(a*1.02,-1.18,1.33),(a*1.02,-2.04,1.33),.024,'wood');box(B,(a*1.02,-2.00,1.341),(.13,.20,.035),'steel_dark',.011)
   box(B,(a*.53,2.31,1.011),(.086,.13,.066),'base_plain',.011)
  box(T,(0,-.53,.22),(.71,.19,.21),'olive_drab_dark',.017)
 cyl(B,(rx,ry,rz-.075),(rx,ry,rz+.025),.65 if is222 else .74,'grille',24);shell(T,s['turret_poly'],0,.32 if is222 else .58,.89 if is222 else .91)
 if is222:
  # tent-like two-leaf wire grenade screen, open slit at front for the cannon
  for a in [-1,1]:
   lower=[(a*.56,.38,.316),(a*.61,-.27,.316),(a*.42,-.46,.316)];upper=[(a*.12,.32,.496),(a*.12,-.27,.496),(a*.12,-.44,.496)]
   for aa,bb in zip(lower,upper):rod(T,aa,bb,.012)
   for line in [upper,lower]:
    for aa,bb in zip(line,line[1:]):rod(T,aa,bb,.015)
   for i in range(1,11):
    t=i/11;y=.36-.76*t;outer=.59 if t<.8 else .59-(t-.8)*.75;rod(T,(a*outer,y,.32),(a*.12,y-.018,.491),.007,'steel_dark')
   for j in range(1,5):
    t=j/5;rod(T,(a*(.56*(1-t)+.12*t),.36,.32+t*.174),(a*(.43*(1-t)+.12*t),-.43,.32+t*.174),.007,'steel_dark')
 else:
  for a in [-1,1]:box(T,(a*.44,-.18,.18),(.25,.38,.09),'wood_dark',.019)
  box(T,(0,.54,.31),(.72,.28,.46),'base',.055)
 # gun mesh local trunnion, open bore
 L=tip-gy;box(G,(0,-.13,0),(.20,.45,.18),'steel_dark',.018);tube(G,L,.067 if is222 else .093,'base_plain');
 if is222:cyl(G,(.16,-.14,-.03),(.16,.60,-.03),.028,'steel_dark',10)
def tube(n,L,r,p,brake=False):
 m=bt.axis_frame((0,0,0),(0,1,0));prof=[(r*1.35,0),(r*1.35,.21),(r,.25),(r*.73,L-.15),(r*.79,L-.12),(r*.79,L),(r*.45,L),(r*.45,L-.085)]
 n.lathe(prof,m,16,[p,p,p,p,p,p,'grille'],p,'grille')
 if brake:
  for y in [L-.24,L-.12]:cyl(n,(0,y-.026,0),(0,y+.026,0),r*1.46,p,12)
  for side in [-1,1]:box(n,(side*r*.87,L-.155,0),(.038,.22,.062),p,.012)
def running(B,nodes,s):
 for a in [-1,1]:
  side='L' if a<0 else 'R';n=bt.Node('Wheels'+side);nodes[n.name]=n
  for j,y in enumerate(s['axles']):
   wheel(n,a*s['xc'],y,s['r'],s['r'],s['tyre']);cyl(B,(0,y,s['r']),(a*s['xc'],y,s['r']),.091,'steel_dark',10)
   if s['kind'] in ('blitz','cckw') and j:wheel(n,a*(s['xc']-.25),y,s['r'],s['r']*.98,.23,heavy=False)
  if 'road' in s:
   rr=s['road_r'];rz=rr+.057;x0,x1=s['track_x'];
   for j,y in enumerate(s['road']):wheel(n,a*(x1-.09-(.09*(j%2) if s['kind']=='ht251' else 0)),y,rz,rr,.13,heavy=False)
   ends=s['track_ends'];
   for y,z,r in ends:wheel(n,a*(x1-.10),y,z,r,.16,heavy=False)
   if s['kind']=='ht3':
    for y in [-.94,-1.76]:
     box(n,(a*.94,y,.44),(.15,.27,.29),'base_plain');cube_segment(n,(a*.94,y-.24,.23),(a*.94,y,.43),.065,.050,'base_plain');cube_segment(n,(a*.94,y+.24,.23),(a*.94,y,.43),.065,.05,'base_plain')
   (y1,z1,r1),(y2,z2,r2)=ends;rg={'sprocket':{'y':y1,'z':z1,'track_r':r1},'idler':{'y':y2,'z':z2,'r':r2},'return_rollers':{'yz':[],'r':.1},'road_wheels':{'y':s['road'],'r':rr,'z':rz},'track':{'link_pitch':.15,'thickness':.034,'points':40,'x':[x0,x1],'grouser':{'len':.068,'h':.018,'inset':.017,'skip_inner_cap':True},'horn':{'x':[]}}};pitch=pz.build_track(nodes,rg,a);s['_pitch']=pitch

def bay(B,s):
 de=s['kind']=='ht251';rows=s['bay'];front=rows[0][0];rear=rows[-1][0];floor_rear=rear+.54 if de else rear+.125;floor_front=front-.125
 box(B,(0,(floor_front+floor_rear)/2,.85),(1.53,floor_front-floor_rear,.25),'olive_drab_dark',.025)
 for a in [-1,1]:
  rings=[]
  for y,t,z,m,h in rows:
   # upper armour leans in, lower return slopes back in to floor (especially characteristic of 251)
   ybottom=y+(.54 if de and y==rear else 0);ytop=y-(.00 if de else 0);ymiddle=y+(.25 if de and y==rear else 0)
   rings.append([(a*t,ytop,z),(a*m,ymiddle,h),(a*(m-.22 if de else m),ybottom,.76),(a*(m-.29 if de else m-.06),ybottom,.76),(a*(m-.065),ymiddle,h),(a*(t-.065),ytop,z)])
  loft(B,rings);box(B,(a*.55,(front+rear)/2,1.045),(.34,front-rear-.67,.12),'wood_dark',0);box(B,(a*.70,(front+rear)/2,1.22),(.074,front-rear-.68,.25),'wood',0)
  if de:
   for y in [-.02,-.91,-2.0]:
    box(B,(a*.90,y,1.04),(.28,.77,.29),'base',.026);box(B,(a*1.045,y+.17,1.11),(.016,.055,.09),'steel_dark',0)
   marks(B,s,a*1.046,-.91,1.05)
  else:
   box(B,(a*.953,-1.06,1.16),(.045,3.44,.052),'base_plain',.008);marks(B,s,a*.947,-1.03,1.54)
 for a in [-1,1]:
  t=rows[-1][1];z=rows[-1][2];pts=[(a*.012,rear,z),(a*t,rear,z),(a*(t+.04),rear+(.52 if de else 0),.78),(a*.012,rear+(.52 if de else 0),.78)];plate(B,pts,(0,.064,0));box(B,(a*.32,rear+.015,z-.16),(.16,.075,.037),'steel_dark',0)
 for a in [-1,1]:box(B,(a*.40,.29,1.09),(.40,.43,.13),'wood_dark',0);box(B,(a*.40,.10,1.28),(.4,.084,.38),'wood_dark',0)
def shield(n,z,w,h,at=True):
 for a in [-1,1]:
  pts=[(a*.105,.13,z-.22),(a*w,.02,z-.21),(a*w,-.24,z+h*.68),(a*(w-.18),-.26,z+h),(a*.09,-.18,z+h*.90)];plate(n,pts,(0,-.04,0),'base',.012)
def halftrack(B,G,s,weapon=True):
 de=s['kind']=='ht251';at=s['unit_id'] in ['sdkfz251_22','t48_gmc'];hood(B,s['sections'],'base_plain' if de else 'base');bay(B,s)
 for a in [-1,1]:
  wheelguards(B,s,a*s['xc'],s['axles'][0],s['r'],.36,'base_plain' if de else 'base');lamp(B,a*.74,2.30 if de else 2.02,1.17 if de else 1.31)
  if de:
   box(B,(a*.39,.782,1.565),(.32,.105,.098),'base_plain',.012);box(B,(a*.39,.838,1.557),(.24,.024,.032),'glass',.002)
  else:
   # cab side with actual cut-down door and triangular windshield stanchion
   plate(B,[(a*.92,.70,1.90),(a*.82,1.06,1.47),(a*.84,1.06,1.0),(a*.92,-.03,1.0),(a*.92,-.03,1.90)],(-a*.065,0,0));box(B,(a*.90,.32,.84),(.38,.83,.085),'base_plain');box(B,(a*.922,.41,1.36),(.036,.16,.034),'steel_dark',.006)
 if de:
  for a in [-1,1]:
   # Forward-looking shutters sit ON the short steep cab face, not on the bonnet.
   plate(B,[(a*.17,.648,1.65),(a*.57,.648,1.65),(a*.57,.755,1.54),(a*.17,.755,1.54)],(0,.023,.008),'grille',0)
   box(B,(a*.37,.70,1.634),(.45,.12,.038),'base_plain',.009)
   plate(B,[(a*.10,2.11,1.303),(a*.43,2.11,1.303),(a*.49,1.44,1.438),(a*.10,1.44,1.438)],(0,0,.015),'base_plain',.006)
  box(B,(0,2.86,.66),(.55,.078,.072),'steel_dark',.007)
  box(B,(0,.42,1.647),(1.38,.42,.045),'base_plain',.012)
 else:
  box(B,(0,2.304,1.00),(1.04,.045,.55),'grille',.014)
  for j in range(5): B.box((0,2.345,.795+j*.106),(.94,.07,.069),'base_plain',m=None,bevel=.006)
  for a in [-1,1]:cube_segment(B,(a*.55,2.28,.63),(a*.55,2.97,.64),.105,.13,'base_plain')
  box(B,(0,2.99,.59),(1.80,.20,.15),'base_plain',.02);cyl(B,(-.53,2.84,.78),(.53,2.84,.78),.17,'steel_dark',16)
  # two vision slots, split folding armoured windscreen
  plate(B,[(-.82,.75,1.88),(.82,.75,1.88),(.81,1.04,1.44),(-.81,1.04,1.44)],(0,-.05,0));
  for a in [-1,1]:box(B,(a*.41,.886,1.70),(.49,.09,.065),'grille',.007)
  box(B,(0,-2.99,.78),(1.63,.20,.09),'base_plain')
 if not weapon:return  # chassis only (wave2 modules add their own weapon)
 gx,gy,gz=s['gun'];L=s['tip']-gy
 if at:
  cyl(B,(gx,gy,1.0),(gx,gy,gz-.12),.18,'base_plain',12)
  box(G,(0,-.33,-.035),(.32,.78,.28),'steel_dark',.034)
  tube(G,L,.091 if de else .073,'olivgruen' if de else 'olive_drab_worn',brake=de)
  if de:
   shield(G,0,.69,.32);box(G,(0,-.177,.24),(.37,.055,.09),'base_plain',.009)
  else:
   # Sheet 75675: broad rear wing tips, narrower forward face. Three-sided shell,
   # visible from above; not a rectangular mantlet stretched horizontally.
   for a in [-1,1]:
    rings=[]
    for x,y,low,high in s['shield_sections_local']:
     rings.append([(a*x,y,low),(a*x,y,high),(a*x,y-.070,high-.016),(a*x,y-.06,low)])
    loft(G,rings,'olive_drab_worn',.012)
   box(G,(0,.175,.147),(.28,.07,.084),'olive_drab_worn',.009)
  cyl(G,(0,-.35,-.14),(0,.71,-.14),.083,'base_plain',12)
 else:
  if not de:
   # M49 pulpit: actual OPEN hoop to the right of centre, three uprights into fighting bay
   cx,cy=.42,.10;R=.52;z=2.37
   for i in range(3):
    a=i*math.tau/3;xx=cx+math.cos(a)*R;yy=cy+math.sin(a)*R;rod(B,(xx,yy,1.04),(xx,yy,z),.039,'base_plain')
   # Continuous low-poly hoop, not 20 separate closed cylinders.
   B.lathe([(R-.035,z-.032),(R+.035,z-.032),(R+.035,z+.032),(R-.035,z+.032),(R-.035,z-.032)],Matrix.Translation((cx,cy,0)),20,'base_plain')
   cube_segment(B,(gx,cy+R,z),(gx,gy,gz-.085),.078,.082,'base_plain');box(G,(-.14,-.087,-.023),(.13,.23,.17),'olive_drab_dark',.009)
  else:
   rod(B,(0,gy,1.05),(0,gy,gz-.04),.05,'steel_dark');shield(G,0,.34,.14)
  box(G,(0,-.17,0),(.105,.39,.113),'steel_dark',.013);tube(G,L,.040 if not de else .031,'steel_dark');box(G,(0,-.40,-.038),(.078,.15,.095),'wood_dark',.012)
def trucks(B,s):
 de=s['kind']=='blitz';rear,front,w,z,roof=s['bed'];back,nose,cw,cz=s['cab'];hback,hnose,hw,hz=s['hood'];d=s['footprint_m'][1];canvas='olive_drab_worn' if not de else 'british_green';
 for a in [-1,1]:
  box(B,(a*.48,0,.69),(.13,d-.28,.21),'steel_dark');wheelguards(B,s,a*s['xc'],s['axles'][0],s['r'],.36)
  box(B,(a*.91,(back+nose)/2,.83),(.34,nose-back+.18,.10),'base_plain');lamp(B,a*.80,hnose-.19,1.24 if de else 1.39)
  for j in range(3):box(B,(a*(w-.018),(front+rear)/2,z+.11+j*.118),(.055,front-rear,.11),'base_plain' if de else 'olive_drab',.007)
  for j in range(5):box(B,(a*w,rear+.10+(front-rear-.2)*j/4,z+.18),(.039,.072,.40),'base_plain',0)
  marks(B,s,a*(w+.009),front-.53,z+.21)
 box(B,(0,(rear+front)/2,z-.04),(w*2,front-rear,.14),'wood_dark',.015)
 for y in [front-.04,rear+.04]:box(B,(0,y,z+.19),(w*2,.065,.39),'base',.016)
 # canvas under tension across bows. Octagonal crown, alternate bow and slack stations;
 # hanging rear flap over a dark open slit. NO paint-edge tag on cloth.
 rows=[];N=6 if de else 8
 for j in range(N+1):
  y=rear+.045+(front-rear-.09)*j/N;sag=(j%2)*(.105 if de else .085);ww=w-.04-sag*.44
  drop=.38 if de else .27
  prof=[(-ww,z+.33-sag),(-ww*.985,roof-drop-sag),(-ww*.87,roof-.11-sag),(-ww*.59,roof-.033-sag),(0,roof-sag),(ww*.59,roof-.033-sag),(ww*.87,roof-.11-sag),(ww*.985,roof-drop-sag),(ww,z+.33-sag)]
  rows.append([(x,y,h) for x,h in prof]);
  if j%2==0:
   for a in [-1,1]:rod(B,(a*ww*.997,y,z+.49),(a*(w-.004),y+.048,z+.23),.014,'wood_dark')
 # full tarp wrap, with a shortened black recess at back rather than a squared-off block
 for a,b in zip(rows,rows[1:]):
  for j in range(8):plate(B,[a[j],a[j+1],b[j+1],b[j]],(0,0,-.009),canvas,0)
 for row,yy in [(rows[0],rear+.06),(rows[-1],front-.06)]:
  pp=[(x,yy,h) for x,_,h in row[1:-1]];pp.extend([(w*.975,yy,z+.53),(-w*.975,yy,z+.46)]);plate(B,pp,(0,.014,0),canvas,0)
 # cab: glazing is recessed within real frame, deeply inset side windows
 if de:
  rings=[]
  for y,wide,crown in s['bonnet_sections']:
   rings.append([(x*wide,y,h) for x,h in [(-.84,.94),(.84,.94),(1.,1.24),(.965,crown-.154),(.87,crown-.069),(.62,crown-.022),(.22,crown),(-.22,crown),(-.62,crown-.022),(-.87,crown-.069),(-.965,crown-.154),(-1.,1.24)]])
  loft(B,rings,'base_plain',.013)
 else:
  hood(B,[[hnose,hw*.82,.90,hw,.99,hw*.70,hz-.18],[hnose-.13,hw*.92,.90,hw*1.06,1.16,hw*.84,hz-.12],[hback,hw,1.01,hw*1.18,1.23,hw*1.08,hz]])
 grill(B,0,hnose+.015,(hz+.83)/2-.03,hw*1.34,hz-.99,'front')
 if not de:
  # bumper-mounted winch and flanges behind grille guard.
  for x in [-.47,.47]:box(B,(x,3.095,.85),(.083,.43,.30),'base_plain',.015)
  cyl(B,(-.445,3.10,.91),(.445,3.10,.91),.133,'steel_dark',14)
  for x in [-.34,.34]:cyl(B,(x-.026,3.10,.91),(x+.026,3.10,.91),.158,'base_plain',14)
  m=bt.frame((0,2.12,1.791),(1,0,0),(0,1,-.095),(0,.095,1))
  star=[((.34 if j%2==0 else .14)*math.sin(j*math.pi/5),(.34 if j%2==0 else .14)*math.cos(j*math.pi/5)) for j in range(10)];B.prism(star,.008,m,'white','white')
 if de:cube_segment(B,(-.24,hnose+.052,1.20),(.22,hnose+.052,1.44),.038,.026,'metal_worn')
 for j in range(6):
  for a in [-1,1]:
   yy=hnose-.27-j*.083;xx=(.55+(.61-.55)*(2.75-yy)/.61-.016) if de else hw*1.067
   box(B,(a*xx,yy,hz-.30),(.047 if de else .026,.025,.158),'steel_dark',0)
 box(B,(0,(back+nose)/2,1.19),(cw*1.94,nose-back,.59),'base',.043); zs=1.56 if de else 1.71
 for a in [-1,1]:
  x=a*cw*.96;plate(B,[(x,back+.045,1.11),(x,nose-.045,1.11),(x,nose-.09,zs),(x,back+.035,zs)],(-a*.04,0,0));box(B,(x+a*.008,back+.17,zs-.13),(.039,.125,.035),'steel_dark',.007)
  for yb,yt in [(back+.03,back+.06),(nose-.06,nose-.26)]:cube_segment(B,(x,yb,zs-.09),(a*cw*.90,yt,cz-.06),.057,.065,'base_plain')
  if de:plate(B,[(a*cw*.93,back+.1,zs),(a*cw*.93,nose-.11,zs),(a*cw*.88,nose-.30,cz-.1),(a*cw*.88,back+.10,cz-.1)],(-a*.013,0,0),'glass',0)
  # cab has separate windscreen halves and a central mullion
  pts=[(a*.028,nose-.037,zs),(a*cw*.89,nose-.037,zs),(a*cw*.86,nose-.246,cz-.10),(a*.028,nose-.246,cz-.10)];plate(B,pts,(0,-.018,0),'glass',0)
  box(B,(a*.40,(back+nose)/2,1.51),(.39,.44,.12),'wood_dark',0)
 box(B,(0,back+.038,(cz+1.42)/2),(cw*1.88,.076,cz-1.42),'base' if de else canvas,.025)
 cr=[]
 for y,sz in [(back-.04,.99),((back+nose)/2,1.0),(nose-.18,.96)]:cr.append([(x*cw*sz,y,z) for x,z in [(-1,cz-.09),(-.94,cz-.026),(-.63,cz+.02),(.63,cz+.02),(.94,cz-.026),(1,cz-.09)]])
 loft(B,cr,'base_plain' if de else canvas,.012)
 box(B,(0,d/2-.055,.67),(cw*1.96,.11,.17),'base_plain');box(B,(0,-d/2+.055,.69),(cw*1.93,.11,.13),'base_plain')
 for a in [-1,1]:box(B,(a*.88,-d/2+.041,.79),(.075,.048,.057),'marking_red',.01)

def wreck(n,s):
 # Salient individual chassis and axle stations survive; collapsed cab, broken crown or gun,
 # not a second intact model coinciding with the live mesh. Spare detail intentionally sparse.
 w,d=s['footprint_m'];cargo='bed' in s;car='ring' in s
 hood(n,[[d*.45,w*.19,.15,w*.34,.32,w*.21,.57],[d*.23,w*.29,.09,w*.41,.49,w*.35,.76],[-d*.32,w*.29,.09,w*.41,.46,w*.34,.62],[-d*.46,w*.20,.12,w*.34,.43,w*.30,.49]])
 for a in [-1,1]:
  for j,y in enumerate(s['axles']):
   r=s['r']*(.7 if a<0 and j==0 else .82);wheel(n,a*s['xc'],y,r,r,s['tyre']*.91,'steel_dark',False)
  if 'road' in s:
   for y in s['road']:wheel(n,a*.87,y,.27,.27,.17,'steel_dark',False)
  if not car:plate(n,[(a*.80,-d*.43,.48),(a*.96,-d*.41,.98),(a*.89,-.86,.69),(a*.96,-.48,1.12),(a*.74,.25,.64)],(-a*.06,0,0),'track_steel')
 if cargo:
  for y,h in [(-d*.39,.82),(-d*.19,.55)]:
   for a in [-1,1]:rod(n,(a*.84,y,.48),(a*.65,y+.17,h),.042,'steel_dark');rod(n,(a*.65,y+.17,h),(0,y+.28,h+.1),.042,'steel_dark')
  plate(n,[(-.83,.54,.82),(.84,.46,.76),(.60,1.26,1.00),(-.61,1.27,1.14)],(0,0,-.08),'steel_dark')
 else:
  box(n,(-.13,.17,.73),(.91,.92,.29),'steel_dark',.07);rod(n,(-.11,.20,.81),(.31,1.49,.49),.071,'track_steel')

def build(path,out):
 bpy.ops.wm.read_factory_settings(use_empty=True);bt.PAINTS.clear();s=json.loads(path.read_text());uid=s['unit_id'];de=s['side']=='germany' if 'side' in s else uid.startswith(('sd','opel'));pal=bt.Palette(json.loads((HERE.parent/'tanks/palette.json').read_text()));mats={k:bt.make_material(k,bpy.data.images.load(str(TEX/file)),k=='tank_track') for k,file in [('tank_palette','palette.png'),('tank_track','track.png')]};nodes={k:bt.Node(k) for k in ['Body','TeamMarker','Wreck']};B=nodes['Body'];
 for k,key in [('Turret','ring'),('Gun','gun')]:
  if key in s:nodes[k]=bt.Node(k,world=s[key]);
 if 'module' in s:importlib.import_module(s['module']).build(B,nodes,s,sys.modules[__name__])  # ADR 0063 wave units: own module per side (wave2_de / wave2_us), may call running/halftrack/trucks here
 else:
  running(B,nodes,s)
  if 'ring' in s:cars(B,nodes['Turret'],nodes['Gun'],s)
  elif 'road' in s:halftrack(B,nodes['Gun'],s)
  else:trucks(B,s)
 # marker mounted high on a flat plate, away from the changing gun/turret pose
 if 'bed' in s:
  # A colour panel conforming to the transverse bow and longitudinal sag; no floating
  # plate or fake emissive decal. All vertices use the existing team swatch.
  rear,front,w,z,roof=s['bed'];depot_bays=3 if de else 4;mid=rear+.045+(front-rear-.09)*(1/depot_bays if de else .5)
  step=(front-rear-.09)/(2*depot_bays);amplitude=.105 if de else .085
  rings=[]
  for y in [-.35,0,.35]:
   sag=abs(y)/step*amplitude;ww=w-.04-sag*.44
   rings.append([(x,mid+y,roof-sag-abs(x)*.033/(ww*.59)+.006) for x in [-.37,0,.37]])
  for l,r in zip(rings,rings[1:]):
   for j in range(2):plate(nodes['TeamMarker'],[l[j],l[j+1],r[j+1],r[j]],(0,0,-.006),'team_red' if de else 'team_blue',0)
 else:
  ms=s.get('marker_size',[.30,.21]);box(nodes['TeamMarker'],s['marker'],(ms[0],ms[1],.018),'team_red' if de else 'team_blue',.006)  # marker_size [x, y] m (spec, optional)
 wreck(nodes['Wreck'],s)
 obs={};root=bpy.data.objects.new(uid,None);bpy.context.collection.objects.link(root)
 for name,n in nodes.items():
  det.canonical_order(n.bm);cfg={'base':'dunkelgelb' if de else 'olive_drab'}
  if de and s['kind'] not in ('blitz',) and name in ['Body','Turret','Gun']:cfg['camo']='ger_late_patches' if name=='Body' else 'ger_late_turret'
  if s['kind']=='ht251' and name=='Gun':cfg.pop('camo',None)
  if name=='Wreck':cfg['base']='steel_dark';cfg['edge_wear']=False;n.grime=.66
  obs[name]=bt.finalize(n,pal,cfg,'soft',mats)
 for k,o in obs.items():o.parent=root if k in ('Body','TeamMarker','Wreck') else obs['Body']
 if 'Turret' in obs:obs['Turret'].location=s['ring'];obs['Gun'].parent=obs['Turret']
 if 'Gun' in obs:
  gun=obs['Gun'];gun.location=Vector(s['gun'])-Vector(s.get('ring',(0,0,0)));m=bpy.data.objects.new('Muzzle',None);bpy.context.collection.objects.link(m);m.parent=gun;m.location=(0,s['tip']-s['gun'][1],0)
 extras={'unit_id':uid,'footprint_m':s['footprint_m'],'units':'metres','front_axis':'-Z','origin':'footprint_center_ground'}
 for k,v in extras.items():root[k]=v;obs['Body'][k]=v
 if '_pitch' in s:obs['Body']['track_link_pitch_m']=s['_pitch']
 obs['Wreck']['default_visible']=False;obs['Wreck']['variant']='wreck';bpy.context.view_layer.update();counts={k:pz.tri_count(o) for k,o in obs.items()};
 live=[tuple(o.matrix_world@v.co) for k,o in obs.items() if k!='Wreck' for v in o.data.vertices];bounds=[[round(f(p[i] for p in live),4) for i in range(3)] for f in [min,max]]
 pz.export_glb(str(out/(uid+'.glb')));return {'unit_id':uid,'footprint_m':s['footprint_m'],'live_bounds_blender':bounds,'intact':sum(v for k,v in counts.items() if k!='Wreck'),'wreck':counts['Wreck'],'nodes':counts}
if __name__=='__main__':
 parser=argparse.ArgumentParser();parser.add_argument('--out',type=Path,default=ROOT/'assets/models/units');parser.add_argument('--only',default='',help='comma-separated unit ids (default: every spec)');a=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []);a.out.mkdir(parents=True,exist_ok=True);only=[x for x in a.only.split(',') if x];r=[build(s,a.out) for s in sorted((HERE/'specs').glob('*.json')) if not only or s.stem in only];(W/'build_report.json').write_text(json.dumps(r,indent=2));print('UNIT_BUILD',r)
