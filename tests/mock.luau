-- Minimal VISE adapter for keyboard, mouse and HUD regression checks.
local hud
local keys={}
local cx,cy,cz=2.5,-2,1.8
local draws=0
local function noop() end
local vise={
    on_tick=noop,joaat=noop,
    input={is_key_down=function(k) return keys[k]==true end},
    ui={on_hud=function(fn) hud=fn end,viewport_size=function() return 1920,1080 end,
        draw_line=function() draws+=1 end,draw_rect=noop,draw_text=noop},
    native={handle_valid=function() return true end,call=function(name,sig,x,y,z,out)
        if name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then buffer.writef32(out,0,0) return true end
        if name=="PLAYER::PLAYER_PED_ID" then return 1 end
        if name=="ENTITY::GET_ENTITY_COORDS" then return 2.5,1,0 end
        if name=="CAMERA::GET_GAMEPLAY_CAM_COORD" then return cx,cy,cz end
        if name=="CAMERA::GET_GAMEPLAY_CAM_ROT" then return 0,0,0 end
        if name=="PED::GET_PED_BONE_INDEX" then return 5 end
        if name=="ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE" then return 2,1,1 end
    end}
}
