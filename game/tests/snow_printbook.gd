extends SceneTree
## 正式场景回归 · snow_printbook（GLM 独立单）· 圣诞小相册（tale_album.gd）
## 基线：正式 game/snow_street/life.tscn（life.gd keepsake）+ tale.gd / life_menu.gd / life_state.gd，实现一律只读。
## 隔离：独立 APPDATA 落在 game/builds/verify/evening23/snow-printbook23/userdata，仅 --headless --audio-driver Dummy。
## 真档 winter_life_1.cfg 与用户照片不可访问：存档槽为临时名，照片是本脚本在隔离 user://winter_album 自建的微图。
## headless 不出真实帧，第五张合照按 eve_stage.gd 落档方式等价模拟（done.tale_print=微图 id）。
## 运行（仓库根 PowerShell）：
##   $work="$PWD\game\builds\verify\evening23\snow-printbook23"
##   New-Item -ItemType Directory -Force "$work\userdata" | Out-Null
##   $env:APPDATA="$work\userdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_printbook.log" --script res://tests/snow_printbook.gd
## 覆盖面：
##   P1 未获得不出现（含越界摆放值与越界照片 id）        P5 翻页循环、四张随手拍图元
##   P2 剧情引导不抢互动，离场 F 打开                    P6 缺图/坏图兜底
##   P3 两种摆放、挪动迁移、实际走过去、F 再打开          P7 新旧读档（v2 全量 / 缺新键 / v1 / 越界持久化）
##   P4 第五张绑定微图与柜面印刷                         P8 邻近门禁（楼层/倒计时/小演出/快门）

var app
var ui
var s
var k
var checks:=0
var bad:=0
var slot:=""
var slot_b:=""
var slot_old2:=""
var slot_old1:=""
var slot_bad:=""
var untested:Array[String]=[
	"真实渲染外观：柜体/纸面/卡面材质与树旁遮挡（headless 无画面，隔离渲染窗口另行安排）",
	"eve_stage.capture 自动冲洗 tale_print 与 life.take_photo 手动拍照链路（headless 提前返回，本单用隔离微图等价绑定）",
	"phone 触屏布局的「翻小相册」入口（ui.phone 未驱动）",
	"音效 cue（Dummy 驱动只验证不报错，不验听感）",
	"硬件键盘与窗口焦点（本单为 root.push_input 合成事件）",
	"相册大图查看器（album_view）叠加时的按键屏蔽（未进入大图模态）",
	"portrait 按 id 缓存在同 id 换图时的表现（正常玩法不改写同 id）",
	"v1 旧档沿用 shop_plan=1 伪造（真实 v1 档可能无 shop_plan 键，shop_restore 分支未测）",
]

func verify_dir()->String:
	var user_dir:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()
	if base.ends_with("/"):base=base.substr(0,base.length()-1)
	if not user_dir.begins_with(base+"/"):return ""
	return user_dir

func _initialize():
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2);return
	if verify_dir()=="":
		printerr("ABORT: user:// 未落在工程 game/builds/verify/ 隔离目录，拒绝运行：",OS.get_user_data_dir())
		quit(2);return
	create_timer(300.).timeout.connect(_on_timeout)
	print("隔离 user:// = ",verify_dir())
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

func key(code:Key,down:bool,ctrl:=false)->void:
	var e:=InputEventKey.new()
	e.keycode=code;e.pressed=down;e.ctrl_pressed=ctrl
	root.push_input(e,true)

func tap_key(code:Key,ctrl:=false)->void:
	key(code,true,ctrl)
	key(code,false,ctrl)

func mbutton(down:bool,pos:Vector2)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=pos;e.global_position=pos
	if down:e.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(e,true)

func mclick(pos:Vector2)->void:
	mbutton(true,pos)
	mbutton(false,pos)

func center(c:Control)->Vector2:
	return c.get_global_transform_with_canvas()*(c.size*.5)

func find_button(txt:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b is Button and b.is_visible_in_tree() and b.text==txt:return b
	return null

func find_label(txt:String)->Label:
	for l in ui.content.find_children("*","Label",true,false):
		if l is Label and l.is_visible_in_tree() and l.text.contains(txt):return l
	return null

func frame_rect()->TextureRect:
	for t in ui.content.find_children("*","TextureRect",true,false):
		if t is TextureRect and t.is_visible_in_tree() and t.texture!=null:return t
	return null

## 安全取像素：纹理缺失或越界时返回黑色，让断言失败而不是脚本崩溃。
func px(tex:Texture2D,x:int,y:int)->Color:
	if tex==null:return Color.BLACK
	var img:Image=tex.get_image()
	if img==null or x>=img.get_width() or y>=img.get_height():return Color.BLACK
	return img.get_pixel(x,y)

## RGB8 往返与 LANCZOS 同色区允许极小浮点差；十六进制底色虽可精确比对，这里统一用容差。
func close(a:Color,b:Color)->bool:
	return absf(a.r-b.r)<.02 and absf(a.g-b.g)<.02 and absf(a.b-b.b)<.02

func hint()->String:
	return ui.current.text if is_instance_valid(ui.current) else ""

func album_file(id:String)->String:
	return "user://winter_album/%s.png"%id

## 在隔离相册目录写一张 32×32 微图：左半 colA、右半 colB，用来核对纸面拼版与取色。
func make_photo(id:String,colA:Color,colB:Color)->bool:
	var folder:=ProjectSettings.globalize_path("user://winter_album")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:return false
	var img:=Image.create(32,32,false,Image.FORMAT_RGB8)
	for x in 32:
		for y in 32:
			img.set_pixel(x,y,colA if x<16 else colB)
	return img.save_png(album_file(id))==OK

func teleport(p:Vector2,zone:int=1)->void:
	s.clear(s.selected)
	var a:Dictionary=s.actor()
	a.zone=zone
	a.p=p

func tap(txt:String)->bool:
	var b:=find_button(txt)
	if not check(b!=null and not b.disabled,"可按按钮「%s」"%txt):return false
	mclick(center(b))
	await frames(1)
	return true

func opened()->bool:
	return ui.page=="手帐" and ui.section_name=="小相册"

func open_album()->void:
	tap_key(KEY_F)
	await frames(1)

func close_page()->void:
	if ui.page!="":ui.show_page("")
	await frames(1)

func boot()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	slot="user://snow_printbook_%d_%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	slot_b=slot+"_b.cfg";slot_old2=slot+"_old2.cfg";slot_old1=slot+"_old1.cfg";slot_bad=slot+"_bad.cfg"
	app.user_save=slot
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
	var pid:="1770000000000"
	var pid2:="1770000000002"
	var red:=Color(.86,.12,.1)
	var blue:=Color(.1,.16,.82)
	var green:=Color(.1,.7,.2)

	section("P0 · 预检")
	await boot()
	check(s.people.size()==5 and not FileAccess.file_exists(slot),"五只就位且独立槽位初始无档")
	check(k.WHERE==["餐桌边的矮柜","圣诞树旁边"],"两种摆放名（契约基准）")

	section("P1 · 未获得时不出现与越界 done 值")
	check(not k.installed(),"未获得：installed=false")
	check(k.photo_id()=="","未获得：photo_id 为空")
	# 先在街口原点按 F：未获得相册时也不能翻出小相册页（街口没有其他互动，落在「生活」页）。
	teleport(Vector2(10,22.75),0)
	app._process(.08)
	ui.render()
	check(k.cabinet==null,"未获得：不搭建柜子")
	check(not k.nearby(),"未获得：任意位置都不邻近")
	s.flash_until=0.
	ui.render()
	check(not hint().contains("小相册"),"未获得：底部无小相册提示")
	tap_key(KEY_F)
	await frames(1)
	check(not opened(),"未获得：F 打不开小相册")
	check(not app.eve.active,"未获得：F 不惊动小演出（街口安全点）")
	await close_page()
	# 再站到柜子点位：同样不可互动。刻意不在这里按 F——未获得时该位置由客厅小物邀请接管，属正常玩法。
	teleport(k.POINT[0])
	app._process(.08)
	ui.render()
	check(not k.nearby(),"未获得：站在点位也不邻近")
	ui.section("留影")
	await frames(1)
	check(find_button("翻翻 Banban 的小相册")==null,"未获得：留影页无入口按钮")
	ui.section("小相册")
	await frames(1)
	check(find_button("上一张")==null and find_button("下一张")==null,"未获得：直达小相册页为空（防御）")
	await close_page()
	for v:Variant in [2,-1,"0",0.5,true,[0],{"0":0}]:
		s.done["tale_album"]=v
		k.update()
		check(not k.installed() and k.cabinet==null,"越界摆放值 %s 不安装"%[v])
	s.done.erase("tale_album")
	for v:Variant in ["",123,0.5,true,[],{},"-5","+5"," 5","12a","9999999999999999999","1700000000000"]:
		s.done["tale_print"]=v
		check(k.photo_id()=="","越界照片 id %s 不被采用"%[v])
	s.done.erase("tale_print")

	section("P2 · 剧情引导不抢互动，离场 F 打开")
	s.done["tale_album"]=0
	app.tale.begin()
	app.tale.st.auto_read=false
	app.art.moments.delay=9999.
	teleport(k.POINT[0])
	app._process(.08)
	ui.render()
	check(app.tale.st.key=="paper","两日故事开场")
	check(k.cabinet!=null and k.cabinet.visible,"剧情中柜子可见（可望）")
	check(not k.nearby(),"剧情引导中不邻近（不可即）")
	s.flash_until=0.
	ui.render()
	check(not hint().contains("小相册"),"剧情中不显示小相册提示")
	var line0:int=app.tale.st.line
	tap_key(KEY_F)
	await frames(1)
	check(not opened() and app.tale.st.line>line0,"F 归故事推进（%d→%d），不归相册"%[line0,app.tale.st.line])
	tap_key(KEY_ESCAPE)
	await frames(1)
	check(app.tale.st.away,"Esc 离场（真实按键路径）")
	app._process(.08)
	ui.render()
	check(k.nearby(),"离场后站桩邻近")
	s.flash_until=0.
	ui.render()
	check(hint().contains("小相册") and hint().contains("F"),"提示「Banban 的小相册 · F 翻开看看」（实际：%s）"%hint())
	check(not hint().contains("一起看书"),"柜子邻近时小纸签让位（相册优先，不抢互动）")
	await open_album()
	check(opened(),"F 翻开小相册")
	check(k.index==4,"打开停在第 5 张")

	section("P3 · 两种摆放、挪动迁移、走过去再看")
	check(k.cabinet.position.is_equal_approx(k.CASE[0]),"矮柜位于餐桌边点位 %s"%[k.CASE[0]])
	check(is_equal_approx(k.cabinet.rotation.y,PI-.186),"餐桌边朝向")
	check(not k.cabinet.get_node("TreeStand").visible,"餐桌边不加树架")
	check(k.book.position.is_equal_approx(Vector3(0,.144,.053)),"书本位（矮柜层）")
	check(find_label("5  /  5")!=null,"页码 5/5")
	check(find_label("相纸找不到了，幸好 Bibi 把我们五个都画了进去。")!=null,"无相纸时页头用兜底语")
	var frame:TextureRect=frame_rect()
	check(frame!=null and frame.texture==k.texture,"第 5 张当前用兜底画")
	check(close(px(k.texture,8,8),Color("f8e2ac")),"兜底画纸底色 f8e2ac")
	var prints:Array=k.book.find_children("Print","MeshInstance3D",true,false)
	check(prints.size()==5,"柜面共五处印刷（四张卡面+中央纸面）")
	var surface:Node3D=k.book.get_node_or_null("PrintSurface")
	var paper_print:MeshInstance3D=null
	if surface!=null:paper_print=surface.get_node_or_null("Print") as MeshInstance3D
	check(paper_print!=null,"中央相纸有独立印刷面")
	var card_regions:={}
	var cards_ok:=true
	for p in prints:
		if p==paper_print:continue
		var mat=p.material_override as StandardMaterial3D
		if mat==null or mat.albedo_texture!=k.CARDS or not mat.uv1_scale.is_equal_approx(Vector3(.5,.5,1.)):
			cards_ok=false
			continue
		var col:=roundi(mat.uv1_offset.x*2.)
		var row:=roundi(mat.uv1_offset.y*2.)
		if col<0 or col>1 or row<0 or row>1 or not is_equal_approx(mat.uv1_offset.x,float(col)*.5) or not is_equal_approx(mat.uv1_offset.y,float(row)*.5) or not is_equal_approx(mat.uv1_offset.z,0.):
			cards_ok=false
			continue
		card_regions[Vector2i(col,row)]=true
	check(cards_ok and card_regions.size()==4 and card_regions.has(Vector2i(0,0)) and card_regions.has(Vector2i(1,0)) and card_regions.has(Vector2i(0,1)) and card_regions.has(Vector2i(1,1)),"四张卡面分别覆盖 2×2 图集四区")
	var wave0:int=s.days.wave
	if await tap("挪到圣诞树旁边"):
		check(s.done.get("tale_album",-1)==1,"挪到树旁：done=1")
		check(s.days.wave==wave0+1,"挪动计一次翻动（wave+1）")
		check(k.cabinet.position.is_equal_approx(k.CASE[1]),"柜体迁到树旁点位 %s"%[k.CASE[1]])
		check(is_equal_approx(k.cabinet.rotation.y,-.31),"树旁朝向")
		check(k.cabinet.get_node("TreeStand").visible,"树旁加树架")
		check(k.book.position.is_equal_approx(Vector3(0,.641,.053)),"书本位（树架层）")
		check(find_button("去圣诞树旁边")!=null and find_button("挪到餐桌边的矮柜")!=null,"页面按钮随摆放翻转")
		check(not k.nearby(),"人还在原点位，不再邻近新点位")
	if await tap("去圣诞树旁边"):
		check(ui.page=="","点「去」后页面已关")
		var ok:=false
		for i in 500:
			if s.actor().tasks.is_empty() and s.actor().p.distance_to(k.POINT[1])<.76:
				ok=true
				break
			app._process(.08)
			if i%16==15:await process_frame
		check(ok,"实际走到圣诞树旁（任务「去看看小相册」完成）")
		app._process(.08)
		ui.render()
		check(k.nearby(),"到树旁恢复邻近")
		s.flash_until=0.
		ui.render()
		check(hint().contains("小相册"),"树旁提示出现")
		await open_album()
		check(opened() and k.index==4,"F 再翻开小相册")
	if await tap("挪到餐桌边的矮柜"):
		check(s.done.get("tale_album",-1)==0,"挪回矮柜：done=0")
		check(s.days.wave==wave0+2,"第二次挪动再计一次（共 +2）")
		check(k.cabinet.position.is_equal_approx(k.CASE[0]),"柜体迁回矮柜点位")
		check(not k.cabinet.get_node("TreeStand").visible,"树架收起")
		check(not k.nearby(),"人还在树旁，不再邻近矮柜点位")
	if await tap("去餐桌边的矮柜"):
		var ok2:=false
		for i in 500:
			if s.actor().tasks.is_empty() and s.actor().p.distance_to(k.POINT[0])<.76:
				ok2=true
				break
			app._process(.08)
			if i%16==15:await process_frame
		check(ok2,"实际走回餐桌边")
		app._process(.08)
		await open_album()
		check(opened(),"回到矮柜后 F 再翻开")

	section("P4 · 第五张绑定本次合照（隔离微图）")
	check(make_photo(pid,red,blue),"微图写入隔离 user://winter_album")
	print("INFO 合照微图=",album_file(pid),"（32×32，左红右蓝）")
	s.done["tale_print"]=pid
	check(k.photo_id()==pid,"合法数字 id + 文件在 → 采用")
	app._process(.08)
	check(app.tale.has_print(),"故事侧 has_print 打通")
	var tex:Texture2D=k.texture
	if check(tex!=null,"合成相纸纹理"):
		var img:Image=tex.get_image()
		check(img!=null and img.get_size()==Vector2i(768,432),"相纸 768×432")
	check(close(px(tex,8,8),Color("fff1d3")),"宽图留纸边（左上角米色）")
	check(close(px(tex,176,216),red),"照片左半进纸面")
	check(close(px(tex,592,216),blue),"照片右半进纸面")
	check(k.book.find_children("Print","MeshInstance3D",true,false).size()==5,"绑定合照后仍保留五处印刷")
	var surf:Node=k.book.get_node("PrintSurface")
	var mat:StandardMaterial3D=(surf.get_node("Print") as MeshInstance3D).material_override
	check(mat.albedo_texture==tex,"柜面印刷换成合照相纸")
	check(mat.uv1_scale.is_equal_approx(Vector3.ONE) and mat.uv1_offset.is_equal_approx(Vector3.ZERO),"整图 UV（非图集）")
	await close_page()
	await open_album()
	check(find_label(k.TIPS[4])!=null,"第 5 张提示语「%s」"%k.TIPS[4])
	check(find_label("相纸找不到了")==null,"兜底语已退场")
	var fr3:TextureRect=frame_rect()
	check(fr3!=null and fr3.texture==k.texture,"页面就是这张相纸")

	section("P5 · 翻页循环与四张随手拍图元")
	# 卡集是 1024×576，正好 2×2 四张随手拍；第 5 张按实现走 portrait()，card(4) 的越界区域在正式路径不可达。
	check(k.CARDS.get_size()==Vector2(1024,576),"卡集图集 1024×576（四张随手拍 2×2）")
	for i in 4:
		var c:AtlasTexture=k.card(i)
		check(c!=null and c.region==Rect2(512*(i%2),288*(i/2),512,288),"卡 %d 图元区域"%i)
	for i in [3,2,1,0]:
		if await tap("上一张"):
			check(k.index==i,"翻到第 %d 张"%(i+1))
			var fr:TextureRect=frame_rect()
			if check(fr!=null,"第 %d 张页面有图框"%[i+1]):
				var at:AtlasTexture=fr.texture as AtlasTexture
				check(at!=null and at.atlas==k.CARDS and at.region==Rect2(512*(i%2),288*(i/2),512,288),"第 %d 张用对应卡面"%[i+1])
			check(find_label("%d  /  5"%[i+1])!=null,"页码 %d/5"%[i+1])
	if await tap("上一张"):
		check(k.index==4,"第 1 张再向上翻回第 5 张（循环）")
	if await tap("下一张"):
		check(k.index==0,"第 5 张向下翻到第 1 张（循环）")
		var fr2:TextureRect=frame_rect()
		if check(fr2!=null,"循环回来页面有图框"):
			var at2:AtlasTexture=fr2.texture as AtlasTexture
			check(at2!=null and at2.region==Rect2(0,0,512,288),"回到第 1 张卡面")
	k.flip(-7)
	check(k.index==3,"多次越界翻页仍落在 0..4（flip(-7)→3）")
	await close_page()
	await open_album()
	check(k.index==4,"重开复位第 5 张")

	section("P6 · 缺图与坏图兜底")
	var photo_tex:Texture2D=k.texture
	DirAccess.remove_absolute(ProjectSettings.globalize_path(album_file(pid)))
	app._process(.08)
	check(k.photo_id()=="","照片文件删除后 photo_id 回落为空")
	check(k.texture!=null and k.texture!=photo_tex,"兜底画重建（纹理更换）")
	check(close(px(k.texture,8,8),Color("f8e2ac")),"兜底画纸底色")
	await close_page()
	await open_album()
	check(find_label("相纸找不到了，幸好 Bibi 把我们五个都画了进去。")!=null,"缺图时页头用兜底语")
	var badid:="1770000000001"
	var f:=FileAccess.open(album_file(badid),FileAccess.WRITE)
	if not check(f!=null,"坏图文件可写入隔离相册目录"):return
	f.store_string("not-a-png")
	f.close()
	s.done["tale_print"]=badid
	check(k.photo_id()==badid,"坏图 id 仍被选中（文件存在即通过 id 门）")
	app._process(.08)
	check(close(px(k.texture,8,8),Color("f8e2ac")),"坏图内容回退兜底画（加载失败兜底）")
	check(make_photo(pid2,green,green),"补一张新微图")
	s.done["tale_print"]=pid2
	app._process(.08)
	check(k.photo_id()==pid2 and close(px(k.texture,176,216),green),"换绑新合照恢复印制")
	await close_page()
	await open_album()
	check(find_label(k.TIPS[4])!=null,"有相纸后提示语复原")

	section("P7 · 新旧读档")
	# 当前：摆放 0、合照 pid2、人在矮柜点位。
	check(s.save_at(slot),"保存当前进度（v2）")
	check(FileAccess.file_exists(slot),"档已落盘")
	s.done["tale_album"]=1
	check(s.save_at(slot_b),"另存树旁摆放槽")
	s.done["tale_album"]=0
	check(s.read_at(slot_b) and s.done.get("tale_album",-1)==1,"读档还原树旁摆放")
	k.update()
	check(k.cabinet.position.is_equal_approx(k.CASE[1]) and k.cabinet.get_node("TreeStand").visible,"读档后柜体按树旁落位")
	s.done["tale_album"]=0
	s.done["tale_print"]="1779999999999"
	app.load_game()
	await frames(2)
	check(s.done.get("tale_album",-1)==0,"load_game 还原摆放 0")
	check(s.done.get("tale_print","")==pid2,"load_game 还原合照绑定")
	app._process(.08)
	check(k.photo_id()==pid2 and close(px(k.texture,176,216),green),"读档后相纸仍绑定新合照")
	check(k.cabinet.position.is_equal_approx(k.CASE[0]),"读档后矮柜落位")
	var cfg:=ConfigFile.new()
	check(cfg.load(slot)==OK,"读回 v2 档做旧档改造")
	var done:Dictionary=cfg.get_value("life","done")
	done.erase("tale_print")
	done.erase("tale_album")
	cfg.set_value("life","done",done)
	check(cfg.save(slot_old2)==OK,"写「缺新键」旧档")
	check(s.read_at(slot_old2),"旧档（无小相册键）可读")
	check(not k.installed(),"旧档：未获得小相册")
	k.update()
	check(k.cabinet==null or not k.cabinet.visible,"旧档：柜子不出现")
	cfg.set_value("life","version",1)
	cfg.erase_section_key("life","days")
	var legacy_bag:Dictionary=cfg.get_value("life","bag")
	legacy_bag.version=1
	cfg.set_value("life","bag",legacy_bag)
	check(cfg.save(slot_old1)==OK,"写 v1 旧格式档")
	check(s.read_at(slot_old1),"v1 旧格式可读")
	check(not k.installed(),"v1 档：未获得小相册")
	check(s.people.size()==5,"v1 读档五只完整")
	s.done["tale_print"]={"x":1}
	s.done["tale_album"]="x"
	check(s.save_at(slot_bad) and s.read_at(slot_bad),"越界 done 值存读不报错")
	check(not k.installed() and k.photo_id()=="","越界持久化后仍安全（不安装、无照片）")
	check(s.read_at(slot),"回读主槽给 P8")

	section("P8 · 邻近门禁")
	app._process(.08)
	ui.render()
	check(k.nearby() and k.cabinet.visible,"前提：回主槽后站桩邻近")
	teleport(Vector2(10,22.75),0)
	app._process(.08)
	check(k.cabinet!=null and not k.cabinet.visible,"不在一楼：柜子隐藏")
	teleport(k.POINT[0])
	app._process(.08)
	check(k.cabinet.visible,"回一楼：柜子恢复")
	s.story=5.
	app._process(.08)
	check(not k.nearby(),"围炉倒计时（story>0）中不邻近")
	s.flash_until=0.
	ui.render()
	tap_key(KEY_F)
	await frames(1)
	check(ui.page!="手帐","倒计时中 F 不进相册")
	await close_page()
	s.story=0.
	app._process(.08)
	check(k.nearby(),"倒计时清零后恢复")
	app.eve.active=true
	k.update()
	check(not k.cabinet.visible,"小演出挂起时柜子隐藏（update 门禁）")
	app.eve.active=false
	k.update()
	check(k.cabinet.visible,"小演出结束恢复")
	app.snapping=true
	check(not k.nearby(),"快门占用时不邻近")
	app.snapping=false
	app._process(.08)
	check(k.nearby(),"快门结束恢复")

	section("P9 · 汇总")
	await close_page()
	print("SNOW_PRINTBOOK ",checks," checks, ",bad," failures")
	for t in untested:print("UNTESTED ",t)
	app.queue_free()
	await frames(2)
	quit(1 if bad else 0)
