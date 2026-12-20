// playtest helper, several steps in one go:  node pt.mjs start | stop | sync | s:'server luau' | c:'client luau' | e:'edit luau' | shot:name | wait:ms | log | errors | f:file.lua(@Client|@Server)
import fs from 'node:fs'; import { execFileSync } from 'node:child_process';
const ROOT = decodeURIComponent(new URL('../../', import.meta.url).pathname), T = '/private/tmp/claude-501/s/044939036836/scratchpad/';
const { connect } = await import('file://' + ROOT.replaceAll(' ', '%20') + 'tools/mcp.mjs');
let st = await connect(); const sleep = (ms) => new Promise((r) => setTimeout(r, ms)); let bad = 0;
const log = async () => ((await st.call('get_console_output', {})).content || []).map((c) => c.text).join('\n').split('\n').filter((l) => l.trim());
for (const step of process.argv.slice(2)) {
  const i = step.indexOf(':'), k = i < 0 ? step : step.slice(0, i), v = i < 0 ? '' : step.slice(i + 1);
  try {
    if (k === 'start') { await st.call('start_stop_play', { is_start: true }); for (let t = 0; t < 40; t++) { try { if ((await st.luau('local p = game.Players.LocalPlayer return tostring(p and p.Character ~= nil and workspace:FindFirstChild("Vehicles") ~= nil)', 'Client')) === 'true') break; } catch {} await sleep(500); } await st.luau('local S = game:GetService("SoundService") local t0 = os.clock() while not S:FindFirstChild("TT_Sound") and os.clock() - t0 < 10 do task.wait(0.1) end local m = S:FindFirstChild("TT_Sound") and S.TT_Sound:FindFirstChild("Master") if m then m.Volume = 0.08 end return 1', 'Client'); console.log('playing'); }
    else if (k === 'stop') { await st.call('start_stop_play', { is_start: false }); for (let t = 0; t < 30; t++) { const s = (await st.call('get_studio_state', {})).content?.[0]?.text || ''; if (/Mode: Edit/.test(s)) break; await sleep(400); } await sleep(700); console.log('stopped'); }
    else if (k === 'sync') console.log(execFileSync('node', [ROOT + 'tools/sync.mjs'], { encoding: 'utf8' }).slice(0, 18));
    else if (k === 's') console.log(await st.luau(v, 'Server')); else if (k === 'c') console.log(await st.luau(v, 'Client')); else if (k === 'e') console.log(await st.luau(v, 'Edit'));
    else if (k === 'f') { const [f, w = 'Edit'] = v.split('@'); console.log(await st.luau(fs.readFileSync(f.startsWith('/') ? f : T + f, 'utf8'), w)); }
    else if (k === 'shot') { const r = await st.call('screen_capture', { capture_id: 'ScreenCapture_' + Math.floor(1000 + Math.random() * 9e6) }); for (const x of r.content || []) if (x.type === 'image') fs.writeFileSync(T + 't/' + v + '.png', Buffer.from(x.data, 'base64')); console.log('shot ' + v); }
    else if (k === 'click') { const r = await st.call('user_mouse_input', { datamodel_type: 'Client', actions: [{ action: 'moveTo', instance_path: 'LocalPlayer.PlayerGui.' + v }, { action: 'wait', wait_time_ms: 150 }, { action: 'mouseButtonClick', mouse_button: 'left' }] }); console.log('click ' + v + ': ' + (r.content || []).map((c) => c.text).join(' ').slice(0, 160)); }
    else if (k === 'wait') await sleep(+v); else if (k === 'log') console.log((await log()).slice(-(+v || 12)).join('\n'));
    else if (k === 'errors') console.log((await log()).filter((l) => /error|attempt|not a valid|stack begin|infinite|missing|failed|:\d+:/i.test(l) && !/StudioAccess/.test(l)).slice(-14).join('\n') || 'no script errors'); else console.log('?', k);
  } catch (e) { console.log(`[${k}] ${String(e.message || e).slice(0, 900)}`); bad = 1; }
}
st.close(); process.exit(bad);
