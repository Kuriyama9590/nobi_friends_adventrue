// 商店街 · 同样的开间，各户分别制作暖帘、货架、器皿与货品。
const trades07=['#ad3d55','#175951','#993e50','#254965','#985321','#713f30','#175072','#a6382e','#2a6d77','#5d4550','#456232','#b35325']
function lettering07(signs){
  const names=['小椿花舍','青岚茶行','月兔堂','七宝杂货','麦穗巷','半刻咖啡','海鸥鲜铺','福满家','石磨小院','松子仓','田野集','红果篮']
  names.forEach((name,i)=>{signs[i+2][0]=name;signs[i+2][1]=trades07[i]})
  ;['小铁轨','拾光写真','白鲸洗衣','鹿角奶茶'].forEach((name,i)=>signs[i+16][0]=name)
  const board=document.createElement("canvas")
  board.width=board.height=2048
  const ctx=board.getContext('2d')
  ctx.drawImage(signBoard06(signs),0,0)
  const labels=['小花束','焙茶','冬团子','雪人偶','奶油包','手冲','今日鲜鱼','切片','嫩豆腐','煎豆','胡萝卜','苹果','冬日限定','本日推荐','手制','新品','北口','南口','游乐厅','观景窗','练习','兑换处','上楼','下楼','雪夜合奏','热饮','取货','合影','音乐厅','欢迎','电梯','留影']
  labels.forEach((label,i)=>{
    ctx.save();ctx.translate(i%4*512,Math.floor(i/4)*128+1024)
    ctx.fillStyle=i<16?'#ffe3b5':'#1e4549';ctx.fillRect(0,0,512,128)
    ctx.fillStyle=i<16?'#723528':'#ffeab2'
    ctx.font='bold 92px "KaiTi","Microsoft YaHei",sans-serif'
    ctx.textAlign='center';ctx.textBaseline='middle'
    ctx.fillText(label.split('').join(' '),256,68,442)
    ctx.strokeStyle='#c68941';ctx.lineWidth=4;ctx.strokeRect(8,8,496,112)
    ctx.restore()
  })
  for(const i of [1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19]){
    const [title,bg,fg]=signs[i]
    ctx.save();ctx.translate(i%4*512,Math.floor(i/4)*128)
    if(i===14){
      ctx.fillStyle='#172533';ctx.fillRect(0,0,512,128)
      ctx.fillStyle='#f2faf8'
      ctx.textAlign='left';ctx.textBaseline='middle'
      ctx.font='bold 63px "Microsoft YaHei",sans-serif'
      for(let j=0;j<5;j++)ctx.fillText(title[j],117+74*j,48)
      ctx.font='bold 17px Arial,sans-serif'
      ctx.fillStyle='#9fddd9'
      Array.from('SNOWLIGHT  ARCADE').forEach((c,j)=>ctx.fillText(c,124+j*21.4,101))
      for(let j=0;j<5;j++){
        const h=[32,65,90,51,25][j]
        ctx.fillStyle=j<3?'#88f6db':'#ffba84'
        ctx.beginPath();ctx.roundRect(13+j*17,64-h*.5,12,h,6);ctx.fill()
      }
      ctx.restore()
      continue
    }
    const grad=ctx.createLinearGradient(0,0,0,128)
    grad.addColorStop(0,bg);grad.addColorStop(1,'#28161e')
    ctx.fillStyle=grad;ctx.fillRect(0,0,512,128)
    ctx.globalAlpha=.63;ctx.fillStyle=bg;ctx.fillRect(0,0,512,128)
    ctx.globalAlpha=1;ctx.lineWidth=2;ctx.strokeStyle='#f4c278'
    ctx.beginPath();ctx.roundRect(7,7,498,114,12);ctx.stroke()
    ctx.fillStyle=fg;ctx.textAlign='center';ctx.textBaseline='middle'
    ctx.font='bold 85px "KaiTi","Microsoft YaHei",sans-serif'
    ctx.fillText(title.split('').join(' '),256,66,383)
    for(const x of [46,466]){
      ctx.save();ctx.translate(x,64);ctx.fillStyle='#ffda89'
      for(let j=0;j<6;j++){
        ctx.rotate(Math.PI/3);ctx.beginPath();ctx.ellipse(0,14,4,9,0,0,Math.PI*2);ctx.fill()
        ctx.fillRect(-1,0,2,15)
      }
      ctx.restore()
    }
    ctx.restore()
  }
  return board
}
function bunch07(f,x,y,z,n){
  f.detail('planter',x,y+.19,z,.584,.391,.582,'g#7f4736')
  leafSpray(f,x,y+.383,z,.48,n,9)
  for(let i=0;i<4;i++){
    const u=x+Math.cos(i*1.7)*.205,h=y+.595+.108*Math.sin(i*2+n),v=z+.154*Math.sin(i*1.7)
    stem(f,x,y+.27,z,u,h,v,.022,'#366145')
    winterFlower(f,u,h,v,.38,.3*Math.cos(i),.82+i*.144,(n+i)%5)
  }
}
function swag07(f,x,y,z,w,drop,seed){
  for(let j=0;j<=16;j++){
    const u=x+w*(j/16-.5),v=y-drop*Math.sin(j*Math.PI/16)
    f.ball(u,v,z,w*.099,.185+.05*Math.cos(j*4),.19,j%2?'u#26583e':'u#1a4a3d')
    if(j%2===0)f.ball(u,v-.075,z+.08,.102,.115,.1,j%4?'+ffd286':ruby07)
    if(j%4===2)leafSpray(f,u,v,z+.04,.18,j+seed,5)
  }
}
function stall07(f,i){
  const {box:b,ball:o,soft:s}=f,c=trades07[i],cream='#ffe4ad'
  const old=[1,2,6,8,9].includes(i),bakery=i===4||i===5,fresh=i>9||!i
  const wood=old?'w#542c25':bakery?'w#64392b':fresh?'w#a25930':'w#633430'
  const counter=[.78,.95,.98,.74,.86,.97,.82,.86,.84,.91,.77,.82][i]
  backLane10(f,i,wood)
  b(0,2.2,-5.53,6.98,4.423,4.94,wood)
  b(0,.128,-1.594,6.98,.26,3.19,oak07)
  b(0,3.96,-3.922,6.989,1.036,8.25,wood)
  b(0,4.579,-3.922,6.993,.192,8.36,frost)
  b(0,2.079,-2.92,6.498,3.74,.191,i%3===1?'#653e30':'#9c6246')
  for(let j=-3;j<=3;j++){
    b(j*.851,2.13,-2.792,.812,1.974,.159,old?'+ffcb81':'+ffdf9e')
    b(j*.851,2.318,-2.69,.833,.052,.044,wood)
    if(old)b(j*.851,2.45,-2.68,.033,1.467,.06,wood)
  }
  for(const q of [-1,1]){
    b(q*3.381,1.86,-1.499,.194,3.72,3.229,wood)
    b(q*3.37,2.177,.041,.234,4.38,.213,wood)
    for(let h of [.17,.58,2.87])b(q*3.37,h,.064,.3,.081,.255,brass07)
    // 左侧高货柜移到门后视线之外（仅保留右侧 q>0 高柜），门内改由 marketCounter10 做通透门厅。
    if(q>0){
      const x=q*2.47
      b(x,1.597,-1.804,1.38,2.63,.111,wood)
      for(let j=0;j<3;j++){
        const y=.919+j*.558
        b(x,y,-1.571,1.51,.089,.569,oak07)
        for(let k=0;k<4;k++){
          const u=x-.506+k*.337
          const col=palette07[(i+j+(k>>1))%5]
          if(fresh){
            o(u,y+.201,-1.466,.31,.284,.298,j%2?'#cc4522':'#ecaa22')
            o(u+.036,y+.351,-1.464,.134,.07,.147,'#435b24')
          }else if(i===4){
            o(u,y+.169,-1.49,.296,.235,.36,'#cf752e')
          }else{
            disk07(f,u,y+.22,-1.49,.247,.339,col,0)
            disk07(f,u,y+.408,-1.49,.245,.047,brass07,0)
            b(u,y+.24,-1.357,.162,.104,.018,cream)
          }
        }
      }
    }
    if(q<0){
      // 左侧旧吊灯原悬在门正前方，改挂到门洞中线上方、底沿高于门楣，照亮入口又不挡视线。
      if(old||i===0){
        lantern06(f,-2.295,2.86,.10,.70,i!==8&&i!==0)
      }else{
        b(-2.295,3.20,.10,.03,.43,.03,navy07)
        tin09(f,-2.295,2.95,.10,.40,.07,navy07)
        o(-2.295,2.80,.10,.34,.23,.34,'+ffdf96')
      }
    }else if(old||i===0){
      lantern06(f,q*2.73,2.23,.486,1.28,i!==8&&i!==0)
      b(q*2.73,2.908,.486,.046,.621,.045,navy07)
    }else{
      for(let k=0;k<2;k++){
        const u=q*(1.43+k*.689)
        b(u,2.971,-.273,.034,.785,.034,navy07)
        disk07(f,u,2.608,-.273,.474,.18,c,0)
        o(u,2.498,-.273,.294,.291,.294,'+ffdf96')
      }
    }
  }
  if(old){
    b(0,3.36,.42,6.71,.14,1.54,navy07,0,.17)
    for(let k=0;k<22;k++)b((k-10.5)*.299,3.46,.44,.075,.073,1.54,'m#495861',0,.17)
    for(let j=-3;j<=3;j++){
      const u=j*.824,y=2.816-.052*Math.sin(i+j*2)
      s(u,y,.968,.799,.777,.065,'f'+c,0,-.088)
      b(u,y-.3,1.042,.738,.021,.016,cream)
      star07(f,u,y+.013,1.041,.171,cream)
    }
  }else{
    for(let k=0;k<14;k++){
      const u=(k-6.5)*.464,tint=k%2?c:cream
      b(u,3.334,.555,.467,.081,1.482,'f'+tint,0,.281)
      s(u,2.994,1.243,.464,.306,.078,'f'+tint)
      o(u,2.856,1.241,.465,.243,.074,'f'+tint)
    }
    swag07(f,0,3.639,.214,6.23,.31,i)
  }
  board06(f,i+2,0,3.991,.257,old?3.54:3.26,.807)
  b(0,3.468,-1.13,5.36,.059,.215,'+ffefbb')
  // 靠左留出入店通道。柜台、货品和玻璃罩一起缩进。
  marketCounter10(f,i,counter,wood)
  const display={}
  for(const key of ['box','soft','ball','detail']){
    display[key]=(...v)=>{
      const k=key==='detail'?1:0
      v[k]=v[k]*.704+.89
      v[k+3]*=.704
      f[key](...v)
    }
  }
  wares07(display,i,counter,wood,old,cream,fresh)
}
function wares07(f,i,counter,wood,old,cream,fresh){
  const {box:b,soft:s,ball:o}=f
  s(0,counter*.5,.086,5.9,counter,.939,wood)
  for(let j=0;j<19;j++)b((j-9)*.307,counter*.49,.581,.024,counter*.854,.046,oak07)
  for(const h of [.135,counter-.155])b(0,h,.624,5.919,.069,.096,oak07)
  s(0,counter,.103,6.045,.119,1.032,old?oak07:cream)
  const table=counter+.063
  if(i===7||i===6||i===2){
    for(const x of [-2.926,0,2.926])b(x,table+.353,.597,.05,.713,.048,navy07)
    b(0,table+.722,.139,5.943,.066,.999,navy07)
    b(0,table+.685,.571,5.813,.022,.029,'+fff2cf')
  }
  for(let j=0;j<5;j++){
    const u=(j-2)*1.146,y=table+.16*(j%2)*(fresh||i===3?1:0)
    s(u,(table+y)/2+.035,.082,1.092,.069+y-table,.895,i===6?'#ace0ea':old?'p#ad3a28':'w#bd773c')
    if(fresh||i===4||i===9)for(const q of [-1,1]){
      b(u+.523*q,y+.129,.083,.049,.19,.94,oak07)
      b(u,y+.125,.083+.441*q,1.063,.149,.036,oak07)
    }
    goods07(f,i,j,u,y+.077)
    if(j%2===0){
      const id=j===2?i:12+((i+(j?1:0))%4)
      b(u,table-.112,.693,.695,.244,.039,wood)
      b(u,table-.112,.721,.664,.216,.019,'@'+(64+id)+'#ffffff')
    }
  }
  if(i===0)for(const u of [2.65])bunch07(f,u,.028,.562,i)
  if(i===1||i===5){
    const x=-1.11
    b(x,1.066,-1.215,1.306,1.601,.707,wood)
    s(x,2.046,-1.206,.955,.67,.63,brass07)
    disk07(f,x,2.087,-.882,.424,.071,ivory07)
    rod07(f,x,2.079,-.833,x+.097,2.171,-.833,.032,navy07)
  }
  if([3,7,9].includes(i))for(let n=0;n<7;n++){
    const x=(n-3)*.423,h=2.629-.143*Math.cos(n*3)
    b(x,(3.4+h)/2,-.48,.023,3.4-h,.034,brass07)
    if(i===3)lantern06(f,x,h-.18,-.48,.62,n%2)
    else for(let k=0;k<3;k++)o(x,h-.126*k,-.48,.174,.241,.164,i===7?'#a53a27':'#eb802a')
  }
}
function goods07(f,i,j,x,y){
  const {box:b,soft:s,ball:o}=f
  const c=palette07[j],cup=(u,h,v,r,k,t)=>disk07(f,u,h,v,r,k,t,0)
  if(!i){
    bunch07(f,x,y,.133,j)
    return
  }
  if(i===1){
    for(const q of [-1,1]){
      const u=x+q*.234
      cup(u,y+.282,.24,.428,.553,j%2?navy07:'g#548549')
      cup(u,y+.57,.24,.44,.071,brass07)
      b(u,y+.319,.46,.189,.273,.021,ivory07)
      b(u,y+.319,.473,.071,.188,.015,c)
    }
    cup(x,y+.743,.24,.377,.323,'g#853c31')
    cup(x,y+.933,.24,.383,.059,brass07)
    return
  }
  if(i===3){
    mascot07(f,x,y,.125,.97,c)
    for(const sign of [-1,1]){
      s(x+sign*.342,y+.122,.237,.252,.242,.26,palette07[(j+1)%5])
      b(x+sign*.342,y+.123,.234,.067,.255,.28,ivory07)
    }
    return
  }
  if(i===5){
    f.detail('cup',x,y+.235,.191,.56,.487,.564,'g'+c)
    cup(x,y+.475,.191,.516,.024,'#713622')
    for(let a=0;a<3;a++)o(x+(a-1)*.089,y+.496,.191,.132,.026,.215,ivory07,(a-1)*.47)
    for(let a=0;a<9;a++){
      const t=Math.PI*a/8
      o(x+.247+.151*Math.sin(t),y+.263+.164*Math.cos(t),.191,.071,.115,.073,ivory07)
    }
    s(x,y+.34,-.192,.449,.594,.181,'f#c6945c')
    return
  }
  if(i===9){
    cup(x,y+.214,.07,.796,.422,'k#b18753')
    for(const h of [.036,.416])cup(x,y+h,.07,.833,.048,'w#613c32')
    for(let n=0;n<17;n++){
      const a=n*2.4,r=.073*Math.sqrt(n)
      o(x+r*Math.sin(a),y+.582-r*.45,.07+r*Math.cos(a),.153,.142,.19,['#dfaf62','#9b4223','#edcd89','#5c3d35','#e57732'][j],a)
    }
    return
  }
  for(let k=0;k<6;k++){
    const u=x+(k%3-1)*.319,v=.311-.38*Math.floor(k/3)
    if(i===2){
      const h=y+.149
      o(u,h,v,.303,.287,.294,['#d89098',ivory07,'#77a75d','#daa047','#e6b5aa'][j])
      o(u,h+.149,v,.123,.043,.112,j%2?'#902f37':ivory07)
      if(j===1)o(u,h+.196,v,.09,.104,.101,ruby07)
    }else if(i===4){
      const h=y+.154
      if((k+j)%3===0){
        s(u,y+.128,v,.298,.255,.317,'#b96029')
        for(let m=-1;m<2;m++)o(u,y+.249,v+.1*m,.292,.103,.131,'#ed9f48')
        s(u,y+.128,v+.159,.256,.211,.012,'#ffdb92')
      }else if((k+j)%3===1){
        cup(u,y+.09,v,.296,.178,'#d88738')
        for(let t=0;t<16;t++){
          const a=.621*t,r=.008+.007*t
          o(u+r*Math.cos(a),y+.183,v+r*Math.sin(a),.026,.026,.049,'#8e4827',-a)
        }
      }else{
        o(u,h-.023,v,.288,.256,.374,j%2?'#c26726':'#e99843')
        for(let l=-1;l<=1;l++)o(u,h+.089,v+l*.091,.168,.054,.038,'#ffcd78',.34)
      }
    }else if(i===6){
      const h=y+.109
      o(u,h,v,.143,.165,.358,'m#4396ae',.21)
      o(u+.031,h+.007,v+.12,.13,.145,.125,'m#bcdbe7')
      o(u+.044,h+.036,v+.173,.047,.043,.038,navy07)
      for(const q of [-1,1])o(u-.03+.042*q,h,v-.162,.061,.048,.154,'#235167',-.57*q)
      for(const q of [-1,1])o(u+q*.112,h-.026,v,.071,.093,.119,'#d5f6ff')
    }else if(i===7){
      s(u,y+.051,v,.305,.069,.361,ivory07)
      for(let n=0;n<3;n++){
        const z=v+n*.076-.086,h=y+.108+n*.013
        o(u,h,z,.274,.099,.132,'#dd5a51')
        o(u,h+.028,z+.036,.207,.055,.056,'#ffb29a')
      }
    }else if(i===8){
      s(u,y+.029,v,.31,.054,.36,'#3f875d')
      s(u,y+.152,v,.272,.223,.284,ivory07)
      if(j%2)o(u,y+.275,v,.147,.052,.112,'#65a042')
    }else if(i===10){
      const col=['#4c933b','#f5811a','#c3d370','#724971',ivory07][j]
      o(u,y+.19,v,.29,.341,.361,col,0,.5)
      leafSpray(f,u,y+.307,v,.173,j+k,5)
      if(j===1||j===4)o(u,y+.117,v+.131,.19,.138,.381,col)
    }else{
      const col=['#cc2c2b','#ff9c21','#86ad4a','#984351','#ee6631'][j]
      for(let n=0;n<(k===1||k===4?2:1);n++){
        const h=y+.161+.224*n
        o(u,h,v,.325,.296,.309,col)
        o(u+.055,h+.154,v,.14,.052,.089,'#375529',-.32)
        b(u,h+.147,v,.026,.1,.031,oak07)
      }
    }
  }
}
function cycle07(f,x,z,c){
  for(const q of [-1,1]){
    const u=x+q*.64
    for(let i=0;i<20;i++){
      const a=i*Math.PI/10,h=a+Math.PI/10
      rod07(f,u+.37*Math.cos(a),.46+.37*Math.sin(a),z,u+.37*Math.cos(h),.46+.37*Math.sin(h),z,.056,navy07)
      if(i%2===0)rod07(f,u,.46,z,u+.37*Math.cos(a),.46+.37*Math.sin(a),z,.012,'#adac9e')
    }
    rod07(f,u,.46,z,x+q*.46,1.14,z,.053,c)
    rod07(f,u,.46,z,x-.035,.48,z,.047,c)
    rod07(f,x-.036,.48,z,x+q*.46,1.02,z,.057,c)
  }
  f.soft(x-.476,1.139,z,.337,.089,.166,oak07)
  f.box(x+.47,1.16,z,.107,.07,.533,navy07)
  f.detail('planter',x+.73,1.015,z,.414,.282,.463,'k#bc8357')
}
// 玩具工房两组橱窗各用一套轮轴，木轨顶面与轮缘相切。
function window07(f,i){
  if(i!==2)return false
  const {box:b,soft:s,ball:o}=f
  for(const q of [-1,1]){
    b(3.97*q,.812,.534,5.28,.068,.464,navy07)
    b(3.97*q,.834,.763,5.32,.051,.047,brass07)
    for(let j=0;j<3;j++){
      const x=q*(2.285+1.662*j),c=[ruby07,'#236a63','#c48c37'][j]
      s(x,1.218,.489,1.602,.176,.501,'w#602b1b')
      for(const sign of [-1,1]){
        const u=x+sign*.46
        for(const [d,z,col] of [[.437,.598,navy07],[.36,.656,brass07],[.281,.703,ruby07],[.079,.738,ivory07]])disk07(f,u,1.065,z,d,.061,col)
        for(let a=0;a<4;a++)rod07(f,u-.152*Math.cos(a*.785),1.065-.152*Math.sin(a*.785),.735,u+.152*Math.cos(a*.785),1.065+.152*Math.sin(a*.785),.735,.023,brass07)
      }
      if(!j){
        b(x,1.04,.775,.986,.054,.032,'m#ccc4b3')
        s(x-.27*q,1.512,.463,.926,.474,.507,c)
        for(let n=0;n<3;n++)b(x-q*(.165+.222*n),1.53,.723,.047,.383,.051,brass07)
        s(x+q*.428,1.688,.474,.682,.887,.538,'#196960')
        b(x+q*.428,1.854,.756,.47,.371,.072,'+ffdf8d')
        b(x+q*.428,1.855,.796,.041,.371,.034,oak07)
        s(x+q*.428,2.155,.498,.866,.105,.704,c)
        for(const [h,d,w] of [[1.864,.221,.337],[2.034,.318,.086]])disk07(f,x-q*.46,h,.48,d,w,navy07,0)
        o(x-q*.71,1.514,.475,.195,.264,.278,'+ffdf94')
      }else{
        s(x,1.394,.493,1.498,.31,.512,c)
        for(const p of [-1,1]){
          const u=x+p*.343
          if((q===1&&p===1)||(j===2&&p<0))mascot07(f,u,1.539,.526,.86,palette07[j-1])
          else{
            const h=p>0?.523:.636
            b(u,1.55+h/2,.494,.571,h,.448,p>0?ruby07:'#356584')
            b(u,1.55+h/2,.494,.079,h+.028,.466,ivory07)
            b(u,1.55+h/2,.497,.579,.065,.464,ivory07)
            for(const v of [-1,1])o(u+.084*v,1.58+h,.494,.206,.099,.115,brass07)
          }
        }
      }
    }
  }
  return true
}
function laneways07(g){
  festival07(g)
  // 邻居的装饰只占院内，门心、步道和北巷原宽保留。
  let n=0
  for(const [x,z,a] of [[-3,-32,Math.PI],[23,-32,Math.PI],[-13,39.6,Math.PI],[25,39.6,Math.PI],[-16,14,0],[36,14,0]]){
    const f=frame(g,x,z,a),{soft:s,box:b,ball:o}=f
    const side=n%2?1:-1,c=palette07[n%5],curtain=['#ae5240','#366563','#9a6255','#824659','#b56c36','#4c7082'][n]
    for(const q of [-1,1]){
      const u=q*6.2
      for(let j=0;j<6;j++){
        const v=u+(j<3?1:-1)*(1.69-j%3*.148)
        s(v,1.708,.193,.186,1.353,.092,'f'+curtain,0,.056*Math.sin(j))
        b(v,1.373,.256,.17,.067,.043,brass07)
      }
      s(u,.795,.384,3.88,.342,.578,'w#8e5032')
      s(u,.971,.384,3.98,.076,.598,oak07)
      for(let j=0;j<9;j++){
        const X=u+1.684-.42*j
        leafSpray(f,X,.981,.451,.312,j+n,6)
        if(j%2===1)winterFlower(f,X,1.101,.524,.307,.23,.88,(n+j)%5)
      }
      b(u,2.433,.346,4.23,.13,.834,navy07,0,.177)
      b(u,2.545,.35,4.26,.099,.86,frost,0,.177)
      b(q*1.428,1.516,.832,.162,2.785,.163,oak07)
      lantern06(f,q*1.162,2.163,1.141,.688,n%3===0)
      for(let j=0;j<6;j++){
        const X=q*(3.437+j*.916),r=.71+.321*Math.sin(n+j*4.62)
        o(X,r*.32,5.829,1.533,r,1.19,'u#285048')
        o(X,r*.682,5.829,1.413,r*.434,1.088,frost)
        if(j%3===2)for(let k=0;k<4;k++)o(X+.131*k,r*.54+.093*Math.cos(k*2),6.37,.116,.116,.097,ruby07)
      }
    }
    s(0,2.973,.617,3.563,.185,1.687,navy07,0,.124)
    s(0,3.087,.628,3.593,.113,1.692,frost,0,.124)
    swag07(f,0,2.955,1.5,3.31,.231,n)
    if(n%2)cycle07(f,3.29,2.348,c)
    else mascot07(f,-2.61,.087,3.76,1.624,c)
    snowCedar(f,side*7.81,3.485,4.44+.64*Math.sin(n*2))
    bunch07(f,-side*2.17,.073,1.046,n)
    if(n%3===0)bunch07(f,-side*2.886,.073,1.189,n+2)
    n++
  }
  for(let i=2;i<6;i++){
    const [,x,z,w]=buildings06[i],f=frame(g,x,z,Math.PI),{box:b,soft:s,ball:o}=f
    for(const q of [-1,1]){
      const u=(w*.25+.46)*q
      swag07(f,u,2.674,.416,w*.5-1.987,.32,i)
      for(let j=0;j<3;j++){
        const X=u+(j-1)*(i===5?.89:1.294)
        if(i===3&&q>0){
          const h=1.528+.139*Math.cos(j*3)
          for(const v of [-1,1])rod07(f,X,2.367,.421,X+v*.42,h+.519,.411,.013,navy07)
          b(X,h,.432,1.077,1.113,.112,oak07)
          b(X,h,.499,.931,.991,.047,'#ffefd5')
          b(X,h+.055,.533,.841,.723,.018,['#617b93','#a77876','#64837c'][j])
          for(let k=0;k<3;k++)o(X-.243+.217*k,h-.21,.565,.497,.236,.031,frost)
          star07(f,X+.12,h+.152,.575,.177,ivory07)
        }else if(i===4){
          const x=(2.146+1.249*j)*q
          b(x,1.96,.512,.927,.173,.071,navy07)
          b(x-.196,1.969,.557,.316,.106,.036,'+65efce')
          for(let t=0;t<3;t++)o(x+.146+t*.112,1.963,.555,.06,.067,.042,'+ffb665')
          for(let t=0;t<5;t++)o(x+.217*Math.sin(t*3),1.344+.057*Math.sin(t*4),.636,.198,.175,.052,palette07[t])
        }else if(i===5&&q<0){
          b(X,.81,.436,.897,.073,.552,oak07)
          f.detail('cup',X,1.242,.409,.538,.81,.524,'g#cf8555')
          disk07(f,X,1.636,.421,.566,.091,ivory07,0)
          for(let k=0;k<6;k++)o(X+.164*Math.sin(k*3),1.013+.172*Math.cos(k*2),.634,.081,.088,.068,'#462634')
          b(X,1.898,.421,.068,.524,.056,palette07[j],0,.117)
          for(let k=0;k<5;k++)o(X+.175*Math.sin(k*1.257),1.682,.409+.133*Math.cos(k*1.257),.231,.156,.199,ivory07)
          o(X-.113,1.781,.485,.161,.151,.148,ruby07)
        }
      }
    }
    for(let j=-2;j<=2;j++){
      const u=j*.395
      b(u,2.45,.436,.366,.56,.04,'f'+buildings06[i][5],0,-.102)
      star07(f,u,2.38,.46,.11,ivory07)
    }
  }
  const shop=frame(g,-51,35,Math.PI)
  for(const q of [-1,1]){
    swag07(shop,q*3.461,2.674,.386,3.88,.246,q)
    for(let i=0;i<2;i++){
      const x=q*(2.56+i*1.35)
      shop.soft(x,.667,-.588,1.299,.88,.674,'#bdac93')
      shop.box(x,1.114,-.588,1.331,.079,.708,ivory07)
      for(let j=0;j<5;j++){
        const u=x+(j-2)*.245
        if(q<0){
          disk07(shop,u,1.339,-.386,.219,.39,palette07[(i+j)%5],0)
          disk07(shop,u,1.545,-.386,.198,.042,ivory07,0)
          shop.box(u,1.348,-.274,.129,.069,.022,ivory07)
        }else{
          shop.ball(u,1.272,-.424,.254,.267,.23,ivory07)
          shop.box(u,1.215,-.322,.145,.139,.038,navy07)
        }
      }
    }
  }
  // 灯笼广场的两组侧墙原为裸背板。加木格橱窗、矮花槽和檐灯，不进入十字通道。
  for(const side of [-1,1])for(const q of [-1,1]){
    const f=frame(g,-49+side*9,-9+q*5,q===1?Math.PI:0)
    f.box(0,2.16,.048,6.53,2.361,.169,'#673527')
    f.box(0,2.181,.158,5.861,2.009,.092,'+ffc780')
    for(let i=-8;i<=8;i++)f.box(i*.361,2.172,.229,.052,2.23,.083,oak07)
    for(let i=-1;i<=1;i++){
      f.box(0,2.18+i*.904,.263,6.17,.064,.123,oak07)
      lantern06(f,i*2.385,2.872,.688,1.039,i!==0)
    }
    f.box(0,3.593,.447,6.99,.147,1.27,navy07,0,.171)
    f.box(0,3.704,.451,7.023,.116,1.273,frost,0,.171)
    f.box(0,.492,.437,6.41,.799,.54,oak07)
    for(let i=-7;i<=7;i++){
      leafSpray(f,i*.414,.922,.434,.476,i,7)
      if(i%2)winterFlower(f,i*.414,1.105,.505,.541,.25,.81,i+7)
    }
  }
}

// 屋架高处留出招牌，花环与垂饰下沿均高于 3.3 米。
function festival07(g){
  for(const z of [-28,-21,-14,-4,3,10]){
    const f=frame(g,-49,z)
    for(const side of [-1,1]){
      for(let n=0;n<=12;n++){
        const u=side*(.11+n*.376),y=4.486+.096*Math.cos(n)
        f.ball(u,y,.018,.585,.27,.352,n%2?'u#295444':'u#174135')
        if(n%3===0)f.ball(u,y-.081,.113,.206,.217,.216,ruby07)
        else if(n%3===1)f.ball(u,y-.116,.11,.13,.132,.148,'+ffdd84')
      }
      for(const x of [1.92,3.641]){
        const h=x>3?5.008:5.554
        f.box(x*side,(h+6.43)/2,0,.026,6.43-h,.034,brass07)
        star07(f,x*side,h,.05,x>3?.33:.532,'+ffe099')
      }
    }
    for(let n=0;n<24;n++){
      const a=n*Math.PI/12,x=.817*Math.cos(a),y=5.631+.817*Math.sin(a)
      f.ball(x,y,0,.326,.318,.336,n%2?'u#325e40':'u#1b513c')
      f.ball(x,y,.136,.139,.148,.143,n%2?ruby07:'+ffdc69')
      if(n%2===0)leafSpray(f,x,y,.093,.235,n,6)
    }
    star07(f,0,5.629,0,.475,'+ffdb72')
    for(let q of [-1,1])f.ball(q*.206,4.886,.19,.448,.31,.21,ruby07)
    f.ball(0,4.87,.289,.234,.228,.174,brass07)
    f.box(0,6.92,0,.066,.958,.066,navy07)
  }
  for(const q of [-1,1]){
    const x=-49+q*2.947
    for(let j=0;j<52;j++){
      const z=-34.5+j
      if(Math.abs(z+9)<3)continue
      g.box(x,.021,z,.17,.005,.997,'#96634d')
      g.box(x+q*.16,.021,z,.055,.005,.997,'#e0bb88')
      g.box(x,.025,z,.17,.006,.17,j%2?'#2b6359':'#efca88',Math.PI/4)
    }
  }
}
