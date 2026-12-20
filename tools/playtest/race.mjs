// A whole race against the computer racers, with a computer driver in the player's seat: prints laps, places
// and results, and saves photos.
//   node tools/playtest/race.mjs <photo folder> <Class> <road|sand> [pace=1] [flair=0.6] [race|power] [Day|Sunset|Night]
// (pace 0.88 drives about like an average player). Studio must be in Play mode. In power-up races the
// computer driver uses whatever it gets after a second or two.
import fs from 'node:fs'; import path from 'node:path'; import { connect } from '../mcp.mjs';
const [out, cls, route, pace = '1', flair = '0.6', mode = 'race', clock = 'Day'] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true }); const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms)), cl = (c) => st.luau(c, 'Client');
const snap = async (f) => { const r = await st.call('screen_capture', { capture_id: 'ScreenCapture_6' + Math.floor(1000 + Math.random() * 8e5) }); for (const x of r.content || []) if (x.type === 'image') fs.writeFileSync(path.join(out, f + '.png'), Buffer.from(x.data, 'base64')); };
await cl(`local plr = game.Players.LocalPlayer plr:SetAttribute("TT_AutoDrive", "${route}") plr:SetAttribute("TT_AutoPace", ${pace}) plr:SetAttribute("TT_AutoFlair", ${flair}) game.ReplicatedStorage.TurboTides.Remotes.RaceEvent:FireServer({ type = "join", class = "${cls}", paint = "Signature", mode = "${mode}", clock = "${clock}" })
if not shared.TTHits then shared.TTHits = { got = 0, hits = 0, gave = 0 } game.ReplicatedStorage.TurboTides.Remotes.PowerUp.OnClientEvent:Connect(function(m) local h = shared.TTHits if m.type == "got" then h.got += 1 elseif m.type == "hit" then if m.id == plr.UserId then h.hits += 1 elseif m.byId == plr.UserId then h.gave += 1 end end end) end
shared.TTHits.got, shared.TTHits.hits, shared.TTHits.gave = 0, 0, 0
return 1`);
const STATUS = `
local plr = game.Players.LocalPlayer
local hud = plr.PlayerGui.TT_RaceHud
local function text(n) local l = hud:FindFirstChild(n, true) return l and l.Text or "" end
local seat = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid") and plr.Character.Humanoid.SeatPart
local car = seat and seat.Parent
local ch = car and car.PrimaryPart
local names = {} for i = 1, 8 do names[i] = text("Row" .. i):gsub("^%d+%s+", "") end
local near, mine = {}, 0 for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Rival") and m.PrimaryPart and ch then near[#near + 1] = math.floor((m.PrimaryPart.Position - ch.Position).Magnitude) if m:GetAttribute("Host") == plr.UserId then mine += 1 end end end table.sort(near)
local res = hud:FindFirstChild("Results") local rows = {} if res then for i = 1, 8 do local f = res:FindFirstChild("Line" .. i, true) if f then local t = {} for _, l in ipairs(f:GetChildren()) do if l:IsA("TextLabel") then t[#t + 1] = l.Text end end rows[#rows + 1] = i .. " " .. table.concat(t, " ") end end end
local board = hud:FindFirstChild("Positions", true)
local guide = hud:FindFirstChild("Guide", true)
if ${mode === 'power'} then local slot = plr.PlayerGui:FindFirstChild("TT_PowerUps") if slot and slot.Enabled and slot:FindFirstChild("Key", true).Visible then shared.TTUse = (shared.TTUse or 0) + 1 if shared.TTUse > 4 then shared.TTUse = 0 game.ReplicatedStorage.TurboTides.Remotes.PowerUp:FireServer("use", false) end end end
local big = hud:FindFirstChild("Big", true)
return table.concat({ text("Info"), text("Lap"), text("Time"), big and big.TextTransparency < 0.5 and big.Text or "", board and board.Visible and text("Place") or "", table.concat(names, ","), table.concat(near, " "), text("Sub"), table.concat(rows, " / "), ch and math.floor(ch.AssemblyLinearVelocity.Magnitude) or 0, mine, guide and guide.Visible and guide.Title.Text or "", shared.TTHits.got .. " power-ups, hit " .. shared.TTHits.hits .. ", hit others " .. shared.TTHits.gave }, "|")`;
let started = false, startedAt = 0, lastLap = '', lastPlace = '', t0 = Date.now(), tick = 0, shots = {}, done = 0, moves = [], lastGuide = '', power = '';
for (;;) {
  const [info, lap, time, big, place, names, near, sub, res, spd, mine, sign, pow] = (await cl(STATUS)).split('|'), el = ((Date.now() - t0) / 1000).toFixed(0); power = pow;
  if (/Get ready/.test(info) && !shots.grid) { shots.grid = 1; await sleep(700); await snap('grid'); console.log(`${el}s on the grid`); }
  if (!started && /^LAP/.test(lap)) { started = true; startedAt = Date.now(); }
  if (started && !shots.go) { shots.go = 1; await sleep(1600); await snap('go'); }
  if (lap !== lastLap && lap) { console.log(`${time} ${lap} ${sub}  place ${place}  [${names}]  nearest ${near.split(' ').slice(0, 4).join(', ')} studs, ${mine} on this device`); lastLap = lap; }
  if (place && place !== lastPlace) { moves.push(`${time}:${place}`); lastPlace = place; }
  if (sign && sign !== lastGuide) console.log(`   ${time} sign: ${sign} (${spd}/s)`); lastGuide = sign;
  if (started && !done && Date.now() - t0 > 24000 + tick * 20000) { tick++; await snap('race' + tick); }
  if (started && Date.now() - startedAt > 30000 && /PLACE/.test(big) && !done) { done = Date.now(); console.log(`${time} FINISHED ${big}  ${sub}`); await sleep(2500); await snap('finish'); }
  if (done && res) { await sleep(600); await snap('results'); console.log(`RESULTS: ${res}`); break; }
  if (started && !lap && !done) { console.log('OUT OF THE RACE:', info); break; }
  if (Date.now() - t0 > 420000) { console.log('GAVE UP', lap, place); break; }
  await sleep(350);
}
console.log('places:', moves.join(' ')); if (mode === 'power') console.log(power);
await cl('game.Players.LocalPlayer:SetAttribute("TT_AutoDrive", nil) return 1'); await sleep(6500);
console.log(await st.luau('local n = 0 for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Rival") then n += 1 end end local p = game.Players:GetPlayers()[1] return "rivals still on the track: " .. n .. ", level now " .. tostring(p:GetAttribute("TT_Level")) .. ", wins " .. tostring(p:GetAttribute("TT_Wins")) .. " of " .. tostring(p:GetAttribute("TT_Races"))', 'Server'));
console.log(((await st.call('get_console_output', {})).content || []).map((c) => c.text).join('\n').split('\n').filter((l) => /error|attempt|not a valid|missing|infinite|stack begin/i.test(l) && !/StudioAccess/.test(l)).slice(-6).join('\n') || 'no script errors'); st.close(); process.exit(0);
