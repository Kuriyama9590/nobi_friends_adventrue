extends Node2D

## 磨坊镇的户外近景只管理镜头内的活动。地点、方向、声音开关和返回位置由镇上保留。
const Stage = preload("res://mill_3d/town/moments_stage.gd")
const Meals = preload("res://mill_3d/town/moments_meals.gd")
const Water = preload("res://mill_3d/town/moments_water.gd")
const Music = preload("res://mill_3d/town/moments_music.gd")
signal changed(title: String,line: String,choices: Array)
signal finished()
signal sound(key: String)
var scene: Stage


func begin(id: String,flags: Dictionary) -> void:
	z_index = -48
	if is_instance_valid(scene): scene.free()
	match id:
		"19","11","F1": scene = Meals.new()
		"13","20": scene = Music.new()
		"21","boat","yellow","blue","red": scene = Water.new()
		_:
			finished.emit()
			return
	add_child(scene)
	scene.changed.connect(changed.emit)
	scene.sound.connect(sound.emit)
	set_process(true)
	scene.open(id,flags)


func _finish() -> void:
	scene.choices = []
	set_process(false)
	finished.emit()


func choose(index: int) -> void:
	if not scene or index < 0 or index >= scene.choices.size(): return
	if index == scene.choices.size()-1:
		_finish()
	else:
		scene.take(index)


func _process(delta: float) -> void:
	if scene: scene.tick(delta)
