'use strict'
;(()=>{
  // 单独打开也沿用客厅电视。缺少 WebGL 2 时保留纯画布入口。
  if(window===window.top&&location.hash!=='#flat'&&window.WebGL2RenderingContext&&window.DecompressionStream){
    location.replace('平安夜的小家.html#play')
    return
  }
  const $=id=>document.getElementById(id)
  const paint=snowPainter($('slope'))
  let state='title',run=createSnowRun(),held=false,prev=0,elapsed=0,lastMsg='',msgUntil=0
  const inTV=window!==window.parent
  let nobi=false
  function hands(){
    if(inTV)window.parent.postMessage({type:'ski-pose',nobi,held},'*')
  }
  function select(isNobi){
    if(state!=='title')return
    run.nobi=nobi=isNobi
    $('bobo').setAttribute('aria-pressed',!nobi)
    $('nobi').setAttribute('aria-pressed',nobi)
    hands()
  }
  $('bobo').onclick=()=>select(false)
  $('nobi').onclick=()=>select(true)
  let sound=false,audio,best=0,pointer=null
  const saveKey='cozy-ski-v1-score'
  try{best=Number(localStorage.getItem(saveKey))||0}catch{}
  const trailKey='cozy-ski-v1-aurora'
  let trail='locked',justUnlocked=false
  try{
    const saved=localStorage.getItem(trailKey)
    if(saved==='on'||saved==='off')trail=saved
  }catch{}
  function updateTrail(value){
    trail=value
    $('trail').hidden=trail==='locked'
    $('goal').hidden=trail!=='locked'
    $('trail').textContent=trail==='on'?'极光拖尾　开':'极光拖尾　关'
    $('trail').setAttribute('aria-pressed',trail==='on')
    if(trail!=='locked')try{localStorage.setItem(trailKey,trail)}catch{}
  }
  updateTrail(trail)
  $('trail').onclick=()=>updateTrail(trail==='on'?'off':'on')
  function beep(hz,delay=0,len=.13){
    if(!sound||!audio)return
    const osc=audio.createOscillator(),amp=audio.createGain(),start=audio.currentTime+delay
    osc.frequency.setValueAtTime(hz,start)
    osc.frequency.exponentialRampToValueAtTime(hz*1.14,start+len)
    amp.gain.setValueAtTime(.001,start)
    amp.gain.exponentialRampToValueAtTime(.063,start+.014)
    amp.gain.exponentialRampToValueAtTime(.001,start+len)
    osc.connect(amp);amp.connect(audio.destination)
    osc.start(start);osc.stop(start+len+.01)
  }
  $('audio').onclick=()=>{
    sound=!sound
    if(sound){
      audio??=new AudioContext()
      audio.resume();beep(660)
    }
    $('audio').textContent=sound?'音效开':'音效关'
  }
  function stateTo(next){
    state=next
    held=false;pointer=null;hands()
    $('intro').hidden=$('guide').hidden=next!=='title'
    $('hud').hidden=$('jump').hidden=$('pause').hidden=next!=='running'
    const paused=next==='paused'
    $('dialog').hidden=!(paused||next==='won'||next==='lost')
    if($('dialog').hidden)return
    const won=next==='won'
    $('result').textContent=paused?'休息一下':won?'到家啦！':'被雪浪追上了'
    $('again').textContent=paused?'继续滑雪':'再来一趟'
    $('home').textContent=paused?'重新出发':'回到起点'
    $('stats').textContent=Math.floor(run.x)+' 米 · '+run.coins+' 枚金币 · '+run.bells+' 枚铃铛 · '+run.flips+' 次空翻'
    $('reward').textContent=justUnlocked?'★ 解锁了极光拖尾！':trail==='locked'?(paused?'再收集 '+(30-run.coins)+' 枚金币解锁极光拖尾':'单局收集 30 枚金币解锁极光拖尾'):'守护星挡下了 '+run.saves+' 次碰撞'
    if(!paused){
      best=Math.max(best,Math.floor(run.score))
      try{localStorage.setItem(saveKey,String(best))}catch{}
      if(won)[523,659,784,1046].forEach((n,i)=>beep(n,i*.115,.23))
      else{beep(293);beep(196,.18,.25)}
    }
    $('record').textContent=Math.floor(run.score)+' 分　最好 '+best+' 分'
  }
  function start(){
    run=createSnowRun();run.nobi=nobi;run.aurora=trail==='on';justUnlocked=false;stateTo('running')
    prev=performance.now();msgUntil=0
    beep(523);beep(784,.11)
  }
  function pause(){
    if(state==='running')stateTo('paused')
    else if(state==='paused'){prev=performance.now();stateTo('running')}
  }
  $('go').onclick=start
  $('pause').onclick=pause
  $('home').onclick=()=>state==='paused'?start():stateTo('title')
  $('again').onclick=()=>state==='paused'?pause():start()
  $('leave').onclick=$('exit').onclick=()=>{
    if(window.parent!==window)window.parent.postMessage('exit-ski','*')
    else location.href='平安夜的小家.html#living'
  }
  function press(){
    if(state!=='running'||held)return
    held=true;hands()
    if(run.grounded&&!run.stun)beep(430)
    run.jump()
  }
  function release(){held=false;hands()}
  function action(){
    if(state==='title')start()
    else if(state==='running')press()
    else $('again').click()
  }
  window.addEventListener('message',e=>{
    if(!inTV||e.source!==window.parent)return
    if(e.data?.type==='ski-pad')padInput(e.data.buttons)
    if(e.data?.type==='ski-button'){
      if(e.data.held)action()
      else release()
    }
  })
  for(const el of [$('slope'),$('jump')]){
    el.onpointerdown=e=>{
      if(state!=='running'||pointer!==null||e.button!==0)return
      pointer=e.pointerId;el.setPointerCapture(pointer)
      press()
    }
    el.onpointerup=el.onpointercancel=el.onlostpointercapture=e=>{
      if(pointer===e.pointerId){pointer=null;release()}
    }
  }
  window.onkeydown=e=>{
    if(e.altKey||e.ctrlKey||e.metaKey)return
    if(state==='title'&&['ArrowLeft','ArrowRight'].includes(e.code))select(e.code==='ArrowRight')
    if(e.code==='Escape'||e.code==='KeyP'){
      e.preventDefault()
      if(!e.repeat){
        if(state==='running'||state==='paused')pause()
        else if(e.code==='Escape')$('exit').click()
      }
    }
    if(e.code==='Space'||e.code==='ArrowUp'){
      e.preventDefault()
      if(e.repeat)return
      action()
    }
  }
  window.onkeyup=e=>{if(e.code==='Space'||e.code==='ArrowUp')release()}
  window.addEventListener('blur',()=>{if(state==='running')pause()})
  document.addEventListener('visibilitychange',()=>{if(document.hidden&&state==='running')pause()})
  const tell=label=>{lastMsg=label;msgUntil=run.time+1.2}
  function play(dt){
    const {flips,bells,stun,speed,coins,shield,saves}=run
    run.tick(dt,held)
    if(run.coins>coins)beep(760+run.coins%5*75,0,.068)
    if(run.bells>bells)beep(930)
    if(run.coins>=30&&trail==='locked'){
      updateTrail('on');justUnlocked=true;run.aurora=true
      tell('极光拖尾亮起来啦！');beep(880);beep(1175,.105)
    }else if(run.saves>saves){tell('守护星挡住了碰撞！');beep(630)}
    else if(!shield&&run.shield){tell('守护星亮了！可以挡一次碰撞');beep(1047)}
    else if(run.flips>flips){tell('空翻落地！');beep(740);beep(960,.09)}
    else if(run.stun>stun){tell('碰了一下，跳过下个障碍！');beep(134)}
    else if(run.speed>speed+1){tell('顺风加速！');beep(700)}
    const zone=['月光雪岭','蓝杉林','灯火小镇'][Math.min(2,Math.floor(run.x/300))]
    $('meters').textContent=zone+'　'+Math.floor(run.x)+' / '+run.length+' 米'
    $('fill').style.transform='scaleX('+Math.min(1,run.x/run.length)+')'
    $('coins').textContent='金币 '+run.coins
    $('charge').textContent=run.shield?'★ 守护中':'守护星 '+run.coins%10+' / 10'
    $('charge').classList.toggle('lit',!!run.shield)
    $('points').textContent=Math.floor(run.score)+' 分　铃铛 '+run.bells+'　空翻 '+run.flips+'　'+Math.round(run.speed*3.6)+' km/h'
    $('danger').textContent=run.time<3?'按住空翻 · 跳过红旗障碍':
      run.time<msgUntil?lastMsg:run.gap<12?'雪浪就在身后！':'雪浪还差 '+Math.ceil(run.gap)+' 米'
    if(run.status!=='running')stateTo(run.status)
  }
  let buttons=0
  function padInput(now){
    const down=now&~buttons
    if(down&4)select(false)
    if(down&8)select(true)
    if(down&2)pause()
    if(down&16){if(state==='running')pause();else $('exit').click()}
    if(down&1)action()
    if(buttons&1&&!(now&1))release()
    buttons=now
  }
  function frame(ms){
    const dt=Math.min(.08,Math.max(0,(ms-prev)*.001))
    prev=ms
    if(state==='running')play(dt)
    const title=state==='title'
    if(title||state==='running'||run.time!==elapsed){
      paint(run,title,dt)
      elapsed=run.time
    }
    requestAnimationFrame(frame)
  }
  window.addEventListener('resize',()=>{elapsed=-1})
  stateTo('title')
  requestAnimationFrame(frame)
})()
