// Runs the Luau tests in Studio against the code in src/ (no sync needed).   node tools/test.mjs [Edit|Server]
import fs from 'node:fs'; import { connect } from './mcp.mjs';
const where = process.argv[2] || 'Edit', src = (f) => fs.readFileSync('src/ReplicatedStorage/TurboTides/' + f, 'utf8');
const quote = (t) => { let eq = '='; while (t.includes(`]${eq}]`)) eq += '='; return `[${eq}[\n${t}]${eq}]`; };
const code = fs.readFileSync('studio/tests/race_progress.luau', 'utf8').replace('__RACECONFIG__', () => quote(src('RaceConfig.luau'))).replace('__RACEPROGRESS__', () => quote(src('RaceProgress.luau')));
const studio = await connect(); const out = await studio.luau(code, where); console.log(out); studio.close(); process.exit(/ALL PASSED/.test(out) ? 0 : 1);
