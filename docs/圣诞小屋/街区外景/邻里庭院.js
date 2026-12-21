// 主宅与邻居沿用同一套住宅外观。只在绘制外景时筛去旧路带和原址店铺。
function surroundings06(g){
  const {box:b}=g
  // 南排向南平移 6 米。C、D 院界是旧商店地块的左右边界。
  for(const id of ['N','W','E'])buildNeighbors(g,id)
  const shifted={}
  for(const key of ['box','soft','ball','gable','cone']){
    shifted[key]=(x,y,z,...args)=>{
      if(x>0&&x<12||z<26.46||key==='cone'&&x>=0&&x<=12)return
      if((x===-.17||x===12.17)&&z<37)return
      g[key](x,y,z+6,...args)
    }
  }
  buildNeighbors(shifted,'S')
  for(const [x,z] of [[-28,-18],[-22,-19],[43,-16],[51,-18],[-24,-23],[2,36],[10,36],[2,41],[10,41],[2,47],[10,47],[1.12,60.77],[10.88,60.77],[41,56],[56,57],[-44,60],[-30,60]]){
    smallFir(g,x,z,3.87+.66*Math.sin(x*z))
  }
  for(let i=0;i<7;i++)smallFir(g,56.6,-8+4.38*i,4.6+.52*Math.cos(i))
  for(let j=0;j<2;j++)bench06(frame(g,2.7+6.6*j,55.1,j?-1.571:1.571),0,0)
  for(let j=0;j<4;j++)bench06(g,-59.48+4.46*j,45.66)
  for(let j=0;j<6;j++){
    const X=3.47+5.06*(j%2),Z=37.04+Math.floor(j/2)*5.06
    g.box(X,.255,Z,.79,.41,1.988,cedar)
    for(let k=0;k<4;k++){
      const q=Z+k*.441-.672
      g.ball(X,.48,q,.787,.587,.611,pine)
      winterFlower(g,X,.752,q,.334,j*.687,.65,j+k)
    }
  }
  for(let i=0;i<3;i++){
    const X=-41+i*4.54,Z=56+Math.sin(i*2)*1.57
    g.ball(X,.56,Z,1.23,1.234,1.22,milk)
    g.ball(X,1.454,Z,.984,.991,.98,frost)
    g.ball(X,1.144,Z,1.1,.149,1.09,[cherry,pine,gold][i])
    for(const k of [-1,1])g.ball(X+k*.157,1.556,Z-.441,.117,.117,.112,iron)
    g.box(X,1.434,Z-.566,.091,.099,.248,'#f77c21')
  }
}
function home06(g){
  const local={}
  for(const key of ['box','soft','ball','cone','gable']){
    local[key]=(x,y,z,...args)=>{
      if(z>21.26||z< -9.2||x< -3.24||x>23.2)return
      if(key==='ball'&&y>1.21&&(z>16.25&&z<17.3||z<0&&x<3.4)&&args[3]?.startsWith('+'))return
      if(key==='box'&&((z===16.55||z===16.7)&&y>.43||Math.abs(x-1.12)<.01&&y===1.75))return
      g[key](x,y,z,...args)
    }
  }
  // 旧雪松逐层生成的树团由独立枝叶替换。
  local.detail=(name,...args)=>{if(!['branch','sprig','mound'].includes(name))g.detail(name,...args)}
  buildStreet(local)
  for(const side of ['N','S','W','E'])for(const level of [1,2])walls(g,level,side,true)
  g.box(10,.24,7,20,.45,14,timber)
  g.box(11,3.97,7.47,18.02,.24,13.14,timber)
  g.box(11,7.51,7.47,18.02,.18,13.14,timber)
  g.box(6,1.8,.24,4.2,2.733,.052,'+ffcb7b')
  g.box(9,5.27,10.87,4.2,2.7,.07,'+ffcb7b')
  for(let i=0;i<=6;i++)g.box(2+i*2.333,4.5,13.757,.084,1.042,.1,timber)
  for(const y of [4.22,4.974])g.box(9,y,13.757,14.12,.092,.132,cedar)
  roof(g)
  veranda({...g,detail:(id,...args)=>{
    if(args[0]===1.84&&args[2]<-4.9&&['sprig','branch','mound'].includes(id))return
    g.detail(id,...args)
  }})
  hotSpring(g);spaScreen(g)

  for(let i=0;i<5;i++)smallFir(g,1.61,-7.69+i*.65,1.42+.19*Math.cos(i))
  for(const [x,z,h] of [[1.12,-2.15,4.56],[1.55,16.55,2.79],[17.2,16.7,2.49]])snowCedar(g,x,z,h)
}
function snowCedar(g,x,z,h,distant=false){
  g.detail('tin',x,h*.46,z,h*.064,h*.9,h*.064,'w#623e29')
  for(let tier=0;tier<8;tier++){
    const y=h*(.34+.084*tier),R=h*(.419-.046*tier)
    const n=(distant?10:14)-tier
    for(let i=0;i<n;i++){
      const a=i*tau/n+tier*1.257,L=R*(.93+.071*Math.cos(i*2+tier))
      const H=y+Math.sin(a*3+tier)*.029*h
      const d=g.detail,w=L*(.67+.038*tier)
      d(distant?'spray06':'frond',x,H,z,w,L,L,'a'+['#1b5045','#35715a','#286352'][i%3],a)
      d(distant?'cap06':'powder',x,H,z,w,L,L,frost,a)
      if(!distant&&(tier*11+i)%6===0){
        const X=x+.84*L*Math.sin(a),Z=z+.84*L*Math.cos(a)
        g.ball(X,H-.171*L,Z,.085,.099,.085,'+ffdd89')
      }
    }
  }
  g.cone(x,h*.955,z,.066*h,.172*h,frost)
}
function cedarMeshes(shapes,ranges,quad,finish){
  // 每根枝条自树心向外下垂。针叶呈两列分叉，薄雪沿同一条弧线包覆枝背。
  const profile=u=>-.227*u+.058*u**4
  const make=(name,surface,N,M)=>{
    shapes[name]=ranges.length
    const add=(u,v)=>surface(u,v)
    for(let j=0;j<M;j++)for(let i=0;i<N;i++){
      quad(add(i/N,j/M),add(i/N,(j+1)/M),add((i+1)/N,(j+1)/M),add((i+1)/N,j/M))
    }
    finish()
  }
  for(const snow of [false,true])make(snow?'cap06':'spray06',(u,v)=>{
    const t=Math.sin((v-.5)*tau),n=Math.cos((v-.5)*tau)
    const w=(snow?.31:.405)*Math.sin(u*2.998+.022)**.64
    return [w*t,profile(u)+w*((snow?.154:0)+.22*n),u*(snow?.878:1),t,n,.24*n]
  },8,5)
  make('frond',(u,v)=>{
    const a=(v-.5)*Math.PI*2
    const w=(.08+.395*Math.sin(u*2.99))*(1.02-.48*u)*(1-.34*(Math.round(u*30)%2))
    const t=Math.sin(a),n=Math.cos(a)
    return [w*t,profile(u)+.128*w*n-.045*t*t,u+.065*Math.abs(t)*Math.sin(Math.PI*u),t,n,.24*n]
  },30,8)
  make('powder',(u,v)=>{
    const q=.07+u*.789,a=(v-.5)*Math.PI*2
    const w=.263*Math.sin(Math.PI*u)**.49*(1.07+.086*Math.sin(u*22))
    const t=Math.sin(a),n=Math.cos(a)
    return [w*t,profile(q)+w*(.125+.204*n)-.023*t*t,q+.029*Math.abs(t),t,n,.19*n]
  },15,8)
}
function smallFir(g,x,z,h,base=0){
  if(Math.abs(x-6)<5.2&&z>34&&z<61)return snowCedar(g,x,z,h)
  if(typeof arcade07==='function'&&base===0&&x>-78&&x<69&&z>-67&&z<70){
    const distant=x< -66||x>58||z< -44||z>63||h<2
    return snowCedar(g,x,z,h,distant)
  }

  g.box(x,base+h*.38,z,.21,h*.76,.21,timber)
  for(let j=0;j<5;j++){
    const r=h*(.307-.046*j),y=base+h*(.323+j*.138)
    g.cone(x,y,z,r,h*.391,'#255546')
    g.cone(x,y+h*.053,z,r*.916,h*.344,frost)
  }
}
function outskirts06(g){
  const {box:b,cone:c}=g
  snowBoundary06(g)
  function row(x,z,phase){
    const f=frame(g,x,z,phase)
    const h=4.18+2.94*(.5+.5*Math.cos(x+z*3.2))
    f.box(0,h/2-.12,0,10.9,h,8.73,Math.sin(x*.97+z)>.25?'#90716b':'#9296a3')
    for(const dir of [-1,1]){
      f.box(0,h+.422,dir*2.32,11.78,.36,4.896,slate,0,dir*.288)
      f.box(0,h+.636,dir*2.32,11.87,.16,4.893,frost,0,dir*.288)
      for(let j=-1;j<=1;j++){
        f.box(j*3.28,h-1.514,dir*4.392,1.92,1.541,.081,j===0||x%3===1?'+ffc574':'#354d69')
        f.box(j*3.28,h-1.514,dir*4.497,.102,1.546,.091,slate)
      }
    }
  }
  for(let r=0;r<3;r++){
    for(let i=-6;i<=6;i++){
      const x=i*14+Math.cos(i*2+r)
      if(r>0&&x<70){row(x,-68-r*12-(typeof arcade07=='function'&&x>-74&&x<-25?18:0),0);row(x,88+r*12,0)}
      if(typeof arcade07!='function'||x-6< -68||x-6> -29)smallFir(g,x-6,-51-r*14,5+Math.cos(i)*1.6)
      if(Math.abs(x-11)>13)smallFir(g,x-5,67+r*12,4.71)
    }
    for(let j=-3;j<5;j++){
      const z=26.8+j*15.45
      if(!j)continue
      if(r>0&&Math.abs(j)>1)row(-110-r*13,z,Math.PI*.5)
      if(r===2&&Math.abs(j)>1)row(129,z,Math.PI*.5)
      smallFir(g,-70-r*12,z+7.5,6.83)
      if(j!==-2&&j!==-1&&r===0)smallFir(g,63+r*12,z-5.9,5.29)
    }
  }
  for(let i=0;i<60;i++){
    const x=-128+i*4.3,h=17+Math.sin(i*1.3)*7+Math.cos(i*.25)*9
    c(x,h*.44,-115,27,h,'#43587b')
    c(x,h*.741,-115,11,h*.41,'#b1c3db')
  }
  riverBridge06(g)
  mountainTunnel06(g)
  // 雪堤延伸至远处，两岸的柏树遮住水面的远端。
  for(let i=0;i<12;i++){
    const x=72.3+i*2.11
    smallFir(g,x,-49.96-Math.cos(i)*1.71,6.34+Math.sin(i*5)*1.8)
    smallFir(g,x,65.27+Math.sin(i)*1.16,5.71+Math.sin(i*2.4)*1.63)
    g.ball(x,-1.16,-47.73+Math.cos(i)*.45,4.1,2.93,3.37,frost)
    g.ball(x,-1.17,62.96+Math.cos(i)*.45,4.1,2.93,3.37,frost)
  }
  // 东面河堤与铁桥，南面听雪亭
  strip(g,76,-48,91,63,'g#3d6996',-2.81)
  b(83,2.29,-4,21,.488,3,iron)
  for(let i=0;i<10;i++){
    stem(g,73+i*2,2.55+i%2*2.27,-3,75+i*2,4.82-i%2*2.27,-3,.13,iron)
  }
  b(83,4.81,-3,18.46,.113,.168,iron)
  for(const z of [-5.45,-2.52]){
    for(const x of [75,83,91])b(x,-.295,z,.65,5.33,.587,'#78768a')
    for(let j=0;j<9;j++)b(75+2*j,2.639,z,.138,.138,.137,'+ffcb6d')
  }
  for(const side of [-1,1]){
    for(let i=0;i<35;i++){
      const z=-42+3.09*i,x=side>0?91.33:75.67
      if(Math.abs(z-26.8)<7.45)continue
      b(x,-1.21,z,.766,3.552,3.081,'#526378')
      b(x,.595,z,.802,.09,3.079,snow)
      if(i%3===1&&Math.abs(z+4)>4&&Math.abs(z-26.8)>10)smallFir(g,x+side*1.73,z,3.5+Math.sin(i))
    }
    b(83,2.431,-4+side*.676,51,.162,.13,'#a3adb5')
    const X=83+side*15.5
    b(X,1.14,-4,10.48,2.316,3.172,'#505464')
    b(X,2.32,-4,10.51,.111,3.239,snow)
    for(let i=0;i<4;i++)smallFir(g,X+side*(6+i*1.55),-1.89+1.43*Math.sin(i),6.86+i*.5)
  }
}
function tram06(g,t){
  // 一列两节的近郊电车。驶入杉林后在布景外回绕。
  const X=83+((t*3.6+42)%106)-53
  for(let i=0;i<2;i++){
    const x=X-i*6.673
    if(x<59||x>109)continue
    g.soft(x,3.657,-4,6.598,2,1.933,'#fce1af')
    for(const j of [-1,1]){
      g.box(x,3.196,-4+j*.977,6.53,.243,.059,'#ac3229')
      for(let k=0;k<6;k++)g.box(x-2.682+k*1.071,3.955,-4+j*.977,.823,.726,.063,'+ffe2a2')
      g.box(x+j*3.292,3.961,-4,.046,.774,1.64,'#304868')
      g.box(x+3.319,3.31,-4+j*.63,.05,.25,.311,'+ffdc8f')
    }
    g.box(x,4.695,-4,6.328,.139,1.801,snow)
  }
}
// 街道东端跨河，西端入山。桥面与人行道齐平，河床低于街面。
function riverBridge06(g){
  const b=g.box,red='#bb412d',trim='#692633'
  b(83.5,-.423,26.8,17.97,.696,11.75,'#707284')
  for(const side of [-1,1]){
    const z=26.8+5.65*side
    b(83.5,-.48,z,18.21,.96,.43,trim)
    b(83.5,-.239,z+.238*side,18.15,.105,.12,red)
    for(const y of [.265,.926,1.12])b(83.5,y,z,18.1,.122,.156,red)
    b(83.5,1.204,z,18.1,.064,.19,snow)
    for(let j=0;j<=54;j++){
      const x=74.5+j/3
      if(j%9){b(x,.586,z,.074,.823,.077,red);continue}
      b(x,.675,z,.248,1.35,.241,red)
      for(const y of [.177,1.261])b(x,y,z,.315,.094,.313,'m#db9d50')
      g.ball(x,1.462,z,.29,.32,.29,'m#c99048')
      g.ball(x,1.554,z,.273,.163,.273,snow)
    }
    // 朱漆拱肋与吊杆。沿曲线安放小灯。
    const peak=t=>.29+3.14*(1-t*t)
    const Z=z+side*.325
    for(let i=-18;i<18;i++){
      const t=i/18,x=83.5+9*t,y=peak(t),next=peak(t+1/18)
      const tilt=-Math.atan2(next-y,.5)
      for(const [dy,w,h,col] of [[0,.31,.34,red],[.201,.33,.085,snow],[-.213,.27,.11,trim]])
        b(x+.25,(y+next)/2+dy,Z,w,h,Math.hypot(.5,next-y)+.029,col,Math.PI/2,tilt)
      if(i%3===0&&i!==-18){
        b(x,y/2,Z,.092,y,.106,red)
        b(x,.084,Z,.312,.226,.278,trim)
        g.ball(x,y-.349,Z,.094,.108,.128,'+ffbe59')
      }
    }
    for(const x of [74.24,92.76]){
      b(x,.86,z,.678,1.72,.675,'#585462')
      b(x,1.778,z,.801,.157,.813,iron)
      g.soft(x,2.301,z,.519,.91,.517,'+ffdd91')
      for(const k of [-1,1])for(const j of [-1,1])b(x+k*.262,2.301,z+j*.26,.05,.937,.05,iron)
      g.cone(x,2.91,z,.619,.411,iron)
      g.cone(x,2.994,z,.589,.364,snow)
      lampSites.push([x,z,3.34])
    }
    for(const x of [75.7,91.3]){
      b(x,-1.61,z,.894,3.2,1.02,'#55566b')
      b(x,-1.863,26.8,.73,2.22,11.42,'#454f63')
    }
  }
  board06(frame(g,73.89,21.15,-Math.PI*.5),28,0,1.11,0,.592,.237)
  // 过桥后车道顺着河岸折向北，远端隐入杉林。
  for(let j=0;j<24;j++){
    const a=(j+.5)*Math.PI/48,cs=Math.cos(a),sn=Math.sin(a)
    for(const [r,w,y,col] of [[12,3.6,-.048,'d#435064'],[10.315,.064,.005,milk],[13.685,.064,.005,milk],[9.22,1.94,-.026,'k#b5a596'],[14.78,1.94,-.026,'k#b5a596']])
      b(99+r*sn,y,14.8+r*cs,(r+w/2)*Math.PI/48+.037,.094,w,col,a)
  }
  strip(g,109.2,-17,112.8,14.8,'d#435064',0)
  for(const x of [107.28,112.8])strip(g,x,-9,x+1.92,14.8)
  for(let i=0;i<15;i++){
    smallFir(g,103+Math.cos(i*3)*1.94,18-i*2.36,5+Math.cos(i)*1.72)
    smallFir(g,116+Math.cos(i*3)*1.31,25-i*2.36,7+Math.cos(i)*1.79)
  }
  for(let i=0;i<9;i++)smallFir(g,101+i*2.51,-6+Math.sin(i)*2,8+Math.sin(i)*2)
}
function mountainTunnel06(g){
  const b=g.box,x=-79,z=26.8,stone='#6b6a73',edge='#afa69a',R=4.32,spring=1.88
  // 拱券按径向砌筑，沿行车方向留出真实的连续孔洞。
  for(let i=-16;i<=16;i++){
    const step=Math.PI/33,a=i*step,cs=Math.cos(a),sn=Math.sin(a)
    const arch=(X,r,d,w,c)=>b(X,spring+r*cs,z+r*sn,d,w,(r+w/2)*step+.013,c,0,a)
    arch(x-11.8,R+.16,24,.34,'#353c52')
    arch(x+.23,R+.35,.57,.72,i===0?'#e1cfaa':i%3?edge:'#92919a')
    arch(x+.54,R+.733,.23,.104,'#cec3aa')
    const h=spring+(R+.245)*cs
    b(x-11.92,(8.35+h)/2,z+(R+.24)*sn,23.76,8.35-h,.448,stone)
  }
  for(const s of [-1,1]){
    b(x-11.97,4.112,z+s*6.16,23.85,8.47,3.37,stone)
    b(x-11.919,.889,z+s*4.534,24,2.04,.515,'#474859')
    b(x-11.81,.24,z+s*3.97,23.72,.483,.419,'#686975')
    for(let i=0;i<5;i++)b(x+.219,.19+i*.376,z+s*4.67,.61,.363,.764,edge)
    for(let i=0;i<15;i++){
      const X=x-1.52*i
      b(X,.385,z+s*3.754,.834,.085,.044,'+ffab33')
      if(i%2===0){
        b(X,3.647,z+s*3.812,1.35,.174,.182,'+ffcb6f',0,s*1.06)
        lampSites.push([X,z+s*3.15,2.78])
      }
    }
    for(let i=0;i<7;i++){
      const X=x+.36+i*.49,Z=z+s*(6.63+i*.22),h=7.96-.84*i
      b(X,h/2-.023,Z,.552,h,2.661,'#696b79')
      b(X,h,Z,.581,.193,2.73,snow)
      for(let j=0;j<Math.floor(h);j++)b(X+.29,j+.45,Z,.058,.921,2.49,j%2?'#848089':'#787980')
    }
    smallFir(g,x+3.54,z+s*7.59,5.11)
    for(let i=0;i<7;i++)smallFir(g,x-2.13-i*1.808,z+s*(5.31+Math.sin(i)*1.15),7.82+Math.sin(i)*1.56,8.23)
  }
  for(const s of [-1,1]){
    for(let i=0;i<3;i++){
      b(x+.6,2.23+i*1.97,z+s*5.21,.28,.24,.368,iron)
      b(x+.756,2.22+i*1.97,z+s*5.21,.128,.172,.285,'+ffcd82')
    }
    lampSites.push([x+1,z+s*4.38,3.39])
  }
  b(x-11.91,7.634,z,23.93,1.62,15.21,stone)
  b(x+.072,8.297,z,.923,.291,15.732,'#464758')
  b(x+.12,8.532,z,1.067,.231,15.92,snow)
  b(x-12,8.472,z,23.76,.183,15.68,snow)
  board06(frame(g,x+.112,z,Math.PI/2),27,0,7.59,0,3.181,.832)
  b(-102,3.65,z,.23,7.58,10,'#0c101b')
  for(let j=-2;j<=2;j++){
    const X=-102+Math.cos(j*2.6)*2,Z=z+j*8.51,h=20+Math.sin(j*3.8)*6
    // 洞顶山体的最低点在拱券上方，两翼收进洞外的山脚。
    if(Math.abs(j)<2){
      g.ball(X,8.7+h*.225,Z,33,h*.45,22,'#344658')
      g.ball(X,9.28+h*.225,Z,33.24,h*.423,22.32,frost)
    }else{
      g.ball(X,1.49,Z,36,14+h*.39,20,'#344658')
      g.ball(X,2.06,Z,36.15,13.76+h*.39,20.26,frost)
    }
  }
}


// 地界内侧为雪压矮墙，背后两错列常绿篱。树冠与积雪共用剖面。
function hedgeMeshes06(shapes,ranges,quad,finish){
  for(const cap of [false,true]){
    shapes[cap?'hedgeSnow':'hedgeBush']=ranges.length
    const profile=cap?[[.797,.423],[.85,.466],[.944,.377],[1.008,.213],[1.035,0]]:
      [[0,.364],[.22,.478],[.61,.495],[.82,.444],[.922,.314],[.971,.171],[.98,0]]
    function v(i,j){
      const a=i*tau/14,[h,r]=profile[j],S=Math.sin(a),C=Math.cos(a)
      const t=1+.035*Math.cos(a*5)+.036*Math.sin(a*3)
      const yy=h+.024*Math.sin(3*a)*r+(cap&&j<2?.048*Math.cos(5*a):0)
      return [S*r*t,yy,C*r*t,S,Math.max(-.21,(h-.52)*3.2),C]
    }
    for(let i=0;i<14;i++)for(let j=0;j<profile.length-1;j++)
      quad(v(i,j),v(i+1,j),v(i+1,j+1),v(i,j+1))
    finish()
  }
}
function snowBoundary06(g){
  // 沿道路的端头向外收口，河道、电车桥、车行隧道均留空。
  const segments=[
    ...(typeof arcade07==='function'?[[-67,-44.3,-67,-78.3],[-67,-78.3,-30,-78.3],[-30,-78.3,-30,-44.3],[-30,-44.3,58.9,-44.3]]:[[-67,-44.3,58.9,-44.3]]),[58.9,64.1,-67,64.1],
    [-67,19.8,-67,-44.3],[-67,64.1,-67,33.9],
    [58.9,-44.3,58.9,19.8],[58.9,33.9,58.9,64.1],
    [-77,19.8,-67,19.8],[-67,33.9,-77,33.9],
    [58.9,19.8,73,19.8],[73,33.9,58.9,33.9],
    [92.8,19.8,104.1,19.8],[108,33.9,92.8,33.9]]
  for(const [x,z,X,Z] of segments){
    const len=Math.hypot(X-x,Z-z),yaw=Math.atan2(z-Z,X-x)
    const f=frame(g,x,z,yaw),N=Math.ceil(len/5.45),w=len/N
    for(let i=0;i<N;i++){
      const u=(i+.5)*w,v=x+z*3.6+i*3.71,H=1.15+.155*Math.sin(v)
      const gate=len<17
      if(!gate&&i%4===1){
        const X=x+Math.cos(yaw)*u-Math.sin(yaw)*4.5,Z=z-Math.sin(yaw)*u-Math.cos(yaw)*4.5
        snowCedar(g,X,Z,6.04+.936*Math.sin(v),true)
      }
      const y=gate?.66:H
      f.box(u,y*.5-.062,0,w+.012,y+.122,.338,'#767a87')
      f.box(u,.21,0,w+.02,.48,.385,'#505563')
      f.box(u,y,0,w+.034,.117,.44,'#343f51')
      f.box(u,y+.099,0,w+.024,.088,.457,frost)
      f.box(i*w,y*.526,0,.362,y*1.12,.475,'#606677')
      f.box(i*w,y*1.086+.055,0,.421,.132,.493,snow)
      if(i%4===1){
        f.soft(i*w,y+.457,0,.23,.53,.23,'+ffbf68')
        for(const k of [-1,1])f.box(i*w,y+.451+k*.257,0,.322,.077,.316,iron)
      }
      const deep=gate?2.91:4.72
      for(let j=0;j<3;j++){
        const h=deep+.564*Math.cos(v+2*j)+.376*Math.cos(i*.66),a=v+j*2
        const height=j===2?h*.554:h
        const p=[u+[.24,-.24,0][j]*w,-.16,j===2?-1.95:-2.93,j===2?.682*w:.867*w,height,3.18]
        for(const cap of [false,true])f.detail(cap?'hedgeSnow':'hedgeBush',...p,cap?frost:['u#295446','u#23554d','u#346c50'][j],a)
        if(j===2){
          for(let n=0;n<4;n++){
            const z=-1.007+.158*Math.sin(n+v),t=u+(n-1.5)*.922
            const H=height*.614+.281*Math.cos(v+n*5.7)
            f.ball(t,H,z,1.296,.828,.883,'#386054')
            f.ball(t,H+.275,z,1.168,.448,.823,frost)
          }
        }
      }
    }
  }
}
