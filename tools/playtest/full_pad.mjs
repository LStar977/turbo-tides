// More players than places: with a list of three places, the fourth player has to wait and gets the next race.
//   node tools/playtest/full_pad.mjs [players 4] [places 3]

// Studio must be in Edit mode. Prints who was in when, the vehicles on the grid, results and any script errors.
import fs from 'node:fs'; import { connect } from '../mcp.mjs';
const [players = '4', laps = '3'] = process.argv.slice(2);
const st = await connect(), src = (f) => fs.readFileSync(new URL(`../../studio/tests/full_pad/${f}.luau`, import.meta.url), 'utf8'), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
console.log(await st.luau(`
local function put(parent, class, source)
	local old = parent:FindFirstChild("TT_MultiTest") if old then old:Destroy() end
	local s = Instance.new(class) s.Name = "TT_MultiTest" s.Source = source s.Parent = parent return s
end
local a = put(game.ServerScriptService, "Script", [==[${src('server')}]==])
local b = put(game.StarterPlayer.StarterPlayerScripts, "LocalScript", [==[${src('client')}]==])
shared.TTMulti = "running"
task.spawn(function()
	local ok, result = pcall(function() return game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(${players}, "TTFULL ${laps} ${players}") end)
	shared.TTMulti = (ok and "" or "FAILED: ") .. tostring(result)
	a:Destroy() b:Destroy()
end)
task.wait(1) return "started with ${players} players, ${laps} places"`, 'Edit'));
for (let t = 0; t < 300; t++) { await sleep(5000); let r = ''; try { r = await st.luau('return tostring(shared.TTMulti)', 'Edit'); } catch { continue; } if (r && r !== 'running' && !/not available/.test(r)) { console.log(r); break; } }
st.close(); process.exit(0);
