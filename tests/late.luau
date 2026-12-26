-- no other mod, and VISE's pose service is ready a little late
local B = mods.spidervi_body
G.pose_ok = false G.city() G.run(0.3) G.key("F7") G.keys.W = true G.key("SPACE", 0.8) G.keys.LSHIFT = true G.run(1) G.pose_ok = true G.run(6)
print(if B.mode == "pose" and G.posed > 45 then "PASS works alone, also when VISE is late" else "FAIL late " .. B.mode)
