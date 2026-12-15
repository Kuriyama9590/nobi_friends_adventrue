extends "res://old_boat/ink.gd"

## 书签、珐琅扣和对话框共用一组颜料。热区仍然交给 Godot Button。
const UI = preload("res://lab/ui.gd")
const TEAL := Color("235162")
const SEA := Color("328687")
const JADE := Color("68bba7")
const NIGHT := Color("293251")
const BRASS := Color("a45d36")
const GOLD := Color("f4b95b")
const GILT := Color("ffe19b")
const IVORY := Color("fff7dc")
const COCOA := Color("573c3c")
const CORAL := Color("e8735a")
const SHADOW := Color("27192c5e")
var motif: String
var active := false
var hot := false


func _init(style := "") -> void:
	motif = style


static func decorate(control: Control,style: String) -> Node2D:
	var art := new(style)
	art.name = "Trim"
	control.add_child(art)
	control.resized.connect(art.queue_redraw)
	return art


static func button(parent: Control,rect: Rect2,style: String,caption: String,callback: Callable,tip := "") -> Button:
	var b := Button.new()
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = tip
	b.accessibility_name = tip if caption == "" else caption
	b.pressed.connect(callback)
	for state in ["normal","hover","pressed","focus","disabled"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	parent.add_child(b)
	var trim := decorate(b,style)
	b.mouse_entered.connect(func(): trim.hot = true; trim.queue_redraw())
	b.mouse_exited.connect(func(): trim.hot = false; trim.queue_redraw())
	if caption != "":
		var inset := 43 if style == "action" else 0
		var text_box := Rect2(inset,0,rect.size.x-inset,rect.size.y-2)
		var ink := COCOA if style == "paper" or style == "action" else IVORY
		UI.label(b,caption,text_box,19,ink,true,HORIZONTAL_ALIGNMENT_CENTER).name = "Text"
	return b


func jewel(p: Vector2,r: float,gem := SEA) -> void:
	oval(p.x,p.y+1,r+1,r+1,BRASS)
	oval(p.x,p.y,r,r,GILT,1.4,BRASS)
	oval(p.x,p.y,r*0.71,r*0.71,gem.darkened(0.22))
	oval(p.x,p.y-0.12*r,r*0.59,r*0.53,gem)
	oval(p.x-r*0.18,p.y-r*0.33,r*0.27,r*0.17,IVORY)


func sparkle(x: float,y: float,r: float,c := GOLD) -> void:
	shape(Art.star(Vector2(x,y),r,4,0.32),c,0)


func _badge(w: float,h: float,cream: bool,r: int) -> void:
	var rect := Rect2(0,0,w,h)
	box(Rect2(0,4,w,h),SHADOW,r+1,3,SHADOW)
	box(rect,BRASS,r,2,COCOA)
	box(rect.grow(-1.4),GILT,r-1,1.3,GOLD)
	var fill := IVORY if cream else TEAL
	if hot: fill = Color("ffebaf") if cream else SEA
	box(rect.grow(-4),fill,r-4,1.3,Color("dba369") if cream else BRASS)
	var stitch := Color("d7935d") if cream else Color("94d1ba")
	for y in [8,h-8]:
		draw_dashed_line(Vector2(r,y),Vector2(w-r,y),stitch,1.25,4.0)


func _draw() -> void:
	var bounds: Vector2 = get_parent().size
	var w := bounds.x
	var h := bounds.y
	var mid := h/2
	match motif:
		"title":
			_badge(w,h,true,24)
			line(Vector2(178,17),Vector2(178,h-17),Color("dc9661"),1.5)
			sparkle(178,mid,5,BRASS)
			draw_set_transform(Vector2(30,mid),-0.13)
			_medal(36)
			for side in [-1,1]:
				draw_set_transform(Vector2(30,mid),-0.13,Vector2(side,1))
				curve([0,-13,6,-19,16,-22,24,-19,24,-8,25,5,24,16,16,13,7,16,0,19],GOLD,2,COCOA)
				curve([0,-13,5,-19,14,-23,21,-22,21,-11,21,2,21,12,13,12,6,12,0,17],IVORY,2,BRASS)
				arc_line([4,10,10,6,12,6,17,6],Color("e4ad78"),1.4)
			draw_set_transform(Vector2(30,mid),-0.13)
			poly([12,4,18,4,18,23,15,19,12,23],CORAL,1,BRASS)
			shape(Art.star(Vector2(0,-6),13,5,0.57),GOLD,2,COCOA)
			sparkle(-1,-8,5,IVORY)
			sparkle(26,-25,9)
			sparkle(-24,22,5,IVORY)
			if active:
				oval(26,-22,9,9,CORAL,2,IVORY)
				sparkle(26,-22,6,IVORY)
		"task","help":
			box(Rect2(0,2,w,h),SHADOW,17)
			box(Rect2(0,0,w,h),Color("263647ec"),17,1.6,Color("efd09f"))
			if motif == "task":
				shape(Art.star(Vector2(20,mid),10,5,0.52),GOLD,1,BRASS)
				sparkle(20,mid,5,IVORY)
			sparkle(w-15,mid,4,GILT)
		"talk":
			_badge(w,h,true,29)
			box(Rect2(12,12,w-24,h-24),Color("fffae9"),20)
			for side in [1,-1]:
				draw_set_transform(Vector2(16 if side==1 else w-16,h-16),0,Vector2(side,1))
				arc_line([0,-36,-4,-5,9,0,42,0],GOLD,2.5)
				curve([7,-8,4,-20,11,-20,7,-29,20,-20,10,-17,7,-8],JADE,1.3,SEA)
				curve([9,-7,13,-15,20,-8,29,-15,27,-5,14,-4,9,-7],JADE,1.3,SEA)
				sparkle(4,-3,7,GOLD)
			draw_set_transform(Vector2.ZERO)
			oval(82,46,47,47,TEAL,3,BRASS)
			oval(82,46,43,43,Color("a7dfc8"),3,GILT)
			for x in [30,131]:
				sparkle(x,34,7,Color("efad48"))
			box(Rect2(24,76,116,34),TEAL,17,2,GOLD)
			draw_dashed_line(Vector2(154,25),Vector2(154,h-25),Color("dcb689"),1.5,5)
		"action","paper","primary":
			_badge(w,h,motif != "primary",int(mid))
			if motif == "action":
				oval(29,mid,18,18,SEA,2,BRASS)
				oval(29,mid-1,16,16,TEAL,1.5,GILT)
			else:
				sparkle(16,mid,5,GOLD)
			sparkle(w-16,mid,5,GOLD)
		_:
			draw_set_transform(Vector2(w/2,mid))
			_medal(mid-1)
			match motif:
				"compass":
					draw_arc(Vector2.ZERO,15,0,TAU,36,GILT,1.6,true)
					for i in 4:
						var d := Vector2.from_angle(i*PI/2)
						line(d*13,d*17,IVORY,1.9)
					draw_set_transform(Vector2(w/2,mid),0.57)
					poly([-5,0,0,-18,5,0],CORAL,1.3,IVORY)
					poly([-5,0,0,18,5,0],IVORY,1.3,GOLD)
					jewel(Vector2.ZERO,3.4)
				"plus","minus":
					line(Vector2(-9,0),Vector2(9,0),IVORY,4.2)
					if motif == "plus": line(Vector2(0,-9),Vector2(0,9),IVORY,4.2)
				"sound":
					oval(-7,7,6,4.6,GILT)
					oval(7,4,6,4.6,GILT)
					poly([-3,7,-3,-11,11,-14,11,4,8,5,8,-7,0,-5,0,7],GILT,0)
					if not active:
						line(Vector2(-13,-13),Vector2(13,13),COCOA,5)
						line(Vector2(-13,-13),Vector2(13,13),Color("ff9d7e"),3)
				"album":
					draw_set_transform(Vector2(w/2,mid),0.18)
					box(Rect2(-11,-15,24,31),GILT,4,1.7,BRASS)
					draw_set_transform(Vector2(w/2-2,mid),-0.18)
					box(Rect2(-13,-16,24,32),Color("914f66"),4,2,GILT)
					box(Rect2(-10,-13,18,26),NIGHT,2,1.4,GOLD)
					shape(Art.star(Vector2(-1,0),8,5,0.52),GILT,0)
					sparkle(15,-13,6,IVORY)


func _medal(r: float) -> void:
	oval(0,3,r+1,r+1,SHADOW,1.4,SHADOW)
	oval(0,0,r,r,BRASS,2,COCOA)
	oval(0,-1,r-1.5,r-1.5,GOLD,1.6,GILT)
	oval(0,0,r-4,r-4,SEA if hot or active else TEAL,1.6,BRASS)
	draw_arc(Vector2.ZERO,r-6,PI,TAU-0.15,36,JADE,1.6,true)
	sparkle(-r*0.7,-r*0.7,5,IVORY)
