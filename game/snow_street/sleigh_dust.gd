extends Control
## 雪花和微光由放映时间采样，暂停、存读、回看同一帧时不会跳动。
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
	var c:=Color("ffdd88")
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
	if not sky.train.visible:return
	if t>=7.14 and (t<10.48 or (t>16.25 and t<19.7) or t>=28.33):
		var tail:Vector3=sky.santa.to_global(Vector3(-.964,.338,.0))
		var y:=smoothstep(16.8,19.6,t)*(1.-smoothstep(27.31,28.189,t))
		for j in 118:
			var f:=fposmod(j*.01721+t*1.07,1.)
			var x:=f*5.83
			var q:=tail+Vector3(-x,.056*sin(j*7.3)+.215*sin(x-.613*t)-.57*f*f+(f*.442)*sin(j*49.),.35*cos(j*3.45))
			if not sky.cam.is_position_behind(q):
				var pos:=screen(q)
				var fade:float=(1.-f)*(1.-y)*.91
				if j%5==0:star(pos,h*.006*(1.38-f),fade,j*.651+t*.49)
				else:draw_circle(pos,h*.0024,Color(c,fade),true,-1,true)
	if t>=10.48 and t<12.76:
		var nose:Vector3=sky.deer[0].get_node("Head").to_global(Vector3(.512,.145,.064))
		var center:=screen(nose)
		glow(center,h*.091,Color(1.,.251,.114,.216))
		for j in 2:
			var dt:=t-10.614-j*.84
			if dt<0. or dt>1.03:continue
			for i in 14:
				var u:=dt-.012*i
				if u<0.:continue
				var p:=center+h*Vector2(.074+u*.214+.064*sin(i*3.14+.4*i)*u,.03-.173*u*u+.063*cos(i*3.43)*u)
				glow(p,h*(.018+.108*u),Color(.883,.979,1.,.282*sqrt(1.-minf(u,1.))))
	if t>=12.76 and t<16.25:
		var head=sky.santa.get_node("Head")
		for i in 2:
			var dt:=t-14.008-.262*i
			if absf(dt)>.298:continue
			var lens:=Vector3(.10,.27,0)+Basis(Vector3.UP,.75)*Vector3(.146*(i*2.-1.)+dt*.277,-.032,.393)
			var pos:=screen(head.to_global(lens))
			var flash:=1.-smoothstep(.02,.294,absf(dt))
			star(pos,.038*h*flash,.943*flash,.46*t)
	if t>=18.936 and t<19.7:
		var dt:=t-18.936
		var start:=screen(Vector3(2.01,-.407,.77))
		for j in 34:
			var f:=float(j)/34.
			var p:=start+h*Vector2(dt*.437*sin(j*3.674),-.503*dt*f+.69*dt*dt)
			draw_circle(p,h*.0037*(1.-f*.42),Color(.874,.939,1.,1.-smoothstep(.42,.715,dt)),true,-1.,true)
