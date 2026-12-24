// 雪灯街坊 12 家店铺主题商品组合（离线烘焙组件）。仅暴露全局函数 wares23，其余实现封闭在 IIFE 内。
// 接口：wares23(g, id, x, y, z, variant = 0) -> boolean（绘制了本单负责的 12 家返回 true；非本单 id 不绘制返回 false）。
//   g       烘焙原语上下文（box / ball / soft / gable / cone / detail），本函数不增改 g 的属性。
//   id      负责 6 花舍、9 杂货、12 海鸥鲜铺、13 福满家、14 石磨小院、15 松子仓、
//           16 田野集、17 红果篮、22 纸铺、23 花房、25 玩具、27 洗衣。
//   x,y,z   外包围水平中心 (x, z) 与底面高度 y，正面朝 +z。
//   variant 省略时为 0；有限数值按 Math.trunc 后正取模（每家 3 款，负数亦安全）；非有限数或非数值抛 TypeError。
//           x/y/z 非有限数、g 缺少原语方法亦在绘制任何图元前抛 TypeError。
// 每款外包围宽 ≤ .96m、深 ≤ .60m、高 ≤ .48m，底面落在 y。只复用既有烘焙原语与既有 shape，不新增 shape、不改已烘焙数据。
(function () {
  'use strict'
  const host = typeof globalThis !== 'undefined' ? globalThis : window
  const PI = Math.PI

  // 子坐标系：局部 (u, y, v) 的 y 与烘焙原语一致为图元中心高度；相对 (ox, oy, oz) 平移、绕 Y 旋转 yaw 并缩放 s。
  // 满足 Ry(yaw)*Ry(a)*Rx(t) = Ry(yaw+a)*Rx(t)（cone 按烘焙原语只竖直绘制，故不传角度）。
  function sub(g, ox, oy, oz, yaw = 0, s = 1) {
    const ca = Math.cos(yaw), sa = Math.sin(yaw)
    const wx = (u, v) => ox + (ca * u + sa * v) * s
    const wz = (u, v) => oz + (ca * v - sa * u) * s
    return {
      box: (u, y, v, w, h, d, c, a = 0, t = 0) => g.box(wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
      ball: (u, y, v, w, h, d, c, a = 0, t = 0) => g.ball(wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
      soft: (u, y, v, w, h, d, c, a = 0, t = 0) => g.soft(wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
      gable: (u, y, v, w, h, d, c, a = 0, t = 0) => g.gable(wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
      cone: (u, y, v, r, h, c) => g.cone(wx(u, v), oy + y * s, wz(u, v), r * s, h * s, c),
      detail: (n, u, y, v, w, h, d, c, a = 0, t = 0) => g.detail(n, wx(u, v), oy + y * s, wz(u, v), w * s, h * s, d * s, c, a + yaw, t),
    }
  }

  // 按底面 y0 放置的基础图元，保证底面贴合支撑面、不陷入板材。
  function boxB(g, x, y0, z, w, h, d, c, a = 0, t = 0) { g.box(x, y0 + h / 2, z, w, h, d, c, a, t) }
  function softB(g, x, y0, z, w, h, d, c, a = 0, t = 0) { g.soft(x, y0 + h / 2, z, w, h, d, c, a, t) }
  function ballB(g, x, y0, z, w, h, d, c, a = 0, t = 0) { g.ball(x, y0 + h / 2, z, w, h, d, c, a, t) }
  function cylB(g, x, y0, z, d, h, c) { g.detail('tin', x, y0 + h / 2, z, d, h, d, c, 0, 0) }
  function potB(g, x, y0, z, w, h, c) { g.detail('planter', x, y0 + .498 * h, z, w, h, w, c) }
  function bowlB(g, x, y0, z, d, h, c) { g.detail('bowl', x, y0 + .5 * h, z, d, h, d, c) }
  function cupB(g, x, y0, z, d, h, c) { g.detail('cup', x, y0 + .5 * h, z, d, h, d, c) }

  // 两端精确落点的圆杆（tin）与方杆（box）。
  function rod(g, x1, y1, z1, x2, y2, z2, d, c) {
    const dx = x2 - x1, dy = y2 - y1, dz = z2 - z1, l = Math.hypot(dx, dy, dz)
    if (l < 1e-5) return
    g.detail('tin', (x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2, d, l, d, c, Math.atan2(dx, dz), Math.acos(Math.max(-1, Math.min(1, dy / l))))
  }
  function bar(g, x1, y1, z1, x2, y2, z2, th, c) {
    const dx = x1 === x2 && y1 === y2 && z1 === z2 ? 0 : x2 - x1, dy = y2 - y1, dz = z2 - z1, l = Math.hypot(dx, dy, dz)
    if (l < 1e-5) return
    g.box((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2, th, l, th, c, Math.atan2(dx, dz), Math.acos(Math.max(-1, Math.min(1, dy / l))))
  }
  // 竖直 XY 平面内的扁片（如鱼尾分叉、背鳍、飘带、书签），(x1,y1)->(x2,y2)，z 为中心深度。
  function blade(g, x1, y1, x2, y2, z, wid, th, c) {
    const dx = x2 - x1, dy = y2 - y1, l = Math.hypot(dx, dy)
    if (l < 1e-5) return
    g.box((x1 + x2) / 2, (y1 + y2) / 2, z, th, l, wid, c, PI / 2, Math.atan2(dx, dy))
  }
  // 右侧把手（C 形 handle 两端嵌在墙面 xWall 内 .006m）：xWall 为容器右壁 x，y 为把手中心高。
  function handleR(g, xWall, y, z, w, h, c, yaw = 0) {
    g.detail('handle', xWall + .155 * w - .006, y, z, w, h, .15 * w, c, yaw)
  }
  // 轻量浅碟（避免高开销 plate 网格）：底碟 + 口沿圈。
  function dish(g, x, y0, z, d, c, rim = 'm#c9a45c') {
    cylB(g, x, y0, z, d, .018, c)
    g.detail('ring', x, y0 + .017, z, d * .98, .012, d * .98, rim)
    return y0 + .02
  }
  // 木板底座，返回顶面高度。
  function board(g, x, y0, z, w, d, c = 'w#b88b5a') {
    boxB(g, x, y0, z, w, .018, d, c)
    return y0 + .018
  }
  // 价签小木座立牌（3 图元）：木座 + 米色牌 + 色条，全部落地在 y0。
  function tagStand(g, x, y0, z, accent = '#b84a3e') {
    boxB(g, x, y0, z, .09, .014, .04, 'w#8c5f3e')
    boxB(g, x, y0 + .014, z, .074, .052, .008, '#f2e8d2')
    boxB(g, x, y0 + .044, z + .005, .052, .012, .004, accent)
  }
  // 分格木托：底板 + 四壁 + 格挡互不重叠；格挡分段让开交叉位。返回每格净中心与内净尺寸。
  function woodTray(g, x, y0, z, w, d, h, nCols = 1, nRows = 1, wood = 'w#b58556', tagCol = null) {
    const t = .014, b = .018, floorY = y0 + b, wallH = h - b
    boxB(g, x, y0, z, w, b, d, wood)
    for (const s of [-1, 1]) boxB(g, x, floorY, z + s * (d / 2 - t / 2), w, wallH, t, wood)
    for (const s of [-1, 1]) boxB(g, x + s * (w / 2 - t / 2), floorY, z, t, wallH, d - 2 * t, wood)
    const innerW = w - 2 * t, innerD = d - 2 * t, cw = innerW / nCols, rd = innerD / nRows
    const uStart = i => -innerW / 2 + i * cw + (i > 0 ? .006 : 0)
    const uEnd = i => -innerW / 2 + (i + 1) * cw - (i < nCols - 1 ? .006 : 0)
    const vStart = j => -innerD / 2 + j * rd + (j > 0 ? .006 : 0)
    const vEnd = j => -innerD / 2 + (j + 1) * rd - (j < nRows - 1 ? .006 : 0)
    for (let i = 1; i < nCols; i++) boxB(g, x + (uStart(i) + uEnd(i - 1)) / 2, floorY, z, .012, wallH, innerD, wood)
    for (let j = 1; j < nRows; j++) {
      const vc = (vStart(j) + vEnd(j - 1)) / 2
      for (let i = 0; i < nCols; i++) {
        const a0 = uStart(i), a1 = uEnd(i)
        boxB(g, x + (a0 + a1) / 2, floorY, z + vc, a1 - a0, wallH, .012, wood)
      }
    }
    if (tagCol) {
      boxB(g, x, y0 + h * .3, z + d / 2 + .002, .11, .03, .005, '#f3e9d2')
      boxB(g, x, y0 + h * .3, z + d / 2 + .005, .07, .009, .003, tagCol)
    }
    const cells = []
    for (let j = 0; j < nRows; j++) for (let i = 0; i < nCols; i++) {
      const a0 = x + uStart(i), a1 = x + uEnd(i), b0 = z + vStart(j), b1 = z + vEnd(j)
      cells.push({ x: (a0 + a1) / 2, z: (b0 + b1) / 2, w: a1 - a0, d: b1 - b0 })
    }
    return { floorY, topY: y0 + h, cells }
  }
  // 在圆台盆（planter）内放一份贴合盆底的填充层（自盆底内面起到 fillFrac*h 高），返回填充面高度与可用半径。
  // planter 内壁在下半部最窄处内半径约 .25w；填充圆柱用直径 .45w 从盆底内面 y0+.144h 直升，四周不碰壁。
  function potFill(g, x, y0, z, w, h, col, fillFrac = .74) {
    const inFloor = y0 + .144 * h, top = y0 + fillFrac * h, fh = Math.max(.01, top - inFloor)
    cylB(g, x, inFloor, z, w * .45, fh, col)
    return top
  }
  // 圆丘顶面高度查询（食材在浅盘/篮中堆出柔和穹丘，单个食材按椭球方程落在丘面上）。
  function moundB(g, x, yBase, z, w, h, d, c) {
    ballB(g, x, yBase, z, w, h, d, c)
    return { x, yc: yBase + h / 2, z, rx: w / 2, ry: h / 2, rz: d / 2, top: yBase + h }
  }
  function onMound(m, dx, dz) {
    const q = 1 - (dx / m.rx) ** 2 - (dz / m.rz) ** 2
    return m.yc + m.ry * Math.sqrt(Math.max(0, q))
  }
  // 杯/罐把手：用 handle 默认 C 口朝 -X，与杯壁右侧平接。

  // ---------- 生鲜与果蔬小件（底面 y0 落地） ----------
  // 横躺带缨胡萝卜：根腹落在纸垫 padY 上（最低点留约 1.6mm 净距不陷纸），叶柄叶缨沿根轴向根冠侧舒展。
  // (mx, mz) 为根身中点水平位置；yaw 为根冠方位角（ey 水平方向 (sin yaw, cos yaw)），tilt 为根冠离水平仰角，roll 为绕根轴转角。
  function carrot(g, mx, padY, mz, yaw, tilt, roll, s, col = '#d98036') {
    const cy = Math.cos(yaw), sy = Math.sin(yaw), sT = Math.sin(tilt), cT = Math.cos(tilt), cr = Math.cos(roll), sr = Math.sin(roll)
    // B = Ry(yaw)*Rx(PI/2-tilt)*Ry(roll) 的三列
    const ex = [cr * cy - sr * sy * sT, sr * cT, -cr * sy - sr * cy * sT]
    const ey = [sy * cT, sT, cy * cT]
    const ez = [sr * cy + cr * sy * sT, -cr * cT, -sr * sy + cr * cy * sT]
    // carrotRoot23 车削轮廓截面最低点（含 1.9% 棱纹余量），据此把根腹贴到纸垫上方
    const prof = [[0, -.5], [.061, -.493], [.096, -.441], [.143, -.313], [.241, -.189], [.317, .016], [.39, .157], [.46, .243], [.483, .33], [.476, .375], [.421, .44], [.319, .479], [.142, .5], [0, .494]]
    const rH = Math.hypot(ex[1], ez[1])
    let minOffY = Infinity
    for (const [rn, yn] of prof) {
      const off = s * (ey[1] * (.248 + yn * .496) - rn * .247 * 1.019 * rH)
      if (off < minOffY) minOffY = off
    }
    const ox = mx - s * .248 * ey[0], oy = padY + .0016 - minOffY, oz = mz - s * .248 * ey[2]
    const P = (x, y, z) => [ox + s * (ex[0] * x + ey[0] * y + ez[0] * z), oy + s * (ex[1] * x + ey[1] * y + ez[1] * z), oz + s * (ex[2] * x + ey[2] * y + ez[2] * z)]
    const c1 = P(0, .248, 0), clamp1 = v => Math.max(-1, Math.min(1, v))
    g.detail('carrotRoot23', c1[0], c1[1], c1[2], .247 * s, .496 * s, .247 * s, col, Math.atan2(ey[0], ey[2]), Math.acos(clamp1(ey[1])))
    for (let j = 0; j < 5; j++) {
      const a = j * PI * .4, ca = Math.cos(a), sa = Math.sin(a)
      const dx = sa * Math.sin(.376), dy = Math.cos(.376), dz = ca * Math.sin(.376)
      const ux = dx * ex[0] + dy * ey[0] + dz * ez[0], uy = dx * ex[1] + dy * ey[1] + dz * ez[1], uz = dx * ex[2] + dy * ey[2] + dz * ez[2]
      const p1 = P(sa * .021, .512, ca * .021)
      g.soft(p1[0], p1[1], p1[2], .018 * s, .086 * s, .017 * s, '#4d8036', Math.atan2(ux, uz), Math.acos(clamp1(uy)))
      const lx = sa * Math.cos(1.12), ly = Math.sin(1.12), lz = ca * Math.cos(1.12)
      const vx = lx * ex[0] + ly * ey[0] + lz * ez[0], vy = lx * ex[1] + ly * ey[1] + lz * ez[1], vz = lx * ex[2] + ly * ey[2] + lz * ez[2]
      const p2 = P(sa * .029, .502, ca * .029)
      g.detail('leaf', p2[0], p2[1], p2[2], .084 * s, .094 * s, .24 * s, j % 2 ? '#447941' : '#80a745', Math.atan2(vx, vz), -Math.asin(clamp1(vy)))
    }
  }
  // 白菜：层叶抱合（外 4 片绿叶 + 内 3~4 片浅绿叶 + 嫩心），非圆球套壳。bottom 贴合 supportY。
  function cabbage(g, x, supportY, z, s = 1, innerCount = 3) {
    const y0 = supportY + .006 * s
    for (let k = 0; k < 4; k++) {
      const a = k * PI / 2 + .25
      g.detail('leaf', x + Math.cos(a) * .012 * s, y0, z + Math.sin(a) * .012 * s, .145 * s, .11 * s, .142 * s, k % 2 ? '#86a663' : '#78995a', a, -1.02)
    }
    for (let k = 0; k < innerCount; k++) {
      const a = k * (2 * PI / innerCount) + .85
      g.detail('leaf', x + Math.cos(a) * .008 * s, y0 + .022 * s, z + Math.sin(a) * .008 * s, .125 * s, .10 * s, .13 * s, k % 2 ? '#c1d198' : '#b2c88b', a, -1.26)
    }
    g.detail('leaf', x, y0 + .032 * s, z, .10 * s, .08 * s, .11 * s, '#d4e0b2', .4, -1.42)
    return y0 + .13 * s
  }
  // 香菇：菌柄 + 褐菇伞（gills 时加菌褶托），bottom y0 落地。
  function mushroom(g, x, y0, z, s = 1, gills = true) {
    cylB(g, x, y0, z, .042 * s, .076 * s, '#e9ddc4')
    if (gills) cylB(g, x, y0 + .062 * s, z, .104 * s, .012 * s, '#efe4cf')
    ballB(g, x, y0 + (gills ? .072 : .064) * s, z, .114 * s, .062 * s, .114 * s, '#8b6146')
  }
  // 土豆：椭圆微歪块茎 + 顶面细小芽眼窝（2 图元，不滚圆如球）。
  function potato(g, x, y0, z, a = 0, s = 1, col = '#967249') {
    ballB(g, x, y0, z, .086 * s, .068 * s, .128 * s, col, a)
    // 侧面一块小薯瘤让轮廓呈不规则块茎而非圆球/蛋
    const uf = sub(g, x, y0, z, a, s)
    ballB(uf, .032, .004, .012, .056, .048, .062, col)
    g.ball(x + Math.cos(a) * .02 * s, y0 + .058 * s, z - Math.sin(a) * .02 * s, .013 * s, .01 * s, .013 * s, '#5a412c')
    g.ball(x - Math.cos(a + .8) * .028 * s, y0 + .046 * s, z + Math.sin(a + .8) * .028 * s, .011 * s, .009 * s, .011 * s, '#5a412c')
  }
  // 苹果（红/黄）与蜜橘。
  function apple(g, x, y0, z, s = 1, col = 'g#b8443a') {
    ballB(g, x, y0, z, .09 * s, .084 * s, .09 * s, col)
    boxB(g, x, y0 + .082 * s, z, .01 * s, .028 * s, .01 * s, 'w#5e3c28')
    g.detail('leaf', x, y0 + .095 * s, z, .032 * s, .025 * s, .055 * s, '#5b8448', 1.1, -.25)
  }
  function tangerine(g, x, y0, z, s = 1, col = 'g#d88835') {
    ballB(g, x, y0, z, .092 * s, .072 * s, .092 * s, col)
    g.detail('leaf', x, y0 + .071 * s, z, .04 * s, .022 * s, .066 * s, '#588246', 2.2, -.12)
  }
  function strawberry(g, x, y0, z, a = 0, s = 1) {
    ballB(g, x, y0, z, .054 * s, .058 * s, .054 * s, '#c74349')
    for (let k = 0; k < 2; k++) g.detail('leaf', x, y0 + .054 * s, z, .046 * s, .022 * s, .082 * s, '#5d8f4c', a + k * PI / 2, .08)
  }
  // 平铺式红提小串：7 粒紧密相接同落盘面 + 藤梗 + 叶，不叠压悬空。
  function grapeCluster(g, x, y0, z, s = 1) {
    const cols = ['#7d4c65', '#8c5870', '#70425a'], r = .042 * s
    ballB(g, x, y0, z, .04 * s, .04 * s, .04 * s, cols[0])
    for (let k = 0; k < 6; k++) {
      const a = k * PI / 3 + .2
      ballB(g, x + Math.cos(a) * r, y0, z + Math.sin(a) * r, .04 * s, .04 * s, .04 * s, cols[(k + 1) % 3])
    }
    rod(g, x, y0 + .036 * s, z, x + .045 * s, y0 + .085 * s, z - .025 * s, .01 * s, 'w#6c4d32')
    g.detail('leaf', x + .02 * s, y0 + .062 * s, z - .01 * s, .065 * s, .028 * s, .085 * s, '#62844a', .8, -.25)
  }
  // 平躺鲜鱼（头朝 dir 沿 X），bottom y0 落在冰面上；6 图元。
  function fishSide(g, x, y0, z, s = 1, dir = 1, col = 'm#5d8494') {
    const d = dir, bc = y0 + .034 * s
    g.ball(x, bc, z, .29 * s, .102 * s, .074 * s, col)
    g.ball(x + d * .014 * s, bc - .012 * s, z + .003 * s, .24 * s, .056 * s, .072 * s, '#dce7e7')
    const tx = x - d * .135 * s
    blade(g, tx, bc, tx - d * .075 * s, bc + .044 * s, z, .028 * s, .012 * s, col)
    blade(g, tx, bc, tx - d * .075 * s, bc - .042 * s, z, .028 * s, .012 * s, col)
    g.gable(x - d * .02 * s, y0 + .092 * s, z, .012 * s, .03 * s, .08 * s, '#476c7c', PI / 2, 0)
    g.ball(x + d * .098 * s, bc + .012 * s, z + .034 * s, .02 * s, .02 * s, .01 * s, '#22303a')
  }
  // 碎冰板 + 散落冰块（避开鱼身通道），返回冰面高度。
  function iceBed(g, x, y0, z, w, d) {
    softB(g, x, y0, z, w, .038, d, 'g#d7ebef')
    const top = y0 + .038
    for (let k = 0; k < 6; k++) {
      const u = x + (k / 5 - .5) * (w - .12), v = z + (k % 2 ? -1 : 1) * (d / 2 - .03)
      boxB(g, u, top - .002, v, .058, .022, .048, k % 2 ? 'g#eaf5f7' : 'g#cde5eb', k * .53)
    }
    return top
  }


  // ---------- 16 田野集：锥形胡萝卜带叶、白菜层叶、香菇、土豆，生鲜分格木托 ----------
  function w16_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .50, .078, 3, 1, 'w#b58556', '#d98036')
    const c0 = tr.cells[0], c1 = tr.cells[1], c2 = tr.cells[2]
    boxB(f, c0.x, tr.floorY, c0.z, c0.w - .006, .007, c0.d - .006, '#efe0be') // 纸垫
    const paperY = tr.floorY + .007
    carrot(f, c0.x - .072, paperY, c0.z - .03, .06, .26, .3, .31, '#d98036')
    carrot(f, c0.x + .004, paperY, c0.z + .035, PI - .09, .25, 1.4, .30, '#e08a3c')
    carrot(f, c0.x + .076, paperY, c0.z - .01, -.07, .27, 2.3, .32, '#cf7630')
    cabbage(f, c1.x - .006, tr.floorY, c1.z - .118, .88, 3)
    cabbage(f, c1.x + .008, tr.floorY, c1.z + .122, .78, 3)
    mushroom(f, c2.x - .06, tr.floorY, c2.z - .10, 1.0, true)
    mushroom(f, c2.x + .06, tr.floorY, c2.z - .10, .92, true)
    potato(f, c2.x - .08, tr.floorY, c2.z + .115, .5, .86, '#967249')
    potato(f, c2.x + .08, tr.floorY, c2.z + .115, -.4, .86, '#8d6b44')
    potato(f, c2.x, tr.floorY, c2.z, 1.2, .86, '#9d7a50')
  }
  function w16_1(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .78, .54, .078, 2, 2, 'w#ad7b4e', '#5f8445')
    const [bL, bR, fL, fR] = tr.cells // cells 顺序 j 行 i 列：bL,bR 为 z 较小后排
    boxB(f, bL.x, tr.floorY, bL.z, bL.w - .006, .007, bL.d - .006, '#efe0be') // 纸垫
    const paperY = tr.floorY + .007
    carrot(f, bL.x - .012, paperY, bL.z - .068, PI * .5 - .08, .26, .7, .31, '#d98036')
    carrot(f, bL.x + .014, paperY, bL.z + .002, -PI * .5 + .07, .25, 2.1, .30, '#e08a3c')
    carrot(f, bL.x - .008, paperY, bL.z + .07, PI * .5 + .06, .27, 3.4, .31, '#cf7630')
    cabbage(f, bR.x, tr.floorY, bR.z, 1.08, 4)
    for (const [du, dv, a] of [[-.08, -.05, 1.5], [.08, -.05, 1.8], [-.08, .05, 1.3], [.08, .05, 1.65]])
      potato(f, fL.x + du, tr.floorY, fL.z + dv, a, .86, du < 0 ? '#967249' : '#8d6b44')
    mushroom(f, fR.x - .08, tr.floorY, fR.z - .042, .95, true)
    mushroom(f, fR.x + .08, tr.floorY, fR.z - .042, 1.02, true)
    mushroom(f, fR.x, tr.floorY, fR.z + .05, .88, false)
  }
  function w16_2(g, x, y, z) {
    const f = sub(g, x, y, z)
    const topB = board(f, 0, 0, 0, .92, .54)
    // 左后浅木槽纸垫横放胡萝卜与左前矮土豆格前后分离
    const back = woodTray(f, -.23, topB, -.10, .40, .30, .082, 1, 1, 'w#9e6e45', '#d98036')
    const bc = back.cells[0]
    boxB(f, bc.x, back.floorY, bc.z, bc.w - .006, .007, bc.d - .006, '#efe0be') // 纸垫
    const paperY = back.floorY + .007
    carrot(f, bc.x - .012, paperY, bc.z - .075, PI * .5 - .07, .26, 1.2, .31, '#d98036')
    carrot(f, bc.x + .014, paperY, bc.z + .002, -PI * .5 + .06, .25, 2.8, .30, '#e08a3c')
    carrot(f, bc.x - .006, paperY, bc.z + .077, PI * .5 + .05, .27, 4.5, .31, '#cf7630')
    const front = woodTray(f, -.23, topB, .17, .40, .18, .055, 1, 1, 'w#b58556', null)
    potato(f, front.cells[0].x - .11, front.floorY, front.cells[0].z, .12, .86, '#967249')
    potato(f, front.cells[0].x, front.floorY, front.cells[0].z + .005, -.06, .86, '#8d6b44')
    potato(f, front.cells[0].x + .11, front.floorY, front.cells[0].z, .08, .86, '#9d7a50')
    // 右侧两格矮木托（后格白菜、前格香菇）直接落在底板上，形成左高右低阶梯
    const rt = woodTray(f, .23, topB, 0, .40, .48, .068, 1, 2, 'w#b58556', '#5f8445')
    cabbage(f, rt.cells[0].x, rt.floorY, rt.cells[0].z, 1.02, 3)
    mushroom(f, rt.cells[1].x - .09, rt.floorY, rt.cells[1].z - .032, .95, false)
    mushroom(f, rt.cells[1].x + .09, rt.floorY, rt.cells[1].z - .032, 1.02, true)
    mushroom(f, rt.cells[1].x, rt.floorY, rt.cells[1].z + .038, .88, false)
  }

  // ---------- 17 红果篮：苹果、蜜橘、草莓、红提（果篮与木果盘） ----------
  function w17_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const topB = board(f, 0, 0, 0, .88, .52)
    // 圆藤编果篮（planter 有真实内腔）+ 编织圈纹 + 拱形提梁
    const bx = -.18, bz = -.02, bw = .44, bh = .24
    potB(f, bx, topB, bz, bw, bh, 'k#c3a06c')
    gRing(f, bx, topB + .045, bz, bw * .76, 'k#9e7b4d')
    gRing(f, bx, topB + bh - .01, bz, bw * .97, 'w#8f623c')
    f.detail('arch', bx, topB + bh - .015, bz, bw * .98, bh * 1.12, .024, 'w#8f623c', 0, 0)
    // 篮口高填充面用深色果隙影色，上面一层六角密排 7 果（间距 .095 大于果径 .084，互不重叠且露缝为暗部）
    const fillY = potFill(f, bx, topB, bz, bw, bh, '#5d422c', .78)
    apple(f, bx, fillY, bz, 1.0, 'g#b84339')
    for (let k = 0; k < 6; k++) {
      const a = k * PI / 3 + .2, dx = Math.cos(a) * .095, dz = Math.sin(a) * .095
      if (k % 2 === 0) apple(f, bx + dx, fillY, bz + dz, .98, k === 2 ? 'g#c28d38' : 'g#b84339')
      else tangerine(f, bx + dx, fillY, bz + dz, 1.06)
    }
    // 篮右木板上摆红提小串、苹果与蜜橘
    grapeCluster(f, .19, topB, .08, .95)
    apple(f, .33, topB, -.12, 1.0, 'g#b84339')
    apple(f, .23, topB, -.15, .95, 'g#c28d38')
    tangerine(f, .35, topB, .05, 1.02)
    tangerine(f, .26, topB, .19, .95, 'g#d98f3b')
    tagStand(f, .39, topB, .20, '#b8453a')
  }
  function w17_1(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .52, .07, 3, 1, 'w#b58556', '#c74349')
    const [cS, cT, cA] = tr.cells
    // 左格草莓纸浆托 + 4 颗绿叶萼草莓
    boxB(f, cS.x, tr.floorY, cS.z, cS.w - .01, .016, cS.d - .01, '#cbbfa6')
    const sy = tr.floorY + .016
    strawberry(f, cS.x - .06, sy, cS.z - .085, .2, 1.05)
    strawberry(f, cS.x + .06, sy, cS.z - .085, 1.1, 1.05)
    strawberry(f, cS.x - .06, sy, cS.z + .065, 2.0, 1.05)
    strawberry(f, cS.x + .06, sy, cS.z + .065, .7, 1.05)
    // 中格蜜橘 4 枚错排
    tangerine(f, cT.x - .058, tr.floorY, cT.z - .085, 1.05)
    tangerine(f, cT.x + .06, tr.floorY, cT.z - .075, 1.0)
    tangerine(f, cT.x - .055, tr.floorY, cT.z + .065, 1.02)
    tangerine(f, cT.x + .06, tr.floorY, cT.z + .075, 1.05, 'g#df933e')
    // 右格苹果 2 + 红提小串（苹果与葡萄分开摆不重叠）
    apple(f, cA.x - .065, tr.floorY, cA.z - .09, .95, 'g#b84339')
    apple(f, cA.x + .065, tr.floorY, cA.z - .09, .98, 'g#c28d38')
    grapeCluster(f, cA.x, tr.floorY, cA.z + .095, .85)
  }
  function w17_2(g, x, y, z) {
    const f = sub(g, x, y, z)
    const topB = board(f, 0, 0, 0, .90, .54)
    // 双层木果架：下宽盘（在底板高度的四腿外另置浅木托）与上架盘（四腿支撑在底板上）
    // 上架四腿立在底板后侧，下层托盘直接放底板前中部，互不穿插
    const up = woodTray(f, 0, topB + .18, -.08, .78, .38, .06, 2, 1, 'w#c19361', '#d88835')
    // 四根立柱从底板顶面一直顶到上架底板底面（up 底板底面 = topB+.18）
    for (const su of [-1, 1]) for (const sv of [-1, 1])
      boxB(f, su * .33, topB, -.08 + sv * .14, .028, .18, .028, 'w#8c5f3e')
    // 下层木托在底板前沿（z 正方向），与上架腿完全错开（腿 v ∈ [-.23,+.07]，下盘 v ∈ [.10,.26] 太浅？放左右两侧）
    // 改为下层果物直接摆在底板上左右两侧空档，上架摆草莓与葡萄
    apple(f, -.33, topB, .15, 1.0, 'g#b84339')
    apple(f, -.22, topB, .18, .96, 'g#c28d38')
    tangerine(f, -.11, topB, .18, 1.05)
    tangerine(f, -.36, topB, .04, 1.0)
    apple(f, .12, topB, .18, .98, 'g#b84339')
    tangerine(f, .24, topB, .17, 1.04)
    tangerine(f, .35, topB, .13, .96, 'g#df933e')
    grapeCluster(f, .30, topB, -.02, .8)
    // 上层左格草莓 4 颗、右格苹果蜜橘小塔（平铺果丘上）
    const c0 = up.cells[0], c1 = up.cells[1]
    strawberry(f, c0.x - .11, up.floorY, c0.z - .03, .3, 1.0)
    strawberry(f, c0.x - .035, up.floorY, c0.z + .03, 1.2, 1.0)
    strawberry(f, c0.x + .04, up.floorY, c0.z - .03, 2.2, 1.0)
    strawberry(f, c0.x + .115, up.floorY, c0.z + .03, .5, 1.0)
    apple(f, c1.x - .085, up.floorY, c1.z, .95, 'g#b84339')
    apple(f, c1.x, up.floorY, c1.z - .03, .92, 'g#c28d38')
    tangerine(f, c1.x + .09, up.floorY, c1.z, .98)
    tagStand(f, -.40, topB, .21, '#d88835')
  }

  // ---------- 12 海鸥鲜铺：鲜鱼、海鸥鱼丸、烟熏鱼干 ----------
  // 提梁/圆环小工具（g.detail ring 的水平放置）
  function gRing(g, x, y, z, d, c, h = .016) { g.detail('ring', x, y, z, d, h, d, c, 0, 0) }
  function fishBalls(g, x, y0, z, bowlD = .24, bowlH = .085, count = 6) {
    bowlB(g, x, y0, z, bowlD, bowlH, 'g#e9e0ca')
    gRing(g, x, y0 + bowlH - .004, z, bowlD * .98, 'g#5c8688', .01)
    const m = moundB(g, x, y0 + bowlH * .62, z, bowlD * .78, bowlH * .5, bowlD * .78, '#f2ead6')
    const nRing = count - 1, rr = bowlD * .21
    const rBall = .043
    for (let k = 0; k < nRing; k++) {
      const a = k * (2 * PI / nRing), dx = Math.cos(a) * rr, dz = Math.sin(a) * rr
      const r = rBall / 2
      g.ball(x + dx, onMound(m, dx, dz) + r - .003, z + dz, rBall, rBall, rBall, '#f4ecd8')
    }
    g.ball(x, onMound(m, 0, 0) + rBall / 2 - .003, z, rBall, rBall, rBall, '#f4ecd8')
  }
  function w12_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .52, .06, 1, 1, 'g#6e9194', '#2f6b78')
    const iceTop = iceBed(f, -.14, tr.floorY, 0, .54, .44)
    fishSide(f, -.17, iceTop - .003, -.115, 1.04, 1, 'm#5d8494')
    fishSide(f, -.12, iceTop - .003, .115, 1.02, -1, 'm#6c8e9c')
    fishSide(f, -.17, iceTop - .003, 0, .88, 1, 'm#527c8e')
    fishBalls(f, .27, tr.floorY, 0, .24, .085, 6)
  }
  function smokedFishHanging(g, x, yBarBottom, z, len, col = 'g#a86f42') {
    // 挂绳从横梁底到鱼尾扎绳处，鱼身竖直下垂，尾端小三角朝上扎在绳端
    const knotY = yBarBottom - .045
    bar(g, x, yBarBottom, z, x, knotY + .01, z, .007, '#e2d2b2')
    // 鱼身长 len，顶端与绳结相接，底端悬空有自然下垂距离
    const bodyH = len
    g.ball(x, knotY - bodyH / 2, z, .068, bodyH, .046, col)
    g.gable(x, knotY + .012, z, .012, .042, .058, 'g#8f5c35', PI / 2, 0)
    g.ball(x + .024, knotY - bodyH * .78, z + .02, .014, .014, .01, '#3a2a22')
  }
  function w12_1(g, x, y, z) {
    const f = sub(g, x, y, z)
    const topB = board(f, 0, 0, 0, .90, .50)
    // 烟熏鱼干木挂架（两根立杆 + 一根横梁）
    const postTop = topB + .34
    for (const s of [-1, 1]) boxB(f, s * .37, topB, -.08, .034, .34, .034, 'w#8c5f3e')
    boxB(f, 0, postTop, -.08, .80, .03, .036, 'w#9b6c43')
    for (const u of [-.27, -.09, .09, .27]) smokedFishHanging(f, u, postTop, -.08, .155 + (Math.abs(u) > .2 ? .02 : 0), u < 0 ? 'g#a86f42' : 'g#b47b49')
    // 前排碎冰搪瓷浅盘（两条鲜鱼）落在底板上
    const tr = woodTray(f, 0, topB, .13, .80, .24, .048, 1, 1, 'g#e8eee9', '#2f6b78')
    softB(f, 0, tr.floorY, tr.cells[0].z, tr.cells[0].w - .01, .022, tr.cells[0].d - .01, 'g#d7ebef')
    const iceTop = tr.floorY + .022
    fishSide(f, -.18, iceTop - .002, tr.cells[0].z, .92, 1, 'm#5d8494')
    fishSide(f, .19, iceTop - .002, tr.cells[0].z, .92, -1, 'm#6c8e9c')
  }
  function fishTailUp(g, bx, bz, iceY, rimY, angle, col = 'm#5d8494') {
    // 鱼头扎进冰丘、鱼尾翘出桶口上方：局部长轴沿 H(冰里头点) -> T(外上尾点)
    const hx = bx + Math.cos(angle) * .055, hz = bz + Math.sin(angle) * .055, hy = iceY
    const tx = bx + Math.cos(angle) * .115, tz = bz + Math.sin(angle) * .115, ty = rimY + .135
    const dx = hx - tx, dy = hy - ty, dz = hz - tz, len = Math.hypot(dx, dy, dz)
    // ball 长轴沿局部 Y，从尾点 T 指向头点 H 的方向 u
    g.ball((hx + tx) / 2, (hy + ty) / 2, (hz + tz) / 2, .072, len * 1.08, .056, col, Math.atan2(dx, dz), Math.acos(dy / len))
    // 尾鳍两片小三角在尾点处展开
    const uf = sub(g, tx, ty, tz, -angle, 1)
    uf.box(.018, .018, -.017, .054, .012, .024, col, .42, 0)
    uf.box(.018, .018, .017, .054, .012, .024, col, -.42, 0)
  }
  function w12_2(g, x, y, z) {
    const f = sub(g, x, y, z)
    const topB = board(f, 0, 0, 0, .92, .50)
    // 左侧木桶装碎冰，三条鱼斜插冰中尾巴翘出
    const bx = -.21, bz = -.03, bw = .40, bh = .24
    potB(f, bx, topB, bz, bw, bh, 'w#9a6c44')
    gRing(f, bx, topB + .05, bz, bw * .74, 'm#6d7378')
    gRing(f, bx, topB + bh - .018, bz, bw * .90, 'm#6d7378')
    const iceFill = potFill(f, bx, topB, bz, bw, bh, 'g#d9edf2', .76)
    const m = moundB(f, bx, iceFill - .01, bz, bw * .68, .08, bw * .68, 'g#e6f3f6')
    for (let k = 0; k < 3; k++) fishTailUp(f, bx, bz, iceFill + .015, topB + bh, k * (2 * PI / 3) + .4, ['m#5d8494', 'm#6c8e9c', 'm#4f788a'][k])
    // 桶脚边几块碎冰
    for (const [du, dv] of [[.22, -.14], [.24, -.05], [.21, .05]]) boxB(f, bx + du, topB, bz + dv, .048, .03, .044, 'g#e2f1f4', du * 9)
    // 右侧矮木托：牛皮纸包鲜鱼（麻绳十字捆扎、露出一截尾鳍）与一碗鱼丸
    const tr = woodTray(f, .23, topB, 0, .40, .48, .05, 1, 1, 'w#b58556', '#2f6b78')
    const px = .23, pz = -.105
    softB(f, px, tr.floorY, pz, .28, .072, .15, '#d5be96')
    boxB(f, px, tr.floorY + .072, pz, .012, .004, .152, 'k#9c7848')
    boxB(f, px, tr.floorY + .074, pz, .282, .004, .012, 'k#9c7848')
    f.gable(px + .165, tr.floorY + .045, pz, .06, .05, .012, 'm#5d8494', 0, 0)
    boxB(f, px - .06, tr.floorY + .04, pz + .076, .07, .035, .005, '#f4ead2')
    fishBalls(f, .23, tr.floorY, .10, .19, .07, 5)
  }

  // ---------- 13 福满家：香肠、蜜汁叉烧、手打肉丸、鸡蛋（卤味腊味） ----------
  // 两端落点的圆润香肠节（ball 长轴沿局部 Y 旋转，椭圆端自然收圆）
  function sausageLink(g, x1, y1, z1, x2, y2, z2, d, col = 'g#8e3a2c') {
    const dx = x2 - x1, dy = y2 - y1, dz = z2 - z1, l = Math.hypot(dx, dy, dz)
    g.ball((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2, d, l + d * .18, d, col, Math.atan2(dx, dz), Math.acos(Math.max(-1, Math.min(1, dy / l))))
  }
  // 一串两根平行腊肠：挂绳 + 横扎绳 + 两根饱满肠节
  function sausagePair(g, x, yBar, z, drop = .05) {
    const ky = yBar - drop
    bar(g, x, yBar, z, x, ky, z, .007, '#d8c59a')
    bar(g, x - .03, ky, z, x + .03, ky, z, .008, '#c9ab7c')
    for (const s of [-1, 1]) sausageLink(g, x + s * .024, ky - .008, z, x + s * .027, ky - .15, z + s * .004, .042, s < 0 ? 'g#8e3a2c' : 'g#984030')
  }
  // 腊肉方条（肥瘦三层）+ 挂绳
  function porkBellyHang(g, x, yBar, z, w = .085, h = .12) {
    bar(g, x, yBar, z, x, yBar - .03, z, .007, '#d8c59a')
    const top = yBar - .03, hh = h / 3
    boxB(g, x, top - hh, z, w, hh, .038, 'g#7e3327')
    boxB(g, x, top - 2 * hh, z, w, hh, .038, '#e3c6ab')
    boxB(g, x, top - 3 * hh, z, w, hh, .038, 'g#8b382b')
  }
  function meatBallsBowl(g, x, y0, z, d = .24, h = .09, n = 8) {
    bowlB(g, x, y0, z, d, h, 'g#f0e7d2')
    gRing(g, x, y0 + h - .003, z, d * .98, 'm#c9a45c', .009)
    const m = moundB(g, x, y0 + h * .62, z, d * .78, h * .5, d * .78, '#a66f45')
    const rBall = .044
    for (let k = 0; k < n; k++) {
      const a = k * (2 * PI / n), rr = d * .23, dx = Math.cos(a) * rr, dz = Math.sin(a) * rr
      g.ball(x + dx, onMound(m, dx, dz) + rBall / 2 - .003, z + dz, rBall, rBall, rBall, k % 2 ? 'g#9c6240' : 'g#a96d46')
    }
  }
  function eggBowl(g, x, y0, z, d = .19) {
    bowlB(g, x, y0, z, d, .065, 'k#c2a06c')
    const pos = [[-.04, -.03], [.04, -.03], [0, .04], [-.035, .035], [.04, .035]]
    for (const [du, dv] of pos) ballB(g, x + du, y0 + .045, z + dv, .044, .048, .04, '#e5d3ae', du * 8)
  }
  function w13_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const topB = board(f, 0, 0, 0, .92, .52)
    const postTop = topB + .34
    for (const s of [-1, 1]) boxB(f, s * .39, topB, -.11, .034, .34, .034, 'w#7d5136')
    boxB(f, 0, postTop, -.11, .84, .028, .034, 'w#8c5f3e')
    for (const u of [-.28, -.1, .08]) sausagePair(f, u, postTop, -.11, .05)
    porkBellyHang(f, .26, postTop, -.11, .082, .12)
    // 左前切肉木案与叉烧片、肉刀
    softB(f, -.22, topB, .13, .40, .028, .24, 'w#b88b58')
    const cbTop = topB + .028
    for (let k = 0; k < 5; k++) {
      const sx = -.34 + k * .052
      f.ball(sx, cbTop + .012, .13 + (k % 2) * .012, .048, .024, .072, k % 2 ? 'g#943b2c' : 'g#873327', 0, 0)
    }
    softB(f, -.12, cbTop, .07, .11, .042, .06, 'g#853327')
    const kf = sub(f, -.14, cbTop, .2, .1, 1)
    boxB(kf, -.025, 0, 0, .06, .022, .022, 'w#5e3c28')
    boxB(kf, .04, 0, 0, .07, .012, .01, 'm#cfd8dc')
    // 右前鸡蛋小碗
    eggBowl(f, .26, topB, .13, .21)
  }
  function w13_1(g, x, y, z) {
    const f = sub(g, x, y, z)
    const topB = board(f, 0, 0, 0, .92, .54)
    // 左侧酱色砂锅带铜边，半掀盖（盖平放后侧木板上）内盛蜜汁卤肉
    const px = -.27, pz = -.09, pw = .32, ph = .19
    f.detail('pot', px, topB + ph / 2, pz, pw, ph, pw, 'g#52302a')
    gRing(f, px, topB + ph - .004, pz, pw * .96, 'm#c9a45c', .016)
    const m = moundB(f, px, topB + ph * .78, pz, pw * .66, .07, pw * .66, 'g#6e2c20')
    const cubes = [[-.06, -.04], [.06, -.04], [-.06, .055], [.06, .055], [0, 0], [-.01, -.095]]
    cubes.forEach(([dx, dz], i) => {
      const cy = onMound(m, dx, dz) - .004
      softB(f, px + dx, cy, pz + dz, .068, .046, .056, i % 2 ? 'g#8f3c2b' : 'g#7f3225', i * .5)
      if (i < 4) boxB(f, px + dx, cy + .03, pz + dz, .064, .012, .014, '#dfb598', i * .5)
    })
    // 锅盖平放在后侧空档
    const lx = -.02, lz = -.18
    cylB(f, lx, topB, lz, .19, .022, 'g#5b3630')
    ballB(f, lx, topB + .022, lz, .045, .03, .045, 'w#6e442c')
    // 右侧手打肉丸碗（8 颗丸 + 筷）
    meatBallsBowl(f, .25, topB, -.01, .25, .10, 8)
    boxB(f, .25, topB + .10, -.024, .25, .009, .01, 'w#7c4f30', .12)
    boxB(f, .25, topB + .10, .004, .25, .009, .01, 'w#8c5c38', .12)
    // 前左小碟叉烧片
    const dy = dish(f, -.05, topB, .155, .21, 'g#efe5cf', 'm#c9a45c')
    for (let k = 0; k < 5; k++) {
      const a = k * (2 * PI / 5)
      f.ball(-.05 + Math.cos(a) * .052, dy + .01, .155 + Math.sin(a) * .052, .052, .022, .04, 'g#93392b', -a)
    }
  }
  function w13_2(g, x, y, z) {
    const f = sub(g, x, y, z)
    const topB = board(f, 0, 0, 0, .92, .52)
    // 前后双排高低横杆晒味架：后排高杆挂香肠串，前排低杆挂腊肉，错层不碰
    const bz = -.13, fz = .13, bTop = topB + .335, fTop = topB + .23
    for (const s of [-1, 1]) {
      boxB(f, s * .39, topB, bz, .03, bTop - topB, .03, 'w#7d5136')
      boxB(f, s * .39, topB, fz, .03, fTop - topB, .03, 'w#8c5f3e')
    }
    boxB(f, 0, bTop, bz, .84, .026, .03, 'w#8c5f3e')
    boxB(f, 0, fTop, fz, .84, .026, .03, 'w#9b6c43')
    for (const u of [-.24, 0, .24]) sausagePair(f, u, bTop, bz, .04)
    porkBellyHang(f, -.14, fTop, fz, .08, .105)
    porkBellyHang(f, .14, fTop, fz, .08, .115)
    // 底下竹编簸箕托盘盛切片香肠与叉烧块（顶沿低于挂肉底端，不穿插）
    const ty = topB
    cylB(f, 0, ty, 0, .42, .028, 'k#c7a46e')
    gRing(f, 0, ty + .03, 0, .43, 'w#8f623c', .024)
    const base = ty + .028
    for (let k = 0; k < 8; k++) {
      const a = k * (PI / 4) + .2
      f.ball(Math.cos(a) * .115, base + .012, Math.sin(a) * .115, .058, .024, .044, k % 2 ? 'g#8e382a' : 'g#9d4332', -a)
    }
    for (let k = 0; k < 4; k++) softB(f, -.04 + (k % 2) * .08, base, -.035 + Math.floor(k / 2) * .07, .056, .042, .048, 'g#863326')
  }


  // 在食材穹丘顶面按 cols×rows 网格均匀摆放，保证互不重叠且落在丘面。
  function moundGrid(g, m, cx, cz, cols, rows, spanU, spanV, fn) {
    let idx = 0
    for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
      const dx = cols === 1 ? 0 : (i / (cols - 1) - .5) * spanU
      const dz = rows === 1 ? 0 : (j / (rows - 1) - .5) * spanV
      fn(cx + dx, onMound(m, dx, dz), cz + dz, idx++)
    }
  }

  // ---------- 14 石磨小院：石磨豆浆、嫩豆腐、油豆腐、豆腐丸子 ----------
  function tofuMold(g, x, y0, z, w, d, h, nx, nz) {
    const tr = woodTray(g, x, y0, z, w, d, h, 1, 1, 'w#c49b68', null)
    boxB(g, x, tr.floorY, z, w - .028, .006, d - .028, 'f#f6f0e2')
    boxB(g, x, tr.topY, z + d / 2 - .018, w - .03, .006, .042, 'f#f6f0e2')
    const top = tr.floorY + .006, cw = tr.cells[0].w, cd = tr.cells[0].d
    const bw = cw / nx - .016, bd = cd / nz - .016
    for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) {
      const bx = x - cw / 2 + (cw / nx) * (i + .5), bz = z - cd / 2 + (cd / nz) * (j + .5)
      softB(g, bx, top, bz, bw, h * .58, bd, '#fcf7ea')
    }
    return tr
  }
  function soyBottle(g, x, y0, z, s = 1) {
    cylB(g, x, y0, z, .074 * s, .14 * s, 'g#f3ecda')
    cylB(g, x, y0 + .14 * s, z, .04 * s, .04 * s, 'g#f3ecda')
    cylB(g, x, y0 + .18 * s, z, .038 * s, .022 * s, 'w#b58b58')
    boxB(g, x, y0 + .04 * s, z + .036 * s, .048 * s, .06 * s, .006, '#9ec6ba')
  }
  function soyBowl(g, x, y0, z, d = .14, col = 'g#8fb0a0') {
    bowlB(g, x, y0, z, d, d * .52, col)
    cylB(g, x, y0 + d * .36, z, d * .72, .012, '#fcf7ec')
  }
  function tofuBallDish(g, x, y0, z, d = .19, n = 5) {
    dish(g, x, y0, z, d, 'k#c6a16b', 'w#9e7b4d')
    const pos = [[-.045, -.03], [.045, -.03], [0, .035], [-.045, .035], [.045, .035], [0, -.04]]
    for (let k = 0; k < Math.min(n, pos.length); k++) {
      const [du, dv] = pos[k]
      ballB(g, x + du, y0 + .018, z + dv, .046, .044, .046, 'g#e4c68d')
    }
  }
  function friedTofuTray(g, x, y0, z, w = .36, d = .30, nCols = 3, nRows = 2) {
    const tr = woodTray(g, x, y0, z, w, d, .055, 1, 1, 'k#c6a16b', null)
    const cw = tr.cells[0].w, cd = tr.cells[0].d
    for (let j = 0; j < nRows; j++) for (let i = 0; i < nCols; i++) {
      const u = x - cw / 2 + cw / nCols * (i + .5), v = z - cd / 2 + cd / nRows * (j + .5)
      softB(g, u, tr.floorY, v, cw / nCols - .028, .048, cd / nRows - .026, (i + j) % 2 ? 'g#cf903f' : 'g#c48337')
    }
    return tr
  }
  function miniStoneMill(g, x, y0, z, s = 1) {
    const tr = woodTray(g, x, y0, z, .32 * s, .29 * s, .052, 1, 1, 'w#9c6e46', null)
    const fY = tr.floorY
    cylB(g, x, fY, z, .23 * s, .04 * s, '#878a89')
    cylB(g, x, fY + .04 * s, z, .212 * s, .048 * s, '#a2a5a1')
    // 托盘接浆浅浆面圈
    g.detail('ring', x, fY + .005, z, .272 * s, .01, .272 * s, '#fbf5e8')
    const st = fY + .088 * s
    potB(g, x - .025 * s, st, z, .11 * s, .06 * s, 'w#b58556')
    ballB(g, x - .025 * s, st + .03 * s, z, .078 * s, .036 * s, .078 * s, '#e7d4a3')
    // 木摇把与立柄（平臂底贴在石磨顶面）
    bar(g, x + .06 * s, st + .009 * s, z, x + .148 * s, st + .009 * s, z, .018 * s, 'w#7d5136')
    cylB(g, x + .142 * s, st + .018 * s, z, .024 * s, .06 * s, 'w#6e442c')
    return st
  }
  function w14_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    tofuMold(f, -.22, topB, -.085, .42, .30, .10, 2, 2)
    friedTofuTray(f, .24, topB, -.085, .36, .30, 3, 2)
    soyBottle(f, -.28, topB, .175, 1.0)
    soyBowl(f, -.08, topB, .175, .145, 'g#8fb0a0')
    tofuBallDish(f, .20, topB, .175, .18, 5)
  }
  function w14_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    miniStoneMill(f, -.26, topB, -.09, .98)
    // 石磨右侧落地接浆小碗与细浆流（碗直接放底板，不跨架悬空）
    soyBowl(f, -.01, topB, 0, .13, 'g#e9dfc8')
    bar(f, -.125, topB + .088, -.01, -.018, topB + .05, 0, .011, '#fcf7ec')
    tofuMold(f, .25, topB, -.10, .34, .30, .10, 3, 2)
    // 前左竹碟油豆腐
    const dy = dish(f, -.23, topB, .175, .18, 'k#c6a16b', 'w#9e7b4d')
    for (const [du, dv] of [[-.04, -.03], [.04, -.03], [0, .035], [-.042, .032], [.04, .034]])
      softB(f, -.23 + du, dy, .175 + dv, .052, .044, .05, 'g#cf903f')
    // 前右小木盘豆腐丸子串（两串各三丸）
    boxB(f, .20, topB, .175, .32, .014, .16, 'w#b88b58')
    const by = topB + .014
    for (const sx of [.13, .25]) {
      bar(f, sx, by + .016, .105, sx, by + .016, .245, .007, 'w#d9b87e')
      for (let k = 0; k < 3; k++) gBallF(f, sx, by + .017, .13 + k * .042, .042)
    }
  }
  function gBallF(g, x, y, z, d, col = 'g#e4c68d') { g.ball(x, y, z, d, d, d, col) }
  function w14_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 右侧四腿高架（上放豆浆瓶与叠豆腐），下层空间放竹盆油豆腐
    const sx = .25, sz = -.08, sw = .38, sd = .34, legH = .19
    for (const qu of [-1, 1]) for (const qv of [-1, 1]) boxB(f, sx + qu * (sw / 2 - .018), topB, sz + qv * (sd / 2 - .018), .032, legH, .032, 'w#8c5f3e')
    boxB(f, sx, topB + legH, sz, sw, .018, sd, 'w#b58556')
    const shelfTop = topB + legH + .018
    soyBottle(f, sx - .12, shelfTop, sz - .04, .95)
    soyBottle(f, sx - .015, shelfTop, sz - .05, 1.05)
    softB(f, sx + .11, shelfTop, sz + .05, .12, .065, .12, '#fcf7ea')
    softB(f, sx + .11, shelfTop + .065, sz + .05, .12, .06, .12, '#fcf7ea')
    // 架下竹盆油豆腐（中心放置避开四腿）
    bowlB(f, sx, topB, sz, .22, .08, 'k#c7a46e')
    const m = moundB(f, sx, topB + .048, sz, .17, .06, .17, '#c98b3c')
    moundGrid(f, m, sx, sz, 3, 2, .09, .075, (u, yy, v) => softB(f, u, yy - .004, v, .048, .042, .048, 'g#cf903f'))
    // 左侧白布木框大板嫩豆腐两块
    tofuMold(f, -.25, topB, -.08, .38, .30, .095, 2, 1)
    // 前中偏左竹碟豆腐丸子
    tofuBallDish(f, -.06, topB, .175, .17, 5)
  }




  // ---------- 15 松子仓：松子、核桃仁、红枣干、桂圆干（干货码格与麻袋） ----------
  // 10 颗球簇紧密堆（1 心 + 6 底环 + 3 口袋顶），按各项最大外接球相切计算间距与抬升，任意 yaw 均不重叠、不悬空。
  function nutPyramid(g, kind, cx, yBase, cz, k = 1) {
    const pf = sub(g, cx, yBase, cz, 0, k)
    const spec = {
      pine: { w: .032, h: .028, d: .042, c1: '#ead8aa', c2: '#d9c28e' },
      walnut: { w: .048, h: .04, d: .046, c1: '#c29560', c2: '#ac7e4e' },
      date: { w: .038, h: .038, d: .054, c1: 'g#9e3b32', c2: 'g#ad453a' },
      longan: { w: .044, h: .043, d: .044, c1: '#b08a5a', c2: '#9c7448' },
    }[kind]
    const maxD = Math.max(spec.w, spec.h, spec.d)
    const R = maxD * 1.02
    const ycLow = spec.h / 2
    const ycTop = ycLow + Math.sqrt(Math.max(0, maxD * maxD - R * R / 3))
    pf.ball(0, ycLow, 0, spec.w, spec.h, spec.d, spec.c1, 0)
    const ring = []
    for (let i = 0; i < 6; i++) {
      const a = i * PI / 3 + .2, dx = Math.cos(a) * R, dz = Math.sin(a) * R
      ring.push([dx, dz])
      pf.ball(dx, ycLow, dz, spec.w, spec.h, spec.d, i % 2 ? spec.c1 : spec.c2, kind === 'date' ? a : i * .6)
    }
    for (const kk of [0, 2, 4]) {
      const [ax, az] = ring[kk], [bx, bz] = ring[(kk + 1) % 6]
      pf.ball((ax + bx) / 3, ycTop, (az + bz) / 3, spec.w, spec.h, spec.d, spec.c2, kk)
    }
  }
  // 敞口麻袋：planter 真实内腔袋身 + 同色布卷口圈 + 麻绳扎圈 + 袋内填充至近口 + 冒出的干果球簇。
  function burlapSack(g, x, y0, z, w, h, kind) {
    const col = kind === 'date' ? 'f#c2a47b' : kind === 'longan' ? 'f#b99c70' : 'f#ccb184'
    potB(g, x, y0, z, w, h, col)
    g.detail('ring', x, y0 + h * .80, z, w * .95, .016, w * .95, 'k#8f6c42') // 束口麻绳
    g.detail('ring', x, y0 + h - .01, z, w * .97, .03, w * .97, 'f#b09168') // 袋口翻布卷圈（略深一号布色显出折边）
    const darkBed = { pine: '#b59b68', walnut: '#6e4e2f', date: '#632019', longan: '#684826' }[kind]
    const fillY = potFill(g, x, y0, z, w, h, darkBed, .86)
    nutPyramid(g, kind, x, fillY, z, .88)
  }
  function w15_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .52, .085, 2, 2, 'w#b58556', '#c9a45c')
    // 松子颗粒小，盛在浅竹碗里码成小堆；其余三格直接码在格底
    bowlB(f, tr.cells[0].x, tr.floorY, tr.cells[0].z, .22, .065, 'k#c7a46e')
    nutPyramid(f, 'pine', tr.cells[0].x, tr.floorY + .012, tr.cells[0].z, .95)
    nutPyramid(f, 'walnut', tr.cells[1].x, tr.floorY, tr.cells[1].z, 1.05)
    nutPyramid(f, 'date', tr.cells[2].x, tr.floorY, tr.cells[2].z, 1.05)
    nutPyramid(f, 'longan', tr.cells[3].x, tr.floorY, tr.cells[3].z, 1.05)
  }
  function w15_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    burlapSack(f, -.28, topB, -.06, .24, .23, 'date')
    burlapSack(f, -.01, topB, -.09, .25, .26, 'longan')
    burlapSack(f, .26, topB, -.03, .25, .20, 'pine')
    // 底板前中小木铲盛三粒松子平放（铲身贴板）
    softB(f, -.02, topB, .18, .095, .028, .07, 'w#c99d66', .15)
    bar(f, .03, topB + .018, .185, .11, topB + .045, .20, .016, 'w#9e7444')
    for (const du of [-.026, 0, .026]) f.ball(-.02 + du, topB + .03, .18, .02, .015, .034, '#ead8aa')
    ballB(f, -.13, topB, .17, .036, .032, .05, 'g#9e3b32', .4)
  }
  function storageJar(g, x, y0, z, w, h, glaze, labelCol) {
    g.detail('jam', x, y0 + h / 2, z, w, h, w, glaze)
    ballB(g, x, y0 + h, z, w * .86, w * .24, w * .86, '#efe4cc')
    g.detail('ring', x, y0 + h - .012, z, w * .80, .016, w * .80, 'k#b58d5c')
    boxB(g, x, y0 + h * .38, z + w * .48, w * .38, h * .26, .008, labelCol || '#f2e6cc')
  }
  function bambooWinnow(g, x, y0, z, d) {
    cylB(g, x, y0, z, d, .026, 'k#c7a46e')
    g.detail('ring', x, y0 + .03, z, d + .01, .026, d + .01, 'w#9c7848')
    return y0 + .026
  }
  function w15_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    storageJar(f, -.31, topB, -.08, .23, .29, 'g#8e5b3f', '#b34438')
    storageJar(f, -.07, topB, -.15, .19, .22, 'g#5c6f68', '#c78f3e')
    const wy = bambooWinnow(f, .21, topB, -.11, .30)
    nutPyramid(f, 'walnut', .21, wy, -.11, 1.1)
    const dy = bambooWinnow(f, .31, topB, .15, .20)
    nutPyramid(f, 'date', .31, dy, .15, .78)
    // 左前小竹碗桂圆干球簇
    const ly = potFill(f, -.15, topB, .17, .16, .08, 'k#c3a06c', .70)
    nutPyramid(f, 'longan', -.15, ly, .17, .72)
    // 小木铲盛松子贴在袋旁底板
    softB(f, -.25, topB, .19, .095, .028, .07, 'w#c99d66', .2)
    bar(f, -.205, topB + .018, .195, -.125, topB + .045, .22, .016, 'w#9e7444')
    for (const du of [-.026, 0, .026]) f.ball(-.25 + du, topB + .03, .19, .02, .015, .034, '#ead8aa')
  }


  // ---------- 6 小椿花舍：花束、椿花束、案头花环、干花书签 ----------
  // 单朵山茶（瓣两层 petal+heart），t 控制花冠朝向（0 朝上、1.15 朝前上 +z、1.45 朝正前 +z）。
  function camellia(g, x, y, z, r, col, hi, yaw = 0, t = 1.15) {
    g.detail('petals', x, y, z, r * 2, r * 1.3, r * 2, col, yaw, t)
    const st = Math.sin(t), ct = Math.cos(t), sa = Math.sin(yaw), ca = Math.cos(yaw), off = r * .32
    g.detail('heart', x + sa * st * off, y + ct * off, z + ca * st * off, r * 1.36, r * 1.6, r * 1.36, hi, yaw + .5, t)
  }
  // 牛皮纸锥包花束：宽口朝上 (shade 翻转 t=PI)，麻绳腰圈，花束面朝 +z 呈扇形三朵/两朵，茎插入纸筒内。
  function bouquet23(g, x, y0, z, ww, wh, wrapCol, colA, colB, nB = 3) {
    g.detail('shade', x, y0 + wh / 2, z, ww, wh, ww, wrapCol, 0, PI)
    g.detail('ring', x, y0 + wh * .25, z, ww * .62, .012, ww * .62, 'k#b58d5c')
    const mouth = y0 + wh, r = ww * .21
    const spots = nB === 3 ? [[-.052, .012, -.008], [.052, .012, -.008], [0, .064, .012]] : [[-.036, .014, 0], [.036, .022, .004]]
    const s = ww / .19
    spots.forEach(([du, dy, dv], k) => {
      const bx = x + du * s, by = mouth + dy * s, bz = z + dv * s
      rod(g, x + du * s * .3, y0 + wh * .8, z + dv * .2, bx, by + .012, bz, .009, '#3f6d4c')
      camellia(g, bx, by, bz, r, k % 2 ? colB : colA, k % 2 ? colA : colB, 0, 1.12)
    })
    const leaves = nB === 3 ? 3 : 2
    for (let k = 0; k < leaves; k++) {
      const a = k * (2 * PI / leaves) + .6
      g.detail('leaf', x + Math.cos(a) * ww * .28, mouth - .012, z + Math.sin(a) * ww * .24, ww * .28, .04, ww * .42, 'a#3f6d4c', a, -.55)
    }
  }
  // 立式案头花环（ring 绕 X 转 90° 成竖环），底部由 cradleTop 托住。
  function wreathStand(g, cx, cradleTop, z, dW) {
    const cy = cradleTop + dW * .5
    boxB(g, cx, cradleTop - .02, z, .13, .02, .09, 'w#8c5f3e')
    g.detail('ring', cx, cy, z, dW, .028, dW, 'k#9b7c50', 0, PI / 2)
    const R = dW * .471, cols = [['#c2757e', '#e5b5b8'], ['#efe2ca', '#fff4e2'], ['#b24b52', '#d98087']]
    for (let k = 0; k < 5; k++) {
      const a = PI / 2 + k * (2 * PI / 5)
      const bx = cx + Math.cos(a) * R, by = cy + Math.sin(a) * R
      g.detail('petals', bx, by, z + .012, .076, .05, .076, cols[k % 3][0], 0, 1.5)
      if (k < 3) g.detail('leaf', bx + .02, by - .02, z + .008, .04, .03, .075, 'a#3f6d4c', .5 + k * 2.1, -.9)
    }
  }
  function w6_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    potB(f, -.29, topB, -.07, .24, .23, 'm#adb7ba')
    f.detail('ring', -.29, topB + .22, -.07, .235, .014, .235, 'm#8f9a9e')
    const fy1 = potFill(f, -.29, topB, -.07, .24, .23, '#8a795e', .74)
    bouquet23(f, -.29, fy1, -.07, .19, .125, '#cfb08a', '#b24b52', '#efe2ca', 3)
    potB(f, -.03, topB, .05, .21, .19, 'g#d9c9b2')
    f.detail('ring', -.03, topB + .182, .05, .205, .012, .205, 'g#b7a48c')
    const fy2 = potFill(f, -.03, topB, .05, .21, .19, '#8a795e', .72)
    bouquet23(f, -.03, fy2, .05, .17, .11, '#e3d2b4', '#c2757e', '#dca1a6', 2)
    wreathStand(f, .27, topB + .02, -.01, .25)
    tagStand(f, .11, topB, .21, '#b24b52')
  }
  function w6_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 青瓷胆式瓶插三枝椿花枝
    const vx = -.29, vz = -.06
    f.detail('flask', vx, topB + .12, vz, .19, .24, .19, 'g#5f8c82')
    const tips = [[-.37, .31, -.065], [-.28, .37, -.08], [-.205, .325, -.045]]
    tips.forEach(([tx, ty, tz], k) => {
      rod(f, vx + (k - 1) * .012, topB + .16, vz, tx, topB + ty, tz, .01, '#3f6d4c')
      camellia(f, tx, topB + ty, tz, .046, ['#b24b52', '#efe2ca', '#c2757e'][k], ['#d98087', '#fff3dc', '#ecc3c6'][k], 0, 1.12)
    })
    for (const [lx, ly, a] of [[-.34, .25, -.8], [-.25, .26, .7], [-.31, .29, 2.2], [-.23, .23, -2.1]])
      gLeaf(f, lx, topB + ly, vz, .055, .13, a)
    // 木槽架立排干花书签（4 枚米色卡 + 押花圆纹 + 顶部挂绳色签）
    const hx = .14, hz = -.09
    boxB(f, hx, topB, hz, .36, .018, .13, 'w#9e7048')
    for (const s of [-1, 1]) boxB(f, hx, topB + .018, hz + s * .058, .36, .045, .014, 'w#8c5f3e')
    for (let k = 0; k < 4; k++) {
      const cx = hx + (k - 1.5) * .078, cc = k % 2 ? '#efe3c8' : '#f6eedc'
      boxB(f, cx, topB + .018, hz, .066, .14, .008, cc)
      f.detail('petals', cx, topB + .088, hz + .004, .042, .024, .042, ['#c2757e', '#8fa38b', '#d4a45c', '#b24b52'][k], 0, PI / 2)
      boxB(f, cx, topB + .158, hz, .014, .018, .008, k % 2 ? '#b84b43' : '#5b8474')
    }
    // 前右圆木垫平放案头花环（花面朝上）
    cylB(f, .20, topB, .15, .22, .016, 'w#b88b58')
    const wt = topB + .016
    f.detail('ring', .20, wt + .01, .15, .20, .018, .20, 'k#9b7c50')
    for (let k = 0; k < 5; k++) {
      const a = k * (2 * PI / 5) + .3
      f.detail('petals', .20 + Math.cos(a) * .094, wt + .014, .15 + Math.sin(a) * .094, .06, .042, .06, k % 2 ? '#c2757e' : '#efe2ca', a, 0)
      if (k % 2 === 0) gLeaf(f, .20 + Math.cos(a + .4) * .095, wt + .012, .15 + Math.sin(a + .4) * .095, .04, .065, a + .4)
    }
    // 前左小陶盆双朵椿花
    potB(f, -.28, topB, .17, .13, .10, 'g#b97152')
    rod(f, -.28, topB + .07, .17, -.30, topB + .165, .17, .008, '#3f6d4c')
    rod(f, -.27, topB + .07, .17, -.25, topB + .185, .18, .008, '#3f6d4c')
    camellia(f, -.30, topB + .165, .17, .034, '#efe2ca', '#fff4de', 0, 1.1)
    camellia(f, -.25, topB + .185, .18, .032, '#c2757e', '#e8b4b8', 0, 1.1)
  }
  function gLeaf(g, x, y, z, w, d, a) { g.detail('leaf', x, y, z, w, w * .7, d, 'a#3f6d4c', a, -.35) }
  function w6_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 左木条箱内衬牛皮纸托，插两把纸包小花束
    const tr = woodTray(f, -.24, topB, -.02, .38, .44, .14, 1, 1, 'w#9a6b45', null)
    boxB(f, -.24, tr.floorY, -.02, tr.cells[0].w, .085, tr.cells[0].d, '#cbb08c')
    const fillTop = tr.floorY + .085
    bouquet23(f, -.322, fillTop, -.03, .14, .11, '#cfb08a', '#b24b52', '#efe2ca', 2)
    bouquet23(f, -.158, fillTop, -.01, .14, .115, '#e3d2b4', '#c2757e', '#dca1a6', 2)
    // 右青瓷高杯两只山茶枝、粉釉矮罐两朵
    cupB(f, .13, topB, -.08, .14, .20, 'g#8fb0a0')
    rod(f, .12, topB + .15, -.08, .10, topB + .275, -.08, .009, '#3f6d4c')
    rod(f, .14, topB + .15, -.08, .165, topB + .29, -.07, .009, '#3f6d4c')
    camellia(f, .10, topB + .275, -.08, .04, '#efe2ca', '#fff4de', 0, 1.12)
    camellia(f, .165, topB + .29, -.07, .04, '#b24b52', '#d98087', 0, 1.12)
    gLeaf(f, .11, topB + .21, -.08, .05, .11, 2.4)
    gLeaf(f, .15, topB + .22, -.075, .05, .11, .6)
    potB(f, .33, topB, .06, .15, .12, 'g#d6a5a0')
    rod(f, .32, topB + .09, .06, .31, topB + .185, .06, .008, '#3f6d4c')
    rod(f, .34, topB + .09, .06, .35, topB + .175, .065, .008, '#3f6d4c')
    camellia(f, .31, topB + .185, .06, .034, '#c2757e', '#e8b4b8', 0, 1.1)
    camellia(f, .35, topB + .175, .065, .032, '#efe2ca', '#fff4de', 0, 1.1)
    gLeaf(f, .33, topB + .14, .065, .045, .09, 1.2)
    // 木板上平放两枚干花书签（前中空隙）
    for (const [bx, bz, col] of [[.05, .18, '#f5ecda'], [.12, .185, '#efe3c8']]) {
      boxB(f, bx, topB, bz, .048, .007, .13, col)
      f.detail('petals', bx, topB + .007, bz - .01, .034, .02, .034, '#c2757e', 0, 0)
    }
  }


  // ---------- 9 七宝杂货：七宝风铃、棉布手帕、雪灯明信片、木柄雨伞 ----------
  // 悬挂风铃：所有部件以线绳与顶盖相连（顶线接横梁底，管子上端嵌入顶盖底，中心线穿至短册纸签顶）。
  function windChime(g, x, yBarBottom, z, s = 1) {
    const yCap = yBarBottom - .045 * s
    bar(g, x, yBarBottom, z, x, yCap + .012 * s, z, .006 * s, '#8a6b4d')
    cylB(g, x, yCap, z, .105 * s, .016 * s, 'w#8f623c')
    const lens = [.095, .12, .105, .085], rr = .036 * s
    for (let k = 0; k < 4; k++) {
      const a = k * PI / 2 + .3, L = lens[k] * s
      cylB(g, x + Math.cos(a) * rr, yCap - L + .002 * s, z + Math.sin(a) * rr, .019 * s, L, k % 2 ? 'g#7fa396' : 'm#cfa85c')
    }
    const yTag = yCap - .15 * s
    bar(g, x, yCap + .004, z, x, yTag, z, .005 * s, '#8a6b4d')
    boxB(g, x, yTag - .10 * s, z, .032 * s, .10 * s, .005, '#f4ead4')
    boxB(g, x, yTag - .045 * s, z + .004 * s, .02 * s, .016 * s, .003, '#c45a4c')
  }
  // 插在伞桶里的并拢长伞：伞尖箍 + 布伞套 + 束带圈 + 木杆 + arch 弯柄（弯柄朝向局部 +X，由 yaw 决定外撇方向）。
  function umbrellaClosed(g, x, y0, z, s, col, yaw) {
    const uf = sub(g, x, y0, z, yaw, s)
    cylB(uf, 0, 0, 0, .014, .026, 'm#b8c0c4')
    uf.detail('c10Twig', 0, .024 + .095, 0, .058, .19, .058, col, 0, 0)
    uf.detail('ring', 0, .125, 0, .056, .02, .056, 'f#efe0c0', 0, 0)
    cylB(uf, 0, .208, 0, .016, .024, 'w#7c5236')
    uf.detail('arch', .033, .228, 0, .068, .092, .018, 'w#8c5c38', 0, 0)
  }
  // 平放木柄长伞（沿局部 X 平放，弯柄在 +X 端向上勾成拱），底面落在 y0。
  function umbrellaLying(g, x, y0, z, len, yaw, col) {
    const uf = sub(g, x, y0, z, yaw, 1)
    cylX(uf, 0, .023, 0, .046, len, col)
    cylX(uf, -len / 2 - .013, .023, 0, .012, .028, 'm#b8c0c4')
    uf.detail('ring', -len * .18, .023, 0, .05, .022, .05, 'f#ead9b8', Math.PI / 2, Math.PI / 2)
    cylX(uf, len / 2 + .01, .023, 0, .016, .04, 'w#7c5236')
    uf.detail('arch', len / 2 + .03, .023, 0, .058, .095, .016, 'w#8c5c38', 0, 0)
  }
  function cylX(g, x, y, z, d, len, c) { g.detail('tin', x, y, z, d, len, d, c, Math.PI / 2, Math.PI / 2) }
  function hankieStack(g, x, y0, z, cols, w = .15) {
    cols.forEach((c, k) => softB(g, x, y0 + k * .025, z, w, .025, w * .95, c, (k % 2 ? .04 : -.03)))
    // 最上面一块棉帕压一条手缝边色带（贴在顶面）或在正面露出一截绣边
    const topY = y0 + cols.length * .025
    boxB(g, x, topY, z + w * .40, w * .72, .004, .012, '#f5efe2')
  }
  function w9_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    const postTop = topB + .36
    for (const s of [-1, 1]) boxB(f, s * .42, topB, -.12, .03, .36, .03, 'w#8c5f3e')
    boxB(f, 0, postTop, -.12, .88, .026, .032, 'w#9b6c43')
    windChime(f, -.27, postTop, -.12, 1.0)
    windChime(f, .27, postTop, -.12, .95)
    hankieStack(f, -.28, topB, .13, ['f#e8dfd0', 'f#b8d4c8', 'f#f2ede2', 'f#d9b3ac'], .15)
    hankieStack(f, -.08, topB, .13, ['f#a9c4d4', 'f#f2ede2', 'f#d6d9b6'], .14)
    // 右前明信片木座插四张雪灯明信片
    boxB(f, .22, topB, .13, .32, .034, .18, 'w#9e7048')
    boxB(f, .22, topB + .034, .065, .32, .075, .014, 'w#8c5f3e')
    const motifs = ['#6f8fa6', '#c98276', '#8fa383', '#d4a45c']
    for (let k = 0; k < 4; k++) {
      const cx = .22 + (k - 1.5) * .073
      boxB(f, cx, topB + .034, .115, .066, .096, .006, '#f5efe2')
      boxB(f, cx, topB + .056, .119, .048, .048, .004, motifs[k])
    }
  }
  function w9_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 左粗陶伞桶插三把木柄伞，弯柄向外呈扇形
    const bx = -.26, bz = -.05, bw = .26, bh = .28
    potB(f, bx, topB, bz, bw, bh, 'g#d9d2c2')
    f.detail('ring', bx, topB + bh * .62, bz, bw * .86, .022, bw * .86, 'g#5b7c96')
    const fillTop = potFill(f, bx, topB, bz, bw, bh, '#7b7264', .62)
    const uPos = [[-.046, -.03, .96], [.05, -.026, .98], [0, .048, .92]]
    uPos.forEach(([du, dv, s], k) => {
      const a = Math.atan2(-dv, du) // 局部 +X 弯钩朝外
      umbrellaClosed(f, bx + du, fillTop, bz + dv, s, ['f#627f99', 'f#b4685c', 'f#7e9273'][k], a)
    })
    // 右木托盘放手帕叠、针线木轴与捆绳明信片
    const tr = woodTray(f, .20, topB, .03, .50, .38, .05, 1, 1, 'w#b58556', '#627f99')
    const c = tr.cells[0]
    hankieStack(f, c.x - .12, tr.floorY, -.055, ['f#f2ede2', 'f#b8d4c8', 'f#e2beb8', 'f#f2ede2'], .14)
    hankieStack(f, c.x + .06, tr.floorY, -.055, ['f#d9b3ac', 'f#a9c4d4', 'f#f2ede2'], .14)
    // 线轴（轴芯 + 上下木片）
    const sx = c.x + .19, sz = .095
    cylB(f, sx, tr.floorY, sz, .056, .068, '#b45a4e')
    cylB(f, sx, tr.floorY, sz, .07, .01, 'w#c49b68')
    cylB(f, sx, tr.floorY + .058, sz, .07, .01, 'w#c49b68')
    // 明信片小叠（四张薄卡整齐叠 + 十字麻绳）
    const px = c.x + .04, pz = .095, pw = .14, pd = .095
    for (let k = 0; k < 3; k++) boxB(f, px, tr.floorY + k * .009, pz, pw, .009, pd, k % 2 ? '#efe5cf' : '#f7f0e0')
    const pTop = tr.floorY + .027
    boxB(f, px, pTop, pz, .012, .004, pd + .002, 'k#b58d5c')
    boxB(f, px, pTop, pz, pw + .002, .004, .012, 'k#b58d5c')
    // 伞桶前方一小叠手帕直接落底板
    hankieStack(f, -.26, topB, .19, ['f#b8d4c8', 'f#f2ede2'], .13)
  }
  function w9_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 左侧三层阶梯木展示台（实心阶梯块互不重叠，按前后错开落底板）
    boxB(f, -.17, topB, -.155, .52, .15, .12, 'w#8c5f3e')
    boxB(f, -.17, topB, -.015, .52, .10, .12, 'w#9e7048')
    boxB(f, -.17, topB, .125, .52, .05, .12, 'w#b58556')
    // 最高层后排四张雪灯明信片立放
    const motifs = ['#6f8fa6', '#c98276', '#8fa383', '#d4a45c']
    for (let k = 0; k < 4; k++) {
      const cx = -.36 + k * .125
      boxB(f, cx, topB + .15, -.155, .072, .10, .007, '#f5efe2')
      boxB(f, cx, topB + .172, -.15, .052, .052, .004, motifs[k])
    }
    // 中层三小叠手帕
    hankieStack(f, -.33, topB + .10, -.015, ['f#f2ede2', 'f#b8d4c8'], .12)
    hankieStack(f, -.17, topB + .10, -.015, ['f#d9b3ac', 'f#f2ede2', 'f#a9c4d4'], .12)
    hankieStack(f, -.01, topB + .10, -.015, ['f#d6d9b6', 'f#f2ede2'], .12)
    // 低层三张平放明信片样品
    for (let k = 0; k < 3; k++) {
      const cx = -.32 + k * .15
      boxB(f, cx, topB + .05, .125, .11, .006, .085, '#f5efe2')
      boxB(f, cx - .015, topB + .056, .12, .055, .003, .05, motifs[(k + 1) % 4])
    }
    // 右后小挂架风铃、右前平放两把木柄伞
    const mTop = topB + .24
    for (const s of [-1, 1]) boxB(f, .30 + s * .13, topB, -.11, .024, .24, .024, 'w#8c5f3e')
    boxB(f, .30, mTop, -.11, .30, .024, .026, 'w#9b6c43')
    windChime(f, .30, mTop, -.11, .78)
    umbrellaLying(f, .27, topB, .10, .20, .04, 'f#627f99')
    umbrellaLying(f, .27, topB, .19, .20, -.05, 'f#b4685c')
  }


  // ---------- 22 千羽纸铺：手作信纸、千羽折纸、花纸灯笼、毛笔 ----------
  // 灯笼灯身（含上下木口圈、5 道贴面竹骨圈），y0 为下木圈底面；返回上木圈顶面与竹圈参数。
  function lanternCore(g, x, y0, z, rx, rz, hBody, bodyCol, ribCol) {
    const capH = .018
    const capD = Math.min(rx, rz) * 1.12
    cylB(g, x, y0, z, capD, capH, 'w#7d5136')
    const yB = y0 + capH - .006 // 纸身下口嵌入木圈 .006
    const ballH = hBody
    g.ball(x, yB + ballH / 2, z, rx * 2, ballH, rz * 2, bodyCol)
    const yc = yB + ballH / 2, ry = ballH / 2
    for (const f of [-.62, -.32, 0, .32, .62]) {
      const q = Math.sqrt(1 - f * f)
      g.detail('ring', x, yc + f * ry, z, rx * 2 * q + .003, .007, rz * 2 * q + .003, ribCol)
    }
    const topCapBottom = yB + ballH - .006 // 上口纸边嵌入上木圈
    cylB(g, x, topCapBottom, z, capD, capH, 'w#7d5136')
    return { topCapTop: topCapBottom + capH, bottomCapY: y0, capD }
  }
  function origamiStack(g, x, y0, z, w, d, cols) {
    cols.forEach((c, k) => boxB(g, x, y0 + k * .005, z, w, .005, d, c, (k % 2 ? .035 : -.03)))
    const top = y0 + cols.length * .005
    boxB(g, x + w * .18, top, z + d * .2, w * .36, .002, d * .3, cols[(cols.length - 1) % cols.length], .3)
    return top
  }
  // 千羽纸鹤（身、双窄折翼、长折颈、折喙、长尾 6 图元），body 底落在 y0。
  function crane23(g, x, y0, z, s = 1, col = '#eadcc0', yaw = 0) {
    const ca = Math.cos(yaw), sa = Math.sin(yaw)
    const px = (u, v) => x + (ca * u + sa * v) * s, pz = (u, v) => z + (ca * v - sa * u) * s
    const boxL = (u, yy, v, w, h, d, a = 0, t = 0) => g.box(px(u, v), y0 + yy * s, pz(u, v), w * s, h * s, d * s, col, a + yaw, t)
    boxL(0, .012, 0, .034, .024, .075) // 底面恰在 y0
    const e = .36, span = .11, chord = .035
    for (const q of [-1, 1]) boxL(q * (.015 + span * .44 * Math.cos(e)), .02 + span * .44 * Math.sin(e), -.006, chord, .007, span, -q * (PI / 2 - .25), e)
    const strip = (yA, zA, yB, zB, w0, d0) => {
      const dy = yB - yA, dz = zB - zA, l = Math.hypot(dy, dz)
      boxL(0, (yA + yB) / 2, (zA + zB) / 2, w0, l, d0, 0, Math.atan2(dz, dy))
    }
    strip(.014, .026, .066, .096, .016, .008)
    strip(.066, .096, .054, .114, .012, .007)
    strip(.014, -.026, .07, -.094, .015, .008)
  }
  function letterBundle(g, x, y0, z, w, d, sheets, ribbonCol = 'k#b58d5c') {
    for (let k = 0; k < sheets; k++) boxB(g, x, y0 + k * .007, z, w, .007, d, k % 2 ? '#efe5cf' : '#f7f0df')
    const top = y0 + sheets * .007
    boxB(g, x, top, z, .013, .004, d + .002, ribbonCol)
    boxB(g, x, top, z, w + .002, .004, .013, ribbonCol)
    g.ball(x, top + .004, z, .026, .012, .026, 'g#b5453b') // 火漆印
  }
  function hangingBrush(g, x, yBarBottom, z, s = 1) {
    const topShaft = yBarBottom - .03 * s, shaftH = .105 * s
    bar(g, x, yBarBottom, z, x, topShaft + .004, z, .005, '#8a6b4d')
    cylB(g, x, topShaft - shaftH, z, .02 * s, shaftH, 'w#c9a66b')
    const bristleH = .072 * s
    g.detail('c10Twig', x, topShaft - shaftH - bristleH / 2 + .002, z, .028 * s, bristleH, .028 * s, '#efe4ca', 0, PI)
    g.ball(x, topShaft - shaftH - bristleH - .004, z, .016 * s, .026 * s, .016 * s, '#3b3336')
  }
  function w22_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .52)
    // 左花纸灯笼木挂架与一盏柿红挂灯笼（灯顶绳与横梁底相接，灯下垂红穗）
    const lz = -.09, postTop = topB + .32, barBottom = postTop
    for (const u of [-.40, -.12]) boxB(f, u, topB, lz, .03, .32, .03, 'w#8c5f3e')
    boxB(f, -.26, postTop, lz, .33, .024, .032, 'w#9b6c43')
    const hBody = .165, topCapTop = barBottom - .035
    const yBottomCap = topCapTop - .024 - hBody
    const lc = lanternCore(f, -.26, yBottomCap, lz, .085, .085, hBody, '#d67c58', 'w#8d5a38')
    bar(f, -.26, barBottom, lz, -.26, lc.topCapTop - .004, lz, .006, '#8a5a3c')
    boxB(f, -.26, lc.bottomCapY - .042, lz, .016, .042, .016, '#b8453b')
    origamiStack(f, .08, topB, -.12, .24, .20, ['#d79c94', '#9ab5a4', '#8da6bb', '#e6c78a', '#c5b4cc', '#f2ead6'])
    origamiStack(f, .32, topB, -.12, .19, .18, ['#8fa383', '#d4a45c', '#d79c94', '#8da6bb', '#f2ead6'])
    crane23(f, -.12, topB, .14, 1.0, '#f2ead6', .05)
    crane23(f, .07, topB, .14, 1.0, '#e6b8ae', -.08)
    crane23(f, .26, topB, .14, 1.0, '#b8cdd6', .1)
  }
  function w22_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    const rz = -.11, postTop = topB + .32
    for (const s of [-1, 1]) boxB(f, s * .40, topB, rz, .032, .32, .034, 'w#8c5f3e')
    boxB(f, 0, postTop, rz, .86, .028, .075, 'w#9b6c43') // 宽横梁顶面兼作小展台
    for (const u of [-.27, -.09, .09, .27]) hangingBrush(f, u, postTop, rz, 1.0)
    crane23(f, -.19, postTop + .028, rz, .9, '#f2ead6', -.1)
    crane23(f, .17, postTop + .028, rz, .9, '#d9a6ad', .12)
    letterBundle(f, -.23, topB, .13, .27, .20, 5)
    letterBundle(f, .16, topB, .13, .26, .20, 5, '#a65b4b')
  }
  function w22_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .52)
    const l1 = lanternCore(f, -.27, topB, -.05, .10, .10, .165, '#d67c58', 'w#8d5a38')
    ballB(f, -.27, l1.topCapTop, -.05, .032, .026, .032, 'm#c9a45c')
    const l2 = lanternCore(f, -.03, topB, -.09, .082, .076, .20, '#efe0be', '#5b788c')
    ballB(f, -.03, l2.topCapTop, -.09, .028, .024, .028, 'm#c9a45c')
    const l3 = lanternCore(f, .20, topB, -.08, .078, .078, .13, '#e2b76e', 'w#8d5a38')
    ballB(f, .20, l3.topCapTop, -.08, .026, .022, .026, 'm#c9a45c')
    // 彩纸色样扇形错角叠（平放落板），顶面立一只小纸鹤
    const fanCols = ['#8da6bb', '#9ab5a4', '#e6c78a', '#d79c94', '#f2ead6']
    fanCols.forEach((c, k) => boxB(f, -.22, topB + k * .005, .15, .15, .005, .15, c, -.42 + k * .21))
    crane23(f, -.22, topB + .025, .15, .82, '#d79c94', .08)
    // 右前木笔床与两支横放毛笔
    boxB(f, .19, topB, .16, .28, .016, .12, 'w#7d5136')
    const bt = topB + .016
    for (const [dz, a] of [[-.028, .03], [.028, -.03]]) {
      cylX(f, .175, bt + .009, .16 + dz, .018, .15, 'w#c9a66b')
      f.ball(.266, bt + .011, .16 + dz, .052, .022, .022, '#efe4ca', a)
      f.ball(.288, bt + .008, .16 + dz, .024, .014, .014, '#3b3336', a)
    }
  }



  // ---------- 23 琉璃花房：小盆栽、琉璃花插、香草盆栽 ----------
  // 陶盆 + 盆底填充层（返回土面高 soilY），planter 自带翻边盆口。
  function potSoil(g, x, y0, z, w, h, potCol, soilCol = '#544033') {
    potB(g, x, y0, z, w, h, potCol)
    return potFill(g, x, y0, z, w, h, soilCol, .76)
  }
  function glassFlower(g, x, yStemBottom, z, topY, leanX, leanZ, glassCol, withLeaf = true) {
    const tx = x + leanX, tz = z + leanZ
    rod(g, x, yStemBottom, z, tx, topY + .01, tz, .007, 'm#cfa85c')
    g.detail('petals', tx, topY, tz, .088, .056, .088, glassCol, 0, 1.12)
    // 花心琉璃珠沿花冠轴前移
    g.ball(tx, topY + .014, tz + .026, .026, .026, .026, 'g#f3d88a')
    if (withLeaf) g.detail('leaf', x + leanX * .4, yStemBottom + (topY - yStemBottom) * .38, z + leanZ * .4, .045, .03, .09, 'g#7ab89a', .8, -.45)
  }
  // 香草盆：kind 为 rosemary / basil / lavender / thyme，y0 盆底落 supportY。
  function herbPot(g, x, y0, z, w, h, potCol, kind) {
    const soilY = potSoil(g, x, y0, z, w, h, potCol)
    const rPot = w * .5
    if (kind === 'rosemary') {
      for (let k = 0; k < 5; k++) {
        const a = k * (2 * PI / 5) + .2, sp = .22 + .08 * (k % 2)
        const dx = Math.cos(a) * sp, dz = Math.sin(a) * sp, l = Math.hypot(dx, 1, dz)
        g.detail('sprig', x + Math.cos(a) * rPot * .2, soilY - .006, z + Math.sin(a) * rPot * .2, w * .42, w * .42, h * .86, k % 2 ? 'u#5e7f56' : 'u#6d8f66', Math.atan2(dx, dz), -Math.asin(1 / l))
      }
    } else if (kind === 'basil') {
      // 叶芯团收在盆内壁内（底嵌土、宽 .58w < 内径），外展宽叶从盆口上方伸出覆盖盆沿，不穿盆壁
      g.detail('c10Mass1', x, soilY + h * .21, z, w * .58, h * .5, w * .58, 'u#6b8f58', .4)
      for (let k = 0; k < 4; k++) {
        const a = k * PI / 2 + .5
        g.detail('leaf', x + Math.cos(a) * w * .14, y0 + h * 1.01, z + Math.sin(a) * w * .14, w * .36, .03, w * .52, k % 2 ? '#7ea165' : '#6b8f56', a, -.55)
      }
    } else if (kind === 'lavender') {
      g.detail('c10Mass2', x, soilY + h * .1, z, w * .56, h * .28, w * .56, 'u#7c9470', 1.1)
      const tips = [[-.04, .19, -.02], [.035, .21, .01], [0, .225, .035], [.05, .175, -.035]]
      tips.forEach(([dx, dy, dz], k) => {
        rod(g, x + dx * .5, soilY + h * .1, z + dz * .5, x + dx, soilY + dy * (h / .17), z + dz, .006, '#6d8560')
        const yy = soilY + dy * (h / .17)
        g.ball(x + dx, yy + .026, z + dz, .026, .064, .026, k % 2 ? '#9a86b0' : '#8c78a3', 0, .12 * (k - 1.5))
      })
    } else {
      g.detail('c10Mass0', x - w * .09, soilY + h * .1, z, w * .48, h * .28, w * .48, 'u#6d8f5c', .2)
      g.detail('c10Mass3', x + w * .1, soilY + h * .09, z + w * .02, w * .44, h * .26, w * .44, 'u#7fa06a', 1.4)
      for (let k = 0; k < 3; k++) {
        const a = k * 2.1 + .3
        g.detail('leaf', x + Math.cos(a) * w * .16, y0 + h * 1.01, z + Math.sin(a) * w * .16, w * .26, .02, w * .36, '#86a86f', a, -.5)
      }
    }
  }
  function woodRiser(g, x, y0, z, w, h, d, col = 'w#b58556') {
    boxB(g, x, y0, z, w, h, d, col)
    for (const yy of [y0 + h * .22, y0 + h * .72]) boxB(g, x, yy, z + d / 2 + .002, w - .02, .018, .006, 'w#9a6c43')
    return y0 + h
  }
  function w23_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const tr = woodTray(f, 0, 0, 0, .90, .48, .09, 3, 1, 'w#b58556', '#5f8465')
    herbPot(f, tr.cells[0].x, tr.floorY, tr.cells[0].z, .21, .17, 'g#b97152', 'rosemary')
    herbPot(f, tr.cells[1].x, tr.floorY, tr.cells[1].z, .21, .17, 'g#c07d59', 'basil')
    herbPot(f, tr.cells[2].x, tr.floorY, tr.cells[2].z, .21, .17, '#c99478', 'lavender')
    // 每格土面斜插一枚奶白植物标签签（插入土面下 .012，不碰盆壁）
    tr.cells.forEach(c => {
      const sx = c.x - .035, sz = c.z + .032
      f.box(sx, tr.floorY + .17 * .76 + .025, sz, .036, .068, .008, '#f3ead2', 0, -.18)
    })
  }
  function w23_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .90, .54)
    // 左琉璃花插木插排（四支琉璃花插茎脚插入木座顶面）
    boxB(f, -.22, topB, -.05, .40, .05, .15, 'w#b58556')
    const picks = [
      [-.35, .22, .012, '#e2ae58'], [-.26, .27, -.008, '#d98d9b'], [-.17, .24, .01, '#83c2b8'], [-.08, .285, 0, '#e8c36c'],
    ]
    for (const [px, py, lx, col] of picks) glassFlower(f, px, topB + .044, -.05, topB + py, lx, .008, col, true)
    // 中左玻璃胆瓶插一支琉璃花（瓶底落地板，瓶口内插茎）
    f.detail('flask', .04, topB + .095, -.05, .13, .19, .13, 'g#b9dfd8')
    glassFlower(f, .04, topB + .13, -.05, topB + .245, .02, .006, 'g#d993a0', true)
    // 右侧迷迭香陶盆、百里香小盆与奶油小盆栽
    herbPot(f, .25, topB, -.09, .17, .14, 'g#bb7152', 'rosemary')
    herbPot(f, .32, topB, .13, .155, .12, '#c27f5d', 'thyme')
    // 前左青釉小盆栽（绿团 + 小粉花）
    const sy = potSoil(f, -.25, topB, .17, .145, .11, 'g#9cc4b8')
    f.detail('c10Mass0', -.25, sy + .03, .17, .1, .08, .1, 'u#6b8f58', .6)
    f.detail('petals', -.23, sy + .068, .18, .055, .035, .055, '#e5b2ba', 0, 0)
    f.detail('petals', -.275, sy + .055, .15, .05, .032, .05, '#f0e6d0', 0, 0)
  }
  function w23_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 左后高木箱墩上的迷迭香高盆、左前木托上的百里香盆（高矮错落）
    const rTop = woodRiser(f, -.24, topB, -.11, .38, .155, .28)
    herbPot(f, -.24, rTop, -.11, .18, .15, 'g#b97152', 'rosemary')
    herbPot(f, -.27, topB, .15, .17, .12, '#c27f5d', 'thyme')
    // 右侧矮木板墩上放罗勒香草盆与琉璃花小陶盆，前面摆小盆栽
    boxB(f, .23, topB, -.06, .38, .07, .34, 'w#b58556')
    const rt = topB + .07
    herbPot(f, .155, rt, -.10, .16, .13, 'g#c07d59', 'basil')
    const gsy = potSoil(f, .335, rt, .05, .135, .105, 'g#8fb8ad')
    glassFlower(f, .335, gsy - .01, .05, rt + .23, .01, .006, 'g#e5b667', true)
    const tsy = potSoil(f, .23, topB, .20, .115, .085, 'g#ece2cc')
    f.detail('c10Mass2', .23, tsy + .025, .20, .095, .06, .095, 'u#6b8f58', .9)
    tagStand(f, -.04, topB, .20, '#6b8f58')
  }


  // ---------- 25 咔嗒玩具屋：木质小火车、拼装轨道、积木套装 ----------
  function cylZ(g, x, y, z, d, len, c) { g.detail('tin', x, y, z, d, len, d, c, 0, Math.PI / 2) }
  function track23(g, x, y0, z, len, gauge = .17, nSleepers = 7) {
    for (let i = 0; i < nSleepers; i++) {
      const u = x - len / 2 + len * (i + .5) / nSleepers
      boxB(g, u, y0, z, .036, .016, gauge + .08, 'w#7d5538')
    }
    const st = y0 + .016
    for (const s of [-1, 1]) boxB(g, x, st, z + s * gauge / 2, len, .014, .016, 'm#8b9298')
    return st + .014 // railTop
  }
  function wheelsPair(g, wx, railTop, z, wd, withHub = true) {
    const wy = railTop + wd / 2 // 轮底精确切在轨顶
    cylZ(g, wx, wy, z - .085, wd, .024, '#2e3236')
    if (withHub) {
      cylZ(g, wx, wy, z + .085, wd, .024, '#2e3236')
      cylZ(g, wx, wy, z + .085 + .016, wd * .42, .01, 'm#d4a54c')
    }
  }
  // 侧视朝 +z 的木质小火车头（车头朝 +X），轮底落在 railTop 上。2 轴 0-4-0 小车，共 12 图元。
  function loco23(g, x, railTop, z, colBody = '#b8453a', colFrame = '#3f6659') {
    const chB = railTop + .024, chT = chB + .03
    boxB(g, x, chB, z, .24, .03, .13, colFrame)
    cylX(g, x + .038, chT + .038, z, .076, .14, colBody) // 锅炉底贴底盘
    cylB(g, x + .08, chT + .07, z, .03, .048, '#2f3438') // 烟囱底嵌入锅炉顶
    boxB(g, x - .082, chT, z, .088, .098, .126, colBody) // 驾驶室在底盘上
    boxB(g, x - .082, chT + .098, z, .11, .018, .144, '#2f3438') // 车顶贴驾驶室顶
    g.box(x - .082, chT + .06, z + .064, .044, .044, .005, '#f0d9a4') // 车窗贴 +z 面
    for (const dx of [-.075, .075]) wheelsPair(g, x + dx, railTop, z, .072, true)
  }
  // 小货车厢（积木载货车或煤水车），轮底在 railTop。
  function wagon23(g, x, railTop, z, len = .20, col = '#c9963e', kind = 'blocks') {
    const chB = railTop + .022, wT = chB + .026
    boxB(g, x, chB, z, len, .026, .13, '#3f6659')
    for (const dx of [-len * .3, len * .3]) wheelsPair(g, x + dx, railTop, z, .066, true)
    if (kind === 'coal') {
      softB(g, x, wT, z, len - .03, .042, .11, '#3c3536')
      for (const [du, dv] of [[-.045, -.02], [.04, -.02], [0, .025]]) g.ball(x + du, wT + .048, z + dv, .044, .034, .044, '#4a4244')
    } else {
      for (const s of [-1, 1]) boxB(g, x, wT, z + s * .059, len - .012, .036, .012, col)
      boxB(g, x - .042, wT, z, .062, .062, .062, '#b8453a', .12)
      boxB(g, x + .042, wT, z + .004, .06, .048, .06, '#5f8a80', -.1)
    }
  }
  function roofBlock(g, x, y0, z, spanX, h, depthZ, col) {
    // 屋脊沿 Z、三角正面朝 +z 的积木屋顶：gable a=PI/2 时 w 为 Z 厚度、h 高度、d 为 X 底宽
    g.gable(x, y0 + h / 2, z, depthZ, h, spanX, col, Math.PI / 2, 0)
  }
  function w25_0(g, x, y, z) {
    const f = sub(g, x, y, z)
    const zt = -.04, rt = track23(f, 0, 0, zt, .86, .17, 7)
    loco23(f, -.26, rt, zt)
    wagon23(f, -.005, rt, zt, .19, '#c9963e', 'blocks')
    wagon23(f, .21, rt, zt, .19, '#b86b48', 'coal')
    // 车钩短杆连接相邻底盘端面（两端搭在底盘面上）
    bar(f, -.14, rt + .036, zt, -.10, rt + .036, zt, .014, '#5b4a3e')
    bar(f, .09, rt + .036, zt, .115, rt + .036, zt, .014, '#5b4a3e')
    // 右前方轨道外立一枚道口交叉警示牌（落地在底面 y）
    const sx = .38, sz = .17
    boxB(f, sx, 0, sz, .022, .12, .022, 'w#d8cfc0')
    blade(f, sx - .04, .095, sx + .04, .135, sz, .018, .01, '#c94b40')
    blade(f, sx - .04, .135, sx + .04, .095, sz, .018, .01, '#f3ead4')
  }
  function w25_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 双桥墩木梁桥：墩底落底板、桥面贴墩顶、枕木贴桥面、钢轨贴枕木
    for (const s of [-1, 1]) boxB(f, s * .21, topB, -.03, .10, .12, .25, 'w#8c5f3e')
    boxB(f, 0, topB + .12, -.03, .84, .026, .27, 'w#b58556')
    const deckTop = topB + .146
    const rt = track23(f, 0, deckTop, -.03, .82, .17, 6)
    loco23(f, -.18, rt, -.03, '#4d7a70', '#3b3f46')
    wagon23(f, .10, rt, -.03, .20, '#d4a44c', 'blocks')
    bar(f, -.06, rt + .036, -.03, .0, rt + .036, -.03, .014, '#5b4a3e')
    // 桥前地面两座拼装积木小屋与一棵积木树（与桥体前后错开）
    for (const [hx, col, rc] of [[-.27, '#e6c78a', '#b8453a'], [-.05, '#8fb0a0', '#4f7388']]) {
      boxB(f, hx, topB, .20, .11, .075, .09, col)
      roofBlock(f, hx, topB + .075, .20, .13, .055, .10, rc)
    }
    cylB(f, .23, topB, .20, .028, .05, 'w#6e442c')
    f.cone(.23, topB + .05 + .055, .20, .058, .11, 'u#5d8452')
  }
  function w25_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 左四格积木分装木盒（按形状分类摆放：三角顶、圆柱、方块、拱门块）
    const tr = woodTray(f, -.23, topB, -.03, .44, .42, .105, 2, 2, 'w#b58556', '#b8453a')
    const cs = tr.cells
    for (let k = -1; k <= 1; k++) roofBlock(f, cs[0].x + k * .068, tr.floorY, cs[0].z, .058, .052, .12, ['#b8453a', '#d4a44c', '#62839e'][k + 1])
    for (const [du, dv, c] of [[-.042, -.042, '#d4a44c'], [.042, -.042, '#62839e'], [-.042, .042, '#6f9178'], [.042, .042, '#b8453a']])
      cylB(f, cs[1].x + du, tr.floorY, cs[1].z + dv, .05, .075, c)
    for (const [du, dv, c] of [[-.046, -.044, '#b8453a'], [.046, -.044, '#d4a44c'], [-.046, .044, '#62839e'], [.046, .044, '#6f9178']])
      boxB(f, cs[2].x + du, tr.floorY, cs[2].z + dv, .064, .064, .064, c)
    for (const du of [-.05, .05]) {
      f.detail('arch', cs[3].x + du, tr.floorY, cs[3].z, .085, .13, .06, 'w#cfa573')
      boxB(f, cs[3].x + du, tr.floorY + .064, cs[3].z, .038, .032, .055, '#d4a44c')
    }
    // 右拼搭积木城门楼（双柱叠块 + 横梁跨两柱顶 + 顶饰三角顶与小方块，桥下门洞摆散块）
    const cx = .25, cz = -.05
    for (const s of [-1, 1]) {
      const px = cx + s * .135
      boxB(f, px, topB, cz, .09, .075, .10, s < 0 ? '#62839e' : '#b8453a')
      boxB(f, px, topB + .075, cz, .082, .06, .09, s < 0 ? '#e6c78a' : '#d4a44c')
    }
    const pillarTop = topB + .135
    boxB(f, cx, pillarTop, cz, .37, .042, .10, 'w#cfa573')
    const lt = pillarTop + .042
    for (const s of [-1, 1]) roofBlock(f, cx + s * .135, lt, cz, .105, .055, .11, '#b8453a')
    boxB(f, cx, lt, cz, .062, .05, .062, '#6f9178')
    roofBlock(f, cx, lt + .05, cz, .075, .045, .075, '#d4a44c')
    // 门洞下方与门前散块（高度低于横梁底，不碰梁）
    boxB(f, cx - .035, topB, cz + .01, .05, .05, .05, '#d4a44c')
    boxB(f, cx + .035, topB, cz + .012, .048, .044, .048, '#62839e', .2)
    boxB(f, cx - .05, topB, .17, .064, .06, .064, '#6f9178', .15)
    boxB(f, cx + .04, topB, .18, .07, .045, .06, '#c9963e', -.12)
  }


  // ---------- 27 白鲸洗衣：洗衣液、香氛皂、衣物柔顺剂、洗衣篮（海盐清香与蓬松衣物） ----------
  // 洗衣液提把壶：圆角方壶身 + 偏心瓶颈 + 瓶盖 + 侧提把 + 正面海盐标签。底 y0 落 supportY。
  function detergentJug(g, x, y0, z, s, bodyCol, labelCol) {
    softB(g, x, y0, z, .115 * s, .19 * s, .095 * s, bodyCol)
    // 偏一侧瓶颈与量杯盖（顶盖做倒锥小量杯）
    cylB(g, x - .022 * s, y0 + .185 * s, z, .044 * s, .038 * s, bodyCol)
    cylB(g, x - .022 * s, y0 + .218 * s, z, .05 * s, .036 * s, 'g#f2ead8')
    handleR(g, x + .0575 * s, y0 + .125 * s, z, .075 * s, .075 * s, bodyCol)
    boxB(g, x, y0 + .045 * s, z + .048 * s, .075 * s, .085 * s, .006, '#f6f1e4')
    boxB(g, x, y0 + .09 * s, z + .052 * s, .055 * s, .018 * s, .004, labelCol)
  }
  // 柔顺剂圆润瓶（flask 圆肩瓶形 + 翻盖瓶盖 + 标签）。
  function softenerBottle(g, x, y0, z, s, bodyCol, capCol) {
    g.detail('flask', x, y0 + .085 * s, z, .12 * s, .17 * s, .12 * s, bodyCol)
    cylB(g, x, y0 + .158 * s, z, .048 * s, .03 * s, capCol)
    boxB(g, x, y0 + .05 * s, z + .057 * s, .068 * s, .062 * s, .006, '#fbf6ea')
    boxB(g, x, y0 + .075 * s, z + .061 * s, .044 * s, .014 * s, .003, capCol)
  }
  // 香氛皂块（纸腰封包裹的圆角皂）：皂体 soft + 纸腰封条，底落 supportY。
  function soapBar(g, x, y0, z, col, bandCol = '#f4ecda', yaw = 0) {
    softB(g, x, y0, z, .11, .042, .075, col, yaw)
    const uf = sub(g, x, y0, z, yaw, 1)
    boxB(uf, 0, 0, 0, .028, .0435, .077, bandCol)
  }
  // 藤编敞口洗衣篮（planter 内腔 + 两道藤箍圈），返回内填充面高（放衣物或内衬）。
  function laundryBasket(g, x, y0, z, w, h, fillFrac = .68) {
    potB(g, x, y0, z, w, h, 'k#c4a273')
    g.detail('ring', x, y0 + h * .22, z, w * .70, .018, w * .70, 'k#9e7b4d')
    g.detail('ring', x, y0 + h - .012, z, w * .96, .022, w * .96, 'k#b08a58')
    return potFill(g, x, y0, z, w, h, 'f#efe8da', fillFrac)
  }
  // 卷起来的蓬松毛巾卷（横放圆筒 + 端面卷心小圈），底落 y0。
  function towelRoll(g, x, y0, z, len, col, yaw = 0) {
    const uf = sub(g, x, y0, z, yaw, 1)
    cylX(uf, 0, .034, 0, .068, len, col)
    uf.detail('ring', len / 2 + .003, .034, 0, .036, .008, .036, col, Math.PI / 2, Math.PI / 2)
  }
  function w27_0(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 左藤编洗衣篮，内衬浅色布面，两只卷毛巾并排躺在篮内填充面上
    const bx = -.29, bz = -.05, bw = .32, bh = .26
    const fillTop = laundryBasket(f, bx, topB, bz, bw, bh, .72)
    towelRoll(f, bx, fillTop - .004, bz - .038, .13, 'f#f6f2e8', 0)
    towelRoll(f, bx, fillTop - .004, bz + .038, .13, 'f#b9dce6', 0)
    // 中右洗衣液壶与两瓶柔顺剂（错位摆放不碰提把）
    detergentJug(f, .04, topB, -.09, 1.05, '#8fc0c9', '#3f7f93')
    softenerBottle(f, .21, topB, -.10, 1.05, 'g#d8b4c8', '#9a6b88')
    softenerBottle(f, .36, topB, .04, .88, 'g#b9d7cf', '#5c8d80')
    // 前中分格小木托盛三块香氛皂
    const tr = woodTray(f, .07, topB, .175, .38, .16, .045, 3, 1, 'w#c49b68', null)
    soapBar(f, tr.cells[0].x, tr.floorY, tr.cells[0].z, '#e8c4bd', '#f6efe2')
    soapBar(f, tr.cells[1].x, tr.floorY, tr.cells[1].z, '#c8dccb', '#f6efe2')
    soapBar(f, tr.cells[2].x, tr.floorY, tr.cells[2].z, '#c3dde6', '#f6efe2')
    tagStand(f, -.26, topB, .20, '#4b8fa8')
  }
  function w27_1(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 左侧双层香氛皂木阶梯架：两块不同高度实木皂台错落摆放
    const r1 = woodRiser(f, -.25, topB, .10, .40, .06, .26, 'w#c49b68')
    const r2 = woodRiser(f, -.25, topB, -.15, .40, .11, .20, 'w#b58556')
    // 下层皂台三块横放皂，上层四块错排（每块带纸腰封）
    soapBar(f, -.36, r1, .10, '#f1e5cb')
    soapBar(f, -.25, r1, .10, '#c8dce4')
    soapBar(f, -.14, r1, .10, '#e8c4bd')
    soapBar(f, -.36, r2, -.15, '#d9e6c8')
    soapBar(f, -.25, r2, -.15, '#f1e5cb')
    soapBar(f, -.14, r2, -.15, '#e8c4bd')
    tagStand(f, -.40, topB, .25, '#4b8fa8')
    // 右侧洗衣液与柔顺剂四瓶高低组合（三瓶后排一瓶前右）
    detergentJug(f, .10, topB, -.12, 1.0, '#8fc0c9', '#3f7f93')
    detergentJug(f, .31, topB, -.10, .95, '#e8d6b2', '#c9824b')
    softenerBottle(f, .17, topB, .12, 1.05, 'g#c5d8e6', '#5b88a4')
    softenerBottle(f, .34, topB, .15, .92, 'g#e3c4d2', '#b07794')
  }
  function w27_2(g, x, y, z) {
    const f = sub(g, x, y, z), topB = board(f, 0, 0, 0, .92, .54)
    // 左后高耸蓬松毛巾塔（7 层圆角软毛巾整齐叠放、底贴底板，顶搭小方巾）与前左两块香氛皂
    const tCols = ['f#f4f1ea', 'f#b9dce6', 'f#d9e6c8', 'f#f4f1ea', 'f#e8c4c4', 'f#f4f1ea', 'f#b9dce6']
    tCols.forEach((c, k) => softB(f, -.29, topB + k * .046, -.13, .32 - (k % 2) * .01, .046, .23, c, k % 2 ? .02 : -.02))
    softB(f, -.29, topB + 7 * .046, -.13, .19, .024, .16, 'f#f4f1ea')
    soapBar(f, -.34, topB, .16, '#e8c4bd', '#f6efe2')
    soapBar(f, -.20, topB, .16, '#f1e5cb', '#f6efe2')
    // 中前小藤洗衣篮两只卷毛巾并排
    const fillTop = laundryBasket(f, .04, topB, -.03, .26, .21, .68)
    towelRoll(f, .04, fillTop - .004, -.03 - .035, .115, 'f#f6f2e8', 0)
    towelRoll(f, .04, fillTop - .004, -.03 + .035, .115, 'f#b9dce6', 0)
    // 右中木托盘放洗衣液壶与柔顺剂瓶
    const tr = woodTray(f, .34, topB, .06, .22, .30, .04, 1, 1, 'w#b58556', null)
    detergentJug(f, .34, tr.floorY, .0, .85, '#8fc0c9', '#3f7f93')
    softenerBottle(f, .34, tr.floorY, .10, .78, 'g#e3c4d2', '#b07794')
    tagStand(f, -.06, topB, .23, '#4b8fa8')
  }


  const LAYOUTS = new Map([
    [6, [w6_0, w6_1, w6_2]],
    [9, [w9_0, w9_1, w9_2]],
    [12, [w12_0, w12_1, w12_2]],
    [13, [w13_0, w13_1, w13_2]],
    [14, [w14_0, w14_1, w14_2]],
    [15, [w15_0, w15_1, w15_2]],
    [16, [w16_0, w16_1, w16_2]],
    [17, [w17_0, w17_1, w17_2]],
    [22, [w22_0, w22_1, w22_2]],
    [23, [w23_0, w23_1, w23_2]],
    [25, [w25_0, w25_1, w25_2]],
    [27, [w27_0, w27_1, w27_2]],
  ])

  // 全局唯一导出：先完整校验参数再绘制，任何无效参数都不会留下半截组合。
  function wares23(g, id, x, y, z, variant = 0) {
    if (!g || (typeof g !== 'object' && typeof g !== 'function')) throw new TypeError('wares23: g 必须是烘焙原语上下文')
    for (const m of ['box', 'ball', 'soft', 'gable', 'cone', 'detail']) {
      if (typeof g[m] !== 'function') throw new TypeError('wares23: g 缺少原语方法 ' + m)
    }
    if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(z)) throw new TypeError('wares23: x/y/z 必须为有限数')
    if (typeof variant !== 'number' || !Number.isFinite(variant)) throw new TypeError('wares23: variant 必须为有限数')
    const list = LAYOUTS.get(id)
    if (!list || !Number.isInteger(id)) return false
    const v = Math.trunc(variant)
    const idx = ((v % list.length) + list.length) % list.length
    list[idx](g, x, y, z)
    return true
  }
  host.wares23 = wares23
})()
