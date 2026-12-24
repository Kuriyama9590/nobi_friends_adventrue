extends SceneTree
## 独立回归 · snow_print_cache（GLM 独立单）· tale_album.gd fill 的双册相纸缓存
## 入口：正式 game/snow_street/life.tscn（life.gd keepsake 真实 update/fill 路径）。
## 剧情折页按 tale_presents.gd 283-294 行的同一条真实路径搭建：
##   christmas_gifts.add_prop(art,book,"album") + keepsake.bind_leaves(book,stage)，再用 keepsake.fill(book,…,mounted) 驱动。
## 覆盖：两册先一起缺图手绘 → 图一/图二（隔离自建两张不同微图、不同数字 id）→
##   常驻先更新后剧情册、剧情册先更新后常驻（两种次序各走一遍）→ 同张合影两册逐点一致 →
##   剧情折页关上再看 → 临时图删除切回手绘 → 侧页随 mounted 独立伸缩不卡住 → 存读档不串档。
## 基线：工作区 tale_album.gd 已含「缓存可共用，纸面各自装订」修复——fill 改为按各册纸面
##   当前材质纹理判断重印，不再用共享的 remembered 判据。
## 敏感性证据：配套探针把 keepsake.fill 在内存内换回 HEAD 旧判据 photo_id()!=remembered
##   （游戏文件零改动，日志 snow_print_cache_probe.log），本回归同一套像素断言在三处被抓住：
##   常驻先更新后剧情册落后、剧情册先更新后常驻落后、临时图消失后剧情册仍印已删合照。
## 判据：标注〔回归点〕的检查项在任何实现下都必须通过；两册必须同时正确，不因更新次序打折。
## 隔离：APPDATA 重定向到 game/builds/verify/snow_print_cache/appdata，仅 --headless --audio-driver Dummy；
##   照片与存档全部本单自建并自清理，只按文件名记录预存文件，不读取、不删除任何非本次临时照片；
##   不加载全玩家资料或其他存档，真档名 winter_life_1.cfg 从不落盘。
## 运行（仓库根 PowerShell）：
##   $work="$PWD\game\builds\verify\snow_print_cache"
##   New-Item -ItemType Directory -Force "$work\appdata" | Out-Null
##   $env:APPDATA="$work\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_print_cache.log" --script res://tests/snow_print_cache.gd

const Gifts=preload("res://snow_street/christmas_gifts.gd")
const SKETCH_BG:=Color("f8e2ac")
const RED:=Color(.86,.12,.1)
const BLUE:=Color(.1,.16,.82)
const GREEN:=Color(.1,.7,.2)
const AMBER:=Color(.95,.62,.08)

var app
var s
var k
var checks:=0
var bad:=0
var id_a:=""
var id_b:=""
var slot_a:=""
var slot_none:=""
var pre_files:={}
var made_files:Array[String]=[]
var made_slots:Array[String]=[]
var story_root:Node3D
var story_book:Node3D
var ui
var untested:Array[String]=[
	"真实渲染外观：柜面/纸面/折页材质与遮挡（headless 无画面，隔离渲染另行安排）",
	"eve_stage.capture 与 life.take_photo 真实冲洗链路（headless 提前返回，本单按落档方式等价绑定 done.tale_print）",
	"剧情实际演出中 mp_album_stage 的逐帧摆位（本单只搭同一节点结构并直接驱动 keepsake.fill）",
	"portrait 同 id 改写文件内容的缓存语义（正常玩法不改写同 id 照片）",
	"音效 cue（Dummy 驱动只验证不报错）",
]

func _initialize():
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2);return
	var base:=ProjectSettings.globalize_path("res://builds/verify/snow_print_cache").replace("\\","/").to_lower()
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	if not user.begins_with(base+"/"):
		printerr("ABORT: user:// 未落在 snow_print_cache 隔离目录，拒绝运行：",OS.get_user_data_dir())
		quit(2);return
	create_timer(240.).timeout.connect(_on_timeout)
	print("隔离 user:// = ",user)
	run.call_deferred()

func _on_timeout():
	printerr("ABORT: 测试超时")
	quit(2)

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",label)
	return ok

func section(title:String)->void:
	print("── ",title)

func frames(n:int)->void:
	for i in n:await process_frame

## 安全取像素：纹理缺失或越界时返回黑色，让断言失败而不是脚本崩溃。
func px(tex:Texture2D,x:int,y:int)->Color:
	if tex==null:return Color.BLACK
	var img:=tex.get_image()
	if img==null or x>=img.get_width() or y>=img.get_height():return Color.BLACK
	return img.get_pixel(x,y)

func close(a:Color,b:Color)->bool:
	return absf(a.r-b.r)<.02 and absf(a.g-b.g)<.02 and absf(a.b-b.b)<.02

func shown_tex(album:Node3D)->Texture2D:
	var n:=album.get_node_or_null("PrintSurface/Print") as MeshInstance3D
	if n==null or not n.visible or not (n.material_override is StandardMaterial3D):return null
	return (n.material_override as StandardMaterial3D).albedo_texture

func is_sketch(album:Node3D,tag:String)->bool:
	var t:=shown_tex(album)
	return check(t!=null and t.get_size()==Vector2(768,432) and close(px(t,8,8),SKETCH_BG) and close(px(t,700,400),SKETCH_BG),
		"[%s] 纸面为缺图手绘兜底（768×432，f8e2ac）"%tag)

func is_photo(album:Node3D,tag:String,left:Color,right:Color)->bool:
	var t:=shown_tex(album)
	return check(t!=null and t.get_size()==Vector2(768,432) and close(px(t,176,216),left) and close(px(t,592,216),right),
		"[%s] 纸面为指定合照（左 %s / 右 %s）"%[tag,left.to_html(false),right.to_html(false)])

## 两册必须同时正确：同一合影时逐点一致。
func same_print(tag:String)->void:
	var ta:=shown_tex(k.book)
	var tb:=shown_tex(story_book)
	var ok:=ta!=null and tb!=null and ta.get_size()==tb.get_size()
	if ok:
		var ia:=ta.get_image()
		var ib:=tb.get_image()
		for p:Vector2i in [Vector2i(8,8),Vector2i(176,216),Vector2i(384,216),Vector2i(592,216),Vector2i(700,400)]:
			ok=close(ia.get_pixel(p.x,p.y),ib.get_pixel(p.x,p.y)) and ok
	check(ok,"[%s] 两册纸面逐点一致（同张合影）"%tag)

func wings(album:Node3D,tag:String,pat:Array)->bool:
	var arr:Array=album.get_meta("sides")
	var ok:=check(arr.size()==4,"[%s] 侧页共四张"%tag)
	for i in 4:
		ok=check(arr[i] is MeshInstance3D and (arr[i] as MeshInstance3D).visible==pat[i],
			"[%s] 侧页第 %d 张可见=%s"%[tag,i+1,str(pat[i])]) and ok
	return ok

## 只按文件名盘点预存照片，不读取内容。
func scan_album()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://winter_album"))
	var d:=DirAccess.open(ProjectSettings.globalize_path("user://winter_album"))
	if d==null:return
	for f in d.get_files():
		if f.ends_with(".png"):pre_files[f]=true

## 在隔离相册目录写一张 32×32 微图：左半 left、右半 right。
func make_photo(id:String,left:Color,right:Color)->bool:
	var img:=Image.create(32,32,false,Image.FORMAT_RGB8)
	for x in 32:
		for y in 32:
			img.set_pixel(x,y,left if x<16 else right)
	var ok:=img.save_png("user://winter_album/%s.png"%id)==OK
	if ok:made_files.append(id)
	return ok

func fresh_id(n:int)->String:
	var id:=int(Time.get_unix_time_from_system()*1000.)+n
	while FileAccess.file_exists("user://winter_album/%d.png"%id) or pre_files.has("%d.png"%id):
		id+=1
	return str(id)

func drop_photo(id:String)->void:
	var p:=ProjectSettings.globalize_path("user://winter_album/%s.png"%id)
	if FileAccess.file_exists(p):DirAccess.remove_absolute(p)

func teleport(p:Vector2,zone:=1)->void:
	s.clear(s.selected)
	var a:Dictionary=s.actor()
	a.zone=zone
	a.p=p

func beat()->void:
	app._process(.08)

## 剧情折页关闭/翻开走 keepsake.fill 的真实参数形态（tale_presents._album 同款调用）。
func fill_story(inserted:bool,count:=4)->void:
	story_book.scale=Vector3.ONE
	k.fill(story_book,inserted,count)

## 剧情册关上再翻开：等价折页收起后再看，强制纸面重印（缓存回归的对照路径）。
func reopen_story()->void:
	fill_story(false,4)
	fill_story(true,4)

func build_story()->void:
	story_root=Node3D.new()
	story_root.name="mp_album_stage"
	root.add_child(story_root)
	story_book=Node3D.new()
	story_book.name="Book"
	story_root.add_child(story_book)
	Gifts.add_prop(app.art,story_book,"album")
	k.bind_leaves(story_book,story_root)

func boot()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	slot_a="user://snow_print_cache_%d_%d_a.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	slot_none="user://snow_print_cache_%d_%d_n.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	made_slots=[slot_a,slot_none]
	app.user_save=slot_a
	s=app.sim
	k=app.keepsake
	ui=app.ui
	ui.motion_off=true
	app.art.moments.delay=9999.
	app.eve.audio=false
	app._update_view()
	ui.render()
	await frames(3)

func run()->void:
	section("S0 · 预检")
	await boot()
	scan_album()
	id_a=fresh_id(1)
	id_b=fresh_id(2)
	check(id_a!=id_b and id_a.is_valid_int() and id_a.length()<=18 and id_a.unicode_at(0)>=48,"两张临时微图 id 合法且不同：%s / %s"%[id_a,id_b])
	check(not FileAccess.file_exists("user://winter_life_1.cfg"),"真档名从未落盘（boot 即检查）")

	section("S1 · 两册先一起缺图手绘")
	s.done["tale_album"]=0
	teleport(k.POINT[0])
	beat()
	check(k.book!=null and k.cabinet.visible,"常驻册已搭好并可见")
	check(is_sketch(k.book,"常驻"),"常驻册：无相纸时印 Bibi 手绘")
	build_story()
	fill_story(true,4)
	check(is_sketch(story_book,"剧情"),"剧情册：无相纸时印 Bibi 手绘")
	check(wings(k.book,"常驻",[true,true,true,true]) and wings(story_book,"剧情",[true,true,true,true]),"两册侧页全展开")

	section("S2 · 图一出现：常驻先更新，剧情册后更新")
	check(make_photo(id_a,RED,BLUE),"微图一写入隔离相册目录")
	s.done["tale_print"]=id_a
	check(k.photo_id()==id_a,"合法数字 id + 文件在 → 采用")
	beat()
	check(is_photo(k.book,"常驻",RED,BLUE),"常驻册换印合照一")
	fill_story(true,4)
	check(is_photo(story_book,"剧情",RED,BLUE),"剧情册换印合照一（首次装帧即取当前相纸）")
	same_print("S2 图一")

	section("S3 · 图二出现：剧情册先更新，常驻后更新")
	check(make_photo(id_b,GREEN,AMBER),"微图二写入隔离相册目录")
	s.done["tale_print"]=id_b
	fill_story(true,4)
	check(is_photo(story_book,"剧情",GREEN,AMBER),"剧情册先换印合照二")
	beat()
	is_photo(k.book,"常驻",GREEN,AMBER) ##〔回归点：旧判据在此跳过重印，常驻仍留合照一〕
	same_print("S3 图二") ##〔回归点：旧判据下两册此刻不一致〕

	section("S4 · 绑回图一：常驻先更新，剧情册后更新（第二回）")
	s.done["tale_print"]=id_a
	beat()
	check(is_photo(k.book,"常驻",RED,BLUE),"常驻册换印合照一")
	fill_story(true,4)
	is_photo(story_book,"剧情",RED,BLUE) ##〔回归点：旧判据在此跳过重印，剧情仍留合照二〕
	same_print("S4 图一") ##〔回归点：旧判据下两册此刻不一致〕

	section("S5 · 同张合影：两册必须同时正确（按当前绑定）")
	is_photo(k.book,"常驻",RED,BLUE)
	is_photo(story_book,"剧情",RED,BLUE) ##〔回归点：同张合影要求两册同时正确〕
	same_print("S5 合影")

	section("S6 · 剧情折页关上再看")
	fill_story(false,4)
	var n:=story_book.get_node_or_null("PrintSurface/Print") as MeshInstance3D
	check(n!=null and not n.visible,"关上后剧情纸面收起")
	check(wings(story_book,"剧情",[true,true,true,true]),"关上不影响已装帧的侧页")
	check(wings(k.book,"常驻",[true,true,true,true]) and k.book.get_node("PrintSurface/Print").visible,"常驻册不受剧情册关上影响")
	s.done["tale_print"]=id_b
	beat()
	check(is_photo(k.book,"常驻",GREEN,AMBER),"关上期间常驻册已换印合照二")
	fill_story(true,4)
	check(is_photo(story_book,"剧情",GREEN,AMBER),"再翻开时按当前绑定重印合照二（对照路径必须通过）")

	section("S7 · 临时图二消失：切回手绘")
	drop_photo(id_b)
	beat()
	check(k.photo_id()=="","照片文件删除后 photo_id 回落为空")
	check(is_sketch(k.book,"常驻"),"常驻册切回手绘")
	fill_story(true,4)
	is_sketch(story_book,"剧情") ##〔回归点：旧判据在此跳过重印，剧情仍印已删除的合照二〕
	reopen_story()
	check(is_sketch(story_book,"剧情"),"关上再翻开后剧情册切回手绘（对照路径必须通过）")

	section("S8 · 侧页随 mounted 独立伸缩，不卡住")
	fill_story(true,0)
	check(wings(story_book,"剧情",[false,false,false,false]),"剧情册 mounted=0：侧页全收")
	check(story_book.get_node("PrintSurface/Print").visible,"mounted=0 时纸面仍在")
	beat()
	check(wings(k.book,"常驻",[true,true,true,true]) and k.book.get_node("PrintSurface/Print").visible,"常驻册侧页与纸面不受剧情册影响")
	fill_story(true,2)
	check(wings(story_book,"剧情",[true,true,false,false]),"剧情册 mounted=2：只亮前两张")
	fill_story(true,4)
	check(wings(story_book,"剧情",[true,true,true,true]),"剧情册 mounted=4：全展开")
	var sr:Array=k.book.get_meta("sides")
	var ss:Array=story_book.get_meta("sides")
	var shared:=false
	for i in 4:
		if ss[i] in sr:shared=true
	check(not shared,"两册侧页节点互不共享（各印各的）")

	section("S9 · 存读档不串档")
	s.done["tale_print"]=id_a
	beat()
	reopen_story()
	check(is_photo(k.book,"常驻",RED,BLUE) and is_photo(story_book,"剧情",RED,BLUE),"绑定合照一后两册同时正确（关上再看路径）")
	check(s.save_at(slot_a) and FileAccess.file_exists(slot_a),"独立槽位存档落盘")
	s.done["tale_print"]=id_b
	beat()
	reopen_story()
	check(k.photo_id()=="" and is_sketch(k.book,"常驻") and is_sketch(story_book,"剧情"),"改指已删除的 id：两册按缺失回落手绘，不泄漏合照一")
	check(s.read_at(slot_a) and s.done.get("tale_print","")==id_a,"读档还原合照一绑定")
	beat()
	reopen_story()
	check(is_photo(k.book,"常驻",RED,BLUE) and is_photo(story_book,"剧情",RED,BLUE),"读档后两册按档重印合照一，无已删 id 残留")
	s.done.erase("tale_print")
	check(s.save_at(slot_none),"存无 tale_print 键的槽")
	s.done["tale_print"]=id_b
	check(s.read_at(slot_none) and not s.done.has("tale_print"),"缺键旧档读回无 tale_print")
	beat()
	reopen_story()
	check(is_sketch(k.book,"常驻") and is_sketch(story_book,"剧情"),"缺键档读回两册切回手绘，不泄漏任何合照")
	check(not FileAccess.file_exists("user://winter_life_1.cfg"),"真档名从未落盘（收尾复查）")

	section("S10 · 清理与汇总")
	for id in made_files:drop_photo(id)
	for p in made_slots:
		var gp:=ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(gp):DirAccess.remove_absolute(gp)
	var d:=DirAccess.open(ProjectSettings.globalize_path("user://winter_album"))
	var leaked:=false
	if d:
		for f in d.get_files():
			if not pre_files.has(f):
				leaked=true
				print("INFO 残留文件 ",f)
	check(not leaked,"清理后隔离相册目录无本单残留")
	print("SNOW_PRINT_CACHE ",checks," checks, ",bad," failures")
	for t in untested:print("UNTESTED ",t)
	app.queue_free()
	await frames(2)
	quit(1 if bad else 0)
