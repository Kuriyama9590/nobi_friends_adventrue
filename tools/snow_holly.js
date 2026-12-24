// 院墙后冬青枝簇：用分枝、叠叶、深青叶影、偶发冬青果与残雪替代圆球。
// 叶梢在 streetMeshes06 末尾注册，沿街区外围的雪墙分段放置。
// 约定：f 局部 +Z 朝道路、墙面在 z≈0；h 为原绿球心的绝对高度；seed 为实数，gate 为院门段标记。

const HOLLY24_SHADE=['u#1b4642','u#1f4f49','u#23564d','u#204d46']
const HOLLY24_MID=['u#255c49','u#2a654e','u#2f6d53','u#285f4b']
const HOLLY24_SUN=['u#36785a','u#3d835f','u#327259']
const HOLLY24_BARK=['w#5a3f30','w#684a37','w#73533d','w#50382c']
const HOLLY24_BERRY=['p#e14730','p#e45a35','p#d53a2a','p#e9683c']

// 无状态整数散列：同一种子与编号恒得同一 [0,1) 值，不用 Math.random。
function holly24Hash(seed,k){
  let h=(Math.imul(Math.floor(seed*1024)|0,374761393)+Math.imul(k|0,668265263)+0x27d4eb2d)|0
  h=Math.imul(h^(h>>>13),1274126177)
  h^=h>>>16
  return (h>>>0)/4294967296
}
function holly24Sub(a,b){return [a[0]-b[0],a[1]-b[1],a[2]-b[2]]}
function holly24Cross(a,b){return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]}
function holly24Unit(v){const l=Math.hypot(v[0],v[1],v[2])||1;return [v[0]/l,v[1]/l,v[2]/l]}
function holly24Lerp(a,b,t){return [a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t]}
function holly24Bez(S,M,E,n){
  const pts=[]
  for(let i=0;i<=n;i++){
    const t=i/n,u=1-t
    pts.push([S[0]*u*u+M[0]*2*u*t+E[0]*t*t,S[1]*u*u+M[1]*2*u*t+E[1]*t*t,S[2]*u*u+M[2]*2*u*t+E[2]*t*t])
  }
  return pts
}
function holly24Dot(a,b){return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]}

// 平面叶瓣四边形：法线取几何面法线并朝向 nRef，绕序与法线一致。
function holly24FlatQuad(out,p0,p1,p2,p3,nRef){
  let q=[p0,p1,p2,p3]
  let n=holly24Unit(holly24Cross(holly24Sub(q[1],q[0]),holly24Sub(q[2],q[0]))
    .map((v,i)=>v+holly24Cross(holly24Sub(q[2],q[0]),holly24Sub(q[3],q[0]))[i]))
  if(holly24Dot(n,nRef)<0){q=[q[0],q[3],q[2],q[1]];n=n.map(v=>-v)}
  out.push({pts:q,nrm:[n,n,n,n]})
}
function holly24SmoothQuad(out,p0,p1,p2,p3,n0,n1,n2,n3){
  out.push({pts:[p0,p1,p2,p3],nrm:[n0,n1,n2,n3]})
}

// 统一归一化到 [-0.5,0.5]^3 并按逆尺度修正法线，再按 (ranges,quad,finish) 约定登记。
function holly24Emit(name,shapes,ranges,quad,finish,items){
  let x0=Infinity,x1=-Infinity,y0=Infinity,y1=-Infinity,z0=Infinity,z1=-Infinity
  for(const it of items)for(const p of it.pts){
    x0=Math.min(x0,p[0]);x1=Math.max(x1,p[0])
    y0=Math.min(y0,p[1]);y1=Math.max(y1,p[1])
    z0=Math.min(z0,p[2]);z1=Math.max(z1,p[2])
  }
  const sx=1/(x1-x0||1),sy=1/(y1-y0||1),sz=1/(z1-z0||1),mx=(x0+x1)*.5,my=(y0+y1)*.5,mz=(z0+z1)*.5
  shapes[name]=ranges.length
  for(const it of items){
    const vs=it.pts.map((p,i)=>{
      const x=(p[0]-mx)*sx,y=(p[1]-my)*sy,z=(p[2]-mz)*sz
      const nn=it.nrm[i],n=holly24Unit([nn[0]/sx,nn[1]/sy,nn[2]/sz])
      return [x,y,z,n[0],n[1],n[2]]
    })
    const cr=holly24Cross(holly24Sub(vs[1],vs[0]),holly24Sub(vs[2],vs[0]))
    const cr2=holly24Cross(holly24Sub(vs[2],vs[0]),holly24Sub(vs[3],vs[0]))
    const sum=[cr[0]+cr2[0],cr[1]+cr2[1],cr[2]+cr2[2]]
    const avg=[(vs[0][3]+vs[1][3]+vs[2][3]+vs[3][3])*.25,(vs[0][4]+vs[1][4]+vs[2][4]+vs[3][4])*.25,(vs[0][5]+vs[1][5]+vs[2][5]+vs[3][5])*.25]
    if(holly24Dot(sum,avg)<0)quad(vs[0],vs[3],vs[2],vs[1])
    else quad(vs[0],vs[1],vs[2],vs[3])
  }
  finish()
}

// 一片带中脊折痕、披针尖与微扭的冬青叶（4 个四边形，两半边各两节）。
function holly24AddLeaf(out,O,dir,hint,L,W,arch,fold,twist){
  const d=holly24Unit(dir)
  let side=holly24Cross(hint,d)
  if(Math.hypot(side[0],side[1],side[2])<1e-4)side=holly24Cross([1,0,0],d)
  side=holly24Unit(side)
  let n=holly24Unit(holly24Cross(d,side))
  if(holly24Dot(n,hint)<0){side=side.map(v=>-v);n=n.map(v=>-v)}
  const ts=[0,.46,1],ws=[.127,.521,.087],C=[],Lft=[],Rgt=[]
  for(let k=0;k<3;k++){
    const t=ts[k],hw=W*ws[k]
    const rise=L*(arch*Math.sin(Math.PI*t)-.11*t*t),sweep=L*twist*t*t
    const c=[O[0]+d[0]*L*t+n[0]*rise+side[0]*sweep,O[1]+d[1]*L*t+n[1]*rise+side[1]*sweep,O[2]+d[2]*L*t+n[2]*rise+side[2]*sweep]
    const hwL=hw*(1+.12*twist),hwR=hw*(1-.12*twist)
    C.push(c)
    Lft.push([c[0]-side[0]*hwL-n[0]*fold*hwL,c[1]-side[1]*hwL-n[1]*fold*hwL,c[2]-side[2]*hwL-n[2]*fold*hwL])
    Rgt.push([c[0]+side[0]*hwR-n[0]*fold*hwR,c[1]+side[1]*hwR-n[1]*fold*hwR,c[2]+side[2]*hwR-n[2]*fold*hwR])
  }
  for(let k=0;k<2;k++){
    holly24FlatQuad(out,C[k],Lft[k],Lft[k+1],C[k+1],n)
    holly24FlatQuad(out,C[k],C[k+1],Rgt[k+1],Rgt[k],n)
  }
}

// 复用叶束网格：沿局部 +Z 生长的冬青梢，6 片互生螺旋叶 + 1 片顶叶 + 细绿梢轴，共 32 四边形（64 三角面）。
function holly24BuildSpray(variant){
  const out=[],phase=variant*1.93+.7
  for(let i=0;i<6;i++){
    const phi=i*2.399963+phase,rad=[Math.cos(phi),Math.sin(phi)]
    const spread=1.02-.32*(i/5)+(holly24Hash(variant,i)-.5)*.2
    const dir=[rad[0]*Math.sin(spread),rad[1]*Math.sin(spread)+.18*(1-i/6),Math.cos(spread)]
    const L=(.421-.089*(i/5))*(1+.14*(holly24Hash(variant,i+9)-.5)),W=L*(.524+.089*holly24Hash(variant,i+19))
    const O=[rad[0]*.016,rad[1]*.016,-.34+i*.125]
    const hint=holly24Unit([rad[0]*.35,1,.25])
    holly24AddLeaf(out,O,dir,hint,L,W,.14+.05*holly24Hash(variant,i+29),.3+.08*holly24Hash(variant,i+39),(holly24Hash(variant,i+49)-.5)*.34)
  }
  holly24AddLeaf(out,[0,0,.33],[.08*Math.sin(phase),.22,1],[0,1,.3],.23,.11,.12,.28,.06)
  const r=.012,n=4,zA=-.47,zB=.36
  for(let i=0;i<n;i++){
    const a=(i+.5)*Math.PI*2/n,b0=i*Math.PI*2/n,b1=(i+1)*Math.PI*2/n
    const p0=[Math.cos(b0)*r,Math.sin(b0)*r,zA],p1=[Math.cos(b1)*r,Math.sin(b1)*r,zA]
    const p2=[Math.cos(b1)*r,Math.sin(b1)*r,zB],p3=[Math.cos(b0)*r,Math.sin(b0)*r,zB]
    const n0=[Math.cos(b0),Math.sin(b0),0],n1=[Math.cos(b1),Math.sin(b1),0]
    holly24SmoothQuad(out,p0,p3,p2,p1,n0,n0,n1,n1)
  }
  return out
}

// 归一化锥形枝管：局部 y∈[-.5,.5]，半径 .44-.12y（底 .5、顶 .38），6 侧共 6 四边形（12 三角面）。
function holly24BuildLimb(){
  const out=[],sides=6
  for(let i=0;i<sides;i++){
    const a=i*Math.PI*2/sides,b=(i+1)*Math.PI*2/sides
    const p0=[Math.sin(a)*.5,-.5,Math.cos(a)*.5],p1=[Math.sin(b)*.5,-.5,Math.cos(b)*.5]
    const p2=[Math.sin(b)*.38,.5,Math.cos(b)*.38],p3=[Math.sin(a)*.38,.5,Math.cos(a)*.38]
    const n0=holly24Unit([Math.sin(a),.12,Math.cos(a)]),n1=holly24Unit([Math.sin(b),.12,Math.cos(b)])
    holly24SmoothQuad(out,p0,p1,p2,p3,n0,n1,n1,n0)
  }
  return out
}

// 轻软残雪枕：20 四边形（40 三角面，内圈用四顶点筝形扇面避免退化），底边微卷贴进叶面。
function holly24BuildSnow(variant){
  const out=[],N=10,ph1=variant*2.7+.8,ph2=variant*4.1+1.6
  const surf=(s,a)=>{
    const outline=1+.14*Math.sin(3*a+ph1)+.08*Math.cos(5*a+ph2)+.04*Math.sin(7*a-ph1)
    const r=.48*s*outline,x=r*Math.sin(a),z=r*Math.cos(a)
    const rim=-.43+.06*Math.sin(2*a+ph2)+.03*Math.cos(3*a-ph1)
    const dome=Math.pow(Math.max(0,1-Math.pow(s,2.2)),.72)
    return [x,rim*(.7*s+.3*s*s)+1.02*dome+.04*Math.sin(9*x+5*z+ph1)*s*(1-s*.5),z]
  }
  const vert=(s,a)=>{
    const p=surf(s,a)
    if(s<1e-6)return [...p,0,1,0]
    const ps=holly24Sub(surf(Math.min(1,s+.01),a),surf(Math.max(0,s-.01),a))
    const pa=holly24Sub(surf(s,a+.01),surf(s,a-.01))
    let n=holly24Unit(holly24Cross(ps,pa))
    if(n[1]<0)n=n.map(v=>-v)
    return [...p,n[0],n[1],n[2]]
  }
  for(let i=0;i<N;i++){
    const a0=i*Math.PI*2/N,a1=(i+1)*Math.PI*2/N,am=(a0+a1)*.5
    const c=vert(0,0),p0=vert(.5,a0),pm=vert(.5,am),p1=vert(.5,a1)
    holly24SmoothQuad(out,c.slice(0,3),p0.slice(0,3),pm.slice(0,3),p1.slice(0,3),c.slice(3),p0.slice(3),pm.slice(3),p1.slice(3))
    const q0=vert(.5,a0),q1=vert(1,a0),q2=vert(1,a1),q3=vert(.5,a1)
    holly24SmoothQuad(out,q0.slice(0,3),q1.slice(0,3),q2.slice(0,3),q3.slice(0,3),q0.slice(3),q1.slice(3),q2.slice(3),q3.slice(3))
  }
  return out
}

// 三果冬青聚伞小簇：每果 10 四边形（20 三角面），整件 30 四边形（60 三角面），果形微椭带平滑法线。
function holly24BuildBerry(){
  const out=[]
  const spec=[[-.17,.1,.03,.135,.2],[.17,.12,-.02,.128,.85],[0,-.14,.11,.122,1.3]]
  for(const [cx,cy,cz,R,rot] of spec){
    const cr=Math.cos(rot),sr=Math.sin(rot),ring=[]
    for(const [yf,rf] of [[-.5,.55],[0,1],[.5,.55]]){
      const row=[]
      for(let i=0;i<4;i++){
        const a=i*Math.PI*.5+Math.PI*.25,lx=Math.sin(a)*R*rf,lz=Math.cos(a)*R*rf,ly=yf*R*1.06
        const x=cx+cr*lx+sr*lz,z=cz-sr*lx+cr*lz
        // 椭球梯度方向作平滑法线，上下环法线自然斜向上下。
        const nn=holly24Unit([lx/(R*R),ly/(R*1.06*R*1.06),lz/(R*R)])
        row.push({p:[x,cy+ly,z],n:[nn[0]*cr+nn[2]*sr,nn[1],-nn[0]*sr+nn[2]*cr]})
      }
      ring.push(row)
    }
    for(let b=0;b<2;b++)for(let i=0;i<4;i++){
      const j=(i+1)%4,A=ring[b][i],B=ring[b][j],C=ring[b+1][j],D=ring[b+1][i]
      holly24SmoothQuad(out,A.p,B.p,C.p,D.p,A.n,B.n,C.n,D.n)
    }
    const bot=ring[0],top=ring[2],dn=[0,-1,0],up=[0,1,0]
    holly24SmoothQuad(out,bot[0].p,bot[3].p,bot[2].p,bot[1].p,dn,dn,dn,dn)
    holly24SmoothQuad(out,top[0].p,top[1].p,top[2].p,top[3].p,up,up,up,up)
  }
  return out
}

function hollyMeshes24(shapes,ranges,quad,finish){
  if(shapes.holly24Limb!==undefined)return
  holly24Emit('holly24Limb',shapes,ranges,quad,finish,holly24BuildLimb())
  for(let v=0;v<3;v++)holly24Emit('holly24Leaf'+v,shapes,ranges,quad,finish,holly24BuildSpray(v))
  for(let v=0;v<2;v++)holly24Emit('holly24Snow'+v,shapes,ranges,quad,finish,holly24BuildSnow(v))
  holly24Emit('holly24Berry',shapes,ranges,quad,finish,holly24BuildBerry())
}

// 按 Ry(yaw)*Rx(tilt)（先缩放后旋转）计算精确半轴包络，硬约束整簇宽<=1.48、顶<=h+.54、前缘 z<=-.295。
function holly24Place(f,name,x,y,z,sw,sh,sd,col,yaw,tilt,cx0,topLimit,zFront){
  let ca=Math.cos(yaw),sa=Math.sin(yaw),ct=Math.cos(tilt),st=Math.sin(tilt)
  const half=()=>[
    .5*(sw*Math.abs(ca)+sh*Math.abs(sa*st)+sd*Math.abs(sa*ct)),
    .5*(sh*Math.abs(ct)+sd*Math.abs(st)),
    .5*(sw*Math.abs(sa)+sh*Math.abs(ca*st)+sd*Math.abs(ca*ct))
  ]
  let [hx,hy,hz]=half()
  if(hx>.735){const k=.735/hx;sw*=k;sh*=k;sd*=k;[hx,hy,hz]=half()}
  x=Math.max(cx0-.74+hx,Math.min(cx0+.74-hx,x))
  if(y+hy>topLimit)y=topLimit-hy
  if(z+hz>zFront)z=zFront-hz
  f.detail(name,x,y,z,sw,sh,sd,col,yaw,tilt)
  return {x,y,z,w:sw,h:sh,d:sd,yaw,tilt}
}

// 两点间锥形木段（端头微重叠衔接，直径在 P 端为 diam、Q 端收细）。
function holly24LimbSeg(f,P,Q,diam,col,swayYaw,topLimit){
  const dx=Q[0]-P[0],dy=Q[1]-P[1],dz=Q[2]-P[2],len=Math.hypot(dx,dy,dz)
  if(len<.01||diam<=.004)return
  const ext=Math.min(len*.12,.028),L=len+2*ext,yp=-.5+ext/L,rLocal=.44-.12*yp
  const sw=(diam*.5)/rLocal
  const yaw=Math.atan2(dx,dz),tilt=Math.atan2(Math.hypot(dx,dz),dy)
  holly24Place(f,'holly24Limb',(P[0]+Q[0])*.5,(P[1]+Q[1])*.5,(P[2]+Q[2])*.5,sw,L,sw,col,yaw,tilt,swayYaw,topLimit,-.295)
}

function holly24Chain(f,pts,d0,taper,cols,c0,topLimit){
  let d=d0
  for(let i=0;i<pts.length-1;i++){
    holly24LimbSeg(f,pts[i],pts[i+1],d,cols[i%cols.length],c0,topLimit)
    d*=taper
  }
}

// 叶束沿生长方向 D 摆放：梢轴基部落在枝节锚点 B 内侧，叶束从枝头自然伸出。
function holly24SprayAt(f,anchor,D,size,col,variant,cx0,topLimit){
  const u=holly24Unit(D),yaw=Math.atan2(u[0],u[2]),tilt=Math.atan2(-u[1],Math.hypot(u[0],u[2])||1e-6)
  const reach=size[2]*.28
  return holly24Place(f,'holly24Leaf'+variant,anchor[0]+u[0]*reach,anchor[1]+u[1]*reach,anchor[2]+u[2]*reach,
    size[0],size[1],size[2],col,yaw,tilt,cx0,topLimit,-.295)
}

function hollySpray24(f,t,z,h,seed,gate){
  seed=Number(seed)||0
  const cx0=t,topLimit=h+.54,zFront=-.295
  const gateOn=!!gate,spread=gateOn?.88:1,hs=gateOn?.9:1,shrink=gateOn?.9:1
  const u=k=>holly24Hash(seed,k)-.5
  const pick=(arr,k)=>arr[Math.min(arr.length-1,Math.floor(holly24Hash(seed,k)*arr.length))]
  const bark0=pick(HOLLY24_BARK,1),bark1=pick(HOLLY24_BARK,2)
  const deepZ=z-.92-.1*holly24Hash(seed,3)
  const R0=[t+u(0)*.26,h-.44+u(1)*.12,deepZ]
  const R1=[t+u(3)*.34,h-.1,z-.58-.08*holly24Hash(seed,4)]
  const R2=[t+u(5)*.36,h+(.15+.08*u(6))*hs,z-.36-.1*u(7)]
  // 深扎入大树篱的主干（根部在 z-0.9 以下）与左右错落分杈、顶梢共 7 段棕褐木枝。
  holly24Chain(f,[R0,R1,R2],.061,.84,[bark0,bark1],cx0,topLimit)
  const OL=holly24Lerp(R0,R1,.72),EL=[t-(.48+.14*u(8))*spread,h+(.06+.16*u(9))*hs,z-.34+.12*u(10)]
  const ML=[(OL[0]+EL[0])*.5,(OL[1]+EL[1])*.5+.1,(OL[2]+EL[2])*.5-.05]
  const bL=holly24Bez(OL,ML,EL,2)
  holly24Chain(f,bL,.044,.82,[bark1],cx0,topLimit)
  const OR=holly24Lerp(R1,R2,.45),ER=[t+(.48+.15*u(11))*spread,h+(.1+.16*u(12))*hs,z-.3+.14*u(13)]
  const MR=[(OR[0]+ER[0])*.5,(OR[1]+ER[1])*.5+.09,(OR[2]+ER[2])*.5-.04]
  const bR=holly24Bez(OR,MR,ER,2)
  holly24Chain(f,bR,.043,.82,[bark0],cx0,topLimit)
  const ET=[t+u(14)*.3,h+(.38+.08*u(15))*hs,z-.34+.08*u(16)]
  holly24Chain(f,[R2,ET],.034,.8,[bark1],cx0,topLimit)

  // 八组层叠叶束：外梢中绿、顶端嫩绿高光、内下层深青叶影；前后错落而非球壳。
  const L0=bL[1],R0n=bR[1],s=shrink
  const spL=holly24SprayAt(f,EL,[-(.68+.5*u(17)),(.42+.25*u(18))*hs,.05+.3*u(19)],[.46*s,.42,.5],pick(HOLLY24_MID,20),Math.floor(holly24Hash(seed,21)*3),cx0,topLimit)
  const spR=holly24SprayAt(f,ER,[(.68+.5*u(22)),(.4+.25*u(23))*hs,.05+.3*u(24)],[.46*s,.42,.5],pick(HOLLY24_MID,25),Math.floor(holly24Hash(seed,26)*3),cx0,topLimit)
  holly24SprayAt(f,ET,[.45*u(27),.95,-.12+.25*u(28)],[.42*s,.42,.48],pick(HOLLY24_SUN,29),Math.floor(holly24Hash(seed,30)*3),cx0,topLimit)
  holly24SprayAt(f,L0,[-.55-.2*u(31),(.28+.25*u(32))*hs,.3+.25*u(33)],[.5*s,.44,.54],pick(HOLLY24_MID,34),Math.floor(holly24Hash(seed,35)*3),cx0,topLimit)
  holly24SprayAt(f,R0n,[(.55+.2*u(36)),(.26+.25*u(37))*hs,.28+.25*u(38)],[.5*s,.44,.54],pick(HOLLY24_MID,39),Math.floor(holly24Hash(seed,40)*3),cx0,topLimit)
  const spTop=holly24SprayAt(f,[R2[0],R2[1]+.08,R2[2]+.05],[.7*u(41),.72*hs,.28+.2*u(42)],[.48*s,.44,.5],pick(HOLLY24_SUN,43),Math.floor(holly24Hash(seed,44)*3),cx0,topLimit)
  const shDir1=holly24Unit([-.65-.3*u(49),.12,-.32-.15*holly24Hash(seed,86)]),shP1=[t+(-.16+.5*u(46))*spread,h-.02+.2*u(47),z-.3]
  const r1=shDir1[2]*.58,shC1=[shP1[0]+shDir1[0]*r1,shP1[1]+shDir1[1]*r1,shP1[2]+shDir1[2]*r1]
  holly24Place(f,'holly24Leaf'+Math.floor(holly24Hash(seed,45)*3),shC1[0],shC1[1],shC1[2],.56*s,.46,.58,pick(HOLLY24_SHADE,48),
    Math.atan2(shDir1[0],shDir1[2]),Math.atan2(-shDir1[1],Math.hypot(shDir1[0],shDir1[2])),cx0,topLimit,zFront)
  const shDir2=holly24Unit([.45+.35*u(54),.18+.3*u(55),.35+.2*u(87)]),shP2=[t+(.14+.5*u(51))*spread,h+.04+.18*u(52),z+.04]
  const r2=shDir2[2]*.5,shC2=[shP2[0]+shDir2[0]*r2,shP2[1]+shDir2[1]*r2,shP2[2]+shDir2[2]*r2]
  holly24Place(f,'holly24Leaf'+Math.floor(holly24Hash(seed,50)*3),shC2[0],shC2[1],shC2[2],.52*s,.44,.54,pick(HOLLY24_SHADE,53),
    Math.atan2(shDir2[0],shDir2[2]),Math.atan2(-shDir2[1],Math.hypot(shDir2[0],shDir2[2])),cx0,topLimit,zFront)

  // 局部轻软残雪：一小片落在顶冠叶面、一小片落在侧枝梢叶上，倾角接近水平不悬空。
  const frostCol=typeof frost!=='undefined'?frost:'#d6e5fa',snowCol=typeof snow!=='undefined'?snow:'#cadbf1'
  holly24Place(f,'holly24Snow'+Math.floor(holly24Hash(seed,56)*2),
    spTop.x+u(57)*.12,spTop.y+spTop.h*.13,spTop.z+u(58)*.1,.32+.1*holly24Hash(seed,59),.075+.025*holly24Hash(seed,60),.25+.08*holly24Hash(seed,61),
    frostCol,spTop.yaw+u(62)*.8,u(63)*.22,cx0,topLimit,zFront)
  const baseSide=holly24Hash(seed,64)<.5?spL:spR
  holly24Place(f,'holly24Snow'+Math.floor(holly24Hash(seed,65)*2),
    baseSide.x+u(66)*.12,baseSide.y+baseSide.h*.141,baseSide.z+u(67)*.1,.26+.08*holly24Hash(seed,68),.065+.02*holly24Hash(seed,69),.21+.07*holly24Hash(seed,70),
    snowCol,baseSide.yaw+u(71)*.9,u(72)*.2,cx0,topLimit,zFront)

  // 偶发橙红冬青果：约六成簇带一小簇，近两成再藏第二小簇于另一侧叶腋。
  if(holly24Hash(seed,73)<.64){
    const left=holly24Hash(seed,74)<.5,node=left?bL[1]:bR[1],sg=left?-1:1
    const sz=.115+.025*holly24Hash(seed,75)
    holly24Place(f,'holly24Berry',node[0]+sg*.034,node[1]-.012,node[2]+.026,sz,sz*.95,sz,
      pick(HOLLY24_BERRY,76),u(77)*1.6,u(78)*.5,cx0,topLimit,zFront)
  }
  if(holly24Hash(seed,79)<.18){
    const sg=holly24Hash(seed,80)<.5?-1:1,sz=.1+.018*holly24Hash(seed,81)
    holly24Place(f,'holly24Berry',shC2[0]+sg*.023,shC2[1]-.034,shC2[2]+.027,sz,sz,sz,
      pick(HOLLY24_BERRY,83),u(84)*2,u(85)*.4,cx0,topLimit,zFront)
  }
}
