-- spiderVI: how you move. Every state works out where you are next and how fast; `drive` makes it happen.
local C = require("spidervi_core")
local I = require("spidervi_input")
local W = require("spidervi_world")
local B = require("spidervi_body")
local F = require("spidervi_fx")
local K = require("spidervi_camera")
local M = {
    on = false, state = "ground", ped = nil, p = { 0, 0, 0 }, v = { 0, 0, 0 }, h = 0, floor = nil, water = false,
    cam = { 0, 0, 0 }, look = { 0, 1, 0 }, cam_h = 0, t = 0, air_t = 0, scale = 1,
    webs = {}, loose = {}, mark = nil, focus = 0, trick = 0, trick_t = 0, note = "", note_t = 0, enemy = nil, hold = 0, drive = "PLACE", charge = 0,
}
local b = I.b
local UP = { 0, 0, 1 }
local G, HIP = 21, 1.0
local side, cd, zip_cd, zips, lift_t = 1, 0, 0, 0, 0
local rope, point, wall, glide, corner, land = nil, nil, nil, nil, nil, nil
local safe_t, safe_on, grav_off, frozen = 0, false, false, 0
local sent, miss, good = nil, 0, 0
local trick_dir, spin_t = nil, 0

function M.say(s) M.note, M.note_t = s, 1.6 end
local function set(s) M.state, M.t = s, 0 end
local function speed() return C.len(M.v) end
local function web(s, a, real, n) -- a new line from a hand to a point
    table.insert(M.webs, { side = s, a = a, t = 0, real = real, n = n })
end
function M.cut() -- lets go of all lines; they fall
    for _, w in ipairs(M.webs) do
        if #M.loose < 6 then table.insert(M.loose, { a = w.a, q = B.hand_at(M.p, M.h, w.side, C.add(M.p, UP, 0.6)), v = C.mul(M.v, 0.8), t = 0 }) end
    end
    table.clear(M.webs)
end

-- the same move never looks the same twice in a row
local last_pick = {}
local function choose(kind, list)
    local n = math.random(#list - (if last_pick[kind] then 1 else 0))
    if last_pick[kind] and n >= last_pick[kind] then n += 1 end
    last_pick[kind] = n
    return list[n]
end
local function hand(s) return if s > 0 then "_r" else "_l" end
local function flip() return choose("flip", { "rel_b", "rel_c", "rel_d" }) .. hand(side) end
M.flip = flip
local wait_t = 0 -- until a flip is over, a held button does not start the next web

-- where the stick points, seen from the camera. nil when it is at rest
function M.want()
    if math.abs(I.x) + math.abs(I.y) < 0.2 then return nil end
    local f = C.dir(M.cam_h)
    return C.norm({ f[1] * I.y + f[2] * I.x, f[2] * I.y - f[1] * I.x, 0 })
end

-- ------------------------------------------------------------------ leaving and touching the ground
local function gravity(on)
    if on ~= not grav_off then C.call("ENTITY::SET_ENTITY_HAS_GRAVITY", "h,b->", M.ped, on) end
    grav_off = not on
end
local function protect(on)
    if on then
        safe_t = 1.6
        if not safe_on then
            safe_on = true
            C.call("PED::SET_PED_CAN_RAGDOLL", "h,b->", M.ped, false)
            if C.cfg.safe then C.call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", M.ped, true) end
        end
    elseif safe_on then
        safe_on = false
        C.call("PED::SET_PED_CAN_RAGDOLL", "h,b->", M.ped, true)
        if C.cfg.safe then C.call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", M.ped, false) end
    end
end
M.protect = protect
local function take() -- from the game to the script
    if M.state == "ground" then lift_t = 0.14 sent = nil end
    protect(true)
    M.air_t = 0
end
local function give() -- back to the game
    M.cut()
    rope, point, wall, glide, corner, land = nil, nil, nil, nil, nil, nil
    if M.air_t > 0.7 then C.call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", M.ped, false, false) end
    gravity(true)
    C.call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", M.ped, M.v[1], M.v[2], math.min(0, M.v[3]))
    M.charge, trick_dir, sent = 0, nil, nil
    set("ground")
end
M.give = give

function M.fly(v, clip, o) -- into free flight with this speed
    take()
    M.cut()
    rope, point, wall, glide, corner = nil, nil, nil, nil, nil
    M.v = v
    set("air")
    B.play(clip or "jump", o or { restart = true })
    wait_t = 0
end

local function touch_down(dt)
    local fast, down = C.flat(M.v), M.v[3]
    M.cut()
    rope, glide, corner = nil, nil, nil
    zips = 0
    if M.trick_t > 0 then M.trick, M.trick_t = 0, 0 end
    trick_dir = nil
    M.p = { M.p[1], M.p[2], (M.floor or (M.p[3] - HIP)) + HIP }
    if M.diving and down < -24 then
        land = { len = 0.8, v = { 0, 0, 0 } }
        B.play("hero", { restart = true, blend = 0.08 })
        F.sound("slam") F.shake(math.clamp(-down / 45, 0.4, 1.3))
        M.slam = math.clamp(-down / 40, 0.5, 1.4)
    elseif fast > 9 or down < -15 then
        local d = M.want() or C.level(M.v, C.dir(M.h))
        land = { len = 0.5, v = C.mul(d, math.clamp(fast * 0.7, 7, 13)) }
        B.play("roll", { restart = true, blend = 0.1 })
        F.sound("land")
    else
        F.sound("land", nil, 0.5)
        M.v = { M.v[1], M.v[2], 0 }
        B.stop()
        give()
        return
    end
    M.diving = false
    set("land")
end

-- ------------------------------------------------------------------ what one can start in the air or from a wall
local function start_swing()
    if cd > 0 then return false end
    local want = M.want()
    local cam = C.dir(M.cam_h)
    local fwd = want or (if C.flat(M.v) > 7 then C.level(C.add(C.mul(cam, 0.65), C.level(M.v), 0.35)) else cam)
    if want and I.y >= -0.3 then fwd = C.level(C.add(want, cam, 0.5), cam) end
    side = -side
    if math.abs(I.x) > 0.55 then side = if I.x > 0 then 1 else -1 end
    local a = W.anchor(M.p, fwd, side, M.ped, M.floor, speed())
    if not a then cd = 0.2 return false end
    -- The line you see goes to the house. The arc itself hangs from a point straight ahead, high enough that
    -- you clear the street, so a web on the left or right does not drag you into the wall.
    local floor = math.max(M.floor or (M.p[3] - 60), W.floor({ M.p[1] + fwd[1] * 16, M.p[2] + fwd[2] * 16, M.p[3] + 2 }, M.ped, 90) or -1e9)
    local s0 = math.clamp(speed() * 0.98, 15, 52 * C.cfg.speed)
    local drop = math.clamp(M.p[3] - floor - 2.6, 0.9, 30)
    local rise = math.clamp(a.p[3] - M.p[3], 13, 26) + s0 * 0.12
    local ahead = math.clamp(math.sqrt((rise + drop) ^ 2 - rise * rise), 5, 40)
    local L = math.sqrt(rise * rise + ahead * ahead)
    local phi = -math.atan2(ahead, rise)
    local along = C.dot(M.v, fwd) * math.cos(phi) + M.v[3] * math.sin(phi)
    s0 = if along > 0 then s0 else 15
    local slip = C.sub(M.v, { fwd[1] * math.cos(phi) * s0, fwd[2] * math.cos(phi) * s0, math.sin(phi) * s0 })
    rope = { a = a.p, L = L, phi = phi, phi0 = phi, s = s0, fwd = fwd, side = side, slip = slip }
    take()
    M.diving, glide, corner, trick_dir = false, nil, nil, nil
    table.clear(M.webs)
    web(side, a.p, a.real, a.n)
    rope.clip = "swing_" .. choose("swing", { "a", "b", "c", "a" }) .. hand(side)
    F.sound("thwip")
    set("swing")
    return true
end
local function start_zip()
    if zip_cd > 0 then return end
    local d = M.want() or C.level(C.add(C.dir(M.cam_h), C.level(M.v, C.dir(M.cam_h)), 0.4))
    local rise = math.clamp(M.look[3] * 14 + 5 - zips * 2.5, -8, 11)
    local s = math.max(27 * C.cfg.speed, C.flat(M.v) + 5)
    M.v = { d[1] * s, d[2] * s, rise }
    zips += 1
    zip_cd = 0.55
    take() M.cut()
    M.diving, trick_dir = false, nil
    local to = C.add(C.add(M.p, d, 24), UP, 7)
    web(-1, C.add(to, { d[2], -d[1], 0 }, -1.2)) web(1, C.add(to, { d[2], -d[1], 0 }, 1.2))
    F.sound("zip")
    B.play("zip", { restart = true, blend = 0.12 })
    set("zip")
end
local function start_point(mark)
    local q = if mark.kind == "wall" then C.add(mark.p, UP, 0) else C.add(mark.p, UP, HIP)
    take() M.cut()
    M.diving = false
    point = { a = M.p, q = q, u = 0, len = math.max(0.28, C.dist(M.p, q) / (44 * C.cfg.speed)), kind = mark.kind, n = mark.n, launch = false }
    M.h = C.heading(C.level(C.sub(q, M.p), C.dir(M.h)))
    web(-1, mark.p, true, mark.n) web(1, mark.p, true, mark.n)
    F.sound("zip")
    B.play("zipto", { restart = true, blend = 0.12 })
    set("point")
end
local function start_glide()
    take() M.cut()
    local d = C.level(M.v, C.dir(M.h))
    glide = { s = math.max(18, speed()), a = math.clamp(math.asin(math.clamp(M.v[3] / math.max(1, speed()), -1, 1)), -1.0, 0.3), h = C.heading(d), r = 0 }
    M.diving, trick_dir = false, nil
    F.sound("whoosh")
    B.play("glide", { restart = true })
    set("glide")
end
local function start_corner(s)
    local d = C.level(M.v, C.dir(M.h))
    local right = { d[2] * s, -d[1] * s, 0 }
    local hit = W.along(C.add(M.p, UP, 2), C.norm({ right[1] + d[1] * 0.35, right[2] + d[2] * 0.35, 0.12 }), 45, M.ped)
    corner = { s = s, t = 0, v = math.clamp(C.flat(M.v) * 1.04, 16, 48) }
    take() M.cut()
    web(s, if hit then hit.p else C.add(C.add(M.p, right, 22), UP, 7), hit ~= nil, if hit then hit.n else nil)
    F.sound("thwip")
    set("corner")
end
local function start_wall(hit, incoming)
    take() M.cut()
    rope, glide, corner = nil, nil, nil
    zips = 0
    M.diving, trick_dir = false, nil
    local n = C.level(hit.n)
    local t = { -n[2], n[1], 0 }
    local along = C.dot(incoming, t)
    wall = { n = n, p = hit.p, run = b.swing.down, dir = if math.abs(along) > 14 and math.abs(along) > math.abs(C.dot(incoming, n)) * 1.3 then C.norm({ t[1] * along, t[2] * along, math.abs(along) * 0.25 }) else UP, off = math.clamp(hit.d, 0.4, 1) }
    F.sound("land", nil, 0.5)
    set("wall")
end
M.start_wall = start_wall

-- moves from M.p to q; true when something was in the way and a new state began
local function through(q, v)
    local d = C.sub(q, M.p)
    local l = C.len(d)
    if l < 0.005 then return false end
    local dir = C.mul(d, 1 / l)
    local hit = W.ray(M.p, C.add(q, dir, 0.55), M.ped, W.SOLID)
    if hit then
        if hit.n[3] > 0.55 then
            M.floor = hit.p[3]
            M.p = { hit.p[1], hit.p[2], hit.p[3] + HIP }
            M.v = v
            touch_down()
            return true
        elseif math.abs(hit.n[3]) <= 0.55 and W.wall(C.add(M.p, dir, math.max(0, hit.d - 1)), C.mul(C.level(hit.n), -1), 2.4, M.ped) then
            M.p = C.add(hit.p, C.level(hit.n), 0.6)
            start_wall(hit, v)
            return true
        else -- small things and ceilings: slide along
            local into = C.dot(v, hit.n)
            M.v = if into < 0 then C.sub(v, C.mul(hit.n, into)) else v
            local s = C.add(M.p, dir, math.max(0, hit.d - 0.55))
            M.p = C.add(s, hit.n, 0.05)
            return true
        end
    end
    return false
end
local function face(d, dt, k) M.h += C.wrap(C.heading(d) - M.h) * C.ease(k or 9, dt) end
local function descend() -- the floor is reached
    if M.floor and M.v[3] <= 0.5 and M.p[3] - M.floor <= HIP + 0.02 then
        if M.water then
            M.p[3] = M.floor + 0.2
            M.cut() B.stop() give()
            M.v = { 0, 0, 0 }
        else touch_down() end
        return true
    end
    return false
end

local ST = {}
-- ------------------------------------------------------------------ states
function ST.ground(dt)
    -- the game walks you; jumps, walls and falls are ours
    local x, y, z = C.call("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", M.ped, -1)
    if C.finite(x, y, z) then M.v = { x, y, z } end
    M.h = C.call("ENTITY::GET_ENTITY_HEADING", "h->f32", M.ped) or M.h
    if not C.finite(M.h) then M.h = 0 end
    if M.busy then return end
    local high = if M.floor then M.p[3] - M.floor else 99
    if C.call("PED::IS_PED_SWIMMING", "h->b", M.ped) == true then
        M.swim = true
        if b.jump.up then M.fly(C.add(C.mul(M.want() or C.dir(M.h), 8), UP, 12)) end
        M.charge = 0
        return
    end
    M.swim = false
    if high > 2.6 and M.v[3] < -1 or high > 5 then
        if M.v[3] > 4 then return end -- thrown up by something: wait
        M.fly({ M.v[1], M.v[2], M.v[3] }, "fall")
        return
    end
    local want = M.want()
    if b.swing.down and want then -- running fast; into a wall means up the wall
        C.call("PAD::SET_CONTROL_VALUE_NEXT_FRAME", "i32,u32,f32->b", 0, C.hash("INPUT_SPRINT"), 1)
        C.call("PLAYER::_SET_SCRIPTED_PLAYER_MOVE_SPEED_MULTIPLIER", "f32,b->", 1.45, false)
        M.fast_run = true
        local hit = W.wall(M.p, want, 1.3, M.ped)
        if hit and C.dot(want, hit.n) < -0.4 then
            M.p = C.add(M.p, UP, 0.5)
            start_wall(hit, { 0, 0, 1 })
            return
        end
    elseif M.fast_run then
        M.fast_run = false
        C.call("PLAYER::_RESET_SCRIPTED_PLAYER_MOVE_SPEED_MULTIPLIER", "->")
    end
    if (b.zip.hit or (b.aim.down and b.swing.hit)) and M.mark then start_point(M.mark) return end
    if b.jump.down then
        M.charge = math.clamp((b.jump.t - 0.16) / 0.75, 0, 1)
        if M.charge > 0 then B.play("charge") end
    elseif b.jump.up then
        local k = math.clamp((b.jump.last - 0.16) / 0.75, 0, 1)
        local d = want or C.level(M.v, C.dir(M.h))
        local run = math.max(C.flat(M.v) * 1.15, if want then 7 + 6 * k else 2 * k)
        M.charge = 0
        F.sound(if k > 0.5 then "whoosh" else "dodge")
        if k > 0.9 then F.shake(0.3) end
        M.fly({ d[1] * run, d[2] * run, (10 + 11 * k) }, "jump", { restart = true, blend = 0.1 })
    end
end

local function tricks(dt)
    if b.attack.down and not M.enemy and M.air_t > 0.2 then
        local n = if I.y > 0.4 then "t_front" elseif I.y < -0.4 then "t_back" elseif I.x < -0.4 then "t_left" elseif I.x > 0.4 then "t_right" else "t_chill"
        if n ~= trick_dir then
            trick_dir = n
            B.play(n, { restart = true, blend = 0.16 })
            F.sound("whoosh", nil, 0.5)
        end
        spin_t += dt
        if spin_t > 0.5 then
            spin_t = 0
            M.trick += 1 M.trick_t = 3
            M.focus = math.min(100, M.focus + 3)
            M.say(C.t("TRICK x", "TRICK x") .. M.trick)
        end
        return true
    end
    if trick_dir then trick_dir = nil spin_t = 0 B.play("fall") end
    return false
end
local function flight_moves() -- true when one of them started
    if (b.zip.hit or (b.aim.down and b.swing.hit)) and M.mark then start_point(M.mark) return true end
    if b.swing.down and not b.aim.down and M.air_t > 0.1 and (b.swing.hit or M.t > wait_t and (M.v[3] < 5 or M.t > 0.8)) and start_swing() then return true end
    if b.jump.hit then start_zip() return true end
    if b.wings.hit or (b.strike.hit and not M.enemy) then start_glide() return true end
    if b.dodge.hit and math.abs(I.x) > 0.3 then start_corner(if I.x > 0 then 1 else -1) return true end
    return false
end
function ST.air(dt)
    if M.t > 0.05 and flight_moves() then return end
    M.diving = b.dive.down
    local g = if M.diving then 38 elseif trick_dir then 14 else G
    local v = M.v
    local want = M.want()
    if want then
        local along = C.dot(v, want)
        if along < 15 * C.cfg.speed then v = C.add(v, want, 20 * dt) else v = C.add(v, C.sub(want, C.level(v, want)), 13 * dt) end
    end
    local fast = C.flat(v)
    if fast > 40 * C.cfg.speed then local k = 1 - 0.5 * dt v = { v[1] * k, v[2] * k, v[3] } end
    v = { v[1], v[2], math.max(v[3] - g * dt, if M.diving then -75 else -48) }
    local q = C.add(M.p, v, dt)
    if through(q, v) then return end
    M.v, M.p = v, q
    if fast > 2 then face(v, dt) end
    if descend() then return end
    if tricks(dt) then return end
    if M.diving then
        B.play("dive", { blend = 0.18 })
    elseif B.is("dive") then B.play(if v[3] < -20 then "fallfast" else "fall", { blend = 0.3 })
    elseif v[3] < -24 and M.t > 0.9 then B.play("fallfast", { blend = 0.35 })
    elseif B.done() and not B.is("fall") and not (B.is("fallfast") and v[3] < -16) then B.play("fall", { blend = 0.3 }) end
end

function ST.swing(dt)
    local r = rope
    if not r then set("air") return end
    if b.jump.hit then -- jump out of the swing
        local d = C.level(M.v, r.fwd)
        cd = 0.22
        F.sound("whoosh")
        M.fly({ M.v[1] + d[1] * 5, M.v[2] + d[2] * 5, math.max(M.v[3], 0) + 9 }, flip(), { restart = true, blend = 0.12 })
        return
    end
    if b.dodge.hit and math.abs(I.x) > 0.3 then rope = nil start_corner(if I.x > 0 then 1 else -1) return end
    if (b.zip.hit or b.aim.down) and M.mark and (b.zip.hit or b.aim.hit) then rope = nil start_point(M.mark) return end
    -- steering turns the whole arc
    local want = M.want()
    if want then
        local turn = C.wrap(C.heading(want) - C.heading(r.fwd))
        if math.abs(turn) < 2.5 then r.fwd = C.level(C.turn(r.fwd, math.clamp(turn, -1.5 * dt, 1.5 * dt))) end
    end
    local n = math.clamp(math.ceil(dt / 0.009), 1, 8)
    local h = dt / n
    local top = 31 * C.cfg.speed
    local before = { r.L * math.sin(r.phi), -r.L * math.cos(r.phi) }
    for _ = 1, n do
        local g = -G * math.sin(r.phi)
        local push = math.clamp((top - r.s) * 1.3, -5, 15) -- keeps the flow: slow swings gain, very fast ones calm down
        r.s = math.max(6, r.s + (g + push) * h)
        r.phi += r.s / r.L * h
    end
    local dx, dz = r.L * math.sin(r.phi) - before[1], -r.L * math.cos(r.phi) - before[2]
    r.slip = C.mul(r.slip, math.exp(-9 * dt))
    local p = C.add({ M.p[1] + r.fwd[1] * dx, M.p[2] + r.fwd[2] * dx, M.p[3] + dz }, r.slip, dt)
    if M.floor and p[3] < M.floor + 2.1 then p[3] += math.min(M.floor + 2.1 - p[3], 16 * dt) end -- never drag through the street
    local v = { r.fwd[1] * math.cos(r.phi) * r.s, r.fwd[2] * math.cos(r.phi) * r.s, math.sin(r.phi) * r.s }
    if through(p, v) then return end
    M.p, M.v = p, v
    face(r.fwd, dt, 9)
    local phi = r.phi
    -- the clip is made for this arc: its time is the angle of the web, so reach, pull and kick happen in the right place
    B.play(r.clip, { at = (if phi < -0.3 and r.phi0 < -0.4 then 0.6 * (phi - r.phi0) / (-0.3 - r.phi0) else math.clamp(phi + 0.9, 0, 1.72)) + math.max(0, M.t - 1.9) * 0.5, blend = 0.2 })
    local over = phi > 0.66 or M.t > 4
    if not b.swing.down or (over and M.t > 0.25) then
        rope = nil
        local boost = if v[3] > 2 and phi > 0.35 then 3.5 else 0.5
        cd = if b.swing.down then 0.24 else 0.1
        local up = v[3] + boost
        local high = M.floor == nil or p[3] - M.floor > 9
        local cl, wt = "rel_a", 0
        if phi > 0.45 and up > 11 and high then
            cl = choose("release", { "rel_a", "rel_b", "rel_e", "rel_c", "rel_a", "rel_d" })
            wt = ({ rel_b = 0.78, rel_c = 0.8, rel_d = 0.78, rel_e = 0.7 })[cl] or 0.4
        elseif phi > 0.3 and up > 7 then cl, wt = choose("low", { "rel_a", "rel_e" }), 0.3 end
        M.fly({ v[1] * 1.03, v[2] * 1.03, up }, cl .. hand(r.side), { restart = true, blend = if phi > 0.3 then 0.12 else 0.22 })
        wait_t = wt
        M.focus = math.min(100, M.focus + 0.6)
    end
end

function ST.zip(dt)
    if b.swing.hit and start_swing() then return end
    local q = C.add(M.p, M.v, dt)
    if through(q, M.v) then return end
    M.p = q
    M.v = { M.v[1], M.v[2], M.v[3] - 6 * dt }
    face(M.v, dt, 16)
    if descend() then return end
    if M.t > 0.3 then M.cut() set("air") wait_t = 0.35 end
end

local function perch()
    M.v = { 0, 0, 0 }
    zips = 0
    M.cut()
    B.play("perch", { blend = 0.16 })
    F.sound("land", nil, 0.4)
    set("perch")
end
function ST.point(dt)
    local o = point
    if not o then set("air") return end
    if b.jump.hit then o.launch = true end
    o.u += dt / o.len
    local e = math.min(1, o.u)
    local d = C.sub(o.q, o.a)
    local k = e * e * (3 - 2 * e) * 0.35 + e * 0.65
    local kz = if d[3] > 0 then 1 - (1 - k) ^ 2.2 else k -- upwards: first over the edge, then onto the roof
    local q = { o.a[1] + d[1] * k, o.a[2] + d[2] * k, o.a[3] + d[3] * kz + math.sin(e * math.pi) * C.len(d) * 0.035 }
    local v = C.mul(C.sub(q, M.p), 1 / math.max(dt, 0.001))
    if e < 0.9 and through(q, v) then -- something is in the way
        point = nil
        if M.state == "point" then M.fly(C.mul(v, 0.3), "fall") end
        return
    end
    M.v = v
    M.p = q
    if o.u >= 1 then
        point = nil
        if o.launch or b.jump.down and b.jump.t < 0.3 then -- point launch
            local f = M.want() or C.level({ M.look[1], M.look[2], 0 })
            F.sound("whoosh") F.shake(0.25)
            M.focus = math.min(100, M.focus + 2)
            M.fly({ f[1] * 27 * C.cfg.speed, f[2] * 27 * C.cfg.speed, 14 }, "rel_b" .. hand(side), { restart = true, blend = 0.14 })
        elseif o.kind == "wall" then
            start_wall({ p = C.add(o.q, o.n, -0.45), n = o.n, d = 0.45 }, { 0, 0, 0 })
        elseif o.kind == "edge" then perch()
        else M.v = { 0, 0, 0 } M.floor = o.q[3] - HIP touch_down() end
    end
end
function ST.perch(dt)
    M.v = { 0, 0, 0 }
    local want = M.want()
    if want then face(want, dt, 6) end
    if (b.zip.hit or (b.aim.down and b.swing.hit)) and M.mark then start_point(M.mark) return end
    if b.jump.down then
        M.charge = math.clamp((b.jump.t - 0.16) / 0.75, 0, 1)
        if M.charge > 0 then B.play("charge") end
    elseif b.jump.up and M.t > 0.12 then
        local k = math.clamp((b.jump.last - 0.16) / 0.75, 0, 1)
        local d = want or C.dir(M.h)
        M.charge = 0
        F.sound("whoosh")
        M.fly({ d[1] * (13 + 9 * k), d[2] * (13 + 9 * k), 11 + 11 * k }, if k > 0.5 then "jump" else flip(), { restart = true, blend = 0.14 })
        return
    elseif b.swing.hit then
        local d = want or C.dir(M.h)
        M.fly({ d[1] * 12, d[2] * 12, 9 }, "jump")
        return
    elseif b.dodge.hit then
        local d = C.dir(M.h)
        M.fly({ d[1] * 5, d[2] * 5, 1 }, "fall")
        return
    elseif not B.is("perch") and not b.jump.down then B.play("perch") end
    if want and M.t > 0.35 and not b.jump.down then
        M.hold += dt
        if M.hold > 0.22 then M.hold = 0 B.stop() M.v = C.mul(want, 2) give() end
    else M.hold = 0 end
end

function ST.wall(dt)
    local o = wall
    if not o then set("air") return end
    o.run = b.swing.down
    local n = o.n
    local facing = C.mul(n, -1)
    local right = { facing[2], -facing[1], 0 }
    if b.jump.hit and M.t > 0.08 then
        local d = M.want()
        F.sound("whoosh")
        if o.run and o.dir[3] > 0.6 then M.fly(C.add(C.mul(n, 5), UP, 16), "rel_c_r")
        else M.fly(C.add(C.add(C.mul(n, 10), UP, 9), if d and C.dot(d, n) > -0.2 then d else { 0, 0, 0 }, 7), flip()) end
        M.h = C.heading(n)
        return
    end
    if b.dodge.hit then M.fly(C.mul(n, 3.5), "fall") return end
    if (b.zip.hit or (b.aim.down and b.swing.hit)) and M.mark then start_point(M.mark) return end
    -- the stick on the wall: seen from the camera, up stays up while you look at the wall
    local move = nil
    if math.abs(I.x) + math.abs(I.y) > 0.25 then
        local cam = C.dir(M.cam_h)
        local away = C.dot(cam, facing)
        local cr = { cam[2], -cam[1], 0 }
        local sx = I.x * C.dot(cr, right) + I.y * C.dot(cam, right) * (if math.abs(away) < 0.45 then 1 else 0)
        local sy = if away < -0.45 then -I.y elseif math.abs(away) < 0.45 then 0 else I.y
        move = { right[1] * sx, right[2] * sx, sy }
        if C.len(move) < 0.2 then move = nil else move = C.norm(move) end
    end
    if o.run then
        if move then o.dir = C.norm(C.lerp(o.dir, move, C.ease(9, dt)), UP) end
        move = o.dir
    end
    local pace = if o.run then 15.5 * C.cfg.speed else 2.5
    local off = if o.run then 0.90 else 0.36
    o.off += (off - o.off) * C.ease(12, dt)
    local q = if move then C.add(M.p, move, pace * dt) else M.p
    M.v = if move then C.mul(move, pace) else { 0, 0, 0 }
    if move then
        local hit = W.along(M.p, move, pace * dt + 0.75, M.ped, W.SOLID)
        if hit then
            if hit.n[3] > 0.6 then M.floor = hit.p[3] M.p[3] = hit.p[3] + HIP M.v = { 0, 0, 0 } touch_down() return end
            if math.abs(hit.n[3]) < 0.55 then o.n = C.level(hit.n) o.p = hit.p o.dir = UP M.p = C.add(hit.p, o.n, o.off) return end
            q = M.p -- under a balcony
            M.v = { 0, 0, 0 }
        end
    end
    local hit = W.along(C.add(q, n, 0.5), facing, o.off + 2.0, M.ped)
    if hit and math.abs(hit.n[3]) < 0.6 then
        o.n = C.level(C.lerp(n, hit.n, C.ease(18, dt)))
        o.p = hit.p
        M.p = C.add({ hit.p[1], hit.p[2], q[3] }, o.n, o.off)
    else
        if move and move[3] > 0.25 or not move then -- over the top
            local over = C.add(C.add(q, facing, o.off + 0.45), UP, 1.4)
            local top = W.floor(over, M.ped, 3.5)
            if o.run then
                M.fly(C.add(C.mul(facing, 8), UP, 10.5), "rel_b" .. hand(side))
            elseif top then
                M.p = { over[1], over[2], top + HIP }
                wall = nil
                perch()
            else M.fly(C.add(C.mul(facing, 2), UP, 4), "fall") end
            return
        end
        local around = W.along(C.add(q, facing, o.off + 0.55), C.mul(C.level(move or right), -1), 2.6, M.ped)
        if around and math.abs(around.n[3]) < 0.5 then -- around the corner of the house
            o.n = C.level(around.n)
            o.p = around.p
            M.p = C.add(around.p, o.n, o.off)
            o.dir = C.norm(C.add({ facing[1], facing[2], 0 }, UP, o.dir[3]))
        else M.fly(C.add(M.v, UP, 3), "rel_d" .. hand(side)) return end
    end
    if M.floor and M.p[3] - M.floor < HIP - 0.05 and (not move or move[3] <= 0) then M.p[3] = M.floor + HIP M.v = { 0, 0, 0 } touch_down() return end
    local f = C.mul(o.n, -1)
    if o.run and math.abs(o.dir[3]) < 0.62 then
        face(o.dir, dt, 14)
        local d = C.dir(M.h)
        B.play(if o.n[1] * d[2] - o.n[2] * d[1] > 0 then "wrun_l" else "wrun_r", { rate = 1.25 })
    elseif o.run then face(f, dt, 14) B.play("wrun_u", { rate = 1.25 })
    else face(f, dt, 14) if move then B.play("crawl", { rate = 2.1, blend = 0.25 }) else B.play("cling", { blend = 0.3 }) end end
end

function ST.glide(dt)
    local o = glide
    if not o then set("air") return end
    if M.t > 0.15 then
        if b.swing.hit or (b.swing.down and M.t > 0.5) then if start_swing() then return end end
        if (b.zip.hit or (b.aim.down and b.swing.hit)) and M.mark then start_point(M.mark) return end
        if b.wings.hit or b.strike.hit or b.jump.hit then M.fly(M.v, "fall", { blend = 0.3 }) return end
        if b.dive.hit then M.fly(M.v, "dive") return end
    end
    local want_a = -0.07 - I.y * (if I.y > 0 then 0.75 else -0.55) -- forwards goes down, back pulls up
    if I.y < 0 then want_a = -0.07 - I.y * 0.5 end
    if o.s < 15 then want_a = -0.6 end
    o.a += (want_a - o.a) * C.ease(2.6, dt)
    o.r += (I.x - o.r) * C.ease(5, dt)
    o.h -= o.r * 1.35 * dt
    o.s += (-math.sin(o.a) * G * 0.95 - (o.s / 34) ^ 2 * 2.1) * dt
    o.s = math.clamp(o.s, 11, 62)
    local d = C.dir(o.h)
    M.v = { d[1] * math.cos(o.a) * o.s, d[2] * math.cos(o.a) * o.s, math.sin(o.a) * o.s - 0.6 }
    local q = C.add(M.p, M.v, dt)
    if through(q, M.v) then return end
    M.p, M.h = q, o.h
    if descend() then return end
    B.play(if math.abs(o.r) < 0.35 then "glide" elseif o.r < 0 then "glide_l" else "glide_r", { blend = 0.35 })
end

function ST.corner(dt)
    local o = corner
    if not o then set("air") return end
    o.t += dt
    local d = C.turn(C.level(M.v, C.dir(M.h)), -o.s * 4.1 * dt)
    M.v = { d[1] * o.v, d[2] * o.v, 2.2 }
    local q = C.add(M.p, M.v, dt)
    if through(q, M.v) then return end
    M.p = q
    face(d, dt, 18)
    if descend() then return end
    B.play(if o.s > 0 then "corner_r" else "corner_l", { blend = 0.14 })
    if o.t > 0.42 or (o.t > 0.15 and not b.dodge.down) then cd = 0.05 M.fly({ M.v[1], M.v[2], 4 }, "rel_a" .. hand(o.s)) end
end

function ST.land(dt)
    local o = land
    if not o then give() return end
    M.v = C.mul(o.v, math.max(0.35, 1 - M.t / o.len * 0.5))
    local q = C.add(M.p, M.v, dt)
    if C.len(M.v) > 0.5 then
        local hit = W.along(M.p, C.level(M.v), 0.9, M.ped, W.SOLID)
        if hit and hit.n[3] < 0.55 then q = M.p end
        face(M.v, dt, 14)
    end
    local z = W.floor(q, M.ped, 6)
    if not z or M.p[3] - HIP - z > 1.2 then if M.t > 0.1 or not z then land = nil M.fly({ M.v[1], M.v[2], 0 }, "fall") return end end
    M.p = { q[1], q[2], (z or M.p[3] - HIP) + HIP }
    if b.jump.up or (M.t > 0.1 and b.jump.hit) then -- quick recovery
        local d = M.want() or C.level(M.v, C.dir(M.h))
        land = nil
        M.fly({ d[1] * 13, d[2] * 13, 11 }, "rel_b" .. hand(side))
        return
    end
    if M.t > o.len then B.stop() give() end
end

-- a move of the fight: glide to a place while a clip plays, call `hit` on the way
function M.act(a)
    take() M.cut()
    rope, glide, corner, wall = nil, nil, nil, nil
    a.from, a.done = M.p, false
    M.action = a
    B.play(a.clip, { restart = true, blend = 0.09 })
    set("act")
end
function ST.act(dt)
    local a = M.action
    if not a then set("air") return end
    local u = math.clamp(M.t / a.move, 0, 1)
    local q = if a.done and a.to then M.p elseif a.to then C.lerp(a.from, a.to(), 1 - (1 - u) * (1 - u)) else C.add(M.p, a.v or { 0, 0, 0 }, dt)
    if a.arc and not a.done then q[3] += math.sin(u * math.pi) * a.arc end
    if M.floor and q[3] < M.floor + HIP and not a.float then q[3] = M.floor + HIP end
    local d = C.sub(q, M.p)
    if C.len(d) > 0.05 then
        local hit = W.along(M.p, C.norm(d), C.len(d) + 0.45, M.ped)
        if hit then q = M.p end
    end
    M.v = C.mul(C.sub(q, M.p), 1 / math.max(0.001, dt))
    if C.len(M.v) > 60 then M.v = C.mul(C.norm(M.v), 60) end
    M.p = q
    if a.look then local e = a.look() if e then face(C.level(C.sub(e, M.p), C.dir(M.h)), dt, 22) end end
    if not a.done and M.t >= a.at then a.done = true if a.hit then a.hit() end end
    if M.state ~= "act" then return end
    if a.next and a.done and a.next() then return end
    if M.t >= a.len then
        M.action = nil
        local high = if M.floor then M.p[3] - M.floor else 99
        if high < HIP + 0.4 then M.v = { 0, 0, 0 } B.stop() give()
        else M.v = a.out or { 0, 0, 1 } set("air") B.play("fall") end
    end
end

-- ------------------------------------------------------------------ making it happen
local function drive(before, dt)
    local place = C.cfg.drive == "PLACE" or (C.cfg.drive == "AUTO" and M.drive == "PLACE") or lift_t > 0 or M.state == "perch" or M.state == "land"
    lift_t = math.max(0, lift_t - dt)
    gravity(false)
    C.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", M.ped, C.wrap(M.h))
    if place then
        C.call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", M.ped, 0, 0, 0)
        C.call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", M.ped, M.p[1], M.p[2], M.p[3], false, false, false, 0)
        sent = nil
        M.placed = M.p
    else
        local d = C.sub(M.p, before)
        local v = C.mul(d, 1 / dt)
        local l = C.len(v)
        if l > 95 then v = C.mul(v, 95 / l) end
        C.call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", M.ped, v[1], v[2], v[3])
        sent = { from = before, d = d }
        M.placed = nil
    end
end
-- did the game move us as told? If not for a while and nothing is in the way, the script places the character itself
local function watch(real)
    if not sent then return end
    local l = C.len(sent.d)
    if l > 0.08 then
        local got = C.dot(C.sub(real, sent.from), sent.d) / (l * l)
        if got < 0.4 then miss += 1 good = 0 else good += 1 if good > 3 then miss = 0 end end
        if miss >= 9 and C.cfg.drive == "AUTO" and M.drive == "SPEED" then
            local hit = W.along(sent.from, C.mul(sent.d, 1 / l), 1.3, M.ped, W.SOLID)
            if not hit then M.drive = "PLACE" C.log("the game ignores the speed, placing the character instead") end
            miss = 0
        elseif miss >= 14 then miss = 0 M.v = { 0, 0, -1 } if M.state ~= "wall" then M.fly({ 0, 0, -1 }, "fall") end end
    end
end

-- ------------------------------------------------------------------ camera
local cam_last, cam_push, cam_wait, cam_bad = nil, 0, 0, 0
local game_cam = { p = { 0, 0, 0 }, rx = 0, rz = 0 }
local function camera(dt)
    local x, y, z = C.call("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
    if C.finite(x, y, z) then game_cam.p = { x, y, z } end
    local rx, _, rz = C.call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
    if C.finite(rx, rz) then game_cam.rx, game_cam.rz = rx, rz M.cam_h = rz end
    local c = math.cos(game_cam.rx)
    M.cam = K.pos or game_cam.p
    M.look = K.look or { -math.sin(game_cam.rz) * c, math.cos(game_cam.rz) * c, math.sin(game_cam.rx) }
    if not C.cfg.follow or cam_bad > 40 then return end
    if cam_last then
        local moved = C.wrap(M.cam_h - cam_last)
        if math.abs(moved - cam_push) > 0.012 + math.abs(cam_push) * 1.5 or I.look then cam_wait = 1.1 end
        if math.abs(cam_push) > 0.004 and moved * cam_push < 0 then cam_bad += 1 end
    end
    cam_last, cam_push = M.cam_h, 0
    cam_wait = math.max(0, cam_wait - dt)
    local st = M.state
    if cam_wait > 0 or not (st == "swing" or st == "glide" or st == "corner" or st == "zip" or (st == "air" and C.flat(M.v) > 14)) or C.flat(M.v) < 7 then return end
    local d = C.wrap(C.heading(M.v) - M.cam_h)
    if math.abs(d) < 0.03 or math.abs(d) > 2.6 then return end
    cam_push = math.clamp(d * C.ease(if st == "corner" or st == "glide" then 2.6 else 1.5, dt), -0.06, 0.06)
    C.call("CAMERA::_CAM_SET_GAMEPLAY_WORLD_HEADING", "f32,f32,b->", C.wrap(M.cam_h + cam_push), 1, false)
end

function M.update(ped, dt)
    if ped ~= M.ped then
        M.ped = ped
        grav_off, safe_on, sent, M.placed = false, false, nil, nil
        rope, point, wall, glide, corner, land = nil, nil, nil, nil, nil, nil
        table.clear(M.webs) table.clear(M.loose)
        set("ground")
    end
    local real = C.pos(ped)
    if not real then return end
    local raw = dt
    dt *= M.scale
    if M.placed and C.dist(real, M.placed) < 3 then real = M.placed end
    watch(real)
    M.p = real
    camera(dt)
    cd, zip_cd = math.max(0, cd - dt), math.max(0, zip_cd - dt)
    M.note_t = math.max(0, M.note_t - dt)
    if M.trick_t > 0 then M.trick_t -= dt if M.trick_t <= 0 then M.trick = 0 end end
    local z, _, wet = W.floor(real, ped, 120)
    M.floor, M.water = z, wet == true
    -- the place you look at
    M.mark = nil
    if M.state ~= "point" and (b.aim.down or b.zip.hit) then M.mark = W.perch(M.cam, M.look, real, ped) end
    local st = M.state
    M.t += dt
    if st ~= "ground" then M.air_t += dt safe_t = 1.6 else
        if safe_on then safe_t -= dt if safe_t <= 0 then protect(false) end end
    end
    ST[st](dt)
    if M.state ~= "ground" then drive(real, dt) end
    st = M.state
    local fly = st ~= "ground" and (M.air_t > 0.12 or st == "swing" or st == "zip") and not (st == "act" and not (M.action and M.action.float)) and not (st == "land" and not K.on)
    K.update(ped, game_cam, M.p, M.v, if st == "ground" then { 0, 0, 0 } else C.sub(M.p, real), fly, st == "perch" or st == "wall" and not (wall and wall.run) or st == "act" or st == "land", if corner and st == "corner" then corner.s else 0, dt, raw)
    for i = #M.loose, 1, -1 do
        local w = M.loose[i]
        w.t += dt
        w.v = { w.v[1] * (1 - dt), w.v[2] * (1 - dt), w.v[3] - 9 * dt }
        w.q = C.add(w.q, w.v, dt)
        if w.t > 0.7 then table.remove(M.loose, i) end
    end
    for _, w in ipairs(M.webs) do w.t += dt end
end
function M.leave() -- mod off, unload, car, death: everything back to normal
    M.on = false
    K.stop()
    if not M.ped then return end
    if M.state ~= "ground" then M.cut() M.air_t = 0 gravity(true) C.call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", M.ped, M.v[1] * 0.5, M.v[2] * 0.5, math.clamp(M.v[3], -5, 5)) end
    rope, point, wall, glide, corner, land = nil, nil, nil, nil, nil, nil
    if M.fast_run then M.fast_run = false C.call("PLAYER::_RESET_SCRIPTED_PLAYER_MOVE_SPEED_MULTIPLIER", "->") end
    table.clear(M.webs)
    M.mark, M.enemy, M.busy, M.charge, M.action = nil, nil, false, 0, nil
    set("ground")
end
function M.safe_time() return safe_t, safe_on end
function M.cool(dt) -- while off: protection runs out a little later, when you stand again
    if not safe_on then return end
    safe_t -= dt
    if safe_t <= 0 then
        local z = W.floor(C.pos(M.ped) or M.p, M.ped, 1.35)
        local _, _, vz = C.call("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", M.ped, -1)
        if (z and math.abs(vz or 0) < 2) or safe_t < -12 then protect(false) end
    end
end
return M
