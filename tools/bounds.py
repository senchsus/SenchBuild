"""Build the vertex and BVH sections of a GTA VI geometry bound."""
from math import floor, ceil
from struct import pack, unpack, iter_unpack

def f32(x):
    return unpack("<f",pack("<f",x))[0]

def sections(verts, faces, margin=.005):
    axes = range(3)
    lower = list(map(min,zip(*verts)))
    upper = list(map(max,zip(*verts)))
    centre = [f32((a+b)/2) for a,b in zip(lower,upper)]
    step = [f32((b-a)/65532) for a,b in zip(lower,upper)]
    assert min(step)>0
    data = b"".join(pack("<3h",*(round((v[j]-centre[j])/step[j]) for j in axes)) for v in verts)
    points = [[f32(centre[j]+f32(v[j]*step[j])) for j in axes] for v in iter_unpack("<3h",data)]
    assert max(abs(a-b) for v,w in zip(verts,points) for a,b in zip(v,w))<.0001
    low = [f32(a-margin-.001) for a in lower]
    high = [f32(a+margin+.001) for a in upper]
    mid = [f32((a+b)/2) for a,b in zip(low,high)]
    quantum = [f32((b-a)/65534) for a,b in zip(low,high)]
    scale = [f32(65534/(b-a)) for a,b in zip(low,high)]
    frame = b"".join(pack("<3f4x",*v) for v in (low,high,mid,scale,quantum))
    nodes = []
    def build(start,end):
        idx = len(nodes)
        nodes.append(None)
        if end-start<=4:
            coords = list(zip(*(points[k] for face in faces[start:end] for k in face)))
            a = [floor((min(coords[j])-margin-mid[j])*scale[j])-1 for j in axes]
            b = [ceil((max(coords[j])+margin-mid[j])*scale[j])+1 for j in axes]
            first,count = start,end-start
        else:
            split = start+4*(((end-start+3)//4)//2)
            left,right = build(start,split),build(split,end)
            a = list(map(min,zip(left[0],right[0])))
            b = list(map(max,zip(left[1],right[1])))
            first,count = len(nodes)-idx,0
        nodes[idx] = pack("<6h2H",*a,*b,first,count)
        return a,b
    build(0,len(faces))
    raw = b"".join(nodes)
    rows = list(iter_unpack("<6h2H",raw))
    seen = []
    def check(i,parent=None):
        row = rows[i]
        if parent:
            assert all(parent[j]<=row[j]<=row[j+3]<=parent[j+3] for j in axes)
        start,count = row[6:]
        if not count:
            end = check(check(i+1,row),row)
            assert end==i+start
            return end
        assert count<=4
        for t in range(start,start+count):
            seen.append(t)
            for k in faces[t]:
                for j in axes:
                    x = points[k][j]
                    assert mid[j]+row[j]*quantum[j]<=x-margin
                    assert mid[j]+row[j+3]*quantum[j]>=x+margin
        return i+1
    assert check(0)==len(rows) and seen==list(range(len(faces)))
    capacity = max(len(nodes),len(faces)//2+1)
    return dict(vertexCentre=centre,vertexStep=step,margin=margin,
                vertexCount=len(points),triangleCount=len(faces),
                nodeCount=len(nodes),capacity=capacity),data,frame,raw.ljust(capacity*16,b"\0")
