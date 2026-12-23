extends "res://tests/rabbit_join.gd"
## 同一入口无头检查，隔离渲染时另存关键帧。
var scene
var errors := 0
var minimum := INF
var nearest_heads := INF
var neck_depth := INF
var head_vertices := {}
var vertices := {}
var checks := 0
var least_overlap := INF
const OUT := "res://builds/verify/rehearsal/"

func _initialize() -> void: run.call_deferred()

func check(ok:bool,detail:String) -> void:
	if not ok:
		if errors<6: push_error(detail)
		errors += 1

func key(code:Key) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	scene._unhandled_input(k)

# 独立测量实际躯干网格，不复用动作中的限位曲线。
# 找到手掌内的一枚躯干顶点即可证明两者相接。手半径取最短半轴。
func check_paws(actor:Node3D) -> void:
	if actor.hero=="Bibi":
		check(actor.parts.head.get_child(0).mesh==Friends.TurnHead and actor.surface.get_shader_parameter("marking")==2 and actor.surface.get_shader_parameter("round_bibi"),"排练中的 Bibi 未使用精修定稿")
	var fruit:bool = actor.hero=="Yesbi"
	if not fruit:
		var depth := overlap(actor)
		neck_depth = minf(neck_depth,depth)
		check(depth>=10.0,"%s 下巴与躯干重叠不足 @ %.3f" % [actor.hero,scene.clock])
	var trunk:Node3D = actor.root_joint if fruit else actor.parts.body
	if not vertices.has(actor):
		vertices[actor] = trunk.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var points:PackedVector3Array = vertices[actor]
	var inv := Transform3D.IDENTITY if fruit else trunk.transform.affine_inverse()
	var radius := 8.4 if fruit else 13.0
	for side in ["left_hand","right_hand"]:
		var p:Vector3 = inv*actor.parts[side].position
		var best := INF
		var mat := Basis.IDENTITY if fruit else trunk.basis
		for v:Vector3 in points:
			best = minf(best,(mat*(v-p)).length_squared())
		var contact := radius-sqrt(best)
		least_overlap = minf(least_overlap,contact)
		checks += 1
		check(contact>=0,"%s %s 离身 %.2f @ %.3f" % [actor.hero,side,-contact,scene.clock])

# 直接比较相向头部网格沿两人连线的最前端，转头时无需用正面宽度估算。
func forward_edge(actor:Node3D, side:float) -> float:
	var shape:MeshInstance3D = actor.parts.head.get_child(0)
	if not head_vertices.has(actor):
		head_vertices[actor] = shape.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var points:PackedVector3Array = head_vertices[actor]
	var axis := shape.global_basis.transposed()*Vector3.RIGHT*side
	var edge := -INF
	for p:Vector3 in points: edge = maxf(edge,p.dot(axis))
	return (shape.global_position.x*side+edge)/scene.SCALE

func save(label:String) -> void:
	for j in 4: await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT+label+".png")==OK,label)

func run() -> void:
	root.size = Vector2i(1280,800)
	var source = load("res://nobi_study/rehearsal.gd")
	if not source or not source.can_instantiate():
		quit(1)
		return
	scene = load("res://nobi_study/rehearsal.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	if DisplayServer.get_name()!="headless":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
		for shot in [[0,0,2.0,"stretch"],[0,4,2.7,"leaf"],[1,0,0.8,"ready"],[1,0,1.5,"tap"],[1,2,1.5,"tap_bibi"],[2,0,2.48,"wave"],[2,0,4.55,"group"]]:
			scene.solo = shot[1]
			scene.duo = shot[1]
			scene.choose(shot[0])
			scene.seek(shot[2])
			await save(shot[3])
		scene.solo = 0
		scene.duo = 0
	key(KEY_1)
	for i in 5:
		scene.timeline.value = 2.0
		check(scene.paused and scene.models[i].visible and scene.solo==i,"单人切换")
		var actor:Node3D = scene.models[i]
		var joint:Node3D = actor.root_joint if i==4 else actor.parts.head
		var raised:float = joint.position.y
		scene.seek(0.7)
		check(raised-joint.position.y>(4.0 if i==4 else 10.0),"躯干没有舒展")
		for frame in 289:
			scene.seek(frame/60.0)
			check_paws(actor)
		key(KEY_TAB)
	key(KEY_2)
	for j in 6:
		var pair:Vector2i = scene.PAIRS[j]
		var a:Node3D = scene.models[pair.x]
		var b:Node3D = scene.models[pair.y]
		check(a.visible and b.visible and scene.duo==j,"搭档顺序")
		for frame in 193:
			scene.seek(frame/60.0)
			check_paws(a)
			check_paws(b)
			var p:Vector3 = a.parts.right_hand.global_position
			var gap:float = p.distance_to(b.parts.left_hand.global_position)/scene.SCALE
			minimum = minf(minimum,gap)
			nearest_heads = minf(nearest_heads,-forward_edge(a,1.0)-forward_edge(b,-1.0))
			if frame==90: check(absf(gap-26.4)<0.01,"击掌未相接")
		key(KEY_TAB)
	check(minimum>26.35 and nearest_heads>0.0,"击掌穿插")
	scene.actions[2].pressed.emit()
	scene._process(0.73)
	key(KEY_SPACE)
	scene._process(0.5)
	check(scene.paused and is_equal_approx(scene.clock,0.73),"暂停")
	key(KEY_PERIOD)
	check(is_equal_approx(scene.clock,0.73+1.0/24.0),"单帧")
	key(KEY_COMMA)
	check(is_equal_approx(scene.clock,0.73),"倒帧")
	var starts := [-1,-1,-1,-1,-1]
	var all_up := false
	for frame in 385:
		scene.seek(frame/60.0)
		var count := 0
		for i in 5:
			var actor:Node3D = scene.models[i]
			check(actor.visible,"五人未到齐")
			check_paws(actor)
			if minf(actor.parts.left_foot.position.y,actor.parts.right_foot.position.y)>16.0:
				count += 1
				if starts[i]<0: starts[i] = frame
		if count==5: all_up = true
	for i in 5: check(starts[i]>=0 and (i==0 or starts[i]>starts[i-1]),"接力顺序")
	check(all_up,"没有一起起跳")
	scene.yaw = 0.8
	key(KEY_R)
	check(scene.yaw==0.0,"镜头复位")
	print("Neck probes ",probes,", min overlap ",neck_depth)
	print("Hand-to-torso checks ",checks,", minimum overlap ",least_overlap)
	print("Rehearsal: 5 solos, 6 pairs, minimum paw distance %.3f, head distance %.3f, relay at 60fps "%[minimum,nearest_heads],starts," failures=",errors)
	if "--legacy" in OS.get_cmdline_user_args():
		scene.queue_free()
		scene = Friends.new()
		root.add_child(scene)
		scene.set_process(false)
		for j in Friends.Gestures.IDS.size():
			scene.action(j)
			for tick in 97:
				scene.clock = tick/24.0
				scene.present()
				for actor in scene.models: check_paws(actor)
		for j in 4:
			scene.pair_action(j)
			for tick in 121:
				scene.clock = tick/24.0
				scene.present()
				for i in [scene.pair_a,scene.pair_b]: check_paws(scene.models[i])
		print("Including legacy actions: ",checks," hands, min overlap ",least_overlap,", failures=",errors)
	quit(1 if errors else 0)
