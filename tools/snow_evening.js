// 08 · 户外静态光照。沿用街灯原图的 R，G 为接地阴影，B 为橱窗、低灯与檐下漫射。
function eveningAtlas08(layers,sites){
  const map=document.createElement('canvas'),n=2048,u=n/192
  map.width=map.height=n
  const ctx=map.getContext('2d',{willReadFrequently:true})
  ctx.drawImage(lampAtlas06(sites),0,0,n,n)
  const img=ctx.getImageData(0,0,n,n),pixels=img.data
  for(let i=0;i<pixels.length;i+=4)pixels[i+1]=pixels[i+2]=0
  // 米制圆角矩形距离场。对重叠阴影取最大值，避免细栏杆周围积黑。
  function stamp(x,z,w,d,r,a,gain,channel=1){
    const c=Math.cos(a),s=Math.sin(a),U=(x+96)*u-.5,V=(z+96)*u-.5
    const W=w*u*.5,D=d*u*.5,R=r*u,iw=1/(R*R)
    const b=Math.abs(c*W)+Math.abs(s*D)+R,h=Math.abs(s*W)+Math.abs(c*D)+R
    const L=Math.max(0,Math.floor(U-b)),T=Math.max(0,Math.floor(V-h))
    for(let j=T;j<=V+h&&j<n;j++)for(let i=L;i<=U+b&&i<n;i++){
      const dx=Math.max(0,Math.abs(c*(i-U)-s*(j-V))-W)
      const dz=Math.max(0,Math.abs(s*(i-U)+c*(j-V))-D)
      const r2=(dx*dx+dz*dz)*iw
      if(r2>=1)continue
      const p=(j*n+i)*4+channel,k=1-r2
      const v=255*gain*k*k/(1+3*r2)
      pixels[p]=channel===1?Math.max(v,pixels[p]):Math.min(255,pixels[p]+v*(1-pixels[p]/255))
    }
  }
  for(const key of ['House','Garden','Ground','Neighbors','Market','Laneways','Shop','Shell','Square','Rest','Store2','Store3','Store4','Store5','Evening','North',...northShops09.map((_,i)=>'StoreNorth'+i)]){
    for(const [shape,x,y,z,w,h,d,R,G,B,tag,a,t] of layers[key]){
      if(Math.abs(x)>96||Math.abs(z)>85||y<.07||y>7.6)continue
      const base=y-h*.5
      if(tag===1 && G>.3 && y<5){
        const area=Math.max(w,d)*h
        if(area>.009 && B<R*.9){
          const power=Math.min(.99,.14+Math.sqrt(area)*.52)/(1+.095*y*y)
          stamp(x,z,Math.min(w,8)*.87,Math.min(d,8)*.87,1.23+y*.91,a,power*(key==="Market"?.21:1),2)
        }
      }
      if(h<.125||base>2.9||w>23||d>23||t!==0||w*d>98||shape>39)continue
      if(w*d<.004&&h<.4)continue
      const r=shape===1?.62:.92
      if(base<.42){
        const p=Math.min(1,.42+h*.8)
        stamp(x,z,w*r,d*r,.21+Math.min(.55,h*.19),a,p)
      }
      if(h>.29&&w*d>.046){
        const spread=.43+Math.min(1.6,(h+Math.max(0,base))*.37)
        stamp(x+.21*y,z+.114*y,w*r,d*r,spread,a,.46/(1+Math.max(0,base)))
      }
    }
  }
  for(const [x,z] of sites)stamp(x,z,.31,.34,2.21,0,.42,2)
  for(const q of [-1,1]){
    stamp(-49+q*10.65,-49.65,2.89,.36,3.58,0,.94,2)
    for(let j=0;j<4;j++)stamp(6+q*2.23,34.33+j*5.06,.43,.55,2.19,0,.69,2)
  }
  ctx.putImageData(img,0,0)
  return map
}

// 沿真实枝杈布灯，每条分枝的长度、俯仰和分叉角可复现，树干留出视线。
function illumination08(g,x,z,h,seed){
  let state=seed
  function random(){state=(Math.imul(1664525,state)+1013904223)>>>0;return state/4294967296}
  function limb(p,a,l,slope,r,tier){
    const u=l*Math.cos(slope),v=l*Math.sin(slope)
    const end=[p[0]+u*Math.cos(a),p[1]+v,p[2]+u*Math.sin(a)]
    rod07(g,...p,...end,r,'w#603c2b')
    const n=Math.ceil(l/.135)
    for(let i=0;i<n;i++){
      const t=(i+.65)/n,A=3.7*i+a,d=.059+.026*random()
      g.ball(p[0]+(end[0]-p[0])*t+.61*r*Math.sin(A),p[1]+v*t,p[2]+(end[2]-p[2])*t+.61*r*Math.cos(A),d,d,d,random()<.25?'+fff8d2':'+ffbf64')
    }
    if(!tier)return
    for(let j=-1;j<=1;j+=2)limb(end,a+j*(.37+.43*random()),l*(.58+.24*random()),Math.max(.12,Math.min(1.49,slope+.42*j+.31*random())),r*.622,tier-1)
  }
  const fork=h*.442
  limb([x,.64,z],0,fork-.64,Math.PI/2,.168,0)
  for(let j=0;j<7;j++)limb([x,fork-.221+j*.035,z],j*2.4,.76+random()*.42,j%2?.62+random()*.17:1.04+.37*random(),.088,3)
}
function promenade08(g,poles){
  winterStreet08(g,poles)
  for(const q of [-1,1]){
    const x=-49+q*10.65,f=frame(g,x,-49.69),{box:b,soft:s,ball:o}=f
    // 弧边座凳、花池、暗藏灯带和雪面，桌面下有明确空隙。
    s(0,.281,0,4.64,.486,1.291,graphite07)
    s(0,.476,0,4.72,.107,1.322,porcelain07)
    b(0,.17,.649,4.45,.048,.048,'+ffe3a0')
    for(let j=0;j<4;j++)s(0,.546,.324+j*.155,4.73,.094,.135,ash07)
    for(let j=-2;j<=2;j++)b(j*.987,.398,.679,.078,.196,.264,navy07)
    s(0,.564,-.194,4.607,.147,.828,frost)
    for(const k of [-1,1]){
      const X=k*1.867
      for(let j=0;j<4;j++){
        const u=X-.46*k+j*.219*k
        leafSpray(f,u,.65,-.211,.45,j+1,7)
        o(u,.858,-.161,.33,.117,.31,frost)
        o(u,.78,.009,.084,.093,.095,ruby07)
      }
      const px=X*1.19
      s(px,.807,-.155,.238,.534,.247,graphite07)
      s(px,1.112,-.155,.246,.297,.246,'+ffde94')
      s(px,1.292,-.155,.28,.068,.277,graphite07)
    }
    illumination08(g,x+.51*q,-49.844,4.67,594+31*q)
    // 铺装里的琴键，始终贴平广场。
    for(let j=0;j<23;j++){
      const X=-49+q*(3.93+j*.381)
      const dark=[1,2,4,5,6].includes(j%7)
      g.box(X,.014,-45.36,.364,.009,1.088,dark?'#8294a6':'#c2c9cd')
      if(dark)g.box(X+.19*q,.021,-45.585,.186,.006,.634,graphite07)
      if(j%4===2)g.box(X,.021,-44.92,.18,.007,.029,'+a3eedb')
    }
  }
}

// 丝带的两片折边向外翻，铃铛藏在中央结扣下面。
function ribbon08(f,x,y,z,k,c){
  for(const q of [-1,1]){
    f.ball(x+.169*q*k,y+.055*k,z,.349*k,.234*k,.121*k,c,.26*q)
    f.ball(x+.187*q*k,y+.036*k,z+.038*k,.235*k,.101*k,.052*k,'#872035')
    rod07(f,x,y,z,x+.149*q*k,y-.328*k,z+.065*k,.089*k,c)
  }
  f.ball(x,y,z+.065*k,.154*k,.154*k,.108*k,'#ce3141')
  f.ball(x,y-.176*k,z+.081*k,.133*k,.149*k,.144*k,brass07)
}
function firRing08(f,x,y,z,r,seed){
  for(let j=0;j<28;j++){
    const a=j*Math.PI/14,X=x+r*Math.sin(a),Y=y+r*Math.cos(a)
    f.ball(X,Y,z,r*.378,r*.424,r*.395,j%2?'u#245b4e':'u#1d4737')
    for(const q of [-1,1]){
      const A=a+q*.52
      rod07(f,X,Y,z,X+.29*r*Math.sin(A),Y+.29*r*Math.cos(A),z+.154*r,.083*r,'u#487350')
    }
    if(j%3)f.ball(X,Y,z+.19*r,.135*r,.135*r,.14*r,(j+seed)%2?'+ffdc84':ruby07)
    if(Y>y+.6*r&&j%2)f.ball(X,Y+.146*r,z+.066*r,.415*r,.186*r,.29*r,frost)
  }
  ribbon08(f,x,y-.876*r,z+.254*r,r*1.57,'#cc263d')
}
function winterStreet08(g,poles){
  const {box:b,ball:o}=g
  // 顺住宅围栏挂小灯。门心 14 米处不跨线。
  for(const [start,n] of [[-2.9,6],[15.46,3]]){
    const w=start<0?2.58333:2.471
    for(let j=0;j<n;j++){
      const x=start+j*w
      let prev
      for(let k=0;k<=12;k++){
        const xx=x+w*k/12,y=.646-.216*Math.sin(Math.PI*k/12)
        if(k)rod07(g,...prev,xx,y,21.099,.042,'#275142')
        prev=[xx,y,21.099]
        if(k%2===1)o(xx,y-.032,21.113,.088,.112,.089,(k+j)%4===1?'+ff8053':'+ffdd83')
      }
      if(j%2===0)ribbon08(g,x+w*.5,.481,21.142,.605,ruby07)
    }
  }
  // 露台冬青与雪檐，积雪最高处压住檐口，留出灯串和窗边。
  for(let j=0;j<6;j++){
    const x=3.1667+j*2.3333
    swag07(g,x,4.978,13.873,2.31,.24,j)
    if(j%2===0)ribbon08(g,x,4.801,13.965,.81,ruby07)
    for(let k=-2;k<=2;k++)o(x+k*.429,5.055,13.802,.576,.119+.054*Math.sin(j+k),.226,frost)
  }
  for(let j=0;j<48;j++){
    const x=1.351+j*.409
    o(x,7.442+.041*Math.sin(j*1.53),14.774,.637,.161+.076*Math.sin(j*2.35),.469,frost)
    if(j%4===1){
      const h=.121+.176*(1.+Math.sin(j*4.31))*.5
      rod07(g,x,7.362,14.899,x,7.362-h,14.899,.037,'g#cfdeee')
    }
  }
  let seed=0
  for(const [x,z,a] of [[-3,-32,Math.PI],[23,-32,Math.PI],[-13,39.6,Math.PI],[25,39.6,Math.PI],[-16,14,0],[36,14,0]]){
    const f=frame(g,x,z,a),sign=seed%2?1:-1
    firRing08(f,0,1.51,.264,.261,seed)
    // 屋檐冰挂与灯串。每家用不同的布置长度。
    for(let i=-4;i<=4;i++){
      const u=i*2.054
      const sag=.13+.137*(.5+.5*Math.sin(seed*12+i*5))
      let old
      for(let k=0;k<=8;k++){
        const xx=u+(k/8-.5)*2.054,y=5.316-sag*Math.sin(k*Math.PI/8)
        if(k)rod07(f,...old,xx,y,.53,.019,iron)
        old=[xx,y,.53]
        const l=.074+.171*(.5+.5*Math.cos(4*k+i))
        if(k%2){
          f.box(xx,y-l*.5,.53,.014,l,.014,brass07)
          f.ball(xx,y-l,.53,.077,.102,.077,seed%3===1&&k%4===1?'+96eca9':'+ffe1a1')
        }
      }
    }
    if(seed%2===0){
      for(const q of [-1,1])star07(f,q*.86,4.13,.188,.18,'+ffeeac')
    }else{
      for(const q of [-1,1])f.box(q*.99,4.11,.118,.249,1.258,.097,'f#91453d')
    }
    const u=sign*2.6
    f.box(u,.727,.535,.101,1.415,.107,ash07)
    f.soft(u,1.315,.624,.788,.434,.415,seed%2?'#2b675f':'#af3443')
    f.soft(u,1.552,.638,.861,.097,.494,frost)
    f.box(u,1.381,.851,.468,.056,.032,iron)
    f.box(u,1.232,.851,.227,.082,.027,ivory07)
    seed++
  }
  // 斑马线外侧既有路灯的节庆旗与小铜铃，全部高于兔子通行高度。
  for(const [x,z,side] of poles){
    const X=x+.375*side
    b(X,3.244,z,.887,.041,.056,brass07)
    b(X,2.679,z,.579,1.067,.038,x%3?'f#19605e':'f#ac3341')
    for(const v of [-1,1]){
      star07(g,X,2.742,z+v*.032,.232,'+ffdf91')
      for(const t of [-1,1])b(X,2.674+t*.461,z+v*.023,.579,.028,.017,brass07)
    }
    ribbon08(g,x,2.061,z+.087,.489,ruby07)
  }
  // 便利店玻璃上只用窄角标，保留饭团和热饮陈列。
  const shop=frame(g,-51,35,Math.PI)
  for(const q of [-1,1]){
    const u=q*1.55
    firRing08(shop,u,2.145,.241,.351,1)
    for(let j=0;j<3;j++)star07(shop,q*(1.806+j*.361),1.462+.138*Math.sin(j*4),.189,.081+j*.021,ivory07)
    for(let j=0;j<16;j++){
      const x=q*(.145+j*.374)
      shop.ball(x,4.14,.686,.496,.104+.063*Math.sin(j*4),.274,frost)
    }
  }
  for(const z of [-35,17]){
    const f=frame(g,-49,z,z>0?0:Math.PI)
    // 老商店街的拱形入口，灯珠沿桁架等角排列。
    for(let i=0;i<=50;i++){
      const a=Math.PI*i/50,x=4.86*Math.cos(a),y=4.53+3.107*Math.sin(a)
      f.ball(x,y,.136,.108,.118,.099,i%5===0?'+ff8b5d':'+ffda8b')
    }
    for(let j=-2;j<=2;j++){
      const x=j*1.22,y=7.63-3.107*(1-Math.sqrt(1-(x/4.86)**2))
      const Y=6.655+(.36-.15*Math.abs(j))
      f.box(x,(y+Y)/2,.105,.02,y-Y,.018,brass07)
      star07(f,x,Y,.121,.35-.081*Math.abs(j),'+ffe092')
    }
    for(const q of [-1,1]){
      for(let j=0;j<3;j++){
        const x=(6.862+j*2.16)*q
        swag07(f,x,3.618,.991,2.193,.221,j)
        ribbon08(f,x,3.398,1.081,.819,ruby07)
        for(let k=0;k<3;k++)winterFlower(f,x+.334*(k-1),1.12,.765,.401,.34,.81,k+1)
      }
      firRing08(f,q*4.886,2.374,.296,.47,1)
    }
  }
  for(const x of [3.63,8.37])for(const z of [34.33,39.45,44.51,49.63]){
    b(x,.025,z,.342,.293,.342,navy07)
    b(x,.173,z,.39,.054,.39,brass07)
    for(const y of [.762,.822,1.151])b(x,y,z,.324,.038,.324,brass07)
    for(const v of [-1,1])for(const w of [-1,1])b(x+v*.143,.971,z+w*.143,.031,.321,.031,navy07)
  }
  // 月洞门前两列矮花箱嵌入竹格，红梅和纱灯引路。
  for(const q of [-1,1]){
    for(let j=0;j<3;j++){
      const x=6+q*2.53,z=37.04+j*5.06
      b(x,.026,z,.77,.29,1.929,'w#613124')
      for(let v=-3;v<=3;v++){
        const Z=z+v*.255
        leafSpray(g,x-q*.148,.571,Z,.409,4+v,7)
        o(x,.781,Z,.486,.091+.038*Math.sin(v),.377,frost)
        b(x-q*.415,.269,z+v*.265,.044,.386,.072,'w#704026')
        if(v%2)winterFlower(g,x-q*.22,.813,z+v*.251,.357,.27,.92,v+4)
      }
      b(x-q*.438,.417,z,.069,.047,2.045,brass07)
      for(const s of [-1,1]){
        const Z=z+s*.842
        b(x,1.19,Z,.052,1.595,.055,oak07)
        b(x-q*.21,1.994,Z,.567,.059,.056,oak07)
        silkLamp06(g,x-q*.32,1.681,Z,.587)
        b(x,1.263,Z,.097,.066,.097,brass07)
        b(x,.995,Z,.089,.031,.089,brass07)
        b(x-q*.21,2.04,Z,.57,.051,.099,frost)
      }
    }
  }
}
