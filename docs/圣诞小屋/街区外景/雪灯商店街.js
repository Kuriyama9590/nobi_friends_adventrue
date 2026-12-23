// 每个局部店面朝 +Z，柜台、招牌与檐口在同一局部坐标系下旋转。
function frame(g,x,z,a=0){
  const ca=Math.cos(a),sa=Math.sin(a)
  const lift=fn=>(u,y,v,w,h,d,c,r=0,t=0)=>fn(x+ca*u+sa*v,y,z+ca*v-sa*u,w,h,d,c,a+r,t)
  return {box:lift(g.box),soft:lift(g.soft),ball:lift(g.ball),gable:lift(g.gable),
    cone:(u,y,v,...p)=>g.cone(x+ca*u+sa*v,y,z+ca*v-sa*u,...p),
    detail:(name,...p)=>lift((...q)=>g.detail(name,...q))(...p)}
}
// 凹入门洞共用尺寸。约定门面局部 +v 朝向街外、内退为 -v；z 为外侧门套前沿所在局部 v。
// 调用方只需保证矩形 cutU×cutY×cutV 内无墙体、窗台或展品：门套三箱恰好填满门洞边槽，净宽 w、净高 h 完全贯通。
function doorCut10(x,z,w,h,opt={}){
  const y0=opt.y0===undefined?.05:opt.y0,j=.11,head=opt.head||.12,hw=w/2
  const innerV=opt.innerV===undefined?z-.34:opt.innerV,vestD=opt.vestD===undefined?1.2:opt.vestD
  const vBack=innerV-vestD,holeW=w+2*j,topY=y0+h+head
  const lw=vestD>.4?Math.max(.3,Math.min(opt.leafW||.64,w*.42,(vestD-.42)/.99)):Math.min(opt.leafW||.62,w*.42)
  return {x,z,w,h,hw,j,head,y0,innerV,vestD,vBack,holeW,topY,lw,
    holeU0:x-holeW/2,holeU1:x+holeW/2,clearU0:x-hw,clearU1:x+hw,cutV0:vBack-.12,cutV1:z}
}
// 一扇沿铰点开进室内的门扇。dirU/dirV 为从铰点指向门扇自由端的局部单位方向，不侵入铰链所在侧门框。
function doorLeaf10(f,uh,vh,dirU,dirV,lw,y0,lh,wood,glass){
  const n=Math.hypot(dirU,dirV)||1,exU=dirU/n,exV=dirV/n,ezU=-exV,ezV=exU
  const r=Math.atan2(-exV,exU),th=.05,st=.068,brass='m#e6ae52'
  const put=(a,y,b,wLen,h,dep,col)=>f.box(uh+exU*a+ezU*b,y,vh+exV*a+ezV*b,wLen,h,dep,col,r)
  put(st/2,y0+lh/2,0,st,lh,th,wood)
  put(lw-st/2,y0+lh/2,0,st,lh,th,wood)
  put(lw/2,y0+.10,0,lw-2*st,.20,th,wood)
  put(lw/2,y0+lh-.055,0,lw-2*st,.11,th,wood)
  const midY=y0+.78
  put(lw/2,midY+.04,0,lw-2*st,.08,th,wood)
  const g1y0=y0+.20,g1y1=midY
  put(lw/2,(g1y0+g1y1)/2,0,lw-2*st,g1y1-g1y0,.016,glass)
  const g2y0=midY+.08,g2y1=y0+lh-.11
  if(g2y1>g2y0+.05)put(lw/2,(g2y0+g2y1)/2,0,lw-2*st,g2y1-g2y0,.016,glass)
  for(const s of [-1,1])put(lw-st/2,y0+.84,s*(th/2+.012),.028,.24,.024,brass)
}
// 分段墙内嵌的敞开门框：门扇内开约 83°，中央通道与上方净高无封板、无「请进」牌；vestD>0 时自带封闭灯暖门厅。
function doorFrame10(f,x,z,w,h,c,opt={}){
  const sp=doorCut10(x,z,w,h,opt),{hw,j,head,y0,topY,vBack,lw,innerV}=sp
  const wood=opt.wood||c,glass=opt.glass||'g#ffe1a6',casing=opt.casing||c,sill=opt.sill||'#8f8378'
  for(const q of [-1,1]){
    f.box(x+q*(hw+j/2),y0+h/2,(vBack+z)/2,j,h,z-vBack,wood)
    f.box(x+q*(hw+j/2),y0+h/2,z+.0225,j,h,.045,casing)
  }
  f.box(x,y0+h+head/2,(vBack+z)/2,sp.holeW,head,z-vBack,wood)
  f.box(x,y0+h+head/2,z+.0225,sp.holeW,head,.045,casing)
  f.box(x,y0+.006,(vBack+z)/2,w,.012,z-vBack,sill)
  if(sp.vestD>0){
    f.box(x,(y0+topY)/2,vBack-.06,sp.holeW,topY-y0,.12,'#57372f')
    f.box(x,y0+h*.43,vBack+.014,w,h*.86,.025,'+ffc984')
    placeAsset(f,'noren',x,y0,z-.095,{w,h,accent:opt.accent||'#275469'})
  }else if(opt.glazed){
    const a=83*Math.PI/180,ca=Math.cos(a),sa=Math.sin(a)
    for(const q of [-1,1])doorLeaf10(f,x+q*(hw-.045),innerV,-q*ca,-sa,lw,y0+.022,h-.09,wood,glass)
  }
  return sp
}
// 局部任意两点连一根方杆（长度沿局部 Y，先绕 X 后绕 Y），供抬起的前臂、勺柄与灯架使用。
function limb10(f,x1,y1,z1,x2,y2,z2,th,col){
  const dx=x2-x1,dy=y2-y1,dz=z2-z1,dh=Math.hypot(dx,dz),len=Math.hypot(dx,dy,dz)
  if(len<1e-4)return
  f.box((x1+x2)/2,(y1+y2)/2,(z1+z2)/2,th,len,th,col,Math.atan2(dx,dz),Math.atan2(dh,dy))
}
// 有脸街坊模型 + 围裙 + 头饰 + 按指定世界高度抬起的前臂手掌。opt.hands 元素为 [局部左右 u, 房间/世界绝对 y, 向前的局部 v 偏移]。
function villager10(g,x,yFloor,z,a,n,opt={}){
  if(typeof resident06!=='function')return null
  const lift=yFloor-.03
  const L={box:(u,y,v,...p)=>g.box(u,y+lift,v,...p),soft:(u,y,v,...p)=>g.soft(u,y+lift,v,...p),
    ball:(u,y,v,...p)=>{if(p[3]!=='#756b73')g.ball(u,y+lift,v,...p)},detail:(name,u,y,v,...p)=>g.detail(name,u,y+lift,v,...p),
    cone:(u,y,v,...p)=>g.cone(u,y+lift,v,...p),gable:(u,y,v,...p)=>g.gable(u,y+lift,v,...p)}
  resident06(L,{x,z,a,n,step:0,pace:0,working:opt.rigged},0,[x-Math.sin(a)*2,0,z-Math.cos(a)*2],true)
  const id=n%6,size=villagers06[id][4],k=.64*size*((n>=6&&n%3===0)?.9:1)
  const by=.032+.418*k,hy=.032+1.095*k,f=frame(L,x,z,a)
  const apron=opt.apron??'#e8dcc4',trim=opt.trim||'#6a4636'
  if(apron!==false){
    f.soft(0,by-.02,0,1.22*k,.065*k,.80*k,trim)
    f.soft(0,by-.13*k,.35*k,.92*k,.28*k,.12*k,apron)
    f.soft(0,by+.13*k,.36*k,.68*k,.24*k,.11*k,apron)
    for(const q of [-1,1])limb10(f,q*.24*k,by+.23*k,.36*k,q*.30*k,by+.35*k,.20*k,.032*k,trim)
    f.box(0,by-.14*k,.414*k,.42*k,.12*k,.012,trim)
    for(const q of [-1,1])f.ball(q*.20*k,by-.015*k,.405*k,.055*k,.05*k,.04*k,apron)
  }
  const hat=opt.hat||'hachimaki',hc=opt.hatCol||'#f6efe2'
  if(hat==='hachimaki'){
    f.soft(0,hy+.30*k,0,1.56*k,.10*k,1.26*k,hc)
    limb10(f,.55*k,hy+.28*k,-.50*k,.80*k,hy+.14*k,-.66*k,.06*k,hc)
    limb10(f,.50*k,hy+.28*k,-.50*k,.64*k,hy+.08*k,-.72*k,.055*k,hc)
  }else if(hat==='chef'){
    f.detail('tin',0,hy+.72*k,-.02*k,.95*k,.16*k,.95*k,hc)
    f.soft(0,hy+.87*k,-.02*k,1.04*k,.20*k,1.04*k,hc)
    f.ball(-.22*k,hy+.96*k,-.02*k,.48*k,.26*k,.48*k,hc)
    f.ball(.22*k,hy+.96*k,-.02*k,.48*k,.26*k,.48*k,hc)
    f.ball(0,hy+1.00*k,.12*k,.46*k,.26*k,.46*k,hc)
  }else if(hat==='cap'){
    f.soft(0,hy+.48*k,.22*k,.98*k,.22*k,.82*k,hc)
    f.box(0,hy+.40*k,.70*k,.80*k,.04*k,.30*k,hc)
    f.ball(0,hy+.60*k,.20*k,.10*k,.07*k,.10*k,trim)
  }else if(hat==='kerchief'){
    f.soft(0,hy+.33*k,0,1.42*k,.18*k,1.20*k,hc)
    f.ball(.64*k,hy+.28*k,-.36*k,.22*k,.20*k,.20*k,hc)
    limb10(f,.64*k,hy+.24*k,-.36*k,.78*k,hy+.08*k,-.46*k,.07*k,hc)
  }else if(hat==='beret'){
    f.soft(.08*k,hy+.62*k,.02*k,1.14*k,.17*k,1.02*k,hc,0,.12)
    f.ball(.08*k,hy+.72*k,.02*k,.09*k,.07*k,.09*k,trim)
  }
  // 胸前名牌（小金属别针底 + 亮色牌面，贴在围裙胸片上，不遮脸）。
  if(apron!==false)f.box(.20*k,by+.17*k,.424*k,.11*k,.055*k,.012,'m#e6ae52')
  const coat=villagers06[id][1],dress=['#9e4439','#336f6d','#ae454a','#52809a','#687e51','#a64632'][n%6]
  const hands=opt.hands||[[-.15,yFloor+1.07,.50],[.15,yFloor+1.07,.50]]
  hands.forEach((h,idx)=>{
    const s=h[0]<0?-1:1,hyL=h[1]-lift,hz=h[2]
    const sx=s*.43*k,sy=by+.12*k,sz=.06,ex=s*.26,ey=sy+.6*(hyL-sy),ez=hz*.45
    limb10(f,sx,sy,sz,ex,ey,ez,.13,dress)
    limb10(f,ex,ey,ez,h[0],hyL,hz,.115,dress)
    f.ball(h[0],hyL,hz,.165,.16,.165,coat)
  })
  return {k,by,hy}
}
const shops06=['鲜花','茶叶','和菓子','杂货','面包','咖啡','鲜鱼','肉铺','豆腐','干货','蔬菜','水果']
const buildings06=[
  ['雪灯邮局',-24.5,-35,8,10,'#a4372d','寄出明信片'],
  ['绘本馆',46.5,-35,11,13,'#316275','翻阅绘本'],
  ['玩具工房',-54,52.5,14,10,'#86512e','试转发条'],
  ['照相馆',-34,36,14,10,'#714460','打开橱窗灯'],
  ['洗衣房',48,53,12,10,'#247479','转动滚筒'],
  ['奶茶店',47,35.6,10,8,'#824326','选热奶茶']
]
const signs06=[
 ['雪灯便利店','#fffce0','#066459'],['雪灯商店街','#104838','#ffe9a9'],
 ...shops06.map((v,i)=>[v,['#86302d','#235754','#70442e','#304767'][i%4],'#fff2ba']),
 ...buildings06.map(v=>[v[0],v[5],'#ffefc5']),
 ['热饮','#982334','#ffedb6'],['手作饭团','#146555','#ffefc2'],['24 H','#14665d','#ffffff'],['听雪亭','#194347','#ffd77e'],
 ['灯笼广场','#8d3030','#ffebbc'],['选好请结账','#6a4636','#fff5d9'],['北巷','#1a615d','#ffffdb'],['松雪隧道','#24423b','#ffebc4'],['雪灯桥','#273442','#ffe0a4']
]
function board06(g,id,x,y,z,w,h){
  g.box(x,y,z,w+.105,h+.104,.123,'w#4a2a26')
  g.box(x,y,z+.068,w,h,.02,'@'+id+'#ffffff')
}
function lantern06(g,x,y,z,k=1,red=true){
  g.ball(x,y,z,k*.443,k*.63,k*.443,red?'+ff6d3b':'+ffdf89')
  for(const i of [-1,1]){
    g.detail('tin',x,y+i*k*.299,z,k*.226,k*.075,k*.226,timber)
    g.detail('tin',x,y+i*k*.168,z,k*.382,k*.023,k*.382,red?'#a53621':'#b08342')
  }
  g.box(x,y+.48*k,z,.021,k*.394,.021,timber)
}
function konbini(g){
  const f=frame(g,-51,35,Math.PI),{box:b,soft:s,ball:o}=f
  strip(g,-57,32.6,-45,35.1,'k#c4c8ca',.033)
  b(0,.096,-3.47,12,.192,7.06,'#d8c9b2')
  b(0,1.92,-6.92,12,3.52,.16,plaster)
  // 正立面以 u=0（世界 x=-51，Plan 街口正前方）为净宽 1.88 的敞开门洞，两侧橱窗与展台成段留门。
  for(const i of [-1,1]){
    b(i*5.88,1.948,-3.5,.24,3.64,7,plaster)
    b(i*5.692,1.789,0,.583,3.58,.457,'#d8c9ab')
    for(const u of [1.10,3.10,5.3605])b(i*u,1.382,.02,.08,2.38,.24,'#213349')
    for(const [u0,u1] of [[1.14,3.06],[3.14,5.3205]]){
      const um=i*(u0+u1)/2,uw=u1-u0
      b(um,.316,.02,uw,.248,.22,'#d8c9ab')
      b(um,.47,.02,uw,.06,.22,'p#128075')
      b(um,2.486,.02,uw,.172,.22,'#324455')
      b(um,1.18,.02,uw,.055,.12,iron)
    }
    for(const j of [1,2,3,4,5])b(i*j,2.803,.355,.795,.046,.134,'+fff9d6')
    s(i*1.837,.397,.875,.131,.76,.131,'#e69843')
    s(i*1.837,.731,.875,.154,.134,.154,'+ffebbe')
  }
  doorFrame10(f,0,.02,1.88,2.26,'#213349',{glazed:true,y0:.192,innerV:-.30,vestD:0,leafW:.62,glass:'g#ffe2a8',casing:'#213349',sill:'#7c868c'})
  // 门外三级浅石踏步落在便利店前场铺装顶面 .033 上，且退在步行带 z=34.13 之外。
  b(0,.1115,.15,1.90,.157,.18,'#a9b2b4')
  b(0,.0855,.33,1.90,.105,.18,'#b4bcbd')
  b(0,.0595,.51,1.90,.053,.18,'#c2c8c8')
  b(0,2.693,0,11.478,.242,.247,'#324455')
  b(0,3.545,-3.27,12.248,.98,7.893,'#768093')
  b(0,4.087,-3.27,12.44,.151,8.02,frost)
  b(0,3.447,.669,12.31,1.217,.165,'+faffee')
  for(const y of [3.006,3.86])b(0,y,.762,12.3,.14,.033,'+02746b')
  b(0,3.718,.773,12.3,.065,.041,'+ff882b')
  board06(f,0,0,3.435,.836,4.65,1.02)
  board06(f,22,4.809,3.41,.838,1.14,.527)
  board06(f,20,-3.81,1.98,.22,1.21,.613)
  board06(f,21,3.87,1.98,.216,1.39,.614)
  placeAsset(f,'mug',-4.8,1.737,.306)
  placeAsset(f,'rice',2.808,1.802,.278)
  b(0,2.951,-3.5,11.77,.17,6.91,'#fffaf4')
  for(let j=0;j<4;j++)b(0,2.828,-.736-1.675*j,10.871,.05,.228,'+fffbea')
  for(const X of [-4.332,-2.266,2.36,4.47,0]){
    const Z=X===0?-5.53:-1.92
    placeAsset(f,'rack',X,.185,Z,{seed:Math.floor(X)+5})
  }
  s(5.193,1.139,1.116,1.487,2.22,.93,'p#bf302e')
  s(5.193,2.268,1.116,1.56,.117,.969,frost)
  b(5.193,1.559,1.594,1.318,1.044,.049,'+ffeead')
  for(let i=0;i<21;i++){
    const x=4.653+i%7*.181,y=1.91-Math.floor(i/7)*.329
    f.detail('tin',x,y,1.632,.131,.206,.137,['#bf2931','#218472','#397aa1','#ebbc49'][i%4])
    b(x,y,1.702,.105,.045,.012,milk);o(x,y-.125,1.66,.078,.041,.031,'+64ffc1')
  }
  b(5.193,.427,1.594,.804,.231,.067,iron)
  b(5.562,.839,1.614,.413,.241,.043,iron)
}
function shopFront(g,i,windowDisplay=null){
  const [,x,z,w,d,col]=buildings06[i],f=frame(g,x,z,Math.PI),{box:b,soft:s,ball:o}=f
  const h=[4.2,4.86,4.18,4.52,4.52,4.2][i],a=w*.5
  strip(g,x-a,z-(i<2?4:i===4?2:i===5?3:i===3?3.4:1.9),x+a,z+.1,'k#a9988b',.028)
  // 门心保持在局部 u=0（即 Plan 各店 street 的 x 对齐位），墙身、墙裙分段留出 1.72×2.36 门洞，不再整板垫底。
  const dsp=doorCut10(0,-.10,1.72,2.36,{y0:.06,innerV:-.56,vestD:1.15}),hwCut=dsp.holeW/2,bodyCol=i===1?plaster:'w#bc9169'
  b(0,(dsp.topY+h)*.5,-d/2-.12,w,h-dsp.topY,d-.24,bodyCol)
  for(const q of [-1,1])b(q*(a+hwCut)*.5,dsp.topY*.5,-d/2-.12,a-hwCut,dsp.topY,d-.24,bodyCol)
  b(0,dsp.y0*.5,-d/2-.12,dsp.holeW,dsp.y0,d-.24,'w#8c6447')
  b(0,dsp.y0*.5,-.17,1.72,dsp.y0,.14,'#b8a48e')
  b(0,(.028+dsp.y0)*.5,-.02,1.72,dsp.y0-.028,.16,'#b8a48e')
  for(const q of [-1,1])b(q*(a+hwCut)*.5,.33,-.026,a-hwCut,.66,.236,slate)
  b(0,h-.723,-.064,w+.126,1.503,.279,'w'+col)
  for(const j of [-1,1]){
    const W=a-1.917
    b((a/2+.48)*j,1.745,.035,W,1.981,.286,'+ffdd90')
    for(let k=0;k<=5;k++)b(j*(1.442+W*k/5),1.743,.205,.071,2.149,.12,timber)
    for(const y of [.746,2.307,2.761])b(j*(a/2+.48),y,.199,W+.121,.07,.117,timber)
    b((a-.152)*j,1.634,.081,.186,3.273,.183,timber)
    lantern06(f,j*1.302,2.429,.632,.85,i%2===0)
    for(let k=0;k<7;k++)b(j*(1.429+k*W/7),.482,.228,.097,.549,.171,cedar)
  }
  doorFrame10(f,0,-.10,1.72,2.36,'w#6b3b2e',{y0:.06,innerV:-.56,vestD:1.15,wood:'w#6b3b2e',casing:'w#8a4d34',glass:'g#ffe3ad',accent:col,goods:i===5?'cup':i===2?'box':'jar'})
  b(0,3.04,.43,w+.27,.143,1.328,slate,0,.152)
  b(0,3.151,.44,w+.34,.097,1.369,frost,0,.152)
  board06(f,14+i,0,h-.55,.387,Math.min(w*.57,4.32),.791)
  for(const q of [-1,1]){
    const pitch=i===4?.08:.277
    b(0,h+d*pitch*.26,-d/2+d*.25*q,w+.67,.222,d*.55,slate,0,pitch*q)
    b(0,h+.165+d*pitch*.26,-d/2+d*.25*q,w+.729,.136,d*.55,frost,0,pitch*q)
  }
  b(0,h+d*(i===4?.04:.14)+.181,-d/2,w+.829,.161,.423,slate)
  for(const j of [-1,1]){
    const u=(a/2+.48)*j
    b(u,.717,.435,a-1.63,.119,.689,'w#6b392a')
    b(u,.321,.302,a-1.657,.663,.374,'w#824637')
    b(u,.658,.77,a-1.59,.153,.105,'m#cf9551')
  }
  if(typeof shopWalls10==='function')shopWalls10(g,f,i,x,z,w,d,h)
  if(windowDisplay && windowDisplay(f,i))return
  if(i===0){
    f.detail('tin',2.704,.91,.939,.68,1.741,.68,'p#d92b25')
    o(2.704,1.792,.939,.801,.221,.792,cherry);b(2.704,1.497,1.256,.435,.121,.084,iron)
    b(2.704,1.063,1.274,.392,.223,.076,milk)
  }else if(i===4){
    for(const j of [-1,1])for(let k=0;k<3;k++){
      const u=(2.146+1.249*k)*j
      s(u,1.43,.306,1.111,1.429,.344,'#b7cad7')
      f.detail('tin',u,1.441,.524,.828,.13,.828,iron,0,1.571)
      f.detail('tin',u,1.441,.599,.664,.048,.664,'g#57808e',0,1.571)
    }
  }else if(i===2){
    for(const j of [-1,1])for(let k=0;k<3;k++){
      const u=(2.25+1.511*k)*j
      s(u,1.191,.482,1.274,.623,.42,[pine,cherry,gold][k])
      for(const t of [-1,1])o(u+t*.39,.84,.599,.402,.4,.17,timber)
      b(u-.24,1.731,.431,.293,.542,.229,slate)
    }
  }else if(i===1){
    for(const j of [-1,1])for(let k=0;k<18;k++){
      const u=(1.739+k*.182)*j
      b(u,1.11,.35,.163,.66+.131*Math.sin(k),.181,[cherry,gold,slate,pine][k%4])
      b(u,1.233,.447,.129,.053,.017,milk)
    }
  }else if(i===3){
    s(-3.4,1.527,.45,2,1.248,.45,iron)
    for(const [r,z,c] of [[1.12,.718,gold],[.947,.792,slate],[.55,.896,'g#245472']])f.detail('tin',-3.4,1.531,z,r,.13,r,c,0,1.57)
    b(-3.9,2.171,.567,.613,.194,.23,milk)
  }else{
    for(let k=0;k<6;k++){
      const u=1.832+k*.461
      f.detail('cup',u,1.267,.361,.413,.599,.413,k%2?pine:cherry)
      b(u,1.699,.328,.04,.47,.04,milk,0,-.1)
    }
    b(3,1,.353,3.28,.072,.461,timber)
    for(const u of [1.95,4.05])b(u,.87025,.353,.08,.1875,.36,timber)
  }
}
function market06(g){
  const {box:b,soft:s}=g
  for(let i=0;i<12;i++){
    const right=i%2,dir=right?1:-1,k=Math.floor(i/2),z=-31.5+7*k+(k>=3?10:0)
    const f=frame(g,-49+5*dir,z,-dir*Math.PI/2),{box:B,ball:O,soft:S}=f
    if(typeof stall07==="function"){stall07(f,i);continue}
    B(0,2.2,-5.53,6.98,4.423,4.94,'w#8a5341')
    B(0,.135,-1.594,6.98,.27,3.19,cedar)
    B(0,3.96,-3.922,6.989,1.036,8.25,timber)
    B(0,4.579,-3.922,6.993,.192,8.36,frost)
    for(const q of [-1,1]){
      B(q*3.381,1.86,-1.499,.194,3.72,3.229,'w#60342d')
      B(q*3.37,2.177,.041,.234,4.38,.213,timber)
      lantern06(f,q*2.759,2.646,.551,1.039,k%2===right)
    }
    const awning=['#b52e36','#42705c','#ae5832','#32567a'][i%4]
    for(let n=0;n<12;n++){
      const u=(n-5.5)*.538
      B(u,3.317,.622,.542,.075,1.437,n%2?milk:awning,0,.21)
      S(u,2.904,1.297,.534,.48,.088,awning)
      B(u,2.777,1.35,.471,.022,.01,milk)
      if(n%2)O(u,2.93,1.345,.12,.12,.02,milk)
    }
    board06(f,i+2,0,3.943,.164,3.329,.882)
    B(0,3.346,-1.857,4.666,.056,.326,'+fff0c1')
    for(let j=-2;j<=2;j++){
      B(j*1.203,1.687,-2.847,1.086,2.416,.14,'+ffbd71')
      B(j*1.203,1.474,-2.736,1.143,.074,.139,timber)
      for(let p=0;p<4;p++)B(j*1.203-.39+p*.26,1.74,-2.612,.212,.439,.171,[pine,slate,cherry,cedar][p])
    }
    B(0,.519,.136,5.889,1,.938,timber)
    for(let j=0;j<5;j++)B(0,.167+.196*j,.646,5.891,.165,.061,'w'+cedar)
    for(let j=-2;j<=2;j++){
      B(j*1.12,1.028,.194,1.079,.197,1.017,'w#b5804b')
      for(const u of [-1,1])B(j*1.12+u*.515,1.162,.194,.061,.207,1.04,cedar)
      for(let n=0;n<6;n++){
        const u=j*1.12+((n%3)-1)*.31,v=.39-.396*Math.floor(n/3)
        if(i===0){
          f.detail('planter',u,1.249,v,.29,.284,.29,'g#84513a')
          leafSpray(f,u,1.368,v,.254,j+n,6)
          winterFlower(f,u,1.484,v,.319,(n-1)*.27,.94,j+n+2)
        }else if([1,3,5,7,8,9].includes(i)){
          const col=[[milk,pine],[cherry,gold],[slate,cedar]][(j+2)%3][n%2]
          S(u,1.297,v,.242,.388,.264,i===8?milk:col)
          B(u,1.302,v+.136,.182,.095,.017,i===8?pine:milk)
        }else if(i===6){
          O(u,1.2,v,.177,.15,.415,'m#6391ad')
          O(u,1.229,v+.161,.111,.074,.055,iron)
        }else{
          const col=i===11?[cherry,gold,'#f37428']:i===10?['#fa6d16','#5c934b','#a7c860']:i===4?['#e69240','#aa4a26','#f4c173']:['#d59b9b',milk,'#72ad67']
          O(u,1.232,v,.296,.274,.333,col[(j+2)%3])
          if(i>9)O(u+.04,1.384,v,.13,.079,.075,pine)
        }
      }
    }
  }
  // 横向桁架没有落在中庭。室内纵向净宽保留六米，东西两个开口通向广场。
  for(const z of [-35,-28,-21,-14,-4,3,10,17]){
    for(const side of [-1,1])b(-49+side*4.912,2.318,z,.186,4.636,.18,'#274648')
    for(let j=0;j<16;j++){
      const a=Math.PI*j/16,c=Math.PI*(j+1)/16
      stem(g,-49+4.927*Math.cos(a),4.56+3.131*Math.sin(a),z,-49+4.927*Math.cos(c),4.56+3.131*Math.sin(c),z,.145,'#32575a')
    }
    b(-49,4.586,z,9.912,.145,.169,'#304346')
    for(let j=-6;j<=6;j++){
      const y=4.247-.455*Math.cos(j*.243)
      g.ball(-49+j*.71,y,z,.108,.148,.108,'+ffdc7b')
      if(j<6)stem(g,-49+j*.71,y,z,-49+(j+1)*.71,4.247-.455*Math.cos((j+1)*.243),z,.017,iron)
    }
  }
  for(let j=0;j<16;j++){
    const a=(j+.5)*Math.PI/16,dx=-4.927*Math.sin(a),dy=3.131*Math.cos(a)
    b(-49+4.927*Math.cos(a),4.56+3.131*Math.sin(a),-9,52,.085,Math.hypot(dx,dy)*.202,j%2?'#7594a7':'#82a6ba',1.571,Math.atan2(-dy,dx))
  }
  for(const z of [-35,17]){
    const f=frame(g,-49,z,z>0?0:Math.PI)
    board06(f,1,0,5.545,.247,6.46,1.392)
    for(const side of [-1,1]){
      f.box(side*4.886,2.268,0,.454,4.536,.377,'p#963b2c')
      lantern06(f,side*4.225,3.914,.411,1.819)
      f.box(side*4.225,4.764,.401,.059,1.079,.073,timber)
    }
  }
  for(const z of [-35,17]){
    const f=frame(g,-49,z,z>0?0:Math.PI)
    for(const i of [-1,1]){
      const x=i*9.04
      f.box(x,2.297,.092,7.263,2.628,.224,timber)
      f.box(x,2.241,.239,6.913,2.177,.115,'+ffd299')
      for(let j=-7;j<=7;j++)f.box(x+j*.472,2.241,.352,.061,2.248,.145,'w#843f2b')
      for(let j=0;j<3;j++)f.box(x,1.24+j*.904,.368,7.097,.077,.181,cedar)
      f.box(x,3.593,.447,7.65,.154,1.06,slate,0,.185)
      f.box(x,3.716,.451,7.68,.128,1.066,snow,0,.185)
      for(let j=-1;j<=1;j++)lantern06(f,x+j*2.16,2.821,.814,.873,j!==0)
      f.box(x,.438,.397,6.75,.724,.719,timber)
      for(let j=0;j<14;j++){
        const p=x-3+j*.46
        f.ball(p,.847,.571,.647,.54,.51,pine)
        f.ball(p,.98,.576,.613,.237,.463,snow)
      }
    }
  }
  for(const x of [-60,-38])for(const z of [-12.7,-5.3])bench06(g,x,z)
  for(let i=-4;i<=4;i++)lantern06(g,-49+i,5.188+.064*i*i,-9,.893,i%2===0)
}
function bench06(g,x,z){
  for(let i=0;i<4;i++)g.box(x,.46,z-.277+i*.183,2.663,.079,.163,'w'+cedar)
  for(const sign of [-1,1])g.box(x+sign,.236,z,.113,.449,.768,timber)
}
