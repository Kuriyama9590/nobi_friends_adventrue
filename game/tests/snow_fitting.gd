extends SceneTree
## 试衣回归：南街独立「口袋裁缝铺」（Shops.TAILOR=30）与卧室试衣间的交易、状态与界面规则，在真实 life.tscn 上验证。
## 覆盖：M 打开菜单与「出发」店铺分区；出发页「口袋裁缝铺」、街面 F、街面 Enter 三种实走进店；
## 进门后不自动试衣；店内按 F 走到镜前自动进试衣；镜前按 F 直接进；衣架旁按 F 试旧款；
## 试穿不改变、退出/切角色/确认/重按不重复扣、余额不足、专属冬装锁定与解锁前后、家庭旧款、
## 五只各自专属冬装交易与存读；「接着逛店」回店内、Enter 单独出店、镜头与场景状态恢复；
## 卧室镜子按 F 试衣只显已有；全队不能绕过未买（衣橱/店内/存档三层）。
## 环境节点、试衣台高度与街面/卧室布景可见性不在本单断言：新立体环境美术制作中，另有人复核。
## 实走导航细节与镜头观感同样不在本单范围。
## 不读写玩家存档：启动自检要求 user:// 落在仓库 game/builds/verify/ 的隔离 APPDATA 下。
## 运行（仓库根目录 PowerShell）：
##   $work="$PWD\game\builds\verify\evening23\tryTwo"
##   New-Item -ItemType Directory -Force "$work\appdata" | Out-Null
##   $env:APPDATA="$work\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game --quit-after 9000 `
##     --log-file "$work\fitting-run.log" --script res://tests/snow_fitting.gd

const Fitting:=preload("res://snow_street/fitting.gd")
const Shops:=preload("res://snow_street/shop_plan.gd")
const OUT:="res://builds/verify/evening23/tryTwo"
const STEP:=.08
const WALK_LIMIT:=2600

var g
var sim
var checks:=0
var faults:=0
var lines:PackedStringArray=[]

func _initialize()->void:
	var folder:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not ProjectSettings.globalize_path("user://").replace("\\","/").to_lower().begins_with(folder):
		printerr("ABORT: 需要 --headless --audio-driver Dummy，且 APPDATA 指向 game/builds/verify/ 下的隔离目录")
		quit(2)
		return
	go.call_deferred()

func check(ok:bool,title:String)->bool:
	checks+=1
	if ok:
		lines.append("ok   "+title)
		return true
	faults+=1
	printerr("FAIL ",title)
	lines.append("FAIL "+title)
	lines.append("     状态: "+snap())
	lines.append("     page=%s area=%s closing=%s panel=%s zone=%d p=%s tasks=%s"%[
		g.ui.page,g.ui.daily.area,g.ui.drawer.guard.closing,g.ui.panel.visible,
		sim.actor().zone,str(sim.actor().p),str(sim.actor().tasks)])
	return false

func mark(title:String)->void:
	lines.append("")
	lines.append("## "+title)

func snap()->String:
	var looks:Array=sim.people.map(func(a):return a.look)
	return "money=%d coins=%d unlocked=%s purse_owned=%d ledger=%s looks=%s active=%s shop=%s confirming=%s look=%d who=%d"%[
		sim.bag.money,sim.days.purse.coins,str(sim.days.purse.unlocked),sim.days.purse.owned,
		str(sim.days.ledger.owned),str(looks),str(g.fitting.active),str(g.fitting.shop),str(g.fitting.confirming),g.fitting.look,g.fitting.who]

func tap(k:Key)->void:
	var down:=InputEventKey.new()
	down.keycode=k
	down.pressed=true
	root.push_input(down,true)
	var up:=InputEventKey.new()
	up.keycode=k
	up.pressed=false
	root.push_input(up,true)

func find_button(from:Node,text:String)->Button:
	for b in from.find_children("*","Button",true,false):
		if b is Button and b.text==text:return b
	return null

func find_button_starts(from:Node,head:String)->Button:
	for b in from.find_children("*","Button",true,false):
		if b is Button and b.text.begins_with(head):return b
	return null

func has_button_text(from:Node,text:String)->bool:
	return find_button(from,text)!=null

# Esc 先清页名，退场结束才隐藏旧按钮并解除防穿透。只等正式回调，不重发输入。
func page_ready(page:String)->bool:
	if g.ui.page!=page:return false
	for frame in 240:
		if not g.ui.page_motion or not g.ui.page_motion.is_running():break
		await process_frame
	return g.ui.page==page and g.ui.panel.visible==(page!="") and not g.ui.drawer.guard.closing \
		and (not g.ui.page_motion or not g.ui.page_motion.is_running())

func press(from:Node,text:String)->bool:
	# 容器重排后从根视口按下、松开，只接受当前可见且实际接住按压的按钮。
	await process_frame
	await process_frame
	var b:=find_button(from,text)
	if not b or not b.is_visible_in_tree() or b.disabled or g.ui.drawer.guard.closing:return false
	var at:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	if not root.get_visible_rect().has_point(at):return false
	var down:=false
	for held in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
		e.position=at
		e.global_position=at
		e.pressed=held
		root.push_input(e,true)
		if held:down=is_instance_valid(b) and b.is_pressed()
	return down

func open_menu_page(page:String)->bool:
	tap(KEY_M)
	return g.ui.expanded and await press(g.ui.tray,page) and await page_ready(page)

func open_departure_shop()->bool:
	return g.ui.page=="出发" and await press(g.ui.content,"店铺") and g.ui.daily.area=="店铺"

func find_label(from:Node,part:String)->Label:
	for l in from.find_children("*","Label",true,false):
		if l is Label and l.text.contains(part):return l
	return null

func views()->void:
	g._update_view()
	g.ui.render()

func calm()->void:
	sim.flash_until=0.
	views()

func all_idle()->bool:
	for a in sim.people:
		if not a.tasks.is_empty() or a.busy!="" or a.stair>=0. or a.remaining>0. or a.moving:return false
	return true

func wait_settled(limit:=WALK_LIMIT)->bool:
	var stable:=0
	var last:=[] as Array
	for a in sim.people:last.append(a.p)
	for n in limit:
		g._process(STEP)
		var ps:=[]
		for a in sim.people:ps.append(a.p)
		if all_idle() and ps==last:stable+=1
		else:stable=0
		last=ps
		if stable>=4:return true
	return false

func wait_fitting(limit:=600)->bool:
	var n:=0
	while not g.fitting.active and n<limit:
		n+=1
		g._process(STEP)
	return g.fitting.active

func grid()->Array:
	var out:=[]
	for child in g.fitting.body.get_children():
		if child is GridContainer:
			for b in child.get_children():
				if b is Button:out.append(b)
	return out

func grid_has(part:String)->bool:
	for b in grid():
		if b.text.contains(part):return true
	return false

func checkout()->Button:
	for child in g.fitting.body.get_children():
		if child is HBoxContainer:
			for b in child.get_children():
				if b is Button and (b.text.begins_with("确认买下") or b.text.begins_with("买下这件")
						or b.text=="已经穿好啦" or b.text=="穿上这一件" or b.text=="圣诞午饭后开放购买"):
					return b
	return null

func baseline()->Dictionary:
	return {"pos":g.camera.position,"fov":g.camera.fov,"proj":g.camera.projection,"confined":g.confined,
		"out":g.outdoors.visible,"bgmode":g.scenery.background_mode,"ui":g.ui.visible}

func view_kept(before:Dictionary)->bool:
	return g.camera.position.distance_to(before.pos)<.05 and is_equal_approx(g.camera.fov,before.fov) \
		and g.camera.projection==before.proj and g.confined==before.confined \
		and g.outdoors.visible==before.out and g.scenery.background_mode==before.bgmode and g.ui.visible==before.ui

func try_buy(look:int)->void:
	g.fitting.show_item(look)
	tap(KEY_F)
	tap(KEY_ENTER)

func write_report()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	lines.append("")
	lines.append("入口: res://tests/snow_fitting.gd  user://="+ProjectSettings.globalize_path("user://"))
	lines.append("范围: 三种进店与试衣/交易/状态/UI 逻辑；环境节点、高度、布景可见性与导航观感另有人复核")
	lines.append("合计: %d 项检查，%d 项失败"%[checks,faults])
	var f:=FileAccess.open(OUT+"/report.txt",FileAccess.WRITE)
	if f:f.store_string("\n".join(lines)+"\n")
	else:printerr("FAIL 报告 report.txt 写出失败")
	var j:=FileAccess.open(OUT+"/report.json",FileAccess.WRITE)
	if j:j.store_string(JSON.stringify({"checks":checks,"faults":faults,"log":Array(lines)}))
	else:printerr("FAIL 报告 report.json 写出失败")

func go()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	await run_checks()
	write_report()
	print("FITTING_RUN ",checks," checks ",faults," failures")
	g.queue_free()
	await process_frame
	quit(1 if faults else 0)

func run_checks()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	await process_frame
	g.user_save="user://fitting_%d.cfg"%Time.get_ticks_usec()
	sim=g.sim
	mark("准备：无剧情、萝卜币 150 枚、专属冬装未解锁")
	check(not g.fitting.active,"试衣初始关闭")
	check(not g.tale.guiding(),"剧情未引导")
	check(not sim.days.purse.unlocked and sim.days.purse.coins==150 and sim.days.purse.owned==0,"未散场时保留初始余额，专属冬装未解锁")
	check(sim.bag.money==150,"开场萝卜币 150 枚")
	var opening_balance:int=sim.bag.money
	check(sim.people[0].look==1 and sim.people[1].look==4 and sim.people[4].look==5,"五只初始家庭旧款")
	check(Fitting.INSIDE==Shops.TAILOR and Shops.TAILOR==30,"独立裁缝铺是商户 30")
	check(Fitting.SHOP==Shops.TAILOR_STREET,"街面门口点位来自 shop_plan")
	check(sim.nav.allows(0,Fitting.SHOP),"裁缝铺门口可站立")
	check(sim.nav.allows(Shops.TAILOR,Shops.TAILOR_LANDING),"店内落脚点可站立")
	check(sim.nav.allows(Shops.TAILOR,Shops.TAILOR_MIRROR) and sim.nav.allows(Shops.TAILOR,Shops.TAILOR_RACK),"镜前与衣架旁可站立")
	check(sim.nav.allows(2,Fitting.HOME),"卧室试衣角可站立")
	check(g.ui.page=="" and not g.ui.expanded and g.ui.visible,"初始界面收起")

	mark("M 打开菜单与出发页")
	tap(KEY_M)
	check(g.ui.visible and g.ui.expanded,"M 展开菜单")
	check(g.ui.PAGES.size()==8 and g.ui.PAGES[0]=="出发" and g.ui.tools.size()==8,"出发是第一个页签")
	if not check(await press(g.ui.tray,"出发") and await page_ready("出发"),"页签打开出发页"):return
	check(g.ui.panel.visible,"出发页可见")
	if not check(await open_departure_shop(),"出发页进入店铺分区"):return
	check(has_button_text(g.ui.content,"口袋裁缝铺") and has_button_text(g.ui.content,"卧室试衣间"),"出发页有两处试衣入口")
	check(find_button_starts(g.ui.content,"直接出发")!=null,"出发页默认直接出发")
	tap(KEY_ESCAPE)
	if not check(await page_ready(""),"Esc 关闭出发页"):return
	tap(KEY_M)
	check(g.ui.expanded,"M 再次展开")
	tap(KEY_M)
	check(not g.ui.expanded,"M 再按收起")

	mark("出发页选口袋裁缝铺，全队实走进店")
	if not check(sim.order(0,Fitting.SHOP,"走到裁缝铺门口") and wait_settled(),"全队走到街面门口"):return
	calm()
	check(g.fitting.nearby()==0,"门口可进店")
	check(g.ui.current.text.contains("口袋裁缝铺") and g.ui.current.text.contains("F 进店"),"提示 F 进店")
	if not check(await open_menu_page("出发"),"M 再开菜单，首次点按打开出发页"):return
	if not check(await open_departure_shop(),"出发页再次进入店铺分区"):return
	if not check(await press(g.ui.content,"口袋裁缝铺"),"出发页下达逛裁缝铺行程"):return
	var lead=sim.actor()
	check(not g.fitting.active and g.fitting.asked<0,"出发进店不直接开试衣")
	check(lead.zone==0,"下达时仍在街面")
	if not check(lead.tasks.size()>0 and lead.tasks[0].z==Shops.TAILOR and lead.tasks[0].label=="逛裁缝铺","行程走向裁缝铺 zone 30"):return
	if not check(await page_ready(""),"出发页已收起"):return
	if not check(wait_settled(),"全队实走进店并停稳"):return
	lead=sim.actor()
	if not check(lead.zone==Shops.TAILOR and lead.tasks.is_empty(),"走进独立裁缝铺 zone 30"):return
	if not check(sim.people.all(func(a):return a.zone==Shops.TAILOR and a.tasks.is_empty()),"五只全部抵达店内"):return
	check(lead.p.distance_to(Shops.TAILOR_LANDING)<1.2,"停在店内落脚点旁")
	check(not g.fitting.active,"进门后不自动试衣")
	check(g.fitting.nearby()==2,"店内按 F 可试衣")
	calm()
	check(g.ui.current.text.contains("口袋裁缝铺") and g.ui.current.text.contains("去照镜子") and g.ui.current.text.contains("Enter 出店"),"店内提示 F 去照镜子与 Enter 出店")

	mark("店内按 F，走到镜前后自动进入试衣")
	calm()
	tap(KEY_F)
	lead=sim.actor()
	if not check(g.fitting.asked==sim.selected and not g.fitting.active,"F 记下照镜请求，先走过去"):return
	check(lead.tasks.size()==1 and lead.tasks[0].label=="照照试衣镜" and lead.tasks[0].z==Shops.TAILOR,"单人行程走向试衣镜")
	check(sim.people[1].tasks.is_empty(),"同行伙伴不跟去镜子")
	if not check(wait_fitting(),"走到镜前后自动进入试衣"):return
	if not check(is_instance_valid(g.fitting.layer) and is_instance_valid(g.fitting.body),"试衣界面挂载"):return
	check(g.fitting.shop,"店内试衣模式")
	check(g.ui.page=="" and not g.ui.visible,"进试衣收起界面")
	check(has_button_text(g.fitting.layer,"接着逛店"),"店内退出按钮是接着逛店")
	check(find_label(g.fitting.layer,"口袋裁缝铺")!=null,"店内标题")
	var status:=find_label(g.fitting.layer,"萝卜币")
	check(status!=null and status.text=="萝卜币 150 枚","店内余额标签")
	check(g.fitting.doll!=null and g.fitting.doll.visible,"样角上台")
	check(g.fitting.look==10,"进店默认试专属冬装")
	check(grid_has("草莓牛奶") and grid_has("  ·  新"),"专属未拥有标新")
	check(grid_has("薄荷松林") and grid_has("36"),"未购冬装标价")
	g.fitting.pose(.016)
	check(g.camera.fov==36. and g.camera.projection==Camera3D.PROJECTION_PERSPECTIVE,"试衣近景机位")
	check(g.held.is_empty(),"进店清空按键")
	tap(KEY_2)
	tap(KEY_1)
	check(g.fitting.who==0 and g.fitting.look==10 and not g.fitting.confirming,"切角色回到各自专属预览（镜前入口）")

	mark("试穿不扣款，Esc 取消确认并离开")
	g.fitting.show_item(7)
	check(g.fitting.look==7 and not g.fitting.owned(7),"选中未购的莓果来信")
	check(sim.people[0].look==1 and sim.bag.money==opening_balance and sim.days.ledger.owned.is_empty(),"试穿不改变穿着与账本")
	g.fitting.set_look()
	check(g.fitting.confirming and g.fitting.message.contains("买下以后"),"第一次按只确认")
	tap(KEY_ESCAPE)
	check(not g.fitting.confirming and g.fitting.message=="" and g.fitting.active,"Esc 先取消确认")
	tap(KEY_ESCAPE)
	check(not g.fitting.active,"Esc 再按离开试衣")
	views()
	check(sim.actor().zone==Shops.TAILOR,"回到店内")
	check(g.ui.visible and g.ui.page=="","界面恢复")
	check(g.confined and not g.outdoors.visible and g.scenery.background_mode==Environment.BG_COLOR,"店内场景状态恢复")
	check(sim.bag.money==opening_balance,"离开没有扣款")

	mark("Enter 单独出店，实走回街面门口")
	calm()
	tap(KEY_ENTER)
	lead=sim.actor()
	if not check(lead.tasks.size()==1 and lead.tasks[0].label=="回到裁缝铺门口" and lead.tasks[0].z==0,"Enter 下达出店行程"):return
	if not check(wait_settled(),"实走出店并停稳"):return
	check(sim.actor().zone==0,"回到街面")
	check(sim.actor().p.distance_to(Fitting.SHOP)<1.2,"停在裁缝铺门口")
	check(g.fitting.nearby()==0,"门口可进店")
	calm()
	check(g.ui.current.text.contains("口袋裁缝铺") and g.ui.current.text.contains("F 进店"),"街面提示 F 进店")
	check(sim.bag.money==opening_balance and not g.fitting.active,"出店无扣款无残留")

	mark("街面 Enter 进店；镜前 F 即进，Esc 后镜头恢复；衣架旁 F 试旧款")
	tap(KEY_ENTER)
	lead=sim.actor()
	if not check(lead.tasks.size()==1 and lead.tasks[0].z==Shops.TAILOR and lead.tasks[0].label=="逛裁缝铺","Enter 下达进店行程"):return
	if not check(wait_settled(),"实走进店并停稳"):return
	check(sim.actor().zone==Shops.TAILOR and not g.fitting.active,"Enter 进店后不自动试衣")
	sim.order(Fitting.INSIDE,Fitting.MIRROR,"走近试衣镜",false,"","",0.,true)
	check(wait_settled(),"普通行程走到镜前")
	check(sim.actor().p.distance_to(Fitting.MIRROR)<.3,"站到镜前")
	check(not g.fitting.active,"没有按 F 不自动开试衣")
	calm()
	var mirror_view:=baseline()
	tap(KEY_F)
	if not check(g.fitting.active and g.fitting.shop and g.fitting.look==10,"镜前 F 直接进试衣，默认专属"):return
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	views()
	check(not g.fitting.active and view_kept(mirror_view),"Esc 离开后镜头与场景状态恢复")
	if not check(sim.order(Shops.TAILOR,Fitting.RACK+Vector2(0,.5),"走近衣架",false,"","",0.,true) and wait_settled(),"从镜前走到衣架旁"):return
	calm()
	check(g.fitting.nearby()==2,"衣架旁在店内")
	check(g.ui.current.text.contains("翻翻衣架"),"提示 F 翻翻衣架")
	tap(KEY_F)
	if not check(g.fitting.active and g.fitting.shop and g.fitting.look==7,"衣架旁 F 试旧款莓果来信"):return

	mark("家庭旧款 0～6 全员已有，穿上不扣款")
	g.fitting.show_item(3)
	g.fitting.set_look()
	check(sim.people[0].look==3 and g.fitting.message.contains("换好啦"),"直接换上圣诞礼服")
	check(sim.bag.money==opening_balance,"旧款不扣款")
	var wear:=checkout()
	check(wear!=null and wear.text=="已经穿好啦" and wear.disabled,"穿着中按钮置灰")
	g.fitting.set_look()
	tap(KEY_F)
	check(sim.bag.money==opening_balance and sim.people[0].look==3,"重按不扣款")
	var family:=true
	for j in 7:family=family and g.fitting.owned(j) and sim.days.has_look(j,4)
	check(family,"0～6 对五只都视为已有")

	mark("试穿未购冬装：切角色不打断，确认一次只扣一次")
	g.fitting.show_item(7)
	check(not sim.days.ledger.owned.has("rose") and sim.people[0].look==3 and sim.bag.money==opening_balance,"试穿仍不改变")
	g.fitting.set_look()
	check(g.fitting.confirming,"进入待确认状态")
	check(find_button(g.fitting.layer,"再看看")!=null and find_button_starts(g.fitting.layer,"确认买下")!=null,"确认与再看看按钮")
	if not check(await press(g.fitting.layer,"再看看"),"点再看看"):return
	check(not g.fitting.confirming and g.fitting.message=="" and sim.bag.money==opening_balance,"再看看取消确认")
	g.fitting.set_look()
	g.fitting.show_friend(1)
	check(g.fitting.who==1 and g.fitting.look==7 and not g.fitting.confirming,"切角色不打断确认，沿用衣架浏览的款式")
	check(sim.bag.money==opening_balance and sim.days.ledger.owned.is_empty(),"切角色没有扣款")
	g.fitting.show_friend(0)
	try_buy(7)
	check(sim.bag.money==122 and sim.days.ledger.owned.has("rose"),"确认买下莓果来信 28 枚")
	check(sim.people[0].look==7 and g.fitting.message.contains("换好啦"),"换穿成功")
	g.fitting.set_look()
	tap(KEY_F)
	check(sim.bag.money==122,"已购后再按不再扣")
	check(grid_has("✓ 莓果来信"),"衣架标已穿")

	mark("接着逛店回店内，重进不重复扣")
	if not check(await press(g.fitting.layer,"接着逛店") and not g.fitting.active,"接着逛店离开试衣"):return
	views()
	check(sim.actor().zone==Shops.TAILOR,"接着逛店回到店内")
	tap(KEY_F)
	if not check(g.fitting.active and sim.bag.money==122 and sim.people[0].look==7,"重进保留购买，不重复扣"):return

	mark("零钱不足时拒绝购买")
	g.fitting.show_item(8)
	sim.bag.money=20
	try_buy(8)
	check(g.fitting.message.contains("枚萝卜币，咱们还差") and g.fitting.message.contains("36"),"提示缺钱金额")
	check(sim.bag.money==20 and not sim.days.ledger.owned.has("mint") and sim.people[0].look==7,"拒绝后分文未动")
	sim.bag.money=60
	try_buy(8)
	check(sim.bag.money==24 and sim.days.ledger.owned.has("mint") and sim.people[0].look==8,"补足后一次扣 36")

	mark("专属冬装锁定与解锁前后")
	var before_unlock:int=sim.bag.money
	check(not sim.days.purse.unlocked,"尚未解锁")
	g.fitting.show_item(10)
	var locked_btn:=checkout()
	check(locked_btn!=null and locked_btn.text=="圣诞午饭后开放购买","未解锁只显开放提示")
	try_buy(10)
	check(g.fitting.message.contains("圣诞午饭后就能买这件啦"),"未解锁提示文案")
	check(sim.days.purse.coins==before_unlock and sim.bag.money==before_unlock and sim.days.purse.owned==0 and sim.people[0].look==8,"未解锁不扣不换")
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	check(sim.days.purse.unlocked and sim.days.purse.coins==before_unlock and sim.bag.money==before_unlock,"圣诞午饭后解锁不改余额")
	sim.bag.money=0
	try_buy(10)
	check(g.fitting.message.contains("还差 12 枚"),"没币提示差额")
	check(sim.days.purse.coins==0 and sim.days.purse.owned==0 and sim.people[0].look==8,"没币不记账")
	sim.days.purse.coins=12
	try_buy(10)
	check(sim.bag.money==0 and sim.days.purse.coins==0 and sim.days.purse.has(0) and sim.people[0].look==10,"12 枚买下 Nobi 的专属")
	g.fitting.set_look()
	check(sim.days.purse.coins==0 and sim.days.purse.owned==1,"重复确认不再扣")

	mark("衣橱不能绕过未买（切角色与全队同款）")
	tap(KEY_ESCAPE)
	check(not g.fitting.active,"离开试衣去衣橱")
	views()
	var money_before:int=sim.bag.money
	tap(KEY_2)
	if not check(sim.selected==1 and await open_menu_page("衣橱"),"M 打开 Bobo 的衣橱"):return
	check(find_button_starts(g.ui.content,"专属冬装")==null,"未拥有的专属不出按钮")
	g.ui.try_on(10)
	check(g.ui.preview==-1 and sim.message.contains("口袋裁缝铺"),"衣橱试专属被引导去店里")
	check(sim.people[1].look==4,"未换装")
	if not check(await press(g.ui.content,"试衣间") and await press(g.ui.content,"姜饼派对"),"衣橱试衣间选择姜饼派对"):return
	check(g.ui.preview==9 and sim.message.contains("正在试穿"),"衣橱试穿姜饼派对只预览")
	check(sim.people[1].look==4 and not sim.days.ledger.owned.has("ginger") and sim.bag.money==money_before,"预览不扣款")
	check(find_button_starts(g.ui.content,"买下姜饼派对")!=null,"预览出现购买按钮")
	sim.bag.money=0
	if not check(await press(g.ui.content,"买下姜饼派对"),"衣橱点买下姜饼派对"):return
	check(sim.message.contains("枚萝卜币，咱们还差") and sim.message.contains("姜饼派对") and not sim.message.contains("ginger"),"衣橱验钱显示中文衣名")
	check(g.ui.preview==9 and sim.bag.money==0,"失败保留预览")
	sim.bag.money=150
	tap(KEY_ESCAPE)
	if not check(await page_ready(""),"关闭 Bobo 的衣橱"):return
	tap(KEY_1)
	if not check(sim.selected==0 and await open_menu_page("衣橱"),"M 打开 Nobi 的衣橱"):return
	check(find_button_starts(g.ui.content,"专属冬装")!=null,"拥有者可见专属按钮")
	check(await press(g.ui.content,"全队同款"),"全队同款按钮")
	check(sim.message.contains("每只的冬装都不一样"),"队里有人未拥有时拒绝")
	check(sim.people[1].look==4 and sim.people[3].look==2,"队员没有被换上专属")
	check(sim.people[0].look==10,"领队保持专属")
	tap(KEY_ESCAPE)
	if not check(await page_ready(""),"关闭 Nobi 的衣橱"):return

	mark("从生活进入店铺分区，走回卧室镜前")
	if not check(await open_menu_page("生活") and g.ui.daily.life_tab=="今天","M 打开生活·今天"):return
	if not check(await press(g.ui.content,"小家的日常") and await page_ready("小家的日常"),"打开小家的日常"):return
	if not check(await press(g.ui.content,"街坊") and g.ui.daily.home_tab=="街坊","切到街坊"):return
	if not check(await press(g.ui.content,"逛逛店铺") and await page_ready("出发") and g.ui.daily.area=="店铺","街坊进入出发·店铺"):return
	if not check(await press(g.ui.content,"卧室试衣间") and await page_ready("") and wait_settled(),"从店内实走回卧室"):return
	mark("卧室镜子 F 试衣，只显已有")
	calm()
	check(g.fitting.nearby()==1,"镜前可试衣")
	check(g.ui.current.text.contains("卧室试衣间") and g.ui.current.text.contains("F 试衣"),"提示 F 试衣")
	var home_view:=baseline()
	tap(KEY_F)
	if not check(g.fitting.active and not g.fitting.shop,"镜子 F 直接进卧室试衣间"):return
	check(find_label(g.fitting.layer,"卧室试衣间")!=null,"标题")
	check(has_button_text(g.fitting.layer,"回到卧室"),"退出按钮文案")
	check(find_label(g.fitting.layer,"衣架上都是已经带回家的衣服")!=null,"只显已有说明")
	check(g.fitting.look==10 and grid().size()==12 and grid_has("杏粉毛衫") and grid_has("双帽小披肩"),"Nobi 镜前 12 套，包含毛衫和圣诞装，无姜饼派对")
	check(grid_has("✓ 草莓牛奶"),"穿着中的专属带勾")
	tap(KEY_2)
	check(g.fitting.who==1 and g.fitting.look==4,"按键切到 Bobo")
	check(grid().size()==11 and grid_has("雾蓝毛衫") and grid_has("胡桃夹子礼兵"),"Bobo 镜前 11 套，无姜饼派对与专属")
	check(not grid_has("牛角扣"),"专属不上衣架")
	check(not grid_has("枚"),"衣架没有价签")
	var keep:int=g.fitting.look
	g.fitting.show_item(10)
	g.fitting.show_item(9)
	check(g.fitting.look==keep,"未拥有的选中被拒")
	g.fitting.show_item(2)
	g.fitting.set_look()
	check(not g.fitting.confirming and sim.people[1].look==2 and sim.bag.money==150,"已有旧款直接换上")
	tap(KEY_ESCAPE)
	views()
	check(view_kept(home_view),"镜头恢复卧室机位")
	check(not g.fitting.active,"卧室试衣关闭")
	if not check(await open_menu_page("出发") and await open_departure_shop(),"M 重开出发·店铺"):return
	if not check(await press(g.ui.content,"卧室试衣间") and g.fitting.active and not g.fitting.shop and await page_ready(""),"出发页按钮进卧室试衣间"):return
	tap(KEY_ESCAPE)
	check(not g.fitting.active,"再次离开")

	mark("五只各自专属冬装：街面 F 进店，按只扣币")
	if not check(sim.order(0,Fitting.SHOP,"走到裁缝铺门口") and wait_settled(),"全队走到街面门口"):return
	calm()
	check(g.fitting.nearby()==0,"门口可进店")
	tap(KEY_F)
	if not check(wait_settled() and sim.actor().zone==Shops.TAILOR,"F 进店实走到达"):return
	check(not g.fitting.active,"进店后仍未自动试衣")
	tap(KEY_F)
	if not check(wait_fitting() and g.fitting.shop,"再按 F 走到镜前自动进试衣"):return
	sim.days.purse.coins=0
	g.fitting.show_friend(1)
	try_buy(10)
	check(g.fitting.message.contains("还差 12 枚") and sim.people[1].look==2,"Bobo 没币不能穿专属")
	check(sim.days.purse.owned==1,"只有 Nobi 记账")
	sim.days.purse.coins=48
	var ok_all:=true
	for i in range(1,5):
		g.fitting.show_friend(i)
		try_buy(10)
		ok_all=ok_all and sim.days.purse.has(i) and sim.people[i].look==10
	check(ok_all,"其余四只逐一买下并换上")
	check(sim.days.purse.coins==0 and sim.bag.money==0 and sim.days.purse.owned==31,"48 枚正好扣完，五只齐")
	tap(KEY_ESCAPE)
	check(not g.fitting.active,"离开试衣")

	mark("交易结果写入存档并读回")
	var p1:="user://fitting_save_%d.cfg"%Time.get_ticks_usec()
	check(sim.save_at(p1),"存档成功")
	check(sim.read_at(p1),"读档成功")
	check(sim.days.purse.unlocked and sim.days.purse.coins==0 and sim.bag.money==0 and sim.days.purse.owned==31,"账本原样读回")
	check(sim.people.map(func(a):return a.look)==[10,10,10,10,10],"五只穿着原样读回")
	check(sim.days.ledger.owned.has("rose") and sim.days.ledger.owned.has("mint") and not sim.days.ledger.owned.has("ginger"),"家庭冬装账本原样")
	check(sim.days.has_look(7,3),"莓果来信全家可穿")
	check(not g.fitting.active,"读档后无残留试衣")
	check(g.fitting.owned(10),"读档后试衣数据可用")
	check(sim.nav.allows(Shops.TAILOR,Shops.TAILOR_LANDING),"读档后仍可走进裁缝铺")

	mark("存档防线：未拥有的穿着不能通过存档绕过")
	sim.people[3].look=9
	var p2:="user://fitting_bad_look_%d.cfg"%Time.get_ticks_usec()
	check(sim.save_at(p2) and not sim.read_at(p2),"未购冬装上身的档被拒绝")
	check(sim.people[3].look==9,"拒绝后现场未变")
	sim.people[3].look=10
	sim.days.purse.owned=15
	var p3:="user://fitting_bad_purse_%d.cfg"%Time.get_ticks_usec()
	check(sim.save_at(p3) and not sim.read_at(p3),"抹掉已购专属后，穿着越界的档被拒绝")
	check(sim.days.purse.owned==15,"拒绝后账本未变")
	sim.days.favorite=[0,0,0,0,10]
	var p4:="user://fitting_bad_fav_%d.cfg"%Time.get_ticks_usec()
	check(sim.save_at(p4) and not sim.read_at(p4),"替未买伙伴收藏专属被拒绝")
	sim.days.favorite=[]
	sim.days.purse.owned=31
	var p5:="user://fitting_good_%d.cfg"%Time.get_ticks_usec()
	check(sim.save_at(p5) and sim.read_at(p5),"修正后同结构可读")

	mark("收尾状态")
	check(not g.fitting.active and g.ui.page=="" and not g.confirming_save(),"无残留模态")
	check(sim.bag.money==0 and sim.days.purse.coins==0 and sim.days.purse.owned==31,"五套专属冬装购齐，共用余额为零")
