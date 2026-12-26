-- spiderVI: webs, target marks and a little text. The tick works out where things are on the screen, the HUD draws them.
local C = require("spidervi_core")
local I = require("spidervi_input")
local M = require("spidervi_move")
local X = require("spidervi_fight")
local B = require("spidervi_body")
local K = require("spidervi_camera")
local H = { show = 0, on = false }
local lines, stars, dots = {}, {}, {}
local text, text_a, bar = nil, 0, { focus = 0, charge = 0, a = 0, full = 0 }
local now = 0
local NEAR = 0.25

-- one piece of a line in the world. w: how thick it is in metres
local function piece(a, b, w, alpha, kind)
    local qa, qb = K.inside(a), K.inside(b)
    if qa[2] < NEAR and qb[2] < NEAR then return end
    if qa[2] < NEAR then local k = (NEAR - qa[2]) / (qb[2] - qa[2]) qa = C.lerp(qa, qb, k) elseif qb[2] < NEAR then local k = (NEAR - qb[2]) / (qa[2] - qb[2]) qb = C.lerp(qb, qa, k) end
    local x1, y1 = K.screen(qa)
    local x2, y2 = K.screen(qb)
    if math.max(x1, x2) < -0.05 or math.min(x1, x2) > 1.05 or math.max(y1, y2) < -0.05 or math.min(y1, y2) > 1.05 then return end
    local far = 3 -- keep the numbers small, the end may be far outside the picture
    if math.abs(x1) > far or math.abs(y1) > far or math.abs(x2) > far or math.abs(y2) > far then
        local dx, dy = x2 - x1, y2 - y1
        local t0, t1 = 0, 1
        for _, s in ipairs({ { x1, dx }, { y1, dy } }) do
            if math.abs(s[2]) > 1e-6 then
                local u, v = (-1 - s[1]) / s[2], (2 - s[1]) / s[2]
                if u > v then u, v = v, u end
                t0, t1 = math.max(t0, u), math.min(t1, v)
            elseif s[1] < -1 or s[1] > 2 then return end
        end
        if t0 >= t1 then return end
        x1, y1, x2, y2 = x1 + dx * t0, y1 + dy * t0, x1 + dx * t1, y1 + dy * t1
    end
    local px = w * K.zoom() * 1080 / ((qa[2] + qb[2]) / 2)
    table.insert(lines, { x1, y1, x2, y2, px, alpha, kind or 0 })
end
local function point(p)
    local q = K.inside(p)
    if q[2] < NEAR then return nil end
    local x, y = K.screen(q)
    if x < -0.2 or x > 1.2 or y < -0.2 or y > 1.2 then return nil end
    return x, y, q[2]
end

-- a web from a to b. Short pieces near a, longer ones further away, so it is smooth where you see it.
-- t: age, it flies out and trembles. sag: how far it hangs. grow: how much of it is there.
local function strand(a, b, t, alpha, sag, grow, w)
    local d = C.sub(b, a)
    local L = C.len(d)
    if L < 0.05 or L > 400 or alpha <= 0.01 then return end
    w = w or 0.026
    local side = C.norm({ d[2], -d[1], 0.001 })
    local up = C.norm(C.cross(d, side))
    local soft = 1 - grow
    local quiet = math.exp(-t * 6)
    local function at(s)
        local u = s / L
        local e = math.min(1, s / 1.5) * math.min(1, (L - s) / 2 + 0.05) -- both ends are held
        local wob = (math.sin(s * 1.3 - t * 60) * 0.10 * quiet + math.sin(s * 0.7 - now * 9) * 0.006) * e
        local curl = math.sin(s * 2.1 + t * 40) * 0.12 * soft * e
        return C.add(C.add(C.add(C.add(a, d, u), side, wob), up, curl), { 0, 0, -1 }, sag * 4 * u * (1 - u))
    end
    local stop = L * grow
    local s, step, last = 0, 0.45, at(0)
    local n = 0
    while s < stop and n < 15 do
        n += 1
        s = if n == 15 then stop else math.min(stop, s + step)
        step *= 1.38
        local p = at(s)
        piece(last, p, w, alpha)
        if n <= 6 and grow >= 1 then -- close to the hand one can see that it is twisted from two threads
            local o = 0.014 * math.min(1, s)
            piece(C.add(last, side, if n % 2 == 0 then o else -o), C.add(p, side, if n % 2 == 0 then -o else o), w * 0.35, alpha * 0.8, 1)
        end
        last = p
    end
    if grow < 1 then -- the open end is frayed while it flies
        local f = C.norm(d)
        for i = 0, 3 do
            local c, q = math.cos(i * 1.57 + t * 30), math.sin(i * 1.57 + t * 30)
            piece(last, C.add(C.add(C.add(last, f, 0.7), side, c * 0.25), up, q * 0.25), w * 0.5, alpha)
        end
    end
end
-- where it sticks: threads spread out flat on the wall and a ring between them
local function patch(p, n, alpha, size, t)
    if C.dist(p, K.view.p) > 95 or not point(p) then return end
    n = n or C.norm(C.sub(K.view.p, p))
    local s1 = C.norm(C.cross(n, if math.abs(n[3]) > 0.9 then { 1, 0, 0 } else { 0, 0, 1 }), { 1, 0, 0 })
    local s2 = C.cross(n, s1)
    local open = 1 - math.exp(-(t or 9) * 22)
    local q = C.add(p, n, 0.04)
    local ring = {}
    for i = 0, 7 do
        local a = i * 0.7854 + 0.2 + math.sin(p[1] * 3 + i * 5) * 0.2
        local r = size * open * (0.75 + 0.35 * math.sin(p[2] * 7 + i * 3))
        local e = C.add(C.add(q, s1, math.cos(a) * r), s2, math.sin(a) * r)
        piece(q, e, 0.03, alpha)
        ring[i] = C.lerp(q, e, 0.55)
    end
    for i = 0, 7 do piece(ring[i], ring[(i + 1) % 8], 0.018, alpha * 0.8, 1) end
end

function H.build(dt)
    table.clear(lines) table.clear(dots)
    now += dt
    H.show = math.max(0, H.show - dt)
    if not H.on or not K.view then return end
    local hand = {}
    local function at(s)
        hand[s] = hand[s] or B.hand_at(M.p, M.h, s, C.add(C.add(M.p, { 0, 0, 1 }, 0.5), C.dir(M.h), 0.3))
        return hand[s]
    end
    for _, w in ipairs(M.webs) do
        local grow = math.clamp((w.t + 0.012) / 0.085, 0, 1)
        strand(at(w.side), w.a, w.t, 0.96, 0, grow)
        if grow >= 1 and w.real ~= false then patch(w.a, w.n, 0.9, 0.75, w.t - 0.075) end
    end
    for _, w in ipairs(M.loose) do local k = 1 - w.t / 0.7 strand(w.a, w.q, 9, 0.85 * k, 1.6 * w.t + 0.1, 1, 0.02) end
    for _, s in ipairs(X.splats) do
        local k = 1 - s.t / 0.5
        strand(at(s.side), s.a, s.t, 0.95 * k, 0.1, math.clamp((s.t + 0.012) / 0.07, 0, 1))
        if s.t > 0.06 then patch(s.a, nil, 0.95 * k, 0.5, s.t - 0.06) end
    end
    for _, s in pairs(X.stuck) do
        if s.p then
            local a = math.min(1, s.t)
            if s.tied then -- wound around the body and fixed to the ground
                local last = nil
                for i = 0, 22 do
                    local v = i * 0.95
                    local r = 0.27 + 0.05 * math.sin(i * 2.3)
                    local q = { s.p[1] + math.cos(v) * r, s.p[2] + math.sin(v) * r, s.p[3] - 0.45 + i * 0.045 }
                    if last then piece(last, q, 0.035, 0.9 * a) end
                    last = q
                end
                for i = 0, 4 do local v = i * 1.2566 piece(s.p, C.add(s.p, { math.cos(v) * 1.1, math.sin(v) * 1.1, -0.85 }), 0.022, 0.75 * a) end
            else patch(C.add(s.p, { 0, 0, 0.25 }), nil, 0.9 * a, 0.22 + 0.06 * s.n) end
        end
    end
    if X.held and X.held.p then
        local g = math.clamp(X.held.t / 0.1, 0, 1)
        strand(at(-1), X.held.p, X.held.t, 0.95, 0, g) strand(at(1), X.held.p, X.held.t, 0.95, 0, g)
        if g >= 1 then patch(X.held.p, nil, 0.8, 0.7, X.held.t - 0.1) end
    end
    if M.mark then
        local x, y = point(M.mark.p)
        if x then
            H.mark_t = (H.mark_t or 0) + dt
            table.insert(dots, { x, y, "mark", math.min(1, H.mark_t / 0.12) })
        end
    else H.mark_t = 0 end
    if M.enemy and M.state ~= "act" then local p = C.pos(M.enemy.e) if p then local x, y = point(C.add(p, { 0, 0, 1.15 })) if x then table.insert(dots, { x, y, "foe", 1 }) end end end
    if X.sense > 0 then local x, y = point(C.add(M.p, { 0, 0, 0.95 })) if x then table.insert(dots, { x, y, "sense", math.min(1, X.sense * 5) }) end end
    -- words and bars come and go softly
    local want = if M.note_t > 0 then M.note elseif X.combo > 2 then X.combo .. C.t(" HITS", " TREFFER") else nil
    if want then
        if want ~= text then text, H.pop = want, 0 end
        text_a = math.min(1, text_a + dt * 9)
    else text_a = math.max(0, text_a - dt * 4) if text_a <= 0 then text = nil end end
    H.pop = (H.pop or 1) + dt
    bar.focus += (M.focus / 100 - bar.focus) * C.ease(8, dt)
    bar.charge = M.charge
    bar.full = if M.focus >= 100 then bar.full + dt else 0
    local see = X.combo > 0 or M.charge > 0 or (M.enemy and M.enemy.mad) or (bar.full > 0 and bar.full < 3)
    bar.a = math.clamp(bar.a + (if see then dt * 6 else -dt * 1.6), 0, 1)
end

local HELP = {
    { "swing", "Hold: swing, run fast, run up walls", "Halten: schwingen, schnell rennen, Wände hoch rennen" },
    { "jump", "Jump, hold for a high jump. In the air: web zip", "Springen, halten = hoher Sprung. In der Luft: nach vorn ziehen" },
    { "zip", "Zip to the marked roof. Jump on arrival: launch", "Zum markierten Dach ziehen. Beim Ankommen springen: Abschuss" },
    { "dive", "Dive", "Sturzflug" },
    { "wings", "Web wings on / off", "Netzflügel an / aus" },
    { "dodge", "Dodge. In the air with left / right: tight corner", "Ausweichen. In der Luft mit links / rechts: enge Kurve" },
    { "attack", "Hit, hold to launch. In the air: tricks with the stick", "Schlagen, halten = hochschleudern. In der Luft: Tricks" },
    { "strike", "Web strike at enemies", "Netztritt auf Gegner" },
    { "shoot", "Web shot, three tie someone up", "Netzschuss, drei fesseln" },
    { "throw", "Hold: grab car, crate or person. Let go: throw", "Halten: Auto, Kiste, Person greifen. Loslassen: werfen" },
}
-- text in a real size where VISE can do it, the plain one otherwise. align: 0 left, 0.5 middle
local function measure(s, size, weight)
    local ui = vise.ui
    if ui.measure_text_px then local w = ui.measure_text_px(s, size, weight) if type(w) == "number" and w > 0 then return w end end
    return (ui.measure_text(s))
end
local function write(x, y, s, size, weight, r, g, b, a, align)
    if a <= 0.01 then return end
    local ui = vise.ui
    if align and align > 0 then x -= measure(s, size, weight) * align end
    local o = math.max(1, size * 0.06)
    if ui.draw_text_px then
        ui.draw_text_px(x + o, y + o, s, size, 0, 0, 0, a * 0.55, weight, 0)
        if ui.draw_text_px(x, y, s, size, r, g, b, a, weight, 0) ~= false then return end
    end
    ui.draw_text(x + 1, y + 1, s, 0, 0, 0, a * 0.6)
    ui.draw_text(x, y, s, r, g, b, a)
end
function H.draw()
    local ui = vise.ui
    local w, h = ui.viewport_size()
    if not w or w <= 0 or h <= 0 then return end
    K.aspect = w / h
    local s = h / 1080
    if H.on then
        for _, l in ipairs(lines) do -- dark edge first
            if l[7] == 0 then ui.draw_line(l[1] * w, l[2] * h, l[3] * w, l[4] * h, 0.07, 0.08, 0.11, l[6] * 0.30, (math.clamp(l[5], 1.2, 9) + 1.4) * s) end
        end
        for _, l in ipairs(lines) do
            local px = math.clamp(l[5], 1.2, 9)
            local faint = l[6] * math.clamp(l[5] / 1.2, 0.35, 1) -- far away: not thinner than a pixel, but paler
            if l[7] == 0 then
                ui.draw_line(l[1] * w, l[2] * h, l[3] * w, l[4] * h, 0.80, 0.83, 0.88, faint, px * s)
                if px > 2.2 then ui.draw_line(l[1] * w, l[2] * h, l[3] * w, l[4] * h, 1, 1, 1, l[6], px * 0.45 * s) end
            else ui.draw_line(l[1] * w, l[2] * h, l[3] * w, l[4] * h, 1, 1, 1, faint, math.max(1, l[5]) * s) end
        end
        for _, d in ipairs(dots) do
            local x, y, k = d[1] * w, d[2] * h, d[4]
            if d[3] == "mark" then -- closes in on the place
                local r = (30 - 17 * k) * s
                for i = 0, 3 do
                    local a = i * 1.5708 + (1 - k) * 0.8
                    local c1, s1, c2, s2 = math.cos(a - 0.42), math.sin(a - 0.42), math.cos(a + 0.42), math.sin(a + 0.42)
                    local mx, my = math.cos(a) * r * 1.12, math.sin(a) * r * 1.12
                    ui.draw_line(x + c1 * r, y + s1 * r, x + mx, y + my, 1, 1, 1, 0.95 * k, 2.6 * s)
                    ui.draw_line(x + mx, y + my, x + c2 * r, y + s2 * r, 1, 1, 1, 0.95 * k, 2.6 * s)
                end
                ui.draw_rect(x - 2.5 * s, y - 2.5 * s, 5 * s, 5 * s, 1, 1, 1, k, 2.5 * s)
            elseif d[3] == "foe" then
                local v = math.sin(now * 6) * 2 * s
                ui.draw_line(x - 9 * s, y - 9 * s + v, x, y + v, 1, 0.27, 0.25, 0.95, 3.2 * s)
                ui.draw_line(x + 9 * s, y - 9 * s + v, x, y + v, 1, 0.27, 0.25, 0.95, 3.2 * s)
            else
                for i = -2, 2 do
                    local a = i * 0.44 + math.sin(now * 40 + i) * 0.03
                    local sx, sy = math.sin(a), -math.cos(a)
                    local n = { sy, -sx }
                    local m = 22 + math.sin(now * 25 + i * 2) * 2
                    ui.draw_line(x + sx * 15 * s, y + sy * 15 * s, x + (sx * m + n[1] * 4) * s, y + (sy * m + n[2] * 4) * s, 1, 1, 1, 0.95 * k, 2.6 * s)
                    ui.draw_line(x + (sx * m + n[1] * 4) * s, y + (sy * m + n[2] * 4) * s, x + sx * 33 * s, y + sy * 33 * s, 1, 1, 1, 0.95 * k, 2.6 * s)
                end
            end
        end
        if C.cfg.hud then
            local bw = 240 * s
            local x, y = w / 2 - bw / 2, h - 74 * s
            if bar.a > 0.01 then -- three parts, full ones light up
                local g, bh = 5 * s, 7 * s
                local one = (bw - 2 * g) / 3
                local full = bar.focus > 0.985
                for i = 0, 2 do
                    local v = math.clamp(bar.focus * 3 - i, 0, 1)
                    local bx = x + i * (one + g)
                    ui.draw_rect(bx - s, y - s, one + 2 * s, bh + 2 * s, 0.02, 0.03, 0.05, 0.55 * bar.a, 3 * s)
                    if v > 0.02 then
                        local glow = if full then 0.88 + 0.12 * math.sin(now * 7) else 1
                        ui.draw_rect(bx, y, one * v, bh, if full then 1 else 0.30, if full then 0.78 * glow else 0.66, if full then 0.22 else 0.98, 0.95 * bar.a, 2.5 * s)
                    end
                end
                if full then write(w / 2, y + 12 * s, C.t("FINISHER READY", "FINISHER BEREIT"), 13 * s, 1, 1, 0.84, 0.4, bar.a, 0.5) end
            end
            if bar.charge > 0 then
                ui.draw_rect(w / 2 - bw / 4, y - 16 * s, bw / 2, 5 * s, 0.02, 0.03, 0.05, 0.55, 2.5 * s)
                ui.draw_rect(w / 2 - bw / 4 * bar.charge, y - 16 * s, bw / 2 * bar.charge, 5 * s, 1, 1, 1, 0.95, 2.5 * s)
            end
            if text then
                local pop = math.max(0, 1 - H.pop / 0.14)
                write(w / 2, y - 62 * s - pop * 6 * s, text, (27 + 9 * pop) * s, 2, 1, 1, 1, text_a, 0.5)
            end
        end
    end
    if H.show > 0 then
        local a = math.min(1, H.show * 2, (H.show_from - H.show) * 7)
        local t = if H.on then C.t("SPIDER MODE", "SPIDER-MODUS") else C.t("SPIDER MODE OFF", "SPIDER-MODUS AUS")
        local y = (78 - 14 * (1 - a)) * s
        write(w / 2, y, t, 30 * s, 2, 1, 1, 1, a, 0.5)
        local tw = measure(t, 30 * s, 2) * a
        ui.draw_rect(w / 2 - tw / 2, y + 42 * s, tw, 3 * s, 0.90, 0.16, 0.18, a, 1.5 * s)
        if H.on then write(w / 2, y + 52 * s, C.t("Hold F7 for the controls", "F7 halten zeigt die Steuerung"), 16 * s, 0, 0.82, 0.86, 0.93, a, 0.5) end
    end
    if I.help then
        local f = 17 * s
        local rh, wide = 32 * s, 0
        for _, r in ipairs(HELP) do wide = math.max(wide, measure(C.t(r[2], r[3]), f, 0)) end
        local c1, c2, c3 = 28 * s, 128 * s, 290 * s
        local pw, ph = c3 + wide + 28 * s, #HELP * rh + 128 * s
        local x, y = (w - pw) / 2, (h - ph) / 2
        ui.draw_rect(x, y, pw, ph, 0.035, 0.045, 0.07, 0.94, 12 * s)
        ui.draw_rect(x, y + 60 * s, pw, 2 * s, 0.90, 0.16, 0.18, 1, 0)
        write(x + c1, y + 16 * s, "spiderVI", 25 * s, 2, 1, 1, 1, 1)
        write(x + pw - 28 * s - measure(C.VERSION, f, 0), y + 24 * s, C.VERSION, f, 0, 0.6, 0.66, 0.78, 1)
        for i, r in ipairs(HELP) do
            local yy = y + 40 * s + i * rh
            local k, p = I.name(r[1])
            write(x + c1, yy, k, f, 1, 1, 1, 1, 1)
            write(x + c2, yy, p, f, 0, 0.55, 0.78, 1, 1)
            write(x + c3, yy, C.t(r[2], r[3]), f, 0, 0.86, 0.89, 0.95, 1)
        end
        local pt = ({ ["L3+R3"] = "L3 + R3", ["VIEW+R3"] = "View / Touchpad + R3", ["L1+DOWN"] = "L1 + D-Pad down" })[C.cfg.pad_toggle]
        write(x + c1, y + ph - 38 * s, C.t("On / off: F7, controller: hold ", "An / aus: F7, Controller: halten ") .. pt, 15 * s, 0, 0.6, 0.66, 0.78, 1)
    end
end

function H.menu()
    local ui, g = vise.ui, C.cfg
    ui.window("spiderVI " .. C.VERSION, function()
        local ch = false
        local function box(label, k) local v, c = ui.checkbox(label, g[k]) if c then g[k] = v ch = true end end
        local on, c = ui.checkbox(C.t("Spider mode (F7)", "Spider-Modus (F7)"), H.on)
        if c then H.want = on end
        ui.separator()
        box(C.t("Webs hold without buildings", "Netze halten auch ohne Häuser"), "sky")
        box(C.t("Film camera while flying", "Film-Kamera beim Fliegen"), "camera")
        box(C.t("Camera follows while swinging", "Kamera folgt beim Schwingen"), "follow")
        box(C.t("No damage while swinging", "Kein Schaden beim Schwingen"), "safe")
        box(C.t("Show bars and text", "Balken und Text zeigen"), "hud")
        box("Deutsch", "german")
        local v, d = ui.slider_float(C.t("Speed", "Tempo"), g.speed, 0.6, 1.6) if d then g.speed = v ch = true end
        v, d = ui.slider_float(C.t("Volume", "Lautstärke"), g.volume, 0, 1.5) if d then g.volume = v ch = true end
        if ui.button("Controller: " .. g.pad_toggle) then g.pad_toggle = ({ ["L3+R3"] = "VIEW+R3", ["VIEW+R3"] = "L1+DOWN", ["L1+DOWN"] = "L3+R3" })[g.pad_toggle] or "L3+R3" ch = true end
        if ui.button(C.t("Movement: ", "Bewegung: ") .. g.drive) then g.drive = ({ AUTO = "SPEED", SPEED = "PLACE", PLACE = "AUTO" })[g.drive] or "AUTO" ch = true end
        ui.text(C.t("Now: ", "Jetzt: ") .. M.state .. ", " .. string.format("%.0f km/h", C.len(M.v) * 3.6) .. ", " .. C.t("poses: ", "Posen: ") .. B.mode)
        if ch then H.dirty = true end
    end, { x = 40, y = 120, w = 340, auto_resize = true })
end
return H
