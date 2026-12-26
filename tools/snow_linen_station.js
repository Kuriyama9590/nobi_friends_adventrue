// 白鲸洗衣房，桌面朝南，等候凳朝东。坐标锚在店内碰撞范围中心。
function linenStation27(g,kit,stands){
  const [folding,,waiting]=stands, floor=.055, half=Math.PI/2
  const oak='w#d99d62', pale='w#efc489', end='w#b8784a', lake='p#478fa4'
  const steel='m#98b9bf', chrome='m#cbdede', dark='m#435b65'
  const milk='f#fff1d5', blue='f#65afbe', teal='f#34748d', coral='f#ce4850', orange='f#f4a455'
  const table=frame(g,folding[0]-.43,folding[1])
  const top=.955
  // 空腹榫架；两端连枨之间只留一道后撑，正面能将衣篮拿进拿出。
  for(const side of [-1,1]){
    for(const z of [-.34,.34]){
      table.soft(side*.97,.465,z,.105,.82,.105,oak)
      table.soft(side*.97,floor+.022,z,.116,.044,.116,lake)
    }
    table.soft(side*.97,.244,0,.079,.073,.688,end)
    table.soft(0,.814,side*.34,1.94,.116,.066,oak)
    for(const x of [-.97,.97])table.detail('tin',x,.814,side*.392,.035,.011,.035,end,0,half)
  }
  table.soft(0,.244,-.34,1.94,.073,.072,oak)
  table.soft(0,.898,0,2.24,.066,.9,oak)
  table.soft(0,.941,0,2.233,.028,.894,pale)
  // 左后角刚叠好的浴巾，朝外的折口露出双层毛圈，织带在另一端绕回。
  function towel(f,x,y,z,w,h,d,a,dye,trim){
    const t=frame(f,x,z,a)
    t.soft(0,y+h*.5,0,w,h,d,dye)
    for(const sign of [-1,1]){
      const band=sign*(w*.5-.067)
      for(const [dx,width] of [[0,.022],[sign*.026,.007]]){
        t.box(band+dx,y+h+.001,0,width,.003,d-.016,trim)
        t.box(band+dx,y+h*.5,d*.5,width,h-.012,.004,trim)
      }
    }
    t.soft(0,y+h*.52,d*.5,w-.054,.013,.011,trim)
    t.soft(0,y+h*.68,d*.5+.002,w-.06,h*.27,.016,dye)
  }
  towel(table,-.682,top,-.091,.681,.104,.485,-.04,teal,blue)
  towel(table,-.698,top+.105,-.098,.652,.093,.46,.033,milk,orange)
  towel(table,-.669,top+.199,-.113,.633,.106,.407,-.057,blue,milk)
  // 围巾从桌面转过圆角，末端分束结穗；绗线顺着同一条截面弯下。
  const scarf=frame(table,.618,0)
  const turn=[
    [top+.015,-.395],[top+.015,.423],[top+.010,.454],
    [top-.01,.468],[top-.066,.471],[top-.398,.478]
  ]
  function drape(x,width,depth,lift,color){
    for(let i=1;i<turn.length;i++){
      const [y,z]=turn[i-1],[yy,zz]=turn[i]
      const tilt=Math.atan2(y-yy,zz-z)
      scarf.soft(x,(y+yy)/2+lift*Math.cos(tilt),(z+zz)/2+lift*Math.sin(tilt),
        width,depth,Math.hypot(yy-y,zz-z)+.005,color,0,tilt)
    }
  }
  drape(0,.335,.03,0,coral)
  for(const side of [-1,1]){
    drape(side*.136,.008,.004,.015,'f#f57868')
    for(const [h,w] of [[.057,.025],[.098,.01]]){
      if(side===1)scarf.box(0,top-.398+h,.478-h*.021+.015,.329,w,.005,milk)
      else scarf.box(0,top+.03,-.395+h,.329,.005,w,milk)
    }
  }
  for(let i=-5;i<=5;i++){
    const x=i*.03,h=.072+.007*Math.cos(i*2)
    scarf.ball(x,.551,.478,.023,.024,.022,coral)
    scarf.soft(x,.543-h/2,.478,.015,h,.015,i%3?coral:milk)
  }
  // 两只没配好的袜子平放，袜跟、脚尖和罗纹袜口有各自的颜色。
  function sock(x,z,a,dye){
    const f=frame(table,x,z,a), y=top+.013
    f.soft(0,y,0,.112,.026,.285,dye)
    f.soft(.058,y,.105,.206,.026,.105,dye)
    f.ball(.147,y,.105,.096,.026,.104,orange)
    f.soft(0,y,-.122,.124,.029,.065,teal)
    for(const v of [-.129,-.113])f.box(0,y+.015,v,.117,.003,.006,milk)
    f.ball(-.018,y,.118,.088,.026,.088,orange)
  }
  sock(-.158,.172,-.2,milk)
  sock(.135,-.171,.24,blue)
  // 台下柳条筐，两道提耳和交错压条，留出右半部膝下空间。
  const basket=frame(table,-.38,.054,.075)
  basket.soft(0,.087,0,.691,.064,.496,'k#bc814b')
  for(const sign of [-1,1]){
    for(let i=0;i<6;i++){
      const c=i%2?'k#d89753':'k#e6b674',y=.139+i*.047
      basket.soft(0,y,sign*.241,.702,.046,.031,c)
      basket.soft(sign*.337,y,0,.032,.046,.473,c)
    }
    for(let k=-3;k<=3;k++)basket.soft(k*.094,.252,sign*.255,.018,.291,.013,'k#c58951')
    basket.soft(0,.4,sign*.24,.72,.031,.04,oak)
    basket.soft(sign*.34,.4,0,.039,.031,.48,oak)
    for(const z of [-.089,.089])basket.soft(sign*.341,.45,z,.026,.098,.026,end)
    basket.soft(sign*.341,.499,0,.027,.026,.204,end)
  }
  basket.soft(0,.224,0,.635,.218,.442,teal)
  basket.ball(-.117,.347,0,.395,.203,.419,milk)
  basket.ball(.13,.345,.067,.358,.155,.293,blue)
  // 窄端活动网车。脚轮轴沿 X，网底下留出叉架高度，推把向后伸。
  const cart=frame(g,folding[0]+1.148,folding[1]+.014)
  for(const side of [-1,1]){
    for(const z of [-.329,.329]){
      const x=side*.276
      cart.detail('tin',x,.125,z,.14,.049,.14,dark,half,half)
      cart.detail('tin',x,.125,z,.076,.056,.076,chrome,half,half)
      cart.detail('tin',x,.125,z,.031,.08,.031,lake,half,half)
      for(const offset of [-.034,.034])cart.soft(x+offset,.168,z,.012,.099,.04,steel)
      cart.detail('tin',x,.222,z,.092,.031,.092,dark)
    }
    for(const z of [-.414,.414])cart.soft(side*.342,.506,z,.03,.533,.03,steel)
    for(const [y,r,col] of [[.252,.035,steel],[.493,.012,chrome],[.749,.016,steel],[.789,.04,lake]]){
      cart.soft(0,y,.415*side,.708,r,r,col)
      cart.soft(.342*side,y,0,r,r,.838,col)
    }
    for(let i=-4;i<=4;i++)cart.box(i*.069,.517,side*.415,.01,.519,.01,chrome)
    for(let i=-5;i<=5;i++)cart.box(side*.342,.517,i*.07,.01,.519,.01,chrome)
    for(let i=1;i<=5;i++){
      const y=.256+i*.082
      if(i===3)continue
      cart.box(0,y,side*.416,.684,.01,.011,steel)
      cart.box(side*.343,y,0,.011,.01,.83,steel)
    }
    cart.soft(side*.26,.873,-.451,.027,.202,.027,steel,0,-.376)
  }
  cart.soft(0,.965,-.487,.554,.03,.03,steel)
  cart.soft(0,.965,-.487,.39,.051,.051,lake)
  cart.soft(0,.25,0,.68,.027,.823,steel)
  cart.soft(0,.386,0,.656,.245,.794,'f#6398af')
  // 松弛的衣物只堆到半筐以上，留出能看穿的金属网沿。
  cart.soft(.032,.53,.019,.574,.115,.699,milk,-.045)
  cart.ball(-.13,.594,-.159,.36,.201,.414,blue)
  cart.ball(.121,.599,.117,.39,.224,.474,'f#f3bb84')
  cart.ball(-.144,.578,.206,.326,.165,.336,milk)
  cart.ball(.155,.59,-.253,.302,.137,.259,teal)

  // 西窗矮凳沿 Z 摆放，局部 +Z 转向过道，留出两只空坐垫。
  const seat=frame(g,waiting[0],waiting[1],half)
  for(const s of [-1,1]){
    for(const z of [-.222,.222]){
      seat.soft(s*1.022,.221,z,.096,.332,.093,oak)
      seat.soft(s*1.022,.075,z,.098,.04,.096,lake)
    }
    seat.soft(0,.339,s*.222,2.069,.096,.052,end)
    seat.soft(s*1.022,.201,0,.066,.064,.46,oak)
  }
  seat.soft(0,.407,0,2.398,.068,.663,pale)
  for(let i=0;i<3;i++){
    const x=(i-1)*.773
    seat.soft(x,.498,0,.765,.114,.595,i===1?'l#83c6ca':'l#72b6c5')
    for(const sign of [-1,1]){
      seat.soft(x,.498,sign*.296,.746,.013,.011,teal)
      seat.soft(x+sign*.38,.498,0,.011,.013,.568,teal)
    }
    for(let j=-6;j<=6;j++)seat.box(x+j*.052,.556,.251,.031,.003,.007,milk)
  }
  // 翻开的杂志露出封面红边和中缝，插画是一只白鲸和橘色的落日。
  const mag=frame(seat,-.768,-.018,-.154)
  mag.soft(0,.56,0,.512,.01,.356,coral)
  for(const side of [-1,1]){
    const x=side*.122
    mag.soft(x,.57,0,.241,.014,.336,'#e4cca0')
    mag.soft(x,.579,0,.236,.006,.331,'#fff4d8')
    mag.soft(side*.015,.58,0,.019,.009,.33,'#ebd9b8')
  }
  mag.box(-.124,.583,0,.197,.003,.274,'#79bfcd')
  mag.ball(-.175,.585,-.085,.057,.004,.057,'#faac50')
  mag.ball(-.111,.586,.036,.122,.005,.066,'#fffae6')
  mag.ball(-.166,.586,.018,.061,.005,.023,'#fffae6',-.66)
  mag.ball(-.172,.586,.044,.055,.005,.02,'#fffae6',.39)
  mag.ball(-.077,.589,.035,.01,.003,.01,dark)
  mag.box(.123,.583,-.115,.167,.003,.026,lake)
  mag.box(.083,.583,-.057,.092,.003,.055,orange)
  for(let j=0;j<7;j++){
    const w=j%3===2?.133:.179
    mag.box(.034+w/2,.583,-.008+j*.021,w,.003,.005,'#688788')
  }

  // 西窗下两只空坐垫补齐：靠窗落地垫芯加 milk 滚边和提手，位置对齐西墙两窗（shop_handmade
  // 已把窗台小物错开到 z 2.10/5.80，窗正下方留给了坐垫）。
  const lace='f#fff6e2'
  for(const [cz,col] of [[1.82,'l#83c6ca'],[5.45,'l#72b6c5']]){
    const mat=frame(g,.42,cz,half)
    mat.soft(0,.105,0,.66,.1,.5,col)
    mat.soft(0,.175,0,.6,.075,.44,col)
    for(const q of [-1,1]){
      mat.soft(0,.213,q*.21,.6,.012,.014,lace)
      mat.soft(q*.29,.213,0,.014,.012,.438,lace)
    }
    mat.ball(0,.219,0,.1,.026,.1,lace)
    mat.soft(0,.128,.256,.09,.05,.02,'k#c58951')
  }
  // 靠窗小边桌：三腿圆面双层，桌上茶盏与插着花枝的小瓶，等位时放茶和号码牌。
  const side=frame(g,.52,2.36)
  for(const a of [0,2.094,4.189]){
    side.soft(.13*Math.sin(a),.28,.13*Math.cos(a),.036,.45,.036,oak)
    side.soft(.13*Math.sin(a),.058,.13*Math.cos(a),.052,.02,.052,lake)
  }
  side.soft(0,.42,0,.3,.03,.3,end)
  tin09(side,0,.5,0,.34,.026,oak)
  side.detail('ring',0,.487,0,.3,.012,.3,end)
  tin09(side,0,.175,0,.26,.016,end)
  cyl10(side,-.08,.562,.04,.075,.1,milk)
  cyl10(side,-.08,.617,.04,.06,.01,teal)
  cyl10(side,.08,.558,-.05,.05,.09,'g#e9f2ee')
  limb10(side,.08,.605,-.05,.11,.68,-.07,.007,'u#2e6b47')
  blossom10(side,.115,.695,-.075,.03,'#e86a7c')

  // 成排空洗衣篮：对齐 shop_plan.WASHERS 前排滚筒（z≈1.2 一排）的正前方，整个落在
  // 洗衣机带碰撞区（z≤1.774）内；第四格再叠两只套好的空篮。
  function basket27(x,z,yaw,col,lift=0){
    const f=frame(g,x,z,yaw),rim='p#9cc6cd',slot='m#2f3f4a'
    f.soft(0,.075+lift,0,.54,.04,.38,col)
    f.soft(0,.2+lift,.19,.56,.26,.02,col)
    f.soft(0,.2+lift,-.19,.56,.26,.02,col)
    f.soft(.27,.2+lift,0,.02,.26,.38,col)
    f.soft(-.27,.2+lift,0,.02,.26,.38,col)
    f.soft(0,.345+lift,0,.58,.03,.42,rim)
    for(const q of [-1,1]){
      f.box(.14,.24+lift,q*.1975,.09,.07,.008,slot)
      f.box(-.14,.24+lift,q*.1975,.09,.07,.008,slot)
      f.soft(0,.165+lift,q*.196,.5,.018,.008,rim)
    }
  }
  basket27(6.72,1.47,0,'p#65afbe')
  basket27(7.78,1.47,.06,'f#f2e8d4')
  basket27(8.84,1.47,-.05,'p#478fa4')
  basket27(9.9,1.47,.04,'p#478fa4')
  basket27(9.9,1.47,-.07,'p#65afbe',.21)
  // 顾客待取衣物包：摆在中排侧机空着的顶面（对照 WASHERS[6]=(10.85,4.89)，顶面 y 1.43）。
  const twine='k#c9a86f'
  function parcel27(x,z,yaw,col,lid){
    const f=frame(g,x,z,yaw),y=1.43
    f.soft(0,y+.08,0,.34,.16,.24,col)
    f.soft(.015,y+.205,.008,.26,.1,.19,lid)
    f.box(0,y+.252,0,.27,.008,.018,twine)
    f.box(0,y+.252,0,.018,.008,.2,twine)
    f.ball(.01,y+.258,.01,.03,.024,.03,twine)
    f.box(.2,y+.13,.05,.06,.09,.006,'k#dbc69f',0,-.2)
    limb10(f,.01,y+.256,.01,.2,y+.17,.05,.006,twine)
  }
  parcel27(11.14,4.55,.3,'f#ce4850','f#fff2dc')
  parcel27(11.3,4.89,-.15,'f#65afbe','f#f2e8d4')
  parcel27(11.12,5.23,.5,'f#34748d','f#fff4d4')
}
