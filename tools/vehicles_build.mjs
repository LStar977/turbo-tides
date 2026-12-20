// Builds ServerStorage.VehicleTemplates in Studio: studio/vehicles.luau with the uploaded texture
// ids from tools/out/vehicle_textures.json.   node tools/vehicles_build.mjs
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import { execFileSync } from 'node:child_process';
const code = fs.readFileSync('studio/vehicles.luau', 'utf8').replace('__TEXTURES__', JSON.stringify(JSON.parse(fs.readFileSync('tools/out/vehicle_textures.json', 'utf8'))));
const f = path.join(os.tmpdir(), 'tt_vehicles_build.lua'); fs.writeFileSync(f, code);
console.log(execFileSync('node', ['tools/studio.mjs', 'luau', f], { encoding: 'utf8' }).trim());
