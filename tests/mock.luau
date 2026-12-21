-- Minimal VISE adapter for keyboard, mouse and HUD regression checks.
local hud
local keys={}
local cx,cy,cz=2.5,-2,1.8
local draws=0
local function noop() end
local packEnabled=false
local fake,serial={},0
local unload
local vise={
    on_unload=function(fn) unload=fn end,
    mm3_64=function(s) return s end,
    on_tick=noop,joaat=function(s) return s end,
    input={is_key_down=function(k) return keys[k]==true end},
    ui={on_hud=function(fn) hud=fn end,viewport_size=function() return 1920,1080 end,
        draw_line=function() draws+=1 end,draw_rect=noop,draw_text=noop},
    native={handle_valid=function() return true end,call=function(name,sig,x,y,z,out,dynamic)
        if name=="STREAMING::IS_MODEL_VALID" and x:sub(1,5)=="sb09_" then return packEnabled==true or packEnabled==x end
        if name=="STREAMING::HAS_MODEL_LOADED" and x:sub(1,5)=="sb09_" then return false end
        if name=="STREAMING::IS_MODEL_VALID" or name=="STREAMING::HAS_MODEL_LOADED" then return true end
        if name=="MISC::GET_MODEL_DIMENSIONS" then
            if x:sub(1,7)=="sb09_1_" then
                buffer.writef32(z,8,2.63672)
                return
            end
            buffer.writef32(y,0,-.834) buffer.writef32(y,4,-1.25)
            buffer.writef32(z,0,.834) buffer.writef32(z,4,1.25) buffer.writef32(z,8,.13)
            return
        end
        if name=="VISE::_CREATE_OBJECT" then
            serial+=1
            fake[tostring(serial)]={model=x,x=y,y=z,z=out,physics=dynamic}
            return 1
        end
        if name=="OBJECT::GET_CLOSEST_OBJECT_OF_TYPE" then
            for h,t in pairs(fake) do
                local centre=t.model:sub(1,7)=="sb09_1_" and 1.31836 or 0
                if (x-t.x)^2+(y-t.y)^2+(z-t.z-centre)^2<out*out then return h end
            end
            return
        end
        if name=="ENTITY::DOES_ENTITY_HAVE_PHYSICS" then return fake[x].physics end
        if name=="ENTITY::SET_ENTITY_HAS_GRAVITY" then fake[x].gravity=y end
        if name=="ENTITY::DOES_ENTITY_EXIST" then return fake[x]~=nil end
        if name=="ENTITY::GET_ENTITY_MODEL" then return fake[x].model end
        if name=="ENTITY::ATTACH_ENTITY_TO_ENTITY" then fake[x].bone=z end
        if name=="OBJECT::_SET_OBJECT_ENABLE_FRAGMENT_BREAKING" then fake[x].frag=y end
        if name=="OBJECT::_SET_OBJECT_ENABLE_DAMAGE" then fake[x].damage=y end
        if name=="ENTITY::SET_ENTITY_VISIBLE" then fake[x].visible=y end
        if name=="ENTITY::SET_ENTITY_ROTATION" then fake[x].pitch=y end
        if name=="ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then
            assert(fake[x],"player moved")
            fake[x].x,fake[x].y,fake[x].z=y,z,out
        end
        if name=="ENTITY::FREEZE_ENTITY_POSITION" then fake[x].locked=y end
        if name=="ENTITY::SET_ENTITY_COLLISION" then fake[x].collision=y end
        if name=="ENTITY::GET_ENTITY_COLLISION_DISABLED" then return not fake[x].collision end
        if name=="OBJECT::DELETE_OBJECT" then fake[buffer.tostring(x)]=nil end
        if name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then buffer.writef32(out,0,keys.slope and -.96+.12*x or 0) return true end
        if name=="PLAYER::PLAYER_PED_ID" then return 1 end
        if name=="ENTITY::GET_ENTITY_COORDS" then
            local obj=fake[x]
            if obj then return obj.x,obj.y,obj.z end
            return 2.5,1,0
        end
        if name=="CAMERA::GET_GAMEPLAY_CAM_COORD" then return cx,cy,cz end
        if name=="CAMERA::GET_GAMEPLAY_CAM_ROT" then return 0,0,0 end
        if name=="PED::GET_PED_BONE_INDEX" then return y=='SKEL_L_Hand' and 5 or 6 end
        if name=="ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE" then return y,1,1 end
    end}
}
