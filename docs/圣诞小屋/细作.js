// 窗帘和编织物用连续曲面，器皿用带内壁的旋转截面。单位网格在建场时生成一次。
function homeSurfaces(register,quad){
  const {sin,cos,PI,pow,abs}=Math,T=PI*2
  const diff=(a,b)=>a.map((v,i)=>v-b[i])
  function normal([a,b,c],[x,y,z]){
    const n=[b*z-c*y,c*x-a*z,a*y-b*x],d=Math.hypot(...n)||1
    return n.map(q=>q/d)
  }
  function grid(n,m,point){
    const e=.0001
    let row
    for(let j=0;j<=m;j++){
      const prev=row;row=[]
      for(let i=0;i<=n;i++){
        const u=i/n,v=j/m
        const a=diff(point(Math.min(1,u+e),v),point(Math.max(0,u-e),v))
        const b=diff(point(u,Math.min(1,v+e)),point(u,Math.max(0,v-e)))
        row.push([...point(u,v),...normal(a,b)])
        if(i&&j)quad(prev[i-1],prev[i],row[i],row[i-1])
      }
    }
  }
  function lathe(name,outline,n=44){
    register(name,()=>{
      const rings=outline.map(([r,h],j)=>{
        const [a,b]=outline[Math.max(j-1,0)],[c,d]=outline[Math.min(j+1,outline.length-1)]
        const len=Math.hypot(d-b,c-a)||1
        return Array.from({length:n+1},(_,i)=>{
          const x=sin(T*i/n),z=cos(T*i/n)
          const radius=Math.max(.00001,r)+(name==='plate'&&r>.385?.0055*cos(12*T*i/n):0)
          return [radius*x,h,radius*z,x*(d-b)/len,(a-c)/len,z*(d-b)/len]
        })
      })
      for(let j=1;j<rings.length;j++)for(let i=0;i<n;i++)quad(rings[j-1][i],rings[j-1][i+1],rings[j][i+1],rings[j][i])
    })
  }
  smallSurfaces(register,grid,lathe)
  register('fire',()=>grid(16,14,(u,v)=>{
    const r=.47*pow(Math.max(.00001,sin(PI*v)),.6)*(1-v*.72)
    return [r*sin(u*T),v,r*cos(u*T)+.128*sin(v*7)*v]
  }))
  // 木勺在握点建模。沿柄的拱度给锅边留出余量，勺头向上弯回盛汤的角度。
  function shaft(name,profile){
    register(name,()=>grid(28,profile.length-1,(u,v)=>{
      const j=v*(profile.length-1),i=Math.min(profile.length-2,Math.floor(j))
      const [z,y,r]=profile[i].map((a,k)=>a+(profile[i+1][k]-a)*(j-i))
      return [r*Math.sin(u*T),y+r*.81*Math.cos(u*T),z]
    }))
  }
  shaft('ladleHandle',[[-.085,0,.001],[-.081,0,.014],[-.071,0,.024],[-.05,0,.026],
    [.092,.012,.024],[.162,.024,.02],[.248,.036,.017],[.329,.036,.017],
    [.396,.026,.021],[.433,.01,.027],[.457,-.008,.032],[.468,-.019,.021],[.472,-.021,.001]])
  shaft('ladleGrip',[[.068,.01,.024],[.073,.011,.026],[.141,.02,.025],[.15,.022,.021]])
  shaft('ladleFerrule',[[.145,.021,.022],[.148,.022,.026],[.165,.024,.026],[.169,.025,.02]])
  function scoop(name,profile){
    register(name,()=>grid(56,profile.length-1,(u,v)=>{
      const j=v*(profile.length-1),i=Math.min(profile.length-2,Math.floor(j))
      const [r,y]=profile[i].map((a,k)=>a+(profile[i+1][k]-a)*(j-i))
      const z=r*.096*cos(T*u)
      return [r*.079*sin(T*u)*(1+z*.85),y*cos(.33)+z*sin(.33),ladleLength+z*cos(.33)-y*sin(.33)]
    }))
  }
  scoop('ladleCup',[[.001,-.054],[.35,-.051],[.56,-.045],[.76,-.034],[.9,-.019],
    [.98,-.006],[1,0],[.94,.002],[.84,-.012],[.69,-.023],[.48,-.03],[.22,-.034],[.001,-.035]])
  scoop('ladleLip',[[.994,-.003],[1.008,.001],[1,.005],[.97,.007],[.938,.005],[.929,.001],[.94,-.004]])
  // 底足、翻边、内釉，最高点为 .5，最低点为 -.5。
  lathe('cup',[[0,-.483],[.29,-.483],[.31,-.5],[.39,-.5],[.405,-.415],[.478,-.326],[.498,-.1],[.489,.453],[.495,.48],[.475,.5],[.445,.494],[.439,.47],[.438,-.18],[.407,-.286],[.343,-.351],[0,-.353]])
  lathe('pot',[[0,-.5],[.369,-.5],[.425,-.46],[.481,-.336],[.492,-.22],[.488,.363],[.5,.407],[.5,.46],[.48,.5],[.455,.481],[.449,.406],[.45,-.168],[.422,-.292],[.373,-.367],[0,-.367]])
  lathe('bowl',[[0,-.476],[.182,-.476],[.192,-.5],[.234,-.5],[.241,-.383],[.313,-.32],[.4,-.169],[.463,.047],[.5,.454],[.49,.5],[.474,.485],[.436,.102],[.382,-.099],[.31,-.24],[.18,-.299],[0,-.3]])
  lathe('plate',[[0,-.323],[.243,-.323],[.253,-.376],[.256,-.481],[.272,-.5],[.299,-.5],[.305,-.372],[.324,-.327],[.372,-.22],[.436,.074],[.48,.215],[.495,.32],[.495,.446],[.487,.495],[.472,.474],[.433,.344],[.394,.18],[.349,-.01],[.315,-.073],[.27,-.091],[0,-.091]],96)
  lathe('tin',[[0,-.5],[.439,-.5],[.488,-.464],[.5,-.393],[.5,.395],[.492,.451],[.46,.49],[.403,.5],[0,.5]],32)
  lathe('jam',[[0,-.5],[.4,-.5],[.475,-.447],[.494,-.379],[.494,.196],[.471,.292],[.374,.388],[.373,.5],[0,.5]],28)
  register('handle',()=>grid(24,10,(u,v)=>{
    const a=(u-.5)*PI*1.188,b=v*T
    return [(1+.168*cos(b))*.422*cos(a),(1+.167*cos(b))*.422*sin(a),.5*sin(b)]
  }))
  register('ring',()=>grid(44,8,(u,v)=>[(.471+.029*cos(v*T))*sin(u*T),.5*sin(v*T),(.471+.029*cos(v*T))*cos(u*T)]))
  // 扁柳条相邻两圈错半个节距，交替绕过直立经条。底是编满的浅椭圆盘。
  register('weft',()=>{
    for(let i=0;i<9;i++)grid(136,6,(u,v)=>{
      const a=T*u,b=T*v,y=-.427+i*.102+.047*sin(b)
      const r=.428+y*.105+.013*Math.sin(a*16+PI*i)+.009*cos(b)
      return [r*cos(a),y,r*sin(a)]
    })
  })
  register('warp',()=>{
    for(let j=0;j<32;j++)grid(18,6,(u,v)=>{
      const a=T*(j+.5)/32+.02*sin(T*v),y=u*.924-.458
      const r=.428+y*.105+.012*cos(T*v)
      return [r*cos(a),y,r*sin(a)]
    })
  })
  register('coil',()=>grid(624,6,(u,v)=>{
    const a=u*T*13,r=.013+u*.359+.014*cos(v*T)
    return [r*cos(a),-.352+.015*sin(v*T)+.004*cos(a*18),r*sin(a)]
  }))
  register('binding',()=>{
    for(const y of [-.452,.46])for(const q of [0,PI])grid(220,6,(u,v)=>{
      const a=T*u,t=a*34+q,r=.429+y*.105+.009*cos(t)+.016*cos(T*v)
      return [r*cos(a),y+.017*sin(t)+.032*sin(T*v),r*sin(a)]
    })
  })
  register('shade',()=>grid(80,8,(u,v)=>{
    const r=(.474-.213*v)*(1+.043*Math.cos(T*u*40))
    return [r*sin(T*u),v-.5,r*cos(T*u)]
  }))
  register('throw',()=>grid(44,52,(u,v)=>{
    const a=Math.min(1,v*2.6)*PI/2
    return [.5-.093*(1-Math.cos(a))-1.46*Math.max(0,v-.385),
       -.779+.79*Math.sin(a)-.021*Math.sin(PI*v)**2+.018*Math.cos(22*u),
       u-.5+.017*sin(6*v)]
  }))
  register('steam',()=>quad([-.5,-.5,0,0,0,1],[.5,-.5,0,0,0,1],[.5,.5,0,0,0,1],[-.5,.5,0,0,0,1]))
  register('wool',()=>{
    for(let j=0;j<6;j++){
      const a=j*2.4,b=j*.79
      grid(144,5,(u,v)=>{
        const t=u*8*T,h=(u-.5)*.418+.015*sin(v*T),r=Math.sqrt(.25-h*h)+.013*cos(v*T)+j*.002
        const x=cos(t)*r,z=sin(t)*r,y=h*cos(b)-z*sin(b),d=z*cos(b)+h*sin(b)
        return [x*cos(a)+d*sin(a),y,d*cos(a)-x*sin(a)]
      })
    }
  })
  register('hoop',()=>{
    for(const q of [0,PI])grid(114,7,(u,v)=>{
      const t=PI*(u*1.062-.031),a=T*v,r=.466+.007*cos(19*t+q)+.015*cos(a)
      return [r*cos(t),.425+r*1.77*sin(t),.014*sin(19*t+q)+.021*sin(a)]
    })
  })
  // 顶部五个挂点向下收在束带，再散开。下摆随褶皱高低变化。
  register('drape',()=>grid(92,44,(u,v)=>{
    const gather=Math.exp(-pow((v-.407)/.16,2)),flare=pow(1-v,3)
    const angle=T*(5*u+.085*sin(u*13+v*4)+.052*sin(21*u)*(1-v)+.03*sin(v*7))
    const w=.83+.21*flare-.417*gather
    const x=(u-.5)*w+.039*sin(v*4)*sin(u*PI)
    const y=v-.5+.014*cos(angle)*(1-v)+.021*pow(2*u-1,2)*flare
    const z=(.294*cos(angle)+.057*sin(2*angle)+.045*cos(3*angle))*(1-.47*gather)+.206*sin(PI*v*2+.65)-.17*v
    return [x,y,z]
  }))
  // 游戏角的两幅滑帘。收起时吊环靠拢，保留前后褶深和垂坠感。
  register('nookLinen',()=>grid(76,22,(u,v)=>{
    const phase=T*(6*u+.04*sin(v*4+u*6)*(1-v))
    return [u-.5,v-.5+(.012*cos(phase)-.012*sin(PI*u))*(1-v),
      .36*cos(phase)+.065*cos(phase*2)+.076*sin(v*PI*1.6)]
  }))
  // 缝边鼓起的坐垫和抱枕
  const round=(x,p)=>Math.sign(x)*pow(abs(x),p)
  register('cushion',()=>grid(40,26,(u,v)=>{
    const a=u*T,h=(v-.5)*PI,w=round(cos(h),.48)
    const rim=1-.033*Math.exp(-180*h*h)
    return [.5*round(sin(a),.445)*w*rim,.5*round(sin(h),.57),.5*round(cos(a),.445)*w*rim]
  }))
}
function drapery(g,x,y,z,w,h,col){
  const metal='m#dfa54c',side=x<6||x>10&&x<13?1:-1
  const Y=y-h*.093
  g.detail('drape',x,y,z,w,h,.328,'t'+col)
  for(let i=-2;i<=2;i++){
    g.detail('ring',x+i*w*.167,y+h*.5+.044,z-.052,.107,.026,.11,metal,1.571,1.571)
  }
  for(let i=0;i<2;i++)g.detail('ring',x,Y+i*.034,z+.04,w*.488,.036,.349,metal)
  const tx=x+side*w*.192
  g.ball(tx,Y,z+.175,.097,.099,.09,metal)
  g.soft(tx,Y-.119,z+.18,.023,.241,.023,metal)
  g.ball(tx,Y-.222,z+.18,.071,.079,.071,metal)
  for(let i=0;i<9;i++)g.ball(tx+.028*Math.sin(i*.7),Y-.315,z+.18+.026*Math.cos(i*.7),.023,.157,.023,'f#e7ae58')
}
// 纸篓与车篮也能从上方看到底；车圈的辐条在轮毂上相交。
function wickerBin(g,x,y,z,w,h,d){
  g.detail('tin',x,y+.045*h,z,.769*w,.087*h,.758*d,'k#915831')
  for(const [shape,color] of [['warp','#a66b38'],['weft','#cd8f50'],['binding','#e1ac72']])
    g.detail(shape,x,y+.5*h,z,w,h,d,'k'+color)
}
function cabinetPull(g,x,y,z,w){
  for(const d of [-1,1])g.detail('tin',x+d*.386*w,y,z,.061,.066,.061,'m#cd9453',0,1.571)
  g.detail('tin',x,y,z+.044,.035,w,.035,'m#dbaf66',1.571,1.571)
}
function ginger(g,x,y,z,r,k,decorate=false){
  g.detail('tin',x,y,z,2*r,.426*r,2*r,'i#b26a31')
  g.detail('tin',x,y+.156*r,z,r*1.93,.245*r,r*1.93,k%2?'i#d18b47':'i#e2a45c')
  for(let j=0;j<10;j++){
    const a=.6283*j+k*.538
    g.ball(x+r*.762*Math.sin(a),y+.28*r,z+r*.762*Math.cos(a),.087*r,.027*r,.087*r,'#975025')
  }
  if(!decorate)return
  const h=y+.294*r
  if(k===2){
    for(let j=0;j<5;j++)g.ball(x+.349*r*Math.sin(1.257*j),h,z+.349*r*Math.cos(1.257*j),.378*r,.122*r,.511*r,'#fff0ca',j*1.257)
    g.ball(x,h+.028*r,z,.543*r,.153*r,.528*r,'g#b52925')
  }else if(!k){
    for(let i=0;i<3;i++){
      const a=i*1.047+.17
      g.soft(x,h,z,r*.089,.058*r,1.28*r,milk,a)
      for(const d of [-1,1])for(const t of [-1,1]){
        const q=a+t*.79
        g.soft(x+d*r*(.348*Math.sin(a)+.112*Math.sin(q)),h,z+d*r*(.348*Math.cos(a)+.112*Math.cos(q)),.078*r,.069*r,.29*r,milk,q)
      }
    }
  }else for(let i=0;i<8;i++){
    const a=2.4*i,R=Math.sqrt(i)*.214*r
    g.ball(x+R*Math.cos(a),h,z+R*Math.sin(a),r*.21,r*.105,r*.177,timber,a)
  }
}
function toyCar(g,x,j,phase){
  const {s,b,o}=kit(g,4.05),col='p'+[pine,gold,cherry,'#4184a4'][j]
  s(x,.178,6.921,.515,.092,.392,'w#763d27')
  if(j<3)s(x+.278,.148,6.921,.085,.047,.058,'m#625a4b')
  for(const sign of [-1,1]){
    for(const dx of [-.143,.143]){
      const z=6.921+sign*.216
      g.detail('tin',x+dx,4.166,z,.215,.064,.215,'w#58332a',0,1.571)
      g.detail('ring',x+dx,4.166,z+.034*sign,.152,.012,.152,'m#d49a4c',0,1.571)
      o(x+dx+.044*Math.sin(phase),.116+.044*Math.cos(phase),z+.04*sign,.041,.041,.027,'m#ffcd78')
    }
    if(j){
      for(let i=0;i<3;i++)s(x,.242+i*.062,6.921+.177*sign,.472,.055,.036,col)
      for(const d of [-1,1])s(x+d*.19,.313,6.921+.201*sign,.032,.203,.021,'m#d5964b')
    }
    s(x+.236*sign,.307,6.921,.03,.212,.366,col)
  }
  if(!j){
    g.detail('tin',x-.091,4.412,6.921,.274,.369,.274,col,1.57,1.57)
    g.detail('tin',x-.273,4.406,6.921,.199,.041,.199,'m#d8a958',1.57,1.57)
    s(x+.139,.417,6.921,.208,.412,.36,col)
    for(const d of [-1,1]){
      s(x+.133,.492,6.921+d*.186,.141,.132,.026,'m#bf8c4b')
      s(x+.133,.492,6.921+d*.201,.108,.104,.019,'#29435d')
    }
    s(x+.14,.649,6.921,.294,.072,.427,'p#bd292e')
    g.detail('tin',x-.133,4.594,6.921,.107,.207,.107,'m#615144')
    g.detail('tin',x-.133,4.7,6.921,.149,.062,.149,'m#cf9456')
  }
}
