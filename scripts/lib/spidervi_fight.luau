-- spiderVI: fighting and throwing things. Works on people around you; nobody is picked who is dead or in a car.
local C = require("spidervi_core")
local I = require("spidervi_input")
local W = require("spidervi_world")
local B = require("spidervi_body")
local F = require("spidervi_fx")
local M = require("spidervi_move")
local X = { combo = 0, combo_t = 0, sense = 0, slow = 0, targets = {}, stuck = {}, held = nil, splats = {} }
local b = I.b
local FIST = 0
local scan_t, chain, air_chain, dodge_cd, launch_done, shots = 0, 0, 0, 0, false, {}

local function nearby(ped) -- a pointer to the game's own list: +0x10 how many, +0x28 the handles
    local out, cell = {}, buffer.create(64)
    C.call("PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", ped, cell, -1)
    local at = buffer.readu32(cell, 4) * 4294967296 + buffer.readu32(cell, 0)
    if at < 0x10000 then return out end
    local head = vise.memory.read(at, 0x30)
    if not head then return out end
    local n = buffer.readu32(head, 0x10)
    if buffer.readu32(head, 0x14) ~= 0 or n == 0 or n > 512 then return out end
    n = math.min(n, 24)
    local list = vise.memory.read(at + 0x28, n * 16)
    if not list then return out end
    for i = 0, n - 1 do
        local h = buffer.readstring(list, i * 16, 16)
        if C.valid(h) and h ~= ped then table.insert(out, h) end
    end
    return out
end
local function alive(e) return C.call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true and C.call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", e, true) ~= true end

local function scan()
    local list = {}
    for _, e in ipairs(nearby(M.ped)) do
        if #list >= 10 then break end
        local p = C.pos(e)
        if p and C.dist(p, M.p) < 30 and alive(e) and C.call("PED::IS_PED_HUMAN", "h->b", e) ~= false and C.call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", e, false, false, false) ~= true then
            table.insert(list, { e = e, p = p, mad = C.call("PED::IS_PED_IN_COMBAT", "h,h->b", e, M.ped) == true, gun = C.call("PED::IS_PED_SHOOTING", "h->b", e) == true })
        end
    end
    X.targets = list
end
-- the best one in the direction of the stick, or of the camera
local function pick(reach, cone)
    local want = M.want() or C.level(M.look)
    local best, score = nil, -1e9
    for _, t in ipairs(X.targets) do
        local d = C.sub(t.p, M.p)
        local l = C.len(d)
        if l < reach then
            local a = C.dot(C.level(d), want)
            if a > (cone or 0.3) or l < 2.2 then
                local s = a * 9 - l * 0.7 + (if t.mad then 5 else 0) - (if X.stuck[t.e] then 6 else 0)
                if s > score then best, score = t, s end
            end
        end
    end
    return best
end

local rag = buffer.create(128)
local function ragdoll(e, ms)
    C.call("PED::SET_PED_CAN_RAGDOLL", "h,b->", e, true)
    buffer.fill(rag, 0, 0)
    buffer.writeu32(rag, 0, 0xE7A8CDF1) -- "script"
    buffer.writei32(rag, 4, ms)
    buffer.writei32(rag, 8, ms + 600)
    C.call("PED::_REQUEST_RAGDOLL_FOR_PED", "h,buf->b", e, rag)
end
local function throw_ped(e, v, ms) ragdoll(e, ms or 1500) C.call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", e, v[1], v[2], v[3]) table.insert(shots, { t = 0.06, fn = function() if alive(e) then C.call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", e, v[1], v[2], v[3]) end end }) end
local function hurt(e, n) C.call("PED::APPLY_DAMAGE_TO_PED", "h,i32,i32,h,b,u32->", e, n, 0, M.ped, true, FIST) end
local function count(n)
    X.combo += 1 X.combo_t = 3
    M.focus = math.min(100, M.focus + (n or 5))
end
local function away(t) return C.level(C.sub(C.pos(t.e) or t.p, M.p), C.dir(M.h)) end
local function beside(t, gap, up) -- a place next to the target, on our side
    return function()
        local p = C.pos(t.e) or t.p
        local d = C.level(C.sub(M.p, p), C.mul(C.dir(M.h), -1))
        return { p[1] + d[1] * gap, p[2] + d[2] * gap, p[3] + (up or 0) }
    end
end
local function look(t) return function() return C.pos(t.e) or t.p end end

local launch
local function punch(t)
    local air = M.state == "air" or (M.action and M.action.float)
    chain = chain % 4 + 1
    local clip = ({ "punch_l", "punch_r", "punch_l", "kick" })[chain]
    local far = C.dist(t.p, M.p)
    F.sound("dodge", nil, 0.5)
    M.act({
        clip = clip, move = math.clamp(far / 34, 0.08, 0.3), at = math.max(0.11, math.clamp(far / 34, 0.08, 0.3)), len = 0.46, arc = if far > 5 then 0.08 else nil, float = air,
        to = beside(t, 0.95), look = look(t), out = { 0, 0, 2 },
        hit = function()
            if not alive(t.e) then return end
            local d = away(t)
            local last = chain == 4
            hurt(t.e, if last then 34 else 16)
            F.sound("hit") F.shake(if last then 0.35 else 0.15)
            count()
            if air then throw_ped(t.e, { d[1], d[2], if last then -16 else 3.2 }, 1400)
            elseif last then throw_ped(t.e, { d[1] * 13, d[2] * 13, 5 }, 2200)
            else C.call("ENTITY::APPLY_FORCE_TO_ENTITY", "h,i32,v3,v3,i32,b,b,b,b,b->", t.e, 1, d[1] * 2, d[2] * 2, 0.5, 0, 0, 0, 0, false, true, true, false, true) end
        end,
        next = function() -- the next blow may start before this clip is over
            if not air and b.attack.down and b.attack.t > 0.26 and not launch_done and alive(t.e) then launch_done = true launch(t) return true end
            if M.t > 0.24 and b.attack.hit then local n = pick(if air then 7 else 12, 0) if n then punch(n) return true end end
            if M.t > 0.2 and b.dodge.hit then X.dodge() return true end
            if M.t > 0.2 and b.jump.hit then M.fly({ 0, 0, 11 }, M.flip()) return true end
            return false
        end,
    })
end
function launch(t)
    M.act({ clip = "upper", move = 0.12, at = 0.13, len = 0.55, to = beside(t, 0.9, 0), look = look(t),
        hit = function()
            if not alive(t.e) then return end
            hurt(t.e, 14) count(7)
            F.sound("hit") F.shake(0.4)
            throw_ped(t.e, { 0, 0, 9.5 }, 2600)
            M.action = nil
            M.fly({ 0, 0, 10.5 }, "fall", { blend = 0.25 })
        end })
end
local function strike(t) -- web strike: fly to the enemy, feet first
    local far = C.dist(t.p, M.p)
    F.sound("thwip")
    M.act({ clip = "strike", move = math.clamp(far / 38, 0.16, 0.7), at = math.clamp(far / 38, 0.16, 0.7), len = math.clamp(far / 38, 0.16, 0.7) + 0.08, float = true, arc = 0.02,
        to = beside(t, 0.8, 0.3), look = look(t),
        hit = function()
            local d = away(t)
            if alive(t.e) then
                hurt(t.e, 30) count(8)
                F.sound("hit") F.shake(0.5)
                throw_ped(t.e, { d[1] * 15, d[2] * 15, 5 }, 2400)
            end
            M.action = nil
            M.fly({ -d[1] * 4, -d[2] * 4, 8 }, "rel_c_r")
        end })
    table.insert(M.webs, { side = -1, a = t.p, t = 0, real = false, e = t.e }) table.insert(M.webs, { side = 1, a = t.p, t = 0, real = false, e = t.e })
end
local function finisher(t)
    M.focus = 0
    X.slow = 1.1
    M.say(C.t("FINISHER", "FINISHER"))
    M.act({ clip = "kick", move = 0.2, at = 0.2, len = 0.7, to = beside(t, 0.9), look = look(t),
        hit = function()
            if not alive(t.e) then return end
            local d = away(t)
            hurt(t.e, 160) count(0)
            F.sound("slam") F.shake(0.9)
            throw_ped(t.e, { d[1] * 17, d[2] * 17, 7 }, 4000)
        end })
end
function X.dodge()
    if dodge_cd > 0 then return end
    dodge_cd = 0.32
    local d = M.want()
    local f = C.dir(M.h)
    local along = if d then C.dot(d, f) else -1
    local right = if d then d[1] * f[2] - d[2] * f[1] else 0
    local clip = if along > 0.6 then "dodge_f" elseif along < -0.6 then "dodge_b" elseif right > 0 then "dodge_r" else "dodge_l"
    d = d or C.mul(f, -1)
    if X.sense > 0 then X.slow = 0.9 M.focus = math.min(100, M.focus + 10) M.say(C.t("PERFECT DODGE", "PERFEKT AUSGEWICHEN")) end
    F.sound("dodge")
    local v = C.mul(d, 10.5)
    M.act({ clip = clip, move = 0.45, at = 0.3, len = 0.48, v = v, next = function()
        if b.attack.hit then local t = pick(12, 0) if t then punch(t) return true end end
        if b.jump.hit then M.fly({ d[1] * 8, d[2] * 8, 11 }, M.flip()) return true end
        return false
    end })
end

local function shoot()
    local t = pick(28, 0.55)
    chain = 0
    X.hand = -(X.hand or 1)
    local to = if t then C.add(t.p, { 0, 0, 0.3 }) else nil
    if not to then
        local r = W.along(C.add(M.cam, M.look, 2), M.look, 60, M.ped, -1)
        to = if r then r.p else C.add(M.cam, M.look, 45)
    end
    F.sound("thwip")
    table.insert(X.splats, { a = to, t = 0, side = X.hand, line = true })
    if M.state == "ground" then B.play(if X.hand > 0 then "shoot_r" else "shoot_l", { restart = true, blend = 0.1 }) X.pose_t = 0.4 M.h = C.heading(C.level(C.sub(to, M.p), C.dir(M.h))) C.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", M.ped, M.h) end
    if t then
        local s = X.stuck[t.e] or { n = 0, t = 0 }
        s.n += 1 s.t = 9
        X.stuck[t.e] = s
        count(2)
        if s.n >= 3 then
            local d = away(t)
            throw_ped(t.e, { d[1] * 3, d[2] * 3, 1 }, 8000)
            s.tied = true
            M.say(C.t("WEBBED", "EINGESPONNEN"))
        else hurt(t.e, 2) end
    end
end

-- L1 + R1 / R: pick up what you look at (a car, a crate, a person) and throw it when you let go
local function grab()
    local r = W.along(C.add(M.cam, M.look, 2.5), M.look, 45, M.ped, 2 + 4 + 8 + 16)
    local e = if r then r.e else nil
    if not (e and C.valid(e)) or C.call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) ~= true or C.call("ENTITY::IS_ENTITY_STATIC", "h->b", e) == true and C.call("ENTITY::IS_ENTITY_A_VEHICLE", "h->b", e) ~= true then
        local t = pick(24, 0.5)
        if not t then M.say(C.t("NOTHING TO GRAB", "NICHTS ZU GREIFEN")) return end
        e = t.e
    end
    if C.call("ENTITY::IS_ENTITY_A_PED", "h->b", e) == true then ragdoll(e, 6000) end
    X.held = { e = e, t = 0 }
    F.sound("thwip")
    if M.state == "ground" then B.play("lift", { restart = true, blend = 0.1 }) X.pose_t = 99 end
end
local function carry(dt, down)
    local o = X.held
    if not o then return end
    o.t += dt
    local p = C.pos(o.e)
    if not p or C.call("ENTITY::DOES_ENTITY_EXIST", "h->b", o.e) ~= true or C.dist(p, M.p) > 70 then X.held = nil X.pose_t = 0 return end
    o.p = p
    if down and o.t < 12 then
        local f = C.level(M.look)
        local want = C.add(C.add(M.p, f, 1.5), { 0, 0, 1 }, 4.2)
        local d = C.sub(want, p)
        local v = C.mul(d, 5)
        local l = C.len(v)
        if l > 26 then v = C.mul(v, 26 / l) end
        C.call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", o.e, v[1], v[2], v[3] + 0.4)
    else
        local v = C.add(C.mul(M.look, 36), { 0, 0, 1 }, 3)
        C.call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", o.e, v[1], v[2], v[3])
        F.sound("whoosh") F.shake(0.3)
        if M.state == "ground" then B.play("throw", { restart = true, blend = 0.1 }) X.pose_t = 0.55 end
        X.held = nil
    end
end
local function shockwave(k)
    for _, t in ipairs(X.targets) do
        local d = C.sub(t.p, M.p)
        if C.len(d) < 8 * k then
            local f = C.level(d)
            hurt(t.e, math.floor(26 * k)) count(4)
            throw_ped(t.e, { f[1] * 9 * k, f[2] * 9 * k, 6 * k }, 2200)
        end
    end
end

function X.update(real_dt)
    if FIST == 0 then FIST = C.hash("WEAPON_UNARMED") end
    -- slow motion
    if X.slow > 0 then
        X.slow -= real_dt
        if M.scale == 1 then M.scale = 0.35 C.call("MISC::SET_TIME_SCALE", "f32->", 0.35) end
        if X.slow <= 0 then M.scale = 1 C.call("MISC::SET_TIME_SCALE", "f32->", 1) end
    end
    local dt = real_dt * M.scale
    scan_t -= real_dt
    dodge_cd = math.max(0, dodge_cd - real_dt)
    if X.combo_t > 0 then X.combo_t -= real_dt if X.combo_t <= 0 then X.combo = 0 chain = 0 end end
    if scan_t <= 0 then scan_t = 0.18 scan() end
    X.sense = math.max(0, X.sense - real_dt)
    for _, t in ipairs(X.targets) do if t.mad and (t.gun or C.dist(t.p, M.p) < 2.6) then X.sense = 0.35 end end
    for i = #shots, 1, -1 do local s = shots[i] s.t -= dt if s.t <= 0 then table.remove(shots, i) s.fn() end end
    for e, s in pairs(X.stuck) do s.t -= real_dt s.p = C.pos(e) if s.t <= 0 or not s.p then X.stuck[e] = nil end end
    for i = #X.splats, 1, -1 do local s = X.splats[i] s.t += real_dt if s.t > 0.5 then table.remove(X.splats, i) end end
    for _, w in ipairs(M.webs) do if w.e then w.a = C.pos(w.e) or w.a end end
    if M.slam then shockwave(M.slam) M.slam = nil end
    if X.pose_t and X.pose_t > 0 and M.state == "ground" then X.pose_t -= real_dt if X.pose_t <= 0 then B.stop() end end
    if M.swim then M.enemy = nil return end

    M.enemy = pick(if M.state == "air" then 9 else 14, if M.state == "air" then 0.5 else 0.3)
    local ground, air = M.state == "ground", M.state == "air"
    carry(dt, b.throw.down or (b.grab.down and b.shoot.down))
    if X.held then return end
    if b.throw.hit or (b.grab.down and b.shoot.hit) or (b.shoot.down and b.grab.hit) then grab() return end
    if b.shoot.hit then shoot() end
    if not (ground or air) then return end
    if ground and b.dodge.hit then X.dodge() return end
    if M.focus >= 100 and M.enemy and (b.strike.down and b.dodge.down) then finisher(M.enemy) return end
    if b.attack.down and M.enemy then
        if ground and b.attack.t > 0.28 and not launch_done then launch_done = true launch(M.enemy) return end
    elseif not b.attack.down then launch_done = false end
    if b.attack.hit and M.enemy then punch(M.enemy) return end
    if b.attack.hit and ground and not M.enemy then B.play(if chain % 2 == 0 then "punch_l" else "punch_r", { restart = true, blend = 0.1 }) chain += 1 X.pose_t = 0.42 end
    if b.strike.hit then
        local t = pick(26, 0.6)
        if t and (t.mad or b.aim.down) then strike(t) return end -- others only while aiming, so F still opens car doors
    end
end
function X.leave()
    if M.scale ~= 1 or X.slow > 0 then C.call("MISC::SET_TIME_SCALE", "f32->", 1) M.scale = 1 end
    X.slow, X.held, X.sense, X.pose_t, X.combo = 0, nil, 0, 0, 0
    X.targets = {}
    table.clear(X.stuck) table.clear(X.splats) table.clear(shots)
end
return X
