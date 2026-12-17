extends "res://tests/mill_clearance.gd"

## 从整镇的立体入口重走同一套八向路线。三角网只在测试中构建，不参与游戏的遮挡判定。
const STALLS := ["14","15","16"]
var _view: Camera3D
var _feet: Array
var _actors: Array
var _cards: Array
var _roofs: Dictionary = {}
var _turns := 0
var _rays := 0
var _hits := 0


func _initialize() -> void:
	town = preload("res://mill_3d/street.tscn").instantiate()
	output_dir = "res://builds/立体小镇/建筑独立验收/"
	_run.call_deferred()


func _from_spawn() -> void:
	_view = town.get("view")
	_feet = town.get("friends")._feet
	_actors = town.get("friends")._actors
	_cards = town.get("friends")._cards
	_check(_feet.size()==5 and _view.current,"立体相机与五人脚底")
	_check(absf(_view.global_basis.z.x)<.001,"正面机位没有对齐北向行走轴")
	_check(not town.field.visible,"立体外景仍叠着平面街景")
	var village: Node3D = town.get("village")
	for site: Node3D in village.get_children():
		var id := str(site.name)
		var rect: Rect2 = town.plan.places[id].rect
		var center := rect.get_center()/Town.Plan.M
		_check(site.global_position.is_equal_approx(Vector3(center.x,0,center.y)),id+" 模型原点偏离占地中心")
		# 晾衣、门扇等会动的零件独立成网格。按实际包围盒取屋身，避免误用小物件。
		var shell: MeshInstance3D
		var box := AABB()
		for part: Node3D in site.get_children():
			if not part is MeshInstance3D: continue
			var bounds: AABB = part.global_transform*part.get_aabb()
			if bounds.get_volume()>box.get_volume():
				shell = part
				box = bounds
		_check(shell!=null and box.size.y>1.,id+" 缺少立体屋身")
		if not shell: continue
		var triangles := shell.mesh.generate_triangle_mesh()
		_check(triangles!=null,id+" 未生成三角网")
		_roofs[id] = [shell,box,triangles,shell.global_transform.affine_inverse()]
	_check(_roofs.size()==28,"立体镇应有 25 栋房屋和 3 处摊位")
	await super._from_spawn()


func _leader_screen() -> Vector2:
	return _view.unproject_position(_feet[0].global_position)


func _joint(i: int,canvas: Vector2) -> Vector3:
	var pixels: Vector2 = canvas-_actors[i].position
	var card: Sprite3D = _cards[i]
	return card.to_global(Vector3(pixels.x,-pixels.y,0)*card.pixel_size)


func _frame(note: String) -> void:
	super._frame(note)
	for i in _feet.size():
		var foot: Vector3 = _feet[i].global_position
		var point: Vector2 = town.party.actors[i].position/Town.Plan.M
		checks += 1
		if Vector2(foot.x,foot.z).distance_to(point)>.02:
			_flag("立体脚底漂移 "+town.party.actors[i].hero,str(note," ",foot," vs ",point))


func _visibility(note: String) -> void:
	# 正交镜头下，五条视线互相平行。直接查屋面三角形，避免把山墙两边的空气算成瓦片。
	var visible_rect := Rect2(Vector2.ZERO,Town.VIEW)
	for i in _feet.size():
		var head := _joint(i,_actors[i].head.global_position)
		var eye := head+_view.global_basis.z*28.
		var screen := _view.unproject_position(head)
		if i==0: _check(visible_rect.has_point(screen),note+" 领队离开画面 "+str(screen))
		if not visible_rect.has_point(screen): continue
		_rays += 1
		for id in _roofs:
			var data: Array = _roofs[id]
			var bounds: AABB = data[1]
			if bounds.intersects_segment(head,eye)==null: continue
			var inverse: Transform3D = data[3]
			var triangles: TriangleMesh = data[2]
			if triangles.intersect_segment(inverse*head,inverse*eye).is_empty(): continue
			var mesh: MeshInstance3D = data[0]
			_hits += 1
			checks += 1
			if mesh.is_visible_in_tree() and mesh.transparency<.42:
				_flag("屋檐遮脸 "+id,str(note," ",town.party.actors[i].hero," ",head," 透明度 ",mesh.transparency))


func _inspect_side(id: String,col: int,row: int) -> void:
	_visibility(id+HEADINGS[col])
	await super._inspect_side(id,col,row)
	if not _roofs.has(id): return
	# 第一次撞墙后，再按相反方向跑离，防止只在停靠点检查到正确队形。
	var side: Vector2 = SIDES[col]
	var note: String = id+" "+HEADINGS[col]+" 转身"
	town._keys[KEY_SHIFT] = true
	if side.x!=0: town._keys[KEY_D if side.x>0 else KEY_A] = true
	if side.y!=0: town._keys[KEY_S if side.y>0 else KEY_W] = true
	for i in 6:
		town._process(.05)
		_frame(note)
	town._keys.clear()
	for i in 24:
		town._process(.08)
		_frame(note+" 停步")
	_visibility(note)
	_turns += 1


func _rod_grip() -> void:
	# 推镜、走近和跳上凳面之后，随收竿过程反查两只手的实际屏幕投影。
	_approach(town.plan.stop("21"),Vector2.UP,0)
	var art = town.get("landmarks")
	var rod: MeshInstance3D = art._rod
	var line: MeshInstance3D = art._line
	var bob: MeshInstance3D = art._bob
	var before := [rod.transform,line.transform,bob.position]
	var samples := 0
	var max_gap := 0.
	town.open_place("21")
	for step in 280:
		town._process(.025)
		if town.location!="21": break
		if town.fishing.ready() and step>=150: town._close()
		if town.focus_move.site.fishing.tackle.raised<=0.: continue
		var start := _view.unproject_position(rod.to_global(Vector3(-.14,0,0)))
		var end := _view.unproject_position(rod.to_global(Vector3(.64,0,0)))
		for side in [-1,1]:
			var hand: Node2D = _actors[0].body.get_node("LeftHand" if side<0 else "RightHand")
			var p := _view.unproject_position(_joint(0,hand.to_global(Vector2(side*7,1))))
			var gap := p.distance_to(Geometry2D.get_closest_point_to_segment(p,start,end))
			max_gap = maxf(max_gap,gap)
			_check(gap<1.,"手心脱离握柄 "+str(step," ",side," ",gap))
			samples += 1
		_check(line.global_position.is_equal_approx(rod.to_global(art.ROD_TIP)),"鱼线未接到竿梢")
		_check(line.to_global(Vector3.UP).is_equal_approx(bob.global_position),"鱼线未接到浮子")
	_check(samples>60 and town.location=="","钓台没有走完举竿和收竿")
	_check(rod.transform.is_equal_approx(before[0]) and line.transform.is_equal_approx(before[1]) and
		bob.position.is_equal_approx(before[2]),"钓竿未放回原位")
	print("钓台双爪接触 ",samples," 次，最大误差 ",max_gap," 像素")


func _sides() -> void:
	await super._sides()
	for id: String in STALLS:
		var door := town.plan.stop(id)
		_approach(door,Vector2.UP,0)
		_check(town.nearby==id,id+" 摊前不是本摊")
		await _interact(id,true)
		var rect: Rect2 = town.plan.places[id].rect
		_approach(Vector2(door.x,rect.position.y-24),Vector2.DOWN,0)
		_check(town.nearby!=id,id+" 站在摊后不应触发")
		await _interact(id,false)
	_check(_turns>=28*8-blocked,"未逐栋完成能起跑的方向")
	_check(_rays>0 and _hits>0,"没有命中可检查的屋面和墙体")
	_rod_grip()
	for line in log_rows:
		if line.ends_with("无落脚点"): print(line)
	print("立体外景复核，另查三摊位正背面，反向跑 ",_turns," 次，视线 ",_rays," 条，屋面、墙体命中 ",_hits," 次")
