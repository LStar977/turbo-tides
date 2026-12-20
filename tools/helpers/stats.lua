local S = game:GetService("Stats")
local sum, n = {}, 0
local names = { "HeartbeatTime", "PhysicsStepTime", "RenderCPUFrameTime", "RenderGPUFrameTime", "FrameTime", "SceneDrawcallCount", "SceneTriangleCount", "ShadowsDrawcallCount", "InstanceCount", "MovingPrimitivesCount" }
for _ = 1, 40 do
	game:GetService("RunService").RenderStepped:Wait()
	n += 1
	for _, k in ipairs(names) do local ok, v = pcall(function() return S[k] end) if ok and type(v) == "number" then sum[k] = (sum[k] or 0) + v end end
end
local out = {}
for _, k in ipairs(names) do if sum[k] then local v = sum[k] / n out[#out+1] = k .. " " .. (v < 1 and ("%.2f ms"):format(v * 1000) or ("%.1f"):format(v)) end end
out[#out+1] = "memory " .. math.floor(S:GetTotalMemoryUsageMb()) .. " MB"
out[#out+1] = "sky " .. require(game.ReplicatedStorage.TurboTides.Sky).now
return table.concat(out, ", ")
