// 店铺共用细木作、灯具和器皿。底面 y=0，正对 +Z。展台的台面顶统一为 0.83 m。
function fittingMeshes23(shapes,ranges,quad,finish){
  // 车木与旋压件共用外轮廓。半径可随经度微调，法线也按起伏修正，灯罩上缘不会呈锯齿。
  function turn(name,profile,n,flutes=0,ripple=0){
    shapes[name]=ranges.length
    for(let j=1;j<profile.length;j++){
      const [r0,y0]=profile[j-1],[r1,y1]=profile[j]
      function v(i,r,y){
        const a=2*Math.PI*i/n,sa=Math.sin(a),ca=Math.cos(a)
        const k=1+ripple*Math.sin(a*flutes),t=flutes*ripple*Math.cos(a*flutes)/k
        const ny=(r0-r1)*k,nr=y1-y0,len=Math.hypot(ny,nr,nr*t)
        return [sa*r*k,y,ca*r*k,(sa-ca*t)*nr/len,ny/len,(ca+sa*t)*nr/len]
      }
      for(let i=0;i<n;i++)quad(v(i,r0,y0),v(i,r1,y1),v(i+1,r1,y1),v(i+1,r0,y0))
    }
    finish()
  }
  turn('scallop23',[[.44,-.47],[.469,-.5],[.483,-.445],[.454,-.354],[.35,.138],[.291,.27],[.18,.414],[.144,.495],[.072,.5],[.067,.44],[.15,.377],[.248,.22],[.309,.09],[.433,-.36],[.44,-.47]],72,18,.034)
  turn('spindle23',[[0,-.5],[.352,-.5],[.442,-.47],[.442,-.39],[.291,-.32],[.26,-.01],[.284,.177],[.438,.22],[.497,.285],[.409,.34],[.326,.36],[.38,.428],[.45,.455],[.449,.5],[0,.5]],12)
  turn('brassPan23',[[.002,-.5],[.183,-.5],[.34,-.228],[.477,.259],[.5,.408],[.493,.48],[.476,.49],[.44,.265],[.33,-.132],[.166,-.386],[.002,-.386]],36)
  turn('ribGlass23',[[0,-.5],[.218,-.49],[.374,-.366],[.47,-.204],[.488,-.035],[.479,.125],[.446,.244],[.33,.383],[.229,.454],[.148,.49],[0,.5]],56,14,.022)
  turn('spool23',[[0,-.5],[.43,-.5],[.483,-.38],[.5,.15],[.47,.343],[.396,.46],[.27,.496],[0,.5]],24)
  turn('carrotRoot23',[[0,-.5],[.061,-.493],[.096,-.441],[.143,-.313],[.241,-.189],[.317,.016],[.39,.157],[.46,.243],[.483,.33],[.476,.375],[.421,.44],[.319,.479],[.142,.5],[0,.494]],24,6,.019)
}

const joinery23={walnut:'w#633b2c',wood:'w#a5633f',rim:'m#c89859',cream:'g#ffe8bc',iron:'m#4d4441'}
function hanging23(g,opt){
  const {rim,iron}=joinery23,trim=opt.accent||'#27534a',h=opt.h??.98
  const shade=opt.shape??'scallop'
  const brass='m#ba7d40'
  // 吊线、接线座、拉珠和内灯芯独立，倒挂时也能看到灯口。
  const top=shade==='globe'?.527:.433
  tin09(g,0,h-.017,0,.164,.034,iron)
  tin09(g,0,h-.046,0,.095,.03,rim)
  tin09(g,0,(top+h-.056)*.5,0,.017,h-.056-top,iron)
  if(shade==='globe'){
    g.detail('ribGlass23',0,.256,0,.474,.512,.474,opt.light||'+ffd29b')
    g.detail('ring',0,.198,0,.49,.017,.49,brass)
    tin09(g,0,.49,0,.224,.065,'p'+trim)
    tin09(g,0,.531,0,.137,.028,rim)
    for(let i=0;i<4;i++){
      const f=frame(g,0,0,i*1.570796)
      f.soft(0,.28,.241,.013,.162,.012,rim,0,-.087)
      f.soft(0,.421,.205,.013,.163,.012,rim,0,-.507)
    }
  }else{
    g.detail('scallop23',0,.248,0,.667,.331,.667,shade==='linen'?'f#e1b980':'p'+trim)
    g.detail('ring',0,.115,0,.593,.02,.593,brass)
    tin09(g,0,.408,0,.158,.057,iron)
    tin09(g,0,.448,0,.111,.044,rim)
    tin09(g,0,.279,0,.098,.149,brass)
    g.detail('ribGlass23',0,.13,0,.254,.26,.254,opt.light||'+ffe1a1')
    tin09(g,.22,.157,0,.008,.265,rim)
    g.ball(.22,.023,0,.034,.046,.034,brass)
  }
}
// 称盘承重轴与正反读数面。长针用局部端点连接，砝码落在底座盘边。
function scale23(g,o){
  const {rim,iron,cream}=joinery23,c='p'+(o.accent||'#325f57')
  g.soft(0,.052,0,.669,.104,.432,c)
  g.soft(0,.098,0,.632,.026,.404,rim)
  g.soft(0,.239,0,.358,.275,.279,c)
  for(const q of [-1,1]){
    const f=frame(g,0,0,q<0?Math.PI:0)
    for(const [z,d,h,col] of [[.128,.404,.084,c],[.17,.378,.024,rim],[.184,.338,.02,cream]])tin09(f,0,.274,z,d,h,col,1.570796)
    for(let i=0;i<21;i++){
      const a=(i-10)*.24,r=i%5?.137:.129
      limb10(f,r*Math.sin(a),.274+r*Math.cos(a),.198,.151*Math.sin(a),.274+.151*Math.cos(a),.198,i%5?.006:.013,i>16?'#ae382f':iron)
    }
    const angle=o.angle??-.79
    limb10(f,0,.274,.204,.132*Math.sin(angle),.274+.132*Math.cos(angle),.204,.011,'#b82c27')
    f.ball(0,.274,.215,.046,.046,.02,rim)
    f.soft(0,.191,.199,.099,.027,.009,'#42645a')
  }
  tin09(g,0,.451,0,.146,.149,iron)
  tin09(g,0,.517,0,.221,.036,rim)
  g.detail('brassPan23',0,.591,0,.664,.145,.526,'m#d0a061')
  for(const q of [-1,1]){
    tin09(g,.254*q,.169,0,.105,.116,iron)
    tin09(g,.254*q,.231,0,.069,.027,rim)
    tin09(g,.254*q,.252,0,.043,.036,iron)
  }
}
// 柜体按开间数等分，不伸缩已有商品和把手。宽深都包含收边，0.83m 顶。
function cabinet23(g,{w=2.8,d=1.2,accent='#436055',wood='w#995837',kind='panel'}){
  const {rim,walnut}=joinery23
  const top=kind==='ice'?'m#b7cece':kind==='bake'?'g#edddbe':wood
  g.soft(0,.09,0,w-.22,.18,d-.22,walnut)
  g.soft(0,.409,0,w-.115,.553,d-.124,wood)
  g.soft(0,.713,0,w-.046,.072,d-.037,walnut)
  g.soft(0,.749,0,w-.028,.023,d-.022,rim)
  g.soft(0,.796,0,w,.068,d,top)
  const count=Math.max(1,Math.round((w-.18)/.84)),span=(w-.18)/count
  for(const q of [-1,1]){
    const side=frame(g,0,0,q<0?Math.PI:0)
    for(let i=0;i<count;i++){
      const x=span*(i-(count-1)*.5),z=d*.5-.058
      if(kind==='slats'){
        for(let j=0;j<6;j++)side.soft(x+(j-2.5)*span/6,.409,z,span*.127,.493,.039,j%2?'w#b97548':wood)
      }else{
        side.soft(x,.413,z,span-.045,.502,.033,walnut)
        side.soft(x,.41,z+.013,span-.088,.447,.025,'p'+accent)
        for(let j=0;j<2;j++){
          const y=.306+j*.213
          side.box(x,y,z+.032,span-.129,.182,.019,wood)
          side.soft(x,y,z+.042,.177,.078,.018,rim)
          side.soft(x,y,z+.053,.129,.043,.009,'#efdbad')
          side.ball(x+.112,y,z+.043,.044,.044,.031,rim)
        }
      }
      for(const t of [-1,1])side.soft(x+t*(span/2-.042),.64,z+.017,.021,.021,.013,rim)
    }
  }
}

// 五人桌以两只在北、三只在南落座。木栓、脚踏与坐垫都是实物，保留膝前空间。
const supperPlaces23=[[.63,-1.03],[-.63,-1.03],[-1.2,1.03],[1.2,1.03],[0,1.03]]
function fivePlace23(g,o){
  const id=o.id||19,hot=id===19,cafe=[11,28,24].includes(id),japan=[21,8,14].includes(id)
  const {rim,walnut}=joinery23
  const accent=o.accent||(hot?'#a33a30':'#366053'),wood=o.wood||(hot?'w#81442b':'w#91502e')
  const top=cafe?'g#efdcbc':japan?'w#c48751':'w#b36f42'
  for(const q of [-1,1]){
    if(cafe){
      tin09(g,q*.927,.032,0,.629,.064,'m#3f4541')
      g.detail('spindle23',q*.927,.365,0,.247,.628,.247,'m#4e4942')
      for(const h of [.13,.553])tin09(g,q*.927,h,0,.194,.03,rim)
    }else{
      for(const t of [-1,1]){
        g.detail('spindle23',q*1.204,.337,t*.315,.134,.674,.134,walnut)
        tin09(g,q*1.204,.067,t*.315,.119,.051,rim)
      }
      g.soft(q*1.204,.205,0,.068,.079,.647,wood)
    }
    g.soft(0,.642,q*.38,2.722,.104,.046,wood)
    g.box(0,.648,q*.407,2.65,.012,.009,rim)
  }
  if(!cafe)g.soft(0,.212,0,2.409,.075,.082,walnut)
  g.soft(0,.69,0,2.8,.057,.896,walnut)
  g.soft(0,.733,0,2.93,.069,1.014,top)
  if(!cafe)for(const q of [-1,1])g.box(0,.768,q*.483,2.85,.002,.008,rim)
  // 不同餐饮采用不同的布艺、茶托与餐具，桌心留给店内招牌。
  g.soft(0,.772,0,2.94,.009,hot?.36:.234,'f'+accent)
  for(const q of [-1,1]){
    const f=frame(g,q*1.469,0,q*1.570796)
    f.box(0,.607,0,hot?.36:.234,.333,.013,'f'+accent)
    for(const y of [.464,.49])f.box(0,y,.008,hot?.36:.234,.008,.004,'f#efcb87')
    for(let j=-2;j<=2;j++)f.soft(j*.038,.417,0,.019,.054,.012,'f#e6c696')
  }
  for(const [i,[x,z]] of supperPlaces23.entries()){
    const f=frame(g,x,z,z<0?Math.PI:0),cloth='f'+(i%2===0?accent:(hot?'#b45b2d':'#a66940'))
    if(japan){
      f.soft(0,.165,0,.51,.33,.491,wood)
      f.soft(0,.08,0,.52,.047,.511,walnut)
      f.soft(0,.372,0,.55,.091,.547,cloth)
      f.soft(0,.369,0,.559,.013,.559,'f#eed6ab')
    }else{
      for(let j=0;j<4;j++){
        const a=j*Math.PI*.5+.785
        f.detail('spindle23',.191*Math.sin(a),.1717,.191*Math.cos(a),.069,.34,.069,walnut,a,-.114)
      }
      f.detail('ring',0,.149,0,.411,.029,.411,rim)
      tin09(f,0,.338,0,.499,.054,wood)
      f.detail('spool23',0,.384,0,.51,.073,.51,cloth)
      f.detail('ring',0,.396,0,.511,.013,.511,'f#f7dda3')
    }
    const u=x*.941,v=Math.sign(z)*.322
    g.soft(u,.772,v,.451,.009,.256,cafe?'k#c28a5b':'f#edd0ac')
    if(o.emptyRunner)continue
    if(hot||japan)placeAsset(g,'dishes',u,.777,v,{accent:i%2?'g#47675c':'g#a7493b',dinner:hot,yaw:z<0?Math.PI:0})
    else{
      g.detail('plate',u,.789,v,.219,.029,.219,cream12)
      if(id===10||id===18){
        g.detail('spool23',u,.828,v,.128,.071,.134,'#bd7236')
        for(const j of [-1,0,1])g.soft(u+.038*j,.858,v,.014,.009,.056,'#ffdb87',.18)
      }else{
        g.detail('cup',u,.859,v,.146,.134,.146,i%2?'g#b05239':'g#4c7064')
        tin09(g,u,.921,v,.135,.01,'#784835')
        g.ball(u,.929,v,.079,.007,.038,'#ffdfbb',i*.693)
      }
      const dx=z<0?-.136:.136
      g.ball(u+dx,.785,v-.057,.045,.014,.061,rim)
      g.soft(u+dx,.784,v+.025,.01,.008,.135,rim)
    }
  }
  if(hot){
    // 露天五人桌的热锅独立成层，点餐演出期间可以换成当天的三道菜。
    if(o.emptyRunner)return
    placeAsset(g,'soupPot',0,.778,0,{scale:.473})
    for(const q of [-1,1]){
      tin09(g,q*.58,.817,0,.108,.081,'g#5f4941')
      tin09(g,q*.58,.862,0,.106,.018,rim)
    }
  }else if(id===28){
    for(const q of [-1,1])placeAsset(g,'pearls',q*.179,.778,0,{scale:.61,pink:q<0})
  }else if(id===10||id===18)placeAsset(g,'shortcake',0,.778,0,{scale:.472,chestnut:id===18})
  else if(japan)teaKettle(g,0,.778,0,.388)
  else{
    g.detail('flask',0,.908,0,.14,.26,.14,'g#295d56')
    for(const q of [-1,0,1]){
      limb10(g,0,.965,0,.089*q,1.108-.043*Math.abs(q),0,.008,'#4c713a')
      blossom10(g,.089*q,1.11-.043*Math.abs(q),0,.048,q?'#fff1d0':'#d9533e')
    }
  }
}

function shopSeal23(g,{id=16,accent='#416550',inside=false}){
  // 双面挑牌。吊杆与链环挂在外墙挑梁下，正反两面沿路都能读到手艺图标。
  const {rim,walnut,cream}=joinery23
  const n=id-6
  tin09(g,0,.367,0,.731,.084,walnut,Math.PI/2)
  for(let k=0;k<2;k++){
    const f=frame(g,0,0,k*Math.PI)
    tin09(f,0,.367,.044,.666,.021,'p'+accent,Math.PI/2)
    f.detail('ring',0,.367,.06,.657,.021,.657,rim,0,Math.PI/2)
    const art=frame(f,0,.078)
    if([16,17,6,23].includes(id)){
      if(id===16){
        for(const q of [-1,0,1])art.detail('leaf',q*.032,.48,0,.074,.065,.186,'#96ba69',q*.8,-1.27)
        for(let j=0;j<7;j++)art.ball(0,.41-.039*j,0,.178-.022*j,.108-.01*j,.088-.007*j,'#f69537')
      }else if(id===17){
        for(const q of [-1,1])art.ball(q*.055,.337,0,.227,.288,.081,'#f56746')
        art.detail('leaf',.079,.514,0,.129,.091,.164,'#afc470',1.41,-.28)
        limb10(art,0,.434,0,-.039,.565,0,.018,walnut)
      }else{
        for(let i=0;i<(id===6?5:8);i++){
          const a=2*Math.PI*i/(id===6?5:8)
          art.ball(.128*Math.sin(a),.37+.128*Math.cos(a),0,.149,.155,.077,id===6?'#ffb39e':'#f9e4bc')
        }
        art.ball(0,.37,.028,.15,.15,.094,rim)
      }
    }else if(id===7){
      for(const q of [-1,1]){
        art.ball(.087*q,.382+q*.041,.008,.171,.248,.069,q<0?'#9fcb70':'#efe4ae')
        limb10(art,0,.228,.052,q*.132,.439+q*.041,.052,.014,walnut)
      }
    }else if(id===14){
      for(let j=0;j<3;j++){
        art.soft((j-1)*.108,.309+.086*(j%2),0,.149,.155,.068,cream)
        art.soft((j-1)*.108,.333+.086*(j%2),.034,.125,.014,.016,rim)
      }
      for(const q of [-1,1])art.ball(q*.056,.532,0,.089,.068,.047,'#d7ac54')
    }else if(id===28){
      art.detail('cup',0,.341,0,.27,.305,.069,'#ffdea7')
      art.soft(0,.492,.013,.288,.04,.079,cream)
      limb10(art,.033,.392,.052,.102,.57,.052,.026,'#eb8365')
      for(let j=-2;j<=2;j++)art.ball(j*.041,.251+Math.abs(j%2)*.037,.049,.044,.044,.033,walnut)
    }else if(id===11||id===21){
      art.detail('cup',0,.327,0,.261,.18,.107,cream)
      art.detail('ring',.141,.337,0,.118,.026,.114,cream,0,Math.PI/2)
      art.soft(0,.217,0,.302,.024,.067,rim)
      for(let i=-1;i<2;i++)art.ball(i*.062,.494+.027*(i===0),0,.032,.094,.039,cream,0,.2)
    }else if(id===13){
      limb10(art,-.163,.21,0,.107,.487,0,.047,cream)
      for(let j of [0,1])art.ball(-.157+j*.044,.25-.043*j,0,.074,.074,.075,cream)
      art.ball(.066,.428,.013,.26,.257,.103,'#f09d69')
      art.ball(.047,.453,.057,.143,.097,.034,'#ffda9d')
    }else if(id===12){
      art.ball(-.027,.373,0,.312,.193,.09,cream)
      for(let j of [-1,1])art.ball(.145,.379+.031*j,0,.074,.094,.058,rim)
      art.ball(-.105,.39,.034,.037,.037,.031,walnut)
    }else if(id===27){
      art.soft(0,.36,0,.336,.367,.074,cream)
      disk07(art,0,.325,.052,.255,.047,walnut)
      disk07(art,0,.325,.074,.212,.029,'#73c6d7')
      for(const [x,y,d] of [[-.04,.299,.068],[.03,.366,.047],[.04,.276,.034]])art.ball(x,y,.096,d,d,.025,cream)
      art.soft(-.058,.504,.041,.116,.031,.038,rim)
    }else if(id===25){
      art.soft(.013,.365,0,.34,.123,.081,'#ffc85f')
      art.soft(-.093,.455,0,.142,.183,.071,cream)
      art.soft(-.093,.455,.04,.07,.082,.025,walnut)
      art.soft(.109,.461,.012,.063,.117,.057,'#f6b960')
      for(const q of [-1,1])disk07(art,q*.098,.28,.033,.112,.041,'#ef7758')
    }else if(id===20){
      limb10(art,-.086,.183,0,.048,.476,0,.022,cream)
      disk07(art,.043,.424,.021,.255,.064,'#e89e42')
      for(let j=0;j<19;j++){
        const a=j*.542,r=.009+.005*j
        art.ball(.043+Math.cos(a)*r,.424+Math.sin(a)*r,.054,.032,.032,.026,cream)
      }
    }else if(id===22){
      art.soft(-.028,.37,0,.245,.296,.041,cream)
      for(let j=0;j<3;j++)art.soft(-.039,.433-j*.048,.029,.132,.011,.014,rim)
      limb10(art,.036,.22,.062,.167,.518,.062,.037,'#eb8957')
      art.ball(.027,.219,.062,.028,.051,.029,walnut)
    }else if(id===8){
      limb10(art,-.124,.19,0,.114,.54,0,.02,rim)
      for(let j=-1;j<=1;j++)art.ball(j*.088,.374+j*.102,.036,.143,.141,.065,['#b4ce84',cream,'#ffabb5'][j+1])
    }else if(id===18||id===15){
      for(const q of [-1,1])art.ball(q*.049,.382,0,.215,.255,.096,id===18?'#bc6236':'#dba865')
      art.ball(0,.295,.021,.297,.129,.091,cream)
      art.ball(0,.51,.01,.093,.097,.064,rim)
      for(const q of [-1,1])art.ball(q*.058,.388,.056,.024,.084,.011,cream)
    }else if(id===9){
      limb10(art,0,.185,.01,0,.554,.01,.022,cream)
      art.ball(0,.397,0,.365,.213,.086,'#f3ac54')
      art.soft(0,.349,.021,.354,.068,.089,'#e07258')
      art.ball(.034,.216,.01,.069,.037,.048,cream)
    }else if(id===24){
      art.ball(0,.352,0,.343,.238,.071,cream)
      art.ball(0,.412,0,.243,.211,.081,cream)
      art.soft(0,.285,.041,.134,.139,.044,'#33584c')
      art.ball(0,.428,.046,.076,.068,.035,'#d85743')
    }else if(id===26){
      art.soft(0,.368,0,.366,.234,.06,cream)
      art.soft(-.095,.492,0,.098,.059,.041,cream)
      tin09(art,0,.371,.038,.17,.035,walnut,Math.PI/2)
      tin09(art,0,.371,.064,.118,.028,rim,Math.PI/2)
    }else if(id===10){
      art.ball(0,.368,0,.397,.199,.11,'#f1a849',0,.1)
      for(const x of [-.094,0,.094])art.ball(x,.379,.044,.034,.12,.029,cream)
    }else{
      const a=n*Math.PI/9
      for(let i=0;i<5;i++){
        const x=Math.sin(a+i*1.2566)*.143,v=Math.cos(a+i*1.2566)*.143
        limb10(art,0,.373,0,x,.373+v,0,.026,cream)
        art.ball(x,.373+v,.003,.085,.085,.066,cream)
      }
      art.ball(0,.373,.022,.122,.122,.087,rim)
    }
  }
  for(const q of [-1,1]){
    g.detail('ring',.163*q,.73,0,.097,.02,.102,rim,0,1.57)
    tin09(g,q*.163,.816,0,.017,.124,walnut)
  }
  g.soft(0,.9,0,1.013,.063,.059,walnut)
  if(!inside)g.soft(.488,.894,0,.073,.328,.15,walnut)
}
Object.assign(streetAssets,{
  streetTable:asset11('餐桌','街坊五席',(g,o)=>fivePlace23(g,{id:11,...o})),
  fanPendant:asset11('灯具','铜边荷叶吊灯',(g,o)=>hanging23(g,o)),
  milkPendant:asset11('灯具','棱纹雪梨灯',(g,o)=>hanging23(g,{...o,shape:'globe'})),
  ribbonPendant:asset11('灯具','亚麻褶罩灯',(g,o)=>hanging23(g,{...o,shape:'linen'})),
  marketScale:asset11('柜台','双面铜盘秤',scale23),
  timberCabinet:asset11('柜台','抽屉式展台',cabinet23),
  slatCabinet:asset11('柜台','竖栅陈列台',(g,o)=>cabinet23(g,{...o,kind:'slats'})),
  supperForFive:asset11('餐桌','五把绒凳与热砂锅',(g,o)=>fivePlace23(g,{...o,id:19})),
  pastryFive:asset11('餐桌','咖啡馆与烘焙长桌',(g,o)=>fivePlace23(g,{...o,id:10})),
  teahouseFive:asset11('餐桌','松风茶屋矮榫桌',(g,o)=>fivePlace23(g,{...o,id:21})),
  shopSeal:asset11('室内','双面行当挑牌',shopSeal23)
})
