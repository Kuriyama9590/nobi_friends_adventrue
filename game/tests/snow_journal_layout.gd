extends SceneTree
## J 手帐布局与切换兼容性回归（HY4 独立）。
## 真实 life.tscn + 正常 game._process 驱动；只判版心、越界、滚动与收起残留，
## 不绑装饰节点名、字号、颜色、固定像素或具体文案。
## 两档：默认；追加 -- --touch-preview 走触屏布局。
## APPDATA 重定向到 game/builds/verify/journal-layout26 下。

const SECTIONS:=["心愿","朋友","委托","相约","家居","留影","平安夜","布置"]
const SETTLE:=6

var app
var ui
var s
var checks:=0
var errors:=0
var touch:=false

func ok(cond:bool,what:String,detail:=""):
	checks+=1
	if not cond:
		errors+=1
		print("FAIL ",what," ",detail)
	return cond

func settle()->void:
	for i in SETTLE:
		app._process(.02)
		await process_frame

func key(code:int)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	app._unhandled_input(e)
	e.pressed=false
	app._input(e)

func section(name:String)->void:
	ui.section(name)
	await settle()

func bounds(node:Control)->Rect2:
	# 内容坐标相对正文滚动容器：滚动不产生水平越界，纵向超出交给 ScrollContainer。
	var sc:Control=ui.content.get_parent()
	var rel:Transform2D=sc.get_global_transform_with_canvas().affine_inverse()*node.get_global_transform_with_canvas()
	var pts:=PackedVector2Array([Vector2.ZERO,Vector2(node.size.x,0),Vector2(0,node.size.y),node.size])
	var out:=Rect2(pts[0],Vector2.ZERO)
	for p in pts:out=out.expand(rel*p)
	return out

func content_audit(tag:String)->void:
	var sc:ScrollContainer=ui.content.get_parent() as ScrollContainer
	if not ok(sc!=null,tag+" 正文滚动容器"):return
	var usable:Rect2=sc.get_global_rect()
	var pb:Rect2=ui.panel.get_global_rect()
	# 正文坐标系以 ScrollContainer 左缘为 0；可用版心取滚动视口与面板的交集宽度。
	var right:float=maxf(0.,minf(usable.end.x,pb.end.x)-maxf(usable.position.x,pb.position.x))
	var page_bad:Array=[]
	var horiz_bad:Array=[]
	var count:=0
	for node in ui.content.find_children("*","Control",true,false):
		if not node.is_visible_in_tree():continue
		var r:=bounds(node)
		if r.size.x<=0. and r.size.y<=0.:continue
		count+=1
		# 纵向超出视口高度属正常滚动；控件不得水平越出可用版心。
		var outer:bool=r.position.x<-2. or r.end.x>right+2.
		if node is Label or node is Button:
			if outer:page_bad.append(node.get_class()+":"+str(snappedf(r.position.x,1))+".."+str(snappedf(r.end.x,1)))
		elif outer:
			horiz_bad.append(node.get_class()+":"+str(snappedf(r.position.x,1))+".."+str(snappedf(r.end.x,1)))
	ok(count>0,tag+" 正文有可见控件")
	ok(page_bad.is_empty(),tag+" 页内左右不超界",str(page_bad.slice(0,4)))
	ok(horiz_bad.is_empty(),tag+" 控件不水平越出可用版心",str(horiz_bad.slice(0,4)))
	ok(usable.size.x>=sc.get_combined_minimum_size().x-2.,tag+" 版心容纳正文最小宽")
	# 横向滚动必须一直禁用，纵向可滚属正常而非溢出。
	ok(sc.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,tag+" 无横向滚动")
	ok(sc.scroll_vertical>=0,tag+" 纵向滚动有效")
	var index:Rect2=ui.index_page.get_global_rect()
	ok(index.position.x>=pb.position.x-2. and index.end.x<=pb.end.x+2.,tag+" 左页目录在版心内",str(index))

func offscreen()->bool:
	return not ui.panel.visible or ui.panel.get_global_rect().position.x>=root.get_visible_rect().size.x-2.

func clean_audit(tag:String,closed:=true)->void:
	if closed:ok(ui.page=="" and ui.visible_page=="",tag+" 页面已收起",str([ui.page,ui.visible_page]))
	ok(not ui.journal_shade.visible,tag+" 无遮罩残留")
	var binding:Control=ui.panel.get_node_or_null("JournalBinding") as Control
	# 封皮随面板一起移出屏幕或在面板隐藏时不可见，均属正常收起；不残留遮挡即可。
	ok(binding==null or not binding.visible or offscreen(),tag+" 无封皮残留",str(ui.panel.get_global_rect()))
	ok(not ui.index_page.visible or offscreen(),tag+" 目录已收起")

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or "--isolated" not in flags or "--free-life" not in flags \
			or not "journal-layout26" in OS.get_user_data_dir().replace("\\","/"):
		printerr("ABORT 只允许后台静音隔离运行，APPDATA 指向 game/builds/verify/journal-layout26")
		quit(2)
		return
	touch="--touch-preview" in flags
	run.call_deferred()

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(true)
	app.user_save="user://journal_layout_%d.cfg"%OS.get_process_id()
	ui=app.ui
	s=app.sim
	ui.motion_off=true
	await settle()
	ok(ui.page=="","初始无手帐封皮")
	ok(not ui.journal_shade.visible,"初始无遮罩")

	# J 打开与主线继续
	key(KEY_J)
	await settle()
	ok(ui.page=="手帐","J 打开手帐")
	ok(ui.journal_shade.visible,"手帐遮罩开启")
	content_audit("J/"+ui.section_name)

	# 常态页面
	for name in SECTIONS:
		await section(name)
		content_audit("手帐/"+name)
	# 餐前：四张便条逐张翻页 + 两家店邀请开合（不依赖具体标题）
	s.days.purse.unlock()
	ui.game.outing.opened=false
	ui.game.after.page=ui.game.after.HOME
	await section("约好了")
	var seen:={}
	for i in 6:
		seen[ui.game.after.page]=true
		content_audit("约好了/第"+str(i+1)+"张")
		var nav:Array=[]
		for b in ui.content.find_children("*","Button",true,false):
			if b.is_visible_in_tree() and ("下一张" in b.text or "上一张" in b.text):nav.append(b)
		if nav.is_empty():break
		nav.back().pressed.emit()
		await settle()
	ok(seen.size()>=4,"四张便条可逐张翻看",str(seen.size()))
	var invite:Button
	for b in ui.content.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and "两家店" in b.text:invite=b;break
	ok(invite!=null,"两家店邀请入口")
	if invite:
		invite.pressed.emit()
		await settle()
		content_audit("两家店邀请展开")
		var close_btn:Button
		for b in ui.content.find_children("*","Button",true,false):
			if b.is_visible_in_tree() and "合上便条" in b.text:close_btn=b;break
		ok(close_btn!=null,"邀请可合上")
		if close_btn:
			close_btn.pressed.emit()
			await settle()
	ui.game.outing.opened=true
	ui.rebuild()
	await settle()
	content_audit("餐前+两家店全开")

	# 重建与切换其他菜单
	s.minutes+=17.
	ui.rebuild()
	await settle()
	content_audit("重建后")
	for other in ["出发","衣橱","背包","时光"]:
		ui.show_page(other)
		await settle()
		ok(ui.page==other,"切换到 "+other)
		ok(not ui.journal_shade.visible,"切换 "+other+" 无遮罩残留")
		clean_audit("切换 "+other,false)
	key(KEY_J)
	await settle()
	ok(ui.page=="手帐","从其他菜单 J 回手帐")
	content_audit("回手帐")
	ui.show_page("")
	await settle()
	clean_audit("收起")
	key(KEY_J)
	await settle()
	ok(ui.page=="手帐","收起后 J 可再开")
	content_audit("再开手帐")
	key(KEY_J)
	await settle()
	clean_audit("J 再按收起")
	ui.toggle_menu()
	await settle()
	clean_audit("切菜单托盘")
	print("snow_journal_layout ",("touch" if touch else "desktop")," ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
