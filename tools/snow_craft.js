// 街坊共用的风积雪网格。上层有风脊，外圈在檐口翻下，底面嵌入瓦片。
// 留在网格表末尾，不改变旧相机与烘焙器引用的形状编号。
function snowMeshes10(shapes,ranges,quad,finish){
  for(let seed=0;seed<3;seed++){
    shapes['drift'+seed]=ranges.length
    const N=68,M=27
    function point(u,v){
      const x=.5*Math.sin(u*Math.PI*.5),z=.5*Math.sin(v*Math.PI*.5)
      const a=seed+7*x-3*z,b=19*x+9*z+3*seed
      let wind=.18*Math.cos(a)+.116*Math.sin(b+.8*Math.cos(7*z))
      wind+=.051*Math.cos(37*x+13*z+seed*3+2*Math.sin(11*z+x))
      for(let k=0;k<8;k++){
        const dx=(x-.53*Math.cos(seed+k*7.77))*(4+k%3)
        const dz=(z-.49*Math.sin(seed+3.41*k))*(3+k%2)
        wind+=(.47+.29*Math.cos(2*k))*Math.exp(-dx*dx-dz*dz)
      }
      // 沿屋檐的雪舌属于同一张曲面。表面缓坡延伸到圆边再向下翻，
      // 下沿低点与顶上积雪厚度分别变化，近景看不到圆片的交线。
      const lip=1-(1-u**8)*(1-v**8)
      const drop=.5+.25*Math.sin(29*x+seed+z*3)+.17*Math.sin(57*x+9*z)+.08*Math.cos(91*x+seed)
      const edge=.22+drop*.67+.183*Math.sin(13*z+seed)
      const top=.75+wind+.15*Math.sin(5*z+seed)
      return [x*(1+.021*lip*edge),top*(1-.67*lip)-lip*(.175+.854*drop),z*(1+.075*lip*edge)]
    }
    function vertex(i,j){
      const u=i*2/N-1,v=j*2/M-1,p=point(u,v)
      const [a,b,c]=point(u+.002,v).map((t,k)=>t-point(u-.002,v)[k])
      const [d,e,f]=point(u,v+.002).map((t,k)=>t-point(u,v-.002)[k])
      const nx=e*c-f*b,ny=a*f-c*d,nz=d*b-e*a,len=Math.hypot(nx,ny,nz)||1
      return [...p,nx/len,ny/len,nz/len]
    }
    function skirt(p,q,n){
      const turn=(v,t)=>{
        const low=Math.min(-.52,v[1]-.135)
        const bend=Math.sin(t*Math.PI/2)
        return [v[0]-.011*n[0]*t*t,v[1]+(low-v[1])*bend,v[2]-.032*n[2]*t*t,n[0],-t*t*.13,n[2]]
      }
      for(let j=0;j<3;j++)quad(turn(p,j/3),turn(q,j/3),turn(q,(j+1)/3),turn(p,(j+1)/3))
    }
    for(let i=0;i<N;i++)for(let j=0;j<M;j++){
      const a=vertex(i,j),b=vertex(i+1,j),c=vertex(i+1,j+1),d=vertex(i,j+1)
      quad(a,b,c,d)
      if(!i)skirt(a,d,[-1,0,0])
      if(!j)skirt(a,b,[0,0,-1])
      if(i===N-1)skirt(b,c,[1,0,0])
      if(j===M-1)skirt(c,d,[0,0,1])
    }
    finish()
  }
  c10OrganicMeshes(shapes,ranges,quad,finish)
}

// ===== 庭院树木与灌丛：有机叶簇、枝梢叶束、局部雪面复用网格 =====
// 风向来自西北偏西；雪面局部 -X 为较厚的迎风侧，局部 Z 为长轴。
const C10_WX=-.83,C10_WZ=-.56
const C10_MASS=['c10Mass0','c10Mass1','c10Mass2','c10Mass3']
const C10_SPRAY=['c10Spray0','c10Spray1']
const C10_SNOW=['c10Snow0','c10Snow1','c10Snow2']
const C10_GREEN=['u#265c48','u#2c674f','u#1f5243','u#357458','u#285f52','u#3a7a59','u#2e6e57']
const C10_DEEP=['u#1d4c3e','u#235546','u#1e4f45','u#275e4c']
const C10_LEAF=['a#3c805c','a#4b9166','a#327454','a#549c70','a#357b62']
const C10_BARK=['w#523b30','w#64493a','w#6f5342','w#4a352c','w#7a5c49']
const C10_SNAP=['#dceafb','#e7f1fe',frost,'#e3eefc']
const C10_BERRY=['g#d1382e','g#b92a26','g#e04837','g#c42e28']

function c10Rand(seed){
  let s=(Math.floor(seed*1000)%4294967296)>>>0||2654435761
  return ()=>{s=(s+0x6D2B79F5)>>>0;let t=Math.imul(s^(s>>>15),1|s);t=(t+Math.imul(t^(t>>>7),61|t))^t;return ((t^(t>>>14))>>>0)/4294967296}
}
function c10Sub(a,b){return [a[0]-b[0],a[1]-b[1],a[2]-b[2]]}
function c10Cross(a,b){return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]}
function c10Unit(v){const l=Math.hypot(v[0],v[1],v[2])||1;return [v[0]/l,v[1]/l,v[2]/l]}

// 单片带中脊折痕与拱度的披针形叶，写入顶点四边形列表。
function c10Blade(quads,O,dir,hint,L,W,arch,fold,stations){
  const d=c10Unit(dir)
  let side=c10Cross(hint,d)
  if(Math.hypot(...side)<1e-4)side=c10Cross([1,0,0],d)
  side=c10Unit(side)
  let n=c10Unit(c10Cross(d,side))
  if(n[0]*hint[0]+n[1]*hint[1]+n[2]*hint[2]<0){side=side.map(v=>-v);n=n.map(v=>-v)}
  const pts=stations.map(t=>{
    const hw=.5*W*Math.pow(Math.max(0,Math.sin(Math.PI*Math.pow(t,.8))),.9)
    const rise=L*(arch*Math.sin(Math.PI*t)-.1*t*t)
    const C=[O[0]+d[0]*L*t+n[0]*rise,O[1]+d[1]*L*t+n[1]*rise,O[2]+d[2]*L*t+n[2]*rise]
    return {C,L:[C[0]-side[0]*hw-n[0]*fold*hw,C[1]-side[1]*hw-n[1]*fold*hw,C[2]-side[2]*hw-n[2]*fold*hw],
      R:[C[0]+side[0]*hw-n[0]*fold*hw,C[1]+side[1]*hw-n[1]*fold*hw,C[2]+side[2]*hw-n[2]*fold*hw]}
  })
  for(let k=0;k<pts.length-1;k++)for(const key of ['L','R']){
    const a=pts[k].C,b=pts[k+1].C,c=pts[k+1][key],e=pts[k][key]
    const n1=c10Cross(c10Sub(b,a),c10Sub(c,a)),n2=c10Cross(c10Sub(c,a),c10Sub(e,a))
    const sum=[n1[0]+n2[0],n1[1]+n2[1],n1[2]+n2[2]]
    let fn=Math.hypot(...sum)>1e-10?c10Unit(sum):n.slice()
    if(fn[0]*n[0]+fn[1]*n[1]+fn[2]*n[2]<0)fn=fn.map(v=>-v)
    quads.push([[...a,...fn],[...b,...fn],[...c,...fn],[...e,...fn]])
  }
}

function c10BuildShape(name,shapes,ranges,quad,finish,buildQuads,normFn=null){
  const raw=[]
  buildQuads(raw)
  // 面片间共享的顶点数组深拷贝后再归一化，避免同一顶点被重复缩放位移。
  const quads=raw.map(q=>q.map(v=>v.slice(0,6)))
  if(normFn)normFn(quads)
  else{
    let x0=Infinity,x1=-Infinity,y0=Infinity,y1=-Infinity,z0=Infinity,z1=-Infinity
    for(const q of quads)for(const v of q){
      x0=Math.min(x0,v[0]);x1=Math.max(x1,v[0]);y0=Math.min(y0,v[1]);y1=Math.max(y1,v[1]);z0=Math.min(z0,v[2]);z1=Math.max(z1,v[2])
    }
    const sx=1/(x1-x0||1),sy=1/(y1-y0||1),sz=1/(z1-z0||1),mx=(x0+x1)/2,my=(y0+y1)/2,mz=(z0+z1)/2
    for(const q of quads)for(const v of q){
      v[0]=(v[0]-mx)*sx;v[1]=(v[1]-my)*sy;v[2]=(v[2]-mz)*sz
      const nx=v[3]/sx,ny=v[4]/sy,nz=v[5]/sz,l=Math.hypot(nx,ny,nz)||1
      v[3]=nx/l;v[4]=ny/l;v[5]=nz/l
    }
  }
  shapes[name]=ranges.length
  for(const q of quads)quad(q[0],q[1],q[2],q[3])
  finish()
}

function c10OrganicMeshes(shapes,ranges,quad,finish){
  // 线性圆台枝段：底半径 .5、顶半径 .44（比 .88），相邻段按 .88 接续时端面直径严格相等，重叠边藏入邻管。
  for(const [name,sides] of [['c10Limb',10],['c10Twig',7]]){
    shapes[name]=ranges.length
    const rAt=y=>.47-.06*y,v=(i,y)=>{const a=i*Math.PI*2/sides,r=rAt(y);return [Math.sin(a)*r,y,Math.cos(a)*r]}
    const nn=i=>{const a=i*Math.PI*2/sides;return c10Unit([Math.sin(a),.06,Math.cos(a)])}
    for(let i=0;i<sides;i++){
      const N0=nn(i),N1=nn(i+1)
      quad([...v(i,-.5),...N0],[...v(i+1,-.5),...N1],[...v(i+1,.5),...N1],[...v(i,.5),...N0])
    }
    for(const [yy,ny,rr] of [[.5,1,.44],[-.5,-1,.5]]){
      const c=[0,yy,0],N=[0,ny,0]
      for(let i=0;i<sides;i++){
        const a=i*Math.PI*2/sides,b=(i+1)*Math.PI*2/sides
        quad([...c,...N],[Math.sin(b)*rr,yy,Math.cos(b)*rr,...N],[Math.sin(a)*rr,yy,Math.cos(a)*rr,...N],[...c,...N])
      }
    }
    finish()
  }

  // 叶簇团：略收底的不规则内芯 + 十二簇放射状簇生叶片，轮廓蓬松不圆。
  for(let variant=0;variant<4;variant++){
    const seed=variant*3.71+1.4,rng=c10Rand(seed*97)
    c10BuildShape('c10Mass'+variant,shapes,ranges,quad,finish,quads=>{
      const core=(u,v)=>{
        const a=u*Math.PI*2,phi=(v-.5)*Math.PI,cp=Math.cos(phi)
        const cx=cp*Math.sin(a),cy=Math.sin(phi),cz=cp*Math.cos(a)
        const r=.345*(1+.16*Math.sin(5*a+seed*1.9+1.3*Math.sin(phi*2))*Math.cos(phi*2.6-seed)
          +.11*Math.cos(3*a-2*phi+seed*2.7)+.06*Math.sin(9*a+4*phi+seed)+.04*Math.cos(14*a-7*phi+seed*3))
        const tuck=cy<0?1+.14*cy:1
        return [cx*r*tuck,cy*r*(cy<0?.72:1.06),cz*r*tuck]
      }
      const N=16,M=8,grid=[]
      for(let j=0;j<=M;j++){
        const row=[]
        for(let i=0;i<=N;i++){
          const u=i/N,v=j/M,p=core(u,v)
          const a=c10Sub(core(Math.min(1,u+.002),v),core(Math.max(0,u-.002),v))
          const b=c10Sub(core(u,Math.min(1,v+.002)),core(u,Math.max(0,v-.002)))
          const cr=c10Cross(a,b)
          let n=Math.hypot(...cr)>1e-12?c10Unit(cr):c10Unit([p[0],p[1]*2+.001,p[2]])
          if(n[0]*p[0]+n[1]*(p[1]+.02)+n[2]*p[2]<0)n=n.map(q=>-q)
          row.push([...p,...n])
        }
        grid.push(row)
      }
      for(let i=0;i<N;i++)for(let j=0;j<M;j++)quads.push([grid[j][i],grid[j][i+1],grid[j+1][i+1],grid[j+1][i]])
      // 簇生叶团：11 个枝梢莲座，每座 4 片叶向外展开，形成多尺度叶束而非光球。
      const tufts=11
      for(let t=0;t<tufts;t++){
        const yy=1-2*(t+.5)/tufts,a=t*2.399963+seed*1.37+(rng()-.5)*.35
        const phi=Math.asin(Math.max(-1,Math.min(1,yy))),u=((a/(Math.PI*2))%1+1)%1,v=phi/Math.PI+.5
        const P=core(u,v),out=c10Unit([P[0],P[1]*1.15,P[2]])
        const O=[P[0]*.94,P[1]*.94,P[2]*.94]
        const leafN=4
        for(let k=0;k<leafN;k++){
          const la=k*Math.PI*2/leafN+t*1.13+seed
          const tang=c10Unit(c10Cross(out,Math.abs(out[1])>.92?[1,0,0]:[0,1,0]))
          const bit=c10Unit(c10Cross(out,tang))
          const spread=.42+.28*rng()
          const dir=c10Unit([
            out[0]*Math.cos(spread)+(tang[0]*Math.cos(la)+bit[0]*Math.sin(la))*Math.sin(spread)+.08*Math.sin(la),
            out[1]*Math.cos(spread)+(tang[1]*Math.cos(la)+bit[1]*Math.sin(la))*Math.sin(spread)+.22,
            out[2]*Math.cos(spread)+(tang[2]*Math.cos(la)+bit[2]*Math.sin(la))*Math.sin(spread)])
          const L=(.19+.075*rng())*(yy<-.2?1.08:.96),W=L*(.45+.12*rng())
          const hint=c10Unit([out[0]*.55,1,out[2]*.55])
          c10Blade(quads,O,dir,hint,L,W,.13,.3,[0,.46,1])
        }
      }
    })
  }

  // 枝梢叶束：沿局部 +Z 生长的互生叶枝，根部深、梢头亮（a# 材质利用 local.z）。
  for(let variant=0;variant<2;variant++){
    const seed=variant*5.13+2.2,rng=c10Rand(seed*131)
    c10BuildShape('c10Spray'+variant,shapes,ranges,quad,finish,quads=>{
      const n=16
      for(let i=0;i<n;i++){
        const t=i/(n-1),a=i*2.39996+seed
        const O=[.032*Math.cos(a)*(1-.4*t),.032*Math.sin(a)*(1-.4*t),-.46+t*.92]
        const spread=1.08-.56*t+(rng()-.5)*.16
        const dir=[Math.sin(spread)*Math.cos(a),Math.sin(spread)*Math.sin(a),Math.cos(spread)]
        const hint=c10Unit([Math.cos(a),Math.sin(a),.45])
        const L=(.36-.11*t)*(.9+.2*rng())
        c10Blade(quads,O,dir,hint,L,L*(.45+.08*rng()),.12,.26,[0,.48,1])
      }
    })
  }

  // 局部雪面：薄边雪枕，外圈厚度收成薄边贴进叶里，无垂直裙边；局部 -X 迎风厚、+X 背风薄。
  // 归一化约定：局部 y=0 恰为雪枕外缘贴叶面（rim），顶部最高约 y=1，因此实例 y 传贴雪面高度即可。
  for(let variant=0;variant<3;variant++){
    const s1=variant*2.31+.8,s2=variant*4.17+1.9
    let rimSum=0,rimCnt=0
    c10BuildShape('c10Snow'+variant,shapes,ranges,quad,finish,quads=>{
      rimSum=0;rimCnt=0
      const N=22,rings=[]
      const surf=(s,a,top)=>{
        const outline=1+.16*Math.sin(3*a+s1)+.11*Math.cos(5*a+s2)+.05*Math.sin(8*a-s1*1.7)
        const R=.45*outline,x=R*s*Math.sin(a)*.95,z=R*s*Math.cos(a)*1.08
        const yEdge=(.014*Math.sin(3*a+s2)+.01*Math.cos(5*a-s1))*s
        if(!top)return [x,yEdge-.03*(1-s*s),z]
        const thick=(.3+.11*(-x/.45))*Math.pow(Math.max(0,1-Math.pow(s,2.05)),.72)
        const rip=(.02*Math.sin(13*x+8*z+s1)+.014*Math.cos(19*z-5*x+s2))*(1-s*s)
        return [x,yEdge+thick+rip,z]
      }
      const addRing=(s,top)=>{
        const row=[]
        for(let i=0;i<=N;i++){
          const a=i*Math.PI*2/N,p=surf(s,a,top)
          if(s===1&&top){rimSum+=p[1];rimCnt++}
          let n
          if(s<1e-5){n=[0,top?1:-1,0]}
          else{
            const pa=surf(s,a+.004,top),pb=surf(s,a-.004,top),ps=surf(Math.min(1,s+.004),a,top),pt=surf(Math.max(0,s-.004),a,top)
            const cr=c10Cross(c10Sub(pa,pb),c10Sub(ps,pt))
            n=Math.hypot(...cr)>1e-10?c10Unit(cr):[Math.sin(a),top?.5:-.5,Math.cos(a)]
            if(top?n[1]<0:n[1]>0)n=n.map(q=>-q)
          }
          row.push([...p,...n])
        }
        rings.push(row)
      }
      const Nring=[0,.3,.6,.85,1]
      for(const s of Nring)addRing(s,true)
      for(const s of [.65,.3,0])addRing(s,false)
      for(let r=0;r<rings.length-1;r++)for(let i=0;i<N;i++)
        quads.push([rings[r][i],rings[r+1][i],rings[r+1][i+1],rings[r][i+1]])
    },qs=>{
      const rimAvg=rimSum/rimCnt
      let x0=Infinity,x1=-Infinity,z0=Infinity,z1=-Infinity,yMax=-Infinity
      for(const q of qs)for(const v of q){
        x0=Math.min(x0,v[0]);x1=Math.max(x1,v[0]);z0=Math.min(z0,v[2]);z1=Math.max(z1,v[2])
        yMax=Math.max(yMax,v[1]-rimAvg)
      }
      const sx=1/(x1-x0),sy=1/(yMax||1),sz=1/(z1-z0),mx=(x0+x1)/2,mz=(z0+z1)/2
      for(const q of qs)for(const v of q){
        v[0]=(v[0]-mx)*sx;v[1]=(v[1]-rimAvg)*sy;v[2]=(v[2]-mz)*sz
        const nx=v[3]/sx,ny=v[4]/sy,nz=v[5]/sz,l=Math.hypot(nx,ny,nz)||1
        v[3]=nx/l;v[4]=ny/l;v[5]=nz/l
      }
    })
  }
}

// 局部 Z 对准 (dx,dy,dz) 的旋转角，并让雪面较厚的 -X 侧朝向迎风。
function c10RidgeRot(dx,dy,dz){
  const L=Math.hypot(dx,dy,dz)||1
  let ux=dx/L,uy=dy/L,uz=dz/L,yaw=Math.atan2(ux,uz)
  if(-Math.cos(yaw)*C10_WX+Math.sin(yaw)*C10_WZ<0){ux=-ux;uy=-uy;uz=-uz;yaw=Math.atan2(ux,uz)}
  return [yaw,Math.atan2(-uy,Math.hypot(ux,uz))]
}

function c10Limb(g,p,q,d,col,twig=false){
  const dx=q[0]-p[0],dy=q[1]-p[1],dz=q[2]-p[2],len=Math.hypot(dx,dy,dz)
  if(len<.004||d<=.003)return d*.88
  const ext=Math.min(len*.1,.035),L=len+2*ext,ux=dx/len,uy=dy/len,uz=dz/len
  // p 点处局部 y 对应的半径占比，使 p 端直径恰为 d、q 端恰为 .88*d
  const yp=-.5+ext/L,rP=.47-.06*yp,wBot=d/(rP/.5)
  g.detail(twig?'c10Twig':'c10Limb',(p[0]+q[0])*.5,(p[1]+q[1])*.5,(p[2]+q[2])*.5,
    wBot,L,wBot,col,Math.atan2(ux,uz),Math.atan2(Math.hypot(ux,uz),uy))
  return d*.88
}
// 折线连续枝干：每段直径按 .88 严格衔接，平滑弯曲无凸环。
function c10Chain(g,pts,d0,col,twig=true){
  let d=d0
  for(let i=0;i<pts.length-1;i++){
    const p=pts[i],q=pts[i+1]
    if(Math.hypot(q[0]-p[0],q[1]-p[1],q[2]-p[2])>.006&&d>.004)c10Limb(g,p,q,d,col,twig)
    d*=.88
  }
  return d
}
function c10Curve(S,M,E,n=4){
  const pts=[]
  for(let i=0;i<=n;i++){
    const t=i/n,u=1-t
    pts.push([S[0]*u*u+M[0]*2*u*t+E[0]*t*t,S[1]*u*u+M[1]*2*u*t+E[1]*t*t,S[2]*u*u+M[2]*2*u*t+E[2]*t*t])
  }
  return pts
}
function c10SprayDir(g,x,y,z,s,col,dx,dy,dz){
  const L=Math.hypot(dx,dy,dz)||1
  g.detail(C10_SPRAY[(Math.abs(Math.round(x*13+z*7)))%2],x,y,z,s,s,s,col,Math.atan2(dx,dz),Math.atan2(-dy/L,Math.hypot(dx,dz)/L))
}
function c10SnowOnBranch(g,p,q,d,seed){
  const rnd=c10Rand(seed),t=.3+.4*rnd()
  const mx=p[0]+(q[0]-p[0])*t,my=p[1]+(q[1]-p[1])*t,mz=p[2]+(q[2]-p[2])*t
  const [yaw,pitch]=c10RidgeRot(q[0]-p[0],q[1]-p[1],q[2]-p[2])
  const sh=Math.min(.08,Math.max(.034,d*.44)),len=Math.hypot(q[0]-p[0],q[1]-p[1],q[2]-p[2])
  g.detail(C10_SNOW[Math.floor(rnd()*3)],mx+C10_WX*d*.08,my+d*.33,mz+C10_WZ*d*.08,
    d*(1+.2*rnd()),sh,len*(.48+.24*rnd())+.04,C10_SNAP[Math.floor(rnd()*4)],yaw,pitch)
}
function c10Berries(g,x,y,z,s,rng){
  const n=2+Math.floor(rng()*3)
  for(let k=0;k<n;k++){
    const a=k*2.4+rng(),r=s*(.25+.2*rng())
    g.ball(x+Math.sin(a)*r,y+(k%2)*s*.34,z+Math.cos(a)*r,s*(.82+.3*rng()),s*.92,s*(.82+.3*rng()),C10_BERRY[Math.floor(rng()*4)])
  }
}

// 常绿庭树：主干分叉、斜上细枝、偏冠与疏密窗，簇生常绿叶片与叶束从局部雪盖下探出。
function yardTree10(g,x,z,h,type){
  const seed=x*12.9898+z*78.233+type*37.7,rng=c10Rand(seed)
  const upright=type===0,bark=C10_BARK[Math.floor(rng()*4)],bark2=C10_BARK[Math.floor(rng()*4)]
  const phase=rng()*Math.PI*2,crownDir=phase+(rng()-.5)*1.5,skew=.24+.16*rng()
  const baseY=-.05,forkY=h*(upright?.33:.29)
  const leanA=rng()*Math.PI*2,lx=Math.sin(leanA)*h*.028,lz=Math.cos(leanA)*h*.028
  const P0=[x,baseY,z],P1=[x+lx*.35,baseY+(forkY-baseY)*.36,z+lz*.35],
    P2=[x+lx*.8,baseY+(forkY-baseY)*.74,z+lz*.8],P3=[x+lx,forkY,z+lz]
  const dT=h*(upright?.07:.08)
  c10Chain(g,[P0,P1,P2,P3],dT,bark,false)
  for(let r=0;r<5;r++){
    const a=phase+r*1.31+.3*rng(),L=h*(.07+.035*rng()),dx=Math.sin(a)*L,dz=Math.cos(a)*L
    c10Chain(g,[[x,baseY+h*.055,z],[x+dx*.5,baseY+h*.02,z+dz*.5],[x+dx,baseY-.02,z+dz]],dT*.24,bark,true)
  }
  const bez=(S,M,E,t)=>{const u=1-t;return [S[0]*u*u+M[0]*2*u*t+E[0]*t*t,S[1]*u*u+M[1]*2*u*t+E[1]*t*t,S[2]*u*u+M[2]*2*u*t+E[2]*t*t]}
  const clusters=[],branchSnow=[],twigTips=[]
  // 四主枝：两条在分叉口形成明显 Y 形分杈，两条略低侧枝伸向两侧，冠幅偏向 crownDir。
  const limbSpec=[
    {a:phase+.12*(rng()-.5),dy:upright?.5:.41,rr:upright?.15:.17,start:P3},
    {a:phase+2.28+(rng()-.5)*.3,dy:upright?.36:.3,rr:upright?.21:.22,start:[P2[0],forkY*.92,P2[2]]},
    {a:phase+3.58+(rng()-.5)*.3,dy:upright?.54:.45,rr:upright?.14:.16,start:P3},
    {a:phase+5.02+(rng()-.5)*.3,dy:upright?.34:.29,rr:upright?.2:.21,start:[P2[0],forkY*.96,P2[2]]}]
  for(let li=0;li<limbSpec.length;li++){
    const L=limbSpec[li],a=L.a,side=Math.cos(a-crownDir),reach=h*L.rr*(1+skew*.8*side)
    const S=L.start,E=[P3[0]+reach*Math.sin(a),forkY+h*L.dy*(1+.12*side),P3[2]+reach*Math.cos(a)]
    E[1]=Math.min(E[1],h*(upright?.82:.76))
    const M=[(S[0]+E[0])*.5+Math.sin(a)*h*.02,forkY+(E[1]-forkY)*.4,(S[2]+E[2])*.5+Math.cos(a)*h*.02]
    const d0=dT*(li===0||li===2?.5:.45),pts=c10Curve(S,M,E,4)
    c10Chain(g,pts,d0,bark,false)
    for(let s=0;s<4;s++)branchSnow.push([pts[s],pts[s+1],d0*Math.pow(.88,s)])
    for(const t of [.34,.6,.85,1]){
      const B=bez(S,M,E,t),dNode=d0*Math.pow(.88,t*4),kCount=rng()<.2?1:2
      for(let k=0;k<kCount;k++){
        const sgn=kCount===1?(rng()<.5?-1:1):(k===0?-1:1)
        const a2=a+sgn*(.45+.52*rng())+(t===1?(rng()-.5)*.6:0)
        const elev=.56+.42*rng(),len=h*(.085+.04*rng())*(1-.08*t)
        const D=[Math.cos(elev)*Math.sin(a2),Math.sin(elev),Math.cos(elev)*Math.cos(a2)]
        const M2=[B[0]+D[0]*len*.5,B[1]+D[1]*len*.44,B[2]+D[2]*len*.5]
        const T2=[B[0]+D[0]*len*.95,B[1]+D[1]*len*1.08,B[2]+D[2]*len*.95]
        const dt=Math.max(.016,dNode*.44),sub=c10Curve(B,M2,T2,3)
        c10Chain(g,sub,dt,bark2,true)
        branchSnow.push([sub[0],sub[1],dt])
        const dens=.5+.36*side+.25*((B[1]/h)-.5)+(rng()-.5)*.46+(t===1?.08:0)
        const ox=D[0],oz=D[2],ol=Math.hypot(ox,oz)||1
        if(dens>.5){
          const cw=h*(.115+.042*rng())
          const cc=[T2[0]-D[0]*cw*.2,T2[1]-D[1]*cw*.14,T2[2]-D[2]*cw*.2]
          clusters.push({c:cc,w:cw*(.95+.2*rng()),h:cw*(.7+.16*rng()),d:cw*(.95+.2*rng()),out:[ox/ol,oz/ol],col:C10_GREEN[Math.floor(rng()*C10_GREEN.length)]})
          if(dens>.88){
            const c2=cw*(.6+.14*rng()),a3=a2+sgn*.6
            clusters.push({c:[M2[0]+Math.sin(a3)*c2*.55,M2[1]+c2*.2,M2[2]+Math.cos(a3)*c2*.55],w:c2,h:c2*.8,d:c2,out:[ox/ol,oz/ol],col:C10_GREEN[Math.floor(rng()*C10_GREEN.length)]})
          }
          if(rng()<.28)twigTips.push([T2,[D[0]+Math.sin(a2+sgn)*.3,D[1]+.3,D[2]+Math.cos(a2+sgn)*.3],h*(.022+.018*rng())])
        }else{
          // 疏枝窗：露出斜上细枝扇面，只点缀一小束叶。
          if(rng()<.45)twigTips.push([T2,[D[0],D[1]+.2,D[2]],h*(.03+.02*rng())])
          c10SprayDir(g,M2[0]+D[0]*.08,M2[1],M2[2]+D[2]*.08,h*.12,C10_LEAF[Math.floor(rng()*C10_LEAF.length)],D[0],D[1]*.7,D[2])
        }
      }
    }
  }
  // 向上弯曲的主梢补出偏峰。
  const leadTop=[P3[0]+Math.sin(crownDir)*h*.06,forkY+h*(upright?.53:.45),P3[2]+Math.cos(crownDir)*h*.06]
  const leadMid=[P3[0]+Math.sin(crownDir)*h*.015,forkY+(leadTop[1]-forkY)*.52,P3[2]+Math.cos(crownDir)*h*.015]
  const lpts=c10Curve(P3,leadMid,leadTop,4)
  c10Chain(g,lpts,dT*.56,bark,false)
  for(let s=0;s<3;s++)branchSnow.push([lpts[s],lpts[s+1],dT*.56*Math.pow(.88,s)])
  for(let k=0;k<5;k++){
    const a=crownDir+k*1.29+rng()*.35,r=h*(.04+.035*rng())
    const cc=[leadTop[0]+Math.sin(a)*r,leadTop[1]-h*.04+(k%2)*h*.03,leadTop[2]+Math.cos(a)*r]
    const cw=h*(.115+.035*rng())
    clusters.push({c:cc,w:cw,h:cw*.84,d:cw,out:[Math.sin(a),Math.cos(a)],col:C10_GREEN[Math.floor(rng()*C10_GREEN.length)]})
  }
  // 内冠深绿叶团增加厚度与色调纵深。
  for(let k=0;k<6;k++){
    const a=phase+k*1.7,r=h*(.03+.045*rng()),cw=h*(.13+.035*rng())
    clusters.push({c:[P3[0]+Math.sin(a)*r,forkY+h*(.1+.13*rng()),P3[2]+Math.cos(a)*r],w:cw,h:cw*.8,d:cw,out:[Math.sin(a),Math.cos(a)],col:C10_DEEP[k%4],inner:true})
  }
  for(const [p,D,L] of twigTips){
    const d=c10Unit(D)
    c10Chain(g,[p,[p[0]+d[0]*L*.55,p[1]+d[1]*L*.45,p[2]+d[2]*L*.55],[p[0]+d[0]*L,p[1]+d[1]*L,p[2]+d[2]*L]],Math.max(.013,h*.005),bark2,true)
  }
  // 叶片多尺度簇与迎风上侧薄边雪枕，雪缘探出常绿叶片与叶束。
  for(let si=0;si<clusters.length;si++){
    const cl=clusters[si],[cx,cy,cz]=cl.c,w=cl.w,hh=cl.h,d=cl.d
    g.detail(C10_MASS[si%4],cx,cy,cz,w,hh,d,cl.col,rng()*Math.PI*2,(rng()-.5)*.2)
    if(rng()<.82){
      const s=h*(.09+.035*rng()),off=w*.3
      c10SprayDir(g,cx+cl.out[0]*off,cy-hh*.18,cz+cl.out[1]*off,s,C10_LEAF[Math.floor(rng()*C10_LEAF.length)],cl.out[0]+(rng()-.5)*.4,.08+rng()*.35,cl.out[1]+(rng()-.5)*.4)
    }
    const exp=cl.out[0]*C10_WX+cl.out[1]*C10_WZ
    const pSnow=cl.inner?.2:Math.min(.86,Math.max(.12,.3+.38*exp+.34*(cy/h-.52)))
    if(rng()<pSnow){
      const sh=Math.min(hh*.36,w*.32)*(.88+.24*rng()),[yaw,pitch]=c10RidgeRot(cl.out[0],0,cl.out[1])
      const sx=cx+C10_WX*w*.1+cl.out[0]*w*.04+(rng()-.5)*w*.06,sz=cz+C10_WZ*d*.1+cl.out[1]*d*.04+(rng()-.5)*d*.06
      const sy=cy+hh*.4,sw=w*(.56+.2*rng()),sl=d*(.64+.24*rng())
      g.detail(C10_SNOW[Math.floor(rng()*3)],sx,sy,sz,sw,sh,sl,C10_SNAP[Math.floor(rng()*4)],yaw+(rng()-.5)*.25,pitch)
      // 雪枕下缘伸出新鲜叶束，常绿叶片从雪下钻出。
      if(rng()<.82){
        const ox=cl.out[0]*.85-C10_WX*.25,oz=cl.out[1]*.85-C10_WZ*.25
        c10SprayDir(g,sx+ox*sw*.34,sy-sh*.1,sz+oz*sl*.32,h*(.08+.03*rng()),C10_LEAF[(si+2)%C10_LEAF.length],ox,.25+rng()*.25,oz)
      }
    }
  }
  for(const [p,q,d] of branchSnow){
    const mx=(p[0]+q[0])*.5,mz=(p[2]+q[2])*.5
    const wDir=((mx-x)*C10_WX+(mz-z)*C10_WZ)/(Math.hypot(mx-x,mz-z)||1)
    if(rng()<.32+.44*wDir)c10SnowOnBranch(g,p,q,d,seed+mx*17+mz*31)
  }
  if(rng()<.6)for(let k=0;k<3;k++){
    const cl=clusters[Math.floor(rng()*clusters.length)]
    c10Berries(g,cl.c[0]+cl.out[0]*cl.w*.46,cl.c[1]-cl.h*.14,cl.c[2]+cl.out[1]*cl.d*.46,Math.min(.058,h*.012),rng)
  }
}

// 单丛灌木：每团叶都连在可见主枝上，长短枝交错，雪偏迎风上侧，少量红果与低处积雪。
function shrub10(g,x,y,z,w,h,d){
  const rng=c10Rand(x*31.7+z*17.3+w*5.1),base=Math.max(-.06,y-h*.5)
  const rMin=Math.min(w,d),t0=rng()*Math.PI*2,tufts=[]
  const nB=Math.round((rMin<.85?4:8)+3*Math.min(1.4,Math.max(w,d)/rMin))
  for(let i=0;i<nB;i++){
    const a=i*2.39996+t0+(rng()-.5)*.4,tier=i%3,r=.26+.16*rng()
    const hFrac=tier===0?.7+.2*rng():tier===1?.48+.22*rng():.3+.2*rng()
    const tx=x+Math.sin(a)*w*r,tz=z+Math.cos(a)*d*r,ty=base+h*hFrac
    const root=[x+Math.sin(a)*w*.05,base-.02,z+Math.cos(a)*d*.05]
    const mid=[x+(tx-x)*.36,base+(ty-base)*.58,z+(tz-z)*.36]
    c10Chain(g,c10Curve(root,mid,[tx,ty,tz],3),rMin*(tier===0?.044:.034),barkPick(rng),true)
    tufts.push({X:tx,Y:ty,Z:tz,a,cw:rMin*(tier===0?.64:.58)*(.88+.26*rng()),tier})
    // 从主枝腰部分出的侧芽小枝，带出次级小团叶，长短交错。
    if(tier!==2&&rng()<.6){
      const a2=a+(rng()<.5?-.85:.85),sx=mid[0]+Math.sin(a2)*rMin*.22,sz=mid[2]+Math.cos(a2)*rMin*.22,sy=mid[1]+h*.14
      c10Chain(g,[mid,[(mid[0]+sx)*.5,(mid[1]+sy)*.5,(mid[2]+sz)*.5],[sx,sy,sz]],rMin*.024,barkPick(rng),true)
      tufts.push({X:sx,Y:sy,Z:sz,a:a2,cw:rMin*.46*(.85+.3*rng()),tier:2})
    }
  }
  for(let i=0;i<tufts.length;i++){
    const {X,Y,Z,a,cw,tier}=tufts[i],cwH=cw*(.72+.16*rng())
    g.detail(C10_MASS[i%4],X,Y,Z,cw,cwH,cw*(.92+.16*rng()),tier===0&&i%4===0?C10_DEEP[i%4]:C10_GREEN[(i*3)%7],a,(rng()-.5)*.28)
    if(i%2===0||tier!==0)c10SprayDir(g,X+Math.sin(a)*cw*.3,Y-cwH*.16,Z+Math.cos(a)*cw*.3,rMin*(.44+.15*rng()),C10_LEAF[i%5],Math.sin(a),.12+rng()*.3,Math.cos(a))
    const exp=Math.sin(a)*C10_WX+Math.cos(a)*C10_WZ
    if(rng()<.36+.34*exp+.22*((Y-base)/h-.5)){
      const sh=cwH*(.28+.1*rng()),[yaw,pitch]=c10RidgeRot(Math.sin(a)+C10_WX*.6,0,Math.cos(a)+C10_WZ*.6)
      const sx=X+C10_WX*cw*.1,sz=Z+C10_WZ*cw*.1,sy=Y+cwH*.4
      g.detail(C10_SNOW[i%3],sx,sy,sz,cw*(.5+.16*rng()),sh,cw*(.62+.2*rng()),C10_SNAP[i%4],yaw,pitch)
      if(rng()<.68)c10SprayDir(g,sx-Math.sin(a)*cw*.2,sy-sh*.08,sz-Math.cos(a)*cw*.2,rMin*.4,C10_LEAF[(i+1)%5],Math.sin(a)*.4+.3,.3,-Math.cos(a)*.2)
    }
    if(rng()<.26)c10Berries(g,X+Math.sin(a)*cw*.46,Y-cwH*.06,Z+Math.cos(a)*cw*.46,Math.min(.056,rMin*.045),rng)
  }
  // 低处落雪只在迎风脚边成小片贴地，背风脚边露出枝干和地面石板；小花箱内已有雪土不另铺。
  if(rMin>=.85)for(let k=0;k<3;k++){
    const a=Math.atan2(C10_WX,C10_WZ)+(k-1)*.9+.25*rng(),r=.2+.1*rng()
    const sx=x+Math.sin(a)*w*r,sz=z+Math.cos(a)*d*r
    g.detail(C10_SNOW[(k+1)%3],sx,base+.018,sz,rMin*(.38+.14*rng()),.06+.025*rng(),rMin*(.44+.16*rng()),k===1?C10_SNAP[2]:C10_SNAP[0],Math.atan2(C10_WX,C10_WZ)+(rng()-.5)*.5,0)
  }
}
function barkPick(rng){return C10_BARK[Math.floor(rng()*C10_BARK.length)]}

// 连片灌丛：沿直线连续咬合的冠团，高低随主枝起伏，雪带断续偏迎风，根脚枝条与石板不被雪埋。
// baseY 为灌丛生根面，H 为枝叶主体高度，depth 为横向厚度，opt.snowSide 指定脚边雪偏侧（局部法向侧号）。
function hedgeRun10(g,x0,z0,x1,z1,baseY,H,depth,seed=1,opt={}){
  const rng=c10Rand(seed*7.31),dx=x1-x0,dz=z1-z0,L=Math.hypot(dx,dz)
  if(L<.2)return
  const ux=dx/L,uz=dz/L,px=-uz,pz=ux,yawRun=Math.atan2(ux,uz)
  const n=Math.max(2,Math.round(L/Math.max(.36,depth*.8))),step=L/n
  const sideB=opt.snowSide!==undefined?opt.snowSide:(px*C10_WX+pz*C10_WZ>=0?1:-1)
  const nodes=[]
  for(let i=0;i<n;i++){
    const t=(i+.5+(rng()-.5)*.4)/n
    const wave=.85+.21*Math.sin(i*1.13+seed*1.7)+.12*Math.sin(i*2.59-seed*.6)+(rng()-.5)*.16
    const hi=H*wave,lat=(rng()-.5)*depth*.16
    nodes.push({X:x0+dx*t+px*lat,Z:z0+dz*t+pz*lat,t,hi,lat})
  }
  // 根部多茎弓形外展与交错斜枝连成灌丛骨架，枝干斜跨相邻节点、自然缠连。
  for(let i=0;i<n;i++){
    const p=nodes[i],dt=Math.max(.017,depth*.054),col=barkPick(rng)
    for(let b=0;b<3;b++){
      // 根点聚拢、枝端同向散开，枝干向外分叉而不交叉成井字架。
      const along=(rng()-.5)*step*1.1,off=(rng()-.5)*depth*.5
      const root=[p.X+ux*along*.15,baseY-.04,p.Z+uz*along*.15]
      const top=[p.X+px*off+ux*along,baseY+p.hi*(.52+.2*rng()),p.Z+pz*off+uz*along]
      const mid=[root[0]+(top[0]-root[0])*.3,baseY+p.hi*(.22+.06*rng()),root[2]+(top[2]-root[2])*.3]
      c10Chain(g,[root,mid,top],dt*(b===0?1.05:.8),col,true)
    }
    if(i<n-1){
      const q=nodes[i+1],yA=baseY+p.hi*(.32+.12*rng()),yB=baseY+q.hi*(.32+.12*rng())
      const M=[(p.X+q.X)*.5+px*(rng()-.5)*depth*.1,(yA+yB)*.5+H*.03,(p.Z+q.Z)*.5+pz*(rng()-.5)*depth*.1]
      c10Chain(g,[[p.X,yA,p.Z],M,[q.X,yB,q.Z]],dt*.5,col,true)
    }
  }
  // 沿程拉长的主团彼此大幅咬合，侧团高低错位鼓出，形成连续起伏灌丛而非圆球串。
  for(let i=0;i<n;i++){
    const p=nodes[i],cl=p.hi,ch=cl*.54,cw=depth*(.92+.18*rng()),cy=baseY+cl*.62
    const col0=C10_GREEN[(i+Math.abs(Math.floor(seed)))%C10_GREEN.length]
    g.detail(C10_MASS[i%4],p.X,cy,p.Z,cw,ch,Math.max(cw,step*1.85),col0,yawRun+(rng()-.5)*.28,(rng()-.5)*.1)
    p.crest=cy+ch*.5
    // 每节点一只交错侧团（左右交替并偶有留缺），相邻节点互补包住两侧，避免对称双球。
    const s=i%2?1:-1,back=s===sideB
    if(rng()<.88){
      const offS=depth*(back?.2:.23),cw2=cw*(back?.72:.68)*(.92+.2*rng()),ch2=ch*(.84+.16*rng())
      const dyS=back?(i%3===0?cl*.04:-cl*.07):-cl*.18
      const BX=p.X+px*s*offS+ux*(s>0?1:-1)*step*.22,BZ=p.Z+pz*s*offS+uz*(s>0?1:-1)*step*.22,BY=cy+dyS
      g.detail(C10_MASS[(i+1)%4],BX,BY,BZ,cw2,ch2,Math.max(cw2,step*1.6),C10_GREEN[(i*3+1)%7],yawRun+(rng()-.5)*.35,0)
      if(rng()<(back?.2:.38))c10Berries(g,BX+px*s*cw2*.44,BY-ch2*.06,BZ+pz*s*cw2*.44,Math.min(.058,depth*.085),rng)
      if(rng()<.55)c10SprayDir(g,BX+px*s*cw2*.28,BY-ch2*.18,BZ+pz*s*cw2*.28,Math.min(depth*1.05,.54),C10_LEAF[i%5],px*s+ux*.2,.2,pz*s+uz*.2)
    }
    if(i%3===0){
      const ly=baseY+cl*.34
      g.detail(C10_MASS[(i+3)%4],p.X+px*sideB*depth*.14,ly,p.Z+pz*sideB*depth*.14,cw*.5,ch*.48,step*1.35,C10_DEEP[i%4],yawRun,0)
    }
    if(i%3===1)c10SprayDir(g,p.X-px*sideB*depth*.05,baseY+cl*.88,p.Z-pz*sideB*depth*.05,Math.min(depth*1.3,.56),C10_LEAF[i%5],ux*.22+px*sideB*.15,1,pz*.2)
  }
  // 风积雪带场：低频场决定数米长的连续覆雪段与数米长的露绿段，内部雪片重叠成蜿蜒雪带。
  const f1=.55+Math.abs(Math.sin(seed))*.35,f2=1.3+Math.abs(Math.cos(seed*1.7))*.4
  const windLat=(C10_WX*px+C10_WZ*pz) // 风在灌丛横向的投影
  const crestAt=t=>{
    let hSum=0,wSum=0
    for(const p of nodes){const w=Math.max(0,1-Math.abs(p.t-t)*n*.85);hSum+=(p.crest-baseY)*w;wSum+=w}
    return hSum/(wSum||1)
  }
  let idx=0
  for(let sPos=.18;sPos<L-.15;sPos+=.42,idx++){
    const t=sPos/L
    const field=.62*Math.sin(sPos*.62+f1*4.1)+.38*Math.sin(sPos*1.47-seed*1.3)
    if(field<-.02)continue
    const strength=Math.min(1,(field+.02)*1.5)
    const hC=crestAt(t)
    const meander=.07*Math.sin(sPos*2.3+seed),latShift=windLat*depth*(.1+.15*strength)+meander*depth
    const X=x0+dx*t+px*latShift,Z=z0+dz*t+pz*latShift
    const slope=(crestAt(Math.min(1,t+.05))-crestAt(Math.max(0,t-.05)))/Math.max(.3,L*.1)
    const [yaw,pitch]=c10RidgeRot(ux,Math.max(-.3,Math.min(.3,slope)),uz)
    const sw=depth*(.42+.3*strength+.1*Math.sin(sPos*3.7)),sh=Math.min(.21,Math.max(.09,H*(.12+.1*strength)))
    const sy=baseY+hC-H*(.06+.04*strength)
    g.detail(C10_SNOW[idx%3],X,sy,Z,sw,sh,.74+.26*strength+.1*Math.sin(sPos*5.1),C10_SNAP[(((idx+Math.floor(seed))%4)+4)%4],yaw+(rng()-.5)*.08,pitch)
    // 雪被中钻出的常绿小叶束，打散光滑雪面。
    if(idx%4===1)c10SprayDir(g,X+px*windLat*sw*.18,sy+sh*.48,Z+pz*windLat*sw*.18,.34,C10_LEAF[idx%5],px*windLat+.3,.8,pz*windLat)
  }
  // 脚边低雪只在指定侧成小片贴地，不铺连续雪裙、不漫上石板。
  const nLow=Math.max(2,Math.round(L/2.2))
  for(let k=0;k<nLow;k++){
    const t=(k+.2+.6*rng())/nLow,X=x0+dx*t+px*sideB*depth*.2,Z=z0+dz*t+pz*sideB*depth*.2
    g.detail(C10_SNOW[k%3],X,baseY+.014,Z,depth*(.24+.1*rng()),.05+.02*rng(),step*1.3*(.6+.3*rng()),C10_SNAP[0],yawRun,0)
  }
}

function border10(g,x,z,w,d){
  // 花箱外廓不变，顶盖改为木框边条加深土面，灌丛与低雪留在土面内。
  g.soft(x,.179,z,w,.39,d,'w#82513b')
  const rw=w+.06,rd=d+.06,rail=.068,railY=.385
  g.box(x,.386,z,Math.max(.06,w-.04),.028,Math.max(.06,d-.04),'#4c3c34')
  if(w>=d){
    for(const s of [-1,1])g.soft(x,railY,z+s*(rd/2-rail/2),rw,.075,rail,'w#b9835c')
    for(const s of [-1,1])g.soft(x+s*(rw/2-rail/2),railY,z,rail,.075,Math.max(.05,rd-2*rail+.01),'w#a6724e')
  }else{
    for(const s of [-1,1])g.soft(x+s*(rw/2-rail/2),railY,z,rail,.075,rd,'w#b9835c')
    for(const s of [-1,1])g.soft(x,railY,z+s*(rd/2-rail/2),Math.max(.05,rw-2*rail+.01),.075,rail,'w#a6724e')
  }
  const alongX=w>=d,L=(alongX?w:d)-.24,D=(alongX?d:w)
  const x0=alongX?x-L*.5:x,x1=alongX?x+L*.5:x,z0=alongX?z:z-L*.5,z1=alongX?z:z+L*.5
  const snowSide=alongX?-1:1
  hedgeRun10(g,x0,z0,x1,z1,.4,.64,Math.min(D*.88,.92),x*3.1+z*7.7,{snowSide})
}

function infill10(g){
  // 砖铺只延至现有地块边界。裸露的雪底比人行道低 16 厘米。
  for(const r of [[-62,32.6,-26,53.6],[38,32.6,57,53.6],[-36,-39,-16,21],[36,-39,53,21]])
    strip(g,...r,'k#b5a596',-.013)
  for(const r of [[-29,-39,-28.5,-25],[-20.5,-39,-20,-25],[40,-39,41,-22],[52,-39,53,-22],
      [42,32.6,53,47],[-57,32.6,-45,46.6],[-41,32.6,-26,46.6],[-28,46.6,-26,50.6],
      [-62,50.6,-46,62.6],[41,51,55,62.6],[-29,-9,-26,21],
      [36,-9,49,21],[-29,-25,-20,-13],[40,-22,53,-13],[-29,-13,-16,-9.01]]){
    strip(g,...r,'k#b5a596',.018)
  }
  for(const r of [[42.57,40,.91,7.3],[52.47,40,.79,7.4],[-34,46.31,10.6,.51],
      [-26.49,41,.81,8.54],[-46,39.1,1.21,5.9],[40.51,-28.71,.8,10.75],
      [52.55,-28.71,.7,10.75],[-27.43,6.6,1.4,11.8],[47.9,6.6,1.12,11.8]])border10(g,...r)
  for(const r of [[-50.91,42.66,10.17,1.04],
      [-54,62.97,12.16,.77],[48,63.44,10.59,.82],[-28.84,51.87,1.01,2.28]])border10(g,...r)
  const shop=frame(g,-51,42)
  for(const x of [-3.84,0,3.84])window10(shop,x,1.813,0,2.544,iron,x!==0)
  for(const [x,z] of [[-26.51,45.83],[43.35,45.05],[51.24,45.05]]){
    snowCedar(g,x,z,3.51+.75*Math.cos(x))
  }
}
function window10(f,x,y,z,w,c,lit,indoor=false){
  f.box(x,y,z,w,1.62,.124,c)
  f.box(x,y,z+.078,w-.17,1.432,.058,lit?'+f6bc73':'g#3b556d')
  for(let k=-1;k<=1;k++)f.box(x+w*.24*k,y,z+.135,.059,1.48,.064,c)
  f.box(x,y+.26,z+.16,w,.071,.071,c)
  f.soft(x,y-.84,z+.15,w+.19,.15,.44,c)
  if(indoor)return
  f.soft(x,y-.752,z+.21,w+.17,.115,.38,frost)
  f.box(x,y+.934,z+.15,w+.32,.142,.66,slate,0,.14)
  f.soft(x,y+1.032,z+.16,w+.36,.105,.68,frost,0,.14)
}
function shopWalls10(g,f,i,x,z,w,d,h){
  const pitch=i===4?.08:.277,rise=d*.5*Math.tan(pitch)
  f.gable(0,h+rise*.5-.045,-d/2,w+.012,rise+.12,d,'w#bf8e64')
  for(const sign of [-1,1]){
    const side=frame(g,x+sign*w/2,z+d/2,sign*Math.PI/2)
    side.box(0,h,0,d+.14,.19,.16,timber)
    side.box(0,.32,0,d,.64,.13,slate)
    for(const q of [-1,1]){
      rod07(side,0,h+rise,.074,q*d*.5,h,.074,.16,timber)
      window10(side,q*d*.25,1.9,.038,1.76,timber,q===sign)
      side.box(q*(d/2-.18),h*.5,.03,.179,h,.164,timber)
    }
    if(rise>.6)for(let k=-2;k<=2;k++)side.box(0,h+.47+k*.102,.1,1.33-.09*k,.066,.11,timber)
  }
  const rear=frame(g,x,z+d)
  rear.box(0,.303,.006,w,.617,.17,slate)
  rear.box(0,h-.123,.06,w+.132,.199,.224,timber)
  for(let k=-2;k<=2;k++)rear.box(k*(w-.31)*.25,h*.5,.06,.15,h,.154,timber)
  for(const q of [-1,1]){
    window10(rear,q*w*.364,1.93,.072,w*.18,timber,q>0||i===3)
    tin09(rear,q*(w*.5-.33),h*.48,.214,.125,h*.95,iron)
    for(let k=0;k<4;k++)rear.box(q*(w*.5-.33),.47+k*.98,.215,.173,.06,.191,brass07)
  }
  rear.box(0,1.944,.123,w*.404,1.749,.111,slate)
  for(let k=-1;k<=1;k++){
    const X=k*w*.119
    rear.box(X,1.91,.198,w*.109,1.458,.053,'#ffe8c6')
    rear.box(X,2.027,.242,w*.094,.953,.05,palette07[(i+k+1)%5])
    if(i===3){
      rear.ball(X+.17,2.239,.284,.27,.266,.03,'#ffe698')
      for(let n=0;n<3;n++)rear.ball(X-.29+n*.27,1.737,.284,.69,.277+.107*n,.042,frost)
    }else star07(rear,X,2.053,.304,.31,ivory07)
    rear.box(X,1.368,.244,w*.071,.046,.031,timber)
  }
  if(i===3||i===5){
    for(const q of [-1,1])lantern06(rear,q*w*.23,2.81,.34,.82,false)
  }else cycle07(rear,-w*.31,.74,trades07[i])
}

function backLane10(f,i,wood){
  // 从门面的局部坐标转向后巷，窗下柜和灯箱按店的货品变化。
  const r=frame(f,0,-8,Math.PI)
  if([0,1,4,5,6,7,10,11].includes(i)){
    const sign=(i%2?1:-1)*([0,1,6,7].includes(i)?-1:1)
    const end=frame(f,3.49*sign,-5.48,sign*Math.PI/2)
    window10(end,0,1.827,0,2.474,bean09,i%3!==1)
    for(const u of [-2,2])end.box(u,2.18,0,.18,4.35,.157,bean09)
    end.box(0,.29,0,5,.543,.171,slate)
  }
  r.box(0,.258,.027,6.99,.52,.137,slate)
  for(const x of [-3.34,3.34])r.box(x,2.18,.05,.173,4.36,.183,bean09)
  r.box(0,3.776,.076,6.97,.154,.211,bean09)
  const side=i%3===1?-1:1
  window10(r,side*1.361,1.992,.042,2.74,bean09,i%4!==1)
  const X=-1.74*side
  if(i%4===0){
    r.soft(X,1.146,.476,1.571,2.271,.963,i?'p#23605c':'p#b63232')
    r.soft(X,2.321,.476,1.61,.139,1.003,frost)
    r.box(X,1.587,.971,1.358,1.035,.044,'+ffe7a6')
    for(let j=0;j<18;j++){
      const u=X-.53+j%6*.211,y=1.899-Math.floor(j/6)*.326
      tin09(r,u,y,1.02,.154,.217,palette07[(i+Math.floor(j/2))%5])
      r.box(u,y,1.097,.117,.05,.021,milk)
      r.ball(u,y-.14,1.069,.083,.039,.041,'+4effbe')
    }
    r.box(X,.397,.986,1.079,.258,.051,iron)
    board06(r,20,X-.22,.837,.99,.775,.269)
    r.box(X+.479,.842,1,.246,.241,.09,iron)
  }else{
    r.box(X,1.92,.094,1.67,2.127,.172,bean09)
    r.box(X,1.92,.19,1.49,1.941,.053,'#ffe9b7')
    r.box(X,2.111,.238,1.249,1.29,.068,trades07[i])
    star07(r,X,2.161,.303,.46,ivory07)
    board06(r,i+2,X,1.257,.257,1.34,.337)
    if(i%4===2)cycle07(r,side*1.134,.77,trades07[i])
    else border10(r,side*1.321,.54,2.87,.762)
  }
  lantern06(r,-side*.234,3.079,.454,.798,i%3===0)
}
function entrance10(f,x,z,c){
  return doorFrame10(f,x,z,1.5,2.28,c,{y0:.05,innerV:z-.34,vestD:1.0})
}
function marketCounter10(f,i,counter,wood){
  // 门位局部 u=-2.295 不动（对齐 Plan.Shops.street 的偏侧门位），柜台与左墙架让出凹进门厅。
  const sp=doorCut10(-2.295,-.42,1.60,2.16,{y0:.258,innerV:-.88,vestD:1.45})
  const goods=['bowl','box','paper','jar','box','bowl'][i%6]
  doorFrame10(f,-2.295,-.42,1.60,2.16,wood,{y0:sp.y0,innerV:sp.innerV,vestD:sp.vestD,glass:'g#ffe2ad',casing:wood,accent:trades07[i],goods})
  // 门套外侧与摊位侧墙内面（-3.284）之间的 7.9cm 木填缝，端面与门套平接。
  f.box((-3.284+sp.holeU0)/2,(sp.y0+sp.topY)/2,(sp.vBack+sp.z)/2,sp.holeU0+3.284,sp.topY-sp.y0,sp.z-sp.vBack,wood)
  // 摊位木地板前缘（v=.001，高 .258）外三级浅踏步，落在街道铺装 .023 上，互不叠模。
  const steps=[[.001,.20,.252],[.20,.39,.175],[.39,.58,.098]]
  for(const [v0,v1,yt] of steps){
    f.box(-2.295,(.023+yt)/2,(v0+v1)/2,1.50,yt-.023,v1-v0,'#9d8f80')
    f.box(-2.295,yt+.004,(v0+v1)/2,1.08,.008,v1-v0-.03,'f#8e3230')
  }
}
function terrace10(f){
  for(const x of [-.69,1.55]){
    tin09(f,x,.439,.477,.143,.835,iron)
    tin09(f,x,.826,.477,1.048,.121,wood09)
    for(const q of [-1,1]){
      tin09(f,x+q*.65,.249,.455,.481,.447,bean09)
      tin09(f,x+q*.65,.489,.455,.51,.104,'p#bf3827')
      tin09(f,x+q*.282,.957,.493,.195,.15,glaze09)
    }
    tin09(f,x,1.024,.477,.39,.268,coal09)
    tin09(f,x,1.152,.477,.354,.032,'+f66b2c')
  }
}
function winterCourt10(f,kind,w,d){
  if(!kind)return
  // 雪灯拱门后的小冰池，水边低雪和花枝围出弧线，中央给长椅上的合影留空。
  f.ball(-.32,.031,-7.38,6.27,.151,4.52,'g#68aaba')
  for(let j=0;j<27;j++){
    const a=j*2.39996,r=.93+.084*Math.sin(j*6.91),x=-.32+3.05*r*Math.sin(a),z=-7.38+2.3*r*Math.cos(a)
    f.ball(x,.117,z,1.09,.43+.19*Math.cos(j),.854,'#526276',a)
    f.ball(x,.298+.087*Math.cos(j),z,.978,.246,.807,frost,a)
    if(j%5===0)leafSpray(f,x,.337,z,.59,j,8)
  }
  for(let j=0;j<6;j++)f.ball(.91*Math.sin(j*.7),.116,-6.73-j*.365,1.4-.117*j,.018,.074,'#cce8ee',.18)
  for(const x of [-3.77,3.66]){
    shrub10(f,x,.58,-6.5,1.47,1.34,2.84)
    for(let j=0;j<3;j++){
      const z=-5.24-1.55*j
      tin09(f,x,.438,z,.166,.88,bean09)
      lantern06(f,x,1.059,z,.789,false)
      f.ball(x,1.348,z,.578,.176,.538,frost)
    }
  }
  for(const [x,z,k] of [[-1.24,-7.74,.96],[.63,-7.07,.63],[1.21,-8.18,.44]]){
    f.ball(x,.174,z,.698*k,.212,.55*k,'#eaf9ff')
    f.ball(x,.332,z,.452*k,.398*k,.441*k,'+ffca67')
    for(const s of [-1,1])f.ball(x+s*.161*k,.607*k+.09,z,.16*k,.472*k,.156*k,'+ffe5b2',0,s*.231)
  }
}
