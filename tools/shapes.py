"""Convert the Luau geometry stream into one GLB and convex bounds per edit."""
import json
import struct
import sys
from pathlib import Path
from math import sqrt

out = Path("shapes")
out.mkdir(exist_ok=True)
names = set()
verts = []
faces = []
parts = []
base = 1
name = None

def save():
    if not name:
        return
    assert name not in names and parts and faces
    names.add(name)
    # Physics coordinates use the game's Z-up frame. Never hull across a gap.
    hulls = [verts[a:b] for a,b in zip(parts, parts[1:]+[len(verts)])]
    assert all(len(h) in (6,8) for h in hulls)
    (out/(name+".bounds.json")).write_text(json.dumps(dict(
        name=name, units="m", up="Z", convexHulls=hulls)))
    pos, normals = [], []
    for face in faces:
        assert all(0 <= i < len(verts) for i in face)
        a,b,c = [(x,z,-y) for x,y,z in (verts[i] for i in face)]
        u,v = [[q[i]-a[i] for i in range(3)] for q in (b,c)]
        n = [u[i-2]*v[i-1]-u[i-1]*v[i-2] for i in range(3)]
        length = sqrt(sum(x*x for x in n))
        assert length > 1e-10, (name, face)
        pos.extend([a,b,c])
        normals.extend([[x/length for x in n]]*3)
    count = len(pos)
    data = b"".join(struct.pack("<3f", *p) for p in pos+normals)
    data += struct.pack("<%dI"%count,*range(count))
    doc = dict(asset=dict(version="2.0"),scene=0,scenes=[dict(nodes=[0])],
        nodes=[dict(name=name,mesh=0)],
        meshes=[dict(name=name,primitives=[dict(attributes=dict(POSITION=0,NORMAL=1),indices=2,material=0)])],
        materials=[dict(name="Wood",pbrMetallicRoughness=dict(baseColorFactor=[.43,.25,.12,1],metallicFactor=0,roughnessFactor=.85))],
        buffers=[dict(byteLength=len(data))],
        bufferViews=[dict(buffer=0,byteOffset=i*12*count,byteLength=(4 if i==2 else 12)*count) for i in range(3)],
        accessors=[dict(bufferView=0,componentType=5126,count=count,type="VEC3",
                        min=list(map(min,zip(*pos))),max=list(map(max,zip(*pos)))),
                   dict(bufferView=1,componentType=5126,count=count,type="VEC3"),
                   dict(bufferView=2,componentType=5125,count=count,type="SCALAR")])
    meta = json.dumps(doc).encode()
    meta += b" "*(-len(meta)%4)
    blob = struct.pack("<4sIII4s",b"glTF",2,28+len(meta)+len(data),len(meta),b"JSON")+meta+struct.pack("<I4s",len(data),b"BIN\0")+data
    assert len(blob)==struct.unpack_from("<I",blob,8)[0]
    (out/(name+".glb")).write_bytes(blob)

for line in sys.stdin:
    row = line.split()
    if not row:
        continue
    if row[0]=="o":
        save()
        base += len(verts)
        name = row[1]
        assert name.startswith("sb09_") and name.replace("_","").isalnum()
        verts, faces, parts = [], [], []
    elif row[0]=="v":
        if not verts or last=="f":
            parts.append(len(verts))
        verts.append(tuple(map(float,row[1:])))
    elif row[0]=="f":
        faces.append([int(i)-base for i in row[1:]])
    else:
        continue
    last = row[0]
save()
assert len(names)==614, len(names)
print("GLB and convex hull checks passed",len(names))
