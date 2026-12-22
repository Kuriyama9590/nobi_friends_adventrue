// 桌面原点，+Z 朝客人。柜台、摆盘、五只手持都从这些米制母件实例化。
const cream12='#fff2d8',brass12='m#d49843',green12='g#26665e'
function round12(g,k,y,d,h,c,x=0,z=0){g.detail(k,x,y,z,d,h,d,c)}
function berry12(g,x,y,z,k){
  g.ball(x,y+k*.43,z,k,k*.97,k,'#cc2439')
  g.ball(x,y+k*.81,z,k*.67,k*.56,k*.65,'#e63744')
  for(let i=0;i<5;i++){
    const a=i*1.257
    g.detail('leaf',x,y+.906*k,z,.32*k,.35*k,.62*k,'#578443',a,.31)
    g.ball(x+.48*k*Math.sin(a),y+.42*k,z+.48*k*Math.cos(a),k*.067,k*.146,k*.067,'#ffd57b')
  }
}
function saucer12(g,d){
  round12(g,'plate',d*.053,d,d*.106,cream12)
  round12(g,'ring',d*.1,d*.96,d*.014,brass12)
  round12(g,'ring',d*.059,d*.72,d*.01,green12)
}
function boba12(g,{pink=false}){
  const c=pink?'#ec8290':'#c27d44'
  round12(g,'cup',.201,.316,.40,'g'+c)
  round12(g,'ring',.022,.268,.033,'g#663d31')
  for(let i=0;i<17;i++){
    const a=i*2.4,r=.145+.006*(i%2)
    g.ball(r*Math.sin(a),.046+.041*(i%2),r*Math.cos(a),.047,.047,.047,'g#39222c')
  }
  round12(g,'tin',.22,.299,.106,pink?'f#9b4058':'f#235858')
  g.ball(0,.22,.151,.088,.088,.014,'#fff0c9')
  for(const q of [-1,1])g.ball(.02*q,.258,.15,.02,.05,.012,'#fff0c9',0,.16)
  round12(g,'tin',.37,.327,.061,cream12)
  round12(g,'ring',.407,.349,.028,'g#fffbee')
  for(let j=0;j<8;j++)g.ball(.094*Math.sin(j*.785),.412,.094*Math.cos(j*.785),.109,.095,.1,cream12)
  g.ball(0,.449,0,.144,.101,.126,cream12)
  if(pink)berry12(g,-.05,.458,.03,.105)
  else for(let j=0;j<5;j++)g.ball(.07*Math.sin(j*1.257),.48,.065*Math.cos(j*1.257),.048,.048,.048,'g#55272b')
  g.detail('tin',.085,.501,-.082,.039,.287,.039,c,1.57,.23)
  g.detail('tin',.118,.641,-.082,.026,.006,.026,'#482027',1.57,.23)
}
function cake12(g,{chestnut=false}){
  saucer12(g,.8)
  const filling=chestnut?'#934e30':'#c72c40'
  for(const [y,h,c,d] of [[.111,.107,'#e8a657',.607],[.186,.048,cream12,.621],[.223,.039,filling,.62],[.29,.095,'#edb86f',.606],[.359,.06,cream12,.633]])round12(g,'tin',y,d,h,c)
  for(let i=0;i<12;i++){
    const a=i*Math.PI/6,x=Math.sin(a),z=Math.cos(a)
    g.ball(.31*x,.34,.31*z,.055,.087+.065*Math.sin(a*5),.055,cream12)
    if(i%2){
      g.ball(.216*x,.418,.216*z,.128,.126,.135,cream12)
      g.ball(.206*x,.473,.207*z,.077,.087,.084,cream12)
    }else if(chestnut)g.ball(.219*x,.431,.219*z,.128,.112,.133,'g#854424')
    else berry12(g,.215*x,.382,.215*z,.128)
  }
  for(let i=0;i<3;i++)g.detail('leaf',0,.398,0,.079,.105,.14,'#5d9441',i*2.094,-.35)
  g.soft(0,.463,-.025,.169,.14,.019,'#5c3126',-.43,-.22)
}
function hotpot12(g){
  const iron='m#493135'
  round12(g,'tin',.044,.61,.088,iron)
  round12(g,'bowl',.235,.833,.352,'g#90382b')
  round12(g,'ring',.378,.818,.039,brass12)
  round12(g,'ring',.411,.861,.044,iron)
  round12(g,'tin',.377,.771,.038,'g#d45e20')
  for(const q of [-1,1]){
    g.detail('ring',q*.437,.347,0,.21,.046,.31,iron)
    for(const s of [-1,1])g.soft(q*.398,.338,s*.113,.115,.074,.087,brass12)
  }
  for(let i=0;i<6;i++){
    const a=i*.344-.91
    g.detail('leaf',0,.398,0,.171,.189,.361,i%2?'#77972e':'#aaca51',a,-.34)
    g.soft(.24*Math.sin(a),.451,.24*Math.cos(a),.025,.024,.179,'#e9efaf',a,-.29)
  }
  for(let i=0;i<3;i++){
    const x=i*.107-.11
    g.soft(x,.447,-.238,.106,.116,.142,cream12,.14,-.19)
    g.ball(-.222,.429,-.132+i*.112,.145,.118,.122,'#ec8171')
    g.detail('ring',-.222,.479,-.132+i*.112,.106,.012,.073,cream12)
    g.detail('tin',.274,.427,-.089+i*.088,.125,.061,.125,'#ff8a22',.54,.37)
  }
  for(let i=0;i<15;i++){
    const a=2.4*i,r=.345-.046*(i%3)
    g.ball(r*Math.sin(a),.397,r*Math.cos(a),.027,.012,.022,i%3?'#ffb030':'#aa3116')
  }
  for(const [x,z] of [[-.071,.038],[.104,-.048]]){
    g.ball(x,.477,z,.197,.123,.189,'g#793821')
    for(const a of [.64,2.21])g.soft(x,.535,z,.151,.014,.019,'#ffd28a',a)
  }
}
function service12(g,{dinner=false,accent=green12}){
  saucer12(g,.233)
  round12(g,'bowl',.065,.182,.104,accent)
  round12(g,'ring',.116,.18,.009,brass12)
  round12(g,'tin',.105,.162,.009,dinner?'g#c36528':'#9c552c')
  for(let i=0;i<3;i++)g.ball(.039*Math.cos(i*2),.111,.037*Math.sin(i*2),.035,.013,.022,dinner?'#aacc60':cream12,i)
  g.soft(-.155,.011,.039,.076,.022,.037,accent)
  for(const x of [-.169,-.142]){
    g.box(x,.028,0,.012,.012,.221,'w#6d3523')
    g.box(x,.029,.074,.013,.013,.017,brass12)
  }
  g.ball(.159,.012,-.054,.055,.021,.078,'m#e4c597')
  g.soft(.159,.019,.035,.015,.013,.148,'m#e4c597',0,-.08)
}
function market12(g,{id=17}){
  g.soft(0,.045,0,1.68,.09,.959,'w#79462b')
  for(const s of [-1,1]){
    g.box(0,.14,s*.458,1.68,.112,.044,'w#c08349')
    g.box(s*.813,.134,0,.045,.17,.886,'w#b57340')
  }
  for(let i=0;i<6;i++){
    const x=(i%3-1)*.516,z=i<3?-.218:.218
    const f=frame(g,x,z,.18*Math.sin(i*4))
    if(id===17){
      if(i%2)for(let j=0;j<3;j++)berry12(f,(j-1)*.126,.1,.05*Math.cos(j*3),.178)
      else {
        f.ball(0,.252,0,.34,.331,.34,i?'g#e68a16':'g#bd2b28')
        f.box(0,.421,0,.024,.118,.022,'w#784029')
        f.detail('leaf',0,.446,0,.101,.166,.176,'#528244',1.23)
      }
    }else if(id===16){
      if(i%2){
        for(let j=0;j<3;j++){
          const u=(j-1)*.138
          f.detail('spout',u,.171,0,.16,.33,.159,'#ee731f',0,1.56)
          f.detail('sprig',u,.161,-.143,.113,.234,.186,'#648938',3.14,-.58)
        }
      }else for(let j=0;j<8;j++)f.detail('leaf',0,.126,0,.211,.228,.235,j%2?'#81ac40':'#b4cc63',j*.785,-.94)
    }else if(id===12){
      f.ball(0,.192,0,.4,.201,.24,'g#61899b')
      f.ball(-.02,.184,.076,.306,.095,.111,cream12)
      f.ball(-.127,.236,.091,.046,.046,.036,'#12293d')
      for(const s of [-1,1])f.ball(.193,.201,s*.051,.126,.053,.071,'#4a6873',s*.98)
    }else if(id===13){
      f.soft(0,.177,0,.392,.159,.284,'#ee9285')
      for(let j=-1;j<=1;j++)f.soft(j*.092,.255,0,.037,.016,.281,cream12,.18)
    }else {
      f.soft(0,.214,0,.417,.229,.313,i%2?'#e9a74c':cream12)
      f.detail('leaf',0,.329,0,.088,.051,.112,'#528553',i)
    }
  }
}
Object.assign(streetAssets,{
  pearls:asset11('餐桌','黑糖珍珠奶盖',boba12),
  shortcake:asset11('餐桌','草莓夹心蛋糕',cake12),
  soupPot:asset11('餐桌','香菇豆腐砂锅',hotpot12),
  dishes:asset11('餐桌','描金碟与筷托',service12),
  produce:asset11('餐桌','生鲜木盘',market12)
})
