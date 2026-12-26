// 进店共用局部坐标。仅对有室内的店铺产出房间。门心 x=1.32，家具尺寸见 shop_plan.gd。
// 柜台工具沿用旧锚点的工艺参数，放入房间时整体平移。店员改用脚底局部原点。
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

]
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
function workCounters10(g,accent,wood,style,id=16){
  const x0=7.55,x1=11.60,xm=(x0+x1)/2,w=x1-x0
  const topCol=style==='mint'?'#f7f5e7':style==='steel'?'m#b8c2c8':style==='tile'?'g#f0ece2':wood
  const panelCol=palette23(id).front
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
  g.box(xm,1.74,.383,w-.16,.04,.326,wood) // 中层架 y 1.72..1.76（顶 1.76）
  for(const x of [7.78,11.37])g.box(x,1.665,.30,.035,.11,.16,wood) // 托架底 1.61 高于背台器物
  // 背板按工艺分区。装价目牌的铺子、横向抽屉与出杯口各用不同正面。
  const hardware='m#e6b86b'
  const tiled=[12,14,24,27].includes(id),fabric=[6,8,20,21,22,23].includes(id)
  const drawers=[7,9,11,15,25,26].includes(id),cup=[11,21,28].includes(id)
  if([7,9,15,22].includes(id)){
    for(let i=0;i<10;i++){
      const x=xm+(i-4.5)*.361
      g.soft(x,2.287,.259,.312,.276,.112,wood)
      g.soft(x,2.288,.326,.211,.114,.033,hardware)
      g.box(x,2.291,.348,.171,.076,.016,'#fcdfad')
    }
  }else if(fabric||id===10){
    for(let k=-3;k<=3;k++){
      const x=xm+k*.498
      const height=.315+.087*(1.-Math.abs(k)*.31)
      g.soft(x,2.476-height/2,.303,.486,height,.044,'f'+accent)
      g.soft(x,2.522-height,.331,.472,.017,.011,'f#f7d599')
      if(k%2===0)g.ball(x,2.304,.34,.103,.103,.023,'#ffdfa1')
    }
  }else if(id!==16&&id!==17){
    g.soft(xm,2.274,.265,2.745,.36,.107,panelCol)
    for(let k=-2;k<=2;k++){
      const x=xm+k*.508
      g.soft(x,2.274,.325,.406,.216,.021,'#f9e6b3')
      g.box(x-.118,2.27,.343,.083,.11,.023,k%2?accent:'#c46d35')
      for(let j=0;j<2;j++)g.box(x+.067,2.303-j*.062,.347,.146-.036*j,.02,.023,'#80533e')
    }
  }else for(let k=-3;k<=3;k++){
    const x=xm+k*.426
    for(let q=0;q<2;q++)g.soft(x,2.305-q*.129,.269,.383,.101,.106,q?'w#875735':'w#ad7249')
    g.ball(x,2.184,.331,.057,.047,.047,hardware)
  }
  g.box(xm,.4575,1.76,w,.805,.48,wood)
  g.soft(xm,.89,1.76,w+.07,.06,.52,topCol)
  g.soft(xm,.829,2.002,w,.026,.021,hardware)
  if(tiled){
    for(let k=0;k<18;k++)for(let j=0;j<3;j++){
      const color=j===2&&k%3===0?panelCol:(k+j)%2?'g#e4e2cf':'g#fcf0d3'
      g.soft(xm+(k-8.5)*.222,.23+j*.229,2.012,.216,.223,.034,color)
    }
    g.soft(xm,.732,2.042,w,.067,.056,panelCol)
  }else if(fabric){
    g.soft(xm,.426,2.009,w-.05,.71,.034,panelCol)
    for(let j=0;j<12;j++){
      const x=xm+(j-5.5)*.327
      g.soft(x,.464,2.036,.32,.62,.037,'f'+accent)
      g.soft(x,.238,2.057,.32,.022,.008,'f#efd095')
      if(j%3===1){
        for(let i=0;i<5;i++)g.ball(x+.081*Math.sin(i*1.25664),.493+.081*Math.cos(i*1.25664),2.065,.087,.088,.021,ivory07)
        g.ball(x,.493,2.077,.084,.084,.033,hardware)
      }
    }
  }else if(drawers){
    const n=id===9||id===15?7:4,d=(w-.086)/n
    for(let k=0;k<n;k++)for(let j=0;j<2;j++){
      const x=xm+(k-(n-1)*.5)*d,y=.289+.349*j
      g.soft(x,y,2.018,d-.026,.328,.071,(k+j)%3?panelCol:wood)
      g.soft(x,y+.049,2.065,d*.446,.073,.047,hardware)
      g.soft(x,y-.049,2.047,d*.372,.082,.038,'k#ffdc9f')
    }
  }else{
    const n=id===13?4:id===28?3:5
    const d=(w-.05)/n
    for(let k=0;k<n;k++){
      const x=xm+(k-(n-1)*.5)*d
      g.soft(x,.449,2.009,d-.06,.677,.041,panelCol)
      if(id===16||id===17||id===10){
        for(let j=-2;j<=2;j++)g.soft(x+j*d*.166,.452,2.033,.041,.571,.026,wood)
      }else for(let q of [-1,1])g.soft(x+q*(d*.42-.01),.449,2.04,.028,.572,.041,hardware)
      for(let q of [-1,1])g.soft(x,.449+q*.292,2.041,d*.866,.029,.038,wood)
      g.soft(x+.23*d,.486,2.068,.047,.183,.056,hardware)
    }
  }
  if(cup)g.soft(xm,.776,1.986,w-.059,.022,.062,'+ffda96')
  g.box(xm,.09,2.002,w-.1,.07,.012,bean09)
  const trade=shopTrade10(id)
  if(trade)counterFrontTrim10(g,trade,wood)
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
  if(kind!=='laundry')backStock23(g,kind)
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
  }else if(kind==='coffee'){
    machine10(g,8.22,CT,1.74,.72,.58,.42,'m#c8d0d5','#7b3f2a')
    for(const x of [8.05,8.38]){cyl10(g,x,CT+.38,1.99,.09,.06,iron,'z');b(x,CT+.36,2.09,.035,.035,.16,bean09)}
    b(8.22,CT+.03,1.98,.58,.06,.14,'m#6f7982')
    cyl10(g,8.70,CT+.09,1.72,.22,.18,coal09);g.cone(8.70,CT+.32,1.72,.14,.26,'m#c8d0d5')
    for(const x of [10.48,10.84])bottle10(g,x,CT,1.74,.22,.36,'k#b88b58','#5e3a26')
    for(let k=0;k<3;k++)cyl10(g,11.24,CT+.05+k*.09,1.74,.17,.08,'g#f4ead6')
  }else if(kind==='tea'){
    // 黄铜戥秤与焙茶炉、茶海品茗杯
    b(8.12,CT+.02,1.74,.36,.04,.24,wood);b(8.12,CT+.24,1.74,.03,.44,.03,'m#e6ae52');b(8.12,CT+.46,1.74,.40,.025,.025,'m#e6ae52')
    for(const q of [-1,1]){cyl10(g,8.12+q*.17,CT+.34,1.74,.14,.02,gold09);limb10(g,8.12+q*.17,CT+.45,1.74,8.12+q*.17,CT+.35,1.74,.008,gold09)}
    b(8.68,CT+.10,1.74,.34,.20,.34,'k#5a3c32');cyl10(g,8.68,CT+.28,1.74,.26,.16,iron)
    for(let k=0;k<3;k++)cyl10(g,10.45+k*.22,CT+.045,1.78,.13,.09,'g#f4ead6')
    b(11.22,CT+.03,1.74,.34,.06,.26,'w#c49a64')
  }else if(kind==='bakery'){
    // 揉面案板已在台面，面粉袋、发酵篮、醒发烤盘与擀面杖
    s(8.0,CT+.20,1.72,.34,.40,.26,'#eadec6');b(8.0,CT+.405,1.72,.20,.02,.16,'w#b99362')
    for(const x of [8.48,8.86]){cyl10(g,x,CT+.10,1.74,.28,.20,'k#c49b64');cyl10(g,x,CT+.205,1.74,.29,.03,'w#9e7444')}
    b(10.86,CT+.015,1.74,.90,.03,.40,'m#aeb8bf')
    for(let k=0;k<3;k++)placeAsset(g,'milkLoaf',10.588+k*.272,CT+.03,1.74,{scale:.632,dark:k===1,cut:k===2})
    cyl10(g,8.3,CT+.04,1.94,.07,.44,'w#c9975a','x') // 横擀面杖（轴线 X）
  }else if(kind==='greenhouse'){
    // 苗床摆在浅锌盘里，另一端留一把黄铜喷壶。
    b(8.394,CT+.017,1.761,1.351,.034,.423,'m#718b83')
    for(let i=0;i<4;i++)placeAsset(g,'nurseryPot',7.91+.325*i,CT+.034,1.757,{scale:.718,bloom:i===2,color:'g#b45b3e',yaw:i*.703})
    g.detail('kettle',10.742,CT+.156,1.766,.333,.312,.306,'m#a87543')
    limb10(g,10.627,CT+.11,1.757,10.396,CT+.361,1.751,.04,'m#d09c4a')
    g.detail('ring',10.918,CT+.169,1.771,.217,.04,.214,'m#a87543',0,Math.PI*.5)
    tin09(g,10.742,CT+.34,1.766,.114,.066,'m#d09c4a')
    placeAsset(g,'nurseryPot',11.29,CT,1.764,{scale:.897,bloom:true})
  }else if(kind==='flower'){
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
  }else if(kind==='wagashi'){
    for(const [x,c] of [[7.95,'#d97b8c'],[8.22,'#7fa66a'],[8.50,'#f3dfae']]){cyl10(g,x,CT+.07,1.74,.20,.14,c);blossom10(g,x,CT+.16,1.74,.07,c)}
    for(const x of [10.45,10.78]){b(x,CT+.05,1.74,.26,.10,.20,'w#b98652');cyl10(g,x,CT+.105,1.74,.10,.01,'#6e4428')}
    // 竹蒸笼两屉带盖（左侧后方 z 收在主台面内）
    for(let p=0;p<2;p++)cyl10(g,8.75,CT+.07+p*.14,1.56,.34,.14,'k#d4b378')
  }else if(kind==='goods'){
    // 算盘、牛皮纸卷架、麻绳球与包装纸盒
    b(8.12,CT+.08,1.72,.52,.16,.05,bean09)
    for(let r=0;r<3;r++)for(let k=0;k<5;k++)b(7.96+k*.08,CT+.04+r*.045,1.755,.045,.025,.015,'#d8a54c')
    cyl10(g,8.68,CT+.13,1.74,.22,.26,'k#c9a26f');cyl10(g,8.68,CT+.13,1.74,.25,.03,ruby07)
    for(const [x,h] of [[10.45,.22],[10.95,.32]]){b(x,CT+h/2,1.74,.34,h,.28,'k#c49b6b');b(x,CT+h/2,1.885,.03,h,.01,'f#b63232')}
  }else if(kind==='fish'){
    // 碎冰鲜鱼台与鱼箱
    s(8.12,CT+.05,1.74,.80,.10,.46,'#dff4f8')
    for(const [x,z] of [[7.94,1.68],[8.24,1.78],[8.58,1.70]]){
      o(x,CT+.14,z,.30,.12,.12,'m#5f9bb8');b(x+.17,CT+.14,z,.10,.09,.02,'#4c809c');o(x-.10,CT+.17,z+.05,.025,.025,.02,navy07)
    }
    crate10(g,10.85,CT,1.74,.66,.44,.32,'#2c7b8c')
    for(let k=0;k<3;k++)o(10.72+k*.14,CT+.26,1.74,.12,.12,.18,'#d7edf4')
  }else if(kind==='meat'){
    // 厚木墩、铁挂钩横梁与包肉纸
    cyl10(g,8.10,CT+.11,1.74,.56,.22,'w#9a663e')
    b(10.65,CT+.04,1.74,.62,.08,.40,'w#c49b6b')
    for(const x of [10.45,10.85])s(x,CT+.15,1.74,.22,.14,.18,'#c44e48')
    b(8.55,CT+.16,1.70,.24,.32,.26,'m#9aa5ad');b(8.55,CT+.34,1.70,.28,.04,.28,iron)
  }else if(kind==='tofu'){
    // 小石磨 + 接浆桶 + 豆袋与木框豆腐
    cyl10(g,8.05,CT+.06,1.74,.50,.12,'#7f858c')
    cyl10(g,8.05,CT+.20,1.74,.44,.16,'#9a9fa5')
    b(8.22,CT+.22,1.80,.16,.03,.04,'w#6e4428')
    cyl10(g,8.72,CT+.16,1.74,.32,.32,'w#9a683e')
    cyl10(g,8.72,CT+.325,1.74,.27,.01,'#fff4dc')
    crate10(g,10.80,CT,1.74,.66,.42,.24,'w#b88652')
    for(const x of [10.64,10.96])b(x,CT+.16,1.74,.26,.10,.30,'#fbf6e8')
  }else if(kind==='dry'){
    for(const [x,c] of [[8.0,'#8f5b34'],[8.42,'#d86c2c'],[8.84,'#c9a45c']]){
      s(x,CT+.14,1.74,.32,.28,.30,'k#b89462')
      cyl10(g,x,CT+.29,1.74,.26,.02,c)
      for(let q=0;q<4;q++)o(x+.06*Math.cos(q*1.6),CT+.32,1.74+.06*Math.sin(q*1.6),.06,.04,.06,c)
    }
    for(let k=0;k<3;k++){const x=10.45+k*.36;cyl10(g,x,CT+.09,1.74,.28,.18,'k#c9a86c');b(x,CT+.19,1.74,.26,.02,.26,'w#7b5236')}
  }else if(kind==='veg'||kind==='fruit'){
    // 留空两个柜段给店员，包装纸只在右手一侧。后架的大小篮错落，柜面不再叠放旧箱子。
    const veg=kind==='veg'
    for(const [i,x] of [8.002,8.719].entries()){
      placeAsset(g,veg?['winterCarrots','winterCabbage'][i]:'winterFruit',x,CT,1.764,{scale:.76,yaw:i*.713})
    }
    placeAsset(g,'marketScale',10.511,CT,1.752,{scale:.604,accent,reading:veg?.14:.67})
    for(let j=0;j<4;j++)s(11.193,CT+.019+.038*j,1.767,.463,.038,.307,'k#deb984',.068*j)
    g.detail('spindle23',11.163,CT+.235,1.746,.19,.167,.19,'k#d9b876')
    for(let j=0;j<3;j++)g.detail('ring',11.163,CT+.193+.043*j,1.746,.197,.019,.197,'k#a47347')
    for(const [i,x] of [8.021,8.67,10.526,11.13].entries()){
      placeAsset(g,veg?['winterMushroom','winterCarrots','winterCabbage'][i%3]:'winterFruit',x,BT,.394,{scale:.536,yaw:.21*i})
    }
  }else if(kind==='chestnut'){
    // 主台小炒锅演示灶 + 麻袋栗子与纸包
    b(8.05,CT+.07,1.74,.58,.14,.48,'#8f4a34')
    b(8.05,CT+.09,1.985,.26,.07,.012,'+ff7a1c')
    cyl10(g,8.05,CT+.19,1.74,.46,.12,iron)
    for(let q=0;q<12;q++){const a=q*2.4,r=.15*Math.sqrt(q/12);o(8.05+r*Math.cos(a),CT+.27,1.74+r*Math.sin(a),.08,.07,.075,'g#964128')}
    for(const x of [10.48,10.94]){s(x,CT+.17,1.74,.36,.34,.32,'k#b89462');for(let q=0;q<4;q++)o(x-.08+q*.05,CT+.35,1.74,.07,.06,.07,'#7c3d24')}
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
  }else if(kind==='teahouse'){
    // 风炉铁壶、茶釜、茶碗与茶挂卷轴（卷轴挂在中层架下方的背板区会碰器物，故放在中层架上做立轴画筒）
    b(8.05,CT+.07,1.74,.34,.14,.34,'k#8f857c')
    cyl10(g,8.05,CT+.28,1.74,.30,.28,iron)
    b(8.05,CT+.47,1.74,.24,.03,.03,bean09)
    for(const x of [10.45,10.80,11.15]){cyl10(g,x,CT+.07,1.74,.20,.14,'g#4f7a68');cyl10(g,x,CT+.145,1.74,.15,.01,'g#5d8f46')}
  }else if(kind==='paper'){
    // 裁纸台、彩纸叠、纸卷与纸鹤串
    b(8.10,CT+.015,1.74,.60,.03,.40,'w#c89b64')
    b(8.10,CT+.20,1.56,.56,.02,.04,'m#cfd6dc')
    for(let k=0;k<6;k++)b(8.68,CT+.01+k*.02,1.74,.30,.02,.24,palette07[k%5])
    for(let k=0;k<3;k++)cyl10(g,10.42+k*.20,CT+.22,1.72,.13,.44,['#d9a3b4','#5889b6','#e89032'][k])
    for(let k=0;k<5;k++){const x=8.2+k*.68;b(x,HT+.13,.32,.12,.10,.10,palette07[k]);b(x-.07,HT+.15,.32,.10,.02,.14,palette07[k],0,.45);b(x+.07,HT+.15,.32,.10,.02,.14,palette07[k],0,-.45)}
  }else if(kind==='photo'){
    // 放大机、显影三盘与红安全灯
    b(8.05,CT+.02,1.74,.44,.04,.36,coal09)
    b(8.05,CT+.32,1.60,.035,.60,.035,'m#c8d0d5')
    b(8.05,CT+.46,1.74,.28,.18,.26,iron)
    cyl10(g,8.05,CT+.34,1.76,.11,.08,iron)
    for(let k=0;k<3;k++)b(10.40+k*.34,CT+.03,1.74,.28,.06,.36,['#4a3d3c','#6e4438','#d8cfc0'][k])
  }else if(kind==='laundry'){
    // 27 号专属洗涤背柜：下层洗涤剂、中层柔顺剂、上层香氛瓶，替代通用背台器物。
    // 柜体立在柜台后的墙前（x∈[8.415,10.745]，z≤.695），躲开店员站位 z≥.72 与营业动线。
    const rack='m#98b9bf',shelf='m#cbdede',dark='m#435567',lake='p#478fa4'
    b(9.58,.117,.42,2.32,.124,.5,dark)
    b(9.58,.95,.2,2.32,1.5,.05,rack)
    for(const q of [-1,1])b(9.58+q*1.135,.95,.42,.06,1.5,.5,rack)
    for(const y of [.62,1.06,1.5])b(9.58,y,.42,2.24,.035,.46,shelf)
    b(9.58,1.805,.42,2.36,.05,.5,dark)
    b(9.58,.2,.695,2.32,.07,.024,lake)
    // 下层：大桶洗涤剂四瓶（瓶嘴压盖+白标）与一叠备用毛巾。
    for(const [x,col] of [[8.72,'p#39728a'],[9.04,'p#65afbe'],[9.36,'p#34748d'],[9.68,'f#fff1d5']]){
      bottle10(g,x,.6375,.4,.17,.36,col)
      b(x+.1,.86,.48,.045,.05,.09,dark)
      b(x,.75,.489,.1,.16,.006,'#fff6e2')
    }
    for(let j=0;j<3;j++)s(10.35,.6375+.026+j*.045,.4,.4,.046,.3,['f#fff2dc','f#e8f4f8','p#d6e6e9'][j])
    // 中层：柔顺剂三瓶（黄铜顶盖）与皂粉盒两叠。
    for(const [x,col] of [[8.8,'f#e8b4c8'],[9.14,'f#ce4850'],[9.48,'p#9a8fc4']]){
      bottle10(g,x,1.0775,.4,.14,.3,col)
      b(x,1.22,.4,.05,.06,.055,dark)
    }
    for(const [x,col] of [[10.2,'p#e7f1ee'],[10.5,'f#f4c19a']]){
      b(x,1.1875,.4,.24,.22,.2,col)
      b(x,1.2375,.5,.16,.1,.008,lake)
    }
    // 上层：香氛小瓶五支与手工皂两块。
    for(let k=0;k<5;k++)bottle10(g,8.72+k*.19,1.5175,.4,.09,.18,['g#d9a43c','f#fff4dc','p#34748d','f#e8a2a2','g#7fb0a8'][k])
    for(const [x,col] of [[10.2,'f#fff2dc'],[10.36,'p#d6b28a']])b(x,1.5375,.4,.15,.04,.1,col)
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
  }else if(kind==='toy'){
    // 木工台小轨道圈与发条玩具、油漆罐与齿轮
    const cx=8.15,cz=1.74
    for(let k=0;k<10;k++){
      const a=k*Math.PI/5,a2=(k+1)*Math.PI/5
      limb10(g,cx+.24*Math.cos(a),CT+.02,cz+.16*Math.sin(a),cx+.24*Math.cos(a2),CT+.02,cz+.16*Math.sin(a2),.018,bean09)
      b(cx+.20*Math.cos(a),CT+.01,cz+.13*Math.sin(a),.03,.02,.05,wood09,a)
    }
    for(const x of [10.45,10.78,11.11]){cyl10(g,x,CT+.08,1.74,.16,.16,palette07[Math.round(x*3)%5]);cyl10(g,x,CT+.17,1.74,.13,.02,gold09)}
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
    // 微敞牛皮纸小袋装带叶胡萝卜：袋底 1.063，袋身在 y=1.12 截面正中 (x,z)、外宽 .146、外深 .115，双手搭在袋身两侧。
    const w=.146,d=.115,t=.004,yc=1.1025,hh=.067,lipH=.024,tilt=.22
    b(x,1.066,z,w,.006,d,'k#c9a26f') // 袋底 1.063..1.069，内底 1.069
    for(const q of [-1,1]){
      b(x+q*(w/2-t/2),yc,z,t,hh,d-2*t,'k#c9a26f') // 左右竖壁
      b(x,yc,z+q*(d/2-t/2),w,hh,t,'k#c9a26f') // 前后竖壁
      b(x+q*(.071+.012*Math.sin(tilt)),1.134+.012*Math.cos(tilt),z,.107,lipH,t,'k#d8b482',q*Math.PI/2,tilt) // 两侧外翻袋口
      b(x,1.134+.012*Math.cos(tilt),z+q*(.0555+.012*Math.sin(tilt)),w,lipH,t,'k#d8b482',0,q*tilt) // 前后外翻袋口
    }
    // 根尖入袋（内底 1.069 上方 3mm），最粗肩径 .1026 小于内腔深 .107 不蹭袋壁，橙肩与叶缨露在袋口上方。
    placeAsset(g,'handCarrot',x,1.072,z,{scale:.43,yaw:.35})
  }else if(kind==='fruit'){
    placeAsset(g,'winterFruit',x,1.066,z+.021,{scale:.527})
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

function clerkBuild10(g,def,rigged=false){
  const [,kind,n,apron,trim,hat,hatCol]=def
  villager10(g,ROOM10_CX,0,ROOM10_CZ,0,n,{
    apron,trim,hat,hatCol,rigged,hands:rigged?[]:[[-.14,.315,.61],[.14,.315,.61]]
  })
}
function sleeves23(g,n){
  const k=.64*villagers06[n%6][4]*(n>=6&&n%3===0?.9:1),dress=['#9e4439','#336f6d','#ae454a','#52809a','#687e51','#a64632'][n%6]
  for(const q of [-1,1]){
    limb10(g,q*.43*k,.002+.538*k,.06,q*.26,.31,.275,.13,dress)
    limb10(g,q*.26,.31,.275,q*.14,.315,.61,.115,dress)
    g.ball(q*.14,.315,.61,.165,.16,.165,villagers06[n%6][1])
  }
}
function counterKit23(id){
  const accent=id<18?trades07[id-6]:id<24?hues09[id-7]:['#247d75','#24777e','#87455b','#346b95','#8f5042'][id-24]
  const kind=ROOM10_DEF.find(r=>r[0]===id)[1]
  const style=id===24?'mint':['milktea','coffee','fish','meat','laundry'].includes(kind)?'steel':['tea','teahouse','tofu'].includes(kind)?'tile':'wood'
  return {accent,kind,style,wood:palette23(id).cabinet}
}

// 三大业态：餐饮现吃、茶饮花艺、杂货工坊。其余生鲜糖果铺保持原样，不上这套识别色。
function shopTrade10(id){
  if([8,10,11,18].includes(id))return 'dining'
  if([6,7,21,23,28].includes(id))return 'teafleur'
  if([9,14,15,22,24,25,26].includes(id))return 'craft'
  return ''
}
const TRADE_DECK10={
  dining:{cloth:'#b4452f',lace:'#ecd9ae',stitch:'#f2dcb0',wood:'w#ad7249'},
  teafleur:{cloth:'#4d7c62',lace:'#f4e6c6',stitch:'#e7b23c',wood:'w#c49a64'},
  craft:{cloth:'#44577d',lace:'#c9973f',stitch:'#dbc69f',wood:'w#c9a86f'}
}
// 柜台前端挂饰：餐饮挂三块小菜牌，茶饮花艺挂花枝与藤环，杂货工坊挂牛皮纸牌与麻线团。
// 只贴在柜台正面外 1~2cm（z≥2.099），不进碰撞带外的结账位，也不动柜台柜身。
function counterFrontTrim10(g,trade,wood){
  const s=TRADE_DECK10[trade],xm=9.575,string='k#c9a86f',mark='m#8a6a48'
  if(trade==='dining'){
    for(const [off,h] of [[-1.25,.62],[0,.58],[1.25,.64]]){
      const x=xm+off
      for(const q of [-1,1])g.box(x+q*.06,(.82+h)/2,2.104,.009,.82-h,.009,string)
      g.soft(x,h-.08,2.106,.2,.16,.014,s.wood)
      g.box(x,h-.03,2.114,.14,.016,.004,'#f7ecd7')
      g.box(x,h-.062,2.114,.1,.01,.004,'#f7ecd7')
      g.box(x,h+.005,2.106,.06,.02,.016,'m#e6ae52')
    }
  }else if(trade==='teafleur'){
    for(const off of [-1.25,1.25]){
      const x=xm+off
      g.box(x,.74,2.104,.01,.17,.01,string)
      limb10(g,x,.66,2.103,x+.05,.8,2.103,.014,'u#2e6b47')
      blossom10(g,x+.055,.82,2.106,.045,'#e86a7c')
      blossom10(g,x-.02,.7,2.106,.035,'#f2c14e')
    }
    g.detail('ring',xm,.62,2.104,.2,.018,.2,'u#7a8f52',0,Math.PI/2)
    for(let k=0;k<3;k++)blossom10(g,xm+(k-1)*.07,.62+(k%2)*.05,2.112,.03,['#e86a7c','#fff0d0','#f2c14e'][k])
  }else{
    for(const [off,h] of [[-1.25,.6],[1.25,.68]]){
      const x=xm+off
      g.box(x,(.82+h)/2,2.104,.009,.82-h,.009,string)
      g.soft(x,h-.055,2.106,.17,.11,.012,'k#dbc69f')
      g.ball(x,h-.005,2.106,.014,.014,.014,mark)
      g.box(x,h-.07,2.113,.1,.012,.004,mark)
    }
    g.box(xm,.72,2.104,.01,.2,.01,string)
    g.ball(xm,.6,2.108,.08,.08,.06,'k#d8b482')
    for(let k=0;k<4;k++)g.box(xm+.02*Math.sin(k*2.1),.6,2.14,.012,.02,.05,k%2?'k#e3ce9e':'k#c9a86f',0,.4*k)
  }
}
// 桌布/桌面器物与凳垫：紧跟 streetTable 之后追加，桌心器物、凳位与碰撞坐标一律不动。
// 垂布贴桌板内侧下挂，凳垫完全沿用 shop_plan.STOOLS 的固定偏移，只换三大业态的垫色与缉线。
function tradeTableTrim10(g,desk,id,trade){
  const s=TRADE_DECK10[trade]
  for(const q of [-1,1]){
    g.soft(desk,.768,4.62+q*.499,2.916,.088,.014,s.cloth)
    g.box(desk,.729,4.62+q*.5035,2.916,.01,.008,s.lace)
  }
  if(trade==='dining'){
    // 格纹垂帘 + 餐桌两端调味瓶与折好的餐巾。
    for(let k=-6;k<=6;k++)for(const q of [-1,1])
      g.box(desk+k*.21,.768,4.62+q*.5055,.016,.08,.006,s.lace)
    cyl10(g,desk-1.415,.8765,4.585,.05,.09,'g#f2eee8')
    cyl10(g,desk-1.415,.9255,4.585,.036,.014,'w#ad7249')
    cyl10(g,desk-1.415,.8765,4.665,.05,.09,'w#ad7249')
    cyl10(g,desk-1.415,.9255,4.665,.036,.014,'g#f2eee8')
    g.soft(desk+1.415,.8425,4.62,.19,.022,.15,s.lace)
    g.box(desk+1.415,.8435,4.62,.15,.006,.11,'#e2cba0')
  }else if(trade==='teafleur'){
    // 蕾丝垂帘缀小花 + 一端细颈瓶插花、一端叠好的亚麻巾。
    for(let k=-4;k<=4;k++)for(const q of [-1,1])
      blossom10(g,desk+k*.32,.735,4.62+q*.5075,.026,k%2?'#f2e3c2':'#e7b23c')
    cyl10(g,desk-1.415,.8965,4.62,.055,.13,'g#e9f2ee')
    limb10(g,desk-1.415,.965,4.62,desk-1.375,1.03,4.6,.008,'u#2e6b47')
    blossom10(g,desk-1.37,1.04,4.6,.032,'#e86a7c')
    g.soft(desk+1.415,.8425,4.62,.19,.022,.15,'#f4e6c6')
    g.box(desk+1.415,.8355,4.62,.19,.006,.15,'#d9b98a')
  }else{
    // 靛蓝垂帘压芥末色带与缝线 + 一端木牌卡、一端麻线团。
    for(const q of [-1,1])g.box(desk,.752,4.62+q*.5075,2.916,.02,.005,s.lace)
    for(let k=-7;k<=7;k++)for(const q of [-1,1])
      g.box(desk+k*.2,.752,4.62+q*.5115,.05,.008,.004,'#f2e3c2')
    g.soft(desk-1.415,.8865,4.62,.11,.11,.012,s.wood,0,-.12)
    g.box(desk-1.412,.89,4.627,.07,.05,.004,'#8a6a48')
    g.ball(desk+1.415,.865,4.62,.07,.07,.05,'k#d8b482')
    g.box(desk+1.415,.862,4.645,.02,.016,.09,'k#e3ce9e',0,.5)
  }
  const pads=[[.63,-1.03],[-.63,-1.03],[-1.2,1.03],[1.2,1.03],[0,1.03]]
  const square=[8,14,21].includes(id)
  for(const [dx,dz] of pads){
    const x=desk+dx,z=4.62+dz
    if(square){
      g.soft(x,.4795,z,.46,.016,.42,s.cloth)
      g.box(x,.4885,z,.34,.006,.01,s.lace)
      g.ball(x,.4925,z,.05,.012,.05,s.stitch)
    }else{
      tin09(g,x,.4835,z,.44,.014,s.cloth)
      g.detail('ring',x,.49,z,.42,.008,.42,s.lace)
      g.ball(x,.4945,z,.06,.012,.06,s.stitch)
    }
  }
}

function shopRooms10(add,rooms,washers){
  for(const [id,cx,desk,...stands] of rooms){
    if(id===19)continue
    const path='Shops/Room'+id+'/'
    const {accent,wood,style,kind}=counterKit23(id)
    const board=id<18?id-4:id<24?id+89:id===24?0:id-9
    const cafe=[7,8,10,11,18,21,28].includes(id)
    const dye=palette23(id),baseTrim=dye.trim
    const def=ROOM10_DEF.find(r=>r[0]===id)
    const kit={id,cx,accent,wood,style,board,kind,front:dye.front}
    add(path+'Shop',g=>{
      shopFloor23(g,kit,baseTrim)
      if(id===27)dealer27(g,kit,washers)
      else shopWall23(g,kit)
      const bar=frame(g,cx-ROOM10_CX,0)
      if(id===27)press27(bar)
      else workCounters10(bar,accent,wood,style,id)
      workEquip10(bar,kind,accent,wood)
      // 踏台固定不动，两级踏步沉在后柜之间。
      const q=cx>6?-1:1
      g.box(cx,.43,ROOM10_CZ,1.19,.75,.815,'w#75412b')
      for(const k of [1,2]){
        const h=.75-.25*k
        g.soft(cx+q*(.445+.30*k),ROOM10_YF+h/2,ROOM10_CZ,.30,h,.81,'w#945c3a')
      }
      if(desk)placeAsset(g,'streetTable',desk,ROOM10_YF,4.62,kit)
      const trade=shopTrade10(id)
      if(desk&&trade)tradeTableTrim10(g,desk,id,trade)
      if(id===27)linenStation27(g,kit,stands)
      else stands.forEach((stand,i)=>shopIsland23(g,kit,stand,i))
    })
    add(path+'Ceiling',g=>shopCeiling23(g,kit))
    shopLamps23(add,path,kit,desk,stands)
    add(path+'Clerk',g=>clerkBuild10(frame(g,-ROOM10_CX,-ROOM10_CZ),def,true))
    add(path+'Clerk/Sleeves',g=>sleeves23(g,def[2]))
    add(path+'Work',g=>workTool10(frame(g,cx-ROOM10_CX,0),kind,accent))
    for(const [wall,x,z,a] of [['Back',6,0,0],['West',0,3.7,Math.PI/2],['East',12,3.7,-Math.PI/2],['Front',6,7.4,Math.PI]]){
      add(path+wall,g=>{
        const f=frame(g,x,z,a),{box:b}=f
        if(wall==='Back'){
          b(0,1.7765,0,12.16,3.553,.15,dye.wall)
          b(0,.497,.1135,12.1,.923,.077,wood)
          for(const h of [.173,.983,3.32])b(0,h,.138,12.1,.121,.126,baseTrim)
          for(const u of [-5.4,-3.6,-1.8,0,1.8,3.6,5.4])b(u,1.74,.135,.124,3.495,.12,baseTrim)
          return
        }
        if(wall!=='Front'){
          b(0,1.7765,0,7.42,3.553,.15,dye.wall)
          b(0,.497,.091,7.41,.923,.077,wood)
          for(const h of [.173,.983,3.32])b(0,h,.111,7.39,.121,.126,baseTrim)
          for(let j=-2;j<=2;j++)b(1.79*j,1.74,.119,.124,3.495,.116,baseTrim)
          for(const q of [-1,1]){
            shopGlazing23(f,kit,q)
            if([8,9,14,15,18,20,22,25].includes(id))lantern06(f,q*2.972,2.44,.561,.801,cafe)
          }
          return
        }
        // 前墙真正分段嵌入门：门中心世界 x=1.32（局部 u=6-1.32=4.68），净宽 1.62、净高至 2.46 的门洞贯通。
        const du=6-1.32,hw=.81,uw=1.62,top=2.46,H=3.553
        const segs=[[-6.08,du-hw],[du+hw,6.08]] // 右大段（局部 u<3.87）与门左小垛（u>5.49）
        for(const [u0,u1] of segs){
          const um=(u0+u1)/2,sw=u1-u0
          b(um,H/2,0,sw,H,.15,dye.wall)
          b(um,.5075,.11,sw,.905,.07,wood)
          b(um,.98,.11,sw,.04,.07,baseTrim)
        }
        b(du,(top+H)/2,0,uw,H-top,.15,dye.wall)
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
