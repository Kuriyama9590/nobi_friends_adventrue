// 矮柜在点心台西侧、南窗内侧，面向沙发。厨房入口留空。
const tvStand={x:2.42,z:13.02,yaw:Math.PI}
function tvFurniture(g){
  const {x:X,z:Z,yaw}=tvStand,cs=Math.cos(yaw),sn=Math.sin(yaw)
  function local(fn){
    return (x,y,z,w,h,d,c,a=0,p=0)=>fn(X+x*cs+z*sn,y,Z+z*cs-x*sn,w,h,d,c,yaw+a,p)
  }
  const s=local(g.soft),o=local(g.ball),b=local(g.box)
  const wood='w#98552f',brass='m#f0b355',ink='#282637',cream='#fff1c9'
  for(const side of [-1,1]){
    for(const z of [-.25,.25])s(side*.84,.548,z,.108,.196,.109,'w#5e3021')
    s(side*.765,.891,0,.503,.48,.719,wood)
    s(side*.765,.899,.366,.446,.397,.057,'p#225958')
    for(let i=-4;i<=4;i++)s(side*.765+.044*i,.896,.396,.019,.325,.019,'p#3c7970')
    o(side*.638,.897,.424,.081,.081,.077,brass)
  }
  s(0,.667,0,2.081,.095,.751,wood)
  s(0,.93,-.326,1.046,.471,.048,'#402129')
  s(0,.87,0,1.068,.047,.713,'w#bb7741')
  s(0,1.153,0,2.158,.131,.798,'w#be7846')
  // 卡带、主机和开关
  for(let i=0;i<10;i++){
    const x=i*.092-.419
    s(x,.775,.13,.073,.121,.382,['#be4838','#ecb755','#2d8184','#f0dfaf'][i%4])
    b(x,.775,.326,.044,.074,.009,cream)
  }
  s(0,.985,.111,.764,.171,.501,cream)
  s(0,.993,.362,.728,.086,.019,'#493c40')
  s(-.117,.994,.377,.369,.019,.012,ink)
  s(.236,.995,.38,.062,.044,.026,'#da5639')
  o(.307,.993,.38,.027,.027,.021,'+84f2aa')
  // 奶油色电视，深色内框、右侧旋钮和扬声器。
  for(const x of [-.656,.656])s(x,1.279,-.108,.169,.134,.357,ink)
  s(0,1.941,-.104,2.012,1.266,.476,'w#773f28')
  s(0,1.943,.078,1.967,1.219,.17,'p#f4d49e')
  s(-.113,1.951,.154,1.632,1.072,.098,'#52343a')
  s(-.113,1.951,.19,1.574,1.019,.066,ink)
  b(-.113,1.951,.224,1.505,.943,.01,'u#17273f')
  for(let i=0;i<2;i++){
    o(.837,2.332-.231*i,.177,.201,.201,.071,ink)
    o(.837,2.332-.231*i,.211,.156,.156,.07,brass)
    s(.837,2.356-.231*i,.248,.016,.059,.009,ink)
  }
  for(let k=0;k<8;k++)s(.837,1.535+.052*k,.17,.178,.022,.026,'#683e31')
  o(.838,1.441,.17,.052,.048,.027,'+ff7439')
}
function loungeFurniture(g){
  const wood='w#98552f',brass='m#f0b355'
  // 沙发扶手旁的小圆几与地毯边的脚凳。
  const x=2.535,z=3.773
  for(const [y,w,h,col] of [[.52,.53,.122,wood],[.877,.141,.662,wood],[1.209,.83,.088,wood],[1.258,.78,.023,brass],[1.278,.773,.029,'w#dca268'],[1.302,.328,.018,'#9e5741']])
    g.detail('tin',x,y,z,w,h,w,col)
  teaCup(g,x,1.318,z,.236,'#bf4539',-.29)
  ginger(g,x-.117,1.299,z+.237,.083,0,true)
  for(const [x,z,w,col] of [[3.802,7.203,.964,'#d89a44'],[4.904,7.302,.825,'#246c67']]){
    g.detail('tin',x,.537,z,w*.74,.158,w*.74,'w#774125')
    g.detail('tin',x,.762,z,w,.436,w,'l'+col)
    g.detail('cushion',x,.983,z,w*1.048,.209,w*1.048,'r'+col,.184)
  }
  pictureBook(g,3.794,1.114,7.179,.523,.072,.424,pine,-.34,2)
}

// 手柄的原点在两个握把之间。柜上与掌中使用同一副几何，按键只改变行程。
function joypad(g,id,[x,y,z],yaw,tilt,press=0,pov=false){
  const c=Math.cos(yaw),s=Math.sin(yaw),ct=Math.cos(tilt),st=Math.sin(tilt)
  const paint=id?'#cc3937':'#118c81',ink='#29283d'
  function part(draw,u,v,w,a,b,d,color){
    // 豆豆手从两侧包住握把，露出手掌外缘和正面的按钮。
    u*=.73;v=v*.78-.019;w=w*.79+.019
    a*=.73;b*=.78;d*=.79
    const f=v*st+w*ct
    draw(x+u*c+f*s,y+v*ct-w*st,z+f*c-u*s,a,b,d,color,yaw,tilt)
  }
  part(g.soft,0,0,.078,.422,.086,.171,paint)
  part(g.soft,0,-.022,.082,.415,.061,.17,ink)
  for(const side of [-1,1])part(g.ball,side*.164,0,pov?.128:.041,.143,.102,.226,paint)
  for(const [w,d] of [[.077,.025],[.025,.077]])
    part(g.soft,-.126,.051,.093,w,.024,d,ink)
  part(g.soft,0,.047,.082,.048,.014,.016,'#ffeabc')
  for(let j=0;j<2;j++){
    const u=.096+.054*j,v=.053-(j?press:0)*.012,w=.108-.031*j
    part(g.ball,u,.044,w,.052,.02,.052,ink)
    part(g.ball,u,v,w,.039,.024,.039,j?'#fff7cf':'#ffba3b')
  }
  for(let i=0;i<3;i++)part(g.ball,(i-1)*.021,.014,.164,.01,.01,.006,i===id?'+ffeda4':ink)
}
function dockedPads(g){
  const {x,z,yaw}=tvStand,c=Math.cos(yaw),s=Math.sin(yaw)
  for(const side of [-1,1]){
    const u=side*.466
    joypad(g,side<0?1:0,[x+u*c+.34*s,1.282,z-u*s+.34*c],yaw+Math.PI,0)
  }
}

// 屏幕贴图只在客厅可见时更新。游戏机启动后由独立的滑雪画面接管。
function tvPicture(gl){
  const canvas=document.createElement('canvas')
  canvas.width=320;canvas.height=200
  const ctx=canvas.getContext('2d'),tex=gl.createTexture()
  gl.activeTexture(gl.TEXTURE6)
  gl.bindTexture(gl.TEXTURE_2D,tex)
  gl.texStorage2D(gl.TEXTURE_2D,1,gl.RGBA8,320,200)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR)
  const cream='#fff6cf',snow='#fffaff',ice='#9bd9fa',ink='#23264c'
  function rect(x,y,w,h,c){ctx.fillStyle=c;ctx.fillRect(x,y,w,h)}
  function disk(x,y,r,c){
    ctx.fillStyle=c;ctx.beginPath();ctx.arc(x,y,r,0,Math.PI*2);ctx.fill()
  }
  function poly(points,c){
    ctx.beginPath()
    for(const [x,y] of points)ctx.lineTo(x,y)
    ctx.closePath();ctx.fillStyle=c;ctx.fill()
  }
  function fir(x,y,r){
    rect(x-3,y-17,6,18,ink)
    for(let i=0;i<3;i++){
      const w=r*(1-i*.23),v=y-6-i*r*.77
      for(const [k,c] of [[1,'#135269'],[.8,ice],[.65,snow]])
        poly([[x-w*k,v-12*(1-k)],[x,v-1.95*w],[x+w*k,v-12*(1-k)]],c)
    }
  }
  const sky=ctx.createLinearGradient(0,0,0,177)
  sky.addColorStop(0,'#152553');sky.addColorStop(1,'#518dcc')
  function cottage(t){
    disk(246,43,24,cream)
    for(let j=0;j<19;j++)fir(18*j,152,9+(7*j%13))
    disk(170,689,548,ice)
    rect(162,82,17,29,'#933449')
    rect(159,78,23,6,snow)
    for(let j=0;j<4;j++){
      const f=(t*.25+j*.25)%1
      disk(170+16*f+6*Math.sin(f*5),75-58*f,5+7*f,'rgba(252,241,229,'+(.53*(1-f))+')')
    }
    rect(98,110,103,49,'#b93938')
    poly([[82,117],[150,75],[216,117]],'#812338')
    poly([[77,115],[149,68],[222,115],[207,116],[149,82],[92,116]],snow)
    disk(149,98,8,cream)
    rect(139,127,21,32,ink)
    disk(154,145,2,'#ffd059')
    for(const x of [108,170]){
      rect(x,123,21,19,'#ffce5c');rect(x+9,123,3,19,'#a94432');rect(x,131,21,2,'#a94432')
    }
    for(let j=0;j<12;j++)disk(93+j*10,115,2.1,j%2?'#ffd266':cream)
    fir(53,166,32);fir(216,162,18);fir(301,155,25)
    disk(169,695,533,snow)
    disk(259,161,19,ice);disk(259,157,18,snow);disk(259,130,14,snow)
    rect(244,139,31,6,'#e04838');rect(264,144,6,13,'#e04838')
    rect(245,116,29,5,ink);rect(250,103,19,15,ink)
    for(const x of [252,264])disk(x,129,2,ink)
    poly([[257,132],[257,137],[245,135]],'#ff962b')
    for(const y of [151,160])disk(258,y,2,ink)
  }
  let last=-1
  return (t,race=null)=>{
    const frame=race?-(2+Math.round(t*60)):Math.floor(t*12)
    if(last===frame)return
    last=frame
    if(race)ctx.drawImage(race,0,0,320,200)
    else{
    rect(0,0,320,200,sky)
    for(let j=0;j<53;j++){
      const x=(j*71+6*Math.sin(t+j)+7)%320,y=(j*109+12*t)%192
      disk(x,y,j%3?.94:1.63,'#daf3ff')
    }
    cottage(t)
    }
    gl.activeTexture(gl.TEXTURE6)
    gl.bindTexture(gl.TEXTURE_2D,tex)
    gl.texSubImage2D(gl.TEXTURE_2D,0,0,0,gl.RGBA,gl.UNSIGNED_BYTE,canvas)
  }
}

// 第一人称仍用沙发上同款手柄，两只豆豆手随握把一起抬起。
function povPad(g,id,x,y,z,press,t){
  const tilt=1.018-.083*press
  const Y=y+.064+.005*Math.sin(t*2.2)+.008*press
  joypad(g,id,[x,Y,z],Math.PI,tilt,press,true)
  for(const side of [-1,1]){
    const X=x+side*(.186-(side<0?.022*press:0))
    g.ball(X,Y-.088+(side<0?.008*press:0),z-.054,.118,.124,.128,id?'#e9c2a1':'#fff8f3')
  }
}
