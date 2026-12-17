-- SenchBuild | VISE 0.7.1 / 1.0.2.1
-- Coordinates in metres. A piece has an origin and two horizontal unit axes.
local S,H = 5,3.6
local floor,abs,min,max = math.floor,math.abs,math.min,math.max
local function vec(x,y,z) return {x=x,y=y,z=z} end
local function add(a,b,t) return vec(a.x+t*b.x,a.y+t*b.y,a.z+t*b.z) end
local function dot(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end
local function sub(a,b) return add(a,b,-1) end
local function snap(a,s) return floor(a/s+.5)*s end
local up = vec(0,0,1)
local axes = {vec(0,1,0),vec(-1,0,0),vec(0,-1,0),vec(1,0,0)}
local function frame(p)
    local f=axes[p.r+1]
    local u=vec(f.y,-f.x,0)
    local o=add(add(p,u,-S/2),f,p.k==1 and 0 or -S/2)
    return o,u,f
end
local function size(p) return p.k==1 and 3 or 2 end
local function index(p,x,y)
    if x<0 or y<0 or x>=1 or y>=1 then return nil end
    local n=size(p)
    return 1+floor(x*n)+n*floor(y*n)
end
local function marked(mask,i) return bit32.btest(mask,2^(i-1)) end
-- Ramp paths are ordered, starting at the low end. A turn gets a level landing.
local function adjacent(a,b)
    return abs((a-1)%2-(b-1)%2)+abs(floor((a-1)/2)-floor((b-1)/2))==1
end
local function routeStep(route,i)
    local n=#route
    if n>1 and route[n-1]==i then table.remove(route)
    elseif n==0 or (adjacent(route[n],i) and not table.find(route,i)) then table.insert(route,i) end
end
local function routeMask(route)
    local m=15
    for _,i in ipairs(route) do m-=2^(i-1) end
    return m
end
local function flight(route,i,x,y)
    local j=table.find(route,i)
    if not j or (#route<2) then return y end
    if j>1 and j<#route then return .5 end
    local dir=j==1 and route[2]-i or i-route[j-1]
    local u,v=x*2-(i-1)%2,y*2-floor((i-1)/2)
    local t=dir==1 and u or dir==-1 and 1-u or dir==2 and v or 1-v
    return (j==1 and 0 or .5)+t*.5
end
local function height(p,x,y,cell)
    if p.k==3 then
        if p.route then return flight(p.route,cell or index(p,x,y) or 1,x,y) end
        return y
    end
    if p.k~=4 then return 0 end
    if p.mask==0 then return min(x,y,1-x,1-y) end
    -- Four triangular planes. Opposite raised corners form a ridge.
    local function corner(i) return marked(p.mask,i) and 1 or 0 end
    local a,b,c,d=corner(1),corner(2),corner(3),corner(4)
    if a+d>=b+c then
        if x>=y then return a*(1-x)+b*(x-y)+d*y end
        return a*(1-y)+c*(y-x)+d*x
    end
    if x+y<=1 then return a*(1-x-y)+b*x+c*y end
    return b*(1-y)+c*(1-x)+d*(x+y-1)
end
-- Profiles for mirrored diagonal cuts, arches and short diagonal fences.
local function bounds(m,x)
    if m==200 then return 0,(1+2*x)/3 end
    if m==416 then return 0,1-2*x/3 end
    if m==11 then return 2*(1-x)/3,1 end
    if m==38 then return 2*x/3,1 end
    if m==63 then
        local edge=min(x,1-x)
        if edge<.12 then return 0,1 end
        return .47+.26*math.sqrt(max(0,1-((x-.5)/.38)^2)),1
    end
    if m==27 or m==54 then
        local t=m==27 and x or 1-x
        return t<.69 and .72-.45*(t/.69)^4 or 0,1
    end
    if m==456 then return 0,(1+x)/3 end
    if m==480 then return 0,(2-x)/3 end
end
local function doorColumn(p)
    if p.k==1 and not bounds(p.mask,.5) then
        for i=0,2 do
            if marked(p.mask,i+1) and marked(p.mask,i+4) and not marked(p.mask,i+7)
                and bit32.band(p.mask,7)==2^i then return i end
        end
    end
end
local function solid(p,x,y)
    local i=index(p,x,y)
    if not i then return false end
    if p.k==1 then
        local lo,hi=bounds(p.mask,x)
        if lo then return y>=lo and y<=hi end
    end
    return p.k==4 or not marked(p.mask,i)
end
local function point(p,x,y,flat,cell)
    local o,u,f=frame(p)
    local a=add(o,u,x*S)
    if p.k==1 then return add(a,up,y*H) end
    return add(add(a,f,y*S),up,flat and 0 or H*height(p,x,y,cell))
end
local function coords(p,a)
    local o,u,f=frame(p)
    local d=sub(a,o)
    return dot(d,u)/S,p.k==1 and d.z/H or dot(d,f)/S,dot(d,f)
end
-- Camera ray against wall, floor, ramp or roof. Editing uses the base of a roof.
local function aim(p,c,d,editing)
    local o,_,f=frame(p)
    if p.k==3 and p.route and not editing then
        local x,y=coords(p,c)
        local _,u=frame(p)
        local dx,dy=dot(d,u)/S,dot(d,f)/S
        local best,cell=19,nil
        for _,id in ipairs(p.route) do
            local h=height(p,x,y,id)
            local den=d.z-H*(height(p,x+dx,y+dy,id)-h)
            if abs(den)>.00001 then
                local t=(p.z+h*H-c.z)/den
                if t>.1 and t<best and t<=18 and index(p,x+t*dx,y+t*dy)==id then best,cell=t,id end
            end
        end
        if cell then return best,cell end
        return
    end
    if p.k==4 and not editing then
        -- Clip the ray to the roof bounds before looking for a surface crossing.
        local x,y=coords(p,c)
        local _,u=frame(p)
        local dx,dy=dot(d,u)/S,dot(d,f)/S
        local lo,hi=.1,18
        local function clip(v,r)
            if abs(r)<.00001 then return v>=0 and v<=1 end
            local a,b=-v/r,(1-v)/r
            lo,hi=max(lo,min(a,b)),min(hi,max(a,b))
            return lo<=hi
        end
        if not clip(x,dx) or not clip(y,dy) or not clip((c.z-p.z)/H,d.z/H) then return end
        local function gap(t)
            return c.z+t*d.z-p.z-H*height(p,x+dx*t,y+dy*t)
        end
        local a=lo
        for j=1,16 do
            local b=lo+(hi-lo)*j/16
            if gap(a)*gap(b)<=0 then
                for _=1,10 do
                    local mid=(a+b)*.5
                    if gap(a)*gap(mid)<=0 then b=mid else a=mid end
                end
                return a,index(p,x+a*dx,y+a*dy)
            end
            a=b
        end
        return
    end
    local normal=p.k==1 and f or (p.k==3 and add(up,f,-H/S) or up)
    local den=dot(d,normal)
    if abs(den)<.0001 then return end
    local t=dot(sub(o,c),normal)/den
    if t<.1 or t>18 then return end
    local x,y=coords(p,add(c,d,t))
    local i=index(p,x,y)
    if i and (editing or solid(p,x,y) or (p.closed and y<2/3 and floor(3*x)==doorColumn(p))) then return t,i end
end
local function same(a,b)
    return a.x==b.x and a.y==b.y and abs(a.z-b.z)<.001 and a.k==b.k
        and (a.k~=1 or a.r%2==b.r%2)
end
local function candidate(a,k,r,z)
    local x,y=(floor(a.x/S)+.5)*S,(floor(a.y/S)+.5)*S
    if k==1 then
        if r%2==0 then y=snap(a.y,S) else x=snap(a.x,S) end
    end
    return {x=x,y=y,z=z,k=k,r=r,mask=0}
end
local function valid(p,m)
    return m>=0 and m<(p.k==1 and 511 or 15) and floor(m)==m
end
local native=vise.native.call
local ui=vise.ui
local function read(name,sig,...)
    local ok,a,b,c=pcall(native,name,sig,...)
    if ok then return a,b,c end
end
local function position(name,sig,...)
    local x,y,z=read(name,sig,...)
    if z and x==x and y==y and z==z then return vec(x,y,z) end
end
local function hand(ped,name)
    local id=read("PED::GET_PED_BONE_INDEX","h,u32->i32",ped,vise.joaat(name))
    if id and id>=0 then return position("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE","h,i32->v3",ped,id) end
end
local cyan={.18,.88,1,.95}
local blue={.06,.4,.96,.78}
local white={1,1,1,1}
local red={1,.26,.16,.95}
local grid={.35,.86,1,.35}
local yellow={1,.86,.14,1}
local lines={}
local cam,forward,right,top,scale
local function project(a)
    local v=sub(a,cam)
    local depth=dot(v,forward)
    if depth<.12 then return nil end
    return dot(v,right)*scale/depth,-dot(v,top)*scale/depth
end
local function line(a,b,color,width)
    local da,db=dot(sub(a,cam),forward),dot(sub(b,cam),forward)
    if max(da,db)<.14 then return end
    if da<.14 then a=add(a,sub(b,a),(.14-da)/(db-da))
    elseif db<.14 then b=add(b,sub(a,b),(.14-db)/(da-db)) end
    local x,y=project(a)
    local u,v=project(b)
    if x and u and max(abs(x),abs(u),abs(y),abs(v))<64 then
        table.insert(lines,{x,y,u,v,color,width or 1.6})
    end
end
local function panel(a,b,c,d,color,fill,count,width)
    for j=1,count do
        line(add(a,sub(d,a),j/(count+1)),add(b,sub(c,b),j/(count+1)),fill,width)
    end
    line(a,b,color,2)
    line(b,c,color,2)
    line(c,d,color,2)
    line(d,a,color,2)
end
local edit,draft,hover,paint,route,rotation
local function triangle(a,b,c,col,fill)
    for i=1,14 do
        line(add(a,sub(b,a),i/14),add(a,sub(c,a),i/14),fill,3)
    end
    line(a,b,col,2) line(b,c,col,2) line(c,a,col,2)
end
local function draw(p,preview)
    if not preview and p~=edit then return end
    local editing=p==edit
    local n=size(p)
    local flat=editing and p.k==4
    local function at(x,y,id) return point(p,x/n,y/n,flat,id) end
    if not editing and p.k==4 then
        local mid=at(1,1)
        local corners={at(0,0),at(2,0),at(2,2),at(0,2)}
        for j=1,4 do
            triangle(mid,corners[j],corners[j%4+1],preview,blue)
        end
        return
    end
    for j=0,n-1 do
        for i=0,n-1 do
            local id=1+j*n+i
            if editing or p.k==4 or not marked(p.mask,id) then
                local a,b,c,d=at(i,j,id),at(i+1,j,id),at(i+1,j+1,id),at(i,j+1,id)
                local col=preview
                local fill=blue
                if editing then
                    col=hover==id and yellow or white
                    fill=(p.k==3 and table.find(route,id)) and yellow or marked(draft,id) and {.65,.7,.76,.9} or blue
                end
                panel(a,b,c,d,col,fill,editing and 24 or 7,editing and 5 or 3)
                if editing and marked(draft,id) then
                    line(a,c,white)
                    line(b,d,white)
                elseif not editing and p.k==1 then line(a,c,col,3) end
            end
        end
    end
end
local function plans(ped)
    local a=hand(ped,"SKEL_L_Hand")
    local b=hand(ped,"SKEL_R_Hand")
    if a then
        local function paper(x,y) return add(add(a,right,x*.43),top,y*.31) end
        panel(a,paper(1,0),paper(1,1),paper(0,1),white,blue,32,3)
        for i=1,2 do
            line(paper(i/3,0),paper(i/3,1),white,1)
            line(paper(0,i/3),paper(1,i/3),white,1)
        end
        line(paper(.1,.2),paper(.5,.8),white)
        line(paper(.5,.8),paper(.9,.2),white)
    end
    if b then
        local tip=add(add(b,right,-.12),top,.15)
        line(b,tip,yellow,4)
        line(tip,add(tip,top,.03),white,2)
    end
end
local pieces={}
-- Static world panels. Only use models the game reports as available, measured
-- in their own local coordinate system. Never move or freeze the player.
local models={"prop_am_pallet_01a","prop_am_plywood_01a","prop_am_pallet_02a",
    "prop_am_pallet_03a","prop_am_pallet_04a","prop_am_pallet_05a","prop_am_wood_planks_01a"}
local model,loading,choice=nil,nil,0
local function measure(hash)
    local low,high=buffer.create(32),buffer.create(32)
    if not pcall(native,"MISC::GET_MODEL_DIMENSIONS","u64,buf,buf->",hash,low,high) then return end
    local function boundsVec(b)
        return vec(buffer.readf32(b,0),buffer.readf32(b,4),buffer.readf32(b,8))
    end
    local a,b=boundsVec(low),boundsVec(high)
    local d=sub(b,a)
    if not (d.x>=.84 and d.y>=.84 and d.x<=2.56 and d.y<=2.56
        and d.z>.008 and d.z<.34 and abs(a.x+b.x)<4 and abs(a.y+b.y)<4 and abs(b.z)<1) then return end
    return {hash=hash,w=d.x,l=d.y,x=(a.x+b.x)/2,y=(a.y+b.y)/2,z=b.z}
end
local function loadPanel()
    if model then return end
    if loading then
        loading.time+=1
        if read("STREAMING::HAS_MODEL_LOADED","u64->b",loading.hash) then
            model=measure(loading.hash)
            if model and vise.log then vise.log("SenchBuild panel: "..models[choice].." "..model.w.." x "..model.l) end
            loading=nil
        elseif loading.time>180 then loading=nil end
        return
    end
    while choice<#models do
        choice+=1
        local hash=vise.mm3_64(models[choice])
        if read("STREAMING::IS_MODEL_VALID","u64->b",hash) then
            read("STREAMING::REQUEST_MODEL","u64->",hash)
            loading={hash=hash,time=0}
            return
        end
    end
end
local function centres(length,span)
    local n=math.ceil(length/span-.0001)
    local out={}
    for i=1,n do
        out[i]=n==1 and 0 or ((i-1)/(n-1)-.5)*(length-span)
    end
    return out
end
local function layout(p,m)
    local out={}
    local function sheet(center,r,pitch,width,length)
        local f=axes[r%4+1]
        local across=vec(f.y,-f.x,0)
        local along=vec(f.x*math.cos(pitch),f.y*math.cos(pitch),math.sin(pitch))
        local normal=vec(-f.x*math.sin(pitch),-f.y*math.sin(pitch),math.cos(pitch))
        local origin=add(add(add(center,across,-m.x),along,-m.y),normal,-m.z)
        for _,v in ipairs(centres(length,m.l)) do
            for _,u in ipairs(centres(width,m.w)) do
                local pos=add(add(origin,across,u),along,v)
                table.insert(out,{pos=pos,yaw=(r%4)*math.pi/2,pitch=pitch,hash=m.hash})
            end
        end
    end
    local slope=math.atan2(H,S)
    local diagonal=math.sqrt(S*S+H*H)
    if p.k==1 then
        local door=doorColumn(p)
        if p.mask==0 then
            sheet(point(p,.5,.5),p.r,math.pi/2,S,H)
        else
            for x=0,2 do
                for y=0,2 do
                    local u,v=(x+.5)/3,(y+.5)/3
                    if solid(p,u,v) or (p.closed and door==x and y<2) then
                        sheet(point(p,u,v),p.r,math.pi/2,S/3,H/3)
                    end
                end
            end
        end
    elseif p.k==4 and p.mask==0 then
        -- Four sloped faces. Narrow each successive row towards the ridge.
        for r=0,3 do
            local f=axes[r+1]
            for _,offset in ipairs(centres(diagonal/2,m.l)) do
                local t=.25+offset/diagonal
                local c=add(add(p,f,(t-.5)*S),up,t*H)
                sheet(c,r,slope,max(m.w,S*(1-2*t)+m.l*math.cos(slope)*.64),m.l)
            end
        end
    elseif not p.route and p.mask==0 then
        sheet(point(p,.5,.5),p.r,p.k==3 and slope or 0,S,p.k==3 and diagonal or S)
    else
        local n=p.k==4 and 4 or 2
        for j=0,n-1 do
            for i=0,n-1 do
                local x,y=(i+.5)/n,(j+.5)/n
                if not solid(p,x,y) then continue end
                local id=index(p,x,y)
                local h=height(p,x,y,id)
                local dx=height(p,x+.01,y,id)-h
                local dy=height(p,x,y+.01,id)-h
                local turn=abs(dx)>abs(dy) and (dx>0 and 3 or 1) or (dy<0 and 2 or 0)
                local tilt=max(abs(dx),abs(dy))>.001
                sheet(point(p,x,y,false,id),p.r+turn,tilt and slope or 0,S/n,(tilt and diagonal or S)/n)
            end
        end
    end
    return out
end
-- VISE queues creation without returning a handle. Only claim a fresh
-- matching object at the exact previously vacant request location.
local pending,owned={},{}
local count=0
local LIMIT=320
local function matches(h,hash)
    if type(h)~="string" or not vise.native.handle_valid(h)
        or not read("ENTITY::DOES_ENTITY_EXIST","h->b",h) then return false end
    local actual=read("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    return type(actual)=="string" and string.upper(actual)==string.upper(hash)
end
local function locate(t)
    local a=t.request or t.pos
    for _,flag in ipairs({true,false}) do
        local h=read("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE","v3,f32,u64,u64,b->h",a.x,a.y,a.z,.095,t.hash,0,flag)
        if matches(h,t.hash) then return h end
    end
end
local function erase(t)
    local h=t.handle
    if h and owned[h]==t then
        if matches(h,t.hash) then read("OBJECT::DELETE_OBJECT","buf->",buffer.fromstring(h)) end
        owned[h]=nil
        t.handle=nil
    end
end
local function release(p)
    if not p.tiles then return end
    for _,t in ipairs(p.tiles) do t.cancelled=true erase(t) end
    count-=#p.tiles
    p.tiles=nil
end
local function rebuild(p,tiles)
    tiles=tiles or layout(p,model)
    if #tiles==0 or count+#tiles-#(p.tiles or {})>LIMIT then return false end
    release(p)
    p.tiles=tiles
    p.cursor=1
    p.remaining=#tiles
    p.failed=nil
    count+=#tiles
    for _,t in ipairs(tiles) do t.piece=p end
    return true
end
local function configure(t,h)
    local a=t.pos
    if not pcall(native,"ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true) then return false end
    if not pcall(native,"ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,t.pitch,0,t.yaw,2,true) then return false end
    if not pcall(native,"ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,a.x,a.y,a.z,false,false,false,0) then return false end
    if not pcall(native,"ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,true,true,false) then return false end
    return read("ENTITY::GET_ENTITY_COLLISION_DISABLED","h->b",h)==false
end
-- Audit one nearby panel per tick. A streamed-out handle is never reused.
local auditIndex=0
local function audit(a)
    if #pieces==0 or #pending>=8 then return end
    auditIndex=auditIndex%#pieces+1
    local p=pieces[auditIndex]
    if not p.tiles or p.remaining~=0 or p.failed then return end
    local delta=sub(a,p)
    if dot(delta,delta)>18*18 then return end
    p.audit=(p.audit or 0)%#p.tiles+1
    local t=p.tiles[p.audit]
    if matches(t.handle,t.hash) then
        t.misses=0
        if read("ENTITY::GET_ENTITY_COLLISION_DISABLED","h->b",t.handle) then
            read("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",t.handle,true,true,false)
        end
        return
    end
    t.misses=(t.misses or 0)+1
    if t.misses<2 then return end
    if t.handle and owned[t.handle]==t then owned[t.handle]=nil end
    table.remove(p.tiles,p.audit)
    table.insert(p.tiles,{pos=t.pos,pitch=t.pitch,yaw=t.yaw,hash=t.hash,piece=p})
    p.cursor=#p.tiles
    p.remaining=1
end
local function pump()
    for i=#pending,1,-1 do
        local t=pending[i]
        t.age+=1
        local h=locate(t)
        if h and not owned[h] then
            owned[h]=t
            t.handle=h
            if t.cancelled then erase(t)
            elseif configure(t,h) then t.piece.remaining-=1
            else t.piece.failed="Collision failed" end
            table.remove(pending,i)
        elseif t.age>300 then
            if not t.cancelled then t.piece.failed="Spawn timeout" end
            table.remove(pending,i)
        end
    end
    local budget=3
    for _,p in ipairs(pieces) do
        while p.tiles and not p.failed and p.cursor<=#p.tiles do
            if budget==0 or #pending>=8 then return end
            local t=p.tiles[p.cursor]
            -- Adjacent faces can have nearly identical origins. Reserve a
            -- vacant point before dispatch and move only the returned prop.
            local a
            for offset=0,8 do
                t.request=add(t.pos,up,.24*offset)
                local busy=false
                for _,other in ipairs(pending) do
                    local d=sub(t.request,other.request)
                    if dot(d,d)<.04 then busy=true break end
                end
                if not busy and not locate(t) then a=t.request break end
            end
            if not a then p.failed="Blocked spawn" return end
            local ok=read("VISE::_CREATE_OBJECT","u64,v3,b->i32",t.hash,a.x,a.y,a.z,false)
            if ok~=1 then
                t.tries=(t.tries or 0)+1
                if t.tries>30 then p.failed="Spawn unavailable" end
                return
            end
            t.age=0
            table.insert(pending,t)
            p.cursor+=1
            budget-=1
        end
    end
end
if vise.on_unload then
    vise.on_unload(function()
        for _,p in ipairs(pieces) do release(p) end
    end)
end
-- The high end of a routed ramp follows its last run, including U turns.
local function lip(p)
    local r=p.r
    if p.route then
        local n=#p.route
        local d=p.route[n]-p.route[n-1]
        r=(r+(d==1 and 3 or d==-1 and 1 or d==2 and 0 or 2))%4
    end
    return add(add(p,axes[r+1],S/2),up,H),r
end
local function attach(p,k,r,over)
    local edge,dir=lip(p)
    local spot=edge
    if k~=1 then spot=add(edge,axes[dir+1],over and -S/2 or S/2) end
    local q=candidate(spot,k,k==1 and dir or r,edge.z)
    q.z=p.z+H
    return q
end
local function snapRamp(a,ray,heading,hit,k,r,over)
    local best,score=nil,0
    for _,p in ipairs(pieces) do
        if p.k~=3 then continue end
        local edge,dir=lip(p)
        local d=sub(edge,a)
        if dot(d,d)>100 then continue end
        local x,y=coords(p,a)
        local onRamp=x>=-.08 and x<=1.08 and y>=-.08 and y<=1.08 and
            abs(a.z-p.z-H*height(p,math.clamp(x,0,.999),math.clamp(y,0,.999)))<1.6
        local v=sub(edge,cam)
        local along=dot(v,ray)
        local miss=sub(v,vec(ray.x*along,ray.y*along,ray.z*along))
        local distance=dot(miss,miss)
        local direct=hit==p and dot(sub(add(cam,ray,aim(p,cam,ray,false) or 0),edge),axes[dir+1])> -S*.45
        if direct or (along>0 and distance<5 and dot(heading,axes[dir+1])>.35)
            or (onRamp and dot(heading,axes[dir+1])>.5) then
            local weight=(direct and 1000 or onRamp and 500 or 200)-distance
            if weight>score then best,score=p,weight end
        end
    end
    if best then return attach(best,k,r,over) end
end

local function terrain(x,y,z)
    local out=buffer.create(4)
    if read("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+1.35,out,buffer.create(16)) then
        local g=buffer.readf32(out,0)
        if g==g and abs(g)<3000 then return g end
    end
end
-- Sample each intact tile boundary at 1/12 of the horizontal or vertical module.
-- A single shared vertex does not carry a structure.
local function joints(p)
    local keys,low={},{}
    local n=size(p)
    local function sample(x,y,i,dx,dy)
        if not solid(p,x+dx*.0001,y+dy*.0001) then return end
        local a=point(p,x,y,false,i)
        local k=string.format("%d/%d/%d",math.round(a.x*12/S),math.round(a.y*12/S),math.round(a.z*12/H))
        if keys[k] then return end
        keys[k]=true
        if a.z<=p.z+.001 then table.insert(low,a) end
    end
    for j=0,n-1 do
        for i=0,n-1 do
            local id=1+j*n+i
            for q=0,12/n do
                local t=q*n/12
                for e=0,1 do
                    sample((i+t)/n,(j+e)/n,id,.5-t,.5-e)
                    sample((i+e)/n,(j+t)/n,id,.5-e,.5-t)
                end
            end
        end
    end
    p.keys=keys
    p.root=false
    -- Limit native calls on a failed ground search. Preserve earlier probes on edits.
    p.probes=p.probes or {}
    for j=1,#low,max(1,math.ceil(#low/12)) do
        local a=low[j]
        local key=string.format("%.3f/%.3f",a.x,a.y)
        local g=p.probes[key] or terrain(a.x,a.y,p.z)
        if g then
            p.probes[key]=g
            if abs(p.z-g)<=.66 then p.root=true break end
        end
    end
end
local occupied={}
local function connected(p,visit)
    local count={}
    for k in pairs(p.keys) do
        for _,q in ipairs(occupied[k] or {}) do
            if p~=q then
                count[q]=(count[q] or 0)+1
                if count[q]==2 and visit(q) then return true end
            end
        end
    end
    return false
end
local function register(p)
    for k in pairs(p.keys) do
        occupied[k]=occupied[k] or {}
        table.insert(occupied[k],p)
    end
end
local function supported(p)
    return p.root or connected(p,function() return true end)
end
local function collapse()
    occupied={}
    local queue,live={},{}
    local function enqueue(p)
        if not live[p] then live[p]=true table.insert(queue,p) end
    end
    for _,p in ipairs(pieces) do
        register(p)
        if p.root then enqueue(p) end
    end
    local j=1
    while j<=#queue do
        connected(queue[j],enqueue)
        j+=1
    end
    local lost=#pieces-#queue
    if lost>0 then
        occupied={}
        for i=#pieces,1,-1 do
            if live[pieces[i]] then register(pieces[i]) else release(pieces[i]) table.remove(pieces,i) end
        end
    end
    return lost
end
local function destroy(i)
    release(pieces[i])
    table.remove(pieces,i)
    return collapse()
end

-- Reserve complete groups before issuing a single world request.
local nextGroup=0
local function undoGroup()
    local last=pieces[#pieces]
    if not last then return 0 end
    if not last.group then return destroy(#pieces) end
    for i=#pieces,1,-1 do
        if pieces[i].group==last.group then release(pieces[i]) table.remove(pieces,i) end
    end
    return collapse()
end
local function buildSet(set)
    if not model then return "Loading wood" end
    local start=#pieces
    local cost=count
    local function reject(reason)
        for i=#pieces,start+1,-1 do table.remove(pieces,i) end
        occupied={}
        for _,q in ipairs(pieces) do register(q) end
        return reason
    end
    for _,p in ipairs(set) do
        local duplicate=false
        for _,q in ipairs(pieces) do
            if same(p,q) then duplicate=true break end
        end
        if duplicate then continue end
        joints(p)
        if not supported(p) then return reject("No support") end
        p.plan=layout(p,model)
        cost+=#p.plan
        if cost>LIMIT or #pieces>=192 or #p.plan==0 then return reject("Panel limit") end
        table.insert(pieces,p)
        register(p)
    end
    if start==#pieces then return "Already built" end
    nextGroup+=1
    for i=start+1,#pieces do
        local p=pieces[i]
        p.group=nextGroup
        p.assembling=true
        rebuild(p,p.plan)
        p.plan=nil
    end
    return "Queued "..(#pieces-start)
end
local function wallAt(deck,r)
    return candidate(add(deck,axes[r+1],S/2),1,r,deck.z)
end
local function boxAt(a,r,z)
    local deck=candidate(a,2,r,z)
    if max(abs(a.x-deck.x),abs(a.y-deck.y))>S/2-.55 then return "Move away from edge" end
    local set={deck}
    for i=0,3 do
        local w=wallAt(deck,(r+i)%4)
        if i==0 then w.mask=18 w.closed=false end
        table.insert(set,w)
    end
    table.insert(set,candidate(deck,2,r,z+H))
    table.insert(set,candidate(deck,4,r,z+H))
    return buildSet(set)
end
local function protectedRamp(q,r)
    local deck=candidate(q,2,r,q.z)
    return buildSet({deck,candidate(deck,3,r,q.z),wallAt(deck,(r+1)%4),wallAt(deck,(r+3)%4)})
end
local function bridge(a,r,z)
    local origin=candidate(a,2,r,z)
    local set={origin}
    for i=1,3 do table.insert(set,candidate(add(origin,axes[r+1],S*i),2,r,z)) end
    return buildSet(set)
end
-- Extend the current deck, rather than snapping through it to the terrain.
local function deckSnap(a,r,k,pitch)
    local deck=candidate(a,2,r,a.z)
    for _,q in ipairs(pieces) do
        if q.k==2 and q.x==deck.x and q.y==deck.y and abs(q.z-a.z)<1.45 then
            if k==1 then return wallAt(q,r) end
            if k==2 and pitch>-.78 then return candidate(add(q,axes[r+1],S),2,r,q.z) end
            if k==4 and pitch>.25 then return candidate(q,4,r,q.z+H) end
        end
    end
end
local active,over=false,false
local kind,turn,level,base=1,0,0,nil
local waitRelease
local showGrid=true
local function down(k)
    local key=vise.input.is_key_down
    return key(k) or (k==1 and key(77)) or (k==2 and key(78))
end
local hint=0
local ready=false
local held={}
local function pressed(k)
    local was=held[k]
    held[k]=down(k)
    return held[k] and not was
end
local names={"Wall","Floor","Ramp","Roof"}
local status=""
local notice,ttl="",0
local function report(n)
    if n>0 then notice,ttl="Collapsed: "..n,100 end
end
-- Keys 5/6 browse templates. The free selection grid remains available.
local patterns={
    {0,8,16,32,40,9,18,36,41,44,63,27,54,200,416,11,38,448,504,472,496,219,438},
    {0,1,2,4,8,3,12,5,10,7,11,13,14,6,9},
    {{},{1,3},{2,4},{1,2,4},{2,1,3},{1,3,4,2},{2,4,3,1}},
    {0,1,2,4,8,3,12,5,10,6,9,7,11,13,14},
}
local function browse(k,delta)
    local list=patterns[k]
    local current=1
    for i,shape in ipairs(list) do
        if k==3 then
            if table.concat(shape)==table.concat(route) then current=i break end
        elseif shape==draft then current=i break end
    end
    local nextShape=list[(current-1+delta)%#list+1]
    if k==3 then route=table.clone(nextShape) draft=0 else draft=nextShape end
    paint=nil
end
local function finish()
    if edit.k==3 then
        if #route==1 then status="Select 2-4 adjacent tiles" return end
        draft=#route>0 and routeMask(route) or 0
    end
    if valid(edit,draft) then
        local prior=table.clone(edit)
        edit.mask=draft
        edit.closed=doorColumn(edit)~=nil
        if edit.k==3 then
            edit.route=#route>0 and table.clone(route) or nil
            edit.r=rotation
        end
        if not rebuild(edit) then
            edit.mask,edit.closed,edit.route,edit.r=prior.mask,prior.closed,prior.route,prior.r
            status="Panel limit"
            return
        end
        joints(edit)
        report(collapse())
        edit=nil
        paint=nil
    else
        status="Keep at least one tile"
    end
end
-- Terrain samples are cached only for the current neighbourhood.
local patch,ox,oy,oz={},nil,nil,nil
local previewPiece,age=nil,0
local function drawGrid(a,z,ghost,allowed)
    local x,y=snap(a.x,S),snap(a.y,S)
    if x~=ox or y~=oy or z~=oz then
        patch,ox,oy,oz={},x,y,z
    end
    local probes=6
    local function node(i,j)
        local k=i*32+j
        if not patch[k] and probes>0 then
            local u,v=x+i*S,y+j*S
            local g=terrain(u,v,z)
            patch[k]=vec(u,v,(g and abs(g-z)<1.25 and g or z)+.045)
            probes-=1
        end
        return patch[k] or vec(x+i*S,y+j*S,z+.045)
    end
    for ring=0,4 do
        for i=-ring,ring do
            for j=-ring,ring do
                if max(abs(i),abs(j))==ring then
                    local col={.24,.81,1,.48-ring*.085}
                    local v=node(i,j)
                    if i<4 then line(v,node(i+1,j),col,1.3) end
                    if j<4 then line(v,node(i,j+1),col,1.3) end
                end
            end
        end
    end
    local col=allowed and cyan or red
    local corners={point(ghost,0,0,true),point(ghost,1,0,true),point(ghost,1,1,true),point(ghost,0,1,true)}
    for j,v in ipairs(corners) do
        local b=corners[j%4+1]
        line(v,b,col,3)
        line(v,add(v,sub(b,v),.1),white,5)
        if ghost.k~=1 then line(v,add(v,up,H),grid,1) end
    end
    if ghost.k==3 then
        local tip=point(ghost,.5,.8)
        line(point(ghost,.5,.2),tip,white,4)
        line(point(ghost,.35,.64),tip,white,4)
        line(point(ghost,.65,.64),tip,white,4)
    end
end
local function tick()
    lines={}
    ttl-=1
    status=ttl>0 and notice or ""
    if pressed(90) then
        active=not active
        edit=nil
        paint=nil
    end
    if active and not model then loadPanel() end
    pump()
    local unfinished={}
    for _,q in ipairs(pieces) do
        if q.assembling and q.remaining>0 then unfinished[q.group]=true end
    end
    for _,q in ipairs(pieces) do
        if q.assembling and not unfinished[q.group] then q.assembling=nil end
    end
    for i=#pieces,1,-1 do
        local p=pieces[i]
        if p and p.failed then
            notice,ttl=p.failed,180
            if vise.log then vise.log("SenchBuild: "..notice) end
            if p.group and p.assembling then
                local group=p.group
                for j=#pieces,1,-1 do
                    if pieces[j].group==group then release(pieces[j]) table.remove(pieces,j) end
                end
                collapse()
            else destroy(i) end
            if edit and not table.find(pieces,edit) then edit=nil end
            waitRelease=true
            break
        end
    end
    if not active and #pieces==0 and ready and hint==0 then return end
    local ped=read("PLAYER::PLAYER_PED_ID","->h")
    if not ped or not vise.native.handle_valid(ped) or read("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,true,false,false) then
        return
    end
    if not ready then ready=true hint=300 end
    hint=max(0,hint-1)
    if not active and #pieces==0 then return end
    local a=position("ENTITY::GET_ENTITY_COORDS","h,b->v3",ped,true)
    cam=position("CAMERA::GET_GAMEPLAY_CAM_COORD","->v3")
    local pitch,_,yaw=read("CAMERA::GET_GAMEPLAY_CAM_ROT","i32->v3",2)
    if not a or not cam or not yaw then return end
    local fov=read("CAMERA::GET_GAMEPLAY_CAM_FOV","->f32") or 55
    if fov<15 or fov>120 then fov=55 end
    scale=.5/math.tan(math.rad(fov)*.5)
    right=vec(math.cos(yaw),math.sin(yaw),0)
    local flat=vec(-right.y,right.x,0)
    forward=add(add(vec(0,0,0),flat,math.cos(pitch)),up,math.sin(pitch))
    top=add(add(vec(0,0,0),up,math.cos(pitch)),flat,-math.sin(pitch))
    audit(a)
    if not base then base=terrain(a.x,a.y,a.z) or a.z end
    if active and pressed(48) then over=not over end
    local nearest,target=19,nil
    local door,range=nil,3.8
    local building=0
    for idx,p in ipairs(pieces) do
        local delta=sub(a,p)
        local dist=dot(delta,delta)
        if dist<36 and not edit then
            local column=doorColumn(p)
            if column then
                local deltaDoor=sub(a,point(p,(column+.5)/3,0))
                local distance=math.sqrt(dot(deltaDoor,deltaDoor))
                if distance<range then door,range=p,distance end
            end
        end
        building+=p.remaining or 0
        if dist<900 then
            local t=aim(p,cam,forward,false)
            if t and t<nearest then nearest,target=t,idx end
        end
    end
    if pressed(85) and door and not edit and model then
        door.closed=not door.closed
        if not rebuild(door) then door.closed=not door.closed end
    end
    if not active then return end
    if building>0 and ttl<=0 then status="Building "..building end
    if not model then status=loading and "Loading wood" or "No panel - O retry" end
    if pressed(79) and not model then choice=0 loading=nil end
    read("PLAYER::DISABLE_PLAYER_FIRING","i32,b->",0,true)
    plans(ped)
    local click,reset,e=pressed(1),pressed(2),pressed(84)
    if not down(1) then waitRelease=false end
    if edit then
        waitRelease=down(1)
        local _,id=aim(edit,cam,forward,true)
        hover=id
        if pressed(57) or dot(sub(a,edit),sub(a,edit))>225 then edit=nil paint=nil return end
        if pressed(53) then browse(edit.k,-1) end
        if pressed(54) then browse(edit.k,1) end
        if reset then draft=0 paint=nil route={} rotation=edit.r end
        if edit.k==3 then
            if pressed(55) then rotation=(rotation+1)%4 end
            if click and id then route={} paint=true draft=0 end
            if paint and down(1) and id then routeStep(route,id) end
            status="Ramp "..table.concat(route,">").." R "..rotation*90
        else
            if click and id then paint=not marked(draft,id) end
            if paint~=nil and down(1) and id and marked(draft,id)~=paint then
                draft=bit32.bxor(draft,2^(id-1))
            end
        end
        draw(edit,nil)
        if e or (paint~=nil and not down(1)) then paint=nil finish() end
        return
    end
    if e and target then
        edit=pieces[target]
        draft=edit.mask
        route=table.clone(edit.route or {})
        rotation=edit.r
        return
    end
    if pressed(46) and target then report(destroy(target)) return end
    if pressed(56) and #pieces>0 then report(undoGroup()) return end
    for i=1,4 do if pressed(48+i) then kind=i end end
    if pressed(55) then turn=(turn+1)%4 end
    if pressed(33) then level=min(10,level+1) end
    if pressed(34) then level=max(-10,level-1) end
    if pressed(36) then level=0 end
    local z=base+snap(a.z-base,H)+H*level
    local r=(floor(yaw/(math.pi/2)+.5)+turn)%4
    if pressed(80) then notice,ttl=boxAt(a,r,z),90 return end
    if pressed(188) then notice,ttl=bridge(a,r,z),90 return end
    if pressed(189) then showGrid=not showGrid end
    local spot=add(a,flat,math.clamp(4+pitch*4,1,8))
    if pitch<-.15 then
        local t=(z-cam.z)/forward.z
        if t>0 and t<13 then spot=add(cam,forward,t) end
    end
    local ghost=level==0 and snapRamp(a,forward,flat,pieces[target],kind,r,over) or nil
    if not ghost and level==0 then ghost=deckSnap(a,r,kind,pitch) end
    if ghost then z=ghost.z else ghost=candidate(spot,kind,r,z) end
    if pressed(190) then
        local ramp=level==0 and snapRamp(a,forward,flat,pieces[target],3,r,false)
        notice,ttl=protectedRamp(ramp or candidate(spot,3,r,z),r),90
        return
    end
    age+=1
    if not previewPiece or not same(ghost,previewPiece) or ghost.r~=previewPiece.r or age>45 then
        joints(ghost)
        previewPiece,age=ghost,0
    else ghost=previewPiece end
    local reason
    if not model then reason=status
    elseif #pieces>=192 then reason="Limit"
    elseif not supported(ghost) then reason="No support" end
    for _,p in ipairs(pieces) do if same(p,ghost) then reason="Occupied" break end end
    if reason~="Occupied" then
        if showGrid then drawGrid(a,z,ghost,not reason) end
        draw(ghost,reason and red or cyan)
    end
    if reason and ttl<=0 and building==0 then status=reason end
    if down(1) and not waitRelease and not reason then
        if not rebuild(ghost) then status="Panel limit" return end
        table.insert(pieces,ghost)
        register(ghost)
        previewPiece=nil
    end
end
if vise.log then vise.log("SenchBuild 0.7 loaded | Z - Build") end
vise.on_tick(tick)
ui.on_hud(function()
    if not active and hint>0 then
        ui.draw_rect(26,80,330,38,.02,.06,.12,.92,6)
        ui.draw_text(40,90,"SenchBuild 0.7 loaded  |  Z - Build",.4,.88,1,1)
    end
    if not active and #lines==0 then return end
    local w,h=ui.viewport_size()
    for _,l in ipairs(lines) do
        local c=l[5]
        ui.draw_line(w*.5+h*l[1],h*(.5+l[2]),w*.5+h*l[3],h*(.5+l[4]),c[1],c[2],c[3],c[4],l[6])
    end
    if not active then return end
    local x,y=w*.5,h*.5
    ui.draw_line(x-5,y,x+5,y,1,1,1,1,2)
    ui.draw_line(x,y-5,x,y+5,1,1,1,1,2)
    ui.draw_rect(26,h-156,536,119,.02,.06,.12,.92,6)
    ui.draw_rect(26,h-156,4,119,.1,.78,1,1,1)
    ui.draw_text(42,h-146,"P Box   , Bridge   . Protected ramp   - Grid   8 Undo",.9,.8,.55,1)
    ui.draw_text(42,h-118,string.format("3D  %s  %d/320   0: %s    %s",
        edit and "EDIT" or names[kind],count,over and "OVER" or "AHEAD",status),.4,.88,1,1)
    ui.draw_text(42,h-92,edit and "LMB/M Drag    RMB/N Reset    T Apply    9 Cancel"
        or "1 Wall   2 Floor   3 Ramp   4 Roof     7 Rotate    LMB/M Build    T Edit",1,1,1,1)
    ui.draw_text(42,h-66,edit and "5 / 6 Templates    7 Rotate ramp    U Door after edit" or string.format("Z Exit   PgUp/Dn %+d   Home 0   Del Remove   8 Undo   U Door",level),.7,.8,.93,1)
end)
