// 客厅东墙的壁炉与圆桌和五张软凳，Z 轴沿壁炉横向。
function livingHearth(g){
  const {s,o,b}=kit(g)
  const Z=6.69,brick=['#ad4e32','#8f382b','#b5593d','#9a442d']
  s(11.54,1.607,Z,.56,2.31,1.905,'#e1b58e')
  s(11.46,2.97,Z,.458,1.564,1.406,'#f4d7a5')
  s(11.233,1.239,Z,.18,1.35,1.355,'#36191c')
  for(let side of [-1,1]){
    s(11.18,1.24,Z+side*.772,.426,1.37,.384,'#6c3431')
    for(let k=0;k<8;k++)s(11.157,.687+.152*k,Z+side*.774,.488,.14,.378,'i'+brick[(k+(side+1))%4])
  }
  for(let j=0;j<2;j++)for(let i=0;i<6;i++)
    s(11.16,1.913+.163*j,Z+(i-2.5)*.32,.502,.155,.312,'i'+brick[(j*3+i)%4])
  // 落灰石、拱券、炉排和铜挡杆。
  s(11.114,.516,Z,.918,.144,2.068,'#65413a')
  s(11.137,.619,Z,.824,.088,1.986,'#deb88e')
  for(let i=-6;i<=6;i++){
    const a=i*.156
    s(11.042,1.097+.792*Math.cos(a),Z+.805*Math.sin(a),.326,.201,.129,i===0?'#ffe2ac':'#dca26d',0,a)
  }
  for(let side of [-1,1]){
    s(10.96,.881,Z+side*.532,.043,.467,.044,'m#6c4530')
    o(10.96,1.139,Z+side*.532,.082,.082,.082,'m#efb54c')
  }
  for(let k=0;k<2;k++)s(10.96,.717+k*.138,Z,.033,.033,1.063,'m#664033')
  for(let j=-2;j<=2;j++){
    const x=11.115+.072*(j%2)
    g.detail('tin',x,.786,Z+.177*j,.128,.613,.13,'w#4c211d',.55*j,1.25)
    o(x-.02,.754,Z+.152*j,.161,.07,.242,'+ec5125')
  }
  // 壁炉架、冷杉枝、冬青果和两只针织袜。
  s(11.165,2.204,Z,.762,.148,2.163,'w#743828')
  s(11.124,2.141,Z,.641,.043,2.025,'m#daa152')
  for(let i=0;i<27;i++){
    const z=Z+(i-13)*.076,y=2.22-.104*Math.cos(i*.48)
    o(10.77,y,z,.154,.134,.222,i%2?'#225744':'#30735b',0,i%2?.54:-.52)
    if(i%2===1)o(10.682,y-.028,z,.064,.064,.064,i%4===1?'+ffd678':'#c82b2a')
  }
  for(const side of [-1,1]){
    const z=Z+side*.704,col=side===1?'f#be3240':'f#176251'
    s(10.821,1.902,z,.128,.41,.219,col,0,.11)
    s(10.82,1.731,z+.068,.144,.171,.33,col)
    s(10.803,2.09,z-.018,.159,.125,.268,'f#fff0cb')
    o(10.812,1.729,z+.198,.154,.168,.151,'f#ffedc5')
    o(10.744,1.887,z,.028,.076,.075,'#ffe5ab')
    for(let k=0;k<2;k++){
      const h=.214+k*.144
      g.detail('tin',11.06,2.279+h/2,z+.142*k,.115,h,.115,'#fff1c4')
      o(11.06,2.33+h,z+.142*k,.059,.114,.06,'+ffbf43')
    }
  }
}

function hearthFire(g,t){
  for(let j=0;j<9;j++){
    const z=6.69+.102*(j-4),a=t*5.2+j*3.71
    const h=(.54-.054*Math.abs(j-4))*(1+.21*Math.sin(a)+.14*Math.cos(a*1.71))
    const lean=.21*Math.sin(a*.65)
    g.detail('fire',11.142,.802,z,.176,h,.218,'+ff5822',0,lean)
    g.detail('fire',11.064,.808,z,.121,h*.79,.156,'+ffac32',0,lean-.07)
    g.detail('fire',11.024,.811,z,.088,h*.47,.121,'+fff6a1',0,lean+.08)
    const s=(t*.57+j*.348)%1,size=.023*Math.sin(Math.PI*s)
    if(size>.002)g.ball(11.086,1.03+.607*s,z+.048*Math.sin(a),size,2*size,size,'+ffce53')
  }
}

// 日常摆碗和捧碗动作共用五个座位，近侧留给 Banban 和 Yesbi。
const soupColors=['#23796b','#b04438','#386ba3','#914664','#3d856f']
const hearthCenter=[7.72,6.46]
const hearthSeats=[0,-1.23,1.23,-2.56,2.56].map((a,id)=>{
  const dir=-Math.PI/2-a,radius=[.837,.838,.838,.776,.742][id]
  const px=hearthCenter[0]-radius*Math.sin(dir),pz=hearthCenter[1]-radius*Math.cos(dir)
  return {a,dir,px,pz,seat:[.854,.854,.854,.893,.944][id]}
})

function supperTable(g,served=false){
  const [x,z]=hearthCenter
  const {o,s}=kit(g),d=g.detail
  hearthSeats.forEach(({dir,px,pz,seat},id)=>{
    g.detail('tin',px,seat-.087,pz,.401,.079,.401,'w#83472d')
    g.detail('cushion',px,seat-.032,pz,.505,.082,.478,id%2?'l#a52d36':'l#23664c',dir)
    for(const dx of [-.133,.133])for(const dz of [-.134,.134])
      s(px+dx,(.526+seat-.094)/2,pz+dz,.069,seat-.62,.067,'w#8c502d')
    if(!served)return
    const X=x-.437*Math.sin(dir),Z=z-.437*Math.cos(dir)
    const w=id===4?.143:.195
    d('bowl',X,.963,Z,w,.103,w,'g'+soupColors[id])
    d('ring',X,1.011,Z,w,.009,w,'m#ffc86d')
    d('tin',X,.99,Z,w*.88,.01,w*.88,'g#f8aa48')
    o(X+.019,.997,Z,.027,.009,.015,pine,dir)
  })
  d('tin',x,.574,z,.561,.104,.561,'w#753e26')
  d('tin',x,.704,z,.223,.266,.223,'w#8d4a2c')
  d('tin',x,.8,z,1.055,.106,1.055,'w#7f3a23')
  d('ring',x,.803,z,1.071,.022,1.071,'m#dab46d')
  d('tin',x,.866,z,1.107,.074,1.107,'w#d09254')
  d('tin',x,.909,z,.914,.015,.914,'r#bd3137')
  d('ring',x,.918,z,.901,.008,.901,'#fff0bc')
  d('plate',x,.949,z,.544,.078,.544,'c#ffe3b3')
  for(let j=0;j<5;j++){
    const a=j*1.257
    ginger(g,x+.158*Math.sin(a),.989,z+.158*Math.cos(a),.081,j%3,true)
    if(served)continue
    const X=x+.338*Math.sin(a+.4),Z=z+.338*Math.cos(a+.4)
    o(X,.957,Z,.085,.081,.082,'g#e58323')
    o(X+.012,.999,Z,.048,.014,.027,pine,a)
  }
  for(let j=0;j<3;j++)o(x+.05*Math.cos(j*2.1),1.02,z+.05*Math.sin(j*2.1),.091,.096,.089,'g#bd2c29')
}
