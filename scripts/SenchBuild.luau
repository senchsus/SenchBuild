-- SenchBuild | VISE 0.5.2 / 1.0.2.1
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
local function height(p,x,y)
    if p.k==3 then return y end
    if p.k~=4 then return 0 end
    if p.mask==0 then return min(x,y,1-x,1-y) end
    local function corner(i) return marked(p.mask,i) and 1 or 0 end
    return (1-y)*((1-x)*corner(1)+x*corner(2))+y*((1-x)*corner(3)+x*corner(4))
end
local function point(p,x,y,flat)
    local o,u,f=frame(p)
    local a=add(o,u,x*S)
    if p.k==1 then return add(a,up,y*H) end
    return add(add(a,f,y*S),up,flat and 0 or H*height(p,x,y))
end
local function coords(p,a)
    local o,u,f=frame(p)
    local d=sub(a,o)
    return dot(d,u)/S,p.k==1 and d.z/H or dot(d,f)/S,dot(d,f)
end
-- Camera ray against wall, floor, ramp or roof. Editing uses the base of a roof.
local function aim(p,c,d,editing)
    local o,_,f=frame(p)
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
    if i and (editing or p.k==4 or not marked(p.mask,i)) then return t,i end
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
                if i and not marked(p.mask,i) then
                    local _,_,f=frame(p)
                    return add(a,f,(before>0 and .12 or -.12)-b)
                end
            end
        end
    else
        local i=index(p,x,y)
        if i and (p.k==4 or not marked(p.mask,i)) then
            local z=p.z+H*height(p,x,y)
            if old.z>=z-.32 and a.z<=z and a.z>=z-.45 then return vec(a.x,a.y,z) end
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
local timber={1,.72,.38,.96}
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
    local x,y=project(a)
    local u,v=project(b)
    if x and u and max(abs(x),abs(u),abs(y),abs(v))<12 then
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
local edit,draft,hover,paint
local function draw(p,preview)
    local editing=p==edit
    local n=size(p)
    local flat=editing and p.k==4
    local function at(x,y) return point(p,x/n,y/n,flat) end
    for j=0,n-1 do
        for i=0,n-1 do
            local id=1+j*n+i
            if editing or p.k==4 or not marked(p.mask,id) then
                local a,b,c,d=at(i,j),at(i+1,j),at(i+1,j+1),at(i,j+1)
                local col=preview or timber
                local fill=preview and blue or {.61,.32,.13,.83}
                if editing then
                    col=hover==id and yellow or white
                    fill=marked(draft,id) and {.65,.7,.76,.9} or blue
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
local active,physics=false,false
local kind,turn,level,base=1,0,0,nil
local previous,lastPed,waitRelease
local down=vise.input.is_key_down
local held={}
local function pressed(k)
    local was=held[k]
    held[k]=down(k)
    return held[k] and not was
end
local names={"Wall","Floor","Ramp","Roof"}
local status=""
local function finish()
    if valid(edit,draft) then
        edit.mask=draft
        edit=nil
        paint=nil
    else
        status="Keep at least one tile"
    end
end
local function tick()
    lines={}
    status=""
    if pressed(0x75) then
        active=not active
        edit=nil
        paint=nil
    end
    if not active and #pieces==0 then return end
    local ped=read("PLAYER::PLAYER_PED_ID","->h")
    if not ped or not vise.native.handle_valid(ped) or read("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,true,false,false) then
        previous=nil
        return
    end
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
    if not base then base=a.z end
    if active and pressed(0x78) then physics=not physics end
    local nearest,target=19,nil
    local fixed=a
    local canMove=physics and lastPed==ped and previous and dot(sub(a,previous),sub(a,previous))<1
    for idx,p in ipairs(pieces) do
        local delta=sub(a,p)
        local dist=dot(delta,delta)
        if dist<36 and canMove then fixed=resolve(p,previous,fixed) end
        if dist<900 then
            if p~=edit then draw(p,nil) end
            local t=aim(p,cam,forward,false)
            if t and t<nearest then nearest,target=t,idx end
        end
    end
    if fixed~=a then
        read("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",ped,fixed.x,fixed.y,fixed.z,false,false,false,0)
    end
    previous,lastPed=fixed,ped
    if not active then return end
    read("PLAYER::DISABLE_PLAYER_FIRING","i32,b->",0,true)
    plans(ped)
    local click,reset,e=pressed(1),pressed(2),pressed(69)
    if not down(1) then waitRelease=false end
    if edit then
        waitRelease=down(1)
        local _,id=aim(edit,cam,forward,true)
        hover=id
        if pressed(27) or dot(sub(a,edit),sub(a,edit))>225 then edit=nil paint=nil return end
        if reset then draft=0 paint=nil end
        if click and id then paint=not marked(draft,id) end
        if paint~=nil and down(1) and id and marked(draft,id)~=paint then
            draft=bit32.bxor(draft,2^(id-1))
        end
        draw(edit,nil)
        if e or (paint~=nil and not down(1)) then paint=nil finish() end
        return
    end
    if e and target then
        edit=pieces[target]
        draft=edit.mask
        return
    end
    if pressed(46) and target then table.remove(pieces,target) return end
    if pressed(8) and #pieces>0 then table.remove(pieces) return end
    for i=1,4 do if pressed(48+i) then kind=i end end
    if pressed(82) then turn=(turn+1)%4 end
    if pressed(33) then level=min(10,level+1) end
    if pressed(34) then level=max(-10,level-1) end
    if pressed(36) then level=0 end
    local z=base+snap(a.z-base,H)+H*level
    local origin=vec(snap(a.x,S),snap(a.y,S),z)
    for i=-3,3 do
        local x=add(origin,axes[4],i*S)
        local y=add(origin,axes[1],i*S)
        for j=-3,2 do
            line(add(x,axes[1],j*S),add(x,axes[1],(j+1)*S),grid)
            line(add(y,axes[4],j*S),add(y,axes[4],(j+1)*S),grid)
        end
    end
    local r=(floor(yaw/(math.pi/2)+.5)+turn)%4
    local spot=add(a,flat,math.clamp(4+pitch*4,1,8))
    if pitch<-.15 then
        local t=(z-cam.z)/forward.z
        if t>0 and t<13 then spot=add(cam,forward,t) end
    end
    local ghost=candidate(spot,kind,r,z)
    local blocked=#pieces>=192
    for _,p in ipairs(pieces) do if same(p,ghost) then blocked=true break end end
    draw(ghost,blocked and red or cyan)
    if blocked then status=#pieces>=192 and "Limit" or "Occupied" end
    if down(1) and not waitRelease and not blocked then table.insert(pieces,ghost) end
end
vise.on_tick(tick)
ui.on_hud(function()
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
    ui.draw_rect(26,h-128,510,91,.02,.06,.12,.92,6)
    ui.draw_rect(26,h-128,4,91,.1,.78,1,1,1)
    ui.draw_text(42,h-118,string.format("SENCHBUILD   /   %s   %d/192    F9 Walk: %s    %s",
        edit and "EDIT" or names[kind],#pieces,physics and "ON" or "OFF",status),.4,.88,1,1)
    ui.draw_text(42,h-92,edit and "Drag LMB and release to apply    RMB Reset    E Apply    Esc Cancel"
        or "1 Wall   2 Floor   3 Ramp   4 Roof     R Rotate    LMB Build    E Edit",1,1,1,1)
    ui.draw_text(42,h-66,string.format("F6 Exit    PgUp/Dn %+d    Home 0    Del Remove    Backspace Undo",level),.7,.8,.93,1)
end)
