// node power.mjs <Class> <clock> <seconds between shots> <shots> <prefix> [kind to hand the player each time, comma list]
import fs from 'node:fs'; const ROOT = decodeURIComponent(new URL('../../', import.meta.url).pathname);
const { connect } = await import('file://' + ROOT.replaceAll(' ', '%20') + 'tools/mcp.mjs'); const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const [cls, clock, gap, shots, prefix, kinds = ''] = process.argv.slice(2), list = kinds.split(',').filter(Boolean);
const snap = async (n) => { const r = await st.call('screen_capture', { capture_id: 'ScreenCapture_' + Math.floor(1000 + Math.random() * 9e6) }); for (const x of r.content || []) if (x.type === 'image') fs.writeFileSync('/private/tmp/claude-501/s/044939036836/scratchpad/t/' + n + '.png', Buffer.from(x.data, 'base64')); };
await st.luau(`game.ReplicatedStorage.TurboTides.Remotes.RaceEvent:FireServer({ type = "join", class = "${cls}", paint = "Signature", mode = "power", clock = "${clock}" }) local p = game.Players.LocalPlayer p:SetAttribute("TT_AutoPace", 0.95) p:SetAttribute("TT_AutoDrive", "road") return 1`, 'Client');
for (let t = 0; t < 60; t++) { if (/LAP/.test(await st.luau('local h = game.Players.LocalPlayer.PlayerGui:FindFirstChild("TT_RaceHud") local l = h and h:FindFirstChild("Lap", true) return l and l.Text or ""', 'Client'))) break; await sleep(300); }
await sleep(3500);
for (let i = 0; i < +shots; i++) {
  const k = list[i % Math.max(1, list.length)];
  if (k) { const name = await st.luau('return game.Players:GetPlayers()[1].DisplayName', 'Server'); const [kind, n] = k.split('x'); await st.luau(`workspace:SetAttribute("TT_Grant", nil) task.wait() workspace:SetAttribute("TT_Grant", "${name}|${kind}|${n || 1}") return 1`, 'Server'); await sleep(1400); await snap(`${prefix}${i}a`); await st.luau('game.ReplicatedStorage.TurboTides.Remotes.PowerUp:FireServer("use", false) return 1', 'Client'); await sleep(250); await snap(`${prefix}${i}b`); await sleep(350); await snap(`${prefix}${i}c`); }
  else { await snap(prefix + i); }
  await sleep(+gap * 1000);
}
console.log(((await st.call('get_console_output', {})).content || []).map((c) => c.text).join('\n').split('\n').filter((l) => /attempt|Stack Begin|not a valid|infinite|error/i.test(l) && !/StudioAccess/.test(l)).slice(-8).join('\n') || 'no script errors'); st.close(); process.exit(0);
