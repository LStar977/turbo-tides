// The computer racers alone on the track, driven by the server: prints their laps, slides, and where they
// left the road.   node tools/playtest/rivals.mjs [pace=1] [seconds=110] [Class,Class...]
// Studio must be in Play mode.
import fs from 'node:fs'; import { connect } from '../mcp.mjs';
const [pace = '1', seconds = '110', only = ''] = process.argv.slice(2), st = await connect();
const src = (f) => fs.readFileSync(new URL(`../../studio/tests/${f}.luau`, import.meta.url), 'utf8'), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const count = only ? only.split(',').length : 7;
console.log(await st.luau(src('rivals_spawn').replace('PACEVALUE', pace).replace('ONLYVALUE', only).replace('FLAIRVALUE', '-1'), 'Server'));
console.log(await st.luau(src('rivals_go').replace('COUNTVALUE', count), 'Server')); await sleep(Number(seconds) * 1000);
console.log(await st.luau(src('rivals_report').replace('STOPIT', 'true'), 'Server'));
await st.luau('for _, m in ipairs(workspace.Vehicles:GetChildren()) do if m:GetAttribute("Rival") then m:Destroy() end end return ""', 'Server'); st.close(); process.exit(0);
