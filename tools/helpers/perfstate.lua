local svc = game:GetService("StudioDeviceSimulatorService")
local out = {}
local r = settings().Rendering
out[#out+1] = "edit " .. tostring(r.EditQualityLevel) .. " play " .. tostring(r.QualityLevel)
pcall(function() out[#out+1] = "saved " .. tostring(UserSettings():GetService("UserGameSettings").SavedQualityLevel) end)
local ok, d = pcall(function() return svc:GetDeviceAsync() end) out[#out+1] = "device " .. tostring(d)
local ok2, s = pcall(function() return svc:GetSimulatorStateAsync("Performance") end)
if ok2 then for k, v in pairs(s.Values or {}) do out[#out+1] = k .. " = " .. tostring(v) end else out[#out+1] = "ERR " .. tostring(s) end
for _, m in ipairs({ "GetResolutionAsync", "GetOrientationAsync", "GetPixelDensityAsync", "IsToolbarOpenAsync", "GetToolbarVisibleAsync" }) do local ok3, v = pcall(function() return svc[m](svc) end) if ok3 then out[#out+1] = m .. " " .. tostring(v) end end
return table.concat(out, "\n")
