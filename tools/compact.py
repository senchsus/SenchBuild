"""Build small VISE map types from a local single-model RSC8 schema."""
from pathlib import Path
import struct,sys,math
from map_types import Meta,_archetypes
from rhash import joaat,mm3_64

def build(source,template,out):
    original=Meta(source.read_bytes()[16:])
    _,refs=_archetypes(original)
    files={mm3_64(p.stem):p.stem for p in source.parent.glob('sb09_*.zdr')}
    assert len(files)==len(refs)==614
    header=template.read_bytes()
    assert len(header)==1120 and header[:4]==b'RSC8'
    sample=Meta(header[16:])
    assert sample.blocks==[(3649811809,80,304),(7,8,288),(2195127427,184,96)]
    assert _archetypes(sample)[1]==[3]
    records={}
    for ref in refs:
        a=original.where(ref,184)
        h=original.u64(a+8)
        name=files[h]
        assert original.u32(a+136)==joaat(name)
        row=bytearray(184)
        for offset in (8,32):struct.pack_into('<Q',row,offset,h)
        for offset in (120,136):struct.pack_into('<I',row,offset,joaat(name))
        row[64:104]=original.s[a+64:a+104]
        # Keep the drawable's flags and identifiers. Extension pointers
        # belong to the original block table and must not cross catalogs.
        for start,end in ((16,24),(48,56),(104,112),(116,120),(160,184)):
            row[start:end]=original.s[a+start:a+end]
        physics=original.field('CBaseArchetypeDef','physicsDictionary')
        assert physics==sample.field('CBaseArchetypeDef','physicsDictionary')==128
        struct.pack_into('<I',row,physics,joaat(name))
        struct.pack_into('<f',row,56,120)
        struct.pack_into('<f',row,112,50)
        struct.pack_into('<I',row,132,2)
        assert all(math.isfinite(x) for x in struct.unpack_from('<10f',row,64))
        records[name]=row
    base=['sb09_%d_0'%k for k in range(1,5)]
    rest=sorted(set(records)-set(base))
    groups=[(n,[n]) for n in base]+[('sb09_edits_%02d'%(i//32),rest[i:i+32]) for i in range(0,len(rest),32)]
    out.mkdir(exist_ok=True)
    found=set()
    for key,names in groups:
        d=bytearray(header[16:])
        d[96:280]=records[names[0]]
        struct.pack_into('<I',d,344,joaat(key))
        if len(names)>1:
            block=struct.unpack_from('<Q',d,56)[0]-0x50000000
            for index,payload in [(1,b''.join(struct.pack('<Q',3|((i*184)<<20)) for i in range(len(names)))),(2,b''.join(records[n] for n in names))]:
                struct.pack_into('<IQ',d,block+16*index+4,len(payload),0x50000000+len(d))
                d.extend(payload)
                d.extend(bytes(-len(d)%16))
            struct.pack_into('<HH',d,336,len(names),len(names))
        blob=header[:8]+struct.pack('<I',len(d)|7)+header[12:16]+d
        path=out/(key+'.ztyp')
        path.write_bytes(blob)
        m=Meta(path.read_bytes()[16:])
        _,actual=_archetypes(m)
        assert len(actual)==len(names)
        for ref,n in zip(actual,names):
            a=m.where(ref,184)
            assert m.s[a:a+184]==records[n] and n not in found
            assert m.u32(a+128)==m.u32(a+136)==joaat(n)
            assert m.u32(a+48)==m.u32(a+104)!=0 and m.u32(a+108)!=0
            assert m.u64(a+144)==m.u64(a+152)==0
            found.add(n)
    assert found==set(files.values())
    print(len(groups),'catalogs verified,',len(found),'models')
if __name__=='__main__':build(*map(Path,sys.argv[1:]))
