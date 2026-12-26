-- spiderVI: sounds and camera shake.
local C = require("spidervi_core")
local K = require("spidervi_camera")
local F = { ear = { 0, 0, 0 } }
local n = 0
local wind, wind_v = nil, 0
local VOL = { thwip = 0.7, zip = 0.8, whoosh = 0.6, land = 0.8, slam = 1.0, hit = 0.9, dodge = 0.6, catch = 0.5, on = 0.6, off = 0.6 }
function F.sound(name, at, vol)
    if C.cfg.volume <= 0 then return end
    n = n % 3 + 1
    local file = if name == "thwip" then "thwip" .. n else name
    local p = at or F.ear
    pcall(vise.audio.play_at, "spidervi/sounds/" .. file .. ".wav", p[1], p[2], p[3], { volume = (VOL[name] or 0.7) * (vol or 1) * C.cfg.volume, near = 12, far = 90 })
end
function F.shake(a)
    K.kick(a)
    if not K.on then C.call("CAMERA::SHAKE_GAMEPLAY_CAM", "u32,f32->", C.hash("JOLT_SHAKE"), a) end
end
-- wind gets louder with speed
function F.update(cam, cam_h, speed, flying)
    F.ear = cam
    pcall(vise.audio.listener, cam[1], cam[2], cam[3], cam_h)
    local want = if flying then math.clamp((speed - 12) / 45, 0, 1) * 0.55 * C.cfg.volume else 0
    if want > 0.03 and (not wind or not vise.audio.playing(wind) or math.abs(want - wind_v) > 0.14) then
        local new = nil
        pcall(function() new = vise.audio.play_at("spidervi/sounds/wind.wav", cam[1], cam[2], cam[3], { volume = want, near = 60, far = 200 }) end)
        if wind then pcall(vise.audio.stop, wind) end
        wind, wind_v = new, want
    elseif want <= 0.03 and wind then pcall(vise.audio.stop, wind) wind = nil end
    if wind then pcall(vise.audio.move, wind, cam[1], cam[2], cam[3]) end
end
function F.quiet() if wind then pcall(vise.audio.stop, wind) wind = nil end end
return F
