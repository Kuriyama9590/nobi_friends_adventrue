'use strict';
// 《沙发滑雪》回放回归：懒建、金币/守护星同步、乱序拖动一致、首跳/落地/收铃/中段、终点冻结、回放复现与重开时间轴。
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '..', 'docs', '圣诞小屋');
const read = (name) => fs.readFileSync(path.join(root, name), 'utf8');
const context = vm.createContext({});
vm.runInContext(read('雪道.js'), context, { filename: '雪道.js' });
vm.runInContext('(()=>{const real=createSnowRun;globalThis.__snowBuilds=0;createSnowRun=function(){__snowBuilds++;return real()}})()', context);
vm.runInContext(read('沙发回放.js'), context, { filename: '沙发回放.js' });
const sofaReplay = context.sofaReplay;
const snowHeight = context.snowHeight;
assert.equal(typeof sofaReplay, 'function', '沙发回放.js 应导出全局 sofaReplay(t)');
assert.equal(context.__snowBuilds, 0, '首次调用前不应构建时间轴');

const origin = sofaReplay(0);
assert.equal(context.__snowBuilds, 1, '时间轴应只懒建一次');
assert.deepEqual(Object.keys(origin).sort(), ['length', 'x', 'y', 'speed', 'angle', 'grounded', 'time', 'score', 'bells', 'coins', 'shield', 'saves', 'flips', 'gap', 'stun', 'status', 'items', 'jumpAge', 'landAge', 'bellAge', 'finishAge'].sort());
assert.deepEqual(sofaReplay(-3), origin, 't<0 应按 0 处理');
assert.equal(origin.length, 900);
assert.equal(origin.x, 0);
assert.equal(origin.time, 0);
assert.equal(origin.grounded, true);
assert.equal(origin.status, 'running');
assert.deepEqual([origin.score, origin.bells, origin.coins, origin.shield, origin.saves, origin.flips, origin.jumpAge, origin.landAge, origin.bellAge, origin.finishAge], [0, 0, 0, false, 0, 0, 99, 99, 99, 99]);
assert.ok(origin.items.length > 20);
for (const it of origin.items) {
  assert.deepEqual(Object.keys(it).sort(), ['taken', 'type', 'x', 'y']);
  assert.equal(it.taken, false);
  assert.ok(['rock', 'log', 'bell', 'boost', 'coin'].includes(it.type));
  assert.ok(Number.isFinite(it.x) && Number.isFinite(it.y));
}
const originCoins = origin.items.filter((it) => it.type === 'coin');
assert.ok(originCoins.length >= 55 && originCoins.length <= 75, '回放物件应含约 55~75 枚金币');
assert.equal(originCoins.length % 5, 0, '金币应按 5 枚一串');
assert.ok(originCoins[0].x <= 15, '开场前 15 米应出现金币');

// 独立快照：修改返回值不得污染后续查询。
const baseline = JSON.stringify(sofaReplay(2.3));
const dirty = sofaReplay(2.3);
dirty.x = -1; dirty.items[0].taken = true; dirty.items.pop();
assert.equal(JSON.stringify(sofaReplay(2.3)), baseline, '快照 items 应每次独立还原');
assert.notEqual(sofaReplay(2.3).items, sofaReplay(2.3).items);

// 第 2 秒主动起跳；2.3 秒与中段应记住各自最近事件，而非只留最后一次。
const preJump = sofaReplay(2 - 1 / 60);
assert.deepEqual([preJump.grounded, preJump.jumpAge, preJump.landAge], [true, 99, 99]);
const atJump = sofaReplay(2);
assert.deepEqual([atJump.grounded, atJump.landAge, atJump.bellAge], [false, 99, 99]);
assert.ok(Math.abs(atJump.jumpAge) < 1e-9, '2 秒刚起跳 jumpAge 应为 0');
const at23 = sofaReplay(2.3);
assert.equal(at23.grounded, false);
assert.ok(Math.abs(at23.jumpAge - 0.3) < 1e-9, `2.3 秒 jumpAge 应为 0.3，实际 ${at23.jumpAge}`);
assert.equal(at23.landAge, 99);
assert.equal(at23.bellAge, 99);

// 逐帧扫描真实时间轴的事件，用来反查任意时刻的最近索引与 items。
const end = sofaReplay(1e6);
const finishTime = end.time;
assert.equal(end.status, 'won');
assert.equal(end.x, 900);
assert.ok(Math.abs(end.y - snowHeight(900)) < 1e-9);
assert.ok(Math.abs(end.finishAge - (1e6 - finishTime)) < 1e-6, '超时后 finishAge 应继续增长');
assert.equal(end.coins, originCoins.length, '自动回放应拾取全部金币');
assert.ok(end.items.filter((it) => it.type === 'coin').every((it) => it.taken), '终点金币应全部标记 taken');
assert.equal(end.shield, true, '累计金币应点亮守护星');
assert.equal(end.saves, 0, '自动通关不碰撞则无需抵消');
const endBoosts = end.items.filter((it) => it.type === 'boost' && it.taken).length;
assert.equal(end.score, 150 * end.flips + 100 * end.bells + 50 * endBoosts + 10 * end.coins, '回放总分应含每枚金币 +10');
const events = { jump: [], land: [], bell: [], pickup: [], coinPickup: [], finish: null };
let prev = sofaReplay(0);
for (let n = 1; n <= Math.ceil(finishTime * 60) + 2; n += 1) {
  const cur = sofaReplay(Math.min(n / 60, finishTime));
  if (cur.jumpAge < 1e-6 && prev.jumpAge > 1e-6) events.jump.push(cur.time);
  if (cur.landAge < 1e-6 && prev.landAge > 1e-6) events.land.push(cur.time);
  if (cur.bellAge < 1e-6 && prev.bellAge > 1e-6) events.bell.push(cur.time);
  let newCoins = 0;
  for (let k = 0; k < cur.items.length; k += 1) {
    if (!prev.items[k].taken && cur.items[k].taken) {
      events.pickup.push({ k, time: cur.time });
      if (cur.items[k].type === 'coin') { newCoins += 1; events.coinPickup.push({ k, time: cur.time }); }
    }
    assert.ok(!(prev.items[k].taken && !cur.items[k].taken), `t=${n / 60} 物件 ${k} 状态回退`);
  }
  assert.equal(cur.coins - prev.coins, newCoins, `t=${n / 60} 金币累计应与拾取同步`);
  assert.equal(cur.coins, cur.items.filter((it) => it.type === 'coin' && it.taken).length, `t=${n / 60} coins 应等于已拾取金币数`);
  assert.equal(typeof cur.shield, 'boolean');
  assert.equal(cur.saves, 0);
  assert.equal(cur.shield, cur.coins >= 10, `t=${n / 60} 守护星语义应与金币里程碑一致`);
  if (cur.status === 'won') { events.finish = finishTime; break; }
  assert.equal(cur.status, 'running');
  prev = cur;
}
assert.ok(events.finish !== null, '时间轴应通关');
assert.ok(events.jump.length >= 20 && events.land.length >= events.jump.length);
assert.equal(events.jump[0].toFixed(9), '2.000000000');
assert.equal(events.bell.length, end.bells);
assert.equal(events.coinPickup.length, end.coins, '回放应逐枚记录全部金币拾取');
assert.equal(events.coinPickup.length, end.items.filter((it) => it.type === 'coin').length);
assert.equal(events.pickup.length, end.items.filter((it) => it.taken).length);
for (const p of events.pickup) {
  assert.equal(sofaReplay(p.time).items[p.k].taken, true, '拾取时刻物件应已标记 taken');
  assert.equal(sofaReplay(p.time - 1 / 120).items[p.k].taken, false, '拾取前一帧物件应仍可见');
}

// 第一次落地：空翻加分、着地年龄与后续增长。
const landT = events.land[0];
const preLand = sofaReplay(landT - 0.02);
const land = sofaReplay(landT);
assert.deepEqual([preLand.grounded, preLand.landAge, preLand.flips], [false, 99, 0]);
assert.equal(land.grounded, true);
assert.ok(land.landAge < 1e-9 && land.flips >= 1 && land.score >= 150);
assert.ok(Math.abs(land.jumpAge - (landT - 2)) < 1e-6);
assert.ok(Math.abs(sofaReplay(landT + 0.25).landAge - 0.25) < 1e-6);

// 第一次收铃铛：bellAge 只随铃铛刷新，战利品 items 取自拾取时间。
const bellT = events.bell[0];
const preBell = sofaReplay(bellT - 1 / 120);
const bell = sofaReplay(bellT);
assert.deepEqual([preBell.bells, preBell.bellAge], [0, 99]);
assert.equal(bell.bells, 1);
assert.ok(bell.bellAge < 1e-9 && bell.score >= 100);
const firstBellX = Math.min(...origin.items.filter((it) => it.type === 'bell').map((it) => it.x));
const firstBell = origin.items.findIndex((it) => it.type === 'bell' && it.x === firstBellX);
assert.deepEqual([preBell.items[firstBell].taken, bell.items[firstBell].taken], [false, true]);
assert.ok(Math.abs(sofaReplay(bellT + 0.1).bellAge - 0.1) < 1e-6);

// 中段：三个年龄分别对应当前帧之前最近的起跳、落地、收铃。
const lastBefore = (list, t) => list.filter((v) => v <= t + 1e-9).at(-1);
const mid = finishTime / 2;
const midRun = sofaReplay(mid);
for (const [age, list, label] of [[midRun.jumpAge, events.jump, '起跳'], [midRun.landAge, events.land, '落地'], [midRun.bellAge, events.bell, '收铃']]) {
  const at = lastBefore(list, mid);
  assert.ok(at !== undefined, `中段应已有${label}`);
  assert.ok(age < 99 && Math.abs(age - (mid - at)) < 1e-6, `中段 ${label}年龄 ${age} 应约为 ${mid - at}`);
}

// 终点：到达瞬间 finishAge=0，之后画面冻结、finishAge 持续增长。
const atFinish = sofaReplay(finishTime);
assert.equal(atFinish.status, 'won');
assert.equal(atFinish.finishAge, 0);
const beforeFinish = sofaReplay(finishTime - 1e-4);
assert.deepEqual([beforeFinish.status, beforeFinish.finishAge], ['running', 99]);
const stripFinish = ({ finishAge, ...rest }) => rest;
const frozenA = sofaReplay(finishTime + 0.5);
const frozenB = sofaReplay(finishTime + 20);
assert.deepEqual(stripFinish(frozenA), stripFinish(frozenB), '冲线后除 finishAge 外应冻结');
assert.ok(Math.abs(frozenA.finishAge - 0.5) < 1e-9 && Math.abs(frozenB.finishAge - 20) < 1e-9);

// 任意秒数乱序拖动与重复调用结果一致，且始终复用同一条时间轴。
const times = [finishTime + 5, 2.3, -2, mid, 0, 41.0, 10.01, 2.0, finishTime, 30.2, finishTime - 0.001, 4.62, mid, 2.3];
const expected = times.map((t) => JSON.stringify(sofaReplay(t)));
const shuffled = [7, 2, 13, 0, 5, 10, 3, 12, 1, 8, 11, 4, 9, 6];
shuffled.forEach((idx) => assert.equal(JSON.stringify(sofaReplay(times[idx])), expected[idx], `乱序 t=${times[idx]} 状态不一致`));
assert.equal(JSON.stringify(sofaReplay(-7)), JSON.stringify(sofaReplay(0)));
assert.equal(context.__snowBuilds, 1, '多次乱序调用后仍应只有一条懒建时间轴');

// 回放复现：用同一套自动策略直接跑 createSnowRun，逐项核对中段与终点快照（含金币/守护星/抵消/分数/物件）。
const direct = context.createSnowRun();
const directStep = 1 / 60;
const sampleFrame = Math.floor(finishTime * 60 / 2);
let directMid = null;
for (let n = 1; direct.status === 'running' && n < 200000; n += 1) {
  if (n === 120) direct.jump();
  else if (direct.grounded && direct.stun === 0) {
    const next = direct.items.find((it) => (it.type === 'rock' || it.type === 'log') && it.x > direct.x - 0.8);
    if (next && next.x - direct.x <= direct.speed * 0.42) direct.jump();
  }
  direct.tick(directStep, !direct.grounded);
  if (n === sampleFrame) {
    directMid = { x: direct.x, y: direct.y, speed: direct.speed, angle: direct.angle, grounded: direct.grounded, time: direct.time, score: direct.score, bells: direct.bells, coins: direct.coins, shield: direct.shield, saves: direct.saves, flips: direct.flips, gap: direct.gap, stun: direct.stun, status: direct.status, items: direct.items.map((it) => ({ x: it.x, y: it.y, type: it.type, taken: it.taken })) };
  }
}
assert.equal(direct.status, 'won', '直接策略应通关');
const replayMid = sofaReplay(sampleFrame / 60);
for (const key of ['x', 'y', 'speed', 'angle', 'grounded', 'time', 'score', 'bells', 'coins', 'shield', 'saves', 'flips', 'gap', 'stun', 'status']) {
  assert.equal(replayMid[key], directMid[key], `中段回放字段 ${key} 与直接策略不一致`);
}
assert.equal(JSON.stringify(replayMid.items), JSON.stringify(directMid.items), '中段回放物件应与直接策略一致');
for (const key of ['status', 'x', 'y', 'speed', 'angle', 'grounded', 'time', 'score', 'bells', 'coins', 'shield', 'saves', 'flips', 'gap', 'stun']) {
  assert.equal(end[key], direct[key], `终点回放字段 ${key} 与直接策略不一致`);
}
assert.equal(JSON.stringify(end.items), JSON.stringify(direct.items), '终点回放物件应与直接策略一致');
const boostPickupCount = events.pickup.filter((p) => end.items[p.k].type === 'boost').length;
assert.equal(boostPickupCount, 4, '原加速物拾取数应保持');
assert.equal(events.pickup.filter((p) => end.items[p.k].type === 'bell').length, 22, '原铃铛拾取数应保持');
console.log(`沙发回放回归通过：通关 ${finishTime.toFixed(3)}s，${events.jump.length} 跳/${events.land.length} 落/${events.bell.length} 铃/${events.coinPickup.length} 金币/${events.pickup.length} 拾取，分数 ${end.score}/守护星 ${end.shield}/抵消 ${end.saves}；2.3s 跳龄 ${at23.jumpAge.toFixed(3)}，中段 ${mid.toFixed(3)}s 跳/落/铃龄 ${midRun.jumpAge.toFixed(3)}/${midRun.landAge.toFixed(3)}/${midRun.bellAge.toFixed(3)}。`);
