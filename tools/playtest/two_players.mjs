// A race with two simulated players and six computer racers (Studio opens a server and two extra windows,
// muted, and closes them after about four minutes).   node tools/playtest/two_players.mjs
// Studio must be in Edit mode. Prints who drove which rival, laps, places, results and any script errors.
import fs from 'node:fs'; import { connect } from '../mcp.mjs';
const st = await connect(), src = (f) => fs.readFileSync(new URL(`../../studio/tests/two_players/${f}.luau`, import.meta.url), 'utf8'), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
console.log(await st.luau(`
local function put(parent, class, source)
	local old = parent:FindFirstChild("TT_MultiTest") if old then old:Destroy() end
	local s = Instance.new(class) s.Name = "TT_MultiTest" s.Source = source s.Parent = parent return s
end
local a = put(game.ServerScriptService, "Script", [==[${src('server')}]==])
local b = put(game.StarterPlayer.StarterPlayerScripts, "LocalScript", [==[${src('client')}]==])
shared.TTMulti = "running"
task.spawn(function()
	local ok, result = pcall(function() return game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "TT2P") end)
	shared.TTMulti = (ok and "" or "FAILED: ") .. tostring(result)
	a:Destroy() b:Destroy()
end)
task.wait(1) return "started"`, 'Edit'));
for (let t = 0; t < 45; t++) { await sleep(10000); let r = ''; try { r = await st.luau('return tostring(shared.TTMulti)', 'Edit'); } catch { continue; } if (r && r !== 'running' && !/not available/.test(r)) { console.log(r); break; } }
st.close(); process.exit(0);
