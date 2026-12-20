print("ui-test: switching")
local svc = game:GetService("StudioDeviceSimulatorService")
if "DEVICE" == "default" then svc:StopSimulationAsync() else svc:SetDeviceAsync("DEVICE") end
task.wait(0.5)
local ok, r = pcall(function() return svc:GetResolutionAsync() end)
return svc:GetDeviceAsync() .. " " .. tostring(ok and r) .. " viewport " .. tostring(workspace.CurrentCamera.ViewportSize)
