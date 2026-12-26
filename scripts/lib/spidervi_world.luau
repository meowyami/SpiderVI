-- spiderVI: what is around you. Rays, floors, walls, places a web can hold and places to land on.
local C = require("spidervi_core")
local W = {}
local MAP, SOLID = 1 + 16, 1 + 2 + 16 -- buildings and props / with cars
local hitb, posb, norb, entb = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
W.rays = 0

-- nil, or { p = point, n = normal, d = distance, e = entity }
function W.ray(a, b, ignore, flags)
    W.rays += 1
    local h = C.call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", a[1], a[2], a[3], b[1], b[2], b[3], flags or MAP, ignore, 7)
    if type(h) ~= "number" or h == 0 then return nil end
    buffer.fill(hitb, 0, 0)
    local st = C.call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->i32", h, hitb, posb, norb, entb, false)
    if st ~= 2 or buffer.readi32(hitb, 0) == 0 then return nil end
    local p = { buffer.readf32(posb, 0), buffer.readf32(posb, 4), buffer.readf32(posb, 8) }
    local n = { buffer.readf32(norb, 0), buffer.readf32(norb, 4), buffer.readf32(norb, 8) }
    if not C.finite(p[1], p[2], p[3], n[1], n[2], n[3]) then return nil end
    if C.len(n) < 0.5 then n = C.norm(C.sub(a, b)) end
    return { p = p, n = C.norm(n), d = C.dist(a, p), e = buffer.readstring(entb, 0, 16) }
end
W.MAP, W.SOLID = MAP, SOLID
function W.along(a, d, l, ignore, flags) return W.ray(a, C.add(a, d, l), ignore, flags) end

local wb = buffer.create(16)
function W.water(p) -- height of the water here, or nil
    local ok = C.call("WATER::GET_WATER_HEIGHT", "v3,buf->b", p[1], p[2], p[3] + 2, wb)
    if ok == true then
        local z = buffer.readf32(wb, 0)
        if C.finite(z) and math.abs(z) < 3000 then return z end
    end
    return nil
end
-- height of the floor under p, its normal, and whether it is water
function W.floor(p, ignore, reach)
    local r = W.ray({ p[1], p[2], p[3] + 0.4 }, { p[1], p[2], p[3] - (reach or 90) }, ignore, SOLID)
    local w = W.water(p)
    if w and w < p[3] + 1.5 and (not r or w > r.p[3]) and p[3] - w < (reach or 90) then return w, { 0, 0, 1 }, true end
    if r then return r.p[3], r.n, false, r.e end
    return nil
end

-- the top edge of a wall that was hit at p; n points out of the wall
function W.roof(p, n, ignore, up)
    local x, y = p[1] - n[1] * 0.7, p[2] - n[2] * 0.7
    local r = W.ray({ x, y, p[3] + (up or 60) }, { x, y, p[3] - 0.5 }, ignore)
    if r and r.n[3] > 0.6 and r.p[3] > p[3] - 0.4 then
        -- a very tall house: the ray began inside it and found the ground. A real edge is open from the front.
        local z = r.p[3] + 0.45
        if not W.ray({ p[1] + n[1] * 0.5, p[2] + n[2] * 0.5, z }, { x, y, z }, ignore) then return r.p[3] end
    end
    return nil
end

-- Where the next web sticks. fwd = where you want to go, side = -1 left / 1 right.
function W.anchor(p, fwd, side, ignore, floor, speed)
    local right = { fwd[2], -fwd[1], 0 }
    local best, score = nil, -1e9
    local tries = { { 0.42, 0.72 }, { 0.75, 0.62 }, { 0.20, 0.85 }, { 1.05, 0.45 }, { 0.55, 1.02 }, { 0.30, 0.45 }, { -0.42, 0.72 }, { 1.30, 0.75 }, { -0.75, 0.62 }, { 0.12, 0.30 }, { 0.9, 0.22 }, { -0.9, 0.35 } }
    for i, t in ipairs(tries) do
        local a, e = t[1] * side, t[2]
        local ce = math.cos(e)
        local d = { (fwd[1] * math.cos(a) + right[1] * math.sin(a)) * ce, (fwd[2] * math.cos(a) + right[2] * math.sin(a)) * ce, math.sin(e) }
        local h = W.along(p, d, 85, ignore)
        if h and h.d > 5 then
            local q = h.p
            if q[3] - p[3] < 9 and math.abs(h.n[3]) < 0.5 then -- low on a wall: use its top edge
                local top = W.roof(q, h.n, ignore)
                if top then q = { q[1], q[2], math.min(top, p[3] + 32) } end
            end
            local rise, away = q[3] - p[3], C.dist(p, q)
            if rise > 5 then
                local ahead = (q[1] - p[1]) * fwd[1] + (q[2] - p[2]) * fwd[2]
                local s = -math.abs(away - 30) * 0.5 - math.abs(rise - 21) * 0.6 - (if ahead < 2 then 14 else 0) - (if t[1] < 0 then 6 else 0)
                if s > score then best, score = { p = q, real = true, n = h.n }, s end
                if s > -7 then break end
            end
        end
    end
    if best then return best end
    if not C.cfg.sky then return nil end
    -- nothing tall around: hold on to the air, but not higher and higher
    local height = p[3] - (floor or (p[3] - 20))
    if height > 55 then return nil end
    local reach = math.clamp(15 + speed * 0.35, 16, 30)
    local rise = math.clamp(27 - height * 0.28, 12, 26)
    return { p = { p[1] + fwd[1] * reach + right[1] * side * 6, p[2] + fwd[2] * reach + right[2] * side * 6, p[3] + rise }, real = false }
end

-- The place you look at that you can land on: an edge, a roof, a lamp post.
function W.perch(eye, look, me, ignore)
    local best = nil
    local h = W.along(C.add(eye, look, 1.5), look, 95, ignore)
    if h then
        if h.n[3] > 0.7 then
            best = { p = h.p, kind = "floor" }
        else
            local top = W.roof(h.p, h.n, ignore, 45)
            if top then best = { p = { h.p[1] - h.n[1] * 0.25, h.p[2] - h.n[2] * 0.25, top }, kind = "edge" }
            else best = { p = C.add(h.p, h.n, 0.45), kind = "wall", n = h.n } end
        end
    else -- looked just over a roof: find its edge a little below
        for _, k in ipairs({ 0.05, 0.11, 0.18 }) do
            local d = C.norm({ look[1], look[2], look[3] - k })
            h = W.along(C.add(eye, d, 1.5), d, 95, ignore)
            if h and h.n[3] > 0.7 then best = { p = h.p, kind = "floor" } break end
            if h and math.abs(h.n[3]) < 0.5 then
                local top = W.roof(h.p, h.n, ignore, 12)
                if top then best = { p = { h.p[1] - h.n[1] * 0.25, h.p[2] - h.n[2] * 0.25, top }, kind = "edge" } break end
            end
        end
    end
    if not best then return nil end
    local d = C.dist(me, best.p)
    if d < 5 or d > 90 then return nil end
    return best
end

-- the wall in direction d: needs a hit at chest and at knee height, so bins and railings do not count
function W.wall(p, d, reach, ignore)
    local a = W.along({ p[1], p[2], p[3] + 0.5 }, d, reach, ignore)
    if not a or math.abs(a.n[3]) > 0.55 then return nil end
    local b = W.along({ p[1], p[2], p[3] - 0.7 }, d, reach + 0.8, ignore)
    if not b or math.abs(b.n[3]) > 0.55 then return nil end
    return a
end
return W
