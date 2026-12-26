-- with FortVIemote installed its plugin owns the pose pass
local M, B, H = mods.spidervi_move, mods.spidervi_body, mods.spidervi_hud
G.pose_ok = false G.plugin = true G.city() G.run(0.3) G.key("F7") G.keys.W = true G.key("SPACE", 0.8) G.keys.LSHIFT = true G.run(8)
local plays, rates = {}, 0
for _, m in ipairs(G.sent) do if m.cmd == "play" then plays[m.clip] = (plays[m.clip] or 0) + 1 assert(#m.ped == 32) end if m.cmd == "rate" then rates += 1 end end
print(if B.mode == "clips" and plays.spidervi_swing_a_r then "PASS clips through the plugin" else "FAIL bridge " .. B.mode, rates)
G.keys = {} G.run(8) G.key("F7") G.run(1)
print(if G.sent[#G.sent].cmd == "stop" then "PASS stopped" else "FAIL not stopped")
for k, v in pairs(plays) do print("  ", k, v) end
for _, l in ipairs(G.logs) do print("  log", l) end
