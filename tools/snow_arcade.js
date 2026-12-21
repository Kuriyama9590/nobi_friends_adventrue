// 北口 · 经离线导出写入 Godot 的 MultiMesh，室内外共用同一套米制坐标。
function arcade07(add){
  signs06[14]=['雪灯电玩城','#172533','#fff4bf']
  signs06[15]=['雪夜合奏','#16384f','#ffdf9a']
  signs06.push(['奖券兑换','#235854','#fff7cd'],['合影小屋','#9d3547','#ffe3bb'],['二楼  音乐厅','#254559','#fffad2'])
  for(const name of ['Shell','Roof','Hall','Music','Stairs','LowerFront','UpperFront','Square']){
    add(name,g=>hall07(frame(g,-64,-73),name))
  }
  add('Rest',g=>gardens07(g))
  for(const y of [0,5])add(y?'MusicLid':'HallLid',g=>{
    const f=frame(g,-64,-73)
    // 环形吊灯沿窗布置，吊线与顶部线性灯错开。
    for(const [x,z,r,h] of [[6.6,18.82,1.595,3.356],[11.72,17.06,1.23,3.16],[16.27,18.75,1.858,3.652],[21.6,17.82,1.37,3.205]]){
      for(let j=0;j<36;j++){
        const a=j*Math.PI/18,u=x+r*Math.sin(a),v=z+r*Math.cos(a)
        f.box(u,y+h+.119,v,r*.18,.132,.112,graphite07,a)
        f.box(u,y+h,v,r*.18,.106,.11,y?'+ffedcc':'+b4fff2',a)
        if(j%9===0)f.box(u,y+(4.928+h)/2,v,.015,4.928-h,.015,graphite07)
      }
    }
    f.box(15,y+5.014,11,30,.07,22,'#11283b')
    for(let j=0;j<9;j++){
      const x=1.42+j*3.4
      f.box(x,y+4.885,11,.135,.18,22,graphite07)
      for(const z of [2.96,11,19.04])f.soft(x,y+4.792,z,.078,.055,3.5,'+ffe096')
    }
  })
  add('Hall/Grab',g=>grab07(frame(g,-62.58,-62.25,Math.PI/2),palette07[2]))
  add('Hall/Prize',g=>mascot07(frame(g,-62.58,-62.25,Math.PI/2),0,.806,-.121,.762,palette07[1]))
  add('Hall/Puck',g=>disk07(g,-51.66,.961,-68.92,.2,.047,navy07,0))
  for(const q of [-1,1])add(q<0?'Hall/LeftPad':'Hall/RightPad',g=>mallet07(frame(g,-52,-69.21),q))
}
function hall07(f,name){
  const {box:b,soft:s,ball:o}=f
  const dark='m#20384a',red='p#ab302e',gold='m#e5ac5f',oak='w#87442c',ice='#ecf6ff'
  if(name==='Square'){
    b(15,-.074,25.98,30,.164,8.08,'h#a1a8b6')
    square07(f)
  }else if(name==='Roof'){
    s(15,10.07,11,30.4,.5,22.44,dark)
    s(15,10.4,11,30.84,.22,22.636,ice)
    for(const q of [-1,1])s(15+q*15.24,10.541,10.8,.328,.213,21.9,frost)
    s(15,10.541,-.177,30.63,.213,.298,frost)
  }else if(name==='Shell'){
    for(const x of [.09,29.91])b(x,5,11,.18,10,22,dark)
    b(15,5,.09,30,10,.18,dark)
    facade07(f)
  }else if(name.endsWith('Front')){
    const base=name==='LowerFront'?0:5
    front07(f,base)
  }else if(name==='Stairs'){
    for(let j=0;j<2;j++){
      const x=26.5+2.1*j
      for(let i=0;i<16;i++){
        const z=14.1-7*(i+.5)/16,h=2.5*(j?2-(i+.5)/16:(i+.5)/16)
        b(x,h-.06,z,2,.22,.44,oak)
        b(x,h+.047,z,2,.022,.048,gold)
      }
      b(x,2.46,6.5,2.2,.2,1.25,oak)
    }
    stairs07(f)
  }else{
    const y=name==='Music'?5:0
    if(!y)b(27.6,-.052,9.78,4.8,.18,7.9,'#754035')
    b(12.6,y-.035,11,25.2,.19,22,'f#344358')
    for(const [z,d] of [[2.92,5.84],[17.86,8.28]])b(27.6,y-.035,z,4.8,.19,d,'f#344358')
    b(26.4,y+1.6,2.2,6,3.2,3.95,dark)
    b(28.25,y+1.9,16.45,2.9,3.8,2.7,dark)
    inside07(f,y)
    trim07(f,y)
  }
}
const palette07=['#b93238','#13716a','#e89032','#d9a3b4','#5889b6']
const navy07='m#19303e',brass07='m#edb75c',ivory07='#fff1cd',oak07='w#a75d36',ruby07='p#b92b35'
// 各机台与木构件都以局部坐标建造，圆柱绕局部 X 轴转向。
function disk07(f,x,y,z,d,h,c,a=Math.PI/2){f.detail('tin',x,y,z,d,h,d,c,0,a)}
function rod07(f,x,y,z,X,Y,Z,d,c){
  const u=X-x,v=Y-y,w=Z-z
  f.box((x+X)/2,(y+Y)/2,(z+Z)/2,d,d,Math.hypot(u,v,w),c,Math.atan2(u,w),-Math.atan2(v,Math.hypot(u,w)))
}
function star07(f,x,y,z,r,c){
  for(let i=0;i<6;i++){
    const a=Math.PI*i/3,U=t=>x+r*t*Math.sin(a),V=t=>y+r*t*Math.cos(a)
    rod07(f,x,y,z,U(1),V(1),z,.065*r,c)
    for(const q of [-1,1])rod07(f,U(.57),V(.57),z,U(.78)+q*.18*r*Math.cos(a),V(.78)-q*.18*r*Math.sin(a),z,.06*r,c)
  }
}
// 拱廊的尽端是一层通透的门厅。二层窗带由铝板和弧形收边包覆，屋檐和灯槽沿两侧折返。
const porcelain07='m#e7eceb',graphite07='m#172533',ash07='w#c08053'
function ribbon07(f,y,h,z,r,paint){
  const b=f.box,side=.42,cx=r-side,cz=z-r
  b(15,y,z-.066,30-2*cx,h,.132,paint)
  for(const q of [-1,1]){
    const x=15+q*(15-cx)
    b(x+q*r,y,cz*.5,.132,h,cz,paint)
    for(let j=0;j<14;j++){
      const a=(j+.5)*Math.PI/28
      b(x+q*(r-.066)*Math.sin(a),y,cz+(r-.066)*Math.cos(a),r*.114,h,.132,paint,q*a)
    }
  }
}
function facade07(f){
  const {soft:s,box:b}=f
  // 上下两条折板与下挂木质檐底
  for(const [y,h,z] of [[4.71,.68,22.89],[9.91,.68,23.21]]){
    b(15,y,21.8,29.9,h-.05,1.16,graphite07)
    b(15,y-h*.5+.021,22.19,27.75,.067,(z-22.19)*2,ash07)
    for(const [dy,H,D,c] of [[0,h,0,porcelain07],[-.41,.147,-.092,graphite07],[-.46,.037,-.073,'+fff3d6'],[.365,.073,-.028,graphite07]])
      ribbon07(f,y+dy,H,z+D,1.49,c)
  }
  ribbon07(f,10.35,.14,23.19,1.49,frost)
  b(15,10.32,22.256,28.26,.195,1.849,frost)
  // 侧面保留隔声实墙，首层深色石基、楼上银灰隔板与竖向压条。
  for(const q of [-1,1]){
    const x=15+q*15.103
    for(let j=0;j<12;j++){
      const z=.91+j*1.821
      b(x,2.11,z,.202,4.2,1.803,'m#384755')
      b(x,7.29,z,.202,4.45,1.803,'m#8c9ca4')
      if(j%3===1)for(let k=0;k<6;k++)b(x+.125*q,7.29,z-.77+k*.303,.211,4.36,.069,porcelain07)
    }
    for(const y of [1.12,7.14])b(x+.122*q,y,11,.041,.061,21.7,'+9be5ee')
  }
  // 首层内退，门洞净宽四米。深灰墙面上横向延伸的店名灯箱。
  b(15,4.941,23.027,9.49,2.211,.55,graphite07)
  b(15,5.081,23.321,7.04,1.573,.03,'@14#ffffff')
  s(15,3.847,23.32,9.84,.171,3.188,porcelain07)
  b(15,3.747,23.315,9.643,.061,3.048,ash07)
  for(const z of [22.359,24.597])b(15,3.711,z,9.451,.037,.088,'+fff5d2')
  for(let i=0;i<8;i++)disk07(f,10.903+1.17*i,3.688,23.46,.188,.047,'+fffbea',0)
  for(const q of [-1,1]){
    b(15+q*3.29,2.006,22.125,2.391,.076,.055,'+a3d8cf')
    b(15+q*3.29,.237,22.09,2.405,.212,.121,graphite07)
    b(15+q*4.67,1.912,22.282,.44,3.82,.781,graphite07)
    b(15+q*4.657,1.946,22.682,.083,3.548,.04,'+ffebba')
    for(const x of [2.079,4.47])b(15+q*x,1.918,22.092,.128,3.816,.213,graphite07)
    b(15+q*2.27,1.19,22.261,.053,.78,.073,porcelain07)
    for(const y of [.86,1.52])b(15+q*2.27,y,22.17,.054,.048,.217,porcelain07)
  }
  // 背面与侧面连成一圈，屋顶俯视时可见落雪的女儿墙和分缝。
  for(let j=0;j<15;j++){
    const x=1+j*2
    b(x,2.115,-.049,1.97,4.21,.18,'m#364a58')
    b(x,7.24,-.049,1.97,4.46,.18,'m#80939c')
  }
  for(const y of [4.71,9.91]){
    b(15,y,-.155,30.86,.683,.32,porcelain07)
    b(15,y-.411,-.138,30.78,.104,.244,graphite07)
  }
  // 西角用天然木色格栅，东面窄屏呈现雪夜极光。避免在玻璃前挂大件。
  b(1.878,4.78,22.18,3.759,9.54,.639,graphite07)
  for(let k=0;k<17;k++){
    const x=.12+.218*k
    for(const [y,h] of [[2.113,4.186],[7.243,4.274]])b(x,y,22.535,.103,h,.465,ash07,-.31)
    if(k%4===0)b(x,2.158,22.746,.025,4.018,.04,'+ffce92')
  }
  s(27.344,4.785,22.402,5.311,9.487,1.123,graphite07)
  b(27.344,4.868,22.987,4.857,8.786,.057,'d#253051')
  for(const q of [-1,1])b(27.344+2.537*q,4.823,22.987,.028,9.165,.043,'+8ce5de')
  // 局部雪松与窗内悬挂的星点，沿街留出完整步道。
  for(const [x,k] of [[4.49,2.83],[5.82,1.809],[23.852,2.337]]){
    snowCedar(f,x,21.18,k)
    disk07(f,x,.281,21.185,.922,.543,graphite07,0)
  }
  for(const [x,y] of [[6.3,2.636],[8.48,3.12],[21.548,2.931],[23.123,3.283]]){
    b(x,(4.2+y)/2,21.33,.014,4.2-y,.014,porcelain07)
    star07(f,x,y,21.33,.263,'+ffeab8')
  }
}
function front07(f,y){
  const {box:b}=f
  const spans=y?[[0,30,14]]:[[0,10.41,5],[10.41,12.93,1],[17.07,19.59,1],[19.59,30,5]]
  for(const [l,r,n] of spans){
    const w=(r-l)/n
    for(let j=0;j<=n;j++){
      const x=l+j*w
      b(x,y+2.32,21.973,.082,4.637,.166,graphite07)
      if(j<n)b(x+w/2,y+2.28,21.937,w-.036,4.498,.022,'v#70bad6')
    }
    b((l+r)/2,y+.154,21.99,r-l,.302,.22,graphite07)
    b((l+r)/2,y+3.654,21.984,r-l,.053,.139,graphite07)
    b((l+r)/2,y+4.061,21.69,r-l,.063,.129,'+ffe2bd')
    if(y)b((l+r)/2,y+1.08,21.793,r-l,.078,.101,graphite07)
  }
}
function square07(f){
  const {box:b,ball:o}=f
  for(const i of [-1,1]){
    const x=15+i*3.12
    b(x,.016,26,.156,.016,7.91,'#d0e8e9')
    for(let j=0;j<8;j++)b(x+i*.31,.02,22.57+j,.277,.017,.277,'#658d96',Math.PI/4)
    for(let j=0;j<4;j++){
      const u=15+i*(.45+j*.91)
      b(u,.02,22.96,.875,.03,1.8,'f#294554')
    }
    for(const u of [15.9,17]){
      const X=15+i*u
      snowCedar(f,X,24,5.15+(u-16)*1.4)
      for(let j=0;j<6;j++)o(X+Math.sin(j),.15,24+j*.85,1.55,.83+.3*Math.cos(j),1.6,frost)
    }
    for(let j=0;j<6;j++){
      const X=15+i*(5.65+j*1.52)
      o(X,.132,22.16,1.91,.554+.153*Math.sin(j*3),.62,frost)
    }
  }
}
function stairs07(f){
  for(let k=0;k<2;k++)for(const q of [-1,1]){
    const x=26.5+2.1*k+q*.96
    for(let i=0;i<=8;i++){
      const z=14.1-i*.875,h=k?5.06-i*.3125:.06+i*.3125
      f.box(x,h+.4,z,.056,1,.066,navy07)
    }
    for(const h of [.16,.88])rod07(f,x,h+(k?5.06:.06),14.1,x,2.56+h,7.1,.089,h>.6?brass07:navy07)
  }
  f.box(27.5,3,5.93,4.36,.87,.12,navy07)
  f.box(27.5,3.47,5.93,4.36,.08,.13,brass07)
}
function mascot07(f,x,y,z,k,c){
  const {ball:o}=f
  o(x,y+.21*k,z,.49*k,.46*k,.42*k,ivory07)
  o(x,y+.4*k,z,.39*k,.126*k,.39*k,c)
  o(x,y+.55*k,z,.454*k,.39*k,.41*k,ivory07)
  for(const sign of [-1,1])o(x+sign*.088*k,y+.564*k,z+.19*k,.056*k,.058*k,.038*k,navy07)
  o(x,y+.509*k,z+.212*k,.076*k,.063*k,.111*k,'#e7692c')
  o(x,y+.702*k,z,.447*k,.085*k,.431*k,c)
  o(x,y+.761*k,z,.323*k,.219*k,.35*k,c)
  o(x+.08*k,y+.875*k,z,.122*k,.102*k,.123*k,ivory07)
}
function crane07(f,c,working=false){
  const {box:b,soft:s,ball:o}=f
  s(0,.42,0,1.58,.73,1.29,c)
  s(0,.399,.66,.76,.41,.08,ivory07)
  s(0,.397,.712,.659,.327,.05,navy07)
  b(0,1.535,-.587,1.52,1.54,.113,'#2a5966')
  b(0,.762,0,1.49,.083,1.194,'+ffe0b2')
  for(const q of [-1,1]){
    b(q*.744,1.55,0,.096,1.66,1.21,ivory07)
    b(q*.739,1.55,.621,.042,1.68,.061,'+ffbd5e')
  }
  s(0,2.42,0,1.62,.4,1.34,c)
  s(0,2.377,.673,1.411,.235,.055,ivory07)
  for(let i=-2;i<=2;i++)o(i*.243,2.374,.708,.09,.09,.053,i?c:brass07)
  for(let j=0;j<5;j++)if(!working||j!==1)mascot07(f,(j%3-1)*.45+(j>2?.22:0),.806,j>2?.29:-.121,.81-j*.048,palette07[j])
  controls07(f)
  if(!working)grab07(f,c)
}
function grab07(f,c){
  const {box:b,soft:s}=f
  b(.158,2.064,.174,.043,.418,.051,navy07)
  s(.158,1.916,.174,.28,.218,.254,c)
  for(const q of [-1,1]){
    rod07(f,.158,1.91,.174,.158+.196*q,1.719,.174,.045,brass07)
    rod07(f,.158+.196*q,1.719,.174,.158+.12*q,1.596,.174,.04,navy07)
  }
}
function controls07(f){
  const {soft:s,box:b,ball:o}=f
  s(0,.807,.703,1.338,.136,.29,ivory07)
  b(-.38,.938,.75,.052,.193,.055,navy07)
  o(-.38,1.022,.75,.142,.141,.14,ruby07)
  disk07(f,.371,.913,.751,.179,.07,'+ff9048',0)
}
function mallet07(f,q){
  disk07(f,1.31*q,.971,.23*q,.305,.079,q>0?ruby07:'#187597',0)
  disk07(f,1.31*q,1.053,.23*q,.139,.124,ivory07,0)
}
function hockey07(f,working){
  const {box:b,soft:s}=f
  s(0,.497,0,3.98,.636,2.01,navy07)
  s(0,.842,0,4,.121,2,'+8ce2ed')
  s(0,.899,0,3.941,.066,1.929,'#78c9d3')
  for(const q of [-1,1]){
    s(0,.925,q*.994,4.012,.126,.109,ivory07)
    const c=q>0?ruby07:'#187597'
    s(1.94*q,.901,0,.217,.216,2.05,c)
    b(1.83*q,.775,0,.35,.099,.774,navy07)
    for(const z of [-.555,.555])s(1.494*q,.22,z,.56,.31,.55,c)
    if(!working)mallet07(f,q)
  }
  disk07(f,0,.934,0,.97,.01,ivory07,0)
  disk07(f,0,.94,0,.914,.01,'#78c9d3',0)
  b(0,.949,0,.041,.009,1.99,ivory07)
  if(!working)disk07(f,.34,.961,.29,.2,.047,navy07,0)
}
function inside07(f,y){
  const {soft:s,box:b,ball:o}=f
  const side=y?'#1b4759':'#245560'
  for(let j=0;j<16;j++){
    const x=.64+1.91*j
    b(x,y+2.58,.26,1.84,4.97,.161,j%2?side:navy07)
    b(x,y+2.63,.371,.052,4.69,.061,brass07)
    if(j%2)star07(f,x,y+3.7,.44,.5,'+ffca78')
  }
  for(const q of [0,1]){
    for(let j=0;j<9;j++){
      b(q?29.79:.21,y+2.72,1.43+j*2.39,.073,4.54,2.33,j%2?side:oak07)
      b(q?29.741:.259,y+3.92,1.43+j*2.39,.057,.09,2.32,'+ffc781')
    }
    b(13.3,y+.082,12.6+q*4,22.3,.02,.097,brass07)
  }
  for(let j=0;j<4;j++){
    disk07(f,15,y+.093+.004*j,12.86,9.97-j*.26,.011,[navy07,brass07,side,y?'#23384a':'#503653'][j],0)
  }
  for(let j=0;j<24;j++){
    const a=Math.PI*j/12
    b(15+3.92*Math.sin(a),y+.121,12.86+3.92*Math.cos(a),.166,.014,.166,brass07,a+.785)
  }
  for(const q of [-1,1]){
    const z=16.45+q*.594
    b(26.77,y+1.51,z,.102,2.89,1.18,'m#93a6ab')
    b(26.708,y+1.61,z,.023,.126,1.16,brass07)
    b(26.695,y+1.71,16.45+q*1.28,.068,3.23,.093,'+ffe2a7')
  }
  b(26.67,y+3.28,16.45,.12,.194,.758,'+58c3a0')
  board06(f,y?87:86,26.56,y+2.14,4.265,3.16,.812)
  for(let k=0;k<7;k++)b(24.1+k*.8,y+3.153,4.223,.031,.627,.044,brass07)
  board06(frame(f,26.64,16.45,-Math.PI/2),94,0,y+2.77,0,1.27,.39)
  if(y){music07(f,y);return}
  for(let j=0;j<5;j++){
    crane07(frame(f,1.42,6.91+j*1.922,Math.PI/2),palette07[j],j===2)
    crane07(frame(f,6.26,6.91+j*1.922,-Math.PI/2),palette07[(j+2)%5])
  }
  for(const x of [12,18])hockey07(frame(f,x,3.79),x===12)
  // 兑换柜和三层奖品格
  s(3.96,.603,3.684,6,1.1,1.044,side)
  s(3.96,1.158,3.684,6.16,.153,1.149,oak07)
  board06(f,29,4,.684,4.234,2.45,.59)
  for(let j=0;j<3;j++){
    b(3.89,.35+j*.97,1.09,6.58,.12,1,oak07)
    for(let i=0;i<8;i++)mascot07(f,1.119+i*.799,.415+j*.97,1.191,.93,palette07[(i+j)%5])
  }
  board06(f,29,3.86,3.817,.78,5.03,1.045)
  for(let i=0;i<2;i++){
    const x=2.19+3.313*i
    s(x,1.67,19.852,3.24,3.26,3.24,i?'#2c6662':'#873c56')
    for(let j=0;j<10;j++)s(x+(j-4.5)*.261,1.28,18.2,.3,2.39,.23,j%2?'f#d87974':'f#a83849')
    board06(frame(f,x,18.01,Math.PI),30,0,2.87,0,2.82,.61)
    for(let j=-4;j<=4;j++){
      const h=.885+.39*Math.cos(j*1.5)
      s(x+.263*j,1.663,21.487,.126,h,.088,j<1?'+6ee3d2':'+ffb579')
    }
  }
  for(let i=0;i<3;i++)crane07(frame(f,19.71+i*1.795,20.1,Math.PI),palette07[i])
  board06(f,15,15,3.62,.83,6.03,1.33)
}
function drum07(f,y,col){
  const {box:b,soft:s,ball:o}=f
  for(const q of [-1,1]){
    for(const v of [-1,1])rod07(f,q*.53,y+.141,.56*v,q*.53,y+.81,-.41*v,.164,oak07)
    s(q*.52,y+.166,0,.26,.2,1.426,navy07)
  }
  const a=.78
  for(const [d,h,w,c] of [[-.29,.69,1.392,col],[-.284,.28,1.452,col],[-.559,.08,1.441,brass07],[-.027,.122,1.519,navy07],[.05,.071,1.48,brass07],[.105,.074,1.402,ivory07]]){
    disk07(f,0,y+.924+d*Math.cos(a),d*Math.sin(a),w,h,c,a)
  }
  for(let j=0;j<24;j++){
    let v=Math.cos(j*Math.PI/12)*.624
    o(.624*Math.sin(j*Math.PI/12),y+.924+.146*Math.cos(a)-v*Math.sin(a),.146*Math.sin(a)+v*Math.cos(a),.05,.05,.05,navy07)
  }
}
function music07(f,y){
  const {box:b,soft:s,ball:o}=f
  for(const q of [-1,1]){
    const x=15+q*2.48
    const c=q===1?'p#197f80':ruby07
    drum07(frame(f,x,6.1),y,c)
    s(x,y+1.6,4.94,2.25,3,.706,navy07)
    s(x,y+1.93,5.326,2.03,1.931,.079,c)
    star07(f,x,y+2.11,5.404,.687,'+fff4bc')
    for(const sign of [-1,1])b(x+sign*1.071,y+1.833,5.412,.071,2.31,.09,'+ffac47')
    b(x,y+3.073,4.95,2.573,.145,.99,brass07)
    for(const v of [-1,1])s(x+v*.676,y+3.163,5.083,1.152,.084,.225,q>0?'+78edda':'+ff9d84')
    const u=15+q*5.054
    s(u,y+2.06,1.51,1.29,4.073,1.167,navy07)
    for(const h of [.97,2.19,3.4])for(const [r,z,k] of [[1,2.128,brass07],[.91,2.182,'#293849'],[.37,2.23,'#0e1b28']])disk07(f,u,y+h,z,r,.079,k)
  }
  s(15,y+2.429,1.15,8.66,4.79,.74,'#1d243b')
  board06(f,15,15,y+4.08,1.611,6.24,1.379)
  for(let i=-18;i<=18;i++){
    const h=1.3+.81*Math.sin(i*4.553)
    b(15+i*.217,y+.57+h*.5,1.596,.142,h,.081,i%2?'+fa6860':'+58c3a0')
  }
  board06(frame(f,.413,5.17,Math.PI/2),84,0,y+3.125,0,3.81,.97)
  for(let j=0;j<3;j++)drum07(frame(f,2.09,1.86+j*2.44,Math.PI/2),y,ruby07)
  for(let j=0;j<3;j++){
    const x=1.658+j*1.909
    s(x,y+.76,13,1.811,1.373,2,navy07)
    s(x,y+1.545,13.205,1.71,.124,1.346,'+71beab',0,.29)
    board06(f,[84,88,83][j],x,y+2.117,12.567,1.79,.506)
  }
  for(const [x,z,n] of [[4.58,20,5],[17.4,21.253,8]]){
    for(let i=0;i<n;i++){
      const u=x+(i-(n-1)*.5)*1.443
      s(u,y+.343,z,1.438,.61,1.16,'l#32535d')
      s(u,y+.935,z+.47,1.434,.797,.275,'l#406579',0,-.1)
      s(u,y+.678,z,1.347,.122,.877,'l#589797')
    }
  }
}
function gardens07(g){
  for(let kind=0;kind<2;kind++){
    const x=kind?46.5:-24.5,w=kind?11:8,d=kind?13:10
    const f=frame(g,x,-35,Math.PI),{box:b,soft:s,ball:o}=f
    b(0,-.057,2,w,.142,4.025,'k#b9a593')
    b(0,-.077,-d/2,w,.19,d,'#e9f0fc')
    for(const sign of [-1,1]){
      for(let j=0;j<d;j++){
        const u=(w/2-.26)*sign
        b(u,.482,-j-.5,.18,.98,.977,oak07)
        b(u,1,-j-.5,.254,.156,1.111,frost)
        if(j%3===1)lantern06(f,u,1.499,-j-.5,.688,false)
      }
      snowCedar(f,(w*.5-1.63)*sign,-d+2,5.5+sign*.75)
    }
    for(let j=0;j<9;j++){
      const u=w*(.5-(j+.5)/9)
      o(u,.481,-d+1.19,2,1.42,1.65,'u#286553')
      o(u,.952,-d+1.19,1.866,.59,1.61,frost)
    }
    bench06(f,0,-1.254)
    for(const u of [-1.24,1.24])b(u,.596,-1.661,.12,1.138,.12,navy07)
    for(const y of [.777,.983])s(0,y,-1.614,2.656,.177,.1,oak07)
    if(kind){
      for(let j=0;j<48;j++){
        const a=j*Math.PI/24,h=1.47+2.62*Math.cos(a)
        if(h<0)continue
        const x=2.62*Math.sin(a)
        const A=a+Math.PI/24
        rod07(f,x,h,-2.56,2.62*Math.sin(A),1.47+2.62*Math.cos(A),-2.56,.216,ruby07)
        o(x,h,-2.56,.253,.253,.22,ruby07)
        o(x,h,-2.36,.121,.126,.125,'+ffda88')
        if(h>3.05)o(x,h+.126,-2.546,.51,.23,.351,frost)
      }
      star07(f,0,3.044,-2.39,.618,'+ffcc71')
      b(0,3.77,-2.401,.027,.467,.027,brass07)
      for(let i=0;i<21;i++)for(const q of [-1,1]){
        const x=q*(2.23+(i%5)*.45),z=-.8-Math.floor(i/5)*.649,h=.49+.242*Math.cos(i*4.55)
        f.detail('planter',x,h*.5,z,.535,h,.542,'g#30505b')
        leafSpray(f,x,h,z,.44,i,7)
        winterFlower(f,x,h+.212,z,.493,i*.54,1.035,i)
      }
    }else{
      s(2.572,1.139,-1.114,1.664,2.244,1.12,ruby07)
      s(2.572,2.332,-1.114,1.765,.18,1.16,frost)
      board06(f,20,2.57,1.98,-.482,1.273,.311)
      b(2.57,1.351,-.537,1.43,.946,.085,'+ffe8af')
      for(let i=0;i<21;i++){
        const u=1.992+i%7*.192,h=1.626-Math.floor(i/7)*.312
        disk07(f,u,h,-.454,.136,.183,palette07[i%5],0)
        b(u,h,-.377,.109,.045,.014,ivory07)
        o(u,h-.117,-.411,.068,.039,.034,'+44ffae')
      }
      s(2.57,.369,-.519,.931,.221,.088,navy07)
      b(2.984,.709,-.502,.369,.202,.092,navy07)
      mascot07(f,-2.445,.04,-.887,1.95,ruby07)
      for(let i=0;i<3;i++){
        b((i-1)*1.956,1.589,-2.08,.161,3.102,.157,oak07)
        lantern06(f,(i-1)*1.425,2.326,-1.159,1.111,i!==1)
      }
      for(let i=0;i<2;i++)b(0,2.977+i*.124,-1.301,4.59,.134,2.34,i?frost:navy07,0,.134)
    }
  }
}
// 侧墙饰板、灯带与连续的踢脚线。楼梯间用封闭矮墙收住悬空的踏步。
function trim07(f,y){
  const {box:b,soft:s,ball:o}=f
  for(const x of [.155,29.845]){
    for(const z of [1.47,6.25,11.03,15.81,20.59])s(x<1?.408:29.592,y+3.225,z,.088,1.282,.136,'+99e4e4')
    for(const h of [.269,1.114,4.784])b(x,y+h,11,.521,.135,22,oak07)
    b(x,y+4.645,11,.482,.044,22,'+ffc378')
    b(x,y+2.524,11,.138,4.987,22,navy07)
  }
  for(const h of [.289,1.13,4.747])b(15,y+h,.19,30,.114,.584,oak07)
  b(15,y+4.639,.24,30,.052,.464,'+ffe085')
  b(15,y+2.51,.118,30,5,.113,navy07)

  for(const side of [-1,1]){
    b(15+side*7.45,y+4.531,.73,14.9,.071,.061,'+94dbdf')
    for(const z of [14.996,17.906]){
      b(28.31,y+1.944,z,3.012,3.826,.165,'w#71342f')
      for(let k=0;k<6;k++)b(27.014+.529*k,y+1.942,z+side*.101,.128,3.822,.117,brass07)
      star07(f,28.35,y+2.14,z+.267,.741,'+ffcd75')
    }
  }
  s(28.25,y+3.938,16.45,3.316,.279,3.35,oak07)
  b(28.292,y+3.776,18.06,3.18,.074,.082,'+ffe7a4')
  for(let j=0;j<9;j++){
    b(23.704+j*.688,y+1.636,4.196,.116,3.16,.088,oak07)
    if(j%2===0)b(23.704+j*.688,y+3.465,4.192,.078,.773,.07,'+ffdfae')
  }
  if(!y){
    for(let j=0;j<16;j++){
      const z=14.1-7*(j+.5)/16,h=2.5*(j+.5)/16
      b(26.493,h*.5,z,1.961,h,.438,navy07)
      b(28.611,(5-h)*.5,z,1.96,5.-h,.438,navy07)
    }

  }
}
