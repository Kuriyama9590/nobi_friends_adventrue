extends Node2D

## 跳板特写借用旧船委托的动作和进度。布包和木料箱仅在近景里展开，没有新的地图停靠点。
const Story = preload("res://old_boat/story.gd")
const Step = Story.Step
const River = Story.River
const Focus = preload("res://mill_3d/town/focus_move.gd")
const SUPPLIES := Rect2(-73,-41,151,54)
signal changed(title: String,line: String,choices: Array)
signal finished
signal sound(key: String)
var story: Story
var party: River.Party
var speaker: Node2D
var board := false
var _options: Array[String] = []
var _bag := River.Props.new("bag")
var _box := River.Scenery.new("basket")
var _cord := River.Props.new("cord")
var _jar := River.Props.new("jar")
var _cast := River.Lamp.new()


func begin(quest: Story,team: River.Party,focus: Focus,landing: Vector2,outfit: River.TrailOutfit) -> void:
	story = quest
	party = team
	set_process(false)
	# 不挪动五人的脚底。镜头包括说话者和跳板，材料在队伍面前摆开。
	var bounds := Rect2(landing,Vector2.ZERO)
	var front := landing.y
	for actor in party.actors:
		bounds = bounds.expand(actor.position).expand(actor.position-Vector2(0,76))
		front = maxf(front,actor.position.y)
	# 跳板西边有个数浪花的孩子，避开他站着的草地。有人站到跳板上时在岸上的空地铺开。
	position = landing+Vector2(44,45)
	var clear := Rect2(position+SUPPLIES.position,SUPPLIES.size).grow_individual(28,2,28,73)
	for actor in party.actors:
		if clear.has_point(actor.position):
			position = Vector2(landing.x-218,front+46)
			break
	bounds = bounds.expand(position+Vector2(-96,16)).expand(position+Vector2(96,16))
	focus.boat = false
	focus.local = true
	focus.aim = bounds.get_center()
	for item in [_bag,_box,_cord,_jar,_cast]:
		add_child(item)
		item.z_index = 1050
	_bag.position = Vector2(-49,-10)
	_box.position = Vector2(52,-5)
	_cord.position = Vector2(11,-8)
	_jar.position = Vector2(-15,-9)
	_bag.scale = Vector2.ONE*.4
	_box.scale = Vector2.ONE*.4
	_cord.scale = Vector2.ONE*.29
	_jar.scale = Vector2.ONE*.24
	_cast.position = party.actors[2].position-position
	_cast.scale = party.actors[2].scale
	_cast.z_as_relative = false
	_cast.z_index = party.actors[2].z_index
	_cast.hide()
	outfit.attach_cast(_cast.actor)
	_offer()


func _offer(line := "") -> void:
	_box.get_child(0).visible = not story.has_cord
	_cord.visible = story.has_cord and story.step<Step.MAGIC
	_jar.visible = story.has_jar and story.step<Step.CAST
	_jar.handled = story.world.lantern.handled
	_options.clear()
	var labels := []
	if story.step!=Step.CAST:
		if not story.checked or story.step in [Step.TIE,Step.MAGIC]:
			_options.append("bag")
			labels.append(story._action("bag"))
		if not story.has_cord:
			_options.append("box")
			labels.append("让 Bobo 翻木料箱找绳圈")
		_options.append("board")
		labels.append("登上旧船")
		_options.append("leave")
		labels.append("回镇上")
	changed.emit("跳板边",line,labels)


func choose(index: int) -> void:
	if index<0 or index>=_options.size(): return
	var key := _options[index]
	if key in ["leave","board"]:
		board = key=="board"
		finished.emit()
		return
	story._use(key)
	var line := story.ui.message.text
	var who := River.Party.Actor.HEROES.find(story.ui.speaker.text)
	speaker = party.actors[who] if who>=0 else null
	story._dismiss()
	if story.step==Step.MAGIC: sound.emit("glass")
	if story.step==Step.CAST:
		party.actors[2].hide()
		_cast.show()
		speaker = _cast.actor
	_offer(line)


func _process(dt: float) -> void:
	if story.step!=Step.CAST: return
	var before := story.clock
	story.clock += dt
	story._events(dt)
	if before<1. and story.clock>=1.: sound.emit("glass")
	if story.step==Step.CAST:
		_cast.sample(story.clock/2.)
		if _cast.jar.lit: party.light_at = party.to_local(_cast.jar.global_position)
	else:
		_cast.hide()
		party.actors[2].show()
		speaker = null
		_offer()


func finish(outfit: River.TrailOutfit) -> void:
	if story.step==Step.CAST:
		# 没演完便离开，提手仍系好，再回来可重新聚光。
		story.world.detach_lamp()
		story.world.lantern.lit = false
		story._cast_sound = false
		story._advance(Step.MAGIC)
		_cast.hide()
		party.actors[2].show()
		party.light_at = Vector2.INF
		speaker = null
		_offer()
	# 风巾随 Bibi 回到街上的骨架，再释放近景。
	outfit.advance(0,story.town_clock.darkness)
	outfit._cast = null
