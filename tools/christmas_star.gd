extends SceneTree
## 《星星，等一下！》动态分镜。场景独立于小屋存档，时间单位为秒。
const Play = preload("res://nobi_study/play_moves.gd")
const Star = preload("res://nobi_study/star_toss.gd")
const Ensemble = preload("res://nobi_study/ensemble.gd")
const Relay = preload("res://nobi_study/relay.gd")
const Rabbit = preload("res://nobi_study/nobi.gd")
const Carrot = preload("res://nobi_study/yesbi.gd")
const TARGET = Vector2(640,112)
const ORDER = [0,3,4,2,1]
const OUT = "res://builds/星星接力/frames/"
var scene = Winter.new()
var cam = Camera3D.new()
var star = Star.new()
var cast = []
var t = 0.0

class Winter extends Node2D:
	var focus = Vector2.ZERO
	var zoom = 1.0
	var time = 0.0
	var shadows = []
	var sun = Vector2.ZERO
	var glow:Texture2D
	var sky:Texture2D

	func _ready():
		var ramp = Gradient.new()
		ramp.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.27),Color(1,1,1,0)])
		ramp.offsets = PackedFloat32Array([0,0.45,1])
		glow = GradientTexture2D.new()
		glow.gradient = ramp
		glow.fill = GradientTexture2D.FILL_RADIAL
		glow.fill_from = Vector2(0.5,0.5)
		glow.fill_to = Vector2(1,0.5)
		glow.width = 128
		glow.height = 128
		sky = GradientTexture2D.new()
		sky.fill_to = Vector2.DOWN
		sky.gradient = Gradient.new()
		sky.gradient.colors = PackedColorArray([Color("101f46"),Color("205580"),Color("72c2ce")])
		sky.gradient.offsets = PackedFloat32Array([0,0.59,1])

	func dot(x,y,r,c):
		draw_circle(Vector2(x,y),r,Color(c),true,-1,true)

	func halo(p,r,c):
		draw_texture_rect(glow,Rect2(p-Vector2.ONE*r,Vector2.ONE*2*r),false,Color(c))

	func poly(points,c):
		draw_colored_polygon(PackedVector2Array(points),Color(c))

	func oval(p,w,h,c):
		var pts = []
		for i in 48:
			pts.append(p+Vector2(w*cos(TAU*i/48),h*sin(TAU*i/48)))
		poly(pts,c)

	func glint(p,r):
		if r<0.6: return
		for v in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			poly([p+v*r,p+v.orthogonal()*r*0.21,p-v.orthogonal()*r*0.21],"fff2bc")

	func pine(x,y,w,h,big):
		for k in 5:
			var a = Vector2(x,y+k*h*0.165)
			var b = w*(0.32+k*0.17)
			var d = h*0.34
			var edge = []
			for j in 41:
				var u = (j-20)/20.0
				edge.append(a+Vector2(u*b,d*(1.0-0.16*u*u)+b*0.025*cos(PI*5*u)))
			poly([a]+edge,"10394a" if big else "24506d")
			var rim = []
			for v in edge:
				rim.append(a+(v-a)*Vector2(1,0.89))
			poly([a]+rim,["28776e","1f6864","1b595c","184f54","144454"][k] if big else "316883")
			if not big:
				poly([a]+rim.slice(0,41,2),"93c9d9" if k<3 else "71a9bf")
				continue
			for j in range(0,41,8):
				oval(rim[j]+Vector2(0,-1),b*0.094,5,"c3e5ec")
			var strand = []
			for j in 40:
				var q = (j-19.5)/19.5
				strand.append(a+Vector2(0.85*b*q,d*(0.8-0.14*q*q)))
			draw_polyline(strand,Color("c78d5e"),1.9,true)
			for j in 2*k+5:
				var u = (j-k-2)/float(k+2)
				var p = a+Vector2(0.85*b*u,d*(0.80-0.14*u*u))
				var lit = smoothstep(35.25+0.65*k+0.38*u,35.58+0.65*k+0.38*u,time)
				var c = Color(["ffd67c","ff8173","ffe7a3","90ffdc"][(k*3+j)%4])
				if lit>0:
					halo(p,lit*(41+6*sin(time*5+j)),Color(c,0.87))
				dot(p.x,p.y,6,Color("a1544e").lerp(c,lit))
				dot(p.x-1,p.y-2,2.4,Color("ffffff",0.38+lit*0.62))

	func cottage(x,y,s):
		var p = Vector2(x,y)
		draw_rect(Rect2(p+Vector2(-87,-102)*s,Vector2(174,117)*s),Color("544663"))
		draw_rect(Rect2(p+Vector2(40,-178)*s,Vector2(21,80)*s),Color("693e50"))
		poly([p+Vector2(-112,-94)*s,p+Vector2(0,-196)*s,p+Vector2(112,-94)*s],"a04951")
		draw_polyline([p+Vector2(-116,-100)*s,p+Vector2(0,-204)*s,p+Vector2(116,-100)*s],Color("ddf5ff"),16*s,true)
		for j in [-1,0,1]:
			var m = p+Vector2(51*j,-51)*s
			halo(m,61*s,"ff945b9f")
			for side in [-1,1]:
				for row in [-1,1]:
					draw_rect(Rect2(m+Vector2(side*8-6,row*10-8)*s,Vector2(12,16)*s),Color("ffde93"))

	func _draw():
		draw_set_transform(Vector2(640,360)-focus*zoom,0,Vector2.ONE*zoom)
		draw_texture_rect(sky,Rect2(-900,-220,3300,685),false)
		for i in 138:
			var p = Vector2((i*591)%1967-310,(i*i*31)%419-56)
			dot(p.x,p.y,1.5,"bfddea")
			if i%9==0: glint(p,5+2*cos(time*3+i))
		halo(Vector2(1014,138),153,"fce5be68")
		dot(1014,138,46,"ffefcc")
		for i in range(-2,12):
			pine(163*i,178+51*sin(i*48),110,265,false)
		for x in [-165,108,340,950,1190,1440,1650]:
			cottage(x,450,0.87+0.1*sin(x))
		draw_rect(Rect2(-900,443,3300,750),Color("a5cade"))
		oval(Vector2(675,643),1300,209,"d4e7f2")
		for j in range(-1,3):
			var wire = []
			for i in 65:
				var u = i/64.0
				wire.append(Vector2((j+u)*640,11+316*u*(1-u)))
			draw_polyline(wire,Color("162e48"),4,true)
			for i in range(2,65,5):
				var p = wire[i]+Vector2(0,6)
				halo(p,33,"ffb85588")
				dot(p.x,p.y,5,"ffe9b1")
		oval(Vector2(640,487),338,32,"87adca")
		pine(640,114,300,391,true)
		for i in 150:
			dot((i*419)%1951-335,475+(i*i*17)%295,1+i%3,"ffffffab")
		oval(Vector2(640,589),654,117,"a5c5db")
		oval(Vector2(640,586),649,108,"e3f3fc")
		oval(Vector2(640,585),621,98,"c4ddec")
		for i in 22:
			var a = i*TAU/22
			glint(Vector2(640+578*cos(a),585+81*sin(a)),7)
		for s in shadows:
			oval(s[0],s[1],s[1]*0.19,"46688c44")
			oval(s[0],s[1]*0.7,s[1]*0.12,"46688c44")
		for i in 173:
			dot(fposmod(i*71+time*17+12*sin(time+i),1950)-320,fposmod(i*i*37+time*(23+i%39),900)-110,1+i%3,"ffffffaa")
		halo(sun,86+5*cos(time*5),"ffda619b")
		for i in 5:
			var p = sun+Vector2.from_angle(i*TAU/5+time*0.76)*(49+8*sin(time*4+i))
			glint(p,4+3*sin(time*6+i*7))
		if time>45.94:
			var u = clampf((time-45.94)/1.7,0,1)
			for j in 64:
				var p = Vector2(640+(j*337)%1180-590,711-(825+j*91%750)*u+780*u*u)
				draw_line(p,p+Vector2.from_angle(u*19+j)*11,Color(["ffcb51","fe7761","ffffff","69dfce"][j%4],1-u*u),5,true)
		if time>35 and time<36.6:
			var u = clampf((time-35.03)/1.6,0,1)
			for i in 24:
				glint(sun+Vector2.from_angle(i*TAU/24)*(30+(1-pow(1-u,3))*(90+44*(i%3))),13*(1-u))

func _initialize():
	run.call_deferred()

func run():
	root.content_scale_size = Vector2i(1280,720)
	root.size = Vector2i(1280,720)
	root.msaa_3d = Viewport.MSAA_2X
	var w = WorldEnvironment.new()
	w.environment = Environment.new()
	w.environment.background_mode = Environment.BG_CANVAS
	w.environment.background_canvas_max_layer = -1
	root.add_child(w)
	var layer = CanvasLayer.new()
	layer.layer = -1
	root.add_child(layer)
	layer.add_child(scene)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 2500
	root.add_child(cam)
	for i in 5:
		var actor = Carrot.new() if i==4 else Rabbit.new()
		actor.hero = Relay.HEROES[i]
		cast.append(actor)
		root.add_child(actor)
		actor.scale = Vector3.ONE*1.22*[1.0,1.0,1.0,0.75,0.58][i]
	root.add_child(star)
	for ray in star.sparkles: ray.visible = false
	var sample = OS.get_cmdline_user_args().has("--sample")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for frame in 1152:
		if sample and frame%144 not in [0,36,68,94,120,143]: continue
		seek(frame)
		if frame==0: await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var im = root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		if im.save_jpg(OUT+"%04d.jpg"%frame,0.965)!=OK:
			quit(1)
			return
	print("星星接力完成 ", "抽帧" if sample else "1152 帧")
	quit()

func view(x,y,z):
	scene.focus = Vector2(x,y)
	scene.zoom = z
	cam.position = Vector3(x,720-y,1000)
	cam.size = 720.0/z

func play(i,x,y,r,hop=0.0):
	var actor = cast[i]
	actor.visible = true
	actor.position = Vector3(x,720-y+hop,y-580)
	actor.rotation.y = r.yaw
	actor.animate(r.pose,r.face,t,false)
	scene.shadows.append([Vector2(x,y),actor.scale.x*(69-0.21*hop)])
	var paw = Star.hands(actor)
	return Vector2(paw.x,720-paw.y)

func act(i,x,y,yaw,face,cup,hop,lean,bend,run_step=0.0,nod=0.0):
	var r = Play.pose(i,{yaw=yaw,face=face,cup=cup,hands=4+4*sin(t*4+i)+2*cup,
		step=run_step,roll=lean+0.022*sin(4*t+i),bend=bend,nod=nod,lift=2*sin(4*t+i)})
	return play(i,x,y,r,hop)

func flight(a,b,start,duration,h):
	var u = clampf((t-start)/duration,0,1)
	star.rotation.z = -u*TAU
	star.rotation.y = sin(PI*u)*0.48
	return a.lerp(b,u)-Vector2(0,4*h*u*(1-u))

func seek(frame):
	var shot = floori(frame/144.0)
	t = (frame%144)/24.0
	scene.time = frame/24.0
	scene.shadows.clear()
	for a in cast: a.visible = false
	star.rotation = Vector3(0,0,0.07*sin(t*5))
	var p = TARGET
	var depth = 300.0
	var s = smoothstep(0,6,t)
	match shot:
		0,1:
			var right = shot+1
			var pass_time = 1.87 if shot==0 else 2.14
			var ready = Play.pulse(t,pass_time-0.24,0.43)
			var hop = Play.arc(t,pass_time-0.14,0.68)
			var catch = Play.arc(t,pass_time+0.93,0.78)
			var turn = smoothstep(4.06,5.54,t)
			var shift = smoothstep(0.2,1.54,t)
			var x = 351+92*shift
			var y = 819-32*smoothstep(1.71,3.2,t)+56*turn
			var a = act(shot,x,570,0.49,"beam" if t>3.6 else "smile",1-smoothstep(pass_time,pass_time+0.45,t),66*hop+10*abs(sin(PI*3*shift)),0.13*ready-0.15*hop,ready,sin(TAU*3*shift),-0.15*hop)
			var b = act(right,y,574,-0.52+turn*(1.02 if shot==0 else 1.02-TAU),"beam" if t>3.92 and t<4.51 else "smile",smoothstep(0.96,2.48,t),78*catch+26*Play.arc(t,4.34,0.76),0.13*catch,Play.pulse(t,pass_time+1.76,0.3),sin(TAU*2*turn),-0.12*catch)
			p = flight(a,b,pass_time,1.36,244)
			var fly = Play.arc(t,pass_time,1.36)
			view(593+79*s,425-62*fly,1.47+0.14*s-0.25*fly+shot*0.025)
			if shot==1 and t>4.06:
				depth = Star.hands(cast[2]).z+22*cos(cast[2].rotation.y)
		2:
			var run = smoothstep(2.6,5.64,t)
			var lunge = Play.arc(t,1.38,0.78)
			var a = act(2,305,568,0.51,"wow" if t>2.44 else "smile",1-smoothstep(1.32,1.67,t),42*Play.arc(t,1.21,0.61),-0.13*lunge,Play.pulse(t,1.07,0.38))
			act(3,624+317*run,577,-0.45+1.06*smoothstep(2.1,2.91,t),"puzzled" if t>1.91 else "smile",1-smoothstep(2.5,3.34,t),105*lunge+17*abs(sin(PI*7*run)),0.1*lunge-0.17*run,Play.pulse(t,2.29,0.34),sin(TAU*3.5*run),-0.2*Play.band(t,1.7,1.94,2.7,3.5))
			p = flight(a,Vector2(882,553),1.32,2.03,285)
			if t>3.35:
				p = flight(Vector2(882,553),Vector2(1067,553),3.35,1.35,135)
			if t>4.7:
				p = flight(Vector2(1067,553),Vector2(1185,553),4.7,1.3,74)
			view(479+510*smoothstep(1.24,5.84,t),403+47*run,1.47+0.21*run)
		3:
			var run = smoothstep(-0.95,3.55,t)
			var brake = Play.pulse(t,3.51,0.6)
			var jump = Play.arc(t,1.96,1.15)
			act(3,255+340*run+34*brake,577,0.61-0.36*smoothstep(3.25,4.5,t),"puzzled" if t<3.6 else "beam",0.35,15*abs(sin(PI*8*run)),0.25*brake-0.15*(1-run),brake,sin(TAU*4*run))
			act(4,967-138*smoothstep(0.31,2.72,t),578,-0.59,"smile" if t<3.35 or t>4.56 else "beam",smoothstep(0.8,2,t),93*jump+24*Play.arc(t,0.79,0.62),0.14*jump,Play.pulse(t,3.25,0.36))
			var b = Vector2(779,530-93*jump-24*Play.arc(t,0.79,0.62))
			p = flight(Vector2(510,553),Vector2(687,553),0,1.31,81)
			if t>1.31: p = flight(Vector2(687,553),b,1.31,1.27,44)
			view(611+99*s,465,1.39+0.68*s)
		4:
			var leap = Play.arc(t,1.78,0.95)
			var look = Play.band(t,2,2.6,3.32,4.36)
			for side in [-1,1]:
				var i = 3 if side<0 else 2
				act(i,640+side*(274-60*s),565,-0.38*side,"puzzled" if i==3 and t>3.2 else ("wow" if t>3.2 else ("beam" if i==3 and t<0.58 else "smile")),0.43,0,side*(0.05+0.10*s),Play.pulse(t,1.57,0.54),0,-0.15*look)
			act(4,640,603,-0.59+0.59*smoothstep(1.8,2.74,t),"wow" if t>3.28 else "smile",1-smoothstep(1.89,2.43,t),68*leap,0,Play.pulse(t,1.64,0.44))
			p = flight(Vector2(590,555-68*leap),Vector2(640,445),1.97,1.57,147)
			p.y -= 14*Play.arc(t,3.54,0.41)
			view(640,444-24*look,1.48+0.17*s)
		5:
			var push = smoothstep(0,2.4,t)
			for k in 5:
				var i = ORDER[k]
				var side = k-2
				var delay = 3.31-abs(side)*0.37
				var jump = Play.arc(t,delay,0.86)
				var x = 640+side*(221+(79 if abs(side)==2 else -7)*(1-push))
				act(i,x,603-abs(side)*22,-0.17*side,"beam" if jump>0 else (("puzzled" if i==3 else "wow") if t<0.72 and abs(side)<2 else "smile"),0.4+0.5*jump,82*jump+abs(side)*7*abs(sin(TAU*push)),0.054*side,Play.pulse(t,delay-0.18,0.38),sin(TAU*2*push),-0.19*smoothstep(3.44,4.14,t))
			p = flight(Vector2(640,445-82*Play.arc(minf(3.64,t),3.31,0.86)),TARGET,3.64,1.41,112)
			view(640,444-101*s,1.65-0.66*smoothstep(0,2.68,t))
		6,7:
			var close = smoothstep(2.76,4.46,t) if shot==7 else 0.0
			for k in 5:
				var i = ORDER[k]
				var side = k-2
				var r = Ensemble.sample(1,i,t*5.6/6) if shot==6 else Relay.sample(i,minf(6.39,t*1.28))
				var step = sin(t*PI*4/3)*47 if shot==6 else 0
				if i==3: r.face = "smile" if t<4.57 else "beam"
				if shot==7 and t>=4.75:
					r = Play.pose(i,{face="beam" if i in [0,2,4] else "smile",roll=0.067*side,hands=9})
				var wave = Play.arc(t,0.32+0.45*k,0.56) if shot==7 else 0.0
				if shot==6:
					r.yaw += 0.34*sin(t*PI*4/3)
					wave = abs(sin(t*PI*4/3))*0.43
				else:
					wave += 0.76*Play.arc(t,3.08,0.57)+1.08*Play.arc(t,3.94,0.76)
				if shot==7 and t<2.89:
					r = Play.pose(i,{roll=-0.14*wave,hands=10*wave,bend=Play.pulse(t,0.2+0.45*k,0.26),face="beam" if wave>0 else "smile"})
				play(i,640+side*(221-12*close)+step,603-abs(side)*22,r,64*wave)
			view(640,343+22*sin(PI*s) if shot==6 else 343+31*close,0.99+0.058*(sin(PI*s) if shot==6 else close))
	star.position = Vector3(p.x,720-p.y,depth)
	star.scale = Vector3.ONE*30
	scene.sun = p if depth>=0 else Vector2(-1200,0)
	scene.queue_redraw()
