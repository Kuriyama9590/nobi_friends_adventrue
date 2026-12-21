// 同时供双击落地、键盘移动及离线通行测试使用。X 向东，Z 向南。
const footPaths06=[
  ...walkways06,
  ...crossings06.map(x=>[x-1.81,24.3,x+1.81,29.3]),
  [-56.6,32,-45.5,34.13],[4.98,57.2,7.02,60.37],
  ...buildings06.map(([,x,z,w],i)=>[x-w/2+.25,z-[4,4,1.9,3.4,2,3][i],x+w/2-.25,z-.94])
]
function walkable06(x,z){
  if(x< -77.7||x>96.8||!footPaths06.some(([l,n,r,s])=>x>=l&&x<=r&&z>=n&&z<=s))return false
  // 雨棚下只有中间通道和灯笼广场可走，柜台前留有转身余量。
  if(x> -62&&x< -36&&z> -35.96&&z<17.96&&Math.abs(x+49)>3.96&&Math.abs(z+9)>3.02)return false
  if(z>45&&z<46.32&&x< -44.9&&x> -61)return false
  if(x>=1.65&&x<=10.35){
    if(z>=51&&z<=52.15&&Math.abs(x-6)>1.04)return false
    if(z>52&&z<57.24&&(x<3.42||x>8.58))return false
    if(z>=57.24&&Math.abs(x-6)>1.02)return false
    if(Math.abs(z-58.01)<.37&&Math.abs(x-6)>.576)return false
  }
  if(x>73.7&&x<93.3&&(z<21.78||z>31.82))return false
  if(z>24.53&&z<29.07&&!crossings06.some(c=>Math.abs(x-c)<1.77))return false
  if(z>32&&z<=32.6&&[-72,-61,-43,-27,-9,2,21,39,60].some(p=>Math.abs(x-p)<.37))return false
  return true
}
function walkStep06(x,z,dx,dz){
  // 分步移动。贴着墙斜走时只截断垂直于墙的一轴。
  const n=Math.max(1,Math.ceil(Math.hypot(dx,dz)/.085))
  dx/=n;dz/=n
  for(let k=0;k<n;k++){
    if(walkable06(x+dx,z))x+=dx
    if(walkable06(x,z+dz))z+=dz
  }
  return [x,z]
}
function streetHeight06(x,z,height=1.56){
  return Math.min(10,Math.max(.48,height))+(z>57&&Math.abs(x-6)<1.2?.36*Math.min(1,(z-57)/.99):0)
}
// 环绕镜头在屋里、河上或空中时，从取景点附近最近的步道起步。
function streetLanding06(x,z){
  if(walkable06(x,z))return [x,z]
  let best=Infinity,spot=[10,23]
  for(const [l,n,r,s] of [...footPaths06,[-52,-35,-46,17],[-61,-11,-37,-7],[5.2,51,6.8,60]]){
    const X=Math.min(96,Math.max(-77,Math.min(r-.39,Math.max(l+.39,x))))
    const Z=Math.min(s-.39,Math.max(n+.39,z)),d=Math.hypot(X-x,Z-z)
    if(d<best&&walkable06(X,Z)){best=d;spot=[X,Z]}
  }
  return spot
}
function streetKeys06(canvas,start,exit,ring){
  const active=new Set(),codes=['KeyW','KeyS','KeyA','KeyD','ArrowUp','ArrowDown','ArrowLeft','ArrowRight','KeyQ','KeyE','PageUp','PageDown']
  const clear=()=>active.clear()
  window.addEventListener('blur',clear)
  document.addEventListener('visibilitychange',clear)
  window.addEventListener('keyup',e=>active.delete(e.code))
  window.addEventListener('keydown',e=>{
    if(e.altKey||e.ctrlKey||e.metaKey||e.isComposing||e.target.isContentEditable||/INPUT|TEXTAREA|SELECT/.test(e.target.tagName))return
    if(e.code==='KeyF'&&!e.repeat){ring();return}
    if(e.code==='KeyG'&&!e.repeat){exit();return}
    if(e.code.startsWith('Shift')){active.add(e.code);return}
    if(!codes.includes(e.code))return
    e.preventDefault()
    if(e.repeat)return
    canvas.focus({preventScroll:true})
    start()
    active.add(e.code)
  })
  const held=(...keys)=>+keys.some(k=>active.has(k))
  function step(v,dt){
    if(!active.size)return false
    const ahead=held('KeyW','ArrowUp')-held('KeyS','ArrowDown')
    const right=held('KeyD')-held('KeyA')
    const yaw=held('KeyQ','ArrowLeft')-held('KeyE','ArrowRight')
    const tilt=held('PageDown')-held('PageUp')
    if(!ahead&&!right&&!yaw&&!tilt)return false
    v.a+=yaw*96*dt
    v.p=Math.max(-68,Math.min(78,v.p+tilt*66*dt))
    const a=v.a*Math.PI/180,s=Math.sin(a),c=Math.cos(a)
    const length=dt*(held('ShiftLeft','ShiftRight')?6.8:2.85)/Math.max(1,Math.hypot(right,ahead))
    const [x,z]=walkStep06(v.x,v.z,(right*c-ahead*s)*length,(-ahead*c-right*s)*length)
    v.x=x;v.z=z;v.y=streetHeight06(x,z,v.height)
    return true
  }
  return {step,clear}
}
