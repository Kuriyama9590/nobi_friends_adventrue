extends RefCounted
## 机位按角色尺度定，超窄画幅只拉远；灯亮、落垫和抓拍沿用同一条演出时间。
const CENTERS:={
	"scarf":Vector3(4.25,.52,4.36),"star":Vector3(5.13,.52,4.12),
	"book":Vector3(4.37,.52,4.38),"photo":Vector3(5.66,.52,3.47),
	"midnight":Vector3(6.31,.52,3.57)
}

static func compose(cam:Camera3D,story,still:bool)->void:
	var action:String=story.phase
	var u:float=story.u()
	var aim:=Vector3(0,.53,.04)
	var boom:=Vector3(0,.52,2.68)
	var high:=1.66
	var wide:=2.3
	match story.scene:
		"scarf":
			var tuck:=smoothstep(.18,.89,u) if action=="unwrap" else float(action=="tuck" or (action=="rest" and story.result=="shared"))
			if still:tuck=0.
			boom.x=.11-.14*tuck
			high-=.10*tuck
			wide-=.14*tuck
		"star":
			boom=Vector3(0,.42,2.66)
			aim=Vector3(0,.56,.08)
			var zoom:=smoothstep(.13,.95,u) if action=="flip" else 1.-smoothstep(0.,.55,u) if action in ["push","big"] else float(action=="choose")
			if not still:
				high-=.045*zoom
				aim.y-=.015*zoom
			wide=2.1
		"book":
			aim=Vector3(.0,.532,.17)
			boom=Vector3(-.47,.42,2.5)
			wide=1.86
			var move:=smoothstep(.02,.96,u) if action=="cover" else 1.-smoothstep(.0,.95,u) if action=="settle" else float(action in ["listen","peek","turn"])
			if not still:
				aim.x+=.035*move
				boom.x-=.065*move
				high-=.033*move
		"photo":
			boom=Vector3(0,.72,2.9)
			var frame:=smoothstep(.18,1.,u) if action=="invite" else 1.-smoothstep(0.,.92,u) if action=="turn" else float(action=="frame")
			var turn:=smoothstep(0.,.92,u) if action=="turn" else float(action in ["pick","rush","snap","after"])
			var rush:=smoothstep(.31,.95,u) if action=="rush" else float(action in ["snap","after"])
			if still:
				frame=float(action=="frame")
				turn=float(action not in ["invite","frame"])
				rush=float(action in ["snap","after"])
			aim=Vector3(-.24,.58,.16).lerp(Vector3(-.32,.61,.12),turn).lerp(Vector3(.52,.67,-.1),frame).lerp(Vector3(0,.68,.04),rush)
			high=lerpf(lerpf(3.10,2.95,turn),2.63,frame)
			high=lerpf(high,2.16,rush)
			wide=lerpf(lerpf(4.9,4.19,frame),3.25,rush)
		"midnight":
			var show_group:=smoothstep(.0,.62,u) if action=="next" else float(action in ["group","finish"])
			var pull:float=story.pull if action=="ready" else story.pull*(1.-smoothstep(.01,.36,u)) if action=="second" else 0.
			var pillow:=smoothstep(.06,.29,u)*(1.-smoothstep(.73,1.,u)) if story.result=="run" and action=="second" else 0.
			if still:
				pillow=float(story.result=="run" and action=="second")
				show_group=float(action in ["next","group","finish"])
			aim=Vector3(.285*pull,.49+.19*pillow,.06+.12*show_group)
			high=lerpf(1.77+.33*pillow+.13*pull,2.53,show_group)
			wide=lerpf(2.53+.58*pull,4.18,show_group)
			boom=Vector3(-.12,.58+.34*show_group,2.85)
	cam.h_offset=0.
	cam.v_offset=0.
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=maxf(high,wide/maxf(.25,cam.get_viewport().get_visible_rect().size.aspect()))
	var center:Vector3=CENTERS[story.scene]+aim
	# 正交画幅由 size 决定，机臂保持在桌凳前方，避免透过书桌和饼干盘拍脚。
	var reach:=1.91 if story.scene=="photo" else 1.29 if story.scene=="midnight" else 1.04
	cam.position=center+boom.normalized()*reach
	cam.look_at(center)

static func light(game,story,clock_start:float)->void:
	var pulse:=0.
	if clock_start>=0.:
		var time:float=story.clock-clock_start
		pulse=smoothstep(0.,.42,time)*(1.-smoothstep(1.,2.72,time))
		for light in game.art.lights:
			var dt:float=time-(light.position.y-1.04)*.48
			var k:=smoothstep(.0,.17,dt)*(1.-smoothstep(.26,.8,dt))
			light.scale=Vector3.ONE*.095*(1.+k*1.08)
	game.art.fill_light(Vector3(1.009,.962,.901).lerp(Vector3(1.088,.993,.88),pulse))
	game.interior.set_shader_parameter("night",.17-.106*pulse)
	game.ambience.set_shader_parameter("halo_strength",.365+.108*pulse)
