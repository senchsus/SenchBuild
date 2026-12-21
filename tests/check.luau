local function close(x,y) assert(math.abs(x-y)<1e-5) end
for k=1,4 do
    for r=0,3 do
        local p=candidate(vec(-998,-5725,0),k,r,4)
        local _,_,f=frame(p)
        for i=1,size(p)^2 do
            local x=((i-1)%size(p)+.5)/size(p)
            local y=(floor((i-1)/size(p))+.5)/size(p)
            local a=point(p,x,y,k==4)
            assert(index(p,coords(p,a))==i)
            local dir=k==1 and f or up
            local t,id=aim(p,add(a,dir,-4),dir,true)
            close(t,4)
            assert(id==i)
        end
    end
end
local w=candidate(vec(2,0,0),1,0,0)
local old,a=vec(2.5,-.1,0),vec(2.5,.1,0)
w.mask=18
assert(not valid(w,511))
assert(same(w,candidate(vec(2,0,0),1,2,0)))
local ramp=candidate(vec(1,1,0),3,0,0)
local roof=candidate(vec(1,1,0),4,0,0)
close(height(roof,.5,.5),.5)
roof.mask=3
close(height(roof,.5,0),1)
close(height(roof,.5,1),0)
print("Geometry, selection, openings and walk checks passed")

roof.mask=0
local distance=aim(roof,vec(2.5,2.5,5),vec(0,0,-1),false)
assert(abs(distance-3.2)<.001)
local function frameKeys(...)
    keys={}
    for _,k in ipairs({...}) do keys[k]=true end
    tick()
    hud()
end
frameKeys(117,120,219,221)
assert(not active and hint>0 and not model)
frameKeys(90)
for i=1,36 do frameKeys() end
assert(not model and not allowPanels and #pieces==0)
frameKeys(79)
frameKeys()
frameKeys()
assert(model)
assert(active and draws>0)
for i=1,10 do frameKeys() end
assert(#toolsHeld==2)
for i,t in ipairs(toolsHeld) do
    assert(fake[t.handle].bone==4+i and not fake[t.handle].collision)
end
frameKeys(77)
frameKeys(77)
assert(#pieces==1 and pieces[1].y==5)
for i=1,50 do pump() end
frameKeys(84)
assert(edit==pieces[1])
frameKeys(1)
cz=.5
frameKeys(1)
frameKeys()
assert(edit==nil and pieces[1].mask==18)
cx=.5
frameKeys(84)
frameKeys(78)
frameKeys(84)
assert(edit==nil and pieces[1].mask==0)
frameKeys(46)
assert(#pieces==0)
frameKeys(51,55,77)
assert(pieces[1].k==3 and pieces[1].r==1)
frameKeys(56)
assert(#pieces==0)
print("Placement, drag, confirm, reset, delete, rotate and undo passed")

-- An unsupported cycle cannot prop itself up. A second ramp must save the deck.
local function place(x,y,k,r,z)
    local p=candidate(vec(x,y,0),k,r,z)
    joints(p)
    assert(supported(p),"unexpected unsupported piece "..k.." at "..x..","..y..","..z)
    table.insert(pieces,p)
    register(p)
    return p
end
local floating=candidate(vec(2,7,0),2,0,H)
joints(floating)
assert(not supported(floating))
local function tower()
    place(2,2,3,0,0)
    place(2,7,2,0,H)
    place(2,10,1,0,H)
    place(2,7,2,0,H*2)
    place(2,7,4,0,H*2)
end
tower()
assert(destroy(1)==4 and #pieces==0)
tower()
place(2,12,3,2,0)
assert(destroy(1)==0 and #pieces==5)
assert(destroy(5)==4 and #pieces==0)
local support=place(2,0,1,0,0)
place(2,2,2,0,H)
support.mask=448
joints(support)
assert(collapse()==1 and pieces[1]==support)
destroy(1)
-- A single touching corner must not support another platform.
place(2,0,1,0,0)
place(2,2,2,0,H)
local corner=candidate(vec(7,7,0),2,0,H)
joints(corner)
assert(not supported(corner))
destroy(1)
assert(#pieces==0)
-- Check every route, including both directions, landings and all orientations.
local paths=0
local function walk(path)
    if #path>=2 then
        paths+=1
        for r=0,3 do
            local p=candidate(vec(-3,2,0),3,r,0)
            p.route=path
            p.mask=routeMask(path)
            joints(p)
            assert(p.root)
            for j,i in ipairs(path) do
                local x,y=(i-1)%2*.5+.25,floor((i-1)/2)*.5+.25
                local a=point(p,x,y)
                close(a.z,H*(j==1 and .25 or j==#path and .75 or .5))
                local t,id=aim(p,add(a,up,3),vec(0,0,-1),false)
                close(t,3)
                assert(id==i)
            end
        end
    end
    for i=1,4 do
        if not table.find(path,i) and (#path==0 or adjacent(path[#path],i)) then
            local nextPath=table.clone(path)
            routeStep(nextPath,i)
            walk(nextPath)
        end
    end
end
walk({})
assert(paths==24)
for k=1,4 do
    local p=candidate(vec(2,2,0),k,0,0)
    for m=0,(k==1 and 510 or 14) do
        p.mask=m
        assert(valid(p,m))
        draw(p,nil)
        lines={}
        if k==4 then
            for i=1,4 do close(height(p,(i-1)%2,floor((i-1)/2)),marked(m,i) and 1 or 0) end
        end
    end
end
print("Support, cuts, 24 stair paths and roof corners passed")

local doorTest=place(2,0,1,0,0)
doorTest.mask=18
doorTest.closed=true
joints(doorTest)
collapse()
assert(rebuild(doorTest))
for i=1,50 do pump() end
frameKeys(85)
for i=1,50 do frameKeys() end
assert(not doorTest.closed)
frameKeys()
frameKeys(85)
for i=1,50 do frameKeys() end
assert(doorTest.closed)
destroy(1)
for k=1,4 do
    draft=0
    route={}
    for i=1,#patterns[k] do
        browse(k,1)
        if k~=3 then assert(draft==patterns[k][i%#patterns[k]+1]) end
    end
    assert(#route==0 and draft==0)
end
-- Placing one level above empty terrain must be rejected.
frameKeys(33,50,1)
assert(#pieces==0)
print("Door, templates and floating placement checks passed")


frameKeys(90)
for _=1,60 do pump() end
assert(count==0 and not next(fake))
for r=0,3 do
    for _,path in ipairs({{}, {1,3},{1,3,4},{2,4,3,1}}) do
        local p=candidate(vec(-7,1,0),3,r,0)
        if #path>0 then p.route=path p.mask=routeMask(path) end
        joints(p)
        table.insert(pieces,p)
        register(p)
        local edge,dir=lip(p)
        for _,k in ipairs({1,2,4}) do
            for _,overlap in ipairs({false,true}) do
                local q=attach(p,k,r,overlap)
                joints(q)
                assert(supported(q),"missed ramp joint")
                close(q.z,H)
                close(dot(sub(q,edge),axes[dir+1]),k==1 and 0 or overlap and -2.5 or 2.5)
            end
        end
        destroy(1)
    end
end
local p=place(2,2,3,0,0)
local target=snapRamp(vec(2.5,4,2.88),forward,axes[1],nil,2,0,false)
assert(target and target.y==7.5 and target.z==H)
assert(rebuild(p))
for _=1,40 do pump() end
assert(p.remaining==0 and count>0)
for h,t in pairs(fake) do
    assert(t.locked and t.collision and t.frag==false and t.damage==false)
    close(t.pitch,math.atan2(H,S))
    close(t.z+model.z*math.cos(t.pitch),(t.y-model.z*math.sin(t.pitch))*H/S)
end
lines={}
draw(p,nil)
assert(#lines==0,"placed object was drawn over screen")
local deck=place(2,7,2,0,H)
assert(rebuild(deck))
local cone=place(2,7,4,0,H)
assert(rebuild(cone))
local wall=place(2,5,1,0,H)
assert(rebuild(wall))
for _=1,400 do pump() end
for _,q in ipairs({deck,cone,wall}) do
    local t=q.tiles[q.cursor]
    if t and q.failed then
        local other=owned[locate(t)]
        print("blocked",q.k,t.pos.x,t.pos.y,t.pos.z,other and other.piece.k,other and other.pos.x,other and other.pos.y,other and other.pos.z)
    end
    assert(q.remaining==0,("kind %d: %s (%d missing)"):format(q.k,q.failed or "not finished",q.remaining))
end
assert(destroy(1)==3 and count==0)
for _=1,80 do pump() end
assert(not next(fake))
local last=place(2,2,3,0,0)
assert(rebuild(last))
pump()
destroy(1)
pump()
assert(not next(fake))
print("World entities, rotation, collision, delayed cancellation, lip snapping and teardown passed")

local function settle()
    for _=1,180 do pump() end
    for _,q in ipairs(pieces) do assert(not q.failed and q.remaining==0,q.failed or "incomplete") end
end
local center=vec(-2.5,-2.5,0)
frameKeys()
frameKeys(90,36)
assert(active)
frameKeys(80,188,190)
assert(#pieces==0 and count==0)
frameKeys()
local prior=place(-2,-2,2,0,0)
assert(rebuild(prior))
settle()
for facing=0,3 do
    local nextFloor=deckSnap(center,facing,2,0)
    close(dot(sub(nextFloor,center),axes[facing+1]),S)
end
local saved=count
local gone=prior.tiles[1].handle
fake[gone]=nil
for i=1,2*#prior.tiles do audit(center) end
assert(prior.remaining==1)
settle()
assert(count==saved and not owned[gone])
frameKeys(56)
assert(not showGrid)
frameKeys(189)
assert(showGrid)
frameKeys(90)
for i=1,80 do pump() end
assert(#pieces==0 and count==0 and not next(fake))
print("Manual placement, undo, inactive shortcuts, snapping and repair passed")

local rampTest=place(2,2,3,0,0)
local cap=snapRamp(vec(2.5,1,0),vec(0,.96,.28),axes[1],rampTest,2,0,false)
assert(cap and cap.y==2.5 and cap.z==H)
joints(cap)
assert(not cap.root and supported(cap))
lines={}
drawGrid(cap,true,false)
assert(#lines<=9)
local chain={rampTest}
for i=1,3 do table.insert(chain,place(2,2+S*i,3,0,H*i)) end
for _,q in ipairs(chain) do assert(rebuild(q) and #q.tiles<=12) end
local lastSpawn=-10
for frame=1,240 do
    local prev=serial
    pump()
    assert(#pending<=1 and serial-prev<=1)
    if serial~=prev then assert(frame-lastSpawn>=3) lastSpawn=frame end
end
for _,q in ipairs(chain) do assert(q.remaining==0 and not q.failed) end
assert(destroy(1)==3)
for i=1,60 do pump() end
assert(not next(fake))
print("Four ramps, bounded native calls, canopy support and compact preview passed")

local delayedPiece=place(2,2,3,0,0)
assert(rebuild(delayedPiece))
local first=delayedPiece.tiles[1]
fake.foreign={model=first.hash,x=first.pos.x,y=first.pos.y,z=first.pos.z+.55}
local before=serial
for i=1,5 do pump(.15) end
assert(serial==before)
for i=1,3 do pump(.016) end
assert(serial==before+1 and #pending==1)
local id=tostring(serial)
local late=fake[id]
fake[id]=nil
for i=1,152 do pump() end
assert(serial==before+1 and not delayedPiece.failed)
late.z+=.22
fake[id]=late
settle()
assert(first.handle==id and not fake.foreign.locked)
close(fake[id].z,first.pos.z)
destroy(1)
for i=1,40 do pump() end
assert(fake.foreign and not owned.foreign)
fake.foreign=nil
print("Slow frames, reserved spawn and delayed panel recovery passed")

-- Dimensions measured in VISE with the default plywood sheet.
model.w,model.l=1.220704,2.49902
S=model.w*3
H=S*.72
do
    keys.slope=true
    local slopeWall=candidate(vec(1,0,0),1,0,0)
    fitGround(slopeWall,0)
    joints(slopeWall)
    close(slopeWall.z,-.96+.12*S+.035)
    assert(slopeWall.root and #slopeWall.groundSamples==3)
    keys.slope=nil
    print("Slope placement and ground support passed")
end
do
local wallEdit=place(1,0,1,0,0)
assert(rebuild(wallEdit))
settle()
local issued=serial
local open=table.clone(wallEdit)
open.mask=18
open.closed=false
assert(changeShape(wallEdit,open))
assert(not wallEdit.swap and #wallEdit.tiles==5)
for i=1,20 do
    local q=table.clone(wallEdit)
    q.closed=not q.closed
    assert(changeShape(wallEdit,q) and not wallEdit.swap)
    for _,t in ipairs(wallEdit.tiles) do
        assert(owned[t.handle]==t and fake[t.handle].collision and fake[t.handle].visible~=false)
    end
end
assert(serial==issued and count==6 and #retire==0)
destroy(1)
settle()
assert(count==0 and not next(fake))
local rampEdit=place(1,1,3,0,0)
assert(rebuild(rampEdit))
settle()
assert(#rampEdit.tiles==6)
local q=table.clone(rampEdit)
q.route={1,2,4,3}
q.mask=routeMask(q.route)
assert(changeShape(rampEdit,q) and rampEdit.swap)
local oldTiles=rampEdit.tiles
assert(#oldTiles==6)
for i=1,30 do pump() end
for _,t in ipairs(oldTiles) do assert(fake[t.handle].collision and fake[t.handle].visible~=false) end
rampEdit.swap.failed="mock timeout"
commitShape(rampEdit)
assert(rampEdit.tiles==oldTiles and not rampEdit.route and count==6)
settle()
assert(changeShape(rampEdit,q))
for i=1,30 do pump() end
commitShape(rampEdit)
assert(rampEdit.route and #rampEdit.tiles==8)
destroy(1)
settle()
assert(not next(fake) and count==0)
print("Six-sheet ramp, door reuse, staged edits and failure rollback passed")

end
packEnabled="sb09_3_0"
checkIn=0
loadPanel()
assert(model.whole and #layout(candidate(vec(0,0,0),3,0,0),model)==1)
assert(#layout(candidate(vec(0,0,0),1,0,0),model)==0)
print("Partial wood registration and legacy recovery passed")
packEnabled=true
local one=place(1,0,1,0,0)
assert(rebuild(one))
do
local issuedBefore=serial
for i=1,3 do pump() if #pending>0 then break end end
assert(serial==issuedBefore+1 and #pending==1)
local delayedId=tostring(serial)
local delayedObject=fake[delayedId]
fake[delayedId]=nil
for i=1,220 do pump(1/60) end
assert(serial==issuedBefore+1 and #pending==1 and not one.failed)
fake[delayedId]=delayedObject
settle()
print("Cold model request and single dispatch passed")
end
assert(count==1 and #one.tiles==1)
local original=one.tiles[1].handle
audit(one)
assert(fake[original].physics and fake[original].gravity==false and fake[original].locked and fake[original].collision)
assert(one.tiles[1].physicsChecked)
print("Frozen physics body passed")
local window=table.clone(one)
window.mask=16
assert(changeShape(one,window))
for i=1,10 do pump() end
assert(fake[original].collision and one.mask==0 and one.swap.remaining==0)
assert(fake[one.swap.tiles[1].handle].visible==false)
commitShape(one)
assert(count==1 and #one.tiles==1 and one.mask==16)
assert(not fake[original].collision and not fake[original].visible)
assert(fake[one.tiles[1].handle].model=="sb09_1_16" and fake[one.tiles[1].handle].visible)
destroy(1)
settle()
assert(not next(fake))
print("Single-object model swap passed with simulated streaming assets")
do
    local before=serial
    for i=0,3 do assert(rebuild(place(1+i*S,1,3,0,0))) end
    for i=1,5 do
        pump(1/60)
        assert(#pending<=1 and serial-before==math.min(i,4))
    end
    for _,p in ipairs(pieces) do assert(p.remaining==0) end
    while #pieces>0 do destroy(#pieces) end
    settle()
    assert(not next(fake))
    print("Four warm ramps ready in five ticks")
end

-- Export a metre-scale, Z-up OBJ library with one named object per form.
-- Also exercise every mesh in the normal test suite without writing files.
local exportObj=(...)=="export"
local function obj(line)
    if exportObj then print(line) end
end
local seen,forms,vertices={},0,0
local function emitForm(p)
    local name=formName(p)
    assert(not seen[name],name)
    seen[name]=true
    forms+=1
    obj("o "..name)
    local first=vertices
    local offset=p.k==1 and vec(0,.09,0) or vec(0,0,-.09)
    local function prism(poly)
        local base,n=vertices,#poly
        for layer=0,1 do
            for _,a in ipairs(poly) do
                local b=add(a,offset,layer)
                assert(b.x==b.x and b.y==b.y and b.z==b.z)
                obj(string.format("v %.6f %.6f %.6f",b.x,b.y,b.z))
                vertices+=1
            end
        end
        local function tri(i,j,k)
            obj(string.format("f %d %d %d",base+i,base+j,base+k))
        end
        for i=2,n-1 do
            tri(1,i,i+1)
            tri(n+1,n+i+1,n+i)
        end
        for i=1,n do
            local j=i%n+1
            tri(i,i+n,j+n)
            tri(i,j+n,j)
        end
    end
    local function at(x,y,id) return point(p,x,y,false,id) end
    if p.k==4 then
        local a,b,c,d=at(0,0),at(1,0),at(1,1),at(0,1)
        if p.mask==0 then
            local mid=at(.5,.5)
            prism({a,b,mid}) prism({b,c,mid}) prism({c,d,mid}) prism({d,a,mid})
        elseif a.z+c.z>=b.z+d.z then
            prism({a,b,c}) prism({a,c,d})
        else
            prism({a,b,d}) prism({b,c,d})
        end
    elseif p.k==1 and bounds(p.mask,.5) then
        for i=0,31 do
            local u,v=i/32,(i+1)/32
            local a,b=bounds(p.mask,u)
            local c,d=bounds(p.mask,v)
            prism({at(u,a),at(v,c),at(v,d),at(u,b)})
        end
    else
        local n=size(p)
        local door=doorColumn(p)
        for i=0,n*n-1 do
            local x,y=i%n,floor(i/n)
            if not solid(p,(x+.5)/n,(y+.5)/n) and not (p.closed and door==x and y<2) then continue end
            local a,b,c,d=x/n,y/n,(x+1)/n,(y+1)/n
            if door==x and y==2 then b=1.96/H end
            if door==x and y==1 then d=1.96/H end
            prism({at(a,b,i+1),at(c,b,i+1),at(c,d,i+1),at(a,d,i+1)})
        end
    end
    assert(vertices>first,name)
end
for k=1,4 do
    local p={x=0,y=0,z=0,k=k,r=0,mask=0}
    if k==3 then
        emitForm(p)
        local function traverse(path)
            if #path>=2 then
                p.route=path
                p.mask=routeMask(path)
                emitForm(p)
            end
            for i=1,4 do
                if not table.find(path,i) and (#path==0 or adjacent(path[#path],i)) then
                    local nextPath=table.clone(path)
                    table.insert(nextPath,i)
                    traverse(nextPath)
                end
            end
        end
        traverse({})
    else
        for mask=0,(k==1 and 510 or 14) do
            p.mask=mask
            p.closed=false
            emitForm(p)
            if doorColumn(p) then p.closed=true emitForm(p) end
        end
    end
end
print("# Mesh checks passed",forms,vertices)
