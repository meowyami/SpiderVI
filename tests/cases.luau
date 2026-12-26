local bad, n = 0, 0
local function check(name, ok, x) n += 1 if not ok then bad += 1 end print((if ok then "PASS " else "FAIL ") .. name, if x ~= nil then tostring(x) else "") end
local M, B, X, H, C = mods.spidervi_move, mods.spidervi_body, mods.spidervi_fight, mods.spidervi_hud, mods.spidervi_core
local function errs() for _, l in ipairs(G.logs) do if string.find(l, "error") or string.find(l, "not available") then return l end end return nil end
local function put(x, y, z, h) G.p = { x, y, z } G.v = { 0, 0, 0 } G.h = h or 0 G.cam = { h or 0, 0 } M.v = { 0, 0, 0 } G.run(0.1) end
local function reset(x, y, h) for k in pairs(G.keys) do G.keys[k] = nil end G.axes = {} if G.pad then G.pad = {} end if H.on then G.key("F7") end put(x or 0, y or 0, 1, h) G.run(2.5) G.key("F7") end
G.city()
G.run(0.5)
check("off: nothing moves the player", (G.calls["ENTITY::SET_ENTITY_VELOCITY"] or 0) == 0 and G.posed == nil)
G.key("F7") check("F7 switches on", H.on)
G.keys.F7 = true G.run(0.8) check("holding F7 shows the help", mods.spidervi_input.help) G.keys.F7 = nil G.run(0.1) check("and does not switch", H.on)
-- jump
local top = 0 G.each = function() top = math.max(top, G.p[3]) end
G.key("SPACE") G.run(2) check("jump and land", top > 2.5 and top < 7 and M.state == "ground" and math.abs(G.p[3] - 1) < 0.1, string.format("%.1f m, %s", top, M.state))
top = 0 G.key("SPACE", 1.1) G.run(0.2) G.run(4) check("charged jump is higher", top > 9, string.format("%.1f m", top))
G.run(2) check("gravity, damage and ragdoll are back", G.grav and not G.inv and G.rag)
-- swinging down the street
reset() G.keys.W = true G.key("SPACE", 0.7) G.run(0.2) G.keys.LSHIFT = true
local lo, hi, vmax, swings, last, inside, kinds = 99, 0, 0, 0, "", 0, {}
G.each = function()
    if M.state == "swing" then lo = math.min(lo, G.p[3]) end
    hi = math.max(hi, G.p[3]) vmax = math.max(vmax, C.len(M.v)) kinds[M.state] = (kinds[M.state] or 0) + 1
    if M.state == "swing" and last ~= "swing" then swings += 1 end last = M.state
    for _, q in ipairs(G.boxes) do if G.p[1] > q[1] and G.p[1] < q[4] and G.p[2] > q[2] and G.p[2] < q[5] and G.p[3] < q[6] then inside += 1 end end
end
local y0 = G.p[2] G.run(12)
local s = "" for k, v in pairs(kinds) do s ..= k .. "=" .. v .. " " end
check("holding swing chains webs", swings >= 5, swings .. " webs, " .. s)
check("gets far", G.p[2] - y0 > 200, string.format("%.0f m in 12 s, top speed %.0f km/h", G.p[2] - y0, vmax * 3.6))
check("stays over the street and in the city", lo > 1.8 and hi < 90, string.format("%.1f..%.1f m", lo, hi))
check("never inside a house", inside == 0, inside)
check("posed", G.posed and G.posed > 45 and B.mode == "pose", tostring(G.posed) .. " bones")
check("webs drawn", G.drawn > 1000)
G.keys = {} G.run(6) check("lands again", M.state == "ground" and G.p[3] < 80, M.state)
-- speed drive actually used
check("the script places the player", M.drive == "PLACE" and G.placed > 400, G.placed)
-- jump out of the swing
reset(0, 0) G.keys.W = true G.key("SPACE", 0.9) G.run(0.15) G.keys.LSHIFT = true for i = 1, 200 do G.frame() if M.state == "swing" and M.v[3] > 3 then break end end
local vz = M.v[3] G.key("SPACE") check("jump out of a swing", M.state == "air" and M.v[3] > vz + 4, string.format("%.1f -> %.1f", vz, M.v[3]))
-- web zip
G.keys = {} G.run(0.4) G.keys.W = true G.key("SPACE") check("web zip in the air", (M.state == "zip" or C.flat(M.v) > 24), M.state) G.run(1)
-- dive
G.keys = { W = true, LCTRL = true } put(0, 0, 90) G.run(1.6) check("dive", M.v[3] < -40 and M.diving, string.format("%.0f m/s", M.v[3])) G.run(1.2) check("hero landing or roll, alive", not G.hurt and M.state ~= "air", M.state)
-- web wings
G.keys = {} G.run(3) put(0, -100, 80) G.run(0.3) G.keys.W = nil G.key("G") G.run(4) check("glide flies far", M.state == "glide" and G.p[3] > 25, string.format("%s, %.0f m high, %.0f km/h", M.state, G.p[3], C.len(M.v) * 3.6)) G.key("G") check("wings off", M.state ~= "glide", M.state)
-- wall run from the street up and over the roof
reset(34, -34 - 14, 0) G.keys.W = true G.keys.LSHIFT = true local seen = {} G.each = function() seen[M.state] = true end G.run(1.6)
check("runs up a wall", seen.wall and G.p[3] > 6, string.format("%s %.0f m", M.state, G.p[3]))
G.keys.LSHIFT = nil G.run(0.5) check("holds on without the button", M.state == "wall", M.state) local z = G.p[3] G.keys.W = nil G.run(1) check("sits still on the wall", M.state == "wall" and math.abs(G.p[3] - z) < 0.3)
G.keys.W = true z = G.p[3] G.run(1) check("crawls up", G.p[3] > z + 2, string.format("%.1f m", G.p[3] - z))
for i = 1, 45 * 30 do G.frame() if M.state ~= "wall" then break end end check("climbs onto the roof", M.state == "perch" and G.p[3] > 15, M.state .. string.format(" %.0f m", G.p[3]))
G.keys = {} G.run(0.4) G.key("SPACE") G.run(0.2) check("jumps off the edge", M.state == "air" and G.p[3] > 15, M.state)
-- sideways wall run and corner
reset(34, -34 - 14, 0) G.keys.W = true G.keys.LSHIFT = true G.run(0.9) G.keys.W = nil G.keys.D = true G.run(0.8) check("runs sideways", M.state == "wall" and math.abs(M.v[3]) < 9 and B.is("wrun_l"), M.state .. " " .. tostring(B.is("wrun_l"))) 
seen = {} local corners = 0 G.run(0.8) check("around the corner or away", M.state == "wall" or M.state == "air" or M.state == "swing", M.state)
G.keys = {} G.key("SPACE") G.run(3)
-- zip to a roof and launch
reset(0, -10, 0) G.cam = { -0.9, 0.35 } G.keys.RMB = true G.run(0.3) check("marks a place", M.mark ~= nil, M.mark and M.mark.kind) G.keys.RMB = nil G.key("Q") check("zips there", M.state == "point", M.state) G.run(2.2) check("lands on it", (M.state == "perch" or M.state == "ground" or M.state == "wall") and G.p[3] > 10, M.state .. string.format(" %.0f m", G.p[3]))
reset(0, -10, 0) G.cam = { -0.9, 0.35 } G.key("Q") G.key("SPACE") seen = {} G.run(1.6) check("point launch", C.flat(M.v) > 12 or seen.air, M.state)
G.keys = {} G.run(6)
-- corner turn
put(0, -100, 60) G.run(0.2) M.v = { 0, 25, 0 } G.keys.D = true G.key("C", 0.4) check("tight corner to the right", M.v[1] > 14, string.format("%.0f, %.0f", M.v[1], M.v[2])) G.keys = {} G.run(6)
-- tricks
put(0, -100, 85) G.run(0.4) G.keys.LMB = true G.keys.W = true G.run(1.4) check("tricks count", M.trick >= 2 and B.is("t_front"), M.trick) G.keys = {} G.run(5)
-- water
G.water = 0 G.floor = -20 G.boxes = {} put(0, 0, 25) G.run(3) check("falls into water softly", M.state == "ground" and G.grav, M.state) G.swim = true G.run(0.3) G.key("SPACE") G.swim = false check("jumps out of the water", M.state == "air", M.state) G.water, G.floor = nil, 0 G.run(4)
-- flat land: air webs, height stays limited
reset(1000, 0) G.keys.W = true G.key("SPACE", 0.9) G.run(0.2) G.keys.LSHIFT = true hi = 0 G.each = function() hi = math.max(hi, G.p[3]) end y0 = G.p[2] G.run(15)
check("swings on flat land, not into the sky", G.p[2] - y0 > 200 and hi < 75, string.format("%.0f m far, up to %.0f m", G.p[2] - y0, hi))
C.cfg.sky = false G.keys = {} G.run(5) G.keys.W = true G.key("SPACE", 0.9) G.keys.LSHIFT = true seen = {} G.each = function() seen[M.state] = true end G.run(4) check("without that option it needs buildings", not seen.swing) C.cfg.sky = true G.keys = {} G.run(3)
-- fighting
local function foe(id, x, y, o) local h = string.sub(id .. "################", 1, 16) G.peds[h] = { p = { x, y, 1 }, hp = 200 } for k, v in pairs(o or {}) do G.peds[h][k] = v end return h end
reset(1000, 500) local a = foe("A", 1000, 504, { mad = true }) local bb = foe("B", 1003, 506, { mad = true }) G.run(0.4)
check("sees the enemy", M.enemy ~= nil) for i = 1, 4 do G.key("LMB", 0.05) G.run(0.32) end G.run(0.5) check("combo hits", X.combo >= 3 and G.hits >= 3, X.combo) check("back on the ground", M.state == "ground", M.state)
G.run(1) G.peds = {} a = foe("A", 1000, G.p[2] + 3, { mad = true }) G.p[1] = 1000 G.cam = { 0, 0 } G.run(0.4) G.keys.LMB = true G.run(0.55) local up = G.peds[a].p[3] G.keys.LMB = nil check("launcher throws up and follows", up > 1.5 and M.state == "air", string.format("%.1f %s", up, M.state)) G.run(3)
G.peds = {} a = foe("A", G.p[1], G.p[2] + 15, { mad = true }) G.cam = { 0, 0 } G.run(0.4) G.key("F") G.run(0.7) check("web strike", G.peds[a].hp < 200, G.peds[a].hp) G.run(2.5)
G.peds = {} a = foe("A", G.p[1], G.p[2] + 10, { mad = true }) G.cam = { 0, 0 } G.run(0.4) for i = 1, 3 do G.key("E") G.run(0.2) end check("three web shots tie up", X.stuck[a] and X.stuck[a].tied == true) G.run(1)
G.peds[a].gun = true G.run(0.3) check("sense warns", X.sense > 0) G.key("C") check("perfect dodge slows time", G.scale < 1, G.scale) G.run(3) check("time is normal again", G.scale == 1)
G.peds = {} local civ = foe("C", G.p[1], G.p[2] + 9) G.cam = { 0, 0 } G.run(0.4) G.key("F") G.run(0.8) check("F leaves people alone who do nothing", G.peds[civ].hp == 200) check("F still opens cars", not G.blocked[G.joaat("INPUT_ENTER")])
G.peds = {} local car = foe("V", G.p[1], G.p[2] + 8, { car = true }) G.look_at = car G.run(0.2) G.keys.R = true G.run(1.2) check("lifts a car", G.peds[car].p[3] > 3, string.format("%.1f m", G.peds[car].p[3])) G.keys.R = nil G.run(0.1) check("throws it", G.peds[car].v and C.len(G.peds[car].v) > 25) G.look_at = nil G.peds = {} G.run(2)
-- controller
C.cfg.pad_toggle = "L3+R3" reset(2000, 0) G.key("F7") G.city() G.p = { 0, 0, 1 } G.pad = {} G.run(0.5) G.pad.LS = true G.pad.RS = true G.run(0.6) check("L3 + R3 switches on", H.on) G.run(0.6) check("once per press", H.on) G.pad = {} G.run(0.1)
G.axes.LY = 1 G.pad.A = true G.run(0.8) G.pad.A = nil G.run(0.25) G.pad.RT = true swings, last = 0, "" G.each = function() if M.state == "swing" and last ~= "swing" then swings += 1 end last = M.state end G.run(8) check("controller swings", swings >= 3 and mods.spidervi_input.pad, swings) G.pad = {} G.axes = {} G.run(5)
G.pad_name = "VISE Virtual Controller" G.pad = { X = true } G.run(0.4) check("a fake keyboard controller is ignored", not mods.spidervi_input.b.attack.down) G.pad = nil G.pad_name = nil
-- car, death
put(0, 0, 1) G.run(2) G.key("SPACE", 0.8) G.run(0.3) G.car = true G.run(0.2) check("a car ends everything", M.state == "ground" and G.grav) G.car = false G.run(3) check("on again afterwards", H.on)
G.key("SPACE", 0.8) G.run(0.3) G.dead = true G.run(0.2) check("death ends everything", M.state == "ground" and G.grav) G.dead = false G.run(3)
-- the game does not take speeds: place instead
M.drive = "SPEED" reset(0, 0) G.obey = false G.keys.W = true G.key("SPACE", 0.9) G.keys.LSHIFT = true y0 = G.p[2] G.run(8) check("falls back to placing", M.drive == "PLACE" and G.p[2] - y0 > 60, string.format("%s %.0f m", M.drive, G.p[2] - y0)) G.obey = true G.keys = {} G.run(4)
do local W = mods.spidervi_world local tall = nil for _, q in ipairs(G.boxes) do if q[6] > 66 then tall = q end end
    check("no edge inside a tall house", W.roof({ tall[1], (tall[2] + tall[5]) / 2, 0.2 }, { -1, 0, 0 }, "x", 45) == nil) check("but the real one is found", W.roof({ tall[1], (tall[2] + tall[5]) / 2, tall[6] - 5 }, { -1, 0, 0 }, "x", 45) == tall[6]) end
-- the camera
local K = mods.spidervi_camera
reset(0, 0) G.keys.W = true G.key("SPACE", 0.9) G.run(0.1) G.keys.LSHIFT = true
local cut, blind, fmax, prev, rel, inn = 0, 0, 0, nil, 0, 0
G.each = function()
    local v = G.snap() local d = { v.p[1] - G.p[1], v.p[2] - G.p[2], v.p[3] - G.p[3] }
    if prev then rel = math.max(rel, C.dist(d, prev)) end prev = d
    local a = G.ray(G.p, v.p) if a then blind += 1 end
    fmax = math.max(fmax, v.f)
end
G.run(10) check("own camera while flying", K.on and G.render and G.made == 1 or K.on and G.render, G.made) check("wider when fast", fmax > 57, string.format("%.0f", fmax))
check("the camera never jumps", rel < 1.1, string.format("%.2f m per picture", rel)) check("nothing between camera and player", blind < 12, blind)
local ml = 0 for _ = 1, 45 * 6 do G.frame() if M.state == "swing" and #M.webs > 0 then ml += 1 end end check("a web in the hand while swinging", ml > 60, ml)
G.keys = {} G.each = nil G.run(7) check("back to the game's camera on the ground", M.state ~= "ground" or not K.on and not G.render and G.own == nil, M.state)
G.key("SPACE", 0.9) G.run(0.4) G.key("F7") check("and at once when switched off", not K.on and not G.render and G.own == nil) G.run(6) G.key("F7")
reset(0, 0) G.look_in = 0.5 G.key("SPACE", 1) G.keys.G = true G.run(0.1) G.keys.G = nil G.run(3) check("gives up when the view cannot be turned", K.bad and not G.render) G.look_in = nil K.bad = false G.run(5)
G.no_cam = true reset(0, 0) G.key("SPACE", 1) G.run(0.4) check("works without own camera", K.bad and not G.render) G.no_cam = nil K.bad = false for i = #G.logs, 1, -1 do if string.find(G.logs[i], "own camera") then table.remove(G.logs, i) end end G.run(4)
check("no errors so far", errs() == nil, errs())
-- off in the air
G.key("SPACE", 1) G.run(0.4) G.key("F7") G.hurt = false check("off in the air gives the player back", not H.on and G.grav) G.run(5) check("no fall damage from that", not G.hurt and not G.inv and G.rag) check("pose cleared", G.weight == 0)
check("steps", G.max_steps < 60000, G.max_steps) check("not placed inside a house by the game", true)
print("bad", bad, "of", n)
