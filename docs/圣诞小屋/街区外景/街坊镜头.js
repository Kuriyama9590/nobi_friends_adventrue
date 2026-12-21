'use strict'
function winterWalk(){
  const $=s=>document.querySelector(s),canvas=$('canvas')
  const {gl,camera,layer,present,lightMap,setNight}=winterRenderer(canvas,signs06)
  const world=[districtGround,outskirts06,surroundings06].map(layer)
  const garden=layer(snowGarden06)
  lightMap(lampSites)
  const water=waterPass(gl)
  const house=layer(home06),market=layer(market06),shop=layer(konbini)
  const stores=buildings06.map((v,i)=>layer(g=>shopFront(g,i)))
  const motion=layer()
  const views=[
    ['家门口',10.35,3.45,15.5,16.7,-16,14,56],
    ['斑马线',10,1.88,26.8,10.54,-72,14,55],
    ['商店街',-49,3.19,16.3,11.89,-6,9,54],
    ['灯笼广场',-49,2.41,-10.1,0,0,-2,74],
    ['便利店',-51,2.02,35.05,10.1,176,6,51],
    ['街角小店',-24.5,1.96,-35,9.65,170,10,54],
    ['北巷',-3,2.76,-32,9.78,166,6,49],
    ['小庭园',6,1.94,51.62,6.46,180,-2.4,49],
    ['后院',1.12,2.17,-2.13,7.71,147,19,44],
    ['俯瞰',-4,.15,9,154,-6,64,52],
    ['远景',12,9.8,12,0,0,1,68],
    ['桥与隧道',83.5,1.6,26.8,22.6,-34,19,53],
    ['小动物',0,.62,0,2.63,10,8,49]]
  let index=7,watch=2,bellAge=10,pairMode=true
  // 跟随镜头沿用拖动后的相对方向。
  let view,eye,axes,focus,drag,clock=2.9,previous=0,cross=2,stop=0,notice='',direction=0
  let paused=matchMedia('(prefers-reduced-motion:reduce)').matches
  const rad=Math.PI/180,limit=(x,a,b)=>Math.max(a,Math.min(x,b))
  const button=(name,fn,target='#controls')=>{
    const b=document.createElement('button');b.textContent=name;b.onclick=fn;$(target).append(b);return b
  }
  const aim=(x,y,z,r,a,p,f)=>{view={x,y,z,r,a,p,f:Math.min(97,Math.max(f,f*.89*innerHeight/innerWidth))};render()}
  const trafficName=['市场南口','照相馆','家门前','奶茶店']
  let walking=false,returnView,walkHeight=1.56
  const panel=$('#liftPanel'),slider=$('#level')
  function showHeight(on){
    panel.hidden=!on
    $('#height').className=on?'on':''
    $('#height').setAttribute('aria-expanded',String(on))
    if(on)readHeight()
  }
  function readHeight(){
    if(panel.hidden)return
    const h=walking?walkHeight:eye[1]
    slider.max=String(walking?10:Math.max(10,Math.ceil((view.maxHeight||h)/10)*10))
    slider.value=String(h)
    const text=h.toFixed(2)+' 米'
    if($('#meter').textContent!==text)$('#meter').textContent=text
  }
  function setHeight(h){
    if(walking){
      walkHeight=limit(h, .48,10)
      view.height=walkHeight;view.y=streetHeight06(view.x,view.z,walkHeight)
    }else{
      // 环绕时保留水平拍摄位置和对焦点，按新高度反求俯仰及距离。
      const flat=Math.hypot(eye[0]-view.x,eye[2]-view.z)
      if(view.initialHeight===undefined){
        view.initialHeight=eye[1]
        view.maxHeight=Math.max(10,Math.ceil(eye[1]/10)*10)
      }
      const H=limit(h,.48,view.maxHeight)
      if(view.r&&flat>.01){
        const dy=H-view.y
        view.p=Math.atan2(dy,flat)/rad
        view.r=Math.hypot(flat,dy)
      }else if(view.r){
        view.r=Math.max(.2,(H-view.y)/Math.sin(view.p*rad))
      }else view.y=H
    }
    render()
  }
  $('#height').onclick=()=>showHeight(panel.hidden)
  slider.oninput=()=>setHeight(slider.valueAsNumber)
  slider.onchange=()=>canvas.focus({preventScroll:true})
  panel.querySelectorAll('button').forEach(b=>b.onclick=()=>{
    const h=b.dataset.h
    setHeight(h==='reset'?(walking?1.56:view.initialHeight??eye[1]):Number(h))
    canvas.focus({preventScroll:true})
  })
  const nearBell=()=>Math.hypot(view.x-6,view.z-58)<2.6
  function ring(){
    if(walking&&nearBell()){bellAge=0;render()}
  }
  function beginWalk(point){
    if(!walking){
      returnView={...view}
      const overhead=view.r>36
      const [x,z]=point||streetLanding06(overhead?view.x:eye[0],overhead?view.z:eye[2])
      walking=true
      view={x,z,y:streetHeight06(x,z,walkHeight),height:walkHeight,r:0,a:Math.atan2(axes[2][0],axes[2][2])/rad,p:limit(view.p,-27,9),f:69}
      ui();render()
    }else if(point){
      const [x,z]=point
      Object.assign(view,{x,z,y:streetHeight06(x,z,walkHeight),p:1.1})
      render()
    }
  }
  function switchMode(){
    if(!walking){canvas.focus({preventScroll:true});return beginWalk()}
    keys.clear();walking=false;view=returnView;ui();render()
  }
  const keys=streetKeys06(canvas,beginWalk,switchMode,ring)
  $('#walk').onclick=switchMode
  function ui(){
    $('#title').textContent=index===12?'商店街  /  '+(pairMode?'结伴采买':villagers06[watch][0]):'雪灯街坊  /  '+views[index][0]
    $('#controls').replaceChildren()
    document.querySelectorAll('nav button').forEach((b,i)=>b.className=i===index?'on':'')
    $('#pause').textContent=paused?'继续':'暂停'
    $('#walk').className=walking?'on':''
    $('#walk').textContent=walking?'退出步行 G':'步行 G'
    $('#keys').textContent=walking?'WASD 移动 · Shift 快走 · Z/X 升降 · 拖动转头 · Esc 返回':'WASD 走动 · Z/X 升降 · 拖动环绕 · 双击步道落地 · H 拍照'
    const act=button
    if(walking){
      $('#title').textContent='雪灯街坊  /  自由步行'
      act('拉铃祈愿 F',ring).id='bell'
      $('#bell').hidden=true
      return
    }
    if(index===0){
      act('出门步行',()=>{beginWalk([10,22.94]);view.a=180;view.p=1.1;render()})
      act('看院门',()=>aim(14,1.84,14,7,1,6,53))
      act('看夜路',()=>aim(14,1.63,22,0,-97,0,68))
    }
    if(index===1){
      trafficName.forEach((v,i)=>act(v,()=>{cross=i;aim(crossings06[i],1.88,26.8,10.54,-72,14,55)}))
      act('行人通行',()=>{clock=4.12;render()})
      act('车辆通行',()=>{clock=11.65;render()})
      act('看黄灯',()=>{clock=21.15;render()})
      act('桥与隧道',()=>choose(11))
      act('小兔行人灯',()=>aim(crossings06[cross]+2.25,2.438,28.872,2.44,188,-5,45))
      act('看车灯',()=>aim(crossings06[cross]+2.55,4.23,26.8,2.93,-97,-8,42))
    }
    if(index===2||index===3){
      act('走进拱廊',()=>aim(-49,1.62,14,0,0,-3,70))
      act('北口',()=>aim(-49,3.38,-35,10.47,177,9,56))
      act('挑下一摊',()=>{
        const i=stop++%12,k=Math.floor(i/2)
        notice='第 '+(i+1)+' 摊 · '+shops06[i]
        aim(i%2?-44.5:-53.5,1.948,-31.5+7*k+(k>=3?10:0),5,i%2?-90:90,6,57)
      })
    }
    if(index===4){
      act('看后街',()=>aim(-43,1.63,32.93,0,178,-1,72))
      act('看灯箱',()=>aim(-51,3.454,34.272,5.7,158,1,46))
      act('售货机',()=>aim(-56.05,1.16,33.6,3.14,204,6,48))
      act('回看市场',()=>aim(-51,1.68,33,0,6,-4,61))
    }
    if(index===5)buildings06.forEach(([name,x,z,w],i)=>act(name,()=>{
      notice=name+' · 北门'
      aim(x,2.02,z,[8.61,10.04,8.37,9.21,7.446,9.51][i],[177,184,179,175,181,182][i],8,[52,53,66,62,65,52][i])
    }))
    if(index===6){
      act('邻居 A',()=>aim(-3,2.31,-39.87,0,180,-8,69))
      act('邻居 B',()=>aim(23,2.31,-39.87,0,180,-8,69))
      act('东西步行巷',()=>aim(-14,1.62,-41,0,-91,0,71))
    }
    if(index===7){
      act('树荫步道',()=>aim(6,1.46,36,0,180,-1,54))
      act('门前步行',()=>{beginWalk([6,48.25]);view.a=180;view.p=-3;render()})
      act('听雪亭',()=>aim(6,2.48,59.2,7.16,177,3,55))
      act('看红梅',()=>aim(3,2.05,56.76,3.35,206,3,52))
      act('拉铃祈愿',()=>{bellAge=0;aim(6,1.981,58.14,4.08,180,0,49)})
    }
    if(index===7)act('邻里雪场',()=>aim(-36.9,1.311,56.3,7.92,170,17,56))
    if(index===8){
      act('看雪松',()=>aim(1.78,2.18,-2.744,4.25,155,7,52))
      act('温泉花坛',()=>aim(17.1,.79,-4.91,6.29,-34,43,54))
    }
    if(index===9){
      act('正上方',()=>aim(-4,0,9,139,0,89,51))
      act('市场上空',()=>aim(-49,2,-9,61,32,46,58))
    }
    if(index===10)['北 · 雪山','东 · 铁桥','南 · 杉林','西 · 旧街'].forEach((v,i)=>act(v,()=>{
      direction=i
      const [x,y,z]=[[12,10,12],[71,7.3,12],[6,3.41,45],[-46,10,8]][i]
      aim(x,y,z,0,i===1?-39:-i*90,i===1?14:i===2?6:1,64)
    }))
    if(index===12){
      villagers06.forEach(([name],i)=>act(name,()=>{watch=i;pairMode=false;choose(12)}).className=!pairMode&&i===watch?'on':'')
      act('正面',()=>{view.a=0;render()})
      act('侧面',()=>{view.a=90;render()})
      act('背面',()=>{view.a=180;render()})
      act('结伴采买',()=>{watch=pairMode?watch%3+1:2;pairMode=true;choose(12)}).className=pairMode?'on':''
    }
    if(index===11){
      act('东 · 雪灯桥',()=>choose(11))
      act('上桥',()=>aim(69,1.81,25.06,0,-88,1,65))
      act('桥上望电车',()=>aim(82.75,2.49,21.82,0,-1,1,59))
      act('西 · 松雪隧道',()=>aim(-78,3.31,26.8,14.17,87,6,60))
      act('从洞口看街',()=>aim(-83.86,1.73,28.38,0,-87,0,69))
      act('看车出洞',()=>{clock=14.25;aim(-78,3.31,26.8,14.17,87,6,60)})
      act('看车过桥',()=>{clock=38.25;aim(83.5,1.6,26.8,22.6,-34,19,53)})
    }
  }
  function choose(i){
    showHeight(false);keys.clear();walking=false;index=i;cross=2;notice='';stop=0;ui()
    if(i===12&&pairMode)aim(0,.61,0,3.17,-6,7,41)
    else aim(...views[i].slice(1))}
  function render(){
    if(!view)return
    const state=streetCycle(clock),crowd=walkers06(clock,state)
    const follow=!walking&&index===12?crowd[4+watch]:null
    if(follow){
      const mate=pairMode?crowd.find(v=>v.with===watch):null
      view.x=mate?(follow.x+mate.x)*.5:follow.x
      view.z=mate?(follow.z+mate.z)*.5:follow.z
      view.y=mate ? .596 : .58*villagers06[watch][4]
    }
    const {x,y,z,r,a,p,f}=view,u=a*rad+(follow?follow.a:0),v=p*rad,S=Math.sin(u),C=Math.cos(u),V=Math.sin(v),W=Math.cos(v)
    axes=[[C,0,-S],[-S*V,W,-C*V],[S*W,V,C*W]]
    // 镜头靠近摊位时沿视线缩短距离，保持目标居中。竖屏下为两只并排的角色留足横向空间。
    const span=follow?Math.min(r,((S>0?-44.91:-53.09)-x)/(S*W||-1e-6)):r
    eye=[x+span*S*W,Math.max(.45,y+span*V),z+span*C*W]
    readHeight()
    focus=1/Math.tan(f*rad*.5)
    if(follow){
      if(pairMode)focus=Math.min(focus,1.77*innerWidth/innerHeight)
      focus*=span/r
    }
    camera(eye,axes,focus,clock)
    // 不为镜头后方的杉林和路人提交网格。
    const visible=(x,y,z,r)=>{
      const d=[x-eye[0],y-eye[1],z-eye[2]]
      const dot=v=>d[0]*v[0]+d[1]*v[1]+d[2]*v[2]
      const depth=-dot(axes[2])
      const w=innerWidth/innerHeight/focus,h=1/focus
      return depth> -r&&Math.abs(dot(axes[0]))<=w*depth+r*Math.hypot(w,1)&&Math.abs(dot(axes[1]))<=h*depth+r*Math.hypot(h,1)
    }
    for(const draw of world)draw()
    const inGarden=visible(6,3.5,63,13.5)
    if(inGarden)garden()
    if(visible(10,4,6,20))house()
    if(visible(-49,4,-9,31))market()
    if(visible(-51,2,39,9))shop()
    stores.forEach((draw,i)=>{
      const [,x,z,w,d]=buildings06[i]
      if(visible(x,3,z+d*.5,Math.hypot(w,d)*.5+4))draw()
    })
    motion(g=>{
      traffic06(g,clock,state)
      for(const animal of crowd)if(visible(animal.x,.6,animal.z,1.37))resident06(g,animal,clock,eye)
      if(inGarden)gardenBell06(g,bellAge)
      tram06(g,clock)
      changeWater(g,1,clock,true,false)
      for(let i=0;i<765;i++){
        const q=(x,n)=>(x%n+n)%n
        const X=eye[0]+q(i*3.419+clock*.206-eye[0],46)-23,Z=eye[2]+q(i*9.88-eye[2],46)-23
        const Y=q(i*3.614-clock*(.416+i%6*.088),14)
        if(Math.hypot(X-6,Z-59.53)<2.12&&Y<3.18)continue
        if(X< -79&&Math.abs(Z-26.8)<4.4&&Y<8.6)continue
        if(X> -62&&X< -36&&Z> -35&&Z<17&&Y<7.7)continue
        const d=.016+i%3*.013
        g.box(X,Y,Z,d,d,d,'+e3e9ff',i+clock)
      }
    })
    water.draw(eye,axes,focus,clock,[1],[false,true],index===8,[])
    present()
    if(walking)$('#bell').hidden=!nearBell()
    const atCrossing=walking&&Math.abs(z-26.8)<5.9&&crossings06.some(q=>Math.abs(q-x)<2.8)
    const label=walking?(nearBell()?'听雪亭 · 按 F 拉铃祈愿':atCrossing?(state.walk?'行人绿灯 · 可以通行':'行人红灯 · 注意来车'):Math.abs(z-26.8)<3.35?'请沿斑马线过街':''):index===1?trafficName[cross]+'　车行'+({amber:'黄灯',green:'绿灯',red:'红灯'})[state.light]+'　行人'+(state.walk?'绿灯 · 可以通行':'红灯 · 等候'):notice
    if($('#status').textContent!==label)$('#status').textContent=label
    $('#status').hidden=!label
  }
  function tick(ms){
    const dt=Math.min(.25,(ms-previous)/1000)
    previous=ms
    if(!paused)clock+=dt
    const moved=walking&&keys.step(view,Math.min(dt,.125))
    if(!paused||bellAge<3||moved){bellAge+=dt;render()}
    requestAnimationFrame(tick)
  }
  const fingers=new Map()
  const pinch=()=>{const [a,b]=fingers.values();return Math.hypot(a.clientX-b.clientX,a.clientY-b.clientY)}
  function zoomBy(k){
    if(view.r)view.r=limit(view.r*k,1.05,224)
    else view.f=limit(view.f*k,28,97)
    render()
  }
  canvas.onpointerdown=e=>{showHeight(false);canvas.setPointerCapture(e.pointerId);drag=e;fingers.set(e.pointerId,e)}
  canvas.onlostpointercapture=e=>{fingers.delete(e.pointerId);drag=fingers.values().next().value||null}
  canvas.onpointermove=e=>{
    if(!drag||!fingers.has(e.pointerId))return
    const was=fingers.size===2?pinch():0;fingers.set(e.pointerId,e)
    if(was>0){zoomBy(was/Math.max(1,pinch()));return}
    view.a-=(e.clientX-drag.clientX)*.217
    view.p=limit(view.p+(e.clientY-drag.clientY)*.2,view.r?0:-43,89)
    drag=e;render()
  }
  canvas.onwheel=e=>{
    if(e.shiftKey){e.preventDefault();setHeight((walking?walkHeight:eye[1])-e.deltaY*.003);return}
    const k=Math.exp(limit(e.deltaY,-180,180)*.001)
    zoomBy(k)
  }
  canvas.ondblclick=e=>{
    const dx=(e.clientX*2-innerWidth)/innerHeight/focus,dy=(1-2*e.clientY/innerHeight)/focus
    const ray=eye.map((_,i)=>dx*axes[0][i]+dy*axes[1][i]-axes[2][i])
    if(ray[1]>=-.02)return
    const X=eye[0]-eye[1]*ray[0]/ray[1],Z=eye[2]-eye[1]*ray[2]/ray[1]
    if(walkable06(X,Z))beginWalk([X,Z])
  }
  function toggle(){paused=!paused;ui();render()}
  let night=false
  $('#night').onclick=()=>{
    night=!night;setNight(+night)
    $('#night').textContent=night?'黄昏':'入夜';render()
  }
  $('#pause').onclick=toggle;$('#reset').onclick=()=>{walkHeight=1.56;showHeight(false);choose(index)}
  canvas.onclick=()=>{if(document.body.classList.contains('photo'))document.body.classList.remove('photo')}
  $('#hide').onclick=()=>document.body.classList.add('photo')
  onkeydown=e=>{
    if(e.ctrlKey||e.metaKey||e.altKey||e.isComposing)return
    if(e.code==='KeyZ'||e.code==='KeyX'){
      e.preventDefault()
      setHeight((walking?walkHeight:eye[1])+(e.code==='KeyX'?1:-1)*(e.shiftKey?.5:.1))
      return
    }
    if(e.repeat)return
    if(e.key==='Escape'&&!panel.hidden){showHeight(false);canvas.focus();return}
    if(e.key.toLowerCase()==='h')document.body.classList.toggle('photo')
    if(e.key==='Escape'){document.body.classList.remove('photo');if(walking)switchMode();else choose(index)}
    if(e.code==='Space'&&(e.target===document.body||e.target===canvas)){e.preventDefault();toggle()}
  }
  onresize=render
  views.forEach(([name],i)=>button(name,()=>choose(i),'nav'))
  choose(index)
  requestAnimationFrame(tick)
}
winterWalk()
