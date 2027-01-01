extends SubViewport
## 只画观景窗正对的广场和拱门内的行人。相机与离线底片共用光心和投影。
const Walk=preload("res://snow_street/neighbor_walk.gd")
const CROP:=Rect2(.328125,.53125,.34375,.28125)
var people:Array[Node3D]=[]
var interval:=1./24.
var last_time:=-1.
var quiet:=false

func open(game,origin:Vector3,fov:float)->void:
	var light:bool=game.mobile_budget.active and game.mobile_budget.light
	quiet=game.ui.motion_off
	name="UpperStreet"
	own_world_3d=true
	transparent_bg=true
	gui_disable_input=true
	size=Vector2i(528,270) if light else Vector2i(792,405)
	interval=1./(15. if light else 24.)
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	game.add_child(self)
	var lens:=Camera3D.new()
	add_child(lens)
	lens.position=origin
	lens.look_at(origin+Vector3.BACK)
	var plane:=2.*tan(deg_to_rad(fov*.5))
	lens.set_frustum(plane*CROP.size.y,(CROP.get_center()-Vector2(.5,.5))*Vector2(1.6,-1.)*plane,1.,32.)
	lens.current=true
	var cloth:ShaderMaterial=game.surface.duplicate(false)
	cloth.set_shader_parameter("visitor_zone",0)
	cloth.set_shader_parameter("night",lerpf(.29,.64,game.dusk))
	cloth.set_shader_parameter("sun_ray",Vector4(-.65,.72,.24,game.dusk))
	var ids:=[1,4,6] if light or game.dusk>.84 else [1,4,6,3]
	for id in ids:
		var original:Node3D=game.strollers[id]
		if not original.has_meta(&"winter_kind") or not original.has_node("Shade/Contact"):continue
		# 借用原网格、冬装和走路关节，脚影材质单独复制，不能把步幅写回街坊。
		var guest:=original.duplicate(0) as Node3D
		var contact:MeshInstance3D=guest.get_node("Shade/Contact")
		contact.material_override=contact.material_override.duplicate(false)
		for part:MultiMeshInstance3D in guest.find_children("*","MultiMeshInstance3D",true,false):
			part.material_override=cloth
		guest.show()
		add_child(guest)
		people.append(guest)
	advance(0.)

func _walk(index:int,p:Vector2,yaw:float,step:float,pace:float,time:float,look:float)->void:
	var guest:=people[index]
	guest.position=Vector3(p.x,.024,p.y)
	guest.rotation.y=yaw
	Walk.apply(guest,step,pace,time,look,quiet)

# 从灯笼台到抱鼓熊。抵达后驻足、转身，不在画面中传送或倒走。
func _pair(i:int,time:float)->void:
	var t:=fposmod(time+5.1-.69*i,28.)
	var returning:=t>=14.
	var u:=fmod(t,14.)
	var f:=smoothstep(0.,10.8,u)
	var x:=lerpf(-42.8,-55.2,f if not returning else 1.-f)
	var pace:=smoothstep(0.,1.9,minf(u,10.8-u))
	var turn:=smoothstep(11.,13.65,u)
	var yaw:=lerpf(-PI*.5,PI*.5,turn)*(-1. if returning else 1.)
	var z:=-38.92-1.24*i+.18*sin((x+49.)*.57)
	_walk(i,Vector2(x,z),yaw,absf(x+42.8)*8.51*(-1. if returning else 1.)+1.73*i,pace,time,.23*sin(time*1.3+i))

func _browse(time:float)->void:
	var t:=fposmod(time+6.9,19.)
	var u:=fmod(t,9.5)
	var going:=t<9.5
	var f:=smoothstep(0.,6.6,u)
	var at:=lerpf(0.,1.,f if going else 1.-f)
	var p:=Vector2(-49.9,-37.25).lerp(Vector2(-46.56,-32.6),at)
	var yaw:=lerp_angle(.61 if going else -2.53,1.55 if going else -1.95,smoothstep(5.,7.,u))
	yaw=lerp_angle(yaw,-2.53 if going else .61,smoothstep(8.6,9.5,u))
	_walk(2,p,yaw,at*(51. if going else -51.),smoothstep(0.,1.1,minf(u,6.6-u)),time,.16*sin(time*1.1))

func advance(time:float)->void:
	if last_time>=0. and (quiet or time-last_time<interval):return
	last_time=time
	for i in mini(2,people.size()):_pair(i,time)
	if people.size()>2:_browse(time)
	if people.size()>3:
		_walk(3,Vector2(-51.77,-32.12),-1.19,0.,0.,time,.35*sin(time*.91))
	render_target_update_mode=SubViewport.UPDATE_ONCE
