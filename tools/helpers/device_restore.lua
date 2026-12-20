print("ui-test: switching")
local svc = game:GetService("StudioDeviceSimulatorService")
if "default" == "default" then svc:StopSimulationAsync() else svc:SetDeviceAsync("default") end
task.wait(0.5)
local ok, r = pcall(function() return svc:GetResolutionAsync() end)
return svc:GetDeviceAsync() .. " " .. tostring(ok and r) .. " viewport " .. tostring(workspace.CurrentCamera.ViewportSize)
