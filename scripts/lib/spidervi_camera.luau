-- spiderVI: the camera while you fly. Behind you, a little late, wider when you are fast, leaning into curves.
-- You look around as always: it takes its direction from the game's own camera, which goes on underneath.
local C = require("spidervi_core")
local K = { on = false, bad = false, pos = nil, look = { 0, 1, 0 }, view = nil }
local cam, w, want_on = nil, 0, false
local pivot, dist, fov, roll, tip, base_fov = nil, 1, 50, 0, 0, 50
local last_h, turn_v = 0, 0
local shake, shake_t = 0, 0
local ray = nil -- set by the entry file: W.ray
local off_n, look_n, last_look = 0, 0, nil
function K.setup(fn) ray = fn end
function K.kick(a) shake = math.min(1.4, math.max(shake, a)) end

-- three directions of a camera: right, forwards, up
local function basis(rx, ry, rz)
    local cx, sx, cz, sz = math.cos(rx), math.sin(rx), math.cos(rz), math.sin(rz)
    local f = { -sz * cx, cz * cx, sx }
    local r = { cz, sz, 0 }
    local u = C.cross(r, f)
    if ry ~= 0 then -- lean: turns right and up about forwards
        local c, s = math.cos(ry), math.sin(ry)
        r, u = C.add(C.mul(r, c), u, -s), C.add(C.mul(u, c), r, s)
    end
    return r, f, u
end

-- ------------------------------------------------------------------ from the world to the screen
-- The game can only tell where visible points are. A web often starts on the screen and ends far above it, so the
-- mod measures the zoom with one point and works out the rest itself.
local bx, by = buffer.create(16), buffer.create(16)
local zx, zy = nil, nil
function K.measure(shown_pos, r, f, u, aspect, shown_fov)
    local ky = 0.5 / math.tan(math.rad(math.clamp(shown_fov or 50, 15, 120)) / 2)
    local kx = ky / aspect
    local p = C.add(C.add(C.add(shown_pos, f, 10), r, 1.5), u, 1.5)
    if C.call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", p[1], p[2], p[3], bx, by) == true then
        local x, y = buffer.readf32(bx, 0), buffer.readf32(by, 0)
        if C.finite(x, y) then
            local mx, my = (x - 0.5) / 0.15, (0.5 - y) / 0.15
            if mx > 0.2 and mx < 3 and my > 0.3 and my < 4 and math.abs(my / mx / aspect - 1) < 0.35 then kx, ky = mx, my end
        end
    end
    zx = if zx then zx + (kx - zx) * 0.5 else kx
    zy = if zy then zy + (ky - zy) * 0.5 else ky
end
-- the point as { right, forwards, up } of the camera that will be on the screen
function K.inside(p)
    local v = K.view
    local d = C.sub(p, v.p)
    return { C.dot(d, v.r), C.dot(d, v.f), C.dot(d, v.u) }
end
function K.screen(q) return 0.5 + q[1] / q[2] * zx, 0.5 - q[3] / q[2] * zy end
function K.zoom() return zy or 1 end

-- ------------------------------------------------------------------ the camera itself
local function hold(ms) C.call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", K.on, false, ms or 0, true, false, 0) end
local function fail(why)
    K.bad = true
    C.log("own camera switched off (" .. why .. "), the game's camera stays")
end
function K.stop() -- at once
    if cam then
        if K.on then K.on = false hold() end
        C.call("CAMERA::SET_CAM_ACTIVE", "i32,b->", cam, false)
        C.call("CAMERA::DESTROY_CAM", "i32,b->", cam, false)
    end
    K.on, cam, w, pivot, want_on, roll, tip, shake = false, nil, 0, nil, false, 0, 0, 0
end
local function start(p, rx, rz, f)
    local h = C.call("CAMERA::CREATE_CAMERA_WITH_PARAMS", "u32,v3,v3,f32,b,i32->i32", C.hash("DEFAULT_SCRIPTED_CAMERA"), p[1], p[2], p[3], rx, 0, rz, f, true, 2)
    if type(h) ~= "number" or h == 0 or h == -1 then fail("could not be made") return false end
    cam = h
    C.call("CAMERA::SET_CAM_ACTIVE", "i32,b->", cam, true)
    K.on = true
    hold()
    off_n, look_n, last_look = 0, 0, nil
    return true
end

-- g: the game's camera { p, rx, rz }. me: where the character is now, v: its speed. fly: whether to use this camera
function K.update(ped, g, me, v, moved, fly, calm, corner, dt, real_dt)
    local speed = C.len(v)
    local shown = K.on and K.view
    local f0 = C.call("CAMERA::GET_GAMEPLAY_CAM_FOV", "->f32")
    if C.finite(f0) and f0 > 15 and f0 < 110 then base_fov = f0 end
    fly = fly and C.cfg.camera and not K.bad
    if fly and not K.on then
        if not start(g.p, g.rx, g.rz, base_fov) then fly = false else
            w, fov, roll, tip = 0, base_fov, 0, 0
            pivot, dist, last_h, turn_v = C.add(me, { 0, 0, 1 }, 0.35), 1, C.heading(v), 0
        end
    end
    if K.on then
        w = math.clamp(w + (if fly then dt / 0.45 else -dt / 0.4), 0, 1)
        if not fly and w <= 0 then K.stop() end
    end
    local aspect = K.aspect or 1.7778
    if not K.on then -- the game's camera: it will move along with you in this picture
        local r, f, u = basis(g.rx, 0, g.rz)
        K.measure(g.p, r, f, u, aspect, base_fov)
        K.view = { p = C.add(g.p, moved), r = r, f = f, u = u }
        K.pos, K.look = nil, nil
        return
    end
    if shown then K.measure(shown.p, shown.r, shown.f, shown.u, aspect, shown.fov) end

    -- is it really this camera that the player sees, and does the game's camera still listen?
    local sx, sy, sz = C.call("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
    if shown and C.finite(sx, sy, sz) then
        if C.dist({ sx, sy, sz }, shown.p) > 6 + speed * 0.2 and C.dist({ sx, sy, sz }, g.p) < 3 then off_n += 1 else off_n = 0 end
        if off_n > 45 then K.stop() fail("the game does not show it") return K.update(ped, g, me, v, moved, false, calm, corner, dt, real_dt) end
    end
    local lx = C.call("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, C.hash("INPUT_LOOK_LR"))
    if C.finite(lx) and math.abs(lx) > 0.15 then
        if last_look and math.abs(C.wrap(g.rz - last_look)) < 1e-5 then look_n += 1 else look_n = 0 end
        if look_n > 40 then K.stop() fail("the view cannot be turned with it") return K.update(ped, g, me, v, moved, false, calm, corner, dt, real_dt) end
    end
    last_look = g.rz

    -- the point it looks at follows you with a short delay
    local goal = C.add(me, { 0, 0, 1 }, 0.35)
    local lag = C.sub(pivot, goal)
    lag = { lag[1] * math.exp(-15 * dt), lag[2] * math.exp(-15 * dt), lag[3] * math.exp(-11 * dt) }
    local lf = C.flat(lag)
    if lf > 1.7 then lag[1] *= 1.7 / lf lag[2] *= 1.7 / lf end
    lag[3] = math.clamp(lag[3], -0.6, 0.6)
    pivot = C.add(goal, lag)
    -- lean into curves
    local h = if C.flat(v) > 6 then C.heading(v) else last_h
    local tv = math.clamp(C.wrap(h - last_h) / math.max(dt, 0.001), -5, 5)
    last_h = h
    turn_v += (tv - turn_v) * C.ease(5, dt)
    local lean = math.clamp(-turn_v * speed * 0.0022, -0.11, 0.11) + (corner or 0) * 0.13
    if calm then lean = 0 end
    roll += (lean - roll) * C.ease(4.5, dt)
    -- look a little down when falling and up when rising
    local dip = if calm or speed < 8 then 0 else math.clamp(v[3] / 60, -0.24, 0.13)
    tip += (dip - tip) * C.ease(2.2, dt)
    -- wider and further away when fast
    local k = math.clamp((speed - 10) / 42, 0, 1)
    k = k * k * (3 - 2 * k)
    fov += (base_fov + (if calm then 0 else 15 * k) - fov) * C.ease(3.2, dt)
    local far = if calm then 3.2 else 3.3 + 0.9 * k
    local rx = math.clamp(g.rx + tip * w, -1.35, 1.2)
    local _, f = basis(rx, 0, g.rz)
    local eye = C.add(C.add(pivot, f, -far), { 0, 0, 1 }, 0.35)
    -- never inside a house
    local d = C.sub(eye, pivot)
    local free = 1
    if ray then
        local n = C.norm(d)
        local hit = ray(pivot, C.add(eye, n, 0.35), ped)
        if hit then free = math.clamp((hit.d - 0.35) / C.len(d), 0.12, 1) end
    end
    dist = if free < dist then free else math.min(free, dist + (1 - dist) * C.ease(3, dt) + 0.05 * dt)
    dist = math.min(dist, 1)
    eye = C.add(pivot, d, dist)
    -- from and to the game's camera
    local e = w * w * (3 - 2 * w)
    local p = C.lerp(C.add(g.p, moved), eye, e)
    rx = g.rx + (rx - g.rx) * e
    local ry, rz, fo = roll * e, g.rz, base_fov + (fov - base_fov) * e
    -- shake: hard at first, gone after half a second. At top speed a fine tremble
    shake_t += real_dt
    shake *= math.exp(-6.5 * real_dt)
    local a = shake * shake * 0.05 + 0.0016 * k * (if calm then 0 else 1)
    if a > 1e-5 then
        rx += a * (math.sin(shake_t * 61) + math.sin(shake_t * 37 + 1)) * 0.5
        rz += a * (math.sin(shake_t * 53 + 2) + math.sin(shake_t * 31)) * 0.5
        ry += a * math.sin(shake_t * 43 + 4) * 0.7
    end
    rz = C.wrap(rz)
    C.call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam, p[1], p[2], p[3], false)
    C.call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam, rx, ry, rz, 2, false)
    C.call("CAMERA::SET_CAM_FOV", "i32,f32->", cam, fo)
    local r, ff, u = basis(rx, ry, rz)
    K.view = { p = p, r = r, f = ff, u = u, fov = fo }
    K.pos, K.look = p, ff
end
return K
