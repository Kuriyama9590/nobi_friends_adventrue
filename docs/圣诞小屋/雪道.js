// 雪夜下山纯逻辑：全局 snowHeight(x)、createSnowRun()；run 字段 x,y,speed,angle,grounded,time,score,bells,coins,shield,saves,flips,gap,stun,status,items 及 jump()/tick(dt,held)，额外提供 reset() 重开。
function snowHeight(x){
  return 0.16*x
    +2.6*(Math.sin(0.06*x))
    +1.2*(Math.sin(0.13*x+1.1)-Math.sin(1.1))
    +0.31*(Math.sin(0.235*x+2.2)-Math.sin(2.2));
}
function createSnowRun(){
  const LENGTH=900,BASE=12,MAX=24,WAVE=10,START_GAP=28,JUMP_TIME=1.06,JUMP_H=3.38;
  const SPIN=Math.PI*2/0.8,RECOVER=12,STEP=1/120,TWO=Math.PI*2;
  // 月光雪岭先学跳，杉林里的铃铛提示起跳路线，小镇的最后一段连续越障。
  const hazards=[78,119,163,201,242,283,321,352,389,424,454,493,
    529,561,597,626,659,696,725,757,786,817,845,875]
  const specs=hazards.map((x,k)=>({x,type:k%3===2||k===15?'log':'rock'}))
  for(const x of [66,145,226,269,305,338,407,475,580,678,741,831,891])specs.push({x,type:'bell'})
  for(const k of [3,6,8,11,14,16,18,21,23])specs.push({x:hazards[k],type:'bell',high:true})
  for(const x of [95,371,547,771])specs.push({x,type:'boost'})
  // 金币每串 5 枚：沿地串贴雪面，越障串沿跳跃弧线越过障碍；两类交替，避开铃铛与加速物。
  const coinSpecs=[];
  const addGroundCoins=(xs)=>{
    for(const x of xs)coinSpecs.push({x,y:snowHeight(x)-0.82,type:'coin'});
  };
  const addArcCoins=(x,heights)=>{
    const offsets=[-4,-2,0,2,4];
    for(let i=0;i<offsets.length;i++){
      const cx=x+offsets[i];
      coinSpecs.push({x:cx,y:snowHeight(cx)-heights[i],type:'coin'});
    }
  };
  const ARC=[2.9,3.6,4.1,3.6,2.9],HIGH_ARC=[5,6,6.6,6,5];
  addGroundCoins([2,5,8,11,14]);
  addArcCoins(78,ARC);
  addGroundCoins([99,101,103,105,107]);
  addArcCoins(119,ARC);
  addGroundCoins([134,136,138,140,142]);
  addArcCoins(163,ARC);
  addGroundCoins([178.5,181,183.5,186,188.5]);
  addArcCoins(242,HIGH_ARC);
  addGroundCoins([258.5,260.5,262.5,264.5,266.5]);
  addArcCoins(352,ARC);
  addGroundCoins([509.5,511.5,513.5,515.5,517.5]);
  addArcCoins(561,ARC);
  addGroundCoins([642.2,643.9,645.6,647.3,649]);
  addArcCoins(845,ARC);
  for(const c of coinSpecs)specs.push(c);
  specs.sort((a,b)=>a.x-b.x);
  const slope=x=>0.16+2.6*0.06*Math.cos(0.06*x)+1.2*0.13*Math.cos(0.13*x+1.1)+0.31*0.235*Math.cos(0.235*x+2.2);
  const groundAngle=x=>Math.atan(slope(x));
  const run={length:LENGTH,x:0,y:0,speed:BASE,angle:0,grounded:true,time:0,score:0,bells:0,coins:0,shield:false,saves:0,flips:0,gap:START_GAP,stun:0,status:'running',items:[]};
  let air=0,spin=0;
  let hit=new Set();
  function makeItems(){
    return specs.map(s=>({
      x:s.x,
      y:s.y!==undefined?s.y:(s.type==='rock'||s.type==='log'?snowHeight(s.x):snowHeight(s.x)-(s.high?(s.x===875?5.7:3.92):0.82)),
      type:s.type,taken:false
    }));
  }
  run.reset=function(){
    run.x=0;run.y=snowHeight(0);run.speed=BASE;run.angle=groundAngle(0);
    run.grounded=true;run.time=0;run.score=0;run.bells=0;run.coins=0;run.shield=false;run.saves=0;run.flips=0;
    run.gap=START_GAP;run.stun=0;run.status='running';
    run.items=makeItems();
    air=0;spin=0;hit=new Set();
    return run;
  };
  run.jump=function(){
    if(run.status!=='running'||!run.grounded||run.stun>0)return false;
    run.grounded=false;air=0;spin=0;
    return true;
  };
  function step(h,held){
    let dx=0;
    if(run.stun>0){
      run.stun=Math.max(0,run.stun-h);
    }else{
      // 斜坡分力与阻力共同决定滑行速度，空中保持水平惯性。
      if(run.grounded){
        const accel=9.8*slope(run.x)-.004*run.speed*run.speed
        run.speed=run.speed<BASE?Math.min(BASE,run.speed+4.5*h):Math.max(BASE,Math.min(MAX,run.speed+accel*h))
      }
      dx=run.speed*h;run.x+=dx;
    }
    // 雪浪速度随路程提高，留出连续失误后的追赶机会。
    const chase=Math.max(WAVE,Math.min(run.speed-1.8,11+run.x*.012))
    run.gap=Math.min(32,run.gap+dx-chase*h);
    if(run.gap<=0){
      run.gap=0;run.status='lost';run.time+=h;
      if(run.grounded){run.y=snowHeight(run.x);run.angle=groundAngle(run.x);}
      return;
    }
    if(!run.grounded){
      air+=h;
      if(held||spin>Math.PI*1.18){
        spin=Math.min(TWO,spin+SPIN*h);
      }else{
        const done=Math.floor(spin/TWO+1e-6),target=done*TWO,d=target-spin;
        spin=Math.abs(d)<=RECOVER*h?target:spin+Math.sign(d)*RECOVER*h;
      }
      if(air+1e-9>=JUMP_TIME){
        const n=Math.floor(spin/TWO+1e-6);
        if(n>0){
          run.flips+=n;run.score+=150*n;
          run.speed=Math.min(MAX,run.speed+1.5*n);
        }
        run.grounded=true;air=0;spin=0;
      }
    }
    if(run.grounded){
      run.y=snowHeight(run.x);run.angle=groundAngle(run.x);
    }else{
      const u=air/JUMP_TIME,alt=4*JUMP_H*u*(1-u);
      const from=run.x-air*run.speed,to=from+JUMP_TIME*run.speed
      const arc=snowHeight(from)*(1-u)+snowHeight(to)*u-alt
      run.y=Math.min(arc,snowHeight(run.x)-alt*.76)
      run.angle=groundAngle(from)*(1-u)+groundAngle(to)*u+spin;
    }
    for(let i=0;i<run.items.length;i++){
      const it=run.items[i];
      if(it.taken)continue;
      const dx=it.x-run.x;
      if(dx>1.2||dx<-1.2)continue;
      if(it.type==='rock'||it.type==='log'){
        if(hit.has(i))continue;
        const rad=it.type==='log'?0.85:0.6,hgt=it.type==='log'?0.58:0.5;
        if(Math.abs(dx)<rad&&run.y>snowHeight(run.x)-hgt-.15){
          hit.add(i);it.taken=true;
          if(run.shield){
            run.shield=false;run.saves+=1;
          }else{
            run.grounded=true;air=0;spin=0;run.y=snowHeight(run.x);run.angle=groundAngle(run.x);
            run.stun=0.45;
            run.speed=Math.max(4.5,run.speed*0.42);
            run.gap=Math.max(0,run.gap-7);
            if(run.gap<=0){run.status='lost';run.time+=h;return;}
          }
        }
      }else if(Math.abs(dx)<0.85&&Math.abs(it.y-(run.y-1.04))<1.54){
        it.taken=true;
        if(it.type==='coin'){
          run.coins+=1;run.score+=10;
          if(run.coins%10===0)run.shield=true;
        }else if(it.type==='bell'){run.bells+=1;run.score+=100;}
        else{run.speed=Math.min(MAX,run.speed+3);run.score+=50;}
      }
    }
    run.time+=h;
    if(run.x>=LENGTH){
      run.x=LENGTH;run.grounded=true;air=0;spin=0;run.stun=0;
      run.y=snowHeight(LENGTH);run.angle=groundAngle(LENGTH);run.status='won';
    }
  }
  run.tick=function(dt,held){
    if(run.status!=='running')return run;
    dt=Number(dt);
    if(!Number.isFinite(dt)||dt<=0)return run;
    held=!!held;
    let left=dt;
    while(left>1e-12&&run.status==='running'){
      const h=Math.min(left,STEP);
      step(h,held);
      left-=h;
    }
    return run;
  };
  return run.reset();
}
