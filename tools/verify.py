from pathlib import Path
import struct,map_types as mt,zdr
def verify(folder):
    def read(path):
        data=path.read_bytes()
        magic,version,s,g=struct.unpack_from('<4I',data)
        assert magic==0x38435352 and len(data)==16+(s&0x7ffffff0)+(g&0xfffffff0)
        return data[16:],s&0x7ffffff0
    m=mt.Meta(read(folder/'sb09_forms.ztyp')[0])
    _,refs=mt._archetypes(m)
    items=list(folder.glob('*.zdr'))
    assert len(items)==len(refs)==614
    for path in items:
        ref=mt._find(m,refs,path.stem)
        assert ref and m.u64(m.where(ref)+8)==mt.mm3_64(path.stem)
        d,size=read(path)
        res=zdr.Resource(d,size)
        assert any(zdr.Drawable(res).lods)
        def ptr(at):
            v=struct.unpack_from('<Q',d,at)[0]-0x50000000
            assert 0<=v<size
            return v
        root=ptr(200)
        children=ptr(root+112)
        n,cap=struct.unpack_from('<HH',d,root+152)
        assert 1<=n==cap<=16
        bvh=ptr(root+160)
        nodes=ptr(bvh+80)
        assert struct.unpack_from('<I',d,bvh+88)[0]==2*n-1
        leaves=[]
        for i in range(2*n-1):
            row=struct.unpack_from('<6hHH',d,nodes+i*16)
            assert all(row[j]<=row[j+3] for j in range(3))
            if row[-1]:leaves.append(row[-2])
        assert leaves==list(range(n))
        for i in leaves:
            o=ptr(children+i*8)
            assert d[o+16]==3 and min(struct.unpack_from('<3f',d,o+32))>0
        if path.stem=='sb09_3_0':assert n==1
    print('614 RSC8 model, name, composite and BVH checks passed')
if __name__=='__main__':verify(Path('SenchBuild'))
