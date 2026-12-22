// 圣诞一户建第三稿。米制，北为 -Z。屋内的道具使用所在楼层的相对高度。
const timber='#593137', cedar='#a35c39', plaster='#f5dab1', slate='#303752', snow='#cadbf1'
const pine='#185950', cherry='#bb2c3c', gold='#e7a24b', milk='#ffebc8'
const tau=Math.PI*2
function kit(g,y=0){
  const at=f=>(x,h,z,...rest)=>f(x,h+y,z,...rest)
  return {b:at(g.box),s:at(g.soft),o:at(g.ball),c:at(g.cone)}
}
function blossom(o,x,y,z,r,col){
  for(let i=0;i<5;i++){
    const a=tau*i/5
    o(x+Math.sin(a)*r,y+Math.cos(a)*r,z,r*1.3,r*1.4,r,col)
  }
  o(x,y,z+r*.33,r,r,r,gold)
}
function star(o,x,y,z,r){
  for(let i=0;i<5;i++)for(let j=0;j<8;j++){
    const a=tau*i/5,t=r*j/8,d=r*.72-j*r*.085
    o(x+Math.sin(a)*t,y+Math.cos(a)*t,z,d,d,d*.8,'+ffdd78')
  }
}
function garland(o,x,z,h,w,n,swag,col=pine){
  for(let i=0;i<=n;i++){
    const y=h-.28*Math.abs(Math.sin(i*Math.PI*swag/n)),p=x+w*i/n
    o(p,y,z,w/n*1.55,.177,.19,i%2?col:'#22654d')
    o(p,y-.09,z+.08,.084,.11,.084,i%4?'+ffdf8c':'+ff7152')
    if(i%5===2)o(p,y-.164,z,.123,.16,.123,cherry)
  }
}
function fir(g,x,z){
  const {s}=kit(g,.45)
  spruceTree(g,x,z)
  for(const [dx,dz,h,w,color] of [[-.92,1,.48,.62,cherry],[-.36,1.31,.68,.72,'#3c9890'],[.4,1.24,.43,.55,'#d47239'],[.96,.82,.75,.65,cherry],[-1.19,.41,.74,.55,'#c77360']]){
    const u=x+dx,v=z+dz
    s(u,h/2,v,w,h,w,color);s(u,h-.056,v,w+.05,.123,w+.05,color)
    s(u,h/2+.01,v,.106,h+.05,w+.062,gold);s(u,h/2+.01,v,w+.062,h+.05,.106,gold)
    tiedBow(g,u,h+.487,v,.342*w)
  }
}
function rug(g){
  const {b,s,o}=kit(g,.45)
  for(const [i,col] of [pine,milk,'#a22c38',gold,'#8f2130'].entries())
    s(6,.019+i*.005,5.5,6.08-i*.192,.037,5.08-i*.192,'f'+col)
  for(let i=0;i<54;i++)for(const z of [2.915,8.085])b(3.08+i*.11,.017,z,.062,.03,.19,milk)
  for(let i=0;i<22;i++)for(const z of [3.274,7.726])b(3.36+i*.25,.061,z,.106,.008,.106,milk,Math.PI/4)
  for(let i=-2;i<=2;i++)for(let j=-1;j<=1;j++){
    const x=6+i*1.052,z=5.5+j*1.34,r=(i+j)%2?.181:.41
    for(let k=0;k<6;k++){
      const a=k*Math.PI/3
      b(x,.065,z,.035,.008,r*2,milk,a)
      for(const t of [-1,1]){
        const u=a+t*.73
        b(x+Math.sin(a)*r*.55+Math.sin(u)*r*.18,.064,z+Math.cos(a)*r*.55+Math.cos(u)*r*.18,.029,.009,r*.36,milk,u)
      }
    }
    o(x,.069,z,.137,.01,.137,gold)
  }
}
function sofa(g){
  const {b,s,o,c}=kit(g,.45)
  for(const x of [.69,1.76])for(const z of [2.51,7.04])s(x,.14,z,.18,.28,.18,timber)
  s(1.25,.375,4.79,1.69,.44,5.12,'f#134748')
  s(.61,.88,4.79,.46,1.16,5.04,'f#23675e')
  for(const z of [2.42,7.16])s(1.31,.782,z,1.69,.72,.424,'f#247162')
  for(let i=0;i<3;i++){
    const z=3.37+i*1.42
    g.detail('cushion',1.44,1.133,z,1.321,.376,1.445,'l#418771')
    g.detail('cushion',.95,1.566,z,1.438,.396,.973,'l#358070',1.57,1.48)
    for(const dz of [-.34,.34])o(1.13,1.18,z+dz,.043,.088,.088,'#1e635a')
  }
  for(const [z,col] of [[2.953,cherry],[3.737,'#d68946'],[6.44,milk]]){
    g.detail('cushion',1.38,1.633,z,.729,.383,.708,'r'+col,1.571,1.356)
    o(1.577,1.197,z,.044,.112,.112,'f#852e28')
    for(const k of [-1,1])o(1.601,1.199,z+k*.017,.013,.022,.018,'f#f4cb8c')
  }
  g.detail('throw',1.572,1.356,5.54,1.232,.774,.688,'d#c16c40')
  for(let k=0;k<23;k++)b(2.188,.241+.014*Math.cos(k),5.207+.03*k,.019,.143,.018,'f#f7dcab',0,.085*Math.sin(k*3))
  g.detail('tin',2.464,.513,1.08,.685,.126,.685,'w'+timber)
  for(const [y,r,h] of [[.609,.304,.073],[1.545,.054,1.84],[.894,.102,.284],[2.262,.131,.182]])
    g.detail('tin',2.464,y,1.08,r,h,r,'m#c68641')
  g.detail('shade',2.464,2.583,1.08,.928,.636,.928,'h#ffeea9')
  for(const d of [-1,1]){
    const r=d<0?.901:.51
    g.detail('ring',2.464,2.583+.318*d,1.08,r,.026,r,'m#c68d45')
  }
  s(2.637,1.697,1.154,.009,.477,.009,'m#b3844f')
  o(2.637,1.445,1.154,.041,.069,.041,'m#d99d43')

}
function snackBench(g){
  const {b,s,o}=kit(g,.45)
  // 这里留给热可可、果盘和带回家的点心，五人用餐移到壁炉旁。
  s(6,.095,12,3.45,.19,1.157,timber)
  s(6,.457,12,3.71,.71,1.249,'p#416454')
  for(let i=-1;i<=1;i++){
    const x=6+1.213*i
    s(x,.454,12.639,1.167,.612,.062,'p#568073')
    s(x,.454,12.672,1.034,.485,.025,'p#477267')
    cabinetPull(g,x,1.04,12.708,.343)
  }
  s(6,.839,12,3.95,.129,1.499,'w'+cedar)
  s(6,.914,12,.724,.021,1.499,'r'+cherry)
  for(const x of [5.69,6.31])b(x,.927,12,.013,.004,1.494,milk)
  for(const x of [4.709,5.235])for(const z of [10.63,11.005])s(x,.32,z,.077,.64,.077,timber)
  g.detail('plate',5.267,1.392,12.333,.603,.069,.603,'c'+milk)
  for(let j=0;j<3;j++)ginger(g,5.267+.127*Math.cos(j*2.094),1.417,12.333+.127*Math.sin(j*2.094),.105,j,true)
  g.detail('bowl',6,1.474,12,.677,.162,.677,'g'+milk)
  g.detail('ring',6,1.547,12,.682,.018,.682,'g'+pine)
  for(let i=0;i<5;i++){
    const x=6+.178*Math.sin(i*1.257),z=12+.178*Math.cos(i*1.257)
    o(x,1.089,z,.212,.197,.212,i%2?'g#e09024':'g#b42c31')
    s(x,1.201,z,.013,.062,.015,timber,i,.36)
    o(x+.036,1.212,z,.092,.027,.046,pine,i*.33)
  }
  snackTray(g)
}
function kitchen(g){
  const {b,s,o}=kit(g,.45)
  snackBench(snackSpace(g))
  for(let i=0;i<6;i++){
    const x=12.8+i*1.14
    s(x,.5,.68,1.124,.965,1,'p#507974');cabinetPull(g,x,1.21,1.242,.502)
    s(x,2.48,.426,1.127,.92,.64,'w'+cedar)
    b(x,2.45,.753,.786,.557,.035,'#ffc878')
  }
  s(15.66,1.05,.72,6.948,.154,1.16,milk)
  s(14.53,1.139,.75,1.22,.043,.68,'#7189a1')
  dressBurners(g)
  s(19.18,1.23,2.82,1.176,2.46,1.392,'#b6ded6')
  for(const h of [.57,1.53])s(18.55,h,3.2,.104,.562,.091,slate)
  s(15.06,.503,5.13,3.66,1.004,1.227,'w'+cedar)
  s(15.06,1.063,5.13,3.89,.151,1.367,milk)
  s(16.11,.51,5.75,1.105,.817,.092,slate)
  s(16.11,.438,5.8,.952,.461,.047,'#9e482b')
  for(let i=0;i<3;i++)o(15.78+i*.33,.813,5.807,.12,.12,.12,gold)
  kitchenFinish(g)
}
function livingRoom(g){
  const {b,s,o}=kit(g,.45)
  b(10,-.235,7,20,.43,14,'#534051')
  for(let j=0;j<36;j++)for(let x=0;x<20;){
    const d=Math.min(20-x,x?3.651:1+(j%3)*1.18)
    b(x+d/2,-.044,(j+.5)*14/36,d-.006,.088,14/36-.004,'w'+['#cd8355','#ca7e53','#db9966','#d28e5e'][(j+Math.floor(x))%4]);x+=d
  }
  household(g,false)
  sofa(g);fir(g,10.38,1.79);rug(g);kitchen(g)
  // 玄关、换装镜和折返楼梯
  b(14,.017,12.83,4,.045,2.34,'#746676')
  for(let j=0;j<6;j++)b(14,.045,11.84+j*.39,3.94,.036,.371,'#856e71')
  s(12.46,.49,12.65,.74,.886,1.61,cedar)
  for(let i=0;i<4;i++)s(12.91,.175+i*.19,12.65,.24,.143,1.46,timber)
  for(const [z,d] of [[.96,1.92],[6.64,3.2],[12.7,2.6]])b(12,1.67,z,.15,3.34,d,plaster)
  for(const [z,d] of [[3.48,3.12],[9.82,3.16]])b(12,3.08,z,.17,.55,d,timber)
  livingHearth(g);loungeFurniture(g);tvCorner(g);nookCabinet(g)
  for(let i=0;i<9;i++){
    const z=9.785+i*.285
    for(const k of [0,1]){
      const h=(k?19-i:i+1)*.18
      b(17+2*k,h-.105,z,1.94,.21,.286,cedar)
      b(17+2*k,h-.045,z-.19,1.95,.09,.062,timber)
    }
  }
  b(18,1.705,13.095,4,.19,1.81,cedar)
  b(18,1.612,10.924,.104,3.19,2.565,timber)
  for(let j=0;j<14;j++)b(16,.51,8.48+j*.413,.063,1.02,.065,cedar)
  s(16,1.036,11.17,.154,.134,5.67,timber)
}
function lowPartitions(g){
  const {b,s}=kit(g,4.05)
  for(const [x,w] of [[3.52,3.04],[8.48,3.04],[11.01,2.02],[15,2]]) {
    b(x,.407,8,w,.814,.132,plaster)
    s(x,.848,8,w,.081,.163,timber)
  }
}
function upperRooms(g,custom=false){
  const {b,s,o}=kit(g,4.05)
  b(9,-.11,7.5,14,.22,13,'#d29464')
  b(18,-.11,5.32125,4,.22,8.6425,'#eac494')
  b(1,-.152,7,2.15,.19,14.32,snow)
  b(11,-.14,.46,18.19,.17,1.14,snow)
  for(let j=0;j<16;j++)b(9,.009,11.09+j*.188,14,.039,.174,cedar)
  for(let i=0;i<5;i++){
    const x=2.8+i*1.6
    for(let j=0;j<3;j++)b(x,.02,2.17+j*2.326,1.567,.049,2.282,j%2?'#d6bf83':'#dbc48b')
    s(x,.179,2.68,1.293,.26,2.48,milk)
  }
  for(const x of [10,16])b(x,1.58,4.5,.139,3.16,7,plaster)
  b(18.92,.415,6.5,2.16,.83,.13,plaster)
  for(let i=0;i<13;i++)b(16,.5,9.724+.348*i,.066,1,.065,timber)
  s(16,1.04,11.82,.154,.096,4.36,cedar)
  washroom(g)
  household(g,true,custom)
  o(13,.052,4.53,4.65,.093,4.4,'#347c76')
  o(13,.112,4.53,4.19,.073,4.01,'#45978a')
  s(13,.485,4.53,1.88,.164,1.55,'w'+cedar)
  s(13,.295,4.53,1,.444,.85,timber)
  for(let i=0;i<5;i++){
    const a=tau*i/5
    g.detail('cushion',13+1.633*Math.sin(a),4.323,4.53+1.59*Math.cos(a),.792,.228,.654,'r'+(i%2?gold:milk),a)
  }
  for(let j=0;j<4;j++)s(13,.1+.468*j,1.42,4.8,.08,.698,'w'+cedar)
  for(let i=0;i<5;i++)b(10.61+1.195*i,.79,1.42,.075,1.51,.678,'w#643721')
  for(let i=0;i<24;i++)for(let j=0;j<3;j++){
    const h=.317+.078*Math.sin(i+j*3)
    const X=10.759+Math.floor(i/6)*1.195+.179*(i%6),Y=.14+.468*j+h/2
    const col=['#377074','#a8524b',gold,'#657746','#b38758'][Math.floor(i*3.7+j*3)%5]
    b(X,Y,1.468,.122,h-.021,.304,milk)
    for(const d of [-1,1]){
      b(X+d*.068,Y,1.468,.014,h,.337,'f'+col)
      b(X,Y+d*h*.343,1.664,.132,.009,.019,'m#ddb669')
    }
    s(X,Y,1.635,.155,h,.047,'f'+col)
    o(X,Y+.025,1.664,.05,.044,.012,'m#ddb669')
  }
  for(let i=0;i<=64;i++)b(2+i*.21875,.55,13.975,.063,1.1,.086,timber)
  s(9,1.1,13.975,14.17,.134,.217,cedar)
  s(9,1.192,13.975,14.17,.056,.234,snow)
  for(const x of [2,16])b(x,.55,12.5,.121,1.1,3,timber)
  for(const x of [3.2,14.8]){
    s(x,.33,13.38,1.74,.617,.68,cedar)
    for(let i=-1;i<=1;i++){
      o(x+i*.578,.914,13.39,.838,.735,.77,pine)
      o(x+i*.578,1.18,13.39,.773,.256,.8,snow)
    }
  }
}
function walls(g,level,side,closed=false){
  const top=level===2, {b,s,o}=kit(g,top?4.05:.45)
  function pier(x,z,w){
    b(x,1.72,z,w,.001+3.44,.154,plaster)
    b(x,.471,z,w,.935,.178,top?'#b37752':'#855443')
    for(const h of [.08,.947,3.354])b(x,h,z,w,.103,.228,timber)
    for(let i=.25;i<w;i+=.255)b(x-w*.5+i,.464,z,.019,.801,.184,timber)
  }
  function pane(x,z,w,h,y,dir){
    const j=z+dir*.195
    s(x,y,z,w,h,.23,'+ffc97f')
    for(let i=-2;i<=2;i++)b(x+i*w/4,y,z,.061,h+.112,.277,i?cedar:timber)
    for(let i=-2;i<=2;i++)b(x,y+i*h/4,z,w+.13,.043,.269,cedar)
    for(const q of [-1,1]){
      b(x+q*w/2,y,z,.117,h+.199,.357,timber)
      b(x,y+q*h/2,z,w+.236,.112,.37,timber)
    }
    s(x,y+h/2+.18,j,w+.54,.15,.55,slate)
    s(x,y+h/2+.278,j,w+.55,.067,.558,snow)
    s(x,y-h/2-.11,j,w+.41,.147,.447,timber)
    if(dir>0&&!top)floweringBox(g,x,1.014,j+.243,10,(w-.46)/10,0)
  }
  function openDoor(x,z,w){
    b(x,3.066,z,w,.748,.176,plaster)
    s(x,2.676,z,w+.245,.151,.276,timber)
    for(const q of [-1,1]){
      b(x+q*w/2,1.35,z,.155,2.703,.22,timber)
      const u=x+q*w*.419
      s(u,1.34,z,w*.156,2.642,.092,'+ffc980')
      for(const k of [-1,0,1])b(u+k*w*.078,1.34,z,.059,2.662,.149,timber)
      for(let i=1;i<=7;i++)b(u,.335*i,z,w*.159,.035,.134,cedar)
    }
    b(x,.026,z,w,.052,.245,cedar)
  }
  if(side==='N'){
    if(top){
      pier(11,1,18)
      for(const x of [6,13,18])pane(x,1,x===18?1.73:3.24,1.52,1.946,-1)
    }else{
      pier(1.5,0,3);pier(14.5,0,11);openDoor(6,0,6)
      s(6,2.996,.315,7.462,.052,.055,'m#bc8743')
      for(const x of [3.03,8.97])drapery(g,x,1.993,.393,1.376,2.817,'#992438')
      garland(o,.22,.26,3.25,11.56,56,4)
      for(let i=0;i<31;i++){
        const a=i*tau/31,x=1.53+Math.sin(a)*.593,y=1.94+Math.cos(a)*.59
        o(x,y,.185,.299,.319,.25,i%2?'#195041':'#307352')
        for(let k=-1;k<=1;k++){
          const r=.589+.114*k
          o(1.53+r*Math.sin(a+.058*k),1.94+r*Math.cos(a+.058*k),.292,.095,.224,.099,k?'#2c7253':'#175640',1.571,a+.631*k)
        }
        if(i%3===0)o(x,y,.361,.094,.103,.093,'g'+cherry)
      }
      star(o,1.53,1.958,.34,.327)
      for(const x of [1.58,10.42]){
        s(x,2.12,-.36,.49,.697,.47,'+ffcd78')
        for(const y of [1.74,2.5])s(x,y,-.36,.601,.095,.597,timber)
        for(const k of [-1,1])b(x+k*.214,2.121,-.585,.045,.756,.046,timber)
      }
    }
  }else if(side==='S'){
    if(top){
      pier(4.45,11,4.9);pier(13.55,11,4.9);openDoor(9,11,4.2)
      pier(18,14,4)
      for(const x of [4.5,13.49])pane(x,11,2.877,1.608,1.913,1)
      pane(18,14,1.69,1.78,1.768,1)
      for(const x of [2,9,16])b(x,1.568,13.875,.189,3.136,.191,timber)
      garland(o,2,14.12,2.977,14,67,6)
    }else{
      pier(6.5,14,13);pier(17.5,14,5)
      b(14,3.02,14,2,.836,.171,plaster)
      for(const x of [3.11,9.04])pane(x,14,3.998,1.641,1.978,1)
      for(let i=0;i<19;i++)b(15.566+i*.225,1.692,14.128,.158,3.34,.159,cedar)
      if(closed){
        b(14,1.307,14,2,2.624,.097,timber)
        for(let i=0;i<14;i++)s(13.09+i*.141,1.286,14.092,.094,2.519,.097,i===10?'+ffd680':'w'+cedar)
        s(14.76,1.152,14.203,.051,.64,.063,gold)
        frontWreath(g)
      }
      for(const x of [12.948,15.052])b(x,1.342,14.096,.183,2.687,.227,timber)
      s(14,2.829,14.683,3.799,.192,1.806,slate)
      s(14,2.956,14.683,3.85,.084,1.842,snow)
      for(const x of [12.51,15.49]){
        s(x,2.06,14.264,.271,.597,.282,'+ffe4a9')
        for(const k of [-1,1]){
          s(x,2.06+k*.286,14.264,.373,.067,.37,'w'+timber)
          b(x+k*.13,2.06,14.392,.022,.57,.023,timber)
        }
        for(const h of [1.951,2.169])b(x,h,14.413,.297,.019,.014,cedar)
      }
    }
  }else{
    // 只随西墙出现的两张冬夜木版画。画芯按实物比例分层，玻璃边压在卡纸里。
    if(!top&&side==='W')for(const sideZ of [-1,1]){
      const Z=4.851+sideZ*.477,Y=2.418+sideZ*.056
      s(.112,Y,Z,.081,1.068,.832,'w#754126')
      b(.158,Y,Z,.021,.987,.751,'#f7dbad')
      b(.171,Y,Z,.009,.791,.595,sideZ>0?'#304967':'#803949')
      o(.183,Y+.136,Z+.072,.013,.327,.327,sideZ>0?'#ffd28b':'#ffe6c6')
      for(let i=0;i<3;i++){
        const u=Z-.179+.176*i
        for(let j=0;j<4;j++){
          const height=.128+.045*Math.sin(i*1.36+sideZ)
          b(.194+i*.005,Y-.273+j*.085,u,.016,.097,height*(1.29-j*.28),'#173d3d')
        }
        o(.221,Y-.296,u,.018,.136,.213,'#f4ebd5')
      }
      for(let i=0;i<9;i++)o(.192,Y+.114+.207*Math.sin(i*2),Z+.252*Math.cos(i*5),.016,.019,.019,milk)
    }
    const x=side==='W'?(top?2:0):20,depth=top?(side==='W'?10:13):14,z=(top?1:0)+depth/2
    b(x,1.72,z,.155,3.44,depth,plaster)
    b(x,.461,z,.178,.926,depth,cedar)
    for(const h of [.09,.941,3.354])b(x,h,z,.222,.124,depth,timber)
    for(const k of [-1,0,1]){
      const mid=z+k*depth*.31
      s(x,1.921,mid,.235,1.562,1.998,'+ffd697')
      for(const j of [-1,0,1])b(x,1.921,mid+j,.338,1.709,.084,timber)
      for(const j of [-1,0,1])b(x,1.921+j*.804,mid,.345,.083,2.13,timber)
      b(x,2.924,mid,.69,.141,2.55,slate)
    }
  }
}
function roof({box:b,gable,ball:o}){
  const a=Math.atan(.322),d=7.35,h=7.5
  gable(11,h+6.5*.322/2,7.5,18,6.5*.322,13,plaster)
  for(const side of [-1,1]){
    const z=7.5+side*d/2,tilt=a*side,l=d/Math.cos(a),y=h+.322*(6.5-d/2)
    b(11,y,z,19.79,.257,l,slate,0,tilt)
    b(11,y+.154,z,19.746,.103,l-.037,snow,0,tilt)
    for(let i=0;i<49;i++)b(1.241+i*.407,y+.207,z,.056,.053,l,'#b5c9e4',0,tilt)
    b(11,h-.315,7.5+side*d,19.86,.197,.223,slate)
    for(const x of [1.104,20.896])b(x,y,z,.179,.315,l,slate,0,tilt)
  }
  b(11,9.697,7.5,19.983,.293,.325,slate);b(11,9.892,7.5,20,.116,.316,snow)
  b(11,7.453,7.5,18.206,.125,13.206,timber)
  for(const [x,z,w,l] of [[.682,7,2.8,15.4],[11,.199,18.7,1.6],[11,14.305,18.762,.757]]){
    b(x,3.866,z,w,.199,l,slate);b(x,4.002,z,w+.05,.075,l+.034,snow)
  }
  for(const x of [0,20])for(const z of [0,14])b(x,2.092,z,.201,3.433,.201,timber)
  for(const x of [2,20])b(x,5.726,1,.187,3.464,.188,timber)
  garland(o,.37,14.327,3.609,11.781,53,5)
}
function veranda(g){
  const {box:b,ball:o,soft:s}=g
  for(const cx of [1.58,18.4])frontBed(g,cx,17.77)
  // 北侧双扇矮栅门，透过木格看到院墙外，不直接开放到车道。
  for(const x of [4.5,7.5]){
    for(const y of [.219,.722])s(x,y,-9,2.984,.103,.11,timber)
    s(x,.789,-9,2.994,.06,.142,snow)
    for(let i=0;i<12;i++)b(x-1.375+i*.25,.461,-9,.081,.514,.062,cedar)
  }
  for(const x of [1.84]){
    for(let i=0;i<4;i++){
      const h=.45+.22*Math.sin(2.7*i),z=-7.26+.7*i
      g.detail('mound',x,.28,z,1.39,.64,1.24,pine,i)
      winterBough(g,x,h*.812,z,1.712,i,true)
    }
  }
  for(let i=0;i<48;i++)b(1.104+i*10/48,.389,-1.01,.201,.122,2.031,cedar)
  for(const x of [1.141,4,8,10.859])b(x,.212,-1.84,.19,.424,.196,timber)
  b(6,.195,-2.261,4,.21,.521,cedar)
  b(6,.075,-2.763,4,.15,.505,cedar)
  b(14,.15,14.459,2.837,.3,.919,'#948287')
  b(14,.077,15.151,3.037,.154,.467,'#b5a7a4')
  for(const x of [1.79,10.25])woodyPlant(g,x,.455,-.83,.515,2)
  for(let i=0;i<10;i++)gardenCluster(g,4.335+i*.79,.36,19.82,.922,i)
  for(const x of [7.15,9.465])for(const z of [15.64,16.24])b(x,.283,z,.167,.495,.164,slate)
  for(let i=0;i<5;i++)s(8.31,.566,15.562+.182*i,3.022,.112,.165,cedar)
  for(const x of [7.15,9.465])b(x,.833,15.544,.11,.823,.14,timber)
  for(let i=0;i<3;i++)s(8.31,.825+.208*i,15.51,3.018,.169,.151,cedar)
  s(8.31,1.345,15.51,3.058,.077,.169,snow)
  s(8.31,.649,15.932,2.44,.084,.67,snow)
  // 高低两只雪人，一眼能看出小院的尺度。
  function snowman(x,z,r,scarf){
    const q=(h,a,c,d,color)=>o(x+d*r,h*r+.06,z+a*r,c*r,c*r,c*r,color)
    o(x,.1,z,r*1.45,.12,r*1.3,'#8797b0')
    q(.42,0,1,0,'#f8fcff')
    q(1.08,0,.78,0,'#f8fcff')
    o(x,.06+.825*r,z,.89*r,.19*r,.89*r,scarf)
    b(x-.17*r,.06+.61*r,z+.488*r,.19*r,.45*r,.078*r,scarf)
    for(const side of [-1,1]){
      q(1.13,.348,.073,side*.158,slate)
      q(.69,0,.195,side*.48,'#f8fcff')
    }
    q(1.04,.382,.097,0,'#ed772e')
    q(.56,.482,.085,0,slate)
    q(.36,.48,.083,0,slate)
    q(1.359,0,.54,0,scarf)
    q(1.676,0,.147,0,'#fff1da')
    o(x,1.33*r+.06,z,.754*r,.112*r,.733*r,scarf)
  }
  snowman(5.197,17.32,1.22,cherry)
  snowman(6.426,17.39,.812,pine)
}
function surroundings({box:b,cone}){
  b(10,-.251,7,170,.301,160,'#788ba9')
  for(let i=0;i<105;i++){
    const a=i*2.4,r=58+9*Math.sin(i*1.9)**2,x=10+Math.sin(a)*r,z=7+Math.cos(a)*r
    if(Math.abs(z-23.8)<5||(z<60&&z>-42&&x>-32&&x<52))continue
    const h=3.84+5.41*Math.cos(i*5)**2
    for(let j=0;j<3;j++){
      const r=(1.746-j*.315)*(h/6+.17)
      cone(x,h*(.29+.235*j),z,r,h*.56,'#27445d')
      cone(x,h*(.346+.235*j),z,r*.856,h*.485,'#748aa9')
    }
  }
}

// 角色由五小只.js绘制。这里只布置拍照地标和相册。
function places(g,pose){
  const {o,s}=kit(g,.45)
  for(const [x,z] of lounge[pose-1])o(x,.084,z,.72,.019,.72,'#722038')
  if(pose===2){
    s(6,.111,5.55,1.056,.075,.717,cedar)
    for(const k of [-1,1]){
      s(6+k*.25,.163,5.55,.483,.043,.66,milk)
      s(6+k*.25,.195,5.48,.34,.021,.33,k>0?pine:'#ca694a',k*.07)
      o(6+k*.25,.21,5.48,.129,.015,.129,gold)
    }
  }
}
// 各层的小物只沿已有家具和墙边摆放，留出地毯、床尾和楼梯平台。
function household(g,up,custom=false){
  const {b,s,o,c}=kit(g,up?4.05:.45)
  function plant(x,y,z,r){woodyPlant(g,x,y+(up?4.05:.45),z,r,up?2:1)}
  if(!up){
    // 厨房调料架和水龙头。
    for(let j=0;j<4;j++){
      const x=17.36+j*.224
      const X=x+.209
      g.detail('jam',X,1.732,.597,.204,.297,.203,'g'+[cherry,gold,pine,'#dac7a2'][j])
      g.detail('tin',X,1.882,.597,.182,.061,.182,'w'+timber)
      s(X,1.264,.699,.126,.092,.015,milk)
      s(X,1.264,.71,.077,.013,.009,cedar)
    }
    plant(12.756,1.129,.664,.257)
    for(let i=0;i<3;i++){
      s(18.554,1.74-i*.281,2.54,.056,.272,.358,[gold,milk,'#ddb999'][i])
      o(18.517,1.826-i*.281,2.53,.075,.087,.082,cherry)
    }
    // 鞋柜、挂衣钩和松枝花瓶
    for(let i=0;i<3;i++){
      for(const side of [-1,1])o(12.951,.29+i*.192,12.114+i*.441+side*.14,.421,.116,.177,[cherry,pine,gold][i])
      s(12.248,1.811,11.963+i*.53,.401,.062,.062,timber)
      s(12.408,1.582,11.963+i*.53,.154,.552,.176,[pine,cherry,'#df995b'][i])
    }
    plant(12.573,.935,13.127,.218)
    return
  }
  // 卧室床头格、软绗缝与五件不同颜色的睡前读物。
  b(6,.54,1.196,7.866,1.076,.28,cedar)
  for(let i=0;i<5;i++){
    const x=2.8+1.6*i,col=[cherry,pine,'#cb854f',gold,'#46565e'][i]
    if(!custom){
    s(x,.621,1.336,1.477,.702,.081,timber)
    s(x,.641,1.385,1.342,.552,.04,col)
    for(let j=-2;j<=2;j++)o(x+.243*j,.793,1.427,.074,.074,.031,milk)
    }
    pictureBook(g,x,4.149,4.385,.601,.099,.458,col,i*.109,i)

    if(!custom&&i%2===0){
      g.detail('tin',x,5.179,1.308,.276,.098,.276,'w'+timber)
      g.detail('shade',x,5.448,1.308,.459,.373,.459,'h#ffe797')
      g.detail('ring',x,5.261,1.308,.449,.022,.449,'m#d49c51')
      g.detail('ring',x,5.635,1.308,.247,.021,.247,'m#d49c51')
    }
  }
  for(const x of [3.886,8.146,10.957,15.047])drapery(g,x,custom&&x<10?6.383:5.981,1.386,.924,custom&&x<10?.978:1.782,'#296c67')
  // 游戏室加棋盘、积木列车与唱片机。
  s(13,.599,4.53,1.349,.063,1.082,'w'+timber)
  for(let i=0;i<5;i++)for(let j=0;j<4;j++){
    b(12.515+i*.246,.651,4.176+j*.237,.24,.042,.228,(i+j)%2?milk:'#b57640')
    if(j===0||j===3)g.detail('pawn',12.515+i*.246,4.81,4.176+j*.237,.125,.172,.124,'p'+(j?cherry:pine))
  }
  gramophone(g)
  plant(14.696,1.56,1.411,.339)
  // 走廊矮柜和阳台午茶。
  s(4.085,.403,8.461,2.446,.776,.619,'#815239')
  plant(3.596,.791,8.46,.285)
  for(let i=0;i<3;i++)s(4.775,.855+i*.091,8.45,.557,.086,.337,[cherry,pine,milk][i],.134*i)
  s(12.092,.482,12.546,1.196,.126,.827,'w'+timber)
  s(12.092,.224,12.546,.489,.451,.427,cedar)
  for(const d of [-1,1]){
    g.detail('plate',12.093+d*.294,4.626,12.56,.43,.059,.43,'c'+milk)
    teaCup(g,12.093+d*.294,4.626,12.56,.245,d>0?pine:cherry,d>0?0:Math.PI)
    s(12.092+d*1.184,.306,12.569,.773,.514,.824,cedar)
    g.detail('cushion',12.092+d*1.184,4.682,12.569,.769,.161,.814,'r'+(d>0?pine:cherry))
  }
}
