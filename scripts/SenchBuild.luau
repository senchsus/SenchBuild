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
local grid={.35,.86,1,.72}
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
local function draw(p)
    if p~=edit then return end
    local n=size(p)
    local function at(x,y) return point(p,x/n,y/n,p.k==4) end
    for j=0,n-1 do
        for i=0,n-1 do
            local id=1+j*n+i
            local a,b,c,d=at(i,j),at(i+1,j),at(i+1,j+1),at(i,j+1)
            local fill=(p.k==3 and table.find(route,id)) and yellow or marked(draft,id) and {.65,.7,.76,.9} or blue
            panel(a,b,c,d,hover==id and yellow or white,fill,12,2)
            if marked(draft,id) then line(a,c,white) line(b,d,white) end
        end
    end
end
local pieces={}
-- Static world panels. Only use models the game reports as available, measured
-- in their own local coordinate system. Never move or freeze the player.
local models={"prop_am_plywood_01a","prop_am_scaffold_platform_01b","prop_am_wood_planks_01a"}
local model,loading,choice=nil,nil,0
local function measure(hash)
    local low,high=buffer.create(32),buffer.create(32)
    if not pcall(native,"MISC::GET_MODEL_DIMENSIONS","u64,buf,buf->",hash,low,high) then return end
    local function boundsVec(b)
        return vec(buffer.readf32(b,0),buffer.readf32(b,4),buffer.readf32(b,8))
    end
    local a,b=boundsVec(low),boundsVec(high)
    local d=sub(b,a)
    if not (d.x>=.84 and d.y>=.84 and d.x<=3.5 and d.y<=3.5
        and d.z>.008 and d.z<.34 and abs(a.x+b.x)<4 and abs(a.y+b.y)<4 and abs(b.z)<1) then return end
    return {hash=hash,w=d.x,l=d.y,x=(a.x+b.x)/2,y=(a.y+b.y)/2,z=b.z}
end
local allowPanels=false
local checkIn=0
local function loadPanel()
    if model and model.whole then return end
    if checkIn>0 and (model or not allowPanels) then checkIn-=1 return end
    checkIn=29
    local readyKinds=""
    for k=1,4 do
        if read("STREAMING::IS_MODEL_VALID","u64->b",vise.mm3_64("sb09_"..k.."_0")) then
            readyKinds..=tostring(k)
        end
    end
    if readyKinds~="" then
        if vise.log then vise.log("SenchBuild available forms="..readyKinds) end
        S=3.662112
        H=S*.72
        model={whole=true}
        loading=nil
        if vise.log then vise.log("SenchBuild: single-object pack available") end
        return
    end
    if model then return end
    if not allowPanels then
        loading=loading or {waiting=true,attempts=0}
        loading.attempts+=1
        if vise.log and (loading.attempts==1 or loading.attempts==8 or loading.attempts%60==0) then
            local wall=vise.mm3_64("sb09_1_0")
            local registered=read("STREAMING::IS_MODEL_IN_CDIMAGE","u64->b",wall)
            vise.log("SenchBuild: waiting for wood archetypes, wall in CD image="..tostring(registered).." checks="..loading.attempts)
        end
        return
    end
    if loading then
        loading.time+=1
        if read("STREAMING::HAS_MODEL_LOADED","u64->b",loading.hash) then
            model=measure(loading.hash)
            if model then
                local short,long=min(model.w,model.l),max(model.w,model.l)
                S=long>=1.8 and min(5,2*long,3*short) or min(3.9,3*short)
                H=S*.72
            end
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
-- Optional RAGE9 pack. Each form has its own archetype and collision.
local function formName(p)
    local key=p.route and table.concat(p.route) or tostring(p.mask)
    return "sb09_"..p.k.."_"..key..(p.closed and "c" or "")
end
local function layout(p,m)
    if abs(S-3.662112)<.001 then
        local name=formName(p)
        local hash=vise.mm3_64(name)
        if read("STREAMING::IS_MODEL_VALID","u64->b",hash) then
            return {{pos=vec(p.x,p.y,p.z),yaw=(p.r%4)*math.pi/2,pitch=0,hash=hash,form=name}}
        end
        if m.whole then
            if vise.log then vise.log("SenchBuild missing form: "..name) end
            return {}
        end
    end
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
        if p.mask==0 or (p.closed and door and p.mask==9*2^door) then
            sheet(point(p,.5,.5),p.r,math.pi/2,S,H)
        else
            -- Cover continuous runs with full sheets instead of one per cell.
            for x=0,2 do
                local u=(x+.5)/3
                local start
                for y=0,3 do
                    if y<3 and (solid(p,u,(y+.5)/3) or (p.closed and door==x and y<2)) then
                        start=start or y
                    elseif start then
                        local c=point(p,u,(start+y)/6)
                        if y-start==1 and m.w<m.l then
                            -- Turn a short lintel sideways; keep its ends inside the wall.
                            local f=axes[p.r+1]
                            local side=vec(f.y,-f.x,0)
                            local off=max(0,(m.l-S/3)/2)
                            c=add(add(c,side,(1-x)*off),up,(door==x and start==2) and max(0,1.96+m.w/2-5*H/6) or (1-start)*max(0,(m.w-H/3)/2))
                            for _,v in ipairs(centres(S/3,m.l)) do
                                local a=add(add(add(c,up,-m.x),side,v-m.y),f,m.z)
                                table.insert(out,{pos=a,yaw=((p.r+3)%4)*math.pi/2,pitch=0,roll=-math.pi/2,hash=m.hash})
                            end
                        else
                            sheet(c,p.r,math.pi/2,S/3,H*(y-start)/3)
                        end
                        start=nil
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
    elseif p.k==4 and (p.mask==3 or p.mask==5 or p.mask==10 or p.mask==12) then
        local turn=({[3]=2,[5]=1,[10]=3,[12]=0})[p.mask]
        sheet(point(p,.5,.5),p.r+turn,slope,S,diagonal)
    elseif not p.route and p.mask==0 then
        sheet(point(p,.5,.5),p.r,p.k==3 and slope or 0,S,p.k==3 and diagonal or S)
    else
        local n=2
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
local LIMIT=120
local retire={}
local function matches(h,hash)
    if type(h)~="string" or not vise.native.handle_valid(h)
        or not read("ENTITY::DOES_ENTITY_EXIST","h->b",h) then return false end
    local actual=read("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    return type(actual)=="string" and string.upper(actual)==string.upper(hash)
end
local function locate(t)
    local a=t.request or t.pos
    -- Some queries use the centre of the unrotated drawable, while
    -- GET_ENTITY_COORDS returns the anchor. Preflight both before spawning.
    if t.form and not t.anchorChecked then
        t.anchorChecked=true
        local low,high=buffer.create(32),buffer.create(32)
        if pcall(native,"MISC::GET_MODEL_DIMENSIONS","u64,buf,buf->",t.hash,low,high) then
            local function mid(i) return (buffer.readf32(low,i)+buffer.readf32(high,i))*.5 end
            local c=vec(mid(0),mid(4),mid(8))
            if dot(c,c)>.04 and dot(c,c)<16 then t.centerOffset=c end
        end
        if not t.centerOffset and t.form=="sb09_1_0" then t.centerOffset=vec(0,.045,H*.5) end
    end
    for i=1,t.centerOffset and 2 or 1 do
        local q=i==1 and a or add(a,t.centerOffset,1)
        for _,flag in ipairs({true,false}) do
            local h=read("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE","v3,f32,u64,u64,b->h",q.x,q.y,q.z,t.spec and .095 or .36,t.hash,0,flag)
            if matches(h,t.hash) then return h end
        end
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
    if p.swap then release(p.swap) p.swap=nil end
    if p.reserve then release(p.reserve) p.reserve=nil end
    if not p.tiles then return end
    for _,t in ipairs(p.tiles) do t.cancelled=true if t.handle then table.insert(retire,t) end end
    count-=#p.tiles
    p.tiles=nil
end
local function rebuild(p,tiles)
    tiles=tiles or layout(p,model)
    if #tiles==0 or count+#retire+#tiles-#(p.tiles or {})>LIMIT then return false end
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
    if t.form then
        read("ENTITY::SET_ENTITY_HAS_GRAVITY","h,b->",h,false)
        read("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,true,true,false)
    end
    read("ENTITY::SET_ENTITY_INVINCIBLE","h,b->",h,true)
    read("OBJECT::_SET_OBJECT_ENABLE_DAMAGE","h,b->",h,false)
    read("OBJECT::_SET_OBJECT_ENABLE_FRAGMENT_BREAKING","h,b->",h,false)
    if not pcall(native,"ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true) then return false end
    if not pcall(native,"ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,t.pitch,t.roll or 0,t.yaw,2,true) then return false end
    if not pcall(native,"ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,a.x,a.y,a.z,false,false,false,0) then return false end
    if not pcall(native,"ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,true,true,false) then return false end
    return read("ENTITY::GET_ENTITY_COLLISION_DISABLED","h->b",h)==false
end
-- Audit one nearby panel per tick. A streamed-out handle is never reused.
local auditIndex=0
local notice,ttl="",0
local function audit(a)
    if #pieces==0 or #pending>=1 then return end
    auditIndex=auditIndex%#pieces+1
    local p=pieces[auditIndex]
    if p.swap or not p.tiles or p.remaining~=0 or p.failed then return end
    local delta=sub(a,p)
    if dot(delta,delta)>18*18 then return end
    p.audit=(p.audit or 0)%#p.tiles+1
    local t=p.tiles[p.audit]
    if matches(t.handle,t.hash) then
        t.misses=0
        if t.form and not t.physicsChecked then
            local physics=read("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",t.handle)
            t.checks=(t.checks or 0)+1
            if physics==false and t.checks==1 then
                read("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",t.handle,false,false,false)
                read("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",t.handle,true,true,false)
                read("ENTITY::FREEZE_ENTITY_POSITION","h,b->",t.handle,true)
            end
            if physics~=false or t.checks>=12 then
                t.physicsChecked=true
                if vise.log then vise.log("SenchBuild "..t.form.." physics="..tostring(physics)) end
                if physics==false then notice,ttl="No physics: "..t.form,180 end
            end
        end
        if read("ENTITY::GET_ENTITY_COLLISION_DISABLED","h->b",t.handle) then
            read("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",t.handle,true,true,false)
        end
        return
    end
    t.misses=(t.misses or 0)+1
    if t.misses<2 then return end
    if t.handle and owned[t.handle]==t then owned[t.handle]=nil end
    table.remove(p.tiles,p.audit)
    table.insert(p.tiles,{pos=t.pos,pitch=t.pitch,roll=t.roll,yaw=t.yaw,hash=t.hash,form=t.form,piece=p})
    p.cursor=#p.tiles
    p.remaining=1
end
-- Hand props share the world spawn budget. A cancelled request can still
-- arrive later, so let the pump discard its own late result.
local toolsHeld={}
local handPed
local handSpecs={
    {"SKEL_L_Hand",{"prop_am_ped_clipboard_01a","prop_am_clipboard_01a"},.08,.025,-.025,-.4,0,1.55},
    {"SKEL_R_Hand",{"prop_am_pencil_01a"},.045,.012,-.01,0,1.1,.35},
}
local function clearHands()
    for _,t in ipairs(toolsHeld) do
        t.cancelled=true
        if t.handle and matches(t.handle,t.hash) then
            read("ENTITY::DETACH_ENTITY","h,b,b->",t.handle,false,false)
        end
        erase(t)
    end
    toolsHeld={}
    handPed=nil
end
local function plans(ped)
    if handPed==ped then return end
    clearHands()
    handPed=ped
    for _,spec in ipairs(handSpecs) do
        local bone=read("PED::GET_PED_BONE_INDEX","h,u32->i32",ped,vise.joaat(spec[1]))
        if not bone or bone<0 then continue end
        for _,name in ipairs(spec[2]) do
            local hash=vise.mm3_64(name)
            if read("STREAMING::IS_MODEL_VALID","u64->b",hash) then
                table.insert(toolsHeld,{spec=spec,hash=hash,bone=bone,ped=ped})
                break
            end
        end
    end
end
local function mount(t,h)
    local s=t.spec
    read("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,false,false)
    return pcall(native,"ENTITY::ATTACH_ENTITY_TO_ENTITY","h,h,i32,v3,v3,b,b,b,b,i32->",
        h,t.ped,t.bone,s[3],s[4],s[5],s[6],s[7],s[8],false,false,false,false,2)
end
local function requestHand()
    for _,t in ipairs(toolsHeld) do
        if t.sent then continue end
        local at=hand(t.ped,t.spec[1])
        if not at then t.sent=true continue end
        t.request=at
        if locate(t) then t.sent=true continue end
        local ok=read("VISE::_CREATE_OBJECT","u64,v3,b->i32",t.hash,at.x,at.y,at.z,false)
        if ok==1 then
            t.sent=true
            t.age=0
            table.insert(pending,t)
        else
            t.tries=(t.tries or 0)+1
            if t.tries>=3 then t.sent=true end
        end
        return true
    end
    return false
end
local cooldown=0
local function spawnLog(t,event)
    if not vise.log then return end
    local label=t.spec and t.spec[1] or t.form or (models[choice].." panel "..(t.piece.cursor-1))
    vise.log("SenchBuild "..label.." "..event.." ticks="..t.age)
end
local function pump(dt)
    if type(dt)=="number" and dt>.09 then cooldown=max(cooldown,4) end
    cooldown=max(0,cooldown-1)
    if #retire>0 then
        for _=1,min(2,#retire) do erase(table.remove(retire)) end
        return
    end
    for i=#pending,1,-1 do
        local t=pending[i]
        t.age+=1
        if t.form then t.elapsed=(t.elapsed or 0)+math.clamp(tonumber(dt) or 1/60,.001,.5) end
        if t.age>5 and t.age%((t.form and t.age<=36) and 2 or 4)~=0 then continue end
        local h=locate(t)
        if h and not owned[h] and not t.spec then
            local at=position("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
            local d=at and sub(at,t.request)
            if not d or dot(d,d)>.36^2 then h=nil end
        end
        if h and not owned[h] then
            if t.age>=36 then spawnLog(t,"late arrival") end
            owned[h]=t
            t.handle=h
            if t.cancelled then erase(t)
            elseif t.spec then
                if not mount(t,h) then spawnLog(t,'attach failed') erase(t) else spawnLog(t,'attach requested') end
            elseif t.piece.staging then
                read("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
                read("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,false,false)
                read("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,false)
                t.piece.remaining-=1
            elseif configure(t,h) then
                t.piece.remaining-=1
                if t.piece.remaining==0 then spawnLog(t,"ready") end
            else t.piece.failed="Collision failed" end
            table.remove(pending,i)
        elseif t.age==36 then
            local loaded=read("STREAMING::HAS_MODEL_LOADED","u64->b",t.hash)
            spawnLog(t,"waiting loaded="..tostring(loaded))
            if loaded==false and not t.cancelled then read("STREAMING::REQUEST_MODEL","u64->",t.hash) end
        elseif (t.form and (t.elapsed>=10 or t.age>=1200)) or (not t.form and t.age>=(t.spec and 44 or 200)) then
            spawnLog(t,t.cancelled and "cancelled" or "timeout")
            if t.piece then cooldown=20 end
            if not t.cancelled and t.piece then t.piece.failed="Spawn timeout" end
            table.remove(pending,i)
        end
    end
    if cooldown>0 or #pending>0 then return end
    if #pieces==0 and #toolsHeld==0 then return end
    for _,owner in ipairs(pieces) do
        local p=owner.swap or owner
        while p.tiles and not p.failed and p.cursor<=#p.tiles do
            local t=p.tiles[p.cursor]
            -- VISE::_CREATE_OBJECT requests the model asynchronously itself.
            -- An accepted request stays in pending until its handle arrives.
            -- Adjacent faces can have nearly identical origins. Reserve a
            -- vacant point before dispatch and move only the returned prop.
            local a
            for offset=0,3 do
                t.request=add(t.pos,up,.55+.8*offset)
                if not locate(t) then a=t.request break end
            end
            if not a then p.failed="Blocked spawn" return end
            cooldown=(t.form and (type(dt)~="number" or dt<=.045)) and 1 or 3
            local ok=read("VISE::_CREATE_OBJECT","u64,v3,b->i32",t.hash,a.x,a.y,a.z,t.form~=nil)
            if ok~=1 then
                cooldown=3
                t.tries=(t.tries or 0)+1
                if t.form and t.tries==1 and vise.log then vise.log("SenchBuild "..t.form.." spawn rejected: "..tostring(ok)) end
                if t.tries>30 then p.failed="Spawn unavailable" end
                return
            end
            t.age=0
            if t.form then spawnLog(t,"spawn accepted") end
            table.insert(pending,t)
            p.cursor+=1
            return
        end
    end
    if requestHand() then cooldown=3 end
end
if vise.on_unload then
    vise.on_unload(function()
        clearHands()
        for _,p in ipairs(pieces) do release(p) end
        for _,t in ipairs(retire) do erase(t) end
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
    q.edge,q.direction=edge,dir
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
        -- Aim anywhere along the lip, not just at its centre.
        local f=axes[dir+1]
        local side=vec(f.y,-f.x,0)
        miss=add(miss,side,-math.clamp(dot(miss,side),-S/2,S/2))
        local distance=dot(miss,miss)
        local direct=hit==p and dot(sub(add(cam,ray,aim(p,cam,ray,false) or 0),edge),axes[dir+1])> -S*.45
        if direct or (along>0 and distance<3.6 and dot(heading,f)>-.12 and ray.z>-.72)
            or (onRamp and dot(heading,axes[dir+1])>.5) then
            local weight=(direct and 1000 or onRamp and 500 or 200)-distance
            if weight>score then best,score=p,weight end
        end
    end
    if best then
        local _,dir=lip(best)
        local beyond=attach(best,k,r,false)
        local above=attach(best,k,r,true)
        if k==1 then return beyond end
        -- Looking up from underneath favours a canopy. 0 flips the choice.
        local canopy=k~=3 and ray.z>.22 and a.z<best.z+H*.7
        return canopy~=over and above or beyond
    end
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
    if p.edge then return end
    if p.groundSamples then
        for _,v in ipairs(p.groundSamples) do
            if abs(v.z-p.z)>.66 then continue end
            for _,a in ipairs(low) do
                if abs(a.x-v.x)<.001 and abs(a.y-v.y)<.001 then p.root=true return end
            end
        end
    end
    -- Limit native calls on a failed ground search. Preserve earlier probes on edits.
    p.probes=p.probes or {}
    for j=1,#low,max(1,math.ceil(#low/4)) do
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

local function wallAt(deck,r)
    return candidate(add(deck,axes[r+1],S/2),1,r,deck.z)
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
local edgeLabel='AUTO'
local kind,turn,level,base=1,0,0,nil
local waitRelease
local showGrid=false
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
-- Prepare only the missing handles. Keep both support and collisions live
-- until the replacement can be applied in a single script tick.
local function park(t)
    read("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",t.handle,false,false,false)
    read("ENTITY::SET_ENTITY_VISIBLE","h,b->",t.handle,false)
end
local function commitShape(p)
    local tx=p.swap
    if not tx or tx.remaining>0 and not tx.failed then return end
    p.swap=nil
    local function abort()
        release(tx)
        notice,ttl="Edit cancelled - original kept",120
    end
    if tx.failed then abort() return end
    local pool,used={},{}
    for _,list in ipairs({p.tiles,p.reserve and p.reserve.tiles or {},tx.tiles}) do
        for _,t in ipairs(list) do
            if owned[t.handle]~=t or not matches(t.handle,t.hash) then abort() return end
            table.insert(pool,t)
        end
    end
    local result=tx.result
    for _,t in ipairs(result) do
        for _,old in ipairs(p.tiles) do
            if used[old] or old.hash~=t.hash or old.pitch~=t.pitch or old.roll~=t.roll or old.yaw~=t.yaw then continue end
            local d=sub(t.pos,old.pos)
            if dot(d,d)<.000001 then
                used[old]=true
                t.handle=old.handle
                break
            end
        end
    end
    local idx=1
    for _,t in ipairs(result) do
        if t.handle then continue end
        while used[pool[idx]] or pool[idx].hash~=t.hash do idx+=1 end
        local old=pool[idx]
        used[old]=true
        t.handle=old.handle
        if not configure(t,t.handle) then
            for _,a in ipairs(p.tiles) do configure(a,a.handle) end
            if p.reserve then for _,a in ipairs(p.reserve.tiles) do park(a) end end
            abort()
            return
        end
        read("ENTITY::SET_ENTITY_VISIBLE","h,b->",t.handle,true)
    end
    local spare={}
    for _,old in ipairs(pool) do
        if used[old] then continue end
        park(old)
        if #spare<6 and old.hash==model.hash then old.piece=p table.insert(spare,old)
        else table.insert(retire,old) count-=1 end
    end
    p.reserve=#spare>0 and {tiles=spare} or nil
    for _,t in ipairs(result) do owned[t.handle]=t t.piece=p end
    p.tiles,p.cursor=result,#result+1
    local q=tx.shape
    p.mask,p.closed,p.r,p.route=q.mask,q.closed,q.r,q.route
    joints(p)
    report(collapse())
end
local function changeShape(p,q)
    if p.swap or p.remaining~=0 or p.failed then return false end
    local result=layout(q,model)
    if #result==0 then return false end
    for _,other in ipairs(pieces) do
        if other~=p and other.reserve and not other.swap then
            release(other.reserve)
            other.reserve=nil
        end
    end
    if p.reserve then
        for _,t in ipairs(p.reserve.tiles) do
            if not matches(t.handle,t.hash) then release(p.reserve) p.reserve=nil break end
        end
    end
    local have=0
    for _,list in ipairs({p.tiles,p.reserve and p.reserve.tiles or {}}) do
        for _,t in ipairs(list) do
            if t.hash==result[1].hash then have+=1 end
        end
    end
    local extra=max(0,#result-have)
    if count+#retire+extra>LIMIT then return false end
    local tx={shape=q,result=result,staging=true,tiles={},cursor=1,remaining=extra}
    for i=1,extra do
        local t=result[have+i]
        table.insert(tx.tiles,{pos=t.pos,hash=t.hash,form=t.form,piece=tx})
    end
    count+=extra
    p.swap=tx
    commitShape(p)
    return true
end
local function finish()
    if edit.k==3 then
        if #route==1 then status="Select 2-4 adjacent tiles" return end
        draft=#route>0 and routeMask(route) or 0
    end
    if valid(edit,draft) then
        local q=table.clone(edit)
        q.mask=draft
        q.closed=doorColumn(q)~=nil
        if q.k==3 then
            q.route=#route>0 and table.clone(route) or nil
            q.r=rotation
        end
        if not changeShape(edit,q) then
            status="Building or panel limit"
            return
        end
        edit=nil
        paint=nil
    else
        status="Keep at least one tile"
    end
end
-- Terrain samples are cached only for the current neighbourhood.
local previewPiece,age=nil,0
local function fitGround(p,playerZ)
    -- Only free placements reach this path. Prefer nearby shared edges.
    local probes={}
    local highest,lowest
    local samples=p.k==1 and {{0,0},{.5,0},{1,0}} or
        {{0,0},{1,0},{1,1},{0,1},{.5,.5}}
    for _,uv in ipairs(samples) do
        local v=point(p,uv[1],uv[2],true)
        local g=terrain(v.x,v.y,playerZ)
        if g and abs(g-playerZ)<H*.49 then
            table.insert(probes,vec(v.x,v.y,g))
            highest=max(highest or g,g)
            lowest=min(lowest or g,g)
        end
    end
    if not highest then return end
    p.groundSamples=probes
    local desired=highest+(highest-lowest>.025 and .035 or 0)
    local best=.68
    for _,q in ipairs(pieces) do
        local dz=abs(q.z-desired)
        if dz<best and abs(q.x-p.x)<=S+.01 and abs(q.y-p.y)<=S+.01 then
            if q.z>=highest-.09 or (q.x==p.x and q.y==p.y) then
                desired=q.z
                best=0
            end
        end
    end
    p.z=desired
    p.probes={}
    for _,v in ipairs(probes) do
        p.probes[string.format("%.3f/%.3f",v.x,v.y)]=v.z
    end
end
local function drawGrid(p,allowed,extra)
    local color=allowed and cyan or red
    local corners={point(p,0,0),point(p,1,0),point(p,1,1),point(p,0,1)}
    for j,a in ipairs(corners) do
        local b=corners[j%4+1]
        line(a,b,{.015,.035,.06,.85},4.4)
        line(a,b,color,2.4)
        if p.k==4 then line(a,point(p,.5,.5),color,1.4) end
    end
    if p.groundSamples then
        for _,v in ipairs(p.groundSamples) do
            if p.z-v.z>.14 then line(v,vec(v.x,v.y,p.z),grid,1.7) end
        end
    end
    if extra then
        line(point(p,.5,0),point(p,.5,1),grid,1)
        line(point(p,0,.5),point(p,1,.5),grid,1)
    end
    if p.k==3 then
        local tip=point(p,.5,.72)
        line(point(p,.5,.32),tip,color,2)
        line(point(p,.39,.59),tip,color,2)
        line(point(p,.61,.59),tip,color,2)
    end
    if p.edge then
        local f=axes[p.direction+1]
        local side=vec(f.y,-f.x,0)
        line(add(p.edge,side,-S*.48),add(p.edge,side,S*.48),allowed and yellow or red,3)
    end
end
local function tick(dt)
    lines={}
    ttl-=1
    status=ttl>0 and notice or ""
    if pressed(90) then
        active=not active
        if not active then clearHands() end
        edit=nil
        paint=nil
    end
    if active and (not model or (not model.whole and #pieces==0 and #pending==0 and #retire==0)) then
        local previous=model
        loadPanel()
        if previous~=model then previewPiece=nil end
    end
    pump(dt)
    for i=#pieces,1,-1 do
        local p=pieces[i]
        if p and p.swap and (p.swap.remaining==0 or p.swap.failed) then
            commitShape(p)
            if edit and not table.find(pieces,edit) then edit=nil end
            break
        end
        if p and p.failed then
            notice,ttl=p.failed,180
            if vise.log then vise.log("SenchBuild: "..notice) end
            destroy(i)
            if edit and not table.find(pieces,edit) then edit=nil end
            waitRelease=true
            break
        end
    end
    if not active and #pieces==0 and ready and hint==0 then return end
    local ped=read("PLAYER::PLAYER_PED_ID","->h")
    if not ped or not vise.native.handle_valid(ped) or read("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,true,false,false) then
        if handPed then clearHands() end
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
        building+=p.swap and p.swap.remaining or p.remaining or 0
        if dist<900 then
            local t=aim(p,cam,forward,false)
            if t and t<nearest then nearest,target=t,idx end
        end
    end
    if pressed(85) and door and not edit and model then
        local q=table.clone(door)
        q.closed=not door.closed
        if not changeShape(door,q) then status="Building or panel limit" end
    end
    if not active then return end
    if building>0 and ttl<=0 then status="Building "..building end
    if not model then status=not allowPanels and "Waiting for wood pack | O: legacy" or loading and "Loading wood" or "No panel - O retry" end
    if pressed(79) and #pieces==0 and #pending==0 and #retire==0 then
        allowPanels=true
        checkIn=0
        if not model or choice>=#models then choice=0 end
        loading,model,previewPiece=nil,nil,nil
        waitRelease=true
        return
    end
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
        if pieces[target].swap or pieces[target].remaining~=0 then status='Building' return end
        edit=pieces[target]
        draft=edit.mask
        route=table.clone(edit.route or {})
        rotation=edit.r
        return
    end
    if pressed(46) and target then report(destroy(target)) return end
    if pressed(56) and #pieces>0 then report(destroy(#pieces)) return end
    for i=1,4 do if pressed(48+i) then kind=i end end
    if pressed(55) then turn=(turn+1)%4 end
    if pressed(33) then level=min(10,level+1) end
    if pressed(34) then level=max(-10,level-1) end
    if pressed(36) then level=0 end
    local z=base+snap(a.z-base,H)+H*level
    local r=(floor(yaw/(math.pi/2)+.5)+turn)%4
    if pressed(189) then showGrid=not showGrid end
    local spot=add(a,flat,math.clamp(4+pitch*4,1,8))
    if pitch<-.15 then
        local t=(z-cam.z)/forward.z
        if t>0 and t<13 then spot=add(cam,forward,t) end
    end
    local ghost=level==0 and snapRamp(a,forward,flat,pieces[target],kind,r,over) or nil
    if not ghost and level==0 then ghost=deckSnap(a,r,kind,pitch) end
    if ghost then z=ghost.z else ghost=candidate(spot,kind,r,z) ghost.free=level==0 end
    if ghost.edge then
        local step=dot(sub(ghost,ghost.edge),axes[ghost.direction+1])
        edgeLabel=kind==1 and "LIP" or step<0 and "OVER" or "AHEAD"
    else edgeLabel=over and "FLIP" or "AUTO" end
    age+=1
    if not previewPiece or not same(ghost,previewPiece.source or previewPiece) or ghost.free~=previewPiece.free or ghost.r~=previewPiece.r or ghost.direction~=previewPiece.direction or age>45 then
        if ghost.free then
            ghost.source=table.clone(ghost)
            fitGround(ghost,a.z)
        end
        joints(ghost)
        previewPiece,age=ghost,0
    else ghost=previewPiece end
    local reason
    if not model then reason=status
    elseif model.whole and not read("STREAMING::IS_MODEL_VALID","u64->b",vise.mm3_64(formName(ghost))) then reason="Missing "..formName(ghost)
    elseif building>=40 or #retire>10 then reason="Wait"
    elseif count>=LIMIT then reason="Panel limit"
    elseif not supported(ghost) then reason="No support" end
    for _,p in ipairs(pieces) do if same(p,ghost) then reason="Occupied" break end end
    if reason~="Occupied" then
        drawGrid(ghost,not reason,showGrid)
    end
    if ttl<=0 then
        if reason and building==0 then status=reason
        elseif ghost.edge then status=(building>0 and ("Build "..building.."  ") or "").."Edge locked" end
    end
    if click and vise.log then
        vise.log("SenchBuild placement "..names[kind].." "..(reason or (waitRelease and "release button" or "queued")))
    end
    if reason=="Wait" and down(1) then waitRelease=true end
    if down(1) and not waitRelease and not reason then
        if not rebuild(ghost) then status="Panel limit" waitRelease=true return end
        table.insert(pieces,ghost)
        register(ghost)
        previewPiece=nil
    end
end
if vise.log then vise.log("SenchBuild 0.9.8 loaded | Z - Build") end
vise.on_tick(tick)
ui.on_hud(function()
    if not active and hint>0 then
        ui.draw_rect(26,80,330,38,.02,.06,.12,.92,6)
        ui.draw_text(40,90,"SenchBuild 0.9.8 loaded  |  Z - Build",.4,.88,1,1)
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
    ui.draw_rect(26,h-128,536,91,.02,.06,.12,.92,6)
    ui.draw_rect(26,h-128,4,91,.1,.78,1,1,1)
    ui.draw_text(42,h-118,string.format("%s  %s  %d/120   0: %s    %s",model and (model.whole and "WOOD" or "LEGACY") or "PACK",
        edit and "EDIT" or names[kind],count,edgeLabel,status),.4,.88,1,1)
    ui.draw_text(42,h-92,edit and "LMB/M Drag    RMB/N Reset    T Apply    9 Cancel"
        or "1 Wall   2 Floor   3 Ramp   4 Roof     7 Rotate    LMB/M Build    T Edit",1,1,1,1)
    ui.draw_text(42,h-66,edit and "5 / 6 Templates    7 Rotate ramp    U Door after edit" or string.format("Z Exit   PgUp/Dn %+d   Home 0   Del Remove   8 Undo   U Door   - Grid",level),.7,.8,.93,1)
end)
