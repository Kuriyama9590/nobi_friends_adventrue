// 北口夜市。门面局部 +Z 向客人，坐标和尺寸均为米，随街景离线合批。
const northPaths09=[
  [-29.37,-45.84,53,-42.92],[-14.67,-57.24,-10.91,-45],[13.24,-57.24,16.76,-45],
  [36.5,-57.24,40.5,-45],[3.71,-49.88,13.5,-45],[-15,-57.24,53,-55.4],
  [36.7,-67.96,40.3,-56],[28,-68.13,52,-66.83]]
const booths09=[-19.35,-16.65,-9.2,-6.55,5,8.2,11.4,26.5,29.2,31.9,34.6]
const titles09=['阿炭串烧','丸吉烧','栗栗薯','金鲷屋','暖冬煮','千里拉面','福记锅贴','小春团子','莓好大福','林檎糖','柚子婆婆',
  '栗香记','灯下大排档','糖燕子','松风茶屋','千羽纸铺','琉璃花房','雪灯夜市','北口通','雪灯线','北口公寓','月见酒店','小熊乐团','围炉小坐','去琴键广场','往高架桥','冬季限定','街角花市','街坊电车','慢 火 煮','年末市集','末班车']
const hues09=['#ac3c29','#274461','#8a3b53','#cf6731','#2d625e','#aa3021','#433455','#397564','#be5063','#ba302c','#b35b16',
 '#883d22','#294457','#af3c38','#296052','#873958','#30756d','#af352c','#274356','#22655f','#76434f','#244b64','#a53633']
const bean09='w#69382c',wood09='w#b67340',gold09='m#e6ae52',glaze09='g#ffe6ba',coal09='#31273a'
const label09=i=>'@'+(96+i)+'#ffffff'
function northInk09(){
  const canvas=document.createElement('canvas'),c=canvas.getContext('2d')
  canvas.width=2048;canvas.height=1280
  titles09.forEach((title,i)=>{
    c.save();c.translate(i%4*512,Math.floor(i/4)*160)
    c.fillStyle=hues09[i]||'#64402c';c.fillRect(0,0,512,160)
    c.strokeStyle='#ffc374';c.lineWidth=3;c.strokeRect(8,8,496,144)
    for(const x of [33,479]){
      c.fillStyle='#ffcc78'
      for(let j=0;j<5;j++){
        const a=j*Math.PI*.4
        c.beginPath();c.arc(x+10*Math.cos(a),80+10*Math.sin(a),7,0,6.29);c.fill()
      }
      c.fillRect(x-1,21,2,32);c.fillRect(x-1,107,2,32)
    }
    c.textAlign='center';c.textBaseline='middle';c.font='bold 106px KaiTi, "Microsoft YaHei",sans-serif'
    c.fillStyle='#ffefc4';c.fillText(title,256,85,387)
    c.restore()
  })
  return canvas
}
// 连杆以 Y 为长轴，绕 X 后绕 Y；让灯索、伞骨和鼓槌的两端真正落到锚点。
function rod09(g,[x,y,z],[X,Y,Z],r,c){
  const a=X-x,b=Y-y,d=Z-z,h=Math.hypot(a,d)
  g.box((x+X)/2,(y+Y)/2,(z+Z)/2,r,Math.hypot(b,h),r,c,Math.atan2(a,d),Math.atan2(h,b))
}
function tin09(g,x,y,z,w,h,c,p=0){g.detail('tin',x,y,z,w,h,w,c,0,p)}
function lantern09(g,x,y,z,r,c='+ff5627'){
  g.ball(x,y,z,r,r*1.34,r,c)
  for(const j of [-1,1]){
    tin09(g,x,y+j*r*.61,z,r*.57,r*.14,coal09)
    tin09(g,x,y+j*r*.526,z,r*.665,r*.048,gold09)
  }
  g.box(x,y-r*.84,z,r*.067,r*.35,r*.067,gold09)
}
function garland09(g,x,X,y,z,n,sag){
  let p=[x,y,z]
  for(let i=1;i<=n;i++){
    const t=i/n,q=[x+(X-x)*t,y-sag*4*t*(1-t),z]
    rod09(g,p,q,.024,iron);p=q
    if(i===n)continue
    if(i%4===2)lantern09(g,q[0],q[1]-.245,z,.344,i%8===2?'+ff5325':'+ffbc60')
    else g.ball(q[0],q[1]-.062,z,.096,.132,.096,i%3?'+ffdc8a':'+88e3df')
  }
}
function plaza09(g){
  const f=frame(g,-58.7,-37.15,Math.PI),{ball:o,soft:s,box:b}=f
  const fur='f#ca7944',cream='f#ffe1ae',red='f#bc2929',ink='g#341f2c'
  for(const [x,w] of [[-58.7,4.6],[-39.4,4.04]]){
    const a=frame(g,x,-37.15,Math.PI)
    a.soft(0,.17,0,w,.31,2.16,bean09)
    a.soft(0,.347,0,w-.12,.111,2.07,'+ffb453')
    a.soft(0,.462,0,w-.14,.19,2.12,'p#b83b2d')
    for(let j=-4;j<=4;j++)a.ball(j*.42,.22,1.082,.082,.082,.041,gold09)
    for(const sign of [-1,1]){
      a.box(sign*(w*.5-.22),1.21,0,.08,1.58,.08,gold09)
      lantern09(a,sign*(w*.5-.22),2,0,.46,'+ffad4a')
    }
  }
  o(0,1.82,-.18,2.74,2.72,1.69,fur)
  o(0,3.9,0,3.41,2.75,2.06,fur)
  for(const j of [-1,1]){
    o(j*1.26,4.96,-.06,1.04,1.03,.63,fur)
    o(j*1.29,4.98,.164,.682,.672,.265,'f#f49d76')
    o(j*.693,4,.927,.222,.292,.168,ink)
    o(j*.693-.032,4.058,1.009,.063,.064,.036,'+fff7cf')
    o(j*1.049,3.69,.812,.437,.212,.073,'f#f48464',j*.52)
    o(j*.96,.963,.42,1.04,.916,1.03,fur)
    o(j*.96,.948,.831,.719,.643,.294,cream)
    o(j*.96,.89,.968,.287,.232,.053,red)
    for(let k=-1;k<=1;k++)o(j*.96+.127*k,1.056-.043*k*k,.969,.084,.1,.042,red)
    o(j*1.17,1.994,.483,.809,1.02,.887,fur)
    rod09(f,[j*1.48,1.94,.95],[j*.87,2.54,1.257],.084,wood09)
    o(j*.87,2.54,1.257,.225,.225,.225,gold09)
  }
  o(0,3.54,.952,1.254,.864,.356,cream)
  o(0,3.711,1.119,.337,.19,.12,ink)
  b(0,3.57,1.138,.044,.193,.034,ink)
  for(const j of [-1,1])rod09(f,[0,3.49,1.134],[.141*j,3.43,1.129],.044,ink)
  o(0,2.79,-.08,2.82,.602,1.88,red)
  for(let j=-4;j<=4;j++)s(j*.253,2.79,.865-.027*j*j,.088,.302,.067,'f#ffd788',j*.136)
  s(-.73,2.25,-.915,.52,1.37,.14,red)
  for(let j=0;j<6;j++)b(-.935+j*.082,1.503,-.901,.041,.22,.051,cream)
  // 牛皮鼓面、铆钉和梅花印。
  tin09(f,0,1.712,.727,1.73,.758,'p#a42b28',Math.PI/2)
  tin09(f,0,1.712,1.117,1.684,.087,gold09,Math.PI/2)
  tin09(f,0,1.712,1.178,1.51,.06,glaze09,Math.PI/2)
  for(let j=0;j<24;j++){
    const a=j*Math.PI/12
    o(.692*Math.cos(a),1.712+.692*Math.sin(a),1.216,.069,.069,.046,bean09)
    if(j%4===0)o(.293*Math.cos(a),1.712+.293*Math.sin(a),1.215,.313,.313,.038,red)
  }
  o(0,1.712,1.232,.31,.31,.065,gold09)
  const l=frame(g,-39.4,-37.15,Math.PI)
  for(const j of [-1,1]){
    l.box(j*1.41,2.56,0,.172,4.13,.205,bean09)
    for(const y of [.74,3.97,4.32])l.soft(j*1.41,y,0,.234,.145,.255,gold09)
    lantern09(l,j*.969,2.981,.1,.483,'+ffb940')
    l.box(j*.969,3.85,.1,.026,1.218,.026,iron)
  }
  l.soft(0,4.56,0,3.84,.293,.558,bean09)
  l.soft(0,4.729,0,3.92,.14,.584,frost)
  lantern09(l,0,2.857,0,1.75)
  l.box(0,4.27,0,.128,.54,.128,gold09)
  l.box(0,2.85,.89,1.73,.603,.078,label09(17))
  for(let i=0;i<3;i++)l.box((i-1)*.156,1.14,0,.077,.632,.086,red)
}
function dish09(f,i,x,z){
  const y=.989,{ball:o,box:b,soft:s}=f
  const tin=(u,h,v,w,d,c)=>tin09(f,x+u,y+h,z+v,w,d,c)
  const dot=(u,h,v,w,c,d=w)=>o(x+u,y+h,z+v,w,d,w,c)
  const tray=(h,w,d,c)=>s(x,y+h,z,w,.065,d,c)
  tray(.025,.974,.502,i<7?'m#413541':wood09)
  if(i===1){
    for(let j=-2;j<=2;j++)for(let k=-1;k<=1;k++){
      const u=j*.165,v=k*.143
      tin(u,.067,v,.145,.031,'#241d29')
      if(j===2)continue
      dot(u,.109,v,.131,'g#d78a42')
      dot(u,.145,v,.113,'g#92422a',.058)
      dot(u-.018,.177,v,.04,'#87ac48',.017)
    }
  }else if(i===4||i===5){
    for(const j of [-1,1]){
      const u=.23*j
      tin(u,.164,0,.424,.286,i===4?'m#85756a':glaze09)
      tin(u,.301,0,.441,.024,gold09)
      tin(u,.316,0,.389,.011,'g#bd6128')
      if(i===5){
        for(let t=0;t<4;t++)tin(u,.331+t*.006,.015,.274-t*.049,.013,'#fdd073')
        dot(u+.089,.352,-.121,.12,glaze09,.044)
        dot(u+.084,.374,-.121,.061,'#f6981c',.019)
        b(x+u-.101,y+.399,z-.059,.105,.173,.041,'#254236',.38)
      }
      for(let k=0;k<(i===5?3:7);k++)dot(u+.121*Math.cos(k*.9),.321,.124*Math.sin(k*.9),.092,['#efaa53','#faf0bb','#67a44c'][k%3],.056)
      for(let k=0;k<2;k++)rod09(f,[x+u+k*.04,1.3,z],[x+u+j*(.137+k*.063),1.43,z-.14],.018,wood09)
    }
  }else if(i===10){
    for(let j=-2;j<=2;j++){
      tin(j*.168,.145,0,.152,.18,glaze09)
      tin(j*.168,.236,0,.131,.01,'g#d98219')
      dot(j*.168,.245,.02,.074,'#fcbd45',.035)
    }
  }else if([0,7,9].includes(i)){
    for(let j=-2;j<=2;j++){
      const u=.165*j
      b(x+u,y+.126,z+.05,.015,.015,.57,wood09)
      if(i===9)dot(u,.161,0,.161,'g#df2f1a')
      else for(let k=-1;k<=1;k++){
        if(i===0)s(x+u,y+.124,z+.129*k,.125,.115,.119,k===0?'#abd375':'g#cb6632',j*.16)
        else dot(u,.123,.13*k,.131,['#98c468','#fff4c7','#fe94a3'][k+1])
      }
    }
  }else for(let j=-1;j<=1;j++)for(const k of [-1,1]){
    const u=j*.302,v=k*.111
    if(i===3){
      o(x+u,y+.121,z+v,.223,.121,.148,'#eda84e')
      s(x+u-.117,y+.111,z+v,.07,.068,.118,'#cb7a32',.43)
      dot(u+.063,.176,v,.029,bean09)
    }else if(i===8){
      dot(u,.149,v,.193,'f#fff2dd',.155)
      f.cone(x+u,y+.253,z+v,.056,.129,'g#e2423d')
    }else{
      o(x+u,y+.123,z+v,.269,.142,.16,i===2?'#a94a53':'#ffd496',.19)
      if(i===6)for(let h=-2;h<=2;h++)s(x+u+h*.043,y+.181,z+v,.023,.038,.092,glaze09,.36)
    }
  }
}
function cart09(g,i){
  const f=frame(g,booths09[i],i>=4&&i<=6?-51.78:-47.66),{box:b,ball:o,soft:s}=f
  const shade='f'+hues09[i]
  for(const j of [-1,1]){
    for(const k of [-1,1]){
      b(j*1.069,1.415,k*.745,.104,2.71,.105,bean09)
      tin09(f,j*.81,.316,k*.781,.586,.137,coal09,1.571)
      tin09(f,j*.81,.316,k*.859,.45,.059,wood09,1.571)
      tin09(f,j*.81,.316,k*.907,.133,.073,gold09,1.571)
    }
    for(let k=0;k<4;k++)b(j*1.097,.663+k*.465,0,.088,.086,1.58,wood09)
    b(0,2.604,j*.735,2.353,.123,.132,bean09)
  }
  b(0,.626,0,2.108,.552,1.477,wood09)
  for(let j=-7;j<=7;j++)b(j*.139,.684,.76,.13,.473,.043,j%2?wood09:bean09)
  s(0,.922,.74,2.384,.133,.674,'p#995431')
  b(0,.78,-.637,2.152,.1,.434,bean09)
  b(0,.89,-.637,2.152,.1,.434,bean09)
  for(let j=0;j<3;j++){
    b(0,1.23+.422*j,-.711,2.094,.061,.262,wood09)
    for(let k=0;k<7;k++){
      const x=(k-3)*.226,h=.19+.094*Math.sin(k*i+j*6)
      tin09(f,x,1.263+.422*j+h/2,-.72,.154,h,[glaze09,'g#41888a','g#b44631'][(i+k+j)%3])
      tin09(f,x,1.272+.422*j+h,-.72,.121,.029,gold09)
    }
  }
  for(let j=-1;j<=1;j+=2){
    b(0,2.81,j*.539,2.466,.115,1.192,shade,0,j*.36)
    s(0,2.901,j*.539,2.49,.101,1.211,frost,0,j*.36)
    b(0,2.594,j*1.095,2.476,.106,.08,gold09)
    lantern09(f,j*.985,2.116,1.105,.298)
    b(j*.985,2.437,1.105,.021,.328,.021,iron)
    b(j*.672,2.216,.781,.558,.527,.042,shade)
    b(j*.672,2.018,.809,.558,.029,.017,'#ffe3b3')
    for(let k=-1;k<=1;k++)o(j*.672+.072*k,2.185,.811,.061,.061,.021,'#ffde9b')
  }
  b(0,2.592,1.169,1.583,.533,.083,bean09)
  b(0,2.592,1.219,1.497,.461,.024,label09(i))
  b(0,2.488,.006,1.361,.084,.105,'+ffc481')
  dish09(f,i,-.164,.809)
  // 竹筷筒、酱罐、搪瓷价牌。
  tin09(f,.716,1.132,.754,.185,.292,coal09)
  for(let j=-2;j<=2;j++)rod09(f,[.721,1.187,.756],[.721+j*.039,1.463+.046*Math.cos(i+j),.755+j*.024],.016,wood09)
  for(let j=0;j<2;j++){
    tin09(f,.43+j*.13,1.094,.871,.112,.209,j?glaze09:'g#b63923')
    tin09(f,.43+j*.13,1.224,.871,.072,.058,gold09)
  }
  s(-.873,1.155,.945,.312,.303,.041,bean09,0,-.25)
  b(-.873,1.155,.973,.274,.259,.014,'#ffe5af',0,-.25)
  for(let j=-1;j<=1;j++)b(-.873,1.16+j*.064,.992-j*.016,.193-j*.033,.021,.013,hues09[i])
}
function shop09(g,i,x,z,w,d,a,floors,fixedPan=true){
  const f=frame(g,x,z,a),{box:b,soft:s,ball:o}=f,h=3.85+2.92*(floors-1)
  const c=hues09[11+i],timber=i!==5?bean09:'m#317473',plaster=['#b87754','#f3dcae','#dba691','#e4d8ae','#ffc89d','#578b96'][i]
  // 原通长角柱在循环里每层重复画一遍，提出循环只画一次；一层窗墙改为分段门洞或开敞堂食，楼上窗层原样保留。
  for(const side of [-1,1])b(side*(w*.5-.1),h*.5,-.516,.203,h,1.129,timber)
  const bays=Math.floor(w/1.68)
  for(let k=0;k<floors;k++){
    const y=k?2.92*k+2.354:1.726
    if(k)for(let j=0;j<bays;j++){
      const u=(j-(bays-1)/2)*w/bays
      b(u,y,-1.04,w/bays-.172,1.71,.129,timber)
      b(u,y,-.959,w/bays-.296,1.56,.061,(j+i)%4===1?'g#335270':i===5?'#82b6ae':'+eab079')
      for(let q=-1;q<=1;q++)b(u+q*.34,y,-.911,.046,1.564,.043,timber)
      b(u,y+.36,-.884,w/bays-.225,.071,.079,timber)
      s(u,y-.946,-.802,w/bays-.07,.137,.569,timber)
      s(u,y-.831,-.741,w/bays-.093,.119,.443,frost)
    }
    if(i!==1||k>0)for(const side of [-1,1]){
      for(let j=0;j<3;j++){
        const v=-1.97-j*(d-2.42)*.38
        b(side*w*.5,y,v,.119,1.74,1.294,timber)
        b(side*(w*.5+.064),y,v,.051,1.52,1.107,(k+i+j)%3?'g#385475':'+ffa758')
        b(side*(w*.5+.102),y,v,.049,1.53,.064,timber)
        b(side*(w*.5+.121),y-.865,v,.336,.147,1.432,frost)
        b((j-1)*w*.279,y,-d,1.27,1.44,.089,timber)
        const rear=(j-1)*w*.279
        b(rear,y,-d-.051,1.12,1.31,.046,k>0&&(i+j+k)%3===0?'+e4a469':'g#374861')
        b(rear,y,-d-.097,.076,1.318,.061,timber)
        b(rear,y+.31,-d-.1,1.116,.072,.066,timber)
        b(rear,y+.81,-d-.147,1.422,.075,.397,timber)
        s(rear,y+.868,-d-.147,1.424,.06,.408,frost)
      }
    }
    if(k)b(0,y,-1.114,w-.21,2.91,.053,plaster)
    for(const j of [-1,1])b(j*(w/2-.14),y,0,.224,3.26,.211,timber)
  }
  const du=1.13-w/2
  if(i===1){
    b(0,(3.45+h)*.5,-d/2-.541,w,h-3.45,d-1.082,plaster)
    northDinerGround09(f,w,d,h,c,timber,plaster)
    terrace10(f)
  }else{
    b(0,(2.46+h)*.5,-d/2-.541,w,h-2.46,d-1.082,plaster)
    northShopGround09(f,i,w,d,h,c,timber,plaster,du)
  }
  for(const side of [-1,1]){
    if(side>0)b(side*w*.402,1.904,-.011,.143,3.88,.173,timber)
    lantern09(f,side*w*.429,side<0?2.67:2.154,.379,.477,i%2?'+ff6828':'+ffbd58')
    b(side*w*.429,2.701,.379,.044,.596,.044,iron)
    if(side>0)b(side*w*.329,2.505,.091,w*.108,.614,.058,'f'+c)
    if(side>0)b(side*w*.329,2.259,.13,w*.109,.04,.051,gold09)
  }
  for(let j=0;j<w*3;j++){
    b((j+.5)/3-w/2,3.291,.073,.33,.179,1.44,i%2?'#34435b':'p'+c,0,.34)
    s((j+.5)/3-w/2,3.424,.073,.345,.116,1.45,frost,0,.34)
  }
  b(0,3.013,.717,w+.17,.175,.2,timber)
  b(0,3.344,.822,3.53,1.096,.163,timber)
  b(0,3.344,.916,3.422,.968,.043,label09(11+i))
  b(0,2.903,-.339,w-.5,.084,.159,'+ffb859')
  storefront09(f,i,w,d,h,fixedPan)
  // 错层屋顶。花房用玻璃脊和金属肋，町屋用覆雪瓦和铜脊。
  if(i!==2&&i!==4){
    const rise=d*.25*Math.tan(.299)+.42
    f.gable(0,h+rise*.5-.022,-d/2,w-.012,rise,d-.024,plaster)
    for(const side of [-1,1]){
      // 山墙和通风百叶封住两坡间的三角空隙。
      b(side*w*.5,h-.012,-d/2,.107,.142,d,timber)
      b(side*w*.5,h+.346,-d/2,.048,.38,.727,timber)
      for(let vent=0;vent<4;vent++)b(side*(w*.5+.041),h+.213+.083*vent,-d/2,.068,.043,.614,wood09)
      const v=-d*.5+side*d*.25
      b(0,h+.42,v,w+.66,.211,d*.56,timber,0,side*.299)
      b(0,h+.57,v,w+.628,.145,d*.559,i===5?'g#71acbd':frost,0,side*.299)
      for(let k=0;k<=w;k++)b(k-w/2,h+.624,v,.094,.086,d*.56,i===5?timber:'#e5efff',0,side*.299)
    }
    b(0,h+.635+d*.076,-d/2,w+.787,.171,.238,timber)
  }else{
    b(0,h,-d/2,w+.52,.315,d+.56,timber)
    s(0,h+.21,-d/2,w+.49,.142,d+.524,frost)
  }
  if(i<4){
    s(-w*.28,h+.956,-d*.68,1.215,1.412,1.121,'#654345')
    b(-w*.28,h+1.708,-d*.68,1.39,.185,1.309,iron)
    s(-w*.28,h+1.834,-d*.68,1.444,.139,1.377,frost)
    tin09(f,-w*.28,h+2.01,-d*.68,.65,.39,iron)
    tin09(f,-w*.28,h+2.19,-d*.68,.75,.086,gold09)
    tin09(f,-w*.28,h+2.237,-d*.68,.57,.025,'#130e19')
  }
}
// 北口五店（除大排档外）一层正立面：门洞在 du 处真正内退，墙台与橱窗展品分段让在门洞右侧。
function northShopGround09(f,i,w,d,h,c,timber,plaster,du){
  const {box:b}=f,sp=doorCut10(du,-.30,1.50,2.28,{y0:.06,innerV:-1.04,vestD:1.25}),topY=sp.topY
  const xL0=-w/2,xL1=sp.holeU0,xR0=sp.holeU1,xR1=w/2,bodyD=d-1.082,bodyZ=-d/2-.541
  // 原主楼体地面层分段：两侧墙垛与门洞净宽、门套外宽严丝合缝平接。
  b((xL0+xL1)/2,topY/2,bodyZ,xL1-xL0,topY,bodyD,plaster)
  b((xR0+xR1)/2,topY/2,bodyZ,xR1-xR0,topY,bodyD,plaster)
  b(du,.041,bodyZ,sp.holeW,.038,bodyD,'w#8d6a4c')
  b(du,.041,( -1.082+sp.z)/2,sp.holeW,.038,sp.z+1.082,'w#8d6a4c')
  b(du,.041,(sp.z+.22)/2,1.50,.038,.22-sp.z,'#a89a89')
  // 左角柱与门套之间的窄木垛，以及门套与右侧柜台台面之间的木垛。
  const uL=-w/2+.2015,Ltop=2.235-w/2
  b((uL+sp.holeU0)/2,(.022+topY)/2,( -1.08+sp.z)/2,sp.holeU0-uL,topY-.022,sp.z+1.08,timber)
  b((sp.holeU1+Ltop)/2,(.022+topY)/2,( -1.08+sp.z)/2,Ltop-sp.holeU1,topY-.022,sp.z+1.08,timber)
  // 原柜台保留在门洞右侧（左沿 Ltop 与门套外沿净距 .245m），台面继续承托 storefront09 的中心手艺陈列。
  const edge=-w/2+2.26
  b(1.13,.48,-.32,w-2.26,.922,.675,wood09)
  b(1.13,.985,-.27,w-2.21,.123,.829,timber)
  for(let X=edge+.09;X<w/2;X+=.25)b(X,.499,.021,.053,.812,.068,timber)
  // 门右橱窗墙台：下裙板、暖光玻璃与木格横梁在 [-1.08,-.94] 一列拼齐，不跨门洞。
  const uW0=Ltop,uR=w/2-.2015,WR=uR-uW0,um=(uW0+uR)/2,vc=-1.01
  b(um,.441,vc,WR,.838,.14,timber)
  b(um,2.43,vc,WR,.18,.14,timber)
  b(um,.88,-.91,WR,.04,.06,wood09)
  const n=Math.max(2,Math.round((WR-.09)/1.45)),pw=.09,gw=(WR-(n+1)*pw)/n
  let cur=uW0
  for(let j=0;j<=n;j++){
    b(cur+pw/2,1.60,vc,pw,1.48,.12,timber)
    cur+=pw
    if(j<n){
      const gu=cur+gw/2
      b(gu,1.225,vc,gw,.73,.05,j%2?'g#ffd596':'g#f7c47e')
      b(gu,1.62,vc,gw,.06,.05,timber)
      b(gu,1.995,vc,gw,.69,.05,j%2?'g#ffd596':'g#f7c47e')
      cur+=gw
    }
  }
  // 台面右侧空格（center 手艺陈列 |u|<1.05 之外）补小份货品，底面落在台面顶 1.0465 上。
  northWindowGoods09(f,i,1.0465,i===0?1.96:1.42,w/2-.34)
  const goods=i===0?'bowl':i===4?'paper':'jar'
  doorFrame10(f,du,sp.z,1.50,2.28,timber,{y0:sp.y0,innerV:sp.innerV,vestD:sp.vestD,glass:'g#ffe1a6',casing:bean09,wood:timber,accent:c,goods,wall:'#f2d7af'})
}
function northWindowGoods09(f,i,yTop,u0,u1){
  const n=Math.max(2,Math.min(4,Math.floor((u1-u0)/.48)+1)),step=(u1-u0)/n
  for(let k=0;k<n;k++){
    const u=u0+step*(k+.5),v=-.34,seed=k+i*3
    if(i===3){
      const h=.20+.04*(k%3),r=.15+.012*(k%2)
      tin09(f,u,yTop+h/2,v,r*2,h,'f'+hues09[(k+2)%11])
      tin09(f,u,yTop+h+.02,v,r*1.84,.04,gold09)
      f.box(u,yTop+h*.48,v+r+.004,.12,h*.38,.008,ivory07)
    }else if(i===4){
      for(let p=0;p<3;p++)f.box(u,yTop+.03+p*.06,v,.28-p*.02,.06,.20,['#d9a3b4','#fff1cd','#5889b6','#e89032'][(k+p)%4])
    }else if(i===5){
      tin09(f,u,yTop+.09,v,.22,.18,'g#b96441')
      for(let q=-1;q<=1;q++){
        f.box(u+q*.045,yTop+.27,v,.014,.18,.014,pine)
        f.ball(u+q*.06,yTop+.38+.03*q,v,.13,.12,.12,['#fc9f78','#c53832','#fff3ca'][(k+q+3)%3])
      }
    }else if(i===0){
      tin09(f,u,yTop+.06,v,.28,.12,'w#b67340')
      for(let q=0;q<5;q++)f.ball(u+.07*Math.sin(q*2.4),yTop+.14,v+.06*Math.cos(q*2.4),.075,.065,.07,'g#964128')
    }else{
      tin09(f,u,yTop+.12,v,.24,.24,'g#ffe6ba')
      tin09(f,u,yTop+.26,v,.20,.04,gold09)
      f.box(u,yTop+.12,v+.122,.14,.10,.01,hues09[i+11]||c)
    }
  }
}
// 灯下大排档一层开敞堂食：拆前墙与长柜台，木柱、开敞木地板、堂食街坊、后厨双灶炒菜与热气，外摆与楼上不动。
function northDinerGround09(f,w,d,h,c,timber,plaster){
  const {box:b,soft:s,ball:o}=f,yF=.08,du=1.13-w/2
  const dsp=doorCut10(du,-.36,1.56,2.661,{y0:yF,innerV:-.86,vestD:0,leafW:.62})
  // 木地板基层与 16 块拼板，板面统一在 y=.08；门套底面正好落在板面上。
  b(0,.047,-4.06,7.68,.052,7.56,'w#6e442d')
  const pw=7.68/16
  for(let k=0;k<16;k++)b(-3.84+pw*(k+.5),.0765,-4.06,pw-.012,.007,7.56,k%2?'w#b87d4c':'w#c68b56')
  b(du,(.021+yF)/2,-.03,1.50,yF-.021,.50,'#a89a89')
  doorFrame10(f,du,-.36,1.56,2.661,timber,{y0:yF,innerV:-.86,vestD:0,leafW:.62,wood:timber,casing:bean09,glass:'g#ffe1a6',sill:'#8a7662'})
  // 门口左侧与角柱间的木填缝、右侧与第一根木柱间的木填缝，均只与相邻面平接。
  const uL=-w/2+.2015
  b((uL+dsp.holeU0)/2,(yF+dsp.topY)/2,(dsp.vBack+dsp.z)/2,dsp.holeU0-uL,dsp.topY-yF,dsp.z-dsp.vBack,timber)
  const postU=[-1.76,3.6985]
  b((dsp.holeU1+postU[0]-.10)/2,(yF+dsp.topY)/2,(dsp.vBack+dsp.z)/2,postU[0]-.10-dsp.holeU1,dsp.topY-yF,dsp.z-dsp.vBack,timber)
  for(const u of postU){
    b(u,(yF+dsp.topY)/2,-.48,.20,dsp.topY-yF,.20,bean09)
    b(u,.22,-.374,.18,.20,.012,'m#e6ae52')
  }
  // 地面层后墙与两侧木格窗墙，上沿齐 3.45 接上段楼身。
  b(0,1.725,-7.92,w,3.45,.16,plaster)
  for(const side of [-1,1]){
    const uc=side*(w/2-.08),v0=-7.84,v1=-1.10,span=v1-v0,nb=4,tp=.11,gw=(span-(nb+1)*tp)/nb
    b(uc,.44,(v0+v1)/2,.16,.88,span,'w#6b3d2c')
    let cur=v0
    for(let j=0;j<=nb;j++){
      b(uc,1.915,cur+tp/2,.16,2.07,tp,timber)
      cur+=tp
      if(j<nb){b(uc,1.915,cur+gw/2,.06,2.07,gw,j%2?'g#f5cb88':'g#ffda9a');cur+=gw}
    }
    b(uc,3.08,(v0+v1)/2,.16,.26,span,plaster)
    b(uc,3.33,(v0+v1)/2,.16,.24,span,timber)
  }
  // 后厨背砖、吊柜搁板与油烟机；侧搁板避开厨师站位（厨师在 u=-1.05 与 .65）。
  b(0,1.62,-7.805,7.2,1.48,.07,'g#dce8df')
  b(0,2.375,-7.765,7.22,.03,.08,timber)
  b(-.2,2.60,-6.30,4.10,.36,1.35,iron)
  b(-.2,2.40,-6.30,3.70,.04,.90,'+ffcf7c')
  b(-.2,3.115,-6.42,1.05,3.45-2.78,.90,'m#7b8490')
  b(-.2,2.60,-5.61,1.50,.32,.03,label09(29))
  const shelfDef=[[-2.95,.95],[3.05,.85]]
  for(const [su,sw] of shelfDef)for(const sy of [1.45,1.96]){
    b(su,sy,-7.64,sw,.04,.26,'w#8f5a37')
    for(const q of [-1,1])b(su+q*(sw*.5-.10),sy-.075,-7.67,.035,.11,.20,bean09)
    for(let k=0;k<3;k++){
      const x=su+(k-1)*(sw*.29),base=sy+.02
      if(k===1){
        for(let p=0;p<3;p++)tin09(f,x,base+.035+p*.07,-7.64,.20-.012*p,.07,'g#fff1cd')
      }else{
        tin09(f,x,base+.12,-7.64,.18,.24,k===0?'g#c67a3c':'p#35655c')
        tin09(f,x,base+.255,-7.64,.16,.03,gold09)
      }
    }
  }
  // 右侧备餐台（让出门洞直行进深与灶台操作道）。
  b(3.05,.46,-5.85,.96,.76,1.46,'w#7c4b31')
  b(3.05,.87,-5.85,1.04,.06,1.54,'w#b98351')
  b(2.90,.925,-5.60,.48,.05,.36,'w#d9ae72')
  for(let k=0;k<3;k++){
    const bx=2.86+k*.20,bz=-6.22+(k%2)*.34
    tin09(f,bx,1.02,bz,.18,.18,k%2?'g#e8d9b5':'g#b94b32')
    tin09(f,bx,1.12,bz,.15,.02,gold09)
  }
  b(3.24,.915,-5.25,.22,.03,.16,'m#cfd6dc',.3)
  // 双火口砖灶：底座、上带、背块与三段灶腿互不重叠，火口内有炭火与火舌。
  b(-.2,.19,-6.32,3.90,.22,1.00,'#8f4a34')
  b(-.2,.75,-6.32,3.90,.22,1.00,'#9d523b')
  b(-.2,.47,-6.56,3.90,.34,.52,'#3b2b2c')
  for(const [u0,u1] of [[-2.15,-1.46],[-.64,.24],[1.06,1.75]])b((u0+u1)/2,.47,-6.06,u1-u0,.34,.48,'#8f4a34')
  b(-.2,.89,-6.32,3.94,.06,1.04,iron)
  for(const uf of [-1.05,.65]){
    o(uf,.335,-6.06,.64,.07,.32,'#5a1f16')
    for(const [dx,h,r,col] of [[-.18,.17,.055,'+ff7a1c'],[0,.21,.06,'+ffd35c'],[.17,.15,.05,'+ff531a']])f.cone(uf+dx,.37+h/2,-6.06+(dx===0?.03:-.03),r,h,col)
  }
  const stovePot=(u,w,bodyH,surfCol)=>{
    f.detail('tin',u,.92+bodyH/2,-6.25,w,bodyH,w,'m#434a52')
    f.detail('tin',u,.92+bodyH+.01,-6.25,w-.16,.02,w-.16,surfCol)
    for(const q of [-1,1])b(u+q*(w/2+.045),.92+bodyH*.6,-6.25,.09,.035,.08,iron)
    return .92+bodyH+.02
  }
  const y1=stovePot(-1.05,.82,.18,'#5d3422')
  for(let q=0;q<8;q++){const a=q*.785;o(-1.05+.17*Math.cos(a),y1+.035,-6.25+.15*Math.sin(a),.07,.065,.07,['#e07b28','#6f9b43','#d94832','#f2d38b'][q%4])}
  const y2=stovePot(.65,.82,.18,'#d99b3c')
  for(let q=0;q<6;q++){const a=q*1.047;o(.65+.15*Math.cos(a),y2+.03,-6.25+.14*Math.sin(a),.085,.06,.08,'#f6e7c4')}
  const y3=stovePot(-.20,.56,.20,'#7c4224')
  for(let q=0;q<5;q++){const a=q*1.256;o(-.20+.11*Math.cos(a),y3+.025,-6.25+.10*Math.sin(a),.06,.05,.06,'#e6b567')}
  // 炒锅长柄伸向厨师但停在他身前，连接处按圆柱弦面平接。
  const hwCh=.16,hx=-1.05+hwCh,vFront=-6.25-Math.sqrt(.41*.41-hwCh*hwCh)
  b(hx,1.05,(-6.96+vFront)/2,.045,.045,vFront+6.96,'w#7a4b2b')
  // 两位后厨师傅（圆脸五官、围裙、头巾，双手抬起持锅铲/汤勺）。
  b(-.2,yF+.37,-7.22,3.1,.74,.78,bean09)
  // 桌灯低于横梁，灯下能从街上看到后厨。
  for(const u of [-1.44,1.44])for(const v of [-2.7,-4.48]){
    b(u,2.98,v,.028,.91,.028,bean09)
    tin09(f,u,2.55,v,.43,.12,bean09)
    o(u,2.415,v,.41,.32,.41,'+ffd589')
    tin09(f,u,2.28,v,.24,.047,gold09)
  }
  // 四张堂食桌与八位站着用餐的街坊：门轴 u=-2.87 与中央视线 u∈[-.8,.9] 全部留空。
  const tables=[[-1.38,-2.72],[1.48,-2.72],[-1.38,-4.45],[1.48,-4.45]]
  for(let ti=0;ti<tables.length;ti++){
    const [tu,tv]=tables[ti]
    b(tu,.70,tv,1.12,.06,.74,'w#a8693e')
    b(tu,.63,tv,1.0,.08,.62,'w#7a4a2e')
    for(const qx of [-1,1])for(const qz of [-1,1])b(tu+qx*.46,.335,tv+qz*.26,.07,.51,.07,bean09)
    for(const sx of [-1,1]){
      tin09(f,tu+sx*.28,.785,tv,.20,.11,'g#fff1cd')
      tin09(f,tu+sx*.28,.845,tv,.18,.01,'#b54432')
      tin09(f,tu+sx*.28,.765,tv+.24,.09,.07,'g#e6d7b8')
      b(tu+sx*.28,.736,tv-.19,.16,.012,.014,'w#5e3626')
      b(tu+sx*.28+.03,.736,tv-.19,.16,.012,.014,'w#5e3626')
    }
    tin09(f,tu,.76,tv-.04,.26,.06,'g#f4e6c8')
    for(let q=0;q<4;q++)o(tu+.055*Math.cos(q*1.57),.80,tv-.04+.045*Math.sin(q*1.57),.07,.055,.07,'#d88936')
    tin09(f,tu+.02,.805,tv+.16,.10,.15,'g#2d6d67')
    tin09(f,tu+.02,.89,tv+.16,.06,.02,gold09)
  }
}
// 灶前两位师傅与八位客人分别烘焙，锅铲和餐具跟随各自的手移动。
function dinerActor10(g,index){
  const [x,z]=northShops09[1]
  const f=frame(g,x,z),yF=.08
  if(index===0){
  villager10(f,-1.05,yF+.74,-7.16,0,3,{apron:'#f2ead8',trim:'#b93b2e',hat:'hachimaki',hatCol:'#f5efe2',hands:[[-.13,1.06,.24],[.16,1.05,.22]]})
  limb10(f,-1.18,1.06,-6.92,-1.10,1.19,-6.48,.032,'w#8a5a34')
  limb10(f,-1.10,1.19,-6.48,-1.05,1.14,-6.20,.055,'m#cfd6dc')
    return
  }
  if(index===1){
  villager10(f,.65,yF+.74,-7.16,0,0,{apron:'#2c5068',trim:'#e3b252',hat:'hachimaki',hatCol:'#f5efe2',hands:[[-.15,1.10,.24],[.14,1.05,.23]]})
  limb10(f,.50,1.10,-6.92,.64,1.155,-6.31,.026,'m#cfd6dc')
  tin09(f,.64,1.145,-6.28,.11,.05,'m#d7dde2')
    return
  }
  const diners=[[-1.52,-1.88,Math.PI,2],[-2.30,-2.76,Math.PI/2,1],[1.32,-1.88,Math.PI,4],[2.38,-2.76,-Math.PI/2,5],
    [-1.24,-3.63,Math.PI,0],[ -2.30,-4.50,Math.PI/2,11],[1.32,-3.63,Math.PI,3],[2.38,-4.50,-Math.PI/2,7]]
  const [du0,dv0,da,dn]=diners[index-2]
  {
    villager10(f,du0,yF,dv0,da,dn,{apron:false,hat:dn%4===1?'cap':'none',hatCol:'#5c4b44',hands:[[-.16,yF+.48,.29],[.16,yF+.48,.29]]})
    // 双手捧碗放在胸前低位（远低于脸），筷尖朝碗里不遮五官。
    const cf=frame(f,du0,dv0,da)
    tin09(cf,0,yF+.46,.31,.22,.10,'g#fff1cd')
    tin09(cf,0,yF+.515,.31,.19,.01,'#a8522e')
    limb10(cf,.08,yF+.54,.35,.02,yF+.49,.27,.012,'w#5e3626')
    limb10(cf,.10,yF+.54,.36,.04,yF+.49,.28,.012,'w#5e3626')
  }
}
function tower09(g,x,z,w,d,n,i){
  const h=n*3.04,wall=['#b39e93','#8193a7','#cca888','#677d92','#c2b6aa'][i]
  const steel=i%2?'#23415b':'#514659',balcony=i%2===0
  g.box(x,h*.5,z,w,h,d,wall)
  for(let j=0;j<4;j++){
    const span=j%2?d:w,depth=j%2?w:d
    const f=frame(g,x,z,j*1.571),v=depth/2,cols=Math.floor(span/2.38)
    for(let s=0;s<n;s++){
      const y=1.53+3.04*s
      f.box(0,y-1.36,v,span+.35,.256,.468,steel)
      if(j===0&&balcony){
        f.box(0,y-1.36,v+.62,span,.215,1.411,wall)
        f.box(0,y-.79,v+1.27,span,.817,.106,'g#40556c')
        f.box(0,y-.359,v+1.27,span,.055,.146,frost)
      }
      for(let k=0;k<cols;k++){
        const u=span*((k+.5)/cols-.5),seed=Math.sin(1231*(s+6.28*k+j*1.75+i*.39))
        const lit=seed>.26?['+f7b675','+ffce8c','+8db5c9'][(k+s+j)%3]:'g#243a53'
        f.box(u,y,v+.032,2.225,1.921,.107,steel)
        f.box(u,y,v+.106,2.036,1.664,.052,lit)
        f.box(u+.33,y,v+.164,.081,1.76,.079,steel)
        if(j===0&&balcony){
          f.box(u-span/cols*.5,y-.3,v+.637,.085,1.936,1.232,wall)
          if(seed<-.24)f.soft(u-.59,y-.84,v+.55,.92,.76,.566,'#9ca8b1')
        }
      }
    }
    for(const dir of [-1,1])f.box(dir*(span*.5-.207),h/2,v,.411,h,.685,wall)
  }
  g.box(x,h,z,w+.63,.52,d+.64,steel)
  g.box(x,h+.325,z,w+.64,.166,d+.68,frost)
  g.box(x+.14*w,h+1.563,z,4.84,2.506,4.291,wall)
  for(const j of [-1,1]){
    tin09(g,x-w*.26,h+1.55,z+1.58*j,2.33,2.46,'m#9497a1')
    tin09(g,x-w*.26,h+2.81,z+1.58*j,2.42,.132,frost)
    g.ball(x+j*w*.49,h+.627,z+d*.49,.225,.332,.225,'+ff3525')
  }
  g.box(x+1,h+4,z,.141,6.4,.144,steel)
  g.ball(x+1,h+7.238,z,.202,.345,.202,'+ff4133')
  if(i<2||i===3)g.box(x,h+1.73,z+d/2,8,2.458,.221,label09(20+i%2))
}
// 先铺中心线，再按同一曲率放两侧路肩、桥梁和架空线。
function bridge09(g){
  const beam='#495c70',concrete='#a8a4a3',paint='p#2b706d'
  for(let i=-32;i<38;i++){
    const t=(i+.5)*3,a=Math.min(0,t/60)
    const f=frame(g,21+(t>0?t:60*Math.sin(a)),-122+60*Math.cos(a),a)
    const width=v=>t<0?3.019+v*.05:3.003
    f.box(0,-.063,0,width(3),.126,6.201,'d#344156')
    if(i<4||i>7)f.box(0,.009,0,1.661,.017,.087,'#e3d7ad')
    f.box(0,7.982,0,width(4.96),1.052,9.946,concrete)
    for(const j of [-1,1]){
      f.box(0,-.057,j*4.81,width(j*4.81+.81),.145,3.498,'k#afa393')
      f.box(0,7.308,j*2.61,width(j*2.61+.45),.484,1.138,beam)
      f.box(0,8.423,j*4.918,width(j*4.918+.22),1.647,.306,paint)
      f.box(0,9.282,j*4.918,width(j*4.918+.24),.126,.381,frost)
      f.box(0,8.157,j*5.12,width(j*5.12+.16),.126,.134,'#ffc077')
      f.box(0,8.547,j*2.13,width(j*2.13+1.45),.109,3.23,'#45425a')
      f.box(0,13.643,j*2.13,width(j*2.13),.048,.05,iron)
      for(const k of [-1,1]){
        const v=j*2.13+k*.724
        f.box(0,8.761,v,width(v+.06),.142,.111,'m#9599a4')
      }
      for(let s=-2;s<=2;s++)f.box(s*.598,8.653,j*2.13,.204,.093,2.328,bean09)
      if(i<5||i>6){
        f.box(0,.056,j*3.081,width(j*3.08+.14),.189,.221,'#acaab1')
        f.box(0,.008,j*2.829,width(j*2.83+.04),.016,.092,'#e4dec6')
      }
      if((i-3)%5===0){
        f.box(0,3.626,3.829*j,1.24,7.28,1.102,concrete)
        f.box(0,.557,3.829*j,1.35,1.044,1.239,beam)
        f.box(0,6.664,3.829*j,1.466,.845,1.453,beam)
        f.box(0,6.895,1.74*j,1.754,.087,.238,'+ffce83')
        f.box(0,11.568,4.535*j,.155,5.98,.156,beam)
        rod09(f,[0,12.62,j*4.535],[0,14.32,j*2.757],.098,beam)
        f.box(0,13.969,2.13*j,.087,.639,.087,iron)
      }
    }
    if((i-3)%5===0){
      f.box(0,7.18,0,1.361,.507,9.617,beam)
      f.box(0,14.434,0,.21,.247,9.431,beam)
    }
  }
  for(const j of [-1,1]){
    const x=38.5-4.5*j,z=-62-3.56*j
    g.box(x,.024,-62-j*1.448,.221,.034,2.85,'#f8f1e1')
    tin09(g,x,2.499,z,.127,5,iron)
    g.box(x,4.815,z+j*1.07,.117,.135,2.315,iron)
    g.soft(x,4.576,z+j*1.93,.293,.556,1.35,iron)
    for(const k of [-1,0,1])g.ball(x-j*.163,4.576,z+j*(1.93+k*.404),.116,.302,.303,'#443842')
    g.soft(x,2.289,z,.574,1.172,.404,iron)
    for(let k=-4;k<=4;k++)g.box(38.5+.391*k,.043,-62+j*3.366,.355,.049,.373,'#e8ac36')
  }
  for(let i=0;i<10;i++)g.box(38.5,.021,-62+(i-4.5)*.593,3.61,.036,.29,'#ffedcf')
  strip(g,26,-69.45,54,-66.39,'k#afa393',.018)
  for(let j=0;j<13;j++){
    g.box(27+2.132*j,.77,-69.27,.108,1.627,.13,iron)
    for(const h of [.43,1.38])g.box(27+2.132*j,h,-69.27,2.152,.09,.099,iron)
  }
}
// 北口人行灯：上红下绿双灯位都留深色透镜，亮灯位画发光兔子剪影（红灯端正站立，绿灯迈步朝路口中心走）。
function rabbitSignalPart09(g,x,yL,zFace,j,dx,dy,w,h,col,shape='ball',k=.78){
  const pd=.03
  const fn=shape==='box'?g.box:g.ball
  fn(x+dx*k,yL+dy*k,zFace+j*pd*.5,w*k,h*k,pd,col)
}
function rabbitSignalSilhouette09(g,x,yL,zFace,j,col,walk){
  const s=j
  if(!walk){
    for(const q of [-1,1])rabbitSignalPart09(g,x,yL,zFace,j,q*.052,.155,.046,.115,col,'ball')
    rabbitSignalPart09(g,x,yL,zFace,j,0,.055,.17,.135,col,'ball')
    rabbitSignalPart09(g,x,yL,zFace,j,0,-.042,.20,.165,col,'ball')
    for(const q of [-1,1])rabbitSignalPart09(g,x,yL,zFace,j,q*.058,-.13,.066,.045,col,'box')
  }else{
    for(const [dx,dy,w,h] of [[.01,.145,.042,.10],[-.022,.182,.038,.065]])rabbitSignalPart09(g,x,yL,zFace,j,s*dx,dy,w,h,col,'ball')
    rabbitSignalPart09(g,x,yL,zFace,j,s*.055,.06,.13,.12,col,'ball')
    rabbitSignalPart09(g,x,yL,zFace,j,s*.12,.048,.05,.05,col,'ball')
    rabbitSignalPart09(g,x,yL,zFace,j,-s*.02,-.02,.19,.12,col,'ball')
    rabbitSignalPart09(g,x,yL,zFace,j,-s*.132,.01,.055,.055,col,'ball')
    for(const [dx,dy,w,h] of [[s*.055,-.085,.05,.06],[s*.096,-.118,.06,.04],[-s*.075,-.08,.06,.065],[-s*.122,-.118,.07,.04]])
      rabbitSignalPart09(g,x,yL,zFace,j,dx,dy,w,h,col,'box')
  }
}
function northSignals09(g,state){
  for(const j of [-1,1]){
    const x=38.5-4.5*j,z=-62-3.56*j,walk=state==='Cross'
    const k=state==='Go'?1:state==='Amber'?0:-1
    g.ball(x-j*.192,4.576,z+j*(1.93+k*.404),.131,.305,.309,k===1?'+39ffc2':k===0?'+ffae20':'+ff3429')
    // 壳体前面在 z+j*.202（bridge09 的 soft 灯箱厚 .404），透镜厚 .024 平贴在壳面上。
    const yTop=2.289+.246,yBot=2.289-.246
    for(const yL of [yTop,yBot])g.detail('tin',x,yL,z+j*.214,.38,.024,.38,'#2b2430',0,Math.PI/2)
    const faceV=z+j*.226
    rabbitSignalSilhouette09(g,x,yTop,faceV,j,walk?'#463c4a':'+ff3b30',false)
    rabbitSignalSilhouette09(g,x,yBot,faceV,j,walk?'+2cf2a4':'#463c4a',true)
  }
}
function northTrain09(g){
  const {soft:s,box:b}=g
  const oTrain=(x,y,z)=>g.ball(x,y,z,.083,.093,.024,bean09)
  s(0,1.899,0,11.47,2.917,2.837,'m#ebe1d1')
  s(0,3.351,0,11.364,.214,2.799,'m#65717f')
  for(const j of [-1,1]){
    s(3.779*j,.393,0,2.527,.621,2.175,iron)
    s(2.68*j,3.614,0,2.959,.466,1.771,'m#8896a5')
    for(let k=0;k<8;k++)b(2.68*j+(k-3.5)*.311,3.846,0,.142,.034,1.311,iron)
    s(5.795*j,2.29,0,.095,1.463,2.527,'g#213045')
    b(5.855*j,2.927,0,.069,.221,1.146,'+ffba4a')
    s(5.81*j,.76,0,.215,.383,2.38,iron)
    for(const k of [-1,1]){
      b(j*5.82,1.256,k*1.027,.13,.221,.343,j>0?'+fff2bc':'+fe3821')
      tin09(g,3.799*j+.77*k,.362,0,.709,1.76,iron,1.571)
    }
    b(0,1.175,j*1.425,11.437,.596,.055,'p#219491')
    b(0,1.485,j*1.432,11.426,.091,.068,'p#eba846')
    for(let k=-4;k<=4;k++){
      const x=k*1.19,v=j*1.45,door=Math.abs(k)===3
      if(door)b(x,1.828,v,1.185,2.478,.04,'#576575')
      s(x,2.269,v+j*.029,1.051,1.113,.08,'#233146')
      b(x,2.269,v+j*.075,.976,.989,.023,k%2?'+ffce92':'+ffdfb6')
      b(x,2.534,v+j*.096,1.044,.05,.038,iron)
      if(door){
        b(x,1.833,v+j*.108,.067,2.381,.042,iron)
        for(const dir of [-1,1])b(x+dir*.11,1.643,v+j*.089,.048,.294,.044,'m#abb5b9')
      }else{
        for(let hook=-1;hook<=1;hook++){
          b(x+hook*.304,2.65,v+j*.102,.012,.219,.012,'#9c7050')
          oTrain(x+hook*.304,2.533,v+j*.109)
        }
      }
    }
  }
  b(0,.664,0,11.97,.184,.486,iron)
  s(0,.512,0,4.44,.712,2.272,iron)
  for(const j of [-1,1]){
    rod09(g,[-.652,3.433,j*.361],[.543,4.173,j*.361],.061,iron)
    rod09(g,[.543,4.173,j*.361],[-.439,4.758,j*.361],.061,iron)
  }
  b(-.441,4.779,0,.133,.086,1.37,iron)
}
function north09(g){
  strip(g,-30,-58.71,55,-43,'k#b59a81',.021)
  strip(g,-29,-23,-20,-14);strip(g,40,-21.9,50,-13)
  for(const x of [-12.75,15,38.5])for(const j of [-1,1])g.box(x+1.76*j,.026,-50.4,.144,.008,14.7,'#e0c08b')
  for(const x of [5.94,10.45]){
    const f=frame(g,x,-47.16)
    tin09(f,0,.385,0,1.143,.721,bean09)
    tin09(f,0,.77,0,1.711,.154,wood09)
    tin09(f,0,.868,0,.816,.089,iron)
    for(let k=0;k<13;k++){
      const r=.289*Math.sqrt(k/13)
      f.ball(r*Math.sin(k*2.4),.935,r*Math.cos(k*2.4),.139,.098,.129,k%2?'+ff5821':'#70372a')
    }
    tin09(f,0,.901,0,.791,.045,'m#804332')
    for(let k=-3;k<=3;k++){
      const length=2*Math.sqrt(.36*.36-k*k*.009)
      f.box(0,.992,.095*k,length,.013,.018,'m#544446')
      f.box(.095*k,.998,0,.018,.016,length,'m#544446')
    }
    for(let j=-1;j<=1;j++){
      f.soft(j*.17,1.068,0,.142,.119,.249,'g#ffeabe',j*.33)
      for(let k=-2;k<=2;k++)f.box(j*.17+.023*k,1.129,0,.012,.008,.094,'#bf7443',j*.33)
    }
    for(const j of [-1,1]){
      f.soft(1.046*j,.285,0,.451,.476,1.365,bean09)
      f.soft(1.046*j,.554,0,.501,.122,1.399,'f#b63832')
      tin09(f,0,.964,j*.621,.153,.233,glaze09)
      tin09(f,0,1.082,j*.621,.135,.009,'g#9a5226')
      tin09(f,0,1.034,j*.621,.159,.024,'p#25716d')
    }
  }
  plaza09(g)
  booths09.forEach((_,i)=>cart09(g,i))
  posts09(g)
  streetProps09(g)
  teaSideScape09(g)
  bridge09(g)
  ;[[-11,-93,10,12,8],[4,-90,12,14,13],[20.5,-79.5,13,11,7],[37,-84.5,14,15,16],[53,-77.5,12,13,10]].forEach((r,i)=>tower09(g,...r,i))
}
const northShops09=[[-25,-46.5,8,7,0,2],[-1,-46.5,8,8,0,3],[21.5,-46.5,7,6,0,1],[47,-46.5,10,7,0,2],
    [-21,-19,7,7.5,Math.PI/2,2],[41,-17.5,7,8,-Math.PI/2,1]]
function posts09(g){
  const posts=[-29.54,-15.22,-5.2,3.18,12.84,25.161,36.08,41.55,52.56]
  posts.forEach((x,i)=>{
    tin09(g,x,2.289,-46.263,.118,4.562,bean09)
    tin09(g,x,.416,-46.263,.212,.782,iron)
    g.ball(x,4.584,-46.263,.221,.222,.221,'+ffba4b')
    if(i)garland09(g,posts[i-1],x,4.51,-46.263,Math.round((x-posts[i-1])*1.68),.432)
  })
  for(const j of [-1,1]){
    const x=8.2+j*4.605
    g.box(x,2.443,-50.38,.158,4.88,.166,bean09)
    g.box(x,2.547,-50.38,.357,1.014,.187,bean09)
    lantern09(g,x,3.8,-50.133,.521)
  }
  g.box(8.2,4.529,-50.38,10.415,.28,.378,bean09)
  g.box(8.2,4.712,-50.38,10.458,.17,.418,frost)
  g.box(8.2,4.56,-50.135,3.257,1.046,.17,label09(17))
}

// 六家店各有一套当面演示的手艺。后墙也供桥下抄近路时近看。
// 网页预览保留静态栗锅。烘焙时单列在自己的层，生活场景用转动铁桶和当班的摊主替换。
function chestnutPan09(f){
  const {box:b,ball:o}=f
  tin09(f,0,1.322,-.369,1.204,.566,iron)
  for(const y of [1.162,1.564])tin09(f,0,y,-.369,1.237,.065,gold09)
  for(let j=-5;j<=5;j++)b(j*.079,1.339,.211,.047,.207,.081,'+ff5913')
  for(let k=0;k<24;k++){
    const r=.476*Math.sqrt(k/24),x=r*Math.cos(2.4*k),z=r*Math.sin(2.4*k)-.369
    o(x,1.763-r*.253,z,.238,.211,.187,'g#964128')
    o(x,1.85-r*.253,z,.107,.042,.077,'#ffbd61')
  }
}
function storefront09(f,i,w,d,h,fixedPan=true){
  const {box:b,soft:s,ball:o}=f
  const pine='u#36755b',ruby='g#c53832',tea='g#426861'
  for(const j of [-1,1]){
    const x=j*(w/2-.35)
    const pipe=i===4?.091:.147,ac=i===4?3.358:.896
    tin09(f,x,h*.495,-d-pipe,.118,h*.976,'m#435268')
    for(let t=1;t<h;t+=2.6)tin09(f,x,t,-d-pipe,.16,.114,gold09)
    s(j*w*.228,ac,-d-.268,1.273,.868,.45,'m#86919d')
    tin09(f,j*w*.228,ac,-d-.516,.653,.062,iron,Math.PI/2)
    for(let q=-3;q<=3;q++)b(j*w*.228,ac+q*.077,-d-.554,.619,.026,.03,'#a2a5ab')
    s(j*w*.228,ac+.485,-d-.268,1.322,.103,.566,frost)
    if(i===4||i===2){
      const X=j*(w*.5-1.12)
      b(X,h+.571,-d+.97,1.378,.717,1.155,'m#938993')
      for(let q=0;q<5;q++)b(X,h+.348+.108*q,-d+.376,1.22,.048,.073,iron)
      s(X,h+.967,-d+.974,1.433,.108,1.232,frost)
    }
    b(j*(w/2+(i===1?.06:.028)),.411,-d*.552,.112,.784,d*.876,'#625157')
    for(let k=0;k<9;k++)b(j*(w*.5+(i===1?.105:.048)),2.938,-1.46-k*(d-1.81)/8,.192,.345,.126,bean09)
  }
  for(let j=-2;j<=2;j++){
    const x=j*.47
    b(x,2.538,-.226,.459,.688,.054,'f'+hues09[i+11])
    b(x,2.29,-.194,.459,.026,.036,gold09)
    if(j===0){o(x,2.53,-.177,.211,.211,.034,'#ffdb91');continue}
    for(let k=0;k<5;k++)o(x+.081*Math.sin(k*1.257),2.531+.081*Math.cos(k*1.257),-.177,.103,.103,.024,'#ffdb91')
  }
  if(i===1||i===3){
    for(let k=0;k<(i===1?2:1);k++){
      const y=4.519+k*2.92
      b(0,y,.08,w-.59,.146,.582,bean09)
      for(let j=1;j<w*2-1;j++)b(j*.5-w*.5+.25,y+.297,.306,.047,.523,.053,bean09)
      b(0,y+.604,.306,w-.602,.071,.081,bean09)
      s(0,y+.671,.306,w-.61,.064,.09,frost)
    }
  }
  if(i===0){
    if(fixedPan)chestnutPan09(f)
  }else if(i===3){
    for(let j=-1;j<=1;j++){
      const x=j*.665,z=-.259
      tin09(f,x,1.191,z,.481,.264,tea)
      tin09(f,x,1.328,z,.491,.042,gold09)
      o(x,1.361,z,.461,.116,.461,glaze09)
      o(x,1.444,z,.136,.115,.136,bean09)
      if(i===3)rod09(f,[x+.13,1.199,z],[x+.306,1.417,z],.082,tea)
      else for(const q of [-1,1])s(x+q*.254,1.259,z,.095,.062,.106,wood09)
    }
  }else if(i===2){
    for(let j=-3;j<=3;j++){
      const x=.291*j,y=1.571+.185*Math.cos(j*2)
      b(x,(1+y)/2,-.266,.024,y-1,.024,wood09)
      for(let k=0;k<6;k++)o(x+.085*Math.sin(k*1.047),y+.085*Math.cos(k*1.047),-.266,.123,.123,.061,j%2?ruby:'g#f8a225')
      o(x,y,-.236,.12,.12,.064,glaze09)
    }
  }else if(i===4){
    for(let k=-4;k<=4;k++){
      const x=k*.226,H=.501+.215*Math.cos(k*3)
      tin09(f,x,1.055+H/2,-.318,.218,H,'f'+hues09[k+4])
      tin09(f,x,1.07+H,-.318,.11,.018,bean09)
      tin09(f,x,1.22,-.318,.224,.085,gold09)
      for(let j=0;j<3;j++)o(x-.061+j*.061,1.394+(j%2)*.071,-.218,.053,.053,.021,glaze09)
    }
  }else if(i===5){
    for(let j=-2;j<=2;j++){
      const x=j*.418
      tin09(f,x,1.196,-.261,.386,.278,'#b96441')
      for(let k=-1;k<=1;k++){
        const X=x+.108*k,y=1.601+.139*Math.cos(k*3+j*2)
        rod09(f,[x,1.286,-.267],[X,y,-.262],.027,pine)
        for(let t=0;t<5;t++)o(X+.064*Math.cos(t*1.257),y+.064*Math.sin(t*1.257),-.257,.089,.089,.067,[ruby,'#fc9f78','#fff3ca'][j+2>2?0:j+2])
        o(X,y,-.207,.074,.075,.048,gold09)
      }
    }
  }
}
function streetProps09(g){
  // 背街端头的自动售货机、道旁电箱、站牌和排水沟。
  for(const [x,z,a] of [[-18.1,-55.9,Math.PI/2],[54.28,-55.84,-Math.PI/2],[50.61,-69.14,0]]){
    const f=frame(g,x,z,a)
    for(let k=0;k<2;k++){
      const u=k*1.296
      f.soft(u,1.053,0,1.27,2.067,.771,k?'p#23767b':'p#b93326')
      f.soft(u,1.523,.386,1.125,.817,.052,'+ffe2be')
      f.box(u,.384,.396,.955,.242,.086,iron)
      f.box(u+.236,.869,.39,.384,.244,.055,coal09)
      f.box(u+.236,.932,.429,.249,.056,.034,'+73edb1')
      f.soft(u,2.099,0,1.288,.105,.834,frost)
      for(let r=0;r<3;r++)for(let j=-3;j<=3;j++){
        const U=u+j*.143,Y=1.29+r*.259
        tin09(f,U,Y,.478,.102,.18,'p'+hues09[3+j+r])
        tin09(f,U,Y+.097,.478,.099,.022,'m#ebc97d')
        f.box(U,Y-.128,.474,.136,.041,.111,'#eddcd4')
      }
    }
  }
  for(let j=-1;j<=1;j+=2)for(let k=0;k<11;k++){
    const x=-13.6+k*6.48,z=-62+j*2.687
    g.box(x,.023,z,.75,.016,.225,iron)
    for(let s=-3;s<=3;s++)g.box(x+s*.098,.032,z,.022,.019,.194,'#778395')
  }
  for(const x of [-12.78,15,38.5]){
    const f=frame(g,x,-54.741)
    for(const j of [-1,1]){
      f.box(j*(x===38.5?2.51:2.292),2,0,.096,4.06,.12,iron)
      lantern09(f,j*1.72,3.328,0,.341,'+ffaf43')
      f.box(j*1.72,3.816,0,.044,.397,.044,iron)
    }
    f.box(0,4,0,5.15,.146,.144,iron)
    f.box(0,3.875,.129,2.159,.752,.126,label09(25))
    f.box(0,3.875,-.129,2.159,.752,.126,label09(24),Math.PI)
  }
  for(const x of [27.5,33.5,44.5,49.5]){
    const f=frame(g,x,-69.38)
    f.box(0,.498,0,2.741,.835,.774,bean09)
    for(let j=-2;j<=2;j++){
      f.ball(j*.519,1.034,0,.761,.588,.767,'u#286659')
      f.ball(j*.519,1.229,.004,.752,.304,.739,frost)
    }
  }
  for(let i=1;i<=2;i++){
    const x=-29.71+82.42*i/3
    g.box(x,6.73,-46.58,.089,.088,2.948,iron)
    g.box(x,3.391,-47.99,.107,6.795,.136,iron)
  }
  for(const z of [-45.26,-45.78,-46.57]){
    let last=[-29.71,6.73,z]
    for(let i=1;i<=36;i++){
      const point=[-29.71+82.42*i/36,6.73-.56*Math.abs(Math.sin(i*Math.PI/12)),z]
      rod09(g,last,point,.024,iron)
      last=point
    }
  }
  // 架线杆设在地块边缘，跨街灯只在铺面一侧垂下。
  for(const x of [-29.71,52.71]){
    tin09(g,x,3.625,-46.289,.152,7.25,iron)
    for(const h of [6.2,6.73])g.box(x,h,-46.012,.108,.097,1.65,iron)
  }
}
// 石砌花坛基座：四道池壁首尾平接，土面低于池壁 1.2cm，返回实际土面标高供树石灯落地。
function planterBed09(g,x0,z0,x1,z1,yBase,yTop,c='#6d7480'){
  const ct=.14,h=yTop-yBase,ym=(yBase+yTop)/2,ix0=x0+ct,ix1=x1-ct,iz0=z0+ct,iz1=z1-ct
  g.box(x0+ct/2,ym,(z0+z1)/2,ct,h,z1-z0,c)
  g.box(x1-ct/2,ym,(z0+z1)/2,ct,h,z1-z0,c)
  g.box((ix0+ix1)/2,ym,z0+ct/2,ix1-ix0,h,ct,c)
  g.box((ix0+ix1)/2,ym,z1-ct/2,ix1-ix0,h,ct,c)
  const sy=yTop-.012
  g.box((ix0+ix1)/2,(yBase+sy)/2,(iz0+iz1)/2,ix1-ix0,sy-yBase,iz1-iz0,'k#5b5348')
  return {soilY:sy,ix0,ix1,iz0,iz1}
}
function gardenRock09(g,x,z,soilY,s,seed){
  const yaw=seed*.73
  g.ball(x,soilY+.15*s,z,.62*s,.38*s,.52*s,'#5f6b78',yaw)
  g.ball(x+.42*s,soilY+.10*s,z+.12*s,.34*s,.24*s,.32*s,'#74808c',yaw+.4)
  g.ball(x-.02*s,soilY+.31*s,z,.48*s,.12*s,.40*s,frost,yaw)
  g.ball(x+.42*s,soilY+.20*s,z+.12*s,.26*s,.08*s,.25*s,frost,yaw+.4)
}
function stoneLantern09(g,x,z,soilY,s){
  g.box(x,soilY+.07*s,z,.56*s,.14*s,.56*s,'#7d8490')
  tin09(g,x,soilY+.40*s,z,.26*s,.52*s,'#8d949e')
  g.box(x,soilY+.71*s,z,.52*s,.10*s,.52*s,'#7d8490')
  const y0=soilY+.76*s
  for(const qx of [-1,1])for(const qz of [-1,1])g.box(x+qx*.17*s,y0+.13*s,z+qz*.17*s,.07*s,.26*s,.07*s,'#7d8490')
  g.box(x,y0+.12*s,z,.21*s,.24*s,.21*s,'+ffcf7c')
  g.box(x,y0+.305*s,z,.62*s,.09*s,.62*s,'#6c7480')
  g.cone(x,y0+.46*s,z,.36*s,.22*s,'#4d5563')
  g.cone(x,y0+.51*s,z,.28*s,.14*s,frost)
}
function gardenPostLamp09(g,x,z,soilY){
  tin09(g,x,soilY+.925,z,.10,1.85,bean09)
  g.box(x+.13,soilY+1.87,z,.36,.04,.08,bean09)
  lantern06(g,x+.24,soilY+1.478,z,.55,true)
}
// 松风茶屋右侧（东侧）至高架人行道之间的空地：沿东墙窄花坛 + 东侧大花坛两层错落树石灯景。
// 两床均避开 northPaths09 步道、售货机正反面、电线杆与高架桥墩；不在任何 Plan 街口触发盒内。
function teaSideScape09(g){
  // 贴茶屋东墙（墙钉外沿 x≈52.14 之外）的低花坛，落在横街铺装顶面 .021 上。
  const wBed=planterBed09(g,52.32,-52.3,53.30,-47.2,.021,.10,'#7b7266')
  for(const [z,h] of [[-47.85,.82],[-49.3,.92],[-50.75,.78]])
    shrub10(g,52.81,wBed.soilY+h*.5,z,.68,h,.68)
  gardenRock09(g,52.81,-51.62,wBed.soilY,.52,3)
  // 东测主景花坛落在 x=55 铺装边界以东的雪底顶面 -.137 上（北铺装 x≤55、高架侧人行道 z≤-55.44 均让开）。
  const bed=planterBed09(g,55.1,-54.9,59.8,-46.5,-.137,.075,'#707784'),sy=bed.soilY
  yardTree10(g,56.3,-48.2,4.6,1)
  snowCedar(g,58.3,-49.8,4.9)
  yardTree10(g,57.0,-52.2,3.9,0)
  snowCedar(g,59.0,-53.8,3.2)
  stoneLantern09(g,55.65,-53.55,sy,.92)
  stoneLantern09(g,57.65,-47.55,sy,1.04)
  stoneLantern09(g,58.85,-51.45,sy,.90)
  gardenPostLamp09(g,55.50,-47.10,sy)
  for(const [x,z,s,seed] of [[57.05,-47.25,.65,1],[55.85,-50.35,.85,2],[58.85,-47.15,.75,3],[58.55,-53.85,.75,4],[56.15,-51.55,.70,5]])
    gardenRock09(g,x,z,sy,s,seed)
  for(const [x,z,w,h] of [[56.85,-49.55,.85,.80],[57.75,-50.65,.80,.76],[59.15,-48.55,.80,.75],[56.85,-53.75,.80,.72],[58.85,-53.05,.75,.70]])
    shrub10(g,x,sy+h*.5,z,w,h,w)
}
