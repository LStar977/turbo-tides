local T = shared.TTTrial
local t = os.clock() - T.t0
local out = { ("after %.0f s, %.0f frames/s"):format(t, T.frames / t) }
table.sort(T.list, function(a, b) return a.progress.at > b.progress.at end)
for _, e in ipairs(T.list) do
	local laps = {} for i, l in ipairs(e.laps) do laps[i] = ("%.1f"):format(l) end
	out[#out + 1] = ("%-13s %-10s at %5.0f  laps %s  drifted %.1f s, boosted %.1f s, top %.0f, widest %.0f, put back %d %s"):format(e.name, e.class, e.progress.at, #laps > 0 and table.concat(laps, " ") or "-", e.slide, e.boost, e.top, e.worst, e.pilot.putBacks, table.concat(e.where, " "))
	if e.notes then out[#out + 1] = "   OFF " .. table.concat(e.notes, "\n       ") end
	if #e.outs > 0 then out[#out + 1] = "      off the road at: " .. table.concat(e.outs, "; ") end
end
if STOPIT then T.stop = true end
return table.concat(out, "\n")
