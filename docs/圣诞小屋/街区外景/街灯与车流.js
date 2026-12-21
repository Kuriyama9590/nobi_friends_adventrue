// 米制坐标，X 向东、Z 向南。铺地高度以门槛为零。
const crossings06=streetCycle(0).crossings,iron='#27374b',frost='#d6e5fa'
function strip(g,x1,z1,x2,z2,c='k#b5a596',y=.023){
  g.box((x1+x2)/2,y-.047,(z1+z2)/2,x2-x1,.094,z2-z1,c)
}
const lampSites=[]
function streetLamp(g,x,z,side=1,h=4.5){
  lampSites.push([x,z+.61*side,h])
  const b=g.box,d=g.detail
  d('tin',x,h/2,z,.115,h,.115,iron)
  d('tin',x,.35,z,.228,.72,.228,iron)
  for(const y of [.715,h-.44,h-.236])d('tin',x,y,z,.165,.063,.165,'m#ba9456')
  b(x,h-.31,z+side*.31,.095,.101,.786,iron)
  const Z=z+.61*side
  b(x,h-.46,Z,.068,.28,.069,iron)
  g.soft(x,h-.83,Z,.34,.62,.34,'+ffdc95')
  for(const i of [-1,1])for(const k of [-1,1])b(x+i*.16,h-.83,Z+k*.16,.033,.62,.033,iron)
  b(x,h-1.15,Z,.396,.073,.396,iron)
  g.cone(x,h-.432,Z,.381,.224,iron)
  g.cone(x,h-.387,Z,.356,.201,frost)
}
const walkways06=[[-101,21,99,25],[-101,28.6,99,32.6],[-66,-43,53,-39],[-20,-39,-16,-9],[36,-39,40,-9],[-36,-13,-16,-9],[36,-13,53,-9],[49,-9,53,21],[-66,-39,-62,21],[-36,-39,-29,21],[-62,-39,-36,21],[38,32.6,42,51],[53,32.6,57,51],[38,47,57,51],[-61,32.6,-57,50.6],[-45,32.6,-41,50.6],[-62,46.6,-28,50.6],[-39,50.6,-35,53.6],[4,32.6,8,55.6],[1.65,51,10.35,59.2]]
function districtGround(g){
  const {box:b}=g
  for(const rect of [[-174,-143,76,155],[91,-143,174,155],[76,-143,91,-48],[76,63,91,155]])strip(g,...rect,'#b6c6e4',-.137)
  for(const v of walkways06){
    strip(g,...v)
  }
  strip(g,-101,25,99,28.6,'d#435064',0)
  for(const side of [-1,1]){
    const z=26.8+side*1.8
    b(-1,.008,z-.117*side,200,.012,.062,'#e6e2c8')
    let start=-100
    for(const x of [...crossings06,101.05]){
      const end=x-2.05
      b((start+end)/2,.043,z+.072*side,end-start,.082,.14,'#848896')
      start=x+2.05
    }
    for(let i=-70;i<75;i+=6){
      b(i,.044,z+.183*side,.66,.02,.193,iron)
      for(let k=-2;k<=2;k++)b(i+k*.119,.057,z+.183*side,.026,.014,.18,'#84929b')
    }
  }
  lampSites.length=0
  for(let j=-6;j<7;j++){
    for(const side of [-1,1]){
      const x=j*12+(side<0?2:8)
      if(x===-70||x>=74||crossings06.some(a=>Math.abs(a-x)<3.42)||side===1&&[-52,-40,44].includes(x)||side===-1&&[14,-16].includes(x))continue
      streetLamp(g,x,26.8+side*2.23,-side)
    }
  }
  for(const x of crossings06){
    // 车沿 X 行驶，行人沿 Z 过街。白条横跨 3.54 米通行带，沿过街方向等距排列。
    for(let i=0;i<6;i++)b(x,.014,26.8+(i-2.5)*.56,3.54,.02,.28,'#fff8e7')
    b(x-3,.016,26.8,.26,.023,3.337,'#fff8e7')
    for(const side of [-1,1]){
      for(let j=-4;j<=4;j++){
        b(x+j*.393,.038,26.8+side*2.12,.362,.02,.346,'#f6bd4c')
        for(let n=-1;n<=1;n++)b(x+j*.393+n*.09,.054,26.8+side*2.12,.033,.013,.258,'#ec9f2f')
      }
      const X=x+side*2.25,Z=26.8+side*2.205
      g.detail('tin',X,1.51,Z,.115,3,.115,iron)
      g.soft(X,2.36,Z,.506,.941,.229,iron)
      for(const k of [-1,1]){
        g.soft(X+k*.088,2.949,Z,.107,.322,.105,iron)
        g.soft(X+k*.088,2.973,Z-side*.047,.052,.193,.028,'#dba28a')
      }
      for(const h of [2.151,2.564]){
        b(X,h,Z-side*.119,.431,.396,.025,'#0b1722')
        b(X,h+.201,Z-side*.162,.443,.026,.112,iron)
      }
      b(X,2.858,Z,.498,.075,.28,frost)
      for(const y of [.65,.91,1.17])b(X,y,Z,.123,.092,.123,'#f4ad39')
      g.soft(X,1.252,Z-side*.075,.17,.204,.133,'#ebb73b')
    }
    const sx=x+2.77
    g.detail('tin',sx,2.54,24.6,.17,5.08,.17,iron)
    b(sx,4.784,25.68,.112,.14,2.37,iron)
    b(sx,4.49,26.8,.15,.55,.121,iron)
    g.soft(sx,4.23,26.8,.327,.638,1.673,'#223342')
    g.soft(sx,4.578,26.8,.42,.086,1.706,frost)
    for(const i of [-1,0,1])b(sx-.22,4.48,26.8+i*.51,.316,.043,.445,iron)
  }
  for(const [x,z] of [[-75.1,24.54],[-56,29.1],[-45,29.1],[6.15,24.41],[15.79,24.41],[-35.55,14],[-35.55,1],[-35.55,-18],[-35.55,-34],[-19.6,-20],[-19.6,-34],[39.6,-17],[39.6,-30],[52.6,16],[52.6,0],[52.6,-10],[-40.6,47],[-59,47],[56.5,46]]){
    streetLamp(g,x,z,1,3.56)
  }
  // 侧巷的壁灯挂在墙上，入口小灯落在步道红线之外。
  for(const [x,z,dir] of [[-44.97,36,1],[-44.97,40,1],[-41.06,38,-1],[-41.06,44,-1],[52.03,38,1],[52.03,42,1],[42,40,-1]]){
    lampSites.push([x+dir*.32,z,3.14])
    b(x,2.36,z,.113,.924,.239,timber)
    b(x+.17*dir,2.718,z,.412,.086,.083,iron)
    lantern06(g,x+.345*dir,2.342,z,.746,false)
    b(x+.063*dir,1.245,z,.108,1.53,1.744,timber)
    b(x+.143*dir,1.26,z,.072,1.244,1.521,'+ffca81')
    for(const j of [-1,0,1])b(x+.203*dir,1.26,z+j*.396,.06,1.322,.042,cedar)
  }
  for(const x of [3.63,8.37])for(const z of [34.33,39.45,44.51,49.63]){
    b(x,.513,z,.292,1.01,.292,timber)
    b(x,.988,z,.265,.359,.265,'+ffdc86')
    b(x,1.197,z,.436,.097,.435,slate)
    b(x,1.273,z,.449,.081,.449,frost)
    lampSites.push([x,z,2.17])
  }
  for(let i=-4;i<=4;i++){
    const x=[-72,-61,-43,-27,-9,2,21,39,60][i+4],z=32.273
    g.detail('tin',x,3.79,z,.21,7.51,.21,'#6a6d78')
    b(x,7.04,z,.156,.136,1.58,iron)
    for(const h of [.8,1.15,1.5])b(x,h,z,.217,.134,.217,'#f7bc53')
    if(i===4)continue
    const gap=[-61,-43,-27,-9,2,21,39,60][i+4]-x
    for(let k=-1;k<=1;k++)for(let j=0;j<12;j++){
      const h=t=>7.24+.12*k-(.48+.14*k)*4*t*(1-t)
      const a=h(j/12),m=h((j+1)/12)
      b(x+(j+.5)*gap/12,(a+m)/2,z+k*.58,.028,.028,Math.hypot(gap/12,m-a)+.01,iron,1.571,-Math.atan2(m-a,gap/12))
    }
  }
}
function drawSignals(g,state){
  for(const x of state.crossings){
    for(const [i,color] of ['green','amber','red'].entries()){
      const lit=state.light===color
      g.detail('tin',x+2.58,4.23,26.29+i*.51,.424,.077,.424,lit?['+22ffc1','+ffbe27','+ff3323'][i]:['#12473b','#503826','#54232b'][i],-Math.PI/2,Math.PI/2)
    }
    for(const side of [-1,1])for(let j=0;j<2;j++){
      const f=frame(g,x+side*2.25,26.8+side*2.064,side>0?Math.PI:0)
      const y=2.563-j*.411,lit=state.walk===!!j,c=lit?(j?'+36ffbb':'+ff473d'):'#243541'
      const oval=(x,v,w,h,ink=c)=>f.ball(x,y+v,ink===c?0:.017,w,h,.022,ink)
      const line=(x,v,X,V,w)=>{stem(f,x,y+v,0,X,y+V,0,w,c);oval(X,V,w,w)}
      if(j){
        // 绿灯侧身起跳，长耳向后，前脚伸出。
        oval(.071,.039,.148,.129)
        line(.063,.073,-.039,.147,.042);line(.094,.08,.055,.16,.039)
        oval(-.023,-.039,.18,.129);oval(-.137,-.013,.059,.059)
        line(.013,-.052,.143,-.06,.04)
        line(-.029,-.071,-.128,-.144,.055)
        oval(.101,.05,.023,.027,'#122630')
      }else{
        oval(0,.022,.187,.137);oval(0,-.084,.144,.127)
        for(const k of [-1,1]){
          line(k*.037,.061,k*.058,.153,.051)
          oval(k*.066,-.149,.084,.045)
          oval(k*.041,.024,.021,.028,'#142531')
        }
      }
    }
  }
}
function car06(g,{x,z,id,speed}){
  const {soft:s,box:b,detail:d}=g,col=['#c74c38','#6da2a6','#f1ddaa','#354966'][Math.abs(id)%4]
  s(x,.62,z,3.58,.715,1.542,col);s(x-.192,1.148,z,2.345,.69,1.456,col)
  s(x-.18,1.524,z,2.215,.111,1.405,frost)
  for(const dir of [-1,1]){
    s(x+dir*1.77,.427,z,.085,.12,1.515,iron)
    s(x+dir*1.81,.54,z,.033,.178,.39,milk)
    s(x-.18+dir*1.17,1.185,z,.047,.457,1.295,'g#21374d')
    for(const j of [-1,1]){
      const X=x+dir*1.126,Z=z+j*.746
      d('tin',X,.33,Z,.635,.175,.635,'#15192a',0,1.571)
      d('tin',X,.33,Z+j*.093,.37,.033,.37,'m#b9b8a6',0,1.571)
      d('tin',X,.33,Z+j*.119,.151,.039,.151,iron,0,1.571)
      s(x-.181+dir*.55,1.184,z+j*.728,1.011,.461,.032,'g#1e304a')
      b(x-.426+dir*.55,.881,z+j*.785,.177,.039,.025,'m#eeeeec')
      s(x+dir*1.781,.747,z+j*.54,.066,.182,.312,dir>0?'+fff1b0':speed<.24?'+ff2822':'#932727')
    }
  }
  s(x+1.804,.737,z,.049,.164,.564,iron)
}
function traffic06(g,t,state){
  drawSignals(g,state)
  for(const car of state.cars){
    if(car.x<=99){car06(g,car);continue}
    const s=car.x-99,a=Math.min(Math.PI*.5,s/12)
    const Z=14.8+12*Math.cos(a)-Math.max(0,s-Math.PI*6)
    car06(frame(g,99+12*Math.sin(a),Z,a),{...car,x:0,z:0})
  }
}
