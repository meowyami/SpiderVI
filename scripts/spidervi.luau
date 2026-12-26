-- spiderVI 0.1 for VISE (GTA VI 1.0.1): web swinging, wall running, tricks and web fighting.
-- F7 (controller: hold L3 + R3) switches between the normal and the spider controls. Hold F7 to see them.
-- A fan made mod. Not connected to Marvel, Sony, Insomniac Games or Rockstar Games.
local C = require("spidervi_core")
local I = require("spidervi_input")
local M = require("spidervi_move")
local X = require("spidervi_fight")
local B = require("spidervi_body")
local H = require("spidervi_hud")
local F = require("spidervi_fx")
local K = require("spidervi_camera")
K.setup(require("spidervi_world").ray)

-- what the game must not do with the buttons while the spider controls are on
local BLOCK, BLOCK_AIR = {}, {}
for _, n in ipairs({ "INPUT_ATTACK", "INPUT_AIM", "INPUT_JUMP", "INPUT_MELEE_ATTACK_LIGHT", "INPUT_MELEE_ATTACK_HEAVY", "INPUT_RELOAD", "INPUT_COVER", "INPUT_DUCK", "INPUT_SELECT_WEAPON",
    "INPUT_OPEN_WHEEL_MENU", "INPUT_SPECIAL_ABILITY", "INPUT_CONTEXT", "INPUT_LOOK_BEHIND" }) do table.insert(BLOCK, C.hash(n)) end
for _, n in ipairs({ "INPUT_MOVE_LR", "INPUT_MOVE_UD", "INPUT_MOVE_UP_ONLY", "INPUT_MOVE_DOWN_ONLY", "INPUT_MOVE_LEFT_ONLY", "INPUT_MOVE_RIGHT_ONLY", "INPUT_ENTER" }) do table.insert(BLOCK_AIR, C.hash(n)) end
local SPRINT, ENTER = C.hash("INPUT_SPRINT"), C.hash("INPUT_ENTER")
local function block(h) C.call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, false) end

local menu_t, errors, broken = 0, 0, false
local function off(quiet)
    H.on = false
    X.leave() M.leave() B.stop() F.quiet()
    if not quiet then H.show, H.show_from = 2, 2 F.sound("off") end
end
local function on(ped)
    H.on, M.on = true, true
    H.show, H.show_from = 3.2, 3.2
    F.sound("on")
    M.focus = 0
    C.call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", ped, C.hash("WEAPON_UNARMED"), true, 0, false, false, 0) -- empty hands
end
local function busy(ped) -- car, death, pause: hands off
    if C.call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false) == true then return true end
    if C.call("PED::IS_PED_GETTING_INTO_A_VEHICLE", "h->b", ped) == true and M.state == "ground" then return true end
    return C.call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", ped, true) == true
end

local away = false
vise.on_tick(function(dt)
    if broken then return end
    if type(dt) ~= "number" or dt - dt ~= 0 or dt <= 0 then dt = 1 / 60 end
    dt = math.clamp(dt, 0.002, 0.066)
    I.update(dt)
    if H.dirty then H.dirty = false C.save() end
    if not vise.native.available() then return end
    local ped = C.call("PLAYER::PLAYER_PED_ID", "->h")
    if not C.valid(ped) then return end
    local want = I.toggle
    if H.want ~= nil then want = H.want ~= H.on H.want = nil end
    if want then if H.on then off() elseif not busy(ped) then on(ped) end end
    local good, why = pcall(function()
        if H.on then
            if busy(ped) then
                if not away then away = true X.leave() M.leave() B.stop() F.quiet() end
            else
                away = false
                for _, h in ipairs(BLOCK) do block(h) end
                if M.state ~= "ground" then for _, h in ipairs(BLOCK_AIR) do block(h) end block(SPRINT)
                else
                    if not I.b.swing.down then block(SPRINT) end
                    if M.enemy and M.enemy.mad or I.b.aim.down then block(ENTER) end
                end
                X.update(dt)
                M.update(ped, dt)
                F.update(M.cam, M.cam_h, C.len(M.v), M.state ~= "ground" and M.state ~= "perch")
            end
        else M.cool(dt) end
        B.update(ped, M.h, dt * M.scale)
        H.build(dt)
    end)
    if not good then
        errors += 1
        C.log("error: " .. string.sub(tostring(why), 1, 200))
        pcall(off, true)
        if errors >= 5 then broken = true C.log("stopped after five errors. Please send this log.") end
    end
end)
vise.ui.on_hud(function() if not broken then H.draw() end end)
vise.ui.on_menu(function() if not broken then H.menu() end end)
vise.on_unload(function(reason)
    if reason == "shutdown" then return end
    pcall(function() X.leave() M.leave() M.protect(false) B.off() F.quiet() end)
end)
C.log(C.VERSION .. " ready: F7 or L3 + R3 switches the controls")
