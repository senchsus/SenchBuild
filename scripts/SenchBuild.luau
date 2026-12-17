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
    return a.x==b.x and a.y==b.y and a.z==b.z and a.k==b.k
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
local function resolve(p,old,a)
    local x,y,b=coords(p,a)
    if p.k==1 then
        local _,_,before=coords(p,old)
        if x>=0 and x<1 and before*b<=0 and before~=b then
            for _,dy in ipairs({.15,1.55}) do
                local i=index(p,x,y+dy/H)
                if i and (solid(p,x,y+dy/H) or (p.closed and y+dy/H<2/3 and floor(3*x)==doorColumn(p))) then
                    local _,_,f=frame(p)
                    return add(a,f,(before>0 and .12 or -.12)-b)
                end
            end
        end
    else
        local i=index(p,x,y)
        if i and solid(p,x,y) then
            local z=p.z+H*height(p,x,y)
            if old.z>=z-.44 and a.z<=z and a.z>=z-.65 then return vec(a.x,a.y,z) end
        end
    end
    return a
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
-- Original pine palette. Plank coordinates stay attached to the piece.
local pine={
    {.55,.48,.41,1},{.74,.69,.59,1},{.34,.27,.19,1},
    {.42,.35,.29,1},{.70,.63,.54,1},{.73,.64,.52,1},
}
local edge={.25,.18,.14,1}
local sun={.86,.75,.59,.96}
local grain={.41,.21,.12,.58}
local rope={.68,.54,.34,1}
local function mix(a,b,t) return add(a,sub(b,a),t) end
local screenHeight=1080
local function plank(a,b,c,d,seed,detail)
    -- a -> b along the grain. Sweep across the length to fill trapezoids.
    local col=pine[1+seed%#pine]
    local ax,ay=project(a)
    local bx,by=project(b)
    local cx,cy=project(c)
    local dx,dy=project(d)
    if ax and bx and cx and dx then
        if min(ax,bx,cx,dx)>1.5 or max(ax,bx,cx,dx)<-1.5
            or min(ay,by,cy,dy)>.53 or max(ay,by,cy,dy)<-.53 then return end
    end
    local function span(x,y,u,v)
        if not x or not u then return 44 end
        return math.sqrt((x-u)^2+(y-v)^2)*screenHeight
    end
    local width=max(span(ax,ay,dx,dy),span(bx,by,cx,cy))
    local count=math.clamp(math.ceil(width/6),2,detail and 22 or 6)
    local step=math.clamp(width/count+1,1,16)
    for i=1,count do
        local t=(i-.5)/count
        line(mix(a,d,t),mix(b,c,t),col,step)
    end
    line(a,b,edge,2.4)
    line(c,d,sun,1.4)
    line(a,d,edge,1.6)
    line(b,c,edge,1.6)
    if not detail or width<9 then return end
    local function uv(x,y) return mix(mix(a,b,x),mix(d,c,x),y) end
    local k=.26+.055*(seed%9)
    line(uv(.01,.11),uv(.98,.11),grain,1.8)
    line(uv(.07,.82),uv(.78,.87),sun,1)
    line(uv(.04,.40),uv(k-.09,.43),grain,1.5)
    line(uv(k-.09,.43),uv(k,.29),grain,1.3)
    line(uv(k,.29),uv(k+.12,.44),grain,1.3)
    line(uv(k+.12,.44),uv(.97,.48),grain,1.3)
    if seed%3==0 then
        line(uv(k-.035,.5),uv(k+.045,.51),edge,3.8)
        line(uv(k-.08,.57),uv(k,.7),grain,2)
        line(uv(k,.7),uv(k+.11,.56),grain,2)
    end
    if seed%2==0 then
        line(uv(.99,.68),uv(.86,.61),edge,1.6)
        line(uv(.86,.61),uv(.80,.65),grain,1.2)
    end
end
local function beam(a,b,detail)
    line(a,b,edge,detail and 12 or 5)
    line(a,b,pine[3],detail and 8 or 3)
    if not detail then return end
    line(a,b,sun,1.5)
    for _,t in ipairs({.08,.88}) do
        line(mix(a,b,t),mix(a,b,t+.046),edge,13)
        for j=0,2 do
            local u=t+j*.017
            line(mix(a,b,u),mix(a,b,u+.011),rope,12)
        end
    end
end
-- VISE 0.7.1 has axis-aligned image draws. Project the page boundaries once
-- per wall, then draw adjacent rectangles in the same depth order as timber.
local pages={}
for i=0,71 do pages[i+1]="SenchWood/"..i..".png" end
local loaded=0
local attempts=0
local pageBudget=0
local function wallTexture(p)
    if p.k~=1 or loaded<72 or pageBudget<72 then return false end
    local o,u,f=frame(p)
    local facing=dot(sub(cam,o),f)
    if abs(facing)<.2 then return false end
    local column=doorColumn(p)
    local start=#lines
    local function vertex(i,j)
        local a=add(add(o,u,S*i/12),up,H*(1-j/6))
        local x,y=project(a)
        if x then return {x,y} end
    end
    local function row(j)
        local result={}
        for i=0,12 do result[i]=vertex(i,j) end
        return result
    end
    local prev=row(0)
    for j=0,5 do
        local nextRow=row(j+1)
        for i=0,11 do
            local x,y=(i+.5)/12,1-(j+.5)/6
            local door=column and floor(i/4)==column and j>=2
            if not (solid(p,x,y) or (door and p.closed)) then continue end
            local a,b,c,d=prev[i],prev[i+1],nextRow[i+1],nextRow[i]
            if not (a and b and c and d) then continue end
            local left,rightEdge=min(a[1],b[1],c[1],d[1]),max(a[1],b[1],c[1],d[1])
            local upper,lower=min(a[2],b[2],c[2],d[2]),max(a[2],b[2],c[2],d[2])
            if rightEdge< -1.6 or left>1.6 or lower<-.51 or upper>.51 then continue end
            if rightEdge-left>3 or lower-upper>3 then continue end
            -- Reverse the page order when viewing the wall from behind.
            local src=a[1]<=b[1] and i or 11-i
            table.insert(lines,{left,upper,rightEdge,lower,pages[1+12*j+src],0})
        end
        prev=nextRow
    end
    if #lines==start then return false end
    pageBudget-=#lines-start
    if column then
        local hinge=point(p,column/3,0)
        local endPoint=p.closed and point(p,(column+1)/3,0) or add(hinge,f,S/3)
        if not p.closed then
            local function doorAt(x,y) return add(mix(hinge,endPoint,x),up,y*H*2/3) end
            for i=0,3 do
                plank(doorAt(i/4,0),doorAt(i/4,1),doorAt((i+1)/4,1),doorAt((i+1)/4,0),i,true)
            end
        end
        beam(hinge,add(endPoint,up,H*2/3),true)
        line(add(endPoint,up,1),add(endPoint,up,1.15),yellow,6)
    end
    return true
end
local function timberSurface(p)
    if wallTexture(p) then return end
    local delta=sub(p,cam)
    local dist=dot(delta,delta)
    local detail=dist<100 and #lines<6200
    local seed=math.floor(p.x*7+p.y*13+p.z*17)+p.k
    local function at(x,y,id) return point(p,x,y,false,id) end
    if p.k==1 then
        local count=detail and 12 or 6
        for i=0,count-1 do
            local l,r=i/count,(i+1)/count
            local function strip(lo,hi,top,finish)
                local a,b,c,d=at(l,lo),at(l,hi),at(r,finish or hi),at(r,top or lo)
                plank(a,b,c,d,seed+i*5,detail)
            end
            local lo,hi=bounds(p.mask,l+.0001)
            if lo then
                local lo2,hi2=bounds(p.mask,r-.0001)
                strip(lo,hi,lo2,hi2)
            else
                local start=nil
                for j=0,3 do
                    local on=j<3 and solid(p,(l+r)/2,(j+.5)/3)
                    if on and not start then start=j end
                    if not on and start then strip(start/3,j/3) start=nil end
                end
            end
        end
        -- Clip crossbars at openings, including arched doorways.
        for _,h in ipairs({.08,.92}) do
            local first=nil
            for i=0,24 do
                local filled=i<24 and solid(p,(i+.5)/24,h)
                if filled and not first then first=i end
                if not filled and first then beam(at(first/24,h),at(i/24,h),detail) first=nil end
            end
        end
        if p.mask==0 then beam(at(.035,.12),at(.96,.88),detail) end
        local column=doorColumn(p)
        if column then
            local a=at(column/3,0)
            local _,_,f=frame(p)
            local b=p.closed and at((column+1)/3,0) or add(a,f,S/3)
            local function door(x,y) return add(mix(a,b,x),up,y*H*2/3) end
            for i=0,3 do
                plank(door(i/4,0),door(i/4,1),door((i+1)/4,1),door((i+1)/4,0),seed+i,detail)
            end
            beam(door(.04,.09),door(.96,.91),detail)
            line(door(.85,.46),door(.85,.52),yellow,6)
        end
    elseif p.k==4 then
        local apex=at(.5,.5)
        local corners={at(0,0),at(1,0),at(1,1),at(0,1)}
        local count=detail and 6 or 3
        for i=1,4 do
            local a,b=corners[i],corners[i%4+1]
            for j=0,count-1 do
                local u,v=j/count,(j+1)/count
                plank(mix(a,apex,u),mix(b,apex,u),mix(b,apex,v),mix(a,apex,v),seed+7*i+j,detail)
            end
        end
        for _,a in ipairs(corners) do beam(a,apex,detail) end
    else
        local count=detail and 6 or 3
        for id=1,4 do
            if marked(p.mask,id) then continue end
            local x,y=(id-1)%2/2,floor((id-1)/2)/2
            local cross=false
            if p.route then
                local j=table.find(p.route,id)
                cross=j~=nil and abs(p.route[j==1 and 2 or j-1]-id)==1
            end
            local function tile(u,v)
                if cross then u,v=v,u end
                return at(x+u/2,y+v/2,id)
            end
            for j=0,count-1 do
                local u,v=j/count,(j+1)/count
                plank(tile(0,u),tile(1,u),tile(1,v),tile(0,v),seed+id*7+j,detail)
            end
            beam(tile(.045,0),tile(.045,1),detail)
            if p.k==3 then beam(tile(.955,0),tile(.955,1),detail) end
        end
    end
end
local function draw(p,preview)
    if not preview and p~=edit then return timberSurface(p) end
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
            if live[pieces[i]] then register(pieces[i]) else table.remove(pieces,i) end
        end
    end
    return lost
end
local function destroy(i)
    table.remove(pieces,i)
    return collapse()
end

local active,physics=false,true
local kind,turn,level,base=1,0,0,nil
local previous,lastPed,waitRelease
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
        edit.mask=draft
        edit.closed=doorColumn(edit)~=nil
        if edit.k==3 then
            edit.route=#route>0 and table.clone(route) or nil
            edit.r=rotation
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
    if not active and #pieces==0 and ready and hint==0 then return end
    local ped=read("PLAYER::PLAYER_PED_ID","->h")
    if not ped or not vise.native.handle_valid(ped) or read("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,true,false,false) then
        previous=nil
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
    if not base then base=terrain(a.x,a.y,a.z) or a.z end
    if active and pressed(79) then physics=not physics end
    local visible={}
    local nearest,target=19,nil
    local door,range=nil,3.8
    local fixed=a
    local canMove=physics and lastPed==ped and previous and dot(sub(a,previous),sub(a,previous))<1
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
        if dist<36 and canMove then fixed=resolve(p,previous,fixed) end
        if dist<900 then
            if p~=edit and dot(sub(p,cam),forward)>-5 then
                table.insert(visible,{piece=p,distance=dist})
            end
            local t=aim(p,cam,forward,false)
            if t and t<nearest then nearest,target=t,idx end
        end
    end
    table.sort(visible,function(l,r) return l.distance<r.distance end)
    pageBudget=720
    local batches={}
    for _,item in ipairs(visible) do
        if #lines>=12000 then break end
        local first=#lines+1
        draw(item.piece,nil)
        table.insert(batches,{first,#lines})
    end
    local ordered={}
    for i=#batches,1,-1 do
        local batch=batches[i]
        for j=batch[1],batch[2] do table.insert(ordered,lines[j]) end
    end
    lines=ordered
    if fixed~=a then
        read("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",ped,fixed.x,fixed.y,fixed.z,false,false,false,0)
    end
    previous,lastPed=fixed,ped
    if pressed(85) and door then door.closed=not door.closed end
    if not active then return end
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
    if pressed(56) and #pieces>0 then report(destroy(#pieces)) return end
    for i=1,4 do if pressed(48+i) then kind=i end end
    if pressed(55) then turn=(turn+1)%4 end
    if pressed(33) then level=min(10,level+1) end
    if pressed(34) then level=max(-10,level-1) end
    if pressed(36) then level=0 end
    local z=base+snap(a.z-base,H)+H*level
    local r=(floor(yaw/(math.pi/2)+.5)+turn)%4
    local spot=add(a,flat,math.clamp(4+pitch*4,1,8))
    if pitch<-.15 then
        local t=(z-cam.z)/forward.z
        if t>0 and t<13 then spot=add(cam,forward,t) end
    end
    -- Continue from the far lip of a ramp without manually changing floors.
    if target and level==0 and kind~=1 and pitch>-.43 then
        local p=pieces[target]
        if p.k==3 and not p.route then
            local _,v=coords(p,add(cam,forward,nearest))
            if v>.66 then
                spot=point(p,.5,1.5,true)
                z=p.z+H
            end
        end
    end
    local ghost=candidate(spot,kind,r,z)
    age+=1
    if not previewPiece or not same(ghost,previewPiece) or ghost.r~=previewPiece.r or age>45 then
        joints(ghost)
        previewPiece,age=ghost,0
    else ghost=previewPiece end
    local reason
    if #pieces>=192 then reason="Limit"
    elseif not supported(ghost) then reason="No support" end
    for _,p in ipairs(pieces) do if same(p,ghost) then reason="Occupied" break end end
    drawGrid(a,z,ghost,not reason)
    draw(ghost,reason and red or cyan)
    if reason and ttl<=0 then status=reason end
    if down(1) and not waitRelease and not reason then
        table.insert(pieces,ghost)
        register(ghost)
        previewPiece=nil
    end
end
if vise.log then vise.log("SenchBuild 0.5 loaded | Z - Build") end
vise.on_tick(tick)
ui.on_hud(function()
    -- Probe progressively so a missing pack never hides procedural walls.
    if ready and loaded<72 and attempts<180 and type(ui.draw_image)=="function" then
        for _=1,3 do
            local ok,drawn=pcall(ui.draw_image,pages[loaded+1],0,0,1,1,1,1,1,0)
            if not ok or not drawn then attempts+=1 break end
            loaded+=1
            if loaded==72 then
                if vise.log then vise.log("SenchBuild: wall texture ready") end
                break
            end
        end
    end
    if not active and hint>0 then
        ui.draw_rect(26,80,330,38,.02,.06,.12,.92,6)
        ui.draw_text(40,90,"SenchBuild 0.5 loaded  |  Z - Build",.4,.88,1,1)
    end
    if not active and #lines==0 then return end
    local w,h=ui.viewport_size()
    screenHeight=h
    for _,l in ipairs(lines) do
        local c=l[5]
        if l[6]==0 then
            local x,y=math.floor(w*.5+h*l[1]),math.floor(h*(.5+l[2]))
            local width=math.ceil(w*.5+h*l[3])-x
            local heightPx=math.ceil(h*(.5+l[4]))-y
            if width>0 and heightPx>0 and not ui.draw_image(c,x,y,width,heightPx,1,1,1,1) then
                loaded,attempts=0,0
                ui.draw_rect(x,y,width,heightPx,.53,.4,.29,1,0)
            end
        else
            ui.draw_line(w*.5+h*l[1],h*(.5+l[2]),w*.5+h*l[3],h*(.5+l[4]),c[1],c[2],c[3],c[4],l[6])
        end
    end
    if not active then return end
    local x,y=w*.5,h*.5
    ui.draw_line(x-5,y,x+5,y,1,1,1,1,2)
    ui.draw_line(x,y-5,x,y+5,1,1,1,1,2)
    ui.draw_rect(26,h-128,510,91,.02,.06,.12,.92,6)
    ui.draw_rect(26,h-128,4,91,.1,.78,1,1,1)
    ui.draw_text(42,h-118,string.format("%s   /   %s   %d/192    O Walk: %s    %s",
        loaded==72 and "WOOD HD" or "WOOD",edit and "EDIT" or names[kind],#pieces,physics and "ON" or "OFF",status),.4,.88,1,1)
    ui.draw_text(42,h-92,edit and "LMB/M Drag    RMB/N Reset    T Apply    9 Cancel"
        or "1 Wall   2 Floor   3 Ramp   4 Roof     7 Rotate    LMB/M Build    T Edit",1,1,1,1)
    ui.draw_text(42,h-66,edit and "5 / 6 Templates    7 Rotate ramp    U Door after edit" or string.format("Z Exit   PgUp/Dn %+d   Home 0   Del Remove   8 Undo   U Door",level),.7,.8,.93,1)
end)
