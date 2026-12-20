// node onbg.mjs in.png out.png : shows a see-through picture on blue-grey
import { readPNG, writePNG } from '../png.mjs';
const I = readPNG(process.argv[2]); for (let i = 0; i < I.w * I.h; i++) { const a = I.d[i * 4 + 3] / 255; for (let k = 0; k < 3; k++) I.d[i * 4 + k] = I.d[i * 4 + k] * a + [90, 120, 150][k] * (1 - a); I.d[i * 4 + 3] = 255; } writePNG(process.argv[3], I);
