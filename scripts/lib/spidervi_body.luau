-- spiderVI: the body. Plays the baked clips of spidervi_poses.luau on your character.
--   1. through VISE's own pose service (vise.anim.pose), which needs nothing else, or
--   2. next to FortVIemote: its plugin owns the pose pass, so it is asked to play the same clips (spidervi_*.vian).
local C = require("spidervi_core")
local D = require("spidervi_poses")
local B = { mode = "none" } -- none, pose, clips
local NB = #D.bones
local SIZE = 15 + NB * 4 -- numbers in one picture: turn 4, hips 3, left hand 3, right hand 3, fingers 2, bones

local clip, name, t, rate, blend = nil, "", 0, 1, 0.2
local weight, target_w = 0, 0
local want_t, want_v = nil, 1 -- the clip follows this time instead of running by itself (the arc of a swing)
local ped, hexped = nil, ""
local rows, idx, root, base_z = {}, nil, 0, 0
local out, from, blend_t = nil, nil, 9       -- the picture on screen, the one when the clip changed
local wrote_pos = false
local bridge = { ready = false, bad = false, hello = 0, t = 0, rate_t = 0, rate = 0, playing = nil }

pcall(vise.events.on, "vi_emotes:pose_status", function(m)
    if type(m) ~= "table" then return end
    if m.cmd == "ready" then bridge.ready = true
    elseif m.cmd == "prepared" and m.ok == "0" and type(m.clip) == "string" and string.sub(m.clip, 1, 9) == "spidervi_" and m.reason == nil then
        if not bridge.bad then C.log("pose clips missing: run INSTALL.cmd again (scripts/vi_emotes/poses/spidervi_*.vian)") end
        bridge.bad = true
    end
end)
local function send(m) pcall(vise.events.emit, "vi_emotes:pose", m) end

-- ------------------------------------------------------------------ pictures
-- left and right change places for the clips that exist for one hand only
local swap = {}
for i, n in ipairs(D.bones) do
    local o = if string.find(n, "_L_") then string.gsub(n, "_L_", "_R_") else string.gsub(n, "_R_", "_L_")
    for k, m in ipairs(D.bones) do if m == o then swap[i] = k end end
end
local seen = {} -- the last few pictures, already unpacked
local seen_n = 0
local function unpack_picture(c, src, i)
    local box = seen[c]
    if not box then
        if seen_n > 6 then table.clear(seen) seen_n = 0 end
        box = {} seen[c] = box seen_n += 1
    end
    local p = box[i]
    if p then return p end
    p = table.create(SIZE, 0)
    local at = i * SIZE * 2
    for k = 1, SIZE do
        local a, b = string.byte(src, at + k * 2 - 1, at + k * 2)
        if a == 126 then a = 92 end
        if b == 126 then b = 92 end
        p[k] = (a - 35) * 91 + b - 35
    end
    for k = 1, 4 do p[k] = p[k] / 4140 - 1 end
    for k = 5, 13 do p[k] = (p[k] / 4140 - 1) * 1.2 end
    for k = 16, SIZE do p[k] = p[k] / 4140 - 1 end
    box[i] = p
    return p
end
local function mirrored(p)
    local q = table.create(SIZE, 0)
    q[1], q[2], q[3], q[4], q[5], q[6], q[7] = p[1], -p[2], -p[3], p[4], -p[5], p[6], p[7]
    q[8], q[9], q[10], q[11], q[12], q[13], q[14], q[15] = -p[11], p[12], p[13], -p[8], p[9], p[10], p[15], p[14]
    for i = 1, NB do
        local a, b = 11 + i * 4, 11 + swap[i] * 4
        q[a + 1], q[a + 2], q[a + 3], q[a + 4] = -p[b + 1], -p[b + 2], p[b + 3], p[b + 4]
    end
    return q
end
local function qlerp(o, a, b, k, u) -- shortest way between two rotations at place k
    local ax, ay, az, aw, bx, by, bz, bw = a[k + 1], a[k + 2], a[k + 3], a[k + 4], b[k + 1], b[k + 2], b[k + 3], b[k + 4]
    if ax * bx + ay * by + az * bz + aw * bw < 0 then bx, by, bz, bw = -bx, -by, -bz, -bw end
    local x, y, z, w = ax + (bx - ax) * u, ay + (by - ay) * u, az + (bz - az) * u, aw + (bw - aw) * u
    local l = 1 / math.sqrt(math.max(1e-9, x * x + y * y + z * z + w * w))
    o[k + 1], o[k + 2], o[k + 3], o[k + 4] = x * l, y * l, z * l, w * l
end
local function mix(a, b, u, some) -- some: only turn, hips and hands
    local o = table.create(SIZE, 0)
    qlerp(o, a, b, 0, u)
    for k = 5, 13 do o[k] = a[k] + (b[k] - a[k]) * u end
    o[14], o[15] = if u < 0.5 then a[14] else b[14], if u < 0.5 then a[15] else b[15]
    if not some then for i = 1, NB do qlerp(o, a, b, 11 + i * 4, u) end end
    return o
end
local function sample(c, time, some)
    local s = if c.mirror then D.clips[c.mirror] else c
    local f, i, k
    if s.loop then
        if time >= s.len then time = s.loop + (time - s.loop) % math.max(0.01, s.len - s.loop) end
        f = time / s.len * s.n
        i = math.floor(f)
        k = if i + 1 >= s.n then s.first else i + 1
        i = math.min(i, s.n - 1)
    else
        f = math.min(time / s.len, 1) * (s.n - 1)
        i = math.min(math.floor(f), s.n - 1)
        k = math.min(i + 1, s.n - 1)
    end
    local o = mix(unpack_picture(s, s.d, i), unpack_picture(s, s.d, k), math.clamp(f - i, 0, 1), some)
    return if c.mirror then mirrored(o) else o
end
local function length(c) return if c.mirror then D.clips[c.mirror].len else c.len end

-- ------------------------------------------------------------------ the character's bones
local function find(p)
    idx = {}
    local function get(n)
        local i = C.call("PED::GET_PED_BONE_INDEX", "h,u32->i32", p, C.hash(n))
        return if type(i) == "number" and i >= 0 and i < 4096 then i else nil
    end
    root = get("SKEL_ROOT") or 0
    idx.fixed = {}
    for n, q in pairs(D.fixed) do local i = get(n) if i then table.insert(idx.fixed, { i, q }) end end
    idx.main, idx.L, idx.R = {}, {}, {}
    for i, n in ipairs(D.bones) do idx.main[i] = get(n) or -1 end
    for _, s in ipairs({ "L", "R" }) do for i, n in ipairs(D.fingers[s]) do idx[s][i] = get(n) or -1 end end
    rows, wrote_pos = {}, false
    base_z = 0
    local e = C.pos(p)
    local x, y, z = C.call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, root)
    if e and C.finite(x, y, z) and math.abs(z - e[3]) < 0.4 then base_z = z - e[3] end
    return get("SKEL_Pelvis") ~= nil and idx.main[2] >= 0
end
local function row(i, x, y, z, w)
    local r = rows[i]
    if not r then r = { rot = { x = 0, y = 0, z = 0, w = 1 } } rows[i] = r end
    local q = r.rot
    q.x, q.y, q.z, q.w = x, y, z, w
    return r
end
local function write_pose()
    local o = out
    for i, bi in ipairs(idx.main) do if bi >= 0 then local k = 11 + i * 4 row(bi, o[k + 1], o[k + 2], o[k + 3], o[k + 4]) end end
    for s, side in ipairs({ "L", "R" }) do -- fingers: two hand shapes and how far between them
        local v = math.floor(o[13 + s])
        local ha, hb = D.hands[D.order[v % 8 + 1]][side], D.hands[D.order[math.floor(v / 8) % 8 + 1]][side]
        local u = math.clamp(math.floor(v / 64) / 100, 0, 1)
        local q = { 0, 0, 0, 1 }
        for i, bi in ipairs(idx[side]) do
            if bi >= 0 then
                qlerp(q, { ha[i * 4 - 3], ha[i * 4 - 2], ha[i * 4 - 1], ha[i * 4] }, { hb[i * 4 - 3], hb[i * 4 - 2], hb[i * 4 - 1], hb[i * 4] }, 0, u)
                local r = rows[bi]
                if r then -- fingers never jump
                    local now = { r.rot.x, r.rot.y, r.rot.z, r.rot.w }
                    qlerp(q, now, q, 0, 0.3)
                end
                row(bi, q[1], q[2], q[3], q[4])
            end
        end
    end
    local r = row(root, o[1], o[2], o[3], o[4])
    if wrote_pos or math.abs(o[7]) > 0.02 then
        wrote_pos = true
        r.pos = r.pos or { x = 0, y = 0, z = 0 }
        r.pos.x, r.pos.y, r.pos.z = o[5] * 0.97, o[6] * 0.97, base_z + o[7] * 0.97
    end
    for _, f in ipairs(idx.fixed) do row(f[1], f[2][1], f[2][2], f[2][3], f[2][4]) end
    return vise.anim.pose.set_many(ped, rows, { weight = weight, ttl = 500 })
end

local function release()
    if B.mode == "pose" and ped then pcall(vise.anim.pose.clear, ped) end
    if B.mode == "clips" and ped and bridge.playing then send({ cmd = "stop", ped = hexped }) end
    bridge.playing = nil
end

-- o: restart, rate, at (follow this time), blend (seconds)
function B.play(n, o)
    if (n ~= name or (o and o.restart)) and D.clips[n] then
        name, clip, t = n, D.clips[n], 0
        from, blend_t = out, 0
        blend = (o and o.blend) or 0.2
        if o and o.at then t = o.at end
        want_v = 1
        bridge.playing = nil
    end
    rate = (o and o.rate) or 1
    want_t = o and o.at
    target_w = 1
end
function B.time() return t, name end
function B.is(n) return name == n end
function B.done() return clip == nil or t >= length(clip) end
function B.stop() target_w = 0 name = "" want_t = nil end -- blends back to the game's own animation
function B.off() release() weight, target_w, name, clip, ped, idx, out, from = 0, 0, "", nil, nil, nil, nil, nil end

function B.update(p, h, dt)
    if p ~= ped then
        release()
        ped, idx, weight, B.mode, out, from = p, nil, 0, "none", nil, nil
        hexped = string.gsub(p, "[%z\1-\255]", function(c) return string.format("%02x", string.byte(c)) end)
        bridge.hello, bridge.t = 0, 0
    end
    if target_w == 0 and weight <= 0 then return end
    weight = math.clamp(weight + (if target_w > weight then dt / 0.12 else -dt / 0.2), 0, 1)
    if not clip then return end
    if want_t then
        want_v += (math.clamp((want_t - t) / math.max(dt, 0.001), 0, 4) - want_v) * 0.4
        t = want_t
    else t += dt * rate end
    blend_t = math.min(1, blend_t + dt / math.max(0.02, blend))
    out = sample(clip, t, B.mode == "clips")
    if from and blend_t < 1 then out = mix(from, out, blend_t * blend_t * (3 - 2 * blend_t), B.mode == "clips") end

    if B.mode == "none" and bridge.hello == 0 and vise.anim and vise.anim.pose then
        if not idx and not find(ped) then bridge.hello = 1 C.log("this character has no known skeleton, moves without poses") return end
        weight = math.max(weight, 0.05)
        local ok, done, why = pcall(write_pose)
        if ok and done == true then
            B.mode = "pose"
            C.log("poses: VISE itself, no other mod needed")
        else
            bridge.hello = 1
            C.log("VISE pose service is taken or missing (" .. tostring(if ok then why else done) .. "), asking the plugin of FortVIemote")
        end
    end
    if B.mode == "none" and not bridge.bad then
        bridge.t -= dt
        if bridge.ready then B.mode = "clips" C.log("poses: FortVIemote plugin plays the clips")
        elseif bridge.t <= 0 and bridge.hello < 8 then
            bridge.hello += 1
            bridge.t = 1
            send({ cmd = "hello" })
            if bridge.hello > 2 and idx and vise.anim and vise.anim.pose then -- nobody answers: perhaps VISE is ready by now
                local ok, done = pcall(write_pose)
                if ok and done == true then B.mode = "pose" C.log("poses: VISE itself, no other mod needed") end
            end
        end
    end

    if B.mode == "pose" then
        if weight <= 0 then
            pcall(vise.anim.pose.clear, ped)
            rows, wrote_pos, out, from = {}, false, nil, nil
            return
        end
        local ok, done = pcall(write_pose)
        if not ok then B.mode = "none" bridge.hello = 9 C.log("poses stopped: " .. string.sub(tostring(done), 1, 120)) return end
    elseif B.mode == "clips" then
        if target_w == 0 then
            if bridge.playing then send({ cmd = "stop", ped = hexped }) bridge.playing = nil end
            weight, out, from = 0, nil, nil
            return
        end
        if bridge.playing ~= name then
            bridge.playing, bridge.at, bridge.rate_t, bridge.rate = name, 0, 0, 1
            send({ cmd = "play", clip = "spidervi_" .. name, ped = hexped, player = "1", fixed_facing = "1", blend = string.format("%.2f", blend) })
        else
            bridge.at += dt * bridge.rate
            bridge.rate_t -= dt
            local r = if want_t then math.clamp(want_v + (want_t - bridge.at) * 5, 0.25, 2.2) else math.clamp(rate, 0.25, 2.2)
            if bridge.rate_t <= 0 and math.abs(r - bridge.rate) > 0.04 then
                bridge.rate, bridge.rate_t = r, 0.05
                send({ cmd = "rate", ped = hexped, rate = string.format("%.2f", r) })
            end
        end
    end
end
-- where a hand is, for the web: side -1 left, 1 right. Taken from the clip, the game only knows its own pose.
function B.hand_at(p, h, side, fallback)
    if not out or target_w == 0 or B.mode == "none" then return fallback end
    local k = if side < 0 then 7 else 10
    return C.add(p, C.turn({ out[k + 1], out[k + 2], out[k + 3] }, h), 0.97)
end
return B
