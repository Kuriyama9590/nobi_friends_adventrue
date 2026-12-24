extends Control
## 雪花和微光由放映时间采样，暂停、存读、回看同一帧时不会跳动。
const Flight=preload("res://snow_street/sleigh_flight.gd")
const Wake=preload("res://snow_street/sleigh_wake.gd")
var sky
var soft:=false
var cloud:GradientTexture2D

func _ready()->void:
	cloud=GradientTexture2D.new()
	cloud.fill=GradientTexture2D.FILL_RADIAL
	cloud.fill_from=Vector2(.5,.5)
	cloud.fill_to=Vector2(1.,.5)
	cloud.width=108
	cloud.height=108
	var ramp:=Gradient.new()
	ramp.offsets=PackedFloat32Array([0.,.134,.35,.62,1.])
	ramp.colors=PackedColorArray([Color.WHITE,Color(1.,1.,1.,.69),Color(1.,1.,1.,.276),Color(1.,1.,1.,.079),Color(1.,1.,1.,0.)])
	cloud.gradient=ramp

func pose(s,still:bool)->void:
	sky=s
	soft=still
	show()
	queue_redraw()

func glow(p:Vector2,r:float,c:Color)->void:
	if r>0. and c.a>.0:draw_texture_rect(cloud,Rect2(p-Vector2.ONE*r,Vector2.ONE*(2.*r)),false,c)

func star(p:Vector2,r:float,a:float,spin:=0.)->void:
	if r<.6:return
	var pts:=PackedVector2Array()
	for i in 8:
		var v:=Vector2.RIGHT.rotated(i*.785398+spin)
		pts.append(p+v*r*(.213 if i%2 else 1.22 if i%4 else .81))
	draw_colored_polygon(pts,Color(1.,.984,.739,a))
	glow(p,2.82*r,Color(1.,.667,.074,a*.46))
	draw_circle(p,.214*r,Color(1.,1.,1.,a),true,-1.,true)

func screen(p:Vector3)->Vector2:
	return sky.cam.unproject_position(p)

func _draw()->void:
	if not sky or not is_instance_valid(sky.cam) or not sky.visible:return
	var t:float=sky.age
	var h:=size.y
	var ar:=size.x/maxf(h,1.)
	if sky.sleeps.stage.visible:
		var w=sky.sleeps
		draw_rect(Rect2(Vector2.ZERO,size),Color(.095,.101,.244,.173 if t<22.35 or t>=29.65 else .057))
		var lamp:=screen(Vector3(4.586,5.636,1.37))
		glow(lamp,h*.224,Color(.999,.594,.137,.507))
		if t>23.46:
			var bow:=screen(w.present.bow.global_position+Vector3(0,.057,.037))
			var glint:float=smoothstep(26.73,27.127,t)*(1.-smoothstep(27.173,27.85,t))
			glow(bow,h*.185,Color(1.,.677,.116,.31+.25*glint))
			star(bow,h*(.011+.041*glint),.55+.4*glint,t*.66)
		for j in 39:
			var p:=Vector3(4.32+fposmod(7.072*j+.071*t,3.5),5.39+fposmod(.277*j-t*.19,1.814),.26)
			var a:=screen(p)
			if a.y>0. and a.y<h*.68:draw_circle(a,h*.00186,Color(.941,.968,1.,.401),true,-1.,true)
		return
	if t>=3.2 and t<8.78:meteor_dust(t,h,ar)
	# 前、中、后三层缓雪。窗外和广角雪镇的飘落速度不同。
	for i in 99:
		var depth:=fposmod(i*.3561+.064,.951)
		var speed:float=.039+depth*.113
		var x:=fposmod(i*.484849-.063*t-.014*sin(i+t*.72)-speed*t*.259,1.08)-.04
		var p:=Vector2(x*size.x,h*(fposmod(i*.61941+t*speed,1.08)-.04))
		var r:=h*(.000792+.00372*pow(depth,3.))
		var a:=.291+.431*(1.-depth)
		if depth>.71:glow(p,r*4.,Color(.898,.936,1.,a*.43))
		else:draw_circle(p,r,Color(.891,.93,1.,a),true,-1.,true)
	if t>=Flight.PARCEL and t<Flight.ROOFTOP:chimney_sparks(t,h)
	if not sky.train.visible:return
	if Wake.showing(t):stardust(t,h)
	if t>=10.48 and t<12.76:
		var nose:Vector3=sky.deer[0].get_node("Head/Nose").global_position
		var center:=screen(nose)
		# 铃声响起时，让月光在两枚铜铃的下沿依次闪过。
		if not soft:
			for i in 2:
				var glint:=1.-smoothstep(.012,.166,absf(t-11.48-.134*i))
				if glint<=0.:continue
				var bell:Node3D=sky.deer[i].get_node("Bell")
				star(screen(bell.to_global(Vector3(.076,-.143,.043))),h*(.022-.009*i)*glint,.87*glint,t*2.)
		for j in 2:
			var dt:=t-10.614-j*.84
			if dt<0. or dt>1.03:continue
			for i in 14:
				var u:=dt-.012*i
				if u<0.:continue
				var p:=center+h*Vector2(.013+u*.184+.041*sin(i*3.14+.4*i)*u,.014+.084*u-.184*u*u+.04*cos(i*3.43)*u)
				glow(p,h*(.009+.084*u),Color(.883,.979,1.,.215*sqrt(1.-minf(u,1.))))
	if t>=12.76 and t<16.25:
		var head=sky.santa.get_node("Head")
		for i in 2:
			var dt:=t-14.008-.262*i
			if absf(dt)>.298:continue
			var lens:=Vector3(.10,.27,0)+Basis(Vector3.UP,.75)*Vector3(.146*(i*2.-1.)+dt*.277,-.032,.393)
			var pos:=screen(head.to_global(lens))
			var flash:=1.-smoothstep(.02,.294,absf(dt))
			star(pos,.038*h*flash,.943*flash,.46*t)
	if not soft and t>=Flight.FEET and t<19.7:powder(t,h)

# 星屑留在出生位置，各自减速、旋转再落下。五个音对应五颗稍大的星星。
func meteor_dust(t:float,h:float,ar:float)->void:
	var offset:=Vector2(.5*ar,0.)
	var fade:=1.-smoothstep(7.085,8.64,t)
	var tip:=Flight.meteor(t,ar)
	if tip.w<=.001:return
	for n:float in Flight.NOTES:
		var dt:=t-n
		var beat:=1.-smoothstep(.0,.177,absf(dt))
		if beat>0.:
			var pos:=(offset+Vector2(tip.x,tip.y))*h
			star(pos,h*(.043+.024*beat),tip.w*(.38+.52*beat),t*.82)
			glow(pos,h*.157,Color(1.,.649,.216,beat*.33))
		if dt<=0. or dt>=.99:continue
		var origin:=Flight.meteor(n,ar)
		var point:=offset+Vector2(origin.x+.077*dt,origin.y+.108*dt*dt-.073*dt)
		var flash:=fade*smoothstep(.0,.19,dt)*(1.-smoothstep(.19,.99,dt))
		star(point*h,.017*h*flash,flash*.93,.67*dt)
	if soft:return
	for i in 132:
		var age:=fposmod(t+.93236*i,1.45)
		var when:=t-age
		if when<3.545 or when>7.27:continue
		var head:=Flight.meteor(when,ar)
		var f:=age/1.45
		var drift:=fposmod(i*.372421,.999)
		var v:=fposmod(i*.62963,.991)-.495
		var point:=offset+Vector2(head.x,head.y)
		point.x+=age*(.047+.13*drift)*(1.-.51*f)
		point.y+=age*(.319*v+.139*age-.043)
		if point.y>.67:continue
		var sheen:=.57+.43*pow(cos(t*3.31+i*5.389),2.)
		var a:=head.w*fade*sheen*(1.-smoothstep(.29,1.,f))*smoothstep(.0,.041,f)
		var r:=h*(.001+.0026*drift*drift)
		if i%5==0:
			star(h*point,r*2.39,a,age*1.44+i)
		else:
			var col:=Color(1.,.796,.421,a) if i%3 else Color(.72,.921,1.,a)
			draw_circle(h*point,r,col,true,-1.,true)
			col.a*=.29
			glow(h*point,r*4.,col)

func stardust(t:float,h:float)->void:
	var release:=1.-smoothstep(Flight.RUNNERS,Flight.RUNNERS+.83,t) if t<Flight.LIFT else 1.
	for side:float in [-1.,1.]:
		var tip:=screen(Flight.wake_point(t,side,soft))
		var glow_now:=Wake.intensity(t)
		glow(tip,.047*h,Color(1.,.7,.21,.67*glow_now))
		star(tip,.009*h,.94*glow_now,.42*t*side)
	for j in 154:
		# 颗粒在出生后沿自身轨迹飘动，暂停或读档可复现。
		var side:=1. if j%2 else -1.
		var dt:=fposmod(j*.9467+t,Wake.HISTORY)
		var f:=dt/Wake.HISTORY
		var a:=release*Wake.intensity(t-dt)*(1.-smoothstep(.27,1.,f))*smoothstep(.0,.116,dt)
		if a<.015:continue
		var point:=Wake.path(t,dt,side,soft)
		point.y+=dt*(.26*sin(j*56.81)-.05*dt+.041*sin(t*2.+j))
		point.z+=dt*.22*cos(j*5.14)
		if sky.cam.is_position_behind(point):continue
		var p:=screen(point)
		if p.x<-.035*h or p.x>size.x+.035*h:continue
		var flicker:=.74+.26*sin(6.85*t+3.3*j)
		var r:=h*lerpf(.0033,.0012,f)*flicker
		if j%5==0:star(p,r*(2.72+1.76*cos(j)),a*.95,j*.651+t*.49)
		else:
			if j%3==1:glow(p,r*4.,Color(1.,.57,.112,.58*a))
			draw_circle(p,r,Color(1.,.847,.456,a*flicker),true,-1.,true)

func chimney_sparks(t:float,h:float)->void:
	var opening:=screen(sky.chimney.to_global(Vector3(0,2.052,0)))
	var puff:=smoothstep(29.93,30.4,t)*(1.-smoothstep(30.46,31.24,t))
	var bow:=screen(sky.parcel.bow.global_position)
	var wink:=1.-smoothstep(.028,.31,absf(t-29.64))
	if t<30.22:star(bow,h*(.009+.02*wink),.73,t*1.13)
	if puff<=0.:return
	glow(opening,h*.194,Color(1.,.655,.133,.85*puff))
	for j in 33:
		var dt:=t-30.044-.231*fposmod(j*.618,1.)
		if dt<0. or dt>1.:continue
		var a:=j*3.77
		var p:=opening+h*Vector2(cos(a)*(.102+.168*dt),-dt*(.28+.265*sin(a)+.163*dt))
		if j%4==1:star(p,h*.0096,puff*.89,a+dt)
		else:draw_circle(p,.0028*h,Color(1.,.935,.712,puff),true,-1.,true)

func powder(t:float,h:float)->void:
	for i in 2:
		for leg in 4:
			var dt:=t-Flight.contact(i,leg)
			if dt<0. or dt>.49:continue
			var start:=screen(sky.deer[i].get_node("L%d/Shin/Sole"%leg).global_position)
			var fade:=1.-smoothstep(.06,.49,dt)
			glow(start+h*Vector2(-.051,-.075)*dt,h*(.012+.096*dt),Color(.95,.98,1.,fade*.67))
			for j in 9:
				var f:=float(j)/9.
				var p:=start+h*Vector2(dt*(.156*sin(j*3.674+leg)-.038),minf(0.,-.351*dt*f+.82*dt*dt))
				draw_circle(p,h*.003*(1.-f*.42),Color(.929,.968,1.,fade*.94),true,-1.,true)
	if t<Flight.RUNNERS:return
	# 橇板下压出的两蓬雪慢一步落回屋顶。
	for j in 44:
		var born:=Flight.RUNNERS+.39*float(j)/44.
		var dt:=t-born
		if dt<0. or dt>.57:continue
		var p:=Flight.frame(born,false)*Vector3(.684-.29*sin(j*5.21),.043,.42 if j%2 else -.42)
		p.x+=dt*(.27+.62*sin(j*4.52))
		p.y+=maxf(0.,dt*(.78+.55*cos(j*11.47)-2.46*dt))
		var fade:=(1.-smoothstep(.09,.57,dt))*(1.-smoothstep(Flight.RUNNERS,Flight.STOP,born))
		glow(screen(p),h*(.01+dt*.047),Color(.945,.978,1.,.74*fade))
