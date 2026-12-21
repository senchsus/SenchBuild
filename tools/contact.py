from pathlib import Path
import math,struct,sys,hashlib
BASE=0x50000000
OLD=(2,0x610000)
DECK=(0x3c,0x2007d33e40)
BOTH=tuple(x|y for x,y in zip(OLD,DECK))
def convert(raw):
    magic,_,sf,gf=struct.unpack_from('<4I',raw)
    size=sf&0x7ffffff0
    assert magic==0x38435352 and len(raw)==16+size+(gf&0xfffffff0)
    d=bytearray(raw[16:16+size])
    def ptr(o):
        p=struct.unpack_from('<Q',d,o)[0]-BASE
        assert 0<=p<size
        return p
    root=ptr(200)
    assert d[root+16]==6
    count,capacity=struct.unpack_from('<HH',d,root+152)
    assert 1<=count==capacity<=16
    flags=ptr(root+136)
    assert flags+16*count<=size
    boxes=[]
    for i in range(count):
        at=flags+i*16
        assert struct.unpack_from('<QQ',d,at) in (OLD,BOTH)
        struct.pack_into('<QQ',d,at,*BOTH)
        child=ptr(ptr(root+112)+8*i)
        assert d[child+16]==3
        half=struct.unpack_from('<3f',d,child+32)
        mat=struct.unpack_from('<16f',d,ptr(root+120)+64*i)
        assert min(half)>0
        boxes.append((half,mat))
    assert raw[16:16+flags]==d[:flags] and raw[16+flags+16*count:16+size]==d[flags+16*count:]
    return raw[:16]+bytes(d)+raw[16+size:],boxes

def hit(boxes,pos,axis):
    hits=[]
    for half,m in boxes:
        low,high=-100,100
        for j in range(3):
            off=sum((pos[k]-m[12+k])*m[4*j+k] for k in range(3))
            slope=m[4*j+axis]
            if abs(slope)<1e-7:
                if abs(off)>half[j]+1e-5:high=-101
                continue
            a,b=sorted(((-half[j]-off)/slope,(half[j]-off)/slope))
            low,high=max(low,a),min(high,b)
        if low<=high:hits.append(high)
    return max(hits) if hits else None

def check(name,boxes):
    if name=='sb09_3_0':
        for x in (-1.79,0,1.79):
            for i in range(1,100):
                y=3.662112*(i/100-.5)
                z=hit(boxes,(x,y,0),2)
                assert z is not None and abs(z-(y+1.831056)*.72)<.001
    if name=='sb09_2_0':
        for i in range(-9,10):
            for j in range(-9,10):
                assert abs(hit(boxes,(i*.2,j*.2,0),2))<.001
    if name=='sb09_1_0':
        assert hit(boxes,(0,0,1.25),1) is not None
    if name=='sb09_1_18':
        assert hit(boxes,(0,0,1.25),1) is None
        assert hit(boxes,(1.2,0,1.25),1) is not None
    if name=='sb09_1_16':
        assert hit(boxes,(0,0,1.31),1) is None

def main(folder,apply):
    paths=sorted(folder.glob('sb09_*.zdr'))
    assert len(paths)==614
    assert {'sb09_3_0','sb09_2_0','sb09_1_0','sb09_1_18','sb09_1_16'} <= {p.stem for p in paths}
    pending=[]
    total=0
    for p in paths:
        raw=p.read_bytes()
        new,boxes=convert(raw)
        check(p.stem,boxes)
        total+=len(boxes)
        if new!=raw:pending.append((p,hashlib.sha256(raw).digest(),new))
    print(len(paths),'models',total,'boxes',len(pending),'need updates')
    if apply:
        for p,old,new in pending:
            assert hashlib.sha256(p.read_bytes()).digest()==old
            temp=p.with_suffix('.contact.tmp')
            with temp.open('xb') as f:f.write(new)
            try:temp.replace(p)
            finally:temp.unlink(missing_ok=True)
            assert p.read_bytes()==new
    else:
        print('Dry run, ramp, floor, wall and openings passed')
if __name__=='__main__':main(Path(sys.argv[1]),sys.argv[2:]==['--apply'])
