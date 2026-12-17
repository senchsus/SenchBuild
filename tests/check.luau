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
assert(resolve(w,old,a).y<0)
w.mask=18
assert(resolve(w,old,a)==a)
assert(not valid(w,511))
assert(same(w,candidate(vec(2,0,0),1,2,0)))
local ramp=candidate(vec(1,1,0),3,0,0)
close(resolve(ramp,vec(2,2.4,1.7),vec(2,2.5,1.7)).z,1.8)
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
assert(not active and hint>0 and physics)
frameKeys(90)
assert(active and draws>0)
frameKeys(77)
frameKeys(77)
assert(#pieces==1 and pieces[1].y==5)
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
                close(resolve(p,a,add(a,up,-.1)).z,a.z)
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
assert(resolve(doorTest,old,a).y<0)
frameKeys(85)
assert(not doorTest.closed and resolve(doorTest,old,a)==a)
frameKeys()
frameKeys(85)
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

-- Wood should keep the same board colors across frames and leave cutouts clear.
cam=vec(2.5,-5,1.8)
forward,right,top,scale=vec(0,1,0),vec(1,0,0),up,.5
local function material(p)
    lines={}
    draw(p,nil)
    local boards={}
    for _,l in ipairs(lines) do
        assert(l[6]>0)
        local idx=table.find(pine,l[5])
        if idx then table.insert(boards,idx) end
    end
    assert(#boards>0,"missing wood on "..p.k)
    return table.concat(boards)
end
for k=1,4 do
    local p=candidate(vec(2,2,0),k,0,0)
    local initial=material(p)
    assert(initial==material(p))
    if k==1 then
        p.mask=16
        material(p)
        for _,l in ipairs(lines) do
            local x,y=(l[1]+l[3])/2,(l[2]+l[4])/2
            assert(abs(x)>.08 or abs(y)>.059,"wood in centre of window")
        end
        p.mask=18
        p.closed=true
        local closed=material(p)
        p.closed=false
        assert(closed~=material(p))
    elseif k==3 then
        p.route={1,3,4,2}
        material(p)
    end
end
print("Wood palette, stable boards, open window and swinging door passed")

local images=0
ui.draw_image=function(path,x,y,w,h,r,g,b,alpha)
    assert(string.match(path,"^SenchWood/%d+%.png$"))
    assert(w>0 and h>0)
    if alpha>0 then images+=1 end
    return true
end
lines={}
for i=1,24 do hud() end
assert(loaded==72)
local front=candidate(vec(2,0,0),1,0,0)
local function pagesFor(mask)
    front.mask=mask
    pageBudget=720
    lines={}
    images=0
    draw(front,nil)
    hud()
    return images
end
assert(pagesFor(0)==72)
assert(pagesFor(16)==64)
assert(pagesFor(18)==56)
front.closed=true
assert(pagesFor(18)==72)
edit=front
assert(pagesFor(0)==0)
edit=nil
ui.draw_image=function() return false end
hud()
lines={}
pageBudget=720
draw(front,nil)
hud()
assert(loaded==0)
material(front)
print("Wall pages, window, door, edit grid and material fallback passed")
