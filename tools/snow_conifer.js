// 冬日海港小镇冷杉/云杉：复用轮生枝、针叶簇与下坠雪枕网格，替换条纹圆锥路障式 fir。
// 纯经典脚本（无模块、无 Node 依赖、无随机数，全部相位由 x/z/h/base 确定性散列得出）。
//
// 主会话接入说明（本文件不自行注册到其它文件）：
// 1) 网格注册：在 冬街绘制.js 的 streetMeshes06() 中，于其它 snow 网格之后、return 之前追加：
//      if(typeof coniferMeshes24==='function')coniferMeshes24(shapes,ranges,quad,finish)
//    并在 tools/bake_snow_street.cjs 的 snow_*.js 清单里加入 'conifer'。
// 2) hillFir06：保留原函数开头的步道/山体避让判断与 y0=...，将 y0 之后的 b(...) 主干与全部 c(...) 圆锥
//    替换为一次调用（near 由调用点按近郊/远山传布尔值）：
//      ridgeFir24(g,x,z,h,y0,near)
// 3) smallFir：保留 snowCedar 提前返回分支，将函数后半段退化的 g.box 主干与双层 g.cone 圆锥替换为：
//      ridgeFir24(g,x,z,h,base,true)
//    注意：ridgeFir24 自带主干（w# 木色、下粗上细），调用点不要再保留旧主干，以免双主干重叠。
//    base 为绝对地面高度（缺省按 0）；near===true 为近郊档（约 1500 面），否则为远山档（硬上限 <700 面）。

function conifer24Hash(n){
  let s=(n|0)+0x9e3779b9|0
  s=Math.imul(s^(s>>>16),0x85ebca6b)>>>0
  s=Math.imul(s^(s>>>13),0xc2b2ae35)>>>0
  return ((s^(s>>>16))>>>0)/4294967296
}

function conifer24Sub(a,b){return [a[0]-b[0],a[1]-b[1],a[2]-b[2]]}
function conifer24Cross(a,b){return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]}
function conifer24Unit(v){
  const l=Math.hypot(v[0],v[1],v[2])||1
  return [v[0]/l,v[1]/l,v[2]/l]
}
function conifer24Lerp(a,b,t){return [a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t]}

// 冷杉枝（V 折中脊 + 左右错列针叶簇齿 + 下坠后翘起的 S 弧）。局部范围 x∈[-.5,.5]、y∈[-.5,.5]、z∈[-.5,.5]，根在 z=-.5。
function conifer24BoughSpec(kind){
  const cache=conifer24BoughSpec._cache||(conifer24BoughSpec._cache={})
  if(cache[kind])return cache[kind]
  const table={
    b0:{u:[0,.18,.33,.54,.74,1],wL:[.02,.35,.15,.42,.17,.012],wR:[.02,.16,.40,.16,.36,.012],arch:[-.62,.58,.34],sway:.032,seed:1.3,fold:.30},
    b1:{u:[0,.17,.32,.53,.75,1],wL:[.02,.39,.17,.45,.20,.012],wR:[.02,.19,.44,.18,.40,.012],arch:[-.50,.38,.38],sway:.046,seed:2.7,fold:.27},
    b2:{u:[0,.16,.31,.53,.73,1],wL:[.02,.31,.10,.38,.12,.01],wR:[.02,.11,.35,.10,.33,.01],arch:[-.80,.62,.46],sway:.05,seed:4.1,fold:.32},
    bf:{u:[0,.22,.42,.68,1],wL:[.02,.38,.15,.35,.012],wR:[.02,.16,.40,.14,.012],arch:[-.60,.52,.36],sway:.032,seed:1.9,fold:.28},
    s0:{u:[0,.30,.64,1],wL:[.02,.32,.18,.012],wR:[.02,.21,.34,.012],arch:[-.28,.46,.20],sway:.022,seed:3.3,fold:.24},
    s1:{u:[0,.28,.62,1],wL:[.02,.24,.30,.012],wR:[.02,.35,.16,.012],arch:[-.20,.52,.18],sway:.026,seed:5.2,fold:.23}
  }
  const p=table[kind]||table.b0,M=p.u.length-1,N=M+1
  const raw=[]
  for(let i=0;i<N;i++){
    const u=p.u[i],a=p.arch[0],b=p.arch[1],c=p.arch[2]
    const arch=a*u+b*u*u+c*u*u*u
    const zC=u-.5
    const xc=p.sway*Math.sin(u*4.6+p.seed)*Math.sin(Math.PI*u)
    const yC=arch+.026
    const yL=arch-p.fold*p.wL[i]+.01*Math.sin(i*2.1+p.seed)
    const yR=arch-p.fold*p.wR[i]+.01*Math.cos(i*1.7+p.seed)
    raw.push([xc-p.wL[i],yL,zC],[xc,yC,zC],[xc+p.wR[i],yR,zC])
  }
  let x0=Infinity,x1=-Infinity,y0=Infinity,y1=-Infinity
  for(const v of raw){
    x0=Math.min(x0,v[0]);x1=Math.max(x1,v[0])
    y0=Math.min(y0,v[1]);y1=Math.max(y1,v[1])
  }
  const sx=1/(x1-x0||1),sy=1/(y1-y0||1),mx=(x0+x1)*.5,my=(y0+y1)*.5
  const pts=raw.map(v=>[(v[0]-mx)*sx,(v[1]-my)*sy,Math.max(-.5,Math.min(.5,v[2]))])
  const quads=[]
  for(let i=0;i<M;i++){
    quads.push([i*3,(i+1)*3,(i+1)*3+1,i*3+1])
    quads.push([i*3+2,i*3+1,(i+1)*3+1,(i+1)*3+2])
  }
  const norm=new Array(pts.length)
  for(let i=0;i<N;i++)for(let side=0;side<3;side++){
    const ia=Math.max(0,i-1),ib=Math.min(M,i+1)
    const dS=conifer24Sub(pts[ib*3+side],pts[ia*3+side])
    const dW=side===0?conifer24Sub(pts[i*3+1],pts[i*3]):side===2?conifer24Sub(pts[i*3+2],pts[i*3+1]):conifer24Sub(pts[i*3+2],pts[i*3])
    let n=conifer24Cross(dS,dW)
    if(n[1]<0)n=[-n[0],-n[1],-n[2]]
    norm[i*3+side]=conifer24Unit(n)
  }
  const spec={M,pts,norm,quads}
  cache[kind]=spec
  return spec
}

// 雪枕：局部 x∈[-.5,.5]、z∈[-.5,.5]，y=0 为外缘平均贴枝面、顶部约 y=1、下坠雪唇最低约 y=-.3。
function conifer24SnowSpec(variant,far){
  const key=(far?'f':'n')+variant
  const cache=conifer24SnowSpec._cache||(conifer24SnowSpec._cache={})
  if(cache[key])return cache[key]
  const seeds=[[.7,2.1,3.6],[2.4,.6,5.1],[4.3,3.5,1.2],[1.6,4.8,2.8]]
  const cfg=seeds[far?3:variant%3],s1=cfg[0],s2=cfg[1],sagA=cfg[2]
  const N=6
  const surf=(s,a)=>{
    const lobe=1+.16*Math.sin(3*a+s1)+.11*Math.cos(2*a-s2)+.06*Math.sin(5*a+s1*1.7)
    const r=.5*s*lobe,x=r*Math.sin(a),z=r*Math.cos(a)*1.12
    const droop=(-.05-.23*Math.pow(Math.max(0,Math.cos(a-sagA)),2.2)-.06*Math.sin(3*a+s2))*Math.pow(s,2.4)
    const dome=Math.pow(Math.max(0,1-s*s),.62)*(1+.1*(-x*2))*.88
    const y=dome+droop+.022*Math.sin(7*a+s2)*s*(1-s)
    return [x,y,z]
  }
  const sList=far?[.05,1]:[.05,.58,1]
  const rawRings=sList.map(s=>{
    const row=[]
    for(let j=0;j<=N;j++)row.push(surf(s,j/N*Math.PI*2))
    return row
  })
  // 参数法线用有限差分求得平滑雪面方向（含外缘下坠），再按归一化缩放修正。
  const rawN=(s,a)=>{
    const eps=1e-3
    const p0=surf(s,a),ps=surf(Math.min(1,s+eps),a),pa=surf(s,a+eps)
    const ds=s<1-eps*2?conifer24Sub(ps,p0):conifer24Sub(p0,surf(s-eps,a))
    const da=conifer24Sub(pa,p0)
    let n=conifer24Cross(ds,da)
    if(n[1]<0)n=[-n[0],-n[1],-n[2]]
    return n
  }
  let x0=Infinity,x1=-Infinity,z0=Infinity,z1=-Infinity,rimSum=0,rimCnt=0,yMax=-Infinity
  for(const row of rawRings)for(const v of row){
    x0=Math.min(x0,v[0]);x1=Math.max(x1,v[0]);z0=Math.min(z0,v[2]);z1=Math.max(z1,v[2])
  }
  const rim=rawRings[rawRings.length-1]
  for(const v of rim){rimSum+=v[1];rimCnt++}
  const rimAvg=rimSum/rimCnt
  for(const row of rawRings)for(const v of row)yMax=Math.max(yMax,v[1])
  const sx=1/(x1-x0),sz=1/(z1-z0),sy=1/(yMax-rimAvg||1),mx=(x0+x1)*.5,mz=(z0+z1)*.5
  const rings=sList.map((s,k)=>{
    const row=[]
    for(let j=0;j<=N;j++){
      const a=j/N*Math.PI*2,v=rawRings[k][j],n=rawN(s,a)
      row.push([(v[0]-mx)*sx,(v[1]-rimAvg)*sy,(v[2]-mz)*sz,...conifer24Unit([n[0]/sx,n[1]/sy,n[2]/sz])])
    }
    return row
  })
  const quads=[]
  for(let k=0;k<rings.length-1;k++)for(let j=0;j<N;j++)quads.push([rings[k][j],rings[k+1][j],rings[k+1][j+1],rings[k][j+1]])
  const spec={rings,quads}
  cache[key]=spec
  return spec
}

// 下粗上细、根部微张的主干。局部 y∈[-.5,.5]，底部最大直径=w。
function conifer24TrunkSpec(){
  const cache=conifer24TrunkSpec._cache
  if(cache)return cache
  const S=7,rings=[[-.5,.5],[-.18,.38],[.5,.155]],grid=[]
  let rMax=0
  for(const [y,r] of rings)for(let i=0;i<=S;i++){
    const a=i/S*Math.PI*2,flute=1+.07*Math.sin(3*a+.6)+.04*Math.cos(5*a),rr=r*flute
    const x=Math.sin(a)*rr,z=Math.cos(a)*rr
    rMax=Math.max(rMax,Math.abs(x),Math.abs(z))
    grid.push([x,y,z,a])
  }
  const sc=1/(2*rMax)
  const pos=grid.map(v=>[v[0]*sc,v[1],v[2]*sc])
  const norm=grid.map(v=>conifer24Unit([Math.sin(v[3]),.28,Math.cos(v[3])]))
  const verts=[]
  for(let i=0;i<pos.length;i++)verts.push([...pos[i],...norm[i]])
  const quads=[]
  for(let k=0;k<rings.length-1;k++)for(let i=0;i<S;i++){
    const a=k*(S+1)+i,b=a+1,c=b+S+1,d=a+S+1
    quads.push([verts[a],verts[b],verts[c],verts[d]])
  }
  const spec={verts,quads}
  conifer24TrunkSpec._cache=spec
  return spec
}

function coniferMeshes24(shapes,ranges,quad,finish){
  // 远望时枝间仍看得见内层短针叶。内膛的轮廓和遮光不靠树干或外梢的单片补齐。
  const count=22
  for(const snowLayer of [false,true]){
    shapes[snowLayer?'conifer24Mantle':'conifer24Under']=ranges.length
    const rings=snowLayer?[[.36,.23],[.83,.17],[.74,.31],[.33,.577],[.05,.742]]:
                          [[0,.08],[.58,.075],[1,.0],[.67,.31],[.29,.744],[.01,.999]]
    function at(i,j){
      const a=2*Math.PI*i/count, [r,y]=rings[j]
      const corner=(i%2?-.136:.065)+.076*Math.sin(3*a+.45)+.035*Math.sin(7*a)
      const m=r*(.972+corner)
      const droop=(.067*Math.cos(4*a+.32)+.08*Math.sin(a*3)+.063*Math.cos(11*a))*r
      const rise=y+droop+.051*Math.sin(a*5)*r+(snowLayer?.047*Math.sin(a*2)*r:0)
      const tilt=j<=(snowLayer?0:1)?-.66:(.21+Math.min(y,.61)*.86)
      return [m*Math.sin(a),rise,m*Math.cos(a),Math.sin(a)*.726,tilt,Math.cos(a)*.726]
    }
    for(let i=0;i<count;i++)for(let j=1;j<rings.length;j++)quad(at(i,j-1),at(i+1,j-1),at(i+1,j),at(i,j))
    finish()
  }
  const boughNames={b0:'conifer24Bough0',b1:'conifer24Bough1',b2:'conifer24Bough2',bf:'conifer24BoughFar',s0:'conifer24Sprig0',s1:'conifer24Sprig1'}
  for(const key of Object.keys(boughNames)){
    const spec=conifer24BoughSpec(key),verts=[]
    for(let i=0;i<spec.pts.length;i++)verts.push([...spec.pts[i],...spec.norm[i]])
    shapes[boughNames[key]]=ranges.length
    for(const q of spec.quads)quad(verts[q[0]],verts[q[1]],verts[q[2]],verts[q[3]])
    finish()
  }
  for(let v=0;v<3;v++){
    const name='conifer24Snow'+v,spec=conifer24SnowSpec(v,false)
    shapes[name]=ranges.length
    for(const q of spec.quads)quad(q[0],q[1],q[2],q[3])
    finish()
  }
  {
    const spec=conifer24SnowSpec(0,true)
    shapes.conifer24SnowFar=ranges.length
    for(const q of spec.quads)quad(q[0],q[1],q[2],q[3])
    finish()
  }
  const ts=conifer24TrunkSpec()
  shapes.conifer24Trunk=ranges.length
  for(const q of ts.quads)quad(q[0],q[1],q[2],q[3])
  finish()
}

// 取冷杉枝局部表面点（u 沿枝长 0..1，lat 横向 -1..1），供雪枕精确贴在枝背上。
function conifer24BoughSurfaceLocal(spec,u,lat){
  const M=spec.M,fi=Math.max(0,Math.min(M-1e-4,u*M)),i0=Math.floor(fi),ft=fi-i0
  const c=conifer24Lerp(spec.pts[i0*3+1],spec.pts[(i0+1)*3+1],ft)
  const e=lat<0?conifer24Lerp(spec.pts[i0*3],spec.pts[(i0+1)*3],ft):conifer24Lerp(spec.pts[i0*3+2],spec.pts[(i0+1)*3+2],ft)
  return conifer24Lerp(c,e,Math.min(1,Math.abs(lat)))
}

function ridgeFir24(g,x,z,h,base,near){
  if(!g||typeof g.detail!=='function'||!(h>0)||!Number.isFinite(x+z+h))return
  base=base===undefined||base===null?0:base
  if(!Number.isFinite(base))base=0
  const isNear=near===true,TAU=Math.PI*2
  const seed=(Math.imul(Math.round(x*41),73856093)^Math.imul(Math.round(z*43),19349663)^Math.imul(Math.round(h*53),83492791)^Math.imul(Math.round(base*31),2654435761))>>>0
  const phase=TAU*conifer24Hash(seed+11),phase2=TAU*conifer24Hash(seed+29)
  const wx=-.83,wz=-.56 // 与街坊西北偏西风向一致，迎风侧留雪更多，背风侧露出蓝绿深影
  const frostCol=typeof frost==='string'?frost:'#d6e5fa',snowCol=typeof snow==='string'?snow:'#cadbf1'
  const ramp=['u#1b3b3a','u#1f4442','u#234d48','u#28564f','u#2c5f56','u#31685e','u#367066','u#3c786d','u#448073']
  const boughNames={b0:'conifer24Bough0',b1:'conifer24Bough1',b2:'conifer24Bough2',bf:'conifer24BoughFar',s0:'conifer24Sprig0',s1:'conifer24Sprig1'}

  // 主干（自带，不需要调用点再补盒子主干）
  const trunkBot=base-h*.018,trunkTop=base+h*(.93+.03*conifer24Hash(seed+101))
  const trunkW=h*(isNear?.052:.056)*(.92+.16*conifer24Hash(seed+109))
  g.detail('conifer24Trunk',x,(trunkBot+trunkTop)*.5,z,trunkW,trunkTop-trunkBot,trunkW,'w#4d322d',phase,0)

  for(let j=0;j<8;j++){
    const q=j/7
    const thickness=h*(.253-.075*q)
    const level=base+h*(.141+.098*j+.008*Math.sin(phase2+j*2.17))
    const radius=h*(.221-.169*q)*(.937+.067*Math.sin(phase+2.603*j))
    const yaw=phase+j*1.697
    const shade=j<3?1+Math.floor(conifer24Hash(seed+j)*3):3+Math.floor(conifer24Hash(seed+j)*4)
    g.detail('conifer24Under',x,level,z,radius,thickness,radius*.965,ramp[shade],yaw)
    if(j>=6||conifer24Hash(seed+j*601+1)>.22){
      g.detail('conifer24Mantle',x,level,z,radius,thickness,radius*.965,j%2?frostCol:snowCol,yaw)
    }
  }
  const whorls=isNear?[
    [.150,6,.30,.80],[.216,7,.27,.82],[.272,5,.25,.75],[.356,6,.21,.78],[.422,5,.18,.72],
    [.510,5,.13,.69],[.578,4,.09,.67],[.666,4,.04,.64],[.744,3,.00,.61],[.828,2,-.06,.60]
  ]:[
    [.155,5,.28,.90],[.248,5,.24,.88],[.332,4,.19,.86],[.446,5,.14,.84],[.540,4,.09,.82],[.655,4,.04,.78],[.768,3,-.02,.74]
  ]
  let snowCount=0
  const snowCap=isNear?22:10
  const rCap=h*.302,hMaxY=base+h*1.055

  for(let tier=0;tier<whorls.length;tier++){
    const [ynBase,count,droop,wRatio]=whorls[tier]
    const wYaw0=phase+tier*2.399963+.35*Math.sin(tier*1.7+phase2)
    for(let j=0;j<count;j++){
      const hSkip=conifer24Hash(seed+tier*131+j*17+5)
      if(hSkip<(isNear?.12:.11))continue
      const r1=conifer24Hash(seed+tier*53+j*97+19),r2=conifer24Hash(seed+tier*71+j*37+23)
      const r3=conifer24Hash(seed+tier*29+j*61+31),r4=conifer24Hash(seed+tier*43+j*79+41)
      const yn=ynBase+(r1-.5)*.018*(1.15-ynBase)
      const yaw=wYaw0+j*TAU/count+(r2-.5)*.46*(TAU/count)
      const tilt=droop+(r3-.5)*.12
      const env=.284*Math.pow(Math.max(.05,1-(yn-.13)/.84),.86)
      const asym=1+.11*Math.sin(3*yaw+phase2)+.06*Math.cos(5*yaw-phase)
      const mLen=.80+.36*r4
      const targetSpan=h*env*asym*mLen
      const rRoot=h*.016
      let kind='bf'
      if(isNear){
        const vk=conifer24Hash(seed+tier*91+j*23+7)
        kind=tier<3?(vk<.25?'b0':vk<.58?'b1':'b2'):tier<6?(vk<.36?'b0':vk<.78?'b1':'b2'):(vk<.55?'b0':vk<.86?'b1':'b2')
      }
      const spec=conifer24BoughSpec(kind)
      const ct=Math.cos(tilt),st=Math.sin(tilt)
      let dB=Math.max(h*.022,(targetSpan-rRoot)/Math.max(.6,ct))
      let wB=dB*wRatio*(kind==='b1'?1.07:kind==='b2'?.88:1)
      let hB=dB*(kind==='b2'?.42:kind==='b1'?.33:.37)
      const c0=spec.pts[1]
      let centerAlong=0,instPerp=0,cy=0
      // 两轮精确投影收敛：保证所有枝顶点水平半径不超过 .32*h（实现上限 .302*h），同时根点钉在主干处。
      for(let pass=0;pass<2;pass++){
        centerAlong=rRoot-(c0[1]*hB*st+c0[2]*dB*ct)
        instPerp=-c0[0]*wB
        cy=base+h*yn-(c0[1]*hB*ct-c0[2]*dB*st)
        let maxR=0
        for(const p of spec.pts){
          const along=p[1]*hB*st+p[2]*dB*ct,perp=instPerp+p[0]*wB
          const rr=Math.hypot(centerAlong+along,perp)
          if(rr>maxR)maxR=rr
        }
        if(maxR>rCap){const k=rCap/maxR*.995;dB*=k;wB*=k;hB*=k}
      }
      centerAlong=rRoot-(c0[1]*hB*st+c0[2]*dB*ct)
      instPerp=-c0[0]*wB
      cy=base+h*yn-(c0[1]*hB*ct-c0[2]*dB*st)
      const syaw=Math.sin(yaw),cyaw=Math.cos(yaw)
      const px=x+syaw*centerAlong+cyaw*instPerp,pz=z+cyaw*centerAlong-syaw*instPerp

      // 蓝绿冷杉色：下部与内层偏深影，上部略亮；同轮色阶接近，避免碎彩点。
      const toneBase=yn<.3?1:yn<.58?3:5
      const tone=Math.max(0,Math.min(ramp.length-1,toneBase+Math.floor(r1*3)-1))
      g.detail(boughNames[kind],px,cy,pz,wB,hB,dB,ramp[tone],yaw,tilt)

      // 雪枕：沿枝背精确取点，面积只占枝宽一部分，露出蓝绿针叶镶边与翘起的枝梢。
      const windDot=wx*syaw+wz*cyaw
      const snowProb=Math.max(.16,Math.min(.85,.48+.23*windDot+.1*yn))
      const sGate=conifer24Hash(seed+tier*113+j*59+61)
      if(sGate<snowProb&&snowCount<snowCap){
        snowCount++
        const sh1=conifer24Hash(seed+tier*67+j*43+73),sh2=conifer24Hash(seed+tier*83+j*31+89)
        const sh3=conifer24Hash(seed+tier*37+j*53+97),sh4=conifer24Hash(seed+tier*19+j*71+103)
        const uS=.48+.2*sh1,lat=(sh2-.5)*.36
        const lp=conifer24BoughSurfaceLocal(spec,uS,lat)
        const pAlong=lp[1]*hB*st+lp[2]*dB*ct,pPerp=lp[0]*wB
        const sx0=px+syaw*pAlong+cyaw*pPerp,sz0=pz+cyaw*pAlong-syaw*pPerp
        const sYaw=yaw+(sh4-.5)*.44,sTilt=tilt*.3
        const sw=wB*(.58+.18*sh3),sd=dB*(.34+.16*sh4)
        // 雪枕外缘对齐到枝背两侧较低坡面并微嵌，雪冠再抬升盖住中脊：不悬空、不露脊。
        const latSpan=Math.max(.12,sw*.42/Math.max(.02,wB*.5))
        const yAtLat=lf=>{
          const q=conifer24BoughSurfaceLocal(spec,uS,Math.max(-1,Math.min(1,lf)))
          return cy+q[1]*hB*ct-q[2]*dB*st
        }
        const edgeY=Math.min(yAtLat(lat-latSpan),yAtLat(lat+latSpan),yAtLat(lat*.6))
        const sy0=Math.min(yAtLat(lat),edgeY+h*.004)-h*.003
        let sH=h*(isNear?.042:.052)*(.85+.3*sh2)
        const needH=(yAtLat(lat)-sy0+h*.012)/.88
        if(sH<needH)sH=needH
        const sName=isNear?'conifer24Snow'+Math.min(2,Math.floor(sh3*3)):'conifer24SnowFar'
        g.detail(sName,sx0,sy0,sz0,sw,sH,sd,sh4<.72?frostCol:snowCol,sYaw,sTilt)
      }
    }
  }

  // 顶部收梢：数枚上仰小枝加一根自然倾斜的中央顶梢，绿梢探出，不做白圆锥尖。
  const topSprigs=isNear?[
    [.868,2,-.62,.064,.048,'s0'],[.900,2,-.80,.052,.040,'s1']
  ]:[
    [.842,2,-.60,.060,.048,'s0']
  ]
  let sIndex=0
  for(const [yn0,cnt,tilt0,len,wd,kind] of topSprigs){
    for(let k=0;k<cnt;k++){
      const rA=conifer24Hash(seed+401+sIndex*13),rB=conifer24Hash(seed+409+sIndex*17)
      sIndex++
      const yaw=phase*1.7+yn0*31+k*TAU/cnt+(rA-.5)*.5
      const spec=conifer24BoughSpec(kind)
      const dB=h*len*(.88+.24*rB),wB=h*wd,hB=dB*.32
      const tilt=tilt0+(rA-.5)*.12,ct=Math.cos(tilt),st=Math.sin(tilt)
      const c0=spec.pts[1]
      const ca=Math.max(0,h*.01-(c0[1]*hB*st+c0[2]*dB*ct))
      const cy=base+h*yn0-(c0[1]*hB*ct-c0[2]*dB*st)
      const syaw=Math.sin(yaw),cyaw=Math.cos(yaw)
      const px=x+syaw*ca,pz=z+cyaw*ca
      g.detail(boughNames[kind],px,cy,pz,wB,hB,dB,ramp[6+Math.floor(rB*3)],yaw,tilt)
      if(snowCount<snowCap&&rB>.3){
        snowCount++
        const lp=conifer24BoughSurfaceLocal(spec,.52,0)
        const sx0=px+syaw*(lp[1]*hB*st+lp[2]*dB*ct),sz0=pz+cyaw*(lp[1]*hB*st+lp[2]*dB*ct)
        const sy0=cy+lp[1]*hB*ct-lp[2]*dB*st-h*.008,sTilt=tilt*.15
        const sName=isNear?'conifer24Snow'+(sIndex%3):'conifer24SnowFar'
        g.detail(sName,sx0,sy0,sz0,wB*1.05,h*(isNear?.032:.044),dB*.55,frostCol,yaw,sTilt)
      }
    }
  }
  // 中央顶梢：局部 +Z 近竖直（tilt≈-π/2 略偏），微调长度确保最高点不超过 base+1.055*h。
  {
    const kind='s0',spec=conifer24BoughSpec(kind)
    const yaw=phase+.9,tilt=-Math.PI*.5+.12+(conifer24Hash(seed+509)-.5)*.1
    const ct=Math.cos(tilt),st=Math.sin(tilt),c0=spec.pts[1]
    const rRoot=h*.004,wB=h*.04,hB=h*.042
    let dB=h*.125
    let cy=0
    for(let pass=0;pass<2;pass++){
      cy=base+h*.915-(c0[1]*hB*ct-c0[2]*dB*st)
      let topY=0
      for(const p of spec.pts)topY=Math.max(topY,cy+p[1]*hB*ct-p[2]*dB*st)
      if(topY>hMaxY)dB*=(hMaxY-(base+h*.915))/(topY-(base+h*.915))*.995
    }
    cy=base+h*.915-(c0[1]*hB*ct-c0[2]*dB*st)
    const ca=Math.max(0,rRoot-(c0[1]*hB*st+c0[2]*dB*ct))
    const px=x+Math.sin(yaw)*ca,pz=z+Math.cos(yaw)*ca
    g.detail('conifer24Sprig0',px,cy,pz,wB,hB,dB,'u#2c5f56',yaw,tilt)
  }
}
