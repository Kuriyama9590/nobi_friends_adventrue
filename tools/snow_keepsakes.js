// 放在桌上和拿在手里共用同一份模型。原点是底面中心，正面朝 +Z。
function strawberrySlice23(g){
  saucer12(g,.522)
  const layers=[
    [.061,'#dda153'],[.038,cream12],[.026,'#c73846'],
    [.058,'#e7ac60'],[.047,cream12]
  ]
  let y=.036
  for(const [h,tint] of layers){
    g.soft(0,y+h*.5,0,.315,h,.221,tint)
    y+=h
  }
  for(let i=-1;i<2;i++){
    g.ball(i*.079,.123,.109,.057,.049,.014,'#ce3e43')
    g.ball(i*.079,.123,.118,.031,.034,.006,'#ffc0a2')
    g.ball(i*.086,y,.038,.092,.058,.095,cream12)
  }
  berry12(g,.054,y+.013,0,.113)
  for(let i=0;i<3;i++)g.detail('leaf',-.058,y+.014,-.025,.091,.036,.135,'#78a337',i*1.91,.09)
}

function pocketCamera23(g){
  const teal='p#265557',iron='m#3e3734',rim='m#c39560'
  const lens=(z,d,h,c,x=.024,y=.176)=>g.detail('tin',x,y,z,d,h,d,c,0,Math.PI*.5)
  g.soft(0,.155,0,.503,.31,.207,teal)
  for(const q of [-1,1]){
    g.soft(0,.155+.121*q,0,.511,.068,.214,rim)
    for(let j=0;j<4;j++)g.soft(q*(.222-j*.014),.15,.102,.009,.152,.01,'w#463630')
    g.detail('ring',.261*q,.222,0,.061,.012,.066,rim,0,1.571)
    g.soft(.235*q,.108,-.112,.029,.206,.042,'f#754032',0,.14)
    g.ball(.241*q,.168,-.133,.015,.015,.013,'m#b57237')
  }
  g.soft(-.057,.319,.009,.158,.078,.182,iron)
  g.soft(-.057,.329,.1,.106,.042,.017,'g#b4cace')
  for(const [z,d,h,c] of [[.127,.247,.054,iron],[.161,.232,.031,rim],[.19,.199,.04,iron],[.214,.175,.02,'m#8e6f4c'],[.227,.147,.013,'g#1c4557']])lens(z,d,h,c)
  g.ball(.024,.176,.24,.134,.134,.044,'g#153745')
  g.ball(-.006,.203,.26,.043,.025,.013,'#bae6e3')
  g.detail('tin',-.185,.327,0,.084,.04,.084,'m#ae5f3a')
  g.detail('tin',-.185,.351,0,.064,.012,.064,'p#d43a2f')
  lens(.113,.042,.027,'#f78948',.182,.226)
}

function littleTrain23(g){
  const red='p#b44135',teal='p#2f6569',gold='m#dca24f'
  g.soft(0,.119,0,.658,.087,.234,'w#a36842')
  g.soft(-.166,.264,0,.248,.236,.23,teal)
  g.soft(-.166,.399,0,.311,.054,.283,red)
  for(const q of [-1,1]){
    for(const i of [-1,0,1]){
      const x=.222*i
      for(const [z,d,c] of [[.116,.188,'w#422d25'],[.14,.139,red],[.159,.044,gold]])g.detail('tin',x,.094,z*q,d,.028,d,c,0,Math.PI*.5)
    }
    g.soft(-.164,.293,q*.119,.165,.112,.021,'g#ffeab1')
    g.soft(-.164,.293,q*.133,.017,.114,.012,teal)
    g.soft(0,.073,q*.167,.461,.02,.012,gold)
  }
  g.detail('tin',.111,.243,0,.177,.309,.177,red,Math.PI*.5,Math.PI*.5)
  for(const x of [.068,.195,.268])g.detail('tin',x,.243,0,.19,.02,.19,gold,Math.PI*.5,Math.PI*.5)
  for(const [y,d,h,c] of [[.362,.074,.103,teal],[.417,.122,.023,gold]])round12(g,'tin',y,d,h,c,.194)
  g.ball(.286,.25,0,.044,.084,.084,'g#ffe19b')
}

function portraitCard23(g){
  const paper='#fff2cf'
  g.soft(0,.187,0,.524,.374,.034,paper)
  g.box(0,.202,.02,.46,.266,.011,'#345477')
  g.ball(.111,.26,.028,.102,.102,.014,'#ffd583')
  for(let k=-1;k<=1;k++){
    const x=k*.114
    g.soft(x,.137,.033,.106,.114,.013,k===0?'#a94a37':'#51746f')
    g.soft(x,.199,.042,.11,.024,.012,'#fcf8e7')
    for(const q of [-1,1])g.soft(x+q*.026,.144,.044,.024,.036,.01,'#ffd681')
  }
  for(let j=0;j<9;j++)g.ball(Math.sin(j*1.82)*.202,.247+.048*Math.cos(j*3.),.039,.011,.011,.009,paper)
  g.box(-.136,.033,.021,.157,.009,.007,'#ba7561')
  g.box(.155,.028,-.02,.056,.043,.008,'#c84831')
}
function carrot23(g){
  g.detail('carrotRoot23',0,.248,0,.247,.496,.247,'#f69033')
  for(const [j,[y,d]] of [[.128,.047],[.231,.071],[.334,.099],[.405,.118]].entries()){
    const f=frame(g,0,0,j%2?-.40:.57)
    f.ball(0,y,d,.049+.013*j,.009,.006,'#bf5d2e')
    f.ball(.013,y+.016,d+.003,.037,.006,.007,'#ffb352')
  }
  for(let j=0;j<5;j++){
    const a=j*Math.PI*.4
    const f=frame(g,0,0,a)
    f.soft(0,.512,.021,.018,.086,.017,'#4d8036',0,.376)
    f.detail('leaf',0,.502,.029,.084,.094,.24,j%2?'#447941':'#80a745',0,-1.12)
  }
}
function cocoa23(g){
  saucer12(g,.558)
  g.detail('cup',0,.18,0,.351,.316,.352,'g#b04a39')
  g.detail('ring',0,.338,0,.359,.024,.359,cream12)
  g.detail('ring',.187,.192,.012,.191,.041,.202,'g#b8493d',0,1.571)
  round12(g,'tin',.327,.327,.012,'#724134')
  for(let i=0;i<3;i++)g.soft(.066*Math.sin(i*2.1),.347,.066*Math.cos(i*2.1),.063,.039,.052,cream12,i*.5)
  for(const q of [-1,1])g.ball(q*.04,.22,.156,.073,.056,.024,cream12)
}

// 五只共用裁片和黄铜五金。包背贴着腰侧，包盖、风琴褶和卡袋朝外。
function satchel23(g,which){
  const body=['f#9e3844','f#325574','f#266354','f#a3522f','f#995037'][which]
  const flap=['f#cb5551','f#407e96','f#438471','f#c9783e','f#649043'][which]
  const welt='f#6a3d2b',stitch='#ffd7a3',brass='m#db974b'
  g.soft(0,.103,0,.277,.206,.112,body)
  g.soft(0,.024,.003,.268,.047,.12,welt)
  g.soft(0,.032,.007,.269,.027,.119,body)
  for(const q of [-1,1]){
    g.soft(q*.135,.101,.002,.019,.157,.089,flap)
    g.soft(q*.14,.101,-.006,.019,.153,.016,welt)
    g.detail('ring',q*.14,.177,-.007,.044,.009,.046,brass,1.57,1.57)
    g.soft(q*.129,.199,-.072,.028,.041,.153,welt,0,.44)
    g.soft(q*.098,.098,.068,.021,.173,.016,welt)
  }
  // 盖片下沿有弧度，暖色明线，在远景里保持克制。
  g.soft(0,.191,.009,.281,.05,.137,flap)
  g.soft(0,.153,.071,.278,.081,.026,flap)
  g.ball(0,.123,.072,.276,.063,.024,flap)
  for(let k=-6;k<=6;k++){
    const x=k*.019
    g.soft(x,.102+.024*(x/.124)**2,.085,.009,.004,.004,stitch)
  }
  g.soft(0,.076,.077,.041,.089,.023,welt)
  g.soft(0,.066,.09,.053,.042,.009,brass)
  g.soft(0,.065,.096,.034,.025,.007,welt)
  g.ball(0,.065,.099,.012,.017,.008,brass)
  // 羊毛毡贴花、别针和挂坠。
  const patch='f#ffe8bb'
  g.ball(-.069,.154,.085,.061,.053,.009,patch)
  for(let q=0;q<5;q++){
    const a=q*1.257
    g.ball(-.069+.014*Math.cos(a),.154+.013*Math.sin(a),.091,.015,.014,.005,body)
  }
  g.ball(-.069,.154,.094,.015,.015,.007,brass)
  g.soft(.084,.163,.086,.059,.042,.01,patch,0,.072)
  g.soft(.084,.169,.093,.036,.006,.007,body)
  g.soft(.078,.156,.093,.024,.004,.007,body)
  g.soft(.14,.129,.048,.009,.072,.008,brass)
  g.ball(.14,.089,.048,.027,.029,.028,brass)
}
function wildBouquet23(g){
  // 切花用牛皮纸包裹，三枝山茶有各自的花心。
  for(let j=0;j<6;j++){
    const f=frame(g,0,0,j*1.047)
    f.detail('tin',0,.15,.022,.012,.3,.012,'#568145')
    f.detail('leaf',0,.296,.098,.089,.067,.235,j%2?'#538046':'#315c48',0,-.83)
  }
  g.detail('cup',0,.164,0,.211,.245,.211,'#d6a169')
  for(let j=0;j<5;j++){
    const a=1.257*j
    const f=frame(g,0,0,a)
    f.soft(0,.248,.089,.121,.153,.015,j%2?'#f5d69b':'#e8ba83',0,.28)
  }
  g.detail('ring',0,.132,0,.201,.03,.201,'f#a63037')
  for(const q of [-1,1])g.ball(q*.04,.132,.113,.083,.052,.035,'f#b23739')
  g.ball(0,.131,.129,.037,.04,.035,'#da7559')
  for(const [x,y,z,c] of [[0,.432,-.029,'#b12d3b'],[-.081,.371,.041,'#fff4cf'],[.085,.364,.045,'#e45a5b']]){
    for(let j=0;j<7;j++){
      const f=frame(g,x,z,j*.898)
      f.ball(0,y,.047,.081,.089,.046,c,0,.52)
      if(j%2===0)f.ball(0,y+.022,.027,.058,.069,.041,c,0,.23)
    }
    g.ball(x,y+.048,z,.048,.049,.048,'#edba43')
  }
}
function openBook23(g){
  // 每页在一侧书脊上翻起。页缘与压进去的书槽分开。
  g.detail('tin',0,.022,0,.044,.351,.044,'f#773c36',0,1.571)
  for(const q of [-1,1]){
    const f=frame(g,.145*q,0,q>0?Math.PI:0)
    f.soft(0,.018,0,.296,.032,.36,'f#9c4343')
    f.soft(.002,.048,0,.28,.047,.346,'#f7d7a5')
    f.soft(.002,.073,0,.277,.009,.344,'#ffefce')
    f.soft(.119,.055,0,.041,.053,.34,'#f7e3bc')
    for(let j=0;j<5;j++)f.soft(.021*j-.085,.08,.108,.015,.004,.009,'#9d705b')
  }
  g.soft(-.151,.079,-.021,.217,.004,.147,'#638696')
  g.ball(-.199,.083,-.047,.063,.004,.063,'#fee8a7')
  g.soft(-.123,.084,-.009,.086,.005,.084,'#bb643b')
  g.soft(-.123,.086,-.044,.111,.004,.017,'#fdeecd')
  g.soft(-.106,.089,.001,.023,.004,.021,'#ffe29b')
  for(const q of [-1,1])g.ball(.152+q*.029,.089,.01,.066,.009,.096,'#a56341')
  g.ball(.155,.095,-.037,.11,.016,.088,'#c8854a')
  for(const q of [-1,1]){
    g.ball(.155+q*.034,.091,-.074,.033,.012,.041,'#c8854a')
    g.ball(.155+q*.018,.104,-.039,.009,.004,.009,'#51382c')
  }
  g.soft(.029,.086,.132,.027,.009,.162,'f#bb4b39')
}

const keepsakes23={Bouquet:['山茶小花束',wildBouquet23],Storybook:['摊开的绘本',openBook23],
  Slice:['草莓夹心切块',strawberrySlice23],Camera:['铜边小相机',pocketCamera23],
  Souvenir:['雪灯明信片',portraitCard23],Train:['掌心发条火车',littleTrain23],Carrot:['带叶胡萝卜',carrot23],Cocoa:['热可可与棉花糖',cocoa23]}
;['Nobi','Bobo','Bibi','Banban','Yesbi'].forEach((name,i)=>{keepsakes23['Satchel'+i]=[name+' 的羊毛挎包',g=>satchel23(g,i)]})
for(const [key,[title,draw]] of Object.entries(keepsakes23))streetAssets['hand'+key]=asset11('手持',title,draw)
