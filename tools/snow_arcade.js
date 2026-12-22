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
  for(let i=0;i<13;i++){
    const cab=g=>craneAnchor07(frame(g,-64,-73),i)
    add('Hall/Slide'+i,g=>slide07(cab(g)))
    add('Hall/Grab'+i,g=>grab07(cab(g),cabinetPaint07[i]))
    add('Hall/Prize'+i,g=>plush07(cab(g),0,.825,-.086,.813,i))
  }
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
    b(12.6,y-.035,11,25.2,.19,22,y?'f#455275':'f#55817e')
    for(const [z,d] of [[2.92,5.84],[17.86,8.28]])b(27.6,y-.035,z,4.8,.19,d,y?'f#455275':'f#55817e')
    b(26.4,y+1.6,2.2,6,3.2,3.95,dark)
    lift07(f,y)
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
// 每台一个主角。局部坐标原点为底面，+Z 面向玩家，单位米。
const plushCoats07=['#fff3df','#cb804d','#354b6a','#ed9456','#78bb8a','#c1dedf','#f5b8bd','#865142','#6375ab','#40475a','#69b9b7','#efbfa3','#e4e6fc']
const cabinetPaint07=['#ba5472','#ce793b','#417ca2','#d55842','#418c77','#5b98b2','#db8096','#965744','#655ba2','#376073','#458d8e','#d76e56','#7f76b1']
function plush07(g,x,y,z,k,id,yaw=0){
  const f=frame(g,x,z,yaw),kind=id%6
  const fur='f'+plushCoats07[id],cream='f#fff4dd',eye='#382737',pink='f#f29d99'
  const scarf='f'+cabinetPaint07[(id+3)%13]
  const o=(u,v,w,a,b,d,col,t=0)=>f.ball(u*k,y+v*k,w*k,a*k,b*k,d*k,col,0,t)
  const body=kind===2||kind===5
  o(0,.247,0,.426,.438,.36,fur)
  o(0,.234,.108,.334,.312,.186,cream)
  for(const q of [-1,1]){
    o(q*.14,.092,.095,.178,.149,.227,kind===2?'#f2ac53':fur)
    o(q*.208,.232,.039,.133,.235,.156,fur,.49)
  }
  // 大头、布耳、眼珠高光、绣线嘴与围巾结。
  o(0,.521,0,.587,.487,.488,fur)
  if(body||kind===3)o(0,.48,.128,.49,.327,.233,cream)
  for(const q of [-1,1]){
    const ex=.154*q
    if(kind===0){
      o(ex,.805,0,.146,.391,.137,fur,.09*q)
      o(ex,.824,.052,.08,.266,.055,pink)
    }else if(kind===1){
      o(q*.221,.697,0,.19,.199,.128,fur)
      o(q*.221,.697,.052,.12,.124,.067,'#efb28d')
    }else if(kind===3){
      f.cone(q*.179*k,y+.747*k,0,.113*k,.212*k,fur)
      o(q*.179,.729,.05,.098,.113,.072,pink)
    }else if(kind===4){
      o(ex,.705,0,.225,.222,.235,fur)
      o(ex,.724,.073,.166,.147,.112,cream)
    }
    const u=q*(kind===4?.154:.124),v=kind===4?.722:.533,w=kind===4?.128:.23
    o(u,v,w,.052,.064,.031,eye)
    o(u-.009,v+.016,w+.015,.018,.019,.01,'#fffef5')
    o(q*.18,.463,.197,.087,.041,.033,pink)
    if(kind===3||kind===5)for(let j=0;j<2;j++)o(q*(.151+j*.042),.441-j*.014,.225,.016,.016,.018,eye)
  }
  if(kind===2)o(0,.48,.246,.124,.069,.104,'#f3a64b')
  else{
    o(0,.456,.214,.202,.128,.106,cream)
    o(0,.481,.267,.063,.042,.034,kind===0||kind===3?'#ac5c55':eye)
    for(const q of [-1,1])o(q*.022,.44,.267,.053,.015,.013,eye)
  }
  o(0,.325,0,.482,.101,.424,scarf)
  o(.117,.259,.191,.098,.175,.055,scarf,.14)
  o(.108,.311,.205,.102,.088,.066,'#ffcf78')
  if(kind===2||kind===5){
    o(0,.748,0,.351,.071,.313,scarf)
    o(0,.79,0,.283,.125,.271,scarf)
    o(.038,.865,0,.094,.094,.094,cream)
  }
}
function craneAnchor07(f,i){
  return i>=10?frame(f,19.71+(i-10)*1.795,20.1,Math.PI):frame(f,i<5?1.42:6.26,6.91+(i%5)*1.922,i<5?Math.PI/2:-Math.PI/2)
}
function crane07(f,i,preview=false){
  const {box:b,soft:s,ball:o}=f,c=cabinetPaint07[i],rim='p'+c
  const matte='p#fff0d6',metal='m#bda37e',inside=['#975065','#975c40','#355875','#954a48','#33685c','#467287'][i%6]
  s(0,.18,0,1.5,.238,1.19,navy07)
  s(0,.494,0,1.63,.656,1.33,rim)
  s(0,.213,0,1.627,.047,1.336,metal)
  s(-.158,.483,.66,.849,.405,.078,matte)
  s(-.158,.484,.701,.776,.319,.053,'#46344a')
  s(-.158,.379,.719,.726,.066,.031,inside)
  s(.489,.478,.675,.234,.348,.051,navy07)
  s(.49,.534,.709,.136,.026,.017,brass07)
  disk07(f,.49,.421,.717,.071,.029,'+bafdeb')
  b(0,1.61,-.592,1.568,1.65,.113,inside)
  s(0,.78,0,1.55,.089,1.25,matte)
  // 半透明侧窗、背板山丘和小星点；正面保留通透无反光的取景口。
  for(const q of [-1,1]){
    b(q*.765,1.593,0,.045,1.624,1.201,'v#b6e5ef')
    for(const v of [-.574,.593])s(q*.759,1.584,v,.112,1.695,.118,matte)
    b(q*.757,1.631,.66,.038,1.538,.032,'+ffdea4')
    o(.356*q,1.036,-.513,1.16,q<0?.83:1.22,.077,c)
    b(q*.49,2.277,0,.035,.051,1.157,metal)
    star07(f,q*.418,1.84+q*.112,-.508,.141,'+fff0b6')
  }
  for(let j=0;j<11;j++)o(.632*Math.sin(j*7.8),1.51+.68*Math.abs(Math.sin(3.81*j)),-.49,.028,.028,.021,'+ffdaa0')
  // 面向大厅的背板放一只动物脚印和检修格栅。
  b(0,1.561,-.667,1.51,1.577,.083,rim)
  disk07(f,0,1.688,-.72,.976,.045,matte)
  o(0,1.595,-.757,.392,.255,.043,c)
  for(let q=-1;q<=1;q++)o(q*.215,1.839-Math.abs(q)*.061,-.757,.151,.176,.046,c)
  for(let j=0;j<4;j++)s(0,1.115-.057*j,-.718,.667,.024,.027,inside)
  s(0,2.475,0,1.678,.37,1.389,rim)
  s(0,2.289,.014,1.638,.061,1.359,matte)
  b(0,2.25,.409,1.283,.034,.08,'+fff3c0')
  s(0,2.476,.661,1.502,.227,.113,matte)
  // 立体动物爪印徽章，四周镶小灯泡。
  disk07(f,0,2.49,.735,.362,.058,metal)
  disk07(f,0,2.49,.77,.328,.031,rim)
  o(0,2.451,.799,.147,.102,.035,ivory07)
  for(let q=-1;q<=1;q++)o(q*.079,2.545-Math.abs(q)*.023,.799,.059,.068,.033,ivory07)
  for(const q of [-1,1])for(let j=0;j<4;j++)disk07(f,q*(.277+j*.124),2.48,.73,.06,.032,j%2?rim:'+fff5c3')
  for(let j=0;j<12;j++)o((j-5.5)*.112,.862,.506,.127,.119,.116,j%2?c:'#ffdc94')
  for(const q of [-1,1]){
    plush07(f,.456*q,.828,-.224,.72,(i+q+13)%13,-q*.24)
    plush07(f,.337*q,.829,.265,.579,(i+q*3+13)%13,-q*.35)
  }
  b(0,2.241,-.086,1.31,.061,.083,navy07)
  if(preview){slide07(f);plush07(f,0,.825,-.086,.813,i);grab07(f,c)}
  controls07(f)
}
function slide07(f){
  f.soft(0,2.187,-.086,.306,.086,.179,brass07)
}
function grab07(f,c){
  const {box:b,soft:s}=f
  b(0,2.196,-.086,.042,.577,.045,navy07)
  s(0,1.977,-.086,.268,.19,.239,'p'+c)
  s(0,1.909,-.086,.267,.058,.25,ivory07)
  for(const q of [-1,1]){
    rod07(f,0,1.94,-.086,.229*q,1.716,-.086,.047,brass07)
    rod07(f,.229*q,1.716,-.086,.167*q,1.583,-.086,.045,navy07)
    disk07(f,.224*q,1.716,-.06,.067,.049,ivory07)
    f.ball(.165*q,1.58,-.086,.059,.063,.055,'#b85b4f')
  }
}
function exchange07(f){
  const {soft:s,box:b,ball:o}=f,cream='p#fff0d7',berry='#af495d',green='#36817e'
  // 暖白抽屉台，面朝入口。奖品架中间给接待员和圆窗留空。
  s(3.96,.59,3.684,6.06,1.08,1.02,green)
  for(let i=0;i<28;i++)s(1.19+.206*i,.627,4.192,.149,.86,.062,'w#bb8055')
  s(3.96,.203,3.68,6.08,.072,1.074,brass07)
  s(3.96,1.158,3.684,6.21,.165,1.174,cream)
  b(3.96,1.063,4.227,5.97,.032,.023,'+ffe6ab')
  board06(f,29,4,.656,4.259,1.78,.436)
  for(const q of [-1,1]){
    const x=3.96+q*2.194
    s(x,1.892,1.116,2.12,3.71,1.222,cream)
    for(let j=0;j<3;j++){
      const h=.402+j*1.058
      s(x,h+.468,1.486,1.93,.994,.635,j===1?'#528885':berry)
      b(x,h,1.55,1.99,.084,.89,oak07)
      b(x,h+.92,1.74,1.86,.032,.143,'+ffe8b5')
      for(let i=0;i<3;i++)plush07(f,x+(i-1)*.604,h+.042,1.818,.813,(j*3+i+q+13)%13,-i*.085)
    }
    rod07(f,x,4.92,3.44,x,3.157,3.44,.034,brass07)
    o(x,3.135,3.44,.596,.381,.596,green)
    o(x,3.023,3.44,.538,.274,.538,'+ffe7b6')
  }
  disk07(f,3.96,3.09,.655,1.652,.151,brass07)
  disk07(f,3.96,3.09,.765,1.525,.132,'#24445b')
  star07(f,3.96,3.09,.859,.525,'+fff4c0')
  s(4,.532,2.72,1.66,.954,.8,oak07)
  villager10(f,4,1.012,2.77,0,2,{apron:green,trim:'#f2bd63',hat:'beret',hatCol:berry})
  s(4,1.258,3.675,1.66,.038,.746,'l#347076')
  for(let j=0;j<4;j++)s(4.29,1.292+j*.02,3.72,.353,.023,.17,j%2?berry:'#ffdb86',j*.11)
  // 按铃、票卷与收银机。
  disk07(f,3.38,1.301,3.951,.233,.044,navy07,0)
  o(3.38,1.339,3.951,.209,.124,.209,brass07)
  o(3.38,1.421,3.951,.053,.053,.053,navy07)
  s(5.527,1.333,3.68,.861,.205,.526,green)
  s(5.527,1.627,3.729,.696,.408,.136,cream,0,-.18)
  s(5.527,1.62,3.797,.604,.317,.036,navy07,0,-.18)
  for(let j=0;j<6;j++)b(5.357+.068*j,1.61,3.837,.033,.069+.099*Math.abs(Math.sin(j)),.015,'+b5ffd8')
  plush07(f,2.086,1.245,3.714,.735,0,.21)
  for(let j=0;j<3;j++)s(2.64,1.305+.129*j,3.61,.424,.129,.432,[green,berry,cream][j],.22*j)
}
function lift07(f,y){
  const {box:b,soft:s}=f
  const z=19.4
  s(28.25,y+1.961,z,2.896,3.83,2.754,'#3a6872')
  const door=frame(f,26.778,z,-Math.PI/2)
  for(const q of [-1,1]){
    door.soft(q*.583,y+1.53,0,1.156,2.931,.103,'m#b9c4be')
    door.box(q*.59,y+1.485,.058,1.15,.038,.026,brass07)
    door.soft(q*1.224,y+1.584,.084,.092,3.104,.113,'+ffe2b8')
    for(let i=0;i<8;i++)b(27.02+.367*i,y+1.916,z+q*1.392,.134,3.54,.096,oak07)
  }
  s(28.25,y+3.942,z,3.016,.229,2.981,oak07)
  door.soft(0,y+3.375,.04,1.37,.476,.105,navy07)
  const dir=y?-1:1
  for(const q of [-1,1])rod07(door,0,y+3.375+dir*.095,.12,.14*q,y+3.375-dir*.061,.12,.04,'+ffe7ad')
  board06(door,94,0,y+2.602,.088,.944,.286)
}
function melody07(f,x,y,z,r){
  for(const q of [-1,1]){
    f.ball(x+q*r*.315,y-r*.33+q*r*.082,z,r*.398,r*.29,.096,'+ffda97')
    f.soft(x+q*r*.315+r*.149,y+r*.082+q*r*.082,z,r*.078,r*.84,.074,'+ffda97')
  }
  rod07(f,x-r*.166,y+r*.418,z,x+r*.464,y+r*.582,z,.099*r,'+ffda97')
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
    for(let j=0;j<11;j++)b((j-5)*.317,.532,q*1.013,.231,.083,.031,j%3?ivory07:'+f5ac61')
    for(const k of [-1,1]){
      disk07(f,1.207*q,.935,.52*k,.273,.005,ivory07,0)
      disk07(f,1.207*q,.938,.52*k,.228,.006,'#78c9d3',0)
      disk07(f,1.207*q,.943,.52*k,.071,.004,'#276384',0)
    }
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
    if(j%2 && (y || x>7.4))star07(f,x,y+3.7,.44,.5,'+ffca78')
  }
  for(const q of [0,1]){
    for(let j=0;j<9;j++){
      b(q?29.79:.21,y+2.72,1.43+j*2.39,.073,4.54,2.33,j%2?side:oak07)
      b(q?29.741:.259,y+3.92,1.43+j*2.39,.057,.09,2.32,'+ffc781')
    }
    b(13.3,y+.082,12.6+q*4,22.3,.02,.097,brass07)
  }
  for(let j=0;j<4;j++){
    disk07(f,15,y+.093+.004*j,12.86,9.97-j*.26,.011,[navy07,brass07,side,y?'#31425e':'#e7b790'][j],0)
  }
  // 一楼的玩具爪印地毯和二楼的唱片地毯，圆心留给玩家站立。
  if(y){
    for(let i=0;i<5;i++)disk07(f,15,y+.111+i*.003,12.86,6.9-i*.57,.008,i%2?'#31425e':'#46556f',0)
    disk07(f,15,y+.128,12.86,2.612,.011,'#b65f5a',0)
    disk07(f,15,y+.14,12.86,.354,.011,ivory07,0)
  }else{
    const pad=(x,z,d)=>disk07(f,15+x,.124,12.86+z,d,.015,'#bc6564',0)
    pad(0,.695,2.52)
    for(const q of [-1,1]){
      pad(q*1.01,1.108,1.666)
      pad(q*.76,-1.53,1.174)
      pad(q*2.03,-.682,1.056)
    }
  }
  for(let j=0;j<24;j++){
    const a=Math.PI*j/12
    b(15+3.92*Math.sin(a),y+.121,12.86+3.92*Math.cos(a),.166,.014,.166,brass07,a+.785)
  }
  board06(f,y?87:86,26.56,y+2.14,4.265,1.98,.492)
  for(let k=0;k<7;k++)b(24.1+k*.8,y+3.153,4.223,.031,.627,.044,brass07)
  if(y){music07(f,y);return}
  for(let i=0;i<13;i++)crane07(craneAnchor07(f,i),i)
  for(const x of [12,18])hockey07(frame(f,x,3.79),x===12)
  exchange07(f)
  for(let i=0;i<2;i++){
    const x=2.19+3.313*i
    s(x,1.67,19.852,3.24,3.26,3.24,i?'#2c6662':'#873c56')
    const outer=x+(i?1.641:-1.641)
    const wall=frame(f,outer,19.852,i?Math.PI/2:-Math.PI/2)
    for(const h of [.29,3.078])wall.box(0,h,0,3.154,.068,.068,brass07)
    for(let j=0;j<3;j++){
      const strip=frame(wall,(j-1)*.881,0)
      strip.soft(0,1.663,0,.772,1.921,.064,ivory07)
      for(const h of [1.291,2.127]){
        strip.box(0,h,.039,.647,.704,.032,['#97bec6','#e8b296','#96bea7'][j])
        plush07(strip,0,h-.324,.17,.544,2*j+(h>2?1:0))
      }
    }
    for(let j=0;j<10;j++)s(x+(j-4.5)*.261,1.28,18.2,.3,2.39,.23,j%2?'f#d87974':'f#a83849')
    board06(frame(f,x,18.01,Math.PI),30,0,2.87,0,1.74,.393)
    for(let j=-4;j<=4;j++){
      const h=.885+.39*Math.cos(j*1.5)
      s(x+.263*j,1.663,21.487,.126,h,.088,j<1?'+6ee3d2':'+ffb579')
    }
  }
  // 一楼的节拍灯
  for(let j=0;j<11;j++){
    const h=.29+.27*Math.sin(j*1.84)
    s(11.7+j*.66,2.54,.52,.256,h+.43,.119,j%2?'#d28b7b':'#79b6bd')
  }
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
  melody07(f,15,y+3.932,1.611,1.18)
  for(let i=-18;i<=18;i++){
    const h=1.3+.81*Math.sin(i*4.553)
    b(15+i*.217,y+.57+h*.5,1.596,.142,h,.081,i%2?'+fa6860':'+58c3a0')
  }
  board06(frame(f,.413,5.17,Math.PI/2),84,0,y+3.125,0,1.84,.483)
  for(let j=0;j<3;j++)drum07(frame(f,2.09,1.86+j*2.44,Math.PI/2),y,ruby07)
  for(let j=0;j<3;j++){
    const x=1.658+j*1.909
    s(x,y+.76,13,1.811,1.373,2,navy07)
    s(x,y+1.545,13.205,1.71,.124,1.346,'+71beab',0,.29)
    board06(f,[84,88,83][j],x,y+2.117,12.567,1.13,.329)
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
// 静雪花园与热饮歇脚点统一用世界米制坐标（X 向东、Z 向南），不再走旧冬季庭院覆盖通路。
// 中心线净空：花园 x∈[45.25,47.75]、z∈[-35,-25]；歇脚处 x∈[-25.4,-23.6]、z∈[-35,-28]。
function gardens07(g){
  const {box:b,soft:s,ball:o,cone:c,detail:d}=g
  const warmLight=(x,z,h)=>{if(typeof lampSites!=='undefined')lampSites.push([x,z,h])}
  // 低矮石板贴地（顶面不高于 0.034），不参与站立高度变化。
  const paver=(x,z,w,d,col)=>b(x,.023,z,w,.018,d,col)
  // 雪面脚印：左右成对，薄薄压在雪面上。
  const footPair=(x,z,yaw,tint='#b3c6e1')=>{
    const f=frame(g,x,z,yaw)
    f.ball(-.1,.022,0,.12,.012,.23,tint,-.1)
    f.ball(.1,.022,.29,.12,.012,.23,tint,.12)
  }
  // 长椅：局部 +Z 为坐向，宽 2.2 m，靠背与雪帽齐全。
  function woodBench(x,z,yaw){
    const f=frame(g,x,z,yaw),{box:fb,soft:fs,ball:fo}=f
    for(let i=0;i<4;i++)fb(0,.445,-.27+i*.18,2.2,.065,.15,i%2?'w#a35c39':'w#925132')
    for(const u of [-.92,.92])for(const v of [-.2,.2])fb(u,.23,v,.1,.45,.1,'#3a2f36')
    for(const u of [-.98,.98])fb(u,.62,-.31,.09,1.14,.09,navy07)
    fb(0,.68,-.31,2.2,.12,.06,oak07)
    fb(0,.88,-.31,2.2,.12,.06,oak07)
    fs(0,1.0,-.31,2.24,.055,.12,frost)
    for(const u of [-1.04,1.04]){
      fb(u,.61,0,.07,.07,.56,oak07)
      fb(u,.52,.23,.06,.2,.06,navy07)
    }
    fo(.52,.51,.04,.3,.05,.22,'#c94b48')
  }
  // 雪中小灯串柱（两侧栏杆共用）
  function sideFence(x,z0,z1,step,lanternEvery,inwardDir){
    const n=Math.max(2,Math.round(Math.abs(z1-z0)/step)),dz=(z1-z0)/n,inward=inwardDir*.18
    for(let j=0;j<=n;j++){
      const z=z0+j*dz
      b(x,.48,z,.15,.94,.15,oak07)
      b(x,.99,z,.22,.08,.22,frost)
      if(j<n){
        b(x,.4,z+dz/2,.07,.085,Math.abs(dz)+.02,oak07)
        b(x,.77,z+dz/2,.07,.085,Math.abs(dz)+.02,oak07)
      }
      if(j%lanternEvery===1){
        b(x+inward*.5,1.0,z,Math.abs(inward)+.05,.05,.06,navy07)
        lantern06(g,x+inward,.75,z,.48,false)
      }
    }
  }
  // 分组花境：木框、雪沿、常绿叶丛与冬花，按主题色分组。
  function flowerBed(cx,z,w,depth,theme,seed){
    b(cx,.11,z-depth/2+.05,w,.22,.1,'w#7c4f37')
    b(cx,.11,z+depth/2-.05,w,.22,.1,'w#7c4f37')
    b(cx-w/2+.05,.11,z,.1,.22,depth,'w#8b5a3e')
    b(cx+w/2-.05,.11,z,.1,.22,depth,'w#8b5a3e')
    b(cx,.237,z-depth/2+.05,w,.04,.11,frost)
    b(cx,.237,z+depth/2-.05,w,.04,.11,frost)
    b(cx,.045,z,w-.16,.05,depth-.16,'#4a3b3d')
    const cols=2,rows=Math.max(2,Math.round(depth/.55))
    for(let i=0;i<cols;i++)for(let j=0;j<rows;j++){
      const u=cx+(i-.5)*(w-.68)+Math.sin(seed+i*3+j*5)*.06
      const v=z-depth/2+.38+j*(depth-.76)/Math.max(1,rows-1)
      const h=.42+.1*Math.cos(i*2+j*3+seed)
      o(u,h*.55+.08,v,.56,h,.5,(i+j)%2?'u#2c5e4b':'#2f6c56')
      o(u,h*.9+.1,v,.44,.13,.4,frost)
      leafSpray(g,u,h*.9+.06,v,.27,seed+i*7+j,6)
      const fk=(theme+(i*2+j))%5
      winterFlower(g,u-.12,h+.16,v+.06,.3,j*1.1,.85,fk)
      if((i+j)%2===0)winterFlower(g,u+.14,h+.11,v-.09,.25,j*.7+1.4,1.05,fk+2)
      if(j%2===0)o(u+.2,h+.3,v+.1,.055,.055,.055,'+ffe29a')
    }
  }
  // 发光兔灯：椭圆灯身、圆头、两只修长立耳与围巾，局部 +Z 朝前。
  function rabbitLamp(x,y,z,yaw,k,red){
    const f=frame(g,x,z,yaw),{ball:fb,soft:fs}=f
    f.detail('tin',0,.025,0,.42*k,.05,.42*k,'#7c6450')
    fb(0,.21*k,.0,.32*k,.32*k,.38*k,'+ffe08e')
    fb(0,.4*k,.1*k,.25*k,.24*k,.24*k,'+ffe59c')
    for(const q of [-1,1]){
      fb(q*.068*k,.585*k,.075*k,.07*k,.25*k,.06*k,'+ffe7a8',0,-.14)
      fb(q*.068*k,.585*k,.102*k,.032*k,.165*k,.022*k,'+ffb98a',0,-.14)
      fb(q*.052*k,.425*k,.212*k,.03*k,.036*k,.022*k,'#4a3532')
    }
    fb(0,.305*k,.04*k,.275*k,.055*k,.29*k,red?ruby07:'#2c8a85')
    fb(0,.18*k,-.195*k,.11*k,.11*k,.11*k,'#fff6dc')
    fs(0,.06*k,.05*k,.22*k,.05*k,.24*k,frost)
  }
  // 小雪人（局部 +Z 朝脸）：胖瘦两节或三节、围巾、胡萝卜鼻与树枝手。
  function snowman(x,z,k,scarfCol,hatCol,wave,yaw){
    const f=frame(g,x,z,yaw===undefined?1.25:yaw),{ball:fb,box:fbx}=f
    fb(0,.32*k,0,.64*k,.64*k,.64*k,'#f4f9ff')
    fb(0,.76*k,0,.5*k,.5*k,.5*k,'#f6faff')
    fb(0,1.13*k,.02*k,.36*k,.36*k,.36*k,'#f8fbff')
    fb(0,.96*k,.01*k,.41*k,.075*k,.42*k,scarfCol)
    fbx(.11*k,.82*k,.19*k,.09*k,.27*k,.04*k,scarfCol,.25)
    rod07(f,0,1.12*k,.18*k,0,1.1*k,.31*k,.048*k,'#f77c21')
    for(const q of [-1,1])fb(q*.062*k,1.17*k,.185*k,.036*k,.04*k,.03*k,'#2b2d38')
    for(const y of [.84,.7,.56])fb(0,y*k,.255*k,.036*k,.036*k,.03*k,'#2b2d38')
    // 帽箍与小帽
    fb(0,1.3*k,.01*k,.37*k,.07*k,.37*k,hatCol)
    fbx(0,1.4*k,.0,.27*k,.15*k,.27*k,hatCol)
    fb(0,1.5*k,0,.11*k,.1*k,.11*k,frost)
    // 树枝手：一侧挥手，一侧拿小扫帚或平伸
    rod07(f,-.22*k,.82*k,0,-.48*k,(wave?1.24:.98)*k,.06*k,.042*k,'w#5a3d2b')
    rod07(f,.22*k,.82*k,0,.5*k,1.0*k,.12*k,.042*k,'w#5a3d2b')
    rod07(f,-.48*k,(wave?1.24:.98)*k,.06*k,-.56*k,(wave?1.34:1.08)*k,.12*k,.026*k,'w#5a3d2b')
    if(wave){
      rod07(f,.5*k,1.0*k,.12*k,.58*k,.26*k,.2*k,.034*k,'w#6d4b35')
      f.cone(.59*k,.2*k,.21*k,.085*k,.2*k,'#c9a15f')
    }
  }

  // ==================== 一、静雪花园（x≈46.5，入口 z=-35 至末端 -25） ====================
  b(46.5,-.057,-37,11,.142,4,'k#b9a593')
  b(46.5,-.077,-28.5,11,.19,13,'#e9f0fc')
  // 中心步道石砖（严格落在 x 45.35..47.65 内），两侧低路缘在净空线外。
  for(let i=0;i<18;i++){
    const z=-38.55+i*.77
    paver(46.5,z,2.3,.63,i%3===1?'#c3b3a5':i%3===2?'#ad9f96':'#cbbbad')
  }
  for(const x of [45.12,47.88])b(x,.02,-31.85,.11,.024,12.9,'#a7b1c0')
  // 两侧雪面脚印（x 44.85 / 48.15，净空带外）
  for(let j=0;j<16;j++){
    const z=-38.1-j*.8
    footPair(j%2?44.86:44.72,z,.06)
    footPair(j%2?48.28:48.14,z+.35,-.05)
  }
  sideFence(41.28,-34.85,-22.45,1.03,4,1)
  sideFence(51.72,-34.85,-22.45,1.03,4,-1)

  // 灯拱移入花园内 z=-33.2，拱脚在 x=44.78 / 48.22，中心线下全部高于 3.8 m。
  const archZ=-33.2,archR=1.72,springY=2.25
  for(const x of [44.78,48.22]){
    s(x,.12,archZ,.34,.22,.34,'#8d96a6')
    b(x,1.14,archZ,.16,2.24,.16,ruby07)
    b(x,2.23,archZ,.23,.1,.23,brass07)
  }
  for(let j=0;j<20;j++){
    const a0=j*Math.PI/20,a1=(j+1)*Math.PI/20,am=(a0+a1)/2
    const x0=46.5+archR*Math.cos(a0),y0=springY+archR*Math.sin(a0)
    const x1=46.5+archR*Math.cos(a1),y1=springY+archR*Math.sin(a1)
    rod07(g,x0,y0,archZ,x1,y1,archZ,.19,ruby07)
    if(am>Math.PI*.14&&am<Math.PI*.86){
      const sx0=46.5+(archR+.1)*Math.cos(a0),sy0=springY+(archR+.1)*Math.sin(a0)
      const sx1=46.5+(archR+.1)*Math.cos(a1),sy1=springY+(archR+.1)*Math.sin(a1)
      rod07(g,sx0,sy0+.05,archZ,sx1,sy1+.05,archZ,.14,frost)
    }
    if(j%2===0){
      const bx=46.5+(archR-.17)*Math.cos(am),by=springY+(archR-.17)*Math.sin(am)
      for(const dz of [-.115,.115])o(bx,by,archZ+dz,.11,.11,.11,'+ffda88')
    }
  }
  star07(g,46.5,4.34,archZ,.37,'+ffcc71')
  b(46.5,3.99,archZ,.03,.24,.03,brass07)
  for(const x of [45.48,47.52]){
    const yTop=springY+Math.sqrt(archR*archR-(x-46.5)*(x-46.5))-.12
    b(x,yTop-.12,archZ,.022,.24,.022,timber)
    lantern06(g,x,yTop-.38,archZ,.54,true)
  }
  warmLight(46.5,archZ,2.6)

  // 左侧不规则小池（严格收在 x 42..44.7、z -30..-26）与兔灯。
  const px0=43.35,pz0=-28
  const pondPt=a=>{
    const rx=.86*(1+.16*Math.sin(3*a+.5)+.09*Math.cos(2*a-1))
    const rz=1.45*(1+.11*Math.sin(2*a+.8)-.06*Math.cos(3*a))
    return [px0+rx*Math.sin(a),pz0+rz*Math.cos(a)]
  }
  // 深色池底与叠合水面椭圆拼出不规则岸线，外圈卵石与雪帽遮住接缝。
  o(px0,.026,pz0,2.05,.06,3.0,'g#3f7f99')
  const waterBlobs=[[0,0,1.62,2.45],[-.42,-.62,1.05,1.35],[.44,-.45,1.0,1.4],[-.38,.62,1.0,1.25],[.42,.58,1.05,1.3],[0,-1.05,.9,1.0],[0,1.05,.95,1.05]]
  for(const [dx,dz,w,dd] of waterBlobs)o(px0+dx,.046,pz0+dz,w,.05,dd,'g#74c0cf')
  for(const [x,z,yaw] of [[43.05,-28.55,.3],[43.72,-27.42,-.4],[42.95,-27.35,.5],[43.55,-28.95,-.25]])b(x,.074,z,.46,.008,.055,'#d8f2f8',yaw)
  for(let j=0;j<34;j++){
    const a=j*tau/34,[x,z]=pondPt(a),[x2,z2]=pondPt(a+.06)
    const yaw=Math.atan2(x2-x,z2-z)
    const sw=.46+.1*Math.sin(j*2.7),sd=.36+.08*Math.cos(j*3.1),sh=.26+.07*Math.sin(j*1.9)
    o(x,sh*.48+.05,z,sw,sh,sd,j%3?'#6e7b8f':'#8592a5',yaw)
    o(x-.02*(x<px0?-1:1),sh*.92+.06,z,sw*.8,.11,sd*.78,frost,yaw)
  }
  rabbitLamp(42.88,.07,-28.42,.95,.86,true)
  rabbitLamp(43.98,.07,-27.38,-.85,.8,false)
  rabbitLamp(43.36,.16,-29.38,.12,.86,true)
  rabbitLamp(42.85,.16,-26.92,2.2,.8,false)
  rabbitLamp(44.3,.16,-27.98,-1.45,.72,true)
  warmLight(43.3,-28.1,1.85)

  // 右侧长凳与花树（红梅/樱桃花树 + 落瓣）
  woodBench(49.55,-28.6,-Math.PI/2)
  const lampX=50.45,lampZ=-27.15
  b(lampX,.78,lampZ,.09,1.55,.09,navy07)
  b(lampX,1.77,lampZ+.08,.07,.06,.26,navy07)
  lantern06(g,lampX,1.42,lampZ+.12,.52,false)
  c(lampX,1.72,lampZ+.12,.22,.13,navy07)
  c(lampX,1.79,lampZ+.12,.2,.11,frost)
  warmLight(lampX,lampZ+.12,2.1)

  const tx=50.15,tz=-30.3,bark='w#5d3b2e'
  rod07(g,tx,-.02,tz,50.06,1.55,tz+.06,.24,bark)
  rod07(g,50.06,1.5,tz+.06,50.22,2.35,tz-.1,.17,bark)
  const limbs=[
    [50.08,1.45,tz+.04,48.95,2.95,tz-.55],
    [50.1,1.6,tz+.05,51.35,3.15,tz+.4],
    [50.18,1.95,tz,49.85,3.65,tz+.95],
    [50.2,2.05,tz-.05,50.7,3.7,tz-1.1],
    [50.15,1.8,tz+.05,49.35,3.3,tz+.85]
  ]
  let bseed=11
  const rng=()=>{bseed=(Math.imul(bseed,1664525)+1013904223)>>>0;return bseed/4294967296}
  for(const L of limbs){
    rod07(g,...L,.11,bark)
    for(let k=0;k<5;k++){
      const t=.42+k*.14,sx=L[0]+(L[3]-L[0])*t,sy=L[1]+(L[4]-L[1])*t,sz=L[2]+(L[5]-L[2])*t
      const a=k*2.399+L[0]*3,ex=Math.max(48.45,sx+Math.sin(a)*.58),ez=sz+Math.cos(a)*.58,ey=sy+.28+rng()*.32
      rod07(g,sx,sy,sz,ex,ey,ez,.05,bark)
      for(let m=0;m<6;m++){
        const px=ex+(rng()-.5)*.42,py=ey+(rng()-.3)*.3,pz=ez+(rng()-.5)*.42
        o(px,py,pz,.17,.15,.17,['#f28ca6','#ffaebe','#e86a88','#ffd1da'][(k+m)%4])
      }
      if(k%2===0)o(ex,ey+.2,ez,.34,.12,.32,frost)
      if(k%3===0)o(ex+.12,ey-.08,ez+.1,.055,.055,.055,'+ffe3a0')
      if(k===2)winterFlower(g,ex,ey+.06,ez,.2,a,1.1,(k+Math.round(ex))%5)
    }
  }
  for(let j=0;j<34;j++){
    const a=j*2.399,r=.45+1.35*((j*.618)%1)
    const x=Math.max(48.25,tx-.4+Math.sin(a)*r),z=tz+Math.cos(a)*r
    b(x,.022,z,.065,.008,.048,j%2?'#f5a6b8':'#e98098',a)
  }

  // 四组分组花境与两棵角隅雪杉
  flowerBed(43.15,-33.35,2.3,1.4,0,3)
  flowerBed(43.2,-24.35,2.3,1.6,2,17)
  flowerBed(50.05,-33.45,2.4,1.4,1,29)
  flowerBed(50.0,-25.0,2.1,1.7,3,41)
  snowCedar(g,41.85,-34.55,4.3)
  snowCedar(g,51.05,-23.35,4.2)

  // 末端观景：z=-25 以外铺观景平台、低栏（顶 0.92 不挡视线）、侧凳与小望远镜。
  for(let i=0;i<6;i++)for(let j=0;j<2;j++)paver(44.15+i*.94,-24.55-j*.88,.86,.82,(i+j)%2?'#c3b3a5':'#b1a296')
  b(46.5,.9,-22.65,10.2,.085,.12,oak07)
  b(46.5,.96,-22.65,10.24,.05,.13,frost)
  b(46.5,.48,-22.65,10.1,.06,.07,oak07)
  for(let j=0;j<=15;j++)b(41.45+j*(10.1/15),.46,-22.65,.06,.84,.06,navy07)
  for(const x of [41.45,44.55,48.45,51.55]){
    b(x,.56,-22.65,.15,1.1,.15,oak07)
    b(x,1.14,-22.65,.22,.07,.22,frost)
  }
  for(const x of [41.45,51.55]){
    o(x,1.28,-22.65,.16,.18,.16,'+ffe0a0')
    c(x,1.4,-22.65,.15,.1,navy07)
    warmLight(x,-22.65,2.2)
  }
  bench06(g,43.15,-23.35)
  b(43.15,.91,-23.53,2.6,.06,.08,frost)
  // 观景小望远镜（在 x=48.75，净空带外，朝南向远景）
  b(48.75,.6,-23.45,.075,1.16,.075,navy07)
  o(48.75,1.2,-23.45,.14,.14,.14,brass07)
  rod07(g,48.75,1.2,-23.65,48.75,1.36,-23.12,.11,brass07)
  rod07(g,48.75,1.19,-23.7,48.75,1.37,-23.1,.13,navy07)

  // ==================== 二、热饮歇脚点（红机不动，后区作坊与柴架） ====================
  b(-24.5,-.057,-37,8,.142,4,'k#b9a593')
  b(-24.5,-.077,-30,8,.19,10,'#e9f0fc')
  for(let i=0;i<16;i++)paver(-24.5,-38.6+i*.68,1.7,.56,i%2?'#c3b3a5':'#b4a498')
  for(const x of [-25.52,-23.48])b(x,.02,-33.45,.1,.024,10.7,'#a7b1c0')
  for(let j=0;j<14;j++){
    const z=-38.4-j*.72
    footPair(j%2?-25.82:-25.72,z,.05)
    footPair(j%2?-23.18:-23.28,z+.3,-.05)
  }
  // 机前脚印引到红机前（贴地平铺，不放物件）
  for(let j=0;j<4;j++)footPair(-25.6-j*.36,-36.4-j*.12,.95,'#aebcd1')
  sideFence(-28.26,-34.85,-25.3,1.12,5,1)
  sideFence(-20.74,-34.85,-25.3,1.12,5,-1)
  for(let j=0;j<8;j++){
    const x=-28.2+j*1.06
    b(x,.44,-25.25,.13,.86,.13,oak07)
    b(x,.9,-25.25,.19,.07,.19,frost)
  }
  b(-24.47,.38,-25.25,7.6,.07,.09,oak07)
  b(-24.47,.76,-25.25,7.6,.07,.09,oak07)
  b(-24.47,.81,-25.25,7.64,.04,.11,frost)

  // 红机中心严格 (-27.072, -33.886)，机面朝北（朝街道），局部 +Z 为机前。
  const mf=frame(g,-27.072,-33.886,Math.PI)
  mf.soft(0,1.139,0,1.664,2.244,1.12,ruby07)
  mf.soft(0,2.332,0,1.765,.18,1.16,frost)
  board06(mf,20,-.002,1.98,.632,1.273,.311)
  mf.box(-.002,1.351,.577,1.43,.946,.085,'+ffe8af')
  for(let i=0;i<21;i++){
    const u=-.58+(i%7)*.192,h=1.626-Math.floor(i/7)*.312
    disk07(mf,u,h,.66,.136,.183,palette07[i%5],0)
    mf.box(u,h,.737,.109,.045,.014,ivory07)
    mf.ball(u,h-.117,.703,.068,.039,.034,'+44ffae')
  }
  mf.soft(-.002,.369,.595,.931,.221,.088,navy07)
  mf.box(.412,.709,.612,.369,.202,.092,navy07)
  // 机前平石垫（贴地，顶面 0.03），机前 x -28.3..-25.6、z -38.6..-34.55 不放立物。
  b(-27.072,.022,-34.5,1.98,.016,1.58,'k#b5a596')
  warmLight(-27.072,-35.05,2.3)

  // 机后西侧：小雪人作坊（工作台、材料桶、半成品、大小雪人、暖灯架）
  const wx=-27.05,wz=-31.15
  b(wx,.82,wz,1.98,.09,.88,'w#8a5538')
  b(wx,.24,wz,1.8,.06,.74,'w#73482f')
  for(const dx of [-.88,.88])for(const dz of [-.35,.35])b(wx+dx,.41,wz+dz,.09,.82,.09,'#593c2d')
  o(-27.52,1.02,-31.18,.31,.3,.31,'#f4f9ff')
  rod07(g,-27.52,1.0,-31.04,-27.52,.98,-30.88,.042,'#f77c21')
  for(const dx of [-.055,.055])o(-27.52+dx,1.07,-31.04,.032,.034,.025,'#2b2d38')
  d('tin',-26.85,.99,-31.32,.24,.23,.24,'#8f6a48')
  o(-26.85,1.12,-31.32,.22,.12,.22,frost)
  b(-26.48,.89,-30.98,.36,.03,.25,'w#6b4a3e')
  for(let k=0;k<3;k++)rod07(g,-26.58+k*.08,.92,-31.05,-26.5+k*.08,.92,-30.92,.028,'#f77c21')
  for(let k=0;k<4;k++)o(-26.6+k*.07,.93,-30.94,.045,.04,.045,'#262933')
  // 工作台边半成品雪人与木箱雪人头
  o(-27.7,.24,-29.95,.46,.46,.46,'#f4f9ff')
  o(-27.7,.56,-29.95,.34,.34,.34,'#f6faff')
  rod07(g,-27.88,.56,-29.9,-28.06,.76,-29.78,.032,'w#5a3d2b')
  b(-26.48,.2,-32.32,.52,.38,.5,'w#7c5238')
  b(-26.48,.39,-32.32,.56,.04,.54,'w#986b49')
  o(-26.48,.56,-32.32,.28,.28,.28,'#f4f9ff')
  b(-26.48,.69,-32.32,.31,.06,.31,'#2c8a85')
  // 大小成品雪人（靠近通道但完全不进 x -25.4..-23.6）
  snowman(-27.35,-28.55,1.0,ruby07,'#b92b35',true,1.25)
  snowman(-26.32,-27.42,.72,'#2c8a85','#c95244',false,1.05)

  // 作坊暖灯架（两柱在 x=-28.12 与 -25.86，均在中心走廊外；横梁高 2.88 m）
  for(const x of [-28.12,-25.86]){
    s(x,.1,-29.3,.26,.2,.26,'#8d96a6')
    b(x,1.45,-29.3,.1,2.9,.1,oak07)
  }
  b(-26.99,2.88,-29.3,2.42,.09,.11,oak07)
  for(let k=0;k<16;k++){
    const t=k/15,x=-28.08+t*2.18,y=2.82-.16*Math.sin(t*Math.PI)
    o(x,y,-29.22,.058,.058,.058,k%3===0?'+ffbe6e':'+ffe3a0')
  }
  lantern06(g,-26.99,2.24,-29.3,.6,false)
  warmLight(-26.99,-29.3,2.7)

  // 机后东侧：带灯柴架（贴东墙，中心 x=-21.85）
  const fx=-21.85,fz=-31.2
  b(fx,.085,fz,.92,.08,2.56,'w#7a4d33')
  for(const x of [-22.24,-21.46])for(const z of [-32.4,-30]){
    const h=x<-22?1.9:2.14
    b(x,h/2+.018,z,.09,h,.09,oak07)
  }
  const logCols=['w#6d4430','w#7d5238','w#5d3a2a','w#8b5c3d']
  for(let layer=0;layer<5;layer++)for(let j=0;j<7;j++){
    const y=.24+layer*.163,z=-32.2+j*.327+(layer%2)*.012
    d('tin',fx,y,z,.78,.148,.148,logCols[(layer+j)%4],Math.PI/2,Math.PI/2)
    d('tin',-22.245,y,z,.025,.122,.122,'#d8b98c',Math.PI/2,Math.PI/2)
  }
  for(let k=0;k<5;k++){
    const x=-22.32+k*.23,y=1.94+k*.045
    b(x,y,fz,.25,.055,2.76,'#5d3d2e')
    b(x,y+.05,fz,.26,.045,2.78,frost)
  }
  b(-22.44,1.91,fz,.05,.11,2.8,oak07)
  b(-22.44,1.83,fz,.016,.016,2.5,navy07)
  for(let k=0;k<11;k++)o(-22.45,1.79,-32.28+k*.216,.06,.065,.06,k%3===0?'+ffbe6e':'+ffdf96')
  for(const z of [-32.26,-30.14]){
    b(-22.42,1.81,z,.14,.03,.03,navy07)
    lantern06(g,-22.45,1.48,z,.5,true)
  }
  warmLight(-22.4,-31.2,2.0)

  // 长凳与亭柱挪到东边，给机前和中心走廊留空；柴架与长凳之间放暖炉水壶。
  woodBench(-21.38,-26.55,-Math.PI/2)
  for(const x of [-23.02,-21.02])for(const z of [-28.85,-24.75])b(x,1.24,z,.15,2.48,.15,oak07)
  b(-22.02,2.5,-26.8,2.32,.1,4.5,navy07)
  b(-22.02,2.61,-26.8,2.36,.1,4.54,frost)
  b(-23.02,2.4,-26.8,.08,.09,4.2,oak07)
  for(let k=0;k<13;k++)o(-23.06,2.34,-28.75+k*.325,.055,.06,.055,'+ffe09a')
  // 暖炉与水壶（远离中心走廊 x ≤ -23.6）
  const bx=-21.55,bz=-28.95
  for(let j=0;j<3;j++)b(bx+(j-1)*.17,.1,bz+(j%2?-.15:.15),.05,.2,.05,'#2b3340')
  s(bx,.24,bz,.56,.32,.56,'#2d3542')
  o(bx,.39,bz,.44,.1,.44,'+ff7a2e')
  for(let j=0;j<5;j++)o(bx+Math.sin(j*2.4)*.12,.46,bz+Math.cos(j*2.4)*.12,.1,.13,.1,j%2?'+ffb545':'+ff9440')
  d('tin',bx,.64,bz,.27,.24,.27,'#313b4a')
  d('tin',bx,.77,bz,.2,.035,.2,brass07)
  o(bx,.8,bz,.055,.05,.055,brass07)
  rod07(g,bx+.13,.66,bz,bx+.24,.74,bz,.04,'#313b4a')
  rod07(g,bx-.13,.69,bz,bx-.13,.89,bz,.026,'#232b38')
  rod07(g,bx+.13,.69,bz,bx+.13,.89,bz,.026,'#232b38')
  rod07(g,bx-.13,.89,bz,bx+.13,.89,bz,.026,'#232b38')
  warmLight(bx,bz,1.45)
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
  }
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
