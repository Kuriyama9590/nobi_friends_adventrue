// 独立室内构件。底面为零，+Z 是朝向顾客的一面。
const SHOP_DYE23={
 //         粉刷墙   踢脚线   家具木色   柜台面板
  6:['f3d8cd','4e6350','a97154','46705b'], 7:['e6dcb9','454338','62442d','32594a'],
  8:['f3d9d1','773949','925747','903d63'], 9:['eedfc9','304851','86623e','345367'],
 10:['f7ddb2','793727','a35f39','81402f'],11:['ccbeac','362820','614032','344944'],
 12:['d9eceb','263f57','846551','2e526d'],13:['ead6b8','672c24','82432f','883b32'],
 14:['ebe7cf','524a36','9f774f','47665a'],15:['dfc491','604526','8d5431','a66f36'],
 16:['ebe3c0','365043','946441','45644c'],17:['fff0ba','81412b','a56741','a64237'],
 18:['dfb987','492c26','66382c','734333'],20:['f1d5b8','73352b','85372b','ab322b'],
 21:['c7d3bf','314b40','5b4436','385345'],22:['f4ebd4','2c3956','8a5d43','395378'],
 23:['dbe4c9','325344','80684a','537a66'],24:['f4f4e8','1f765b','e2ede5','1d715c'],
 25:['f4d9a6','483737','b47443','295661'],26:['b9c6cc','403546','503a38','483d52'],
 27:['deeeee','395b7c','a4856c','497690'],28:['f7dcca','653630','986345','af6545']
}
function palette23(id){
  const [wall,trim,wood,front]=id===19?['f4deb5','62342b','8e4933','a0392f']:SHOP_DYE23[id]
  return {wall:'#'+wall,trim:'p#'+trim,cabinet:id===24?'#'+wood:'w#'+wood,front:'p#'+front}
}

function roundHarvest23(g,{type='cabbage'}){
  // 竹篾篮口两圈卷边，底部编带。商品从篮底垫纸向上堆。
  g.detail('bowl',0,.105,0,.62,.21,.62,'k#a87643')
  for(let j=0;j<17;j++){
    const f=frame(g,0,0,j*Math.PI*2/17)
    f.soft(0,.122,.26,.025,.169,.023,j%2?'k#cf9753':'k#e3ab6d',0,.615)
  }
  for(const [y,d] of [[.064,.487],[.112,.537],[.152,.576],[.186,.618],[.207,.639]]){
    g.detail('ring',0,y,0,d,.019,d,y>.2?'w#754a28':'k#dbab6c')
  }
  tin09(g,0,.155,0,.53,.061,'#e4c18a')
  if(type==='carrot'){
    // 胡萝卜横放在垫纸上并浅斜叠靠，根尖不朝下；叶柄与叶片沿根轴向篮沿舒展。
    // 每根参数 [x,y,z,yaw,tilt,roll,s,tone]：原点在根尖、局部+Y沿根轴，tilt为根轴离水平仰角。
    const poses=[
      [-0.1074,0.19801,-0.139,1.52124,0.24776,5.92129,0.46527,0],
      [0.11719,0.19465,-0.04089,-1.53096,0.27278,0.85,0.43286,1],
      [-0.10399,0.19656,0.06372,1.6475,0.25245,1.05408,0.43758,2],
      [0.12474,0.19531,0.12085,-1.37862,0.26905,0.6054,0.45342,0],
      [0.13879,0.30206,-0.05308,-1.8436,0.0922,2.02027,0.4095,2],
      [-0.09483,0.30455,0.08861,1.35067,0.06535,0.30155,0.42508,1],
      [0.12207,0.29613,-0.00462,-1.37505,0.19523,3.81263,0.42161,0]
    ]
    const skins=['#f69033','#ef8b2e','#f89b39']
    for(const [ox,oy,oz,yaw,tilt,roll,s,tone] of poses){
      const cy=Math.cos(yaw),sy=Math.sin(yaw),sT=Math.sin(tilt),cT=Math.cos(tilt),cr=Math.cos(roll),sr=Math.sin(roll)
      // B = Ry(yaw)*Rx(PI/2-tilt)*Ry(roll) 的三列，保证纯旋转不含镜像。
      const ex=[cr*cy-sr*sy*sT,sr*cT,-cr*sy-sr*cy*sT]
      const ey=[sy*cT,sT,cy*cT]
      const ez=[sr*cy+cr*sy*sT,-cr*cT,-sr*sy+cr*cy*sT]
      const P=(x,y,z)=>[ox+s*(ex[0]*x+ey[0]*y+ez[0]*z),oy+s*(ex[1]*x+ey[1]*y+ez[1]*z),oz+s*(ex[2]*x+ey[2]*y+ez[2]*z)]
      const clamp1=v=>Math.max(-1,Math.min(1,v))
      const c0=P(0,.248,0)
      g.detail('carrotRoot23',c0[0],c0[1],c0[2],.247*s,.496*s,.247*s,skins[tone%3],Math.atan2(ey[0],ey[2]),Math.acos(clamp1(ey[1])))
      for(const [j,[ry,rd]] of [[.128,.047],[.231,.071],[.334,.099],[.405,.118]].entries()){
        const la=j%2?-.40:.57,cl=Math.cos(la),sl=Math.sin(la)
        const nx=sl*ex[0]+cl*ez[0],ny=sl*ex[1]+cl*ez[1],nz=sl*ex[2]+cl*ez[2]
        const ar=Math.atan2(nx,nz),tr=-Math.asin(clamp1(ny))
        const p1=P(sl*rd,ry,cl*rd),p2=P(cl*.013+sl*(rd+.003),ry+.016,cl*(rd+.003)-sl*.013)
        g.ball(p1[0],p1[1],p1[2],(.049+.013*j)*s,.009*s,.006*s,'#bf5d2e',ar,tr)
        g.ball(p2[0],p2[1],p2[2],.037*s,.006*s,.007*s,'#ffb352',ar,tr)
      }
      for(let j=0;j<5;j++){
        const a=j*Math.PI*.4,ca=Math.cos(a),sa=Math.sin(a)
        const dx=sa*Math.sin(.376),dy=Math.cos(.376),dz=ca*Math.sin(.376)
        const ux=dx*ex[0]+dy*ey[0]+dz*ez[0],uy=dx*ex[1]+dy*ey[1]+dz*ez[1],uz=dx*ex[2]+dy*ey[2]+dz*ez[2]
        const p1=P(sa*.021,.512,ca*.021)
        g.soft(p1[0],p1[1],p1[2],.018*s,.086*s,.017*s,'#4d8036',Math.atan2(ux,uz),Math.acos(clamp1(uy)))
        const lx=sa*Math.cos(1.12),ly=Math.sin(1.12),lz=ca*Math.cos(1.12)
        const vx=lx*ex[0]+ly*ey[0]+lz*ez[0],vy=lx*ex[1]+ly*ey[1]+lz*ez[1],vz=lx*ex[2]+ly*ey[2]+lz*ez[2]
        const p2=P(sa*.029,.502,ca*.029)
        g.detail('leaf',p2[0],p2[1],p2[2],.084*s,.094*s,.24*s,j%2?'#447941':'#80a745',Math.atan2(vx,vz),-Math.asin(clamp1(vy)))
      }
    }
  }else if(type==='mushroom'){
    for(let j=0;j<7;j++){
      const f=frame(g,0,0,1.0472*j),r=j===6?0:.162
      const h=.253+.021*(j%3)
      f.detail('spindle23',0,.228,r,.091,.104,.091,'#f8dfb8')
      f.ball(0,h,r,.163,.062,.162,'#ffeec5')
      f.ball(0,h+.032,r,.164,.094,.166,j%2?'#7c4024':'#995632')
      for(const q of [-1,1])f.soft(.025*q,h+.078,r,.071,.01,.012,'#d99b66',q*.8)
    }
  }else if(type==='fruit'){
    for(let j=0;j<10;j++){
      const f=frame(g,0,0,j*(j<7?.8976:2.094))
      const r=j<7?.181:.081,h=j<7?.232:.34
      const skin=['#db4036','#f78d27','#a2b538'][j%3]
      for(const q of [-1,1])f.ball(q*.021,h,r,.11,.137,.145,skin)
      f.soft(.005,h+.069,r,.013,.068,.012,'w#653d2a',0,.21)
      f.detail('leaf',.02,h+.085,r,.046,.019,.077,'#4e8c3c',.91,-.16)
    }
  }else{
    for(let j=0;j<3;j++){
      const f=frame(g,0,0,2.094*j)
      f.ball(0,.262,.129,.222,.188,.207,'#e0df91')
      for(let k=0;k<8;k++){
        const leaf=frame(f,0,.129,k*2.399)
        leaf.ball(0,.261,.071,.151,.186,.102,k%2?'#94ae55':'#648e41',0,.418)
        leaf.soft(0,.247,.125,.013,.097,.008,'#cbdb86',0,.43)
      }
      f.ball(0,.347,.129,.133,.077,.114,'#c6cf78')
    }
  }
}

function breadOven23(g,{accent='#81412e'}){
  // 内膛暗口、楔形拱砖、耐火砖基座与铆钉炉门。深度限制在 0.76 米。
  const iron='m#463b38'
  g.soft(0,.238,0,1.886,.476,.739,'w#73402b')
  g.soft(0,.667,-.011,1.822,.473,.654,'#7c3422')
  for(let q of [-1,1])for(let j=0;j<4;j++)g.soft(q*.754,.527+j*.115,.301,.286,.104,.118,j%2?'#cc7543':'#b95331')
  g.ball(0,.984,-.014,1.795,1.367,.651,'#b85a31')
  g.ball(0,.957,.283,1.37,.954,.115,'#492924')
  g.box(0,.699,.326,1.357,.391,.046,'#482526')
  for(let j=0;j<13;j++){
    const a=-1.454+j*.24233
    const x=.759*Math.sin(a),y=.925+.588*Math.cos(a)
    g.soft(x,y,.347,.163,.171,.067,['#b6512b','#e09857','#c56535'][j%3])
    g.ball(x,y,.384,.044,.044,.019,'#f2b365')
  }
  g.soft(0,.467,.312,1.916,.096,.194,iron)
  g.soft(0,.535,.361,1.357,.045,.076,'+ff7b36')
  for(let j=-4;j<=4;j++){
    const y=.66+.042*Math.cos(j*2.)
    g.ball(j*.118,y,.364,.086,.19+.061*Math.sin(j*2.3),.034,j%2?'+ff8b49':'+ffb343')
    g.soft(j*.137,.639,.39,.026,.24,.025,iron)
  }
  for(const q of [-1,1]){
    g.soft(q*.671,.239,.382,.359,.328,.046,'p'+accent)
    g.soft(q*.671,.255,.419,.206,.033,.066,'m#d5a05f')
  }
}

function petalTreillis23(g,{green=false}){
  const beam='w#694330',frameColor=green?'p#447164':'p#965465'
  g.soft(0,.092,0,1.596,.184,.556,beam)
  g.box(0,.931,-.18,1.561,1.528,.083,'g#7fa6ab')
  for(let k=-2;k<=2;k++)g.soft(k*.364,.938,-.119,.047,1.57,.065,frameColor)
  for(const h of [.68,1.176,1.706])g.soft(0,h,-.084,1.589,.053,.061,frameColor)
  g.soft(0,1.767,-.117,1.626,.112,.312,beam)
  for(const n of [-1,1]){
    g.detail('planter',n*.423,.36,.047,.419,.356,.406,n<0?'g#d28648':'g#e0ceb0')
    for(let j=0;j<8;j++){
      const f=frame(g,n*.423,.043,j*2.399)
      const h=.663+(j%3)*.093
      f.detail('leaf',0,h,.148,.183,.112,.553,j%2?'#53744a':'#648a4b',0,-.84-.14*(j%3))
      if(j%3===2&&!green)blossom10(f,.05,h+.18,.108,.109,n<0?'#e3737e':'#e7c16e')
    }
  }
  for(let j=-1;j<=1;j++){
    const x=j*.614
    g.detail('cup',x,1.519,.07,.26,.246,.221,'k#b6794e')
    for(const q of [-1,1])limb10(g,x+.092*q,1.578,.067,x,1.784,-.035,.01,'#4d372e')
    let prev=[x,1.496,.147]
    for(let k=0;k<(j===0?9:5);k++){
      const h=1.436-k*.082,X=x+.026*Math.sin(k*1.63+j*.7),q=k%2?1:-1
      const bud=[X,h,.194+.012*Math.sin(k*2.41)]
      limb10(g,...prev,...bud,.012,'#537338')
      limb10(g,...bud,X+q*.047,h-.018,bud[2]+.028,.009,'#739045')
      g.detail('leaf',X+q*.065,h-.031,bud[2]+.052,.092,.052,.175,k%2?'#658f48':'#93b55e',q*.91,-.46)
      prev=bud
    }
  }
}
function sugarWheels23(g,{tint='#b4322c'}){
  // 手工糖画铺的小转盘。竹签与糖浆同时绘制，红漆铜边。
  const gold='m#d7a34c',red='p'+tint
  g.soft(0,.063,0,1.34,.126,.548,red)
  for(const q of [-1,1])g.soft(.391*q,.434,-.122,.071,.762,.057,'w#7c3d22')
  disk07(g,0,.774,-.064,1.296,.142,red)
  disk07(g,0,.774,.015,1.223,.043,gold)
  disk07(g,0,.774,.039,1.169,.033,'#fae9ba')
  for(let k=0;k<10;k++){
    const a=k*.6283
    const x=.453*Math.cos(a),y=.774+.453*Math.sin(a)
    limb10(g,0,.774,.062,x*1.26,.774+(y-.774)*1.26,.062,.011,red)
    const u=.437*Math.cos(a+.314),v=.774+.437*Math.sin(a+.314)
    if(k%2){
      for(const q of [-1,1])g.ball(u+.043*q,v,.072,.094,.135,.037,k===5?'#f1a334':'#c94027')
      g.detail('leaf',u+.029,v+.082,.075,.073,.042,.081,'#638243',.83,-.38)
    }else{
      g.detail('ring',u,v,.081,.152,.021,.152,'#cd881e',0,1.571)
      for(let j=0;j<4;j++)limb10(g,u,v,.097,u+.061*Math.cos(j*1.57),v+.061*Math.sin(j*1.57),.089,.014,'#e78224')
    }
  }
  disk07(g,0,.774,.089,.251,.049,red)
  limb10(g,0,.774,.136,.199,1.041,.136,.041,red)
  disk07(g,.199,1.041,.134,.087,.057,red)
  disk07(g,0,.774,.171,.122,.047,gold)
}

function teaMoon23(g,{accent='#405943'}){
  const timber='w#603b29'
  g.soft(0,.068,0,1.81,.136,.573,timber)
  disk07(g,0,.941,-.121,1.67,.147,'p'+accent)
  disk07(g,0,.941,-.039,1.446,.059,'#8caca2')
  g.detail('ring',0,.941,.015,1.61,.047,1.61,'m#e1bd75',0,Math.PI*.5)
  g.ball(.214,1.211,.008,.497,.494,.043,'+f5d990')
  for(let j=-2;j<=2;j++){
    const x=j*.198
    const h=.607+.137*Math.sin(2.5*j)
    g.ball(x,h,.028,.584,.297,.043,'#4d6965')
    for(let f=0;f<3;f++)g.cone(x-.066,h+.14+.079*f,.075,.143-.029*f,.277,'#2d5341')
  }
  for(const q of [-1,1])for(let j=0;j<2;j++)g.soft(q*(.548-.114*j),.939,.157,.031,1.14+.16*j,.051,timber)
  for(const y of [.539,1.365])g.soft(0,y,.156,1.34,.039,.048,timber)
}
function brassGrinder23(g){
  const walnut='w#593830',enamel='p#366258',copper='m#bc8042'
  g.soft(0,.082,0,.512,.164,.452,walnut)
  g.soft(0,.181,0,.555,.047,.481,copper)
  g.soft(0,.358,-.093,.318,.362,.291,enamel)
  g.soft(0,.415,.1,.279,.177,.193,walnut)
  for(const [y,d,h,c] of [[.572,.454,.187,copper],[.737,.169,.238,enamel],[.931,.296,.179,'g#683e21'],[1.029,.337,.042,copper]])tin09(g,0,y,-.07,d,h,c)
  g.detail('bowl',0,.841,-.069,.429,.238,.429,'g#966848')
  for(let j=0;j<17;j++)g.ball(.114*Math.sin(j*2.4),.953,.104*Math.cos(j*2.4)-.069,.05,.039,.073,walnut,j*2.4)
  g.detail('ring',0,.961,-.069,.426,.016,.426,copper)
  g.soft(0,.383,.175,.047,.133,.062,copper)
  g.detail('cup',0,.264,.144,.164,.127,.166,'g#eecd9d')
  for(const q of [-1,1])disk07(g,.123*q,.607,.023,.068,.053,'m#efd091')
}

// 月兔堂的竹屉。蒸屉、编盖和点心可分开用，空出的前沿让人看见笼里的花形。
function sweetBamboo23(g,{layers=2,lid=false}){
  const cane='w#d69855',cream='k#ffd697',tie='w#8a4f30'
  for(let j=0;j<layers;j++){
    const y=.172*j
    tin09(g,0,y+.072,0,.68,.144,cane)
    for(const dy of [.018,.144])tin09(g,0,y+dy,0,.692,.036,cream)
    tin09(g,0,y+.167,0,.655,.01,tie)
    for(let i=0;i<12;i++){
      const f=frame(g,0,0,(i+j*.41)*Math.PI/6)
      for(const x of [-.017,.017])f.soft(x,y+.081,.339,.015,.097,.013,tie)
    }
  }
  const top=layers*.172
  if(lid){
    tin09(g,0,top+.038,0,.704,.076,cream)
    for(let i=-6;i<=6;i++){
      const len=2*Math.sqrt(.32*.32-(i*.049)**2)
      g.soft(i*.049,top+.08,0,.044,.011,len,cane)
      g.soft(0,top+.089,i*.049,len,.01,.013,tie)
    }
    for(let q of [-1,1])g.soft(q*.083,top+.13,0,.028,.096,.045,tie)
    g.soft(0,top+.181,0,.193,.03,.058,tie)
    return
  }
  tin09(g,0,top+.006,0,.641,.012,'k#f8e8c1')
  for(let j=0;j<7;j++){
    const a=j*Math.PI/3,r=j===6?0:.205
    const f=frame(g,r*Math.sin(a),r*Math.cos(a),a*.5)
    const color=['#f3a6ad','#fae4c7','#9abd79'][j%3]
    for(let i=0;i<5;i++){
      const petal=frame(f,0,0,i*Math.PI*.4)
      petal.ball(0,top+.067,.038,.088,.11,.108,color)
    }
    f.ball(0,top+.111,0,.053,.042,.053,'#f4af46')
  }
}

Object.assign(streetAssets,{
  wagashiSteamer:asset11('作坊','樱花和菓子竹屉',sweetBamboo23),
  bambooLid:asset11('作坊','编盖竹蒸笼',g=>sweetBamboo23(g,{lid:true,layers:3})),
  winterCarrots:asset11('市集','带叶胡萝卜竹篮',g=>roundHarvest23(g,{type:'carrot'})),
  winterCabbage:asset11('市集','奶油白菜竹篮',g=>roundHarvest23(g,{})),
  winterMushroom:asset11('市集','花菇竹篮',g=>roundHarvest23(g,{type:'mushroom'})),
  winterFruit:asset11('市集','蜜橘苹果竹篮',g=>roundHarvest23(g,{type:'fruit'})),
  bakerHearth:asset11('作坊','耐火砖拱炉',breadOven23),
  vineWindow:asset11('作坊','垂藤花窗',petalTreillis23),
  sweetWheel:asset11('作坊','画糖小转盘',sugarWheels23),
  moonPine:asset11('作坊','松影月洞景窗',teaMoon23),
  copperMill:asset11('作坊','手冲磨豆机',brassGrinder23)
})


// 柜台后方按实物尺度做近景件。高度从承托面向上量，正面一律朝 +Z。
function proofingLoaf23(g,{dark=false,cut=false}){
  const crust=dark?'#a6582a':'#cd732f',top=dark?'#c0773b':'#e59943'
  // 面包的下半部挤在烤模里，上部三瓣撕开，切面朝向客人。
  g.soft(0,.0855,-.006,.341,.171,.214,crust)
  for(let j=-1;j<=1;j++){
    const x=.109*j,h=.162+.012*Math.cos(j*3.6)
    g.ball(x,.174,-.008,.159,h,.221,top)
    g.ball(x-.003,.188,.056,.132,h*.7,.102,dark?'#c97f3b':'#edab54')
    for(let q=-1;q<=1;q++)g.ball(x+.032*q,.25+.011*Math.cos(j*3.4)-Math.abs(q)*.009,-.026+.018*q,.012,.006,.023,'#ffe0a7',.58*j)
  }
  if(cut){
    g.soft(0,.09,.104,.307,.143,.014,'#ffdd93')
    for(let j=-1;j<=1;j++)g.ball(.102*j,.149,.103,.104,.107,.019,'#ffe3a1')
    for(let k=0;k<12;k++)g.ball(.129*Math.sin(9.02*k),.092+.057*Math.cos(4.71*k),.111,.008+k%4*.002,.013,.002,'#e1a45c')
  }else{
    g.soft(-.032,.085,.105,.086,.168,.011,'k#f6e1ba')
    g.soft(-.032,.204,.088,.085,.014,.102,'k#f6e1ba',0,.754)
    disk07(g,-.032,.098,.114,.054,.008,'p#a54130')
    for(let j=-1;j<=1;j++)g.box(-.032+j*.016,.045,.113,.009,.027,.006,'#c17541')
  }
}

function sourdough23(g,{dark=false}){
  g.detail('bowl',0,.062,0,.425,.124,.307,'k#a26738')
  for(let i=0;i<5;i++){
    const t=i*.25
    g.detail('ring',0,.019+t*.102,0,.305+t*.131,.019,.215+t*.106,i%2?'k#b77b41':'k#ecc385')
  }
  g.ball(0,.129,0,.385,.213,.266,dark?'#a4532a':'#d88337')
  // 弧形浅色割口与一侧较深的翻边。
  for(let k=-1;k<=1;k++){
    const a=.099*k
    const point=t=>{
      const z=t*.021,x=a+.3*z
      const y=.128+.106*Math.sqrt(1-(x/.193)**2-(z/.133)**2)
      return [x,y,z]
    }
    for(let j=-4;j<4;j++){
      const [x,y,z]=point(j),[u,v,w]=point(j+1)
      const width=.022-.004*Math.abs(j+.5)
      limb10(g,x+.006,y-.003,z,u+.006,v-.003,w,width+.009,dark?'#793621':'#ac5022')
      limb10(g,x-.005,y+.004,z,u-.005,v+.004,w,width,'#ffe4a2')
    }
  }
}

function leafTin23(g,{color='p#296355',height=.343,lid='m#c49658'}){
  const d=.225
  tin09(g,0,height*.455,0,d,height*.91,color)
  for(const [h,w,t] of [[.014,.232,.028],[height-.049,.237,.018],[height-.018,.234,.036]])tin09(g,0,h,0,w,t,lid)
  for(let h of [.053,height-.074])g.detail('ring',0,h,0,.231,.007,.231,'m#e4c083')
  const y=.468*height
  disk07(g,0,y,.109,.128,.013,'k#fff1cf')
  disk07(g,0,y,.116,.104,.005,color)
  limb10(g,-.018,y-.028,.123,.021,y+.033,.123,.006,'#ffe3a4')
  for(let j=0;j<3;j++){
    const q=j%2?1:-1
    g.ball(.013*q+(j-1)*.011,y+.006+(j-1)*.014,.125,.032,.009,.007,'#ffe1a4')
  }
  tin09(g,0,height+.009,0,.062,.018,'w#643621')
}

function foldedCoffee23(g,{color='p#3c6760'}){
  const kraft='k#cb955c'
  g.soft(0,.142,0,.231,.284,.158,kraft)
  for(const q of [-1,1])g.soft(0,.271,.046*q,.221,.011,.139,kraft,0,q*.923)
  g.soft(0,.327,0,.234,.047,.025,'k#e3b97f')
  g.soft(0,.352,.003,.224,.013,.039,'k#98603d')
  g.soft(0,.162,.082,.17,.166,.009,color)
  g.soft(0,.162,.088,.148,.144,.004,'#f7dfac')
  g.ball(0,.176,.094,.069,.087,.014,'#633624')
  for(let j=-2;j<3;j++)g.ball(.006*Math.sin(j*1.5),.176+j*.015,.102,.008,.018,.003,'#cc8749')
  for(let i of [0,1])g.box(0,.117-i*.011,.092,.096-i*.038,.005,.003,color)
}

// 盆沿、釉层、土和垂枝分开，叶片沿弯曲的茎长出。
function nurseryPot23(g,{color='g#499987',bloom=false}){
  g.detail('pot',0,.087,0,.24,.174,.24,color)
  for(const y of [.031,.151,.169])g.detail('ring',0,y,0,y<.1?.187:.248,.013,y<.1?.187:.248,y>.16?'m#deb077':color)
  tin09(g,0,.171,0,.214,.014,'#543a26')
  for(let j=0;j<7;j++){
    const f=frame(g,0,0,j*2.399)
    const r=.121+.025*(j%2),h=.245+.046*((j*3)%5)
    limb10(f,0,.168,0,0,h,.72*r,.009,'u#416b36')
    for(const q of [-1,1])f.ball(.026*q,h-.029,r*.51,.033,.023,.089,'u#5c9240',q*.78,-.6)
    if(!bloom||j%2){
      f.ball(0,h,r,.082,.031,.152,j%2?'u#30704c':'u#54953c',0,.265)
      f.ball(0,h+.014,r,.006,.007,.109,'#abcd74',0,.265)
    }else{
      for(let i=0;i<5;i++)f.ball(.027*Math.cos(i*1.257),h+.016+.024*Math.sin(i*1.257),r*.73,.049,.043,.024,j%4?'#e98376':'#ffedc1')
      f.ball(0,h+.018,r*.73+.013,.024,.024,.018,'#e69528')
    }
  }
}

function winterScreen23(g,{accent='#285747'}){
  // 三扇可独立落地的绢面小屏，边扇向内收。绢上远山、松针和飞雪。
  const timber='w#57392b'
  for(let i=-1;i<=1;i++){
    const f=frame(g,i*.597,.082*Math.abs(i),-i*.268)
    for(let q of [-1,1]){
      f.soft(q*.228,.045,0,.076,.09,.353,timber)
      f.soft(q*.298,.922,0,.047,1.752,.082,timber)
      for(let y of [.348,1.59])f.soft(q*.303,y,.045,.029,.108,.022,'m#e3b36a')
    }
    f.box(0,.941,0,.57,1.574,.04,'f#e4d8b8')
    for(let y of [.167,.416,1.724])f.soft(0,y,.022,.598,.048,.063,timber)
    for(let j=-3;j<=3;j++)f.box(j*.08,.292,.032,.014,.21,.021,timber)
    if(i===1)disk07(f,-.046,1.414,.031,.255,.015,'#d88152')
    for(let k=-1;k<=1;k++)f.ball(k*.143,.717+.071*Math.sin(i*3.5+k),.05,.261,.302,.018,'#96ab9c')
    f.box(0,.552,.066,.554,.228,.013,'p'+accent)
    for(let j=0;j<3;j++){
      const x=-.187+j*.191
      const h=.554+.14*Math.cos((j+i)*1.7)
      f.soft(x,.631+h*.291,.081,.014,h*.79,.021,timber)
      for(let b=0;b<3;b++){
        const w=.177-.029*b,y=.583+h*(.45+.23*b)
        f.ball(x,y,.088,w,.103,.018,'#385b50')
        f.ball(x-.008,y+.022,.101,w*.84,.061,.014,'#ffefcf')
      }
    }
    for(let j=0;j<7;j++)f.ball(.236*Math.sin(2.39*j+i),1.219+j*.066,.051,.023,.023,.013,'#fff3cf')
  }
}

Object.assign(streetAssets,{
  milkLoaf:asset11('作坊','三峰牛奶吐司',proofingLoaf23),
  sourBasket:asset11('作坊','藤篮割纹乡村面包',sourdough23),
  leafTin:asset11('作坊','叶纹铜盖茶罐',leafTin23),
  coffeeFold:asset11('作坊','折口烘焙豆袋',foldedCoffee23),
  nurseryPot:asset11('花木','垂叶釉陶盆',nurseryPot23),
  pineScreen:asset11('作坊','松雪三折绢屏',winterScreen23)
})
