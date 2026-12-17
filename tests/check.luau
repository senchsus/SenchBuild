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
frameKeys(117)
assert(active and draws>0)
frameKeys(1)
frameKeys(1)
assert(#pieces==1 and pieces[1].y==5)
frameKeys(69)
assert(edit==pieces[1])
frameKeys(1)
cz=.5
frameKeys(1)
frameKeys()
assert(edit==nil and pieces[1].mask==18)
cx=.5
frameKeys(69)
frameKeys(2)
frameKeys(69)
assert(edit==nil and pieces[1].mask==0)
frameKeys(46)
assert(#pieces==0)
frameKeys(51,82,1)
assert(pieces[1].k==3 and pieces[1].r==1)
frameKeys(8)
assert(#pieces==0)
print("Placement, drag, confirm, reset, delete, rotate and undo passed")
