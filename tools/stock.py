"""Swap standalone registration for VISE stock-typ using the local camera donor."""
from pathlib import Path
import struct,sys,map_types as mt
src,donor,out=map(Path,sys.argv[1:])
raw=(src/'sb09_forms.ztyp').read_bytes()
m=mt.Meta(raw[16:])
arr,refs=mt._archetypes(m)
original=mt.Meta(donor.read_bytes())
old_arr,stock=mt._archetypes(original)
assert len(refs)==614 and len(stock)==295 and arr==old_arr
for ref in stock:
    block=ref&mt.BLOCK_MASK
    size=original.structs[original.blocks[block-1][0]][0]
    a,b=m.where(ref,size),original.where(ref,size)
    assert m.s[a:a+size]==original.s[b:b+size]
assert all(mt._find(m,refs,f.stem) for f in src.glob('sb09_*.zdr'))
allrefs=stock+refs
assert len(set(allrefs))==909
lst=m.u64(arr)&mt.BLOCK_MASK
off=mt._grow_block(m,lst,8,struct.pack('<909Q',*allrefs))
struct.pack_into('<QHH',m.s,arr,lst|(off<<20),909,909)
packed=mt.resource(bytes(m.s),0xb0000,3)
check=mt.Meta(packed[16:])
assert mt._archetypes(check)[1]==allrefs
out.write_bytes(packed)
print('Verified 295 original records and 614 new models')
