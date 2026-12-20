// A small command-line client for Roblox Studio's MCP server, for sessions that don't have its
// tools loaded. Studio must be open with "Enable Studio as MCP server" on.
//   node tools/studio.mjs tools                    list the tools
//   node tools/studio.mjs schema <tool>            show a tool's arguments
//   node tools/studio.mjs call <tool> '<json>'     call it; text is printed, images are saved as PNG
//   node tools/studio.mjs luau <file.lua>          run a Luau file in Studio's edit session
// studio_id and datamodel_type ('Edit') are filled in when left out.
import { pickStudio } from './pick_studio.mjs';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const SERVER = '/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP';
const [cmd, name, arg] = process.argv.slice(2);

const srv = spawn(SERVER, [], { stdio: ['pipe', 'pipe', 'pipe'] });
let buf = '', next = 1;
const waiting = new Map();
srv.stdout.on('data', (d) => {
  buf += d;
  for (let i; (i = buf.indexOf('\n')) >= 0;) {
    const line = buf.slice(0, i).trim();
    buf = buf.slice(i + 1);
    if (!line) continue;
    try { const m = JSON.parse(line); if (m.id && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); } } catch { /* not JSON-RPC */ }
  }
});
srv.stderr.on('data', (d) => { if (process.env.STUDIO_DEBUG) process.stderr.write(d); });
const rpc = (method, params) => new Promise((res) => { const id = next++; waiting.set(id, res); srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n'); });
const done = (code = 0) => { srv.kill(); process.exit(code); };
setTimeout(() => { console.error('timed out after 180 s'); done(1); }, 180000);

await rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'claude-code-cli', version: '1.0' } });
srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
const tools = (await rpc('tools/list', {})).result?.tools || [];

if (cmd === 'tools') {
  for (const t of tools) console.log(`${t.name}: ${(t.description || '').split('\n')[0].slice(0, 160)}`);
  done();
}
if (cmd === 'schema') {
  const t = tools.find((x) => x.name === name);
  console.log(t ? JSON.stringify({ description: t.description, input: t.inputSchema }, null, 1) : `no tool ${name}`);
  done(t ? 0 : 1);
}
// the server links up with Studio a moment after it starts: wait (up to 30 s) until Studio is listed.
// Calls that leave out studio_id go to the first Studio listed (its id changes when a place reloads).
let studioId = null;
for (let t = 0; t < 30; t++) {
  const s = await rpc('tools/call', { name: 'list_roblox_studios', arguments: {} });
  const text = s.result?.content?.[0]?.text || '';
  studioId = pickStudio(text);
  if (studioId) break;
  if (t === 29) { console.error('Studio never connected:', text); done(1); }
  await new Promise((r) => setTimeout(r, 1000));
}
let toolName = name, args = arg ? JSON.parse(arg) : {};
if (cmd === 'luau') { toolName = 'execute_luau'; args = { code: fs.readFileSync(name, 'utf8'), ...(arg ? JSON.parse(arg) : {}) }; }
if (cmd !== 'call' && cmd !== 'luau') { console.error('usage: tools | schema <tool> | call <tool> <json> | luau <file> [json]'); done(2); }

const schema = tools.find((t) => t.name === toolName)?.inputSchema?.properties || {};
if ('studio_id' in schema && !args.studio_id) args.studio_id = studioId;
if ('datamodel_type' in schema && !args.datamodel_type) args.datamodel_type = 'Edit';
const r = await rpc('tools/call', { name: toolName, arguments: args });
if (r.error) { console.log('ERROR', JSON.stringify(r.error)); done(1); }
let n = 0;
for (const c of r.result?.content || []) {
  if (c.type === 'text') console.log(c.text);
  else if (c.type === 'image') {
    const file = path.join(os.tmpdir(), `studio-${Date.now()}-${n++}.png`);
    fs.writeFileSync(file, Buffer.from(c.data, 'base64'));
    console.log(`[image saved: ${file}]`);
  } else console.log(JSON.stringify(c).slice(0, 500));
}
done(r.result?.isError ? 1 : 0);
