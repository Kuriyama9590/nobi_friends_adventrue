extends SceneTree
const BibiSkin=preload("res://tests/bibi_skin.gd")

## 五小只立体样角 friends.gd 无头几何回归。不渲染、不开窗、不读写存档或文件。
## 以真实节点网格顶点换算到角色局部空间测量（不靠 AABB 推圆弧，不写死某版尺寸）：
## 静止：Bibi 垂耳前向投影宽/高与上下端中心 x 差；Banban 头顶两峰间距与正中缺口深度；
##       Yesbi 胡萝卜本体宽高与叶簇伸出本体高度。
## 走路一周期 0.8s 抽样：Yesbi 左右脚底离地高度范围、Bibi 耳尖摆动范围，检查有限且摆动。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/friends_shape.gd
## friends.gd 缺失或无法实例化时报错并以 1 退出。

const TARGET:="res://nobi_study/friends.gd"
const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const WALK_PERIOD:=0.8
const WALK_SAMPLES:=32
var checks:=0
var failed:=0

func _initialize() -> void: run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error(message)

func finite_vec(v:Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

## 单个网格实例的全部表面顶点，经 space 局部变换（space.global_transform.affine_inverse()*mi.global_transform）。
func vertices_in(mi:MeshInstance3D,space:Node3D) -> PackedVector3Array:
	var out:=PackedVector3Array()
	if mi==null or mi.mesh==null or space==null: return out
	var xf:Transform3D=space.global_transform.affine_inverse()*mi.global_transform
	var mesh:=mi.mesh
	var chunks:=[]
	if mesh is ArrayMesh:
		for s in mesh.get_surface_count(): chunks.append(mesh.surface_get_arrays(s))
	elif mesh is PrimitiveMesh:
		chunks.append(mesh.get_mesh_arrays())
	else:
		return out
	for arrays in chunks:
		var verts:Variant=arrays[Mesh.ARRAY_VERTEX]
		if verts==null: continue
		for v in verts: out.append(xf*v)
	return out

func bounds(points:PackedVector3Array) -> Dictionary:
	if points.is_empty(): return {}
	var lo:=points[0]
	var hi:=points[0]
	for p in points:
		lo=Vector3(minf(lo.x,p.x),minf(lo.y,p.y),minf(lo.z,p.z))
		hi=Vector3(maxf(hi.x,p.x),maxf(hi.y,p.y),maxf(hi.z,p.z))
	return {"lo":lo,"hi":hi}

func first_mesh(node:Node) -> MeshInstance3D:
	if node==null: return null
	for child in node.get_children():
		if child is MeshInstance3D: return child as MeshInstance3D
	return null

## Bibi 垂耳（一体网格耳区）：XY 前向投影总宽、高，最高/最低窄带顶点中心 x 及差值（上端-下端）。
func bibi_ear(model:Node3D) -> Dictionary:
	var pts:=BibiSkin.ear_vertices(model)
	if pts.is_empty(): return {}
	var b:=bounds(pts)
	var lo:Vector3=b["lo"]
	var hi:Vector3=b["hi"]
	var height:=hi.y-lo.y
	var band:=maxf(height*.02,1e-4)
	var top_sum:=0.
	var bottom_sum:=0.
	var top_n:=0
	var bottom_n:=0
	for p in pts:
		if p.y>=hi.y-band:
			top_sum+=p.x
			top_n+=1
		if p.y<=lo.y+band:
			bottom_sum+=p.x
			bottom_n+=1
	if top_n==0 or bottom_n==0: return {}
	var top_x:=top_sum/float(top_n)
	var bottom_x:=bottom_sum/float(bottom_n)
	return {
		"width":hi.x-lo.x,"height":height,
		"top_x":top_x,"bottom_x":bottom_x,"dx":top_x-bottom_x,
		"points":pts.size(),"lo":lo,"hi":hi}

## Banban 头部网格：左右最高峰间距（真实顶点）与正中 x≈0 处最高点到峰顶的落差。
func banban_head(model:Node3D) -> Dictionary:
	var parts:Dictionary=model.get("parts")
	var head:Node3D=parts.get("head") as Node3D
	var pts:=vertices_in(first_mesh(head),model)
	if pts.is_empty(): return {}
	var b:=bounds(pts)
	var lo:Vector3=b["lo"]
	var hi:Vector3=b["hi"]
	var tol:=maxf(1e-3,(hi.x-lo.x)*.005)
	var lpeak:=Vector3.ZERO
	var rpeak:=Vector3.ZERO
	var has_l:=false
	var has_r:=false
	var center_y:=-INF
	var has_c:=false
	for p in pts:
		if p.x<-tol:
			if not has_l or p.y>lpeak.y:
				lpeak=p
				has_l=true
		elif p.x>tol:
			if not has_r or p.y>rpeak.y:
				rpeak=p
				has_r=true
		else:
			if not has_c or p.y>center_y:
				center_y=p.y
				has_c=true
	if not (has_l and has_r and has_c): return {}
	var peak_y:=maxf(lpeak.y,rpeak.y)
	return {
		"spacing":lpeak.distance_to(rpeak),
		"left_x":lpeak.x,"right_x":rpeak.x,
		"left_y":lpeak.y,"right_y":rpeak.y,
		"center_y":center_y,"notch":peak_y-center_y,
		"points":pts.size()}

## Yesbi 胡萝卜本体（root_joint 首个子网格）宽高；三片叶簇网格最高点相对本体顶端的伸出高度。
func yesbi_body(model:Node3D) -> Dictionary:
	var root:Node3D=model.get("root_joint") as Node3D
	var fruit:=first_mesh(root)
	var body:=vertices_in(fruit,model)
	if body.is_empty(): return {}
	var bb:=bounds(body)
	var blo:Vector3=bb["lo"]
	var bhi:Vector3=bb["hi"]
	var blades:Variant=model.get("blades")
	if not (blades is Array) or (blades as Array).is_empty(): return {}
	var leaf:=PackedVector3Array()
	for blade in blades:
		if not (blade is MeshInstance3D): continue
		leaf.append_array(vertices_in(blade as MeshInstance3D,model))
	if leaf.is_empty(): return {}
	var lb:=bounds(leaf)
	var llo:Vector3=lb["lo"]
	var lhi:Vector3=lb["hi"]
	return {
		"width":bhi.x-blo.x,"height":bhi.y-blo.y,
		"body_lo":blo,"body_hi":bhi,
		"leaf_lo":llo,"leaf_hi":lhi,
		"leaf_rise":lhi.y-bhi.y,
		"points":body.size()+leaf.size()}

## 走路一周期抽样：Yesbi 双脚网格底缘相对地面 y=0 的离地最低点范围；Bibi 耳尖顶点摆动范围。
func walk_samples(group:Node3D,bibi:Node3D,yesbi:Node3D) -> Dictionary:
	var parts:Dictionary=yesbi.get("parts")
	var feet:Array=[first_mesh(parts.get("left_foot") as Node),first_mesh(parts.get("right_foot") as Node)]
	if feet[0]==null or feet[1]==null: return {}
	group.set("motion","idle")
	group.set("clock",0.)
	group.call("present")
	var rest:=BibiSkin.ear_vertices(bibi)
	if rest.is_empty(): return {}
	# 待机时最低顶点即前翻垂下的耳尖（放样首端收为一点）。
	var tip_index:=0
	for i in rest.size():
		if rest[i].y<rest[tip_index].y: tip_index=i
	var tip_start:=rest[tip_index]
	group.set("motion","walk")
	var foot_lo:=[INF,INF]
	var foot_hi:=[-INF,-INF]
	var tip_lo:=Vector3(INF,INF,INF)
	var tip_hi:=Vector3(-INF,-INF,-INF)
	var travel:=0.
	var finite_all:=true
	for k in WALK_SAMPLES+1:
		var t:=WALK_PERIOD*float(k)/float(WALK_SAMPLES)
		group.set("clock",t)
		group.call("present")
		for f in 2:
			var pts:=vertices_in(feet[f],yesbi)
			if pts.is_empty():
				finite_all=false
				continue
			var low:=INF
			for p in pts:
				if not finite_vec(p): finite_all=false
				low=minf(low,p.y)
			foot_lo[f]=minf(float(foot_lo[f]),low)
			foot_hi[f]=maxf(float(foot_hi[f]),low)
		var now:=BibiSkin.ear_vertices(bibi)
		if tip_index>=now.size():
			finite_all=false
			continue
		var tip:Vector3=now[tip_index]
		if not finite_vec(tip): finite_all=false
		tip_lo=Vector3(minf(tip_lo.x,tip.x),minf(tip_lo.y,tip.y),minf(tip_lo.z,tip.z))
		tip_hi=Vector3(maxf(tip_hi.x,tip.x),maxf(tip_hi.y,tip.y),maxf(tip_hi.z,tip.z))
		travel=maxf(travel,tip.distance_to(tip_start))
	return {
		"foot_lo":foot_lo,"foot_hi":foot_hi,
		"ear_lo":tip_lo,"ear_hi":tip_hi,"ear_range":tip_hi-tip_lo,
		"travel":travel,"tip_start":tip_start,
		"tip_finite":finite_vec(tip_lo) and finite_vec(tip_hi) and is_finite(travel),
		"finite":finite_all}

func run() -> void:
	if not ResourceLoader.exists(TARGET,"Script"):
		push_error("主实现 %s 不存在，无法回归"%TARGET)
		quit(1)
		return
	var script:=load(TARGET) as GDScript
	if script==null or not script.can_instantiate():
		push_error("主实现 %s 无法作为可实例化脚本加载"%TARGET)
		quit(1)
		return
	var built:Object=script.new()
	if not (built is Node3D):
		push_error("主实现应 extends Node3D，实际 %s"%built.get_class())
		quit(1)
		return
	var group:=built as Node3D
	root.add_child(group)
	group.set_process(false)
	await process_frame
	var models:Variant=group.get("models")
	if not (models is Array) or (models as Array).size()!=5:
		push_error("models 应为五只 Node3D，实际 %s"%str(models))
		group.free()
		quit(1)
		return
	for m in models:
		if not (m is Node3D):
			push_error("models 中存在非 Node3D：%s"%str(m))
			group.free()
			quit(1)
			return
	var bibi:=models[2] as Node3D
	var banban:=models[3] as Node3D
	var yesbi:=models[4] as Node3D
	group.call("select_hero",-1)
	group.set("motion","idle")
	group.set("mood",0)
	group.set("clock",0.)
	group.call("present")

	var ear:=bibi_ear(bibi)
	check(not ear.is_empty(),"Bibi 垂耳没有可测顶点")
	if not ear.is_empty():
		check(is_finite(ear["width"]) and ear["width"]>0.0,"Bibi 垂耳总宽应有限且为正，实际 %s"%str(ear["width"]))
		check(is_finite(ear["height"]) and ear["height"]>0.0,"Bibi 垂耳高应有限且为正，实际 %s"%str(ear["height"]))
		check(is_finite(ear["top_x"]) and is_finite(ear["bottom_x"]) and is_finite(ear["dx"]),"Bibi 垂耳上下端中心 x 应有限")
		print("Friends shape: 静止（idle, mood=0, clock=0，角色局部单位，真实网格顶点）")
		print("Bibi 垂耳 前向投影 总宽=%.2f 高=%.2f 上端中心x=%.2f 下端中心x=%.2f 上下端中心x差=%.2f（上-下，|差|=%.2f）"%[
			ear["width"],ear["height"],ear["top_x"],ear["bottom_x"],ear["dx"],absf(ear["dx"])])

	var head:=banban_head(banban)
	check(not head.is_empty(),"Banban 头部没有可测顶点")
	if not head.is_empty():
		check(is_finite(head["spacing"]) and head["spacing"]>0.0,"Banban 头顶两峰间距应有限且为正，实际 %s"%str(head["spacing"]))
		check(is_finite(head["notch"]) and head["notch"]>0.0,"Banban 正中缺口深度应有限且为正，实际 %s"%str(head["notch"]))
		print("Banban 头顶 最高点间距=%.2f（左峰 x=%.2f y=%.2f，右峰 x=%.2f y=%.2f） 正中缺口深度=%.2f（中心最高 y=%.2f）"%[
			head["spacing"],head["left_x"],head["left_y"],head["right_x"],head["right_y"],
			head["notch"],head["center_y"]])

	var body:=yesbi_body(yesbi)
	check(not body.is_empty(),"Yesbi 本体或叶簇没有可测顶点")
	if not body.is_empty():
		check(is_finite(body["width"]) and body["width"]>0.0,"Yesbi 本体宽应有限且为正，实际 %s"%str(body["width"]))
		check(is_finite(body["height"]) and body["height"]>0.0,"Yesbi 本体高应有限且为正，实际 %s"%str(body["height"]))
		check(is_finite(body["leaf_rise"]) and body["leaf_rise"]>0.0,"Yesbi 叶簇应伸出本体顶端且有限，实际 %s"%str(body["leaf_rise"]))
		print("Yesbi 本体 宽=%.2f 高=%.2f（y %.2f..%.2f） 叶簇顶y=%.2f 伸出本体高度=%.2f"%[
			body["width"],body["height"],body["body_lo"].y,body["body_hi"].y,
			body["leaf_hi"].y,body["leaf_rise"]])

	var walk:=walk_samples(group,bibi,yesbi)
	check(not walk.is_empty(),"走路抽样缺少 Yesbi 脚或 Bibi 垂耳网格")
	if not walk.is_empty():
		var lo:Array=walk["foot_lo"]
		var hi:Array=walk["foot_hi"]
		check(bool(walk["finite"]),"走路抽样顶点含非有限值")
		for f in 2:
			check(is_finite(float(lo[f])) and is_finite(float(hi[f])),"Yesbi %s脚底离地应有限"%["左" if f==0 else "右"])
			check(float(hi[f])-float(lo[f])>0.05,"Yesbi %s脚应随走路抬起，范围 %.3f..%.3f"%["左" if f==0 else "右",float(lo[f]),float(hi[f])])
		var range_vec:Vector3=walk["ear_range"]
		check(bool(walk["tip_finite"]) and finite_vec(range_vec),"Bibi 耳尖摆动应有限")
		check(float(walk["travel"])>0.05,"Bibi 耳尖应随走路摆动，最大位移 %.3f"%float(walk["travel"]))
		print("Friends shape: 走路一周期 %.1fs，共 %d 个采样（角色局部单位，地面 y=0）"%[WALK_PERIOD,WALK_SAMPLES+1])
		print("Yesbi 脚底离地 左=%.3f..%.3f 右=%.3f..%.3f"%[lo[0],hi[0],lo[1],hi[1]])
		print("Bibi 耳尖摆动范围 dx=%.3f dy=%.3f dz=%.3f 最大位移=%.3f（起点 x=%.2f y=%.2f z=%.2f）"%[
			range_vec.x,range_vec.y,range_vec.z,walk["travel"],
			walk["tip_start"].x,walk["tip_start"].y,walk["tip_start"].z])

	print("Friends shape: %d checks，%d failed"%[checks,failed])
	group.free()
	quit(1 if failed else 0)
