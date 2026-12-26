-- spiderVI: keyboard, mouse and controller become the same list of buttons.
local C = require("spidervi_core")
local I = {}

-- button = { keys, controller button (Xbox name; PlayStation names mean the same place) }
local MAP = {
    swing = { { "LSHIFT", "RSHIFT" }, "RT" }, aim = { { "RMB" }, "LT" }, jump = { { "SPACE" }, "A" },
    attack = { { "LMB" }, "X" }, strike = { { "F" }, "Y" }, dodge = { { "C" }, "B" },
    shoot = { { "E" }, "RB" }, grab = { { "TAB" }, "LB" }, dive = { { "LCTRL" }, "LS" },
    zip = { { "Q" } }, throw = { { "R" } }, wings = { { "G" } }, -- shortcuts that need two buttons on a controller
}
local MOVE = { "W", "A", "S", "D" }
I.b = {}
for name in pairs(MAP) do I.b[name] = { down = false, hit = false, up = false, t = 0, last = 0 } end
I.x, I.y, I.pad = 0, 0, false -- stick, -1..1; whether the controller was used last
I.look = false                -- the right stick is being moved
I.toggle, I.help = false, false
local kbm_t, both_t, both_used, f7_t, f7_used = 9, 0, false, 0, false
local inp = vise.input

local function pad(b) return b ~= nil and inp.pad_is_down(b) == true end
function I.update(dt)
    local any_key = false
    local keys = {}
    for name, m in pairs(MAP) do
        local d = false
        for _, k in ipairs(m[1]) do if inp.is_down(k) then d = true end end
        keys[name] = d
        any_key = any_key or d
    end
    local kx = (if inp.is_down("D") then 1 else 0) - (if inp.is_down("A") then 1 else 0)
    local ky = (if inp.is_down("W") then 1 else 0) - (if inp.is_down("S") then 1 else 0)
    any_key = any_key or kx ~= 0 or ky ~= 0
    -- Some runners turn the keyboard into a fake controller. While a key is down, and just after, only keys count.
    kbm_t = if any_key then 0 else kbm_t + dt
    local real = inp.pad_connected() and (inp.pad_name == nil or inp.pad_name() ~= "VISE Virtual Controller")
    local use_pad = real and kbm_t > 0.25
    local lx, ly = 0, 0
    if use_pad then
        lx, ly = inp.pad_axis("LX"), inp.pad_axis("LY")
        I.look = math.abs(inp.pad_axis("RX")) > 0.12 or math.abs(inp.pad_axis("RY")) > 0.12
    else
        I.look = false
    end
    local pad_any = use_pad and (math.abs(lx) + math.abs(ly) > 0.2)
    for name, b in pairs(I.b) do
        local p = use_pad and pad(MAP[name][2])
        pad_any = pad_any or p
        local d = keys[name] or p
        b.hit = d and not b.down
        b.up = b.down and not d
        if b.up then b.last = b.t end
        b.t = if d then (if b.down then b.t + dt else 0) else 0
        b.down = d
    end
    if any_key then I.pad = false elseif pad_any then I.pad = true end
    if use_pad and math.abs(lx) + math.abs(ly) > 0.05 then I.x, I.y = lx, ly else I.x, I.y = kx, ky end
    local l = math.sqrt(I.x * I.x + I.y * I.y)
    if l > 1 then I.x /= l I.y /= l end

    -- F7: a tap switches, holding shows the controls. Controller: hold both sticks (or the touchpad / View button).
    I.toggle = false
    local f7 = inp.is_down("F7")
    if f7 then
        f7_t += dt
        if f7_t > 0.4 then I.help = true f7_used = true end
    else
        if f7_t > 0 and not f7_used then I.toggle = true end
        f7_t, f7_used, I.help = 0, false, false
    end
    local combo = false
    if real then
        if C.cfg.pad_toggle == "L3+R3" then combo = pad("LS") and pad("RS")
        elseif C.cfg.pad_toggle == "VIEW+R3" then combo = (pad("BACK") or pad("TOUCHPAD")) and pad("RS")
        elseif C.cfg.pad_toggle == "L1+DOWN" then combo = pad("LB") and pad("DPAD_DOWN") end
    end
    if combo then
        both_t += dt
        if both_t > 0.3 and not both_used then both_used = true I.toggle = true end
        I.b.dive.hit = false
    else
        both_t, both_used = 0, false
    end
end
function I.name(b) -- what to press, for the help
    local n = ({ swing = { "SHIFT", "R2 / RT" }, aim = { "RMB", "L2 / LT" }, jump = { "SPACE", "X / A" }, attack = { "LMB", "SQUARE / X" }, strike = { "F", "TRIANGLE / Y" },
        dodge = { "C", "CIRCLE / B" }, shoot = { "E", "R1 / RB" }, grab = { "TAB", "L1 / LB" }, dive = { "CTRL", "L3" }, zip = { "Q", "L2 + R2" }, throw = { "R", "L1 + R1" }, wings = { "G", "TRIANGLE / Y" } })[b]
    return n[1], n[2]
end
return I
