'use strict';
// 独立通行验收：仅用 Node 内置 vm 在同一上下文加载四份街区脚本，只读这四份源文件。
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const sourceDir = __dirname;
const sourceFiles = ['信号时序.js', '街灯与车流.js', '雪灯商店街.js', '漫游.js'];

let api;
try {
  const handlers = {};
  const target = {addEventListener(name, fn) {handlers[name] = fn;}};
  const context = vm.createContext({window:target, document:target, handlers});
  for (const name of sourceFiles) {
    const source = fs.readFileSync(path.join(sourceDir, name), 'utf8');
    vm.runInContext(source, context, { filename: name });
  }
  api = vm.runInContext(
    '({ walkable06, walkStep06, crossings06, walkways06, streetCycle, streetHeight06, streetKeys06, handlers })',
    context,
    { filename: 'park-test-expose.js' }
  );
} catch (error) {
  console.error('FAIL 加载四份街区脚本 | ' + ((error && error.stack) || error));
  process.exitCode = 1;
}

if (api) {
  const { walkable06, walkStep06, crossings06 } = api;
  let passed = 0;
  let failed = 0;
  function check(ok, name, evidence) {
    if (ok) passed++;
    else failed++;
    console.log((ok ? 'PASS ' : 'FAIL ') + name + ' | ' + evidence);
  }
  const n4 = v => Number(v).toFixed(4);
  const xy = p => '(' + n4(p[0]) + ',' + n4(p[1]) + ')';

  // 1. 四文件同上下文加载
  check(
    typeof walkable06 === 'function' && typeof walkStep06 === 'function' && Array.isArray(crossings06),
    '四文件同上下文加载并导出函数',
    'crossings06=' + JSON.stringify(crossings06)
  );

  for (const [x,z] of [[-37,53],[-54,51.4],[48,51.8]]) {
    check(walkable06(x,z), '园墙只限制庭园内通行', xy([x,z]));
  }

  // 2. 市场 x=-49 z=-29..16
  const badMarket = [];
  for (let i = 0; i <= 900; i++) {
    const z = -29 + 45 * i / 900;
    if (!walkable06(-49, z)) badMarket.push(Number(z.toFixed(3)));
  }
  check(
    badMarket.length === 0,
    '市场中线 walkable06 x=-49 z=-29..16',
    badMarket.length === 0
      ? '901 个采样点全部可走'
      : '不可走 ' + badMarket.length + ' 点，例 ' + badMarket.slice(0, 6).join(',')
  );
  const marketStep = walkStep06(-49, -29, 0, 45);
  check(
    Math.abs(marketStep[0] + 49) < 1e-9 && Math.abs(marketStep[1] - 16) < 1e-6 && walkable06(marketStep[0], marketStep[1]),
    '市场中线 walkStep06 (-49,-29)->(-49,16)',
    '落点=' + xy(marketStep)
  );

  // 3. 主路第三斑马线 x=10 z=23..31
  check(
    crossings06.length === 4 && crossings06[2] === 10,
    '第三斑马线编号',
    'crossings06[2]=' + crossings06[2]
  );
  const badCross = [];
  for (let i = 0; i <= 160; i++) {
    const z = 23 + 8 * i / 160;
    if (!walkable06(10, z)) badCross.push(Number(z.toFixed(3)));
  }
  check(
    badCross.length === 0,
    '第三斑马线中线 walkable06 x=10 z=23..31',
    badCross.length === 0
      ? '161 个采样点全部可走'
      : '不可走 ' + badCross.length + ' 点，例 ' + badCross.slice(0, 6).join(',')
  );
  const crossStep = walkStep06(10, 23, 0, 8);
  check(
    Math.abs(crossStep[0] - 10) < 1e-9 && Math.abs(crossStep[1] - 31) < 1e-6 && walkable06(crossStep[0], crossStep[1]),
    '第三斑马线 walkStep06 (10,23)->(10,31)',
    '落点=' + xy(crossStep)
  );
  check(
    walkable06(8.3, 26.8) && walkable06(11.7, 26.8) && !walkable06(8.2, 26.8) && !walkable06(11.8, 26.8),
    '第三斑马线横向边界',
    'x=8.3/11.7 可走；x=8.2/11.8 禁行（z=26.8）'
  );

  // 4. 非斑马线禁止过路
  const badRoad = [];
  let roadScanned = 0;
  for (let i = 0; i <= 1745; i++) {
    const x = -77.7 + (96.8 + 77.7) * i / 1745;
    if (crossings06.some(c => Math.abs(x - c) < 1.77)) continue;
    roadScanned++;
    if (walkable06(x, 26.8)) badRoad.push(Number(x.toFixed(2)));
  }
  check(
    badRoad.length === 0,
    '主路非斑马线 walkable06 禁行 z=26.8',
    '扫描 ' + roadScanned + ' 个非斑马线点，可走 ' + badRoad.length + ' 点' +
      (badRoad.length ? '，例 ' + badRoad.slice(0, 6).join(',') : '')
  );
  const probes = [[-37, 24.6], [-37, 26.8], [-37, 29], [-10, 25.5], [0, 26.8], [30, 27.5], [30, 29]];
  const openProbes = probes.filter(([x, z]) => walkable06(x, z));
  check(
    openProbes.length === 0,
    '非斑马线多点位禁行',
    openProbes.length === 0
      ? probes.map(([x, z]) => '(' + x + ',' + z + ')').join(' ') + ' 均不可走'
      : '误放行: ' + JSON.stringify(openProbes)
  );
  const forbidStep = walkStep06(-10, 23, 0, 8);
  check(
    Math.abs(forbidStep[0] + 10) < 1e-9 && forbidStep[1] <= 24.53 + 1e-9 && forbidStep[1] > 24.45 && walkable06(forbidStep[0], forbidStep[1]),
    '非斑马线迈步被路沿挡住',
    '(-10,23)+dz=8 -> ' + xy(forbidStep) + '，路沿界 z=24.53，z=26.8 可走=' + walkable06(-10, 26.8)
  );

  // 5. 南侧人行道接小园 (10,31)->(6,31)->(6,59.4)
  const waypoints = [[10, 31], [6, 31], [6, 59.4]];
  const badWaypoints = waypoints.filter(([x, z]) => !walkable06(x, z));
  check(
    badWaypoints.length === 0,
    '小园路线三节点 walkable06',
    badWaypoints.length === 0 ? '(10,31) (6,31) (6,59.4) 均可走' : '不可走=' + JSON.stringify(badWaypoints)
  );
  const badSide = [];
  for (let i = 0; i <= 80; i++) {
    const x = 10 - 4 * i / 80;
    if (!walkable06(x, 31)) badSide.push(Number(x.toFixed(3)));
  }
  check(
    badSide.length === 0,
    '南侧人行道 (10,31)->(6,31) walkable06',
    badSide.length === 0 ? '81 个采样点全部可走' : '不可走 ' + badSide.length + ' 点，例 ' + badSide.slice(0, 6).join(',')
  );
  const leg1 = walkStep06(10, 31, -4, 0);
  check(
    Math.abs(leg1[0] - 6) < 1e-6 && Math.abs(leg1[1] - 31) < 1e-9 && walkable06(leg1[0], leg1[1]),
    '南侧人行道 walkStep06 (10,31)->(6,31)',
    '落点=' + xy(leg1)
  );
  const badParkPath = [];
  for (let i = 0; i <= 568; i++) {
    const z = 31 + 28.4 * i / 568;
    if (!walkable06(6, z)) badParkPath.push(Number(z.toFixed(3)));
  }
  check(
    badParkPath.length === 0,
    '小园通道 walkable06 x=6 z=31..59.4',
    badParkPath.length === 0 ? '569 个采样点全部可走' : '不可走 ' + badParkPath.length + ' 点，例 ' + badParkPath.slice(0, 6).join(',')
  );
  const leg2 = walkStep06(leg1[0], leg1[1], 0, 28.4);
  check(
    Math.abs(leg2[0] - 6) < 1e-6 && Math.abs(leg2[1] - 59.4) < 1e-6 && walkable06(leg2[0], leg2[1]),
    '南侧人行道接小园 walkStep06 (10,31)->(6,31)->(6,59.4)',
    '第一段=' + xy(leg1) + ' 第二段落点=' + xy(leg2)
  );

  // 6. 高速步不穿墙
  const highRoad = walkStep06(-10, 23, 0, 40);
  check(
    Math.abs(highRoad[0] + 10) < 1e-9 && highRoad[1] <= 24.53 + 1e-9 && highRoad[1] > 24.45 && walkable06(highRoad[0], highRoad[1]),
    '高速步不穿非斑马线路面 dz=40',
    '(-10,23)->' + xy(highRoad) + '，未越过路沿 z=24.53'
  );
  const highCanopy = walkStep06(-40, -37, 0, 20);
  check(
    Math.abs(highCanopy[0] + 40) < 1e-9 && highCanopy[1] <= -35.96 + 1e-9 && highCanopy[1] > -36.15 && walkable06(highCanopy[0], highCanopy[1]),
    '高速步不穿雨棚禁区墙 dz=20',
    '(-40,-37)->' + xy(highCanopy) + '，墙界 z=-35.96'
  );
  const highBarrier = walkStep06(7.5, 50.8, 0, 5);
  check(
    Math.abs(highBarrier[0] - 7.5) < 1e-9 && highBarrier[1] < 51 && highBarrier[1] > 50.9 && walkable06(highBarrier[0], highBarrier[1]),
    '高速步不穿小园窄墙 dz=5',
    '(7.5,50.8)->' + xy(highBarrier) + '，栏墙带 z=51..52.15，墙内 (7.5,51.5) 可走=' + walkable06(7.5, 51.5)
  );

  // 7. 侧滑：撞墙轴截断，沿墙轴继续
  const slideMarket = walkStep06(-48, -29, 5, 5);
  check(
    Math.abs(slideMarket[1] + 24) < 1e-6 && slideMarket[0] >= -45.12 && slideMarket[0] <= -45.04 + 1e-9 && walkable06(slideMarket[0], slideMarket[1]),
    '侧滑 市场雨棚东墙斜走 dx=5,dz=5',
    '(-48,-29)->' + xy(slideMarket) + '，墙界 x=-45.04，z 走满 5m'
  );
  const slidePark = walkStep06(5, 53, -8, 4);
  check(
    Math.abs(slidePark[1] - 57) < 1e-6 && slidePark[0] >= 3.42 - 1e-9 && slidePark[0] < 3.42 + 0.09 && walkable06(slidePark[0], slidePark[1]),
    '侧滑 小园西墙斜走 dx=-8,dz=4',
    '(5,53)->' + xy(slidePark) + '，墙界 x=3.42，z 走满 4m'
  );
  const slideCurb = walkStep06(0, 24.4, 2, 2);
  check(
    Math.abs(slideCurb[0] - 2) < 1e-6 && slideCurb[1] <= 24.53 + 1e-9 && slideCurb[1] > 24.45 && walkable06(slideCurb[0], slideCurb[1]),
    '侧滑 北侧路沿斜走 dx=2,dz=2',
    '(0,24.4)->' + xy(slideCurb) + '，路沿界 z=24.53，x 走满 2m'
  );

  // 键盘事件与模拟时钟解耦，可以在场景暂停时测试步行。
  const {handlers, streetKeys06} = api;
  let rings=0, toggles=0;
  const keys=streetKeys06({focus(){}},()=>{},()=>toggles++,()=>rings++);
  const press=(code,repeat=false)=>handlers.keydown({code,repeat,target:{tagName:'CANVAS'},preventDefault(){}});
  const pose={x:6,z:38,a:180,p:0};
  press('KeyW'); keys.step(pose,1);
  check(Math.abs(pose.z-40.85)<1e-6,'朝南前进',xy([pose.x,pose.z]));
  press('ShiftLeft'); keys.step(pose,1);
  check(Math.abs(pose.z-47.65)<1e-6,'Shift 快走',xy([pose.x,pose.z]));
  handlers.blur();
  check(!keys.step(pose,1),'失焦后不再移动','blur');
  press('KeyD');press('KeyW');keys.step(pose,.25);
  check(Math.abs(Math.hypot(pose.x-6,pose.z-47.65)-2.85*.25)<1e-6,'斜走速度归一',xy([pose.x,pose.z]));
  handlers.visibilitychange();
  press('ArrowRight');keys.step(pose,.25);handlers.keyup({code:'ArrowRight'});
  check(pose.a===156&&!keys.step(pose,.25),'转头与松键',pose.a+'°');
  for(const code of ['KeyF','KeyG']){press(code);press(code,true);}
  check(rings===1&&toggles===1,'交互键长按不重复触发',rings+' / '+toggles);

  // 8. 视高参数 streetHeight06(x,z,height=1.56)：下限 0.48、上限 10.00，台阶偏移在限幅后叠加。
  const {streetHeight06} = api;
  const near = (a, b, eps = 1e-9) => typeof a === 'number' && Number.isFinite(a) && Math.abs(a - b) <= eps;
  const hDefault = streetHeight06(6, 38);
  const hUndefined = streetHeight06(6, 38, undefined);
  check(
    near(hDefault, 1.56) && near(hUndefined, 1.56),
    '视高默认 1.56',
    '(6,38) 省略第三参数=' + hDefault + '，显式 undefined=' + hUndefined
  );
  const hLow = streetHeight06(6, 38, 0.2);
  const hNeg = streetHeight06(6, 38, -1);
  const hFloor = streetHeight06(6, 38, 0.48);
  const hMid = streetHeight06(6, 38, 2.3);
  check(
    near(hLow, 0.48) && near(hNeg, 0.48) && near(hFloor, 0.48) && near(hMid, 2.3),
    '视高低视角限幅 0.48 与中间值保留',
    'height 0.2->' + hLow + '，-1->' + hNeg + '，0.48->' + hFloor + '，2.3->' + hMid
  );
  const hHigh = streetHeight06(6, 38, 15);
  const hCap = streetHeight06(6, 38, 10);
  check(
    near(hHigh, 10) && near(hCap, 10),
    '视高上限 10.00',
    'height 15->' + hHigh + '，10->' + hCap
  );
  const hLowStep = streetHeight06(6, 58, 0.2);
  const hHighStep = streetHeight06(6, 58, 15);
  check(
    near(hLowStep, 0.48 + 0.36) && near(hHighStep, 10 + 0.36),
    '台阶偏移叠加在视高限幅后',
    '(6,58) height 0.2->' + hLowStep + '（期望 0.84），height 15->' + hHighStep + '（期望 10.36）'
  );
  const hBase = streetHeight06(6, 38);
  const hHalf = streetHeight06(6, 57.5);
  const hFull = streetHeight06(6, 58);
  const hOff = streetHeight06(7.3, 58);
  const hMidBase = streetHeight06(6, 38, 2.3);
  const hMidStep = streetHeight06(6, 58, 2.3);
  const halfExp = 0.36 * 0.5 / 0.99;
  check(
    near(hHalf - hBase, halfExp) && near(hFull - hBase, 0.36) && near(hOff - hBase, 0) && near(hMidStep - hMidBase, 0.36),
    '台阶增量（半程/满程/台阶外/非默认视高）',
    '半程增量=' + n4(hHalf - hBase) + '（期望 ' + n4(halfExp) + '），满程增量=' + n4(hFull - hBase) +
      '，台阶外增量=' + n4(hOff - hBase) + '，height 2.3 台阶增量=' + n4(hMidStep - hMidBase)
  );

  // 键盘移动使用并保留 v.height；未设时按默认 1.56，不向 v 写入 height。
  const keysH = streetKeys06({focus(){}},()=>{},()=>{},()=>{});
  press('KeyW');
  const poseH = {x:6, z:38, a:180, p:0, height:2.4};
  const movedH = keysH.step(poseH, 1);
  check(
    movedH === true && Math.abs(poseH.z - 40.85) < 1e-6 && near(poseH.y, 2.4) && poseH.height === 2.4,
    'step 使用 v.height 且移动后保留',
    '(6,38)+KeyW 1s -> ' + xy([poseH.x, poseH.z]) + '，y=' + poseH.y + '，height=' + poseH.height
  );
  handlers.keyup({code:'KeyW'});
  press('KeyW');
  const poseNoH = {x:6, z:38, a:180, p:0};
  const movedNoH = keysH.step(poseNoH, 1);
  check(
    movedNoH === true && Math.abs(poseNoH.z - 40.85) < 1e-6 && near(poseNoH.y, 1.56) && !('height' in poseNoH),
    'step 未设 v.height 默认 1.56 且不写入 height',
    '(6,38)+KeyW 1s -> ' + xy([poseNoH.x, poseNoH.z]) + '，y=' + poseNoH.y + '，height 字段存在=' + ('height' in poseNoH)
  );
  handlers.keyup({code:'KeyW'});
  press('KeyW');
  const poseStepH = {x:6, z:56, a:180, p:0, height:2.0};
  const movedStepH = keysH.step(poseStepH, 1);
  check(
    movedStepH === true && Math.abs(poseStepH.z - 58.85) < 1e-6 && near(poseStepH.y, 2.36) && poseStepH.height === 2.0,
    'step 登台阶时视高加台阶偏移并保留 v.height',
    '(6,56)+KeyW 1s -> ' + xy([poseStepH.x, poseStepH.z]) + '，y=' + poseStepH.y + '（期望 2.36），height=' + poseStepH.height
  );
  handlers.keyup({code:'KeyW'});
  handlers.blur();

  console.log('汇总: 共 ' + (passed + failed) + ' 项，通过 ' + passed + '，失败 ' + failed);
  if (failed > 0) process.exitCode = 1;
}
