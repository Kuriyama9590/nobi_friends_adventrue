extends Node3D

## 镜头仍在镇上。临时借用 19 号地点的餐布、手绘食物和五套骨架，仅将这组细节铺在原地。
const Plan = preload("res://mill_3d/town/plan.gd")
const Meals = preload("res://mill_3d/town/moments_meals.gd")
const Speech = preload("res://mill_3d/town/speech.gd")
const PITCH := 54.
const SIZE := 3.66
const FRAME := Vector2i(1280,800)
const PIXEL := Meals.MAT_SCALE/Plan.M
var target := Vector3.ZERO
var _still: MeshInstance3D
var _board: SubViewport
var _paper: Node2D
var _mat: Sprite3D
var _site: Node2D
var _meal: Meals
var _index := 0


func build(landmarks: Node3D) -> void:
	var lawn := landmarks.get_node("19") as Node3D
	_still = lawn.get_node("外景")
	target = lawn.position+Vector3(Meals.MAT_AT.x/Plan.M,.052,Meals.MAT_AT.y/Plan.M)


func _prepare() -> void:
	_board = SubViewport.new()
	_board.size = FRAME
	_board.disable_3d = true
	_board.transparent_bg = true
	_board.msaa_2d = Viewport.MSAA_2X
	_board.gui_disable_input = true
	add_child(_board)
	_paper = Node2D.new()
	_board.add_child(_paper)
	_mat = Sprite3D.new()
	_mat.texture = _board.get_texture()
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_mat.pixel_size = PIXEL
	_mat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.position = target
	_mat.rotation.x = -PI*.5
	# 正交镜头俯看时抵消纵向缩短，耳朵、圆爪和茶杯不被压扁。
	_mat.scale.y = 1./sin(deg_to_rad(PITCH))
	add_child(_mat)


func sync(active: bool,site,phase: float) -> void:
	if not active or not is_instance_valid(site) or phase<=.34:
		if _site: _release()
		return
	if site==_site: return
	if _site: _release()
	if not _board: _prepare()
	_site = site
	_meal = site.picnic
	_index = _meal.get_index()
	# 蒸汽方向仍由原地点坐标确定。只消去远景缩放，不触碰动作计时和各个图层的顺序。
	_paper.position = _site.position
	var ratio := 1./Meals.MAT_SCALE
	var anchor := (_site.position+Meals.MAT_AT)*ratio
	_board.canvas_transform = Transform2D(Vector2.RIGHT*ratio,Vector2.DOWN*ratio,Vector2(FRAME)*.5-anchor)
	_meal.reparent(_paper,false)
	_board.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_mat.show()
	_still.hide()


func world_head(index: int) -> Vector3:
	if not is_instance_valid(_meal) or not _meal.cast.has(index): return target
	var p := Speech.crown(_meal.cast[index])-Vector2(FRAME)*.5
	return _mat.to_global(Vector3(p.x,-p.y,0.)*PIXEL)


func _release() -> void:
	if is_instance_valid(_site) and is_instance_valid(_meal):
		_meal.reparent(_site,false)
		_site.move_child(_meal,_index)
	_site = null
	_meal = null
	_board.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mat.hide()
	_still.show()
