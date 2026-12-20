extends SceneTree
## 检查垂耳的正面投影。侧面长弧另见 bibi_profile，斜垂的耳朵水平切面可以是椭圆。
const Rabbit=preload("res://nobi_study/nobi.gd")

func _initialize() -> void: run.call_deferred()

func section(data:Array,y:float) -> PackedVector2Array:
	var result:=PackedVector2Array()
	var v:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var w:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var ids:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	for i in range(0,ids.size(),3):
		for j in 3:
			var ia:=ids[i+j]
			var ib:=ids[i+(j+1)%3]
			if w[ia].x<.5 or w[ib].x<.5:continue
			var a:=v[ia]
			var b:=v[ib]
			if a.y<=y and b.y>y:
				var p:=a.lerp(b,(y-a.y)/(b.y-a.y))
				result.append(Vector2(p.x,p.z*Rabbit.HEAD_DEPTH))
	return result

func run() -> void:
	var actor:=Rabbit.new()
	actor.hero="Bibi"
	root.add_child(actor)
	var head:=actor.parts.head.get_child(0) as MeshInstance3D
	var data:=head.mesh.surface_get_arrays(0)
	var failed:=false
	var last_width:=0.
	var low:=Vector2(INF,INF)
	var high:=-low
	for y in [3.,8.,14.,19.,24.,29.,34.]:
		var points:=section(data,y)
		if points.size()<12:
			push_error("耳瓣截面不足 y=%s"%y)
			failed=true
			continue
		var edge:=Vector2(INF,-INF)
		for p in points:
			edge.x=minf(edge.x,p.x)
			edge.y=maxf(edge.y,p.x)
		var width:=edge.y-edge.x
		print("Bibi 正面 y=%.0f 左 %.2f 右 %.2f 宽 %.2f"%[y,edge.x,edge.y,width])
		if not edge.is_finite() or width<=0.:failed=true
		if y<=24.:
			# 从耳尖向上逐渐展开，左右轮廓都应接近圆头弧线。
			var radius:=31.5*sqrt(1.-pow((27.-y)/26.,2.))
			var target:=Vector2(65.-radius,65.+radius)
			var error:=(edge-target).abs()
			if width<=last_width or maxf(error.x,error.y)>3.:failed=true
			last_width=width
		if y>=24.:
			low=low.min(edge)
			high=high.max(edge)
	# 同时限制两侧偏移，避免等宽但整段歪斜。
	var drift:=high-low
	if maxf(drift.x,drift.y)>2.5:failed=true
	if failed:push_error("Bibi 垂耳的圆头或两侧正面轮廓偏离预期")
	actor.free()
	quit(1 if failed else 0)
