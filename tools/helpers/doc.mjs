// node doc.mjs <url-or-class> [query] : reads a Roblox engine doc page through Studio's http_get
import { connect } from '../mcp.mjs';
const st = await connect(); const [p, q, lines] = process.argv.slice(2);
const url = p.startsWith('http') ? p : `https://create.roblox.com/docs/reference/engine/${p.includes('/') ? p : 'classes/' + p}.md`;
const r = await st.call('http_get', { url, ...(q ? { query: q, context_lines: +(lines || 6) } : {}) });
console.log((r.content || []).map((c) => c.text).join('\n')); st.close(); process.exit(0);
