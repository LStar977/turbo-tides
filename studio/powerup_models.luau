-- Turbo Tides: files the power-ups' 3D models in ReplicatedStorage.TurboTides.PowerUpModels, where the
-- game finds them. Studio's generate_mesh made them (2026-12-16) from text prompts in the style of the
-- Astra art; they stand with their front facing -Z. Running this again rebuilds them from their asset ids.
--   node tools/studio.mjs luau studio/powerup_models.luau
local InsertService = game:GetService("InsertService")
local home = game:GetService("ReplicatedStorage"):WaitForChild("TurboTides")
local MODELS = {
	WaterBalloon = { mesh = 76746534234585, texture = 108738057091314, size = Vector3.new(2.9, 5, 2.9) }, -- made squatter than it came
	TidalWave = { mesh = 115765975131297, texture = 73407645995615, size = Vector3.new(11, 15, 14) },
	TurboSoda = { mesh = 138181457275289, texture = 103176679257446, size = Vector3.new(3.98, 5.46, 4) },
	Jellyfish = { mesh = 87591410389457, texture = 107112843389772, size = Vector3.new(5.6, 5, 5.6) },
}
local old = home:FindFirstChild("PowerUpModels")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "PowerUpModels"
for name, m in pairs(MODELS) do
	local p = InsertService:CreateMeshPartAsync("rbxassetid://" .. m.mesh, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Automatic)
	p.Name = name
	p.TextureID = "rbxassetid://" .. m.texture
	p.Size = m.size
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = true, false, false, false, true
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = folder
end
folder.Parent = home
-- the generator's own copies, and the line-up they were photographed in
for _, m in ipairs(workspace:GetChildren()) do
	if m.Name == "TT_Look" or (m:IsA("Model") and m.Name:sub(1, 17) == "Stylized toy-like") then
		m:Destroy()
	end
end
local names = {}
for _, p in ipairs(folder:GetChildren()) do
	names[#names + 1] = p.Name .. " " .. tostring(p.Size)
end
return table.concat(names, ", ")
