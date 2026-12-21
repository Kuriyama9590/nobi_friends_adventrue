// 各处小物共用世界坐标。镜头为目标点、距离、水平角和俯角，离开活动时由页面还原原镜头。
const yarnPath=[[5.551,.699,5.616],[6.218,.699,5.634],[5.521,.699,5.591],[5.927,.773,4.906]]
function winterDays(){
  const tasks=[]
  function add(id,place,name,mode,views,point,cam,steps,finish){
    tasks.push({id,place,name,mode,views,point,cam,steps,finish})
  }
  add('soup','厨房','胡萝卜浓汤',12,[1,12],[14,1.91,4.9],[14.17,1.86,4.73,3.34,26,20],
    ['把胡萝卜切片','倒进小锅','用木勺搅一搅','盛到五只碗里'],'一锅热汤分好啦，去壁炉边的小圆桌开饭吧。')
  add('icing','厨房','装饰姜饼',12,[12],[15.96,1.76,5],[15.95,1.8,4.94,2.87,17,27],
    ['挤一圈糖霜','点上莓果','撒上星星糖'],'六块饼干，最后一块留给谁呢？')
  add('wash','厨房','洗碗',12,[12],[14.57,1.96,.84],[14.53,1.82,1.06,3.16,-64,26],
    ['打些泡沫','打开水龙头','关水，放上沥水架'],'架子上多了一排干干净净的盘子。')
  add('tea','点心台','热可可',13,[1,13],[4.89+snackShift,1.67,11.6],[4.95+snackShift,1.62,11.54,3.03,36,19],
    ['倒热可可','加棉花糖','插一根拐杖糖'],'杯沿挂着一根红白相间的拐杖糖。')
  add('yarn','客厅','扒拉毛线球',4,[1,4],[5.75,.88,5.65],[5.86,.88,5.53,3.55,-4,23],
    ['拨给 Banban','滚回诺比身边','一起推回篮子'],'还有一截线头露在外面呢。')
  add('gift','客厅','拆礼物',4,[1,4],[8.429,1.1,3.78],[8.519,.99,3.68,3.47,13,19],
    ['扯开蝴蝶结','掀开盒盖','拨动八音盒'],'小松树转起来了，金星也跟着转。')
  add('sweep','客厅','扫饼干屑',4,[1,4],[2.57,.84,6.79],[2.74,.8,6.78,3.24,32,28],
    ['把碎屑扫成堆','扫进簸箕','倒进纸篓'],'连沙发旁那一小块也扫干净了。')
  add('quilt','卧室','叠被子',10,[2,10],[6,4.79,3.52],[6,4.77,3.42,4.18,-17,27],
    ['折起被角','叠好五床被子','摆好枕头'],'五床被子叠好了，枕头也排成一排。')
  add('train','游戏室','发条小火车',11,[2,11],[12.25,4.55,6.89],[12.99,4.49,6.91,4.83,-4,32],
    ['拧紧发条','推一把小车','到站，卸礼盒'],'小火车载来的礼物已经卸在站台了。')
  add('foam','浴室','泡泡浴',6,[2,6],[18,5.07,3.03],[18,5.02,2.59,3.55,7,30],
    ['搓出一捧泡泡','吹高一点','泼水冲干净'],'泡泡散了，水面还在轻轻晃。')
  add('duck','温泉','小黄鸭漂流',7,[3,7],[17.34,.79,-4.62],[17.44,.83,-5.01,5.32,-9,27],
    ['放下小黄鸭','拨给另一边','放下两只小鸭'],'三只小鸭排成了一队。')
  add('bloom','后院','雪里山茶',3,[3,5],[9.24,.75,-2.99],[8.997,.646,-3.29,3.83,150,23],
    ['拂去枝头的雪','掸净花瓣','挂一串小灯'],'雪底下藏着一丛红山茶。')
  add('light','前庭','雪灯笼',0,[0],[7.82,.68,17.32],[7.95,.63,17.28,4.28,9,18],
    ['滚一个雪球','挖个小洞','点亮雪灯'],'从院门一路亮到长凳边了。')
  add('wrap','便利店','打包伴手礼',9,[9,8],[8.75,1,27.9],[8.544,.849,27.88,3.79,199,21],
    ['装进橘子','放一袋松饼','系上丝带带回家'],'礼篮已经带回家，放在点心台右边了。')
  const progress=createDailyProgress(Object.fromEntries(tasks.map(t=>[t.id,t.steps])))
  const active={task:null,time:-10}
  return {tasks,progress,active}
}

// 活动家具。固定件只上传一次，能拿起的物件和接触阴影随动作重绘。
function kitchenFinish(g){
  const {s,b,o}=kit(g)
  const jade='#30786c',cream='#fbe2ba'
  b(15.59,2.04,.161,6.79,.95,.047,'#efe5cd')
  for(let i=0;i<24;i++)for(let j=0;j<4;j++){
    const x=12.35+i*.282,y=1.701+j*.227
    b(x,y,.19,.27,.214,.036,['#62968d','#4c847d','#74a296'][(i*3+j+i%5)%3])
    if(j===2&&i%3===1) b(x,y,.212,.084,.084,.013,cream,Math.PI/2,.785)
  }
  for(let k=0;k<6;k++){
    const x=12.8+1.14*k
    s(x,2.922,.788,.754,.52,.037,'#945334')
    for(let j=0;j<3;j++)b(x-.243+j*.242,2.924,.811,.224,.466,.017,'w#d78b54')
    cabinetPull(g,x,2.75,.842,.263)
    s(x,2.461,.637,1.11,.041,.101,'+ffde89')
    s(x,.89,1.19,.978,.628,.039,jade)
    s(x,.891,1.216,.909,.562,.027,'p#719887')
  }
  for(const x of [16.34,17.09]){
    o(x,1.648,.75,.43,.025,.43,'#8b6353')
    o(x,1.659,.75,.357,.016,.357,slate)
  }
  // 有沿的水槽、挂钩、擦手巾与三层沥水架
  for(const z of [.402,1.089])s(14.53,1.624,z,1.27,.078,.054,'#9cb6bd')
  for(const x of [13.924,15.143])s(x,1.624,.745,.055,.078,.714,'#9cb6bd')
  for(let j=0;j<5;j++)s(13.134+j*.143,1.659,.731,.035,.154,.566,cedar)
  for(const z of [.484,.971])s(13.424,1.617,z,.762,.074,.061,timber)
  s(14.163,1.03,1.276,.383,.429,.071,'r'+milk)
  for(let i=0;i<3;i++)b(14.164,.87+i*.044,1.314,.38,.021,.012,cherry)
  for(const x of [13.723,14.81]){
    for(let j=0;j<3;j++){
      const y=.639+j*.301
      s(x,y,5.757,1.004,.275,.061,'w#bc794c')
      s(x,y,5.799,.897,.212,.045,'w#985235')
      cabinetPull(g,x,y,5.839,.321)
    }
  }
  s(16.11,1.148,5.881,.929,.058,.093,'#ddae76')
  for(let j=0;j<4;j++)b(16.11,.768+j*.061,5.829,.757,.017,.016,'+ffa850')
  // 踏凳背靠岛台，低一级的踏板朝走道
  function step(x,z,dir){
    for(const a of [-1,1])for(const d of [-1,1])s(x+a*.348,.934,z+d*.242,.077,.964,.082,timber)
    s(x,1.387,z,.863,.093,.659,cedar)
    for(let j=0;j<2;j++){
      const y=1.11-j*.315
      s(x,y,z+dir*(.421+.213*j),.821,.082,.257,cedar)
      for(const a of [-1,1])b(x+a*.348,(.45+y)/2,z+dir*(.421+.213*j),.07,y-.45,.073,timber)
    }
  }
  step(14.21,4.089,-1);step(15.96,4.089,-1);step(14.555,1.68,1)
  s(14.862,1.614,5.038,.74,.045,.852,'w#cb8854')
  for(let i=0;i<4;i++)s(14.646+i*.146,1.639,5.039,.013,.006,.795,'#ac6841')
  s(14,1.626,4.93,.875,.067,.84,slate)
  s(14,1.669,4.93,.744,.029,.72,'#ac6542')
  // 墙边的玻璃果酱罐、烤盘隔热垫和干果碗
  for(let i=0;i<3;i++){
    const x=16.704,z=4.727+.324*i
    g.detail('jam',x,1.723,z,.254,.294,.251,'g'+[cherry,jade,'#d2843d'][i])
    g.detail('tin',x,1.735,z,.254,.085,.254,cream)
    g.detail('tin',x,1.879,z,.219,.053,.219,'m'+gold)
  }
  s(13.95,.468,2.645,2.989,.032,.56,jade)
  for(let i=0;i<15;i++)b(12.6+i*.191,.489,2.645,.032,.011,.543,cream)
}

// 可见楼层才提交小物。动作时间跟随场景时钟，暂停后仍可分步看摆放。
function playDay(g,day,mode,t,cast,pose,occupied,upper,full,detail=-1){
  const {s,o,b,c}=kit(g)
  day.vapor=[];day.shadows=[];day.bubbles=[]
  const {active,progress}=day,id=active.task?.id
  const story=active.task?.duration
  // 放映期间只借用道具状态，离开即恢复玩家的摆盘和进度。
  const step=key=>{
    if(!story)return progress.step(key)
    if(key!=='soup')return 0
    if(id==='cook')return t<3.05?0:t<4?2:3
    return progress.step(key)
  }
  const elapsed=Math.max(0,t-active.time)
  const u=Math.min(1,elapsed/.74),ease=u*u*(3-2*u),paw=Math.sin(u*Math.PI)
  const room=!full&&!upper,show=!pose||mode!==1&&mode!==4
  const cream='#fff5d6',orange='#ee7125',blue='#428c9c'
  function actor(n,x,y,z,yaw,reach=0){
    const hop=paw*.037
    cast.push({id:n,x,y:y+hop,z,yaw,reach:Math.max(reach,paw)})
    const w=n===4?.37:n===3?.57:.787
    day.shadows.push([x,y+.004,z,w,w*.832,yaw])
  }
  function steam(x,y,z){
    day.vapor.push([x,y,z])
  }
  function berry(x,y,z){
    o(x,y,z,.099,.094,.096,cherry)
    o(x-.02,y+.044,z,.061,.034,.038,pine)
  }
  function sparkle(x,y,z,r){
    for(let i=0;i<6;i++){
      const a=t*.4+i*2.4,v=(t*.49+i*.17)%1,d=.063*Math.sin(v*3.14)
      if(d<.004)continue
      const X=x+r*Math.sin(a),Z=z+r*Math.cos(a),Y=y+.28*v
      s(X,Y,Z,d,.017,.02,'+ffe482');s(X,Y,Z,.017,d*1.5,.02,'+fff9c5')
    }
  }
  function basket(x,y,z){
    const d=g.detail,X=.711,H=.347,Z=.567
    d('tin',x,y+.024,z,.546,.042,.438,'k#935a30')
    d('coil',x,y+H/2,z,X,H,Z,'k#cd8c48')
    d('warp',x,y+H/2,z,X,H,Z,'k#b07840')
    d('weft',x,y+H/2,z,X,H,Z,'k#d49b5a')
    d('binding',x,y+H/2,z,X,H,Z,'k#e4b274')
    d('hoop',x,y+H/2,z,X,H,Z,'k#c98a44')
    for(const a of [-1,1]){
      d('ring',x+a*.331,y+.311,z,.043,.048,.048,'m#b98236',0,1.57)
      o(x+a*.337,y+.296,z,.029,.034,.039,'m#c69344')
    }
  }
  function parcel(x,y,z){
    const n=step('wrap')
    basket(x,y,z)
    if(n)for(let i=-1;i<=1;i++)o(x+i*.173,y+.308,z-.101,.167,.17,.167,orange)
    if(n>1)s(x,y+.357,z+.081,.334,.262,.177,cream,.14)
    if(n===3){
      s(x,y+.249,z,.069,.503,.545,cherry)
      for(const d of [-1,1])o(x+d*.086,y+.537,z+.131,.227,.137,.116,cherry)
    }
  }
  function suds(x,y,z,r,n){
    for(let j=0;j<n;j++){
      const a=j*2.4,q=Math.sqrt(j/n)*r,d=.07+.065*(1-j%4*.22)
      const X=x+Math.sin(a)*q,Y=y+.08*(1-q/r)+.016*Math.cos(j+t*3),Z=z+Math.cos(a)*q*.89
      o(X,Y,Z,d,d,d,j%2?'g#d4f6fb':'g#cef0ec')
      o(X-.017,Y+.031,Z+.027,d*.44,d*.42,d*.46,'+ffffff')
    }
  }
  if(room){
    const n=step('soup'),m=step('icing'),w=step('wash')
    if(mode===12&&!story){
      if(id==='wash')actor(1,14.631,1.437,1.508,-2.391,.58)
      else{
        if(id==='soup'&&n<4){
          const pose=ladlePose(n===3?t:0,n===3)
          s(14.26,1.669,4.136,.727,.468,.568,'w#cd8f53')
          cast.push({...pose.cook,story:true,pitch:.11,face:n===3?'beam':'smile'})
          soupLadle(g,pose)
        }else actor(1,14.363,1.437,4.197,-.31,.1)
        actor(2,15.937,1.437,4.215,.075,id==='icing'?.72:0)
      }
    }
    // 珐琅锅、滚刀胡萝卜、小木勺
    const pot='#bc3632'
    g.detail('pot',14,1.81,4.93,.661,.278,.661,'g'+pot)
    for(const d of [-1,1])s(14+d*.377,1.891,4.93,.199,.066,.138,pot)
    g.detail('ring',14,1.938,4.93,.67,.028,.669,'m#e3af62')
    if(n<4)o(14,1.902,4.93,.61,.057,.61,n>=2?'g#f7a638':'g#b66335')
    if(n<2&&id!=='cook'){
      if(!n)o(14.85,1.727,5.071,.19,.187,.506,orange,.32)
      else for(let i=0;i<6;i++)o(14.729+.247*(i%2),1.69,4.784+.234*Math.floor(i/2),.188,.089,.187,orange)
      for(let k=-1;k<=1;k++)o(14.812+k*.069,1.744,4.791,.076,.077,.203,pine,-.45*k)
    }
    if(n===2||n===3){
      for(let j=0;j<6;j++){
        const a=j*1.047+(n===3?t*2:0)
        o(14+.196*Math.sin(a),1.935,4.93+.19*Math.cos(a),.106,.046,.093,j%2?orange:pine)
      }
      steam(14,2.02,4.939)
    }
    // 合影、翻相册和贴脸和好需要同一块地毯。聚餐分镜自己绘制桌凳和手上的碗。
    if(show&&id!=='makeup'&&id!=='dinner')supperTable(g,n===4)
    s(15.902,1.624,5.047,1.176,.059,.845,timber)
    for(let i=0;i<6;i++){
      const x=15.524+.379*(i%3),z=4.852+.394*Math.floor(i/3)
      ginger(g,x,1.694,z,.165,i)
      if(m)for(let j=0;j<10;j++){
        const a=j*tau/10
        o(x+.111*Math.sin(a),1.734,z+.11*Math.cos(a),.064,.039,.064,cream)
      }
      if(m>1)berry(x,1.763,z)
      if(m===3)for(let k=0;k<5;k++){
        const a=k*tau/5
        o(x+.052*Math.sin(a),1.796,z+.053*Math.cos(a),.065,.038,.067,'+ffdc6e')
      }
    }
    if(id==='icing'&&m===3)sparkle(15.94,1.81,5.04,.416)
    for(let j=0;j<3;j++){
      if(w===3)g.detail('plate',13.215+j*.143,1.843,.743,.466,.061,.466,'c'+milk,1.57,1.57)
      else g.detail('plate',14.494,1.642+j*.041,.766,.477,.057,.466,'c'+milk)
    }
    if(!w)for(let j=0;j<4;j++)o(14.389+.077*j,1.746,.76+.075*Math.sin(j*2),.084,.022,.067,cedar)
    if(w===1||w===2)suds(14.51,1.752,.776,w===1?.379:.166,w===1?34:8)
    if(w===2)s(14.53,1.924,.896,.048,.399,.058,'+8ee8f6')
    if(w===3&&id==='wash')sparkle(13.391,1.939,.79,.22)
    function cocoa(g){
      const {s,o}=kit(g)
      const tea=step('tea')
      s(4.974,1.165,10.82,.72,.16,.54,'#d8a058')
      if(mode===13&&!story)actor(0,5.065+snackShift,1.251,10.933,-.14,.56)
      g.detail('plate',4.776,1.404,11.551,.466,.066,.466,'c'+cream)
      g.detail('cup',4.775,1.564,11.543,.326,.312,.327,'g#b41f2c')
      g.detail('ring',4.775,1.709,11.543,.331,.015,.331,'m#f0c774')
      g.detail('handle',4.631,1.584,11.543,.218,.197,.036,'g#b41f2c',Math.PI)
      if(tea)o(4.775,1.685,11.543,.294,.03,.294,'g#562823')
      blossom(o,4.777,1.567,11.712,.042,cream)
      if(tea)steam(4.775+snackShift,1.73,11.55)
      if(tea>1)for(let j=0;j<3;j++)s(4.703+j*.068,1.755,11.518+.075*Math.sin(j*3.75),.078,.074,.078,milk,j)
      if(tea>2)for(let j=0;j<12;j++){
        const a=Math.max(0,j-6)*Math.PI/6
        o(4.848+.063*(1-Math.cos(a)),1.728+.032*Math.min(j,6)+.063*Math.sin(a),11.575,.045,.048,.045,j%2?cherry:cream)
      }
    }
    cocoa(snackSpace(g))
    if(step('wrap')===3)parcel(7.609+snackShift,1.365,11.961)
  }
  if(room&&show&&id!=='ski'){
    const n=step('yarn'),m=step('gift'),w=step('sweep')
    basket(5.92,.526,4.916)
    day.shadows.push([5.92,.531,4.916,.986,.756,0])
    const drag=id==='yarn'&&day.pull!=null
    const mix=drag?day.pull:id==='yarn'&&n?ease:1
    const end=drag?n+1:n
    const [x,y,z]=yarnPath[end].map((q,i)=>q*mix+yarnPath[Math.max(0,end-1)][i]*(1-mix))
    if((mode===4||mode===1)&&(id||detail!==2)){
      if(!id||id==='yarn'){
        actor(0,5.125,.534,5.462,1.024,1-mix)
        actor(3,6.601,.534,5.515,-1.056,n===1?.72:0)
      }
      if(!id||id==='gift')actor(2,9.115,.452,3.849,-.712,.371)
      if(!id||id==='sweep')actor(1,2.65,.456,6.364,.21,.51)
      if(!id)actor(4,6.578,.526,4.676,.123)
    }
    const h=y+(end===3?.234:.051)*Math.sin(Math.PI*mix)
    day.shadows.push([x,.532,z,.49,.482,0])
    o(x,h,z,.353,.349,.353,'f#3a9b9d')
    g.detail('wool',x,h,z,.353,.353,.353,'f#70c6bd',.56,3*mix)
    for(let i=0;i<98;i++){
      const q=i/98
      o(x+q*(6.04-x)+.086*Math.sin(q*7),.533,z+q*(4.601-z),.021,.017,.025,'#7bc2ae')
    }
    // 盒盖向左滑落，里面露出一棵旋转的小树
    s(8.443,.666,3.836,.626,.425,.581,'#277e72')
    s(8.443,.882,3.836,.601,.053,.559,timber)
    s(8.443,.697,4.133,.087,.415,.025,gold)
    const open=m<2?0:id==='gift'&&m===2?ease:1
    s(8.443-.664*open,.938-.407*open+.332*Math.sin(open*3.14),3.839,.679,.123,.628,'#46ab97',open*.36)
    for(const d of [-1,1])o((m?8.593:8.443)+d*.099,m?.509:1.046,m?4.309:3.84,.22,.142,.116,gold,d*.34)
    if(m>1){
      o(8.443,.924,3.84,.441,.082,.441,gold)
      c(8.443,1.139,3.84,.196,.409,pine)
      for(let j=0;j<8;j++){
        const a=j*2.4+(m===3?t*2:0),r=.197-j*.018
        o(8.443+r*Math.sin(a),.984+j*.034,3.84+r*Math.cos(a),.066,.063,.069,j%2?cherry:'+ffe176')
      }
      star(o,8.443,1.362,3.84,.082)
      if(m===3)sparkle(8.439,1.124,3.836,.257)
    }
    const dx=w===2?2.469:2.753,dz=w===2?7.236:6.788
    s(2.455,.485,7.242,.418,.026,.421,'m'+blue)
    for(const dx of [-.201,.201])s(2.455+dx,.533,7.242,.019,.081,.416,'m'+blue)
    s(2.455,.536,7.441,.413,.097,.022,'m'+blue)
    s(2.439,.561,7.473,.148,.062,.234,pine)
    for(let j=0;j<12&&w<3;j++){
      const r=w?.113:.387
      o(dx+r*Math.sin(j*2),w===2?.574:.481,dz+r*Math.cos(j*3),.073,.055,.076,j%2?gold:timber)
    }
    const yaw=-.46+(id==='sweep'?paw*1.22:0)
    const X=2.633+Math.sin(yaw)*.38,Z=6.379+Math.cos(yaw)*.38
    s(X,.591,Z,.305,.065,.076,'w#b4763e',yaw)
    for(let i=-8;i<=8;i++)s(X+i*.016*Math.cos(yaw),.515,Z-i*.016*Math.sin(yaw),.014,.106,.067,i%2?'f#e6b05a':'f#b68138',yaw)
    s(X-.012*Math.sin(yaw),.702,Z-.012*Math.cos(yaw),.043,.298,.047,cedar,yaw,-.101)
    wickerBin(g,1.946,.452,7.381,.494,.462,.494)
    if(w===3)for(let i=0;i<12;i++)o(1.953+Math.sin(i)*.1,.514,7.381+.119*Math.cos(i),.061,.048,.057,gold)
  }
  if(upper){
    const n=step('quilt'),m=step('train')
    for(let i=0;i<5;i++){
      const x=2.8+1.6*i,col=['#c65345','#418493','#da9963','#e3ba56','#599765'][i]
      const folds=n>=2?3:n?2:1,depth=1.792/folds
      for(let j=0;j<folds;j++){
        const z=2.16+depth*.5,y=4.42+j*.19
        g.detail('cushion',x,y,z,1.306,.224,depth,'r'+col)
        if(j===folds-1){
          g.detail('cushion',x,y+.076,z-depth*.316,1.242,.094,.194,'l'+cream)
          for(let k=-1;k<=1;k++)o(x+k*.33,y+.117,z+.111,.099,.018,.097,gold)
        }
      }
      g.detail('cushion',x,n===3?5.024:4.45,n===3?2.51:1.798,1.017,.212,.58,'l#fff6d4')
    }
    if(mode===10)actor(2,6.29,n?4.371:4.542,n?3.249:3.568,n===3?-.39:-1.322,.4)
    const k=m===2?.5-.5*Math.cos(elapsed*2):m===3?1:0
    if(mode===11)actor(4,13.24+2.004*k,4.054,6.926,-.826,.5)
    for(let j=0;j<4;j++){
      const x=11.113+j*.556+2.004*k
      toyCar(g,x,j,k*20)
      if(!j&&m===2)steam(x-.133,4.746,6.92)
      if(j===1&&m)for(const d of [-1,1])o(x+d*.084,4.668,6.92,.163,.196,.084,gold)
      if(j===2){
        const X=m===3?13.317:x,Y=m===3?4.22:4.437,Z=m===3?7.456:6.92
        s(X,Y,Z,.325,.325,.317,cherry);s(X,Y,Z,.064,.341,.331,gold)
      }
    }
  }
  if(upper&&occupied[0]){
    const n=step('foam')
    if(n===1||n===2){
      for(const dx of [-.46,.43])suds(18+dx,4.814,2.796,.296,25)
      if(n===2)for(let j=0;j<15;j++){
        const a=t+j*2.4,v=(t*.31+j*.132)%1
        const x=18+1.11*Math.sin(a),y=4.88+v*1.28,z=2.55+.513*Math.cos(a),r=.091+.053*Math.cos(j)
        day.bubbles.push([x,y,z,r*1.37])
      }
    }
  }
  if(full||mode===5){
    const n=step('duck')
    if(n&&occupied[1])for(let j=0;j<(n===3?3:1);j++){
      const x=17.45+(n===1?-.794:n===2?.774:.38-j*.321)+.077*Math.cos(t),y=.579+.018*Math.sin(t*4+j),z=-4.858+.182*Math.sin(t*.66+j)
      o(x,y,z,.302,.171,.235,'#ffd13e')
      o(x+.069,y+.108,z+.037,.186,.193,.186,'#ffe249')
      o(x+.148,y+.096,z+.106,.111,.05,.094,orange)
      o(x+.079,y+.143,z+.117,.033,.034,.031,slate)
    }
    const flower=step('bloom'),light=step('light')
    if(id==='bloom'||id==='light'){
      cast.length=0
      if(id==='bloom')actor(0,8.633,.039,-3.647,1.687,.53)
      else actor(3,8.44,.042,17.477,-.766,.43)
    }
    for(let i=0;i<7;i++){
      const x=9.79+(i-3)*.396,y=.626+.061*Math.sin(i*1.34),z=-2.991
      if(!flower||flower===1&&i%2)g.detail('mound',x-.015,y+.121,z+.018,.245,.083,.188,snow,i)
      if(flower===3)o(x,.414+.047*Math.cos(i*2),z-.366,.089,.093,.086,'+ffdd73')
    }
    for(let j=0;j<5;j++){
      const x=7.893+j*1.06,z=17.348+.37*j,q=j?light===3?3:0:light
      o(x,.071,z,.772,.088,.644,'#90a7c4')
      o(x,q?.299:.128,z,.623,q?.616:.211,.595,snow)
      if(q>=2){
        o(x,.287,z+.191,.371,.408,.265,q===3?'+ffae49':'#5b6c89')
        if(q===3)o(x,.267+.012*Math.sin(t*6+j),z+.296,.139,.229,.089,'+fff6ae')
      }
    }
    if(mode===9||mode===8||mode===14){
      if(step('wrap')!==3)parcel(8.753,.751,27.809)
      s(8.029,.322,27.679,.59,.413,.573,cedar)
      s(8.029,.557,27.679,.64,.064,.612,'#d99154')
      if(id==='wrap')actor(1,8.041,.594,27.611,2.135,.52)
    }
  }
}

// 不挪门、车道和围墙，冬饰沿着原有檐口、墙脚和门前铺装摆放。
function winterStreet(g){
  const {b,s,o,c}=kit(g)
  function lamp(x,h,z,r){
    s(x,h,z,.53*r,.99*r,.53*r,'+ffbc64')
    for(let j=-1;j<=1;j++)o(x,h+.165*j*r,z,.68*r,.65*r,.68*r,'+ffcf72')
    for(const d of [-1,1]){
      s(x,h+.518*d*r,z,.44*r,.109*r,.44*r,timber)
      s(x,h+.365*d*r,z,.632*r,.039*r,.64*r,cherry)
    }
    b(x,h+.753*r,z,.031,.413*r,.034,timber)
  }
  // 店前伴手礼推台，收口包铜，侧边堆小木箱。
  for(const X of [8.522,9.718])for(const Z of [27.566,28.119])s(X,.419,Z,.095,.71,.092,timber)
  s(9.126,.694,27.842,1.561,.113,.745,'w'+cedar)
  s(9.129,.476,27.551,1.473,.329,.067,pine)
  for(let i=0;i<3;i++)blossom(o,8.709+i*.42,.47,27.483,.07,milk)
  s(9.503,.809,27.855,.593,.149,.502,'#c8924b')
  for(let i=0;i<9;i++)o(9.313+.183*(i%3),.917,27.657+Math.floor(i/3)*.18,.181,.167,.183,i%3?gold:cherry)
  for(const x of [2.52,9.38]){
    s(x,2.717,28.456,4.671,.091,1.301,timber)
    for(let j=0;j<13;j++){
      const X=x+(j-6)*.35,col=j%2?milk:'#b73839'
      s(X,2.83,28.394,.348,.106,1.306,col,0,-.19)
      s(X,2.594,27.765,.352,.237,.092,col)
      o(X,2.497,27.769,.35,.164,.087,col)
    }
    for(const d of [-1,1])lamp(x+d*2.077,2.134,28.22,.536)
  }
  // 庭院足迹，成对的后脚印略长，前脚印错开。
  for(let i=0;i<13;i++){
    const x=12.96-.403*i,z=16.471+.219*Math.sin(i*.72)
    for(const d of [-1,1]){
      o(x,.041,z+d*.082,.159,.015,.068,'#8a9db9')
      o(x+.138,.041,z+d*.046,.06,.016,.057,'#99abc3')
    }
  }
  for(const x of [3.09,4.12,7.89,8.91])lamp(x,2.646,-.486,.485)
  for(const x of [4.5,7.5])for(let j=-5;j<=5;j++)o(x+j*.26,.665-.151*Math.cos(j*.61),-8.908,.083,.093,.083,j%2?'+ffd280':'+ff886a')
  for(const x of [4.082,11.552,15.994]){
    const z=14.977
    s(x,.302,z,.676,.537,.663,timber)
    for(let i=0;i<4;i++)s(x,.13+.12*i,z,.686,.042,.672,cedar)
    for(let j=0;j<3;j++){
      const X=x+(j-1)*.175,h=1.22+.385*(1-j%2)
      g.detail('tin',X,h*.5,z,.155,h,.155,'#588345')
      g.detail('ring',X,h,z,.171,.026,.171,'#eed696')
        g.detail('tin',X,h+.002,z,.143,.008,.143,'#443d1c')
      s(X,h-.208,z,.166,.04,.169,pine)
    }
    for(let i=0;i<8;i++){
      const a=i*.785
      g.detail('sprig',x,.569,z,.417,.412,.618,i%2?'#396345':'#44795b',a,-.438)
      g.detail('sprig',x,.64,z,.323,.326,.547,pine,a+.27,-.82)
      if(i%2)winterFlower(g,x+.352*Math.sin(a),.791,z+.352*Math.cos(a),.277,a,1.063,i%3)
    }
    for(let i=0;i<3;i++)g.detail('ring',x,.417+i*.046,z,.789,.041,.79,'k#c9914c')
  }
}
