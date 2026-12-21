'use strict';

// 离线交通时序回归：只用 Node 标准库，在无窗后台直接运行。
// 运行：node docs/圣诞小屋/街区外景/交通回归.cjs
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const CYCLE = 24;
const CROSSINGS = [-49, -25, 10, 47];
const CROSS_HALF = 2;
const CAR_LENGTH = 3.6;
const CAR_HALF = CAR_LENGTH / 2;
const CAR_Z = 26.8;
const ROAD_MIN = 25;
const ROAD_MAX = 28.6;
const EPS = 1e-6;
const CYCLES = 4;
const DT = 1 / 16;
const MAX_ACCEL = 20;
const FOCUS = 65;
const CORE = 60;
const PED_START = 1.21;
const PED_STAGGER = 0.15;
const PED_DURATION = 5.98;
const PED_TRAVEL = 6.6;
const PED_HALF_TRAVEL = PED_TRAVEL / 2;
const MIN_PED_GAP = Math.min(...CROSSINGS.slice(1).map((c, i) => c - CROSSINGS[i]));

const sourcePath = path.join(__dirname, '信号时序.js');
if (!fs.existsSync(sourcePath)) {
  console.error(`缺少同目录 信号时序.js：${sourcePath}`);
  process.exit(1);
}

const sandbox = {};
vm.runInNewContext(fs.readFileSync(sourcePath, 'utf8'), sandbox, { filename: sourcePath });
if (typeof sandbox.streetCycle !== 'function') {
  console.error('信号时序.js 未提供全局函数 streetCycle(t)');
  process.exit(1);
}
const streetCycle = sandbox.streetCycle;

const near = (a, b, tol = EPS) => Math.abs(a - b) <= tol;

// 对照真正送入街区烘焙的路面几何，防止白条与过街方向平行。
const ground = [];
// 侧巷材质和灯笼不参与路面取样。
sandbox.timber = sandbox.cedar = sandbox.slate = 'unused';
sandbox.lantern06 = () => {};
vm.runInNewContext(fs.readFileSync(path.join(__dirname, '街灯与车流.js'), 'utf8'), sandbox);
sandbox.districtGround({
  box(x, y, z, w, h, d, color) {
    if (color === '#fff8e7' && z >= ROAD_MIN && z <= ROAD_MAX) ground.push({x, z, w, d});
  },
  detail() {}, soft() {}, cone() {},
});
for (const x of CROSSINGS) {
  const bars = ground.filter(b => near(b.x, x)).sort((a, b) => a.z - b.z);
  assert.equal(bars.length, 6, '每处人行横道有六道横纹');
  for (const [i, b] of bars.entries()) {
    assert.ok(near(b.w, 3.54) && b.w > b.d, '白条长边沿车道，覆盖人行通道净宽');
    assert.ok(b.z - b.d / 2 > ROAD_MIN && b.z + b.d / 2 < ROAD_MAX, '不压路缘');
    assert.ok(near(b.z + bars[bars.length - 1 - i].z, CAR_Z * 2), '两侧留白对称');
    if (i) assert.ok(near(b.z - bars[i - 1].z, 2 * b.d), '横纹与间隙等宽');
  }
  assert.ok(ground.some(b => near(b.x, x - 3) && b.d > b.w), '来车一侧保留横向停止线');
}
const fmt = (t) => Number(t.toFixed(6));
const phaseOf = (t) => {
  const p = ((t % CYCLE) + CYCLE) % CYCLE;
  return near(p, CYCLE, 1e-9) ? 0 : p;
};
const inGreenPhase = (p) => p >= 9 && p < 21;
const inRoad = (z) => z > ROAD_MIN + EPS && z < ROAD_MAX - EPS;

function expectedSignals(p) {
  return {
    light: inGreenPhase(p) ? 'green' : (p >= 21 && p < 23 ? 'amber' : 'red'),
    walk: p >= 1 && p < 8,
  };
}

function normalize(raw, t) {
  const where = `t=${fmt(t)}`;
  assert.ok(raw !== null && typeof raw === 'object', `${where}: 返回值必须是对象`);
  assert.ok(['red', 'amber', 'green'].includes(raw.light), `${where}: light 非法 (${String(raw.light)})`);
  assert.equal(typeof raw.walk, 'boolean', `${where}: walk 必须是布尔值`);
  assert.ok(Array.isArray(raw.crossings), `${where}: crossings 必须是数组`);
  assert.deepEqual(Array.from(raw.crossings), CROSSINGS, `${where}: crossings 必须为 ${CROSSINGS.join(',')}`);
  assert.ok(Array.isArray(raw.cars), `${where}: cars 必须是数组`);
  assert.ok(Array.isArray(raw.people), `${where}: people 必须是数组`);

  const cars = Array.from(raw.cars, (car, i) => {
    assert.ok(car !== null && typeof car === 'object', `${where}: cars[${i}] 必须是对象`);
    assert.ok(Number.isFinite(car.x), `${where}: cars[${i}].x 必须是有限数`);
    assert.ok(Number.isFinite(car.speed), `${where}: cars[${i}].speed 必须是有限数`);
    assert.ok(car.speed >= -EPS, `${where}: cars[${i}].speed 不得为负 (${car.speed})`);
    if (car.z !== undefined) {
      assert.ok(Number.isFinite(car.z) && near(car.z, CAR_Z), `${where}: cars[${i}].z 应为 ${CAR_Z}`);
    }
    return { x: car.x, speed: car.speed };
  });

  const people = Array.from(raw.people, (person, i) => {
    assert.ok(person !== null && typeof person === 'object', `${where}: people[${i}] 必须是对象`);
    assert.ok(Number.isFinite(person.x), `${where}: people[${i}].x 必须是有限数`);
    assert.ok(Number.isFinite(person.z), `${where}: people[${i}].z 必须是有限数`);
    assert.ok(person.dir === -1 || person.dir === 1, `${where}: people[${i}].dir 必须为 ±1`);
    return { x: person.x, z: person.z, dir: person.dir };
  });

  return { light: raw.light, walk: raw.walk, cars, people, crossings: Array.from(raw.crossings) };
}

function read(t) {
  let raw;
  try {
    raw = streetCycle(t);
  } catch (error) {
    assert.fail(`t=${fmt(t)}: streetCycle 调用抛错: ${error && error.stack ? error.stack : error}`);
  }
  return normalize(raw, t);
}

const pedStartAt = (i) => PED_START + i * PED_STAGGER;
const pedDir = (turn, i) => ((turn + i) % 2 === 0 ? -1 : 1);
const pedStartZ = (dir) => CAR_Z - dir * PED_HALF_TRAVEL;
const pedEndZ = (dir) => CAR_Z + dir * PED_HALF_TRAVEL;

function personAt(snapshot, i, t) {
  const person = snapshot.people[i];
  assert.ok(person, `t=${fmt(t)}: 缺少斑马线 ${i} 的行人 (people.length=${snapshot.people.length})`);
  return person;
}

function checkSignals(s, t) {
  const p = phaseOf(t);
  const want = expectedSignals(p);
  const where = `t=${fmt(t)} (相位 ${fmt(p)})`;
  assert.equal(s.light, want.light, `${where}: 车灯应为 ${want.light}，实际 ${s.light}`);
  assert.equal(s.walk, want.walk, `${where}: 人行信号应为 ${want.walk}，实际 ${s.walk}`);
  assert.ok(!(s.walk && s.light !== 'red'), `${where}: 人行绿灯与车灯 ${s.light} 互斥失败`);
  assert.ok(!(s.walk && s.light === 'green'), `${where}: 人行与车行同时绿灯`);
  if (!inGreenPhase(p)) {
    for (const [i, car] of s.cars.entries()) {
      assert.ok(near(car.speed, 0, EPS), `${where}: 非车绿相位 cars[${i}].speed 应为 0 (${car.speed})`);
    }
  }
}

function checkSpacing(s, t) {
  const sorted = [...s.cars].sort((a, b) => a.x - b.x);
  for (let i = 1; i < sorted.length; i++) {
    const gap = sorted[i].x - sorted[i - 1].x;
    assert.ok(gap >= CAR_LENGTH - EPS,
      `t=${fmt(t)}: 车辆重叠/追尾，x=${sorted[i - 1].x} 与 ${sorted[i].x} 间距 ${gap} < 车长 ${CAR_LENGTH}`);
  }
}

function checkCrosswalks(s, t) {
  const where = `t=${fmt(t)}`;
  const green = inGreenPhase(phaseOf(t));
  for (const car of s.cars) {
    for (const c of CROSSINGS) {
      const overlap = car.x + CAR_HALF > c - CROSS_HALF + EPS
        && car.x - CAR_HALF < c + CROSS_HALF - EPS;
      if (!overlap) continue;
      assert.ok(green && car.speed > EPS,
        `${where}: 车辆在非行驶状态侵入斑马线 ${c}±${CROSS_HALF} (x=${car.x}, speed=${car.speed})`);
    }
  }
}

function checkPeople(s, t) {
  const where = `t=${fmt(t)}`;
  for (const person of s.people) {
    if (!inRoad(person.z)) continue;
    assert.equal(s.walk, true, `${where}: 人行相位关闭时行人仍在车道 (x=${person.x}, z=${person.z})`);
    assert.equal(s.light, 'red', `${where}: 行人进入车道时车灯必须为红`);
    const nearest = Math.min(...CROSSINGS.map((c) => Math.abs(person.x - c)));
    assert.ok(nearest <= CROSS_HALF + EPS,
      `${where}: 行人在车道内但偏离斑马线半宽 ${CROSS_HALF} 米 (x=${person.x})`);
    for (const car of s.cars) {
      const clear = person.x <= car.x - CAR_HALF - EPS || person.x >= car.x + CAR_HALF + EPS;
      assert.ok(clear, `${where}: 人车横向未分离，行人 x=${person.x}，车辆 x=${car.x}`);
    }
  }
}

function checkSnapshot(s, t) {
  checkSignals(s, t);
  checkSpacing(s, t);
  checkCrosswalks(s, t);
  checkPeople(s, t);
}

function checkPedSpacing(snapshot, t) {
  for (let i = 0; i < snapshot.people.length; i++) {
    for (let j = i + 1; j < snapshot.people.length; j++) {
      const a = snapshot.people[i];
      const b = snapshot.people[j];
      const gap = Math.hypot(a.x - b.x, a.z - b.z);
      assert.ok(gap >= MIN_PED_GAP - EPS,
        `t=${fmt(t)}: 过街者 ${i}/${j} 间距 ${gap} m < 斑马线最小中心距 ${MIN_PED_GAP} m`);
      stats.minPedGap = Math.min(stats.minPedGap, gap);
      stats.pedPairChecks++;
    }
  }
}

function matchCars(prev, curr, dt) {
  const candidates = [];
  prev.cars.forEach((a, i) => {
    curr.cars.forEach((b, j) => {
      const predicted = a.x + a.speed * dt;
      const error = Math.abs(b.x - predicted);
      if (error <= 0.6) candidates.push({ i, j, error });
    });
  });
  candidates.sort((a, b) => a.error - b.error);
  const usedPrev = new Set();
  const usedNext = new Set();
  const pairs = [];
  for (const candidate of candidates) {
    if (usedPrev.has(candidate.i) || usedNext.has(candidate.j)) continue;
    usedPrev.add(candidate.i);
    usedNext.add(candidate.j);
    pairs.push({ a: prev.cars[candidate.i], b: curr.cars[candidate.j] });
  }
  return {
    pairs,
    unmatchedPrev: prev.cars.filter((_, i) => !usedPrev.has(i)),
    unmatchedNext: curr.cars.filter((_, j) => !usedNext.has(j)),
  };
}

const stats = {
  snapshots: 0,
  matchedTransitions: 0,
  movingTransitions: 0,
  maxSpeedStep: 0,
  maxAbsDxError: 0,
  pedCrossings: 0,
  pedBoundaryChecks: 0,
  pedSeamChecks: 0,
  pedRedChecks: 0,
  pedPairChecks: 0,
  minPedGap: Infinity,
};

// 1. 纯函数/确定性抽查。
for (const t of [0, 5.75, 9, 10.5, 21, 22.25, 31.5, 55.9375, 72]) {
  assert.deepEqual(read(t), read(t), `t=${fmt(t)}: streetCycle 同输入应返回相同结果`);
}

// 2. 四轮信号表边界精确检查（含边界前后 0.001 秒）。
const d = 1e-3;
const boundaryCases = [
  [0, 'red', false],
  [1 - d, 'red', false], [1, 'red', true], [1 + d, 'red', true],
  [8 - d, 'red', true], [8, 'red', false], [8 + d, 'red', false],
  [9 - d, 'red', false], [9, 'green', false], [9 + d, 'green', false],
  [21 - d, 'green', false], [21, 'amber', false], [21 + d, 'amber', false],
  [23 - d, 'amber', false], [23, 'red', false], [23 + d, 'red', false],
  [24 - d, 'red', false],
];
for (let cycle = 0; cycle < CYCLES; cycle++) {
  for (const [p, light, walk] of boundaryCases) {
    const t = cycle * CYCLE + p;
    if (t < 0) continue;
    const s = read(t);
    assert.equal(s.light, light, `t=${fmt(t)}: 边界车灯应为 ${light}，实际 ${s.light}`);
    assert.equal(s.walk, walk, `t=${fmt(t)}: 边界人行应为 ${walk}，实际 ${s.walk}`);
    checkSnapshot(s, t);
  }
  const cycleStart = (cycle + 1) * CYCLE;
  const s0 = read(cycleStart);
  assert.equal(s0.light, 'red', `t=${cycleStart}: 周期起点车灯应为红`);
  assert.equal(s0.walk, false, `t=${cycleStart}: 周期起点人行应为关`);
  checkSnapshot(s0, cycleStart);
}

// 3. 多轮四分之一秒栅格：信号、互斥、间距、斑马线、人车分离。
const GRID = 0.25;
const gridSteps = Math.round((CYCLES * CYCLE) / GRID);
for (let i = 0; i <= gridSteps; i++) {
  const t = i * GRID;
  const s = read(t);
  checkSnapshot(s, t);
  stats.snapshots++;
}

// 4. 细步长（1/16 秒）连续跟踪：多轮、移动窗口、速度连续、位移一致、防追尾、站外出现/消失。
for (let cycle = 0; cycle < CYCLES; cycle++) {
  const cycleStart = cycle * CYCLE;
  const steps = Math.round(CYCLE / DT);
  const tracker = CROSSINGS.map(() => ({ minZ: Infinity, maxZ: -Infinity, inRoad: false }));
  let prev = read(cycleStart);
  let prevT = cycleStart;
  let cycleMoved = false;
  checkSnapshot(prev, prevT);

  const notePeople = (snapshot) => {
    for (const person of snapshot.people) {
      let best = -1;
      let bestDist = Infinity;
      CROSSINGS.forEach((c, idx) => {
        const dist = Math.abs(person.x - c);
        if (dist < bestDist) {
          bestDist = dist;
          best = idx;
        }
      });
      if (bestDist > CROSS_HALF + EPS) continue;
      const item = tracker[best];
      item.minZ = Math.min(item.minZ, person.z);
      item.maxZ = Math.max(item.maxZ, person.z);
      if (inRoad(person.z)) item.inRoad = true;
    }
  };
  notePeople(prev);

  for (let step = 1; step <= steps; step++) {
    const t = cycleStart + step * DT;
    const curr = read(t);
    checkSnapshot(curr, t);
    notePeople(curr);
    stats.snapshots++;

    const { pairs, unmatchedPrev, unmatchedNext } = matchCars(prev, curr, DT);
    for (const car of unmatchedPrev) {
      assert.ok(Math.abs(car.x) > CORE,
        `t=${fmt(prevT)}→${fmt(t)}: 焦点区车辆在 x=${car.x} 处凭空消失`);
    }
    for (const car of unmatchedNext) {
      assert.ok(Math.abs(car.x) > CORE,
        `t=${fmt(prevT)}→${fmt(t)}: 焦点区车辆在 x=${car.x} 处凭空出现`);
    }

    const p1 = phaseOf(prevT);
    const p2 = phaseOf(t);
    const g1 = inGreenPhase(p1);
    const g2 = inGreenPhase(p2);
    for (const { a, b } of pairs) {
      const dx = b.x - a.x;
      const v1 = a.speed;
      const v2 = b.speed;
      const dv = Math.abs(v2 - v1);
      assert.ok(dx >= -1e-4,
        `t=${fmt(prevT)}→${fmt(t)}: 车辆向西/倒车，x ${a.x}→${b.x}`);
      if (!g1 && !g2) {
        assert.ok(Math.abs(dx) <= 1e-4,
          `t=${fmt(prevT)}→${fmt(t)}: 非移动窗口仍有位移 ${dx}`);
      } else {
        const limit = MAX_ACCEL * DT + 0.05;
        assert.ok(dv <= limit,
          `t=${fmt(prevT)}→${fmt(t)}: 车速不连续，${v1}→${v2}，Δv=${dv} > ${limit}`);
        const expectedDx = 0.5 * (v1 + v2) * DT;
        const tolDx = 0.08 + 0.5 * MAX_ACCEL * DT * DT + 0.25 * Math.max(v1, v2) * DT;
        const error = Math.abs(dx - expectedDx);
        assert.ok(error <= tolDx,
          `t=${fmt(prevT)}→${fmt(t)}: 位移与车速不一致，dx=${dx}，按均速应≈${expectedDx}`);
        stats.maxSpeedStep = Math.max(stats.maxSpeedStep, dv);
        stats.maxAbsDxError = Math.max(stats.maxAbsDxError, error);
        if (dx > 1e-3) {
          stats.movingTransitions++;
          cycleMoved = true;
        }
      }
      stats.matchedTransitions++;
    }

    prev = curr;
    prevT = t;
  }

  assert.ok(cycleMoved, `第 ${cycle} 轮车绿窗口内没有任何车辆实际向东移动`);
  const completed = tracker.filter((item) =>
    item.inRoad && item.minZ <= ROAD_MIN + 0.25 && item.maxZ >= ROAD_MAX - 0.25).length;
  assert.ok(completed >= 1,
    `第 ${cycle} 轮未观察到完整南北向过街，过街数=${completed}，范围=${JSON.stringify(tracker)}`);
  stats.pedCrossings += completed;
}

// 5. 行人专项：方向/斑马线映射、起步与结束毫秒边界、跨轮连续、人行红灯静止、过街者间距。
const PED_MS = 1e-3;
const PED_MS_TRAVEL = (PED_MS / PED_DURATION) * PED_TRAVEL;
for (let turn = 0; turn < CYCLES; turn++) {
  const base = turn * CYCLE;
  for (let i = 0; i < CROSSINGS.length; i++) {
    const dir = pedDir(turn, i);
    const start = pedStartAt(i);
    const end = start + PED_DURATION;
    const startZ = pedStartZ(dir);
    const endZ = pedEndZ(dir);
    const boundaryCases = [
      ['起步前 1ms', start - PED_MS, startZ],
      ['起步时刻', start, startZ],
      ['起步后 1ms', start + PED_MS, startZ + dir * PED_MS_TRAVEL],
      ['结束前 1ms', end - PED_MS, endZ - dir * PED_MS_TRAVEL],
      ['结束时刻', end, endZ],
      ['结束后 1ms', end + PED_MS, endZ],
    ];
    for (const [label, p, wantZ] of boundaryCases) {
      const t = base + p;
      const person = personAt(read(t), i, t);
      assert.equal(person.dir, dir,
        `${label} t=${fmt(t)}: 斑马线 ${i} 行人方向应为 ${dir}，实际 ${person.dir}`);
      assert.ok(near(person.x, CROSSINGS[i], EPS),
        `${label} t=${fmt(t)}: 斑马线 ${i} 行人 x 应为 ${CROSSINGS[i]}，实际 ${person.x}`);
      assert.ok(near(person.z, wantZ, EPS),
        `${label} t=${fmt(t)}: 斑马线 ${i} 行人 z 应为 ${fmt(wantZ)}，实际 ${person.z}`);
      stats.pedBoundaryChecks++;
    }
  }
}

for (let turn = 1; turn <= CYCLES; turn++) {
  const boundary = turn * CYCLE;
  for (let i = 0; i < CROSSINGS.length; i++) {
    const expectedZ = pedEndZ(pedDir(turn - 1, i));
    const beforeT = boundary - PED_MS;
    const afterT = boundary + PED_MS;
    const before = personAt(read(beforeT), i, beforeT);
    const at = personAt(read(boundary), i, boundary);
    const after = personAt(read(afterT), i, afterT);
    assert.ok(
      near(before.x, at.x, EPS) && near(at.x, after.x, EPS)
      && near(before.z, expectedZ, EPS) && near(at.z, expectedZ, EPS)
      && near(after.z, expectedZ, EPS),
      `t=${fmt(boundary)}±${fmt(PED_MS)}: 斑马线 ${i} 跨轮位置不连续，`
      + `前(${before.x},${before.z}) 界(${at.x},${at.z}) 后(${after.x},${after.z})，`
      + `应保持 (${CROSSINGS[i]},${fmt(expectedZ)})`,
    );
    stats.pedSeamChecks++;
  }
}

const humanRedPhases = [0, 0.5, 1 - PED_MS, 8, 9, 12, 15, 21, 22, 23, CYCLE - PED_MS];
for (let turn = 0; turn < CYCLES; turn++) {
  for (let i = 0; i < CROSSINGS.length; i++) {
    const dir = pedDir(turn, i);
    for (const p of humanRedPhases) {
      const t = turn * CYCLE + p;
      const expectedZ = p < 1 ? pedStartZ(dir) : pedEndZ(dir);
      const person = personAt(read(t), i, t);
      assert.ok(near(person.z, expectedZ, EPS),
        `t=${fmt(t)}: 人行红灯期间斑马线 ${i} 行人应静止在 z=${fmt(expectedZ)}，实际 ${person.z}`);
      stats.pedRedChecks++;
    }
  }
}

const pedSpacingSteps = Math.round((CYCLES * CYCLE) / DT);
for (let step = 0; step <= pedSpacingSteps; step++) {
  const t = step * DT;
  checkPedSpacing(read(t), t);
}

// 6. 保护条件自查：焦点区间确实落在断言覆盖范围内。
assert.ok(FOCUS > CORE && CROSSINGS.every((c) => Math.abs(c) <= FOCUS));
assert.ok(stats.movingTransitions > 0 && stats.pedCrossings > 0);
assert.ok(stats.pedBoundaryChecks > 0 && stats.pedSeamChecks > 0
  && stats.pedRedChecks > 0 && stats.pedPairChecks > 0);

console.log(
  `交通回归通过：${CYCLES} 轮/${CYCLES * CYCLE} 秒，快照 ${stats.snapshots} 次，`
  + `车帧匹配 ${stats.matchedTransitions} 次，移动 ${stats.movingTransitions} 次，`
  + `最大单步 Δv=${stats.maxSpeedStep.toFixed(4)} m/s，`
  + `最大位移误差=${stats.maxAbsDxError.toFixed(5)} m，完整过街 ${stats.pedCrossings} 次；`
  + `行人边界 ${stats.pedBoundaryChecks} 次，跨轮连续 ${stats.pedSeamChecks} 次，`
  + `人行红灯静止 ${stats.pedRedChecks} 次，`
  + `过街者间距配对 ${stats.pedPairChecks} 次（最小 ${stats.minPedGap.toFixed(3)} m）。`,
);
