-- A small fake game for tests without GTA VI: a city of boxes, a character, a keyboard and a controller.
local G = { t = 0, dt = 1 / 45, boxes = {}, keys = {}, pad = nil, axes = {}, calls = {}, logs = {}, store = {}, events = {}, sent = {}, peds = {}, car = false, dead = false, swim = false,
    p = { 0, 0, 1 }, v = { 0, 0, 0 }, h = 0, grav = true, inv = false, rag = true, scale = 1, cam = { 0, 0 }, obey = true, pose_ok = true, plugin = false, pose = {}, water = nil, floor = 0, trail = {}, drawn = 0, sounds = {}, render = false }
local ME = "PLAYERPLAYERPLAY"
local function box(x, y, w, d, h) table.insert(G.boxes, { x - w / 2, y - d / 2, 0, x + w / 2, y + d / 2, h }) end
local function city()
    for ix = -6, 6 do for iy = -6, 14 do
        local h = 18 + ((ix * 7 + iy * 13) % 9) * 7
        if ix ~= 0 then box(ix * 34, iy * 34, 22, 22, h) end
    end end
end
G.city = city
local function ray(a, b, only)
    local d = { b[1] - a[1], b[2] - a[2], b[3] - a[3] }
    local best, bn, be = 1.0001, nil, nil
    if d[3] < 0 and a[3] >= G.floor then local t = (G.floor - a[3]) / d[3] if t >= 0 and t < best then best, bn = t, { 0, 0, 1 } end end
    for _, q in ipairs(G.boxes) do
        local t0, t1, n = 0, best, nil
        local ok = true
        for i = 1, 3 do
            if math.abs(d[i]) < 1e-9 then if a[i] < q[i] or a[i] > q[i + 3] then ok = false break end
            else
                local u, w = (q[i] - a[i]) / d[i], (q[i + 3] - a[i]) / d[i]
                local s = -1
                if u > w then u, w, s = w, u, 1 end
                if u > t0 then t0 = u n = { 0, 0, 0 } n[i] = s end
                if w < t1 then t1 = w end
                if t0 > t1 then ok = false break end
            end
        end
        if ok and n and t0 < best then best, bn = t0, n end
    end
    if not bn then return nil end
    return { a[1] + d[1] * best, a[2] + d[2] * best, a[3] + d[3] * best }, bn, be
end
G.ray = ray
local shot
local N = {}
N["PLAYER::PLAYER_PED_ID"] = function() return ME end
N["ENTITY::GET_ENTITY_COORDS"] = function(e) local o = if e == ME then G else G.peds[e] if not o then return 0, 0, 0 end return o.p[1], o.p[2], o.p[3] end
N["ENTITY::GET_ENTITY_VELOCITY"] = function() return G.v[1], G.v[2], G.v[3] end
N["ENTITY::SET_ENTITY_VELOCITY"] = function(e, x, y, z) assert(x - x == 0 and y - y == 0 and z - z == 0, "bad velocity") if e == ME then G.cmd = { x, y, z } else G.peds[e].v = { x, y, z } end end
N["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"] = function(e, x, y, z) assert(x - x == 0 and z - z == 0) G.p = { x, y, z } G.placed = (G.placed or 0) + 1 end
N["ENTITY::SET_ENTITY_HEADING"] = function(e, h) assert(h - h == 0) G.h = h end
N["ENTITY::GET_ENTITY_HEADING"] = function() return G.h end
N["ENTITY::SET_ENTITY_HAS_GRAVITY"] = function(_, b) G.grav = b end
N["ENTITY::SET_ENTITY_INVINCIBLE"] = function(_, b) G.inv = b end
N["PED::SET_PED_CAN_RAGDOLL"] = function(e, b) if e == ME then G.rag = b end end
N["PED::IS_PED_SWIMMING"] = function() return G.swim end
N["PED::IS_PED_IN_ANY_VEHICLE"] = function(e) return e == ME and G.car end
N["PED::IS_PED_DEAD_OR_DYING"] = function(e) if e == ME then return G.dead end return G.peds[e].hp <= 0 end
N["PED::IS_PED_HUMAN"] = function() return true end
N["PED::IS_PED_IN_COMBAT"] = function(e) return G.peds[e].mad == true end
N["PED::IS_PED_SHOOTING"] = function(e) return G.peds[e].gun == true end
N["PED::APPLY_DAMAGE_TO_PED"] = function(e, n) G.peds[e].hp -= n G.hits = (G.hits or 0) + 1 end
N["PED::_REQUEST_RAGDOLL_FOR_PED"] = function(e, b) assert(buffer.readu32(b, 0) == 0xE7A8CDF1 and buffer.len(b) == 128) return true end
N["ENTITY::DOES_ENTITY_EXIST"] = function(e) return e == ME or G.peds[e] ~= nil end
N["ENTITY::IS_ENTITY_A_PED"] = function(e) return G.peds[e] ~= nil and not G.peds[e].car end
N["ENTITY::IS_ENTITY_A_VEHICLE"] = function(e) return G.peds[e] ~= nil and G.peds[e].car == true end
N["ENTITY::IS_ENTITY_STATIC"] = function() return false end
local bones, bone_n = {}, 0 -- every asked bone gets its own number, the root is 0
N["PED::GET_PED_BONE_INDEX"] = function(_, h) if not bones[h] then bones[h] = bone_n bone_n += 1 end return bones[h] end
G.bones = bones
N["ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE"] = function(_, i) return G.p[1] + (i % 3) * 0.1, G.p[2], G.p[3] end
N["CAMERA::GET_GAMEPLAY_CAM_COORD"] = function() local c = math.cos(G.cam[2]) return G.p[1] + math.sin(G.cam[1]) * c * 4, G.p[2] - math.cos(G.cam[1]) * c * 4, G.p[3] + 1 - math.sin(G.cam[2]) * 4 end
N["CAMERA::GET_GAMEPLAY_CAM_ROT"] = function() return G.cam[2], 0, G.cam[1] end
N["CAMERA::_CAM_SET_GAMEPLAY_WORLD_HEADING"] = function(h) G.cam[1] = h end
N["CAMERA::GET_GAMEPLAY_CAM_FOV"] = function() return 50 end
N["CAMERA::CREATE_CAMERA_WITH_PARAMS"] = function(h, x, y, z, rx, ry, rz, f) if G.no_cam then return 0 end G.own = { p = { x, y, z }, r = { rx, ry, rz }, f = f } G.made = (G.made or 0) + 1 return 512 end
N["CAMERA::RENDER_SCRIPT_CAMS"] = function(on) G.render = on end
N["CAMERA::DESTROY_CAM"] = function(c) assert(c == 512) G.own = nil G.gone = (G.gone or 0) + 1 end
N["CAMERA::SET_CAM_COORD"] = function(c, x, y, z) assert(c == 512 and x - x == 0 and y - y == 0 and z - z == 0) G.own.p = { x, y, z } end
N["CAMERA::SET_CAM_ROT"] = function(c, x, y, z) assert(x - x == 0 and y - y == 0 and z - z == 0) G.own.r = { x, y, z } end
N["CAMERA::SET_CAM_FOV"] = function(c, f) assert(f > 15 and f < 110, f) G.own.f = f end
N["PAD::GET_CONTROL_NORMAL"] = function() return G.look_in or 0 end
-- what was on the screen in the last picture
local function snap() if G.render and G.own then return { p = G.own.p, r = G.own.r, f = G.own.f } end return { p = { N["CAMERA::GET_GAMEPLAY_CAM_COORD"]() }, r = { G.cam[2], 0, G.cam[1] }, f = 50 } end
G.snap = snap
N["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = function() local v = G.shown or snap() return v.p[1], v.p[2], v.p[3] end
N["GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD"] = function(x, y, z, a, b)
    local v = G.shown or snap()
    local dx, dy, dz = x - v.p[1], y - v.p[2], z - v.p[3]
    local s, c = math.sin(v.r[3]), math.cos(v.r[3])
    local r, f = dx * c + dy * s, -dx * s + dy * c
    local sp, cp = math.sin(v.r[1]), math.cos(v.r[1])
    local ff, u = f * cp + dz * sp, dz * cp - f * sp
    local sr, cr = math.sin(v.r[2]), math.cos(v.r[2])
    r, u = r * cr - u * sr, u * cr + r * sr
    if ff < 0.1 then return false end
    local ky = 0.5 / math.tan(math.rad(v.f) / 2) local kx = ky / 1.7778
    if true then local X, Y = 0.5 + r / ff * kx, 0.5 - u / ff * ky if X < 0 or X > 1 or Y < 0 or Y > 1 then return false end buffer.writef32(a, 0, X) buffer.writef32(b, 0, Y) return true end
    buffer.writef32(a, 0, 0.5 + r / ff * 0.8) buffer.writef32(b, 0, 0.5 - u / ff * 1.42) return true
end
N["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(ax, ay, az, bx, by, bz, flags)
    G.rays = (G.rays or 0) + 1
    local p, n = ray({ ax, ay, az }, { bx, by, bz }) shot = { p, n }
    if flags ~= 17 and flags ~= 19 and G.look_at then shot = { G.peds[G.look_at].p, { 0, 0, 1 }, G.look_at } end
    return 7
end
N["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(_, h, p, n, e)
    if not shot[1] then buffer.writei32(h, 0, 0) return 2 end
    buffer.writei32(h, 0, 1)
    for i = 1, 3 do buffer.writef32(p, i * 4 - 4, shot[1][i]) buffer.writef32(n, i * 4 - 4, shot[2][i]) end
    buffer.writestring(e, 0, shot[3] or string.rep("\0", 16)) return 2
end
N["WATER::GET_WATER_HEIGHT"] = function(x, y, z, b) if G.water then buffer.writef32(b, 0, G.water) return true end return false end
N["MISC::SET_TIME_SCALE"] = function(s) G.scale = s end
N["PED::GET_PED_NEARBY_PEDS"] = function(_, b) buffer.writeu32(b, 0, 0x20000) end
N["PAD::DISABLE_CONTROL_ACTION"] = function(_, h) G.blocked[h] = true end
local function joaat(s) local h = 0 for i = 1, #s do local c = string.byte(string.lower(string.sub(s, i, i))) h = bit32.band(h + c, 0xFFFFFFFF) h = bit32.band(h + bit32.lshift(h, 10), 0xFFFFFFFF) h = bit32.bxor(h, bit32.rshift(h, 6)) end
    h = bit32.band(h + bit32.lshift(h, 3), 0xFFFFFFFF) h = bit32.bxor(h, bit32.rshift(h, 11)) return bit32.band(h + bit32.lshift(h, 15), 0xFFFFFFFF) end
local ticks, huds, menus, unload = {}, {}, {}, nil
G.joaat = joaat G.blocked = {}
vise = {
    log = function(s) assert(#s <= 256) table.insert(G.logs, s) end, joaat = joaat,
    storage = { get = function(k) return G.store[k] end, set = function(k, v) G.store[k] = v return true end },
    events = { on = function(n, f) G.events[n] = f end, emit = function(n, m) table.insert(G.sent, m) for k, v in pairs(m) do assert(type(v) == "string") end
        if G.plugin and m.cmd == "hello" then G.events["vi_emotes:pose_status"]({ cmd = "ready", version = "1.0.65" }) end return 1 end },
    memory = { read = function(at, n) local b = buffer.create(n) local l = {} for h in pairs(G.peds) do table.insert(l, h) end table.sort(l)
        if at == 0x20000 then buffer.writeu32(b, 0x10, #l) return b end for i, h in ipairs(l) do buffer.writestring(b, (i - 1) * 16, h) end return b end },
    input = {
        is_down = function(k) return G.keys[k] == true end, pad_connected = function() return G.pad ~= nil end, pad_name = function() return G.pad_name or "Xbox Wireless Controller" end,
        pad_is_down = function(b) return G.pad ~= nil and G.pad[b] == true end, pad_axis = function(a) return G.axes[a] or 0 end },
    native = { available = function() return true end, handle_valid = function(h) return #h == 16 and h ~= string.rep("\0", 16) end,
        call = function(n, sig, ...)
            local want = 0
            for tok in string.gmatch(string.match(sig, "^(.-)%->"), "[^,]+") do want += if tok == "v3" then 3 else 1 end
            assert(want == select("#", ...), n .. " wants " .. want .. " values, got " .. select("#", ...))
            for i = 1, select("#", ...) do assert(select(i, ...) ~= nil, n .. " got nil") end
            G.calls[n] = (G.calls[n] or 0) + 1
            if G.broken == n then error("not found") end
            local f = N[n]
            if f then return f(...) end
        end },
    anim = { pose = {
        set_many = function(ped, rows, o)
            if not G.pose_ok then return false, "pose_unavailable" end
            local c = 0
            for i, r in pairs(rows) do assert(type(i) == "number" and i >= 0) local q = r.rot local l = q.x ^ 2 + q.y ^ 2 + q.z ^ 2 + q.w ^ 2 assert(math.abs(l - 1) < 0.02, "quaternion length " .. l) c += 1 end
            assert(o.weight >= 0 and o.weight <= 1 and o.ttl > 0) G.pose = rows G.weight = o.weight G.posed = c return true end,
        clear = function() G.pose = {} G.weight = 0 return true end } },
    audio = { play_at = function(f) G.sounds[f] = (G.sounds[f] or 0) + 1 return 1 end, listener = function() end, stop = function() return true end, playing = function() return true end, move = function() return true end },
    ui = { on_hud = function(f) table.insert(huds, f) end, on_menu = function(f) table.insert(menus, f) end, viewport_size = function() return 1920, 1080 end, measure_text = function(s) return #s * 9, 16 end,
        draw_line = function(...) for i = 1, 9 do local v = select(i, ...) assert(v - v == 0) end G.drawn += 1 if G.rec then G.rec("L", ...) end end, draw_rect = function(...) G.drawn += 1 if G.rec then G.rec("R", ...) end end,
        draw_text_px = function(x, y, s, size, r, g, b, a, w) assert(type(s) == "string" and size > 0 and a - a == 0) if G.rec then G.rec("P", x, y, s, size, r, g, b, a, w) end return true end, measure_text_px = function(s, size) return #s * size * 0.52, size end,
        draw_text = function(x, y, s, ...) assert(type(s) == "string") if G.rec then G.rec("T", x, y, s, ...) end end,
        window = function(_, f) f() end, checkbox = function(_, v) return v, false end, slider_float = function(_, v) return v, false end, button = function() return false end, separator = function() end, text = function(s) assert(type(s) == "string") end },
    on_tick = function(f) table.insert(ticks, f) end, on_unload = function(f) unload = f end,
}
G.max_steps = 0
function G.frame()
    G.cmd, G.blocked = nil, {}
    if __steps then __steps(1) end
    for _, f in ipairs(ticks) do f(G.dt) end
    if __steps then G.max_steps = math.max(G.max_steps, __steps(1)) end
    for _, f in ipairs(huds) do f() end
    for _, f in ipairs(menus) do f() end
    -- the game's part of the frame
    G.shown = snap()
    local dt = G.dt * G.scale
    G.t += dt
    if G.cmd and G.obey then G.v = G.cmd end
    if not G.obey and G.cmd then G.v = { 0, 0, 0 } end
    local down = G.p[3] - 1
    local fl = ray({ G.p[1], G.p[2], G.p[3] }, { G.p[1], G.p[2], -5 })
    local gz = if fl then fl[3] else 0
    if G.grav then
        if G.p[3] - gz > 1.03 then G.v = { G.v[1], G.v[2], G.v[3] - 9.8 * dt }
        else
            local kx = (if G.keys.D then 1 else 0) - (if G.keys.A then 1 else 0) + (G.axes.LX or 0)
            local ky = (if G.keys.W then 1 else 0) - (if G.keys.S then 1 else 0) + (G.axes.LY or 0)
            local s, c = math.sin(G.cam[1]), math.cos(G.cam[1])
            G.v = { (kx * c - ky * s) * 4, (kx * s + ky * c) * 4, 0 }
            if kx ~= 0 or ky ~= 0 then G.h = math.atan2(-G.v[1], G.v[2]) end
        end
    end
    local l = math.sqrt(G.v[1] ^ 2 + G.v[2] ^ 2 + G.v[3] ^ 2) * dt
    if l > 1e-6 then
        local q = { G.p[1] + G.v[1] * dt, G.p[2] + G.v[2] * dt, G.p[3] + G.v[3] * dt }
        local d = { G.v[1] * dt / l, G.v[2] * dt / l, G.v[3] * dt / l }
        local hit, n = ray(G.p, { q[1] + d[1] * 0.3, q[2] + d[2] * 0.3, q[3] + d[3] * 0.3 })
        if hit and math.abs(n[3]) < 0.5 then G.bumps = (G.bumps or 0) + 1 else G.p = q end
    end
    if G.grav and G.p[3] < gz + 1 then G.p[3] = gz + 1 if G.v[3] < -12 and not G.inv then G.hurt = true end G.v[3] = 0 end
    for _, o in pairs(G.peds) do if o.v then o.p = { o.p[1] + o.v[1] * dt, o.p[2] + o.v[2] * dt, math.max(1, o.p[3] + o.v[3] * dt) } o.v[3] -= 9.8 * dt if o.p[3] <= 1 then o.v = nil end end end
    if G.each then G.each() end
end
function G.run(s) for _ = 1, math.floor(s / G.dt + 0.5) do G.frame() end end
function G.key(k, s) G.keys[k] = true G.run(s or 0.06) G.keys[k] = nil G.run(0.03) end
function G.unload(r) unload(r) end
