// Tofte: åpen verden. Spilllogikk: spiller, biler, trafikk, fotgjengere, politi, oppdrag, HUD.
import * as THREE from 'three';
import { buildWorld, W, H, groundY, BOUNDS, POIS, pushOut, inBuilding, nearestRoad, edgePoint, pathPoints, nearestDriveNode, pip, rng, FX0, FZ0 } from './world.js';

const $ = id => document.getElementById(id);
const TOUCH = matchMedia('(pointer:coarse)').matches;
const TEST = location.search.includes('test');
const clamp = (v, a, b) => v < a ? a : v > b ? b : v, lerp = (a, b, t) => a + (b - a) * t;
const wrapA = d => ((d + Math.PI) % (2 * Math.PI) + 2 * Math.PI) % (2 * Math.PI) - Math.PI;
const lerpA = (a, b, t) => a + wrapA(b - a) * t;
const R = rng(2026);
const pick = a => a[R() * a.length | 0];

// ---------- renderer ----------
const canvas = $('c');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: !TOUCH, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(devicePixelRatio || 1, TOUCH ? 1.5 : 2));
renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.0;
const scene = new THREE.Scene();
scene.fog = new THREE.FogExp2(0xcdbba8, 0.00155);
const camera = new THREE.PerspectiveCamera(62, 1, 0.5, 9000);
const sunDir = new THREE.Vector3(-0.62, 0.42, 0.66).normalize();
const hemi = new THREE.HemisphereLight(0xcfe0ff, 0x6a5f4c, 1.15); scene.add(hemi);
const sun = new THREE.DirectionalLight(0xffdfb4, 3.0); sun.castShadow = true;
sun.shadow.mapSize.set(TOUCH ? 1024 : 2048, TOUCH ? 1024 : 2048);
Object.assign(sun.shadow.camera, { left: -85, right: 85, top: 85, bottom: -85, near: 1, far: 520 });
sun.shadow.camera.updateProjectionMatrix(); sun.shadow.bias = -0.0005; sun.shadow.normalBias = 0.5; scene.add(sun, sun.target);
function resize() { const w = innerWidth, h = innerHeight; renderer.setSize(w, h, false); camera.aspect = w / h; camera.updateProjectionMatrix(); }
addEventListener('resize', resize); resize();

// ---------- tilstand ----------
const pl = { x: -12, z: -9, y: 0, vy: 0, th: 2.3, mode: 'foot', car: null, health: 100, money: 0, wanted: 0, speed: 0, phase: 0, air: false, swim: false, inv: 0 };
const cam = { yaw: 2.3, pitch: 0.24, dist: 6.2, idle: 9, shake: 0 };
const input = { x: 0, y: 0, sprint: false, jump: false, act: false, brake: false, horn: false };
const keys = new Set();
let time = 0, started = false, paused = false, lastCrime = -99, copTimer = 0, bustT = 0, fadeLock = false;
const cars = [], peds = [], cops = [];

// ---------- mennesker ----------
const HG = { torso: new THREE.CapsuleGeometry(.2, .36, 4, 8), head: new THREE.SphereGeometry(.125, 12, 10), hair: new THREE.SphereGeometry(.134, 12, 8, 0, Math.PI * 2, 0, Math.PI * .55), arm: new THREE.CapsuleGeometry(.055, .5, 3, 6), leg: new THREE.CapsuleGeometry(.075, .68, 3, 6), shoe: new THREE.BoxGeometry(.13, .09, .27) };
function makeHuman(o, shadow) {
  const g = new THREE.Group(), M = c => new THREE.MeshLambertMaterial({ color: c }), body = new THREE.Group(); g.add(body);
  const torso = new THREE.Mesh(HG.torso, M(o.shirt)); torso.position.y = 1.16; torso.scale.set(1.18, 1, .78);
  const head = new THREE.Mesh(HG.head, M(o.skin)); head.position.y = 1.63; const hair = new THREE.Mesh(HG.hair, M(o.hair)); hair.position.y = 1.645;
  const limb = (geo, col, x, y, len, shoe) => { const p = new THREE.Group(); p.position.set(x, y, 0); const m = new THREE.Mesh(geo, M(col)); m.position.y = -len / 2; p.add(m); if (shoe) { const s = new THREE.Mesh(HG.shoe, M(0x1c1c1e)); s.position.set(0, -len - .02, .06); p.add(s); } body.add(p); return p; };
  body.add(torso, head, hair);
  const h = { g, body, armL: limb(HG.arm, o.shirt, .27, 1.42, .6), armR: limb(HG.arm, o.shirt, -.27, 1.42, .6), legL: limb(HG.leg, o.pants, .1, .86, .82, true), legR: limb(HG.leg, o.pants, -.1, .86, .82, true) };
  if (shadow) g.traverse(m => { if (m.isMesh) m.castShadow = true; });
  return h;
}
function poseHuman(h, phase, amp, swim) {
  const s = Math.sin(phase) * amp;
  h.legL.rotation.x = s; h.legR.rotation.x = -s; h.armL.rotation.x = swim ? -2.6 + Math.sin(phase) * .9 : -s * .9; h.armR.rotation.x = swim ? -2.6 - Math.sin(phase) * .9 : s * .9;
  h.body.rotation.x = swim ? 1.25 : amp * .12; h.body.position.y = swim ? .2 : Math.abs(Math.cos(phase)) * amp * .05;
}
const SKIN = [0xe8b998, 0xd9a47f, 0xf0c8a8, 0xc68d67, 0x9b6b4a], SHIRT = [0x2f5d8a, 0x8a2f3a, 0x3f7a4a, 0xd9d4c8, 0x33363b, 0xc98f2c, 0x6a4a8a, 0x1f8a8a, 0xb9543a], PANTS = [0x2a3448, 0x3a3a3e, 0x54483a, 0x1e2530, 0x6a6f78], HAIR = [0x2a1d14, 0x5a3b22, 0xc9a55c, 0x1a1a1c, 0x8a8a8a, 0x7a3a1c];

// ---------- biler ----------
const KINDS = {
  sedan: { name: 'Sedan', w: 1.78, wb: 1.36, pts: [[-2.15, .38], [-2.2, .8], [-2.05, .98], [-1.35, 1.02], [-.85, 1.44], [.35, 1.46], [1.0, 1.04], [2.0, .9], [2.2, .72], [2.15, .38]], glass: [3, 5], win: [[-1.22, 1.07], [-.82, 1.38], [.3, 1.4], [.86, 1.08]] },
  wagon: { name: 'Stasjonsvogn', w: 1.82, wb: 1.4, pts: [[-2.2, .38], [-2.25, .85], [-2.2, 1.05], [-1.95, 1.48], [.3, 1.5], [.95, 1.06], [1.98, .93], [2.2, .74], [2.15, .38]], glass: [2, 4], win: [[-1.95, 1.1], [-1.8, 1.42], [.26, 1.44], [.82, 1.1]] },
  van: { name: 'Varebil', w: 1.95, wb: 1.55, pts: [[-2.4, .42], [-2.45, .9], [-2.45, 1.98], [.9, 2.0], [1.55, 1.22], [2.25, 1.06], [2.42, .8], [2.36, .42]], glass: [3], win: [[.15, 1.27], [.15, 1.88], [.84, 1.9], [1.4, 1.27]] },
};
const GLASS = new THREE.Color(0x10161c), DARK = new THREE.Color(0x1a1b1d), WHITE = new THREE.Color(0xfff6d8), RED = new THREE.Color(0xb80f0f);
const CARCOL = [0xc8ccd0, 0x202327, 0x8a9096, 0xf2f2ee, 0x7a1f1f, 0x1f3f6a, 0x3a4a3f, 0x5a5d62, 0xb03a2a, 0x2a5a7a];
const wheelG = new THREE.CylinderGeometry(.34, .34, .25, 14).rotateZ(Math.PI / 2), wheelM = new THREE.MeshLambertMaterial({ color: 0x151517 }), hubG = new THREE.CylinderGeometry(.19, .19, .26, 10).rotateZ(Math.PI / 2), hubM = new THREE.MeshLambertMaterial({ color: 0x9a9da2 });
const carMat = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: .34, metalness: .35, side: THREE.DoubleSide });
function carGeometry(K, col, police) {
  const P = [], Cc = [], push = (a, b, c, k) => { P.push(a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2]); for (let i = 0; i < 3; i++) Cc.push(k.r, k.g, k.b); }, quad = (a, b, c, d, k) => { push(a, b, c, k); push(a, c, d, k); };
  const pts = K.pts, n = pts.length, hw = K.w / 2;
  for (const t of THREE.ShapeUtils.triangulateShape(pts.map(p => new THREE.Vector2(p[0], p[1])), [])) for (const sx of [hw, -hw]) push([sx, pts[t[0]][1], pts[t[0]][0]], [sx, pts[t[1]][1], pts[t[1]][0]], [sx, pts[t[2]][1], pts[t[2]][0]], col);
  for (let i = 0; i < n; i++) {
    const a = pts[i], b = pts[(i + 1) % n]; quad([hw, a[1], a[0]], [hw, b[1], b[0]], [-hw, b[1], b[0]], [-hw, a[1], a[0]], i === n - 1 ? DARK : col);
    if (K.glass.includes(i)) { const dz = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dz, dy); let nz = -dy / l * .015, ny = dz / l * .015; if (ny < 0) { nz = -nz; ny = -ny; } const g = hw - .13, e = .08; const A = [a[0] + dz * e + nz, a[1] + dy * e + ny], B = [b[0] - dz * e + nz, b[1] - dy * e + ny]; quad([g, A[1], A[0]], [g, B[1], B[0]], [-g, B[1], B[0]], [-g, A[1], A[0]], GLASS); }
  }
  for (const sx of [hw + .014, -hw - .014]) { const w = K.win; quad([sx, w[0][1], w[0][0]], [sx, w[1][1], w[1][0]], [sx, w[2][1], w[2][0]], [sx, w[3][1], w[3][0]], GLASS); if (police) { quad([sx, .62, -2.0], [sx, .82, -2.0], [sx, .82, 1.9], [sx, .62, 1.9], new THREE.Color(0x1a3f9a)); quad([sx, .82, -2.0], [sx, .88, -2.0], [sx, .88, 1.9], [sx, .82, 1.9], new THREE.Color(0xe8d21a)); } }
  const zf = pts.reduce((m, p) => Math.max(m, p[0]), 0) + .012, zr = pts.reduce((m, p) => Math.min(m, p[0]), 0) - .012;
  for (const sx of [-1, 1]) { const x0 = sx * (hw - .5), x1 = sx * (hw - .1); quad([x0, .68, zf], [x1, .68, zf], [x1, .84, zf - .05], [x0, .84, zf - .05], WHITE); quad([x0, .7, zr], [x1, .7, zr], [x1, .86, zr + .03], [x0, .86, zr + .03], RED); }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(Cc, 3)); g.computeVertexNormals(); return g;
}
function spawnCar(kind, color, x, z, th, ai) {
  const police = kind === 'police', K = KINDS[police ? 'wagon' : kind], g = new THREE.Group(), tilt = new THREE.Group(); g.add(tilt);
  const body = new THREE.Mesh(carGeometry(K, new THREE.Color(color), police), carMat); body.castShadow = true; tilt.add(body);
  const wheels = [];
  for (const [sx, sz] of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) { const piv = new THREE.Group(); piv.position.set(sx * (K.w / 2 - .1), .34, sz * K.wb); const w = new THREE.Mesh(wheelG, wheelM), hub = new THREE.Mesh(hubG, hubM); piv.add(w, hub); tilt.add(piv); wheels.push({ piv, w, hub, front: sz > 0 }); }
  const c = { g, tilt, wheels, K, kind, name: police ? 'Politibil' : K.name, x, z, y: H(x, z), th, vx: 0, vz: 0, vf: 0, steer: 0, ai, spin: 0, pitch: 0, roll: 0, sunk: 0, home: { x, z, th } };
  if (police) { c.bar = [0x2255ff, 0xff2222].map((col, i) => { const m = new THREE.Mesh(new THREE.BoxGeometry(.5, .14, .3), new THREE.MeshBasicMaterial({ color: col })); m.position.set(i ? .3 : -.3, 1.58, -.3); tilt.add(m); return m; }); }
  scene.add(g); cars.push(c); placeCar(c, 1); return c;
}
const CIRC = [1.35, 0, -1.35], tmpO = { x: 0, z: 0, nx: 0, nz: 0 };
function placeCar(c, k) { // høyde og helning fra terrenget under hjulene
  const s = Math.sin(c.th), co = Math.cos(c.th), wb = c.K.wb, tw = c.K.w / 2 - .1;
  const hf = (groundY(c.x + s * wb - co * -tw, c.z + co * wb + s * -tw) + groundY(c.x + s * wb - co * tw, c.z + co * wb + s * tw)) / 2, hr = (groundY(c.x - s * wb + co * tw, c.z - co * wb - s * tw) + groundY(c.x - s * wb - co * tw, c.z - co * wb + s * tw)) / 2;
  const hl = (groundY(c.x + co * tw + s * wb, c.z - s * tw + co * wb) + groundY(c.x + co * tw - s * wb, c.z - s * tw - co * wb)) / 2, hrr = (groundY(c.x - co * tw + s * wb, c.z + s * tw + co * wb) + groundY(c.x - co * tw - s * wb, c.z + s * tw - co * wb)) / 2;
  const y = (hf + hr) / 2 - c.sunk; c.y = lerp(c.y, y, k); c.pitch = lerp(c.pitch, -Math.atan2(hf - hr, 2 * wb), k); c.roll = lerp(c.roll, Math.atan2(hl - hrr, 2 * tw), k); c.slope = (hf - hr) / (2 * wb);
  c.g.position.set(c.x, c.y, c.z); c.g.rotation.y = c.th; c.tilt.rotation.set(c.pitch, 0, c.roll);
  c.spin += c.vf * .05; for (const w of c.wheels) { w.w.rotation.x = c.spin * 3; w.hub.rotation.x = c.spin * 3; if (w.front) w.piv.rotation.y = -c.steer * .5; }
}
function collideCar(c) { // mot bygninger, trær og stolper
  let imp = 0; const s = Math.sin(c.th), co = Math.cos(c.th);
  for (const off of CIRC) {
    tmpO.x = c.x + s * off; tmpO.z = c.z + co * off; const ox = tmpO.x, oz = tmpO.z;
    if (pushOut(tmpO, 1.0)) { c.x += tmpO.x - ox; c.z += tmpO.z - oz; const vn = c.vx * tmpO.nx + c.vz * tmpO.nz; if (vn < 0) { c.vx -= tmpO.nx * vn * 1.25; c.vz -= tmpO.nz * vn * 1.25; imp = Math.max(imp, -vn); c.th += clamp((tmpO.nx * co - tmpO.nz * s) * off * -.012 * vn, -.08, .08); } }
  }
  c.x = clamp(c.x, BOUNDS.x0, BOUNDS.x1); c.z = clamp(c.z, BOUNDS.z0, BOUNDS.z1);
  return imp;
}
function driveCar(c, dt) {
  const thr = input.y, st = input.x, hb = input.brake;
  let s = Math.sin(c.th), co = Math.cos(c.th); const rx = -co, rz = s;
  let vf = c.vx * s + c.vz * co, vl = c.vx * rx + c.vz * rz;
  const nr = nearestRoad(c.x, c.z, 8, true), off = !nr || nr.d > nr.road.w / 2 + 1.2, vmax = off ? 21 : 38;
  if (thr > 0) vf += 10.5 * thr * dt * Math.max(0, 1 - Math.max(0, vf) / vmax);
  else if (thr < 0) { if (vf > .6) vf -= 19 * -thr * dt; else vf += 6 * thr * dt * Math.max(0, 1 + vf / 9); }
  vf -= vf * (off ? .42 : .12) * dt; if (thr === 0) vf -= Math.sign(vf) * Math.min(Math.abs(vf), 1.6 * dt);
  vf -= 9.81 * (c.slope || 0) * .75 * dt;
  if (hb) vf -= Math.sign(vf) * Math.min(Math.abs(vf), 9 * dt);
  vl *= Math.exp(-(hb ? 1.6 : off ? 4.5 : 8.5) * dt);
  c.steer = lerp(c.steer, st, Math.min(1, 7 * dt));
  const ang = c.steer * .62 / (1 + Math.abs(vf) * .05);
  c.th -= (vf / 2.7) * Math.tan(ang) * dt * (hb ? 1.5 : 1);
  c.vx = s * vf + rx * vl; c.vz = co * vf + rz * vl; c.vf = vf;
  const n = Math.max(1, Math.ceil(Math.hypot(c.vx, c.vz) * dt / .6)); let imp = 0;
  for (let i = 0; i < n; i++) { c.x += c.vx * dt / n; c.z += c.vz * dt / n; imp = Math.max(imp, collideCar(c)); }
  if (imp > 3) { cam.shake = Math.min(1, imp / 14); sfx.crash(imp); }
  if (H(c.x, c.z) < -1.1) { c.sunk += dt * .5; c.vx *= .9; c.vz *= .9; if (c.sunk > .9) { toast('Bilen havnet i fjorden'); exitCar(true); c.dead = 6; } } else c.sunk = Math.max(0, c.sunk - dt);
  placeCar(c, Math.min(1, 14 * dt));
}
const tp = { x: 0, z: 0, tx: 0, tz: 0 };
function updTraffic(c, dt) {
  const a = c.ai;
  if (a.bump > 0) { a.bump -= dt; c.x += c.vx * dt; c.z += c.vz * dt; c.vx *= 1 - Math.min(1, 3 * dt); c.vz *= 1 - Math.min(1, 3 * dt); collideCar(c); a.v = 0; placeCar(c, .3); return; }
  const fx = Math.sin(c.th), fz = Math.cos(c.th); let tgt = (a.e.road.cls === 'P' ? 10.5 : 6.2) * a.temper;
  const look = (ox, oz, rad) => { const dx = ox - c.x, dz = oz - c.z, ah = dx * fx + dz * fz; if (ah > 1 && ah < 16 && Math.abs(dx * fz - dz * fx) < rad) tgt = Math.min(tgt, Math.max(0, (ah - 6.5) * 1.1)); };
  for (const o of cars) if (o !== c && Math.abs(o.x - c.x) < 18 && Math.abs(o.z - c.z) < 18) look(o.x, o.z, 1.9);
  if (pl.mode === 'foot') look(pl.x, pl.z, 1.6);
  for (const p of peds) if (!p.down && Math.abs(p.x - c.x) < 14 && Math.abs(p.z - c.z) < 14) look(p.x, p.z, 1.3);
  if (a.v < .4 && tgt < .4) { a.wait = (a.wait || 0) + dt; if (a.wait > 7) a.pass = 3; } else a.wait = 0;
  if (a.pass > 0) { a.pass -= dt; tgt = 4; }
  a.v += clamp(tgt - a.v, -10 * dt, 2.6 * dt); a.s += a.v * dt;
  if (a.s >= a.e.len) { const node = a.dir > 0 ? a.e.b : a.e.a, opts = node.e.filter(e => e.drive && e !== a.e); if (!opts.length) { a.dir = -a.dir; a.s = 0; } else { const e = pick(opts); a.dir = e.a === node ? 1 : -1; a.e = e; a.s = 0; } }
  edgePoint(a.e, a.dir, a.s, tp); const lane = a.e.road.cls === 'P' ? 1.75 : 1.15, px = tp.x - tp.tz * lane, pz = tp.z + tp.tx * lane, k = Math.min(1, 5 * dt);
  c.x += (px - c.x) * k; c.z += (pz - c.z) * k; c.th = lerpA(c.th, Math.atan2(tp.tx, tp.tz), Math.min(1, 4 * dt)); c.vf = a.v; c.vx = fx * a.v; c.vz = fz * a.v; c.steer = 0;
  placeCar(c, Math.min(1, 10 * dt));
}
function updCop(c, dt) {
  const a = c.ai, tx = pl.mode === 'car' ? pl.car.x : pl.x, tz = pl.mode === 'car' ? pl.car.z : pl.z, dist = Math.hypot(tx - c.x, tz - c.z);
  a.t -= dt; if (a.t <= 0) { a.t = 1.1; a.path = (dist > 40 || pl.wanted === 0) ? pathPoints(nearestDriveNode(c.x, c.z), pl.wanted ? nearestDriveNode(tx, tz) : a.away) : null; }
  let gx = tx, gz = tz; if (a.path && a.path.length) { while (a.path.length > 1 && Math.hypot(a.path[0][0] - c.x, a.path[0][1] - c.z) < 7) a.path.shift(); gx = a.path[0][0]; gz = a.path[0][1]; }
  const diff = wrapA(Math.atan2(gx - c.x, gz - c.z) - c.th);
  if (a.rev > 0) { a.rev -= dt; a.v = lerp(a.v, -5, Math.min(1, 4 * dt)); c.th += a.revDir * 1.3 * dt; }
  else { c.th += clamp(diff, -1, 1) * Math.min(2.4, .7 + Math.abs(a.v) * .22) * dt; const tv = (pl.wanted ? clamp(dist * .9, 5, 24) : 9) * (Math.abs(diff) > 1 ? .4 : 1); a.v += clamp(tv - a.v, -14 * dt, 7.5 * dt); }
  const s = Math.sin(c.th), co = Math.cos(c.th), ox = c.x, oz = c.z; c.vx = s * a.v; c.vz = co * a.v; c.x += c.vx * dt; c.z += c.vz * dt; collideCar(c);
  if (H(c.x, c.z) < -.4) { c.x = ox; c.z = oz; a.stuck += dt * 3; }
  const moved = Math.hypot(c.x - ox, c.z - oz) / dt; if (moved < 1.2 && a.rev <= 0) a.stuck += dt; else a.stuck = Math.max(0, a.stuck - dt * .5);
  if (a.stuck > .7) { a.rev = 1.0 + R() * .6; a.revDir = R() < .5 ? 1 : -1; a.stuck = 0; }
  c.vf = a.v; c.steer = clamp(-diff, -1, 1); placeCar(c, Math.min(1, 10 * dt));
  const on = (time * 5 | 0) % 2; c.bar[0].visible = !!on; c.bar[1].visible = !on;
}

// ---------- fotgjengere ----------
function spawnPed() {
  const e = pick(W.walkEdges), h = makeHuman({ skin: pick(SKIN), shirt: pick(SHIRT), pants: pick(PANTS), hair: pick(HAIR) }, !TOUCH);
  const p = { h, e, dir: R() < .5 ? 1 : -1, s: R() * e.len, x: 0, z: 0, th: 0, ph: R() * 6, sp: 1.1 + R() * .5, down: 0, vx: 0, vz: 0, side: R() < .5 ? 1 : -1 };
  scene.add(h.g); peds.push(p); return p;
}
function updPed(p, dt) {
  if (p.down > 0) {
    p.down -= dt; p.x += p.vx * dt; p.z += p.vz * dt; p.vx *= 1 - Math.min(1, 4 * dt); p.vz *= 1 - Math.min(1, 4 * dt);
    const k = p.down > 1 ? 1 : p.down; p.h.g.rotation.x = -1.45 * k; p.h.g.position.set(p.x, groundY(p.x, p.z) + .18 * k, p.z);
    if (p.down <= 0) { p.h.g.rotation.x = 0; const nr = nearestRoad(p.x, p.z, 40); if (nr) { /* tilbake til nærmeste vei */ } }
    return;
  }
  p.s += p.sp * dt;
  if (p.s >= p.e.len) { const node = p.dir > 0 ? p.e.b : p.e.a, opts = node.e.filter(e => e.walk && e !== p.e); if (!opts.length) { p.dir = -p.dir; p.s = 0; } else { const e = pick(opts); p.dir = e.a === node ? 1 : -1; p.e = e; p.s = 0; } }
  edgePoint(p.e, p.dir, p.s, tp); const c = p.e.road.cls, off = (c === 'P' ? 4.3 : 'UR'.includes(c) ? 2.9 : 0) * p.side * p.dir;
  const tx = tp.x - tp.tz * off, tz = tp.z + tp.tx * off, k = Math.min(1, 3 * dt);
  p.x = p.x === 0 && p.z === 0 ? tx : p.x + (tx - p.x) * k; p.z = p.z === 0 ? tz : p.z + (tz - p.z) * k; p.th = lerpA(p.th, Math.atan2(tp.tx, tp.tz), Math.min(1, 5 * dt));
  const far = Math.abs(p.x - camera.position.x) + Math.abs(p.z - camera.position.z) > 260; p.h.g.visible = !far; if (far) return;
  p.ph += p.sp * 4.2 * dt; poseHuman(p.h, p.ph, .5, false); p.h.g.position.set(p.x, groundY(p.x, p.z), p.z); p.h.g.rotation.y = p.th;
}

// ---------- lyd ----------
const sfx = (() => {
  let ac, eng, engG, sir, sirG, muted = false;
  const init = () => { try { ac = new (window.AudioContext || window.webkitAudioContext)(); eng = ac.createOscillator(); eng.type = 'sawtooth'; const f = ac.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 420; engG = ac.createGain(); engG.gain.value = 0; eng.connect(f).connect(engG).connect(ac.destination); eng.start(); sir = ac.createOscillator(); sir.type = 'square'; sirG = ac.createGain(); sirG.gain.value = 0; const f2 = ac.createBiquadFilter(); f2.type = 'bandpass'; f2.frequency.value = 900; sir.connect(f2).connect(sirG).connect(ac.destination); sir.start(); } catch (e) { ac = null; } };
  const blip = (fr, t0, d, type = 'sine', vol = .07) => { if (!ac || muted) return; const o = ac.createOscillator(), g = ac.createGain(); o.type = type; o.frequency.value = fr; g.gain.setValueAtTime(vol, ac.currentTime + t0); g.gain.exponentialRampToValueAtTime(.0001, ac.currentTime + t0 + d); o.connect(g).connect(ac.destination); o.start(ac.currentTime + t0); o.stop(ac.currentTime + t0 + d + .02); };
  return {
    init, frame(v, inCar, siren) { if (!ac) return; const t = ac.currentTime; engG.gain.setTargetAtTime(inCar && !muted ? .035 : 0, t, .1); eng.frequency.setTargetAtTime(48 + Math.abs(v) * 6.5, t, .08); sirG.gain.setTargetAtTime(siren && !muted ? .018 : 0, t, .2); sir.frequency.setTargetAtTime((time * 1.6 | 0) % 2 ? 660 : 880, t, .03); },
    ding() { blip(880, 0, .18); blip(1320, .12, .3); }, crash(i) { blip(70, 0, .25, 'square', Math.min(.12, i * .01)); blip(45, .02, .3, 'sawtooth', .06); }, horn() { blip(392, 0, .35, 'square', .05); blip(494, 0, .35, 'square', .05); }, thud() { blip(110, 0, .2, 'triangle', .1); },
    toggle() { muted = !muted; return muted; }
  };
})();

// ---------- HUD ----------
let toastT = 0;
function toast(t, big) { const e = $('toast'); e.textContent = t; e.className = big ? 'show big' : 'show'; toastT = big ? 3.5 : 2.6; }
function setObj(html) { $('obj').innerHTML = html; $('obj').style.display = html ? 'block' : 'none'; }
function hud() {
  $('money').textContent = 'kr ' + Math.round(pl.money).toLocaleString('nb-NO');
  $('stars').innerHTML = [0, 1, 2, 3, 4].map(i => `<i class="${i < pl.wanted ? 'on' : ''}">★</i>`).join('');
  $('hp').style.width = clamp(pl.health, 0, 100) + '%';
  const px = pl.mode === 'car' ? pl.car.x : pl.x, pz = pl.mode === 'car' ? pl.car.z : pl.z, nr = nearestRoad(px, pz, 28);
  let loc = nr && nr.road.name; if (!loc) { let bd = 70; for (const p of POIS) { const d = Math.hypot(p.x - px, p.z - pz); if (d < bd) { bd = d; loc = p.n; } } }
  $('street').textContent = loc || (H(px, pz) < 0 ? 'Oslofjorden' : 'Tofte');
  $('veh').textContent = pl.mode === 'car' ? `${pl.car.name} · ${Math.round(Math.abs(pl.car.vf) * 3.6)} km/t` : 'Tofte sentrum';
  const near = pl.mode === 'foot' && nearCar(); $('bAct').textContent = pl.mode === 'car' ? 'Ut' : 'Bil'; $('bAct').classList.toggle('hot', !!near || pl.mode === 'car');
  $('hint').textContent = near ? (TOUCH ? 'Trykk Bil for å sette deg inn' : 'F: sett deg inn i ' + near.name.toLowerCase()) : ''; $('bJump').textContent = pl.mode === 'car' ? 'Brems' : 'Hopp'; document.body.classList.toggle('incar', pl.mode === 'car');
}
const radar = $('radar'), rctx = radar.getContext('2d');
function blipXY(wx, wz, px, pz, a, k, Rr) { const dx = wx - px, dz = wz - pz; let x = (dx * Math.cos(a) - dz * Math.sin(a)) * k, y = (dx * Math.sin(a) + dz * Math.cos(a)) * k; const l = Math.hypot(x, y); if (l > Rr - 7) { x *= (Rr - 7) / l; y *= (Rr - 7) / l; } return [x, y]; }
function drawRadar() {
  const Rr = radar.width / 2, c = rctx, px = pl.mode === 'car' ? pl.car.x : pl.x, pz = pl.mode === 'car' ? pl.car.z : pl.z, a = cam.yaw - Math.PI, k = Rr / (pl.mode === 'car' ? 150 : 105);
  c.save(); c.clearRect(0, 0, radar.width, radar.height); c.beginPath(); c.arc(Rr, Rr, Rr - 1, 0, 7); c.clip(); c.fillStyle = '#14344c'; c.fillRect(0, 0, radar.width, radar.height);
  c.translate(Rr, Rr); c.save(); c.rotate(a); c.scale(k / W.mapS, k / W.mapS); c.drawImage(W.map, -(px - FX0) * W.mapS, -(pz - FZ0) * W.mapS); c.restore();
  const dot = (wx, wz, col, r, ring) => { const [x, y] = blipXY(wx, wz, px, pz, a, k, Rr); c.beginPath(); c.arc(x, y, r, 0, 7); c.fillStyle = col; c.fill(); if (ring) { c.lineWidth = 2; c.strokeStyle = '#111'; c.stroke(); } };
  if (mission.marker.visible) dot(mission.tx, mission.tz, mission.stage === 1 ? '#3fe07a' : '#ffd23a', 7, true);
  for (const cp of cops) dot(cp.x, cp.z, (time * 4 | 0) % 2 ? '#ff3a3a' : '#3a7bff', 5, true);
  const th = pl.mode === 'car' ? pl.car.th : pl.th, fx = Math.sin(th), fz = Math.cos(th), b = Math.atan2(fx * Math.cos(a) - fz * Math.sin(a), -(fx * Math.sin(a) + fz * Math.cos(a)));
  c.rotate(b); c.beginPath(); c.moveTo(0, -9); c.lineTo(6.5, 7); c.lineTo(0, 3.5); c.lineTo(-6.5, 7); c.closePath(); c.fillStyle = '#fff'; c.fill(); c.lineWidth = 1.5; c.strokeStyle = '#111'; c.stroke(); c.rotate(-b);
  const nx = Math.sin(a) * (Rr - 12), ny = -Math.cos(a) * (Rr - 12); c.fillStyle = '#fff'; c.font = '700 15px system-ui'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillText('N', nx, ny);
  c.restore();
}
let mapOpen = false;
function drawBigMap() {
  const cv = $('bigc'), bx = cv.getContext('2d'), s = Math.min((innerWidth - 24) / W.map.width, (innerHeight - 90) / W.map.height), w = W.map.width * s, h = W.map.height * s, d = Math.min(devicePixelRatio || 1, 2);
  cv.width = w * d; cv.height = h * d; cv.style.width = w + 'px'; cv.style.height = h + 'px'; bx.scale(d, d); bx.drawImage(W.map, 0, 0, w, h);
  const X = x => (x - FX0) * W.mapS * s, Z = z => (z - FZ0) * W.mapS * s; bx.textAlign = 'center'; bx.textBaseline = 'middle'; bx.lineJoin = 'round';
  const label = (t, x, y, f, col) => { bx.font = f; bx.lineWidth = 3; bx.strokeStyle = 'rgba(10,14,18,.85)'; bx.strokeText(t, x, y); bx.fillStyle = col; bx.fillText(t, x, y); };
  const seen = new Set(); for (const r of W.roads) if (r.name && !seen.has(r.name) && r.len > 60) { seen.add(r.name); const p = r.s[r.s.length >> 1]; label(r.name, X(p[0]), Z(p[1]), `500 ${Math.max(9, 11 * s / .6)}px system-ui`, '#cfd6de'); }
  for (const p of POIS) { bx.beginPath(); bx.arc(X(p.x), Z(p.z), 3.5, 0, 7); bx.fillStyle = '#ffb347'; bx.fill(); label(p.n, X(p.x), Z(p.z) - 11, `600 ${Math.max(10, 12 * s / .6)}px system-ui`, '#ffe2b0'); }
  if (mission.marker.visible) { bx.beginPath(); bx.arc(X(mission.tx), Z(mission.tz), 7, 0, 7); bx.fillStyle = mission.stage === 1 ? '#3fe07a' : '#ffd23a'; bx.fill(); bx.lineWidth = 2; bx.strokeStyle = '#111'; bx.stroke(); }
  const px = pl.mode === 'car' ? pl.car.x : pl.x, pz = pl.mode === 'car' ? pl.car.z : pl.z, th = pl.mode === 'car' ? pl.car.th : pl.th;
  bx.save(); bx.translate(X(px), Z(pz)); bx.rotate(Math.atan2(Math.sin(th), -Math.cos(th))); bx.beginPath(); bx.moveTo(0, -11); bx.lineTo(8, 8); bx.lineTo(0, 4); bx.lineTo(-8, 8); bx.closePath(); bx.fillStyle = '#fff'; bx.fill(); bx.lineWidth = 2; bx.strokeStyle = '#111'; bx.stroke(); bx.restore();
}
function toggleMap(v) { mapOpen = v ?? !mapOpen; $('bigmap').classList.toggle('show', mapOpen); if (mapOpen) drawBigMap(); }

// ---------- oppdrag ----------
const JOBS = [
  { from: 'Extra · Posten', to: 'Tofte skole', what: 'en pakke fra Posten', pay: 400 },
  { from: 'Kiwi', to: 'Apotekerstranda', what: 'grillmat til en gjeng på stranda', pay: 450 },
  { from: 'Boots apotek', to: 'Tofte legesenter', what: 'medisiner som haster', pay: 350 },
  { from: 'Coop Byggmix', to: 'Saltkraftverket', what: 'verktøy til anlegget', pay: 500 },
  { from: 'Hurum folkebibliotek', to: 'Doktorgården barnehage', what: 'en kasse barnebøker', pay: 300 },
  { from: 'Uno-X', to: 'Kiwi', what: 'spylervæske til en kunde på parkeringen', pay: 250 },
  { from: 'Vinmonopolet', to: 'Ringveien', what: 'varer til en hagefest', pay: 450 }
];
const mission = { i: 0, stage: 0, t: 0, tx: 0, tz: 0, cool: 0, marker: null };
function spot(name) { const p = POIS.find(p => p.n === name); let x, z; if (p) { x = p.x; z = p.z; } else { const r = W.roads.filter(r => r.name === name).sort((a, b) => b.len - a.len)[0], q = r.s[r.s.length >> 1]; x = q[0]; z = q[1]; } const nr = nearestRoad(x, z, 70, true) || nearestRoad(x, z, 70); return nr ? { x: nr.x, z: nr.z } : { x, z }; }
function makeMarker() {
  const g = new THREE.Group(), m = new THREE.MeshBasicMaterial({ color: 0xffd23a, transparent: true, opacity: .32, side: THREE.DoubleSide, depthWrite: false, fog: false, blending: THREE.AdditiveBlending });
  const beam = new THREE.Mesh(new THREE.CylinderGeometry(1.7, 1.7, 46, 24, 1, true).translate(0, 23, 0), m), ring = new THREE.Mesh(new THREE.TorusGeometry(2.4, .14, 8, 32).rotateX(Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0xffd23a, fog: false }));
  ring.position.y = .35; g.add(beam, ring); g.userData = { m, ring }; scene.add(g); return g;
}
function setTarget(name, green) { const s = spot(name); mission.tx = s.x; mission.tz = s.z; const mk = mission.marker; mk.position.set(s.x, groundY(s.x, s.z), s.z); mk.visible = true; mk.userData.m.color.set(green ? 0x3fe07a : 0xffd23a); mk.userData.ring.material.color.set(green ? 0x3fe07a : 0xffd23a); }
function offerJob() { const j = JOBS[mission.i % JOBS.length]; mission.stage = 0; setTarget(j.from, false); setObj(`<b>Oppdrag</b> Kjør til <em>${j.from}</em> og hent ${j.what}.`); }
function updMission(dt, px, pz, speed) {
  const j = JOBS[mission.i % JOBS.length], mk = mission.marker;
  if (mission.cool > 0) { mission.cool -= dt; if (mission.cool <= 0) offerJob(); return; }
  mk.userData.ring.rotation.y += dt * 1.5; mk.userData.m.opacity = .26 + Math.sin(time * 3) * .08;
  if (mission.stage === 1) { mission.t += dt; $('timer').textContent = `${(mission.t / 60 | 0)}:${String(mission.t % 60 | 0).padStart(2, '0')}`; }
  if (Math.hypot(px - mission.tx, pz - mission.tz) < 4.2 && speed < 9) {
    if (mission.stage === 0) { mission.stage = 1; mission.t = 0; setTarget(j.to, true); setObj(`<b>Lever</b> Ta med ${j.what} til <em>${j.to}</em>. <span id="timer">0:00</span>`); sfx.ding(); toast('Hentet. Lever til ' + j.to); }
    else { const bonus = Math.max(0, Math.round((75 - mission.t) * 4 / 10) * 10), pay = j.pay + bonus; pl.money += pay; sfx.ding(); toast(`Oppdrag fullført  +kr ${pay}`, true); setObj(''); mk.visible = false; mission.i++; mission.cool = 4; mission.stage = 0; snapshot(); }
  }
}

// ---------- spiller ----------
let me;
function nearCar() { let b = null, bd = 3.4; for (const c of cars) { if (c.dead) continue; const d = Math.hypot(c.x - pl.x, c.z - pl.z); if (d < bd) { bd = d; b = c; } } return b; }
function enterCar(c) {
  if (c.ai && c.ai.type === 'cop') { crime(2); cops.splice(cops.indexOf(c), 1); }
  c.ai = null; pl.mode = 'car'; pl.car = c; me.g.visible = false; cam.dist = 9.5; toast(c.name); sfx.thud();
}
function exitCar(force) {
  const c = pl.car; if (!c) return; if (!force && Math.abs(c.vf) > 9) { toast('For høy fart'); return; }
  const co = Math.cos(c.th), s = Math.sin(c.th); let ok = false;
  for (const side of [1, -1, 2, -2]) { tmpO.x = c.x + co * 1.7 * side; tmpO.z = c.z - s * 1.7 * side; if (!inBuilding(tmpO.x, tmpO.z)) { ok = true; break; } }
  pl.x = tmpO.x; pl.z = tmpO.z; pl.th = c.th; pl.mode = 'foot'; pl.car = null; pl.speed = 0; me.g.visible = true; cam.dist = 6.2; c.vx *= .3; c.vz *= .3; c.steer = 0;
}
function crime(n) { if (time - lastCrime < 1.2 && n < 2) return; pl.wanted = Math.min(5, pl.wanted + n); lastCrime = time; }
function footUpdate(dt) {
  const mag = Math.min(1, Math.hypot(input.x, input.y)), fx = Math.sin(cam.yaw), fz = Math.cos(cam.yaw), dx = fx * input.y - fz * input.x, dz = fz * input.y + fx * input.x;
  const tgt = mag * (pl.swim ? 1.8 : (input.sprint || mag > .93 && TOUCH) ? 7.4 : 4.3);
  pl.speed += (tgt - pl.speed) * Math.min(1, 10 * dt);
  if (mag > .05) pl.th = lerpA(pl.th, Math.atan2(dx, dz), Math.min(1, 12 * dt));
  const ox = pl.x, oz = pl.z; pl.x += Math.sin(pl.th) * pl.speed * dt; pl.z += Math.cos(pl.th) * pl.speed * dt;
  tmpO.x = pl.x; tmpO.z = pl.z; pushOut(tmpO, .36); pl.x = tmpO.x; pl.z = tmpO.z;
  for (const c of cars) { if (Math.abs(c.x - pl.x) > 5 || Math.abs(c.z - pl.z) > 5) continue; const s = Math.sin(c.th), co = Math.cos(c.th); for (const off of CIRC) { const ex = pl.x - (c.x + s * off), ez = pl.z - (c.z + co * off), d = Math.hypot(ex, ez); if (d < 1.25 && d > .001) { pl.x += ex / d * (1.25 - d); pl.z += ez / d * (1.25 - d); if (c.ai && Math.abs(c.vf) > 3.5 && pl.inv <= 0) { pl.health -= 10 + Math.abs(c.vf) * 1.8; pl.inv = 1.2; pl.vy = 4; pl.air = true; cam.shake = .6; sfx.thud(); } } } }
  pl.x = clamp(pl.x, BOUNDS.x0, BOUNDS.x1); pl.z = clamp(pl.z, BOUNDS.z0, BOUNDS.z1);
  const gy = groundY(pl.x, pl.z);
  if (!pl.air && !pl.swim && gy - pl.y > .55 && gy - groundY(ox, oz) > .55) { pl.x = ox; pl.z = oz; } // for bratt
  const g2 = groundY(pl.x, pl.z); pl.swim = g2 < -1.15;
  if (pl.swim) { pl.y = lerp(pl.y, -1.2, Math.min(1, 6 * dt)); pl.air = false; pl.vy = 0; }
  else if (pl.air) { pl.vy -= 15 * dt; pl.y += pl.vy * dt; if (pl.y <= g2) { pl.y = g2; pl.air = false; } }
  else { pl.y = g2; if (input.jump) { pl.vy = 5.2; pl.air = true; } }
  pl.phase += pl.speed * 2.3 * dt + (pl.swim ? 2 * dt : 0);
  poseHuman(me, pl.phase, pl.air ? .5 : Math.min(1, pl.speed / 5) * .75, pl.swim);
  me.g.position.set(pl.x, pl.y, pl.z); me.g.rotation.y = pl.th;
}
function respawn(msg, sub, where, cost) {
  if (fadeLock) return; fadeLock = true; const f = $('fade'); f.querySelector('b').textContent = msg; f.querySelector('span').textContent = sub; f.classList.add('show');
  setTimeout(() => {
    if (pl.mode === 'car') exitCar(true); const s = spot(where); pl.x = s.x + 2; pl.z = s.z + 2; pl.y = groundY(pl.x, pl.z); pl.health = 100; pl.money = Math.max(0, pl.money - cost); pl.wanted = 0; bustT = 0; pl.air = false;
    for (const c of cops.splice(0)) { scene.remove(c.g); cars.splice(cars.indexOf(c), 1); }
    if (mission.stage === 1) { toast('Oppdraget ble avbrutt'); offerJob(); }
    setTimeout(() => { f.classList.remove('show'); fadeLock = false; }, 900);
  }, 1300);
}

// ---------- politi ----------
function updPolice(dt, px, pz, speed) {
  const want = pl.wanted > 0 ? Math.min(3, 1 + (pl.wanted >> 1)) : 0; copTimer -= dt;
  if (cops.length < want && copTimer <= 0) {
    const opts = W.driveNodes.filter(n => { const d = Math.hypot(n.x - px, n.z - pz); return d > 110 && d < 240 && n.x > BOUNDS.x0 + 10 && n.x < BOUNDS.x1 - 10 && n.z > BOUNDS.z0 + 10 && n.z < BOUNDS.z1 - 10 && H(n.x, n.z) > .5; });
    if (opts.length) { const n = pick(opts), c = spawnCar('police', 0xf4f4f1, n.x, n.z, Math.atan2(px - n.x, pz - n.z), { type: 'cop', t: 0, v: 0, rev: 0, stuck: 0, path: null, away: pick(W.driveNodes) }); cops.push(c); copTimer = 3.5; }
  }
  let nearest = 1e9; for (const c of cops) nearest = Math.min(nearest, Math.hypot(c.x - px, c.z - pz));
  if (pl.wanted > 0) {
    if (time - lastCrime > 24 && nearest > 55) { pl.wanted--; lastCrime = time - 12; if (!pl.wanted) toast('Politiet ga opp'); }
    if (nearest < 4.6 && speed < 2.6) { bustT += dt; if (bustT > 1.3) respawn('ARRESTERT', 'Du ble tatt av politiet', 'Hurum folkebibliotek', Math.round(pl.money * .1 / 10) * 10 + 100); } else bustT = Math.max(0, bustT - dt);
  } else for (let i = cops.length - 1; i >= 0; i--) { const c = cops[i]; if (Math.hypot(c.x - px, c.z - pz) > 170) { scene.remove(c.g); cars.splice(cars.indexOf(c), 1); cops.splice(i, 1); } }
}

// ---------- inndata ----------
addEventListener('keydown', e => {
  if (e.repeat) return; keys.add(e.code);
  if (['Space', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(e.code)) e.preventDefault();
  if (e.code === 'KeyF' || e.code === 'KeyE' || e.code === 'Enter') input.act = true;
  if (e.code === 'KeyM') toggleMap(); if (e.code === 'KeyH') input.horn = true; if (e.code === 'Escape') toggleMap(false);
});
addEventListener('keyup', e => keys.delete(e.code));
addEventListener('blur', () => keys.clear());
const joy = { id: null, ox: 0, oy: 0, x: 0, y: 0 }, look = { id: null, x: 0, y: 0 }, stick = $('stick'), knob = $('knob');
canvas.addEventListener('pointerdown', e => {
  if (e.pointerType === 'touch' && e.clientX < innerWidth * .45 && joy.id === null) { joy.id = e.pointerId; joy.ox = e.clientX; joy.oy = e.clientY; joy.x = joy.y = 0; stick.style.display = 'block'; stick.style.left = e.clientX + 'px'; stick.style.top = e.clientY + 'px'; knob.style.transform = 'translate(-50%,-50%)'; }
  else if (look.id === null) { look.id = e.pointerId; look.x = e.clientX; look.y = e.clientY; }
  if (e.pointerType === 'touch') document.body.classList.add('touch');
  try { canvas.setPointerCapture(e.pointerId); } catch (_) { }
});
canvas.addEventListener('pointermove', e => {
  if (e.pointerId === joy.id) { let dx = e.clientX - joy.ox, dy = e.clientY - joy.oy; const l = Math.hypot(dx, dy), m = 52; if (l > m) { dx *= m / l; dy *= m / l; } joy.x = dx / m; joy.y = -dy / m; knob.style.transform = `translate(calc(-50% + ${dx}px),calc(-50% + ${dy}px))`; }
  else if (e.pointerId === look.id) { const k = e.pointerType === 'touch' ? .0075 : .005; cam.yaw -= (e.clientX - look.x) * k; cam.pitch = clamp(cam.pitch + (e.clientY - look.y) * k * .8, -.25, 1.25); look.x = e.clientX; look.y = e.clientY; cam.idle = 0; }
});
const pend = e => { if (e.pointerId === joy.id) { joy.id = null; joy.x = joy.y = 0; stick.style.display = 'none'; } if (e.pointerId === look.id) look.id = null; };
canvas.addEventListener('pointerup', pend); canvas.addEventListener('pointercancel', pend);
canvas.addEventListener('wheel', e => { cam.dist = clamp(cam.dist + Math.sign(e.deltaY) * .8, 3, 22); e.preventDefault(); }, { passive: false });
canvas.addEventListener('contextmenu', e => e.preventDefault());
const hold = (id, on, off) => { const b = $(id); b.addEventListener('pointerdown', e => { e.preventDefault(); b.classList.add('down'); on(); }); const up = () => { b.classList.remove('down'); off && off(); }; b.addEventListener('pointerup', up); b.addEventListener('pointercancel', up); b.addEventListener('pointerleave', up); };
let tJump = false, tGas = false, tRev = false;
hold('bAct', () => input.act = true); hold('bJump', () => tJump = true, () => tJump = false); hold('bGas', () => tGas = true, () => tGas = false); hold('bRev', () => tRev = true, () => tRev = false);
$('radarWrap').addEventListener('click', () => toggleMap()); $('bigmap').addEventListener('click', () => toggleMap(false));
$('bMute').addEventListener('click', () => { $('bMute').textContent = sfx.toggle() ? 'Lyd av' : 'Lyd på'; });
function readInput() {
  const k = c => keys.has(c) ? 1 : 0;
  let x = k('KeyD') + k('ArrowRight') - k('KeyA') - k('ArrowLeft'), y = k('KeyW') + k('ArrowUp') - k('KeyS') - k('ArrowDown');
  if (joy.id !== null) { x = joy.x; y = joy.y; if (pl.mode === 'car') y = 0; }
  if (pl.mode === 'car' && TOUCH) y = (tGas ? 1 : 0) - (tRev ? 1 : 0) || (joy.id !== null ? (Math.abs(joy.y) > .35 ? Math.sign(joy.y) : 0) : y);
  input.x = clamp(x, -1, 1); input.y = clamp(y, -1, 1); input.sprint = keys.has('ShiftLeft') || keys.has('ShiftRight'); input.jump = keys.has('Space') || (tJump && pl.mode === 'foot'); input.brake = keys.has('Space') || (tJump && pl.mode === 'car');
}

// ---------- kamera ----------
const camT = new THREE.Vector3(), camP = new THREE.Vector3();
function updCamera(dt) {
  const inCar = pl.mode === 'car', c = pl.car, tx = inCar ? c.x : pl.x, ty = (inCar ? c.y + 1.5 : pl.y + 1.55), tz = inCar ? c.z : pl.z;
  cam.idle += dt;
  if (inCar && cam.idle > 1.6 && Math.abs(c.vf) > 2) cam.yaw = lerpA(cam.yaw, c.th + (c.vf < -1 ? Math.PI : 0), Math.min(1, 2.2 * dt));
  const want = inCar ? clamp(cam.dist, 6, 22) + Math.abs(c.vf) * .08 : cam.dist;
  camT.set(tx, ty, tz);
  const cp = Math.cos(cam.pitch), dx = -Math.sin(cam.yaw) * cp, dy = Math.sin(cam.pitch), dz = -Math.cos(cam.yaw) * cp; let d = want;
  for (let t = 1; t < want; t += .6) { const x = tx + dx * t, y = ty + dy * t, z = tz + dz * t, b = inBuilding(x, z); if ((b && y < b.top + .3) || y < H(x, z) + .35) { d = Math.max(1.7, t - .7); break; } }
  cam.cur = cam.cur === undefined ? d : d < cam.cur ? d : lerp(cam.cur, d, Math.min(1, 4 * dt));
  camP.set(tx + dx * cam.cur, ty + dy * cam.cur, tz + dz * cam.cur); const minY = Math.max(H(camP.x, camP.z), 0) + .5; if (camP.y < minY) camP.y = minY;
  if (cam.shake > 0) { camP.x += (R() - .5) * cam.shake * .5; camP.y += (R() - .5) * cam.shake * .5; cam.shake = Math.max(0, cam.shake - dt * 2.5); }
  camera.position.copy(camP); camera.lookAt(camT);
  sun.target.position.set(tx, ty, tz); sun.position.set(tx + sunDir.x * 240, ty + sunDir.y * 240, tz + sunDir.z * 240);
  W.sky.position.copy(camera.position);
}

// ---------- hovedløkke ----------
function step(dt) {
  time += dt; readInput();
  if (input.act) { input.act = false; if (pl.mode === 'car') exitCar(); else { const c = nearCar(); if (c) enterCar(c); } }
  if (input.horn) { input.horn = false; if (pl.mode === 'car') sfx.horn(); }
  pl.inv -= dt;
  if (pl.mode === 'car') driveCar(pl.car, dt); else footUpdate(dt);
  const pc = pl.car, px = pc ? pc.x : pl.x, pz = pc ? pc.z : pl.z, speed = pc ? Math.hypot(pc.vx, pc.vz) : pl.speed;
  for (let i = cars.length - 1; i >= 0; i--) {
    const c = cars[i];
    if (c.dead) { c.dead -= dt; c.g.position.y -= dt * .3; if (c.dead <= 0) { c.dead = 0; c.sunk = 0; c.x = c.home.x; c.z = c.home.z; c.th = c.home.th; c.vx = c.vz = c.vf = 0; placeCar(c, 1); } continue; }
    if (c === pc) continue;
    if (c.ai && c.ai.type === 'traffic') updTraffic(c, dt); else if (c.ai && c.ai.type === 'cop') updCop(c, dt);
    else if (Math.abs(c.vx) + Math.abs(c.vz) > .05) { c.x += c.vx * dt; c.z += c.vz * dt; c.vx *= 1 - Math.min(1, 2.5 * dt); c.vz *= 1 - Math.min(1, 2.5 * dt); c.vf = 0; collideCar(c); placeCar(c, .3); }
    if (pc && Math.abs(c.x - pc.x) < 6 && Math.abs(c.z - pc.z) < 6) { // spillerbil mot andre biler
      const s1 = Math.sin(pc.th), c1 = Math.cos(pc.th), s2 = Math.sin(c.th), c2 = Math.cos(c.th);
      for (const o1 of [1.2, -1.2]) for (const o2 of [1.2, -1.2]) {
        const ex = (pc.x + s1 * o1) - (c.x + s2 * o2), ez = (pc.z + c1 * o1) - (c.z + c2 * o2), d = Math.hypot(ex, ez);
        if (d < 2.05 && d > .001) {
          const nx = ex / d, nz = ez / d, pen = 2.05 - d, rv = (pc.vx - c.vx) * nx + (pc.vz - c.vz) * nz; pc.x += nx * pen * .6; pc.z += nz * pen * .6; c.x -= nx * pen * .4; c.z -= nz * pen * .4;
          if (rv < 0) { pc.vx -= nx * rv * .75; pc.vz -= nz * rv * .75; c.vx += nx * rv * .6; c.vz += nz * rv * .6; if (c.ai && c.ai.type === 'traffic') c.ai.bump = 1.6; if (-rv > 3) { cam.shake = Math.min(1, -rv / 12); sfx.crash(-rv); if (c.ai && c.ai.type === 'cop' && Math.abs(pc.vf) > 6) crime(1); } }
        }
      }
    }
  }
  for (const p of peds) {
    updPed(p, dt);
    if (pc && !p.down && speed > 3.8 && Math.abs(p.x - pc.x) < 4 && Math.abs(p.z - pc.z) < 4) { const s = Math.sin(pc.th), co = Math.cos(pc.th); for (const off of CIRC) if (Math.hypot(p.x - pc.x - s * off, p.z - pc.z - co * off) < 1.3) { p.down = 7; p.vx = pc.vx * .7; p.vz = pc.vz * .7; crime(1); sfx.thud(); cam.shake = .4; break; } }
  }
  updPolice(dt, px, pz, speed); updMission(dt, px, pz, speed);
  if (pl.health <= 0) respawn('SLÅTT UT', 'Du våknet på Tofte legesenter', 'Tofte legesenter', 150); else pl.health = Math.min(100, pl.health + dt * 1.2);
  if (toastT > 0) { toastT -= dt; if (toastT <= 0) $('toast').className = ''; }
  updCamera(dt); W.water.material.uniforms.uT.value = time;
  sfx.frame(pc ? pc.vf : 0, !!pc, cops.length > 0 && pl.wanted > 0);
}
let last = 0, hudT = 0;
function frame(t) {
  requestAnimationFrame(frame); const dt = Math.min(.05, (t - last) / 1000 || .016); last = t;
  if (!started || paused) { if (started) return; cam.yaw += dt * .06; updCamera(dt); W.water.material.uniforms.uT.value += dt; renderer.render(scene, camera); return; }
  if (!mapOpen) step(dt);
  renderer.render(scene, camera); drawRadar(); hudT -= dt; if (hudT <= 0) { hudT = .15; hud(); if (mapOpen) drawBigMap(); }
}

// ---------- oppstart ----------
function snapshot() { try { window.claude?.hot?.snapshot(() => ({ money: pl.money, job: mission.i })); } catch (_) { } }
function populate() {
  me = makeHuman({ skin: 0xe8b998, shirt: 0xc9302a, pants: 0x27303f, hair: 0x4a3222 }, true); scene.add(me.g);
  tmpO.x = pl.x; tmpO.z = pl.z; pushOut(tmpO, .5); pl.x = tmpO.x; pl.z = tmpO.z; pl.y = groundY(pl.x, pl.z); me.g.position.set(pl.x, pl.y, pl.z); me.g.rotation.y = pl.th;
  spawnCar('sedan', 0xb3261e, -4, -6.5, 1.1, null);
  const spots = [];
  for (const r of W.roads) {
    if (r.fl.includes('a')) for (let i = 1; i < r.s.length - 1; i += 2) { const a = r.s[i - 1], b = r.s[i + 1], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, nx = -(b[1] - a[1]) / l, nz = (b[0] - a[0]) / l, sd = (i >> 1) % 2 ? 1 : -1; spots.push({ x: r.s[i][0] + nx * sd * 5.3, z: r.s[i][1] + nz * sd * 5.3, th: Math.atan2(nx, nz) + (R() < .5 ? Math.PI : 0) }); }
    if (r.fl.includes('d') && r.len > 9 && R() < .6) { const n = r.s.length, a = r.s[n - 2], b = r.s[n - 1]; spots.push({ x: lerp(a[0], b[0], .2), z: lerp(a[1], b[1], .2), th: Math.atan2(b[0] - a[0], b[1] - a[1]) }); }
  }
  for (const a of W.areas) if (a.kind === 'k') { const xs = a.pts.map(p => p[0]), zs = a.pts.map(p => p[1]); for (let i = 0; i < 40; i++) { const x = lerp(Math.min(...xs), Math.max(...xs), R()), z = lerp(Math.min(...zs), Math.max(...zs), R()); if (pip(a.pts, x, z)) spots.push({ x, z, th: Math.atan2(a.pts[1][0] - a.pts[0][0], a.pts[1][1] - a.pts[0][1]) + (R() < .5 ? Math.PI / 2 : -Math.PI / 2) }); } }
  const used = [];
  for (const s of spots.sort(() => R() - .5)) {
    if (used.length >= (TOUCH ? 18 : 26)) break; if (inBuilding(s.x, s.z) || H(s.x, s.z) < .9 || s.x < BOUNDS.x0 + 5 || s.x > BOUNDS.x1 - 5 || s.z < BOUNDS.z0 + 5 || s.z > BOUNDS.z1 - 5) continue;
    if (used.some(u => Math.hypot(u.x - s.x, u.z - s.z) < 5.5) || Math.hypot(s.x + 4, s.z + 6.5) < 7) continue; tmpO.x = s.x; tmpO.z = s.z; if (pushOut(tmpO, 2.3)) continue;
    const nr = nearestRoad(s.x, s.z, 6, true); if (nr && 'PUR'.includes(nr.road.cls) && nr.d < nr.road.w / 2 + 1.2) continue;
    used.push(s); spawnCar(pick(['sedan', 'wagon', 'wagon', 'van']), pick(CARCOL), s.x, s.z, s.th, null);
  }
  const long = W.driveEdges.filter(e => e.len > 25);
  for (let i = 0; i < (TOUCH ? 7 : 11); i++) { const e = pick(long), dir = R() < .5 ? 1 : -1, s = R() * e.len; edgePoint(e, dir, s, tp); if (Math.hypot(tp.x - pl.x, tp.z - pl.z) < 30 || cars.some(c => Math.hypot(c.x - tp.x, c.z - tp.z) < 14)) continue; spawnCar(pick(['sedan', 'wagon', 'van']), pick(CARCOL), tp.x, tp.z, Math.atan2(tp.tx, tp.tz), { type: 'traffic', e, dir, s, v: 0, bump: 0, temper: .85 + R() * .3 }); }
  for (let i = 0; i < (TOUCH ? 14 : 22); i++) spawnPed();
  mission.marker = makeMarker(); offerJob();
}
function boot(saved) {
  const t0 = performance.now();
  buildWorld(scene, sunDir, scene.fog, TOUCH);
  const pm = new THREE.PMREMGenerator(renderer), es = new THREE.Scene(); es.add(W.sky.clone()); scene.environment = pm.fromScene(es, 0, 1, 10000).texture; pm.dispose();
  if (saved && saved.money) { pl.money = saved.money; mission.i = saved.job | 0; }
  populate(); for (const p of peds) updPed(p, .016); updCamera(.016); hud();
  $('load').style.display = 'none'; $('start').style.display = 'block'; window.__bootMs = Math.round(performance.now() - t0);
  document.body.classList.toggle('touch', TOUCH);
  window.__g = { step, render: () => { renderer.render(scene, camera); drawRadar(); hud(); }, pl, cam, cars, peds, cops, W, input, keys, scene, camera, enterCar, exitCar, toggleMap, crime, mission, renderer, start: begin };
  if (!TEST) requestAnimationFrame(frame);
}
function begin() { started = true; document.body.classList.add('playing'); $('intro').classList.add('hide'); }
$('start').addEventListener('click', () => { begin(); sfx.init(); snapshot(); toast('Velkommen til Tofte'); });
let booted = false;
const safeBoot = d => { if (booted) return; booted = true; try { boot(d || {}); } catch (e) { $('load').textContent = 'Kunne ikke starte: ' + e.message; console.error(e); } };
setTimeout(() => { try { window.claude?.hot?.ready ? window.claude.hot.ready(safeBoot) : safeBoot(window.claude?.hot?.data); } catch (_) { safeBoot(); } setTimeout(safeBoot, 2500); }, 60);
