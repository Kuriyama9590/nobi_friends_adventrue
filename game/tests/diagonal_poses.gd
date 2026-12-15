extends SceneTree

## 用游戏骨架和实际身高比例导出斜向动作表。--movie 另存一轮 24 帧/秒的图板和透明序列。
const Yard = preload("res://world/yard.gd")
const Actor = Yard.Actor
const Ink = preload("res://old_boat/ink.gd")
const OUT := "res://builds/斜向动作/"
const DIRECTIONS := [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]
const BOUNDS := [235,524,813,1102,1335,1536]
const PAGE := Vector2i(1440,1600)
const CELL := 300
const SEA := Color("204e55")
const JADE := Color("287d72")
const GOLD := Color("ffc965")
const CORAL := Color("b55338")
const IVORY := Color("fffbef")
var board := SubViewport.new()
var paper := Ink.new()
var font := SystemFont.new()
var names := SystemFont.new()
var cast: Array[Actor] = []
var clip := ""
var frame := 0
var frames := 0
var saved := 0


func _initialize() -> void:
	_export.call_deferred()


func _export() -> void:
	var movie := "--movie" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		push_error("导出动作图请使用 verify_render.ps1 -Test diagonal_poses")
		quit(1)
		return
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 700
	names.font_names = PackedStringArray(["Segoe Print","Trebuchet MS"])
	names.font_weight = 700
	board.disable_3d = true
	board.transparent_bg = true
	board.msaa_2d = Viewport.MSAA_4X
	board.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(board)
	paper.z_index = -100
	paper.draw.connect(_draw_page)
	board.add_child(paper)
	for row in Actor.HEROES.size():
		for col in DIRECTIONS.size():
			var actor: Actor = Yard.Friend.instantiate()
			board.add_child(actor)
			actor.set_hero(Actor.HEROES[row])
			actor.scale = Vector2.ONE * 1.08 * Yard.RATIO[row]
			cast.append(actor)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for key in ["run","walk"]:
		clip = key
		frames = Actor.Gait.RUN_FRAMES if key == "run" else Actor.Gait.WALK_FRAMES
		_layout(false)
		var title := "跑步" if key == "run" else "走路"
		if not await _save(5 if key == "run" else 7, OUT + title + ".png"): return
		if movie:
			for clean in [false,true]:
				_layout(clean)
				var folder := OUT + clip + ("_rgba/" if clean else "/")
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
				for i in frames:
					if not await _save(i, folder + "%03d.png" % i): return
	print("Diagonal poses: ", saved, " images in ", OUT)
	quit()


func _layout(clean: bool) -> void:
	# 透明图等距切为四列五行，每格 300 × 300，脚底固定在 (150, 272)。
	paper.visible = not clean
	board.size = Vector2i(DIRECTIONS.size(),Actor.HEROES.size()) * CELL if clean else PAGE
	for row in Actor.HEROES.size():
		for col in DIRECTIONS.size():
			var actor := cast[row * DIRECTIONS.size() + col]
			actor.position = Vector2(150 + CELL * col,272 + CELL * row) if clean else \
				Vector2(350 + CELL * col,BOUNDS[row+1] - 28)


func _save(index: int, file: String) -> bool:
	frame = index
	paper.queue_redraw()
	for i in cast.size():
		var direction: Vector2 = DIRECTIONS[i % DIRECTIONS.size()]
		cast[i].sample(clip, float(frame)/frames, false, false, false, direction)
		if cast[i].facing != direction:
			push_error("%s 未采用斜向 %s" % [cast[i].hero,direction])
			quit(1)
			return false
	await process_frame
	await RenderingServer.frame_post_draw
	var image := board.get_texture().get_image()
	if not image or image.get_size() != board.size or (not paper.visible and not _cells_ok(image)) \
			or image.save_png(file) != OK:
		push_error("导出失败 " + file)
		quit(1)
		return false
	saved += 1
	return true


func _cells_ok(image: Image) -> bool:
	# 每格都应有角色，且头顶、尾巴和脚底不能碰到裁切边界。
	var inside := Rect2i(1,1,CELL-2,CELL-2)
	for row in Actor.HEROES.size():
		for col in DIRECTIONS.size():
			var tile := image.get_region(Rect2i(col*CELL,row*CELL,CELL,CELL))
			var bounds := tile.get_used_rect()
			if not bounds.has_area() or not inside.encloses(bounds):
				push_error("%s %s 透明动作帧为空或越界" % [Actor.HEROES[row],DIRECTIONS[col]])
				return false
	return true


func _text(text: String, x: float, y: float, size: int, color: Color, latin := false) -> void:
	var face := names if latin else font
	var left := roundf(x - face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x * 0.5)
	paper.draw_string(face,Vector2(left,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)


func _draw_page() -> void:
	paper.draw_rect(Rect2(Vector2.ZERO,PAGE),IVORY)
	paper.draw_rect(Rect2(0,0,PAGE.x,150),SEA)
	# 纸船和水痕沿用河岸图的配色。
	paper.draw_set_transform(Vector2(99,74),-0.1)
	paper.poly([-53,0,0,-17,51,0,24,25,-29,25],GOLD,0)
	paper.poly([-53,0,-13,9,0,-34,12,9,51,0,24,25,-29,25],IVORY,0)
	paper.poly([-13,9,0,-34,12,9,0,16],Color("e59b50"),0)
	paper.poly([0,-34,12,9,0,16],GOLD,0)
	paper.shape(Ink.Art.star(Vector2(36,-28),13,4,0.33),GOLD,0)
	paper.shape(Ink.Art.star(Vector2(-35,-24),7,4,0.33),IVORY,0)
	paper.draw_set_transform(Vector2.ZERO)
	for i in 3:
		var x := 40 + 40 * i
		paper.arc_line([x,113,x+15,121,x+27,119,x+40,113],Color("72c6b6"),4)
	_text("旧船的灯   ·   动作图鉴",291,48,21,GOLD)
	_text("斜向跑步" if clip == "run" else "斜向走路",291,113,53,IVORY)
	_text("每秒 24 帧    ·    每轮 %d 帧" % frames,1176,61,25,IVORY)
	for i in frames:
		var x := 1176 + (i - 0.5 * (frames-1)) * 26
		if frame == i:
			paper.shape(Ink.Art.star(Vector2(x,99),13,4,0.46),GOLD,0)
		else:
			paper.draw_circle(Vector2(x,99),4.2,Color("83b3ac"),true,-1,true)
	var line := Color("d8d7bf")
	paper.draw_rect(Rect2(200,150,600,1386),Color("edf6ed"))
	paper.draw_rect(Rect2(800,150,600,1386),Color("fff0dc"))
	_text("伙伴",117,203,26,SEA)
	for i in DIRECTIONS.size():
		var x := 350 + CELL * i
		var color := JADE if i < 2 else CORAL
		var at := Vector2(x-46,194)
		paper.draw_circle(at,22,color,true,-1,true)
		paper.draw_set_transform(at,DIRECTIONS[i].angle())
		paper.line(Vector2(-12,0),Vector2(11,0),IVORY,4)
		for side in [-1,1]: paper.line(Vector2(2,side*9),Vector2(11,0),IVORY,4)
		paper.draw_set_transform(Vector2.ZERO)
		_text(["左上","右上","左下","右下"][i],x+27,204,29,color)
	for y in BOUNDS:
		paper.draw_line(Vector2(40,y),Vector2(1400,y),line,2,true)
	for x in [500,1100]:
		paper.draw_dashed_line(Vector2(x,242),Vector2(x,1529),line,1.5,8)
	for i in Actor.HEROES.size():
		var y: float = (BOUNDS[i] + BOUNDS[i+1]) * 0.5
		_text(Actor.HEROES[i],117,y+9,30,SEA,true)
		paper.arc_line([76,y+24,102,y+18,129,y+32,158,y+21],Color("e7b462"),3)
	_text("五位伙伴沿用河岸探索中的身高比例",720,1577,22,SEA)
