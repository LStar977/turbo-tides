-- server: drive them and measure
local RunService = game:GetService("RunService")
local TT = game.ReplicatedStorage.TurboTides
local Pilot = require(TT.RivalPilot)
local Progress = require(TT.RaceProgress)
local track = require(TT.RaceConfig).Active
if shared.TTTrial then shared.TTTrial.stop = true task.wait(0.3) end
local T = { list = {}, t0 = os.clock(), stop = false, frames = 0 }
shared.TTTrial = T
local deadline = os.clock() + 8
repeat task.wait(0.1) local n = 0 for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Host") == 0 and Pilot.ready(m) then n += 1 end end until n >= COUNTVALUE or os.clock() > deadline
task.wait(0.5)
for _, m in ipairs(workspace.Vehicles:GetChildren()) do
	if m:GetAttribute("Host") == 0 then
		m:SetAttribute("TT_Hold", nil)
		local p = Progress.new(track.progress)
		table.insert(T.list, { name = m.Name, class = m:GetAttribute("Class"), pilot = Pilot.new(m, track.progress, true), m = m, progress = p, laps = {}, lapAt = 0, slide = 0, boost = 0, worst = 0, top = 0, where = {}, outs = {} })
	end
end
T.t0 = os.clock()
local conn
conn = RunService.PreSimulation:Connect(function(dt)
	local now = os.clock() - T.t0
	T.frames += 1
	if T.stop then conn:Disconnect() for _, e in ipairs(T.list) do e.pilot:destroy() end return end
	local others = Pilot.traffic(workspace.Vehicles)
	for _, e in ipairs(T.list) do
		local pl = e.pilot
		local before = pl.putBacks
		pl:step(dt, others)
		if pl.putBacks > before then e.where[#e.where + 1] = ("%.0fs@%d"):format(now, pl.driver.good or 0) end
		local ch = e.m.PrimaryPart
		if ch then
			e.progress:update(ch.Position, os.clock())
			if e.progress.at >= (#e.laps + 1) * e.progress.lap then e.laps[#e.laps + 1] = now - e.lapAt e.lapAt = now end
			if pl.physics.drifting then e.slide += dt end
			if pl.physics.boostTime > 0 then e.boost += dt end
			e.top = math.max(e.top, ch.AssemblyLinearVelocity.Magnitude)
			local d = pl.driver
			if d.index then
				local off, half = d.off or 0, d.route.half[d.index]
				e.worst = math.max(e.worst, off)
				-- off the road for a while: how it looks from the driver's seat
				e.offFor = off > half + 1 and (e.offFor or 0) + dt or 0
				if e.offFor > 1.5 and now > (e.nextNote or 0) then
					e.nextNote = now + 0.4
					local pos = ch.Position
					local side = (pos - d.route.pos[d.index]):Dot(d.route.right[d.index])
					local near = {} for _, o in ipairs(others) do if o.chassis ~= ch and (o.pos - pos).Magnitude < 30 then near[#near + 1] = ("%s %.0f"):format(o.chassis.Parent.Name, (o.pos - pos).Magnitude) end end
					e.notes = e.notes or {}
					if #e.notes < 40 then e.notes[#e.notes + 1] = ("%.1fs i%d side %.0f aim %.0f line %.0f pass %s v %.0f steer %.2f thr %s slide %s sand %.2f grounded %d near %s"):format(now, d.index, side, d.aimSide or 0, d.route.line[d.index], tostring(d.passTo), pl.physics.speed, pl.physics.steer, tostring(pl.pedal), tostring(d.sliding ~= nil), pl.physics.sandShare, pl.physics.grounded, table.concat(near, ",")) end
				end
				if off > half + 1 and not e.out then e.out = { at = d.index, t = now, slid = pl.physics.drifting or pl.physics.boostTime > 0, v = ch.AssemblyLinearVelocity.Magnitude, wide = off } end
				if e.out then
					e.out.wide = math.max(e.out.wide, off)
					if off < half - 2 then e.outs[#e.outs + 1] = ("%d%s %.0f/s wide %.0f %.1fs"):format(e.out.at, e.out.slid and "(slide)" or "", e.out.v, e.out.wide, now - e.out.t) e.out = nil end
				end
			end
		end
	end
end)
return #T.list .. " off they go"
