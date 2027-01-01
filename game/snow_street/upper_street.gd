extends SubViewport
## 只画观景窗正对的广场和拱门内的居民。两名摊主守在两侧，三名行人分左右、
## 错峰入画；全在独立的透明世界渲染，不参与主角碰撞、交易或照片入镜名单。
const Walk=preload("res://snow_street/neighbor_walk.gd")
const CROP:=Rect2(.328125,.53125,.34375,.28125)
const SOURCE_IDS:=[1,3,4,5,6]
const ROLE_NAMES:=[&"owner_left", &"owner_right", &"walker_left", &"walker_left", &"walker_right"]
const OWNER_START:=390. # 06:30 开摊
const OWNER_END:=1410. # 23:30 收摊
const WALKER_START:=410. # 06:50 结伴行人入画
const WALKER_END:=1395. # 23:15 结伴离场
const SOLO_START:=420. # 07:00 独行入画
const SOLO_END:=1380. # 23:00 独行离场
const OWNER_L:=Vector2(-43.0,-36.85)
const OWNER_R:=Vector2(-53.05,-36.85)
const LEFT_LANTERN_LOOK:=Vector2(-39.9,-36.4)
const LEFT_INNER_LOOK:=Vector2(-45.4,-36.6)
const RIGHT_BEAR_LOOK:=Vector2(-58.1,-36.4)
const OWNER_LEFT_LOOK:=Vector2(-45.6,-38.1)
const OWNER_RIGHT_LOOK:=Vector2(-50.65,-38.1)
const RIGHT_INNER_LOOK:=Vector2(-52.2,-36.6)
const LEFT_OUT:=Vector2(-42.2,-39.2)
const LEFT_A:=Vector2(-46.2,-39.2)
const LEFT_B:=Vector2(-48.05,-39.2)
const PAIR_LANE:=Vector2(1.2,-.55)
const PAIR_PHASE:=-.14
const TURN_AROUND:=1.4
const LEFT_PERIOD:=22.
const LEFT_PHASE:=6.2
const RIGHT_OUT:=Vector2(-57.15,-40.1)
const RIGHT_A:=Vector2(-54.8,-40.1)
const RIGHT_B:=Vector2(-50.15,-40.1)
const RIGHT_PERIOD:=22.5
const RIGHT_PHASE:=12.4

var people:Array[Node3D]=[]
var interval:=1./24.
var last_time:=-1.
var quiet:=false
var minute:=0.
var dusk:=0.
var cloth:ShaderMaterial

func open(game,origin:Vector3,fov:float)->void:
	var light:bool=game.mobile_budget.active and game.mobile_budget.light
	quiet=game.ui.motion_off
	minute=fposmod(float(game.sim.minutes),1440.)
	dusk=clampf(float(game.dusk),0.,1.)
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
	cloth=game.surface.duplicate(false)
	cloth.set_shader_parameter("visitor_zone",0)
	cloth.set_shader_parameter("night",lerpf(.29,.64,dusk))
	cloth.set_shader_parameter("sun_ray",Vector4(-.65,.72,.24,dusk))
	for slot in SOURCE_IDS.size():
		var id:int=SOURCE_IDS[slot]
		var original:Node3D=game.strollers[id]
		if not original.has_meta(&"winter_kind") or not original.has_node("Shade/Contact"):continue
		# 借用原网格、冬装和关节，脚影与布料材质各自隔离，不把观景动作写回街坊。
		var guest:=original.duplicate(0) as Node3D
		var contact:MeshInstance3D=guest.get_node("Shade/Contact")
		if contact.material_override:
			contact.material_override=contact.material_override.duplicate(false)
		for part:MultiMeshInstance3D in guest.find_children("*","MultiMeshInstance3D",true,false):
			part.material_override=cloth
		guest.set_meta(&"upper_role",ROLE_NAMES[slot])
		guest.show()
		add_child(guest)
		people.append(guest)
	advance(0.)

func _scheduled(start:float,end:float)->bool:
	return minute>=start and minute<end

func _ease_move(a:Vector2,b:Vector2,t:float,duration:float)->Vector2:
	var edge:=minf(.34,duration*.25)
	var d:=clampf(t,0.,duration)
	if d<edge:d=.5*d*d/edge
	elif d>duration-edge:d=duration-edge-.5*(duration-d)*(duration-d)/edge
	else:d-=.5*edge
	return a.lerp(b,d/(duration-edge))

func _move_pace(u:float,duration:float)->float:
	return smoothstep(0.,.2,u)*(1.-smoothstep(duration-.2,duration,u))

func _pair_look(p:Vector2,companion:bool)->float:
	var mate:=p-PAIR_LANE if companion else p+PAIR_LANE
	var target:=mate+Vector2(0.,-.30 if companion else -.08)
	return atan2(target.x-p.x,target.y-p.y)

func _stop_yaw(in_yaw:float,look_yaw:float,out_yaw:float,u:float)->float:
	# 先按入站方向展开注视角，回程再取最短弧，避免跨 ±π 的切线处换向。
	var hold:=in_yaw+angle_difference(in_yaw,look_yaw)
	if u<.34:return lerp(in_yaw,hold,smoothstep(0.,.34,u))
	if u<.66:return hold
	return lerp(hold,hold+angle_difference(hold,out_yaw),smoothstep(.66,1.,u))

func _apply(guest:Node3D,p:Vector2,yaw:float,step:float,pace:float,time:float,look:float)->void:
	guest.position=Vector3(p.x,.024,p.y)
	guest.rotation.y=yaw
	Walk.apply(guest,step,pace,time,look,quiet)

# 摊主只在原角色的肩、腕、头关节上做拂雪和理物的小动作，不生成道具或新模型。
func _owner_left_actions(guest:Node3D,time:float)->void:
	var phase:=fposmod(time,8.4)
	var busy:=smoothstep(0.,.22,phase)*(1.-smoothstep(6.25,7.4,phase))
	var k:float=guest.get_meta(&"winter_unit")
	var rest:=Vector3.UP*.032
	var wave:=sin(time*2.35)
	var lift:=.5+.5*sin(time*.92+.4)
	var right_shoulder:=rest+Vector3(.456,.462,.067)*k
	var sweep:=Basis.from_euler(Vector3(-.58-.22*lift,.24*wave,-.20*wave))
	Walk.pivot(guest.get_node("PawR"),right_shoulder,Basis.IDENTITY.slerp(sweep,busy),
		Vector3(0.,(.035+.035*lift)*busy,.03*busy)*k)
	var left_shoulder:=rest+Vector3(-.456,.462,.067)*k
	var hold:=Basis.from_euler(Vector3(-.16,.16,.08))
	Walk.pivot(guest.get_node("PawL"),left_shoulder,Basis.IDENTITY.slerp(hold,busy*.72),
		Vector3(0.,.018*busy,.024*busy)*k)

func _owner_right_actions(guest:Node3D,time:float)->void:
	var phase:=fposmod(time+3.1,9.1)
	var busy:=smoothstep(0.,.24,phase)*(1.-smoothstep(6.65,7.9,phase))
	var k:float=guest.get_meta(&"winter_unit")
	var rest:=Vector3.UP*.032
	for side:int in [-1,1]:
		var wave:=sin(time*1.62+side*.85)
		var pose:=Basis.from_euler(Vector3(-.50+.20*wave,.25*side*wave,.18*side*wave))
		var shoulder:=rest+Vector3(.456*side,.462,.067)*k
		var shift:=Vector3(.02*side,.045+.022*cos(time*1.12+side),.045)*busy*k
		Walk.pivot(guest.get_node("PawL" if side<0 else "PawR"),shoulder,
			Basis.IDENTITY.slerp(pose,busy),shift)

func _pose_owner(index:int,p:Vector2,yaw:float,time:float,left:bool)->void:
	var guest:=people[index]
	if not _scheduled(OWNER_START,OWNER_END):
		guest.hide()
		return
	guest.show()
	var look:=0. if quiet else .085*sin(time*.48+index*2.3)
	_apply(guest,p,yaw,0.,0.,time,look)
	if quiet:return
	if left:_owner_left_actions(guest,time)
	else:_owner_right_actions(guest,time)

func _pose_left(guest:Node3D,time:float,lane:Vector2,phase_shift:float)->void:
	var t:=fposmod(time+LEFT_PHASE+phase_shift,LEFT_PERIOD)
	var out:=LEFT_OUT+lane
	var a:=LEFT_A+lane
	var b:=LEFT_B+lane
	var da:=out.distance_to(a)
	var db:=a.distance_to(b)
	var p:=out
	var yaw:float=PI*.5
	var pace:=0.
	var step:=0.
	var look:=0.
	if t<.25:
		p=out
	elif t<4.45:
		p=_ease_move(out,a,t-.25,4.2)
		pace=_move_pace(t-.25,4.2)
		step=p.distance_to(out)*8.51
		if t<.25+TURN_AROUND:yaw=lerp(PI*.5,-PI*.5,smoothstep(.25,.25+TURN_AROUND,t))
		else:yaw=-PI*.5
	elif t<7.45:
		p=a
		step=da*8.51
		var u:=(t-4.45)/3.
		var gaze:=_pair_look(p,lane!=Vector2.ZERO)
		yaw=_stop_yaw(-PI*.5,gaze,-PI*.5,u)
		look=0. if quiet else .13*sin(time*1.1)
	elif t<11.05:
		p=_ease_move(a,b,t-7.45,3.6)
		yaw=-PI*.5
		pace=_move_pace(t-7.45,3.6)
		step=(da+p.distance_to(a))*8.51
	elif t<14.05:
		p=b
		step=(da+db)*8.51
		var u:=(t-11.05)/3.
		var gaze:=_pair_look(p,lane!=Vector2.ZERO)
		yaw=_stop_yaw(-PI*.5,gaze,PI*.5,u)
		look=0. if quiet else .12*sin(time*1.04+.7)
	elif t<17.65:
		p=_ease_move(b,a,t-14.05,3.6)
		yaw=PI*.5
		pace=_move_pace(t-14.05,3.6)
		step=(da+db+p.distance_to(b))*8.51
	elif t<21.85:
		p=_ease_move(a,out,t-17.65,4.2)
		yaw=PI*.5
		pace=_move_pace(t-17.65,4.2)
		step=(da+db*2.+p.distance_to(a))*8.51
	else:
		p=out
		yaw=PI*.5
		step=(da+db*2.+da)*8.51
	_apply(guest,p,yaw,step,pace,time,look)

func _pose_right(guest:Node3D,time:float)->void:
	var t:=fposmod(time+RIGHT_PHASE,RIGHT_PERIOD)
	var da:=RIGHT_OUT.distance_to(RIGHT_A)
	var db:=RIGHT_A.distance_to(RIGHT_B)
	var p:=RIGHT_OUT
	var yaw:float=-PI*.5
	var pace:=0.
	var step:=0.
	var look:=0.
	if t<.25:
		p=RIGHT_OUT
	elif t<4.05:
		p=_ease_move(RIGHT_OUT,RIGHT_A,t-.25,3.8)
		pace=_move_pace(t-.25,3.8)
		step=p.distance_to(RIGHT_OUT)*8.51
		if t<.25+TURN_AROUND:yaw=lerp(-PI*.5,PI*.5,smoothstep(.25,.25+TURN_AROUND,t))
		else:yaw=PI*.5
	elif t<7.25:
		p=RIGHT_A
		step=da*8.51
		var u:=(t-4.05)/3.2
		var gaze:=atan2(RIGHT_BEAR_LOOK.x-p.x,RIGHT_BEAR_LOOK.y-p.y)
		yaw=_stop_yaw(PI*.5,gaze,PI*.5,u)
		look=0. if quiet else .14*sin(time*1.07+.4)
	elif t<11.45:
		p=_ease_move(RIGHT_A,RIGHT_B,t-7.25,4.2)
		yaw=PI*.5
		pace=_move_pace(t-7.25,4.2)
		step=(da+p.distance_to(RIGHT_A))*8.51
	elif t<14.25:
		p=RIGHT_B
		step=(da+db)*8.51
		var u:=(t-11.45)/2.8
		var gaze:=atan2(RIGHT_INNER_LOOK.x-p.x,RIGHT_INNER_LOOK.y-p.y)
		yaw=_stop_yaw(PI*.5,gaze,-PI*.5,u)
		look=0. if quiet else .13*sin(time*1.13+1.1)
	elif t<18.45:
		p=_ease_move(RIGHT_B,RIGHT_A,t-14.25,4.2)
		yaw=-PI*.5
		pace=_move_pace(t-14.25,4.2)
		step=(da+db+p.distance_to(RIGHT_B))*8.51
	elif t<22.25:
		p=_ease_move(RIGHT_A,RIGHT_OUT,t-18.45,3.8)
		yaw=-PI*.5
		pace=_move_pace(t-18.45,3.8)
		step=(da+db*2.+p.distance_to(RIGHT_A))*8.51
	else:
		p=RIGHT_OUT
		yaw=-PI*.5
		step=(da+db*2.+da)*8.51
	_apply(guest,p,yaw,step,pace,time,look)

func advance(time:float)->void:
	if last_time>=0. and time<last_time-.001:last_time=-1.
	if last_time>=0. and (quiet or time-last_time<interval):return
	last_time=time
	if people.size()>=5:
		_pose_owner(0,OWNER_L,atan2(OWNER_LEFT_LOOK.x-OWNER_L.x,OWNER_LEFT_LOOK.y-OWNER_L.y),time,true)
		_pose_owner(1,OWNER_R,atan2(OWNER_RIGHT_LOOK.x-OWNER_R.x,OWNER_RIGHT_LOOK.y-OWNER_R.y),time,false)
		var walkers:=_scheduled(WALKER_START,WALKER_END)
		people[2].visible=walkers
		people[3].visible=walkers
		people[4].visible=_scheduled(SOLO_START,SOLO_END)
		if people[2].visible:_pose_left(people[2],time,Vector2.ZERO,0.)
		if people[3].visible:_pose_left(people[3],time,PAIR_LANE,PAIR_PHASE)
		if people[4].visible:_pose_right(people[4],time)
	render_target_update_mode=SubViewport.UPDATE_ONCE
