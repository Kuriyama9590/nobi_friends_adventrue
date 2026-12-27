extends Node3D
## 可编辑原件在 artwork/winter/library/front_yard.blend。
## Belly 与 Head 两个枢轴仍挂在脚底原点下，正脸朝 +Z。
## 每个实例只拥有自己的日夜材质与换装开关，所有网格共享。
const SNOW_SHADER := preload("res://snow_street/snow_friend.gdshader")
const Library := preload("res://snow_street/winter_library.gd")
const Assets := preload("res://snow_street/library/front_yard.res")

# 交换工具用的原点与头部未缩放时的半径。游戏演出使用 Blender 回导的实际枢轴。
const BELLY_POS := Vector3(0.0, 0.555, 0.0)
const HEAD_POS := Vector3(-0.032, 1.347, 0.027)
const HEAD_R := Vector3(0.586, 0.535, 0.555)
const SCARF_COLS := ["d93646", "168075", "427cc7", "a35491"]

var belly: Node3D
var head: Node3D

var _body_trim: Node3D
var _left: Node3D
var _right: Node3D
var _nose: Node3D
var _smile: Node3D
var _sliding: Node3D
var _seat := Vector3.ZERO
var _push := Vector3.ZERO
var _remaining := 0.0
var _scarf_nodes: Array[Node3D] = []
var _face_nodes: Array[Node3D] = []
var _hat_nodes: Array[Node3D] = []
var _snow_mat: ShaderMaterial
var _night := -1.0
var _built := false
var _pending := [0, 1, -1, 3, true, true]
var _applied := false
var belly_rest: Transform3D
var head_rest: Transform3D
var _mat_cache: Dictionary = {}


func _ready() -> void:
	if _built:
		return
	_snow_mat = _make_mat(0.90, 0.0)
	_snow_mat.set_shader_parameter("pressed", true)
	var original := Library.make(Assets, "围巾雪人", _mats_for())
	belly = original.get_node("Belly")
	head = original.get_node("Head")
	belly_rest = belly.transform
	head_rest = head.transform
	for pivot in [belly, head]:
		original.remove_child(pivot)
		add_child(pivot)
	original.free()
	_body_trim = belly.get_node("BodyTrim")
	_left = belly.get_node("TwigLeft")
	_right = belly.get_node("TwigRight")
	_nose = head.get_node("Carrot")
	_smile = head.get_node("Pebbles")
	for i in 4:
		_scarf_nodes.append(belly.get_node("Scarf%d" % i))
		_hat_nodes.append(head.get_node("Hat%d" % i))
	for i in 3:
		_face_nodes.append(head.get_node("Face%d" % i))
	set_meta("wardrobe_source", "blender")
	_built = true
	assemble(_pending[0], _pending[1], _pending[2], _pending[3], _pending[4], _pending[5])


static func _make_mat(rough: float, metal: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SNOW_SHADER
	m.set_shader_parameter("shine", (1.0 - rough) * (0.15 + metal * 0.55))
	return m


func dress(scarf: int, face: int, hat: int) -> void:
	seat_piece()
	var dressed := scarf >= 0 and scarf < 4
	assemble(scarf, face, hat, 3 if dressed else 0, face >= 0 and face < 3, dressed)


## 衣饰沿用原有编号。两根树枝、胡萝卜和胸前石扣由玩家分次安放。
func assemble(scarf: int, face: int, hat: int, twigs: int, carrot: bool, buttons: bool, animate := false) -> void:
	if _applied and _pending[0] == scarf and _pending[1] == face and _pending[2] == hat \
			and _pending[3] == twigs and _pending[4] == carrot and _pending[5] == buttons:
		return
	_pending = [scarf, face, hat, twigs, carrot, buttons]
	if not _built or belly == null or head == null:
		return
	seat_piece()
	if animate and _applied:
		if (twigs & 1) and not _left.visible:
			_insert(_left, Vector3(-0.16, 0.09, 0.02))
		elif (twigs & 2) and not _right.visible:
			_insert(_right, Vector3(0.15, 0.03, 0.02))
		elif carrot and not _nose.visible:
			_insert(_nose, Vector3(0.04, -0.01, 0.16))
		elif buttons and not _body_trim.visible:
			_insert(_body_trim, Vector3(0.0, 0.018, 0.09))
	_applied = true
	_left.visible = (twigs & 1) != 0
	_right.visible = (twigs & 2) != 0
	_nose.visible = carrot
	_smile.visible = face >= 0 and face < 3
	_body_trim.visible = buttons
	for i in _scarf_nodes.size():
		_scarf_nodes[i].visible = (i == scarf)
	for i in _face_nodes.size():
		_face_nodes[i].visible = (i == face)
	for i in _hat_nodes.size():
		_hat_nodes[i].visible = (i == hat)


func _insert(part: Node3D, from: Vector3) -> void:
	_sliding = part
	_seat = part.position
	_push = from
	_remaining = 1.0
	part.position = _seat + _push


## 只动挂点。快速连点、撤回或退出时，先让上一件回到原位。
func seat_piece(dt := 1.0) -> void:
	if _sliding == null:
		return
	_remaining = maxf(0.0, _remaining - dt / 0.19)
	_sliding.position = _seat + _push * (_remaining * _remaining)
	if _remaining == 0.0:
		_sliding = null


func tint(night: float) -> void:
	if _snow_mat == null:
		return
	var k := clampf(night, 0.0, 1.0)
	if absf(k - _night) < 0.004:
		return
	_night = k
	for material in _mats_for().values():
		material.set_shader_parameter("dusk", k)


func _mats_for() -> Dictionary:
	if not _mat_cache.has("m"):
		_mat_cache["m"] = {
			"snow": _snow_mat,
			"soft": _make_mat(0.84, 0.0),
			"gloss": _make_mat(0.86, 0.0),
			"metal": _make_mat(0.34, 0.58),
		}
	return _mat_cache["m"]
