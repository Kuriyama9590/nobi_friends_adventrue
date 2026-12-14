extends SceneTree

## 用训练场的同一份采样数据导出总览。加 --movie 导出 24 帧/秒的无界面序列。
const Show = preload("res://actor/showcase.gd")
const Actor = preload("res://actor/actor.gd")
const UI = preload("res://lab/ui.gd")
const OUT := "res://builds/"
const FRAMES := OUT + "互动装备帧/"
const PAIRS := [["snuggle",0,1,39],["five",2,3,21],["give",4,0,39]]
const TINT := ["fff3df","ecf3f9","ffefea","eef3e3","ffefd5"]
var board := SubViewport.new()
var font := SystemFont.new()
var number := 0
var errors := 0


func _initialize() -> void:
	_export.call_deferred()


func _export() -> void:
	var movie := "--movie" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FRAMES if movie else OUT))
	board.size = Vector2i(1280,720) if movie else Vector2i(1620,860)
	board.msaa_2d = Viewport.MSAA_4X
	board.disable_3d = true
	board.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(board)
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 700
	if movie:
		await _movie()
		print("Frames: ", number)
	else:
		await _gallery()
	quit(1 if errors else 0)


func _label(content: String, center: Vector2, pixels: int, ink := UI.INK) -> Label:
	var label := Label.new()
	label.position = center - Vector2(410,36)
	label.size = Vector2(820,72)
	label.text = content
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",pixels)
	label.add_theme_color_override("font_color",ink)
	board.add_child(label)
	return label


func _block(rect: Rect2, tint: Color, radius := 22) -> Panel:
	var box := Panel.new()
	box.position = rect.position
	box.size = rect.size
	box.add_theme_stylebox_override("panel",UI.style(tint,radius))
	board.add_child(box)
	return box


func _actor(x: float, y: float, zoom: float):
	var stage := Show.new()
	board.add_child(stage)
	stage.position = Vector2(x,y)
	stage.scale = Vector2.ONE * zoom
	return stage


func _save(filename: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	if board.get_texture().get_image().save_png(filename) != OK:
		errors += 1
		push_error("无法写入 " + filename)


func _gallery() -> void:
	_block(Rect2(0,0,1620,860),Color("fffdf7"),0)
	for i in PAIRS.size():
		var shot: Array = PAIRS[i]
		var x := 282 + i * 528
		_block(Rect2(x-257,20,514,399),Color(["ffefed","e8f4ee","fff3db"][i]))
		var stage = _actor(x,331,1.23 if i != 2 else 1.28)
		stage.sample(shot[0],float(shot[3])/Show.CLIPS[shot[0]].frames,shot[1],shot[2])
		_label(Show.CLIPS[shot[0]].title,Vector2(x,378),27)
	for i in Actor.HEROES.size():
		var x := 176 + i * 317
		_block(Rect2(x-151,436,302,402),Color(TINT[i]))
		var stage = _actor(x - [16,0,40,0,0][i],714,[1.06,1.14,0.98,1.14,1.14][i])
		stage.sample("gesture",0.54 if i == 2 else 0.46,i,(i+1)%5)
		_label(Actor.HEROES[i],Vector2(x,765),27)
		_label(Show.GEAR[i],Vector2(x,803),22,UI.MUTED)
	await _save(OUT+"互动与新手装备.png")


func _movie() -> void:
	var paper := _block(Rect2(0,0,1280,720),Color("faf7ed"),0)
	var head := _label("",Vector2(640,62),35)
	var stage = _actor(640,600,2.06)
	var tag := _label("",Vector2(640,665),27,UI.TEAL)
	for i in PAIRS.size():
		var shot: Array = PAIRS[i]
		paper.add_theme_stylebox_override("panel",UI.style(Color(["ffefed","e8f4ee","fff3db"][i]),0))
		head.text = "%s  ×  %s" % [Actor.HEROES[shot[1]],Actor.HEROES[shot[2]]]
		tag.text = Show.CLIPS[shot[0]].title
		await _sequence(stage,shot[0],shot[1],shot[2])
	for i in Actor.HEROES.size():
		paper.add_theme_stylebox_override("panel",UI.style(Color(TINT[i]),0))
		head.text = "%s   ·   %s" % [Actor.HEROES[i],Show.GEAR[i]]
		stage.position.x = 640 - [32,0,57,0,0][i]
		stage.scale = Vector2.ONE * (1.94 if i == 1 else 2.12)
		var actions := ["equip","hold","gesture","pack"]
		if i == 1:
			actions.insert(3,"bump")
		for key in actions:
			tag.text = Show.clips(i)[key].title
			await _sequence(stage,key,i,(i+1)%5)


func _sequence(stage, key: String, who: int, other: int) -> void:
	var frames: int = Show.CLIPS[key].frames
	for n in frames:
		stage.sample(key,float(n)/frames,who,other)
		await _save(FRAMES + "%04d.png" % number)
		number += 1
