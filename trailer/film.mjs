// The Turbo Tides trailer's director. Studio must be in Edit mode with the game synced, and nobody playing.
//   node trailer/film.mjs record <take> [...]      races the cast and keeps the takes in trailer/takes/
//   node trailer/film.mjs stills [shot ...]        three pictures of each shot (start, middle, end), in trailer/frames/stills/
//   node trailer/film.mjs shoot <fps> [shot ...]   every frame of the shots (all of them if none is named), in trailer/frames/<fps>/
//   --keep: leave out shots that already have all their frames
// A file named PAUSE in this folder stops the filming within a few seconds and gives Studio back (see shoot_all.mjs).
// The takes and the shot list are in trailer/shots.mjs; trailer/cut.mjs adds titles and music.
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url'; import { connect } from '../tools/mcp.mjs'; import { TAKES, SHOTS, SCOUT, SPOT } from './shots.mjs';
const here = (p) => fileURLToPath(new URL(p, import.meta.url)), sleep = (ms) => new Promise((r) => setTimeout(r, ms)), keep = process.argv.includes('--keep'), [cmd, ...rest] = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const PAUSE = here('./PAUSE'), paused = () => fs.existsSync(PAUSE), FRAMES = here('./frames/'), DIR = here('./takes/'); fs.mkdirSync(DIR, { recursive: true }); fs.mkdirSync(FRAMES + 'stills', { recursive: true });
const st = await connect(), long = (s) => { let eq = '='; while (s.includes(`]${eq}]`)) eq += '='; return `[${eq}[\n${s}]${eq}]`; }, decode = (v) => `game:GetService("HttpService"):JSONDecode(${long(JSON.stringify(v))})`;
const mode = async () => ((await st.call('get_studio_state', {})).content?.[0]?.text || '').match(/Mode: (\w+)/)?.[1];
if (await mode() !== 'Edit') { console.log('Studio is busy (somebody may be playing): not touching it'); st.close(); process.exit(2); }
async function simulator(on) { // a full HD screen and the best graphics; and everything back as it was
  return st.luau(`local svc = game:GetService("StudioDeviceSimulatorService") ${on ? 'svc:SetDeviceAsync("hd_1080") task.wait(0.5) svc:SetSimulatorControlAsync("Performance", "graphics-play-quality", "21")' : 'svc:StopSimulationAsync() task.wait(0.5) svc:SetSimulatorControlAsync("Performance", "graphics-play-quality", "Automatic")'} task.wait(1) local s = svc:GetSimulatorStateAsync("Performance") return svc:GetDeviceAsync() .. ", graphics " .. s.Values["graphics-play-quality"] .. ", saved setting " .. tostring(UserSettings():GetService("UserGameSettings").SavedQualityLevel)`, 'Edit');
}
async function play(on) { await st.call('start_stop_play', { is_start: on }); for (let t = 0; t < 80; t++) { try { if (on) { if ((await st.luau('local p = game.Players.LocalPlayer return tostring(p and p.Character ~= nil and workspace:FindFirstChild("Vehicles") ~= nil and game.ReplicatedStorage.TurboTides:FindFirstChild("Remotes") ~= nil)', 'Client')) === 'true') break; } else if (await mode() === 'Edit') break; } catch { /* not yet */ } await sleep(500); } if (on) await st.luau('local s = game:GetService("SoundService"):FindFirstChild("TT_Sound") if s then s.Master.Volume = 0 end return 1', 'Client').catch(() => {}); await sleep(700); }
const errors = async () => ((await st.call('get_console_output', {})).content || []).map((c) => c.text).join('\n').split('\n').filter((l) => /attempt|Stack Begin|not a valid|invalid|error/i.test(l) && !/StudioAccess/.test(l)).slice(-8).join('\n');
const recorder = (P) => fs.readFileSync(here('./record.luau'), 'utf8').replace('__PARAMS__', () => P);

if (cmd === 'record') {
  await play(true);
  for (const name of rest) {
    console.log(await st.luau(recorder(decode({ name, ...TAKES[name] })), 'Server'));
    const meta = await st.luau('return shared.FilmMeta', 'Server'), bytes = JSON.parse(meta).bytes; fs.writeFileSync(DIR + name + '.bin', await st.fetchBuffer(bytes, 'Server')); fs.writeFileSync(DIR + name + '.json', meta); console.log(`kept ${name}: ${(bytes / 1e6).toFixed(1)} MB`);
  }
  console.log(await errors() || 'no script errors'); await play(false);
} else if (cmd === 'stills' || cmd === 'shoot') {
  const still = cmd === 'stills', fps = still ? 8 : +rest.shift(), all = rest.length ? [...SHOTS, ...SCOUT].filter((s) => rest.some((r) => s.name === r || (r.endsWith('*') && s.name.startsWith(r.slice(0, -1))))) : SHOTS, dirOf = (s) => path.join(FRAMES, String(fps), s.name);
  const count = (s) => Math.round((s.at + s.len) * fps) - Math.round(s.at * fps), list = keep ? all.filter((s) => !fs.existsSync(dirOf(s)) || fs.readdirSync(dirOf(s)).length < count(s)) : all;
  console.log(`${list.length} shots, ${list.reduce((n, s) => n + (still ? 3 : count(s)), 0)} pictures; ${await simulator(true)}`); await play(true); let wall = 0.6; const began = Date.now();
  try {
    console.log(await st.luau(recorder('{}').split('local fleet = {}')[0] + '\nlocal p = game.Players:GetPlayers()[1] local f = Instance.new("Part") f.Name = "FilmFocus" f.Anchored, f.CanCollide, f.Transparency = true, false, 1 f.Parent = workspace p.ReplicationFocus = f for _, m in ipairs(workspace.Vehicles:GetChildren()) do m:Destroy() end return "the cast is ready"', 'Server'));
    console.log(await st.luau(fs.readFileSync(here('./film.luau'), 'utf8'), 'Client'));
    for (const name of [...new Set(list.map((s) => s.take).filter(Boolean))]) { // the takes, a piece at a time
      const b = fs.readFileSync(DIR + name + '.bin'), CH = 60000; await st.luau(`shared.Reel = buffer.create(${b.length}) return 1`, 'Client');
      for (let o = 0; o < b.length; o += CH) await st.luau(`local d = game:GetService("EncodingService"):Base64Decode(buffer.fromstring("${b.subarray(o, o + CH).toString('base64')}")) buffer.copy(shared.Reel, ${o}, d) return 1`, 'Client');
      console.log(`take ${name}: ${await st.luau(`return tostring(shared.Film.load("${name}", ${long(fs.readFileSync(DIR + name + '.json', 'utf8'))}, shared.Reel))`, 'Client')} events`);
    }
    let last = null;
    for (const shot of list) {
      if (paused()) { console.log('paused: Studio is needed'); break; }
      const spot = shot.focus || SPOT(shot); if (!last || Math.hypot(spot[0] - last[0], spot[1] - last[1]) > 120) { await st.luau(`workspace.FilmFocus.Position = Vector3.new(${spot[0]}, 30, ${spot[1]}) return 1`, 'Server'); await st.luau(`pcall(function() game.Players.LocalPlayer:RequestStreamAroundAsync(Vector3.new(${spot[0]}, 20, ${spot[1]}), 8) end) task.wait(${last ? 1.5 : 4}) return 1`, 'Client'); last = spot; }
      await st.luau(`return shared.Film.open(${long(JSON.stringify({ ...shot, fps, wall }))})`, 'Client');
      const n = count(shot), dir = dirOf(shot), want = [0.1, 0.5, 0.9].map((u) => Math.floor(n * u)); if (!still) { fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true }); }
      let t0 = Date.now(), tl = 0, tc = 0; const start = Date.now();
      for (let k = 0; k < n; k++) {
        if (!still && k % 4 === 0 && paused()) { fs.rmSync(dir, { recursive: true, force: true }); break; }
        const a = Date.now(); await st.luau(`return shared.Film.frame(${fps}, ${wall.toFixed(3)})`, 'Client'); tl += Date.now() - a; if (still && !want.includes(k)) continue;
        const b = Date.now(), r = await st.call('screen_capture', { capture_id: 'ScreenCapture_' + (100000 + k) }), img = (r.content || []).find((c) => c.type === 'image'); tc += Date.now() - b; if (!img) { console.log('no picture at', k, JSON.stringify(r).slice(0, 200)); continue; }
        const kind = /jpe?g/.test(img.mimeType || '') ? '.jpg' : '.png'; want.forEach((w, j) => { if (still && w === k) fs.writeFileSync(path.join(FRAMES, 'stills', `${shot.name}_${j}${kind}`), Buffer.from(img.data, 'base64')); }); if (!still) fs.writeFileSync(path.join(dir, String(k).padStart(4, '0') + kind), Buffer.from(img.data, 'base64'));
        const now = Date.now(); if (k) wall = wall * 0.7 + 0.3 * (now - t0) / 1000; t0 = now;
      }
      if (!still && !fs.existsSync(dir)) continue;
      console.log(`${shot.name}: ${still ? '3 stills' : n + ' frames'} in ${((Date.now() - start) / 1000).toFixed(0)} s (${((Date.now() - start) / n).toFixed(0)} ms a frame: ${(tl / n).toFixed(0)} to move, ${(tc / (still ? 3 : n)).toFixed(0)} to photograph)`);
    }
    console.log(await errors() || 'no script errors', `- ${((Date.now() - began) / 60000).toFixed(1)} minutes`);
  } finally { await play(false); console.log(await simulator(false)); }
}
st.close(); process.exit(0);
