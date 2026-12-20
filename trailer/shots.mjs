// The Turbo Tides trailer: the takes to race, the shot list, and the titles. Everything sits on the music's
// beats: a bar is 1.875 s, and bar b starts at (b - 1) bars.
//   cars: 1 Riptide, 2 Breaker, 3 Swell, 4 Bubble, 5 BigWave, 6 DuneHopper, 7 Sandcastle, 8 Pinky
//   a shot: name, len (seconds in the film), take and from (the moment of the take it starts at), rate (1 = real
//   speed), sky, cam (see Cams in film.luau; a pair of numbers moves from one to the other), dof (soft background),
//   skies (the light changing), power (show the power-ups), warm (seconds of the take to run through first)
import fs from 'node:fs';
export const BAR = 1.875, HALF = BAR / 2, BEAT = BAR / 4, at = (bar, step = 0) => (bar - 1) * BAR + step * BAR / 16;
export const TAKES = {
  lap: { seconds: 70, spread: 0.9, level: 1.02 }, // a clean lap, everybody close together
  sand: { seconds: 70, spread: 0.8, level: 1.02, sand: [5, 6, 7, 8] }, // the off-roaders take the beach
  // 1 to 3 balloons at a time on the pier, shields and a jellyfish in the town, and a tidal wave on the last straight
  power: { seconds: 72, spread: 0.8, level: 1.02, power: true, gifts: [{ at: 9, who: 5, kind: 'balloon', count: 3 }, { at: 10.4, who: 7, kind: 'balloon', count: 3 }, { at: 13.2, who: 8, kind: 'balloon', count: 3 }, { at: 14.4, who: 6, kind: 'balloon', count: 2 }, { at: 41.6, who: 1, kind: 'shield' }, { at: 41.8, who: 3, kind: 'shield' }, { at: 42, who: 2, kind: 'shield' }, { at: 43, who: 5, kind: 'balloon', count: 3 }, { at: 43.6, who: 8, kind: 'balloon', count: 3 }, { at: 46.5, who: 1, kind: 'jelly' }, { at: 47.3, who: 2, kind: 'jelly' }, { at: 48.4, who: 3, kind: 'jelly' }, { at: 58.6, who: 7, kind: 'wave' }] },
};
const ride = (car, o) => ({ kind: 'ride', car, ...o }), post = (o) => ({ kind: 'post', ...o }), fly = (o) => ({ kind: 'fly', ...o }), drone = (o) => ({ kind: 'drone', ...o }), garage = (o) => ({ kind: 'garage', ...o });

export const SHOTS = [
  // ── bars 1-4: a quiet morning at the beach, the grid, the start lights
  { name: 'a_castle', len: BAR, take: 'lap', from: -9, cam: fly({ from: [-326.5, 8, 557.5], to: [-328.4, 7.1, 562], look: [-337.5, 7, 577], ease: false, fov: [50, 48], shake: 0.015 }), dof: [17, 10, 0.3] }, // (from the front: its other side has a red smear)
  { name: 'a_high', len: BAR, take: 'lap', from: -9, cam: fly({ from: [-410, 84, 780], to: [-188, 24, 552], look: [-285, 0, 565], look2: [-256, 5, 437], fov: [58, 50], shake: 0.02 }) },
  { name: 'b_grid', len: BAR, take: 'lap', from: -5, cam: post({ at: [1083.2, 1082.4], side: [17, -9], up: [2.4, 2], look: 1074, lookSide: [3, -2], lookUp: 3, fov: 46, ease: false, shake: 0.02 }) },
  { name: 'c_eye1', len: BEAT, take: 'lap', from: -3, cam: ride(1, { x: [-6.5, -5.6], y: 0.7, z: [-12.5, -11.5], ax: 0.5, ay: 0.4, az: -2, fov: 36, shake: 0.02 }) },
  { name: 'c_eye2', len: BEAT, take: 'lap', from: -3, cam: ride(3, { x: [6.4, 5.6], y: 2.6, z: [-10, -9.1], ax: 0, ay: 2.5, az: 0, fov: 38, shake: 0.02 }) },
  { name: 'c_eye3', len: BEAT, take: 'lap', from: -3, cam: ride(5, { x: [-9, -8], y: 1.2, z: [-14, -12.6], ax: 0, ay: 2, az: -2, fov: 40, shake: 0.02 }) },
  { name: 'c_hold', len: BEAT, take: 'lap', from: -1, cam: post({ at: [1064.6, 1065.2], side: [1, 0], up: [3.2, 2.7], look: 1085, lookUp: 7.5, fov: 56, ease: false, shake: 0.05 }) },
  // ── bars 5-12: the first drop, in the sun
  { name: 'd_launch', len: BAR, take: 'lap', from: 0.12, cam: post({ at: [5, 8], side: -2, up: 1.5, look: [1076, 1083], lookUp: 2.5, fov: 62, ease: false, shake: 0.1 }) },
  { name: 'e_nose', len: HALF, take: 'lap', from: 5.7, cam: ride(2, { x: [-9, -5], y: 2.1, z: [-18, -15], az: 6, ax: [4, 2], ay: 1, fov: 62, shake: 0.1 }) },
  { name: 'e_side', len: HALF, take: 'lap', from: 7.2, cam: post({ at: 114, side: -29, up: 3, car: 1, early: -0.06, fov: 52, shake: 0.05 }) },
  { name: 'f_pier', len: BAR, take: 'lap', from: 9.2, cam: drone({ cars: [1, 2, 3, 4, 8], y: [9, 40], z: [58, 64], az: [-26, -20], fov: 62, shake: 0.05 }) },
  { name: 'g_rail', len: HALF, take: 'lap', from: 11.75, cam: post({ at: 210, side: 29, up: 6, car: 3, early: 0.1, fov: 50, shake: 0.05 }) },
  { name: 'g_tunnel', len: HALF, take: 'lap', from: 20.24, cam: post({ at: 371, side: 16, up: 2.8, car: 2, early: 0.02, fov: 58, shake: 0.06 }) },
  { name: 'h_light', len: HALF, take: 'lap', from: 23.75, cam: post({ at: [427, 426], side: 21, up: [3.4, 3], car: 1, early: 0.1, fov: [50, 46], shake: 0.05 }) },
  { name: 'h_drift', len: HALF, take: 'lap', from: 24.1, cam: ride(2, { x: [15, 12.5], y: [2.2, 3.2], z: [0, 8], az: -2, ay: 1.2, fov: 60, shake: 0.08 }) },
  { name: 'i_jungle', len: HALF, take: 'lap', from: 36.2, cam: ride(6, { x: [4.5, 2.5], y: [2.2, 2.8], z: [11, 12.5], az: -16, ay: 2.4, fov: 64, shake: 0.1 }) },
  { name: 'i_town', len: HALF, take: 'lap', from: 45.1, cam: post({ at: 767, side: 20, up: 2.4, car: 2, early: 0.04, fov: 58, shake: 0.05 }) },
  { name: 'j_sand', len: HALF, take: 'sand', from: 30.1, cam: ride(6, { x: [-10, -7], y: [2, 2.6], z: [-13, -16], az: 5, ay: 1.2, fov: 58, shake: 0.1 }) },
  { name: 'k_jump', len: HALF, take: 'lap', from: 51.95, cam: post({ at: 884, side: 12, up: 1.6, car: 2, ay: 0.5, fov: 72, shake: 0.06 }) },
  { name: 'k_flip', len: HALF, take: 'lap', from: 52.36, rate: 0.72, cam: ride(3, { x: [-13, -11], y: [0, -1.5], z: [-8, -11], ay: 1.2, fov: 58, shake: 0.03 }) },
  { name: 'k_roll', len: HALF, take: 'lap', from: 54.22, rate: 0.72, cam: ride(5, { x: [-15, -13], y: [-4, -6], z: [-15, -18], ay: 1.5, fov: 60, shake: 0.03 }) },
  // ── bars 13-16: the garage, another ride every two beats
  ...[['Bubble', 'Signature', 0.55, -5, 4.4], ['Riptide', 'Signature', -0.6, 5, 2.6], ['Breaker', 'Signature', 0.75, -6, 3.2], ['Swell', 'Signature', -1.0, 4, 3], ['DuneHopper', 'Signature', 0.6, -4, 4.2], ['Sandcastle', 'Signature', -0.5, 5, 4.6], ['BigWave', 'Signature', 0.7, -6, 3.4], ['Bubble', 'Pink', -0.7, 4, 4.4]].map(([c, paint, yaw, x, up], i) => ({ name: 'm_' + (i + 1) + c.toLowerCase(), len: HALF, pre: 0.02, garage: { class: c, paint, yaw }, cam: garage({ x: [x, x * 0.72], up: [up, up - 0.4], back: c === 'BigWave' ? [24, 22] : c === 'Sandcastle' ? [21, 19] : c === 'Swell' || c === 'DuneHopper' ? [14.5, 13] : [18.5, 16.5], ay: c === 'BigWave' ? 3.6 : 2.2, fov: 50, shake: 0.02 }), dof: [20, 14, 0.35] })),
  // ── bars 17-18: the sun goes down behind the pier, and the lights come on
  { name: 'n_dusk', len: 2 * BAR, take: 'lap', from: 9.15, rate: 0.5, cam: fly({ from: [548, 12, 590], to: [652, 22, 592], look: [760, 12, 545], look2: [880, 20, 538], fov: [62, 56], shake: 0.03 }), skies: [{ at: 0.15, len: 1.5, to: 'Sunset' }, { at: 1.95, len: 1.5, to: 'Night' }] },
  // ── bars 19-26: the second drop, after dark, with power-ups (the moments come from the take: trailer/look.mjs)
  { name: 'p_bubbles', len: HALF, take: 'power', from: 5.03 - BEAT, power: true, warm: 4, sky: 'Night', cam: post({ at: [78.5, 77.5], side: [-7, -6], up: [2.6, 3.2], look: [71, 72], lookSide: [1, 2], lookUp: 3.8, fov: [66, 72], ease: false, shake: 0.08 }) },
  { name: 'p_soak1', len: HALF, take: 'power', from: 10.9 - BEAT, power: true, warm: 4, sky: 'Night', cam: ride(6, { x: [-8, -6.5], y: [3.2, 4], z: [-15, -17], az: 3, ay: 1.4, fov: 58, shake: 0.08 }), jolt: [BEAT] },
  { name: 'p_soak2', len: HALF, take: 'power', from: 13.6 - BEAT, power: true, warm: 4, sky: 'Night', cam: ride(4, { x: [9, 7], y: [3, 4], z: [-13, -16], az: 3, ay: 1.2, fov: 58, shake: 0.08 }), jolt: [BEAT] },
  { name: 'p_soak3', len: HALF, take: 'power', from: 43.45 - BEAT, power: true, warm: 4, sky: 'Night', cam: ride(7, { x: [10, 8], y: [3.4, 4.6], z: [-16, -19], az: 3, ay: 1.6, fov: 58, shake: 0.08 }), jolt: [BEAT] },
  { name: 'p_shield', len: BAR, take: 'power', from: 42.31 - BAR * 10 / 16, power: true, warm: 6, sky: 'Night', cam: ride(1, { x: [9, 6], y: [3, 4], z: [-16, -19], az: 3, ay: 1.4, fov: 58, shake: 0.06 }), jolt: [BAR * 10 / 16] },
  { name: 'p_jelly', len: BAR * 10 / 16, take: 'power', from: 48.75 - HALF, power: true, warm: 6, sky: 'Night', cam: ride(1, { x: [4, 2], y: [4.6, 5.2], z: [14, 15], az: -14, ay: 1.5, fov: 62, shake: 0.06 }), jolt: [HALF] },
  { name: 'q_rise', len: BAR * 6 / 16, take: 'power', from: 58.52, power: true, warm: 5, sky: 'Night', cam: post({ at: [994, 992], side: [10, 7], up: [8, 6], look: [960, 972], lookUp: [4, 8], fov: [56, 62], ease: false, shake: 0.14 }) },
  { name: 'q_wave', len: BAR, take: 'power', from: 58.98 - BEAT * 0.55, rate: 0.55, power: true, warm: 5, sky: 'Night', cam: ride(2, { x: [-11, -9], y: [2.6, 27], z: [-23, -31], ax: [3, 1], az: [8, 4], ay: [3.4, 2], fov: [62, 66], shake: 0.12 }), jolt: [BEAT, BAR * 10 / 16] },
  { name: 'r_neon', len: BAR, take: 'lap', from: 12.4, sky: 'Night', cam: ride(2, { x: [8, 5], y: [2.2, 2.8], z: [-19, -16], az: 6, ay: 1, fov: 60, shake: 0.1 }) },
  { name: 'r_boost', len: BAR, take: 'lap', from: 53.9, sky: 'Night', cam: ride(4, { x: [-4, 3], y: [3, 3.8], z: [17, 14], az: -16, ay: 2, fov: 66, shake: 0.12 }) },
  { name: 's_finish', len: BAR, take: 'lap', from: 63.15 - HALF, sky: 'Night', cheer: 30, confetti: [0.2, 0.6, HALF, HALF + 0.35], paper: 22, fireworks: [0.1, 0.5, 0.8, 1.1, 1.4], cam: post({ at: [1098, 1095], side: [-9, -5], up: [5, 9], look: [1070, 1078], lookUp: 9, fov: 64, ease: false, shake: 0.06 }) },
  // ── bars 27-29: the logo over the fireworks
  { name: 'z_logo', len: 2.4 * BAR + 1.9, take: 'lap', from: 64.9, sky: 'Night', cheer: 40, confetti: [0.02, 0.5, 1.2], fireworks: [0.02, 0.35, 0.7, 0.94, 1.3, 1.64, 1.9, 2.3, 2.7, 3.1, 3.6, 4.1, 4.6, 5.1], cam: post({ at: [1060, 1066], side: 0, up: [12, 14], look: [1090, 1096], lookUp: [22, 24], fov: [62, 56], ease: false, shake: 0.03 }) },
];
// places to look at before deciding (film.mjs stills x_...); not in the film
export const SCOUT = [
  ['x_beach1', { from: [-330, 10, 560], look: [-250, 8, 800] }], ['x_beach2', { from: [60, 11, 556], look: [170, 8, 800] }], ['x_deck', { from: [-560, 13, 560], look: [-645, 9, 625] }], ['x_high', { from: [-420, 96, 800], look: [-290, 0, 570] }], ['x_water', { from: [520, 60, 760], look: [760, 0, 560] }],
].map(([name, c]) => ({ name, at: 0, len: 0.4, take: 'lap', from: -9, cam: fly({ fov: 58, ...c }) })).concat([{ name: 'x_mouth', at: 0, len: HALF, take: 'lap', from: 20.35, cam: post({ at: 371, side: 12, up: 3, car: 2, fov: 58 }) }, { name: 'x_light', at: 0, len: HALF, take: 'lap', from: 23.6, cam: post({ at: 428, side: 26, up: 4, car: 2, fov: 60 }) }]);
let clock = 0; for (const s of SHOTS) { s.at = clock; clock += s.len; }
export const FILM = clock;

const t = (text, when, len, o = {}) => ({ text, at: when, len, y: 0.84, size: 118, color: 'white', tilt: -2, ...o });
export const TITLES = [
  t('A quiet day at the beach...', 0.75, 2.75, { size: 74, tilt: 0, plain: true }),
  t('GO!', at(5), 0.85, { y: 0.52, size: 260, color: 'sun' }),
  t('RACE THE COAST', at(6), BAR - 0.06), t('DRIFT!', at(9), BAR - 0.06, { size: 170, color: 'sun' }), t('HIT THE SAND', at(11), HALF - 0.03), t('DO TRICKS!', at(11, 8), 1.5 * BAR - 0.06, { size: 170, color: 'sun' }),
  t('PICK YOUR RIDE', at(13) + 0.02, 4 * BAR - 0.1, { y: 0.13, size: 96, color: 'sun', tilt: 0 }),
  ...[['BUBBLE', 'white'], ['RIPTIDE', 'teal'], ['BREAKER', 'white'], ['SWELL', 'sun'], ['DUNE HOPPER', 'coral'], ['SANDCASTLE', 'sun'], ['BIG WAVE', 'teal'], ['ANY COLOR', 'pink']].map(([n, color], i) => t(n, at(13, i * 8), HALF - 0.03, { color, size: 130, y: 0.86 })),
  t('SUNSET', at(17) + 0.5, BAR - 0.6, { color: 'coral' }), t('NIGHT', at(18) + 0.5, BAR - 0.6, { color: 'teal' }),
  t('POWER-UPS!', at(19), BAR - 0.06, { size: 170, color: 'violet' }), t('RACE YOUR FRIENDS', at(24), 2 * BAR - 0.06, { size: 128, color: 'teal' }),
];
export const FLASHES = [[5, 0.8], [9, 0.55], [13, 0.6], [19, 0.85], [23, 0.4], [27, 0.95]].map(([b, punch]) => ({ at: at(b), punch }));
const shot = (n) => SHOTS.find((s) => s.name === n);
export const LINES = ['e_nose', 'i_jungle', 'r_boost'].map((n) => ({ at: shot(n).at, len: shot(n).len })); // speed lines
export const JOLTS = [{ at: at(5), punch: 14 }, { at: at(27), punch: 10 }];
export const LIGHTS = { at: at(4) - 0.35, beeps: [at(4), at(4, 4), at(5)], end: at(5) + 0.55, x: 0.87 };
export const WIPES = [at(17)]; // the game's wave transition
export const DIM = [{ at: at(27), len: 9 }];
export const BRAND = { at: at(27), y: 0.47, width: 0.56 };

// where the map has to be loaded for a shot: the middle of the pack, or what the camera looks at
const packs = {};
export function SPOT(s) {
  if (s.garage) return [-640, 622];
  if (s.cam.kind === 'fly') return [(s.cam.from[0] + s.cam.look[0]) / 2, (s.cam.from[2] + s.cam.look[2]) / 2];
  const p = packs[s.take] ||= { meta: JSON.parse(fs.readFileSync(new URL(`./takes/${s.take}.json`, import.meta.url), 'utf8')), d: fs.readFileSync(new URL(`./takes/${s.take}.bin`, import.meta.url)) };
  const f = Math.max(0, Math.min(p.meta.frames - 1, Math.round((s.from + s.len * (s.rate || 1) / 2) * p.meta.rate))), o = (f * p.meta.cars + (s.cam.car || 1) - 1) * 44; return [p.d.readFloatLE(o), p.d.readFloatLE(o + 8)];
}
