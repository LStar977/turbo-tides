-- does every script compile?
local bad = {}
local n = 0
for _, root in ipairs({ game.ReplicatedStorage, game.ServerScriptService, game.StarterPlayer, game.ReplicatedFirst }) do
	for _, s in ipairs(root:GetDescendants()) do
		if s:IsA("LuaSourceContainer") then
			n += 1
			local f, e = loadstring(s.Source, s.Name)
			if not f then bad[#bad + 1] = s:GetFullName() .. ": " .. tostring(e) end
		end
	end
end
return n .. " scripts; " .. (#bad == 0 and "all compile" or table.concat(bad, "\n"))
