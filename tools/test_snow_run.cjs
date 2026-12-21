'use strict';
// 《雪夜下山》纯逻辑回归：地形、跳跃/空翻、收集、金币与守护星、碰撞、输赢、帧率与重开。
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'docs', '圣诞小屋', '雪道.js'), 'utf8'), context, { filename: '雪道.js' });
const { snowHeight, createSnowRun } = context;
assert.equal(typeof snowHeight, 'function');
assert.equal(typeof createSnowRun, 'function');

const slopeAt = (x) => (snowHeight(x + 1e-4) - snowHeight(x - 1e-4)) / 2e-4;
const groundAngle = (x) => Math.atan(slopeAt(x));
let minSlope = Infinity, maxSlope = -Infinity, maxStep = 0, prevH = snowHeight(0);
for (let x = 0; x <= 900; x += 0.25) {
  const h = snowHeight(x), s = (snowHeight(x + 1e-3) - snowHeight(x - 1e-3)) / 2e-3;
  assert.ok(Number.isFinite(h) && Number.isFinite(s));
  minSlope = Math.min(minSlope, s); maxSlope = Math.max(maxSlope, s);
  maxStep = Math.max(maxStep, Math.abs(h - prevH)); prevH = h;
}
assert.ok(minSlope > -0.23 && maxSlope < 0.56, `雪面导数越界 ${minSlope}..${maxSlope}`);
assert.ok(minSlope < -0.18 && maxSlope > 0.5, '雪面应同时有缓坡与起伏');
assert.ok(maxStep < 0.2, '雪面应连续');
assert.ok(Math.abs((snowHeight(900) - snowHeight(0)) / 900 - 0.16) < 0.01, '平均坡度应约 0.16');
assert.equal(snowHeight(0), 0);

function expectInit(r) {
  assert.equal(r.length, 900);
  assert.equal(r.x, 0);
  assert.equal(r.y, snowHeight(0));
  assert.equal(r.speed, 12);
  assert.ok(Math.abs(r.angle - groundAngle(0)) < 1e-6);
  assert.equal(r.grounded, true);
  assert.equal(r.time, 0);
  assert.equal(r.score, 0);
  assert.equal(r.bells, 0);
  assert.equal(r.coins, 0);
  assert.equal(r.shield, false);
  assert.equal(r.saves, 0);
  assert.equal(r.flips, 0);
  assert.equal(r.gap, 28);
  assert.equal(r.stun, 0);
  assert.equal(r.status, 'running');
  assert.ok(Array.isArray(r.items) && r.items.length > 20);
  for (const t of ['rock', 'log', 'bell', 'boost', 'coin']) assert.ok(r.items.some((it) => it.type === t), '缺少 ' + t);
  for (const it of r.items) {
    assert.deepEqual(Object.keys(it).sort(), ['taken', 'type', 'x', 'y']);
    assert.ok((it.type === 'coin' ? it.x > 0 : it.x > 60) && it.x < 900 && it.taken === false);
    if (it.type === 'rock' || it.type === 'log') assert.equal(it.y, snowHeight(it.x));
    else assert.ok(it.y < snowHeight(it.x), '收集物应悬在雪面上方');
  }
  const obs = r.items.filter((it) => it.type === 'rock' || it.type === 'log');
  for (let i = 1; i < obs.length; i++) assert.ok(obs[i].x - obs[i - 1].x >= 20, '障碍间距不足');
  expectCoinLayout(r);
}

// 金币布局：约 55~75 枚、每串 5 枚、开场 15 米内先出现，沿地串与越障弧线串交替且避开铃铛和加速物。
function expectCoinLayout(r) {
  const coins = r.items.filter((it) => it.type === 'coin');
  assert.ok(coins.length >= 55 && coins.length <= 75, `金币总数越界 ${coins.length}`);
  assert.equal(coins.length % 5, 0, '金币应按 5 枚一串');
  for (let i = 1; i < coins.length; i++) assert.ok(coins[i].x - coins[i - 1].x > 1, '金币间距过小或顺序错误');
  const groups = [];
  for (const coin of coins) {
    const cur = groups[groups.length - 1];
    if (!cur || coin.x - cur[cur.length - 1].x > 5) groups.push([coin]);
    else cur.push(coin);
  }
  assert.ok(groups.length >= 11 && groups.length <= 15, `金币串数 ${groups.length}`);
  for (const g of groups) assert.equal(g.length, 5, '每串应为 5 枚');
  const hazards = r.items.filter((it) => it.type === 'rock' || it.type === 'log');
  const others = r.items.filter((it) => it.type === 'bell' || it.type === 'boost');
  const coinArc = new Map();
  let prevKind = '';
  groups.forEach((g, gi) => {
    const hs = g.map((it) => snowHeight(it.x) - it.y);
    const ground = hs.every((h) => Math.abs(h - 0.82) < 1e-9);
    const arc = hs.every((h) => h > 2.58) && hs[2] > hs[1] && hs[1] > hs[0] && hs[2] > hs[3] && hs[3] > hs[4];
    assert.ok(ground || arc, `第 ${gi} 串既非沿地也非越障弧线: ${hs.map((h) => h.toFixed(2))}`);
    const kind = ground ? 'ground' : 'arc';
    assert.notEqual(kind, prevKind, `第 ${gi} 串未交替`);
    if (gi === 0) assert.equal(kind, 'ground', '首串应沿地出现在开场前 15 米');
    prevKind = kind;
    if (arc) {
      const center = g[2];
      const ob = hazards.find((it) => Math.abs(it.x - center.x) < 1e-9);
      assert.ok(ob && g[0].x < ob.x && ob.x < g[4].x, `弧线串未越过障碍 ${center.x}`);
      assert.ok(!r.items.some((it) => it.type === 'bell' && Math.abs(it.x - center.x) < 1), `弧线不应遮挡高铃 ${center.x}`);
      for (const it of g) coinArc.set(it, ob.x);
    }
  });
  assert.equal(groups[0].filter((it) => it.x <= 15).length, 5, '开场前 15 米应出现首串金币');
  for (const c of coins) {
    for (const o of others) assert.ok(Math.abs(c.x - o.x) >= 2, `金币 ${c.x} 距 ${o.type} ${o.x} 过近`);
    for (const o of hazards) {
      if (Math.abs(c.x - o.x) < 2.5) assert.equal(coinArc.get(c), o.x, `金币 ${c.x} 遮挡障碍 ${o.x}`);
    }
  }
}

function runAutopilot(r, dt) {
  for (let n = 0; n < 200000 && r.status === 'running'; n++) {
    const next = r.items.find((it) => (it.type === 'rock' || it.type === 'log') && it.x > r.x - 0.8);
    if (r.grounded && r.stun === 0 && next && next.x - r.x <= r.speed * 0.42) r.jump();
    r.tick(dt, !r.grounded);
  }
}

const fresh = createSnowRun();
expectInit(fresh);

// 普通短跳：不翻转、贴地恢复。
fresh.jump();
fresh.tick(0.1, false);
assert.equal(fresh.grounded, false);
assert.ok(fresh.y < snowHeight(fresh.x));
for (let i = 0; i < 200 && !fresh.grounded; i++) fresh.tick(1 / 60, false);
assert.equal(fresh.grounded, true);
assert.equal(fresh.flips, 0);
assert.ok(Math.abs(fresh.y - snowHeight(fresh.x)) < 1e-9);
assert.ok(Math.abs(fresh.angle - groundAngle(fresh.x)) < 1e-6);

// 长按空翻约 0.8 秒一圈，松开回正，安全落地加速加分。
const flipper = createSnowRun();
flipper.jump();
flipper.tick(0.8, true);
assert.equal(flipper.grounded, false);
flipper.tick(0.02, false);
for (let i = 0; i < 200 && !flipper.grounded; i++) flipper.tick(1 / 60, false);
assert.equal(flipper.grounded, true);
assert.equal(flipper.flips, 1);
assert.ok(flipper.speed > 12);
assert.ok(flipper.score >= 150);
assert.equal(flipper.score, 150 * flipper.flips + 10 * flipper.coins, '空翻加分与金币加分应分开累计');
assert.ok(Math.abs(flipper.angle - groundAngle(flipper.x)) < 1e-6);
const half = createSnowRun();
half.jump();
half.tick(0.4, true);
half.tick(0.05, false);
for (let i = 0; i < 200 && !half.grounded; i++) half.tick(1 / 60, false);
assert.equal(half.flips, 0, '未满一圈不应计翻转');
assert.equal(half.score, 10 * half.coins, '未计翻转时分数只来自途中金币');
assert.equal(half.speed, 12);

// 收集铃铛、金币与加速物。
const collector = createSnowRun();
collector.tick(6, false);
assert.equal(collector.bells, 1);
assert.equal(collector.coins, 5);
assert.equal(collector.score, 100 + 10 * collector.coins);
assert.equal(collector.shield, false);
assert.equal(collector.items.find((it) => it.type === 'bell').taken, true);
const wallet = createSnowRun();
for (let i = 0; i < 300 && wallet.coins < 5; i++) wallet.tick(1 / 60, false);
assert.equal(wallet.coins, 5, '开场沿地应能拾取首串 5 枚金币');
assert.equal(wallet.score, 50, '每枚金币应加 10 分');
assert.equal(wallet.shield, false, '未累计 10 枚不应点亮守护星');
assert.equal(wallet.saves, 0);
const fast = createSnowRun();
for (let i = 0; i < 600 && fast.x < 100; i++) {
  const next = fast.items.find((it) => (it.type === 'rock' || it.type === 'log') && it.x > fast.x - 0.8);
  if (fast.grounded && next && next.x - fast.x <= fast.speed * 0.42) fast.jump();
  fast.tick(1 / 60, !fast.grounded);
}
assert.equal(fast.items.find((it) => it.type === 'boost').taken, true);
assert.ok(fast.speed > 12, '加速物应提升速度');
assert.ok(fast.speed <= 24);

// 无人操作：碰撞减速丢间距但不立即死，最终被雪浪追上判负并冻结。
const loser = createSnowRun();
let hitInfo = null;
for (let n = 0; n < 200000 && loser.status === 'running'; n++) {
  const before = { speed: loser.speed, gap: loser.gap };
  loser.tick(1 / 60, false);
  if (!hitInfo && loser.stun > 0) {
    hitInfo = { before, speed: loser.speed, gap: loser.gap, status: loser.status };
  }
}
assert.ok(hitInfo, '无人操作应撞上障碍');
assert.equal(hitInfo.status, 'running', '首次碰撞不应直接死');
assert.ok(hitInfo.speed < hitInfo.before.speed, '碰撞应减速');
assert.ok(hitInfo.gap < hitInfo.before.gap, '碰撞应丢间距');
assert.ok(hitInfo.gap > 0);
assert.equal(loser.status, 'lost');
assert.ok(loser.x < 900);
assert.equal(loser.gap, 0);
assert.ok(loser.coins >= 10 && loser.saves >= 1, '无操作途中也会攒金币并由守护星抵消碰撞');
const lostSnap = JSON.stringify(loser);
loser.tick(1, false); loser.tick(1, true); loser.jump();
assert.equal(JSON.stringify(loser), lostSnap, '失败后应冻结');
assert.equal(loser.tick(0, false), loser);
const badDt = createSnowRun();
badDt.tick(-1, false); badDt.tick(NaN, false);
assert.equal(badDt.time, 0);

// 守护星：每累计 10 枚点亮、布尔不叠加；抵消下一次碰撞不减速不扣间距并计 saves，消耗后可再点亮，无星碰撞照旧。
const guard = createSnowRun();
const guardLog = { coins10: null, coins20: null, coins25: null, coins30: null, consumed: [], normal: null };
for (let n = 0; n < 200000 && guard.status === 'running' && !guardLog.normal; n++) {
  const next = guard.items.find((it) => (it.type === 'rock' || it.type === 'log') && it.x > guard.x - 0.8);
  if (guard.grounded && guard.stun === 0 && next && next.x - guard.x <= guard.speed * 0.42 && (next.x === 78 || next.x === 119)) guard.jump();
  const before = { coins: guard.coins, shield: guard.shield, saves: guard.saves, speed: guard.speed, gap: guard.gap, stun: guard.stun };
  guard.tick(1 / 60, !guard.grounded);
  if (guard.coins === 10 && !guardLog.coins10) guardLog.coins10 = { shield: guard.shield, saves: guard.saves };
  if (guard.coins === 20 && !guardLog.coins20) guardLog.coins20 = { shield: guard.shield, saves: guard.saves };
  if (guard.coins === 25 && !guardLog.coins25) guardLog.coins25 = { shield: guard.shield, saves: guard.saves };
  if (guard.coins === 30 && !guardLog.coins30) guardLog.coins30 = { shield: guard.shield, saves: guard.saves };
  if (guard.saves > before.saves) {
    const ob = guard.items.find((it) => (it.type === 'rock' || it.type === 'log') && it.taken && Math.abs(it.x - guard.x) < 3);
    guardLog.consumed.push({
      x: guard.x, coins: guard.coins, savesBefore: before.saves, savesAfter: guard.saves,
      shieldBefore: before.shield, shieldAfter: guard.shield, stunAfter: guard.stun,
      speedBefore: before.speed, speedAfter: guard.speed, gapBefore: before.gap, gapAfter: guard.gap,
      obstacleX: ob ? ob.x : null, obstacleTaken: !!ob
    });
  }
  if (guard.stun > 0 && before.stun === 0) {
    const ob = guard.items.find((it) => (it.type === 'rock' || it.type === 'log') && it.taken && Math.abs(it.x - guard.x) < 3);
    guardLog.normal = {
      x: guard.x, coins: guard.coins, shield: guard.shield, savesBefore: before.saves, savesAfter: guard.saves,
      speedBefore: before.speed, speedAfter: guard.speed, gapBefore: before.gap, gapAfter: guard.gap,
      stun: guard.stun, obstacleX: ob ? ob.x : null
    };
  }
}
assert.deepEqual(guardLog.coins10, { shield: true, saves: 0 }, '第 10 枚应点亮守护星');
assert.deepEqual(guardLog.coins20, { shield: true, saves: 0 }, '第 20 枚时守护星仍为布尔不可叠加');
assert.deepEqual(guardLog.coins25, { shield: true, saves: 0 }, '抵消前守护星保持点亮');
assert.equal(guardLog.consumed.length, 2, '应两次抵消碰撞');
const first = guardLog.consumed[0];
assert.equal(first.coins, 25);
assert.equal(first.obstacleX, 163);
assert.equal(first.obstacleTaken, true, '被抵消的障碍应标记 taken');
assert.deepEqual([first.shieldBefore, first.shieldAfter], [true, false], '抵消后守护星熄灭');
assert.deepEqual([first.savesBefore, first.savesAfter], [0, 1], 'saves 应加一');
assert.equal(first.stunAfter, 0, '抵消不应眩晕');
assert.ok(first.speedAfter > first.speedBefore * 0.95, '抵消不应掉速');
assert.ok(first.gapAfter >= first.gapBefore - 0.01, '抵消不应扣间距');
assert.deepEqual(guardLog.coins30, { shield: true, saves: 1 }, '消耗后新累计 10 枚应重新点亮');
const second = guardLog.consumed[1];
assert.equal(second.coins, 30);
assert.equal(second.obstacleX, 201);
assert.equal(second.obstacleTaken, true);
assert.deepEqual([second.shieldBefore, second.shieldAfter], [true, false]);
assert.deepEqual([second.savesBefore, second.savesAfter], [1, 2]);
assert.equal(second.stunAfter, 0);
assert.ok(second.speedAfter > second.speedBefore * 0.95);
assert.ok(second.gapAfter >= second.gapBefore - 0.01);
assert.ok(guardLog.normal, '无星时应恢复普通碰撞');
assert.equal(guardLog.normal.obstacleX, 242);
assert.equal(guardLog.normal.coins, 30, '两次抵消之间未跨过新的 10 枚节点');
assert.deepEqual([guardLog.normal.shield, guardLog.normal.savesBefore, guardLog.normal.savesAfter], [false, 2, 2], '无星碰撞不计 saves');
assert.ok(guardLog.normal.stun > 0, '无星碰撞应眩晕');
assert.ok(guardLog.normal.speedAfter < guardLog.normal.speedBefore * 0.6, '无星碰撞应掉速');
assert.ok(guardLog.normal.gapAfter < guardLog.normal.gapBefore - 5, '无星碰撞应扣间距');
guard.reset();
expectInit(guard);

// 有挑战的通关：自动跳跃/空翻玩家能通过，并冻结结算。
const winner = createSnowRun();
runAutopilot(winner, 1 / 60);
assert.equal(winner.status, 'won');
assert.equal(winner.x, 900);
assert.equal(winner.y, snowHeight(900));
assert.ok(winner.time > 0 && winner.time < 200);
assert.equal(winner.bells, 22);
assert.ok(winner.flips >= 20);
assert.ok(winner.speed > 20 && winner.speed <= 24);
assert.ok(winner.score > 1000);
const totalCoins = winner.items.filter((it) => it.type === 'coin').length;
const takenBoosts = winner.items.filter((it) => it.type === 'boost' && it.taken).length;
assert.ok(totalCoins >= 55 && totalCoins <= 75);
assert.equal(winner.coins, totalCoins, '自动路线应拾取全部金币');
assert.ok(winner.items.filter((it) => it.type === 'coin').every((it) => it.taken), '全部金币应标记 taken');
assert.equal(winner.shield, true, '通关时累计金币应点亮守护星');
assert.equal(winner.saves, 0, '自动通关不碰撞则无需抵消');
assert.equal(winner.score, 150 * winner.flips + 100 * winner.bells + 50 * takenBoosts + 10 * winner.coins, '总分应含每枚金币 +10');
const wonSnap = JSON.stringify(winner);
winner.tick(1, true); winner.jump();
assert.equal(JSON.stringify(winner), wonSnap, '通关后应冻结');

// 帧率一致性与重开。
const rates = [1 / 30, 1 / 60, 1 / 120].map((dt) => {
  const r = createSnowRun();
  runAutopilot(r, dt);
  assert.equal(r.status, 'won', '帧率 ' + dt + ' 应可通关');
  return [r.status, r.bells, r.flips, r.score, r.time, r.coins, r.shield, r.saves];
});
assert.deepEqual(rates[1].slice(0,4), rates[2].slice(0,4), '60/120fps 结果应一致');
assert.equal(rates[0][0], 'won');
assert.equal(rates[0][1], 22);
assert.ok(Math.abs(rates[0][3] - rates[1][3]) <= 150, '30fps 与 60fps 结果应接近');
assert.ok(Math.abs(rates[1][4] - rates[2][4]) <= 1/60);
for (const rt of rates) {
  assert.equal(rt[5], totalCoins, '各帧率应拾取全部金币');
  assert.equal(rt[6], true);
  assert.equal(rt[7], 0);
}
const again = createSnowRun();
assert.notEqual(again.items, fresh.items);
again.reset();
expectInit(again);
const summary = `导数 ${minSlope.toFixed(3)}..${maxSlope.toFixed(3)}，通关 ${winner.time.toFixed(2)}s/分数 ${winner.score}/铃铛 ${winner.bells}/金币 ${winner.coins}/守护星 ${winner.shield}/抵消 ${winner.saves}/翻转 ${winner.flips}`;
winner.reset();
expectInit(winner);
assert.equal(winner.items.some((it) => it.taken), false);
console.log('雪道回归通过：' + summary + '。');
