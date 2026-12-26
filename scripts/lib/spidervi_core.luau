-- spiderVI: maths, settings and a careful way to call game natives.
local C = {}
C.VERSION = "0.1"
C.TAG = "[spiderVI] "

-- ------------------------------------------------------------------ vectors { x, y, z }
function C.v(x, y, z) return { x, y, z } end
function C.add(a, b, k) k = k or 1 return { a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k } end
function C.sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
function C.mul(a, k) return { a[1] * k, a[2] * k, a[3] * k } end
function C.dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
function C.cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
function C.len(a) return math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3]) end
function C.dist(a, b) return C.len(C.sub(a, b)) end
function C.flat(a) return math.sqrt(a[1] * a[1] + a[2] * a[2]) end
function C.norm(a, fallback)
    local l = C.len(a)
    if l < 1e-6 then return fallback or { 0, 0, 1 } end
    return { a[1] / l, a[2] / l, a[3] / l }
end
function C.level(a, fallback) -- the direction on the map, without height
    local l = C.flat(a)
    if l < 1e-4 then return fallback or { 0, 1, 0 } end
    return { a[1] / l, a[2] / l, 0 }
end
function C.lerp(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end
function C.ease(k, dt) return 1 - math.exp(-k * dt) end
function C.wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end
-- the game's heading: 0 looks along +y, a quarter turn looks along -x
function C.heading(d) return math.atan2(-d[1], d[2]) end
function C.dir(h) return { -math.sin(h), math.cos(h), 0 } end
function C.turn(d, a) local c, s = math.cos(a), math.sin(a) return { d[1] * c - d[2] * s, d[1] * s + d[2] * c, d[3] } end

-- ------------------------------------------------------------------ rotations { x, y, z, w }
function C.qmul(a, b)
    local ax, ay, az, aw, bx, by, bz, bw = a[1], a[2], a[3], a[4], b[1], b[2], b[3], b[4]
    return { aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz }
end
function C.qaxis(x, y, z, a) local s = math.sin(a / 2) return { x * s, y * s, z * s, math.cos(a / 2) } end
function C.qeul(p, r, y) -- radians: pitch (forwards is minus), roll, yaw
    return C.qmul(C.qaxis(0, 0, 1, y), C.qmul(C.qaxis(0, 1, 0, r), C.qaxis(1, 0, 0, p)))
end

-- ------------------------------------------------------------------ settings
C.cfg = {
    sky = true,        -- webs also hold where no building is near
    camera = true,     -- the mod's own camera while you fly
    follow = true,     -- the camera turns behind you while you swing
    safe = true,       -- no damage while swinging
    hud = true, hints = true,
    volume = 0.8, speed = 1.0,
    drive = "AUTO",    -- AUTO, SPEED (the game moves you) or PLACE (the script places you)
    pad_toggle = "L3+R3",
    german = false,
}
do
    local ok, s = pcall(vise.storage.get, "settings")
    if ok and type(s) == "table" then
        for k, v in pairs(C.cfg) do if type(s[k]) == type(v) then C.cfg[k] = s[k] end end
        C.cfg.volume = math.clamp(C.cfg.volume, 0, 1.5)
        C.cfg.speed = math.clamp(C.cfg.speed, 0.6, 1.6)
    end
end
function C.save() pcall(vise.storage.set, "settings", C.cfg) end
function C.log(s) vise.log(string.sub(C.TAG .. s, 1, 250)) end
function C.t(en, de) return if C.cfg.german then de else en end

-- ------------------------------------------------------------------ natives
-- One that fails three times is left alone from then on, and the log says which one it was.
local fails = {}
function C.call(name, sig, ...)
    local n = fails[name]
    if n and n >= 3 then return nil end
    local r = table.pack(pcall(vise.native.call, name, sig, ...))
    if not r[1] then
        fails[name] = (n or 0) + 1
        if fails[name] == 3 then C.log("not available: " .. name .. " (" .. string.sub(tostring(r[2]), 1, 110) .. ")") end
        return nil
    end
    return table.unpack(r, 2, r.n)
end
function C.finite(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) ~= "number" or v - v ~= 0 then return false end
    end
    return true
end
function C.valid(h) return type(h) == "string" and #h == 16 and vise.native.handle_valid(h) end
function C.pos(e)
    local x, y, z = C.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
    if C.finite(x, y, z) then return { x, y, z } end
    return nil
end
function C.hash(s) return vise.joaat(s) end
return C
