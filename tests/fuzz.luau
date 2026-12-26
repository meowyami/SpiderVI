-- ten minutes of random buttons
local M, C, H = mods.spidervi_move, mods.spidervi_core, mods.spidervi_hud
G.city() G.run(0.2) G.key("F7") math.randomseed(SEED or 7)
local K = { "W", "A", "S", "D", "LSHIFT", "SPACE", "LMB", "RMB", "Q", "C", "E", "F", "G", "R", "LCTRL", "TAB", "W", "LSHIFT", "W", "LSHIFT" }
for i = 1, 4 do G.peds[string.sub("P" .. i .. "################", 1, 16)] = { p = { i * 6 - 12, i * 9, 1 }, hp = 200, mad = i % 2 == 0, gun = i == 4 } end
local seen, inside, far, stuck, last = {}, 0, 0, 0, nil
for f = 1, 45 * 600 do
    G.dt = 1 / (20 + math.random() * 60)
    if f % 9 == 0 then local k = K[math.random(#K)] if G.keys[k] then G.keys[k] = nil else G.keys[k] = true end end
    if f % 90 == 0 then for k in pairs(G.keys) do if math.random() < 0.6 then G.keys[k] = nil end end end
    if f % 40 == 0 then G.cam[1] += (math.random() - 0.5) * 2 G.cam[2] = (math.random() - 0.5) * 1.6 end
    if f % 900 == 0 then for _, p in pairs(G.peds) do p.hp = 200 p.p = { G.p[1] + math.random(-8, 8), G.p[2] + math.random(-8, 8), 1 } end end
    if math.abs(G.p[1]) > 190 or G.p[2] > 440 or G.p[2] < -190 then G.p = { 0, 0, 40 } end
    G.frame() seen[M.state] = (seen[M.state] or 0) + 1
    assert(C.finite(G.p[1], G.p[2], G.p[3], M.h)) far = math.max(far, G.p[3])
    for _, q in ipairs(G.boxes) do if G.p[1] > q[1] + .1 and G.p[1] < q[4] - .1 and G.p[2] > q[2] + .1 and G.p[2] < q[5] - .1 and G.p[3] < q[6] - .1 then inside += 1 end end
end
local s = "" for k, v in pairs(seen) do s ..= k .. " " .. v .. ", " end print(s, "highest", far, "inside a house", inside, "steps", G.max_steps)
local e = 0 for _, l in ipairs(G.logs) do if string.find(l, "error") or string.find(l, "stopped") or string.find(l,"not avail") then e += 1 print(l) end end
G.keys = {} G.dt = 1 / 45 if H.on then G.key("F7") end G.run(14)
print(if e == 0 and inside < 30 and G.grav and not G.inv and G.scale == 1 then "PASS random buttons" else "FAIL random buttons", G.grav, G.inv, G.scale)
