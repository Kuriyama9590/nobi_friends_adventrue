extends SceneTree
## 按真实关节和头部网格测量接触前的余量，着色器的压痕另看隔离画面。
const Friends=preload("res://nobi_study/friends.gd")
var failed:=false

func _initialize() -> void:run.call_deferred()

func check(ok:bool,label:String) -> void:
	if not ok:
		failed=true
		push_error(label)

func run() -> void:
	var studio:=Friends.new()
	root.add_child(studio)
	if "--v17" in OS.get_cmdline_user_args():studio.set_bibi_new(false)
	if "--soft" in OS.get_cmdline_user_args():studio.set_bibi_soft(true)
	studio.set_process(false)
	var cheeks:=[]
	for i in 3:
		var mesh:Mesh=studio.models[i].parts.head.get_child(0).mesh
		var vertices:=PackedVector3Array()
		var data:=mesh.surface_get_arrays(0)
		var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
		var weights:PackedVector2Array=data[Mesh.ARRAY_TEX_UV] if i==2 else PackedVector2Array()
		# 18 版耳梢低于眼睛，不能算作脸颊。耳瓣按摆动后的坐标单独测量。
		for j in points.size():
			if points[j].y<0. and (i!=2 or weights[j].x<.5):vertices.append(points[j])
		cheeks.append(vertices)
	for action in 2:
		studio.pair_action(action)
		for order in 6:
			var name_pair: String=studio.HEROES[studio.pair_a]+"/"+studio.HEROES[studio.pair_b]
			var deepest:=-INF
			var lightest:=INF
			var min_hand:=INF
			var closest_at:=0.
			var gap:=-INF
			for step in 120:
				studio.clock=step/24.
				studio.present()
				var paws:=[]
				for i in [studio.pair_a,studio.pair_b]:
					var actor:Node3D=studio.models[i]
					var plane:Vector4=actor.surface.get_shader_parameter("cheek_plane")
					check(plane==actor.outline.get_shader_parameter("cheek_plane"),"毛色与描边的接触面不同")
					var normal:=Vector3(plane.x,plane.y,plane.z)
					var depth:=-INF
					for v:Vector3 in cheeks[i]:
						depth=maxf(depth,normal.dot(v)+plane.w)
					if step==0:gap=maxf(gap,depth)
					if step>=43 and step<=81:lightest=minf(lightest,depth)
					deepest=maxf(depth,deepest)
					var hands:=[]
					for key in ["left_hand","right_hand"]:
						hands.append(actor.parts[key].global_position/studio.SCALE)
					paws.append(hands)
				for a:Vector3 in paws[0]:
					for b:Vector3 in paws[1]:
						if a.distance_to(b)<min_hand:
							min_hand=a.distance_to(b)
							closest_at=studio.clock
			print("%s %s 最大压入 %.2f，停留最小压入 %.2f，手心最近 %.2f @ %.2fs"%[studio.PAIR_NAMES[action],name_pair,deepest,lightest,min_hand,closest_at])
			check(gap< -10.,"起势时已贴脸")
			check(deepest<24. and lightest>0.,"贴脸深度异常")
			check(min_hand>25.,"豆豆手相互穿插")
			studio.cycle_pair()
	studio.leave_pair()
	for i in 3:
		check(studio.models[i].surface.get_shader_parameter("cheek_plane")==Vector4.ZERO,"返回后仍有压痕")
	quit(1 if failed else 0)
