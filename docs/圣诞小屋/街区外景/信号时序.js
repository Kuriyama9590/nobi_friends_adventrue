// 06B 预览的模拟时钟。交通、灯具和回归脚本共用这一个快照。
// 每 24 秒在下一个站位等灯。边界外行驶并换车，不在街中央重置位置。
function streetCycle(t) {
  const crossings=[-49,-25,10,47]
  const turn=Math.floor(t/24),p=t-24*turn
  const light=p<9||p>=23?'red':p<21?'green':'amber'
  const walk=p>=1&&p<8
  const stops=[-94,...crossings.map(x=>x-5.25),138]
  const cars=[],people=[]
  const s=Math.min(12,Math.max(0,p-9))
  // 两秒起步，两秒刹车。停车时前牌照距停止线近边约 29 厘米。
  const u=(s<2?s*s/4:s<=10?s-1:10-(12-s)**2/4)/10
  const v=Math.min(1,s/2,(12-s)/2)/10
  for(let i=0;i<stops.length-1;i++){
    if((turn-i)%3!==0)continue
    const distance=stops[i+1]-stops[i]
    cars.push({id:(turn-i)/3,x:stops[i]+u*distance,z:26.8,speed:v*distance})
  }
  crossings.forEach((x,i)=>{
    const dir=(turn+i)%2?1:-1
    const k=Math.min(1,Math.max(0,(p-1.21-i*.15)/5.98))
    people.push({x,z:26.8+dir*(k-.5)*6.6,dir,moving:k>0&&k<1})
  })
  return {light,walk,cars,people,crossings,phase:p}
}
