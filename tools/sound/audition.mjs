// Listening without ears: plays library sounds quietly in a running playtest and records each as a wav.
// node audition.mjs <outDir> id[@start[@secs[@speed]]] ...   plays sounds quietly in a running playtest, records them, writes one wav per sound
import fs from 'node:fs'; import path from 'node:path'; import { execFileSync } from 'node:child_process';
import { connect } from '../mcp.mjs';
const [out, ...jobs] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const st = await connect(), sleep = (ms) => new Promise((r) => setTimeout(r, ms)), VOL = 0.06;
const list = jobs.map((j) => { const [id, start, secs, speed] = j.split('@'); return { id, start: Number(start || 0), secs: Number(secs || 0), speed: Number(speed || 1) }; });
// load them all first
const info = (await st.luau(`
local ids = { ${list.map((j) => `"${j.id}"`).join(', ')} }
shared.TTAud = shared.TTAud or {}
local SS = game:GetService("SoundService")
local dev = SS:FindFirstChild("TT_AudOut") or Instance.new("AudioDeviceOutput") dev.Name = "TT_AudOut" dev.Parent = SS
local out = {}
for _, id in ipairs(ids) do
	if not shared.TTAud[id] then
		local p = Instance.new("AudioPlayer") p.Asset = "rbxassetid://" .. id p.Volume = ${VOL} p.Parent = SS
		local w = Instance.new("Wire") w.SourceInstance = p w.TargetInstance = dev w.Parent = p
		shared.TTAud[id] = p
	end
end
local t0 = os.clock()
for _, id in ipairs(ids) do local p = shared.TTAud[id] while not p.IsReady and os.clock() - t0 < 20 do task.wait(0.1) end out[#out + 1] = id .. "=" .. (p.IsReady and ("%.2f"):format(p.TimeLength) or "not loaded") end
return table.concat(out, " ")`, 'Client')).split(' ').map((x) => x.split('='));
const len = Object.fromEntries(info); console.log(info.map((x) => x.join(': ')).join(', '));
// pack them into recordings of at most 28 s
let batch = [], used = 0; const batches = [];
for (const j of list) { if (!Number(len[j.id])) continue; const full = Number(len[j.id]) - j.start; j.play = Math.min(j.secs || full, full) / j.speed; j.play = Math.min(j.play, 27); if (used + j.play + 1.1 > 27 && batch.length) { batches.push(batch); batch = []; used = 0; } batch.push(j); used += j.play + 1.1; }
if (batch.length) batches.push(batch);
for (const b of batches) {
  await st.call('video_capture', { is_start: true, datamodel_type: 'Client' }); await sleep(300);
  // a short loud-ish click train would mark the start; instead each sound is found by the silence around it
  await st.luau(`
shared.TTMarks = {}
local t0 = os.clock()
task.spawn(function()
	for _, j in ipairs({ ${b.map((j) => `{ "${j.id}", ${j.start}, ${j.play}, ${j.speed} }`).join(', ')} }) do
		local p = shared.TTAud[j[1]]
		p.PlaybackSpeed = j[4] p.TimePosition = j[2] p.Looping = false p:Play() p.TimePosition = j[2]
		shared.TTMarks[#shared.TTMarks + 1] = ("%s %.3f"):format(j[1], os.clock() - t0)
		task.wait(j[3] + 0.1) p:Stop() task.wait(1)
	end
	shared.TTMarks.done = true
end) return "ok"`, 'Client');
  const total = b.reduce((n, j) => n + j.play + 1.15, 0); await sleep(total * 1000 + 600);
  const c = await st.call('video_capture', { is_start: false, datamodel_type: 'Client' });
  const file = (c.content || []).map((x) => x.text).join(' ').match(/"video"\s*:\s*"([^"]+)"/)?.[1]; if (!file) { console.log('no recording', JSON.stringify(c).slice(0, 200)); continue; }
  const wav = path.join(out, `_batch_${b[0].id}.wav`); execFileSync('ffmpeg', ['-loglevel', 'error', '-y', '-i', file, '-vn', '-ac', '1', '-ar', '22050', wav]);
  // cut the batch at its silences
  const buf = fs.readFileSync(wav), d = new Int16Array(buf.buffer.slice(buf.byteOffset + 44, buf.byteOffset + buf.length - ((buf.length - 44) % 2))); const SR = 22050, W = 441; const loud = []; for (let i = 0; i + W < d.length; i += W) { let s = 0; for (let k = 0; k < W; k++) s += Math.abs(d[i + k]); loud.push(s / W > 1.2); }
  const marks = (await st.luau('return table.concat(shared.TTMarks, "|")', 'Client')).split('|').map((m) => Number(m.split(' ')[1]));
  let first = loud.indexOf(true, 14); // skip the click at the very start
  if (first < 0) { console.log('silent recording', b.map((j) => j.id).join(' ')); continue; }
  // the sounds are apart by a second of silence: find them in order
  const segs = []; let on = -1, quiet = 0; loud.forEach((l, i) => { if (i < 14) return; if (l) { if (on < 0) on = i; quiet = 0; } else if (on >= 0 && ++quiet > 30) { segs.push([on, i - quiet]); on = -1; } }); if (on >= 0) segs.push([on, loud.length - 1]);
  if (segs.length !== b.length) console.log(`   ${segs.length} sounds heard, ${b.length} expected: placing by time`);
  const shift = first * 0.02 - marks[0];
  if (segs.length === b.length) segs.forEach((g, n) => { marks[n] = g[0] * 0.02 - shift + 0.02; });
  b.forEach((j, n) => { const a = Math.max(0, Math.round((marks[n] + shift - 0.02) * SR)), z = Math.min(d.length, a + Math.round((j.play + 0.1) * SR)), part = d.slice(a, z), h = Buffer.alloc(44); h.write('RIFF', 0); h.writeUInt32LE(36 + part.length * 2, 4); h.write('WAVEfmt ', 8); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22); h.writeUInt32LE(SR, 24); h.writeUInt32LE(SR * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(part.length * 2, 40); fs.writeFileSync(path.join(out, `${j.id}@${j.start}@${j.speed}.wav`), Buffer.concat([h, Buffer.from(part.buffer, part.byteOffset, part.length * 2)])); });
  console.log('recorded', b.map((j) => `${j.id} (${j.play.toFixed(1)} s)`).join(', '));
}
await st.luau('for id, p in pairs(shared.TTAud) do p:Destroy() end shared.TTAud = nil return "ok"', 'Client');
st.close(); process.exit(0);
