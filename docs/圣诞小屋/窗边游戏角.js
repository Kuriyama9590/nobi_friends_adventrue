// 点心台的杯盘、柜门、软凳与活动道具保持相对位置。
const snackShift=2.25
function snackSpace(g){
  const at=f=>(x,...rest)=>f(x+snackShift,...rest)
  return {box:at(g.box),soft:at(g.soft),ball:at(g.ball),cone:at(g.cone),
    detail:(id,x,...rest)=>g.detail(id,x+snackShift,...rest)}
}
const sofaSpots=[
  [2.012,.917,10.031,.14],[2.821,.917,10.031,-.14],
  [1.023,.662,10.597,.53],[3.865,.662,10.628,-.51],[3.118,.662,11.31,-.42]
]
function tvCorner(g){
  const {s,b,o}=kit(g),X=tvStand.x
  for(const [i,c] of ['#25495b','#efc685','#317875','#23676b'].entries())
    s(X,.466+i*.007,10.846,4.315-.125*i,.035,3.233-.127*i,'f'+c)
  for(let j=0;j<32;j++)for(const side of [-1,1]){
    b(X-2.029+.131*j,.465,10.846+side*1.657,.062,.023,.127,'f#f4dbb5')
    if(j%2===0)b(X-1.92+.128*j,.51,10.846+side*1.354,.079,.009,.079,'f#e7cc94',.785)
  }
  for(let j=0;j<3;j++)for(let k=0;k<4;k++){
    const x=X-1.6+k*1.057,z=10.2+j*.762
    for(let a=0;a<3;a++)s(x,.513,z,.029,.008,.364,'f#91bcb1',a*1.047)
    o(x,.515,z,.072,.009,.072,'f#faded3')
  }
  // 低靠背双人沙发，不压住后方脚凳。
  for(const x of [-.815,.815])for(const dz of [-.24,.24])s(X+x,.575,9.94+dz,.111,.139,.11,timber)
  s(X,.706,9.937,2.053,.23,.924,'f#852a36')
  s(X,1.012,9.571,2.085,.862,.27,'l#ad3142')
  for(const side of [-1,1]){
    s(X+side*.942,.932,9.998,.219,.512,.952,'l#b02f40')
    g.detail('cushion',X+side*.407,.849,10.002,.825,.175,.744,'l#df644c')
    g.detail('cushion',X+side*.406,1.19,9.699,.851,.249,.531,'l#c84844',0,1.415)
    for(const dx of [-.204,.204])o(X+side*.406+dx,1.207,9.83,.044,.039,.017,'#852636')
  }
  for(let i=2;i<5;i++){
    const [x,y,z,a]=sofaSpots[i],w=i===4?.509:.775
    g.detail('cushion',x,y-.07,z,w,.189,w*.926,'r'+['#efa547','#5088ad','#e47040'][i-2],a)
  }
  // 靠垫旁边的小木车。
  const x=1.19,z=11.49
  s(x,.611,z,.374,.116,.162,'p#e0653b')
  s(x,.711,z,.184,.129,.152,'p#f5c460')
  for(const side of [-1,1])for(const dx of [-.122,.122]){
    o(x+dx,.571,z+side*.083,.119,.12,.047,'#443347')
    o(x+dx,.571,z+side*.109,.048,.048,.014,milk)
  }
}
// 窗边三屉柜转向客厅，再接两组同款抽屉，柜背就是沙发隔断。
const nook={left:1.783,right:4.431,z:9.085,top:2.809}
function nookCabinet(g){
  const {s,o,b}=kit(g),{left:L,right:R,z,top}=nook
  const mid=(L+R)/2,w=R-L,oak='w#98502d',trim='w#ca8351',brass='m#efbd64'
  const edges=[.234,1.844,3.122,4.405]
  for(let k=0;k<3;k++){
    const x=(edges[k]+edges[k+1])/2,width=edges[k+1]-edges[k]
    s(x,1.036,8.92,width-.012,1.148,.856,'w'+cedar)
    for(let j=0;j<3;j++){
      const y=.697+.369*j
      s(x,y,8.465,width-.11,.318,.057,'w#c5885d')
      o(x,y,8.411,.105,.104,.116,gold)
    }
  }
  s(2.32,1.627,8.92,4.228,.066,.903,trim)
  flowerVase(g,.652,1.662,8.865)
  for(let i=0;i<4;i++)pictureBook(g,1.379,1.697+i*.071,8.91,.554,.071,.613,[pine,cherry,'#478493',slate][i],i*.094,i)
  for(const x of [L,R]){
    s(x,2.237,z,.104,1.204,.109,oak)
    o(x,top+.106,z,.149,.162,.149,brass)
  }
  s(mid,top,z,w+.226,.052,.05,brass)
  // 回折的一小段木格栅透光，也留出看电视的视线。
  for(const y of [.54,1.49,2.238])s(R,y,z+.569,.126,.087,1.246,oak)
  for(let j=0;j<8;j++){
    const Z=z+.148*j+.094
    s(R,1.38,Z,.071,1.668,.065,trim)
    if(j<7)b(R,1.005,Z+.074,.038,.879,.096,'w#96512f')
  }
  s(R,1.368,z+1.153,.11,1.796,.115,oak)
  o(R,2.304,z+1.153,.141,.149,.141,brass)
  // 两面都能看到的松枝、暖灯和一颗悬挂的小星。
  for(const sign of [-1,1]){
    const Z=z+.146*sign
    garland(o,L,Z,top+.046,w,32,2)
    b(mid,top-.112,Z,.016,.277,.016,brass)
    star(o,mid,top-.31,Z,.141)
  }
}
function nookCurtains(g,closed){
  const {left:L,right:R,z,top}=nook
  const w=.356+closed*((R-L)/2-.356)
  for(const side of [-1,1]){
    const x=(side<0?L:R)-side*w*.5
    g.detail('nookLinen',x,2.229,z,w,1.046,.225,'t#236658')
    for(let j=0;j<=6;j++)
      g.detail('ring',x+(j/6-.5)*w*.965,top-.026,z,.106,.018,.117,'m#f4c472',1.571,1.571)
  }
}
function snackTray(g){
  const {s,o}=kit(g),d=g.detail
  // 红白条纹爆米花桶，焦糖和原味混装。
  const x=6.913,z=11.821
  d('tin',x,1.552,z,.36,.394,.36,'#fff4d8')
  for(let k=0;k<12;k++){
    const a=k*Math.PI/6
    s(x+.177*Math.sin(a),1.551,z+.177*Math.cos(a),.047,.376,.012,'#c53530',a)
  }
  d('ring',x,1.752,z,.388,.025,.388,'#ffeac1')
  for(let k=0;k<42;k++){
    const a=k*2.4,r=Math.sqrt(k/42)*.165
    o(x+Math.sin(a)*r,1.824-.49*r+.017*Math.sin(k),z+Math.cos(a)*r,.083,.077,.079,k%4?'#fff2c4':'#df954d')
  }
  d('plate',6.798,1.406,12.416,.65,.069,.482,'c#ffeac1')
  for(let j=0;j<3;j++){
    const X=6.616+j*.175
    s(X,1.477,12.416,.154,.099,.265,'#8d4227',-.14)
    s(X,1.533,12.416,.156,.026,.258,'#fff2c8',-.14)
    o(X,1.582,12.422,.086,.081,.083,'g#cb2729')
    o(X+.016,1.621,12.419,.055,.019,.031,pine)
  }
  for(let j=0;j<5;j++){
    const a=j*2.41,X=4.444+.214*Math.sin(a),Z=12.045+.306*Math.cos(a)
    const c=['#cb3549','#e9ab43','#218a75'][j%3]
    o(X,1.404,Z,.171,.092,.103,'g'+c,a)
    for(const side of [-1,1])s(X+side*Math.cos(a)*.099,1.404,Z-side*Math.sin(a)*.099,.059,.067,.103,c,a,.66*side)
  }
}

const drinkRack={x:5.29,z:12.852}
const sodaPaint=['#ab5439','#457da9','#f68c26']
function sodaCan(g,x,y,z,i){
  const c=sodaPaint[i],d=g.detail
  d('tin',x,y,z,.142,.254,.142,'g'+c)
  for(const side of [-1,1])d('tin',x,y+.127*side,z,.14,.018,.14,'m#f5e1b1')
  d('tin',x,y-.026,z,.145,.082,.145,'#fff0d0')
  g.ball(x,y-.023,z-.072,.054,.056,.012,c)
  d('ring',x,y+.137,z-.016,.042,.006,.067,'m#836055')
}
function vendingMachine(g){
  const {s,o}=kit(g),{x,z}=drinkRack
  s(x,.533,z,1.15,.167,.774,'#463638')
  s(x,1.548,z,1.318,1.901,.836,'p#b32c37')
  s(x,1.952,z-.426,1.189,.923,.072,'#ffe0a3')
  s(x,1.954,z-.472,1.073,.843,.051,'#692f38')
  for(let k=0;k<2;k++){
    const y=1.722+.402*k
    s(x,y+.16,z-.561,1.099,.029,.19,'+fff2b9')
    s(x,y-.151,z-.557,1.085,.034,.179,'#f7d58f')
    for(let j=0;j<6;j++)sodaCan(g,x+(j-2.5)*.17,y,z-.566,Math.floor(j/2))
  }
  for(let j=0;j<3;j++){
    const X=x+(j-1)*.362
    s(X,1.401,z-.437,.281,.101,.071,'#47232d')
    s(X,1.403,z-.481,.214,.067,.038,sodaPaint[j])
    o(X+.071,1.409,z-.506,.023,.022,.017,'+ffeb96')
  }
  s(x,1.009,z-.431,.909,.462,.063,'m#e8ae57')
  s(x,1.012,z-.471,.83,.393,.042,'#331f30')
  s(x,.827,z-.577,.881,.055,.209,'#632a31')
  for(const side of [-1,1]){
    for(let j=0;j<5;j++)o(x+side*.549,.836+j*.084,z-.422,.033,.033,.018,'+ffce75')
    o(x+side*.164,2.546,z,.307,.166,.198,'l#138369',side*.48)
  }
  o(x,2.554,z,.221,.2,.219,'g#e34230')
}

// 电视画面和角色都读取同一条可拖动的时间轴。两人的起跳相差一点。
function sofaCast(g,add,t){
  const lead=sofaReplay(t),second=sofaReplay(t-.28)
  const win=second.finishAge
  const cheer=(age,delay,width)=>storyArc(age,delay,delay+width)
  for(const [id,[x,y,z,yaw]] of sofaSpots.entries()){
    if(id<2){
      const r=id?lead:second,dir=id?-1:1
      const hit=cheer(r.jumpAge,0,.29),air=cheer(r.jumpAge,0,1.06)
      const land=r.status==='won'?0:cheer(r.landAge,0,.35)
      const glance=storyBand(t,.16,.45,1.06,1.62)+storyBand(win,.38,.69,1.27,1.62)
      const happy=cheer(win,id*.16,.55)+cheer(win,.61+id*.16,.52)
      const press=hit+.22*Math.max(0,Math.sin(14*t+id))
      const actor=add(id,x,y+.057*happy+.018*hit-.011*land,z,yaw,{
        sit:true,cup:.44,lift:2+3*hit+3*air-3*land+3*happy,
        pitch:.036-.104*air+.091*land,roll:dir*(.096*Math.sin(t*3+id)*air+.077*glance+.096*happy),
        look:dir*glance*.4,step:.52*Math.sin(8*t+id),
        face:win<4?'laugh':air>.69?'wow':land>.18||glance>.4?'beam':'smile'
      },y)
      const l=palm(actor,-1),rgt=palm(actor,1)
      joypad(g,id,l.map((n,k)=>(n+rgt[k])*.5),yaw,.28-.134*hit+.125*land,press)
      continue
    }
    const lag=[0,0,.12,.25,.045][id]
    const peak=cheer(lead.jumpAge,lag+.24,.54)
    const clap=win<4?0:cheer(lead.landAge,lag,.33)+.81*cheer(lead.landAge,lag+.341,.3)
    const bell=win<4?0:cheer(lead.bellAge,lag,.46)
    const victory=cheer(win,lag,.56)+cheer(win,lag+.59,.52)+cheer(win,lag+1.15,.62)
    const jump=Math.max(victory,peak*(id===3?.41:.85),bell*.5)
    const toward=(id===2?1:-1)*.205*storyBand(win,.4,.72,1.4,1.77)
    add(id,x,y+jump*(id===4?.211:.121),z,yaw+toward,{
      sit:true,face:win<4||clap>.42?'laugh':peak>.45?'wow':bell>.36?'beam':'smile',
      cup:.33+.57*clap-.14*jump,lift:2+13*jump+4*clap,
      step:jump*Math.sin(11*t+id),roll:(.049+.136*jump)*Math.sin(4*t+id),
      pitch:-.084*peak+.063*clap
    },y)
  }
}
