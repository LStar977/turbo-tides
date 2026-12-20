// Tests saving and loading against a pretend data store (Studio must be in Play mode).   node tools/playtest/profile.mjs
import fs from 'node:fs'; import { connect } from '../mcp.mjs';
const st = await connect(), read = (f) => fs.readFileSync(new URL(`../../${f}`, import.meta.url), 'utf8'), quote = (t) => { let eq = '='; while (t.includes(`]${eq}]`)) eq += '='; return `[${eq}[\n${t}]${eq}]`; };
console.log(await st.luau(read('studio/tests/profile.luau').replace('__PROFILE__', () => quote(read('src/ServerScriptService/Profile.luau'))), 'Server')); st.close(); process.exit(0);
