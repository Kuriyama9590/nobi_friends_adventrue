// 街坊拥有连续的圆脸与单弧头顶，双瓣头冠留给四位主角。
// 色块沿头部曲面延伸，手绘五官只投射到脸前，侧面与背面共用一张网格。
const villagers06=[
  ['栗色小熊','#c68762','#81523d','#406e61',1.045],
  ['赤狐','#f2964c','#653d34','#4f8079',.98],
  ['三花猫','#fff5e7','#544344','#ab4350',.94],
  ['大熊猫','#fff9ef','#3f3941','#c6544b',1.035],
  ['垂耳犬','#f6d397','#82432d','#365d81',1],
  ['花栗鼠','#d49659','#8f4a2d','#af4733',.87]
]
function animalSurfaces06(shapes,ranges,quad,finish){
  // [高度、横半径、纵半径、向外偏移、向前偏移]
  // 单峰截面，从下颌到头顶保持平滑，不复用主角的颊峰和耳冠。
  const cheeks=Array.from({length:21},(_,i)=>{
    const a=Math.PI*(i/20-.5),r=Math.cos(a)
    return [7+65*Math.sin(a),83*r*(1-.086*Math.sin(a)),78*r]
  })
  const belly=[[-31,0,0],[-31,23,17],[-31,41,30],[-28.6,52,37],[-19,58,42],[-5,60,44],[18,59,41],[28,47,34],[35,23,19],[37,0,0]]
  function loft(name,path,count,steps,depth=1){
    shapes[name]=ranges.length
    const last=path.length-1
    function point(t,a){
      const i=Math.min(last-1,Math.floor(t)),u=t-i
      function sample(j){
        const p=k=>path[Math.max(0,Math.min(last,k))][j]||0
        const A=p(i-1),B=p(i),C=p(i+1),D=p(i+2)
        return B+.5*u*(C-A+u*(2*A-5*B+4*C-D+u*(3*(B-C)+D-A)))
      }
      const y=sample(0),x=sample(1)*Math.sin(a)+sample(3)
      let z=sample(2)*Math.cos(a)*depth+sample(4)
      if(name==='cheek'){
        z*=z<0?.935:1
        if(z>0)z+=Math.min(1,z/60)*(4*Math.exp(-(((y+23)/20)**2))-1.8*Math.exp(-(((y-18)/20)**2)))
      }
      return [x*.01,y*.01,z*.01]
    }
    const rows=[]
    for(let i=0;i<=last*steps;i++){
      const t=i/steps,row=[]
      for(let j=0;j<count;j++){
        const a=j*Math.PI*2/count,p=point(t,a)
        const sub=(l,r)=>l.map((v,k)=>v-r[k])
        const A=sub(point(t,a+.01),point(t,a-.01))
        const B=sub(point(Math.min(last,t+.01),a),point(Math.max(0,t-.01),a))
        const normal=[0,1,2].map(k=>A[(k+1)%3]*B[(k+2)%3]-A[(k+2)%3]*B[(k+1)%3])
        const mag=Math.hypot(...normal)
        row.push([...p,...(mag>1e-9?normal.map(v=>v/mag):[0,t?1:-1,0])])
      }
      rows.push(row)
    }
    for(let i=1;i<rows.length;i++)for(let j=0;j<count;j++){
      const a=rows[i-1],b=rows[i],k=(j+1)%count
      quad(a[j],a[k],b[k],b[j])
    }
    finish()
  }
  loft('cheek',cheeks,44,2,.84)
  loft('belly',belly,28,2,.88)
  for(const side of [-1,1]){
    const ear=(name,path)=>loft(name+side,path.map(([y,w,d,x,z])=>[y,w,d,x*side,z]),24,3)
    ear('point',[[20,0,0,50,0],[30,28,18,51,-1],[46,31,21,53,0],[62,23,16,60,0],[76,14,10,68,1],[85,8,6,72,1],[88,0,0,73,1]])
    ear('flap',[[-22,0,0,82,25],[-19,13,13,83,23],[-8,21,19,85,23],[11,22,21,84,22],[32,21,21,79,21],[48,18,16,69,18],[55,11,11,62,14],[57,0,0,57,12]])
  }
  loft('plume',[[0,0,0,0,0],[5,17,15,5,-5],[19,25,24,23,-16],[40,33,28,39,-25],[68,30,24,43,-24],[87,19,19,42,-16],[105,7,8,36,-6],[110,0,0,33,-3]],24,3)
  loft('curl',[[0,0,0],[3,17,15,9,-3],[14,33,26,27,-12],[34,40,31,44,-21],[65,40,31,56,-28],[89,31,30,49,-25],[100,21,24,36,-19],[105,0,0,30,-14]],24,3)
  loft('kittenTail',[[0,0,0],[4,14,14,17,-3],[11,13,14,51,-6],[20,13,13,77,1],[37,12,13,91,11],[54,12,12,92,20],[68,12,12,84,23],[73,9,9,78,23],[76,0,0,74,22]],20,4)
}
// 一套笔触对应睁眼、眨眼两帧，不随相机转动。
function villagerInk06(){
  const sheet=document.createElement('canvas'),c=sheet.getContext('2d')
  sheet.width=1536;sheet.height=2048
  const ink='#24181d'
  for(let k=0;k<12;k++){
    const id=k%6
    c.setTransform(2.56,0,0,2.56,256+k%3*512,256+Math.floor(k/3)*512)
    c.lineCap='round';c.lineJoin='round'
    function oval(x,y,w,h,col,tilt=0){
      c.fillStyle=col;c.beginPath();c.ellipse(x,y,w,h,tilt,0,Math.PI*2);c.fill()
    }
    function pen(col,width,joints){
      c.strokeStyle=col;c.lineWidth=width;c.beginPath();c.moveTo(...joints[0])
      for(const a of joints.slice(1))a.length===2?c.lineTo(...a):c.bezierCurveTo(...a)
      c.stroke()
    }
    // 每种街坊有独立的眼口笔触。只共用画布和坐标系。
    const cocoa='#492829'
    function fill(col,points){
      c.fillStyle=col;c.beginPath();c.moveTo(...points[0])
      for(const p of points.slice(1))p.length===2?c.lineTo(...p):c.bezierCurveTo(...p)
      c.closePath();c.fill()
    }
    if(id===0)oval(0,16,28,23,'#ffdeaa')
    if(id===4){
      oval(0,15,29,20,'#fff0cc')
      for(const s of [-1,1])for(const [u,v] of [[15,15],[21,13],[19,20]])oval(s*u,v,1.55,1.42,'#b98251')
    }
    for(const s of [-1,1]){
      const x=[34,36,33,31,34,33][id]*s
      if(id===3)oval(x+2*s,3,21,24,'#43363d',-.49*s)
      if(id!==2&&id!==3)oval(56*s,17,10,5,'#ef735344',-.17*s)
      if(k>=6){
        pen(id===3?'#ffedc6':ink,3.4,[[x-8,3],[x-5,8,x+5,8,x+8,3]])
      }else if(id===0){
        pen(cocoa,4.6,[[x-9,4],[x-6,-9,x+5,-9,x+9,4]])
        pen('#82462d',3.6,[[x-4,-15],[x+3,-16]])
      }else if(id===1){
        // 狐狸的眼尾向外扬。
        pen('#54291d',4.5,[[x-10*s,6],[x-3*s,8,x+6*s,5,x+13*s,-4]])
        pen('#fff3cb',4.9,[[x-4*s,-9],[x+4*s,-12]])
      }else if(id===2){
        const lid=[[x-13*s,4],[x-13*s,-8,x-1*s,-14,x+14*s,-8],[x+12*s,12,x-6*s,16,x-13*s,4]]
        fill('#8bcc97',lid);pen('#453039',2.6,lid)
        oval(x-1,0,3.65,9,'#213136');oval(x-4,-4,2.65,2.65,'#fffde0')
      }else if(id===3){
        oval(x,1,8.2,9.8,'#181924');oval(x-2,-2,3,2.9,'#fffbee')
      }else if(id===4){
        oval(x,0,7.8,11.35,'#5e3529');oval(x,-1,5.6,9.8,'#301d22')
        oval(x-2,-5,2.42,2.61,'#fffcde')
        pen('#945336',3.6,[[x-6,-18],[x-4,-21,x+4,-21,x+6,-18]])
      }else{
        oval(x,2,6.2,7.4,cocoa);oval(x-1.8,-.8,1.9,1.94,'#fffbe8')
      }
      if(id===2)for(const j of [-1,1])pen('#653932',2.35,[[s*51,15+j*3],[s*72,14+j*7]])
    }
    if(id===0){
      oval(0,8,9,6.2,cocoa)
      fill('#6e3328',[[-11,20],[11,20],[9,34,-9,34,-11,20]])
      oval(0,27,5,2.7,'#fc9990')
    }else if(id===1){
      fill('#402225',[[-8,9],[8,9],[4,16,-4,16,-8,9]])
      pen('#844022',3.4,[[-9,19],[-2,24,10,25,15,16]])
    }else if(id===2){
      fill('#c7675c',[[-6,9],[6,9],[0,15]])
      pen('#553232',2.91,[[-8,19],[-3,23,7,22,10,17]])
    }else if(id===3){
      oval(0,8,7.3,4.6,ink);oval(0,21,4.4,5.7,'#6d4239')
    }else if(id===4){
      fill('#462626',[[-10,5],[-6,1,7,1,10,5],[7,16,-7,16,-10,5]])
      fill('#6f342c',[[-13,20],[13,20],[10,35,-10,35,-13,20]])
      fill('#fa8c83',[[-7,24],[7,24],[9,43,-9,43,-7,24]])
      pen('#d06c67',1.4,[[0,25],[0,29]])
      pen('#60322d',3,[[-14,18],[-10,22,10,22,14,18]])
    }else{
      oval(0,10,5.2,3.6,'#743a32')
      fill('#753829',[[-11,18],[11,18],[10,32,-10,32,-11,18]])
      for(const x of [-5.7,.55])c.fillStyle='#fffceb',c.fillRect(x,18,5.2,8.8)
    }

  }
  return sheet
}

// 局部长度按原画的 100 单位归一。轮廓壳只绘背面，耳朵随头朝向。
function resident06(g,actor,t,eye,rest=false){
  const {x,z,a,n,step,pace}=actor
  const id=n%6
  const [,coat,trim,scarf,size]=villagers06[id]
  const k=.64*size*(n>=6&&n%3===0?.9:1),near=Math.hypot(x-eye[0],z-eye[2])<18
  const stride=Math.sin(step)*pace,bob=rest?0:.044*Math.abs(stride)+.009*Math.sin(2.7*t+n)
  const dir=rest?a:a+(actor.look||0)+.085*Math.sin(1.39*t+1.7*n)+.055*stride
  const body=frame(g,x,z,a),head=frame(g,x,z,dir)
  const Y=.032,dy=1.095+bob
  function shape(f,name,u,v,w,sx,sy,sz,col,angle=0,tilt=0,ink=true){
    function paint(c){
      const args=[u*k,Y+v*k,w*k,sx*k,sy*k,sz*k,c,angle,tilt]
      if(name==='ball')f.ball(...args)
      else f.detail(name,...args)
    }
    if(near&&ink)paint('o#281a1b')
    paint(col[0]==='#'?'j'+col:col)
  }
  const o=(...v)=>shape(body,'ball',...v),ear=(...v)=>shape(head,'ball',...v)
  const foot=[trim,trim,'#e4a355',trim,trim,coat][id]
  const pale='#fff4df'
  const dress=['#9e4439','#336f6d','#ae454a','#52809a','#687e51','#a64632'][n%6]
  if(near)body.ball(0,.026,0,1.41*k,.011,.943*k,'#756b73')
  const tailwave=rest?0:.176*Math.sin(t*3.66+n)
  if(id===1||id===2||id===5){
    const tail=id===1?'plume':id===2?'kittenTail':'curl'
    shape(body,tail,0,.22+bob,-.378,1,1,1,(id===1?'x':id===2?'z':'y')+(id===2?'#e49c51':coat),tailwave*.68,id===2?-.21:-.484)
  }else o(rest?0:.08*Math.sin(t*4.1),.265+bob,-.403,.31,.28,.29,id===3?trim:pale)
  shape(body,'belly',0,.418+bob,0,1,.91,1,dress)
  for(const s of [-1,1]){
    const lift=Math.max(0,s*Math.cos(step))*.08*pace
    o(s*.423,.118+lift,.109+s*.177*stride,.351,.243,.411,foot,0,s*.24*stride)
    if(!actor.working)o(s*.593,.401+bob,.095-s*.143*stride,.273,.287,.256,id===2&&s===1?trim:foot)
    if(near)o(0,.333+s*.063+bob,.392,.05,.05,.04,'#f9d08b',0,0,false)
  }
  const wool=n<6||n>=18?scarf:['#ca6150','#577c96','#ce8e37','#c46b7b'][n%4]
  o(0,.55+bob,.012,1.31,.222,.968,wool)
  o(.336,.401+bob,.392,.177,.406,.089,wool,-.13,.17+.12*stride)
  if(near)for(const v of [.268,.317])o(.336,v+bob,.455,.18,.027,.044,pale,0,0,false)
  if(!actor.working&&(n%3===1||n===2)){
    const u=-.715,v=.236+bob,w=.117+.134*stride
    body.soft(k*u,Y+k*v,w*k,.322*k,.351*k,.391*k,'j#cb955e')
    body.soft(k*u,Y+k*(v+.171),w*k,.329*k,.034*k,.396*k,'j#ffe1a2')
    for(const side of [-1,1])o(u+side*.162,v,w,.016,.112,.114,'#ffdc98',0,0,false)
    if(near){
      o(u,v+.215,w-.086,.113,.296,.118,'#efac58',.1,-.427)
      o(u,v+.222,w+.064,.127,.198,.124,'#739944')
    }
  }
  let tile=id
  if(!rest&&(t+n*1.39)%(3.77+.14*id)<.145)tile+=6
  shape(head,'cheek',0,dy,.014,1,1,1,'@'+(32+tile)+coat,0,-.026+.014*stride)
  for(const s of [-1,1]){
    if(id===1||id===2){
      const c=id===2?(s<0?trim:'#ee9d50'):coat,scale=id===2?.88:1
      shape(head,'point'+s,0,dy,-.03,1,scale,1,c,0,-.041)
      shape(head,'point'+s,.222*s,dy+.238*scale,.119,.633,.605,.41,id===1?'#973f28':'#ec9585',0,-.055,false)
    }else if(id===4){
      shape(head,'flap'+s,0,dy,0,1,1,1,trim,0,.057*stride*s)
    }else{
      const x=s*(id===3?.579:.578),r=id===0?.462:id===3?.433:.351
      ear(x,dy+.482,-.031,r,r,.293,id===3?trim:coat)
      if(id!==3)ear(x,dy+.485,.078,r*.622,r*.601,.086,id===0?'#97533f':'#f6ba94',0,0,false)
    }
  }
}


// 在商店街中间绕行一圈。两端沿半圆转身，避免迎面穿过其他客人。
function walkers06(t,state){
  const cast=state.people.map(({x,z,dir,moving},n)=>{
    const phase=state.phase-1.21-n*.15
    const pace=moving?Math.min(1,Math.min(phase,5.98-phase)*6):0
    const turn=Math.min(1,Math.max(0,(state.phase-21.8)/1.84))
    return {x,z,n,pace,a:(dir===1?0:Math.PI)+Math.PI*turn*turn*(3-2*turn),step:phase*10.62}
  })
  const R=1.15,L=43.8,C=R*Math.PI,len=(L+C)*2
  for(let i=0;i<6;i++){
    const u=(t*1.042+9+i*len/6)%len
    const back=u>=L+C,h=u%(L+C),ang=Math.max(0,h-L)/R
    const a=(back?Math.PI:0)+ang
    const x=-49-R*Math.cos(a)
    const z=-9+(back?-1:1)*(-L/2+Math.min(L,h)+R*Math.sin(ang))
    cast.push({x,z,a,n:i+6,step:t*10.3+i*2.23,pace:1})
  }
  // 结伴的顾客走外圈，转弯时缩短前后差，直道上时不时偏头看看同伴。
  for(const [i,n] of [[1,18],[2,22],[3,23]]){
    const p=cast[4+i],dx=Math.cos(p.a),dz=Math.sin(p.a),gap=1.42
    const behind=.32*Math.abs(dx),glance=Math.max(0,Math.sin(t*1.12+i*5.91))**3
    p.look=-.26*glance
    cast.push({n,x:p.x-gap*dx-behind*dz,z:p.z+gap*dz-behind*dx,
      a:p.a,look:.1+.29*glance,pace:1,step:t*10.15+i*.97,with:i})
  }
  // 两侧各单向通行，换场点在隧道里和过桥后的林带。
  for(let i=0;i<6;i++){
    const side=i%2?-1:1,span=234
    const d=(t*1.16+(side===1?93:115)+Math.floor(i/2)*span/3)%span
    const along=side===1?d-97:137-d
    const approach=Math.min(1,Math.max(0,(-along-67)/10))
    const margin=(side>0?4.89:4.61)*(1-approach)+3.01*approach
    let x=along,z=26.8-side*margin,a=side*Math.PI/2
    if(x>93){
      const inset=(side>0?4.89:4.61)-1.86*Math.min(1,(x-93)/6)
      z=26.8-side*inset
      if(x>99){
        const turn=Math.min(Math.PI/2,(along-99)/12)
        x=99+(12-side*inset)*Math.sin(turn)
        z=14.8+(12-side*inset)*Math.cos(turn)-Math.max(0,along-99-6*Math.PI)
        a+=turn
      }
    }
    cast.push({x,z,a,n:12+i,pace:1,step:t*10.89+i})
  }
  return cast
}
