// 分镜沿用 castFor 的泡汤位置。起跳、转向和水中回弹均按片段时间求值。
function bathMotion(mode,t,cast){
  const ease=storyEase,band=storyBand,arc=storyArc
  const pi=Math.PI
  if(mode===6){
    const rim=5.04,edge=3.382
    cast.forEach((a,j)=>{
      const u=t-j*.62,seat=a.z,rest=a.y,dir=j?-1:1
      // 左边从矮凳起跳，右边从木垫起跳，避开两者之间的水桶。
      const floor=j?4.154:4.577,launch=j?18.544:17.053
      const ready=ease(u,.24,1.03)
      const jump=ease(u,1.18,2.26),out=ease(u,6.48,7.46),land=ease(u,7.73,8.59)
      const wet=band(u,2.04,2.31,6.42,6.74)
      const bounce=band(u,2.19,2.36,2.4,2.92)
      const wave=band(u,2.33,3.14,5.89,6.44)
      const kick=arc(u,1.18,2.26),rise=arc(u,6.48,7.46),drop=arc(u,7.73,8.59)
      const step=Math.sin(u*13)*(band(u,.24,.39,.9,1.05)+band(u,8.59,8.74,9.13,9.34))
      const shake=band(u,8.63,8.74,9.05,9.31)*Math.sin(27*u)
      a.x=launch+(a.x-launch)*(jump-land)
      a.z=4.51-.39*ready+(seat-4.12)*jump+(edge-seat)*out+(4.12-edge)*land+.39*ease(u,8.59,9.34)
      a.y=floor+(rest-floor)*jump+(j?1.15:.91)*kick-.079*bounce+.021*wave*Math.sin(u*4)
        +(rim-rest)*out+.634*rise+(floor-rim)*land+.457*drop+.016*Math.abs(step)
      a.yaw=dir*(pi-.21*ready-2.47*ease(u,1.42,2.34)+.36*wave-.46*ease(u,5.79,6.53)+.14*shake)
      a.pitch=.21*band(u,.71,1.06,1.17,1.46)-.21*kick+.14*bounce-.15*wave+.19*rise+.17*drop
      a.step=step
      a.roll=.09*shake+.06*wave*Math.sin(3*u)
      a.cup=.36*(kick+rise+drop)
      a.lift=9*(kick+rise+drop)
      a.immersion=wet
      a.swim=.46*wave*Math.sin(5*u)
      a.face=kick>.36||rise>.46?'wow':bounce>.26||Math.abs(shake)>.55?'squeeze':
        u>4.04&&u<5.65?'sleep':wave>.24||u>8.61?'beam':'smile'
      a.splash=arc(u,2.12,2.83)+arc(u,6.41,6.94)
    })
    return
  }
  // 沿闭合曲线绕开前排 Yesbi 和池边四位伙伴，用切线控制划水时的朝向。
  const swimmer=cast.find(a=>a.id===0)
  const x0=swimmer.x,z0=swimmer.z
  const travel=ease(t,1.16,10.46)
  const angle=travel*2*pi
  const stroke=band(t,.56,1.55,10.03,10.87)
  const turn=band(t,.2,1.35,10.28,11.64)
  const c=Math.cos(angle),s=Math.sin(angle)
  swimmer.x=x0+.6*(1-c)-.32*s
  swimmer.z=z0+.96*(1-c)+.24*s
  const tangent=Math.atan2(.6*s-.32*c,.96*s+.24*c)
  const yaw=tangent+(angle>pi&&tangent<0?2*pi:0)
  swimmer.yaw=swimmer.yaw*(1-turn)+yaw*turn+(1-turn)*(angle>pi?2*pi:0)
  swimmer.pitch=.32*stroke-.1+.061*Math.sin(t*5)
  swimmer.swim=stroke*Math.sin(t*7)
  swimmer.roll=.124*swimmer.swim
  swimmer.face=t>10.3?'laugh':t>5.3&&t<6?'squeeze':stroke>.7?'beam':'smile'
  for(const a of cast){
    a.immersion=1
    a.y+=.015*Math.sin(t*4+a.id)
    if(a===swimmer)continue
    const look=Math.atan2(swimmer.x-a.x,swimmer.z-a.z)
    const follow=band(t,.42+a.id*.11,2.55,9.6,11.41)
    a.yaw+=.82*Math.sin(look-a.yaw)*follow
    a.swim=.48*follow*Math.sin(4.7*t+a.id)
    a.pitch=-.13+.082*follow*Math.sin(3*t+a.id)
    a.face=follow>.52&&t>2+a.id*.61?'beam':t>10.46?'laugh':'smile'
  }
}
