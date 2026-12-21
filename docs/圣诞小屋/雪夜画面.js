'use strict'
// 场景按屏幕高度布局，滑道和碰撞统一使用雪道.js 中的米制坐标。
function snowPainter(canvas,screen=false){
  const c=canvas.getContext('2d',{alpha:false})
  const {sin,cos,PI,min,max,abs,floor}=Math
  const ink='#36253a',white='#fffdf4',ice='#b9e6ff',red='#ee3d32',gold='#ffbe3b'
  const rand=i=>{const z=sin(i*37.752+24.14)*4531.64;return z-floor(z)}
  const trail=[]
  let W,H,t=0,burst=null,lastRun=null,oldScore=0,oldStun=0,oldSaves=0
  function resize(){
    if(screen){W=canvas.width;H=canvas.height;c.lineJoin='round';c.lineCap='round';return}
    W=innerWidth;H=innerHeight
    const d=min(2,devicePixelRatio||1,2100/W)
    canvas.width=W*d;canvas.height=H*d
    c.setTransform(d,0,0,d,0,0)
    c.lineJoin='round';c.lineCap='round'
  }
  resize()
  function at(x,y,scale=1,angle=0){c.save();c.translate(x,y);c.rotate(angle);c.scale(scale,scale)}
  function end(){c.restore()}
  function fill(col,border,line=1){
    if(col){c.fillStyle=col;c.fill()}
    if(border){c.strokeStyle=border;c.lineWidth=line;c.stroke()}
  }
  function oval(x,y,w,h,col,stroke,n,a=0){
    c.beginPath();c.ellipse(x,y,w,h,a,0,2*PI);fill(col,stroke,n)
  }
  function rect(x,y,w,h,col,r=0,stroke,n){
    c.beginPath();c.roundRect(x,y,w,h,r);fill(col,stroke,n)
  }
  function path(points,col,border,line){
    c.beginPath();c.moveTo(points[0],points[1])
    for(let j=2;j<points.length;j+=2)c.lineTo(points[j],points[j+1])
    if(col)c.closePath()
    fill(col,border,line)
  }
  function gradient(top,bottom,...colors){
    const g=c.createLinearGradient(0,top,0,bottom)
    colors.forEach((col,i)=>g.addColorStop(i/(colors.length-1),col))
    return g
  }
  function glow(x,y,r,color){
    const g=c.createRadialGradient(x,y,0,x,y,r)
    g.addColorStop(0,color);g.addColorStop(1,color.slice(0,7)+'00')
    oval(x,y,r,r,g)
  }
  function star(x,y,r,col){
    const p=[]
    for(let j=0;j<10;j++){
      const a=j*PI/5,d=r*(j%2?.45:1)
      p.push(x+d*sin(a),y-d*cos(a))
    }
    path(p,col)
  }
  function pineTree(x,y,h,style,lights=false){
    at(x,y,h/100)
    const trunk=['#526597','#284774','#153657'][style]
    rect(-3,-43,6,43,trunk)
    for(let k=0;k<3;k++){
      const w=26-6*k,b=-9-22*k
      c.beginPath();c.moveTo(0,b-53);c.quadraticCurveTo(w*.46,b-19,w,b)
      c.quadraticCurveTo(w*.4,b+5,0,b+1);c.quadraticCurveTo(-w*.5,b+6,-w,b)
      c.quadraticCurveTo(-w*.45,b-19,0,b-53)
      fill(trunk)
      if(!style)continue
      c.beginPath();c.moveTo(0,b-53)
      c.quadraticCurveTo(w*.32,b-32,w*.87,b-9)
      c.quadraticCurveTo(w*.41,b-6,w*.21,b-10)
      c.quadraticCurveTo(0,b+1,-w*.32,b-9)
      c.quadraticCurveTo(-w,b-3,-w*.97,b-9)
      c.quadraticCurveTo(-w*.42,b-26,0,b-53)
      fill(style===2?'#e8f8ff':'#90bbeb')
      if(lights)for(let j=-2;j<3;j++)oval(j*w*.365,b-1-j*j*.82,1.48,1.48,(j+k)%2?gold:'#ff6156')
    }
    if(lights)star(0,-106,6,'#ffe76a')
    end()
  }
  function house(x,y,scale,festive){
    at(x,y,scale)
    rect(-62,-79,126,80,'#78405b')
    for(let i=0;i<7;i++)rect(-63,-71+i*10,128,8,i%2?'#b0594b':'#934752',1)
    rect(27,-116,18,42,'#874656');rect(24,-121,24,8,white,4)
    for(let j=0;j<4;j++){
      const f=(j*.25+t*.21)%1
      oval(36+f*31,-126-45*f,7+f*10,7+f*8,'rgba(236,239,255,'+(1-f)*.44+')')
    }
    path([-77,-71,0,-131,77,-71],'#592e4d')
    path([-66,-71,0,-117,66,-71],'#aa5143')
    path([-78,-73,0,-130,78,-73],null,'#99b9e2',16)
    path([-78,-79,0,-135,78,-79],null,white,13)
    rect(-15,-44,30,44,'#3b324c',5);oval(9,-19,2,2,gold)
    for(const a of [-40,0,40]){
      const b=a?-38:-88
      rect(a-12,b-14,24,28,'#ffac46',5,'#513552',3)
      glow(a,b,45,'#ffbb4977')
      rect(a-10,b-12,20,24,'#ffeaa0',3)
      rect(a-1,b-12,2,24,'#c87340');rect(a-10,b-2,20,3,'#c87340')
    }
    if(festive)for(let i=0;i<15;i++)oval(-68+i*9.7,-66+6*abs(sin(i*PI/7)),2.6,2.6,[red,'#ffd352','#68efdf'][i%3])
    oval(0,-1,83,7,ice)
    end()
  }
  function skyline(x,title){
    const palettes=[['#121f4c','#334b91','#a78eb3','#ffbb91'],['#141c46','#24578c','#50abb7','#b3e8d3'],['#241847','#573977','#da7888','#ffcc8e']]
    const cycle=max(0,min(2,(x-257)/300)),mix=min(1,(cycle%1)*7)
    rect(0,0,W,H,gradient(0,H*.7,...palettes[floor(cycle)]))
    if(mix>0){
      c.globalAlpha=mix
      rect(0,0,W,H,gradient(0,H*.7,...palettes[floor(cycle)+1]))
      c.globalAlpha=1
    }
    const moonX=W*.79,moonY=H*(W<H&&title?.428:.211),r=min(W,H)*.079
    glow(moonX,moonY,r*3.45,'#ffefa96e')
    oval(moonX,moonY,r,r,'#fff5cb')
    for(const [a,b,size] of [[.42,.44,.18],[-.08,-.48,.11],[.59,.04,.08],[-.56,.44,.08]])oval(moonX+a*r,moonY+b*r,r*size,r*size,'#ffecbe')
    for(let j=0;j<94;j++){
      const a=W*rand(j),b=H*.49*rand(-j-12),d=.5+rand(j+79)
      if((a-moonX)**2+(b-moonY)**2<r*r)continue
      if(j%9===0)star(a,b,d*(2.7+.5*sin(t*2+j)),creamLight)
      else oval(a,b,d,d,'#e8fcffbc')
    }
    // 远处冰峰和两层松林采用不同视差。
    for(let k=0;k<2;k++){
      const w=H*(.52+.08*k),scroll=x*(.38+k*.52)
      for(let j=floor(scroll/w)-1;j<(scroll+W)/w+1;j++){
        const a=j*w-scroll,h=H*(.19+rand(j+k*53)*.16),b=H*(.586+.063*k)-h
        path([a-w*.95,b+h,a-w*.31,b+h*.34,a-w*.205,b+h*.37,a,b,a+w*.202,b+h*.27,a+w*.27,b+h*.22,a+w*.96,b+h,a+w,b+h+H*.06,a-w,b+h+H*.06],
          k?'#53699d':'#8682b2')
        path([a,b,a-w*.2,b+h*.372,a-w*.315,b+h*.34,a-w*.57,b+h*.61,a-w*.23,b+h*.45,a-w*.14,b+h*.466,a-w*.055,b+h*.22,a+w*.041,b+h*.33],k?'#b0d1ed':'#e0d9f6')
        path([a,b,a+w*.202,b+h*.27,a+w*.27,b+h*.22,a+w*.5,b+h*.49,a+w*.234,b+h*.39,a+w*.22,b+h*.48],k?'#7289bb':'#c5bce0')
      }
    }
    for(let k=0;k<2;k++){
      const w=H*(k?.095:.056),scroll=x*(k?4:1.9)
      for(let j=floor(scroll/w)-2;j<(scroll+W)/w+2;j++){
        const a=j*w-scroll,b=H*(.626+k*.07+.034*sin(j*.53))
        rect(a-w*.52,b-H*.032,w*1.05,H*.47,k?'#264975':'#526597')
        pineTree(a,b,H*(.085+k*.032+.138*rand(j+282*k)),k)
        if(k&&((j%9)+9)%9===3)house(a,b,H*.00102,true)
      }
    }
  }
  const creamLight='#ffeec0'
  function bell(x,y,r){
    at(x,y,r/12,.14*sin(t*6+x*.012))
    glow(0,0,27,'#ffcf564d')
    oval(0,-9,3.6,4.5,null,'#ffcd38',2.8)
    oval(0,8,4,4,'#a96024')
    c.beginPath();c.moveTo(-11,7);c.quadraticCurveTo(-7,1,-7,-4)
    c.bezierCurveTo(-7,-12,7,-12,7,-4);c.quadraticCurveTo(7,2,11,7)
    fill('#ffc337','#974526',1.7)
    rect(-11,5,22,4,'#ffda48',2,'#b35826',1)
    oval(-3,-3,2,4,white,null,0,.28)
    end()
  }
  // Bobo 的头和身体一起围绕脚下的雪板转，起伏时只屈膝。围巾按风速摆动。
  function skier(x,y,size,angle,stun,bend,nobi=false){
    const wool=nobi?'#008a84':'#fc5141'
    at(x,y,size/120,angle)
    c.lineWidth=3
    for(let i=0;i<2;i++){
      at(i*11-6,-9+i*6)
      c.beginPath();c.moveTo(-63,-2);c.quadraticCurveTo(51,1,60,-4);c.quadraticCurveTo(67,-7,68,-12)
      c.lineTo(73,-11);c.quadraticCurveTo(76,-1,58,3);c.lineTo(-63,3);c.closePath()
      fill(i?red:'#146776',ink,2.4)
      path([-59,-1,-4,-1],null,creamLight,1.6)
      rect(-28+23*i,-14,26,11,'#243d52',5,ink,1.8)
      end()
    }
    at(0,bend*4)
    oval(-10,-32,32,22,'#179486',ink,2.9)
    oval(-38,-27,9,9,white,ink,2)
    rect(-30,-27,38,5,'#ffb54c',2)
    const d=8*sin(t*7)
    c.beginPath();c.moveTo(-19,-47);c.bezierCurveTo(-51,-63,-64,-32+d,-93,-52+d)
    c.lineTo(-99,-39+d);c.bezierCurveTo(-69,-15+d,-57,-48,-18,-34)
    fill(red,ink,2.4)
    for(let j=0;j<3;j++)path([-93-j*2,-51+j*5+d,-101-j*2,-54+j*6+d],null,'#fb5143',3)
    path([-85,-47+d,-91,-36+d],null,creamLight,5)
    rect(-34,-53,65,18,red,8,ink,2)
    // 柔和的双瓣脸轮廓与棕色斑纹。
    at(1,-71,1,-.08)
    c.beginPath();c.moveTo(-47,4)
    c.bezierCurveTo(-57,-29,-30,-54,-6,-40)
    c.bezierCurveTo(14,-62,45,-41,45,-2)
    c.bezierCurveTo(60,27,41,32,4,32)
    c.bezierCurveTo(-33,32,-57,29,-47,4);c.closePath()
    fill(gradient(-30,33,'#fff',white,'#eee4ed'),ink,3.2)
    c.save();c.clip()
    if(!nobi)oval(26,-20,33,27,'#ddae83',null,0,.27)
    if(!nobi)oval(-20,7,12,12,'#e3ba95')
    for(const a of [-34,37]){
      oval(a,17,8,4,'#ffb9ab')
      for(const dx of [-2,2])path([a+dx-1,16,a+dx,19],null,'#f27a6a',1.5)
    }
    for(const a of [-16,28]){
      if(stun)path([a-4,5,a+3,9,a-4,13],null,ink,3)
      else if(t%3.6<.12)path([a-4,9,a+4,9],null,ink,3)
      else oval(a,8,3.4,3.9,'#2c1b29')
    }
    c.beginPath();c.moveTo(0,17);c.quadraticCurveTo(4,22,8,17);c.quadraticCurveTo(12,22,16,17)
    fill(null,'#9a484b',2.6)
    end()
    at(-6,-31,1,-.095)
    c.beginPath();c.moveTo(-43,0);c.bezierCurveTo(-44,-38,-19,-46,11,-34);c.quadraticCurveTo(34,-28,39,-1)
    fill(nobi?'#206a76':'#db3437',ink,2.8)
    for(let i=-3;i<=3;i++)path([i*11,-3,i*9,-20],null,nobi?'#104458':'#af2937',2)
    oval(-23,-37,13,12,white,ink,2.5)
    rect(-48,-11,93,21,wool,9,ink,2.6)
    for(let j=-3;j<=3;j++)path([j*12-4,2,j*12,-3,j*12+4,2],null,'#ffe1a1',2.8)
    end()
    end()
    oval(-26,-33,10,8,nobi?white:'#f3d0ae',ink,2.1)
    oval(23,-32,9,8,nobi?white:'#f3d0ae',ink,2.1)
    end();end()
  }
  function coin(x,y,r,offset){
    at(x,y,r/14)
    const spin=cos(4*t+offset)
    glow(0,0,24,'#ffe48773')
    c.scale(.36+.64*abs(spin),1)
    oval(1,1,14,14,'#ae511a','#913f27',1.45)
    oval(0,-1,13,13,'#ffe87c','#ffcb38',1.5)
    oval(0,-1,10,10,'#f59a1f','#b86218',1.1)
    star(0,-.5,8.7,'#b96519')
    star(0,-2,8.3,'#fff6ac')
    oval(-6,-10,3.9,1.4,white,null,0,-.51)
    end()
  }
  function obstacle(it,x,y,u){
    if(it.type==='coin'){coin(x,y,u*.423,it.x*.085);return}
    if(it.type==='bell'){bell(x,y,u*.41);return}
    if(it.type==='boost'){
      at(x,y,u/30)
      glow(0,0,38,'#40fffab9')
      for(const dx of [-8,5])path([dx-6,-11,dx+3,0,dx-6,11],null,'#096387',9)
      for(const dx of [-8,5])path([dx-6,-11,dx+3,0,dx-6,11],null,'#85ffea',5)
      end();return
    }
    at(x,y,u/30)
    // 危险物前的短旗，和可收集的金色铃铛区分。
    rect(8,-44,3,31,'#95344a')
    path([10,-45,28,-38,10,-31],red,white,1.4)
    oval(0,0,27,4,'#6389b494')
    if(it.type==='rock'){
      path([-20,0,-16,-20,-3,-30,13,-26,20,-12,21,0],'#42466a',ink,2)
      path([-16,-18,-3,-28,11,-25,6,-9,-9,-6],'#697ca3')
      path([-18,-18,-6,-32,12,-29,18,-18,4,-19,-2,-15,-6,-21],white)
    }else{
      rect(-22,-24,44,24,'#ad5238',8,ink,2)
      rect(-17,-15,34,4,'#6d3531',2)
      oval(-16,-12,8,12,'#eaa566',ink,2)
      oval(-16,-12,4,6,null,'#b67139',2)
      rect(-20,-28,41,7,white,4)
    }
    end()
  }
  function paint(run,title,dt,partner=null){
    if(!screen&&(W!==innerWidth||H!==innerHeight))resize()
    t=screen?run.time:t+dt
    const narrow=W/H<1,scale=min(W,H)
    const u=min(H/18,W/(narrow?33:39))
    const scroll=title?t*5:run.x
    const ground=snowHeight(scroll)
    const px=W*(title?(narrow?.54:.685):partner?.465:.253)
    const py=H*(title?(narrow?.805:.728):.609)
    const base=py-(title?0:(ground-run.y)*u*.51)
    const hill=x=>title?py+(x-px)*.147+scale*.017*sin((x-px)*5/W):base+(snowHeight(scroll+(x-px)/u)-run.y)*u
    skyline(scroll,title)
    // 雪道两侧的景物与坡度同步，终点是一间亮着灯的小屋。
    const step=title?W*.24:u*9
    for(let j=floor((scroll*u-px)/step)-1;j<(scroll*u+W)/step+1;j++){
      const x=px+j*step-scroll*u
      if(!title&&abs(j*step/u-run.length)<6)continue
      if(title&&abs(x-px)<scale*.22)continue
      pineTree(x,hill(x)+.01*scale,scale*(.17+.25*rand(j)),2,j%3===0)
    }
    if(!title){
      const endX=px+(run.length-scroll)*u
      if(endX<W+u*9){
        house(endX+u*2.2,hill(endX),u*.077,true)
        const h=hill(endX)
        rect(endX-3,h-u*5,6,u*5,red)
        rect(endX-1,h-u*5,u*3.9,u*1.31,red,3)
        for(let k=0;k<6;k++)for(let j=0;j<2;j++)if((k+j)%2===0)
          rect(endX+k*u*.64,h-u*5+j*u*.64,u*.64,u*.64,white)
      }
    }
    c.beginPath();c.moveTo(-4,H)
    for(let i=-4;i<=W+5;i+=4)c.lineTo(i,hill(i))
    c.lineTo(W+5,H);c.closePath()
    fill(gradient(H*.55,H,'#b9daef','#f5fcff','#b0defa'))
    c.save();c.clip()
    for(let j=0;j<110;j++){
      const x=(rand(j+196)*W-scroll*u%(W+80)+W+80)%(W+80)
      const y=hill(x)+scale*(.053+.34*rand(j-160))
      path([x,y,x+rand(j)*scale*.06,y+2],null,'#ffffffaa',1.5)
    }
    end()
    c.beginPath()
    for(let i=-4;i<=W+5;i+=4)c.lineTo(i,hill(i))
    fill(null,'#8fc9eb',scale*.036);fill(null,'#f5fcff',scale*.025)
    if(!title){
      for(const it of run.items){
        const x=px+(it.x-scroll)*u
        if(!it.taken&&x>-u&&x<W+u)obstacle(it,x,base+(it.y-run.y)*u,max(17,u))
      }
      const edge=px-Math.min(run.gap*u,(run.gap*.023+.31)*px+u*.85)
      if(edge>-u*3){
        const size=max(u,H*.039)
        for(let j=0;j<28;j++){
          const f=(t*1.24+rand(j))%1
          oval(edge+size*2*rand(j+8)-size*f*2,hill(edge)-size*(.7+f*rand(j+1)*5),size*.112*(1-f),size*.112*(1-f),white)
        }
        for(let i=0;i<11;i++){
          const x=edge-size*(i*.48+.26*sin(t*9+i))
          const y=hill(x)-size*(i%3+.5)
          oval(x,y,1.85*size,(2+i*.19)*size,i%2?'#91bce0':'#cce9ff')
          oval(x+size*.18,y-size*.47,1.61*size,(1.54+i*.18)*size,i%2?'#bbdfff':'#f5fcff')
        }
      }
    }
    const size=title?min(H*.37,W*.44):partner?u*3.38:max(u*2.65,42)
    const y=title?py:base
    oval(px,hill(px)+3,size*.56,size*.067,'#375c8a48')
    if(title||run.grounded){
      for(let j=0;j<30;j++){
        const f=(t*1.8+rand(j))%1
        const x=px-(.35+f*.87)*size
        oval(x,hill(x)-f*size*rand(-15-j)*.36,1+size*.036*(1-f),1+size*.032*(1-f),white)
      }
    }
    if(!title&&run.aurora){
      // 拖尾沿着最近的板底轨迹走，暂停和重开都不跨局连线。
      if(run!==lastRun)trail.length=0
      if(!trail.length||run.time>trail.at(-1).time)trail.push({x:run.x,y:run.y,time:run.time})
      while(trail.length&&run.time-trail[0].time>.44)trail.shift()
      for(const [k,col] of ['#8759cb','#49bafc','#33dfc5'].entries()){
        c.beginPath()
        for(const v of trail)c.lineTo(px+(v.x-scroll)*u-size*.23,base+(v.y-run.y)*u-size*(.06+.057*k))
        fill(null,col+'bf',max(2,size*.064))
      }
      for(const v of trail){
        if(floor(v.time*62)%5===0)star(px+(v.x-scroll)*u-size*.23,base+(v.y-run.y)*u-size*.145,3.4,white)
      }
    }
    if(!title&&run.shield){
      const r=size*.76,cy=y-size*.56
      oval(px,cy,r,r,'#7ff8ff25','#fff5b6',max(1.6,size*.034))
      oval(px,cy,r*.954,r*.954,null,'#46d7d6',max(1,size*.018))
      for(let j=0;j<3;j++){
        const a=t*2+j*PI*2/3
        star(px+r*cos(a),cy+r*sin(a),size*.115,gold)
        star(px+r*cos(a),cy+r*sin(a),size*.072,white)
      }
    }
    if(partner){
      const dx=px-Math.max(size*1.27,(run.x-partner.x)*u)
      const dy=hill(dx)-(snowHeight(partner.x)-partner.y)*u
      const radius=partner.grounded?0:size*.52
      oval(dx,hill(dx)+2,size*.51,size*.055,'#385b9038')
      skier(dx-sin(partner.angle)*radius,dy+(cos(partner.angle)-1)*radius,size,partner.angle,false,.4,true)
    }
    const angle=title?.163:run.angle+(run.stun?.23*sin(run.stun*31):0)
    // 空中绕身体中心转动，落地时再以板底为支点。
    const flip=!title&&!run.grounded?size*.52:0
    skier(px-sin(angle)*flip,y+(cos(angle)-1)*flip,size,angle,!title&&run.stun>0,.5+.5*sin(t*7),!!run.nobi)
    if(title||run!==lastRun){
      oldScore=0;oldStun=0;oldSaves=0;burst=null;lastRun=run
    }
    if(!title&&!screen){
      if(run.score>oldScore||run.stun>oldStun||run.saves>oldSaves){
        const hit=run.stun>oldStun
        burst={born:t,hit,label:run.saves>oldSaves?'守住啦！':hit?'哎呀！':'+'+(run.score-oldScore)}
      }
      oldScore=run.score;oldStun=run.stun;oldSaves=run.saves
      if(burst&&t-burst.born<.68){
        const a=(t-burst.born)/.68
        c.globalAlpha=1-a*a
        for(let j=0;j<10;j++){
          const r=size*(.52+.77*a),dx=cos(j*.628)*r,dy=sin(j*.628)*r+.6*a*a*size
          star(px+dx-.47*size*a,y-size*.7+dy,3.5+size*.035,burst.hit?white:gold)
        }
        c.font='900 '+max(17,size*.33)+'px sans-serif';c.textAlign='center'
        c.lineWidth=4;c.strokeStyle=ink;c.fillStyle=burst.hit?white:'#ffdf58'
        const yy=y-size*(1.58+.59*a)
        c.strokeText(burst.label,px,yy);c.fillText(burst.label,px,yy)
        c.globalAlpha=1
      }
    }
    if(screen&&run.status==='won'){
      for(let j=0;j<12;j++)star(W*rand(j+52),H*(.1+rand(j+18)*.3),5+rand(j)*6,gold)
    }
    for(let j=0;j<96;j++){
      const r=rand(j+317),x=(rand(57+j)*W+W-(scroll*(2+8*r)+t*7)%W)%W
      const y=(rand(86+j)*H+t*(11+29*r))%H
      oval(x,y,.72+r*1.4,.72+r*1.4,'#ffffffa1')
    }
  }
  return paint
}
