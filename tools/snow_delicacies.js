// 雪灯街坊另外 10 家主题精致商品组合（离线烘焙组件）。仅暴露全局函数 delicacies23，内部实现全部封闭在 IIFE 内。
// 接口：delicacies23(g, id, x, y, z, variant = 0) -> boolean（本单 10 家绘制并返回 true，与 wares23 组合时不串货；其它 id 不绘制返回 false）。
//   g       烘焙原语上下文（box / ball / soft / gable / cone / detail），不增改 g 属性。
//   id      7 青岚茶行、8 月兔堂、10 麦穗巷（含草莓夹心蛋糕）、11 半刻咖啡、18 栗香记、
//           20 糖燕儿、21 松风茶屋、24 雪灯便利店、26 拾光写真、28 鹿角奶茶。
//   x,y,z   水平包围中心 (x,z) 与底面高度 y，正面朝 +z。各款外包围宽 ≤.96m、深 ≤.60m、高 ≤.48m，底面接触 y。
//   variant 省略或 undefined 为 0；有限数按 Math.trunc 后正取模（3 款，负数安全）；非数值/非有限数抛 TypeError。
// 复用 冬日餐桌.js 的 shortcake（placeAsset）与 boba12（珍珠奶茶），并按各店视觉语言另制茶、和菓子、烘焙切件、咖啡拉花等。
(function () {
  'use strict'
  const host = typeof globalThis !== 'undefined' ? globalThis : window
  const PI = Math.PI

  // 子坐标系：局部 (u, y, v) 的 y 为图元中心高度，整体相对 (ox, oy, oz) 平移、绕 Y 转 yaw 并缩放 s。
  // 与外层 placeAsset 的缩放/旋转嵌套复合仍精确：Ry(yaw)*Ry(a)*Rx(t) = Ry(yaw+a)*Rx(t)。
  function sub(g, ox, oy, oz, yaw = 0, s = 1) {
    const ca = Math.cos(yaw), sa = Math.sin(yaw)
    const wx = (u, v) => ox + (ca * u + sa * v) * s, wz = (u, v) => oz + (ca * v - sa * u) * s
    return {
      box: (u, y, v, w, h, d, c, a = 0, t = 0) => g.box(wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
      ball: (u, y, v, w, h, d, c, a = 0, t = 0) => g.ball(wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
      soft: (u, y, v, w, h, d, c, a = 0, t = 0) => g.soft(wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
      gable: (u, y, v, w, h, d, c, a = 0, t = 0) => g.gable(wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
      cone: (u, y, v, r, h, c) => g.cone(wx(u, v), oy + y * s, wz(u, v), r * s, h * s, c),
      detail: (n, u, y, v, w, h, d, c, a = 0, t = 0) => g.detail(n, wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
    }
  }
  const boxB = (g, x, y0, z, w, h, d, c, a = 0, t = 0) => g.box(x, y0 + h / 2, z, w, h, d, c, a, t)
  const softB = (g, x, y0, z, w, h, d, c, a = 0, t = 0) => g.soft(x, y0 + h / 2, z, w, h, d, c, a, t)
  const ballB = (g, x, y0, z, w, h, d, c, a = 0, t = 0) => g.ball(x, y0 + h / 2, z, w, h, d, c, a, t)
  const cylB = (g, x, y0, z, d, h, c) => g.detail('tin', x, y0 + h / 2, z, d, h, d, c, 0, 0)
  const cylX = (g, x, yc, z, d, len, c) => g.detail('tin', x, yc, z, d, len, d, c, PI / 2, PI / 2)
  const cylZ = (g, x, yc, z, d, len, c) => g.detail('tin', x, yc, z, d, len, d, c, 0, PI / 2)
  const potB = (g, x, y0, z, w, h, c) => g.detail('planter', x, y0 + .498 * h, z, w, h, w, c)
  const bowlB = (g, x, y0, z, d, h, c) => g.detail('bowl', x, y0 + h / 2, z, d, h, d, c)
  const cupB = (g, x, y0, z, d, h, c) => g.detail('cup', x, y0 + h / 2, z, d, h, d, c)
  const gRing = (g, x, y, z, d, c, h = .012, w = d) => g.detail('ring', x, y, z, w, h, d, c, 0, 0)

  function rod(g, x1, y1, z1, x2, y2, z2, d, c) {
    const dx = x2 - x1, dy = y2 - y1, dz = z2 - z1, l = Math.hypot(dx, dy, dz)
    if (l < 1e-5) return
    g.detail('tin', (x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2, d, l, d, c, Math.atan2(dx, dz), Math.acos(Math.max(-1, Math.min(1, dy / l))))
  }
  function bar(g, x1, y1, z1, x2, y2, z2, th, c) {
    const dx = x2 - x1, dy = y2 - y1, dz = z2 - z1, l = Math.hypot(dx, dy, dz)
    if (l < 1e-5) return
    g.box((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2, th, l, th, c, Math.atan2(dx, dz), Math.acos(Math.max(-1, Math.min(1, dy / l))))
  }
  // 侧壁 C 把手：side=+1 装在右壁（xWall 为右壁 x），side=-1 装在左壁；两端各嵌壁 6mm。
  function handleR(g, xWall, y, z, w, h, c, side = 1) {
    const yaw = side > 0 ? 0 : PI, x0 = xWall + side * (.155 * w - .006)
    g.detail('handle', x0, y, z, w, h, .14 * w, c, yaw)
  }
  function dish(g, x, y0, z, d, c = 'g#f3ecdc', rim = 'm#c9a45c') {
    cylB(g, x, y0, z, d, .014, c)
    g.detail('ring', x, y0 + .014, z, d * .98, .01, d * .98, rim)
    return y0 + .016
  }
  function board(g, x, y0, z, w, d, c = 'w#b58556', h = .018) {
    boxB(g, x, y0, z, w, h, d, c)
    return y0 + h
  }
  function tagStand(g, x, y0, z, accent = '#b84a3e', card = '#f5ecda') {
    boxB(g, x, y0, z, .08, .012, .035, 'w#8c5f3e')
    boxB(g, x, y0 + .012, z, .068, .048, .007, card)
    boxB(g, x, y0 + .04, z + .004, .046, .01, .003, accent)
  }
  // 分格木托/纸盒：四壁与格挡互不重叠（行隔挡按列分段让开列挡），返回各格净中心与净宽深。
  function woodTray(g, x, y0, z, w, d, h, nCols = 1, nRows = 1, wood = 'w#b58556', tagCol = null) {
    const t = .014, b = .018, floorY = y0 + b, wallH = h - b
    boxB(g, x, y0, z, w, b, d, wood)
    for (const s of [-1, 1]) boxB(g, x, floorY, z + s * (d / 2 - t / 2), w, wallH, t, wood)
    for (const s of [-1, 1]) boxB(g, x + s * (w / 2 - t / 2), floorY, z, t, wallH, d - 2 * t, wood)
    const innerW = w - 2 * t, innerD = d - 2 * t, cw = innerW / nCols, rd = innerD / nRows
    const uS = i => -innerW / 2 + i * cw + (i > 0 ? .006 : 0), uE = i => -innerW / 2 + (i + 1) * cw - (i < nCols - 1 ? .006 : 0)
    const vS = j => -innerD / 2 + j * rd + (j > 0 ? .006 : 0), vE = j => -innerD / 2 + (j + 1) * rd - (j < nRows - 1 ? .006 : 0)
    for (let i = 1; i < nCols; i++) boxB(g, x + (uS(i) + uE(i - 1)) / 2, floorY, z, .012, wallH, innerD, wood)
    for (let j = 1; j < nRows; j++) {
      const vc = (vS(j) + vE(j - 1)) / 2
      for (let i = 0; i < nCols; i++) boxB(g, x + (uS(i) + uE(i)) / 2, floorY, z + vc, uE(i) - uS(i), wallH, .012, wood)
    }
    if (tagCol) {
      boxB(g, x, y0 + h * .3, z + d / 2 + .002, .11, .03, .005, '#f4ead4')
      boxB(g, x, y0 + h * .3, z + d / 2 + .005, .07, .01, .003, tagCol)
    }
    const cells = []
    for (let j = 0; j < nRows; j++) for (let i = 0; i < nCols; i++) {
      const a0 = x + uS(i), a1 = x + uE(i), b0 = z + vS(j), b1 = z + vE(j)
      cells.push({ x: (a0 + a1) / 2, z: (b0 + b1) / 2, w: a1 - a0, d: b1 - b0 })
    }
    return { floorY, topY: y0 + h, cells }
  }
  // planter 内填充层：自盆底内面 y0+.144h 升到 fillFrac*h（直径 .45w 保证不碰内腔壁且坐在盆底内面上）。
  function potFill(g, x, y0, z, w, h, col, fillFrac = .76) {
    const inFloor = y0 + .144 * h, top = y0 + fillFrac * h, fh = Math.max(.01, top - inFloor)
    cylB(g, x, inFloor, z, w * .45, fh, col)
    return top
  }
  function moundB(g, x, y0, z, w, h, d, c) {
    ballB(g, x, y0, z, w, h, d, c)
    return { x, yc: y0 + h / 2, z, rx: w / 2, ry: h / 2, rz: d / 2 }
  }
  function onMound(m, dx, dz) {
    return m.yc + m.ry * Math.sqrt(Math.max(0, 1 - (dx / m.rx) ** 2 - (dz / m.rz) ** 2))
  }
  // 椭圆穹丘面非重叠网格摆放
  function moundGrid(m, cols, rows, spanU, spanV, fn) {
    let idx = 0
    for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
      const dx = cols === 1 ? 0 : (i / (cols - 1) - .5) * spanU, dz = rows === 1 ? 0 : (j / (rows - 1) - .5) * spanV
      fn(dx, dz, onMound(m, dx, dz), idx++)
    }
  }
  // cup 内腔实测：内底在 y0+.15h（内半径 .34d），内腔顶在 y0+.97h（内半径 .44d）。
  // cupLiquid 从杯内底直升到 fillFrac*h（直径按该高度内径收紧 1.5mm，既不悬空也不穿杯壁），返回液面高度。
  function cupLiquid(g, x, y0, z, d, h, fillFrac, col) {
    const innerY0 = y0 + .15 * h, topY = y0 + h * fillFrac, ly = fillFrac - .5
    const rIn = .34 + (Math.min(.44, Math.max(-.35, ly)) + .35) * .122
    const diam = Math.max(d * .3, 2 * rIn * d - .0015)
    cylB(g, x, innerY0, z, diam, Math.max(.004, topY - innerY0), col)
    return topY
  }
  // cup 外壁半径比：ly=-.5 处约 .39，ly=-.1 处约 .50，往上保持 .49（局部直径比）
  function cupOuterDiam(d, h, y) {
    const ly = y / h - .5, rf = ly < -.1 ? .39 + (ly + .5) * .275 : .49
    return rf * 2 * d
  }


  // ---------- 7 青岚茶行：青岚龙井、桂花乌龙、陈皮白茶、竹制茶则 ----------
  function teaCaddy(g, x, y0, z, d, h, bodyCol, bandCol) {
    cylB(g, x, y0, z, d, h, bodyCol)
    cylB(g, x, y0 + h, z, d * 1.03, .018, bodyCol)
    boxB(g, x, y0 + h * .2, z + d * .5 + .002, d * .52, h * .46, .008, '#f5ecda')
    boxB(g, x, y0 + h * .46, z + d * .5 + .006, d * .4, .018, .004, bandCol)
    g.ball(x, y0 + h * .33, z + d * .5 + .007, .02, .02, .006, '#b84238') // 朱印泥印
  }
  function kraftTeaPack(g, x, y0, z, w, h, d, yaw = 0, paperCol = '#c8a878') {
    const uf = sub(g, x, y0, z, yaw, 1)
    softB(uf, 0, 0, 0, w, h, d, paperCol)
    boxB(uf, 0, h, 0, w * .92, .012, d * .95, '#b89562')
    boxB(uf, 0, h + .012, 0, .012, .004, d, 'k#8f6c42')
    boxB(uf, 0, .004, d / 2 + .001, .012, h - .006, .004, 'k#8f6c42')
    boxB(uf, w * .18, h * .36, d / 2 + .001, w * .28, h * .4, .005, '#b84338') // 红纸封标
  }
  function teaLeafPieces(g, kind, x, y, z, yaw) {
    if (kind === 'longjing') boxB(g, x, y, z, .044, .005, .014, '#7f9c5e', yaw)
    else if (kind === 'oolong') ballB(g, x, y, z, .021, .016, .023, '#675535', yaw)
    else boxB(g, x, y, z, .038, .005, .017, '#c6ceb2', yaw)
  }
  function looseTeaDish(g, x, y0, z, kind) {
    bowlB(g, x, y0, z, .20, .052, kind === 'white' ? 'g#ece3d0' : kind === 'oolong' ? 'g#6f9389' : 'g#e8dec8')
    const bedCol = kind === 'longjing' ? '#526b3b' : kind === 'oolong' ? '#4c4129' : '#7f8670'
    const m = moundB(g, x, y0 + .03, z, .155, .036, .155, bedCol)
    if (kind === 'oolong') {
      moundGrid(m, 4, 2, .09, .05, (dx, dz, yy, i) => teaLeafPieces(g, 'oolong', x + dx, yy - .001, z + dz, i))
      moundGrid(m, 3, 1, .06, 1, (dx, dz, yy, i) => g.ball(x + dx, yy + .012, z + .012, .014, .012, .014, '#e5b947')) // 桂花金点
    } else if (kind === 'white') {
      moundGrid(m, 3, 2, .08, .045, (dx, dz, yy, i) => teaLeafPieces(g, 'white', x + dx, yy - .001, z + dz, i * .8))
      for (const [dx, dz] of [[-.045, 0], [.045, .01]]) g.detail('ring', x + dx, onMound(m, dx, dz) + .005, z + dz, .034, .012, .034, 'g#c57c36') // 陈皮圈
    } else {
      moundGrid(m, 4, 2, .11, .05, (dx, dz, yy, i) => teaLeafPieces(g, 'longjing', x + dx, yy - .001, z + dz, (i - 3) * .45))
    }
  }
  function teaCupSmall(g, x, y0, z, d = .085, liquor = 'g#c6cf8e') {
    const h = d * .64
    cupB(g, x, y0, z, d, h, 'g#e9e0cc')
    const surf = cupLiquid(g, x, y0, z, d, h, .78, liquor)
    boxB(g, x + d * .12, surf, z - .006, .016, .003, .008, '#587744', .4)
  }
  // 竹茶则（凹浅竹托与两端挡）加两小层互不重叠茶叶
  function teaScoop(g, x, y0, z, kind = 'longjing', yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    softB(uf, 0, 0, 0, .23, .016, .084, 'k#cfa968')
    for (const s of [-1, 1]) boxB(uf, 0, .014, s * .038, .22, .014, .01, 'k#b88f52')
    boxB(uf, -.11, .01, 0, .016, .034, .08, 'k#c59f61')
    for (let k = 0; k < 5; k++) {
      const u = -.075 + k * .036
      teaLeafPieces(uf, kind, u, .016, (k % 2 ? .01 : -.01), (k - 2) * .22)
    }
    for (let k = 0; k < 3; k++) teaLeafPieces(uf, kind, -.045 + k * .044, .022, .004, .3 * (k - 1))
    if (kind === 'oolong') for (const u of [-.05, .02, .06]) uf.ball(u, .036, .012, .012, .01, .012, '#e5b947')
    if (kind === 'white') uf.detail('ring', .02, .034, .01, .03, .01, .03, 'g#c57c36')
  }
  function w7_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    teaCaddy(f, -.30, topB, -.12, .16, .22, 'm#7d9687', '#3f6b4e')
    teaCaddy(f, -.06, topB, -.14, .17, .26, 'm#bd945c', '#b5792b')
    teaCaddy(f, .20, topB, -.11, .15, .19, 'g#e8dfc9', '#c47b36')
    kraftTeaPack(f, -.29, topB, .13, .22, .085, .15, .04)
    kraftTeaPack(f, -.285, topB + .097, .13, .20, .075, .14, -.07, '#d2b98e')
    teaScoop(f, .075, topB, .16, 'longjing', .15)
    teaCupSmall(f, .29, topB, .18)
    teaCupSmall(f, .35, topB, .05, .08, 'g#cfd48a')
  }
  function w7_1(g, x, y, z) {
    const f = sub(g, x, y, z)
    // 后三格浅木盒盛放龙井/桂花乌龙/陈皮白茶干茶碗，茶名立牌卡在后框沿上不被遮挡
    const tr = woodTray(f, 0, 0, -.065, .90, .33, .052, 3, 1, 'w#b58556', null)
    const kinds = ['longjing', 'oolong', 'white'], accents = ['#7f9c5e', '#b5792b', '#c57c36']
    tr.cells.forEach((c, i) => {
      looseTeaDish(f, c.x, tr.floorY, c.z, kinds[i])
      boxB(f, c.x, tr.topY, -.065 - .165 + .007, .062, .048, .012, '#f3e9d2')
      boxB(f, c.x, tr.topY + .03, -.065 - .165 + .0135, .044, .01, .003, accents[i])
    })
    // 前方矮竹席品饮条：三杯试饮茶汤直接摆在矮席上，杯身完全露出前盒壁
    const stripY = board(f, 0, 0, .165, .90, .11, 'w#cfa573', .012)
    tr.cells.forEach(c => teaCupSmall(f, c.x, stripY, .165, .084, 'g#c6cf8e'))
  }
  function w7_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    kraftTeaPack(f, -.33, topB, -.06, .20, .085, .16, 0)
    kraftTeaPack(f, -.09, topB, -.06, .20, .085, .16, .03, '#d0b489')
    kraftTeaPack(f, -.33, topB + .097, -.06, .19, .08, .15, .07)
    kraftTeaPack(f, -.09, topB + .097, -.06, .19, .08, .15, -.06, '#d0b489')
    teaCaddy(f, .21, topB, -.12, .16, .24, 'm#7d9687', '#3f6b4e')
    potB(f, .35, topB, .05, .18, .13, 'g#6d978b')
    cylB(f, .35, topB + .13, .05, .155, .022, 'w#7d5136')
    ballB(f, .35, topB + .152, .05, .036, .024, .036, 'm#c9a45c')
    teaScoop(f, -.20, topB, .17, 'oolong', -.1)
    teaCupSmall(f, .035, topB, .17, .085, 'g#c99f58')
  }

  // ---------- 8 月兔堂：月兔团子、草莓大福、抹茶羊羹、鸡蛋 ----------
  function bunnyDango(g, x, y0, z, s = 1, yaw = 0, pinkEar = true) {
    const uf = sub(g, x, y0, z, yaw, s)
    ballB(uf, 0, 0, 0, .094, .08, .088, 'f#fbf6ee')
    for (const q of [-1, 1]) {
      uf.ball(q * .022, .092, -.004, .028, .066, .022, 'f#fbf6ee', 0, -q * .16)
      if (pinkEar) uf.ball(q * .022, .094, .005, .013, .044, .009, '#f0c2c6', 0, -q * .16)
    }
    for (const q of [-1, 1]) uf.ball(q * .019, .044, .042, .011, .011, .008, '#38292b')
    uf.ball(0, .034, .044, .013, .01, .008, '#e88f98')
  }
  function daifuku(g, x, y0, z, cut = false, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    if (cut) {
      ballB(uf, 0, 0, -.014, .096, .08, .082, 'f#faf4ea')
      cylZ(uf, 0, .04, .026, .08, .012, 'f#fbf7ef')
      cylZ(uf, 0, .04, .031, .05, .012, '#d43843')
    } else {
      ballB(uf, 0, 0, 0, .09, .078, .09, 'f#fbf6ee')
      ballB(uf, 0, .07, 0, .036, .034, .036, '#d13843')
      uf.detail('leaf', -Math.sin(.4) * .017, .098, -Math.cos(.4) * .017, .03, .012, .034, '#5f914b', .4, 0)
    }
  }
  function sasaLeaf(g, x, y0, z, w = .13, d = .26, yaw = 0) {
    // leaf 自原点沿局部 +Z 伸出 d，故将原点向 -方向 退回 d/2 使叶片以 (x,z) 为中心铺开
    const ux = Math.sin(yaw) * Math.cos(.08), uz = Math.cos(yaw) * Math.cos(.08)
    g.detail('leaf', x - ux * d * .5, y0 + .004, z - uz * d * .5, w, .018, d, 'u#5c8a50', yaw, -.08)
  }
  function yokanBlock(g, x, y0, z) {
    sasaLeaf(g, x, y0, z, .17, .26, PI / 2)
    softB(g, x, y0 + .004, z, .2, .062, .1, 'g#52825b')
    softB(g, x, y0 + .066, z, .192, .004, .092, 'g#66a075')
  }
  function yokanSlice(g, x, y0, z, w = .032, d = .095) {
    softB(g, x, y0, z, w, .058, d, 'g#52825b')
  }
  function mochiSkewer(g, x, y0, z) {
    // 沿 Z 平放的三色团子串（球底落台面 y0，签穿球心）
    const cols = ['#f0b8c4', '#fbf6ee', '#9ec28c']
    bar(g, x, y0 + .024, z - .04, x, y0 + .024, z + .2, .009, '#d9b878')
    for (let k = 0; k < 3; k++) g.ball(x, y0 + .024, z + k * .05, .048, .048, .048, cols[k])
  }
  function eggBowl(g, x, y0, z, w = .17) {
    bowlB(g, x, y0, z, w, .06, 'k#c7a46e')
    const ey = y0 + .034
    g.ball(x - .032, ey, z - .02, .042, .04, .046, '#e5d1aa')
    g.ball(x + .032, ey, z - .02, .042, .04, .046, '#dec79d')
    g.ball(x, ey, z + .03, .042, .04, .046, '#ead8b4')
  }
  function w8_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    // 竹蒸笼蒸屉（顶铺蒸纸，月兔团子与小白玉团摆在纸上），旁边平放屉盖
    const sx = -.25, sz = -.02
    cylB(f, sx, topB, sz, .34, .12, 'k#d4b378')
    f.detail('ring', sx, topB + .035, sz, .346, .016, .346, 'k#a8824e')
    f.detail('ring', sx, topB + .104, sz, .346, .016, .346, 'k#a8824e')
    cylB(f, sx, topB + .12, sz, .31, .012, '#f7f1e3')
    const top = topB + .132
    // 后排放两只并排月兔团子、前排整齐三颗白玉小团子（不成杂点）
    bunnyDango(f, -.30, top, -.075, 1.0, .12, true)
    bunnyDango(f, -.20, top, -.085, 1.0, -.12, true)
    for (const dx of [-.06, 0, .06]) ballB(f, -.25 + dx, top, .075, .048, .044, .048, 'f#fbf6ee')
    // 屉盖（平放右后）
    cylB(f, .31, topB, -.12, .28, .024, 'k#cfa968')
    gRing(f, .31, topB + .026, -.12, .278, 'k#b88f52', .008)
    cylB(f, .31, topB + .024, -.12, .048, .026, 'k#b88f52')
    // 前右草莓大福碟（2 整 1 剖面）
    const py = dish(f, .17, topB, .14, .24, 'g#f4ece0', 'g#d5a3a8')
    sasaLeaf(f, .17, py, .14, .14, .21, .3)
    daifuku(f, .122, py, .105, false, .9)
    daifuku(f, .218, py, .105, false, .9)
    daifuku(f, .17, py, .19, true, .9)
    tagStand(f, -.31, topB, .22, '#d98a9a')
  }
  function w8_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    // 左后桧木薄板盛抹茶羊羹块与 4 片切件（竹叶衬底 + 红豆点）
    const by = board(f, -.20, topB, -.08, .46, .26, 'w#cfa573', .022)
    yokanBlock(f, -.30, by, -.09)
    for (let k = 0; k < 4; k++) yokanSlice(f, -.14 + k * .042, by, -.09, .032, .095)
    for (const dx of [-.04, .04]) f.ball(-.30 + dx, by + .074, -.09, .018, .014, .018, '#7c2d2b')
    // 右后草莓大福碟（2 剖面 1 整）
    const py = dish(f, .24, topB, -.08, .26, 'g#f4ece0', 'g#d5a3a8')
    sasaLeaf(f, .24, py, -.08, .14, .22, .35)
    daifuku(f, .178, py, -.055, true, .96)
    daifuku(f, .302, py, -.055, true, .96)
    daifuku(f, .24, py, -.13, false, .95)
    // 前部两串三色团子、小兔一只与小碗鸡蛋
    mochiSkewer(f, -.24, topB, .08)
    mochiSkewer(f, -.11, topB, .08)
    sasaLeaf(f, .02, topB, .17, .11, .14, 0)
    bunnyDango(f, .02, topB + .002, .17, .9, .05, false)
    eggBowl(f, .24, topB, .175, .17)
  }
  function w8_2(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .50, .056, 4, 1, 'w#d2ae7c', '#b84a3e')
    const [c0, c1, c2, c3] = tr.cells
    for (const c of tr.cells) sasaLeaf(f, c.x, tr.floorY, c.z, .13, .36, 0)
    // 列 0：两只月兔团子对角错位（正视与侧视均分开不叠罗汉）
    bunnyDango(f, c0.x - .046, tr.floorY, c0.z + .09, .95, .12, true)
    bunnyDango(f, c0.x + .046, tr.floorY, c0.z - .09, .95, -.12, true)
    // 列 1：前两枚剖面草莓大福露红芯 + 后一枚整果草莓大福（品字形）
    daifuku(f, c1.x - .048, tr.floorY, c1.z + .09, true, .9)
    daifuku(f, c1.x + .048, tr.floorY, c1.z + .09, true, .9)
    daifuku(f, c1.x, tr.floorY, c1.z - .085, false, .9)
    // 列 2：2×3 抹茶羊羹小方块各点一颗蜜红豆，全部独立可见
    for (const dx of [-.052, .052]) for (const dz of [-.11, 0, .11]) {
      yokanSlice(f, c2.x + dx, tr.floorY, c2.z + dz, .082, .088)
      f.ball(c2.x + dx, tr.floorY + .064, c2.z + dz, .016, .012, .016, '#7c2d2b')
    }
    // 列 3：竹叶上 2×3 白玉团子整齐六颗
    for (const dx of [-.042, .042]) for (const dz of [-.10, 0, .10]) ballB(f, c3.x + dx, tr.floorY, c3.z + dz, .052, .048, .052, 'f#fbf6ee')
  }


  // ---------- 10 麦穗巷：麦穗吐司、肉桂卷、牛角包、草莓夹心蛋糕（含复用冬日餐桌 shortcake） ----------
  function toastSlice(g, x, y0, z, yaw = 0, s = 1) {
    const uf = sub(g, x, y0, z, yaw, s)
    boxB(uf, 0, 0, 0, .13, .135, .026, '#b87435')
    boxB(uf, 0, .01, 0, .098, .112, .03, '#f7e7c0')
    uf.ball(0, .13, 0, .11, .032, .03, '#c6833f')
  }
  // 吐司木架：子坐标系（可带 yaw 使吐司切面朝向客人）+ 5 片隔板（4 槽），返回子系 g 与局部槽位
  function toastRack(g, x, y0, z, n = 4, yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    const pitch = .068, w = n * pitch + .02, topLocal = .016
    boxB(uf, 0, 0, 0, w, .016, .15, 'w#b58556')
    for (let k = 0; k <= n; k++) boxB(uf, -(n * pitch) / 2 + k * pitch, topLocal, 0, .009, .056, .14, 'w#9a6b42')
    const centers = []
    for (let k = 0; k < n; k++) centers.push(-(n * pitch) / 2 + (k + .5) * pitch)
    return { g: uf, topLocal, centers }
  }
  function cinnamonRoll(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    cylB(uf, 0, 0, 0, .102, .046, '#c9843c')
    cylB(uf, 0, .044, 0, .094, .012, '#f0d8a8')
    gRing(uf, 0, .055, 0, .084, '#8c4e26', .008)
    gRing(uf, 0, .055, 0, .046, '#8c4e26', .008)
    cylB(uf, 0, .048, 0, .02, .01, '#7c4320')
    boxB(uf, 0, .059, 0, .098, .004, .011, '#fff3dc', .4)
  }
  // 新月牛角包：7 段相切弧段沿圆弧排布成新月（中段饱满两端尖，段间烤色酥皮纹），各段底落 y0
  function croissant(g, x, y0, z, s = 1, yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, s), R = .084
    for (let k = 0; k < 7; k++) {
      const a = (k - 3) * .31, m = Math.abs(k - 3) / 3, r = .0215 * (1 - .58 * m)
      const u = R * Math.sin(a), v = -R * (1 - Math.cos(a))
      uf.ball(u, r * 1.04, v, r * 2.65, r * 2.08, r * 1.95, k % 2 ? 'g#d98c34' : 'g#e49c42', a, 0)
      if (k % 2 === 1) uf.box(u, r * 2.08, v, .006, .004, r * 1.6, '#b46925', a, 0)
    }
  }
  // 草莓夹心蛋糕切件：五层清晰糕体 + 前切奶油层草莓果粒 + 顶裱花与草莓（13 图元）
  function shortcakeSlice(g, x, y0, z, yaw = 0, s = 1) {
    const uf = sub(g, x, y0, z, yaw, s)
    const layers = [[.026, '#f3d497'], [.011, '#c93f4a'], [.019, '#fff6e6'], [.025, '#f0cc8c'], [.017, '#fff6e6']]
    let y = 0
    for (const [h, c] of layers) { softB(uf, 0, y, 0, .128, h, .112, c); y += h }
    for (const dx of [-.032, .032]) uf.ball(dx, .035, .053, .032, .026, .014, '#d63642')
    for (const dx of [-.04, 0, .04]) ballB(uf, dx, y, -.024, .032, .025, .032, '#fff9ee')
    ballB(uf, 0, y, .018, .048, .046, .046, '#cc3b45')
    for (let k = 0; k < 2; k++) { const la = k * 1.57 + .3, ld = .046; uf.detail('leaf', -Math.sin(la) * ld * .5, y + .041, .018 - Math.cos(la) * ld * .5, .03, .012, ld, '#5d9148', la, 0) }
  }
  function wheatSprig(g, x, y0, z, yaw = .45) {
    const uf = sub(g, x, y0, z, yaw, 1)
    bar(uf, 0, .003, -.065, 0, .003, .085, .006, '#c7a356')
    for (let k = 0; k < 4; k++) {
      const zz = -.012 + k * .02
      for (const s of [-1, 1]) uf.ball(s * .009, .007, zz, .016, .014, .026, k % 2 ? '#dcb768' : '#e5c37a', s * .38, 0)
    }
  }
  function milkGlassBottle(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    cylB(uf, 0, 0, 0, .075, .14, 'g#f7f4ea')
    cylB(uf, 0, .14, 0, .042, .04, 'g#f7f4ea')
    cylB(uf, 0, .18, 0, .044, .02, '#5c87a8')
    boxB(uf, 0, .05, .0375, .05, .06, .005, '#5c87a8')
  }
  function w10_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54, 'w#c19361')
    // 复用冬日餐桌.js shortcake 母件（scale .44 -> 外径约 .352m、高约 .234m，底贴 topB）
    host.placeAsset(f, 'shortcake', -.24, topB, -.04, { scale: .44 })
    // 右白瓷碟放一块五层草莓蛋糕切件展示切面，前摆一只肉桂卷
    const py = dish(f, .24, topB, -.06, .2, 'g#f6efe2', 'm#c9a45c')
    shortcakeSlice(f, .24, py, -.06, .12, 1.0)
    cinnamonRoll(f, .17, topB, .18, .95)
    cinnamonRoll(f, .31, topB, .17, .95)
    wheatSprig(f, -.06, topB, .22)
    tagStand(f, .40, topB, .21, '#b84338')
  }
  function w10_1(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .50, .05, 3, 1, 'w#c89b64', '#b87435')
    for (const c of tr.cells) boxB(f, c.x, tr.floorY, c.z, c.w - .004, .004, c.d - .004, '#f7f0df')
    const py0 = tr.floorY + .004
    // 左格两块草莓夹心蛋糕切件并排（间距大于切块宽）
    shortcakeSlice(f, tr.cells[0].x - .066, py0, tr.cells[0].z + .01, .06, .88)
    shortcakeSlice(f, tr.cells[0].x + .066, py0, tr.cells[0].z - .01, -.06, .88)
    // 中格两只肉桂卷微错位
    cinnamonRoll(f, tr.cells[1].x - .06, py0, tr.cells[1].z - .04, .95)
    cinnamonRoll(f, tr.cells[1].x + .06, py0, tr.cells[1].z + .04, .95)
    // 右格两只新月牛角包新月面朝前（yaw 近 0），前后错位互不相碰
    croissant(f, tr.cells[2].x - .03, py0, tr.cells[2].z - .095, .96, .1)
    croissant(f, tr.cells[2].x + .03, py0, tr.cells[2].z + .095, .96, -.08)
  }
  function w10_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54, 'w#b58556')
    // 左后吐司木架斜摆 -.45 弧度，四片吐司切面朝向客人且 X 占位收在左侧
    const rk = toastRack(f, -.28, topB, -.12, 4, -.45)
    rk.centers.forEach(du => toastSlice(rk.g, du, rk.topLocal, 0, PI / 2, .92))
    // 右半开放木托烘焙纸垫：后排两只肉桂卷、前排两只新月牛角包（无深盘遮挡）
    const pbY = board(f, .245, topB, -.04, .32, .42, 'w#c89b64', .014)
    boxB(f, .245, pbY, -.04, .28, .003, .38, '#f8f1e2')
    const py = pbY + .003
    cinnamonRoll(f, .16, py, -.14, .92)
    cinnamonRoll(f, .33, py, -.14, .92)
    croissant(f, .17, py, .06, .84, .08)
    croissant(f, .32, py, .08, .84, -.08)
    // 中缝一排牛奶瓶（牛奶）与面粉小方罐（面粉），X 完全避开吐司切片不被遮挡
    milkGlassBottle(f, -.085, topB, .175, 1.0)
    softB(f, .01, topB, .175, .10, .12, .088, '#e8dcc4')
    boxB(f, .01, topB + .12, .175, .092, .014, .078, '#d3c2a2')
    boxB(f, .01, topB + .036, .175 + .044, .055, .05, .004, '#f8f5ee')
    boxB(f, .01, topB + .062, .175 + .046, .036, .011, .003, '#5c87a8')
    wheatSprig(f, -.22, topB, .205, .4)
  }

  // ---------- 11 半刻咖啡：半刻美式、焦糖拿铁、手冲雪顶、牛奶、热可可 ----------
  function coffeeCup(g, x, y0, z, kind, cupCol = 'g#f5eee0', d = .115) {
    const top = dish(g, x, y0, z, d * 1.58, cupCol, 'm#c9a45c')
    const ch = d * .74
    cupB(g, x, top, z, d, ch, cupCol)
    handleR(g, x + d * .47, top + ch * .56, z, d * .54, d * .48, cupCol, 1)
    g.detail('ring', x, top + ch - .003, z, d * .97, .008, d * .97, cupCol)
    const surf = top + ch - .01
    cupLiquid(g, x, top, z, d, ch, 1 - .01 / ch, kind === 'latte' ? '#c4935e' : kind === 'caramel' ? '#d2a26e' : kind === 'cocoa' ? 'g#633720' : 'g#4a291b')
    if (kind === 'latte') {
      g.ball(x - .011, surf + .006, z + .008, .028, .005, .028, '#fff6e4')
      g.ball(x + .011, surf + .006, z + .008, .028, .005, .028, '#fff6e4')
      boxB(g, x, surf + .003, z - .007, .019, .004, .026, '#fff6e4', .785)
    } else if (kind === 'caramel') {
      for (let k = -1; k <= 1; k++) boxB(g, x + k * .016, surf + .004, z, .005, .004, .06, 'g#9d521f', .45)
      for (let k = -1; k <= 1; k++) boxB(g, x, surf + .007, z + k * .016, .005, .004, .06, 'g#b46328', -.45)
    } else if (kind === 'cocoa') {
      for (const [dx, dz] of [[-.022, -.012], [.02, -.015], [0, .02]]) g.ball(x + dx, surf + .009, z + dz, .026, .02, .026, '#fff8ec')
    } else {
      g.detail('ring', x, surf + .002, z, d * .76, .006, d * .76, '#d4a265')
    }
    return top + ch
  }
  // 敞口不锈钢拉花奶缸：凹杯钢身 + 内腔牛奶液面 + 左把 + 右前导流嘴（非密封罐）
  function milkPitcher(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    cupB(uf, 0, 0, 0, .1, .135, 'm#c6d0d6')
    cupLiquid(uf, 0, 0, 0, .1, .135, .80, 'g#f8f5ec')
    handleR(uf, -.046, .072, 0, .06, .075, 'm#c6d0d6', -1)
    bar(uf, .04, .12, 0, .066, .148, 0, .018, 'm#d6dde2')
  }
  function pourOverServer(g, x, y0, z) {
    g.detail('flask', x, y0 + .075, z, .16, .15, .16, 'g#8b4c26')
    cylB(g, x, y0 + .148, z, .074, .016, 'm#5b4638')
    g.detail('shade', x, y0 + .19, z, .17, .075, .17, 'g#f4ecdc', 0, PI)
    g.detail('ring', x, y0 + .226, z, .162, .01, .162, 'g#f4ecdc')
    g.detail('ring', x, y0 + .232, z, .146, .008, .146, '#fbf6ea')
    handleR(g, x + .075, y0 + .085, z, .08, .09, 'g#8b4c26', 1)
  }
  function snowTopCoffee(g, x, y0, z) {
    cupB(g, x, y0, z, .105, .17, 'g#5b3423')
    cylB(g, x, y0 + .168, z, .104, .012, 'g#6a3c27')
    const top = y0 + .18
    for (let k = 0; k < 5; k++) { const a = k * (2 * PI / 5); g.ball(x + Math.cos(a) * .03, top + .012, z + Math.sin(a) * .03, .042, .034, .042, '#fff8ec') }
    for (let k = 0; k < 3; k++) { const a = k * (2 * PI / 3) + .4; g.ball(x + Math.cos(a) * .014, top + .038, z + Math.sin(a) * .014, .034, .03, .034, '#fff8ec') }
    g.ball(x, top + .06, z, .026, .026, .026, '#fff8ec')
    for (const [dx, dz] of [[-.012, .008], [.014, -.006]]) boxB(g, x + dx, top + .072, z + dz, .008, .003, .008, '#6e432c')
  }
  function w11_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54, 'w#8f623c')
    // 半刻四款招牌现制饮品齐陈：热可可（棉花糖）、焦糖拿铁（焦糖网格）、半刻美式（油脂圈）、手冲雪顶（奶油旋峰）
    coffeeCup(f, -.33, topB, -.06, 'cocoa', 'g#b97152', .115)
    coffeeCup(f, -.10, topB, -.09, 'caramel', 'g#f4ecdc', .12)
    coffeeCup(f, .13, topB, -.06, 'black', 'g#e8e2d4', .115)
    cylB(f, .35, topB, -.05, .135, .01, 'w#c49b68')
    snowTopCoffee(f, .35, topB + .01, -.05)
    tagStand(f, -.20, topB, .19, '#9b4a3c')
    tagStand(f, .12, topB, .20, '#6e432c')
  }
  function w11_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54, 'w#9b6c43')
    pourOverServer(f, -.28, topB, -.11)
    milkGlassBottle(f, -.36, topB, .16, .85)
    cylB(f, -.02, topB, .02, .135, .01, 'w#c49b68')
    snowTopCoffee(f, -.02, topB + .01, .02)
    coffeeCup(f, .18, topB, .15, 'cocoa', 'g#9b4a3c', .1)
    coffeeCup(f, .36, topB, -.10, 'black', 'g#e6ded0', .105)
    tagStand(f, -.16, topB, .215, '#6e432c')
  }
  function w11_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .52, 'w#8c5f3e')
    // 前品鉴木桨托三杯（美式/焦糖拿铁/热可可）与后右麻袋咖啡豆 + 木勺咖啡豆前后错开
    boxB(f, -.04, topB, .12, .56, .022, .22, 'w#c49b64')
    boxB(f, -.37, topB, .12, .1, .022, .09, 'w#b58556')
    gRing(f, -.37, topB + .023, .12, .036, 'w#7d5136', .004)
    const bt = topB + .022
    coffeeCup(f, -.21, bt, .12, 'black', 'g#e8e2d4', .095)
    coffeeCup(f, -.04, bt, .12, 'caramel', 'g#f4ecdc', .095)
    coffeeCup(f, .13, bt, .12, 'cocoa', 'g#dce8e2', .095)
    burlapBeanBag(f, .33, topB, -.15)
    milkPitcher(f, -.05, topB, -.15, .95)
    wheatCoffeeScoop(f, .31, topB, .07)
    tagStand(f, -.36, topB, -.13, '#8a5a34')
  }
  function burlapBeanBag(g, x, y0, z) {
    softB(g, x, y0, z, .19, .18, .18, 'f#c2a47b')
    g.detail('ring', x, y0 + .16, z, .185, .022, .185, 'k#b59162')
    g.detail('ring', x, y0 + .135, z, .19, .014, .19, 'k#8f6c42')
    const m = moundB(g, x, y0 + .165, z, .145, .04, .145, '#3d261c')
    moundGrid(m, 4, 3, .078, .056, (dx, dz, yy, i) => g.ball(x + dx, yy + .007, z + dz, .023, .017, .029, i % 2 ? '#6b4430' : '#553424', i))
  }
  function wheatCoffeeScoop(g, x, y0, z) {
    bowlB(g, x, y0, z, .095, .04, 'k#cfa46e')
    bar(g, x + .04, y0 + .031, z, x + .12, y0 + .008, z, .015, 'w#8f623c')
    const m = moundB(g, x, y0 + .02, z, .068, .026, .068, '#3d261c')
    moundGrid(m, 3, 2, .038, .028, (dx, dz, yy, i) => g.ball(x + dx, yy + .004, z + dz, .02, .015, .026, i % 2 ? '#6b4430' : '#553424', i))
  }


  // ---------- 18 栗香记：糖炒栗子、栗子糕、栗子酱 ----------
  // 糖炒栗子：深褐亮釉壳 + 浅褐底脐斑（split 时顶部裂口露金黄栗肉与深裂口线）
  function roastedChestnut(g, x, y0, z, yaw = 0, split = false, s = 1) {
    const uf = sub(g, x, y0, z, yaw, s)
    ballB(uf, 0, 0, 0, .052, .042, .058, 'g#7d3c22')
    uf.ball(0, .022, .027, .024, .02, .012, '#c79a5e') // 底脐浅斑贴在 +z 侧
    if (split) {
      boxB(uf, 0, .038, 0, .024, .012, .03, '#f2cf72') // 裂口金肉
      boxB(uf, 0, .046, 0, .004, .005, .032, '#4a2114') // 裂口深色缝
    }
  }
  function chestnutCake(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    boxB(uf, 0, 0, 0, .07, .012, .07, '#b5833c') // 烤底
    softB(uf, 0, .012, 0, .068, .04, .068, '#dfb86c') // 栗蓉糕体
    boxB(uf, 0, .052, 0, .056, .005, .056, 'g#c98e45') // 栗蓉亮釉顶面
    ballB(uf, 0, .055, 0, .03, .02, .028, 'g#7d3c22') // 顶压半栗
  }
  function chestnutJamJar(g, x, y0, z, open = false, w = .15, h = .16) {
    if (!open) {
      g.detail('jam', x, y0 + h / 2, z, w, h, w, 'g#b57c3c')
      cylB(g, x, y0 + h - .004, z, w * .80, .022, 'm#c9a45c') // 铜盖嵌在罐颈口
      boxB(g, x, y0 + h * .3, z + w * .5, w * .56, h * .36, .006, '#f5ead2')
      boxB(g, x, y0 + h * .44, z + w * .5 + .0035, w * .44, .02, .002, '#7d3c22')
      g.ball(x, y0 + h * .345, z + w * .5 + .0045, .018, .016, .005, '#b58a48') // 标签栗子纹章
    } else {
      potB(g, x, y0, z, w, h, 'g#b57c3c')
      const jamY = potFill(g, x, y0, z, w, h, 'g#b57c3c', .84)
      ballB(g, x - .01, jamY - .004, z, w * .42, .03, w * .42, 'g#c98e45') // 酱面旋涡
      // 木勺斜插酱中，勺斗落在酱面、柄斜向上
      rod(g, x + .01, jamY - .02, z, x + .065, jamY + .14, z - .03, .014, 'w#9e7444')
      g.ball(x + .005, jamY + .012, z, .036, .02, .042, 'w#c99d66')
    }
  }
  function w18_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    // 左黑铁炒锅坐铸铁炉圈座（实底托圈托住圆底锅，绝无悬空感）糖炒栗子
    const wx = -.26, wz = -.04, wd = .32
    cylB(f, wx, topB, wz, .20, .022, 'm#3a3432')
    gRing(f, wx, topB + .022, wz, .21, 'm#524a46', .012)
    const wBase = topB + .022
    bowlB(f, wx, wBase, wz, wd, .14, 'm#3d3838')
    handleR(f, wx + wd * .48, wBase + .105, wz, .05, .06, 'm#3d3838', 1)
    handleR(f, wx - wd * .48, wBase + .105, wz, .05, .06, 'm#3d3838', -1)
    gRing(f, wx, wBase + .138, wz, wd * .98, 'm#54504e', .014)
    const m = moundB(f, wx, wBase + .055, wz, wd * .82, .075, wd * .82, '#3d3128')
    moundGrid(m, 4, 4, .15, .15, (dx, dz, yy, i) => roastedChestnut(f, wx + dx, yy - .006, wz + dz, i * .7, i % 3 === 0, .92))
    // 右牛皮纸糖栗袋（折口纸圈 + 红标）装 7 颗糖栗
    const bx = .26, bz = -.09
    softB(f, bx, topB, bz, .24, .22, .21, '#c8a878')
    gRing(f, bx, topB + .218, bz, .238, '#b89562', .026)
    boxB(f, bx, topB + .06, bz + .105, .11, .08, .005, '#f3e6c8')
    boxB(f, bx, topB + .09, bz + .108, .07, .022, .003, '#b84338')
    const bagTop = topB + .22
    roastedChestnut(f, bx, bagTop, bz, .2, false, 1)
    for (let k = 0; k < 6; k++) {
      const a = k * PI / 3 + .3
      roastedChestnut(f, bx + Math.cos(a) * .06, bagTop, bz + Math.sin(a) * .06, a, k % 2 === 1, .95)
    }
    // 前右栗子糕小碟：三块栗蓉糕品字摆放（与袋口前后错开不遮袋身）
    const ky = dish(f, .27, topB, .155, .21, 'g#f3ecdc', 'm#c9a45c')
    chestnutCake(f, .222, ky, .14, .86)
    chestnutCake(f, .318, ky, .14, .86)
    chestnutCake(f, .27, ky, .205, .86)
    // 锅与栗子糕碟之间的中前空档摆两颗裂口栗（不垫在锅底像锅脚）
    roastedChestnut(f, -.055, topB, .19, .3, true, 1)
    roastedChestnut(f, .035, topB, .175, -.4, true, 1)
  }
  function w18_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    // 左竹蒸笼六块栗子糕交错花形排布（每块 X 错开，正视也能看清六块糕与顶栗）
    const sx = -.23, sz = .04
    cylB(f, sx, topB, sz, .42, .10, 'k#d4b378')
    f.detail('ring', sx, topB + .03, sz, .426, .016, .426, 'k#a8824e')
    f.detail('ring', sx, topB + .086, sz, .426, .016, .426, 'k#a8824e')
    cylB(f, sx, topB + .10, sz, .38, .01, '#f7f0df')
    const top = topB + .11
    for (let i = 0; i < 6; i++) chestnutCake(f, sx + (i - 2.5) * .054, top, sz + (i % 2 ? -.05 : .05), .82)
    // 右三罐栗子酱：后一铜盖封罐、前一铜盖小罐、右一敞口木勺酱罐
    chestnutJamJar(f, .19, topB, -.11, false, .15, .16)
    chestnutJamJar(f, .15, topB, .15, false, .135, .135)
    chestnutJamJar(f, .37, topB, .08, true, .155, .13)
    // 蒸笼与罐之间的前缝摆一颗带壳栗点缀
    roastedChestnut(f, .01, topB, .225, .4, false, .95)
  }
  function w18_2(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .52, .052, 3, 1, 'w#b58556', '#7d3c22')
    const [c0, c1, c2] = tr.cells
    // 格 0 / 格 1：浅矮格内堆满糖炒栗（底丘承托 + 紧密栗堆，像干货斗里的满满炒栗）
    for (const [c, split] of [[c0, false], [c1, true]]) {
      const m = moundB(f, c.x, tr.floorY, c.z, c.w - .04, .045, .30, '#4a2a1b')
      moundGrid(m, 4, 4, .13, .22, (dx, dz, yy, i) => roastedChestnut(f, c.x + dx, yy - .01, c.z + dz, i * .7, split, .92))
    }
    // 格 2：后小罐栗子酱 + 前三块栗子糕一字排开在瓷碟上
    chestnutJamJar(f, c2.x, tr.floorY, c2.z - .145, false, .11, .11)
    const ky = dish(f, c2.x, tr.floorY, c2.z + .095, .21, 'g#f3ecdc', 'm#c9a45c')
    for (const dx of [-.058, 0, .058]) chestnutCake(f, c2.x + dx, ky, c2.z + .095, .78)
  }

  // ---------- 20 糖燕儿：糖画、糖葫芦、龙须糖、糖花 ----------
  function sugarLollipop(g, kind, x, yBase, z, stickH, col = 'g#e39a2e') {
    bar(g, x, yBase - .008, z, x, yBase + stickH, z, .01, '#d9b878')
    const yc = yBase + stickH + .035
    if (kind === 'flower') {
      g.detail('petals', x, yc, z, .105, .026, .105, col, 0, PI / 2)
      g.ball(x, yc, z + .012, .03, .03, .018, 'g#f4cd6e')
    } else if (kind === 'swirl') {
      // 双环糖圈糖画（同心琥珀糖环 + 金糖心，不做十字轮圈）
      g.detail('ring', x, yc, z, .102, .018, .102, col, 0, PI / 2)
      g.detail('ring', x, yc, z + .002, .06, .016, .06, 'g#f0b647', 0, PI / 2)
      g.ball(x, yc, z + .008, .026, .026, .016, 'g#f4cd6e')
    } else {
      // 蝴蝶糖画：上下四片糖翼 + 糖身 + 两根糖须
      g.ball(x - .028, yc + .018, z, .052, .066, .018, col, .35, 0)
      g.ball(x + .028, yc + .018, z, .052, .066, .018, col, -.35, 0)
      g.ball(x - .021, yc - .024, z, .04, .044, .016, col, -.3, 0)
      g.ball(x + .021, yc - .024, z, .04, .044, .016, col, .3, 0)
      rod(g, x, yc - .042, z + .004, x, yc + .042, z + .004, .016, 'g#c97c1f')
      bar(g, x - .004, yc + .038, z + .004, x - .024, yc + .062, z + .004, .005, col)
      bar(g, x + .004, yc + .038, z + .004, x + .024, yc + .062, z + .004, .005, col)
    }
  }
  function sugarFlowerFlat(g, x, y0, z, col = 'g#e39a2e', d = .078) {
    g.detail('petals', x, y0, z, d, d * .24, d, col, .3, 0)
    g.ball(x, y0 + d * .05, z, d * .28, d * .2, d * .28, 'g#f4cd6e')
  }
  function sugarFlowerPlateItem(g, x, y0, z, col, d = .066, leafCol = 'g#8ba65c') {
    g.detail('leaf', x - d * .42, y0 + .002, z - d * .42, d * .38, .01, d * .78, leafCol, .8, 0)
    sugarFlowerFlat(g, x, y0, z, col, d)
  }
  function tanghuluLying(g, x, y0, z) {
    // 沿 Z 躺放的 4 果糖葫芦（果底切在台面 y0，签穿心，间距 .05 大于果径 .048）
    bar(g, x, y0 + .024, z - .03, x, y0 + .024, z + .24, .009, '#d9b878')
    for (let k = 0; k < 4; k++) g.ball(x, y0 + .024, z + k * .05, .048, .048, .048, k % 2 ? 'g#c82e29' : 'g#d2342d')
  }
  // 龙须糖纸杯丝茧：彩色纸杯与杯口圈 + 内腔底托象牙金丝茧 + 4 组弧形细丝纹 + 顶一颗红枸杞
  function dragonBeardCocoon(g, x, y0, z, cupCol = '#f5eee0', bandCol = '#d97b8e') {
    const ch = .062
    cupB(g, x, y0, z, .105, ch, cupCol)
    g.detail('ring', x, y0 + ch - .006, z, .104, .012, .104, bandCol)
    const innerFloor = y0 + .15 * ch, yc = innerFloor + .036
    ballB(g, x, innerFloor, z, .088, .072, .088, 'g#f3e4c2')
    for (let k = 0; k < 4; k++) {
      const a = k * PI / 4 + .2, ca = Math.cos(a), sa = Math.sin(a)
      const p = phi => [x + ca * .044 * Math.sin(phi) * .97, yc + .036 * Math.cos(phi) * .97, z + sa * .044 * Math.sin(phi) * .97]
      const A = p(-.62), B = p(0), C = p(.62)
      bar(g, A[0], A[1], A[2], B[0], B[1], B[2], .0045, '#fff7e2')
      bar(g, B[0], B[1], B[2], C[0], C[1], C[2], .0045, '#fff7e2')
    }
    g.ball(x, innerFloor + .074, z, .018, .015, .018, 'g#c93c33')
  }
  // 斜插竹筒糖葫芦：签从筒内填充面锚点伸出，3 颗山楂沿签线按间距 .053 排布（球心距 > 直径 .05）
  function skewerTilt(g, x0, y0, z0, leanAz, yTip, rimY, leanR = .06) {
    const x1 = x0 + Math.cos(leanAz) * leanR, z1 = z0 + Math.sin(leanAz) * leanR
    bar(g, x0, y0, z0, x1, yTip, z1, .01, '#d9b878')
    const L = Math.hypot(x1 - x0, yTip - y0, z1 - z0), st = .053 / L
    const tStart = Math.max(.15, (rimY - y0) / (yTip - y0) + .19)
    for (const t of [tStart, tStart + st, tStart + 2 * st]) {
      g.ball(x0 + (x1 - x0) * t, y0 + (yTip - y0) * t, z0 + (z1 - z0) * t, .05, .05, .05, 'g#c82e29')
    }
  }
  function w20_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    // 左中木座插五支糖画（后三：花、双环、蝴蝶；前两低插花与双环，不同造型高低错开）
    const bx = -.14, bz = -.09, bw = .62, bd = .24, bh = .05
    boxB(f, bx, topB, bz, bw, bh, bd, 'w#8f623c')
    boxB(f, bx, topB + .014, bz + bd / 2 + .001, .18, .03, .005, '#f5ead2')
    const bTop = topB + bh
    sugarLollipop(f, 'flower', bx - .21, bTop, bz - .055, .205, 'g#e39a2e')
    sugarLollipop(f, 'swirl', bx, bTop, bz - .055, .24, 'g#df9128')
    sugarLollipop(f, 'butterfly', bx + .21, bTop, bz - .055, .21, 'g#e5a63c')
    sugarLollipop(f, 'swirl', bx - .105, bTop, bz + .06, .125, 'g#d98824')
    sugarLollipop(f, 'flower', bx + .105, bTop, bz + .06, .13, 'g#edb04c')
    // 右大理石凝糖板（四朵琥珀/玫红/金糖花与铜勺）
    const sx = .33, sz = .02, slabY = topB + .024
    boxB(f, sx, topB, sz, .23, .024, .44, '#e6e2da')
    const fCols = ['g#e39a2e', 'g#d97b8e', 'g#e8a638', 'g#e39a2e']
    ;[-.16, -.065, .03, .125].forEach((dz, i) => sugarFlowerFlat(f, sx - .035, slabY, sz + dz, fCols[i], .076))
    cupB(f, .39, slabY, sz - .08, .06, .034, 'm#c98346')
    boxB(f, .39, slabY, sz + .01, .011, .012, .15, 'm#c98346') // 勺柄平放石板接勺斗
  }
  function w20_1(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .50, .048, 1, 1, 'w#c49b68', '#c8322b')
    const fY = tr.floorY
    // 左后五串红亮糖葫芦平行码放（间距 .068 大于果径不粘连）
    for (let k = 0; k < 5; k++) tanghuluLying(f, -.34 + k * .066, fY, -.19)
    // 前左三杯龙须糖纸杯（一字排开互不相叠，杯身与金丝茧完整露出矮盘沿）
    dragonBeardCocoon(f, -.30, fY, .155, '#f5eee0', '#d97b8e')
    dragonBeardCocoon(f, -.17, fY, .155, '#f0d5d0', '#c85b6b')
    dragonBeardCocoon(f, -.04, fY, .155, '#e6efe8', '#6f9c7e')
    // 右半糖花小碟四朵（琥珀、玫粉、金、浅橙四色糖花配糖叶）
    const dy = dish(f, .27, fY, .04, .25, 'g#f6efe2', 'm#c9a45c')
    sugarFlowerPlateItem(f, .23, dy, 0, 'g#e39a2e')
    sugarFlowerPlateItem(f, .31, dy, 0, 'g#d97b8e')
    sugarFlowerPlateItem(f, .23, dy, .08, 'g#e8a638')
    sugarFlowerPlateItem(f, .31, dy, .08, 'g#e8873c')
  }
  function w20_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    // 左竹节筒四向斜插糖葫芦（签底锚在筒内填充面，山楂串高于筒口散开）
    const tx = -.28, tz = -.05, tw = .21, th = .22
    potB(f, tx, topB, tz, tw, th, 'w#b89558')
    gRing(f, tx, topB + .05, tz, tw * .97, 'w#8a6f3e', .016)
    gRing(f, tx, topB + th - .015, tz, tw * .98, 'w#8a6f3e', .018)
    const fillY = potFill(f, tx, topB, tz, tw, th, '#8c7348', .80)
    for (let k = 0; k < 4; k++) {
      const a = k * PI / 2 + .4
      skewerTilt(f, tx + Math.cos(a) * .02, fillY, tz + Math.sin(a) * .02, a, topB + .38, topB + th, .065)
    }
    // 中三杯龙须糖（后二前一品字形）+ 右糖花瓷碟四朵（均不叠挡）
    dragonBeardCocoon(f, -.015, topB, -.14, '#f5eee0', '#d97b8e')
    dragonBeardCocoon(f, .13, topB, -.14, '#f0d5d0', '#c85b6b')
    dragonBeardCocoon(f, .058, topB, .005, '#e6efe8', '#6f9c7e')
    const dy = dish(f, .32, topB, .09, .22, 'g#f6efe2', 'm#c9a45c')
    sugarFlowerPlateItem(f, .284, dy, .054, 'g#e39a2e')
    sugarFlowerPlateItem(f, .356, dy, .054, 'g#d97b8e')
    sugarFlowerPlateItem(f, .284, dy, .126, 'g#e8a638')
    sugarFlowerPlateItem(f, .356, dy, .126, 'g#e8873c')
  }


  // ---------- 21 松风茶屋：松风煎茶、松风热茶、松风茶点、茶叶 ----------
  function yunomiCup(g, x, y0, z, d = .085, glaze = 'g#b7a894', tea = 'g#c2cc7a') {
    const h = d * .76
    cupB(g, x, y0, z, d, h, glaze)
    const surf = cupLiquid(g, x, y0, z, d, h, .78, tea)
    boxB(g, x + d * .12, surf, z - .006, .016, .003, .008, '#5a7a3e', .5)
  }
  // 侧把急须：圆腹釉身 + 盖与钮 + 前向 spout 壶嘴（宽端嵌壶腹）+ 左横木柄
  function senchaKyusu(g, x, y0, z, glaze = 'g#53665a') {
    potB(g, x, y0, z, .17, .105, glaze)
    cylB(g, x, y0 + .102, z, .125, .016, glaze)
    ballB(g, x, y0 + .118, z, .028, .022, .028, 'w#7d5136')
    // 壶嘴朝 +z 偏前：方向 u = (0, .62, .78) 单位化，宽端 S 嵌在壶前壁
    const uy = .62, uz = Math.sqrt(1 - uy * uy), len = .085
    const sx = x, sy = y0 + .052, sz = z + .058 // 宽口中心略入壶壁
    g.detail('spout', sx, sy + .5 * len * uy, sz + .5 * len * uz, .056, len, .056, glaze, 0, Math.acos(uy))
    rod(g, x - .055, y0 + .06, z, x - .175, y0 + .068, z, .025, 'w#7d5136')
  }
  // 铸铁铁壶带弓形提梁（铁身 + 铜圈 + 盖钮 + arch 提手）
  function tetsubin(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    potB(uf, 0, 0, 0, .22, .135, 'm#45413e')
    gRing(uf, 0, .128, 0, .21, 'm#6d6762', .012)
    cylB(uf, 0, .132, 0, .13, .016, 'm#3b3735')
    ballB(uf, 0, .148, 0, .03, .024, .03, 'm#c9a45c')
    uf.detail('arch', 0, .11, 0, .19, .16, .018, 'm#3a3532', 0, 0) // 弓形提梁两脚嵌壶肩
  }
  // 竹帘垫（6 竹条并排 + 2 根边缘棉线，中央留平整条面放器物）
  function bambooMat(g, x, y0, z, w, d, nSlats = 6) {
    const inner = d - .028, sw = inner / nSlats
    for (const s of [-1, 1]) boxB(g, x, y0, z + s * (d / 2 - .007), w, .008, .014, 'k#b88f52') // 两端包边与竹条同高
    for (let k = 0; k < nSlats; k++) boxB(g, x, y0, z - inner / 2 + (k + .5) * sw, w - .01, .008, sw - .002, k % 2 ? 'k#d4b378' : 'k#c9a668')
    return y0 + .008
  }
  function pineSprig(g, x, y0, z, yaw = 1.35) {
    g.detail('sprig', x, y0, z, .07, .06, .10, 'u#3f6d4e', yaw, -.12)
  }
  function senbeiCracker(g, x, y0, z, yaw = 0) {
    cylB(g, x, y0, z, .076, .017, '#d8a35c')
    gRing(g, x, y0 + .016, z, .072, '#b57938', .004)
    for (const [dx, dz] of [[-.014, -.01], [.015, -.008], [0, .014]]) ballB(g, x + dx, y0 + .017, z + dz, .01, .006, .007, '#f6e7c6')
  }
  function matchaCookie(g, x, y0, z) {
    cylB(g, x, y0, z, .066, .026, 'g#8ea668')
    ballB(g, x, y0 + .026, z, .022, .014, .032, '#ead7a4')
  }
  function w21_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .88, .50, .05, 1, 1, 'w#8c5f3e', null)
    const mt = bambooMat(f, -.14, tr.floorY, -.04, .46, .34, 6)
    senchaKyusu(f, -.19, mt, -.06, 'g#53665a')
    yunomiCup(f, 0, mt, -.11, .085, 'g#b7a894', 'g#c2cc7a')
    yunomiCup(f, 0, mt, .04, .085, 'g#8b9c88', 'g#c8d080')
    // 右后茶叶小罐、右前浅瓷碟四枚芝麻煎餅（罐不挡碟，饼碟完整露出）
    teaCaddy(f, .33, tr.floorY, -.125, .12, .145, 'm#7d9687', '#3f6b4e')
    const py = dish(f, .24, tr.floorY, .115, .22, 'g#e8ddc8', 'm#b78f5c')
    for (const du of [-.042, .042]) for (const dv of [-.042, .042]) senbeiCracker(f, .24 + du, py, .115 + dv)
    pineSprig(f, -.33, tr.floorY + .002, .175, 1.3)
  }
  function w21_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52, 'w#9b6c43')
    // 左木炉座（炉口暗膛与炭火光）上坐铸铁铁壶
    const bx = -.28, bz = -.06
    boxB(f, bx, topB, bz, .26, .10, .24, 'w#6e442c')
    boxB(f, bx, topB + .02, bz + .121, .15, .052, .005, '#2b201e')
    boxB(f, bx, topB + .024, bz + .124, .11, .016, .004, 'g#e07a2e')
    tetsubin(f, bx, topB + .10, bz, 1.0)
    // 右竹帘茶席三杯松风热茶一字排，席前竹茶则放煎茶叶
    const mt = bambooMat(f, .18, topB, .02, .40, .38, 6)
    yunomiCup(f, .04, mt, .0, .088, 'g#b7a894', 'g#c6cf86')
    yunomiCup(f, .18, mt, .0, .088, 'g#8b9c88', 'g#c6cf86')
    yunomiCup(f, .32, mt, .0, .088, 'g#b7a894', 'g#c6cf86')
    teaScoop(f, .18, mt, .145, 'longjing', 0)
    pineSprig(f, -.33, topB + .002, .16, 1.4)
  }
  function w21_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52, 'w#b58556')
    // 左双层竹编点心架：下盘直接在底板上，四条竹腿立于下盘面支撑上盘（无穿盘立柱）
    const sx = -.22, sz = -.03
    cylB(f, sx, topB, sz, .44, .03, 'k#d4b378')
    gRing(f, sx, topB + .03, sz, .44, 'k#b88f52', .016)
    const lt = topB + .03, legH = .14
    for (const du of [-.16, .16]) for (const dv of [-.10, .10]) boxB(f, sx + du, lt, sz + dv, .028, legH, .028, 'k#b88f52')
    cylB(f, sx, lt + legH, sz, .34, .03, 'k#d4b378')
    gRing(f, sx, lt + legH + .03, sz, .34, 'k#b88f52', .016)
    // 下层中档 3 枚酱油煎餅（避开两侧腿位），上层 4 枚抹茶小饼
    for (const du of [-.085, 0, .085]) senbeiCracker(f, sx + du, lt, sz)
    const ut = lt + legH + .03
    for (const du of [-.042, .042]) for (const dv of [-.042, .042]) matchaCookie(f, sx + du, ut, sz + dv)
    // 右急须煎茶与一杯汤吞煎茶（小碟托），前松枝点缀
    senchaKyusu(f, .26, topB, -.10, 'g#4d5c50')
    const sy = dish(f, .26, topB, .17, .13, 'g#e9e0cc', 'w#7d5136')
    yunomiCup(f, .26, sy, .17, .08, 'g#b7a894', 'g#c2cc7a')
    pineSprig(f, .05, topB + .002, .18, 1.35)
    tagStand(f, -.22, topB, .232, '#3f6d4e')
  }

  // ---------- 24 雪灯便利店：牛奶、热可可、草莓、饭团、雪灯关东煮、橘子汽水、三明治 ----------
  // 饭团：饱满白米三角（a=PI/2 时 d 为 X 底宽、w 为 Z 厚、h 高，前后平三角面）+ 前后包边海苔带 + 梅干红点
  function onigiri(g, x, y0, z, yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    uf.gable(0, .056, 0, .056, .112, .116, '#fbf8ef', PI / 2, 0)
    boxB(uf, 0, 0, 0, .042, .052, .06, 'g#223b31')
    uf.ball(0, .082, .028, .018, .018, .012, '#d64a3e')
  }
  // 便利店厚切吐司 club 三明治块（吐司皮/芯与生菜番茄芝士层层平叠，切面利落不悬空）
  function clubSandwich(g, x, y0, z, yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    boxB(uf, 0, 0, 0, .118, .006, .094, '#d6a05a')
    softB(uf, 0, .006, 0, .116, .019, .092, '#f7e5b8')
    boxB(uf, 0, .025, 0, .124, .009, .1, '#77a94d')
    boxB(uf, 0, .034, 0, .113, .012, .088, '#d65649')
    boxB(uf, 0, .046, 0, .122, .01, .098, '#f2c64c')
    softB(uf, 0, .056, 0, .116, .019, .092, '#f7e5b8')
    boxB(uf, 0, .075, 0, .118, .006, .094, '#d6a05a')
    rod(uf, 0, .07, 0, 0, .114, 0, .005, '#d9b878')
    uf.ball(0, .118, 0, .013, .012, .013, '#c84036')
  }
  // 屋顶盒牛奶（方盒 + 三角屋顶 + 绿橙便利签条与蓝牛奶标）
  function milkCarton(g, x, y0, z, yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    boxB(uf, 0, 0, 0, .10, .14, .09, '#f8f6ee')
    uf.gable(0, .14 + .025, 0, .09, .05, .10, '#8fb8cf', PI / 2, 0) // gable a=PI/2 时 w=Z深、h 高、d=X底宽
    boxB(uf, 0, .045, .0455, .082, .065, .005, '#e8f2f6')
    boxB(uf, 0, .085, .048, .082, .012, .004, '#5c8fb0')
    boxB(uf, 0, .032, .048, .082, .01, .004, '#14705c')
  }
  // 热可可外带纸杯（杯身 + 绿橙杯套 + 盖 + 饮口小片）
  function hotCocoaCup(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    cupB(uf, 0, 0, 0, .098, .14, '#f3ead8')
    cylB(uf, 0, .035, 0, .098, .052, '#14705c') // 绿杯套圈（略贴杯外壁）
    cylB(uf, 0, .14, 0, .104, .018, 'g#f6f3ea')
    boxB(uf, .015, .158, .02, .03, .006, .022, '#e88632') // 橙色饮口盖片
  }
  // 橘子汽水瓶（橙亮瓶身 + 瓶颈 + 金盖 + 绿白标签带）
  function orangeSoda(g, x, y0, z) {
    cylB(g, x, y0, z, .092, .17, 'g#e8932b')
    cylB(g, x, y0 + .17, z, .044, .05, 'g#e8932b')
    cylB(g, x, y0 + .22, z, .048, .018, 'm#d8b45c')
    cylB(g, x, y0 + .055, z, .094, .055, 'g#f6f2e6') // 标签带（直径略大于瓶身贴合外壁）
    cylB(g, x, y0 + .055, z, .096, .016, '#14705c')
  }
  function strawberryFruit(g, x, y0, z, s = 1) {
    ballB(g, x, y0, z, .054 * s, .058 * s, .054 * s, '#cc3f47')
    for (let k = 0; k < 2; k++) { const la = k * PI / 2 + .4, ld = .05 * s; g.detail('leaf', x - Math.sin(la) * ld * .5, y0 + .054 * s, z - Math.cos(la) * ld * .5, .034 * s, .014 * s, ld, '#5d8f4c', la, 0) }
  }
  function w24_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .50, .06, 3, 1, 'g#eef3ee', '#14705c')
    boxB(f, 0, .006, .252, .07, .012, .004, '#fc9438') // 前牌橙条呼应绿牌
    for (const c of tr.cells) boxB(f, c.x, tr.floorY, c.z, c.w - .01, .004, c.d - .04, '#f8f5ec')
    const top = tr.floorY + .004
    const c0 = tr.cells[0], c1 = tr.cells[1], c2 = tr.cells[2]
    // 左格三饭团扇形摆（中前两侧略后，三条海苔带与三颗梅干全部正对顾客露出，直接落格底）
    onigiri(f, c0.x - .078, top, c0.z - .048, .18)
    onigiri(f, c0.x, top, c0.z + .048, 0)
    onigiri(f, c0.x + .078, top, c0.z - .048, -.18)
    // 中格两块厚 club 三明治微外撇并排，层层切面朝向顾客
    clubSandwich(f, c1.x - .069, top, c1.z, .12)
    clubSandwich(f, c1.x + .069, top, c1.z - .02, -.12)
    // 右格两盒屋顶牛奶 + 前一杯热可可
    milkCarton(f, c2.x - .062, top, c2.z - .06, .04)
    milkCarton(f, c2.x + .062, top, c2.z - .06, -.04)
    hotCocoaCup(f, c2.x, top, c2.z + .14, .95)
  }
  function w24_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52, 'w#d8d2c2')
    // 左雪灯关东煮不锈钢方锅（高汤面 + 萝卜、水煮蛋与四串鱼丸串，食材底落锅底）
    const px = -.16, pz = -.03
    const tr = woodTray(f, px, topB, pz, .56, .38, .11, 1, 1, 'm#b8c2c8', '#14705c')
    const fY = tr.floorY, brothTop = fY + .064
    boxB(f, px, fY, pz, tr.cells[0].w, .064, tr.cells[0].d, 'g#d99b42')
    for (const du of [-.19, -.09]) for (const dv of [-.075, .075]) cylB(f, px + du, fY, pz + dv, .084, .088, '#f1e4c6')
    for (const dv of [-.07, .07]) ballB(f, px + .015, fY, pz + dv, .058, .072, .056, '#f3e2bc')
    // 四串鱼丸串斜靠锅内（竹签露出锅沿仅约 4.5cm 不竖高天线，每串两颗鱼蛋贴近汤面）
    for (const du of [.125, .205]) for (const dv of [-.075, .075]) {
      const bx = px + du, bz = pz + dv, tx = bx + .022, tz = bz - .012, yTip = tr.topY + .045
      bar(f, bx, fY, bz, tx, yTip, tz, .008, '#d9b878')
      for (const yy of [brothTop - .004, brothTop + .034]) {
        const t = (yy - fY) / (yTip - fY)
        f.ball(bx + (tx - bx) * t, yy, bz + (tz - bz) * t, .042, .042, .042, 'g#e5c186')
      }
    }
    // 右两瓶橘子汽水与一杯热可可（前排留白不叠瓶底）
    orangeSoda(f, .22, topB, -.11)
    orangeSoda(f, .36, topB, -.11)
    hotCocoaCup(f, .30, topB, .135, 1.0)
    tagStand(f, -.28, topB, .215, '#fc9438')
  }
  function w24_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54, 'w#e6ebe4')
    // 左白塑周转筐（绿橙标）四瓶橘子汽水错缝 Z 字排布：X 间距大于瓶径，正视四瓶独立不并成双颈瓶
    const cr = woodTray(f, -.23, topB, -.03, .44, .44, .11, 1, 1, 'g#f2f5f0', '#14705c')
    boxB(f, -.23, topB + .03, .19 + .002, .06, .014, .004, '#fc9438')
    for (const [du, dv] of [[-.147, .055], [-.049, -.055], [.049, .055], [.147, -.055]]) orangeSoda(f, -.23 + du, cr.floorY, -.03 + dv)
    // 右上浅草莓托盒（垫纸 + 3×2 六颗鲜红草莓，颗颗清楚）
    const pn = woodTray(f, .24, topB, -.11, .38, .25, .045, 1, 1, 'g#e3f1ef', null)
    boxB(f, .24, pn.floorY, -.11, .35, .004, .22, '#fbf6ea')
    const py = pn.floorY + .004
    for (const du of [-.09, 0, .09]) for (const dv of [-.055, .055]) strawberryFruit(f, .24 + du, py, -.11 + dv, .98)
    // 右前独立小木服务垫托一盒屋顶牛奶与一杯热可可（与草莓盒、左筐均留净距）
    const sb = board(f, .21, topB, .155, .30, .14, 'w#c9a36b', .012)
    milkCarton(f, .125, sb, .155, .06)
    hotCocoaCup(f, .30, sb, .155, .95)
  }


  // ---------- 26 拾光写真：雪灯相框、明信片套装、胶卷（非食品视觉语言：微缩雪灯画与胶片） ----------
  // 双层卡纸木相框：背板露木色外框边 + 米白卡纸 + 暮色天空/雪原 + 小雪松 + 路灯微缩画 + 后支脚（底落 y0）
  function snowLampFrame(g, x, y0, z, w, h, frameCol = 'w#7c4f33', yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    boxB(uf, 0, 0, 0, w, h, .018, frameCol) // 背板底贴 y0、正面 z=.009
    const t = w * .11, iw = w - 2 * t, ih = h - 2 * t
    boxB(uf, 0, t, .011, iw, ih, .004, '#f7f0e0') // 白卡纸背贴 .009 前至 .013
    // 雪原与天空在卡纸正面上下平接（雪顶 = 天底），都贴在 z=.013 面上
    boxB(uf, 0, t, .0145, iw * .86, ih * .24, .003, '#eef4f8')
    boxB(uf, 0, t + ih * .24, .0145, iw * .86, ih * .62, .003, '#6f8da6')
    // 两棵小雪松在雪原前（z 层与雪原前表面相接不互穿）
    for (const [ux, hh] of [[-iw * .27, ih * .22], [iw * .30, ih * .17]]) {
      uf.gable(ux, t + ih * .22 + hh / 2, .019, .006, hh, iw * .22, '#3f6556', PI / 2, 0)
    }
    // 路灯杆与暖灯球（在路灯侧前不与雪松重叠）
    bar(uf, iw * .06, t + .008, .019, iw * .06, t + ih * .64, .019, .007, '#3b3436')
    uf.ball(iw * .06, t + ih * .66, .021, .024, .024, .014, 'g#f2cf75')
    // 后背支脚：从背板后中上部斜落至 y0 底面
    bar(uf, 0, h * .52, -.011, 0, .006, -.072, .011, frameCol)
  }
  // 明信片套装：4 张白卡整齐叠 + 顶张迷你蓝雪画 + 纸腰封与红印（返回 topY 供叠放）
  function postcardBundle(g, x, y0, z, w = .21, d = .145, bandCol = '#b84a3e') {
    for (let k = 0; k < 4; k++) boxB(g, x, y0 + k * .005, z, w, .005, d, k % 2 ? '#f2ead8' : '#f9f3e6')
    const top = y0 + .02
    boxB(g, x + w * .14, top, z - .005, w * .52, .003, d * .62, '#7796ad')
    g.ball(x + w * .14, top + .006, z, .016, .006, .016, '#e8c76a')
    boxB(g, x - w * .32, top, z, .03, .003, d + .002, bandCol)
    boxB(g, x - w * .32, y0, z + d / 2 + .001, .03, .02, .004, bandCol)
    return top + .003
  }
  // 立放 35mm 胶卷筒（上下银盖夹黑身 + 橙色标签环，筒身圆润干净无悬空胶片耳）
  function filmCanister(g, x, y0, z, yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    cylB(uf, 0, 0, 0, .064, .008, 'm#b8c0c6')
    cylB(uf, 0, .008, 0, .06, .072, '#2f3238')
    cylB(uf, 0, .080, 0, .064, .008, 'm#b8c0c6')
    gRing(uf, 0, .046, 0, .063, '#d98a2b', .016)
  }
  // 横放胶卷（沿局部 Z 横躺，两端银圈贴底，胶片头平摊在台面上）
  function filmRollLying(g, x, y0, z, yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    cylZ(uf, 0, .032, 0, .06, .072, '#2f3238')
    cylZ(uf, 0, .032, -.034, .064, .01, 'm#b8c0c6')
    cylZ(uf, 0, .032, .034, .064, .01, 'm#b8c0c6')
    boxB(uf, .045, 0, .01, .06, .004, .04, '#9c6838') // 胶片平摊台面延伸
  }
  function postcardPrint(g, x, y0, z, w = .07, h = .12, yaw = 0) {
    // 立放明信片在卡座内（底落 y0，正面 +z 印小雪景）
    const uf = sub(g, x, y0, z, yaw, 1)
    boxB(uf, 0, 0, 0, w, h, .006, '#f8f2e4')
    boxB(uf, 0, h * .3, .004, w * .8, h * .56, .003, '#6f8da6')
    boxB(uf, 0, h * .18, .004, w * .8, h * .14, .003, '#eef4f8')
    uf.ball(w * .15, h * .48, .007, .012, .012, .006, 'g#f2cf75')
  }
  function w26_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .54, 'w#9b6c43')
    snowLampFrame(f, -.28, topB, -.06, .23, .27, 'w#7c4f33', .12)
    snowLampFrame(f, 0, topB, -.11, .21, .25, 'm#c9a45c', -.06)
    snowLampFrame(f, .24, topB, -.03, .19, .21, 'w#efe8d8', -.18)
    // 前排三卷立胶卷与一包明信片套装
    filmCanister(f, -.28, topB, .17, .3)
    filmCanister(f, -.17, topB, .175, -.4)
    filmCanister(f, -.06, topB, .17, 1.6)
    postcardBundle(f, .21, topB, .17, .21, .145, '#9b4a3c')
  }
  function w26_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52, 'w#b58556')
    // 左后小胡桃木雪灯相框
    snowLampFrame(f, -.25, topB, -.13, .20, .22, 'w#7c4f33', .05)
    // 左前木槽立卡座四张雪夜明信片
    const hx = -.25, hz = .12, hTop = topB + .034
    boxB(f, hx, topB, hz, .34, .034, .14, 'w#8c5f3e')
    for (const s of [-1, 1]) boxB(f, hx, hTop, hz + s * .058, .34, .03, .012, 'w#6e442c')
    for (let k = 0; k < 4; k++) postcardPrint(f, hx + (k - 1.5) * .078, hTop, hz, .068, .12, (k - 1.5) * .04)
    // 中列前后两包明信片套装
    postcardBundle(f, .07, topB, -.09, .22, .15, '#b84a3e')
    postcardBundle(f, .07, topB, .13, .22, .15, '#5b7f8c')
    // 右侧木托三卷立胶卷
    const tr = woodTray(f, .33, topB, 0, .26, .42, .045, 1, 1, 'w#9b6c43', null)
    for (const [ux, dz] of [[-.06, -.11], [.06, -.04], [-.04, .11]]) filmCanister(f, .33 + ux, tr.floorY, dz, .3 + dz * 4)
  }
  function w26_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .54, 'w#b58556')
    // 左前后两级实木台阶摆三幅相框（上排两竖幅、下排一横幅）
    boxB(f, -.18, topB, -.12, .52, .20, .20, 'w#9a6c43')
    boxB(f, -.18, topB, .09, .52, .10, .18, 'w#b58556')
    snowLampFrame(f, -.30, topB + .20, -.12, .21, .22, 'w#7c4f33', .04)
    snowLampFrame(f, -.06, topB + .20, -.12, .21, .22, 'm#c9a45c', -.04)
    snowLampFrame(f, -.18, topB + .10, .09, .24, .19, 'w#efe8d8', .02)
    // 右三卷胶卷（两立一横）与两包叠放明信片套装
    filmCanister(f, .18, topB, -.16, .4)
    filmCanister(f, .31, topB, -.16, -1.2)
    filmRollLying(f, .39, topB, .08, PI / 2)
    const t1 = postcardBundle(f, .22, topB, .14, .20, .14, '#b84a3e')
    postcardBundle(f, .22, t1, .14, .18, .125, '#5b7f8c')
  }

  // ---------- 28 鹿角奶茶：鹿角奶茶、珍珠奶茶、草莓奶昔（含复用冬日餐桌 boba12/pearls） ----------
  // 鹿角黑糖挂壁奶茶：奶茶杯身 + 6 道顺杯壁坡度的黑糖浆纹 + 封膜盖圈 + 粗吸管（杯底不挂外珠）
  function lujiaoCup(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    cupB(uf, 0, 0, 0, .105, .19, 'g#d8b184')
    // 自封膜盖下缘垂流而下的 6 道黑糖挂壁糖浆，圆棍中心微嵌杯壁（按 cupOuterDiam 贴合斜率不悬空）
    const lens = [.06, .105, .07, .12, .085, .05]
    for (let k = 0; k < 6; k++) {
      const a = k * (PI / 3) + .35, yB = .174, yA = yB - lens[k]
      const rB = cupOuterDiam(.105, .19, yB) * .5 - .003, rA = cupOuterDiam(.105, .19, yA) * .5 - .003
      rod(uf, Math.cos(a) * rA, yA, Math.sin(a) * rA, Math.cos(a) * rB, yB, Math.sin(a) * rB, .013, 'g#5e301c')
    }
    cylB(uf, 0, .188, 0, .108, .014, 'g#f6efe2')
    gRing(uf, 0, .2, 0, .106, 'g#b87b48', .006)
    rod(uf, .014, .18, 0, .026, .285, .006, .022, '#c84d3c')
  }
  // 珍珠奶茶：敞口奶茶杯（内腔满液奶泡顶）+ 液面内 6 粒沉半黑珍珠 + 杯底外圈 8 粒贴壁黑珍珠（底落 y0）+ 纸腰圈 + 吸管
  function pearlMilkTea(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    cupB(uf, 0, 0, 0, .11, .185, 'g#cfa878')
    const surf = cupLiquid(uf, 0, 0, 0, .11, .185, .91, 'g#f3e3c8')
    for (let k = 0; k < 5; k++) {
      const a = k * (2 * PI / 5)
      uf.ball(Math.cos(a) * .024, surf + .004, Math.sin(a) * .024, .022, .02, .022, '#3a2320')
    }
    uf.ball(0, surf + .005, 0, .022, .02, .022, '#3a2320')
    for (let k = 0; k < 8; k++) {
      const a = k * (PI / 4)
      uf.ball(Math.cos(a) * .048, .011, Math.sin(a) * .048, .022, .022, .022, '#3a2320')
    }
    const sleeveD = cupOuterDiam(.11, .185, .085) + .002
    cylB(uf, 0, .065, 0, sleeveD, .042, '#f4ead4')
    boxB(uf, 0, .077, sleeveD * .5 - .001, .026, .02, .004, '#8c4e26')
    rod(uf, -.012, .15, 0, -.026, .285, .008, .021, '#5a8f86')
  }
  // 草莓奶昔：粉杯 + 盖圈 + 双层奶油旋峰 + 顶草莓 + 吸管
  function strawberryShake(g, x, y0, z, s = 1) {
    const uf = sub(g, x, y0, z, 0, s)
    cupB(uf, 0, 0, 0, .108, .18, 'g#efb5c0')
    cylB(uf, 0, .178, 0, .106, .012, 'g#f6efe6')
    for (let k = 0; k < 6; k++) { const a = k * PI / 3; uf.ball(Math.cos(a) * .03, .2, Math.sin(a) * .03, .044, .036, .044, '#fff8ec') }
    uf.ball(0, .228, 0, .042, .034, .042, '#fff8ec')
    ballB(uf, .008, .242, .006, .038, .036, .038, '#d63c48')
    uf.detail('leaf', .008 - Math.sin(.4) * .019, .27, .006 - Math.cos(.4) * .019, .028, .012, .038, '#5d9148', .4, 0)
    rod(uf, -.02, .17, .01, -.034, .28, .018, .019, '#7fa8c9')
  }
  function cocoaMug(g, x, y0, z, s = 1, col = 'g#b97152') {
    const uf = sub(g, x, y0, z, 0, s)
    cupB(uf, 0, 0, 0, .1, .12, col)
    handleR(uf, .047, .066, 0, .055, .052, col, 1)
    const surf = cupLiquid(uf, 0, 0, 0, .1, .12, .88, 'g#633720')
    for (const [dx, dz] of [[-.018, 0], [.018, .005]]) uf.ball(dx, surf + .008, dz, .024, .02, .024, '#fff8ec')
  }
  function w28_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .88, .50, .055, 1, 1, 'w#b58556', '#8c4e26')
    for (const ux of [-.27, -.02, .23]) cylB(f, ux, tr.floorY, 0, .15, .012, 'w#a87c4c')
    lujiaoCup(f, -.27, tr.floorY + .012, 0, 1.0)
    pearlMilkTea(f, -.02, tr.floorY + .012, 0, 1.0)
    strawberryShake(f, .23, tr.floorY + .012, 0, 1.0)
  }
  function w28_1(g, x, y, z) {
    const f = sub(g, x, y, z)
    cylB(f, 0, 0, 0, .50, .024, 'w#9b6c43')
    gRing(f, 0, .025, 0, .50, 'm#c99355', .012)
    const top = .024
    // 复用冬日餐桌.js boba12 母件：sub 缩放 .36 并放在圆木盘左后（底面精确落在 top）
    host.boba12(sub(f, -.12, top - .0004, -.04, 0, .36), { pink: false })
    milkGlassBottle(f, .14, top, -.11, 1.2)
    cocoaMug(f, .11, top, .12, .92, 'g#b97152')
  }
  function w28_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    // 牛皮纸四格外带杯托（2×2 分格）+ 中央十字隔板上的矮提手（立在中央 z=0 隔条上，低于杯沿且远不碰杯）
    const cx = -.18, cw = .46, cd = .44
    const tr = woodTray(f, cx, topB, 0, cw, cd, .065, 2, 2, '#cbb392', null)
    const divTop = topB + .065
    for (const s of [-1, 1]) boxB(f, cx + s * .03, divTop, 0, .013, .13, .018, 'w#8c5f3e')
    boxB(f, cx, divTop + .13, 0, .084, .022, .022, 'w#9b6c43')
    const cells = tr.cells // [后左, 后右, 前左, 前右]
    lujiaoCup(f, cells[0].x, tr.floorY, cells[0].z, .92)
    pearlMilkTea(f, cells[1].x, tr.floorY, cells[1].z, .92)
    strawberryShake(f, cells[2].x, tr.floorY, cells[2].z, .88)
    cocoaMug(f, cells[3].x, tr.floorY, cells[3].z, .88, 'g#b97152')
    // 右侧茶叶小罐（茶叶）与瓷碟四颗鲜草莓（草莓）
    teaCaddy(f, .33, topB, -.15, .12, .15, 'm#b87d5c', '#7d3c22')
    const sy = dish(f, .31, topB, .11, .20, 'g#f6efe2', 'm#c9a45c')
    for (const dx of [-.042, .042]) for (const dz of [-.042, .042]) strawberryFruit(f, .31 + dx, sy, .11 + dz, .95)
  }

  const LAYOUTS = new Map([
    [7, [w7_0, w7_1, w7_2]],
    [8, [w8_0, w8_1, w8_2]],
    [10, [w10_0, w10_1, w10_2]],
    [11, [w11_0, w11_1, w11_2]],
    [18, [w18_0, w18_1, w18_2]],
    [20, [w20_0, w20_1, w20_2]],
    [21, [w21_0, w21_1, w21_2]],
    [24, [w24_0, w24_1, w24_2]],
    [26, [w26_0, w26_1, w26_2]],
    [28, [w28_0, w28_1, w28_2]],
  ])

  // 先完整校验再绘制，无效参数不留下半截组合；返回 true/false 与 snow_displays.js 的回退链兼容。
  function delicacies23(g, id, x, y, z, variant = 0) {
    if (!g || (typeof g !== 'object' && typeof g !== 'function')) throw new TypeError('delicacies23: g 必须是烘焙原语上下文')
    for (const m of ['box', 'ball', 'soft', 'gable', 'cone', 'detail']) {
      if (typeof g[m] !== 'function') throw new TypeError('delicacies23: g 缺少原语方法 ' + m)
    }
    if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(z)) throw new TypeError('delicacies23: x/y/z 必须为有限数')
    if (typeof variant !== 'number' || !Number.isFinite(variant)) throw new TypeError('delicacies23: variant 必须为有限数')
    const list = Number.isInteger(id) ? LAYOUTS.get(id) : null
    if (!list) return false
    const v = Math.trunc(variant)
    const idx = ((v % list.length) + list.length) % list.length
    list[idx](g, x, y, z)
    return true
  }
  host.delicacies23 = delicacies23
})()
