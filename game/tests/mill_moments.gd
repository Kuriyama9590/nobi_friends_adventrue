extends SceneTree

## 近景用镇上同一套文字与按钮。无窗口只走逻辑，渲染帧由隔离桌面脚本导出。
const Moments = preload("res://mill_town/moments.gd")
const Town = preload("res://mill_town/town.gd")
const Sounds = preload("res://old_boat/sounds.gd")
const OUT := "res://builds/磨坊镇/户外近景/"
var town := Town.new()
var m: Moments
var flags := {}
var heard := PackedStringArray()
var checks := 0
var failed := 0
var ended := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool,why: String) -> void:
	checks += 1
	if ok: return
	failed += 1
	push_error(why)


func _begin(id: String) -> void:
	ended = false
	town.clock.set_time(0,flags.get("minute",660))
	town.party._arrive(town.plan.stop(id),[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
	town.party._park()
	for i in 5: town.party.actors[i].position=town.party._parking[i]
	town._update_field(0)
	town.open_place(id)
	town._pan(2.)
	m=town.active
	_check(town.field.visible and town.sun.visible and not m.visible,"户外原景 "+id)
	m.finished.connect(func(): ended = true)
	m.sound.connect(func(key: String):
		_check(key in Sounds.KEYS,"声音键 "+key)
		heard.append(key))
	_check(m.scene.id == id and m.scene.choices.size() in [1,2,3,4],"打开近景 "+id)
	var actors := m.scene.cast
	if actors.size()>1:
		var first: int = actors.keys()[0]
		var k := actors[first].scale/Moments.Stage.Yard.RATIO[first]
		for i in actors:
			_check(actors[i].scale.is_equal_approx(k*Moments.Stage.Yard.RATIO[i]),id+" 同框角色比例 "+actors[i].hero)


func _pick(index := 0) -> void:
	m.choose(index)
	if not ended: m._process(0.0)


func _close() -> void:
	_pick(m.scene.choices.size()-1)
	_check(ended,m.scene.id+" 最后一项返回")
	town._pan(2.)
	_check(not town.active and not town.meter.visible and town.party.modulate.a==1.,"退镜清理")


func _shot(label: String) -> void:
	town._local_frame()
	if DisplayServer.get_name() == "headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image and image.save_png(OUT+label+".png") == OK,"保存 "+label)


func _picnic() -> void:
	_begin("19")
	var a := m.scene.cast
	_check(a.size() == 5,"五人同框")
	for i in 5:
		_check(a[i].hero == Moments.Stage.Actor.HEROES[i] and a[i].scale.is_equal_approx(
			a[0].scale*Moments.Stage.Yard.RATIO[i]),"野餐比例 "+a[i].hero)
	_check(a[0].scale == a[1].scale and a[1].scale == a[2].scale,"三兔同尺寸")
	_seats()
	m._process(1.2)
	await _shot("01-铺好餐布")
	_pick()
	m._process(1.07)
	await _shot("02-掰开春饼")
	m._process(1.0)
	await _shot("03-分给伙伴")
	m._process(1.56)
	_check(m.scene.mode == "served","Bobo 留小半块")
	await _shot("04-抬眼")
	_pick()
	m._process(0.63)
	_seats()
	await _shot("05-吃饼")
	m._process(2.5)
	_check(m.scene.mode == "after","吃完可以起身或继续")
	_pick()
	_pick()
	_pick()
	_check(m.scene.mode == "served","跳过掰饼动作")
	_close()


func _seats() -> void:
	for i in 5:
		var actor := m.scene.cast[i]
		var center := actor.position+Vector2(0,-95)*actor.scale
		var to_dish := Moments.Meals.DISH-center
		_check(to_dish.length() < 310,"围坐在盘边 "+actor.hero)
		_check(actor.facing.dot(to_dish)>0,"面向同一盘 "+actor.hero)
	for i in [2,3,4]:
		_check(m.scene.cast[i].facing.y < 0,"前排不突然转身 "+str(i))


func _fruit() -> void:
	_begin("F1")
	_pick()
	m._process(1.81)
	_check(m.scene.mode == "miss" and not flags.get("apple"),"错过苹果")
	_pick()
	_pick()
	m._process(0.88)
	_pick()
	m._process(1.02)
	_check(flags.get("apple",false),"伸手接住红苹果")
	await _shot("06-接苹果")
	_close()
	_begin("11")
	_pick()
	m._process(1.1)
	_pick()
	m._process(0.46)
	await _shot("07-翻饼")
	_pick()
	m._process(0.41)
	await _shot("08-卷入苹果")
	m._process(1.6)
	_check(flags.get("roll",false),"苹果卷进饼里")
	await _shot("09-出锅")
	_close()


func _fish() -> void:
	_begin("21")
	m._process(1.89)
	_pick()
	_check(m.scene.mode == "weed","太早是水草")
	_pick()
	m._process(4.6)
	_check(m.scene.mode == "weed","错过咬钩可重来")
	_pick()
	m._process(1.9)
	_check(m.scene.mode == "bite","浮子恰在 1.9 秒沉下")
	await _shot("10-浮子一沉")
	m._process(2.69)
	_pick()
	_check(m.scene.mode=="reel" and m.scene.progress==0,"4.59 秒还可以提竿，须先收满进度")
	m._process(12.1)
	_check(m.scene.mode=="weed","一直按住提竿会超时")
	for fps in [15,30,60,120]:
		_pick()
		_check(m.scene.mode=="cast" and not m.scene.holding and m.scene.progress==0,"重试清零")
		m._process(1.9)
		_pick()
		for i in 10*fps:
			var water:=m.scene as Moments.Water
			if water.mode!="reel": break
			water.holding=water.force<water.target
			m._process(1./fps)
			if fps==30 and i==79: await _shot("10-收线进度")
		_check(m.scene.mode=="fish" and m.scene.progress==1,"跟随绿区可收线 %d fps"%fps)
	m._process(.82)
	await _shot("11-放小银鱼")
	_close()


func _boat() -> void:
	_begin("boat")
	_pick()
	_check(flags.searching,"读到窗户的线索")
	m._process(1.0)
	await _shot("12-纸船上的字")
	_close()
	for key in ["blue","red","yellow"]:
		_begin(key)
		_pick()
		m._process(1.1)
		_check(flags[key],"找到 "+key)
		await _shot("13-浅滩-"+key)
		_close()
		town.open_place(key)
		_check(not town.active and key not in town.plan.available(flags),"不能重复收集")
	_begin("boat")
	_check(m.scene.mode == "ready","提示还珠")
	_pick()
	m._process(2.55)
	_check(flags.returned and not flags.searching and m.scene.mode == "lit","纸船的窗亮了")
	await _shot("14-亮起三扇窗")
	_close()
	_begin("boat")
	_check(m.scene.mode == "lit","再访保留亮窗")
	_close()


func _listen() -> void:
	heard.clear()
	_begin("20")
	m._process(0.85)
	await _shot("15-听泉")
	m._process(2.5)
	_check(heard == PackedStringArray(["bell1","bell2","bell0"]),"泉眼黄蓝红")
	_close()
	_begin("13")
	for i in 3: _pick(i)
	_check(m.scene.mode == "retry" and not flags.get("chimed"),"错序重试")
	_pick()
	for i in [1,2,0]: _pick(i)
	_check(m.scene.mode == "solved" and flags.chimed,"黄蓝红解谜")
	m._process(0.17)
	await _shot("16-风铃")
	_close()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	town.flags=flags
	root.add_child(town)
	town.set_process(false)
	await _picnic()
	await _fruit()
	await _fish()
	await _boat()
	await _listen()
	flags.scarf = true
	flags.minute = 1220
	_begin("19")
	m._process(0.82)
	_pick()
	m._process(3.6)
	_check(m.scene.scarves.size()==5 and town.sun.visible and town.clock.darkness>.1 and town.sun.light.get_shader_parameter("dark")>.1,"夜色与穿搭带入近景")
	_seats()
	await _shot("17-苹果饼与风巾")
	_close()
	flags.minute = 660
	for variant in [[false,true,"18-围坐原味与风巾"],[true,false,"19-围坐苹果饼"],[true,true,"20-围坐苹果饼与风巾"]]:
		flags.roll = variant[0]
		flags.apple = variant[0]
		flags.scarf = variant[1]
		_begin("19")
		m._process(1.0)
		_pick()
		m._process(3.6)
		_seats()
		await _shot(variant[2])
		_close()
	town.free()
	print("Mill moments: ",checks," checks, ",failed," failed")
	quit(1 if failed else 0)
