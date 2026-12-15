extends Node2D

## 原点在 Bibi 脚下。提灯前可从 jar 读取光源位置，落地后罐底固定在 LANDING。
const Friend = preload("res://actor/actor.tscn")
const Actor = preload("res://actor/actor.gd")
const Props = preload("res://old_boat/props.gd")
const LIGHT_AT := 0.5
const LANDING := Vector2(0, 15)
const JAR_SCALE := 0.45
const JAR_BOTTOM := 42.0
var actor: Actor = Friend.instantiate()
var jar := Props.new("jar")
var _phase := 0.0


func _ready() -> void:
	actor.set_hero("Bibi")
	add_child(actor)
	for hand in ["LeftHand", "RightHand"]:
		actor.body.get_node(hand + "/Paw").set_layer(7)
	jar.handled = true
	jar.z_index = 6
	jar.scale = Vector2.ONE * JAR_SCALE
	add_child(jar)
	sample(_phase)


func sample(t: float) -> void:
	_phase = clampf(t, 0.0, 1.0)
	if not actor.is_node_ready():
		return
	t = _phase
	# 先屈身再捧起。聚光时略微抬头，给提手和嘴角留出间隙。
	var height := Actor._keys(t, [0,1, 0.12,0.958, 0.43,1.045, 0.52,1.058, 0.61,1.04,
		0.79,0.91, 0.95,1.01, 1,1])
	var tilt := Actor._keys(t, [0,-2, 0.13,-4, 0.43,0, 0.61,0, 0.8,3, 1,0])
	actor.body.scale.y = height
	actor.body.position.y = -12 - 33 * height
	actor.head.rotation_degrees = tilt
	var face := actor.head.get_node("Face")
	face.set_flop(Actor._keys(t, [0,0, 0.16,3, 0.38,-3, 0.55,1, 0.66,0, 0.83,4, 0.96,-1, 1,0]))
	if t >= 0.28 and t < 0.71:
		face.set_cel("joy")
	elif t >= 0.1 and t < 0.16:
		face.set_cel("blink")
	else:
		face.set_cel("smile")

	var floor_y := LANDING.y - JAR_BOTTOM * JAR_SCALE
	jar.position = Vector2(LANDING.x, Actor._keys(t, [0,-12, 0.12,-9, 0.43,-21, 0.52,-23,
		0.61,-22, 0.78,floor_y]))
	jar.lit = t >= LIGHT_AT
	# 放稳后才松手。爪心和罐子共用一个坐标系，躯干起伏不改变握持点。
	var release := smoothstep(0.8, 0.98, t)
	for side in [-1, 1]:
		var hand: Bone2D = actor.body.get_node("LeftHand" if side < 0 else "RightHand")
		var grip := jar.transform * Vector2(side * 60, -10)
		var rest := Vector2(side * 61, -46)
		var point := grip.lerp(rest, release)
		point.x += side * 8 * sin(PI * release)
		hand.rotation_degrees = side * lerpf(-22, 18, release)
		var center := Vector2(side * 7, 1).rotated(hand.rotation)
		hand.position = actor.body.transform.affine_inverse() * point - center
