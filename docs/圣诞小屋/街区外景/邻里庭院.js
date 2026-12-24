// 主宅与邻居沿用同一套住宅外观。只在绘制外景时筛去旧路带和原址店铺。
// 河道曲线：两处桥位顺直、半宽 7.8 m，向外蜿蜒并收窄；与 town.gdshader 的 riverCurveW 保持一致。
function riverCurve06(z){
  const u1=(z-26.8)/11.5,u2=(z+4)/10,free=1-Math.max(Math.exp(-u1*u1),Math.exp(-u2*u2))
  const cx=83.2+free*(4.4*Math.sin(z*.049+.6)+2.2*Math.sin(z*.108-1.1)+1.2*Math.sin(z*.019))
  const st=v=>{const t=Math.min(1,Math.max(0,v));return t*t*(3-2*t)}
  let hw=7.8
  if(z<-4)hw=7.8-4.6*st((-4-z)/112)+free*.4*Math.sin(z*.11)
  else if(z>26.8)hw=7.8-3.8*st((z-26.8)/108)+free*.4*Math.sin(z*.11+2)
  return [cx,hw]
}
function inRiver06(x,z,margin){
  const [cx,hw]=riverCurve06(z)
  return Math.abs(x-cx)<hw+(margin||0)
}
// 铁路山体、引桥轨道与北侧公路的树木/杂物避让范围。
function railSiteBlocked06(x,z,pad){
  const r=pad||0
  if(x+r>33.2&&x-r<65.4&&z+r>-14.8&&z-r<-1.4)return true
  if(x+r>103.2&&x-r<137.8&&z+r>-14.8&&z-r<5.4)return true
  if(x+r>33.2&&x-r<137.8&&z+r>-7.2&&z-r<-.8)return true
  if(x+r>106.6&&x-r<115.4&&z+r>-17&&z-r<15)return true
  return false
}
// 带明确积雪的坡地圆锥杉（可指定地面高度 base，用于山体与远山林，控制单棵面数）。
function hillFir06(g,x,z,h,base){
  // 两侧步道在山脚转弯，按树冠投影检查，不能只避让树干。
  const r=h*.32
  if(x+r>48.8&&x-r<53.25&&z+r> -13.3&&z-r<21.3)return
  if(x>40&&x<60&&z>-31&&z<14&&base<1){
    if(x<52&&z> -26||x<55&&z> -15)return
    if(typeof placeAsset==='function')return placeAsset(g,'cedar',x,0,z,{h:h*.75,distant:true})
  }
  const y0=base===undefined?-.14:base,b=g.box,c=g.cone
  if(typeof ridgeFir24==='function')return ridgeFir24(g,x,z,h,y0,false)
  b(x,y0+h*.36,z,.2,h*.72,.2,'w#5b3d2d')
  for(let j=0;j<4;j++){
    const r=h*(.32-.058*j),y=y0+h*(.34+j*.155)
    c(x,y,z,r,h*.42,'#245648')
    c(x,y+h*.05,z,r*.86,h*.37,j%2?frost:'#d8e6f8')
  }
  c(x,y0+h*.98,z,h*.05,h*.12,frost)
}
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
  shifted.detail=(key,x,y,z,...args)=>{
    if((x<=0||x>=12)&&z>=26.46)g.detail(key,x,y,z+6,...args)
  }
  buildNeighbors(shifted,'S')
  for(const [x,z] of [[-28,-18],[-22,-19],[43,-16],[51,-18],[-24,-23],[2,36],[10,36],[2,41],[10,41],[2,47],[10,47],[1.12,60.77],[10.88,60.77],[41,56],[56,57],[-44,60],[-30,60]]){
    if(typeof north09==="function"&&z<0&&x<50)continue
    if(railSiteBlocked06(x,z,1.8))continue
    smallFir(g,x,z,3.87+.66*Math.sin(x*z))
  }
  for(let i=0;i<7;i++){
    const x=56.6,z=-8+4.38*i
    if(railSiteBlocked06(x,z,1.8))continue
    smallFir(g,x,z,4.6+.52*Math.cos(i))
  }
  // 六户住宅外角补街灯（A/B、C/D 相邻内缝共用一盏）。灯杆全部落在 walk.gd 既有 at_edge 院内阻挡带内。
  if(typeof streetLamp==='function'){
    const lampPts=[
      [-16.05,-39.32,-1],[10,-39.35,-1],[35.88,-39.35,-1],
      [-28.95,21.32,1],[48.95,21.32,1],
      [-25.95,32.32,-1],[-0.05,32.32,-1],[12.18,32.28,-1],[37.95,32.32,-1],
      [-16.05,-9.3,-1],[35.95,-9.3,-1]
    ]
    for(const [x,z,side] of lampPts)streetLamp(g,x,z,side,3.56)
  }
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

  if(typeof ridgeFir24==='function')return ridgeFir24(g,x,z,h,base,base<.9&&h<8)
  g.box(x,base+h*.38,z,.21,h*.76,.21,timber)
  for(let j=0;j<5;j++){
    const r=h*(.307-.046*j),y=base+h*(.323+j*.138)
    g.cone(x,y,z,r,h*.391,'#255546')
    g.cone(x,y+h*.053,z,r*.916,h*.344,frost)
  }
}
function outskirts06(g){
  const {box:b,cone:c}=g
  const fir=(x,z,h)=>{if(!inRiver06(x,z,3.6)&&!railSiteBlocked06(x,z,1.8))smallFir(g,x,z,h)}
  snowBoundary06(g)
  function row(x,z,phase){
    if(inRiver06(x,z,9.5)||inRiver06(x,z-5,8.5)||inRiver06(x,z+5,8.5)||railSiteBlocked06(x,z,7))return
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
      if(r>0&&x<70){if(typeof north09!=="function"||x< -25)row(x,-68-r*12-(typeof arcade07=='function'&&x>-74&&x<-25?18:0),0);row(x,88+r*12,0)}
      if(typeof arcade07!='function'||x-6< -68||(x-6> -29&&typeof north09!=="function"))fir(x-6,-51-r*14,5+Math.cos(i)*1.6)
      if(Math.abs(x-11)>13)fir(x-5,67+r*12,4.71)
    }
    for(let j=-3;j<5;j++){
      const z=26.8+j*15.45
      if(!j)continue
      if(r>0&&Math.abs(j)>1)row(-110-r*13,z,Math.PI*.5)
      if(r===2&&Math.abs(j)>1)row(129,z,Math.PI*.5)
      fir(-70-r*12,z+7.5,6.83)
      if(j!==-2&&j!==-1&&r===0)fir(63+r*12,z-5.9,5.29)
    }
  }
  // 北侧远山群留出一道河谷峡口，山脚一直落到水面以下，峡谷里河水蜿蜒远去。
  const gorgeX=riverCurve06(-115)[0]
  for(let i=0;i<60;i++){
    let x=-128+i*4.3
    const h=17+Math.sin(i*1.3)*7+Math.cos(i*.25)*9
    if(typeof north09==="function"&&x> -68&&x< -7)continue
    if(x>gorgeX-23&&x<gorgeX+23)x+=x<gorgeX?-22:22
    const dy=h*.06-4.5
    c(x,h*.44+dy,-115,27,h,'#43587b')
    c(x,h*.741+dy,-115,11,h*.41,'#b1c3db')
  }
  riverBridge06(g)
  mountainTunnel06(g)
  riverValley06(g)
  railwayLine06(g)
  railTunnelHills06(g)
}
// 岸灯位置（与 town.gdshader 的 bankLampPosW 完全一致）。返回灯罩中心 [lx,z,ly]。
function bankLampPos06(z,side,k){
  if(Math.abs(z-26.8)<8||Math.abs(z+4)<6.5)return null
  if(k===5||k===10||(side<0&&(k===3||k===6||k===11)))return null
  const [cx,hw]=riverCurve06(z)
  const lx=cx+side*(hw+2.85)-side*.42
  return [lx,z,2.283]
}
// 沿河屋舍常量：前 5 户西岸，后 5 户东岸；z 顺序与 shader 中 riverHouseZ 一致。
const RIVER_HOUSES06=[
  [-64,-1,'#d9c7ad','#2f3a54'],[-32,-1,'#c9d2dc','#35415c'],[-21.5,-1,'#e3d2b8','#303b54'],[46,-1,'#cfd8d3','#36445e'],[58,-1,'#dcc4b4','#2f3b52'],
  [-61,1,'#e0d3bc','#333f58'],[-34,1,'#cdd6e2','#2d3850'],[-23,1,'#e6cdb2','#37425c'],[44,1,'#d5d9dc','#2e3a52'],[56,1,'#dfc7b6','#313d56']
]
function riverHouse06(g,z,side,wallCol,roofCol){
  const [cx,hw]=riverCurve06(z),facadeX=cx+side*(hw+3.8),hx=facadeX+side*2.6
  const yaw=side>0?-Math.PI/2:Math.PI/2,f=frame(g,hx,z,yaw),w=6.2,d=5.2,eave=3.6,gh=1.9
  const {box:fb}=f
  // 房基与墙体
  fb(0,.1,0,w+.32,.5,d+.32,'#7a8599')
  fb(0,1.95,0,w,3.3,d,wallCol)
  fb(0,.42,0,w+.12,.12,d+.12,'w#5c4036')
  fb(0,eave-.06,0,w+.16,.14,d+.16,'w#5c4036')
  for(const u of [-w/2+.08,w/2-.08])for(const v of [-d/2+.08,d/2-.08])fb(u,1.95,v,.16,3.3,.16,'w#5c4036')
  // 人字山墙与雪顶双坡瓦
  f.gable(0,eave+gh/2,0,w,gh,d,wallCol)
  const ar=Math.atan(gh/(d/2)),Lz=d/2+.42,len=Lz/Math.cos(ar)
  for(const s of [-1,1]){
    const zc=s*Lz/2,yc=eave+gh-Lz/2*Math.tan(ar)
    fb(0,yc,zc,w+.85,.2,len,roofCol,0,s*ar)
    fb(0,yc+.13,zc,w+.88,.08,len-.06,'#e7f1fd',0,s*ar)
    fb(0,eave-.1,zc+s*Lz*.46,w+.88,.06,.2,'#f3f8ff',0,s*ar)
  }
  fb(0,eave+gh+.12,0,w+.95,.18,.34,'#46536e')
  fb(0,eave+gh+.25,0,w+.98,.08,.38,'#e7f1fd')
  // 临河立面三扇暖窗（位置与 shader 倒影公式一致：u=-1.75,0,1.75，y=1.62）与阁楼小窗（y=3.95）。
  const win=(u,y,ww,hh)=>{
    fb(u,y,d/2+.04,ww,hh,.07,'+ffc678')
    fb(u,y+hh/2+.05,d/2+.08,ww+.2,.1,.16,'w#4c3632')
    fb(u,y-hh/2-.05,d/2+.09,ww+.22,.1,.2,'w#4c3632')
    for(const q of [-1,1])fb(u+q*(ww/2+.05),y,d/2+.08,.1,hh+.1,.16,'w#4c3632')
    fb(u,y,d/2+.085,.05,hh,.08,'w#4c3632')
    fb(u,y+.08,d/2+.085,ww,.05,.08,'w#4c3632')
    fb(u,y-hh/2-.13,d/2+.14,ww+.3,.06,.24,'#e7f1fd')
  }
  for(const u of [-1.75,0,1.75])win(u,1.62,1.02,1.18)
  win(0,3.95,.84,.66)
  // 侧门与门廊踏步（在背河侧墙，不占临河窗面）
  fb(w/2+.04,1.3,0,.08,2.0,1.05,'w#4f3632')
  fb(w/2+.08,1.45,.3,.04,.4,.32,'+ffd79a')
  fb(w/2+.38,.2,0,.6,.32,1.4,'#8e9aae')
  // 临河木平台与门廊灯
  fb(0,.24,d/2+.48,w-.3,.14,.95,'w#7b5238')
  for(const u of [-w/2+.45,w/2-.45]){
    fb(u,1.45,d/2+.82,.11,2.3,.11,'w#6b4a3e')
    fb(u,.82,d/2+.48,.09,.08,.85,'w#6b4a3e')
    fb(u,.87,d/2+.48,.1,.04,.86,'#e7f1fd')
  }
  fb(0,2.66,d/2+.5,w-.1,.12,1.24,roofCol,0,.16)
  fb(0,2.75,d/2+.5,w-.06,.07,1.26,'#e7f1fd',0,.16)
  lantern06(f,0,2.14,d/2+.56,.58,false)
  lampSites.push([hx-side*(d/2+.56),z,2.4])
  // 烟囱与屋侧柴堆、雪松点缀
  fb(-w*.28,eave+gh*.72,-.6,.5,1.3,.52,'#77514a')
  fb(-w*.28,eave+gh*.72+.68,-.6,.64,.1,.66,'#3b4356')
  fb(-w*.28,eave+gh*.72+.78,-.6,.66,.06,.68,'#e7f1fd')
  for(let j=0;j<6;j++)f.detail('tin',-w/2-.28,.16+(j%3)*.15,-1.1+Math.floor(j/3)*.2,.14,.72,.14,'w#6d4430',Math.PI/2,Math.PI/2)
  const fx=hx-side*(-d/2-1.2),fz=z+side*(w/2+1.1)
  if(!railSiteBlocked06(fx,fz,1.5))hillFir06(g,fx,fz,4.2,-.14)
}

function riverValley06(g){
  const {box:b,ball:o,soft:s,cone:c,detail:d}=g
  const rngFrom=seed=>{let st=seed>>>0;return()=>{st=(Math.imul(st,1664525)+1013904223)>>>0;return st/4294967296}}
  const waterY=-2.81
  // 河床与水面：按 z 互不重叠切条（零重叠故无深度闪面），从 -136 一直延伸到 +150。
  for(let z=-138;z<150;z+=2){
    const z2=Math.min(150,z+2),zs=[z,z+(z2-z)*.33,z+(z2-z)*.67,z2]
    let bl=Infinity,br=-Infinity,wl=Infinity,wr=-Infinity
    for(const zz of zs){
      const [cx,hw]=riverCurve06(zz)
      bl=Math.min(bl,cx-hw-.35);br=Math.max(br,cx+hw+.35)
      if(z>=-136){wl=Math.min(wl,cx-hw-.16);wr=Math.max(wr,cx+hw+.16)}
    }
    b((bl+br)/2,-3.52,(z+z2)/2,br-bl,.6,z2-z,'#3a4b5c')
    if(z>=-136)b((wl+wr)/2,-3.02,(z+z2)/2,wr-wl,.42,z2-z,'g#3d6996')
  }
  // 雪岸斜坡：精确顶面对齐水缘到地面槽口边线，坡顶微塞进平地板块下，不露缝也不盖水。
  function bankSlope(x1,y1,x2,y2,z,lenZ,thick,col){
    const dx=x2-x1,dy=y2-y1,L=Math.hypot(dx,dy),t=Math.atan2(-dy,dx)
    const sy=dx>=0?1:-1,ux=-sy*dy/L,uy=sy*dx/L // 朝上的坡面法线
    const mx=(x1+x2)/2,my=(y1+y2)/2
    b(mx-ux*thick*.5,my-uy*thick*.5,z,lenZ,thick,L,col,Math.PI/2,t)
  }
  let bankIndex=0
  for(let z=-135.5;z<=149;z+=2.2,bankIndex++){
    for(const side of [-1,1]){
      const [cx,hw]=riverCurve06(z)
      const col=bankIndex%3===0?'#dde9fb':bankIndex%3===1?frost:'#d4e3f7'
      bankSlope(cx+side*(hw-.16),-2.8,cx+side*(hw+2.46),-.142,z,2.36,.55,col)
      // 水缘软雪唇与坡脚外雪埂，遮住切条外缘、形成自然积雪岸
      const lx=cx+side*(hw-.05)
      o(lx,-2.72,z,1.05,.42,2.3,bankIndex%2?frost:'#e4efff')
      const bermX=cx+side*(hw+2.72)
      o(bermX,-.04,z,1.25,.34,2.45,bankIndex%2?'#e6f0fe':frost)
    }
  }
  // 滩石浅滩与岸边卵石
  const stoneCols=['#5f697c','#768195','#8b95a7','#6b778a']
  for(let j=0;j<360;j++){
    const r1=Math.abs(Math.sin(j*12.9898+4.1)*43758.5453)%1,r2=Math.abs(Math.sin(j*7.233+1.7)*24634.6345)%1,r3=Math.abs(Math.sin(j*3.71+9.2)*12345.6789)%1
    const z=-130+j/359*276,side=j%2?1:-1
    const [cx,hw]=riverCurve06(z)
    if(Math.abs(z-26.8)<6.2||Math.abs(z+4)<5.2)continue
    const x=cx+side*(hw+.15+r1*.95),y=-2.68+r2*.42,w=.32+r3*.5,h=.2+r1*.24,d=.3+r2*.45
    o(x,y,z,w,h,d,stoneCols[j%4],r3*3)
    if(j%2===0)o(x,y+h*.42,z,w*.76,.09,d*.74,frost,r3*3)
  }
  for(let j=0;j<26;j++){
    const z=-118+j*10.1+Math.sin(j*3.3)*2.2
    if(Math.abs(z-26.8)<9||Math.abs(z+4)<7)continue
    const [cx,hw]=riverCurve06(z),side=j%2?1:-1
    o(cx+side*(hw-.5),-2.78,z,1.15,.12,2.6,'#7e8a97',side*.18)
    for(let k=0;k<4;k++)o(cx+side*(hw-.55+(k-1.5)*.22),-2.71,z+(k-1.5)*.5,.28,.13,.3,stoneCols[(j+k)%4],k)
  }
  // 冬芦草丛（芦秆 + 芦花穗 + 基部暗绿叶）
  for(let j=0;j<52;j++){
    const z=-120+j*5.05+Math.sin(j*2.17)*1.6
    if(Math.abs(z-26.8)<8||Math.abs(z+4)<6.5)continue
    const [cx,hw]=riverCurve06(z),side=j%3===0?-1:1
    const bx=cx+side*(hw+.05+((j*37)%10)*.04),bz=z
    for(let k=0;k<7;k++){
      const a=k*2.4+j,ox=Math.sin(a)*.28,oz=Math.cos(a)*.28
      const x0=bx+ox,z0=bz+oz,leanX=Math.sin(a+j)*.18,leanZ=Math.cos(a+j)*.18
      const topY=waterY+1.15+((k*13+j*7)%10)*.085
      stem(g,x0,waterY-.06,z0,x0+leanX,topY,z0+leanZ,.02,k%2?'#a68d60':'#8f7a52')
      o(x0+leanX*1.06,topY+.09,z0+leanZ*1.06,.068,.24,.068,k%2?'#e2cfa8':'#d6be92')
      if(k%2===0)stem(g,x0,waterY+.05,z0,x0+leanX*1.8+side*.12,waterY+.65,z0+leanZ*1.8,.026,'#6e7853')
    }
  }
  // 岸灯：沿两岸规律布置，写入 lampSites 给岸雪暖光，并在 shader 里做倒影。
  for(let k=0;k<16;k++){
    const z=-114+k*16
    for(const side of [-1,1]){
      const pos=bankLampPos06(z,side,k)
      if(!pos)continue
      const [lx,lz,ly]=pos,px=lx+side*.42,y0=-.137
      b(px,y0+.12,lz,.28,.24,.28,iron)
      d('tin',px,y0+1.5,lz,.1,3,.1,iron)
      b(px-side*.21,y0+2.95,lz,.52,.07,.08,iron)
      b(lx,y0+2.83,lz,.022,.16,.022,iron)
      c(lx,y0+2.7,lz,.23,.14,iron)
      c(lx,y0+2.76,lz,.2,.11,frost)
      s(lx,ly,lz,.26,.34,.26,'+ffd48a')
      b(lx,y0+2.23,lz,.29,.05,.29,iron)
      if(Math.abs(lx)<93&&Math.abs(lz)<93)lampSites.push([lx,lz,2.65])
    }
  }
  // 沿河屋舍（临河窗亮灯，窗与门廊灯在河面形成倒影）
  for(const [z,side,wall,roof] of RIVER_HOUSES06)riverHouse06(g,z,side,wall,roof)

  // 远山林与两侧坡地林带：多层圆锥杉随河道延伸到远景深处。
  let fseed=9207
  const rnd=()=>{fseed=(Math.imul(fseed,1664525)+1013904223)>>>0;return fseed/4294967296}
  const nearHouse=(x,z,r)=>{
    for(const [hz,hs] of RIVER_HOUSES06){
      if(Math.abs(z-hz)<4.0+r)continue
      const [cx,hw]=riverCurve06(hz),fx=cx+hs*(hw+3.8),x0=Math.min(fx,fx+hs*5.2)-r,x1=Math.max(fx,fx+hs*5.2)+r
      if(x>x0&&x<x1)return true
    }
    for(let k=0;k<16;k++){
      for(const s of [-1,1]){
        const p=bankLampPos06(-114+k*16,s,k)
        if(p&&Math.hypot(p[0]-x,p[1]-z)<r+.8)return true
      }
    }
    return false
  }
  for(let j=0;j<560;j++){
    const z=-126+rnd()*272
    if(Math.abs(z-26.8)<11)continue
    const [cx,hw]=riverCurve06(z),side=j%2?1:-1
    // 远段更密，近城段只在岸外林带
    const density=(z<-52||z>72)?.96:.5
    if(rnd()>density)continue
    const x=cx+side*(hw+5.2+rnd()*24)
    if(inRiver06(x,z,3.2)||railSiteBlocked06(x,z,2.4))continue
    // 避开道路弯道、西边界墙和北岸店铺/步道
    if(x>95&&x<118&&z>-22&&z<30)continue
    if(x<59.8&&x>57.6&&z>-45&&z<65)continue
    if(z>-79&&z<-40&&x<62)continue
    if(nearHouse(x,z,2.4))continue
    const h=4.6+rnd()*4.8
    hillFir06(g,x,z,h,-.18)
  }
  // 两岸缓坡雪丘与坡上树林（精确按椭球面高度落树，不悬空）
  const mounds=[]
  for(let i=0;i<16;i++){
    const z=-118+i*17.2
    if(Math.abs(z-26.8)<18||Math.abs(z+4)<15)continue
    const [cx,hw]=riverCurve06(z),side=i%2?1:-1
    const bx=cx+side*(hw+13+rnd()*4),by=.2,bz=z,rx=7.5,ry=3.8+ rnd()*2.2,rz=8.5
    if(inRiver06(bx,bz,9)||railSiteBlocked06(bx,bz,7)||nearHouse(bx,bz,9))continue
    o(bx,by,bz,rx*2,ry*2,rz*2,'#c9d9f2')
    o(bx,by+.35,bz,rx*1.86,ry*1.85,rz*1.88,'#e1ecfc')
    mounds.push([bx,by,bz,rx,ry*.96,rz])
  }
  for(const [bx,by,bz,rx,ry,rz] of mounds){
    for(let k=0;k<14;k++){
      const a=k*2.399+k*.1,r=.25+.55*((k*.618)%1)
      const x=bx+Math.sin(a)*rx*r,z=bz+Math.cos(a)*rz*r
      const q=1-(x-bx)*(x-bx)/(rx*rx)-(z-bz)*(z-bz)/(rz*rz)
      if(q<.08||inRiver06(x,z,4)||railSiteBlocked06(x,z,2))continue
      const surf=by+ry*Math.sqrt(q)
      hillFir06(g,x,z,4.8+(k%4)*.7,surf-.25)
    }
  }
  // 南北两处远景收口：远山雪岭夹出峡口，雾色在水面 shader 中渐隐，不见硬切边。
  const northRidgeZ=-136,southRidgeZ=147
  for(const [rz,sign] of [[northRidgeZ,-1],[southRidgeZ,1]]){
    const [rcx]=riverCurve06(rz)
    for(const side of [-1,1]){
      const mx=rcx+side*15,mz=rz+sign*3
      o(mx,5.5,mz,24,22,18,'#5b7196')
      o(mx,8.5,mz+sign*1.5,22,18,17,'#b7c8e2')
    }
  }
}

// 铁路 z=-4：真实道砟、枕木与双钢轨从左侧山体纵贯到右侧山体，轨头顶面恒为 y=2.60。
function railwayLine06(g){
  const {box:b,detail:d}=g,zc=-4,X0=55.3,X1=134
  // 连续道床基础（顶面 y=2.41）：左洞地板、左引道堤、钢梁桥、右引道堤、右洞地板。
  const spans=[
    [55.3,71,'#565d6c',-.2],[71,72.5,'#626776',-4.5],[72.5,93.5,'#3d495c',2.06],
    [93.5,105,'#626776',-4.5],[105,106.8,'#565d6c',-.2],[106.8,115.2,'#232b38',2.06],[115.2,134,'#565d6c',-.2]
  ]
  for(const [xa,xb,col,yb] of spans)b((xa+xb)/2,(yb+2.41)/2,zc,xb-xa,2.41-yb,3.46,col)
  // 右山下的公路地洞：侧墙、顶盖（底面恒在 y=2.06）与北端封墙，围出封闭暗腔收纳背景车流行人。
  for(const x of [106.55,115.45])b(x,.93,-3.1,.5,2.26,14,'#2a3342')
  b(111,.93,-10.35,14.4,2.26,.5,'#10151e')
  b(111,2.235,-7.915,14.4,.35,4.37,'#161d29')
  b(111,2.235,1.065,14.4,.35,6.67,'#161d29')
  // 洞内沥青路面（z -10.1..5.5，与洞外路面在 z=5.5 首尾相接）及车道白线
  b(111,-.047,-2.3,8.4,.094,15.6,'d#435064')
  for(const x of [108.1,113.9])b(x,.004,-2.3,.09,.006,14.8,'#cfd6df')
  // 引桥石砌桥台与水中桥墩（落到 y=-4.5 河床以下，不浮在水面）
  for(const [xa,xb] of [[72.5,75.3],[90.7,93.5]])b((xa+xb)/2,(-4.5+2.06)/2,zc,xb-xa,2.06+4.5,3.46,'#676b7c')
  for(const x of [78.6,87.4]){
    for(const z of [-4.85,-3.15])b(x,-1.35,z,.72,6.3,.72,'#6d6d7c')
    b(x,1.93,zc,.92,.26,3.1,'#7b7b8a')
    for(const z of [-5.56,-2.44])b(x,3.06,z,.12,.12,.12,'+ffcb6d')
  }
  // 钢梁桥两侧矮板梁护栏与竖向加劲肋（内侧距车体外沿 ≥ 0.43 m），外侧手扶杆与小灯
  for(const z of [-5.52,-2.48]){
    b(83,2.675,z,21,1.35,.16,'#34445a')
    b(83,3.4,z,21.04,.1,.2,'#53657d')
    b(83,3.48,z,20.9,.035,.08,'m#9aa6b4')
    for(let i=0;i<15;i++){
      const x=72.85+i*1.45
      b(x,2.68,z+(z<-4?-.11:.11),.11,1.22,.06,'#42546d')
    }
    for(let i=0;i<9;i++)b(74.4+i*2.15,3.18,z+(z<-4?-.12:.12),.09,.09,.06,'+ffcb6d')
  }
  // 道砟层（互不重叠连续段，顶面 y=2.45）
  for(let x=X0;x<X1-1e-6;x+=4){
    const xe=Math.min(X1,x+4)
    b((x+xe)/2,2.43,zc,xe-x,.04,2.35,'#6b6e78')
  }
  // 木枕（间距 0.55 m）
  for(let x=X0+.25;x<=133.76;x+=.55)b(x,2.485,zc,.2,.07,1.86,'w#5a3b2c')
  // 双钢轨：轨底与轨头分段首尾相接（零重叠零缝隙），轨头顶面恒在 y=2.60
  for(const z of [-4.53,-3.47]){
    for(let x=X0;x<X1-1e-6;x+=2){
      const xe=Math.min(X1,x+2),w=xe-x,mx=(x+xe)/2
      b(mx,2.53,z,w,.02,.12,'#5f6875')
      b(mx,2.57,z,w,.06,.065,'m#9aa6b4')
    }
  }
  // 接触网立柱、横臂与接触导线（导线底 y=5.4275 高于受电弓顶 5.355）
  for(const x of [71.6,75.6,82.4,89.2,94.4,100.4]){
    b(x,3.75,-5.92,.12,3.2,.12,'#3b4759')
    b(x,5.66,-4.95,.1,.08,2.05,'#3b4759')
    b(x,5.55,-4,.025,.22,.025,'#3b4759')
  }
  for(let x=X0;x<X1-1e-6;x+=4){
    const xe=Math.min(X1,x+4)
    b((x+xe)/2,5.44,zc,xe-x,.025,.025,'#5a6472')
  }
  for(const [xa,xb] of [[71.2,72.3],[93.7,104.8]]){
    for(let x=xa;x<=xb;x+=1.6)for(const side of [-1,1])g.soft(x,.06,zc+side*1.98,1.7,.34,1.05,frost)
  }
}

// 烘焙时车头基准为 72。游戏内由 stage.gd 按同一周期平移车组。
function tram06(g,t){
  const H=66+(((t||0)*3.6+6)%56+56)%56,zc=-4
  const car=(cx,L,isHead,isTail)=>{
    g.soft(cx,3.657,zc,L,2,1.933,'#fce1af')
    g.box(cx,2.68,zc,L-.1,.14,1.68,'#2c3544')
    for(const bx of [cx-(L/2-1.05),cx+(L/2-1.05)]){
      g.box(bx,2.79,zc,1.4,.16,1.08,'#283140')
      for(const ax of [bx-.55,bx+.55])for(const wz of [-4.53,-3.47]){
        g.detail('tin',ax,2.79,wz,.38,.1,.38,'#1f2632',0,Math.PI/2)
        g.detail('tin',ax,2.79,wz+(wz<zc?-.055:.055),.16,.025,.16,'#4d5868',0,Math.PI/2)
      }
    }
    for(const j of [-1,1]){
      g.box(cx,3.196,zc+j*.977,L-.06,.243,.059,'#ac3229')
      for(let k=0;k<6;k++){
        const wx=cx+(k-2.5)*(L-1.3)/6
        g.box(wx,3.955,zc+j*.975,.88,.78,.05,'#5b4b42')
        g.box(wx,3.955,zc+j*.978,.8,.7,.058,'+ffe2a2')
      }
      g.box(cx,4.31,zc+j*.975,L-.5,.05,.045,'m#ba9456')
    }
    g.box(cx,4.7,zc,L-.18,.12,1.82,'#33465e')
    g.box(cx,4.79,zc,L-.32,.08,1.7,snow)
    for(const vx of [cx-1.6,cx+1.6])g.box(vx,4.88,zc,.7,.09,.8,'#46556b')
    // 单臂受电弓，滑板顶 y=5.355 低于接触网
    const px=cx+.8
    g.box(px,4.97,zc,.86,.08,.78,'#2b3442')
    rod07(g,px-.36,5.0,zc-.32,px+.12,5.19,zc-.32,.048,'#3b4759')
    rod07(g,px-.36,5.0,zc+.32,px+.12,5.19,zc+.32,.048,'#3b4759')
    rod07(g,px+.12,5.19,zc-.32,px+.46,5.31,zc-.2,.04,'#3b4759')
    rod07(g,px+.12,5.19,zc+.32,px+.46,5.31,zc+.2,.04,'#3b4759')
    g.box(px+.46,5.33,zc,.12,.05,.88,'#2d3746')
    if(isHead){
      // 前端风挡、眉灯、大灯与前保险杠（最前 x=H+3.40）
      g.box(H+3.245,3.96,zc,.055,.66,1.52,'#304868')
      g.box(H+3.28,3.96,zc,.025,.68,.1,'#fce1af')
      g.box(H+3.27,4.36,zc,.04,.12,.86,'+ffe7ad')
      for(const q of [-1,1])g.box(H+3.27,3.34,zc+q*.62,.05,.24,.3,'+ffdc8f')
      g.box(H+3.32,2.86,zc,.16,.28,1.86,'#ac3229')
      g.box(H+3.36,2.79,zc,.08,.12,.28,'#232b38')
    }
    if(isTail){
      // 尾端风挡、尾灯与后保险杠（最后 x=H-10.00）
      const tx=H-9.85
      g.box(tx-.025,3.95,zc,.05,.64,1.48,'#304868')
      for(const q of [-1,1])g.box(tx-.05,3.32,zc+q*.63,.05,.22,.28,'+ff3b2e')
      g.box(H-9.95,2.86,zc,.1,.26,1.86,'#ac3229')
      g.box(H-9.97,2.79,zc,.06,.12,.26,'#232b38')
    }
  }
  car(H,6.5,true,false)
  car(H-6.75,6.2,false,true)
  // 两车之间风挡连接棚
  g.box(H-3.45,3.65,zc,.42,1.78,1.32,'#27303e')
  for(const dx of [-.12,0,.12])g.box(H-3.45+dx,3.65,zc,.04,1.82,1.36,'#1e2632')
}

// 石砌隧道洞口：起拱线 y=5.2、净宽 2.64 m、内拱顶 y=6.52，孔洞真实贯通无封板。
function tunnelPortal06(g,portalX,faceDir){
  const b=g.box,zc=-4,T=.85,xc=portalX-faceDir*T*.5,R_IN=1.32,ySpring=5.2,R_OUT=1.68
  b(xc,3.55,-6.86,T,7.6,3.08,'#6c6a73')   // 北门垛 z∈[-8.4,-5.32]
  b(xc,3.55,-2.44,T,7.6,.48,'#6c6a73')     // 南门垛 z∈[-2.68,-2.2]
  const xArch=xc+faceDir*.04,lenX=T+.08,nArc=16,rMid=(R_IN+R_OUT)/2,thick=R_OUT-R_IN
  for(let j=0;j<nArc;j++){
    const a0=j*Math.PI/nArc,a1=(j+1)*Math.PI/nArc,am=(a0+a1)/2
    const arc=2*rMid*Math.sin(Math.PI/(2*nArc))+.012
    b(xArch,ySpring+rMid*Math.sin(am),zc-rMid*Math.cos(am),lenX,thick,arc,j%2?'#8c867c':'#a39b8e',0,am-Math.PI/2)
  }
  const nCol=12,cw=(5.32-2.68)/nCol
  for(let j=0;j<nCol;j++){
    const za=-5.32+j*cw,zb=za+cw,zm=(za+zb)/2,zFar=Math.abs(za-zc)>Math.abs(zb-zc)?za:zb
    const y0=ySpring+Math.sqrt(Math.max(0,R_OUT*R_OUT-(zFar-zc)*(zFar-zc)))-.01
    b(xc,(y0+7.35)/2,zm,T,7.35-y0,cw,j%2?'#6c6a73':'#75727a')
  }
  b(xc+faceDir*.05,7.45,-5.3,T+.24,.2,6.4,'#585864')
  b(xc+faceDir*.05,7.61,-5.3,T+.28,.13,6.45,'#dce8f8')
  b(portalX+faceDir*.08,6.72,zc,.12,.32,.24,'#c2b8a6')
  // 门垛正面附墙石柱与柱帽（贴在立面上，不向后伸入山体或公路地洞）
  for(const zP of [-6.2,-2.44]){
    b(portalX+faceDir*.06,2.6,zP,.16,5.2,.38,'#7d7a82')
    b(portalX+faceDir*.08,5.24,zP,.22,.08,.46,'#8f8b92')
    b(portalX+faceDir*.08,5.31,zP,.24,.06,.48,'#dce8f8')
  }
  for(const z of [-6.35,-2.45]){
    b(portalX+faceDir*.2,4.98,z,.44,.06,.08,'#27374b')
    b(portalX+faceDir*.34,4.9,z,.025,.12,.025,'#27374b')
    lantern06(g,portalX+faceDir*.34,4.38,z,.6,false)
    const lx=portalX+faceDir*.34
    if(Math.abs(lx)<93)lampSites.push([lx,z,3.1])
  }
}

function railTunnelHills06(g){
  const b=g.box,o=g.ball,TPORT=.85,zc=-4,R_IN=1.32,ySpring=5.2

  // 洞身衬砌：两侧直墙与半圆拱圈沿 x 分段互不重叠，内净空连续。
  function liner(x0,x1){
    const n=12,w=(x1-x0)/n
    for(let s=0;s<n;s++){
      const xm=x0+(s+.5)*w,col=s%2?'#313b4b':'#364152'
      b(xm,(2.44+ySpring)/2,-5.52,w,ySpring-2.44,.4,col)
      b(xm,(2.44+ySpring)/2,-2.48,w,ySpring-2.44,.4,col)
      const rMid=R_IN+.2,thick=.4,na=16
      for(let j=0;j<na;j++){
        const am=(j+.5)*Math.PI/na,arc=2*rMid*Math.sin(Math.PI/(2*na))+.012
        b(xm,ySpring+rMid*Math.sin(am),zc-rMid*Math.cos(am),w,thick,arc,s%2?'#3a4556':'#353f4f',0,am-Math.PI/2)
      }
      if(s%2===1)for(const z of [-5.28,-2.72]){
        b(xm,4.48,z,.16,.22,.05,'#202936')
        b(xm,4.48,z+(z<-4?.032:-.032),.1,.15,.03,'+ffca6e')
      }
    }
  }

  function buildMountain(cfg){
    const {xBackOuter,linerX0,linerX1,portalX,faceDir,peakH,northZ,southZ}=cfg
    const backInnerX=faceDir>0?linerX0:linerX1 // 洞身尾端背壁内面（左 55.3，右 134）
    const backWallW=1.2,backWallOuterX=backInnerX-faceDir*backWallW // 左 54.1，右 135.2
    const portalInnerX=portalX-faceDir*TPORT // 洞口石面内缘（左 70.15，右 105.85）
    liner(Math.min(linerX0,linerX1),Math.max(linerX0,linerX1))

    // 背壁砌块：内面精确在 backInnerX，底面落到 y=-0.4 入地，外侧与尾部山体岩芯相接
    b((backInnerX+backWallOuterX)/2,3.275,zc,backWallW,7.35,3.44,'#18202d')
    // 尾部封闭山体（x 在背壁外侧到外山脚之间，z 覆盖整个山宽）
    const bmX0=Math.min(xBackOuter,backWallOuterX),bmX1=Math.max(xBackOuter,backWallOuterX)
    const bmZ0=northZ,bmZ1=-2.2,bmH=peakH*.86
    b((bmX0+bmX1)/2,bmH/2-.2,(bmZ0+bmZ1)/2,bmX1-bmX0,bmH+.4,bmZ1-bmZ0,'#4d5a70')
    b((bmX0+bmX1)/2,bmH+.04,(bmZ0+bmZ1)/2,bmX1-bmX0,.1,bmZ1-bmZ0,'#e3edfc')

    // 保护体积 AABB：装饰山石、雪团、坡树一律不得相交
    const protectedBoxes=[
      [33.0,137.2,-.6,7.08,-5.86,-2.14],   // 衬砌与列车包络上方
      [33.0,137.2,-4.6,2.62,-5.8,-2.2],    // 道床、桥台、轨枕
      [Math.min(portalX,portalX-faceDir*2.2),Math.max(portalX,portalX-faceDir*2.2),-.4,7.75,-8.6,-2.12], // 洞口石立面与檐口
      [24.5,50.0,-.5,10.5,-2.16,15.2],     // F 宅与后平台
      [12.0,34.0,-.5,10.5,-33.5,-17.2],    // H.B 北排宅体
      [98.5,115.5,-.5,3.4,14.6,28.5],      // 东侧道路弯道
      [103.6,118.4,-.5,3.3,3.8,6.2],       // 右山公路地洞洞口石框
      [106.5,115.5,-.5,2.06,-11.0,3.9]     // 公路地洞净空
    ]
    const overlap=(a,p)=>a[0]<p[1]&&a[1]>p[0]&&a[2]<p[3]&&a[3]>p[2]&&a[4]<p[5]&&a[5]>p[4]
    const ballAllowed=(x,y,z,rx,ry,rz)=>{
      const box=[x-rx,x+rx,y-ry,y+ry,z-rz,z+rz]
      for(const p of protectedBoxes)if(overlap(box,p))return false
      if(box[4]<northZ-4||box[5]>southZ)return false
      if(faceDir>0&&box[0]<53.6&&box[4]<-.5)return false
      if(faceDir<0&&(box[0]<103.6||box[1]>138.2))return false
      return true
    }

    // 北翼连续岩体与雪盖：分成 [northZ,-10.6] 与 [-10.6,-5.75] 两段；跨公路地洞段架在地洞顶盖 2.41 之上，不填死暗腔。
    const nsX0=Math.min(xBackOuter,portalInnerX),nsX1=Math.max(xBackOuter,portalInnerX)
    const nxSeg=14,segW=(nsX1-nsX0)/nxSeg
    for(let i=0;i<nxSeg;i++){
      const xa=nsX0+i*segW,xb=xa+segW,xm=(xa+xb)/2,t=(xm-nsX0)/(nsX1-nsX0)
      const crest=peakH*(.4+.6*Math.sin(Math.PI*Math.min(.95,Math.max(.05,t)))**.75)
      const ybB=faceDir<0&&xb>103.8&&xa<118.2?2.42:-.3
      for(const [za,zb,yb] of [[northZ,-10.6,-.3],[-10.6,-5.75,ybB]]){
        if(zb-za<.05)continue
        b(xm,(crest+yb)/2,(za+zb)/2,segW,crest-yb,zb-za,i%2?'#4d5a70':'#55637a')
        b(xm,crest+.06,(za+zb)/2,segW,.12,zb-za,i%3?'#dce8f8':'#e7f0fd')
      }
    }
    // 拱圈上方山脊岩芯与雪盖：z 条带覆盖衬砌全宽，底面取外拱圈最低点，x 止于洞口内缘与背壁内面
    const trX0=Math.min(backInnerX,portalInnerX),trX1=Math.max(backInnerX,portalInnerX)
    const nStrip=10,stripW=(5.72-2.28)/nStrip
    for(let i=0;i<nxSeg;i++){
      const xm=trX0+(i+.5)*(trX1-trX0)/nxSeg,t=(xm-Math.min(nsX0,nsX1))/(nsX1-nsX0)
      const top=peakH*(.5+.5*Math.sin(Math.PI*Math.min(.96,Math.max(.04,t)))**.8)
      for(let j=0;j<nStrip;j++){
        const za=-5.72+j*stripW,zb=za+stripW,zm=(za+zb)/2
        const zFar=Math.abs(za-zc)>Math.abs(zb-zc)?za:zb,dzF=zFar-zc
        const y0=ySpring+Math.sqrt(Math.max(0,1.72*1.72-dzF*dzF))-.02
        if(top<=y0+.08)continue
        b(xm,(y0+top)/2,zm,(trX1-trX0)/nxSeg,top-y0,stripW,j%2?'#5a687e':'#526077')
        b(xm,top+.05,zm,(trX1-trX0)/nxSeg,.1,stripW,'#e7f1fd')
      }
    }
    // 南坡连续岩体（右侧山盖在地洞顶盖上方，z 止于公路洞口石框北侧 z=3.8）
    const sfZ0=-2.28,sfZ1=southZ
    if(sfZ1-sfZ0>.3){
      const sfX0=trX0,sfX1=trX1,sfSeg=8,sw=(sfX1-sfX0)/sfSeg,nz=4,zw=(sfZ1-sfZ0)/nz
      for(let ix=0;ix<sfSeg;ix++)for(let iz=0;iz<nz;iz++){
        const xm=sfX0+(ix+.5)*sw,zm=sfZ0+(iz+.5)*zw
        const base=ySpring+Math.sqrt(Math.max(0,1.72*1.72-Math.pow(zm-zc,2)))+.05
        const top=Math.max(3.45,peakH*.72-(zm-sfZ0)*1.55)
        if(top<=base+.1)continue
        // 地洞顶盖上方回填，底不低于 y=2.42（道床 2.41 之上）
        const b0=Math.max(base,2.42)
        if(overlap([xm-sw/2,xm+sw/2,b0,top,zm-zw/2,zm+zw/2],[103.6,118.4,-.5,2.12,3.8,6.2]))continue
        b(xm,(b0+top)/2,zm,sw,top-b0,zw,'#546278')
        b(xm,top+.05,zm,sw,.1,zw,'#e1ecfc')
      }
    }
    // 外侧山石与雪坡团块（经保护盒筛除）
    const rMinX=Math.min(xBackOuter,portalInnerX)-2,rMaxX=Math.max(xBackOuter,portalInnerX)+2
    for(let i=0;i<150;i++){
      const u=((i*73)%151)/151,v=((i*37+11)%149)/149,w=((i*53+7)%139)/139
      const x=rMinX+u*(rMaxX-rMinX)
      const isNorth=i%3!==2
      const z=isNorth?(-6.2-v*7.5):(Math.min(southZ,-2.25)-.8+w*1.6)
      const rx=2.3+u*2.1,ry=2.1+v*3,rz=2.1+w*1.7
      const y=ry*.45+((i*29)%17)*.3
      if(!ballAllowed(x,y,z,rx,ry,rz))continue
      o(x,y,z,rx*2,ry*2,rz*2,i%4?'#536177':'#637188')
      o(x,y+ry*.34,z,rx*1.86,ry*1.58,rz*1.88,i%2?'#e4eefc':'#d7e5f9')
    }
    // 山脊与前坡用不等高岩块遮住衬砌的分段，露出洞口、步道与桥下道路。
    const left=faceDir>0,span=nsX1-nsX0
    for(let j=0;j<17;j++){
      const t=.09+.82*j/16,x=nsX0+span*t
      const h=peakH*(.5+.5*Math.pow(Math.sin(Math.PI*t),.8))
      const w=Math.min(span*.175,2.6+.5*Math.cos(j*3.8),x-nsX0+.12,nsX1-x+.16)
      const z=-5.8+1.1*Math.sin(j*3.1+.7)
      o(x,h-.17,z,w*2,2.1,8.1,'#677996')
      o(x,h+.42,z,w*1.97,1.5+.37*Math.cos(j*1.7),8.06,'#e3eefe')
      const y0=left?.15:3.35,sz=left?.14:1.27
      const top=h*(.93+.06*Math.sin(j*2.4))
      o(x,(top+y0)*.5,sz,w*2,top-y0,4.6,j%2?'#566984':'#64778d')
      o(x,top-.52,sz,w*1.98,1.76,3.62,'#dfebfc')
      if(j%3===1)hillFir06(g,x,sz+.23,2.5+.6*Math.sin(j),top-.16)
    }
    // 北坡雪冠上的杉林（底部深扎山坡）
    for(let k=0;k<22;k++){
      const u=(k+.5)/22,x=nsX0+u*(nsX1-nsX0)
      const t=(x-nsX0)/(nsX1-nsX0)
      const top=peakH*(.4+.6*Math.sin(Math.PI*Math.min(.95,Math.max(.05,t)))**.75)
      const z=northZ+1.4+(k%3)*1.6
      const base=Math.max(.8,top*.92),h=4.4+(k%5)*.55
      const box=[x-1,x+1,base,base+h,z-1,z+1]
      if(protectedBoxes.some(p=>overlap(box,p)))continue
      if(faceDir>0&&x<56.5)continue
      hillFir06(g,x,z,h,base-.6)
    }
  }

  // 左山：洞口 x=71 朝东，山体向西深入至 x=55.3 背壁，峰高 10.2 m
  // 站前山脚挡土墙。石砌面、木格护坡、檐雪、路牌占用 x≥53.15，洞内衬砌与净空不变。
  const wall=frame(g,53.6,-7.91,-Math.PI/2)
  for(let i=0;i<9;i++){
    const x=(i-4)*1.274
    for(let j=0;j<11;j++){
      const v=.05+.063*Math.sin(4*i+j*1.73)
      wall.soft(x,.375+j*.812,v,1.292,.842,.264,j%3===1?'#727c8a':(i+j)%2?'#576575':'#636e80')
    }
    wall.box(x,2.039,.158,1.27,3.97,.121,'w#664339')
    for(let j=-2;j<=2;j++)wall.box(x+j*.239,2.113,.241,.076,3.84,.099,'w#422f2d')
    for(const y of [.28,3.86])wall.box(x,y,.248,1.285,.14,.133,'w#392f29')
    wall.box(x,4.094,.17,1.287,.144,.48,'#34455d')
    wall.ball(x,4.195,.18,1.51,.216+.12*Math.sin(i*4),.488,frost)
    wall.ball(x,8.98,0,1.81,.64+.32*Math.cos(i*3),1.15,frost)
    if(i%3===1){
      wall.box(x,2.32,.313,1.04,1.627,.093,'m#b69462')
      wall.box(x,2.32,.365,.951,1.538,.038,i===4?'#943f2c':'#256563')
      wall.ball(x-.188,2.761,.39,.289,.289,.035,'+ffdb86')
      for(let j=0;j<4;j++){
        const u=x+.205*Math.sin(j*2)
        wall.ball(u,1.84+j*.14,.395,.535,.29,.029,'#fcf2d7')
      }
      wall.box(x,3.24,.273,.861,.089,.26,'+fff1bb')
    }
  }
  buildMountain({xBackOuter:53.6,linerX0:55.3,linerX1:71,portalX:71,faceDir:1,peakH:10.2,northZ:-13.6,southZ:-2.2})
  // 右山：洞口 x=105 朝西，山体向东深入至 x=134 背壁，峰高 11.2 m
  buildMountain({xBackOuter:137.2,linerX0:105,linerX1:134,portalX:105,faceDir:-1,peakH:11.2,northZ:-13.8,southZ:3.8})
  tunnelPortal06(g,71,1)
  tunnelPortal06(g,105,-1)

  // 右山公路地洞洞口门垛与门楣（内净宽 x 106.8..115.2，净高至 y=2.06，门面前缘 z=5.5）
  for(const [xa,xb] of [[103.8,106.8],[115.2,118.2]]){
    b((xa+xb)/2,.93,4.7,xb-xa,2.26,1.6,'#5d6474')
    for(let k=0;k<4;k++)b(xa<110?106.8-.18:115.2+.18,.38+k*.4,5.515,.24,.2,.03,k%2?'#1d2430':'#e5ae3c')
  }
  b(111,2.555,4.95,14.4,.99,1.1,'#596071')
  b(111,3.1,4.95,14.46,.11,1.16,'#dce8f8')
  for(const x of [108.6,111,113.4])b(x,2.5,5.515,.18,.14,.03,'+ffb54d')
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
    for(const x of [75.7,91.3])b(x,-2.255,z,.894,4.49,1.02,'#55566b')
    // 桥外侧节制的灯饰与细部：外侧暖珠灯串、柱外小红宫灯与桥头灯座花环，均不进入人行净宽。
    const zOut=z+side*.2
    for(let k=0;k<6;k++){
      const xa=74.5+k*3,xb=xa+3
      for(let q=0;q<8;q++){
        const t0=q/8,t1=(q+1)/8,yy=t=>1.03-.21*4*t*(1-t)
        stem(g,xa+(xb-xa)*t0,yy(t0),zOut,xa+(xb-xa)*t1,yy(t1),zOut,.018,iron)
      }
      for(let q=0;q<7;q++){
        const t=(q+1)/8,yy=1.03-.21*4*t*(1-t)-.055
        g.ball(xa+(xb-xa)*t,yy,zOut,.058,.062,.058,q%2?'+ffd67c':'+ffe7a8')
      }
    }
    for(let k=0;k<7;k++){
      const x=74.5+k*3,zLan=z+side*.22
      b(x,1.12,z+side*.12,.05,.05,.3,iron)
      lantern06(g,x,.84,zLan,.42,true)
    }
    for(const x of [74.24,92.76]){
      for(let q=0;q<10;q++){
        const a=q*tau/10
        g.ball(x+Math.sin(a)*.37,1.14,z+Math.cos(a)*.37,.13,.14,.13,q%3===0?red:'#2c5e4b')
      }
    }
  }
  for(const x of [75.7,91.3])b(x,-2.635,26.8,.73,3.73,11.42,'#454f63')
  board06(frame(g,73.89,21.15,-Math.PI*.5),28,0,1.11,0,.592,.237)
  // 过桥后车道顺着河岸折向北，远端接入右山下的公路地洞（洞口外段 z=5.5..14.8，洞内段由 railwayLine06 铺设）。
  for(let j=0;j<24;j++){
    const a=(j+.5)*Math.PI/48,cs=Math.cos(a),sn=Math.sin(a)
    for(const [r,w,y,col] of [[12,3.6,-.048,'d#435064'],[10.315,.064,.005,milk],[13.685,.064,.005,milk],[9.22,1.94,-.026,'k#b5a596'],[14.78,1.94,-.026,'k#b5a596']])
      b(99+r*sn,y,14.8+r*cs,(r+w/2)*Math.PI/48+.037,.094,w,col,a)
  }
  strip(g,109.2,5.5,112.8,14.8,'d#435064',0)
  for(const x of [107.28,112.8])strip(g,x,5.5,x+1.92,14.8)
  for(let i=0;i<15;i++){
    const x1=103+Math.cos(i*3)*1.94,z1=18-i*2.36
    if(!railSiteBlocked06(x1,z1,2.0)&&!inRiver06(x1,z1,2.5))smallFir(g,x1,z1,5+Math.cos(i)*1.72)
    const x2=116+Math.cos(i*3)*1.31,z2=25-i*2.36
    if(!railSiteBlocked06(x2,z2,2.0)&&!inRiver06(x2,z2,2.5))smallFir(g,x2,z2,7+Math.cos(i)*1.79)
  }
  for(let i=0;i<9;i++){
    const x=117+i*1.3,z=-21+Math.sin(i*2.1)*2.2
    if(!railSiteBlocked06(x,z,1.5)&&!inRiver06(x,z,3))hillFir06(g,x,z,7.5+Math.sin(i)*1.4,-.14)
  }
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
    // 深浅两层枝叶共享同一条轮廓线，积雪只在树冠上方盖住叶尖。
    const profile=cap?
      [[.773,.448],[.797,.472],[.842,.456],[.898,.407],[.933,.337],[.985,.236],[1.011,.133],[1.019,0]]:
      [[0,.28],[.097,.389],[.288,.466],[.484,.48],[.597,.498],[.738,.477],[.81,.458],[.861,.413],[.92,.341],[.96,.204],[.982,0]]
    const N=32
    function p(a,j){
      const [h,r]=profile[j],S=Math.sin(a),C=Math.cos(a)
      const bulge=.068*Math.cos(a*5+h*.476)+.042*Math.sin(a*3)+.034*Math.sin(9*a-h*6.)
      const crown=.047*Math.sin(5*a+.71)+.034*Math.cos(3*a)+.016*Math.sin(11*a-1.4)
      const lip=cap&&j<3?(.5+.5*Math.cos(a*7+1))**3*(3-j)/3:0
      const R=r*(1+bulge)+lip*.008
      return [S*R+h*.045,h+crown*r*2-.052*lip,C*R+h*.029]
    }
    function v(i,j){
      const a=i*tau/N,A=p(a-.013,j),B=p(a+.013,j)
      if(j===profile.length-1)return [...p(a,j),0,1,0]
      const U=p(a,j+1),D=p(a,Math.max(0,j-1))
      const [x,y,z]=B.map((b,k)=>b-A[k]),[dx,dy,dz]=U.map((b,k)=>b-D[k])
      const normal=[y*dz-z*dy,z*dx-x*dz,x*dy-y*dx],len=Math.hypot(...normal)||1
      return [...p(a,j),...normal.map(n=>n/len)]
    }
    for(let i=0;i<N;i++)for(let j=0;j<profile.length-1;j++)
      quad(v(i,j),v(i+1,j),v(i+1,j+1),v(i,j+1))
    finish()
  }
}
// 墙头玻璃灯。边框压住纸罩，铆钉固定灯脚，积雪向瓦檐两边斜落。
function gardenLamp24(f,x,height){
  const brass='m#b68a58', tin='m#493d39', dark='m#302e34'
  const y=height+.374
  f.soft(x,height+.036,0,.377,.084,.363,dark)
  f.soft(x,height+.091,0,.301,.049,.305,brass)
  f.soft(x,y,0,.255,.528,.255,'+ffd18c')
  for(const sign of [-1,1]){
    f.soft(x,y+.245*sign,0,.329,.062,.333,tin)
    f.box(x,y+.187*sign,0,.284,.012,.281,brass)
    for(const facing of [-1,1]){
      f.box(x+.136*sign,y,.136*facing,.023,.469,.023,dark)
      f.ball(x+.125*sign,height+.076,.158*facing,.021,.019,.017,brass)
    }
    f.box(x,y,.136*sign,.014,.447,.014,tin)
    f.box(x+.136*sign,y,0,.014,.447,.014,tin)
  }
  f.soft(x,y+.287,0,.448,.047,.442,dark)
  f.soft(x,y+.328,0,.361,.057,.359,tin)
  f.ball(x,y+.37,.004,.465,.144,.442,frost)
  f.ball(x-.121,y+.347,.092,.221,.085,.205,snow)
}
// 侧光下能读到石板伸出墙身的厚度。接缝和压顶分别错开，迎风面偶有积雪没过墙脚。
function coping24(f,u,w,y,v,i){
  const t=u-w*.5
  const span=w-.377,blocks=Math.max(2,Math.round(span/1.29)),step=span/blocks
  f.box(u,y-.079,0,span+.121,.044,.381,'#474f5e')
  for(let j=0;j<blocks;j++){
    const phase=v+j*1.768,x=t+.188+(j+.5)*step
    const tilt=.003*Math.cos(phase)
    f.soft(x,y+tilt,0,step-.009,.103,.438,j%2?'#4f5667':'#555e6e')
    f.soft(x,y+.057+tilt,0,step-.01,.022,.459,'#78818d')
    if(Math.cos(phase*1.48)>.09){
      const near=.112+.034*Math.sin(phase*4.67)
      f.ball(x+.048,y+.111,near,.732*step,.108,.236,frost)
    }
    if(Math.sin(phase*2.34)>-.3){
      f.ball(x-.147,-.084,.231,step*1.24,.388+.116*Math.cos(phase),.418,frost)
      f.ball(x+.141,-.096,.276,step*.924,.412,.455,snow)
    }
  }
  f.box(u,.449,0,span+.123,.022,.403,'#67717e')
  f.box(u,.429,0,span+.11,.019,.407,'#414b57')
  f.soft(t,.185,0,.439,.366,.531,'#454f63')
  f.box(t,.352,0,.459,.052,.549,'#6b778a')
  f.soft(t,y*1.086-.022,0,.436,.081,.498,'#404958')
  f.box(t,y*1.086-.059,0,.396,.021,.489,'#79828c')
  if(i%4===1)gardenLamp24(f,t,y*1.086+.078)
}
function snowBoundary06(g){
  // 沿道路的端头向外收口，河道、电车桥、车行隧道均留空。
  const segments=[
    ...(typeof arcade07==='function'?[[-67,-44.3,-67,-78.3],[-67,-78.3,-30,-78.3],[-30,-78.3,-30,-44.3],[-30,-44.3,58.9,-44.3]]:[[-67,-44.3,58.9,-44.3]]),[58.9,64.1,-67,64.1],
    [-67,19.8,-67,-44.3],[-67,64.1,-67,33.9],
    [58.9,-44.3,58.9,-13.2],[58.9,-1.4,58.9,19.8],[58.9,33.9,58.9,64.1],
    [-77,19.8,-67,19.8],[-67,33.9,-77,33.9],
    [58.9,19.8,73,19.8],[73,33.9,58.9,33.9],
    [92.8,19.8,104.1,19.8],[108,33.9,92.8,33.9]]
  for(const [x,z,X,Z] of segments){
    if(typeof north09==="function"&&x===-30&&z===-44.3)continue
    const len=Math.hypot(X-x,Z-z),yaw=Math.atan2(z-Z,X-x)
    const f=frame(g,x,z,yaw),N=Math.ceil(len/5.45),w=len/N
    for(let i=0;i<N;i++){
      const u=(i+.5)*w,v=x+z*3.6+i*3.71,H=1.15+.155*Math.sin(v)
      const gate=len<17
      const bare=typeof north09==="function"&&x===-30&&X===-30
      if(!bare&&!gate&&i%4===1){
        const X=x+Math.cos(yaw)*u-Math.sin(yaw)*4.5,Z=z-Math.sin(yaw)*u-Math.cos(yaw)*4.5
        snowCedar(g,X,Z,6.04+.936*Math.sin(v),true)
      }
      const y=gate?.66:H
      f.box(u,y*.5-.062,0,w+.012,y+.122,.338,'#767a87')
      f.box(u,.21,0,w+.02,.48,.385,'#505563')
      f.box(u,y,0,w+.014,.096,.405,'#343f51')
      f.box(u,y+.099,0,w+.024,.088,.457,frost)
      f.box(i*w,y*.526,0,.362,y*1.12,.475,'#606677')
      f.box(i*w,y*1.086+.055,0,.421,.132,.493,snow)
      coping24(f,u,w,y,v,i)
      if(bare)continue
      const deep=gate?2.83:4.319
      for(let j=0;j<3;j++){
        const h=deep+.564*Math.cos(v+2*j)+.376*Math.cos(i*.66),a=v+j*2
        const height=j===2?h*.554:h
        // 路口两排树篱相接处把末端退进围墙后，别让横排的树梢长到纵排灯前。
        const center=u+[.24,-.24,0][j]*w
        const inset=j===2?1.96:2.926
        const along=len>inset*2?Math.max(inset,Math.min(len-inset,center)):len*.5
        const p=[along,-.16,j===2?-2.69:-3.863,j===2?.682*w:.867*w,height,3.08]
        for(const cap of [false,true])f.detail(cap?'hedgeSnow':'hedgeBush',...p,cap?frost:['u#295446','u#23554d','u#346c50'][j],a)
        if(j===2){
          for(let n=0;n<4;n++){
            const z=-.597+.101*Math.sin(n+v),t=u+(n-1.5)*w*.246
            const H=Math.max(y+.294,height*.662+.286*Math.cos(v+n*5.7))
            if(typeof hollySpray24==='function'){
              // 叶束前缘伸出来，短枝后方另有枝叶，不让近处的球状树冠把它们完全包住。
              const bloom=.694+.126*Math.sin(n*4.81+v)
              f.detail('hedgeBush',t,-.242,-1.681,1.625,H+.509,1.658,'u#2c5845',a+n*2.6)
              hollySpray24(f,t,z,H,v*1.309+n*11.73,gate)
              if((n+2*i)%3===0)hollySpray24(f,t+.316,z-.319,H+bloom*.562,v*5.73+n,gate)
            }else{
              f.ball(t,H,z,1.296,.828,.883,'#386054')
              f.ball(t,H+.275,z,1.168,.448,.823,frost)
            }
          }
        }
      }
    }
  }
}
