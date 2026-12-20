extends SceneTree
## 从身体中心和周围一圈向上找下颌、向下找躯干顶面。
## 两个面必须有实际重叠，仅检查头部与身体关节的距离不足以发现缩放造成的缝隙。
const Friends=preload("res://nobi_study/friends.gd")
const FPS:=60
var surfaces:={}
var probes:=0
var failed:=false

func _initialize() -> void:run.call_deferred()

func surface_y(joint:Node3D,start:Vector3,direction:Vector3) -> float:
	var shape:MeshInstance3D=joint.get_child(0)
	var mesh:=shape.mesh
	if not surfaces.has(mesh):surfaces[mesh]=mesh.generate_triangle_mesh()
	var local:=joint.transform*shape.transform
	var inv:=local.affine_inverse()
	var hit:Dictionary=surfaces[mesh].intersect_ray(inv*start,inv.basis*direction)
	if hit.is_empty():return NAN
	return (local*Vector3(hit.position)).y

func overlap(actor:Node3D) -> float:
	var center:Vector3=actor.parts.body.position
	var least:=INF
	for i in 9:
		var point:=center
		if i>0:point+=Vector3(19.*cos(i*PI/4.),0.,15.*sin(i*PI/4.))
		var chin:=surface_y(actor.parts.head,point,Vector3.UP)
		var shoulder:=surface_y(actor.parts.body,point+Vector3.UP*65.,Vector3.DOWN)
		probes+=1
		if not is_finite(chin) or not is_finite(shoulder):return -INF
		least=minf(least,shoulder-chin)
	return least

func run() -> void:
	var studio:=Friends.new()
	root.add_child(studio)
	studio.set_process(false)
	if "--v17" in OS.get_cmdline_user_args():studio.set_bibi_new(false)
	if "--soft" in OS.get_cmdline_user_args():studio.set_bibi_soft(true)
	for action in Friends.PAIR_NAMES.size():
		studio.pair_action(action)
		var minimum:=INF
		var worst:=""
		for order in Friends.PAIRS.size():
			for tick in 5*FPS:
				studio.clock=float(tick)/FPS
				studio.present()
				for i in [studio.pair_a,studio.pair_b]:
					var actor:=studio.models[int(i)]
					var depth:=overlap(actor)
					if depth<minimum:
						minimum=depth
						worst="%s @ %.3fs"%[actor.hero,studio.clock]
			studio.cycle_pair()
		print("%s 最小头身重叠 %.2f 模型单位，%s"%[Friends.PAIR_NAMES[action],minimum,worst])
		if minimum<5.:failed=true
	studio.leave_pair()
	print("双兔头身连接：%d 次射线对测量"%probes)
	# 互动退出后再查原有单人动作。Yesbi 的头身本来就是同一个网格。
	var minimum:=INF
	var single_probes:=probes
	for action in Friends.Gestures.IDS.size():
		studio.action(action)
		for tick in 4*FPS:
			studio.clock=float(tick)/FPS
			studio.present()
			for i in 4:
				minimum=minf(minimum,overlap(studio.models[i]))
	print("单人动作：%d 次射线对测量，最小头身重叠 %.2f 模型单位"%[probes-single_probes,minimum])
	if minimum<5.:failed=true
	if failed:push_error("头身连接不够，检查动作和网格")
	quit(1 if failed else 0)
