// Pushes the game's Luau code from src/ into the open Studio place:   node tools/sync.mjs
// The folder tree under src/ mirrors the place (src/ReplicatedStorage/TurboTides/X.luau becomes
// game.ReplicatedStorage.TurboTides.X), with missing folders created on the way.
//   *.server.luau -> Script      *.client.luau -> LocalScript      *.luau -> ModuleScript
// Everything goes in one call; scripts that already exist get their code replaced.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = (p) => fileURLToPath(new URL(p, import.meta.url));
const SRC = here('../src/');
const files = [];
(function walk(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p);
    else if (e.name.endsWith('.luau')) files.push(p);
  }
})(SRC);

const longString = (text) => {
  let eq = '=';
  while (text.includes(`]${eq}]`)) eq += '=';
  return `[${eq}[\n${text}]${eq}]`;
};
const lua = [`local function ensure(path)
	local node = game:GetService(path[1])
	for i = 2, #path do
		local child = node:FindFirstChild(path[i])
		if not child then child = Instance.new("Folder"); child.Name = path[i]; child.Parent = node end
		node = child
	end
	return node
end
local done = {}
local function put(path, name, className, source)
	local parent = ensure(path)
	local s = parent:FindFirstChild(name)
	if s and s.ClassName ~= className then s:Destroy(); s = nil end
	if not s then s = Instance.new(className); s.Name = name; s.Parent = parent end
	s.Source = source
	table.insert(done, s:GetFullName() .. " (" .. className .. ")")
end`];
for (const f of files.sort()) {
  const rel = path.relative(SRC, f).split(path.sep), base = rel.pop();
  const [name, kind] = base.endsWith('.server.luau') ? [base.slice(0, -12), 'Script'] : base.endsWith('.client.luau') ? [base.slice(0, -12), 'LocalScript'] : [base.slice(0, -5), 'ModuleScript'];
  lua.push(`put({${rel.map((s) => JSON.stringify(s)).join(', ')}}, ${JSON.stringify(name)}, "${kind}", ${longString(fs.readFileSync(f, 'utf8'))})`);
}
lua.push('return "synced " .. #done .. " scripts: " .. table.concat(done, ", ")');
const tmp = path.join(os.tmpdir(), `tt-sync-${Date.now()}.lua`);
fs.writeFileSync(tmp, lua.join('\n'));
process.stdout.write(execFileSync('node', [here('./studio.mjs'), 'luau', tmp], { encoding: 'utf8' }));
