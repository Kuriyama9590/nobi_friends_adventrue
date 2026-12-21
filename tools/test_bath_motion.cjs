'use strict';
// 泡汤动作 mode 6 数值回归：只验证全局 bathMotion 的走位、过沿、水中与首尾连续。
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const storyEase = (t, a, b) => { const u = clamp((t - a) / (b - a), 0, 1); return u * u * (3 - 2 * u); };
const storyBand = (t, a, b, c, d) => storyEase(t, a, b) * (1 - storyEase(t, c, d));
const storyArc = (t, a, b) => { const u = clamp((t - a) / (b - a), 0, 1); return 4 * u * (1 - u); };
const baths = [{ x: 18, y: 4.762, z: 2.44 }, { x: 17.45, y: 0.506, z: -5.07 }];
const seeds = [{ id: 0, x: 17.54, y: 4.59, z: 2.4, yaw: 0 }, { id: 1, x: 18.44, y: 4.59, z: 2.47, yaw: 0 }];
const source = fs.readFileSync(path.resolve(__dirname, '..', 'docs', '圣诞小屋', '泡汤动作.js'), 'utf8');
const sandbox = { baths, storyEase, storyBand, storyArc };
vm.runInNewContext(source, sandbox, { filename: '泡汤动作.js' });
assert.equal(typeof sandbox.bathMotion, 'function', '应导出全局 bathMotion');

const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
function frame(t) {
  const cast = seeds.map((a) => ({ ...a }));
  sandbox.bathMotion(6, t, cast);
  cast.forEach((a, i) => {
    for (const k of ['x', 'y', 'z', 'yaw']) assert.ok(Number.isFinite(a[k]), `t=${t} actor ${i} ${k} 非有限值`);
    if (a.z >= 3.25 && a.z <= 3.54) assert.ok(a.y > 5.03, `t=${t} actor ${i} 过缸沿高度不足 y=${a.y}`);
  });
  return cast;
}
let prev = null;
for (let n = 0; n <= 600; n += 1) {
  const t = n / 60;
  const cast = frame(t);
  if (prev) cast.forEach((a, i) => {
    const p = prev[i];
    assert.ok(Math.hypot(a.x - p.x, a.y - p.y, a.z - p.z) < 0.4, `t=${t} actor ${i} 坐标跳变`);
    assert.ok(Math.abs(wrap(a.yaw - p.yaw)) < 0.5, `t=${t} actor ${i} 朝向跳变`);
  });
  if (n === 0 || n === 600) cast.forEach((a, i) => {
    assert.ok(Math.abs(a.y - [4.577,4.154][i]) < 0.01, `t=${t} actor ${i} 应在矮凳或木垫表面`);
    assert.ok(Math.hypot(a.x-17.85,a.z-4.56)>.66, '避开水桶');
  });
  if (n === 300) cast.forEach((a, i) => assert.ok(a.y < 4.76, `t=${t} actor ${i} 5 秒应在水中`));
  prev = cast;
}
console.log('通过：mode 6 浴缸 0..10 秒，601 帧检查');
