// node find.mjs "query" ... : licensed sounds only, one line each
import { connect } from '../mcp.mjs';
const OK = process.env.MUSIC ? /^(APMOfficial|Monstercat.*|Roblox)$/i : /^(ProSoundEffects|Roblox|Roblox Resources)$/i; const st = await connect();
for (const q of process.argv.slice(2)) {
  const r = await st.call('search_asset', { query: q, assetType: 'Audio', scope: 'creator_store', maxResults: 20 });
  let rows = []; try { rows = JSON.parse((r.content || []).map((c) => c.text || '').join('\n')).results.filter((a) => OK.test(a.creatorName)); } catch (e) { console.log('ERR', String(e).slice(0, 100)); }
  console.log(`== ${q} (${rows.length})`);
  const seen = {};
  for (const a of rows) { const d = a.description || '', dur = d.match(/Duration: ([\d.:]+)/)?.[1] || '?', base = a.name.replace(/ \(SFX\)| \d+$/g, ''); seen[base] = (seen[base] || 0) + 1; if (seen[base] > 3) continue; console.log(`  ${a.assetId} ${a.name.replace(' (SFX)', '')} | ${dur} s | ${d.split('\n')[0].slice(0, 90)} | ${d.match(/Category: (.*)/)?.[1] || d.match(/Genre: (.*)/)?.[1] || ''}`); }
}
st.close(); process.exit(0);
