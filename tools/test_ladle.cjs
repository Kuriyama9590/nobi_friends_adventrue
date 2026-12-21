'use strict';
// 汤勺连续动作数值回归：0..10 秒按 60 帧检查握点、勺头、锅沿避让与汤面高度。
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const root = path.join(__dirname, '..', 'docs', '圣诞小屋');
const read = (name) => fs.readFileSync(path.join(root, name), 'utf8');
const scripts = [...read('平安夜的小家.html').matchAll(/<script src="([^"]+)"/g)].map((m) => m[1]);
const context = vm.createContext({});
for (const name of scripts) vm.runInContext(read(name), context, { filename: name });
const ladlePose = vm.runInContext('typeof ladlePose === "function" ? ladlePose : null', context);
assert.equal(typeof ladlePose, 'function', '连续动作.js 应提供全局 ladlePose(t)');

const pot = { x: 14, z: 4.93 };
// 从渲染用曲面取样，包括柄下缘、接头、勺底、勺口和跨过锅沿的长边。
const samples = [];
const parts = new Set();
vm.runInContext('homeSurfaces', context)((name, make) => {
  if (!name.startsWith('ladle')) return;
  parts.add(name);
  make();
}, (a, b, c, d) => {
  for (const [u, v] of [[a, b], [a, d], [a, c]]) {
    const steps = Math.ceil(Math.hypot(...[0,1,2].map(i => u[i]-v[i])) / .008);
    for (let j = 0; j < steps; j++)
      samples.push([0,1,2].map(i => u[i]+(v[i]-u[i])*j/steps));
  }
  samples.push(c.slice(0,3));
});
assert.equal(parts.size, 5);
let minClearance = Infinity;
function checkMesh({grip, yaw, pitch}, t) {
  const cp = Math.cos(pitch), sp = Math.sin(pitch), cy = Math.cos(yaw), sy = Math.sin(yaw);
  for (const [x, y, z] of samples) {
    const pz = y*sp + z*cp;
    const dx = grip[0] + x*cy + pz*sy - pot.x;
    const dz = grip[2] - x*sy + pz*cy - pot.z;
    const r2 = dx*dx + dz*dz;
    if (r2 < .292**2 || r2 > .339**2) continue;
    const gap = grip[1] + y*cp - z*sp - 1.952;
    if (gap <= 0) assert.fail(`t=${t} 木勺碰到锅沿，间隙 ${gap}`);
    minClearance = Math.min(minClearance, gap);
  }
}
const dists = [];
let prev = null;
let minSurface = Infinity;
let maxTipY = -Infinity;
for (let n = 0; n <= 600; n += 1) {
  const t = n / 60;
  const pose = ladlePose(t);
  assert.ok(pose && Array.isArray(pose.grip) && Array.isArray(pose.tip), `t=${t} 缺少 grip/tip`);
  const { grip, tip } = pose;
  checkMesh(pose, t);
  for (const v of [...grip, ...tip]) assert.ok(Number.isFinite(v), `t=${t} 非有限坐标`);
  dists.push(Math.hypot(tip[0] - grip[0], tip[1] - grip[1], tip[2] - grip[2]));
  if (prev) {
    assert.ok(Math.hypot(grip[0] - prev.grip[0], grip[1] - prev.grip[1], grip[2] - prev.grip[2]) < 0.35, `t=${t} 握点跳变`);
    assert.ok(Math.hypot(tip[0] - prev.tip[0], tip[1] - prev.tip[1], tip[2] - prev.tip[2]) < 0.35, `t=${t} 勺头跳变`);
  }
  for (let k = 0; k <= 84; k += 1) {
    const s = k / 100;
    const x = grip[0] + (tip[0] - grip[0]) * s;
    const y = grip[1] + (tip[1] - grip[1]) * s;
    const z = grip[2] + (tip[2] - grip[2]) * s;
    const r = Math.hypot(x - pot.x, z - pot.z);
    if (r >= 0.275 && r <= 0.355) assert.ok(y > 1.971, `t=${t} s=${s} 线段穿过锅沿 y=${y.toFixed(3)} r=${r.toFixed(3)}`);
  }
  const tipR = Math.hypot(tip[0] - pot.x, tip[2] - pot.z);
  if (tip[1] < 2.0) assert.ok(tipR < 0.21, `t=${t} 勺头低于 2.0 却离锅心 ${tipR.toFixed(3)}`);
  minSurface = Math.min(minSurface, Math.abs(tip[1] - 1.92));
  maxTipY = Math.max(maxTipY, tip[1]);
  prev = { grip, tip };
}
assert.ok(dists.every(v => Math.abs(v-.52) < 1e-7), '握点到勺头距离应恒为 52 厘米');
assert.ok(Number.isFinite(minClearance), '未覆盖锅沿');
console.log(`勺子五件曲面，锅沿上方采样最小间隙 ${(minClearance*100).toFixed(2)} 厘米`);
assert.ok(minSurface < 0.04, `勺头未曾靠近汤面 1.92，最小差 ${minSurface.toFixed(3)}`);
assert.ok(maxTipY > 2.01, `勺头未能抬起到 2.01 以上，最大 ${maxTipY.toFixed(3)}`);
console.log(`通过：601 帧，勺长 ${Math.min(...dists).toFixed(3)}~${Math.max(...dists).toFixed(3)}，最高 ${maxTipY.toFixed(3)}`);
