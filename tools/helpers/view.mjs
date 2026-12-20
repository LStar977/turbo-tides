// node view.mjs name cx,cy,cz lx,ly,lz [name c l ...] : photographs in Edit mode
import fs from 'node:fs'; const ROOT = decodeURIComponent(new URL('../../', import.meta.url).pathname);
const { connect } = await import('file://' + ROOT.replaceAll(' ', '%20') + 'tools/mcp.mjs'); const st = await connect(), a = process.argv.slice(2);
for (let i = 0; i < a.length; i += 3) { const r = await st.call('screen_capture', { capture_id: 'ScreenCapture_' + Math.floor(1000 + Math.random() * 9e6), camera_position: a[i + 1].split(',').map(Number), look_at_position: a[i + 2].split(',').map(Number) }); for (const x of r.content || []) if (x.type === 'image') fs.writeFileSync('/private/tmp/claude-501/s/044939036836/scratchpad/t/' + a[i] + '.png', Buffer.from(x.data, 'base64')); console.log(a[i]); }
st.close(); process.exit(0);
