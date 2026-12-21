// 沙发滑雪回放：sofaReplay(t) 懒建 60fps 自动通关时间轴，返回与雪夜画面.js 兼容的当前 run 快照。
// 同步金币累计、守护星与抵消次数（coins/shield/saves），并追加 jumpAge、landAge、bellAge（距最近一次起跳、着陆、收铃铛的秒数，未发生为 99）与 finishAge（冲线后持续增长）。
function sofaReplay(t){
  if(!sofaReplay.timeline)sofaReplay.timeline=sofaReplay.build();
  const tl=sofaReplay.timeline,frames=tl.frames,last=frames.length-1,NONE=99,FPS=60;
  let time=Number(t);
  if(!Number.isFinite(time)||time<0)time=0;
  const done=time>=tl.finishTime;
  let i=last;
  if(!done){
    i=Math.max(0,Math.min(last-1,Math.floor(time*FPS+1e-9)));
    while(i<last-1&&frames[i+1].time<=time+1e-9)i++;
    while(i>0&&frames[i].time>time+1e-9)i--;
  }
  const f=frames[i];
  const eventAge=(key)=>{
    const at=f[key];
    if(at<0)return NONE;
    return done?f.time-frames[at].time:Math.max(0,time-frames[at].time);
  };
  return {
    length:tl.length,
    x:f.x,y:f.y,speed:f.speed,angle:f.angle,grounded:f.grounded,time:f.time,
    score:f.score,bells:f.bells,coins:f.coins,shield:f.shield,saves:f.saves,
    flips:f.flips,gap:f.gap,stun:f.stun,status:f.status,
    // 每帧不复制整局物件；按首次被拾取/撞掉的帧号还原本帧可独立绘制的 items。
    items:tl.items.map((it,k)=>({x:it.x,y:it.y,type:it.type,taken:tl.pickup[k]>=0&&i>=tl.pickup[k]})),
    jumpAge:eventAge('jumpAt'),
    landAge:eventAge('landAt'),
    bellAge:eventAge('bellAt'),
    finishAge:tl.finish<0||!done?NONE:time-tl.finishTime
  };
}

// 沿用小家雪道的真实自动过关策略，并在第 2 秒补一次主动起跳。
sofaReplay.build=function(){
  const run=createSnowRun(),frames=[],step=1/60;
  const items=run.items.map(it=>({x:it.x,y:it.y,type:it.type}));
  const pickup=items.map(()=>-1);
  let lastJump=-1,lastLand=-1,lastBell=-1,finish=-1;
  const taken=run.items.map(it=>it.taken);
  let wasGrounded=run.grounded,wasBells=run.bells;
  const save=()=>frames.push({
    x:run.x,y:run.y,speed:run.speed,angle:run.angle,grounded:run.grounded,time:run.time,
    score:run.score,bells:run.bells,coins:run.coins,shield:run.shield,saves:run.saves,
    flips:run.flips,gap:run.gap,stun:run.stun,status:run.status,
    jumpAt:lastJump,landAt:lastLand,bellAt:lastBell
  });
  save();
  for(let n=1;run.status==='running'&&n<200000;n++){
    let jumped=false;
    if(n===120){
      jumped=run.jump()===true;
    }else if(run.grounded&&run.stun===0){
      const next=run.items.find(it=>(it.type==='rock'||it.type==='log')&&it.x>run.x-0.8);
      if(next&&next.x-run.x<=run.speed*0.42)jumped=run.jump()===true;
    }
    run.tick(step,!run.grounded);
    if(jumped)lastJump=n;
    if(!wasGrounded&&run.grounded)lastLand=n;
    if(run.bells>wasBells)lastBell=n;
    for(let k=0;k<run.items.length;k++){
      if(!taken[k]&&run.items[k].taken){pickup[k]=n;taken[k]=true;}
    }
    if(run.status!=='running')finish=n;
    wasGrounded=run.grounded;wasBells=run.bells;
    save();
  }
  return {frames,items,pickup,finish,finishTime:frames[frames.length-1].time,length:run.length};
};
