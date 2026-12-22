/* 六户住宅只做外观，位置为前门中心。每户占地 26×30 米。
 * 便利店按店内局部坐标制作，由 shopFrame 旋转至巷子南侧。
 * N 北排，S 店面及南排，W、E 西邻东邻。
 */
(function (root) {
  'use strict';

  var SNOW = '#e9f1fd', SNOW2 = '#d3e0f2', SNOW3 = '#c2d2e8';
  var SLATE = '#2f3a54', TILE = '#3b4760', RIDGE = '#46536e';
  var TRIM = '#493438', WOOD = '#6b4a3e', WOOD_D = '#3d2e33';
  var STONE = '#7e8ba1', STONE_D = '#65718a', PAVE = '#a4b3c6', PAVE2 = '#93a3ba';
  var GRASS = '#315f58', GRASS2 = '#3b6b60';
  var WARM = '+ffcf86', WARM2 = '+ffe2b0', WARM3 = '+f7bd74', COOL = '+b6d3e4';
  var HEDGE = '#2f5a54', DARK = '#303a4e', IRON = '#3a4358';

  // 顶面在 yTop 的薄板，用来铺雪、石阶和灯带。
  function slab(g, x, yTop, z, w, h, d, c, yaw) {
    g.box(x, yTop - h * 0.5, z, w, h, d, c, yaw || 0);
  }
  // 团状灌木：深绿底团 + 顶雪。
  function clump(g, x, y, z, w, h, d, c, s) {
    if (g.detail && typeof shrub10 === 'function' && w>0.5) return shrub10(g,x,y,z,w,h,d);
    g.ball(x, y, z, w, h, d, c);
    g.ball(x, y + h * 0.36, z, w * 0.84, (s || 0.2), d * 0.84, SNOW);
  }
  function snowBar(g, x, y, z, w, d) {
    g.box(x, y, z, w, 0.055, d, SNOW);
  }

  // 正面窗：发光窗格 + 木框 + 竖横棂 + 窗台积雪。face=+1 朝南，-1 朝北。
  function pane(g, x, y, z, w, h, face, trim, tone) {
    var f = face, t = trim || TRIM;
    g.box(x, y, z + f * 0.04, w, h, 0.07, tone || WARM);
    g.box(x, y + h / 2 + 0.045, z + f * 0.09, w + 0.26, 0.09, 0.19, t);
    g.box(x, y - h / 2 - 0.05, z + f * 0.09, w + 0.28, 0.10, 0.21, t);
    g.box(x - w / 2 - 0.05, y, z + f * 0.09, 0.09, h + 0.2, 0.19, t);
    g.box(x + w / 2 + 0.05, y, z + f * 0.09, 0.09, h + 0.2, 0.19, t);
    g.box(x, y, z + f * 0.10, 0.05, h, 0.10, t);
    g.box(x - w / 5.5, y, z + f * 0.10, 0.045, h, 0.09, t);
    g.box(x + w / 5.5, y, z + f * 0.10, 0.045, h, 0.09, t);
    g.box(x, y + h / 4.4, z + f * 0.10, w, 0.045, 0.09, t);
    g.box(x, y - h / 4.4, z + f * 0.10, w, 0.045, 0.09, t);
    g.box(x, y - h / 2 - 0.13, z + f * 0.17, w + 0.34, 0.05, 0.24, SNOW);
  }

  // 侧窗：沿 z 展开，dirX=+1 朝东（窗在 x=cx+w/2），-1 朝西。
  function paneX(g, x, y, z, w, h, dirX, trim, tone) {
    var d = dirX, t = trim || TRIM;
    g.box(x + d * 0.04, y, z, 0.07, h, w, tone || WARM);
    g.box(x + d * 0.09, y + h / 2 + 0.045, z, 0.19, 0.09, w + 0.26, t);
    g.box(x + d * 0.09, y - h / 2 - 0.05, z, 0.21, 0.10, w + 0.28, t);
    g.box(x + d * 0.09, y, z - w / 2 - 0.05, 0.19, h + 0.2, 0.09, t);
    g.box(x + d * 0.09, y, z + w / 2 + 0.05, 0.19, h + 0.2, 0.09, t);
    g.box(x + d * 0.10, y, z, 0.10, h, 0.05, t);
    g.box(x + d * 0.10, y + h / 4.4, z, 0.09, 0.045, w, t);
    g.box(x + d * 0.17, y - h / 2 - 0.13, z, 0.24, 0.05, w + 0.34, SNOW);
  }

  // 玄关：门板、暖光磨砂玻璃、把手、门灯、门檐与一步台阶。
  function entry(g, x, front, face, trim) {
    var f = face, t = trim || TRIM;
    g.box(x, 1.14, front + f * 0.05, 1.26, 2.28, 0.12, t);
    g.box(x, 1.12, front + f * 0.11, 1.0, 2.14, 0.07, WOOD_D);
    g.box(x - 0.24, 1.46, front + f * 0.15, 0.34, 0.7, 0.03, '+ffd9a0');
    g.box(x + 0.3, 1.02, front + f * 0.15, 0.10, 0.32, 0.05, '#d9b373');
    g.box(x, 2.02, front + f * 0.16, 0.82, 0.3, 0.04, WARM3);
    g.box(x, 2.42, front + f * 0.03, 1.42, 0.16, 0.09, t);
    g.box(x, 2.55, front + f * 0.58, 1.98, 0.13, 1.25, IRON);
    g.box(x, 2.62, front + f * 0.58, 2.03, 0.06, 1.3, SNOW);
    g.box(x + 0.82, 2.26, front + f * 0.25, 0.11, 0.16, 0.11, WARM3);
    g.ball(x + 0.82, 2.13, front + f * 0.25, 0.17, 0.1, 0.17, '+ffbf6d');
    g.box(x, 0.06, front + f * 0.5, 1.7, 0.12, 0.85, '#a9b7ca');
  }

  // 小人：沿 x 或 z 迈步，供人行道、店门口、店内和院落使用。
  function figure(g, x, y, z, o) {
    var s = o.s || 1, sw = o.sw || 0, ax = o.along || 'x';
    var dx = ax === 'x' ? sw * 0.1 : 0, dz = ax === 'z' ? sw * 0.1 : 0;
    var coat = o.coat || '#c86263', scarf = o.scarf || '#f0cf8a';
    g.box(x + dx, y + 0.19 * s, z - dz * 0.35, 0.13 * s, 0.38 * s, 0.15 * s, '#2c3550');
    g.box(x - dx, y + 0.19 * s, z + dz * 0.35, 0.13 * s, 0.38 * s, 0.15 * s, '#2c3550');
    g.box(x, y + 0.67 * s, z, 0.36 * s, 0.58 * s, 0.42 * s, coat);
    g.box(x + dx * 0.6, y + 0.68 * s, z - 0.25 * s, 0.11 * s, 0.44 * s, 0.08 * s, coat);
    g.box(x - dx * 0.6, y + 0.68 * s, z + 0.25 * s, 0.11 * s, 0.44 * s, 0.08 * s, coat);
    g.box(x, y + 0.975 * s, z, 0.30 * s, 0.08 * s, 0.45 * s, scarf);
    g.ball(x, y + 1.115 * s, z, 0.27 * s, 0.29 * s, 0.27 * s, o.skin || '#f0cfb4');
    for(const k of [-1,1])g.ball(x+k*.052*s,y+1.127*s,z+.125*s,.025,.037,.018,'#422e28')
    if (o.hat) {
      g.box(x, y + 1.255 * s, z, 0.32 * s, 0.07 * s, 0.32 * s, o.hat);
      g.box(x, y + 1.33 * s, z, 0.28 * s, 0.14 * s, 0.28 * s, o.hat);
      g.ball(x, y + 1.425 * s, z, 0.11 * s, 0.11 * s, 0.11 * s, SNOW);
    }
  }
  function umbrella(g, x, y, z, color, dir) {
    var dx = dir * 0.16;
    g.box(x + dx, y + 1.46, z, 0.035, 1.04, 0.035, '#2c3047');
    g.cone(x + dx, y + 1.99, z, 0.4, 0.24, color || '#b45564');
    g.cone(x + dx, y + 2.07, z, 0.36, 0.1, SNOW);
    g.ball(x + dx, y + 1.44, z, 0.05, 0.05, 0.05, IRON);
  }
  // 瓦顶：两端山墙三角 + 前后两坡；坡面留四条雪带，檐口露出瓦当。
  function roof(g, o, cx, cz, w, d, eave, gh, roofCol) {
    var a = Math.atan(gh / (d / 2)), ovz = 0.55, ovx = 0.48;
    var Lz = d / 2 + ovz, len = Lz / Math.cos(a);
    g.gable(cx, eave + gh / 2, cz, w, gh, d, o.wall);
    for (var s = -1; s <= 1; s += 2) {
      var zc = cz + s * Lz / 2, yc = eave + gh - Lz / 2 * Math.tan(a), tilt = s * a;
      g.box(cx, yc, zc, w + ovx * 2, 0.22, len, roofCol || SLATE, 0, tilt);
      var ez = cz + s * Lz, ey = eave - ovz * Math.tan(a);
      g.box(cx, ey + 0.02, ez, w + ovx * 2, 0.15, 0.17, TILE, 0, tilt);
      for (var i = 0; i < 10; i++) {
        var tx = cx - (w + ovx * 1.3) / 2 + (i + 0.5) * (w + ovx * 1.3) / 10;
        g.box(tx, ey + 0.12, ez - 0.02, 0.2, 0.12, 0.22, i % 2 ? '#5a6680' : '#4d5871', 0, tilt);
      }
      g.box(cx, ey + 0.03, ez + s * 0.1, w + ovx * 2, 0.07, 0.2, SNOW, 0, tilt);
      // 雪盖住瓦面，屋脊、收边和破雪的几道瓦棱露在外面。
      g.box(cx,yc+.129,zc,w+ovx*2-.085,.082,len-.09,o.snow||SNOW,0,tilt)
      for(let j=0;j<17;j++){
        const rx=cx+(j-8)*w/16
        g.box(rx,yc+.17,zc,.084,.053,len-.142,j%3?SNOW3:SNOW2,0,tilt)
      }
      if(o.dormer&&s===o.f){
        const dx=cx+w*.223,dz=cz+s*Lz*.63
        g.box(dx,eave+gh*.475,dz,3.9,1.593,2.17,o.wall)
        g.box(dx,eave+gh*.475+.799,dz,4.275,.153,2.65,SLATE)
        g.box(dx,eave+gh*.475+.907,dz,4.257,.121,2.64,SNOW)
        pane(g,dx,eave+gh*.475+.121,dz+s*1.085,2.46,.76,s,o.trim,o.glow)
      }
    }
    g.box(cx, eave + gh + 0.13, cz, w + ovx * 1.4, 0.2, 0.4, RIDGE);
    g.box(cx, eave + gh + 0.26, cz, w + ovx * 1.3, 0.08, 0.34, SNOW);
    for (var n = 0; n < 5; n++) {
      g.ball(cx + (n - 2) * w * 0.19, eave + gh + 0.27, cz, 0.34, 0.16, 0.4, SNOW);
    }
    // 山墙小通风口与檐口冰凌，压低轮廓、留出冬日细节。
    for (var gs = -1; gs <= 1; gs += 2) {
      g.box(cx + gs * (w / 2 + 0.03), eave + gh * 0.44, cz, 0.06, 0.5, 0.72, '#3a4356');
      g.box(cx + gs * (w / 2 + 0.06), eave + gh * 0.44, cz, 0.03, 0.4, 0.6, '#232b3b');
    }
    for (var c = 0; c < 6; c++) {
      var ix = cx - w * 0.42 + c * w * 0.84 / 5, ez2 = cz + o.f * Lz;
      g.box(ix, eave - 0.22 + (c % 3) * 0.03, ez2 - o.f * 0.05, 0.04, 0.26 + (c % 2) * 0.14, 0.04, '#dbe7f7');
    }
  }

  // 庭院：门前石板、矮墙绿篱、门柱门灯、花坛、雪堆、信箱；门前 1.5m 见方留空。
  function yard(g, o) {
    var cx = o.x, front = o.z, f = o.f, w = o.w, depth = o.yard || 2.35;
    var edge = front + f * depth, trim = o.trim || TRIM, i, s;
    // 庭院雪面，顶面低于石板与花坛。
    g.box(cx, 0.012, front + f * (depth * 0.52), w - 0.1, 0.024, depth - 0.3, '#c8d7ea');
    var n = Math.max(2, Math.round((depth - 0.35) / 0.62)), seg = (depth - 0.55) / n;
    for (i = 0; i < n; i++) {
      slab(g, cx, 0.06, front + f * (0.5 + (i + 0.5) * seg + 0.12), 1.2, 0.1, seg - 0.07, i % 2 ? PAVE : PAVE2);
    }
    for (s = -1; s <= 1; s += 2) {
      var run = (w - 1.9) / 2, bx = cx + s * (0.95 + run / 2);
      g.box(bx, 0.21, edge, run, 0.42, 0.18, '#8793a8');
      if (g.detail && typeof hedgeRun10 === 'function') {
        hedgeRun10(g, bx - run / 2 + 0.18, edge, bx + run / 2 - 0.18, edge, 0.4, 0.56, 0.36, cx * 2.3 + bx, { snowSide: -1 });
      } else {
        g.box(bx, 0.54, edge, run - 0.12, 0.46, 0.14, o.hedge || HEDGE);
        g.box(bx, 0.8, edge, run - 0.08, 0.06, 0.17, SNOW);
      }
      // 前院角封口：门前矮墙外端接到地块侧墙 x=cx±12.77，石墩把侧墙端头与院墙连成一体。
      var cxa = cx + s * 9.8, cxb = cx + s * 12.86, bcx = (cxa + cxb) / 2, bw = Math.abs(cxb - cxa);
      g.box(bcx, 0.21, edge, bw, 0.42, 0.2, '#8793a8');
      g.box(bcx, 0.44, edge, bw + 0.02, 0.05, 0.22, SNOW);
      for (var k2 = 0; k2 < 3; k2++) {
        var hx2 = cx + s * (10.45 + k2 * 0.88);
        g.ball(hx2, 0.62, edge, 0.74, 0.48, 0.38, o.hedge || HEDGE);
        g.ball(hx2, 0.85, edge, 0.62, 0.12, 0.32, SNOW);
      }
      g.box(cx + s * 12.77, 0.56, edge, 0.32, 1.12, 0.32, '#7d899e');
      g.box(cx + s * 12.77, 1.15, edge, 0.4, 0.08, 0.4, trim);
      g.box(cx + s * 12.77, 1.23, edge, 0.42, 0.07, 0.42, SNOW);
    }
    for (s = -1; s <= 1; s += 2) {
      g.box(cx + s * 1.05, 0.52, edge, 0.18, 1.04, 0.18, trim);
      g.box(cx + s * 1.05, 1.08, edge, 0.26, 0.07, 0.26, SNOW);
      g.box(cx + s * 1.05, 0.88, edge + f * 0.1, 0.1, 0.16, 0.06, WARM3);
    }
    // 花坛：木框 + 暖光小花 + 雪帽，位于门两侧、不进入 1.5m 净空。
    for (s = -1; s <= 1; s += 2) {
      var fx = cx + s * (w * 0.34), fz = front + f * (depth * 0.62);
      g.box(fx, 0.16, fz, 1.5, 0.3, 0.8, WOOD);
      g.box(fx, 0.33, fz, 1.44, 0.08, 0.74, '#4a3b46');
      g.box(fx, 0.38, fz, 1.46, 0.05, 0.76, SNOW);
      clump(g, fx - 0.32, 0.5, fz, 0.6, 0.34, 0.5, s > 0 ? GRASS2 : GRASS, 0.16);
      for (i = 0; i < 2; i++) {
        g.box(fx + 0.18 + i * 0.24, 0.46, fz + 0.1 - i * 0.2, 0.035, 0.28, 0.035, '#38685b');
        g.ball(fx + 0.18 + i * 0.24, 0.63, fz + 0.1 - i * 0.2, 0.12, 0.12, 0.12, i ? '+ffb970' : WARM);
      }
    }
    // 雪堆与屋面落雪，避开门口净空。
    g.ball(cx + w * 0.44, 0.1, front + f * 0.5, 1.0, 0.16, 0.86, SNOW);
    g.ball(cx - w * 0.44, 0.12, front + f * 0.75, 0.78, 0.2, 0.62, '#f4f9ff');
    if (o.mail) {
      var mx = cx + w * 0.43, mz = front + f * (depth - 0.45);
      g.box(mx, 0.72, mz, 0.09, 1.28, 0.09, WOOD);
      g.box(mx, 1.42, mz, 0.42, 0.34, 0.32, '#b65b5b');
      g.box(mx, 1.5, mz + f * 0.17, 0.22, 0.04, 0.03, '#342b3d');
      g.box(mx, 1.62, mz, 0.46, 0.06, 0.36, IRON);
      g.box(mx, 1.68, mz, 0.44, 0.06, 0.34, SNOW);
    }
    if (o.bike) {
      var sp = o.bikeSpot || [cx - w * 0.42, front + f * 1.5], bx2 = sp[0], bz = sp[1];
      g.ball(bx2, 0.06, bz, 1.3, 0.14, 1.7, SNOW);
      g.ball(bx2, 0.45, bz - 0.42, 0.09, 0.6, 0.6, '#202940');
      g.ball(bx2, 0.45, bz + 0.42, 0.09, 0.6, 0.6, '#202940');
      g.box(bx2, 0.68, bz, 0.055, 0.055, 0.72, '#3d6f87');
      g.box(bx2, 0.68, bz - 0.3, 0.05, 0.42, 0.05, '#3d6f87');
      g.box(bx2, 0.86, bz + 0.34, 0.4, 0.05, 0.05, '#2b3852');
      g.box(bx2, 0.95, bz + 0.5, 0.3, 0.22, 0.22, '#b58b59');
      g.box(bx2, 1.07, bz + 0.5, 0.3, 0.04, 0.22, SNOW);
    }
    if (o.lantern) {
      var lx = cx - w * 0.43, lz = front + f * (depth * 0.42);
      g.box(lx, 0.14, lz, 0.64, 0.28, 0.64, '#77849a');
      g.box(lx, 0.5, lz, 0.22, 0.44, 0.22, '#8b98ab');
      g.box(lx, 0.81, lz, 0.52, 0.16, 0.52, '#6d7a90');
      g.box(lx, 1.0, lz, 0.32, 0.24, 0.32, '+ffd489');
      g.box(lx, 1.19, lz, 0.56, 0.09, 0.56, IRON);
      g.box(lx, 1.26, lz, 0.5, 0.08, 0.5, SNOW);
      g.ball(lx, 1.34, lz, 0.14, 0.14, 0.14, SNOW);
    }
    // 门口独立小灯，暖光不落在门前 1.5m 见方正中。
    g.box(cx + 1.55, 0.62, front + f * 1.9, 0.1, 1.24, 0.1, IRON);
    g.box(cx + 1.55, 1.3, front + f * 1.9, 0.24, 0.26, 0.24, WARM3);
    g.box(cx + 1.55, 1.46, front + f * 1.9, 0.3, 0.06, 0.3, SNOW);
  }
  // 二层小住宅：错落的阳台、窗格、瓦顶、晾衣与少量灯饰，各家只差一两处。
  function house(g, o) {
    var cx = o.x, w = o.w, d = o.d, f = o.f, front = o.z;
    var cz = front - f * d / 2, eave = o.eave || 5.5, gh = o.pitch || 1.78;
    var wall = o.wall, trim = o.trim || TRIM, glow = o.glow || WARM, i, s;
    var w1 = o.wall1 || '#82624f';
    g.box(cx, 0.17, cz, w + 0.5, 0.34, d + 0.5, '#8b97aa');
    g.box(cx, 0.18, cz, w + 0.18, 0.36, d + 0.18, '#67728a');
    g.box(cx, 1.68, cz, w, 2.64, d, w1);
    g.box(cx, (3.0 + eave) / 2, cz, w, eave - 3.0, d, wall);
    g.box(cx, 3.0, cz, w + 0.16, 0.15, d + 0.16, trim);
    for (s = -1; s <= 1; s += 2) {
      for (i = -1; i <= 1; i += 2) {
        g.box(cx + s * (w / 2 - 0.09), (eave + 0.36) / 2, cz + i * (d / 2 - 0.09), 0.18, eave - 0.36, 0.18, trim);
      }
      g.box(cx + s * (w / 2 - 0.1), eave * 0.5, front + f * 0.02, 0.12, eave, 0.1, trim);
    }
    g.box(cx, eave - 0.1, cz, w + 0.26, 0.2, d + 0.26, trim);
    // 一层木板墙裙的横向压条，只在窗下与窗上，不横穿窗格。
    for (i = 0; i < 4; i++) {
      g.box(cx, [0.62, 0.86, 2.56, 2.76][i], front + f * 0.05, w - 0.24, 0.05, 0.05, '#5d4038');
    }
    for (i = -1; i <= 1; i += 2) {
      g.box(cx + i * w * 0.47, 4.28, front + f * 0.05, 0.07, 2.3, 0.05, trim);
    }
    // 一层：门居中，两侧窗。
    var wy = 1.68, ww = 3.65, wh = 1.3;
    pane(g, cx - w * 0.31, wy, front, ww, wh, f, trim, glow);
    pane(g, cx + w * 0.31, wy, front, ww, wh, f, trim, glow);
    entry(g, cx, front, f, trim);
    // 二层：三开间；有阳台的一间改为落地玻璃门。
    var up = [-0.31, 0, 0.31], side = o.balcony || '';
    for (i = 0; i < 3; i++) {
      var ux = cx + up[i] * w;
      if ((side === 'L' && i === 0) || (side === 'C' && i === 1) || (side === 'R' && i === 2)) {
        g.box(ux, 3.98, front + f * 0.04, 1.9, 2.0, 0.07, glow);
        g.box(ux - 0.95, 3.98, front + f * 0.09, 0.09, 2.1, 0.18, trim);
        g.box(ux + 0.95, 3.98, front + f * 0.09, 0.09, 2.1, 0.18, trim);
        g.box(ux, 4.99, front + f * 0.09, 2.0, 0.09, 0.18, trim);
        g.box(ux, 2.98, front + f * 0.09, 2.0, 0.11, 0.2, trim);
        g.box(ux, 3.98, front + f * 0.1, 0.045, 2.0, 0.1, trim);
      } else {
        pane(g, ux, 4.14, front, 3.01, 1.22, f, trim, glow);
      }
    }
    // 侧窗：朝主屋或朝街的一侧各一上一下。
    if (o.side) {
      var sx = o.side === 'E' ? cx + w / 2 : cx - w / 2, dir = o.side === 'E' ? 1 : -1;
      paneX(g, sx, 4.12, cz - f * 0.4, 1.3, 1.15, dir, trim, glow);
      paneX(g, sx, 1.72, cz + f * 0.5, 1.2, 1.1, dir, trim, glow);
    }
    // 阳台：地板、栏杆、晾衣杆与衣物。
    if (side) {
      var bx = side === 'L' ? cx - w * 0.31 : side === 'R' ? cx + w * 0.31 : cx;
      var bw = side === 'C' ? 3.5 : 3.2, bz = front + f * 0.62;
      g.box(bx, 3.06, bz, bw, 0.14, 1.24, '#5b4a48');
      g.box(bx, 3.16, bz, bw - 0.06, 0.05, 1.16, SNOW);
      g.box(bx, 3.58, bz + f * 0.6, bw, 0.06, 0.08, trim);
      g.box(bx, 4.08, bz + f * 0.6, bw, 0.08, 0.1, trim);
      for (i = 0; i < 9; i++) {
        g.box(bx - bw / 2 + 0.1 + i * (bw - 0.2) / 8, 3.59, bz + f * 0.6, 0.05, 1.0, 0.05, trim);
      }
      for (s = -1; s <= 1; s += 2) {
        g.box(bx + s * bw / 2, 3.58, bz, 0.07, 1.0, 1.2, trim);
        g.box(bx + s * bw / 2, 4.1, bz, 0.09, 0.06, 1.24, trim);
      }
      g.box(bx, 4.12, bz + f * 0.35, bw - 0.3, 0.05, 0.05, '#c9cdd8');
      for (i = -1; i <= 1; i += 2) {
        g.ball(bx + i * (bw / 2 - 0.12), 4.12, bz + f * 0.62, 0.24, 0.12, 0.18, SNOW);
      }
      if (o.laundry) {
        for (i = 0; i < 3; i++) {
          g.box(bx - 0.8 + i * 0.78, 3.78, bz + f * 0.35, 0.5, 0.62, 0.035, [o.laundry, '#e7e0d4', '#c97b6f'][i]);
          g.box(bx - 0.8 + i * 0.78, 4.11, bz + f * 0.35, 0.52, 0.04, 0.05, '#8d94a6');
        }
      }
    }
    // 檐下灯饰、空调外机和落水管。
    if (o.lights) {
      for (i = 0; i < 7; i++) {
        g.box(cx - w * 0.4 + i * w * 0.8 / 6, eave - 0.34, front + f * 0.2, 0.09, 0.1, 0.09, i % 2 ? '+ffe0a0' : '+ffb872');
      }
    }
    if (o.ac) {
      var acz = cz - f * 0.5;
      g.box(cx + w / 2 + 0.3, 0.42, acz, 0.55, 0.62, 0.9, '#b9c2cc');
      g.box(cx + w / 2 + 0.3, 0.76, acz, 0.6, 0.06, 0.95, SNOW);
      g.ball(cx + w / 2 + 0.59, 0.42, acz, 0.05, 0.38, 0.38, '#7e8aa0');
      g.box(cx + w / 2 + 0.3, 0.07, acz, 0.66, 0.14, 1.0, '#8f9aab');
    }
    for (s = -1; s <= 1; s += 2) {
      g.box(cx + s * (w / 2 - 0.12), 2.6, front + f * 0.12, 0.09, 5.05, 0.09, '#5a6070');
    }
    if (o.chimney) {
      var chX = cx - w * 0.26, chTop = eave + gh + 0.72;
      g.box(chX, (eave + gh - 0.2 + chTop) / 2, cz, 0.56, chTop - (eave + gh - 0.2), 0.62, '#6f4a44');
      g.box(chX, chTop + 0.06, cz, 0.72, 0.12, 0.78, '#3a3f52');
      g.box(chX, chTop + 0.15, cz, 0.66, 0.06, 0.72, SNOW);
      g.box(chX, chTop + 0.28, cz, 0.3, 0.16, 0.32, '#2b2f3c');
    }
    roof(g, o, cx, cz, w, d, eave, gh, o.roof);
    yard(g, o);garden(g,o);
  }
  // 雪灯便利店：一层平顶、整面亮窗、自动门外景；只做外观与可见店内，不做店内走动。
  function store(g) {
    var cx = 6, front = -18, cz = -21.5, i, j, s;
    // 门前铺装比人行道略高，四周散雪不挡门。
    g.box(cx, 0.02, -16.76, 11.96, 0.04, 2.3, '#98a6ba');
    g.box(cx, 0.05, -18.4, 12.2, 0.1, 0.9, '#a7b4c7');
    // 地台、室内地板与外壳：后墙、两侧、角柱与门楣。
    g.box(cx, 0.09, -21.52, 12.34, 0.18, 7.24, '#6f7a8c');
    g.box(cx, 0.05, -21.6, 11.7, 0.1, 6.6, '#9c9182');
    g.box(cx, 1.85, -24.85, 12, 3.5, 0.3, '#efe5d2');
    g.box(0.15, 1.85, cz, 0.3, 3.5, 6.9, '#e3dac8');
    g.box(11.85, 1.85, cz, 0.3, 3.5, 6.9, '#e3dac8');
    g.box(0.48, 1.85, front, 0.66, 3.5, 0.32, '#d5dbde');
    g.box(11.52, 1.85, front, 0.66, 3.5, 0.32, '#d5dbde');
    g.box(cx, 3.38, front + 0.02, 12, 0.96, 0.3, '#d9dee1');
    g.box(cx, 2.92, front + 0.06, 11.9, 0.1, 0.2, '#8d99aa');
    // 门面竖框与亮窗下槛。
    for (i = 0; i < 4; i++) {
      g.box([1.02, 4.52, 7.48, 10.98][i], 1.5, front + 0.08, 0.14, 2.7, 0.18, '#3a4452');
    }
    g.box(cx, 0.16, front + 0.06, 11.4, 0.2, 0.22, '#6d7788');
    // 店内吊顶与三排冷白灯带。
    g.box(cx, 3.24, -21.45, 11.5, 0.12, 6.6, '#ece2cf');
    for (i = 0; i < 3; i++) {
      g.box(2.4 + i * 3.6, 3.15, -21.3, 2.6, 0.06, 0.5, '+fff1cf');
      g.box(2.4 + i * 3.6, 3.2, -20.0, 2.4, 0.05, 0.35, '+ffe9bd');
    }
    // 后墙冷柜：柜体、五扇灯箱门、三层饮料。
    g.box(cx, 1.22, -24.28, 10.4, 2.44, 0.7, '#2b3446');
    g.box(cx, 2.5, -24.2, 10.5, 0.16, 0.8, '#3d475c');
    for (i = 0; i < 5; i++) {
      var fx = 1.4 + i * 2.05;
      g.box(fx, 1.3, -23.9, 1.9, 2.1, 0.06, '+e8f2fc');
      g.box(fx, 1.3, -23.86, 0.06, 2.2, 0.08, '#2b3446');
      g.box(fx, 2.32, -23.86, 1.96, 0.08, 0.09, '#2b3446');
      g.box(fx, 0.3, -23.86, 1.96, 0.1, 0.1, '#2b3446');
      for (j = 0; j < 3; j++) {
        g.box(fx, 0.72 + j * 0.6, -23.82, 1.5, 0.26, 0.08, ['#d56a5c', '#e8c15c', '#6fa4b8', '#8d7fc0', '#7ba88d'][(i + j) % 5]);
      }
    }
    // 两列中央货架，留出正对自动门的中通道；右列收窄给收银台让位。
    var gonds = [[2.9, 3.4], [7.85, 2.5]];
    for (i = 0; i < 2; i++) {
      var bx = gonds[i][0], gw = gonds[i][1], cols = gw > 3 ? 7 : 5;
      g.box(bx, 0.14, -19.8, gw, 0.28, 1.36, '#6c7484');
      for (j = 0; j < 3; j++) {
        g.box(bx, 0.5 + j * 0.38, -19.8, gw, 0.06, 1.36, '#8d94a4');
        g.box(bx, 0.52 + j * 0.38, -19.8, gw - 0.08, 0.05, 1.28, '#d9d5cc');
      }
      for (j = -1; j <= 1; j += 2) {
        g.box(bx + j * (gw / 2 - 0.04), 0.7, -19.8, 0.08, 1.3, 1.38, '#59637a');
      }
      for (j = 0; j < cols * 3; j++) {
        var px = bx - gw * 0.42 + ((j % cols) + 0.5) * (gw * 0.84 / cols);
        var py = 0.51 + Math.floor(j / cols) * 0.38;
        g.box(px, py + 0.17, -19.8 + (j % 3 - 1) * 0.34, 0.3, 0.34, 0.32,
          ['#cf6a5a', '#e5b952', '#6699b4', '#8b7fbe', '#7fa78b', '#d98a5a', '#b86677'][(j + i) % 7]);
      }
    }
    // 收银台：台面、收银机、热饮保温柜、三种罐装热饮。
    g.box(10.6, 0.55, -18.66, 1.5, 1.0, 0.72, '#ded6c6');
    g.box(10.6, 1.09, -18.66, 1.6, 0.1, 0.82, '#8a6a52');
    g.box(10.15, 1.3, -18.7, 0.46, 0.32, 0.4, '#3a4452');
    g.box(10.15, 1.42, -18.49, 0.34, 0.18, 0.03, '+bfe3e8');
    g.box(10.98, 1.28, -18.68, 0.62, 0.3, 0.5, '#6b7485');
    g.box(10.98, 1.44, -18.68, 0.66, 0.06, 0.54, '#c8d0da');
    for (i = 0; i < 3; i++) {
      g.ball(10.82 + (i % 2) * 0.24, 1.52, -18.8 + (i > 1 ? 0.22 : 0), 0.13, 0.24, 0.13,
        ['#7a4a34', '#f1e7d8', '#e8863c'][i]);
      g.box(10.82 + (i % 2) * 0.24, 1.52, -18.8 + (i > 1 ? 0.22 : 0), 0.135, 0.06, 0.135, ['#c98a5e', '#7fa8c9', '#f6c14f'][i]);
    }
    // 临窗热饮小架，方便镜头贴近看三罐。
    g.box(2.0, 0.7, -18.62, 0.9, 1.4, 0.42, '#7a6a5e');
    g.box(2.0, 1.42, -18.62, 0.98, 0.06, 0.5, '#c9b79a');
    for (i = 0; i < 3; i++) {
      g.ball(1.72 + i * 0.28, 1.3, -18.58, 0.11, 0.22, 0.11, ['#7a4a34', '#f1e7d8', '#e8863c'][i]);
      g.box(1.72 + i * 0.28, 1.3, -18.58, 0.115, 0.05, 0.115, ['#c98a5e', '#7fa8c9', '#f6c14f'][i]);
    }
    // 自动门：两侧滑开的门扇、门楣传感器、门槛与地垫。
    g.box(cx, 2.52, front + 0.2, 2.9, 0.14, 0.22, '#3a4452');
    g.box(cx, 2.62, front + 0.31, 1.2, 0.07, 0.1, '#2c3444');
    g.ball(cx, 2.58, front + 0.38, 0.06, 0.06, 0.04, '+7fe0b0');
    for (s = -1; s <= 1; s += 2) {
      g.box(cx + s * 1.28, 1.3, front + 0.25, 0.62, 2.4, 0.08, '+f0d3a2');
      g.box(cx + s * 1.28, 1.3, front + 0.3, 0.06, 2.44, 0.1, '#3a4452');
      g.box(cx + s * 0.99, 1.3, front + 0.3, 0.06, 2.44, 0.1, '#3a4452');
      g.box(cx + s * 1.13, 2.5, front + 0.3, 0.4, 0.06, 0.1, '#3a4452');
    }
    g.box(cx, 0.03, -17.58, 2.3, 0.05, 0.92, '#33405a');
    // 招牌：用户预留的深青底板，不写字；背后只加托板，不覆盖板面。
    g.box(cx, 3.25, -17.72, 8.4, 0.9, 0.3, '#1b3d44');
    g.box(cx, 3.25, -17.45, 8, 0.74, 0.16, '#24555f');
    // 平顶、女儿墙、檐口散雪。
    g.box(cx, 3.96, -21.5, 12.9, 0.2, 7.5, '#4c566a');
    g.box(cx, 4.09, -21.5, 12.7, 0.06, 7.3, SNOW);
    g.box(cx, 4.02, -17.86, 12.9, 0.14, 0.22, '#5b6679');
    g.box(cx, 4.12, -17.86, 12.6, 0.07, 0.2, SNOW);
    // 檐下两盏外照灯与地面光斑。
    for (s = -1; s <= 1; s += 2) {
      g.box(cx + s * 3.1, 2.98, front + 0.18, 0.26, 0.12, 0.16, WARM3);
      g.ball(cx + s * 3.1, 0.02, -16.4, 2.0, 0.02, 1.2, '+a8845a');
      g.ball(cx + s * 3.1, 0.02, -17.2, 1.1, 0.02, 0.7, '+bd9560');
    }
    // 门外细节：雪堆、周转筐、店前矮雪沿。
    g.ball(0.3, 0.11, -16.2, 1.1, 0.22, 0.9, SNOW);
    g.ball(11.83, 0.11, -16.3, 1.0, 0.2, 0.85, SNOW);
    g.box(11.1, 0.3, -17.0, 0.7, 0.3, 0.5, '#5a8f8a');
    g.box(11.1, 0.56, -17.0, 0.62, 0.24, 0.44, '#6fa7a0');
    g.box(11.1, 0.7, -17.0, 0.64, 0.04, 0.46, SNOW);
    g.box(cx, 0.06, -15.74, 12.6, 0.1, 0.24, SNOW2);
    // 店员与店内一位顾客，固定姿势，动态顾客另行绘制。
    figure(g, 10.2, 0.1, -19.62, { coat: '#4b6d8b', scarf: '#e8dcc4', hat: '#33405a', s: 1 });
    figure(g, 2.75, 0.1, -18.86, { coat: '#a85c5c', scarf: '#f0cf8a', hat: '#d9dfe9', s: 1 });
    // 店员帽檐与围裙，外加柜台上的热饮提示光。
    g.box(10.2, 1.42, -19.62, 0.3, 0.05, 0.32, '#33405a');
    g.box(10.2, 0.82, -19.5, 0.34, 0.36, 0.06, '#e9e2d2');
  }
  // 店面面向北，门心在 (6,29)，内部坐标的门心为 (6,-18)。
  function shopFrame(g){
    const local={}
    for(const shape of ['box','ball','soft']){
      local[shape]=(x,y,z,w,h,d,col,a=0,r=0)=>g[shape](12-x,y,11-z,w,h,d,col,a+Math.PI,r)
    }
    return local
  }

  // 铁路 z=-4 两侧山体隧洞及高架引桥占位，院内树木与后排绿篱避让这些范围。
  // 邻里庭院.js 西洞木格护坡的最西缘，东巷和 F 宅后院都在这条线以西。
  const WEST_SLOPE_X=53.15
  function clearOfRailWorks(x, z, pad) {
    var r = pad || 0;
    if (x + r > WEST_SLOPE_X && x - r < 71 && z + r > -13.6 && z - r < -2.2) return false;
    if (x + r > 103.4 && x - r < 137.4 && z + r > -14.2 && z - r < 5.4) return false;
    if (x + r > 63.5 && x - r < 105.5 && z + r > -6.8 && z - r < -1.2) return false;
    return true;
  }

  function garden(g,o) {
    const {x,z,f,w,d}=o,back=z-f*d,end=back-f*9
    const deck=back-f*1.08
    slab(g,x,.002,z-f*8,25.98,.128,29.99,'#a5b8cc')
    slab(g,x,.04,back-f*4.55,24.6,.075,8.72,'#79988d')
    for(const k of [-1,1]){
      g.box(x+k*12.77,.43,z-f*8,.26,.86,29.8,'#596579')
      g.box(x+k*12.77,.89,z-f*8,.3,.074,29.8,SNOW)
      if(g.detail&&typeof hedgeRun10==='function'){
        hedgeRun10(g,x+k*11.45-1.38,z+6.91*f,x+k*11.45+1.38,z+6.91*f,.02,.82,.46,x+k*13.1+z,{snowSide:-f})
      }else{
        g.box(x+k*11.45,.458,z+6.91*f,2.94,.92,.23,HEDGE)
        g.box(x+k*11.45,.95,z+6.91*f,2.94,.091,.26,SNOW)
      }
      pane(g,x+k*6,1.79,back,3.18,1.63,-f,o.trim,o.glow)
      pane(g,x+k*5.7,4.33,back,2.92,1.32,-f,o.trim,k<0?o.glow:'#577387')
      paneX(g,x+k*10,4.21,z-f*3,2.29,1.37,k,o.trim,o.glow)
      paneX(g,x+k*10,1.75,z-f*10,2.12,1.4,k,o.trim,'#728a9a')
      for(const j of [0,1]){
        const tx=x+k*(9.23+j*.98),tz=back-f*(5.74-j*3.62)
        if(!clearOfRailWorks(tx,tz,2.3))continue
        const h=2.79+.76*Math.sin(x+k+j)
        if(g.detail && typeof yardTree10==='function'){
          yardTree10(g,tx,tz,h*1.54,j)
          continue
        }
        g.box(tx,h*.31,tz,.317,h*.62,.317,WOOD)
        for(let a=0;a<3;a++)clump(g,tx,h*(.56+.3*a),tz,3.04-a*.64,h*.575,2.93-a*.65,HEDGE,.31)
      }
    }
    pane(g,x,1.57,back,4.3,2.19,-f,o.trim,o.glow)
    pane(g,x,4.31,back,2.3,1.37,-f,o.trim,'#526576')
    for(let j=0;j<10;j++)slab(g,x,.32,back-f*(.22+j*.205),7.75,.315,.195,j%2?WOOD:WOOD_D)
    slab(g,x,.16,deck-f*1.35,2.54,.16,.61,WOOD)
    for(let j=0;j<7;j++){
      const sx=x+Math.sin(j+x)*.51,sz=back-f*(3.08+j*.732)
      if(clearOfRailWorks(sx,sz,.65))g.ball(sx,.081,sz,1.17,.13,.693,PAVE)
    }
    const hzBack=end+f*.64
    let hx0=x-11.45,hx1=x+11.45
    if(!clearOfRailWorks((hx0+hx1)/2,hzBack,.4)){
      if(hx0<WEST_SLOPE_X)hx1=Math.min(hx1,WEST_SLOPE_X-.6)
    }
    if(g.detail&&typeof hedgeRun10==='function'){
      // 沿原地界连成一片灌丛；山脚的段落收在山体外侧，不埋进隧洞山体。
      if(hx1-hx0>.4)hedgeRun10(g,hx0,hzBack,hx1,hzBack,.04,1.12,.96,x*3.7+z,{snowSide:-f})
    }else{
      for(let j=0;j<14;j++){
        const cx2=x-11.66+j*1.789
        if(clearOfRailWorks(cx2,hzBack,1.0))clump(g,cx2,.67,hzBack,2.03,1.52,1.22,j%2?GRASS:HEDGE,.24)
      }
    }
    // 后院左右角封口：石基压边接到侧墙（x=cx±12.77），角柱与后排灌丛端头咬合成闭合院角。
    for(const k of [-1,1]){
      const bxC=x+k*12.0,bw2=1.72,bz2=end+f*.64
      g.box(bxC,.32,bz2,bw2,.64,.28,'#6d7c8f')
      g.box(bxC,.67,bz2,bw2+.04,.07,.32,SNOW)
      for(const u of [11.55,12.25]){
        const mx=x+k*u
        g.ball(mx,.84,bz2,.72,.5,.62,GRASS)
        g.ball(mx,1.07,bz2,.6,.13,.52,SNOW)
      }
      g.box(x+k*12.77,.58,bz2,.32,1.16,.32,'#5c6b7e')
      g.box(x+k*12.77,1.19,bz2,.4,.07,.4,SNOW)
    }
    // 每家不同的庭院角落。
    const k=o.ac?-1:1,tx=x+k*5.7,tz=back-f*4.8
    if(typeof placeAsset==='function' && g.detail){
      const face=f>0?Math.PI:0
      const plot=x-k*5.8
      if(clearOfRailWorks(plot,back-f*5,2.55)){
        placeAsset(g,'wood',plot,.08,back-f*6.87,{yaw:face})
        placeAsset(g,'border',plot,.08,back-f*2.28,{yaw:face})
        placeAsset(g,'bicycle',plot+k*1.15,.08,back-f*4.52,{yaw:face+.33})
        placeAsset(g,'hedge',plot-k*2.08,.08,back-f*4.47,{w:3.4,yaw:Math.PI/2})
        for(let j=0;j<5;j++)g.ball(x-k*(1.6+j*.76),.107,back-f*(5+.47*Math.sin(j)),.88,.117,.65,PAVE)
      }
    }
    if(o.laundry){
      for(const side of [-1,1])g.box(tx+side*1.54,1,tz,.09,2,.1,IRON)
      g.box(tx,1.92,tz,3.51,.089,.086,IRON)
      for(let j=0;j<4;j++)g.box(tx-1.06+j*.7,1.43,tz,.58,.95,.068,[SNOW,o.laundry,WARM2,GRASS][j])
    }else{
      for(const side of [-1,1])g.box(tx+side*1.22,.29,tz,.17,.54,.85,WOOD_D)
      g.box(tx,.61,tz,3,.19,.91,WOOD)
      g.box(tx,1.01,tz-f*.427,3,.68,.121,WOOD)
    }
    clump(g,x-k*7.53,.91,z+3.66*f,2.44,2.22,2.23,GRASS,.31)
    clump(g,x-k*6.13,.56,z+3.96*f,1.55,1.35,1.38,GRASS2,.27)
  }
  // 墙头小猫：雪夜里的一点活气，放在矮墙顶，不挡门。
  function cat(g, x, y, z) {
    g.ball(x, y + 0.13, z, 0.42, 0.26, 0.24, '#4a4550');
    g.ball(x + 0.22, y + 0.28, z, 0.24, 0.22, 0.2, '#4a4550');
    g.box(x + 0.22, y + 0.36, z - 0.07, 0.06, 0.1, 0.02, '#4a4550');
    g.box(x + 0.22, y + 0.36, z + 0.07, 0.06, 0.1, 0.02, '#4a4550');
    g.box(x - 0.3, y + 0.2, z, 0.34, 0.05, 0.05, '#4a4550');
    g.ball(x + 0.29, y + 0.28, z + 0.09, 0.035, 0.03, 0.02, '+dfe9a8');
    g.ball(x + 0.29, y + 0.28, z - 0.09, 0.035, 0.03, 0.02, '+dfe9a8');
  }

  var H = {
    A: { x: -3, z: -32, f: -1, w: 20, d: 14, yard: 7, eave: 6.28, wall: '#e5d5ba', wall1: '#82624f', trim: '#463238',
      roof: '#303b55', pitch: 2.36, dormer:true, glow: WARM, balcony: 'L', laundry: '#c96f6f', lights: true, mail: true, side: 'E',
      chimney: true },
    B: { x: 23, z: -32, f: -1, w: 20, d: 14, yard: 7, eave: 6.28, wall: '#d2d6d8', wall1: '#6d5a4d', trim: '#3e3236',
      roof: '#2c354e', pitch: 2.87, snow:"#b8d1e7", glow: WARM2, balcony: 'R', lights: false, ac: true, bike: true, side: 'W' },
    C: { x: -13, z: 33.6, f: -1, w: 20, d: 14, yard: 7, eave: 6.28, wall: '#e3d1b5', wall1: '#8a6a54', trim: '#4a3536',
      roof: '#333e59', pitch: 2.65, dormer:true, glow: WARM, balcony: 'C', lights: true, mail: true, side: 'E' },
    D: { x: 25, z: 33.6, f: -1, w: 20, d: 14, yard: 7, eave: 6.28, wall: '#dbc8ae', wall1: '#7c5f4c', trim: '#443135',
      roof: '#2f3953', pitch: 2.14, snow:"#d1d4e4", glow: WARM3, balcony: 'L', laundry: '#cf8778', ac: true, mail: true, side: 'W' },
    E: { x: -16, z: 14, f: 1, w: 20, d: 14, yard: 7, eave: 6.28, wall: '#d7cbba', wall1: '#816858', trim: '#453438',
      roof: '#2c3850', pitch: 2.51, dormer:true, snow:"#cdd4eb", glow: WARM2, balcony: 'R', laundry: '#b98a6a', lights: true, mail: true, side: 'E',
      lantern: true },
    F: { x: 36, z: 14, f: 1, w: 20, d: 14, yard: 7, eave: 6.28, wall: '#cfd3d6', wall1: '#6b584c', trim: '#3d3237',
      roof: '#2a344c', pitch: 2.13, glow: WARM, balcony: 'C', laundry: '#9a8fb8', lights: true, ac: true, side: 'W',
      lantern: true, chimney: true }
  };
  function buildNeighbors(g, part) {
    part = String(part || 'N').toUpperCase();
    if (part === 'N') {
      house(g,H.A);house(g,H.B)
    } else if(part==='S'){
      house(g,H.C);house(g,H.D)
      store(shopFrame(g))
      slab(g,6,0,46.4,12,.142,20.42,'#778c9f')
      for(let i=0;i<14;i++){
        const x=2+(i%3)*4+Math.sin(i)*.325,z=38.212+Math.floor(i/3)*4
        const h=5.17+1.772*Math.sin(i*4.23)
        for(let j=0;j<3;j++){
          const r=1.85-j*.352
          g.cone(x,h*(.32+.239*j),z,r,h*.552,HEDGE)
          g.cone(x,h*(.377+.239*j),z,r*.824,h*.478,SNOW3)
        }
      }
      // 巷边的红色自动售货机
      g.soft(.82,1.027,27.671,1.331,2.041,.884,'#b43635')
      g.box(.82,1.513,27.222,1.168,.894,.04,'+fbd8a8')
      g.soft(.82,2.064,27.671,1.368,.096,.917,SNOW)
      for(let i=0;i<12;i++){
        const x=.347+.19*(i%6),y=1.75-.407*Math.floor(i/6)
        g.soft(x,y,27.171,.129,.227,.128,['#de6450','#65b5b0','#faab40','#ad7154'][i%4])
        g.ball(x,y-.164,27.181,.093,.041,.054,'+8ad8f4')
      }
      g.box(.82,.421,27.211,.92,.238,.093,IRON)
      g.box(.493,.858,27.216,.312,.169,.072,'#28233d')
      cat(g,21,.83,26.6)
    } else if(part==='W'){
      house(g,H.E);cat(g,-11,.83,21)
    } else if(part==='E'){
      house(g,H.F)
    }
  }

  function shade(g, x, y, z, t, phase) {
    var dx = 0.42 * Math.sin(t * 0.43 + phase);
    g.box(x + dx, y - 0.02, z, 0.3, 0.6, 0.02, '#3b2c33');
    g.ball(x + dx, y + 0.44, z, 0.27, 0.28, 0.05, '#3b2c33');
    g.box(x + dx + 0.21, y - 0.06, z, 0.1, 0.34, 0.02, '#3b2c33');
  }

  function neighborsAt(g, part, t) {
    t = (typeof t === 'number' && isFinite(t)) ? t : 0;
    part = String(part || 'N').toUpperCase();
    if(part==='S'){
      shade(g,-19.2,4.14,33.49,t,.7)
      g=shopFrame(g)
      // 店门口等热饮的顾客，脚边一只购物袋。
      var bob = 0.01 * Math.sin(t * 1.7);
      figure(g, 8.5, bob, -16.85, { coat: '#8a6aa6', scarf: '#f3d6a0', hat: '#df8a70', s: 1 });
      g.box(9.02, 0.33 + bob, -16.9, 0.28, 0.32, 0.16, '#b58b59');
      g.box(9.02, 0.5 + bob, -16.9, 0.3, 0.04, 0.18, '#d8b98a');
      // 店内中通道里慢慢挑东西的顾客。
      var az = -20.9 + 1.55 * Math.sin(t * 0.32);
      figure(g, 5.55, 0.1, az, { coat: '#cf7d5e', scarf: '#6b7f9e', hat: '#e7dcc8', s: 1,
        sw: Math.sin(t * 2.1) * 0.8, along: 'z' });
    } else if(part==='N'){
      shade(g,3,1.79,-17.883,t,1.31)
    } else if (part === 'W') {
      var pz = 17.3 + 2.1 * Math.sin(t * 0.36);
      figure(g, -16, 0, pz, { coat: '#5d6f9e', scarf: '#e8cfa0', hat: '#c96f6f', s: 1,
        sw: Math.sin(t * 1.9) * 0.85, along: 'z' });
      g.box(-15.43, 0.36, pz - 0.15, 0.24, 0.26, 0.14, '#b58b59');
      shade(g, -22.2, 4.14, 14.085, t, 1.9);
    } else if (part === 'E') {
      var qz = 17.1 + 2.3 * Math.sin(t * 0.31);
      figure(g, 36, 0, qz, { coat: '#a8695c', scarf: '#efe0c4', hat: '#4f7c70', s: 1,
        sw: Math.sin(t * 2.0) * 0.85, along: 'z' });
      shade(g, 29.8, 4.14, 14.085, t, 2.6);
    }
  }
  root.buildNeighbors = buildNeighbors;
  root.neighborsAt = neighborsAt;
})(typeof globalThis !== 'undefined' ? globalThis : this);
