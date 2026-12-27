// Tofte sentrum: bygger 3D-verdenen fra OpenStreetMap-data og Kartverkets høydemodell.
// Koordinater: x = øst (m), z = sør (m), y = opp. Origo = krysset Vestre/Østre Strandvei x Skoledalen.
import * as THREE from 'three';
import { RAW } from './data.js';

export const NAMES = ['Barlindveien', 'Smerlingveien', 'Skjæraveien', 'Måkeveien', 'Myrveien', 'Klokkeveien', 'Ringveien',
  'Lindeveien', 'Hageveien', 'Vidsynveien', 'Skoledalen', 'Kyststien', 'Vestre Strandvei', 'Østre Strandvei'];
export const BOUNDS = { x0: -396, x1: 456, z0: -396, z1: 296 };
export const POIS = [
  { n: 'Uno-X', x: 6, z: -20, dy: 9 }, { n: 'Vinmonopolet', x: 103, z: -28, dy: 11 },
  { n: 'Tofte legesenter', x: -44, z: 54, dy: 11 }, { n: 'Hurum folkebibliotek', x: -30, z: 42, dy: 15 },
  { n: 'Extra · Posten', x: 318, z: -212, dy: 12 }, { n: 'Coop Byggmix', x: 306, z: -192, dy: 16 },
  { n: 'Kiwi', x: 276, z: -158, dy: 12 }, { n: 'Boots apotek', x: 251, z: -114, dy: 11 },
  { n: 'Tofte skole', x: -150, z: -54, dy: 14 }, { n: 'Doktorgården barnehage', x: -312, z: 50, dy: 10 },
  { n: 'Apotekerstranda', x: -255, z: 160, dy: 9 }, { n: 'Saltkraftverket', x: 443, z: -314, dy: 20 }
];

const DEM = { x0: -420, y0: -320, st: 20, nx: 46, ny: 38 };
export const G = 3, FX0 = -420, FZ0 = -420, FW = 900, FD = 740;
const FNX = FW / G + 1, FNZ = Math.floor(FD / G) + 1;
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const sstep = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const lerp = (a, b, t) => a + (b - a) * t;

export function rng(a) { return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
function hash2(x, y) { let h = Math.imul(x, 374761393) + Math.imul(y, 668265263) | 0; h = Math.imul(h ^ h >>> 13, 1274126177); return ((h ^ h >>> 16) >>> 0) / 4294967296; }
function vnoise(x, y) { const ix = Math.floor(x), iy = Math.floor(y), fx = x - ix, fy = y - iy; const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy); return lerp(lerp(hash2(ix, iy), hash2(ix + 1, iy), u), lerp(hash2(ix, iy + 1), hash2(ix + 1, iy + 1), u), v); }

export class Grid {
  constructor(c) { this.c = c; this.m = new Map(); }
  add(x0, z0, x1, z1, o) {
    const c = this.c, a = Math.floor(Math.min(x0, x1) / c), b = Math.floor(Math.max(x0, x1) / c), d = Math.floor(Math.min(z0, z1) / c), e = Math.floor(Math.max(z0, z1) / c);
    for (let i = a; i <= b; i++) for (let j = d; j <= e; j++) { const k = (i + 2048) * 4096 + j + 2048; let l = this.m.get(k); if (!l) this.m.set(k, l = []); l.push(o); }
  }
  each(x, z, r, fn) {
    const c = this.c, a = Math.floor((x - r) / c), b = Math.floor((x + r) / c), d = Math.floor((z - r) / c), e = Math.floor((z + r) / c);
    for (let i = a; i <= b; i++) for (let j = d; j <= e; j++) { const l = this.m.get((i + 2048) * 4096 + j + 2048); if (l) for (let k = 0; k < l.length; k++) fn(l[k]); }
  }
}

// ---------- tolk rådata ----------
const W = { buildings: [], roads: [], areas: [], decks: [], coast: [], busStops: [], crossings: [] };
export { W };
const ROADW = { P: 7, U: 6, R: 5, S: 3.6, F: 2, C: 2.6, T: 1.6, X: 1.8 };

function parse() {
  const S = { B: [], R: [], A: [], W: [], N: [], H: [], K: [] }; let sec = null;
  for (const line of RAW.trim().split('\n')) { if (line[0] === '#') { sec = line[1]; continue; } S[sec].push(line); }
  const dec = (n, u) => { const p = []; let x = n[0], y = n[1]; p.push([x * u, -y * u]); for (let i = 2; i < n.length; i += 2) { x += n[i]; y += n[i + 1]; p.push([x * u, -y * u]); } return p; };
  for (const l of S.B) {
    const t = l.split(' '), m = /^([a-zA-Z])(\d*)$/.exec(t[0]), n = t.slice(1).map(Number);
    const type = m[1].toLowerCase(), lv = m[2] ? +m[2] : 0; let pts;
    if (m[1] === type) { // rektangel: senter, lengde, bredde, vinkel
      const cx = n[0] / 4, cz = -n[1] / 4, hl = n[2] / 20, hw = n[3] / 20, a = n[4] * Math.PI / 180;
      const ux = Math.cos(a), uz = -Math.sin(a), vx = -uz, vz = ux;
      pts = [[1, 1], [-1, 1], [-1, -1], [1, -1]].map(s => [cx + s[0] * hl * ux + s[1] * hw * vx, cz + s[0] * hl * uz + s[1] * hw * vz]);
    } else pts = dec(n, 0.5);
    W.buildings.push({ type, lv, pts });
  }
  for (const l of S.R) {
    const t = l.split(' '), m = /^([A-Z])(\d*)([a-z]*)$/.exec(t[0]); const pts = dec(t.slice(1).map(Number), 0.5);
    let w = ROADW[m[1]]; if (m[3].includes('d')) w = 3; if (m[3].includes('a')) w = 5;
    W.roads.push({ cls: m[1], name: m[2] !== '' ? NAMES[+m[2]] : null, fl: m[3], pts, w });
  }
  for (const l of S.A) { const t = l.split(' '); W.areas.push({ closed: t[0][0] === 'A', kind: t[0][1], pts: dec(t.slice(1).map(Number), 0.5) }); }
  for (const l of S.W) { const n = l.split(' ').slice(1).map(Number); const p = []; let x = n[0], y = n[1]; p.push([x * .5, y * .5]); for (let i = 2; i < n.length; i += 2) { x += n[i]; y += n[i + 1]; p.push([x * .5, y * .5]); } W.coast.push(p); }
  for (const l of S.N) { const t = l.split(' '); (t[0] === 'Nb' ? W.busStops : W.crossings).push([t[1] / 2, -t[2] / 2]); }
  const dem = new Float32Array(DEM.nx * DEM.ny);
  S.H.forEach((l, iy) => { let v = 0; l.split(' ').forEach((s, ix) => { v = ix ? v + +s : +s; dem[iy * DEM.nx + ix] = v * 0.25; }); });
  const cls = [];
  S.K.forEach(l => { const re = /(\d+)([A-Z])/g; let m; while ((m = re.exec(l))) for (let i = 0; i < +m[1]; i++) cls.push(m[2]); });
  W.dem = dem; W.cls = cls;
}

function demAt(x, y) {
  const fx = clamp((x - DEM.x0) / DEM.st, 0, DEM.nx - 1.001), fy = clamp((y - DEM.y0) / DEM.st, 0, DEM.ny - 1.001);
  const ix = fx | 0, iy = fy | 0, tx = fx - ix, ty = fy - iy, i = iy * DEM.nx + ix, d = W.dem;
  return (d[i] * (1 - tx) + d[i + 1] * tx) * (1 - ty) + (d[i + DEM.nx] * (1 - tx) + d[i + DEM.nx + 1] * tx) * ty;
}
export function clsAt(x, z) { const ix = clamp(Math.round((x - DEM.x0) / DEM.st), 0, DEM.nx - 1), iy = clamp(Math.round((-z - DEM.y0) / DEM.st), 0, DEM.ny - 1); return W.cls[iy * DEM.nx + ix]; }

// ---------- kystlinje: fortegnsavstand (land til venstre for linjeretningen i OSM) ----------
function prepCoast() {
  let ch = W.coast.map(p => p.slice()), merged = true;
  while (merged) {
    merged = false;
    outer: for (let i = 0; i < ch.length; i++) for (let j = 0; j < ch.length; j++) {
      if (i === j) continue; const a = ch[i], b = ch[j], e = a[a.length - 1], s = b[0];
      if (Math.hypot(e[0] - s[0], e[1] - s[1]) < 0.3) { ch[i] = a.concat(b.slice(1)); ch.splice(j, 1); merged = true; break outer; }
    }
  }
  W.chains = ch.map(p => {
    const n = p.length - 1, nx = new Float32Array(n), ny = new Float32Array(n);
    for (let i = 0; i < n; i++) { const dx = p[i + 1][0] - p[i][0], dy = p[i + 1][1] - p[i][1], L = Math.hypot(dx, dy) || 1; nx[i] = -dy / L; ny[i] = dx / L; }
    const closed = Math.hypot(p[0][0] - p[n][0], p[0][1] - p[n][1]) < 0.3;
    return { p, n, nx, ny, closed };
  });
}
function coastSD(px, py) { // >0 land, <0 sjø
  let best = 1e18, land = true;
  for (const c of W.chains) {
    const p = c.p;
    for (let i = 0; i < c.n; i++) {
      const ax = p[i][0], ay = p[i][1], dx = p[i + 1][0] - ax, dy = p[i + 1][1] - ay, L2 = dx * dx + dy * dy || 1e-9;
      let t = ((px - ax) * dx + (py - ay) * dy) / L2; t = t < 0 ? 0 : t > 1 ? 1 : t;
      const qx = ax + dx * t - px, qy = ay + dy * t - py, d2 = qx * qx + qy * qy;
      if (d2 < best) {
        best = d2;
        if (t > 0 && t < 1) land = dx * (py - ay) - dy * (px - ax) > 0;
        else {
          const vi = t === 0 ? i : i + 1; let sx = 0, sy = 0;
          const i0 = vi - 1 < 0 ? (c.closed ? c.n - 1 : -1) : vi - 1, i1 = vi >= c.n ? (c.closed ? 0 : -1) : vi;
          if (i0 >= 0) { sx += c.nx[i0]; sy += c.ny[i0]; } if (i1 >= 0) { sx += c.nx[i1]; sy += c.ny[i1]; }
          land = (px - p[vi][0]) * sx + (py - p[vi][1]) * sy > 0;
        }
      }
    }
  }
  const d = Math.sqrt(best); return land ? d : -d;
}

// ---------- høydefelt ----------
let HF;
export function H(x, z) {
  const fx = clamp((x - FX0) / G, 0, FNX - 1.001), fz = clamp((z - FZ0) / G, 0, FNZ - 1.001);
  const ix = fx | 0, iz = fz | 0, tx = fx - ix, tz = fz - iz, i = iz * FNX + ix;
  return (HF[i] * (1 - tx) + HF[i + 1] * tx) * (1 - tz) + (HF[i + FNX] * (1 - tx) + HF[i + FNX + 1] * tx) * tz;
}
export function pip(pts, x, z) { let c = false; for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) { const a = pts[i], b = pts[j]; if ((a[1] > z) !== (b[1] > z) && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) c = !c; } return c; }
export function groundY(x, z) {
  let h = H(x, z);
  for (const d of W.decks) if (x > d.x0 && x < d.x1 && z > d.z0 && z < d.z1 && d.y > h && pip(d.pts, x, z)) h = d.y;
  return h;
}
function resample(pts, step) { const o = [pts[0].slice()]; for (let i = 1; i < pts.length; i++) { const a = pts[i - 1], b = pts[i], n = Math.max(1, Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / step)); for (let k = 1; k <= n; k++) o.push([a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n]); } return o; }

function buildHeights() {
  HF = new Float32Array(FNX * FNZ);
  for (let iz = 0; iz < FNZ; iz++) for (let ix = 0; ix < FNX; ix++) {
    const x = FX0 + ix * G, z = FZ0 + iz * G; let h = demAt(x, -z);
    if (h < 12) {
      const sd = coastSD(x, -z);
      if (sd < 0) h = Math.max(-6, Math.min(h, -0.3 + sd * 0.13)); else h = Math.max(h, 0.45 + Math.min(sd, 8) * 0.1);
    }
    HF[iz * FNX + ix] = h;
  }
  // jevn ut terrenget under kjørbare veier
  const wB = new Float32Array(FNX * FNZ), hB = new Float32Array(FNX * FNZ);
  for (const r of W.roads) {
    r.s = resample(r.pts, 3);
    if (!'PURS'.includes(r.cls)) continue;
    let sh = r.s.map(p => Math.max(0.6, H(p[0], p[1])));
    for (let k = 0; k < 3; k++) sh = sh.map((v, i) => i === 0 || i === sh.length - 1 ? v : (sh[i - 1] + 2 * v + sh[i + 1]) / 4);
    const hw = r.w / 2, R = hw + 7;
    for (let i = 0; i < r.s.length - 1; i++) {
      const a = r.s[i], b = r.s[i + 1], dx = b[0] - a[0], dz = b[1] - a[1], L2 = dx * dx + dz * dz || 1e-9;
      const x0 = Math.max(0, Math.floor((Math.min(a[0], b[0]) - R - FX0) / G)), x1 = Math.min(FNX - 1, Math.ceil((Math.max(a[0], b[0]) + R - FX0) / G));
      const z0 = Math.max(0, Math.floor((Math.min(a[1], b[1]) - R - FZ0) / G)), z1 = Math.min(FNZ - 1, Math.ceil((Math.max(a[1], b[1]) + R - FZ0) / G));
      for (let iz = z0; iz <= z1; iz++) for (let ix = x0; ix <= x1; ix++) {
        const px = FX0 + ix * G, pz = FZ0 + iz * G; let t = ((px - a[0]) * dx + (pz - a[1]) * dz) / L2; t = clamp(t, 0, 1);
        const d = Math.hypot(a[0] + dx * t - px, a[1] + dz * t - pz); if (d >= R) continue;
        const w = 1 - sstep(hw + 1.5, R, d), k = iz * FNX + ix;
        if (w > wB[k]) { wB[k] = w; hB[k] = lerp(sh[i], sh[i + 1], t); }
      }
    }
  }
  for (let k = 0; k < HF.length; k++) if (wB[k] > 0) HF[k] = lerp(HF[k], hB[k], wB[k]);
  W.HF = HF; W.FNX = FNX; W.FNZ = FNZ;
}

// ---------- teksturer ----------
function canvas(w, h) { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; }
function tex(c, rep) { const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; if (rep) t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8; return t; }
const mx = (x, S) => (x - FX0) * S, mz = (z, S) => (z - FZ0) * S;
function poly(ctx, pts, sx, sz, close) { ctx.beginPath(); pts.forEach((p, i) => { const x = (p[0] - FX0) * sx, y = (p[1] - FZ0) * sz; i ? ctx.lineTo(x, y) : ctx.moveTo(x, y); }); if (close) ctx.closePath(); }

function groundTexture() {
  const N = 1024, base = canvas(N, N), bx = base.getContext('2d'), img = bx.createImageData(N, N), d = img.data;
  const CC = { T: [84, 108, 60], A: [112, 122, 70], S: [50, 72, 44], I: [122, 119, 112], N: [84, 108, 60], H: [96, 110, 66] };
  for (let py = 0; py < N; py++) for (let px = 0; px < N; px++) {
    const x = FX0 + (px + .5) / N * FW, z = FZ0 + (py + .5) / N * FD, h = H(x, z);
    const sl = Math.hypot(H(x + 2, z) - H(x - 2, z), H(x, z + 2) - H(x, z - 2)) / 4;
    const n = vnoise(x * .11, z * .11) * .6 + vnoise(x * .9, z * .9) * .4; let r, g, b;
    if (h < 0) { const t = clamp(-h / 3.5, 0, 1); r = lerp(188, 34, t); g = lerp(176, 66, t); b = lerp(140, 78, t); }
    else {
      const fx = clamp((x - DEM.x0) / 20, 0, DEM.nx - 1.001), fy = clamp((-z - DEM.y0) / 20, 0, DEM.ny - 1.001), ix = fx | 0, iy = fy | 0, tx = fx - ix, ty = fy - iy;
      const c00 = CC[W.cls[iy * DEM.nx + ix]], c10 = CC[W.cls[iy * DEM.nx + ix + 1]], c01 = CC[W.cls[(iy + 1) * DEM.nx + ix]], c11 = CC[W.cls[(iy + 1) * DEM.nx + ix + 1]];
      r = lerp(lerp(c00[0], c10[0], tx), lerp(c01[0], c11[0], tx), ty); g = lerp(lerp(c00[1], c10[1], tx), lerp(c01[1], c11[1], tx), ty); b = lerp(lerp(c00[2], c10[2], tx), lerp(c01[2], c11[2], tx), ty);
      const rock = Math.max(sstep(.5, .85, sl + n * .15), 1 - sstep(.5, 1.5, h + n * .5));
      r = lerp(r, 146, rock); g = lerp(g, 128, rock); b = lerp(b, 118, rock);
      const dry = sstep(.45, .8, vnoise(x * .035 + 7, z * .035 + 3)) * (1 - rock) * .45; r = lerp(r, 132, dry); g = lerp(g, 126, dry); b = lerp(b, 74, dry);
      const k = .74 + .5 * n; r *= k; g *= k; b *= k;
    }
    const i = (py * N + px) * 4; d[i] = r; d[i + 1] = g; d[i + 2] = b; d[i + 3] = 255;
  }
  bx.putImageData(img, 0, 0);
  const M = 2048, c = canvas(M, M), ctx = c.getContext('2d'); ctx.imageSmoothingQuality = 'high'; ctx.drawImage(base, 0, 0, M, M);
  const sx = M / FW, sz = M / FD;
  const fill = (k, col, a) => { ctx.globalAlpha = a; ctx.fillStyle = col; for (const ar of W.areas) if (ar.closed && ar.kind === k) { poly(ctx, ar.pts, sx, sz, true); ctx.fill(); } };
  fill('n', '#7d7a74', .5); fill('s', '#74736f', .55); fill('k', '#4b4c50', .95); fill('b', '#d8c497', .92); fill('o', '#8f8780', .9);
  fill('i', '#4f8f4c', .95); fill('g', '#c8b185', .9); fill('f', '#bfae8c', .85);
  ctx.globalAlpha = .8; ctx.strokeStyle = '#f3f3ee'; ctx.lineWidth = 1.2; for (const ar of W.areas) if (ar.kind === 'i') { poly(ctx, ar.pts, sx, sz, true); ctx.stroke(); }
  ctx.globalAlpha = .95; ctx.strokeStyle = '#4b4c50'; ctx.lineCap = 'butt'; ctx.lineJoin = 'round'; for (const r of W.roads) if (r.fl.includes('a')) { ctx.lineWidth = 16.5 * sx; poly(ctx, r.pts, sx, sz, false); ctx.stroke(); }
  ctx.globalAlpha = .7; ctx.strokeStyle = '#e8e8e2'; ctx.lineWidth = 1; for (const r of W.roads) if (r.fl.includes('a')) for (let i = 0; i < r.s.length; i++) { const a = r.s[Math.max(0, i - 1)], b = r.s[Math.min(r.s.length - 1, i + 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, nx = -(b[1] - a[1]) / l, nz = (b[0] - a[0]) / l, p = r.s[i]; for (const sd of [-1, 1]) { ctx.beginPath(); ctx.moveTo(mx(p[0] + nx * sd * 2.9, sx), mz(p[1] + nz * sd * 2.9, sz)); ctx.lineTo(mx(p[0] + nx * sd * 7.9, sx), mz(p[1] + nz * sd * 7.9, sz)); ctx.stroke(); } }
  // grusskuldre under stier og gårdsveier så de glir inn i terrenget
  ctx.globalAlpha = .35; ctx.strokeStyle = '#6d675c'; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  for (const r of W.roads) { ctx.lineWidth = (r.w + 1.6) * sx; poly(ctx, r.pts, sx, sz, false); ctx.stroke(); }
  ctx.globalAlpha = 1;
  return c;
}

function mapCanvas(S) { // 2D-kart for radar og oversiktskart
  const c = canvas(Math.round(FW * S), Math.round(FD * S)), ctx = c.getContext('2d');
  const b = canvas(FNX, FNZ), bc = b.getContext('2d'), img = bc.createImageData(FNX, FNZ), d = img.data;
  for (let iz = 0; iz < FNZ; iz++) for (let ix = 0; ix < FNX; ix++) {
    const k = iz * FNX + ix, h = HF[k], i = k * 4;
    if (h < 0) { const t = clamp(-h / 5, 0, 1); d[i] = lerp(44, 20, t); d[i + 1] = lerp(92, 52, t); d[i + 2] = lerp(120, 82, t); }
    else {
      const hx = HF[Math.min(k + 1, HF.length - 1)] - HF[Math.max(k - 1, 0)], hz = HF[Math.min(k + FNX, HF.length - 1)] - HF[Math.max(k - FNX, 0)];
      const sh = clamp(.82 + (hx - hz) * .07, .45, 1.2), f = clsAt(FX0 + ix * G, FZ0 + iz * G) === 'S' ? .8 : 1;
      d[i] = 52 * sh * f; d[i + 1] = 70 * sh * f; d[i + 2] = 50 * sh * f;
    }
    d[i + 3] = 255;
  }
  bc.putImageData(img, 0, 0); ctx.imageSmoothingQuality = 'high'; ctx.drawImage(b, 0, 0, c.width, c.height);
  const fill = (k, col) => { ctx.fillStyle = col; for (const ar of W.areas) if (ar.closed && ar.kind === k) { poly(ctx, ar.pts, S, S, true); ctx.fill(); } };
  fill('n', 'rgba(110,108,104,.45)'); fill('b', '#b9a87d'); fill('k', '#4c5058'); fill('i', '#3f7a45');
  ctx.fillStyle = '#8a7a5c'; for (const dk of W.decks) { poly(ctx, dk.pts, S, S, true); ctx.fill(); }
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  const order = ['T', 'X', 'F', 'C', 'S', 'R', 'U', 'P'];
  for (const pass of [0, 1]) for (const cl of order) for (const r of W.roads) {
    if (r.cls !== cl) continue; const path = 'TXFC'.includes(cl);
    if (pass === 0) { if (path) continue; ctx.strokeStyle = '#1c2026'; ctx.lineWidth = (r.w + 2.2) * S; }
    else { ctx.strokeStyle = path ? 'rgba(190,180,150,.75)' : cl === 'P' ? '#f1f3f6' : cl === 'S' ? '#8d949e' : '#c3c9d1'; ctx.lineWidth = (path ? 1.1 : r.w) * S; }
    poly(ctx, r.pts, S, S, false); ctx.stroke();
  }
  for (const bl of W.buildings) { ctx.fillStyle = 'rciosak'.includes(bl.type) ? '#8b97a8' : '#5d6672'; poly(ctx, bl.pts, S, S, true); ctx.fill(); }
  return c;
}

function wallAtlas() { // 4 rader à 3 m: 0 kledning, 1 husvindu, 2 butikkfront, 3 industri
  const T = 256, c = canvas(T, T * 4), x = c.getContext('2d'); const R = rng(7);
  const row = (r, fn) => { x.save(); x.translate(0, (3 - r) * T); x.beginPath(); x.rect(0, 0, T, T); x.clip(); fn(); x.restore(); };
  const clad = (step, vert) => { x.fillStyle = '#e9e9e6'; x.fillRect(0, 0, T, T); for (let i = 0; i < T; i += step) { x.fillStyle = `rgba(0,0,0,${.10 + R() * .08})`; vert ? x.fillRect(i, 0, 1.5, T) : x.fillRect(0, i, T, 1.5); x.fillStyle = 'rgba(255,255,255,.25)'; vert ? x.fillRect(i + 2, 0, 1, T) : x.fillRect(0, i + 2, T, 1); } for (let i = 0; i < 500; i++) { x.fillStyle = `rgba(0,0,0,${R() * .05})`; x.fillRect(R() * T, R() * T, 2 + R() * 6, 1); } };
  const glass = (gx, gy, gw, gh) => { const g = x.createLinearGradient(0, gy, 0, gy + gh); g.addColorStop(0, '#2c3f55'); g.addColorStop(.55, '#51697f'); g.addColorStop(1, '#1e2a38'); x.fillStyle = g; x.fillRect(gx, gy, gw, gh); x.fillStyle = 'rgba(255,255,255,.13)'; x.beginPath(); x.moveTo(gx, gy + gh); x.lineTo(gx + gw * .45, gy); x.lineTo(gx + gw * .7, gy); x.lineTo(gx + gw * .25, gy + gh); x.fill(); };
  row(0, () => clad(14, false));
  row(1, () => { clad(14, false); x.fillStyle = '#f6f6f2'; x.fillRect(76, 62, 104, 122); glass(84, 70, 88, 106); x.fillStyle = '#f6f6f2'; x.fillRect(125, 70, 6, 106); x.fillRect(84, 112, 88, 5); x.fillStyle = 'rgba(0,0,0,.22)'; x.fillRect(76, 184, 104, 4); });
  row(2, () => { x.fillStyle = '#dcdcd8'; x.fillRect(0, 0, T, T); x.fillStyle = '#c9c9c4'; x.fillRect(0, 0, T, 58); x.fillStyle = '#2a2d31'; x.fillRect(0, 58, T, 170); glass(8, 66, 116, 154); glass(132, 66, 116, 154); x.fillStyle = '#8c8c88'; x.fillRect(0, 228, T, 28); });
  row(3, () => { clad(10, true); x.fillStyle = '#3a4046'; x.fillRect(40, 40, 176, 44); glass(44, 44, 168, 36); x.fillStyle = 'rgba(0,0,0,.12)'; x.fillRect(0, 200, T, 56); });
  const t = tex(c, false); t.wrapS = THREE.RepeatWrapping; return t;
}
function noiseTex(n, lo, hi, seed, lines) {
  const c = canvas(n, n), x = c.getContext('2d'), img = x.createImageData(n, n), R = rng(seed);
  for (let i = 0; i < n * n; i++) { const v = lo + (hi - lo) * R(); img.data[i * 4] = img.data[i * 4 + 1] = img.data[i * 4 + 2] = v; img.data[i * 4 + 3] = 255; }
  x.putImageData(img, 0, 0);
  if (lines) { for (let y = 0; y < n; y += lines) { x.fillStyle = 'rgba(0,0,0,.3)'; x.fillRect(0, y, n, 2); x.fillStyle = 'rgba(255,255,255,.12)'; x.fillRect(0, y + 2, n, 1); } }
  return tex(c, true);
}

// ---------- geometribygger ----------
class GB {
  constructor() { this.p = []; this.c = []; this.u = []; }
  tri(a, b, c, col, ua, ub, uc) { this.p.push(a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2]); for (let i = 0; i < 3; i++) this.c.push(col.r, col.g, col.b); ua ? this.u.push(ua[0], ua[1], ub[0], ub[1], uc[0], uc[1]) : this.u.push(0, 0, 0, 0, 0, 0); }
  quad(a, b, c, d, col, ua, ub, uc, ud) { this.tri(a, b, c, col, ua, ub, uc); this.tri(a, c, d, col, ua, uc, ud); }
  mesh(mat) { const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(this.p, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(this.c, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(this.u, 2)); g.computeVertexNormals(); return new THREE.Mesh(g, mat); }
}
const C = h => new THREE.Color(h);

function obb(pts) {
  let best = null;
  for (let i = 0; i < pts.length; i++) {
    const a = pts[i], b = pts[(i + 1) % pts.length]; let ux = b[0] - a[0], uz = b[1] - a[1]; const L = Math.hypot(ux, uz); if (L < .5) continue; ux /= L; uz /= L;
    let u0 = 1e9, u1 = -1e9, v0 = 1e9, v1 = -1e9;
    for (const p of pts) { const u = p[0] * ux + p[1] * uz, v = -p[0] * uz + p[1] * ux; if (u < u0) u0 = u; if (u > u1) u1 = u; if (v < v0) v0 = v; if (v > v1) v1 = v; }
    const area = (u1 - u0) * (v1 - v0);
    if (!best || area < best.area) { const cu = (u0 + u1) / 2, cv = (v0 + v1) / 2; best = { area, ux, uz, hl: (u1 - u0) / 2, hw: (v1 - v0) / 2, cx: cu * ux - cv * uz, cz: cu * uz + cv * ux }; }
  }
  if (best.hw > best.hl) { const t = best.hl; best.hl = best.hw; best.hw = t; const ux = best.ux; best.ux = -best.uz; best.uz = ux; }
  return best;
}
function polyArea(pts) { let a = 0; for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) a += pts[j][0] * pts[i][1] - pts[i][0] * pts[j][1]; return Math.abs(a) / 2; }

const HOUSE = ['#f1eee4', '#f1eee4', '#ece7d8', '#8c2f26', '#7f2a22', '#d6b35c', '#c9a24e', '#7d8c96', '#5f6f7a', '#4b3b31', '#b8b7ae', '#3c3a38', '#6f8064', '#a9b7bf', '#d9d2c0'];
const ROOF = ['#34363a', '#2b2c2f', '#3f4145', '#6d3a2f', '#59342b', '#484038'];

function buildBuildings(scene) {
  const walls = new GB(), roofs = new GB(), R = rng(42);
  W.segGrid = new Grid(16); W.bGrid = new Grid(24);
  W.buildings.forEach((b, bi) => {
    const pts = b.pts, n = pts.length; let lo = 1e9, hi = -1e9, cx = 0, cz = 0;
    for (const p of pts) { const h = H(p[0], p[1]); if (h < lo) lo = h; if (h > hi) hi = h; cx += p[0] / n; cz += p[1] / n; }
    const area = polyArea(pts), o = obb(pts), floor = lo + (hi - lo) * .7 + .2;
    b.cx = cx; b.cz = cz;
    if (Math.hypot(cx - 6.5, cz + 17.5) < 8) b.type = 'canopy';
    let lv = b.lv || 1, fh = 2.8, row = 1, gable = 0, wc, rc, plain = false;
    switch (b.type) {
      case 'h': case 't': lv = b.lv || (area > 70 ? 2 : 1); fh = 2.7; gable = .72; wc = HOUSE[R() * HOUSE.length | 0]; rc = ROOF[R() * ROOF.length | 0]; break;
      case 'g': lv = 1; fh = 2.5; gable = .5; plain = true; wc = HOUSE[R() * HOUSE.length | 0]; rc = ROOF[R() * 3 | 0]; break;
      case 'a': lv = b.lv || 3; fh = 2.9; wc = ['#e6e1d6', '#d9d3c6', '#c9b99f'][R() * 3 | 0]; rc = '#4b4e52'; break;
      case 'r': lv = b.lv || 1; fh = 4.2; row = 2; wc = ['#e3e2dd', '#d5d0c4', '#cfd3d6'][R() * 3 | 0]; rc = '#55585c'; break;
      case 'i': lv = area > 1500 ? 3 : 2; fh = 4.6; row = 3; wc = ['#aab3ba', '#b9b6ad', '#8e9aa3'][R() * 3 | 0]; rc = '#5b5e62'; break;
      case 'k': lv = area < 15 ? 3 : 2; fh = 3; gable = area < 15 ? 2.2 : 1.25; wc = '#f3f1ea'; rc = '#2e3033'; break;
      case 's': lv = b.lv || 2; fh = 3.3; wc = ['#c9a36b', '#b8774f', '#d8cbb0'][R() * 3 | 0]; rc = '#4d4f53'; break;
      case 'canopy': lv = 1; fh = 5; break;
      default: lv = b.lv || 2; fh = 3.3; wc = ['#dedbd2', '#c4c9cc', '#bfae94'][R() * 3 | 0]; rc = '#505357';
    }
    const top = floor + lv * fh; b.top = top; b.floor = floor;
    W.bGrid.add(Math.min(...pts.map(p => p[0])), Math.min(...pts.map(p => p[1])), Math.max(...pts.map(p => p[0])), Math.max(...pts.map(p => p[1])), b);
    if (b.type === 'canopy') { // Uno-X: tak på søyler
      const col = C('#f4f4f2'), red = C('#c8201d'), tri = THREE.ShapeUtils.triangulateShape(pts.map(p => new THREE.Vector2(p[0], p[1])), []);
      for (const y of [top, top - .5]) for (const t of tri) roofs.tri([pts[t[0]][0], y, pts[t[0]][1]], [pts[t[1]][0], y, pts[t[1]][1]], [pts[t[2]][0], y, pts[t[2]][1]], col);
      for (let i = 0; i < n; i++) { const a = pts[i], c2 = pts[(i + 1) % n]; roofs.quad([a[0], top - .5, a[1]], [c2[0], top - .5, c2[1]], [c2[0], top, c2[1]], [a[0], top, a[1]], red); }
      b.posts = pts.map(p => [lerp(p[0], cx, .22), lerp(p[1], cz, .22)]); b.open = true;
      for (const p of b.posts) { const s = .18; for (const [dx, dz] of [[1, 0], [0, 1], [-1, 0], [0, -1]]) { const ax = p[0] + (dx - dz) * s, az = p[1] + (dz + dx) * s, bx2 = p[0] + (dx + dz) * s, bz2 = p[1] + (dz - dx) * s; walls.quad([ax, lo - .3, az], [bx2, lo - .3, bz2], [bx2, top - .5, bz2], [ax, top - .5, az], C('#d9d9d6'), [.1, .05], [.12, .05], [.12, .2], [.1, .2]); } W.segGrid.add(p[0] - .3, p[1] - .3, p[0] + .3, p[1] + .3, { c: 1, x: p[0], z: p[1], r: .3 }); }
      return;
    }
    const wcol = C(wc), rcol = C(rc), found = C('#77756f');
    for (let i = 0; i < n; i++) {
      const a = pts[i], c2 = pts[(i + 1) % n], L = Math.hypot(c2[0] - a[0], c2[1] - a[1]); if (L < .05) continue;
      W.segGrid.add(a[0], a[1], c2[0], c2[1], { x1: a[0], z1: a[1], x2: c2[0], z2: c2[1], top });
      walls.quad([a[0], lo - .6, a[1]], [c2[0], lo - .6, c2[1]], [c2[0], floor, c2[1]], [a[0], floor, a[1]], found, [0, .02], [L / 3, .02], [L / 3, .06], [0, .06]);
      const nU = Math.max(1, Math.round(L / 3)), win = !plain && L > 2.4;
      for (let k = 0; k < lv; k++) {
        const y0 = floor + k * fh, y1 = y0 + fh, r = win ? (row === 2 && k > 0 ? 1 : row) : 0, v0 = r / 4 + .004, v1 = (r + 1) / 4 - .004;
        walls.quad([a[0], y0, a[1]], [c2[0], y0, c2[1]], [c2[0], y1, c2[1]], [a[0], y1, a[1]], wcol, [0, v0], [nU, v0], [nU, v1], [0, v1]);
      }
    }
    const useGable = gable > 0 && area / o.area > .6;
    if (useGable) {
      const { cx: ox, cz: oz, ux, uz, hl, hw } = o, vx = -uz, vz = ux, e = .35, rh = hw * gable, yd = top - e * gable;
      const P = (s, t, y) => [ox + s * ux + t * vx, y, oz + s * uz + t * vz];
      const A = P(hl + e, hw + e, yd), B = P(-hl - e, hw + e, yd), Cc = P(-hl - e, -hw - e, yd), D = P(hl + e, -hw - e, yd), R1 = P(hl + e, 0, top + rh), R2 = P(-hl - e, 0, top + rh);
      const sl = Math.hypot(hw + e, rh + e * gable) / .9, ul = (2 * hl) / 1.4;
      roofs.quad(A, B, R2, R1, rcol, [0, 0], [ul, 0], [ul, sl], [0, sl]); roofs.quad(Cc, D, R1, R2, rcol, [0, 0], [ul, 0], [ul, sl], [0, sl]);
      for (const s of [hl, -hl]) walls.tri(P(s, hw, top), P(s, -hw, top), P(s, 0, top + rh), wcol, [0, .03], [1, .03], [.5, .2]);
      // tett hull mellom vegg og tak der grunnflaten ikke er et rent rektangel
      if (area / o.area < .97) { const c4 = [P(hl, hw, top), P(-hl, hw, top), P(-hl, -hw, top), P(hl, -hw, top)]; roofs.quad(c4[0], c4[1], c4[2], c4[3], C('#d8d6cf')); }
      b.top = top + rh;
    } else {
      const tri = THREE.ShapeUtils.triangulateShape(pts.map(p => new THREE.Vector2(p[0], p[1])), []);
      for (const t of tri) roofs.tri([pts[t[0]][0], top, pts[t[0]][1]], [pts[t[1]][0], top, pts[t[1]][1]], [pts[t[2]][0], top, pts[t[2]][1]], rcol, [pts[t[0]][0] / 2, pts[t[0]][1] / 2], [pts[t[1]][0] / 2, pts[t[1]][1] / 2], [pts[t[2]][0] / 2, pts[t[2]][1] / 2]);
      for (let i = 0; i < n; i++) { const a = pts[i], c2 = pts[(i + 1) % n]; walls.quad([a[0], top, a[1]], [c2[0], top, c2[1]], [c2[0], top + .35, c2[1]], [a[0], top + .35, a[1]], C('#3c3e42'), [0, .01], [1, .01], [1, .03], [0, .03]); }
      b.top = top + .35;
    }
  });
  const wm = walls.mesh(new THREE.MeshLambertMaterial({ map: wallAtlas(), vertexColors: true, side: THREE.DoubleSide }));
  const rm = roofs.mesh(new THREE.MeshLambertMaterial({ map: noiseTex(64, 170, 255, 3, 16), vertexColors: true, side: THREE.DoubleSide }));
  wm.castShadow = wm.receiveShadow = rm.castShadow = rm.receiveShadow = true; scene.add(wm, rm);
}
export function inBuilding(x, z) { let hit = null; W.bGrid.each(x, z, 0, b => { if (!hit && !b.open && pip(b.pts, x, z)) hit = b; }); return hit; }

// skyv en sirkel ut av vegger, stolper og trær. Returnerer antall treff og legger normalen i out.nx/nz
export function pushOut(o, r) {
  let hits = 0; o.nx = 0; o.nz = 0;
  const f = s => {
    let qx, qz;
    if (s.c) { qx = s.x; qz = s.z; } else { const dx = s.x2 - s.x1, dz = s.z2 - s.z1; let t = ((o.x - s.x1) * dx + (o.z - s.z1) * dz) / (dx * dx + dz * dz || 1e-9); t = t < 0 ? 0 : t > 1 ? 1 : t; qx = s.x1 + dx * t; qz = s.z1 + dz * t; }
    const ex = o.x - qx, ez = o.z - qz, d = Math.hypot(ex, ez), rr = r + (s.c ? s.r : 0);
    if (d < rr && d > 1e-5) { const k = (rr - d) / d; o.x += ex * k; o.z += ez * k; o.nx += ex / d; o.nz += ez / d; hits++; }
  };
  W.segGrid.each(o.x, o.z, r + .5, f);
  if (hits > 1) { const L = Math.hypot(o.nx, o.nz) || 1; o.nx /= L; o.nz /= L; }
  return hits;
}

// ---------- veier ----------
function buildRoads(scene) {
  const g = new GB(), mk = new GB(); W.roadGrid = new Grid(24);
  const COL = { P: C('#48494c'), U: C('#4a4b4e'), R: C('#4e4f52'), S: C('#545558'), F: C('#8a8a86'), C: C('#5e5a56'), T: C('#9a8968'), X: C('#9c9c98') };
  const gravel = C('#8b8270'), white = C('#e9e9e4'), yellow = C('#e2b73a');
  const LIFT = { P: .13, U: .125, R: .12, S: .1, F: .09, C: .095, T: .07, X: .1 };
  for (const r of W.roads) {
    const s = r.s, hw = r.w / 2, col = (r.fl.includes('g') || r.fl.includes('d')) ? gravel : COL[r.cls], lift = LIFT[r.cls];
    const L = [], Rr = [], Cn = []; r.len = 0;
    for (let i = 0; i < s.length; i++) {
      const a = s[Math.max(0, i - 1)], b = s[Math.min(s.length - 1, i + 1)]; let dx = b[0] - a[0], dz = b[1] - a[1]; const l = Math.hypot(dx, dz) || 1; dx /= l; dz /= l;
      const nx = -dz, nz = dx, p = s[i], pt = (o) => { const x = p[0] + nx * o, z = p[1] + nz * o; return [x, H(x, z) + lift, z]; };
      L.push(pt(hw)); Rr.push(pt(-hw)); Cn.push(pt(0));
      if (i < s.length - 1) { W.roadGrid.add(p[0], p[1], s[i + 1][0], s[i + 1][1], { r, i }); r.len += Math.hypot(s[i + 1][0] - p[0], s[i + 1][1] - p[1]); }
    }
    const uv = p => [p[0] / 4, p[2] / 4];
    for (let i = 0; i < s.length - 1; i++) {
      g.quad(L[i], Cn[i], Cn[i + 1], L[i + 1], col, uv(L[i]), uv(Cn[i]), uv(Cn[i + 1]), uv(L[i + 1]));
      g.quad(Cn[i], Rr[i], Rr[i + 1], Cn[i + 1], col, uv(Cn[i]), uv(Rr[i]), uv(Rr[i + 1]), uv(Cn[i + 1]));
    }
    const strip = (off, w, c, dash) => {
      for (let i = 0; i < s.length - 1; i++) {
        if (dash && (i % 4) !== 0) continue;
        const q = (k, o) => { const a = L[k], b = Rr[k], t = .5 - o / r.w; return [lerp(a[0], b[0], t), lerp(a[1], b[1], t) + .03, lerp(a[2], b[2], t)]; };
        mk.quad(q(i, off + w), q(i, off - w), q(i + 1, off - w), q(i + 1, off + w), c);
      }
    };
    if (r.cls === 'P') { strip(0, .07, yellow, true); strip(hw - .3, .06, white, false); strip(-hw + .3, .06, white, false); }
    if (r.fl.includes('z')) { // gangfelt
      for (let i = 0; i < s.length - 1; i++) {
        const a = s[i], b = s[i + 1]; let dx = b[0] - a[0], dz = b[1] - a[1]; const l = Math.hypot(dx, dz) || 1; dx /= l; dz /= l;
        for (let t = .4; t < l; t += 1) { const x = a[0] + dx * t, z = a[1] + dz * t; zebraBar(mk, x, z, white); }
      }
    }
  }
  for (const n of W.crossings) { if (W.roads.some(r => r.fl.includes('z') && r.s.some(p => Math.hypot(p[0] - n[0], p[1] - n[1]) < 3))) continue; const nr = nearestRoad(n[0], n[1], 6, true); if (!nr) continue; const l = Math.hypot(nr.dx, nr.dz) || 1, px = -nr.dz / l, pz = nr.dx / l; for (let t = -nr.road.w / 2 + .5; t < nr.road.w / 2; t += 1) zebraBar(mk, nr.x + px * t, nr.z + pz * t, white); }
  const rm = g.mesh(new THREE.MeshLambertMaterial({ map: noiseTex(128, 175, 255, 11), vertexColors: true, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -6 }));
  const mm = mk.mesh(new THREE.MeshLambertMaterial({ vertexColors: true, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -12, side: THREE.DoubleSide }));
  rm.receiveShadow = mm.receiveShadow = true; rm.material.side = THREE.DoubleSide; scene.add(rm, mm);
}
function zebraBar(mk, x, z, col) { // én stripe, lagt langs kjøreretningen til veien under
  let best = null, bd = 9; W.roadGrid.each(x, z, 5, o => { if (!'PURS'.includes(o.r.cls)) return; const a = o.r.s[o.i], b = o.r.s[o.i + 1], dx = b[0] - a[0], dz = b[1] - a[1]; const t = clamp(((x - a[0]) * dx + (z - a[1]) * dz) / (dx * dx + dz * dz || 1e-9), 0, 1), d = Math.hypot(a[0] + dx * t - x, a[1] + dz * t - z); if (d < o.r.w / 2 && d < bd) { bd = d; best = [dx, dz]; } });
  if (!best) return; const l = Math.hypot(best[0], best[1]) || 1, dx = best[0] / l, dz = best[1] / l, q = (u, v) => { const px = x + dx * u - dz * v, pz = z + dz * u + dx * v; return [px, H(px, pz) + .18, pz]; };
  mk.quad(q(-1.5, .25), q(1.5, .25), q(1.5, -.25), q(-1.5, -.25), col);
}
export function nearestRoad(x, z, maxR, drivable) {
  let best = null, bd = maxR;
  W.roadGrid.each(x, z, maxR, o => {
    if (drivable && !'PURS'.includes(o.r.cls)) return;
    const a = o.r.s[o.i], b = o.r.s[o.i + 1], dx = b[0] - a[0], dz = b[1] - a[1]; let t = ((x - a[0]) * dx + (z - a[1]) * dz) / (dx * dx + dz * dz || 1e-9); t = clamp(t, 0, 1);
    const qx = a[0] + dx * t, qz = a[1] + dz * t, d = Math.hypot(qx - x, qz - z);
    if (d < bd) { bd = d; best = { road: o.r, d, x: qx, z: qz, dx, dz }; }
  });
  return best;
}

// ---------- veigraf for trafikk, politi og fotgjengere ----------
function buildGraph() {
  const key = p => Math.round(p[0] * 2) + ',' + Math.round(p[1] * 2), cnt = new Map();
  for (const r of W.roads) r.pts.forEach((p, i) => { const k = key(p); cnt.set(k, (cnt.get(k) || 0) + (i === 0 || i === r.pts.length - 1 ? 2 : 1)); });
  const nodes = new Map(), edges = [];
  const node = p => { const k = key(p); let n = nodes.get(k); if (!n) nodes.set(k, n = { x: p[0], z: p[1], e: [], id: nodes.size }); return n; };
  for (const r of W.roads) {
    let start = 0;
    for (let i = 1; i < r.pts.length; i++) {
      if (i === r.pts.length - 1 || cnt.get(key(r.pts[i])) >= 2) {
        const pts = r.pts.slice(start, i + 1), cum = [0]; for (let k = 1; k < pts.length; k++) cum.push(cum[k - 1] + Math.hypot(pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]));
        const e = { a: node(pts[0]), b: node(pts[pts.length - 1]), pts, cum, len: cum[cum.length - 1], road: r, drive: 'PUR'.includes(r.cls), walk: 'FCTRPUX'.includes(r.cls) };
        if (e.len > .5) { edges.push(e); e.a.e.push(e); e.b.e.push(e); } start = i;
      }
    }
  }
  W.nodes = [...nodes.values()]; W.edges = edges;
  W.driveEdges = edges.filter(e => e.drive); W.walkEdges = edges.filter(e => e.walk && e.len > 6);
  W.driveNodes = W.nodes.filter(n => n.e.some(e => e.drive));
}
// punkt på en kant: s meter fra start i kjøreretningen dir (+1 = a→b)
export function edgePoint(e, dir, s, out) {
  let u = clamp(dir > 0 ? s : e.len - s, 0, e.len), i = 1; while (i < e.cum.length - 1 && e.cum[i] < u) i++;
  const a = e.pts[i - 1], b = e.pts[i], t = (u - e.cum[i - 1]) / ((e.cum[i] - e.cum[i - 1]) || 1), L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
  out.x = lerp(a[0], b[0], t); out.z = lerp(a[1], b[1], t); out.tx = (b[0] - a[0]) / L * dir; out.tz = (b[1] - a[1]) / L * dir; return out;
}
export function pathPoints(from, to) { // Dijkstra på kjørbare veier, returnerer punktene langs veien
  const dist = new Map([[from, 0]]), prev = new Map(), open = [from], done = new Set();
  while (open.length) {
    let bi = 0; for (let i = 1; i < open.length; i++) if (dist.get(open[i]) < dist.get(open[bi])) bi = i;
    const n = open.splice(bi, 1)[0]; if (n === to) break; if (done.has(n)) continue; done.add(n);
    for (const e of n.e) { if (!e.drive) continue; const m = e.a === n ? e.b : e.a, d = dist.get(n) + e.len; if (d < (dist.get(m) ?? 1e18)) { dist.set(m, d); prev.set(m, { n, e }); open.push(m); } }
  }
  const out = []; let c = to;
  while (c !== from) { const pr = prev.get(c); if (!pr) return []; const pts = pr.e.a === pr.n ? pr.e.pts.slice(1) : pr.e.pts.slice(0, -1).reverse(); out.unshift(...pts); c = pr.n; }
  return out;
}
export function nearestDriveNode(x, z) { let b = null, bd = 1e18; for (const n of W.driveNodes) { const d = (n.x - x) ** 2 + (n.z - z) ** 2; if (d < bd) { bd = d; b = n; } } return b; }

// ---------- terreng, sjø, himmel ----------
function buildTerrain(scene, detail) {
  // to ekstra ringer utenfor kartet: land fortsetter mot nord og vest, fjorden mot sør og øst
  const nx = FNX + 4, nz = FNZ + 4, pos = new Float32Array(nx * nz * 3), uv = new Float32Array(nx * nz * 2), FAR = 2600, NEAR = 45;
  const ex = (i, n, lo, span) => i === 0 ? lo - FAR : i === 1 ? lo - NEAR : i === n - 2 ? lo + span + NEAR : i === n - 1 ? lo + span + FAR : null;
  for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) {
    const ix = clamp(i - 2, 0, FNX - 1), iz = clamp(j - 2, 0, FNZ - 1), k = j * nx + i, x = ex(i, nx, FX0, (FNX - 1) * G) ?? FX0 + ix * G, z = ex(j, nz, FZ0, (FNZ - 1) * G) ?? FZ0 + iz * G;
    const sea = i >= nx - 2 || j >= nz - 2;
    pos[k * 3] = x; pos[k * 3 + 1] = sea ? Math.min(HF[iz * FNX + ix], -5) : HF[iz * FNX + ix]; pos[k * 3 + 2] = z; uv[k * 2] = ix * G / FW; uv[k * 2 + 1] = 1 - iz * G / FD;
  }
  const idx = new Uint32Array((nx - 1) * (nz - 1) * 6); let q = 0;
  for (let j = 0; j < nz - 1; j++) for (let i = 0; i < nx - 1; i++) { const a = j * nx + i, b = a + 1, c = a + nx, d = c + 1; idx[q++] = a; idx[q++] = c; idx[q++] = b; idx[q++] = b; idx[q++] = c; idx[q++] = d; }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.BufferAttribute(uv, 2)); g.setIndex(new THREE.BufferAttribute(idx, 1)); g.computeVertexNormals();
  const gt = tex(groundTexture(), false), dt = noiseTex(256, 150, 255, 5); dt.colorSpace = THREE.NoColorSpace;
  const mat = new THREE.MeshLambertMaterial({ map: gt });
  mat.onBeforeCompile = sh => {
    sh.uniforms.uDetail = { value: dt };
    sh.fragmentShader = sh.fragmentShader.replace('#include <common>', 'uniform sampler2D uDetail;\n#include <common>')
      .replace('#include <map_fragment>', '#include <map_fragment>\n diffuseColor.rgb *= (0.62 + 0.5*texture2D(uDetail, vMapUv*vec2(310.0,255.0)).r) * (0.8 + 0.3*texture2D(uDetail, vMapUv*vec2(23.0,19.0)).r);');
  };
  const m = new THREE.Mesh(g, mat); m.receiveShadow = true; scene.add(m); W.terrain = m;
}

const SKY_FRAG = `uniform vec3 uSun; varying vec3 vDir;
float hsh(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float nse(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hsh(i),hsh(i+vec2(1.0,0.0)),f.x),mix(hsh(i+vec2(0.0,1.0)),hsh(i+vec2(1.0,1.0)),f.x),f.y);}
float fbm(vec2 p){float v=0.0,a=0.5;for(int i=0;i<5;i++){v+=a*nse(p);p=p*2.03+vec2(17.0,9.0);a*=0.5;}return v;}
void main(){ vec3 d=normalize(vDir); float h=max(d.y,0.0);
 vec3 zen=vec3(0.13,0.30,0.62), mid=vec3(0.45,0.62,0.86), hor=vec3(0.98,0.80,0.62);
 vec3 col=mix(hor,mid,smoothstep(0.0,0.22,h)); col=mix(col,zen,smoothstep(0.15,0.9,h));
 float s=max(dot(d,uSun),0.0); col+=vec3(1.0,0.62,0.30)*pow(s,6.0)*0.45+vec3(1.0,0.85,0.6)*pow(s,60.0)*0.5+vec3(1.0,0.96,0.85)*smoothstep(0.9993,0.9997,s)*6.0;
 if(d.y>0.01){ vec2 uv=d.xz/(d.y+0.14)*1.15; float c=smoothstep(0.50,0.80,fbm(uv+vec2(3.0,1.0))); vec3 cc=mix(vec3(1.0,0.84,0.70),vec3(1.0,0.98,0.96),smoothstep(0.08,0.55,d.y)); cc=mix(cc,vec3(1.0,0.78,0.52),pow(s,3.0)*0.55); col=mix(col,cc,c*smoothstep(0.02,0.22,d.y)*0.88); }
 if(d.y<0.0) col=mix(col,vec3(0.80,0.70,0.60),smoothstep(0.0,-0.06,d.y));
 gl_FragColor=vec4(col,1.0);
 #include <tonemapping_fragment>
 #include <colorspace_fragment>
}`;
const WATER_FRAG = `uniform float uT; uniform vec3 uSun; uniform vec3 uFogC; uniform float uFogD; varying vec3 vW;
void main(){ vec2 p=vW.xz; float t=uT;
 float a=sin(p.x*0.31+t*1.1)+sin(p.y*0.23-t*0.8)+0.5*sin((p.x+p.y)*0.71+t*1.9)+0.25*sin((p.x*1.7-p.y*1.3)+t*2.6);
 float b=cos(p.y*0.29+t*0.9)+sin(p.x*0.27+t*1.3)+0.5*cos((p.x-p.y)*0.63-t*1.6)+0.25*cos((p.x*1.2+p.y*1.9)-t*2.3);
 vec3 n=normalize(vec3(a*0.045,1.0,b*0.045)); vec3 V=normalize(cameraPosition-vW);
 float fr=pow(1.0-max(dot(n,V),0.0),4.0);
 vec3 deep=vec3(0.015,0.11,0.16), sky=vec3(0.55,0.66,0.80); vec3 col=mix(deep,sky,0.08+0.8*fr);
 float sp=pow(max(dot(reflect(-V,n),uSun),0.0),160.0); col+=vec3(1.0,0.85,0.6)*sp*1.6;
 float d=length(cameraPosition-vW); float f=1.0-exp(-uFogD*uFogD*d*d); col=mix(col,uFogC,f);
 gl_FragColor=vec4(col,mix(0.80,0.97,fr));
 #include <tonemapping_fragment>
 #include <colorspace_fragment>
}`;
function buildSkyWater(scene, sunDir, fog) {
  const sky = new THREE.Mesh(new THREE.SphereGeometry(6000, 32, 16), new THREE.ShaderMaterial({ side: THREE.BackSide, depthWrite: false, fog: false, uniforms: { uSun: { value: sunDir } }, vertexShader: 'varying vec3 vDir; void main(){ vDir=position; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); }', fragmentShader: SKY_FRAG }));
  sky.frustumCulled = false; scene.add(sky); W.sky = sky;
  const wm = new THREE.ShaderMaterial({ transparent: true, uniforms: { uT: { value: 0 }, uSun: { value: sunDir }, uFogC: { value: fog.color }, uFogD: { value: fog.density } }, vertexShader: 'varying vec3 vW; void main(){ vec4 w=modelMatrix*vec4(position,1.0); vW=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }', fragmentShader: WATER_FRAG });
  const water = new THREE.Mesh(new THREE.PlaneGeometry(12000, 12000).rotateX(-Math.PI / 2), wm); scene.add(water); W.water = water;
  // fjerne åser rundt fjorden
  const g = new GB(), R = 3400, N = 120, col = C('#8fa0b4'), hh = i => 40 + 260 * (vnoise(i * .23, 3.1) * .6 + vnoise(i * .71, 9.3) * .4) * (.55 + .45 * Math.sin(i / N * Math.PI * 2 + 2));
  for (let i = 0; i < N; i++) { const a0 = i / N * Math.PI * 2, a1 = (i + 1) / N * Math.PI * 2; g.quad([Math.cos(a0) * R, -5, Math.sin(a0) * R], [Math.cos(a1) * R, -5, Math.sin(a1) * R], [Math.cos(a1) * R, hh((i + 1) % N), Math.sin(a1) * R], [Math.cos(a0) * R, hh(i), Math.sin(a0) * R], col); }
  const hills = g.mesh(new THREE.MeshBasicMaterial({ color: 0x93a6ba, fog: false, side: THREE.DoubleSide })); scene.add(hills);
}

// ---------- brygger og molo ----------
function buildDecks(scene) {
  const g = new GB(), wood = C('#b39a74'), dark = C('#6f5f4a'), rock = C('#8d8781');
  for (const a of W.areas) {
    let pts, y, col;
    if (a.kind === 'm') { // linje → 2,6 m bred brygge
      pts = []; const s = a.pts, hw = 1.3, off = [];
      for (let i = 0; i < s.length; i++) { const p = s[Math.max(0, i - 1)], q = s[Math.min(s.length - 1, i + 1)]; let dx = q[0] - p[0], dz = q[1] - p[1]; const l = Math.hypot(dx, dz) || 1; off.push([-dz / l * hw, dx / l * hw]); }
      for (let i = 0; i < s.length; i++) pts.push([s[i][0] + off[i][0], s[i][1] + off[i][1]]);
      for (let i = s.length - 1; i >= 0; i--) pts.push([s[i][0] - off[i][0], s[i][1] - off[i][1]]);
      y = 1.1; col = wood;
    } else if (a.kind === 'w') { pts = a.pts; y = 1.7; col = rock; } else continue;
    const xs = pts.map(p => p[0]), zs = pts.map(p => p[1]);
    W.decks.push({ pts, y, x0: Math.min(...xs), x1: Math.max(...xs), z0: Math.min(...zs), z1: Math.max(...zs) });
    const tri = THREE.ShapeUtils.triangulateShape(pts.map(p => new THREE.Vector2(p[0], p[1])), []);
    for (const t of tri) g.tri([pts[t[0]][0], y, pts[t[0]][1]], [pts[t[1]][0], y, pts[t[1]][1]], [pts[t[2]][0], y, pts[t[2]][1]], col, [pts[t[0]][0] / 2, pts[t[0]][1] / 2], [pts[t[1]][0] / 2, pts[t[1]][1] / 2], [pts[t[2]][0] / 2, pts[t[2]][1] / 2]);
    const bot = a.kind === 'w' ? -4 : y - .35;
    for (let i = 0; i < pts.length; i++) { const p = pts[i], q = pts[(i + 1) % pts.length]; g.quad([p[0], bot, p[1]], [q[0], bot, q[1]], [q[0], y, q[1]], [p[0], y, p[1]], a.kind === 'w' ? rock : dark); }
    if (a.kind === 'm') for (const p of resample(a.pts, 5)) for (const s of [-1, 1]) { const x = p[0] + s * .9, z = p[1]; g.quad([x - .12, -4, z], [x + .12, -4, z], [x + .12, y - .3, z], [x - .12, y - .3, z], dark); g.quad([x, -4, z - .12], [x, -4, z + .12], [x, y - .3, z + .12], [x, y - .3, z - .12], dark); }
  }
  const m = g.mesh(new THREE.MeshLambertMaterial({ map: noiseTex(64, 185, 255, 9, 8), vertexColors: true, side: THREE.DoubleSide })); m.castShadow = m.receiveShadow = true; scene.add(m);
}

// ---------- trær, lykter, busskur, skilt ----------
function buildProps(scene, lowEnd) {
  const R = rng(1234), trees = [];
  for (let z = FZ0 + 4; z < FZ0 + FD - 4; z += 6.5) for (let x = FX0 + 4; x < FX0 + FW - 4; x += 6.5) {
    const px = x + (R() - .5) * 6, pz = z + (R() - .5) * 6, c = clsAt(px, pz), p = c === 'S' ? .8 : c === 'A' ? .13 : c === 'T' || c === 'N' ? .1 : 0;
    if (R() > p) continue; const h = H(px, pz); if (h < 1.2) continue;
    if (nearestRoad(px, pz, 9)?.d < 5.5) continue;
    let bad = false; W.bGrid.each(px, pz, 3.5, b => { if (bad) return; if (pip(b.pts, px, pz)) bad = true; else for (let i = 0; i < b.pts.length; i++) { const a = b.pts[i], q = b.pts[(i + 1) % b.pts.length], dx = q[0] - a[0], dz = q[1] - a[1]; let t = clamp(((px - a[0]) * dx + (pz - a[1]) * dz) / (dx * dx + dz * dz || 1e-9), 0, 1); if (Math.hypot(a[0] + dx * t - px, a[1] + dz * t - pz) < 3.2) { bad = true; break; } } });
    if (bad) continue; if (W.areas.some(a => a.closed && 'kibgsf'.includes(a.kind) && pip(a.pts, px, pz))) continue;
    trees.push({ x: px, z: pz, y: h, s: .7 + R() * .7, con: c === 'S' ? R() < .7 : R() < .3, rot: R() * 6.28, tint: R() });
  }
  W.trees = trees;
  const trunkG = new THREE.CylinderGeometry(.14, .24, 1, 6).translate(0, .5, 0), conG = new THREE.ConeGeometry(1, 1, 7).translate(0, .5, 0), decG = new THREE.IcosahedronGeometry(1, 1);
  const nCon = trees.filter(t => t.con).length, nDec = trees.length - nCon;
  const trunks = new THREE.InstancedMesh(trunkG, new THREE.MeshLambertMaterial({ color: 0x5b4636 }), trees.length);
  const cons = new THREE.InstancedMesh(conG, new THREE.MeshLambertMaterial({ color: 0xffffff }), nCon * 2), decs = new THREE.InstancedMesh(decG, new THREE.MeshLambertMaterial({ color: 0xffffff }), nDec);
  const M = new THREE.Matrix4(), Q = new THREE.Quaternion(), V = new THREE.Vector3(), Sc = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0), col = new THREE.Color(); let ic = 0, id = 0;
  trees.forEach((t, i) => {
    Q.setFromAxisAngle(up, t.rot);
    if (t.con) {
      const hgt = 9 * t.s + 3; M.compose(V.set(t.x, t.y - .3, t.z), Q, Sc.set(1.2 * t.s, hgt * .45, 1.2 * t.s)); trunks.setMatrixAt(i, M);
      col.setRGB(.10 + t.tint * .05, .22 + t.tint * .1, .12 + t.tint * .04);
      M.compose(V.set(t.x, t.y + hgt * .18, t.z), Q, Sc.set(2.6 * t.s, hgt * .6, 2.6 * t.s)); cons.setMatrixAt(ic, M); cons.setColorAt(ic++, col);
      M.compose(V.set(t.x, t.y + hgt * .5, t.z), Q, Sc.set(1.8 * t.s, hgt * .52, 1.8 * t.s)); cons.setMatrixAt(ic, M); cons.setColorAt(ic++, col);
    } else {
      const hgt = 5 * t.s + 2.5; M.compose(V.set(t.x, t.y - .3, t.z), Q, Sc.set(1.1 * t.s, hgt * .62, 1.1 * t.s)); trunks.setMatrixAt(i, M);
      col.setRGB(.24 + t.tint * .14, .40 + t.tint * .14, .13 + t.tint * .06);
      M.compose(V.set(t.x, t.y + hgt * .85, t.z), Q, Sc.set(2.5 * t.s, hgt * .42, 2.5 * t.s)); decs.setMatrixAt(id, M); decs.setColorAt(id++, col);
    }
    W.segGrid.add(t.x - .4, t.z - .4, t.x + .4, t.z + .4, { c: 1, x: t.x, z: t.z, r: .32 });
  });
  for (const m of [trunks, cons, decs]) { m.castShadow = !lowEnd; m.receiveShadow = false; m.frustumCulled = false; scene.add(m); }
  // gatelys langs fylkesvei 281
  const lamps = [];
  for (const r of W.roads) if (r.cls === 'P') { let acc = 16, side = 1; for (let i = 1; i < r.s.length; i++) { const a = r.s[i - 1], b = r.s[i], l = Math.hypot(b[0] - a[0], b[1] - a[1]); acc += l; if (acc > 34) { acc = 0; side = -side; const nx = -(b[1] - a[1]) / l, nz = (b[0] - a[0]) / l, x = b[0] + nx * side * 5, z = b[1] + nz * side * 5; if (!inBuilding(x, z)) lamps.push({ x, z, y: H(x, z), a: Math.atan2(-nx * side, -nz * side) }); } } }
  const poleG = new THREE.CylinderGeometry(.07, .1, 7.5, 6).translate(0, 3.75, 0), headG = new THREE.BoxGeometry(.3, .12, 1.5).translate(0, 7.5, .7);
  const poles = new THREE.InstancedMesh(poleG, new THREE.MeshLambertMaterial({ color: 0x6f7377 }), lamps.length), heads = new THREE.InstancedMesh(headG, new THREE.MeshLambertMaterial({ color: 0x3b3e42, emissive: 0xffd9a0, emissiveIntensity: .25 }), lamps.length);
  lamps.forEach((l, i) => { Q.setFromAxisAngle(up, l.a); M.compose(V.set(l.x, l.y, l.z), Q, Sc.set(1, 1, 1)); poles.setMatrixAt(i, M); heads.setMatrixAt(i, M); W.segGrid.add(l.x - .2, l.z - .2, l.x + .2, l.z + .2, { c: 1, x: l.x, z: l.z, r: .12 }); });
  poles.castShadow = true; poles.frustumCulled = heads.frustumCulled = false; scene.add(poles, heads);
  // busskur
  const glassM = new THREE.MeshLambertMaterial({ color: 0x9fc0d0, transparent: true, opacity: .45, side: THREE.DoubleSide }), frameM = new THREE.MeshLambertMaterial({ color: 0x2f3338 });
  for (const s of W.busStops) {
    const nr = nearestRoad(s[0], s[1], 20, true); if (!nr) continue; let ox = s[0] - nr.x, oz = s[1] - nr.z; const l = Math.hypot(ox, oz) || 1; ox /= l; oz /= l;
    const x = nr.x + ox * (nr.road.w / 2 + 2.2), z = nr.z + oz * (nr.road.w / 2 + 2.2), grp = new THREE.Group();
    const roof = new THREE.Mesh(new THREE.BoxGeometry(3.6, .1, 1.6), frameM); roof.position.y = 2.5; const back = new THREE.Mesh(new THREE.BoxGeometry(3.4, 2.2, .06), glassM); back.position.set(0, 1.3, -.7);
    const sign = new THREE.Mesh(new THREE.BoxGeometry(.08, 2.9, .08), frameM); sign.position.set(2.2, 1.45, .5); const plate = new THREE.Mesh(new THREE.BoxGeometry(.5, .5, .05), new THREE.MeshLambertMaterial({ color: 0x1f63b5 })); plate.position.set(2.2, 2.7, .5);
    grp.add(roof, back, sign, plate); for (const sx of [-1.7, 1.7]) { const p = new THREE.Mesh(new THREE.BoxGeometry(.08, 2.5, .08), frameM); p.position.set(sx, 1.25, -.7); grp.add(p); }
    grp.position.set(x, H(x, z), z); grp.rotation.y = Math.atan2(-ox, -oz); roof.castShadow = true; scene.add(grp);
  }
  // stedsskilt
  for (const p of POIS) {
    const c = canvas(512, 96), x = c.getContext('2d'); x.font = '600 46px system-ui,-apple-system,Segoe UI,sans-serif'; const w = Math.min(500, x.measureText(p.n).width + 44);
    x.fillStyle = 'rgba(14,18,24,.78)'; x.beginPath(); x.roundRect ? x.roundRect((512 - w) / 2, 10, w, 76, 16) : x.rect((512 - w) / 2, 10, w, 76); x.fill(); x.fillStyle = '#fff'; x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillText(p.n, 256, 50);
    const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex(c, false), transparent: true, depthWrite: false })); sp.scale.set(15, 2.8, 1); sp.position.set(p.x, H(p.x, p.z) + p.dy, p.z); scene.add(sp); p.sprite = sp;
  }
}

export function buildWorld(scene, sunDir, fog, lowEnd) {
  parse(); prepCoast(); buildHeights();
  // brygger må finnes før kartet tegnes
  buildDecks(scene); buildBuildings(scene); buildRoads(scene); buildGraph();
  buildTerrain(scene); buildSkyWater(scene, sunDir, fog); buildProps(scene, lowEnd);
  W.map = mapCanvas(1.5); W.mapS = 1.5;
  return W;
}
