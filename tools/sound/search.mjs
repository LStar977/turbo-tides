// Searches Roblox's licensed sound library (Pro Sound Effects and others) and remembers what it finds.
//   node tools/sound/search.mjs "tire squeal (SFX)" ...
import { connect } from '../mcp.mjs';
import fs from 'node:fs';
const F = 'tools/out/sounds_found.json', found = fs.existsSync(F) ? JSON.parse(fs.readFileSync(F)) : {};
const OK = /^(ProSoundEffects|Roblox|Roblox Resources|APMOfficial|MonstercatOfficial|Monstercat)$/i;
const st = await connect();
for (const q of process.argv.slice(2)) {
  const r = await st.call('search_asset', { query: q, assetType: 'Audio', scope: 'creator_store', maxResults: 20 });
  const t = (r.content || []).map((c) => c.text || '').join('\n'); let rows = [];
  try { rows = JSON.parse(t).results.filter((a) => OK.test(a.creatorName)); } catch { console.log(q, 'ERR', t.slice(0, 200)); }
  for (const a of rows) found[a.assetId] = { name: a.name, by: a.creatorName, about: a.description };
  console.log(`== ${q} (${rows.length})\n` + rows.filter((a) => a.creatorName !== 'APMOfficial' || process.env.MUSIC).map((a) => `   ${a.assetId}  ${a.name.replace(' (SFX)', '')}${a.creatorName === 'ProSoundEffects' ? '' : '  <' + a.creatorName + '>'} :: ${(a.description || '').slice(0, 150)}`).join('\n'));
}
fs.writeFileSync(F, JSON.stringify(found, null, 1)); st.close(); process.exit(0);
