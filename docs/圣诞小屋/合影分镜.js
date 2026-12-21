'use strict'
// 只排静帧。复用小家分镜的网格、毛色、表情和关节变换。
async function photoBoard(){
  const surface=document.createElement('canvas')
  surface.width=surface.height=960
  const gl=surface.getContext('webgl2',{premultipliedAlpha:false,antialias:true})
  if(!gl)throw Error('需要支持 WebGL 2 的浏览器')
  gl.enable(gl.DEPTH_TEST)
  gl.clearColor(0,0,0,1)
  const render=await friendsPass(gl)
  const side=surface.width, pixels=new Uint8Array(side*side*4)
  const layer=document.createElement('canvas')
  layer.width=layer.height=side
  const ctx=layer.getContext('2d'),sprite=ctx.createImageData(side,side)
  const sheets=[]
  let c
  function sheet(height=360){
    const el=document.createElement('canvas')
    el.width=1600;el.height=height*2.5
    c=el.getContext('2d');c.scale(2.5,2.5)
    sheets.push(el)
  }
  function actor(id,x,y,scale,yaw=0,pose={},mirror=false){
    gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT)
    const height=[1,1,1,.75,.58][id],h=.4*height
    render([{id,x:0,y:0,z:0,yaw,story:true,...pose}],[0,h,8],[[1,0,0],[0,1,0],[0,0,1]],14/height,0)
    // 小家的着色器把轮廓与身体的 alpha 写成 0。此处反转覆盖率并还原抗锯齿边缘。
    gl.readPixels(0,0,side,side,gl.RGBA,gl.UNSIGNED_BYTE,pixels)
    for(let j=0;j<side;j++){
      let k=(side-1-j)*side*4
      for(let i=j*side*4;i<(j+1)*side*4;i+=4,k+=4){
        const a=255-pixels[i+3],gain=a?255/a:0
        for(let ch=0;ch<3;ch++)sprite.data[k+ch]=pixels[i+ch]*gain
        sprite.data[k+3]=a
      }
    }
    ctx.putImageData(sprite,0,0)
    const size=scale*height*8/7
    c.save();c.translate(x,y);if(mirror)c.scale(-1,1)
    c.drawImage(layer,-size/2,-size*.85,size,size)
    c.restore()
  }
  function rect(x,y,w,h,color,r=0){
    c.fillStyle=color;c.beginPath();c.roundRect(x,y,w,h,r);c.fill()
  }
  function oval(x,y,rx,ry,color){
    c.fillStyle=color;c.beginPath();c.ellipse(x,y,rx,ry,0,0,Math.PI*2);c.fill()
  }
  function line(color,w,...p){
    c.strokeStyle=color;c.lineWidth=w;c.lineCap='round';c.lineJoin='round'
    c.beginPath();c.moveTo(...p[0]);for(const pt of p.slice(1))c.lineTo(...pt);c.stroke()
  }
  function grad(a,b){
    const g=c.createLinearGradient(0,0,0,360)
    g.addColorStop(0,a);g.addColorStop(1,b);return g
  }
  function star(x,y,s,col='#ffe9a0'){
    c.save();c.translate(x,y);c.beginPath()
    for(let i=0;i<10;i++){
      const a=i*Math.PI/5,r=i%2?s*.5:s
      c.lineTo(Math.sin(a)*r,-Math.cos(a)*r)
    }
    c.closePath();c.fillStyle=col;c.fill();c.restore()
  }
  function bulb(x,y,r){
    const g=c.createRadialGradient(x,y,0,x,y,r*5)
    g.addColorStop(0,'#ffdc85bc');g.addColorStop(1,'#ffa33300')
    oval(x,y,r*5,r*5,g);oval(x,y,r,r,'#fff1bd')
  }
  function snow(){
    rect(0,0,640,360,grad('#162e4b','#6389a3'))
    for(let j=0;j<70;j++)oval((j*113)%640,(j*j*33+j*7)%360,j%3+1,j%3+1,'#ffffffaa')
    for(let j=0;j<10;j++){
      const x=j*78-25,y=170+Math.sin(j*12)*33
      rect(x,y,70,150,'#2f4c63')
      line('#e5eef0',9,[x-5,y],[x+35,y-26],[x+75,y])
      rect(x+15,y+14,10,17,'#ffce8a');rect(x+32,y+14,10,17,'#ffdfa8')
    }
  }
  function room(){
    rect(0,0,640,360,grad('#ab5a47','#ffdb94'))
    for(let i=0;i<25;i++)rect(i*28,0,3,270,'#ffe3b21c')
    c.save();c.beginPath();c.rect(153,0,352,229);c.clip();snow();c.restore()
    for(const x of [151,322,503])rect(x,-5,12,240,'#774139')
    rect(147,219,373,12,'#f8c78b',4)
    rect(0,242,640,118,'#a3553f')
    for(let j=0;j<4;j++)rect(0,246+j*33,640,3,'#783d32')
    oval(320,313,359,71,'#6d2c34')
    oval(320,309,352,70,'#e6bc83')
    oval(320,309,342,65,'#b6423b')
    oval(320,309,314,55,'#cc5542')
    for(let j=0;j<17;j++)star(20+j*38,312+Math.cos((j-8)*.17)*60,6)
    for(let j=0;j<3;j++){
      const r=45+j*25,y=17+j*46
      line('#204e43',8,[560-r,y+99],[560,y],[560+r,y+99],[560-r,y+99])
      c.fillStyle=['#3b7660','#286455','#215444'][j];c.fill()
      for(let i=-2;i<=2;i++)bulb(560+i*r*.35,y+85-Math.abs(i)*8,4)
    }
    star(560,23,21);rect(533,224,51,37,'#a32f38',3);rect(551,224,9,37,'#efb966')
    rect(41,184,57,75,'#205554',5);rect(60,184,11,75,'#f9cb83')
    rect(11,211,55,52,'#d35e43',4);rect(34,211,7,52,'#ffc380')
    let last=[-5,8]
    for(let j=0;j<22;j++){
      const p=[j*31,8+Math.sin(j*.3)*17+16]
      line('#482f2b',2,last,p);bulb(...p,3.7);last=p
    }
  }
  function lens(x,y,s,timer=false,stand=false){
    c.save();c.translate(x,y);c.scale(s,s)
    if(stand)line('#2b2934',7,[-43,121],[0,24],[40,121])
    rect(-58,-32,116,70,'#322936',9);rect(-54,-28,108,60,'#486063',6)
    rect(-24,-43,49,19,'#322936',6);rect(-19,-39,39,12,'#e5c392',3)
    rect(-47,-36,16,5,'#ffb783',2);rect(-54,-20,21,52,'#302e36',4)
    for(const [r,col] of [[30,'#232430'],[26,'#dcb482'],[23,'#162536'],[17,'#2a4858'],[12,'#172031']])oval(0,2,r,r,col)
    oval(-7,-5,5,4,'#f1ffff');oval(8,9,2,2,'#bdd8ff')
    oval(42,-17,4,4,timer?'#ff6643':'#ffd9a3')
    if(timer)for(let i=-1;i<=1;i++)line('#ffef99',2,[42+i*8,-27],[42+i*15,-35+Math.abs(i)*3])
    c.restore()
  }
  function group(done){
    room()
    for(const x of [138,310,482])oval(x,270,76,11,'#72233373')
    actor(1,138,278,237,done ? .44 : .06,{face:done?'laugh':'smile',roll:done?-.09:0})
    actor(0,310,258,237,done?-.1:0,{face:done?'laugh':'smile',pitch:done ? .08 : 0})
    actor(2,482,278,237,done?-.45:.26,{face:done?'beam':'smile',roll:done ? .14 : -.09})
    star(280,312,15,'#ffd68d')
    oval(435,321,47,10,'#65233073')
    actor(4,435,326,237,done?-.53:-.22,{face:done?'laugh':'smile',lift:done?24:0})
    if(done){
      oval(280,330,77,12,'#65233073')
      actor(3,280,346,227,.08,{face:'pout',sit:true,roll:-.08})
    }
  }
  function framing(){
    for(const x of [22,618])for(const y of [20,340])
      line('#fffcde',3,[x+(x<320?38:-38),y],[x,y],[x,y+(y<180?30:-30)])
  }
  function emit(name,description,section='board'){
    const figure=document.createElement('figure'),cap=document.createElement('figcaption')
    const tag=document.createElement('b'),a=document.createElement('a'),canvas=sheets.at(-1)
    tag.textContent=section==='board'?name.slice(0,2)+'　'+((sheets.length-1)*2.4).toFixed(1)+'s':name
    cap.append(tag,description);a.textContent='存 PNG';a.download=name+'.png'
    a.href=canvas.toDataURL()
    figure.append(canvas,cap,a)
    document.getElementById(section).append(figure)
  }
  sheet();group(false);framing();emit('01-取景','数一数，怎么只有四只？')
  sheet();snow()
  c.save();c.globalAlpha=.79
  actor(3,446,310,376,0,{cup:.26,lift:7},true)
  c.translate(446,265);c.scale(-1,1);lens(0,0,.84);c.restore()
  for(const x of [75,302,594])rect(x,-1,17,365,'#613537')
  rect(0,311,640,27,'#995740')
  for(const x of [394,422,580])line('#d7fffc29',11,[x,0],[x-140,310])
  for(let i=0;i<10;i++)bulb(i*68,16+19*Math.sin(i*.3),4)
  actor(2,138,478,534,.95,{look:.12})
  emit('02-玻璃','Bibi 从窗里看见了摄影师。')
  function cameraPose(x,face,roll){
    sheet();room();rect(0,0,118,360,'#683e39');rect(101,0,12,360,'#eab475')
    oval(x,332,138,19,'#55233766')
    actor(3,x,343,488,-.08,{cup:.16,lift:5,roll,face})
    lens(x-6,290,1.12)
  }
  cameraPose(306,'wow',.08)
  emit('03-挪步','“Banban，再往左一点。”　“这样？”')
  sheet();c.save();c.translate(-100,-270);c.scale(1.8,1.8);room();c.restore()
  oval(448,297,107,20,'#65233073')
  actor(4,432,310,600,-.32,{face:'beam',pitch:.16,roll:.22,cup:.05,lift:-34})
  star(292,285,34,'#ffc774')
  line('#ffebac',5,[295,236],[279,218]);line('#ffebac',5,[314,229],[312,207])
  emit('04-留位','“再往前。一直往前。”')
  sheet();room()
  actor(3,415,395,607,-.24,{roll:.08,face:'smile',pitch:.1,cup:.02,lift:18})
  lens(167,271,2.05,true,true)
  emit('05-自拍','看懂了。自拍灯闪起来。')
  sheet();room()
  for(let i=0;i<5;i++)line('#ffe4ac99',3,[20+i*13,130+i*27],[231+i*18,130+i*27])
  oval(370,313,115,17,'#55233766')
  actor(3,361,303,424,.71,{face:'laugh',step:.81,roll:-.12,lift:9})
  lens(34,235,1.53,true,true)
  emit('06-跑回来','滴、滴、滴。快一点！')
  sheet();group(true)
  emit('07-快门','它一鼓脸，大家全笑了。')
  sheet();rect(0,0,640,360,grad('#0b353a','#246055'))
  for(let i=0;i<24;i++)star(i*71%640,i*i*21%360,2+i%4,'#ffe5a282')
  c.save();c.translate(321,128);c.rotate(-.065)
  rect(-192,-108,392,236,'#051e2255',3);rect(-196,-112,392,236,'#fff5dd',3)
  c.drawImage(sheets[6],-184,-101,368,207)
  rect(-49,-121,98,23,'#e9ba7bd9');c.restore()
  c.fillStyle='#fff2d0';c.textAlign='center';c.font='bold 38px "Microsoft YaHei"';c.fillText('今晚，挤一挤',320,303)
  c.font='16px "Microsoft YaHei"';c.fillText('诺比小兔和朋友们的冒险　·　圣诞特辑',320,337)
  emit('08-合影','这一次，摄影师也在。')
  // 镜 03 单独试片。眼形用同一组常态表情，旧版 wow 的豆豆眼留在分镜中。
  cameraPose(346,'smile',0)
  emit('03A-认真听','首帧','expressions')
  cameraPose(274,'puzzled',.19)
  emit('03B-歪头问','尾帧','expressions')
  sheet(208)
  rect(0,0,640,208,'#fff9ee')
  for(const [i,face] of ['smile','blink','puzzled'].entries()){
    const x=107+i*213
    c.save()
    c.beginPath();c.rect(x-104,0,208,208);c.clip()
    rect(x-104,0,208,208,grad('#d4e5e2','#fff6e2'))
    actor(3,x,229,342,-.08,{face,roll:i===2 ? .16 : 0})
    c.restore()
  }
  emit('03C-表情对照','认真听、眨眼、歪头问','expressions')
  function studio(){
    sheet();rect(0,0,640,360,grad('#d9e6e1','#fbf6eb'))
  }
  studio()
  for(const [id,x] of [80,221,362,488,581].entries()){
    oval(x,242,[58,58,58,45,29][id],6,'#96766240')
    actor(id,x,247,189)
  }
  emit('五人比例','同一地面，同一机位','refs')
  for(const [id,data] of friendsData.entries()){
    studio()
    const scale=[243,243,233,312,405][id]
    for(const [i,yaw] of [0,.85,-1.57].entries()){
      const x=113+i*209
      oval(x,282,id===4?58:78,9,'#96766235')
      actor(id,x,290,scale,yaw)
    }
    emit(data.name,'正面、斜侧与侧面','refs')
  }
  if(gl.getError()!==gl.NO_ERROR||gl.isContextLost())throw Error('绘制未完成，请重载页面')
  document.querySelector('#note').textContent='每格一小节。先看窗户，再看地毯。画面用现有立体模型排演，背景和相机是示意道具。'
}
photoBoard().catch(e=>{document.querySelector('#note').textContent=e.message;console.error(e)})
