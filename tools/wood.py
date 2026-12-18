"""Bake timber details into existing SenchBuild drawables without changing physics."""
import math,struct,sys,shutil
from pathlib import Path
from functools import lru_cache
import drawable_write as dw, zdr
from mesh import Mesh,_cross,_sub,_norm
from verify import verify

src,dst=map(Path,sys.argv[1:3])
dst.mkdir(exist_ok=True)
S=3.662112
H=S*.72
# Palette coordinates on the VISE camera donor. Colour channel R stores occlusion.
oak=(.50,.10)
rust=(.70,.10)
gold=(.50,.70)
leaf=(.30,.70)
iron=(.30,.30)
black=(.90,.30)
layers=[]
def strip(a,b,w,col,light,z):
    x,y=a
    u,v=b
    k=w/2/math.hypot(u-x,v-y)
    dx,dy=(y-v)*k,(u-x)*k
    layers.append(([(x-dx,y-dy),(u-dx,v-dy),(u+dx,v+dy),(x+dx,y+dy)],col,light,z))

# Relative plank widths, two braces and four bindings traced on the reference.
edges=[0,12,30,55,77,92,115,132,156,177,200,215,240,265,281,306,330,350,371,387,405,429,440]
for i,(a,b) in enumerate(zip(edges,edges[1:])):
    x=(a+b)/880
    w=(b-a)/440
    q=[137,249,102,155,130,228,206,173,239,90,152,134,115,201,125,155,240,104,197,245,222,141][i]
    col=oak if q<190 else rust
    q=min(255,q+30)
    strip((x,0),(x,1),w*.95,col,q,.004)
    strip((a/440+w*.14,0),(a/440+w*.14,1),w*.10,oak,96,.006)
    for j in range(2):
        u=x+w*(j-.5)*.49
        v=.05+((i*5+j*3)%11)*.043
        sign=(-1)**(i+j)
        layers.append(([(u,v),(u+w*.12*sign,v+.19),(u+w*.05,v+.28),(u,v+.49),(u-w*.05,v+.28),(u+w*(.12*sign-.08),v+.19)],oak,110+j*40,.007))
    strip((x+w*.32,.01),(x+w*.38,.99),w*.045,rust,230,.009)
    strip((a/440,.01),(a/440,.99),.0025,black,108,.008)
for a,b,w in [((0,.965),(1,.965),.07),((0,.017),(1,.017),.034),
              ((.05,.195),(.44,.39),.045),((.52,.855),(.95,.52),.044)]:
    strip(a,b,w,oak,232,.012)
    strip((a[0],a[1]+w*.26),(b[0],b[1]+w*.26),w*.18,rust,230,.014)
    strip((a[0],a[1]-w*.37),(b[0],b[1]-w*.37),w*.14,black,104,.014)
for x,y,c in [(.16,.45,gold),(.55,.565,rust),(.73,.88,gold),(.38,.947,iron)]:
    for i in range(10):
        u=x+(i-5)*.010
        strip((u,y-.022),(u+.009,y+.023),.009,c,180+i%2*52,.018)
for x,y in [(.18,.72),(.525,.61),(.61,.26)]:
    layers.append(([(x,y),(x+.018,y+.008),(x+.028,y+.041),(x+.005,y+.03)],leaf,225,.021))
    strip((x,y),(x+.019,y+.029),.0025,gold,146,.023)
for x,y in [(.066,.2),(.42,.38),(.545,.83),(.93,.54)]:
    strip((x,y-.009),(x,y+.009),.012,iron,209,.019)

def clip(poly,a,b):
    def side(p): return (b[0]-a[0])*(p[1]-a[1])-(b[1]-a[1])*(p[0]-a[0])
    out=[]
    prev=poly[-1]
    d=side(prev)
    for p in poly:
        e=side(p)
        if (d>=0)!=(e>=0):
            out.append(tuple(x+(y-x)*d/(d-e) for x,y in zip(prev,p)))
        if e>=0:out.append(p)
        prev,d=p,e
    return out

@lru_cache(None)
def component(wall,points,level):
    m=Mesh()
    m.light=[]
    n=len(points)//2
    def face(ps,col,l):
        normal=_norm(_cross(_sub(ps[1],ps[0]),_sub(ps[2],ps[0])))
        ids=[m.vert(p,normal,col) for p in ps]
        m.light.extend([l]*len(ps))
        for j in range(1,len(ids)-1):m.tri(ids[0],ids[j],ids[j+1])
    for i in range(n):
        j=(i+1)%n
        face([points[i],points[i+n],points[j+n],points[j]],oak,133)
    for back in (False,True):
        ps=points[n:] if back else points[:n]
        face(ps[::-1] if back else ps,oak,120)
        norm=_norm(_cross(_sub(ps[1],ps[0]),_sub(ps[2],ps[0])))
        uv=[(x/S+.5,z/H if wall else y/S+.5) for x,y,z in ps]
        for poly,col,l,z in layers:
            if level==2 or (level==1 and z not in (.004,.012)):continue
            for a,b in zip(uv,uv[1:]+uv[:1]):
                poly=clip(poly,a,b)
                if len(poly)<3:break
            if len(poly)<3:continue
            pp=[]
            for u,v in poly:
                p=[(u-.5)*S,0,v*H] if wall else [(u-.5)*S,(v-.5)*S,0]
                axis=1 if wall else 2
                p[axis]=sum((x-y)*t for x,y,t in zip(ps[0],p,norm))/norm[axis]
                p[axis]+=z*(1 if wall==back else -1)
                if not pp or math.dist(pp[-1],p)>1e-6:pp.append(p)
            if len(pp)>2 and math.dist(pp[0],pp[-1])<1e-6:pp.pop()
            if len(pp)>2:face(pp[::-1] if back else pp,col,l)
    return m

original=dw.vertex_buffer
def bake(old,slots,m,colours):
    vb,offsets,words=original(old,slots,m,colours)
    if hasattr(m,'light'):
        out=bytearray(vb)
        off=offsets[24]
        out[off:off+4*len(m.light):4]=bytes(m.light)
        vb=bytes(out)
    return vb,offsets,words
dw.vertex_buffer=bake
def detail(name,groups,level):
    m=Mesh()
    m.light=[]
    for group in groups:
        a=component(name.startswith('sb09_1_'),tuple(group),level)
        start=len(m.pos)
        for key in ('pos','uv','nrm','light'):getattr(m,key).extend(getattr(a,key))
        m.tris.extend(tuple(start+i for i in tri) for tri in a.tris)
    return m

def process(name,groups):
    m=detail(name,groups,0)
    lods=[[(0,m)],[(0,detail(name,groups,1))],[(0,detail(name,groups,2))]]
    raw=(src/(name+'.zdr')).read_bytes()
    sf,gf=struct.unpack_from('<II',raw,8)
    data=dw.transplant(raw[16:],sf,gf,lods,0,[12,25,55,9998])
    get=lambda pos:struct.unpack_from('<Q',raw,16+pos)[0]-0x50000000
    root=get(200)
    tree=get(root+160)
    for pos,length in [(root,176),(tree,96),(get(tree+80),31*16),(get(root+112),128),(get(root+120),1024),(get(root+136),256),(0x5da0,(sf&0x7ffffff0)-0x5da0)]:
        assert data[16+pos:16+pos+length]==raw[16+pos:16+pos+length]
    (dst/(name+'.zdr')).write_bytes(data)
    if name in ('sb09_1_0','sb09_3_0'): print(name,len(m.pos),len(m.tris),len(data),flush=True)

for part in Path('all.obj').read_text(encoding='utf-8-sig').split('\no ')[1:]:
    lines=part.splitlines()
    chunks=[]
    last=""
    for line in lines[1:]:
        if line.startswith('v '):
            if last!='v':chunks.append([])
            chunks[-1].append(tuple(map(float,line.split()[1:])))
        last=line[0] if line else ''
    process(lines[0].strip(),chunks)
shutil.copyfile(src/'sb09_forms.ztyp',dst/'sb09_forms.ztyp')
verify(dst)
