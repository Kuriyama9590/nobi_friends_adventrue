extends "res://old_boat/ink.gd"

## 只管理动作节拍。餐布和道具的图层始终由镇上的地点绘制。
const Actor = preload("res://actor/actor.gd")
const Friend = preload("res://actor/actor.tscn")
const Yard = preload("res://world/yard.gd")
const Outfit = preload("res://old_boat/trail_outfit.gd")
const TUNE := [1,2,0]
signal changed(title: String,line: String,choices: Array)
signal sound(key: String)
var id: String
var flags: Dictionary
var mode := ""
var choices: Array = []
var time := 0.0
var age := 0.0
var cast: Dictionary[int,Actor] = {}
var scarves := {}
var _light := Outfit.new()


func open(key: String,data: Dictionary) -> void:
	id = key
	flags = data
	start()
	tick(0.0)


func show_line(state: String,title: String,line_text: String,options: Array) -> void:
	mode = state
	choices = options
	age = 0.0
	changed.emit(title,line_text,options)


func tick(delta: float) -> void:
	time += delta
	age += delta
	for i in cast: cast[i].sample("idle",fposmod(time*0.41+i*0.19,1.0),false,false,false)
	animate(delta)
	for i in scarves:
		scarves[i].advance(cast[i],cast[i].position,delta,time,false)


func start() -> void: pass
func take(_index: int) -> void: pass
func animate(_delta: float) -> void: pass


func friend(i: int,at: Vector2,magnify: float,layer := 15) -> Actor:
	var actor: Actor = Friend.instantiate()
	actor.set_hero(Actor.HEROES[i])
	actor.position = at
	actor.scale = Vector2.ONE*magnify*Yard.RATIO[i]
	actor.z_index = layer
	add_child(actor)
	cast[i] = actor
	var material := ShaderMaterial.new()
	material.shader = preload("res://old_boat/trail_light.gdshader")
	_light._add_light(actor,material)
	if flags.get("scarf"):
		var kerchief := Outfit.Kerchief.new()
		actor.neck.add_child(kerchief)
		kerchief.setup(i,at)
		kerchief.show()
		scarves[i] = kerchief
	return actor


func pose(i: int,action: String,t: float) -> void:
	cast[i].sample(action,clampf(t,0,1),false,false,false)


# 以实际爪心为握点。只在身体边缘内挪圆爪，够不着时挪动角色或递给同伴。
func paw(i: int,side: int,offset: Vector2) -> Vector2:
	var actor := cast[i]
	var wrist: Bone2D = actor.body.get_node("LeftHand" if side < 0 else "RightHand")
	var palm := wrist.get_node("Paw")
	palm.set_layer(7)
	wrist.rotation = -0.3*side
	var center := Vector2.ZERO if i == 4 else Vector2(7*side,1).rotated(wrist.rotation)
	wrist.position = offset-center
	return actor.transform*(actor.body.transform*offset)
