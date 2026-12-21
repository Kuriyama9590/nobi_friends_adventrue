// 独立分镜时钟，按秒采样。复用小家原有演员、家具、道具和水面。
const homeStories=[
  {id:'makeup',name:'别生气啦',mode:4,duration:9,cam:[6.15,.9,6.32,2.48,2,14],
    beats:[[0,'Bobo 扭过头了'],[1.35,'挪近一点'],[3.1,'又转过去了？'],[4.4,'再挪一点，蹭蹭脸'],[6.35,'这下忍不住笑了'],[7.65,'靠在一起']]},
  {id:'plunge',name:'扑通，跳进浴缸',mode:6,duration:10,cam:[18,4.882,3.29,5.16,5,23],
    close:[18,4.91,2.65,3.62,10,40],focus:'看水面',
    beats:[[0,'准备跳啦'],[1.2,'扑通！'],[3.4,'一起泡一会儿'],[6.5,'蹬一下，跳出浴缸'],[9,'抖掉身上的水珠']]},
  {id:'swim',name:'温泉游一圈',mode:7,duration:12,cam:[17.44,.69,-5.1,6.3,-7,32],
    close:[17.44,.68,-5.1,6.34,-8,22],focus:'看倒影',
    beats:[[0,'Nobi 要出发啦'],[3,'扑腾着划水'],[7,'转个弯，游回大家身边']]},
  {id:'cook',name:'一起煮浓汤',mode:12,duration:10,cam:[14.89,1.931,4.72,2.91,0,21],
    close:[14.09,2.08,4.58,1.78,26,19],focus:'看木勺',
    beats:[[0,'Bibi 帮忙切胡萝卜'],[2.3,'把切好的小块倒进锅里'],[4,'Bobo 搅一搅'],[7.4,'盛出一勺，开饭啦']]},
  {id:'dinner',name:'围炉吃饭',mode:4,duration:10,point:[hearthCenter[0],.92,hearthCenter[1]],
    cam:[hearthCenter[0],1.22,hearthCenter[1],3.52,-71,30],
    close:[7.15,1.195,6.46,1.24,90,16],focus:'看桌对面',
    beats:[[0,'坐好，等大家一起开动'],[1.6,'吹一吹，小心烫'],[3.15,'尝一口'],[5.6,'再喝一口'],[8.35,'好暖和呀']]},
  {id:'ski',name:'沙发滑雪',mode:4,duration:45,cam:[2.47,1.226,10.39,3.98,5,15],
    close:[2.42,1.244,10.048,1.784,5,14],focus:'看手柄',
    beats:[[0,'一人一个手柄，出发！'],[2,'跟着一起跳'],[5,'快看前面的红旗'],[16,'穿过蓝杉林'],[29,'看到小镇了！'],[39,'最后一个弯'],[42,'一起到家啦！']]},
]
function storyEase(t,a,b){
  const v=Math.max(0,Math.min(1,(t-a)/(b-a)))
  return v*v*(3-2*v)
}
function storyBand(t,a,b,c,d){return storyEase(t,a,b)*(1-storyEase(t,c,d))}
function storyArc(t,a,b){
  const u=Math.max(0,Math.min(1,(t-a)/(b-a)))
  return 4*u*(1-u)
}

// 与导出的模型同一局部坐标。手沿肚子的小弧线移动，歪头围绕颈部旋转。
function storyJoint(actor,feature,name,joint,part){
  const {id,pitch=0,roll=0,swim=0,cup=0,lift=0,step=0,immersion=0,sit=false}=actor
  const fruit=id===4
  const hand=fruit?feature===0&&joint[1]>50:name.endsWith('_hand')
  const foot=fruit?feature===0&&joint[1]<50:name.endsWith('_foot')
  const side=Math.sign(joint[0])
  if(hand){
    const stroke=swim*side
    const amount=Math.min(1,Math.max(0,cup+immersion*.28+stroke*.24))
    const a=.18+1.16*amount
    joint[0]=side*(fruit?60:61)*Math.cos(a)/Math.cos(.18)
    joint[1]+=lift+immersion*(fruit?3:8)+stroke*6
    joint[2]+=(fruit?50:47)*(Math.sin(a)-Math.sin(.18))
  }
  if(foot){
    joint[1]+=Math.max(0,step*side)*9
    joint[2]+=(sit?18:0)+immersion*14+side*(swim*8+step*6)
  }
  function rotate(i,j,angle,base){
    const c=Math.cos(angle),s=Math.sin(angle)
    const x=joint[i]-base,y=joint[j]
    joint[i]=base+x*c-y*s
    joint[j]=x*s+y*c
    for(let k=0;k<9;k+=3){
      const a=part[k+i],b=part[k+j]
      part[k+i]=a*c-b*s
      part[k+j]=a*s+b*c
    }
  }
  if(fruit&&!foot||feature===1){
    const pivot=fruit?96:82
    rotate(1,2,pitch,pivot)
    rotate(1,0,-roll,pivot)
    if(actor.look)rotate(2,0,actor.look,0)
  }
}

function palm(actor,side){
  const data=friendsData[actor.id],fruit=actor.id===4
  const piece=data.pieces.find(([,feature,,tr,name])=>fruit
    ? feature===0&&tr[10]>50&&Math.sign(tr[9])===side
    : name===(side<0?'left_hand':'right_hand'))
  const [,, ,tr,name]=piece,joint=tr.slice(9)
  storyJoint(actor,piece[1],name,joint,tr.slice(0,9))
  const [x,y,z]=joint.map(n=>n*data.scale),c=Math.cos(actor.yaw),s=Math.sin(actor.yaw)
  return [actor.x+c*x+s*z,actor.y+y,actor.z+c*z-s*x]
}

// 握点跟着掌心走。木勺从握点到勺心长 52 厘米，绕握点旋转。
const ladleLength=.52
function ladlePose(t,loop=false){
  const stir=loop?1:storyBand(t,3.84,4.3,7.04,7.55)
  const scoop=loop?0:storyBand(t,7.35,8.51,9.37,10)
  const beat=4.1*(t-4),circle=stir*Math.cos(beat)
  const cook={id:1,x:14.27,y:1.904,z:4.25,yaw:-.32+.10*circle,
    cup:.83+.095*stir*Math.sin(beat),lift:12+4*stir*Math.sin(beat)+8*scoop}
  const grip=palm(cook,-1)
  const yaw=-.235+.166*circle-.17*scoop
  const pitch=.356+.049*stir*Math.sin(beat)-.264*scoop
  const r=ladleLength*Math.cos(pitch)
  const tip=[grip[0]+r*Math.sin(yaw),grip[1]-ladleLength*Math.sin(pitch),grip[2]+r*Math.cos(yaw)]
  return {grip,tip,cook,yaw,pitch,stir,scoop}
}

function soupLadle(g,pose){
  const {grip,tip,yaw,pitch,scoop}=pose
  const piece=(name,color)=>g.detail(name,...grip,1,1,1,color,yaw,pitch)
  piece('ladleHandle','w#94512e')
  piece('ladleFerrule','m#efb95b')
  piece('ladleGrip','p#1c705e')
  piece('ladleCup','w#c27841')
  piece('ladleLip','w#f2b86b')
  if(scoop>.02){
    g.ball(tip[0],tip[1]-.011,tip[2],.124,.028,.152,'g#ffb644',yaw,pitch-.33)
    g.ball(tip[0]-.017,tip[1]+.002,tip[2],.025,.013,.032,'#68a857')
  }
}

function storyCast(g,day,cast){
  const {task,time:t}=day.active
  const {s,o}=kit(g)
  const band=(...v)=>storyBand(t,...v),ease=(a,b)=>storyEase(t,a,b)
  function add(id,x,y,z,yaw,pose,ground=y){
    const actor={id,x,y,z,yaw,story:true,...pose}
    cast.push(actor)
    const w=id===4?.33:id===3?.54:.77
    day.shadows.push([x,ground+.004,z,w,w*.8,yaw])
    return actor
  }
  if(task.id==='ski'){sofaCast(g,add,t);return}
  if(task.mode===6||task.mode===7){
    bathMotion(task.mode,t,cast)
    for(const a of cast){
      a.story=true
      a.bathing=a.immersion>.05
      if(a.bathing||a.splash>0){
        const pool=baths[task.mode-6]
        const paddle=Math.abs(a.swim||0)+1.57*(a.splash||0)
        // 身边的水珠跟随划水方向，离水后消失。
        for(let k=0;k<8;k++){
          const q=(t*1.95+.618*k)%1,angle=k*2.4
          const r=(a.id===4?.15:.26)+q*.19
          const h=(.035+.14*paddle)*4*q*(1-q)
          const d=(.024+.049*paddle)*(1-q)
          o(a.x+r*Math.sin(angle),pool.y+h,a.z+r*Math.cos(angle),d,d,d,'g#d8fbfd')
        }
      }else if(task.mode===6&&a.z>3.94)day.shadows.push([a.x,a.x<18?4.58:4.157,a.z,.49,.36,a.yaw])
    }
    return
  }
  if(task.id==='makeup'){
    const first=ease(1.4,2.58),second=ease(3.58,4.94)
    const turn=band(.2,.92,2.5,3.02)+band(3.03,3.57,4.85,5.91)
    const walk=band(1.34,1.57,2.36,2.61)+band(3.55,3.76,4.68,4.98)
    const nuzzle=band(4.73,5.27,6.24,6.67)
    const lean=ease(7.31,8.33)
    const laugh=storyArc(t,6.32,6.7)+.65*storyArc(t,6.81,7.15)
    const feet=walk*Math.sin(11*t)
    const x=5.12+.442*first+.432*second+.07*nuzzle+.023*lean
    add(0,x,.534+.024*Math.abs(feet),6.36,.38+.38*walk-.28*lean,{
      face:t<1.2?'wow':nuzzle>.25||lean>.6?'sleep':t>6.3?'beam':'smile',
      roll:-.12*walk-.23*nuzzle-.19*lean,pitch:.06*nuzzle*Math.sin(t*10),
      cup:.25+.42*nuzzle,lift:4*walk+7*nuzzle,step:feet},.534)
    add(1,6.77-.021*lean,.534+laugh*.081,6.36,.95*turn-.16*lean-.14*ease(5,6),{
      face:t<5.36?'pout':t<6.25?'wow':t<7.63?'laugh':'sleep',
      roll:.09*turn+.11*nuzzle+.21*lean,pitch:-.12*turn+.14*laugh,
      cup:.61-.38*ease(5.3,6.1),lift:7*turn+9*laugh},.534)
  }
  if(task.id==='cook'){
    const pose=ladlePose(t),{cook,stir,scoop}=pose
    const count=Math.min(6,Math.floor(t*8.8/Math.PI))
    const chop=t<2.15?Math.sin(t*8.8)**2:0
    const reach=Math.min(5,count+storyEase(t*8.8/Math.PI-count,.16,.82))
    const turn=ease(2.34,2.87)
    const yaw=-.395*(1-turn),span=.054*reach*(1-turn)
    s(14.26,1.669,4.136,.727,.468,.568,'w#cd8f53')
    s(15.109,1.569,4.188,.787,.27,.66,'w#cd8f53')
    add(1,cook.x,cook.y,cook.z,cook.yaw,{...cook,
      face:t<2.3?'smile':t<3.86?'wow':t<7.6?'smile':'beam',
      pitch:.12+.083*stir*Math.sin(4*t)-.12*scoop,roll:.08*stir*Math.cos(4*t)})
    const bibi=add(2,15.308+.014*turn-span*Math.cos(yaw),1.705,4.366+span*Math.sin(yaw),-.24-.45*turn,{
      face:t<2.3?'smile':t<4.4?'wow':t<7.8?'beam':'wink',
      pitch:.235-.115*chop,roll:.05*Math.sin(4*t)*(1-turn),cup:.85,lift:4+8*chop+3*turn})
    // 整把刀绕掌心抬起，Bibi 每切一刀沿踏凳挪一点。收刀后刀刃停在砧板边。
    const [gx,gy,gz]=palm(bibi,-1)
    const angle=-.432*(chop+storyBand(t,2.15,2.32,2.89,3.16))
    function knife(y,z,w,h,d,color,pitch=0){
      const forward=y*Math.sin(angle)+z*Math.cos(angle)
      s(gx+forward*Math.sin(yaw),gy+y*Math.cos(angle)-z*Math.sin(angle),gz+forward*Math.cos(yaw),
        w,h,d,color,yaw,pitch+angle)
    }
    knife(-.043,.095,.053,.049,.291,'w#8f4929',.422)
    knife(-.096,.212,.057,.055,.047,'m#e8b357',.422)
    knife(-.157,.332,.029,.144,.244,'m#9fbcbf')
    knife(-.228,.332,.019,.012,.24,'m#fff8db')
    const along=.027*(count+4)
    if(count<6)o(15.05-.923*along,1.721,4.815-.385*along,.054*(6-count),.158,.157,'#ef7626',-.395)
    for(let k=0;k<count;k++){
      const u=ease(2.7+k*.16,3.36+k*.16)
      const x=15.075-.05*k
      const z=4.825-.0208*k+.162*(k%2)*ease((k+1)*Math.PI/8.8,(k+1)*Math.PI/8.8+.29)
      o(x+(14-x)*u,1.713+.155*u+.427*4*u*(1-u),z+(4.93-z)*u,
        .052,.141,.143,'#f69136',-.395+.031*k)
    }
    soupLadle(g,pose)
  }
  if(task.id==='dinner'){
    supperTable(g)
    hearthSeats.forEach(({a,dir,px,pz,seat},id)=>{
      const u=t-[0,.28,.13,.48,.36][id]
      const sit=storyEase(u,.1,.89)
      const blow=storyBand(u,1.46,2.04,2.49,2.8)
      const bite=storyBand(u,2.34,3.3,3.81,4.91)+storyBand(u,5.43,6.42,6.93,7.91)
      const sip=storyBand(u,3.41,3.75,4.61,5.29)+storyBand(u,6.5,6.85,7.49,8.17)
      const finish=storyEase(u,7.84,8.64)
      const scale=friendsData[id].scale
      const y=seat+.052*(1-sit)+.009*Math.sin(9*u)*sip
      const actor=add(id,px,y,pz,dir+(id<3?.33+.16*finish:-.04)*Math.sin(a)+.091*Math.sin(2*u+id)*(1-bite),{
        face:finish>.38?'beam':sip>.4||bite>.84?'sleep':blow>.14?'inhale':'smile',
        sit:true,cup:.78,lift:id===4?-19+5*bite:1+7*bite,pitch:.105*blow+.036*bite-.053*sip,
        roll:.115*finish*(id%2?1:-1)},seat)
      serveBowl(g,actor,bite,sip,scale)
    })
  }
}

// 两边的小耳把手落在掌内。汤面在碗倾斜时仍接近水平。
function serveBowl(g,actor,bite,sip,scale){
  const {id,yaw}=actor,fruit=id===4
  const left=palm(actor,-1),right=palm(actor,1)
  const sin=Math.sin(yaw),cos=Math.cos(yaw)
  const grip=(fruit?39:45)*scale
  const tilt=-.035-.307*bite-.089*sip
  const dist=grip*Math.cos(tilt)
  const X=(left[0]+right[0])/2+dist*sin,Y=(left[1]+right[1])/2-grip*Math.sin(tilt),Z=(left[2]+right[2])/2+dist*cos
  const color=soupColors[id]
  const w=scale*54,h=scale*29
  function center(x,y,z){
    const v=y*Math.sin(tilt)+z*Math.cos(tilt)
    return [X+x*cos+v*sin,Y+y*Math.cos(tilt)-z*Math.sin(tilt),Z+v*cos-x*sin]
  }
  function shape(name,x,y,z,a,b,c,paint){
    g.detail(name,...center(x,y,z),a,b,c,paint,yaw,tilt)
  }
  shape('bowl',0,0,0,w,h,w,'g'+color)
  shape('ring',0,h*.46,0,w*1.01,h*.091,w*1.01,'m#ffc86d')
  shape('ring',0,-h*.35,0,w*.556,h*.085,w*.556,'g#ffedbc')
  for(const side of [-1,1]){
    g.ball(...center(side*w*.383,0,-grip*.63),.292*w,.354*h,grip*.86,'g'+color,yaw,tilt)
  }
  for(let j=0;j<7;j++){
    const a=j*Math.PI*2/7
    g.ball(...center(w*.463*Math.sin(a),h*.094,w*.463*Math.cos(a)),.058*w,.058*w,.058*w,'#fff2ca')
  }
  const level=.234-.07*bite-.053*sip
  g.detail('tin',...center(0,level*h,0),w*.793,h*.045,w*.793,'g#f8aa48',yaw,tilt*.85)
  for(const dx of [-.18,.04,.13])
    g.ball(...center(dx*w,(level+.039)*h,0),w*.136,h*.047,w*.067,dx<0?'#5a8631':'#ffe6a5')
}
