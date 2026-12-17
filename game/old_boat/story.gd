extends Node2D

## 从镇上登船时由 08 的镜头接回原跳板。单独试玩仍在旧河岸上下船。
signal back_to_town
signal town_map_requested

## 委托只保存做过哪些事。走到哪个地点、什么时候离开，由玩家决定。
const River = preload("res://old_boat/riverside.gd")
const Dialogue = preload("res://old_boat/dialogue.gd")
const Sounds = preload("res://old_boat/sounds.gd")
const Outing = preload("res://old_boat/outing.gd")
const TownClock = preload("res://old_boat/town_clock.gd")
const Map = Dialogue.RiverMap
const PHOTO_PATH := "user://old_boat_river.png"
enum Step { MEET, ORDER, CHANGE, FALL, LETTER, GATHER, TIE, MAGIC, CAST, READ, FIND, RECEIPT, HANG, PHOTO, DONE }
const SPOTS := {
	"kid": River.KID+Vector2(13,151), "gap": River.GAP-Vector2(61,0), "window": River.ROOM+Vector2(708,477),
	"enter": River.Paths.LANDING, "leave": River.BOAT+Vector2(-212,36),
	"door": River.BOAT+Vector2(-55,28), "exit": River.ROOM+Vector2(283,599),
	"basin": River.ROOM+Vector2(411,478), "paper": River.ROOM+Vector2(1137,480),
	"tools": River.ROOM+Vector2(1324,488), "blanket":River.ROOM+Vector2(1257,794),
	"books": River.ROOM+Vector2(371,789),
	"bag": River.KIT+Vector2(0,45), "box": River.BASKET+Vector2(0,47),
	"sign": River.SIGN+Vector2(0,41), "mill": River.MILL+Vector2(230,62),
	"willow": River.WILLOW+Vector2(0,60), "picnic": River.BLANKET,
	"fish": River.PIER+Vector2(0,50),
	"camp":Vector2(-1730,640),"spring":Vector2(-2070,1590),"lookout":Vector2(-1400,2410),
	"bakery":Vector2(3390,680),"chime":Vector2(4680,630),"orchard":Vector2(4680,2120),
	"press":Vector2(3310,1740),"sluice":Vector2(1640,2040),"net":Vector2(1725,2750),
	"drift":Vector2(1690,1790),"rushes":Vector2(1660,2530),"bend":Vector2(2810,2110),
}
const LABELS := {"enter":"登上小船","leave":"回到河岸","door":"掀开门帘进船舱","exit":"回到船板上",
	"basin":"看接水盆","paper":"看冰市的画","tools":"翻看小木箱","blanket":"在毯子边坐会儿","books":"看纸船","kid":"和孩子说话","gap":"查看板缝","window":"看看帆布篷",
	"bag":"翻 Yesbi 的布包","box":"检查木料箱","sign":"看路标","mill":"拨动水车",
	"willow":"读树上的信","picnic":"坐下吃春饼","fish":"在岸边钓鱼"}
var world := River.new()
var outing := Outing.new(world)
var footprints := {}
var destination := ""
var marker := Vector2.INF
var party := world.party
var ui := Dialogue.new()
var step := Step.MEET
var has_jar := false
var has_cord := false
var checked := false
var visits := {}
var town_clock := TownClock.new()
var clock := 0.0
var photo_path := PHOTO_PATH
var _keys := {}
var _river := AudioStreamPlayer.new()
var _fx := AudioStreamPlayer.new()
var _sounds := {}
var _photo: Texture2D
var _saved := false
var _snapping := false
var _face := 0
var _places := 0
var _line_time := 0.0
var _talk_at := Vector2.ZERO
var _fishing := -1.0
var _resting := false
var _mode := ""
var _clean := false
var _cast_sound := false
var _flap := ColorRect.new()
var _shut := ShaderMaterial.new()
var transition := -1.0
var _crossing := ""
var _reading := false


func _ready() -> void:
	add_child(world)
	var sun := ColorRect.new()
	sun.size = River.VIEW
	sun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sun.material = world.lighting
	sun.z_index = 4000
	add_child(sun)
	add_child(ui)
	var curtain := CanvasLayer.new()
	curtain.layer = 3
	add_child(curtain)
	_flap.size = River.VIEW
	_flap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shut.shader = preload("res://old_boat/flap.gdshader")
	_flap.material = _shut
	_flap.hide()
	curtain.add_child(_flap)
	add_child(_river)
	add_child(_fx)
	_fx.max_polyphony = 4
	outing.sound.connect(_sound)
	ui.chart.spots = SPOTS
	ui.chart.closed.connect(_on_folio_closed)
	ui.chart.selected.connect(_mark)
	ui.map_requested.connect(_open_map)
	ui.chose.connect(_choose)
	ui.acted.connect(interact)
	ui.audio_requested.connect(_audio)
	ui.journal_requested.connect(_open_folio.bind("journal"))
	ui.album_requested.connect(_open_folio.bind("collection"))
	ui.folio.closed.connect(_on_folio_closed)
	ui.folio.received.connect(_receive_letter)
	ui.zoom_changed.connect(world.magnify)
	get_window().focus_exited.connect(func(): _keys.clear())
	if FileAccess.file_exists(photo_path):
		var previous := Image.load_from_file(photo_path)
		if previous and not previous.is_empty():
			_photo = ImageTexture.create_from_image(previous)
			_saved = true
	world.kid.sample("take",0.76)
	world.kid.desk.show()
	ui.panel.hide()
	_sync_clock()
	_refresh()
	_navigation()


func _audio() -> void:
	if _river.playing:
		_river.stop()
		_fx.stop()
	else:
		_river.stream = _stream("river")
		_river.volume_db = _water_level()
		_river.play()
	ui.set_sound(_river.playing)


func _water_level() -> float:
	if party.indoor: return -15.0
	if party.aboard: return 0.0
	var foot := party.leader.position
	var bank := River.Paths.Bank
	var shore := maxf(0.0,maxf(bank.bank_x(foot.y)-foot.x,foot.x-bank.east_x(foot.y)))
	var lake := maxf(0.0,((foot-bank.LAKE)/bank.RADII).length()-1.0)*bank.RADII.y
	var wheel := foot.distance_to(River.MILL+Vector2(300,0))
	var distance := minf(shore,minf(lake,wheel))
	return lerpf(-1.0,-34.0,smoothstep(24,760,distance))


func _stream(key: String) -> AudioStreamWAV:
	if not _sounds.has(key):
		_sounds[key] = Sounds.make(key)
	return _sounds[key]


func _sound(key: String) -> void:
	if _river.playing:
		_fx.stream = _stream(key)
		_fx.play()


func _advance(next: Step) -> void:
	step = next
	clock = 0
	_dismiss()


func _say(who: String,line: String,hint := "",options := []) -> void:
	_talk_at = party.leader.position
	_line_time = 5.4 if options.is_empty() else INF
	ui.say(who,line,hint,options)


func _dismiss() -> void:
	_line_time = 0
	_mode = ""
	ui.panel.hide()


func _in_scene(key: String) -> bool:
	if SPOTS[key].x >= River.ROOM.x: return party.indoor
	if party.indoor: return false
	return party.aboard == (key in ["door","leave","gap"])


func _nearby() -> String:
	var best := ""
	var distance := INF
	for key in SPOTS:
		if not _in_scene(key): continue
		if River.POOLS.has(key) and (not world.searching or world.inspected.has(key)): continue
		var d := party.leader.position.distance_to(SPOTS[key])
		var reach := 168.0 if key == "mill" else 131.0 if key == "gap" else 136.0 if party.indoor else 104.0
		if d > reach:
			continue
		if key == "gap" and party.leader.position.x < River.GAP.x-117: continue
		if (key == "kid" and step in [Step.MEET,Step.ORDER,Step.CHANGE,Step.LETTER,Step.READ,Step.RECEIPT,Step.PHOTO]) or (key == "window" and step == Step.HANG) or (key == "gap" and step == Step.FIND):
			d -= 49
		if d < distance:
			best = key
			distance = d
	return best


func _can_pick_up() -> bool:
	return world.chip.modulate.a > 0.45


func _action(key: String) -> String:
	if key == "": return ""
	if key == "leave" and back_to_town.has_connections(): return "下船回磨坊镇"
	if River.PLACES.has(key) or River.POOLS.has(key): return outing.action(key)
	if key == "kid":
		match step:
			Step.ORDER: return "递一张春饼"
			Step.CHANGE: return "帮忙找零"
			Step.LETTER: return "拆开姐姐的回信"
			Step.READ: return "把灯挪到账本旁"
			Step.RECEIPT: return "给孩子看木片"
			Step.PHOTO,Step.DONE: return "一起合影"
	if key == "gap" and step == Step.FIND:
		return "捡起木片" if _can_pick_up() else "把灯靠近板缝"
	if key == "window" and step == Step.HANG: return "挂上罐灯"
	if key == "fish" and _fishing >= 0: return "收线"
	if key == "bag":
		if step == Step.TIE: return "系好提手"
		if step == Step.MAGIC: return "请 Bibi 点灯"
		if has_jar and not checked: return "请 Banban 检查罐口"
		if has_jar: return "整理布包"
	if key == "box" and not has_cord: return "让 Bobo 找绳圈"
	return LABELS[key]


func _task() -> String:
	if party.aboard and not party.indoor:
		if step == Step.FIND: return "提灯往右走  ·  看看船头的板缝"
		if back_to_town.has_connections():
			if step in [Step.GATHER,Step.TIE,Step.MAGIC]: return "左侧船尾下船  ·  在跳板边按 E 做灯"
			return "掀帘进舱  ·  左侧船尾按 E 回磨坊镇"
		if step in [Step.GATHER,Step.TIE,Step.MAGIC,Step.DONE]: return "往左到船尾  ·  按 E 回到河岸"
		return "掀帘进舱  ·  左侧船尾上岸"
	if world.searching and not party.aboard and step in [Step.MEET,Step.DONE]:
		if world.inspected.size() == 3: return "回到芦苇湾  ·  送还三颗玻璃珠"
		return "找回纸船的玻璃珠  %d / 3  ·  Tab 查看浅滩" % world.inspected.size()
	if step == Step.LETTER: return "回信落在了账桌旁  ·  按 B 读信"
	if party.indoor:
		if step in [Step.MEET,Step.ORDER,Step.CHANGE]: return "窗边的春饼摊  ·  去找孩子聊聊"
		if step in [Step.GATHER,Step.TIE,Step.MAGIC,Step.FIND]: return "左边掀帘出舱  ·  "+("到船头找木片" if step == Step.FIND else "去岸上找材料")
	elif step in [Step.ORDER,Step.CHANGE,Step.READ,Step.RECEIPT,Step.HANG,Step.PHOTO]:
		return "上船掀开门帘  ·  回去找孩子"
	match step:
		Step.MEET: return "沿河自由走走，或到岸边按 E 登船"
		Step.FALL: return "一枚木片滚下了桌"
		Step.GATHER:
			if not has_jar: return "跳板北边  ·  翻翻 Yesbi 的布包"
			if not has_cord: return "路标西南  ·  找木料箱里的绳圈"
			return "布包旁  ·  请 Banban 检查罐口"
		Step.TIE,Step.MAGIC: return "回到布包旁  ·  和伙伴一起做灯"
		Step.CAST: return "Bibi 正在聚光"
		Step.READ: return "提灯回到小船  ·  照亮账本"
		Step.FIND: return "提灯找一找  ·  木片滚到船头去了"
		Step.RECEIPT: return "把木片拿给孩子看"
		Step.HANG: return "走到小船左边  ·  把灯挂到窗前"
		Step.PHOTO: return "回到孩子身边  ·  一起合影"
	return "灯还亮着  ·  可以继续去河边逛逛"


func _location(key: String) -> String:
	if party.indoor: return "篷下小窝"
	var p := party.leader.position
	if Map.SHOALS.has(key): return Map.SHOALS[key]
	if River.PLACES.has(key): return Map.LANDMARKS[key]
	if River.Paths.NORTH.has_point(p): return "北桥"
	if River.Paths.SOUTH.has_point(p): return "南桥"
	if party.aboard: return "孩子的小船"
	if key == "enter": return "浅滩渡口"
	if p.x < 0: return "松林湖畔"
	if p.x >= River.Paths.Bank.east_x(p.y): return "东岸"
	if p.y > 2040: return "芦苇河岸"
	return {"willow":"老柳树","picnic":"野餐地","mill":"磨坊","fish":"钓鱼处"}.get(key,"旧河岸")


func _refresh() -> void:
	var key := _nearby()
	if Map.LANDMARKS.has(key): footprints[key] = true
	if not party.aboard and destination != "" and (key == destination or party.leader.position.distance_to(marker) < 40):
		_clear_marker()
	ui.location(_location(key))
	ui.unread(step == Step.LETTER)
	ui.memories.visible = not party.posing
	ui.compass.visible = not party.posing
	ui.prompt("" if party.posing else _task(),_action(key))


func interact() -> void:
	if _snapping or transition >= 0 or ui.chart.visible: return
	if ui.folio.visible:
		ui.folio.key(KEY_E)
		return
	if _clean:
		_clean = false
		ui.show()
		party.focus = true
	if party.posing:
		_choose(2)
		return
	if ui.panel.visible and _mode in ["change","bells"]:
		return
	_use(_nearby())


func _use(key: String) -> void:
	_dismiss()
	if key.is_empty(): return
	visits[key] = true
	if River.PLACES.has(key) or River.POOLS.has(key):
		if key == "chime": _mode = "bells"
		if River.POOLS.has(key): footprints[key] = true
		_say.callv(outing.at_site(key))
		_refresh()
		return
	match key:
		"enter","leave","door","exit":
			if key == "leave" and back_to_town.has_connections():
				_keys.clear()
				_sound("creak")
				back_to_town.emit()
				return
			_crossing = key
			transition = 0
			ui.hide()
			_flap.show()
			_sound("creak")
		"basin": _say("Bibi","看，帆布上的小补丁和盆底的水渍正好对着。","挂灯得离这里远一点。")
		"paper": _say("冰市的画","一面画着冰上的摊子，翻过来是明天的菜单。","第一行春饼旁边，歪歪扭扭地画了一枚木片。")
		"tools": _say("Yesbi","木扣子、彩色碎布，还有一小截蜡笔。这个箱子我也想要！")
		"books": _say("纸船","一条大船旁边还有五条小船。最小的那条，帆上画着一颗星。")
		"blanket":
			_resting = true
			_say("Nobi","坐在这里，能听见水碰到船底的声音。","走动就能起身。")
		"kid": _child()
		"bag": _bag()
		"box":
			if has_cord:
				_say("Bobo","剩下的绳子留给他们补篷子吧。")
			else:
				has_cord = true
				world.strap.show()
				_say("Bobo","这截软绳可以编个提手，我把它放到布包旁边。")
				_materials()
		"gap":
			if step == Step.FIND and _can_pick_up():
				_advance(Step.RECEIPT)
				world.chip.hide()
				_sound("token")
				_say("Nobi","找到了！上面有一片小芽，就是这一枚。")
			elif step == Step.FIND:
				_say("Nobi","再往船头靠近一点，把光照进去。")
			else:
				_say("Nobi","这块木板翘起来了，踩上去咯吱咯吱响。")
				_sound("creak")
		"window":
			if step == Step.HANG:
				_advance(Step.PHOTO)
				world.set_down(River.HOOK)
				world.cover.lit = true
				_sound("glass")
				_say("孩子","从磨坊那边，还能看见它吗？")
			elif step >= Step.PHOTO:
				_say("Bibi","绳结很牢。下回路过，也可以来这里写作业了。")
			else:
				_say("Bibi","帆布上有块星星补丁。窗框这么厚，正好能挂点东西。")
		"sign": _say("木路标","向西过磨坊去松林，过北桥有春饼铺，南桥边是芦苇湾。","按 Tab 标记方向。两座桥都通东岸，想走哪边？")
		"mill":
			world.mill.interact()
			_say("Bobo","转得好快，水花都溅到耳朵上了！" if world.mill.fast else "慢下来啦。听，木轮一圈一圈地响。")
			_sound("creak")
		"willow": _say("树洞邮局","“明天来冰市找我。第一张饼，我给你留着。”","信纸背面画了个歪歪扭扭的棚子。")
		"picnic":
			_resting = true
			if outing.apple_roll:
				_say("Nobi","苹果脆脆的，饼皮软软的……Bobo，你那半张怎么这么小？","Bobo 把厚的那半张悄悄推了过来。")
			else:
				_say("Yesbi","还剩两颗苹果。我们分一分，给船上的小朋友留半颗。","随时可以起身走走。")
		"fish": _fish()
	_refresh()


func _child() -> void:
	match step:
		Step.MEET:
			_advance(Step.ORDER)
			_say("孩子","明天我头一回看摊，你们来当客人好吗？","一张饼一枚木片。按 E 给 Nobi 递饼，也可以稍后再来。")
		Step.ORDER,Step.CHANGE:
			_advance(Step.CHANGE)
			_mode = "change"
			_say("孩子","一张春饼收一枚。你给了三枚，该找几枚？","数字键 1、2、3 选择。走开可以稍后再算。",["一枚","两枚","三枚"])
		Step.LETTER:
			_open_folio("letter")
		Step.READ:
			_advance(Step.FIND)
			_reading = true
			_say("Bibi","找零两枚，只拿走一枚……快看最后一行小字。","还有一枚带芽纹的木片，往船头那边找找。")
		Step.RECEIPT:
			_advance(Step.HANG)
			world.kid.sample("show",0)
			_say("孩子","收下三枚，找回两枚。给你，我写的第一张收条！")
		Step.PHOTO,Step.DONE:
			_mode = "pose"
			party.pose(_places,_face)
			_say("Banban","看这里！三、二、一……春饼！","按 E 拍照，走动或按 Esc 退出合影。",["换位置","换表情","拍下来"])
		_: _say("孩子","我在本子上留着记号。你们可以先去别处逛逛。")


func _bag() -> void:
	if step == Step.TIE:
		_advance(Step.MAGIC)
		world.strap.hide()
		world.lantern.handled = true
		_sound("glass")
		_say("Bobo","提一提试试，结打牢了。","按 E 帮 Bibi 点灯。")
	elif step == Step.MAGIC:
		_advance(Step.CAST)
		world.party.actors[2].hide()
		world.magic.show()
		world.lantern.reparent(world.magic)
		world.lantern.scale = Vector2.ONE*River.Lamp.JAR_SCALE
		world.lantern.z_index = 6
		world.magic.sample(0)
		_say("Bibi","一点点就够了。不会烫手，你摸摸看。")
	elif not has_jar:
		has_jar = true
		world.detach_lamp()
		world.set_down(River.KIT+Vector2(61,-River.LAMP_SIZE*River.Lamp.JAR_BOTTOM))
		world.lantern.handled = false
		world.lantern.lit = false
		_say("Yesbi","蜜饯吃完了，我舍不得扔掉这个罐子。","再按一次 E，请 Banban 检查罐口。")
	elif not checked:
		checked = true
		_say("Banban","罐口没有缺角。里面嘛，我也检查了，一颗蜜饯都没有。")
		_materials()
	else:
		_say("Yesbi","剪下来的短绳也收好啦，明天说不定还用得上。")


func _materials() -> void:
	if step == Step.GATHER and checked and has_jar and has_cord:
		step = Step.TIE
		ui.hint.text = "东西齐了，去布包旁边把绳子系到罐口。"


func _fish() -> void:
	world.motion.ripple(River.PIER+Vector2(99,-11))
	if _fishing < 0:
		_fishing = 0
		_say("Nobi","嘘。刚才河面上冒了个小泡泡。","等浮子一动，按 E 收线。")
	else:
		if _fishing >= 1.9 and _fishing < 4.6:
			_say("Yesbi","一条小银鱼！看完就放你回去。")
			visits["caught"] = true
		else:
			_say("Nobi","咦？只钓到一根水草。再试一次！")
		_fishing = -1


func _choose(index: int) -> void:
	if _snapping or ui.folio.visible or ui.chart.visible or not ui.panel.visible: return
	match _mode:
		"bells":
			_say.callv(outing.strike(index))
			if outing.notes.size() == 3: _mode = ""
		"change":
			if index == 1:
				_advance(Step.FALL)
				_sound("token")
				_say("Nobi","哎——那一枚，等等我！")
			else:
				ui.hint.text = "收下三枚，扣掉一枚饼钱，剩下的给 Nobi。"
		"pose":
			match index:
				0: _places = (_places+1)%3
				1: _face = (_face+1)%3
				2:
					_snap()
					return
			party.pose(_places,_face)


func _snap() -> void:
	_snapping = true
	ui.hide()
	world.frame(2.0)
	world.advance(0)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	ui.show()
	_snapping = false
	if image == null or image.is_empty():
		ui.hint.text = "这次没拍到，再试试。"
		return
	var size := image.get_size()
	var fitted := Vector2i(River.VIEW*minf(size.x/1280.0,size.y/800.0))
	if size != fitted:
		image = image.get_region(Rect2i((size-fitted)/2,fitted))
	_photo = ImageTexture.create_from_image(image)
	_saved = image.save_png(photo_path) == OK
	_sound("glass")
	party.resume()
	_advance(Step.DONE)
	if not _saved:
		_say("相册","照片只保留在本次游玩中。")
	_open_folio("album")


func _journal_log() -> String:
	var lines := PackedStringArray(["我们沿着旧河道散步。"])
	if visits.has("press"): lines.append("拓了一张红红的芽纹。")
	if outing.solved: lines.append("风铃也会唱泉水的曲子。")
	if outing.returned: lines.append("纸船的三扇小窗又亮了。")
	elif world.searching: lines.append("找回了 %d 颗玻璃珠。" % world.inspected.size())
	if step >= Step.ORDER: lines.append("船上的孩子请我们当客人。")
	if step >= Step.CHANGE: lines.append("一张春饼，一枚木片。")
	if step >= Step.FALL: lines.append("该找两枚。咦，木片滚走了！")
	if step >= Step.LETTER: lines.append("书那头的姐姐回信了。")
	if step >= Step.GATHER: lines.append("姐姐教我们用蜜饯罐做灯。")
	if step <= Step.GATHER:
		if has_jar: lines.append("布包里有个空蜜饯罐。")
		if checked: lines.append("罐口摸过了，没有缺角。")
		if has_cord: lines.append("木料箱里找到了软绳。")
	if step >= Step.TIE: lines.append("罐口完好，绳圈也有了。")
	if step >= Step.MAGIC: lines.append("提手系好了，结打得很牢。")
	if step >= Step.READ: lines.append("罐子里亮起了小小的光。")
	if step >= Step.FIND: lines.append("灯下，账本的小字看清了。")
	if step >= Step.RECEIPT: lines.append("带芽纹的木片藏在板缝里！")
	if step >= Step.HANG: lines.append("孩子写下了第一张收条。")
	if step >= Step.PHOTO: lines.append("窗前挂上了一盏灯。")
	if step >= Step.DONE: lines.append("我们六个一起拍了张照片。")
	return "\n".join(lines.slice(maxi(0,lines.size()-4)))


func _open_map() -> void:
	if ui.folio.visible or ui.chart.visible or _snapping or transition >= 0 or party.posing: return
	_keys.clear()
	if town_map_requested.has_connections():
		town_map_requested.emit()
		return
	ui.show()
	ui.chart.open(party.leader.position,party.aboard,footprints,world.searching,destination,marker)


func _clear_marker() -> void:
	destination = ""
	marker = Vector2.INF
	ui.bearing.hide()


func _mark(id: String,at: Vector2) -> void:
	if party.aboard: return
	_clean = false
	ui.show()
	party.focus = true
	if id == "" or (id == destination and marker.distance_to(at) < 40):
		_clear_marker()
		return
	destination = id
	marker = at
	_refresh()
	_navigation()


func _navigation() -> void:
	ui.update_minimap(world,SPOTS,footprints,destination,marker)
	if party.aboard or destination == "" or transition >= 0:
		ui.bearing.hide()
		return
	var title: String = Map.LANDMARKS.get(destination,Map.SHOALS.get(destination,LABELS.get(destination,"标记")))
	var stride: float = River.Party.Actor.Gait.length_per_cycle("Nobi",false)*River.Party.SIZE*0.5
	var steps := ceili(party.leader.position.distance_to(marker)/stride)
	ui.bearing.point(world.to_global(party.leader.position),world.to_global(marker),title,steps,world.time)


func _open_folio(kind: String) -> void:
	if ui.chart.visible or ui.folio.visible or _snapping or transition >= 0 or party.posing: return
	if kind == "journal" and step == Step.LETTER: kind = "letter"
	_keys.clear()
	ui.show()
	ui.folio.open(kind,_photo,_task(),_journal_log(),step >= Step.LETTER,step == Step.LETTER)


func _on_folio_closed() -> void:
	ui.visible = not _clean
	_refresh()


func _receive_letter() -> void:
	if step != Step.LETTER: return
	world.letter.hide()
	_advance(Step.GATHER)
	var hint := "下船回到磨坊镇，在跳板边按 E 翻布包、找木料箱。" if back_to_town.has_connections() else "布包在跳板北边，木料箱在路标西南边。"
	_say("Bibi","原来光也能提着走！",hint)
	_materials()
	_refresh()


func _cancel() -> void:
	if not ui.panel.visible and not party.posing: _clear_marker()
	party.resume()
	_dismiss()
	_refresh()


func _input(event: InputEvent) -> void:
	if ui.chart.visible:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
			if event.pressed and not event.echo: ui.chart.key(event.keycode)
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			ui.chart.close()
		return
	# 书页会拦截鼠标事件，须在界面接管前处理右键。翻页键不能流入移动或互动。
	if ui.folio.visible:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
			if event.pressed and not event.echo: ui.folio.key(event.keycode)
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			ui.folio.close()
		return
	if event is InputEventKey and not event.echo:
		if event.keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			if event.pressed: _open_map()
			return
		if event.pressed: _keys[event.keycode] = true
		else: _keys.erase(event.keycode)


func _unhandled_input(event: InputEvent) -> void:
	if _snapping or transition >= 0 or ui.folio.visible or ui.chart.visible: return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				_clean = false
				ui.show()
				party.focus = true
				_cancel()
			KEY_M: _audio()
			KEY_B: _open_folio("journal")
			KEY_C: _open_folio("collection")
			KEY_E,KEY_ENTER,KEY_SPACE: interact()
			KEY_1,KEY_2,KEY_3: _choose(event.keycode-KEY_1)
			KEY_EQUAL,KEY_PLUS,KEY_KP_ADD: world.magnify(1.22)
			KEY_MINUS,KEY_KP_SUBTRACT: world.magnify(0.82)
			KEY_F2:
				if not party.posing:
					_clean = not _clean
					ui.visible = not _clean
					party.focus = not _clean
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: world.magnify(1.15)
			MOUSE_BUTTON_WHEEL_DOWN: world.magnify(1/1.15)
			MOUSE_BUTTON_RIGHT: _cancel()
			MOUSE_BUTTON_LEFT:
				if not party.posing: _target(world.to_local(event.position))


func _target(point: Vector2) -> void:
	var hotspots := {"enter":River.RIVER_SKIFF,"leave":River.BOAT+Vector2(-300,41),
		"door":River.BOAT+Vector2(-55,-90),"exit":River.ROOM+Vector2(162,506),
		"basin":River.ROOM+Vector2(395,383),"paper":River.ROOM+Vector2(1130,241),
		"tools":River.ROOM+Vector2(1360,382),"books":River.ROOM+Vector2(349,916),
		"blanket":River.ROOM+Vector2(1320,901),"kid":River.KID-Vector2(0,87),"window":River.HOOK,"gap":River.GAP,"box":River.BASKET-Vector2(0,36),
		"bag":River.KIT-Vector2(0,18),"sign":River.SIGN-Vector2(0,65),"willow":River.WILLOW-Vector2(0,102),
		"mill":River.MILL+Vector2(234,-132),"picnic":River.BLANKET,"fish":River.PIER-Vector2(0,35)}
	for id in River.PLACES:
		var site: Array = River.PLACES[id]
		hotspots[id] = site[0]+site[2]
	if world.searching:
		for id in River.POOLS:
			if not world.inspected.has(id): hotspots[id] = River.POOLS[id]
	if step == Step.LETTER and point.distance_to(world.letter.position) < 65:
		if _nearby() == "kid": _open_folio("letter")
		return
	for key in hotspots:
		if not _in_scene(key): continue
		var hit: bool
		if key in ["enter","leave"]:
			var local := world.cover.transform.affine_inverse()*point
			hit = River.Skiff.BOARDING.has_point(local) or (key == "enter" and Rect2(-295,-235,595,388).has_point(local))
			if key == "leave" and point.distance_to(SPOTS.leave) < 49: hit = true
		else:
			var radius: float = {"mill":174,"willow":108,"gap":45,"window":82,"kid":124,"bag":67,
				"door":70,"exit":145,"blanket":136,"paper":98,"books":132,"tools":95}.get(key,61)
			if River.PLACES.has(key): radius = River.PLACES[key][3]
			hit = point.distance_to(hotspots[key]) < radius
		if hit:
			if party.leader.position.distance_to(SPOTS[key]) < 107 or _nearby() == key:
				_use(key)
			elif not party.aboard:
				_mark(key,SPOTS[key])
			return
	if not party.aboard:
		if world.paths.allows(point): _mark("pin",point)
		else: world.motion.ripple(point,1.26)


func _motion() -> Vector2:
	var x := int(_keys.has(KEY_RIGHT) or _keys.has(KEY_D))-int(_keys.has(KEY_LEFT) or _keys.has(KEY_A))
	var y := int(_keys.has(KEY_DOWN) or _keys.has(KEY_S))-int(_keys.has(KEY_UP) or _keys.has(KEY_W))
	return Vector2(x,y)


func _sync_clock() -> void:
	var minute := town_clock.minute
	ui.set_clock(minute)
	world.night = town_clock.darkness
	world.inside_art.night = minute < TownClock.SUNRISE or minute >= TownClock.SUNSET


func _process(delta: float) -> void:
	if ui.folio.visible or ui.chart.visible: return
	# 镇上的一天按完整帧长流逝，限步只用于行走与表演。停下来阅读时对白和动作仍能演完。
	if transition < 0 and not (ui.panel.visible or party.posing or _snapping):
		town_clock.advance(delta)
	_sync_clock()
	delta = minf(0.08,delta)
	if _river.playing:
		_river.volume_db = lerpf(_river.volume_db,_water_level(),1.0-exp(-delta*4.0))
	clock += delta
	outing.advance(delta)
	var direction := _motion()
	if transition >= 0:
		_cross_door(delta)
		return
	if not _snapping:
		if direction != Vector2.ZERO:
			if party.posing: _cancel()
		party.advance(direction,delta,_keys.has(KEY_SHIFT))
		if party.walking:
			_reading = false
			_resting = false
			_fishing = -1
		if _line_time > 0:
			_line_time -= delta
			if _line_time <= 0 or party.leader.position.distance_to(_talk_at) > 66:
				_dismiss()
		_refresh()
		if _resting:
			party.leader.sample("nap" if party.indoor else "eat",fposmod(world.time*0.48,1),false,false,false)
		if _fishing >= 0:
			var prev := _fishing
			_fishing += delta
			if prev < 1.9 and _fishing >= 1.9:
				_say("Yesbi","动了，动了！","快按 E 收线。")
				_sound("glass")
			if _fishing > 4.6: _fish()
	_events(delta)
	world.fishing = _fishing
	world.advance(delta)
	_navigation()


# 帘子合拢的瞬间才切换比例。进出只挪脚底与镜头，手中道具和委托状态原样保留。
func _cross_door(delta: float) -> void:
	var before := transition
	transition += delta
	if before < 0.38 and transition >= 0.38:
		if _crossing in ["enter","leave"]:
			world.board(_crossing == "enter")
		else:
			world.through_door()
	var closed := smoothstep(0,0.35,transition)*(1.0-smoothstep(0.41,0.94,transition))
	_shut.set_shader_parameter("closure",closed)
	world.threshold = closed
	_events(delta)
	world.advance(delta)
	if transition >= 0.94:
		transition = -1.0
		_flap.hide()
		ui.visible = not _clean
		_refresh()
		_navigation()


func _events(delta: float) -> void:
	var t := clock
	if step in [Step.MEET,Step.ORDER,Step.CHANGE]:
		world.kid.sample("take",0.6+0.3*sin(t*2))
		world.kid.desk.show()
	elif step == Step.FALL:
		var progress := minf(t/1.1,1)
		world.chip.position = (River.KID+Vector2(79,-35)).lerp(River.ROOM+Vector2(114,585),progress)-Vector2(0,absf(sin(progress*TAU))*57*(1-progress))
		world.chip.rotation = progress*8
		if progress >= 1:
			_advance(Step.LETTER)
			world.tray.hide()
			world.chip.position = River.GAP
			world.chip.rotation = -0.18
			world.chip.scale = Vector2.ONE*0.55
			world.chip.modulate.a = 0
			world.letter.show()
			var shade := "天黑了" if world.inside_art.night else "篷下好暗"
			_say("Bibi",shade+"，账本最后一行看不清。我问问书那头的姐姐。","回信就在孩子桌边。")
			_refresh()
	elif step <= Step.RECEIPT:
		world.kid.sample("write",0.5-0.5*cos(t*2.2))
	elif step == Step.HANG:
		world.kid.sample("show",minf(1,t))
	else:
		world.kid.sample("show",1)
	if step >= Step.HANG: world.kid.desk.show()
	if step == Step.CAST:
		world.magic.sample(minf(t/2,1.0))
		if t >= 1 and not _cast_sound:
			_cast_sound = true
			_sound("glass")
		if t >= 2:
			world.detach_lamp()
			_advance(Step.READ)
	if step in [Step.READ,Step.FIND,Step.RECEIPT,Step.HANG]:
		if _reading:
			world.set_down(River.KID+Vector2(-98,-31))
		elif _resting:
			world.set_down(party.leader.position+Vector2(-90,-21)*party.leader.scale)
		else:
			world.carry_lamp(delta)
		if step == Step.FIND:
			world.chip.modulate.a = 1-smoothstep(113,162,world.lantern.position.distance_to(River.GAP)) if party.aboard else 0.0
