// One connection to Roblox Studio's MCP server, for tools that make many calls in a row.
//   const studio = await connect(); await studio.luau(code, 'Edit'); studio.close();
import { pickStudio } from './pick_studio.mjs';
import { spawn } from 'node:child_process';
export async function connect() {
  const srv = spawn('/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP', [], { stdio: ['pipe', 'pipe', 'ignore'] });
  let buf = '', next = 1; const waiting = new Map();
  srv.stdout.on('data', (d) => { buf += d; for (let i; (i = buf.indexOf('\n')) >= 0;) { const l = buf.slice(0, i).trim(); buf = buf.slice(i + 1); if (!l) continue; try { const m = JSON.parse(l); if (m.id && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); } } catch { /* not JSON-RPC */ } } });
  const rpc = (method, params) => new Promise((res) => { const id = next++; waiting.set(id, res); srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n'); });
  await rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'claude-code-cli', version: '1.0' } });
  srv.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
  let id = null;
  for (let t = 0; t < 30 && !id; t++) {
    const r = await rpc('tools/call', { name: 'list_roblox_studios', arguments: {} });
    id = pickStudio(r.result?.content?.[0]?.text);
    if (!id) await new Promise((r) => setTimeout(r, 1000));
  }
  if (!id) { srv.kill(); throw new Error('Studio is not connected'); }
  const call = async (name, args = {}) => {
    const r = await rpc('tools/call', { name, arguments: { studio_id: id, ...args } });
    if (r.error) throw new Error(JSON.stringify(r.error));
    return r.result;
  };
  const luau = async (code, where = 'Edit') => {
    const r = await call('execute_luau', { code, datamodel_type: where }), t = (r.content || []).map((c) => c.text || '').join('\n');
    if (r.isError) throw new Error(t);
    return t;
  };
  // a buffer left in shared.TTBuf, in pieces: Studio cuts replies off at about 100,000 characters
  const fetchBuffer = async (len, where = 'Edit') => {
    const out = Buffer.alloc(len), CHUNK = 72000;
    for (let o = 0; o < len; o += CHUNK) {
      const n = Math.min(CHUNK, len - o);
      const got = Buffer.from(await luau(`
local part = buffer.create(${n})
buffer.copy(part, 0, shared.TTBuf, ${o}, ${n})
return buffer.tostring(game:GetService("EncodingService"):Base64Encode(part))`, where), 'base64');
      if (got.length !== n) throw new Error(`short piece at ${o}: ${got.length} of ${n}`);
      got.copy(out, o);
    }
    return out;
  };
  return { id, call, luau, fetchBuffer, close: () => srv.kill() };
}
