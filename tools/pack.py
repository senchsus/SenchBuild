"""Run beside VISE stream-prop with donor/, all.obj and shapes/ prepared locally."""
from pathlib import Path
import math,json,struct
import stream_prop as sp, map_types as mt, drawable_write as dw, rsc8
P=Path
dr=next(P('donor').rglob('*.#dr')).read_bytes()
typ=next(P('donor').rglob('*.#typ')).read_bytes()
shader=sp.body_shader(dr,sp.DEFAULT_DR_FLAGS[0])
dest=P('SenchBuild')
dest.mkdir(exist_ok=True)
def sub(a,b):return [x-y for x,y in zip(a,b)]
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def unit(a):return [x/math.sqrt(dot(a,a)) for x in a]
def cross(a,b):return [a[j-2]*b[j-1]-a[j-1]*b[j-2] for j in range(3)]
def lerp(a,b,t):return [x+(y-x)*t for x,y in zip(a,b)]
def box(poly):
    u=unit(sub(poly[1],poly[0]))
    n=unit(cross(u,sub(poly[-1],poly[0])))
    axes=[u,cross(n,u),n]
    proj=[[dot(p,x) for p in poly] for x in axes]
    c=[(max(v)+min(v))/2 for v in proj]
    c[2]-=.045
    r=[(max(v)-min(v))/2 for v in proj[:2]]+[.045]
    return axes,[dot(c,t) for t in zip(*axes)],r

def volumes(name,hulls):
    if name in ('sb09_3_0','sb09_2_0'):
        return [box([hulls[0][0],hulls[1][1],hulls[3][2],hulls[2][3]])]
    items=[]
    if len(hulls)>16:
        hulls=[a[:1]+b[1:3]+a[3:4]+a[4:] for a,b in zip(hulls[::2],hulls[1::2])]
    for h in hulls:
        if len(h)==8:
            items.append(box(h[:4]))
        else:
            a,b,c=h[:3]
            # Narrow strips approximate triangular roof facets.
            k=16//len(hulls)
            for i in range(k):
                t=(i+.5)/k
                x,y=lerp(a,c,t),lerp(b,c,t)
                delta=[v/(2*k) for v in sub(c,lerp(a,b,.5))]
                items.append(box([sub(x,delta),sub(y,delta),lerp(y,sub(y,delta),-1),lerp(x,sub(x,delta),-1)]))
    return items

def physical(data,boxes):
    assert 1<=len(boxes)<=16
    _,_,sf,gf=struct.unpack_from('<4I',data)
    size=sf&0x7ffffff0
    d=bytearray(data[16:16+size])
    def ptr(o): return struct.unpack_from('<Q',d,o)[0]-0x50000000
    def put(o,fmt,*args):struct.pack_into('<'+fmt,d,o,*args)
    root=ptr(0xc8)
    children,mat,flags,tree=[ptr(root+x) for x in (112,120,136,160)]
    assert d[root+16]==6 and mat==ptr(root+128)
    old=ptr(children)
    assert d[old+16]==3
    template=bytes(d[old:old+112])
    def bounds(o,c,r):
        put(o+20,'f',math.sqrt(dot(r,r)))
        put(o+32,'3f',*sub(c,[-x for x in r]))
        put(o+48,'3f',*sub(c,r))
        put(o+64,'3f',*c)
        put(o+80,'3f',*c)
        put(o+96,'4f',*((dot(r,r)-x*x)/3 for x in r),8*math.prod(r))
    spans=[]
    for i,(axes,c,r) in enumerate(boxes):
        o=len(d)
        d.extend(template)
        put(children+8*i,'Q',0x50000000+o)
        bounds(o,[0]*3,r)
        put(mat+64*i,'16f',*(x for row in axes+[c] for x in row+[0]))
        d[flags+i*16:flags+i*16+16]=d[flags:flags+16]
        ext=[dot(r,list(map(abs,row))) for row in zip(*axes)]
        spans.append((sub(c,ext),sub(c,[-x for x in ext])))
    put(root+152,'HH',len(boxes),len(boxes))
    lo=list(map(min,zip(*(a for a,b in spans))))
    hi=list(map(max,zip(*(b for a,b in spans))))
    centre=lerp(lo,hi,.5)
    radii=sub(hi,centre)
    bounds(root,centre,radii)
    scale=[32767/x for x in radii]
    for i,row in enumerate([lo,hi,centre,scale,[1/x for x in scale]]):put(tree+i*16,'3f',*row)
    nodes=ptr(tree+80)
    cursor=0
    def build(a,b):
        nonlocal cursor
        idx=cursor
        cursor+=1
        if b-a>1:
            build(a,(a+b)//2)
            build((a+b)//2,b)
        q=[]
        for j in range(2):
            for k in range(3):
                val=(max if j else min)(s[j][k] for s in spans[a:b])
                q.append(max(-32767,min(32767,(math.ceil if j else math.floor)((val-centre[k])*scale[k]))))
        put(nodes+16*idx,'6hHH',*q,*((a,1) if b-a==1 else (cursor-idx,0)))
    build(0,len(boxes))
    put(tree+88,'I',cursor)
    return rsc8.resource(d,data[16+size:],sf,gf),lo,hi

def generate():
    count=0
    for part in P('all.obj').read_text(encoding='utf-8-sig').split('\no ')[1:]:
        lines=part.splitlines()
        name=lines[0].strip()
        obj=['usemtl wood']
        for line in lines[1:]:
            if line.startswith('v '): obj.append(line)
            if line.startswith('f '): obj.append('f '+' '.join(str(int(x)-count) for x in line.split()[1:]))
        count+=sum(x.startswith('v ') for x in obj)
        yield name,obj
models={}
for name,obj in sorted(generate(),key=lambda x:x[0]!='sb09_3_0'):
    P('current.obj').write_text('\n'.join(obj)+'\n')
    mesh=sp.read_obj('current.obj',{'wood':(.5,.1)},only={'wood'})
    data=dw.transplant(dr,*sp.DEFAULT_DR_FLAGS,[[(shader,mesh)]],0,[12,25,55,9998])
    data=dw.share_textures(data,3,shader,[dw.DIFFUSE_TEX,dw.SPECULAR_TEX])
    hulls=json.loads((P('shapes')/(name+'.bounds.json')).read_text())['convexHulls']
    data,lo,hi=physical(data,volumes(name,hulls))
    models[name]=(lo,hi)
    (dest/(name+'.zdr')).write_bytes(data)
    if len(models)==1: print('Ramp',len(data),lo,hi)
m=mt.Meta(typ)
arr,ps=mt._archetypes(m)
p=mt._find(m,ps,sp.DEFAULT_MODEL)
block=p&mt.BLOCK_MASK
lst=m.u64(arr)&mt.BLOCK_MASK
stride=m.structs[m.blocks[block-1][0]][0]
item=m.s[m.where(p):m.where(p)+stride]
offset=mt._grow_block(m,block,stride,item*len(models))
refs=[]
for i,(name,(lo,hi)) in enumerate(models.items()):
    ref=block|((offset+i*stride)<<20)
    refs.append(ref)
    at=m.where(ref,stride)
    mt._rename(m,at,sp.DEFAULT_MODEL,name)
    struct.pack_into('<I',m.s,at+m.field('CBaseArchetypeDef','physicsDictionary'),mt.joaat(name))
    struct.pack_into('<f',m.s,at+56,120)
    struct.pack_into('<10f',m.s,at+64,*lo,*hi,*lerp(lo,hi,.5),math.dist(lo,hi)/2)
off=mt._grow_block(m,lst,8,struct.pack('<%dQ'%len(refs),*refs))
struct.pack_into('<QHH',m.s,arr,lst|(off<<20),len(refs),len(refs))
out=mt.resource(bytes(m.s),*sp.DEFAULT_TYP_FLAGS)
assert len(mt._archetypes(mt.Meta(out[16:]))[1])==len(models)==614
(dest/'sb09_forms.ztyp').write_bytes(out)
print(len(models),'models packed')
