// 进门镜头使用本地米制坐标（各房 x∈[0,12]、z∈[0,7.4]，门心 x=1.32、楼梯口与大排档左半家具坐标不变）。
// 6..17 商店街，18..23 北口，24..28 南街，29 大排档楼上。
// 每房固定产出 Shops/Room{id}/Clerk 与 .../Work 两个节点；二者网格用房间绝对坐标，主会话衔接上下/左右位移。
const ROOM10_CX=9.58,ROOM10_CZ=1.02,ROOM10_WX=9.58,ROOM10_WZ=1.63,ROOM10_YF=.055
const ROOM10_DEF=[
  [6,'flower',2,'#f3e8d2','#3d6b52','kerchief','#7c4d38'],
  [7,'tea',0,'#1e5b52','#d6b26a','hachimaki','#f4ead2'],
  [8,'wagashi',4,'#f2c9d2','#9b425b','kerchief','#b95f72'],
  [9,'goods',9,'#5e6b38','#e5c58b','cap','#5e6b38'],
  [10,'bakery',0,'#efe2c8','#7a4b2c','chef','#f8f4ec'],
  [11,'coffee',7,'#5a3b2e','#d9b57c','cap','#4b3328'],
  [12,'fish',1,'#234f68','#d9eef2','hachimaki','#2b5f7e'],
  [13,'meat',3,'r#9b3532','#3b2a2a','cap','#f2eee6'],
  [14,'tofu',6,'#314b6e','#e9e2cf','hachimaki','#f5f0e4'],
  [15,'dry',9,'#9b7952','#4f3524','kerchief','#b58d5c'],
  [16,'veg',11,'#46773d','#e6cf8b','kerchief','#5d8748'],
  [17,'fruit',10,'#c4512d','#f6d48b','cap','#d9822b'],
  [18,'chestnut',0,'#4a352c','#d8a656','hachimaki','#d94b35'],
  [19,'diner',3,'#b83a2c','#f2d28b','hachimaki','#f6e8c8'],
  [20,'candy',5,'#ad2f42','#f5d98b','kerchief','#c83e4d'],
  [21,'teahouse',4,'#4f6d5a','#d9c79c','hachimaki','#2c4f47'],
  [22,'paper',2,'#3d6282','#f1d79b','kerchief','#5c84a6'],
  [23,'greenhouse',10,'#2f7a72','#e4f2df','kerchief','#6ba98c'],
  [24,'konbini',1,'#14705c','#e8f5d6','cap','#187a62'],
  [25,'toy',5,'#d19332','#5b3a26','cap','#c43c32'],
  [26,'photo',4,'#3b3d47','#b7c2cc','beret','#2e3038'],
  [27,'laundry',8,'#4b8fa8','#f2f6f8','kerchief','#e8f4f8'],
  [28,'milktea',1,'#b37442','#4f2d20','cap','#c98b52'],
  [29,'upstairs',11,'#8c3b3c','#e8c886','hachimaki','#f3e3c2']
]
const ROOM10_MOTION={
  flower:'包花束：Work 花束与包装纸整体缓慢左右 ±.04m、上下 ±.02m',
  tea:'称茶入罐：Work 茶则连茶叶与接茶碗自含移动，左右 ±.04m、上下 ±.03m',
  wagashi:'捏菓子：Work 木模与菓子轻按上下 -.04~0m、左右 ±.02m',
  goods:'杂货打包：Work 包裹与捆绳左右 ±.05m、上下 ±.02m 整理',
  bakery:'揉面：Work 木案与面团上下 -.03~0m、左右 ±.04m 推揉（木案自含不穿台）',
  coffee:'手冲注水：Work 手冲壶、细水流、滤杯与分享壶同体左右画小圈 ±.03m、上下 ±.02m',
  fish:'处理鲜鱼：Work 砧板、鱼段与刀同体上下 -.05~0m、左右 ±.02m（不穿台面）',
  meat:'分割切肉：Work 木墩肉盘与菜刀同体上下 -.05~0m、左右 ±.015m',
  tofu:'搅浆点卤：Work 木勺连豆浆流与接浆桶同体左右 ±.035m、上下 ±.02m',
  dry:'干货装袋：Work 木勺连干货与纸袋同体左右 ±.04m、上下 ±.025m',
  veg:'扎捆蔬菜：Work 菜束与草绳左右 ±.05m、上下 ±.02m 缠扎',
  fruit:'果篮装礼：Work 果篮与提手果实整体左右 ±.035m、上下 ±.02m 轻摆',
  chestnut:'糖炒栗子：Work 铁铲连栗子同体上下 ±.05m、左右 ±.06m 翻炒',
  diner:'端盘出餐：Work 托盘连菜碗平稳左右 ±.03m、上下 ±.015m',
  candy:'糖画浇糖：Work 铜勺、糖丝与糖片竹签同体左右 ±.04m、上下 ±.02m 浇画',
  teahouse:'煎茶点汤：Work 急须壶、茶水流与茶碗同体上下 ±.02m、左右 ±.025m',
  paper:'折千羽纸：Work 半折纸鹤与彩纸左右 ±.03m、上下 ±.03m 对折不展开',
  greenhouse:'修剪花枝：Work 花枝与修枝剪同体左右 ±.03m、上下 ±.025m',
  konbini:'饭团便当打包：Work 饭团与便当盒左右 ±.05m、上下 ±.025m 轻递',
  toy:'上发条玩具：Work 铁皮小火车连发条钥匙左右 ±.03m、上下 ±.015m 轻晃',
  photo:'暗房显影：Work 镊子夹相纸左右 ±.05m、上下 ±.02m 显影轻晃',
  laundry:'蒸汽熨烫：Work 蒸汽熨斗连蒸汽建议主会话只给 x 左右 ±.06m、y 不动',
  milktea:'奶茶摇杯（快节拍）：建议 Clerk 与 Work 同 x 往复 ±.06m，Work 附加 y 上下 ±.04m',
  upstairs:'二楼茶水传菜：Work 茶壶、水流与茶碟杯同体左右 ±.025m、上下 ±.02m'
}

function cyl10(g,x,y,z,d,h,c,axis='y'){
  if(axis==='x')g.detail('tin',x,y,z,d,h,d,c,Math.PI/2,Math.PI/2)
  else if(axis==='z')g.detail('tin',x,y,z,d,h,d,c,0,Math.PI/2)
  else g.detail('tin',x,y,z,d,h,d,c,0,0)
}
function bottle10(g,x,y,z,d,h,c,cap='m#e6ae52'){
  cyl10(g,x,y+h*.42,z,d,h*.84,c)
  cyl10(g,x,y+h*.92,z,d*.46,h*.16,c)
  cyl10(g,x,y+h*1.04,z,d*.54,h*.08,cap)
}
function bowl10(g,x,y,z,d,col,fill='g#c96d32'){
  cyl10(g,x,y+.045,z,d,.09,col)
  cyl10(g,x,y+.095,z,d*.78,.01,fill)
}
function crate10(g,x,y,z,w,d,h,col){
  const t=.03
  g.box(x,y+t/2,z,w,t,d,col)
  for(const qx of [-1,1])for(const qz of [-1,1])g.box(x+qx*(w/2-t/2),y+h/2,z+qz*(d/2-t/2),t,h,t,col)
  for(const yy of [y+h*.32,y+h*.78])for(const s of [-1,1]){
    g.box(x,yy,z+s*(d/2-t/2),w-2*t,.045,t,col)
    g.box(x+s*(w/2-t/2),yy,z,t,.045,d-2*t,col)
  }
}
function blossom10(g,x,y,z,r,col){
  g.ball(x,y,z,r*.5,r*.45,r*.5,'#e7b23c')
  for(let k=0;k<5;k++){const a=k*1.2566;g.ball(x+r*Math.cos(a),y,z+r*Math.sin(a),r*.85,r*.6,r*.85,col)}
}

// 五人围桌：中心 (9.5,4.35)、宽 2.90、深 0.92；圆凳座面顶 .42m，前后排位置严格按定案。
function roundStool10(g,x,z,cush,wood){
  tin09(g,x,.348,z,.50,.036,wood)
  g.detail('ring',x,.386,z,.489,.016,.489,'f#efd6a8')
  for(const q of [-1,1])for(const t of [-1,1])g.soft(x+q*.14,.087,z+t*.14,.052,.039,.052,brass12)
  tin09(g,x,.393,z,.48,.054,cush) // 顶面 = .393+.027 = .420
  for(const qx of [-1,1])for(const qz of [-1,1])g.box(x+qx*.14,.1925,z+qz*.14,.045,.275,.045,wood)
  for(const s of [-1,1]){
    g.box(x,.15,z+s*.14,.235,.025,.025,wood)
    g.box(x+s*.14,.15,z,.025,.025,.235,wood)
  }
}
function communalTable10(g,id,accent,wood){
  const tx=9.5,tz=4.35
  g.box(tx,.725,tz,2.90,.07,.92,wood) // y .69..76
  for(const qx of [-1,1])for(const qz of [-1,1])g.box(tx+qx*1.27,.3725,tz+qz*.31,.085,.635,.085,bean09)
  for(const q of [-1,1])g.box(tx,.66,tz+q*.31,2.455,.06,.05,bean09) // 两端平接前/后腿内面
  g.box(tx,.763,tz,2.30,.006,.24,'f'+accent) // 桌旗顶 .766，z∈[4.23,4.47]
  const seats=[[8.35,4.62],[9.5,4.62],[10.65,4.62],[8.90,4.08],[10.10,4.08]]
  for(let i=0;i<5;i++){
    const [x,z]=seats[i]
    g.box(x,.763,z,.40,.006,.22,i%2?'f#e8d3ae':'f#d9c39a')
    placeAsset(g,'dishes',x,.767,z,{accent:i%2?green12:'g#a73933',dinner:id===19||id===29,yaw:i<3?0:Math.PI})
  }
  // 倒角裙边、黄铜角码和榫头，座面和腿脚的净宽保持原值。
  for(const q of [-1,1]){
    g.soft(tx,.664,tz+q*.411,2.79,.083,.049,wood)
    g.box(tx,.678,tz+q*.438,2.68,.011,.006,brass12)
    for(const t of [-1,1])g.soft(tx+t*1.273,.643,tz+q*.442,.069,.066,.009,brass12)
  }
  if(id===28){
    for(let j=-1;j<=1;j++)placeAsset(g,'pearls',tx+.42*j,.768,tz,{scale:.62,pink:j===0})
  }else if(id===19||id===29){
    placeAsset(g,'soupPot',tx,.768,tz,{scale:.361})
    for(const t of [-1,1])placeAsset(g,'dishes',tx+.58*t,.768,tz,{scale:.8,dinner:true})
  }else{
    teaKettle(g,9.13,.767,tz,.33)
    if([8,10,11,18,21].includes(id))placeAsset(g,'shortcake',9.82,.767,tz,{scale:.41,chestnut:id===18})
    else {
      g.detail('plate',9.841,.783,tz,.314,.03,.314,cream12)
      for(let i=-1;i<2;i++)berry12(g,9.84+i*.077,.786,4.35+.022*i,.091)
    }
  }
  for(const x of [8.3,9.5,10.7])roundStool10(g,x,5.38,'f'+accent,wood)
  for(const x of [8.87,10.13])roundStool10(g,x,3.32,'f'+accent,wood)
}

// 奶茶/茶叶/咖啡后墙货架减少整排重复罐，每格一组高低器物，底面落在搁板顶。
function curatedShelf10(g,end,wood,kind){
  for(let j=0;j<3;j++){
    const y=.289+j*.585,base=y+.0495,span=end-.24
    g.soft((end+.31)/2,y,.62,span,.099,.784,wood)
    const spanX=(end-.45)-.55
    for(let s=0;s<6;s++){
      const cx=.55+spanX*(s+.5)/6,z=.58
      if(kind==='milktea'){
        if(s%3===0){
          for(const [dx,h,r] of [[-.20,.42,.13],[.12,.34,.12]]){
            cyl10(g,cx+dx,base+h/2,z,r*2,h,'g#4b3026')
            cyl10(g,cx+dx,base+h+.025,z,r*1.8,.05,'m#e6ae52')
            g.box(cx+dx,base+h*.48,z+r+.004,.14,h*.32,.008,ivory07)
          }
        }else if(s%3===1){
          for(let p=0;p<5;p++)cyl10(g,cx-.22,base+.031+p*.062,z,.17-p*.004,.062,'#f7ead2')
          for(let p=0;p<3;p++)cyl10(g,cx+.10,base+.025+p*.05,z,.15,.05,'#d7b48a')
          cyl10(g,cx+.34,base+.14,z,.12,.28,'m#c9d2d6')
          for(let q=-1;q<=1;q++)g.box(cx+.34+q*.025,base+.32,z,.012,.12,.012,['#c53832','#2b7c6d','#e3aa3c'][q+1])
        }else{
          for(const [dx,col,lid] of [[-.26,'#2d1d22','m#8a5a3c'],[0,'#f3ead6','m#b9833c'],[.26,'#e5a343','m#6b7f6b']]){
            cyl10(g,cx+dx,base+.13,z,.20,.26,'g#e9f2ee')
            cyl10(g,cx+dx,base+.105,z,.16,.19,col)
            cyl10(g,cx+dx,base+.28,z,.21,.04,lid)
          }
        }
      }else if(kind==='tea'){
        if(s%2===0){
          for(const [dx,h,d,col] of [[-.22,.38,.24,'g#1f5f58'],[.06,.48,.26,'g#8e3a2f'],[.32,.30,.22,'g#c4974c']]){
            cyl10(g,cx+dx,base+h/2,z,d,h,col)
            cyl10(g,cx+dx,base+h+.02,z,d*.92,.04,gold09)
            g.box(cx+dx,base+h*.5,z+d*.5+.004,.12,h*.3,.008,ivory07)
          }
        }else{
          for(let p=0;p<3;p++)g.box(cx-.18,base+.045+p*.09,z,.34,.09,.24,p%2?'k#5a3b2c':'w#7b5338')
          cyl10(g,cx+.26,base+.11,z,.24,.22,'g#e9dcc0')
          cyl10(g,cx+.26,base+.235,z,.18,.03,gold09)
        }
      }else{
        if(s%2===0){
          for(const dx of [-.20,.14]){
            g.soft(cx+dx,base+.18,z,.28,.36,.22,'k#b88b58')
            g.box(cx+dx,base+.375,z,.25,.03,.19,'w#7a5236')
            g.box(cx+dx,base+.19,z+.115,.16,.15,.01,['#b93238','#13716a','#e89032'][s%3])
          }
        }else{
          cyl10(g,cx-.18,base+.16,z,.22,.32,'g#4a332b')
          cyl10(g,cx-.18,base+.34,z,.23,.04,gold09)
          cyl10(g,cx+.18,base+.11,z,.20,.22,'g#e8d6b8')
          g.cone(cx+.18,base+.27,z,.11,.10,'g#d9e4e8')
        }
      }
    }
  }
}

// 工作区固定柜体：整块 x∈[7.45,11.7]、z∈[0,2.35]。背台 z∈[.19,.57]、主台 z∈[1.50,2.02]、台面顶 .92。
function workCounters10(g,accent,wood,style){
  const x0=7.55,x1=11.60,xm=(x0+x1)/2,w=x1-x0
  const topCol=style==='mint'?'#f7f5e7':style==='steel'?'m#b8c2c8':style==='tile'?'g#f0ece2':wood
  const panelCol=style==='mint'?'#dcefe7':style==='steel'?'m#87939c':'w#7c4b33'
  g.box(xm,.4575,.38,w,.805,.34,wood) // 背台柜身 y .055..86
  g.box(xm,.89,.38,w+.06,.06,.38,topCol) // 台面 y .86..92，z∈[.19,.57]
  for(let i=0;i<6;i++){
    const x=x0+.34+i*.67
    g.box(x,.46,.555,.58,.68,.01,panelCol)
    g.box(x+.20,.56,.566,.025,.14,.012,'m#e6ae52')
  }
  for(const x of [7.58,11.57])g.box(x,1.70,.22,.06,1.56,.06,wood)
  g.box(xm,1.70,.205,3.93,1.56,.03,style==='mint'?'#16776c':'w#8b583b')
  g.box(xm,2.505,.24,w,.05,.30,wood)
  g.box(xm,1.74,.32,w-.16,.04,.20,wood) // 中层架 y 1.72..1.76（顶 1.76）
  for(const x of [7.78,11.37])g.box(x,1.665,.30,.035,.11,.16,wood) // 托架底 1.61 高于背台器物
  for(let k=0;k<4;k++){
    const x=8.05+k*1.02
    g.box(x,2.26,.232,.66,.24,.024,'#f7e8c8')
    g.box(x-.19,2.26,.249,.16,.13,.01,k%2?accent:'#c46d35')
    g.box(x+.08,2.30,.249,.28,.03,.01,'#6b4733')
    g.box(x+.08,2.23,.249,.20,.025,.01,'#9c6a45')
  }
  g.box(xm,.4575,1.76,w,.805,.48,wood) // 主台柜身 z∈[1.52,2.00]
  g.box(xm,.89,1.76,w+.07,.06,.52,topCol) // 主台面 y .86..92，z∈[1.50,2.02]
  for(let i=0;i<6;i++){
    const x=x0+.34+i*.67
    g.box(x,.45,2.005,.58,.66,.01,panelCol)
    for(const h of [.171,.727])g.soft(x,h,2.022,.501,.033,.026,wood)
    for(const q of [-1,1])g.soft(x+q*.231,.45,2.022,.036,.536,.027,wood)
    for(const h of [.497,.623])g.soft(x+.163,h,2.035,.044,.044,.059,brass12)
    g.soft(x+.163,.56,2.067,.029,.162,.028,brass12)
  }
  g.box(xm,.09,2.002,w-.1,.07,.012,bean09)
}

// 通用小机身（家电/机器外壳，底面 y0 落地，顶板平接）
function machine10(g,x,y0,z,w,h,d,body,accent){
  g.box(x,y0+h/2,z,w,h,d,body)
  g.box(x,y0+h-.035,z,w*.88,.03,d+.012,accent)
  g.box(x,y0+h*.62,z+d/2+.008,w*.62,h*.16,.016,iron)
  for(const q of [-1,1])g.ball(x+q*w*.20,y0+h*.62,z+d/2+.020,.03,.03,.018,q<0?'+6ef2c0':'+ffc568')
}

// 各业态工作台专属静态器物。主台静态件严格收在 x≤8.98（左）与 x≥10.18（右），中央留给 Work 动作区；
// 背台器物收在 z∈[.26,.54]、高 ≤.62，躲开 Clerk 脑后（z≥.61）与上方托架（y≥1.61）。
function workEquip10(g,kind,accent,wood){
  const {box:b,soft:s,ball:o}=g,CT=.92,BT=.92,HT=1.76
  const hutch=(x,z)=>g.box(x,HT+.006,z,.02,.012,.02,wood) // 不画额外，下面直接按层摆
  if(kind==='milktea'){
    // 封杯机（右）：底座、立柱、机头、横置卷膜、压杯座、控制键
    const mx=10.52,mz=1.76
    b(mx,CT+.045,mz,.52,.09,.44,'p#e8ded0')
    b(mx,CT+.30,mz-.15,.32,.42,.12,'m#bfc8cd')
    b(mx,CT+.52,mz,.52,.14,.42,'p#d95338')
    cyl10(g,mx-.31,CT+.62,mz,.13,.12,'m#d95338','x')
    cyl10(g,mx+.34,CT+.62,mz,.28,.11,'#f7f1e4','x')
    cyl10(g,mx+.50,CT+.62,mz,.11,.03,'m#8f9aa2','x')
    b(mx,CT+.27,mz+.06,.30,.03,.26,'m#87929a')
    b(mx,CT+.39,mz+.08,.24,.16,.20,'m#c9d1d6')
    b(mx+.16,CT+.56,mz+.215,.16,.07,.01,iron)
    o(mx+.20,CT+.56,mz+.223,.028,.03,.012,'+55f2b0')
    // 珍珠锅（左）电磁炉 + 锅 + 黑珍珠 + 长柄勺
    const px=8.04,pz=1.74
    b(px,CT+.025,pz,.56,.05,.50,'m#2e3440')
    b(px,CT+.056,pz+.22,.20,.018,.01,'+ff8b3d')
    cyl10(g,px,CT+.05+.17,pz,.46,.30,'m#c4ccd1')
    cyl10(g,px,CT+.358,pz,.40,.016,'#3a2420')
    for(let q=0;q<13;q++){const a=q*2.4,r=.13*Math.sqrt((q+.5)/13);o(px+r*Math.cos(a),CT+.38,pz+r*Math.sin(a),.045,.042,.045,'#231419')}
    limb10(g,px+.12,CT+.38,pz+.10,px+.34,CT+.52,pz+.20,.025,'w#6e4428')
    // 泵嘴果糖站（左二）+ 杯架；背台 3 只带龙头茶桶（非重复小罐）+ 右背台泵嘴排
    b(8.68,CT+.015,1.76,.42,.03,.30,'m#7d878e')
    for(let k=0;k<2;k++)bottle10(g,8.58+k*.22,CT+.03,1.78,.12,.28,k?'g#d99b42':'g#8f5a2e')
    // 背台茶桶 3 只（带泵嘴/龙头与接水盘）
    for(const [x,h,col] of [[8.02,.52,'m#c8d0d4'],[8.72,.46,'m#b8c2c8'],[10.95,.54,'m#d2d8dc']]){
      const z=.39
      b(x,BT+.015,z+.06,.36,.03,.30,'m#5d6770')
      cyl10(g,x,BT+.03+h/2,z,.30,h,col)
      cyl10(g,x,BT+.03+h+.025,z,.31,.05,coal09)
      cyl10(g,x,BT+.03+h+.065,z,.08,.05,'m#e6ae52')
      b(x,BT+.16,z+.19,.035,.035,.10,iron)
      b(x,BT+.20,z+.235,.03,.08,.02,accent)
    }
    // 背台右侧 4 支带压嘴果糖泵瓶（独立泵嘴杆+弯头出嘴）
    for(let k=0;k<4;k++){
      const x=9.55+k*.26
      bottle10(g,x,BT,.38,.15,.26,['g#c97a2b','g#6f3e28','g#d6b25c','g#a54a36'][k])
      b(x,BT+.39,.38,.025,.16,.025,'m#d6dde2')
      b(x+.04,BT+.46,.40,.11,.025,.03,'m#d6dde2')
    }
    // 中架杯套与茶巾
    for(const [x,c] of [[8.2,'#d95338'],[9.0,'#2b7c6d'],[10.4,'#e6b45a']])cyl10(g,x,HT+.11,.32,.20,.22,c)
  }else if(kind==='coffee'){
    machine10(g,8.22,CT,1.74,.72,.58,.42,'m#c8d0d5','#7b3f2a')
    for(const x of [8.05,8.38]){cyl10(g,x,CT+.38,1.99,.09,.06,iron,'z');b(x,CT+.36,2.09,.035,.035,.16,bean09)}
    b(8.22,CT+.03,1.98,.58,.06,.14,'m#6f7982')
    cyl10(g,8.70,CT+.09,1.72,.22,.18,coal09);g.cone(8.70,CT+.32,1.72,.14,.26,'m#c8d0d5')
    for(const x of [10.48,10.84])bottle10(g,x,CT,1.74,.22,.36,'k#b88b58','#5e3a26')
    for(let k=0;k<3;k++)cyl10(g,11.24,CT+.05+k*.09,1.74,.17,.08,'g#f4ead6')
    for(const [x,c] of [[8.1,'#c46d35'],[8.8,'#2b7c6d'],[10.4,'#7b3f2a'],[11.1,'#d9a441']])cyl10(g,x,BT+.20,.39,.24,.40,c)
    for(let k=0;k<5;k++)cyl10(g,8.2+k*.55,HT+.12,.32,.16,.24,'g#f4ead6')
  }else if(kind==='tea'){
    // 黄铜戥秤与焙茶炉、茶海品茗杯
    b(8.12,CT+.02,1.74,.36,.04,.24,wood);b(8.12,CT+.24,1.74,.03,.44,.03,'m#e6ae52');b(8.12,CT+.46,1.74,.40,.025,.025,'m#e6ae52')
    for(const q of [-1,1]){cyl10(g,8.12+q*.17,CT+.34,1.74,.14,.02,gold09);limb10(g,8.12+q*.17,CT+.45,1.74,8.12+q*.17,CT+.35,1.74,.008,gold09)}
    b(8.68,CT+.10,1.74,.34,.20,.34,'k#5a3c32');cyl10(g,8.68,CT+.28,1.74,.26,.16,iron)
    for(let k=0;k<3;k++)cyl10(g,10.45+k*.22,CT+.045,1.78,.13,.09,'g#f4ead6')
    b(11.22,CT+.03,1.74,.34,.06,.26,'w#c49a64')
    for(const [x,c] of [[8.0,'#1e5b52'],[8.7,'#8e3a2f'],[10.5,'#c4974c'],[11.2,'#3d6b52']])cyl10(g,x,BT+.24,.39,.26,.48,c)
    for(let k=0;k<5;k++)cyl10(g,8.2+k*.62,HT+.14,.32,.20,.28,'g#'+['1f5f58','8e3a2f','c4974c','3d6b52','6b4c38'][k])
  }else if(kind==='bakery'){
    // 揉面案板已在台面，面粉袋、发酵篮、醒发烤盘与擀面杖
    s(8.0,CT+.20,1.72,.34,.40,.26,'#eadec6');b(8.0,CT+.405,1.72,.20,.02,.16,'w#b99362')
    for(const x of [8.48,8.86]){cyl10(g,x,CT+.10,1.74,.28,.20,'k#c49b64');cyl10(g,x,CT+.205,1.74,.29,.03,'w#9e7444')}
    b(10.86,CT+.015,1.74,.90,.03,.40,'m#aeb8bf')
    for(let k=0;k<4;k++)s(10.58+k*.19,CT+.07,1.74,.16,.08,.28,'#d88b3a')
    cyl10(g,8.3,CT+.04,1.94,.07,.44,'w#c9975a','x') // 横擀面杖（轴线 X）
    for(const [x,w] of [[8.0,.34],[8.7,.42],[10.5,.38],[11.1,.30]])s(x,BT+.12,.39,w,.24,.24,'#cf8a42')
    for(let k=0;k<4;k++)s(8.2+k*.72,HT+.11,.32,.40,.22,.16,'#dca054')
  }else if(kind==='flower'||kind==='greenhouse'){
    // 花桶插满花枝与包装纸架
    for(const [x,c] of [[7.95,'m#aebfc2'],[8.45,'g#4b7c74'],[10.75,'g#d9b3be']]){
      cyl10(g,x,CT+.17,1.74,.26,.34,c)
      for(let k=0;k<3;k++){
        const dx=(k-1)*.07
        b(x+dx,CT+.45,1.74+dx,.014,.30,.014,'u#2e6b47')
        blossom10(g,x+dx,CT+.62+dx*.5,1.74+dx,.12,['#e86a7c','#f2c14e','#fff0d0','#9a72c4'][(k+Math.round(x))%4])
      }
    }
    for(let k=0;k<3;k++)cyl10(g,11.22+k*.0,CT+.24,1.56+k*.18,.11,.48,'k#'+['c49b6b','d8b98c','9f7c54'][k])
    for(const [x,c] of [[8.0,'g#d98ca0'],[8.6,'g#e8e0d2'],[10.5,'g#5b8f88'],[11.1,'g#d9a441']]){cyl10(g,x,BT+.16,.39,.24,.32,c);blossom10(g,x,BT+.44,.39,.13,'#e86a7c')}
    for(let k=0;k<5;k++)cyl10(g,8.2+k*.68,HT+.11,.32,.18,.22,palette07[k])
  }else if(kind==='wagashi'){
    for(const [x,c] of [[7.95,'#d97b8c'],[8.22,'#7fa66a'],[8.50,'#f3dfae']]){cyl10(g,x,CT+.07,1.74,.20,.14,c);blossom10(g,x,CT+.16,1.74,.07,c)}
    for(const x of [10.45,10.78]){b(x,CT+.05,1.74,.26,.10,.20,'w#b98652');cyl10(g,x,CT+.105,1.74,.10,.01,'#6e4428')}
    // 竹蒸笼两屉带盖（左侧后方 z 收在主台面内）
    for(let p=0;p<2;p++)cyl10(g,8.75,CT+.07+p*.14,1.56,.34,.14,'k#d4b378')
    for(const [x,c] of [[8.0,'g#f0c9d2'],[8.6,'g#9bc28e'],[10.5,'g#f2d98e'],[11.1,'g#e89aa8']])cyl10(g,x,BT+.13,.39,.26,.26,c)
    for(let k=0;k<5;k++)b(8.2+k*.68,HT+.10,.32,.36,.20,.18,k%2?'w#c9975a':'w#9c6b42')
  }else if(kind==='goods'){
    // 算盘、牛皮纸卷架、麻绳球与包装纸盒
    b(8.12,CT+.08,1.72,.52,.16,.05,bean09)
    for(let r=0;r<3;r++)for(let k=0;k<5;k++)b(7.96+k*.08,CT+.04+r*.045,1.755,.045,.025,.015,'#d8a54c')
    cyl10(g,8.68,CT+.13,1.74,.22,.26,'k#c9a26f');cyl10(g,8.68,CT+.13,1.74,.25,.03,ruby07)
    for(const [x,h] of [[10.45,.22],[10.95,.32]]){b(x,CT+h/2,1.74,.34,h,.28,'k#c49b6b');b(x,CT+h/2,1.885,.03,h,.01,'f#b63232')}
    for(const [x,c] of [[8.0,'#c49b6b'],[8.7,'#b98c58'],[10.5,'#d2a874'],[11.1,'#c49b6b']])b(x,BT+.16,.39,.38,.32,.26,c)
    for(let k=0;k<5;k++)b(8.2+k*.68,HT+.12,.32,.28,.24,.20,'p#'+['b93238','13716a','e89032','5889b6','d9a3b4'][k])
  }else if(kind==='fish'){
    // 碎冰鲜鱼台与鱼箱
    s(8.12,CT+.05,1.74,.80,.10,.46,'#dff4f8')
    for(const [x,z] of [[7.94,1.68],[8.24,1.78],[8.58,1.70]]){
      o(x,CT+.14,z,.30,.12,.12,'m#5f9bb8');b(x+.17,CT+.14,z,.10,.09,.02,'#4c809c');o(x-.10,CT+.17,z+.05,.025,.025,.02,navy07)
    }
    crate10(g,10.85,CT,1.74,.66,.44,.32,'#2c7b8c')
    for(let k=0;k<3;k++)o(10.72+k*.14,CT+.26,1.74,.12,.12,.18,'#d7edf4')
    for(const [x,c] of [[8.0,'#3d86a6'],[8.7,'#d7edf4'],[10.5,'#b94335'],[11.1,'#3d86a6']])bottle10(g,x,BT,.39,.22,.44,c)
    for(let k=0;k<4;k++)b(8.2+k*.75,HT+.12,.32,.32,.24,.18,'g#'+['7fc4d6','4d96b2','bfe8ef','2c7b8c'][k])
  }else if(kind==='meat'){
    // 厚木墩、铁挂钩横梁与包肉纸
    cyl10(g,8.10,CT+.11,1.74,.56,.22,'w#9a663e')
    b(10.65,CT+.04,1.74,.62,.08,.40,'w#c49b6b')
    for(const x of [10.45,10.85])s(x,CT+.15,1.74,.22,.14,.18,'#c44e48')
    b(8.55,CT+.16,1.70,.24,.32,.26,'m#9aa5ad');b(8.55,CT+.34,1.70,.28,.04,.28,iron)
    for(const [x,c] of [[8.0,'#b83e3a'],[8.7,'#e8d6be'],[10.5,'#c9554d'],[11.1,'#e8d6be']])b(x,BT+.15,.39,.32,.30,.24,c)
    for(let k=0;k<4;k++)b(8.25+k*.82,HT+.12,.32,.36,.24,.20,'f#'+['b83e3a','d98a7c','e8d6be','8f2f2c'][k])
  }else if(kind==='tofu'){
    // 小石磨 + 接浆桶 + 豆袋与木框豆腐
    cyl10(g,8.05,CT+.06,1.74,.50,.12,'#7f858c')
    cyl10(g,8.05,CT+.20,1.74,.44,.16,'#9a9fa5')
    b(8.22,CT+.22,1.80,.16,.03,.04,'w#6e4428')
    cyl10(g,8.72,CT+.16,1.74,.32,.32,'w#9a683e')
    cyl10(g,8.72,CT+.325,1.74,.27,.01,'#fff4dc')
    crate10(g,10.80,CT,1.74,.66,.42,.24,'w#b88652')
    for(const x of [10.64,10.96])b(x,CT+.16,1.74,.26,.10,.30,'#fbf6e8')
    for(const x of [8.1,8.8,10.6,11.2])s(x,BT+.20,.39,.30,.40,.24,'k#cbb384')
    for(let k=0;k<4;k++)b(8.2+k*.75,HT+.11,.32,.34,.22,.22,'#f5efdf')
  }else if(kind==='dry'){
    for(const [x,c] of [[8.0,'#8f5b34'],[8.42,'#d86c2c'],[8.84,'#c9a45c']]){
      s(x,CT+.14,1.74,.32,.28,.30,'k#b89462')
      cyl10(g,x,CT+.29,1.74,.26,.02,c)
      for(let q=0;q<4;q++)o(x+.06*Math.cos(q*1.6),CT+.32,1.74+.06*Math.sin(q*1.6),.06,.04,.06,c)
    }
    for(let k=0;k<3;k++){const x=10.45+k*.36;cyl10(g,x,CT+.09,1.74,.28,.18,'k#c9a86c');b(x,CT+.19,1.74,.26,.02,.26,'w#7b5236')}
    for(const x of [8.1,8.8,10.5,11.1])s(x,BT+.18,.39,.30,.36,.26,'k#b38e58')
    for(let k=0;k<5;k++)cyl10(g,8.2+k*.68,HT+.12,.32,.22,.24,'k#'+['a88756','8f6c42','c4a471','7b5a38','b89462'][k])
  }else if(kind==='veg'||kind==='fruit'){
    for(const [x,c1,c2] of [[8.05,'#f0741b','#4c8c3b'],[8.72,'#d8322b','#7ab34b']]){
      crate10(g,x,CT,1.74,.56,.42,.24,'w#b5844e')
      for(let a=0;a<6;a++){
        const u=x+(a%3-1)*.15,v=1.74+(a<3?-.08:.08)
        o(u,CT+.27,v,.14,.13,.14,a%2?c1:c2)
        b(u,CT+.35,v,.025,.06,.025,c2)
      }
    }
    // 扎绳球 / 果篮叠
    cyl10(g,10.52,CT+.10,1.74,.22,.20,'k#d9be82')
    for(let p=0;p<3;p++)cyl10(g,11.12,CT+.06+p*.12,1.74,.36,.11,'k#c59858')
    for(const [x,c] of [[8.0,'#f0741b'],[8.7,'#4c933b'],[10.5,'#cc2c2b'],[11.1,'#ff9c21']]){cyl10(g,x,BT+.12,.39,.32,.24,'k#c59858');o(x,BT+.28,.39,.28,.16,.26,c)}
    for(let k=0;k<5;k++)b(8.2+k*.68,HT+.10,.32,.34,.20,.22,'w#'+['a8703c','c48c52','b87c44','9e6838','d29c62'][k])
  }else if(kind==='chestnut'){
    // 主台小炒锅演示灶 + 麻袋栗子与纸包
    b(8.05,CT+.07,1.74,.58,.14,.48,'#8f4a34')
    b(8.05,CT+.09,1.985,.26,.07,.012,'+ff7a1c')
    cyl10(g,8.05,CT+.19,1.74,.46,.12,iron)
    for(let q=0;q<12;q++){const a=q*2.4,r=.15*Math.sqrt(q/12);o(8.05+r*Math.cos(a),CT+.27,1.74+r*Math.sin(a),.08,.07,.075,'g#964128')}
    for(const x of [10.48,10.94]){s(x,CT+.17,1.74,.36,.34,.32,'k#b89462');for(let q=0;q<4;q++)o(x-.08+q*.05,CT+.35,1.74,.07,.06,.07,'#7c3d24')}
    for(const x of [8.0,8.7,10.5,11.1])cyl10(g,x,BT+.18,.39,.30,.36,'k#b89462')
    for(let k=0;k<5;k++)b(8.2+k*.68,HT+.09,.32,.18,.18,.16,'k#c9a26f')
  }else if(kind==='diner'||kind==='upstairs'){
    // 出餐保温灯架、托盘叠与碗碟
    for(const x of [7.68,8.92])b(x,CT+.42,1.58,.04,.84,.04,iron)
    b(8.30,CT+.85,1.58,1.28,.04,.05,iron)
    for(const x of [8.05,8.55]){b(x,CT+.76,1.58,.12,.06,.12,'m#c96b36');o(x,CT+.72,1.58,.08,.03,.08,'+ffd27a')}
    for(let k=0;k<4;k++)b(8.22+k*.06,CT+.015+k*.022,1.80,.44,.02,.32,'w#9c6b42')
    for(let k=0;k<4;k++)cyl10(g,10.55,CT+.035+k*.06,1.74,.24,.06,'g#fff1cd')
    for(const x of [11.05,11.32])cyl10(g,x,CT+.12,1.74,.16,.24,'g#2d6d67')
    if(kind==='upstairs'){
      for(const [x,c] of [[8.0,'p#2d7a74'],[8.65,'p#b63a32'],[10.6,'m#c8d0d4'],[11.2,'g#2d6d67']])cyl10(g,x,BT+.25,.39,.24,.50,c)
      for(let k=0;k<4;k++)cyl10(g,8.3+k*.72,HT+.07,.32,.30,.14,'k#d4b378')
    }else{
      for(const [x,c] of [[8.0,'#b63832'],[8.7,'#2b6d62'],[10.5,'#d99b32'],[11.1,'#c84b35']])bottle10(g,x,BT,.39,.20,.42,c)
      for(let k=0;k<5;k++)b(8.2+k*.68,HT+.11,.32,.26,.22,.04,'#f2dfb2')
    }
  }else if(kind==='candy'){
    // 熬糖铜锅、大理石糖画板与糖画草把插架
    cyl10(g,8.02,CT+.12,1.74,.34,.24,'m#c77b3d')
    cyl10(g,8.02,CT+.245,1.74,.29,.01,'g#e8962e')
    b(8.62,CT+.03,1.74,.46,.06,.34,'m#f2eee8')
    b(10.95,CT+.14,1.66,.26,.28,.22,'k#caa56b')
    for(let k=0;k<5;k++){
      const x=10.85+(k%3)*.10,z=1.62+Math.floor(k/3)*.08,h=.42+.05*(k%2)
      b(x,CT+.28+h/2,z,.012,h,.012,wood09)
      cyl10(g,x,CT+.28+h,z,.14,.025,k%2?'g#e8962e':'g#d94638','z')
    }
    for(const [x,c] of [[8.0,'g#e8962e'],[8.7,'g#d94638'],[10.5,'g#f0b445'],[11.1,'g#e8962e']])cyl10(g,x,BT+.14,.39,.26,.28,c)
    for(let k=0;k<5;k++)b(8.2+k*.68,HT+.09,.32,.20,.18,.06,'g#e8962e')
  }else if(kind==='teahouse'){
    // 风炉铁壶、茶釜、茶碗与茶挂卷轴（卷轴挂在中层架下方的背板区会碰器物，故放在中层架上做立轴画筒）
    b(8.05,CT+.07,1.74,.34,.14,.34,'k#8f857c')
    cyl10(g,8.05,CT+.28,1.74,.30,.28,iron)
    b(8.05,CT+.47,1.74,.24,.03,.03,bean09)
    for(const x of [10.45,10.80,11.15]){cyl10(g,x,CT+.07,1.74,.20,.14,'g#4f7a68');cyl10(g,x,CT+.145,1.74,.15,.01,'g#5d8f46')}
    for(const [x,c] of [[8.0,'m#c58b3c'],[8.7,'m#7a6b58'],[10.5,'#2c4f47'],[11.1,'#6b4c38']])cyl10(g,x,BT+.13,.39,.24,.26,c)
    for(let k=0;k<4;k++)b(8.3+k*.88,HT+.13,.32,.16,.26,.16,k%2?'w#6b4c38':'#f3e7c8')
  }else if(kind==='paper'){
    // 裁纸台、彩纸叠、纸卷与纸鹤串
    b(8.10,CT+.015,1.74,.60,.03,.40,'w#c89b64')
    b(8.10,CT+.20,1.56,.56,.02,.04,'m#cfd6dc')
    for(let k=0;k<6;k++)b(8.68,CT+.01+k*.02,1.74,.30,.02,.24,palette07[k%5])
    for(let k=0;k<3;k++)cyl10(g,10.42+k*.20,CT+.22,1.72,.13,.44,['#d9a3b4','#5889b6','#e89032'][k])
    for(const [x,c] of [[8.0,'#d9a3b4'],[8.7,'#13716a'],[10.5,'#e89032'],[11.1,'#5889b6']])b(x,BT+.10,.39,.34,.20,.24,c)
    for(let k=0;k<5;k++){const x=8.2+k*.68;b(x,HT+.13,.32,.12,.10,.10,palette07[k]);b(x-.07,HT+.15,.32,.10,.02,.14,palette07[k],0,.45);b(x+.07,HT+.15,.32,.10,.02,.14,palette07[k],0,-.45)}
  }else if(kind==='photo'){
    // 放大机、显影三盘与红安全灯
    b(8.05,CT+.02,1.74,.44,.04,.36,coal09)
    b(8.05,CT+.32,1.60,.035,.60,.035,'m#c8d0d5')
    b(8.05,CT+.46,1.74,.28,.18,.26,iron)
    cyl10(g,8.05,CT+.34,1.76,.11,.08,iron)
    for(let k=0;k<3;k++)b(10.40+k*.34,CT+.03,1.74,.28,.06,.36,['#4a3d3c','#6e4438','#d8cfc0'][k])
    for(const [x,c] of [[8.0,'#b8322c'],[8.7,'#3a3d48'],[10.5,'#6e5044'],[11.1,'#27374b']])bottle10(g,x,BT,.39,.20,.42,c)
    for(let k=0;k<4;k++)b(8.3+k*.85,HT+.10,.32,.22,.20,.18,'w#4b352b')
  }else if(kind==='laundry'){
    // 熨烫蒸汽台、折叠毛巾叠与洗衣篮
    b(8.12,CT+.03,1.74,.76,.06,.40,'f#b9dce6')
    for(let k=0;k<3;k++)b(10.45+k*.34,CT+.10,1.74,.28,.20,.36,'f#'+['e8f4f8','f2c9d2','d6e6c8'][k])
    crate10(g,11.05,CT,1.52,.48,.36,.30,'k#c9a26f')
    s(8.72,CT+.08,1.84,.24,.16,.22,'m#c8d0d5')
    for(const [x,c] of [[8.0,'#4b8fa8'],[8.7,'#e8f4f8'],[10.5,'#d9a3b4'],[11.1,'#5889b6']])b(x,BT+.14,.39,.30,.28,.26,c)
    for(let k=0;k<5;k++)b(8.2+k*.68,HT+.10,.32,.32,.20,.24,'f#'+['e8f4f8','f2c9d2','d6e6c8','b9dce6','fff1cd'][k])
  }else if(kind==='konbini'){
    // 关东煮六格机与饭团篮、收银扫码枪
    b(8.05,CT+.11,1.74,.80,.22,.44,'m#b8c2c8')
    for(let a=0;a<3;a++)for(let b0=0;b0<2;b0++){
      const x=7.81+a*.24,z=1.63+b0*.21
      b(x,CT+.225,z,.22,.01,.19,'g#d99b42')
      o(x,CT+.25,z,.10,.06,.08,['#f2dfb2','#c9743c','#8d623e'][(a+b0)%3])
    }
    for(let k=0;k<4;k++)b(10.40+k*.20,CT+.09,1.74,.16,.18,.20,'#fff4dc')
    for(let k=0;k<4;k++)b(10.40+k*.20,CT+.09,1.845,.14,.15,.02,'u#24573e')
    machine10(g,11.28,CT,1.68,.28,.26,.24,'m#c8d0d5','#14705c')
    for(const [x,c] of [[8.0,'#d94336'],[8.7,'#2b8a74'],[10.5,'#e8a33c'],[11.1,'#2c6d9c']])b(x,BT+.15,.39,.30,.30,.24,c)
    for(let k=0;k<5;k++)b(8.2+k*.68,HT+.10,.32,.28,.20,.20,'#fff4dc')
  }else if(kind==='toy'){
    // 木工台小轨道圈与发条玩具、油漆罐与齿轮
    const cx=8.15,cz=1.74
    for(let k=0;k<10;k++){
      const a=k*Math.PI/5,a2=(k+1)*Math.PI/5
      limb10(g,cx+.24*Math.cos(a),CT+.02,cz+.16*Math.sin(a),cx+.24*Math.cos(a2),CT+.02,cz+.16*Math.sin(a2),.018,bean09)
      b(cx+.20*Math.cos(a),CT+.01,cz+.13*Math.sin(a),.03,.02,.05,wood09,a)
    }
    for(const x of [10.45,10.78,11.11]){cyl10(g,x,CT+.08,1.74,.16,.16,palette07[Math.round(x*3)%5]);cyl10(g,x,CT+.17,1.74,.13,.02,gold09)}
    for(const [x,c] of [[8.0,'#b93238'],[8.7,'#13716a'],[10.5,'#e89032'],[11.1,'#5889b6']])b(x,BT+.12,.39,.28,.24,.22,c)
    for(let k=0;k<5;k++)mascot07(g,8.2+k*.68,HT,.32,.32,palette07[k])
  }
}

// Work 手里的活动工具/商品或水流：全部在锚点 (WX=9.58, WZ=1.63) 附近，底面 ≥1.065、范围 x∈[9.30,9.86]、z∈[1.56,1.80]。
function workTool10(g,kind,accent){
  const {box:b,ball:o,soft:s}=g,x=ROOM10_WX,z=ROOM10_WZ
  if(kind==='milktea'){
    // 不锈钢摇杯：杯身、上盖、顶帽，握在双手之间
    cyl10(g,x,1.19,z,.15,.23,'m#d4dce2')
    cyl10(g,x,1.318,z,.13,.036,'m#eef3f6')
    cyl10(g,x,1.355,z,.085,.038,'m#b8c2ca')
    cyl10(g,x,1.085,z,.155,.02,'m#9aa6ae')
  }else if(kind==='tea'){
    // 竹茶则倒茶叶入接茶碗（碗与茶则同在 Work）
    bowl10(g,x-.10,1.07,z+.03,.20,'g#e9dcc0','#4f6b35')
    b(x+.07,1.25,z-.02,.22,.03,.11,'w#c9a66b',0,.38)
    for(let k=0;k<6;k++)o(x+.02+k*.008,1.19-k*.016,z+.01,.024,.02,.024,'#3d5a28')
  }else if(kind==='wagashi'){
    b(x,1.08,z,.34,.03,.24,'w#e5c794')
    b(x,1.15,z,.20,.11,.18,'w#b98652')
    o(x,1.225,z,.13,.08,.13,'#f2a7ba')
    b(x+.07,1.27,z,.12,.012,.06,'u#4d8b4c',.3)
  }else if(kind==='goods'){
    b(x,1.17,z,.30,.20,.24,'k#c9a26f')
    b(x,1.272,z,.022,.006,.245,'f#b63232')
    b(x,1.17,z+.122,.28,.20,.004,'f#b63232')
    b(x+.07,1.19,z+.125,.11,.09,.004,'#fff4dc')
  }else if(kind==='bakery'){
    b(x,1.085,z,.38,.03,.26,'w#c99862')
    s(x,1.17,z,.26,.14,.22,'#f0dfc0')
    for(const dx of [-.08,0,.08])b(x+dx,1.235,z,.012,.01,.16,'#fff6e4',0,.3)
  }else if(kind==='coffee'){
    // 手冲壶 + 注水流 + 滤杯 + 分享壶（整体在 Work 内闭环）
    cyl10(g,x+.07,1.24,z-.03,.17,.19,'m#cfd8de')
    limb10(g,x+.13,1.26,z+.02,x+.03,1.30,z+.06,.024,'m#cfd8de')
    limb10(g,x+.03,1.30,z+.06,x-.06,1.24,z+.09,.020,'m#cfd8de')
    limb10(g,x+.15,1.20,z-.03,x+.22,1.26,z-.03,.02,'bean09')
    cyl10(g,x-.06,1.13,z+.09,.014,.20,'g#d9b06a')
    cyl10(g,x-.06,1.065,z+.09,.14,.03,'g#c98f52')
    g.cone(x-.06,1.095,z+.09,.075,.05,'g#f2e6d0')
  }else if(kind==='fish'){
    b(x,1.085,z,.38,.03,.24,'w#d5b47e')
    o(x-.03,1.135,z,.26,.09,.11,'m#68a5c2')
    b(x+.12,1.135,z,.09,.06,.02,'#4b86a4')
    b(x-.03,1.235,z,.25,.09,.018,'m#e2ebf0',0,.28)
    b(x+.13,1.27,z,.12,.035,.028,'w#4d3326',0,.28)
  }else if(kind==='meat'){
    b(x,1.08,z,.36,.02,.24,'w#b88752')
    s(x-.02,1.13,z,.24,.08,.16,'#d45d55')
    b(x+.02,1.25,z,.22,.13,.022,'m#dde5ea',0,.22)
    b(x+.15,1.285,z,.12,.035,.03,'w#3f2924',0,.22)
  }else if(kind==='tofu'){
    cyl10(g,x-.06,1.11,z,.20,.08,'w#9a683e')
    cyl10(g,x-.06,1.153,z,.16,.01,'#fff4dc')
    limb10(g,x+.14,1.34,z-.02,x-.02,1.26,z,.028,'w#8a5a34')
    b(x+.11,1.31,z,.09,.04,.08,'w#8a5a34',0,.4)
    cyl10(g,x-.03,1.215,z,.016,.11,'g#fff4dc')
  }else if(kind==='dry'){
    // 纸袋口 + 干货木勺
    b(x-.08,1.13,z,.22,.12,.18,'k#c9a26f')
    b(x-.08,1.192,z,.19,.006,.15,'#5b3c24')
    b(x+.10,1.25,z,.18,.04,.14,'w#b88752',0,-.25)
    for(let q=0;q<5;q++)o(x+.06+(q%3)*.035,1.29,z-.03+Math.floor(q/3)*.05,.035,.03,.035,q%2?'#d86c2c':'#7c3d24')
  }else if(kind==='veg'){
    for(let k=0;k<3;k++){
      const u=x+(k-1)*.06
      b(u,1.17,z+(k%2)*.03,.055,.22,.055,'#f0741b',0,(k-1)*.18)
      b(u,1.31,z+(k%2)*.03,.05,.10,.03,'u#4c8c3b',0,(k-1)*.4)
    }
    b(x,1.20,z+.005,.22,.035,.09,'k#d9be82')
  }else if(kind==='fruit'){
    cyl10(g,x,1.135,z,.30,.13,'k#c59858')
    cyl10(g,x,1.205,z,.31,.02,'w#9e6f38')
    for(const [dx,dz,c] of [[-.07,-.04,'#cc2c2b'],[.07,-.03,'#ff9c21'],[0,.06,'#86ad4a'],[-.06,.07,'#ee6631'],[.07,.06,'#d63238']])o(x+dx,1.25,z+dz,.12,.11,.12,c)
    limb10(g,x-.15,1.20,z,x,1.38,z,.022,'w#9e6f38')
    limb10(g,x+.15,1.20,z,x,1.38,z,.022,'w#9e6f38')
  }else if(kind==='chestnut'){
    cyl10(g,x,1.12,z,.26,.04,iron)
    limb10(g,x+.10,1.12,z,x+.24,1.22,z,.024,wColor())
    for(let q=0;q<8;q++){const a=q*.785;o(x+.07*Math.cos(a),1.20+(q%2)*.03,z+.07*Math.sin(a),.055,.05,.05,'g#964128')}
  }else if(kind==='diner'||kind==='upstairs'){
    b(x,1.082,z,.44,.024,.30,'w#b88752')
    placeAsset(g,'soupPot',x-.10,1.094,z,{scale:.208})
    cyl10(g,x+.11,1.14,z+.03,.12,.09,'g#f3ead2')
    if(kind==='upstairs'){
      // 二楼茶壶往小杯斟茶，水流与壶杯同在 Work
      cyl10(g,x+.10,1.22,z-.06,.14,.13,'g#2d6d67')
      limb10(g,x+.05,1.22,z+.01,x-.02,1.20,z+.04,.02,'g#2d6d67')
      cyl10(g,x-.02,1.15,z+.04,.012,.09,'g#c8964b')
    }
  }else if(kind==='candy'){
    b(x,1.078,z,.006,.14,.006,'w#d9b06a')
    cyl10(g,x,1.085,z,.14,.012,'g#e8962e','z')
    cyl10(g,x,1.145,z,.012,.11,'g#ffbf49')
    cyl10(g,x+.06,1.27,z,.13,.07,'m#c77b3d')
    limb10(g,x+.10,1.28,z,x+.24,1.31,z,.02,'m#c77b3d')
    limb10(g,x+.01,1.26,z,x,1.20,z,.016,'g#ffb43c')
  }else if(kind==='teahouse'){
    cyl10(g,x+.09,1.22,z-.04,.18,.15,iron)
    limb10(g,x+.03,1.22,z+.02,x-.05,1.25,z+.06,.022,iron)
    cyl10(g,x+.09,1.31,z-.04,.12,.02,iron)
    cyl10(g,x-.05,1.08,z+.06,.13,.02,'g#4f6d5a')
    cyl10(g,x-.05,1.13,z+.06,.11,.08,'g#e8dcc2')
    cyl10(g,x-.05,1.17,z+.06,.085,.01,'#5d8f46')
    cyl10(g,x-.05,1.205,z+.06,.012,.06,'#7ea65b')
  }else if(kind==='paper'){
    b(x,1.16,z,.28,.012,.24,'f#3d6282',.35,.38)
    b(x-.05,1.21,z+.02,.24,.012,.20,'f#d9a3b4',-.35,-.45)
    b(x+.06,1.27,z,.16,.012,.18,'f#fff1cd',0,.7)
    b(x-.07,1.27,z,.16,.012,.18,'f#e89032',0,-.7)
  }else if(kind==='greenhouse'){
    b(x,1.17,z,.018,.22,.018,'u#3b7d4c',0,.18)
    blossom10(g,x-.02,1.31,z,.10,'#e86a7c')
    b(x+.05,1.14,z+.04,.18,.012,.025,'m#d5dde2',.4,.3)
    b(x+.02,1.17,z-.03,.18,.012,.025,'m#d5dde2',-.4,-.25)
    cyl10(g,x+.11,1.11,z+.07,.05,.015,'m#c84b3a')
    cyl10(g,x+.12,1.12,z-.05,.05,.015,'m#c84b3a')
  }else if(kind==='konbini'){
    b(x-.08,1.12,z,.22,.10,.18,'#fff4dc')
    b(x-.08,1.12,z+.092,.20,.08,.01,'u#24573e')
    b(x+.12,1.16,z+.02,.18,.12,.14,'#d9a86c')
    b(x+.12,1.225,z+.02,.06,.01,.06,'p#e8c73a')
  }else if(kind==='toy'){
    b(x,1.15,z,.28,.12,.16,'p#b93238')
    cyl10(g,x+.03,1.22,z,.12,.22,'p#13716a','x')
    cyl10(g,x+.10,1.31,z,.05,.08,coal09)
    for(const qx of [-1,1])for(const qz of [-1,1])cyl10(g,x+qx*.09,1.115,z+qz*.09,.09,.03,coal09,'z')
    b(x-.16,1.20,z,.06,.02,.02,'m#e6ae52')
    b(x-.19,1.20,z,.02,.10,.08,'m#e6ae52')
  }else if(kind==='photo'){
    b(x,1.17,z,.24,.30,.012,'#fff8ec',0,.12)
    b(x,1.17,z+.008,.19,.23,.004,'#54748f',0,.12)
    b(x,1.11,z+.011,.15,.05,.004,'#d8b878',0,.12)
    b(x-.13,1.26,z+.03,.16,.012,.012,'m#d5dde2',.2,-.2)
    b(x-.11,1.23,z+.03,.16,.012,.012,'m#d5dde2',.2,.2)
  }else if(kind==='laundry'){
    b(x,1.08,z,.32,.03,.18,'m#d8e2ea')
    b(x,1.13,z,.26,.08,.15,'p#d95338')
    b(x,1.20,z,.18,.04,.04,'bean09')
    for(const q of [-1,1])b(x+q*.08,1.175,z,.03,.05,.04,'bean09')
    for(let k=0;k<4;k++)o(x-.10+k*.06,1.28+(k%2)*.05,z-.05,.08,.07,.08,'#f4f1ea')
  }
}
function wColor(){return 'w#6e4428'}

function clerkBuild10(g,def){
  const [,kind,n,apron,trim,hat,hatCol]=def
  // 小个子店员用脚踏台，保持双手与台面的相对高度。
  const lift=.75
  g.box(ROOM10_CX,ROOM10_YF+lift/2,ROOM10_CZ,1.20,lift,.82,'w#75412b')
  villager10(g,ROOM10_CX,ROOM10_YF+lift,ROOM10_CZ,0,n,{
    apron,trim,hat,hatCol,hands:[[-.14,1.12,.61],[.14,1.12,.61]]
  })
}

function stock10(g,id,x,z,q){
  const f=frame(g,x,z)
  if(id===28){
    for(let j=-1;j<=1;j++){
      const u=x+.587*j
      g.detail('tin',u,1.031,z,.524,.084,.524,'w#88563a')
      placeAsset(g,'pearls',u,1.073,z,{pink:j===1,scale:j===0?1.34:1.07})
    }
  }else if([8,10,18].includes(id)){
    g.detail('tin',x-.41,1.061,z,.428,.146,.428,green12)
    g.detail('plate',x-.41,1.152,z,.936,.096,.936,cream12)
    placeAsset(g,'shortcake',x-.41,1.158,z,{chestnut:id===18})
    goods07(f,id===18?9:id-6,2,.513,.992)
  }else if([12,13,14].includes(id))placeAsset(g,'produce',x,.992,z,{id})
  else if(id<18){
    for(const t of [-1,1])goods07(f,id-6,2+t,.494*t,.992)
  }else if(id===20){
    if(q<0){
      tin09(f,0,1.188,0,.83,.39,iron)
      tin09(f,0,1.396,0,.754,.054,'g#d96b1a')
      rod07(f,0,1.401,0,.54,1.987,.125,.049,wood09)
    }else for(let k=-2;k<=2;k++){
      const X=k*.327,H=1.885+.197*Math.cos(k*3)
      f.box(X,(H+.989)/2,0,.032,H-.989,.029,wood09)
      for(let j=0;j<8;j++)f.ball(X+.124*Math.cos(j*.785),H+.124*Math.sin(j*.785),0,.122,.122,.069,'g#ed842e')
      f.ball(X,H,.043,.176,.175,.073,'#cf3921')
    }
  }else if(id===26)bunch07(g,x,.992,z,q+2)
  else if(id===22||id===27){
    for(let j=0;j<5;j++)g.soft(x,1.064+j*.15,z,1.31,.156,.822,'f'+palette07[j],j*.065)
  }else if(id===18)goods07(f,9,3,0,.99)
  else if(id===24)goods07(f,4,2,0,.99)
  else for(const t of [-1,1])goods07(f,5,2+t,t*.474,.992)
}

function shopRooms10(add){
  for(let id=6;id<=29;id++){
    const path='Shops/Room'+id+'/',dining=id===19||id===29
    const accent=id<18?trades07[id-6]:id<24?hues09[id-7]:['#247d75','#24777e','#87455b','#346b95','#8f5042','#a53728'][id-24]
    const board=id<18?id-4:id<24?id+89:id===24?0:id===29?108:id-9
    const cafe=[7,8,10,11,18,19,21,28,29].includes(id)
    const wood=id===24?'#e3eee6':cafe?'w#783d2e':'w#925434'
    const baseTrim=id===24?'#17796a':bean09
    const def=ROOM10_DEF.find(r=>r[0]===id)
    add(path+'Shop',g=>{
      const {box:b,soft:s,ball:o}=g
      b(6,-.128,3.7,12.16,.282,7.57,baseTrim)
      for(let j=0;j<21;j++)b(6,.023,.178+j*.352,12,.064,.347,id===24?(j%2?'#e5e3d8':'#eae9dc'):j%3?'w#cb9562':'w#bf865c')
      // 原门垫（门位 x=1.32 不动）保留；删除门口两角花桶与原右侧错位的 x=4.933 地毯。
      s(1.32,.065,6.723,2.12,.026,1.036,'f'+accent)
      for(const z of [6.31,7.129])b(1.32,.083,z,1.989,.013,.034,ivory07)
      for(let j=0;j<5;j++)b(1.32+.243*(j-2),.09,6.72,.179,.013,.179,'#f7c565',.785)
      // 靠后墙展示架：左段原样保留，奶茶/茶/咖啡减少原重复罐，右端 x≤6.69 不伸进工作区。
      const end=dining?4.89:6.69
      b((end+.31)/2,1.364,.242,end-.31,2.66,.426,baseTrim)
      if(id===26||id===29){
        for(let k=0;k<3;k++){
          const x=(end+.31)/2+(k-1)*(end-.44)/3,w=(end-.65)/3
          b(x,1.153,.482,w,1.637,.107,id===29?iron:glaze09)
          b(x,1.196,.547,w-.163,1.373,.056,['#516d8b','#657ea3','#624666'][k])
          o(x+.272,1.548,.591,.277,.267,.033,'+fff1b5')
          for(let j=-1;j<=1;j++)o(x+j*w*.229,.772,.605,w*.445,.441+.225*Math.cos(k+j*7),.059,frost)
          if(id===29){
            b(x,1.012,.665,w,.061,.081,iron)
            for(let j=-2;j<=2;j++)b(x+j*.223,1.169,.667,.152,.137,.052,'+ffbc6c')
          }else star07(g,x-.244,1.446,.633,.156,ivory07)
        }
      }else if(id===19||id===20||id===18){
        b((end+.31)/2,.521,.66,end-.25,.924,.816,wood)
        for(let x=.99;x<end-.33;x+=1.143){
          tin09(g,x,1.244,.761,.792,.504,iron)
          tin09(g,x,1.521,.761,.843,.081,gold09)
          o(x,1.582,.761,.763,.226,.768,glaze09)
          o(x,1.721,.761,.166,.119,.18,baseTrim)
          for(let n=-2;n<=2;n++)b(x+n*.109,.676,1.077,.057,.206,.04,'+ff7618')
        }
        b((end+.31)/2,1.987,.568,end-.27,.12,.827,iron)
      }else if(id===25){
        for(let k=0;k<5;k++){
          const x=.97+1.27*k
          b(x,.537,.704,1.259,.903,.667,wood)
          mascot07(g,x,.991,.688,1.07,palette07[k])
        }
      }else if(id===24){
        for(let j=0;j<3;j++)placeAsset(g,'rack',1.43+2.074*j,.065,.827,{seed:j})
        for(const [y,h,c] of [[2.08,.135,accent],[2.213,.054,'#fc9438'],[2.43,.27,'+fffeee']])b(3.51,y,.53,6.28,h,.12,c)
      }else if(id===28)curatedShelf10(g,end,wood,'milktea')
      else if(id===7)curatedShelf10(g,end,wood,'tea')
      else if(id===11)curatedShelf10(g,end,wood,'coffee')
      else if(id!==27)for(let j=0;j<3;j++){
        const y=.289+j*.585
        s((end+.31)/2,y,.62,end-.24,.099,.784,wood)
        for(let k=0;k<Math.floor((end-.67)/.363);k++){
          const x=.602+.363*k,h=.28+.165*Math.sin(k*3+j*7+id)**2,c=palette07[(Math.floor(k/3)+j+id)%5]
          if([8,10,12,13,14,16,17].includes(id)){
            if(k%3===1)goods07(frame(g,x,.558),id-6,(j+Math.floor(k/3))%5,0,y+.059)
          }else if(id===22||id===24||id===9){
            b(x,y+.055+h/2,.623,.317,h,.28,c)
            b(x,y+.055+h/2,.771,.074,h,.032,glaze09)
          }else if(id===6||id===23){
            tin09(g,x,y+.171,.62,.276,.257,wood)
            leafSpray(g,x,y+.288,.62,.26,j+k,6)
            winterFlower(g,x,y+.412,.695,.25,k,.936,(k+j)%5)
          }else{
            tin09(g,x,y+.05+h/2,.62,.262,h,c)
            tin09(g,x,y+.062+h,.62,.239,.06,gold09)
            b(x,y+.228,.758,.172,.12,.019,ivory07)
          }
        }
      }
      b((end+.31)/2,2.42,.506,end-.31,.65,.33,'f'+accent)
      board06(g,board,(end+.31)/2,2.426,.719,2.33,.569)
      for(const x of [.59,end-.32])lantern06(g,x,2.418,.918,.769,id%2===1)
      if(dining){
        // 原楼梯入口、踏步、扶手与上/下楼牌坐标完全不变。
        for(let k=0;k<12;k++){
          const h=id===19?.202*(k+1):.112
          b(5.997,h/2,3.97-.276*k,1.38,h,.276,id===19?wood:coal09)
          b(5.997,h,4.072-.276*k,1.394,.043,.07,id===19?gold09:wood09)
          if(k%2===0)b(5.31,h+.414,3.97-.276*k,.071,.85,.071,baseTrim)
        }
        rod07(g,5.31,id===19?1.019:.879,4.1,5.31,id===19?3.32:.879,.86,.102,baseTrim)
        b(6.56,1.49,3.94,.067,1.59,.067,baseTrim)
        board06(g,id===19?86:87,6,2.274,3.99,1.348,.349)
        for(const z of [2.38,4.83]){
          const x=z<3?2.35:3.11
          tin09(g,x,.493,z,.318,.872,baseTrim)
          tin09(g,x,.924,z,1.626,.129,wood)
          placeAsset(g,'soupPot',x,.99,z,{yaw:.07})
          for(const u of [-1,1])placeAsset(g,'dishes',x+u*.42,.99,z+.403,{dinner:true,scale:.85,yaw:u*.71})
          for(let j=0;j<4;j++){
            if((j===0&&z>3)||(j===2&&z<3))continue
            const a=j*Math.PI/2
            tin09(g,x+1.054*Math.sin(a),.28,z+1.054*Math.cos(a),.544,.442,wood)
            tin09(g,x+1.054*Math.sin(a),.533,z+1.054*Math.cos(a),.586,.113,'f'+accent)
            if(j===2)placeAsset(g,'dishes',x,.99,z-.565,{yaw:Math.PI,scale:.86,dinner:true})
          }
        }
      }else if([6,9,16,17,23,25].includes(id)){
        // 只保留左半矮岛台（q=-1）原坐标；右半原岛台让位给通道、围桌与工作区。
        for(const q of [-1]){
          const x=3.5+q*1.444
          const flowers=id===6||id===23
          tin09(g,x,.364,3.39,1.392,.612,wood)
          tin09(g,x,.153,3.39,1.446,.082,gold09)
          tin09(g,x,.708,3.39,1.635,.113,flowers?'g#477a6b':oak07)
          for(let j=0;j<9;j++)tin09(g,x+.665*Math.cos(j*.698),.422,3.39+.665*Math.sin(j*.698),.144,.522,baseTrim)
          if(flowers){
            bunch07(g,x,.761,3.38,q+2)
            for(let j=0;j<8;j++){
              const X=x+.55*Math.sin(j*.785),Z=3.39+.55*Math.cos(j*.785)
              leafSpray(g,X,.76,Z,.334,j,6)
              winterFlower(g,X,.889,Z,.294,j*.785,.933,j%5)
            }
          }else if(id===25||id===9){
            mascot07(g,x,.76,3.39,1.429,q<0?pine:ruby07)
            for(const sign of [-1,1]){
              s(x+sign*.479,.916,3.666,.294,.306,.299,palette07[id%5])
              b(x+sign*.479,.916,3.666,.061,.312,.312,ivory07)
            }
          }else{
            placeAsset(g,'produce',x,.766,3.39,{id,scale:.82})
          }
        }
      }else{
        // 只保留左半柜台（q=-1）与原第 1 只吧凳坐标；右半柜台与原挡楼梯的吧凳撤掉。
        for(const q of [-1]){
          const x=3.5+q*1.036
          s(x,.483,3.366,2.042,.892,1.343,wood)
          for(let k=-3;k<=3;k++)b(x+k*.269,.499,4.041,.186,.758,.035,baseTrim)
          s(x,.929,3.366,2.066,.12,1.423,id===24?'#e6efe8':id===20?'#f7e4c9':'w#ba7849')
          stock10(g,id,x,3.366,q)
        }
        if(cafe){
          const x=3.49
          tin09(g,x,.29,4.597,.482,.49,baseTrim)
          tin09(g,x,.578,4.597,.577,.121,'f'+accent)
        }
        if(id===26){
          for(let k=0;k<3;k++)rod07(g,3.44,1.876,3.534,3.44+.5*Math.sin(2.094*k),.99,3.534+.45*Math.cos(2.094*k),.054,baseTrim)
          s(3.44,2.056,3.53,.985,.647,.633,iron)
          disk07(g,3.44,2.031,3.92,.488,.199,gold09)
          disk07(g,3.44,2.031,4.03,.384,.046,'g#204064')
        }
        if(id===27)for(let j=0;j<4;j++){
          const x=1.292+j*1.466
          s(x,.815,.85,1.335,1.531,.815,'#b2c6d0')
          disk07(g,x,.763,1.289,1.02,.112,iron)
          disk07(g,x,.763,1.36,.853,.06,'g#639fbe')
          b(x,1.396,1.294,.46,.097,.062,'+88fff8')
        }
      }
      // 右侧：专属工作区 + 五人围桌与五只圆凳。
      const kit={id,kind:def[1],accent,wood,style:id===24?'mint':['milktea','coffee','fish','meat','diner'].includes(def[1])?'steel':['tea','teahouse'].includes(def[1])?'tile':'wood'}
      placeAsset(g,'counter',9.5,0,1,kit)
      placeAsset(g,'kitchen',9.5,0,1,kit)
      placeAsset(g,'table',9.5,0,4.35,kit)
      if(id===24){
        for(const [y,h,c] of [[.63,.12,accent],[.73,.042,'#f08f35'],[2.65,.13,accent],[2.76,.041,'#f08f35']])
          b(9.51,y,y<1?2.022:.178,4.37,h,.03,c)
        b(9.51,2.94,.185,4.36,.284,.059,'+fffcee')
        board06(g,22,10.96,2.963,.248,.72,.292)
      }
    })
    // 店员与手中活计各自独立成层（两个节点、房间绝对坐标，方便主会话上下/左右驱动）。
    add(path+'Clerk',g=>placeAsset(g,'worker',ROOM10_CX,0,ROOM10_CZ,{id}))
    add(path+'Work',g=>workTool10(g,def[1],accent))
    for(const [wall,x,z,a] of [['Back',6,0,0],['West',0,3.7,Math.PI/2],['East',12,3.7,-Math.PI/2],['Front',6,7.4,Math.PI]]){
      add(path+wall,g=>{
        const f=frame(g,x,z,a),{box:b}=f
        if(wall==='Back'){
          b(0,1.7765,0,12.16,3.553,.15,id===24?'#f7f4e7':'#e7c39a')
          b(0,.497,.1135,12.1,.923,.077,wood)
          for(const h of [.173,.983,3.32])b(0,h,.138,12.1,.121,.126,baseTrim)
          for(const u of [-5.4,-3.6,-1.8,0,1.8,3.6,5.4])b(u,1.74,.135,.124,3.495,.12,baseTrim)
          return
        }
        if(wall!=='Front'){
          b(0,1.7765,0,7.42,3.553,.15,id===24?'#f7f4e7':'#e7c39a')
          b(0,.497,.091,7.41,.923,.077,wood)
          for(const h of [.173,.983,3.32])b(0,h,.111,7.39,.121,.126,baseTrim)
          for(let j=-2;j<=2;j++)b(1.79*j,1.74,.119,.124,3.495,.116,baseTrim)
          for(const q of [-1,1]){
            window10(f,q*1.788,1.98,.164,2.736,wood,false,true)
            for(let j=-2;j<=2;j++){
              const u=q*1.788+.505*j
              b(u,2.69,.437,.49,.51,.065,'f'+accent)
              b(u,2.507,.478,.459,.027,.031,gold09)
              f.ball(u,2.692,.487,.116,.116,.038,ivory07)
            }
            lantern06(f,q*2.972,2.44,.561,.801,cafe)
          }
          return
        }
        // 前墙真正分段嵌入门：门中心世界 x=1.32（局部 u=6-1.32=4.68），净宽 1.62、净高至 2.46 的门洞贯通。
        const du=6-1.32,hw=.81,uw=1.62,top=2.46,H=3.553
        const segs=[[-6.08,du-hw],[du+hw,6.08]] // 右大段（局部 u<3.87）与门左小垛（u>5.49）
        for(const [u0,u1] of segs){
          const um=(u0+u1)/2,sw=u1-u0
          b(um,H/2,0,sw,H,.15,id===24?'#f7f4e7':'#e7c39a')
          b(um,.5075,.11,sw,.905,.07,wood)
          b(um,.98,.11,sw,.04,.07,baseTrim)
        }
        b(du,(top+H)/2,0,uw,H-top,.15,id===24?'#f7f4e7':'#e7c39a')
        b(0,3.32,.125,12.1,.12,.10,baseTrim)
        for(const u of [3.41,.30,-2.70,-5.71,5.78])b(u,2.13,.132,.14,2.26,.114,baseTrim)
        for(const u of [1.8,-1.2,-4.2])window10(f,u,1.98,.137,2.3,wood,false,true)
        // 双面门框贴墙（背面 v=.075 平接），门洞净宽与净高不被门套侵占。
        for(const vc of [.0985,-.0985]){
          for(const q of [-1,1])b(du+q*(hw+.05),1.28,vc,.10,2.36,.047,baseTrim)
          b(du,2.515,vc,uw+.20,.11,.047,baseTrim)
        }
        // 两扇木门内开约 83°，贴门洞两侧伸入室内 z≈6.69，中央留出约 1.34m 直通道；无「请进」牌、无花盆。
        const ca=Math.cos(83*Math.PI/180),sa=Math.sin(83*Math.PI/180)
        doorLeaf10(f,du+hw-.035,.075,-ca,sa,.62,.10,2.30,wood,'g#ffe2a8')
        doorLeaf10(f,du-hw+.035,.075,ca,sa,.62,.10,2.30,wood,'g#ffe2a8')
      })
    }
  }
}
