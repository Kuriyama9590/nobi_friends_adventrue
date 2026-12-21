// 月洞门用贯通墙面的圆孔。亭顶每一坡从宝顶到檐口连续起翘。
function gardenSurfaces06(shapes,ranges,quad,finish){
  const add=(name,build)=>{shapes[name]=ranges.length;build();finish()}
  for(const [name,r,R,square] of [['moonWall',1.872,2.12,true],['moonRim',1.76,1.89,false],['moonLine',1.79,1.808,false]]){
    add(name,()=>{
      for(let i=0;i<96;i++){
        const a=i*tau/96,b=(i+1)*tau/96
        function point(t,outer,face,n){
          const x=Math.cos(t),y=Math.sin(t)
          const k=outer?(square?R/Math.max(Math.abs(x),Math.abs(y)):R):r
          return [x*k/5,y*k/5,face/2,...n]
        }
        for(const s of [-1,1]){
          const v=(t,o)=>point(t,o,s,[0,0,s])
          quad(v(a,0),v(b,0),v(b,1),v(a,1))
          const dir=square&&s===1?[Math.round(Math.cos((a+b)/2)/1.4142),Math.round(Math.sin((a+b)/2)/1.4142),0]:null
          const edge=(t,q)=>point(t,s===1,q,dir||[Math.cos(t)*s,Math.sin(t)*s,0])
          quad(edge(a,1),edge(b,1),edge(b,-1),edge(a,-1))
        }
      }
    })
  }
  // y 方向保留屋脊真实弧线，按六个半开间拼接。
  add('pavilion',()=>{
    function vertex(t,u){
      const [x,y,z]=tile06(t,u)
      const P=tile06(t+.0001,u),Q=tile06(t,u+.0001)
      const normal=[-(P[1]-y)/.0001/2.36,1,-(Q[1]-y)/.0001/Math.max(.04,t)/1.36]
      // 横向坡度由 u 决定，纵向坡度去掉横向展开的分量。
      const nx=normal[2],nz=normal[0]-nx*u/Math.sqrt(3)
      return [x/4,y/4,z/4,nx,1,nz]
    }
    for(let j=0;j<16;j++)for(let k=-12;k<12;k++){
      const a=j/16,b=(j+1)/16,u=k/12,v=(k+1)/12
      quad(vertex(a,u),vertex(b,u),vertex(b,v),vertex(a,v))
    }
  })
}
function tile06(t,u){
  return [1.36*u*t,1.48*(1-t)**2+.36*t**3*u**4+.065*t**8,2.356*t]
}
function silkLamp06(g,x,y,z,k){
  const brass='m#d4a551',red='#b11e1f'
  const h=(r,H,Y,c)=>g.detail('tin',x,y+Y*k,z,k*r,k*H,k*r,c)
  g.ball(x,y,z,k*.58,k*.484,k*.58,'+ff4c23')
  for(let j=0;j<12;j++){
    const a=j*tau/12
    for(let q=-3;q<3;q++){
      const pt=i=>[x+.291*k*Math.cos(i*.32)*Math.cos(a),y+.241*k*Math.sin(i*.32),z+.291*k*Math.cos(i*.32)*Math.sin(a)]
      stem(g,...pt(q),...pt(q+1),.011*k,red)
    }
  }
  for(const s of [-1,1]){
    h(.312,.062,.21*s,red);h(.319,.018,.226*s,brass)
  }
  h(.026,.33,.397,red);h(.019,.13,-.281,brass);h(.046,.064,-.344,brass)
  h(.064,.176,-.457,'#ee3422')
  g.ball(x,y-.312*k,z,.068*k,.059*k,.068*k,brass)
}
function moonGate06(g){
  const f=frame(g,6,51.58,Math.PI),{box:b,detail:d}=f
  const ink='#364458',grey='#607186',plaster='#f7f2df',wood='w#94472f'
  for(const [type,depth,c] of [['moonWall',.32,plaster],['moonRim',.435,ink],['moonLine',.456,grey]])
    d(type,0,1.59,0,5,5,depth,c)
  for(const s of [-1,1]){
    const x=s*4
    for(const [y,h] of [[.434,.864],[2.49,.82]])b(x,y,0,3.76,h,.316,plaster)
    for(const sign of [-1,1])b(x+sign*1.361,1.47,0,1.039,1.224,.316,plaster)
    for(const h of [.84,2.1])b(x,h,0,1.857,.084,.396,grey)
    for(const side of [-1,1])b(x+.836*side,1.47,0,.089,1.27,.396,grey)
    // 漏窗棂心为方胜纹，窗后可看梅枝。
    for(const t of [-1,1])for(let j=-2;j<=2;j++){
      const x0=Math.max(-.795,-.61+j*.57),x1=Math.min(.795,.61+j*.57)
      stem(f,x+x0,1.47+t*(x0-j*.57),0,x+x1,1.47+t*(x1-j*.57),0,.052,wood)
    }
    for(const x of [2.16,5.82]){
      b(s*x,1.46,0,.288,2.914,.48,plaster)
      b(s*x,.232,0,.345,.475,.548,grey)
    }
    b(s*3.65,.171,0,4.42,.333,.379,grey)
    b(s*3.68,.35,0,4.36,.064,.403,ink)
    silkLamp06(f,s*2.42,2.254,.488,1.12)
    b(s*2.42,2.86,.372,.081,.086,.754,wood)
    lampSites.push([6+s*2.42,51.1,3.54])
  }
  // 白墙两级跌落，压顶灰瓦两面出檐。
  for(const i of [-1,0,1]){
    const x=i*4.07,w=i?3.98:4.56,h=i?2.946:3.756
    b(x,h-.044,0,w,.158,.613,ink)
    for(const side of [-1,1]){
      b(x,h+.051,side*.164,w,.079,.465,ink,0,side*.39)
      b(x,h+.123,side*.164,w,.074,.452,snow,0,side*.39)
      const n=Math.floor(w/.17)
      for(let j=0;j<n;j++)d('tin',x+w*((j+.5)/n-.5),h-.033,side*.319,.144,.187,.144,grey,0,side*1.19)
    }
    b(x,h+.215,0,w+.072,.168,.181,ink)
    b(x,h+.327,0,w+.088,.081,.202,snow)
  }
}
function snowPavilion06(g){
  const red='w#a33324',rail='w#772b24',ink='#263448',jade='w#236563',brass='m#dea759'
  const f=frame(g,6,59.53,Math.PI),{box:b,detail:d}=f
  for(let j=0;j<3;j++){
    const y=.124*(j+1)
    b(0,y/2,2.34-.318*j,1.873,y,.356,'#7c8492')
    b(0,y,2.34-.318*j,1.898,.053,.349,'#b3adb0')
  }
  for(let i=0;i<6;i++){
    const a=i*tau/6,F=frame(g,6,59.53,Math.PI+a),B=F.box,D=F.detail
    if(i<3){
      B(0,.162,0,1.986,.337,3.442,'#687280')
      B(0,.353,0,2.053,.091,3.556,'#b6afb0')
    }
    const x=.881,z=1.526
    for(const [r,y,h,col] of [[.31,.483,.175,ink],[.341,.588,.066,'#919aaa'],[.193,1.762,2.35,red],[.216,.693,.084,brass],[.234,2.597,.102,brass]]){
      D('tin',x,y,z,r,h,r,col)
    }
    for(const [w,h,u,v,col] of [[.322,.134,2.73,1.51,jade],[.554,.104,2.857,1.63,red],[.716,.097,2.951,1.69,jade]])
      B(x,u,v,w,h,.345,col)
    for(const [h,y,col] of [[.186,2.676,rail],[.211,2.874,jade],[.025,2.982,brass],[.138,3.054,red]]){
      B(0,y,1.545,1.79,h,.22,col)
    }
    // 透空坐凳和回纹靠背，北侧留作入口。
    if(i){
      B(0,.801,1.519,1.746,.103,.431,red)
      B(0,1.226,1.609,1.786,.078,.108,rail)
      for(let j=-2;j<=2;j++){
        B(j*.332,.601,1.536,.069,.337,.202,rail)
        for(const k of [-1,1])B(j*.332+k*.118,1.006,1.604,.035,.358,.052,red)
        B(j*.332,1.08,1.604,.236,.041,.059,red)
      }
    }
    // 六角攒尖顶。底瓦、积雪、檐板、戗脊分别建模。
    for(const [dy,color] of [[-.116,rail],[.023,ink],[.122,snow]])D('pavilion',0,3.067+dy,0,4,4,4,color)
    const edge=(t,u,h)=>{const [x,y,z]=tile06(t,u);return [x,3.067+y+h,z]}
    for(let j=-12;j<12;j++){
      const u=j/12,v=(j+1)/12
      for(const [y,w,col] of [[-.113,.119,red],[-.045,.042,brass],[.034,.152,ink],[.131,.087,snow]])
        stem(F,...edge(1,u,y),...edge(1,v,y),w,col)
      if(j%2===0)stem(F,...edge(.674,u,-.135),...edge(1,u,-.135),.062,j%4?jade:red)
      const [X,Y,Z]=edge(1,u,.014)
      D('tin',X,Y,Z+.045,.106,.116,.106,'#46566e',0,Math.PI/2)
    }
    for(let j=0;j<15;j++){
      for(const [dy,w,col] of [[.14,.139,ink],[.238,.071,frost]])
        stem(F,...edge(j/15,1,dy),...edge((j+1)/15,1,dy),w,col)
    }
    stem(F,...edge(1,1,.141),1.447,3.87,2.518,.112,ink)
    F.ball(1.445,3.885,2.516,.121,.144,.119,brass)
    silkLamp06(F,1.132,2.48,1.961,.992)
    lampSites.push([6-2.23*Math.sin(a+Math.PI/6),59.53-2.23*Math.cos(a+Math.PI/6),3.08])
  }
  board06(f,23,0,2.841,1.709,1.246,.391)
  for(const [y,r,h,c] of [[4.733,.532,.096,ink],[4.828,.326,.12,jade],[4.906,.246,.064,brass]])d('tin',0,y,0,r,h,r,c)
  f.ball(0,5.046,0,.291,.297,.291,brass)
  f.cone(0,5.251,0,.078,.248,brass)
  lampSites.push([6,59.53,4.4])
}
function plum06(g,x,z,sign,k){
  // 主枝分段回折，花簇沿末梢两侧交错生长。
  const f=frame(g,x,z,0),bark='w#4d322d'
  function branch(A,B,r){
    stem(f,...A,...B,r,bark)
    f.ball(...B,r*1.29,r*1.33,r*1.29,bark)
    if(r>.052&&Math.abs(A[0]-B[0])>r*2.4)
      stem(f,A[0],A[1]+r*.57,A[2],B[0],B[1]+r*.57,B[2],r*.584,snow)
  }
  const root=[0,0,0],mid=[-.235*sign,.826*k,.046],fork=[.149*sign,1.516*k,0]
  branch(root,mid,.192);branch(mid,fork,.161)
  for(let j=0;j<7;j++){
    const a=j*2.4,L=.973+.432*Math.sin(j*5.21)
    const X=Math.cos(a)*L*sign,Z=Math.sin(a)*L*.737,Y=(j*.223+1.436)*k
    const base=j<2?mid:fork
    const knuckle=[X*.48,Y-.25,Z*.66],tip=[X,Y,Z]
    branch(base,knuckle,.092);branch(knuckle,tip,.064)
    for(let h=0;h<3;h++){
      const dx=Math.cos(a+h*2.7)*.59,dz=Math.sin(a+h*2.7)*.49
      const end=[X+dx,Y+.28+.22*h,Z+dz]
      branch(tip,end,.029)
      for(let n=0;n<5;n++){
        const u=.228+.195*n,bx=X+dx*u+.049*(n%2),by=Y+(end[1]-Y)*u,bz=Z+dz*u
        if(n%2){f.ball(bx,by,bz,.077,.092,.076,'#d52b49');continue}
        for(let p=0;p<5;p++){
          const ang=p*tau/5+j
          f.ball(bx+.046*Math.cos(ang),by+.046*Math.sin(ang),bz+.031*Math.cos(h+ang),.078,.083,.062,['#f65470','#fc8d92','#bc163f'][j%3])
        }
        f.ball(bx,by,bz-.037,.047,.043,.041,'#ffc470')
      }
    }
  }
  for(let j=0;j<6;j++){
    const a=j*2.37,x=.53*Math.cos(a),z=.57*Math.sin(a),h=.354+.263*Math.sin(a*2.43)
    f.ball(x,h*.29,z,.73,h,.62,'#6b7985');f.ball(x,h*.646,z,.671,h*.382,.58,snow)
  }
}
function snowGarden06(g){
  moonGate06(g)
  snowPavilion06(g)
  for(const side of [-1,1]){
    plum06(g,6+side*3.36,57.45+side*.33,side,side<0?1.08:.939)
    plum06(g,6+side*4.29,52.99,side,.81)
    for(let j=0;j<5;j++){
      const x=6+side*(1.73+1.96*(j%3)),z=64.19+Math.floor(j/3)*2.61+Math.sin(j*4+side)
      snowCedar(g,x,z,5.69+Math.cos(j*5.48+side)*1.66,j>2)
    }
    for(let j=0;j<2;j++){
      const x=6+side*3.08,z=53.32+j*3.46
      g.box(x,.374,z,.39,.708,.39,'#37434f')
      g.box(x,.59,z,.411,.369,.411,'+ffbc58')
      for(let k=0;k<4;k++)g.box(x+.209*Math.sign(Math.cos(.74+k*1.57)),.597,z+.209*Math.sign(Math.sin(.74+k*1.57)),.056,.397,.056,iron)
      g.box(x,.818,z,.503,.104,.503,iron);g.box(x,.893,z,.532,.064,.524,frost)
      lampSites.push([x,z,2.63])
    }
  }
  // 亭后是灰瓦粉墙，梅树和松枝从墙头探出。
  g.box(6,.811,62.21,11.86,1.72,.261,'#f8efdc')
  for(const [y,h,d,col] of [[.188,.41,.322,'#727785'],[1.67,.121,.524,'#30394c'],[1.765,.101,.545,frost]])
    g.box(6,y,62.21,11.93,h,d,col)
  for(let j=0;j<23;j++){
    const x=.5+j*.496,z=61.51+.186*Math.sin(7*j),h=.542+.413*Math.sin(j*2.347)
    g.ball(x,h*.31,z,1.26,h,.91,'#315743')
    g.ball(x,h*.697,z,1.074,h*.38,.79,snow)
  }
  for(let i=0;i<14;i++){
    const z=50.98+i*.432
    for(const side of [-1,1])g.box(6+side*1.04,.036,z,.12,.034,.423,'#566572')
    for(let j=-1;j<=1;j++)g.box(6+j*.643,.033,z,.633,.031,.421,(i+j)%3?'#939aa0':'#86909b')
  }
}
function gardenBell06(g,phase){
  const f=frame(g,6,59.53,Math.PI),gold='m#d39839'
  const a=Math.sin(phase*10)*Math.exp(-1.71*phase)*.586
  const point=t=>[Math.sin(a)*t,2.564-Math.cos(a)*t,1.68]
  const p=point(.24)
  stem(f,...point(0),...p,.026,gold)
  f.ball(...p,.217,.234,.217,gold)
  for(const [t,r,h,c] of [[.287,.232,.089,gold],[.327,.258,.028,'m#885126'],[.349,.285,.027,gold]])
    f.detail('tin',...point(t),r,h,r,c,Math.PI/2,a)
  stem(f,...point(.35),...point(1.28),.031,'#cf2723')
  for(const t of [.39,1.24,1.319])f.ball(...point(t),.081,.085,.081,gold)
  f.detail('tin',...point(1.429),.086,.203,.086,'#dc2b21',Math.PI/2,a)
}
