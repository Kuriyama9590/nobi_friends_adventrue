extends SceneTree
## 雪灯街坊 23家门前「本店外带」+ 柜台镜头 + 同桌「一起享用」+ 触控可达UI 回归（独立QA GLM，只读被测实现）。
##
## 2026-12-23 新契约：商户 6..28 共 23 家；19 灯下大排档只有街上露天五席（无室内、Enter 不进店）；
## 五人桌仅 Shops.has_table=={8,10,11,14,18,19,21,24,28}，席间分享只认 shop_catalog.gd 的 SERVED。
##
## 覆盖（真实按键 F/G/Enter/Esc + 采买页按钮回调）：
## - 全23家店门（zone 6..28，含 19 街面）按 F：开本店外带（ui.shop==cashier(z)）；
##   加号(meta "product")只改购物车不扣款，「确认下单」(ui.orders.checkout)整单一次结算，
##   同单两件只收两份钱、入包、不进屋（zone 保持 0、无行程）；
##   无座店采买页不得出现入座/堂食签，有桌店必须有入座签（键 G 之外的鼠标/触控入口）；
## - 旧三处采购只作导航，远程点单与离店后提交都应被拒绝；
## - Enter：花舍门前照常进店；大排档门前 Enter 不得进店（严格反例）；
## - 柜台 F：镜头调整、店员在画面左侧、货架菜单在画面右侧；Esc 关页且镜头还原；
## - 柜台脸证据链：cheek 人脸纹理判据（material∈[64,96)）+ .scn 真实实例变换实测 + scene.json 脸行交叉；
##   反例保留：暖白体积判据指向的圆尾巴行、不经实例变换的基网格顶点盒；吊灯不得遮挡柜台视线；
## - 堂食店（月兔堂）入座（G）后 F：「一起享用」列表只含本店 SERVED；按背包实物分享：
##   每次点击精确消耗一份、不重复扣、不扣款、不吃花束/胡萝卜等非 SERVED 品；无食时按钮隐藏；
## - 大排档露天席：F 点单（即时外带）→ G 五席（art.table_zone==0）→ 席间 F 点单/分享 → G 离席；
## - 无座店（花舍/田野集）：键 G 与采买页签都不得入座，买走不摆桌；
## - 退席（G）清空餐席、Esc 关店还原。触屏事件矩阵由 snow_phone.gd 独立覆盖。
##
## 默认无头静音运行。真实渲染只在不可见的隔离桌面上复核。
## APPDATA 必须指向隔离目录（启动即断言，禁真实存档，本工具不写存档）。
## 命令（仓库根目录 PowerShell，2026-12-23 柜台脸复核轮；不依赖本机烘焙缓存，
## district.scn 已入库即可复跑，scene.json 缺席时交叉项标未测，可用
## pwsh -NoProfile -File tools/build_snow_street.ps1 -Geometry 重建对照数据）：
##   New-Item -ItemType Directory -Force game/builds/verify/evening23/face/appdata | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/evening23/face/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_menu_dining.gd `
##     --quit-after 2000 --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/face').Path 'menu-dining-run.log')

const Sim = preload("res://snow_street/life_state.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
const Catalog = preload("res://snow_street/shop_catalog.gd")

const DT := 0.05
const FLOWER_SHOP := 23
const DINER := 19
const TASTE_SHOP := 8
const NO_TABLE_SHOPS := [6, 16]
const SIT_CHIPS := ["去窗边坐一坐", "一起起身", "堂食", "取餐后入座"]

var app: Node
var sim
var ui
var checks := 0
var errors := 0
var fails: Array = []
var pendings: Array = []
var phase := "init"
var terrace_pend_done := false


func _initialize() -> void:
	var appdata := OS.get_environment("APPDATA")
	if not appdata.to_lower().contains("verify"):
		printerr("ABORT: APPDATA 未指向隔离目录，拒绝运行以保护真实存档: ", appdata)
		quit(1)
		return
	run.call_deferred()


func pa(p: Vector2) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]


func ok(cond: bool, category: String, label: String, data: Variant = null) -> bool:
	checks += 1
	if cond:
		return true
	errors += 1
	var entry := {"cat": category, "phase": phase, "label": label, "data": data}
	if fails.size() < 200:
		fails.append(entry)
	print("FAIL [", category, "] ", phase, " | ", label, " | ", data)
	return false


func pend(label: String, data: Variant = null) -> void:
	pendings.append({"label": label, "phase": phase, "data": data})
	print("PENDING ", phase, " | ", label, " | ", data)


# ---------------- 驱动 ----------------

func tap(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	e.echo = false
	app._unhandled_input(e)
	e = InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = false
	app._unhandled_input(e)


func idle() -> bool:
	for a in sim.people:
		if not a.tasks.is_empty() or bool(a.moving) or bool(a.waiting) or str(a.busy) != "":
			return false
	return true


func settle(max_s: float) -> void:
	release()
	var stable := 0
	for n in int(max_s / DT):
		app._process(DT)
		if idle():
			stable += 1
			if stable >= 6:
				break
		else:
			stable = 0
	for k in 12:
		app._process(DT)


func release() -> void:
	app.held.clear()


func place(zone: int, p: Vector2) -> void:
	release()
	if ui.page != "":
		ui.show_page("")
	if ui.expanded:
		ui.toggle_menu()
	app.held.clear()
	app.north.active = ""
	app.yaw = 0.0
	app.bird = false
	app.oblique = false
	app.height_m = app.OPEN_HEIGHT
	app.distance = app.OPEN_REACH
	sim.pace = 1.0
	sim.story = 0.0
	sim.meeting = false
	sim.manual = false
	sim.history.clear()
	sim.flash_until = 0.0
	sim.minutes = 830.0
	sim.selected = 0
	sim.teams = [[0, 1, 2, 3, 4]]
	for j in 5:
		sim.clear(j)
		sim.people[j].p = sim.position_for(zone, p, j)
		sim.people[j].zone = zone
		sim.people[j].moving = false
		sim.people[j].waiting = false
	sim.bag.money = 2000
	app._update_view()
	for k in 40:
		app._process(DT)


# ---------------- UI 探测 ----------------

func collect_buttons(node: Node, out: Array) -> void:
	if node is BaseButton:
		out.append(node)
	for c in node.get_children():
		collect_buttons(c, out)


func buttons() -> Array:
	var out: Array = []
	if ui is Node:
		collect_buttons(ui, out)
	return out


func collect_labels(node: Node, out: Array) -> void:
	if node is Label:
		out.append(node)
	for c in node.get_children():
		collect_labels(c, out)


func labels() -> Array:
	var out: Array = []
	if ui is Node:
		collect_labels(ui, out)
	return out


func find_btn(prefix: String) -> BaseButton:
	for b in buttons():
		if str(b.text).begins_with(prefix):
			return b
	return null


func has_btn(prefix: String) -> bool:
	return find_btn(prefix) != null


func sit_chip() -> String:
	for b in buttons():
		if str(b.text) in SIT_CHIPS:
			return str(b.text)
	return ""


func close_page() -> void:
	for k in 3:
		if ui.page == "" and not ui.expanded:
			break
		tap(KEY_ESCAPE)
	if ui.page != "":
		ui.show_page("")
	if ui.expanded:
		ui.toggle_menu()
	ok(ui.page == "" and not ui.expanded, "page_close", "页面/菜单未还原", {"page": ui.page})


func bag_snapshot() -> Dictionary:
	var items := {}
	for i in 6:  # 0..4 随身包 + 5 公共包（分食来源；冰箱6/餐桌7不计）
		var m: Dictionary = {}
		for name in sim.bag.items(i):
			m[str(name)] = int(sim.bag.items(i)[name])
		items[i] = m
	return {"money": int(sim.bag.money), "items": items}


func total_food(snap: Dictionary) -> int:
	var n := 0
	for i in 6:
		for name in snap.items[i]:
			if Catalog.is_food(name):
				n += int(snap.items[i][name])
	return n


func item_total(snap: Dictionary, name: String) -> int:
	var n := 0
	for i in 6:
		n += int(snap.items[i].get(name, 0))
	return n


func bag_add(who: int, item: String, shop: String, want: int) -> void:
	if not Catalog.sells(shop, item):
		pend("bag_fixture_source", {"shop": shop, "item": item, "sells": false})
		return
	var guard := 0
	while int(sim.bag.items(who).get(item, 0)) < want and guard < 6:
		guard += 1
		if not sim.bag.buy(who, item, shop):
			pend("bag_fixture_buy", {"item": item, "error": sim.bag.error, "money": int(sim.bag.money)})
			return


## 两次快照逐盒逐名差值（跨盒同名合并），用于「精确一份」核对
func item_deltas(a: Dictionary, b: Dictionary) -> Dictionary:
	var d := {}
	for i in 6:
		for name in a.items[i]:
			var delta: int = int(b.items[i].get(name, 0)) - int(a.items[i][name])
			if delta != 0:
				d[str(name)] = int(d.get(str(name), 0)) + delta
	return d


func wait_s(sec: float) -> void:
	for k in int(sec / DT):
		app._process(DT)


func art_ready() -> bool:
	return app.art.has_method("ready_to_share") and bool(app.art.ready_to_share(sim.selected))


## 按商品定位加号（order_sheet 的 ＋ chip 带 meta "product"；− 为减号需排除）
func find_plus(item: String) -> BaseButton:
	var fallback: BaseButton = null
	for b in buttons():
		if str(b.get_meta("product", "")) == item:
			if str(b.text) in ["＋", "+"]:
				return b
			if fallback == null and str(b.text) != "−":
				fallback = b
	return fallback


## 按商品定位「一起享用」行
func find_share(item: String) -> BaseButton:
	for b in buttons():
		var t := str(b.text)
		if t.begins_with("一起享用") and (item == "" or t.contains(item)):
			return b
	return null


func cam_metric(a: Dictionary, b: Dictionary) -> float:
	var d: float = (a.pos as Vector3).distance_to(b.pos)
	var fwd_a: Vector3 = -(a.basis as Basis).z
	var fwd_b: Vector3 = -(b.basis as Basis).z
	return d + 2.0 * (1.0 - clampf(fwd_a.dot(fwd_b), -1.0, 1.0))


func cam_snapshot() -> Dictionary:
	return {"pos": app.camera.global_position, "basis": app.camera.global_transform.basis}


func room_clerk(zone: int) -> Node3D:
	var stores: Node = app.art.stores
	var room: Node = stores.get_node_or_null("Room%d" % zone)
	if room == null:
		return null
	return room.get_node_or_null("Clerk") as Node3D


# ---------------- 场景 ----------------

func run() -> void:
	app = load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.tick(0.0)
	sim = app.sim
	ui = app.ui
	print("RUN snow_menu_dining shop=", Shops.cashier(FLOWER_SHOP))

	street_takeout()
	order_distance()
	enter_and_block()
	entrance_lamps()
	counter_camera()
	served_share()
	terrace_share()
	no_table_keys()
	print("DONE checks=", checks, " errors=", errors, " pending=", pendings.size())
	print("SUMMARY ", JSON.stringify({"checks": checks, "errors": errors, "fails": fails, "pending": pendings}))
	app.queue_free()
	await process_frame
	quit(1 if errors > 0 else 0)


## A. 全23家店门（zone 6..28，含 19 街面）F 外带（购物车点单）：加号只改购物车不扣款，
## 「确认下单」整单一次结算；同单两件只收两份钱（charge==priceA+priceB）；不进屋；
## 坐席入口只属于有桌店的页签（鼠标/触控可达 UI 的严格核对）
func street_takeout() -> void:
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		phase = "street_F_%d" % z
		var shop := Shops.cashier(z)
		var stock: Array = Catalog.items(shop).keys()
		var item: String = stock[0]
		var price := Catalog.price(shop, item)
		var item2: String = stock[1] if stock.size() > 1 else ""
		var price2: int = Catalog.price(shop, item2) if item2 != "" else 0
		place(0, Shops.street(z))
		if z == DINER:
			# 大排档门点只提供露天点单，不得提示 Enter 进店
			var act := Shops.action(0, sim.actor().p)
			ok(act.contains("F 点单") and not act.contains("Enter"), "diner_prompt",
				"大排档门点只应有露天点单提示", {"action": act})
		var bal := int(sim.bag.money)
		tap(KEY_F)
		ok(ui.page == "采买", "takeout_page", "门前F应开采买/外带页", {"zone": z, "page": ui.page})
		ok(ui.shop == shop, "takeout_shop", "门前F应开本店外带", {"zone": z, "shop": ui.shop, "want": shop})
		# 坐席入口核对：无座店（含 19 街面）不得出现任何入座/堂食签
		var chip := sit_chip()
		if not Shops.has_table(z) or int(sim.actor().zone) == 0:
			ok(chip == "", "no_sit_chip", "无座店/街面外带页不应出现坐席或堂食入口", {"zone": z, "chip": chip})
		else:
			ok(chip == "去窗边坐一坐", "sit_chip_present", "有桌店采买页应提供入座入口", {"zone": z, "chip": chip})
		var owned := int(sim.bag.items(sim.selected).get(item, 0))
		var owned2: int = int(sim.bag.items(sim.selected).get(item2, 0)) if item2 != "" else 0
		# 加号只改购物车：两件各加一份，金额不得变动
		var plus := find_plus(item)
		if plus == null:
			pend("takeout_plus_missing", {"zone": z, "item": item, "page": ui.page})
			close_page()
			continue
		plus.emit_signal("pressed")
		if item2 != "":
			var plus2 := find_plus(item2)
			if plus2 != null:
				plus2.emit_signal("pressed")
		var want_qty := 2 if item2 != "" else 1
		var charge := price + price2
		ok(int(ui.orders.count()) == want_qty and int(ui.orders.money()) == charge,
			"cart_only", "加号只应改购物车份数与合计",
			{"zone": z, "count": int(ui.orders.count()), "sum": int(ui.orders.money()), "want": charge})
		ok(int(sim.bag.money) == bal, "cart_no_pay", "加号阶段不得扣款",
			{"zone": z, "money": int(sim.bag.money), "want": bal})
		# 确认下单才结算：同单两件只收两份钱
		var checkout: BaseButton = ui.orders.checkout
		if checkout == null:
			pend("checkout_missing", {"zone": z})
			close_page()
			continue
		checkout.emit_signal("pressed")
		var now := int(sim.bag.money)
		ok(bal - now == charge, "takeout_instant_pay", "确认下单应整单一次只收两份钱",
			{"zone": z, "before": bal, "after": now, "charge": charge})
		ok(int(sim.bag.items(sim.selected).get(item, 0)) == owned + 1, "takeout_into_bag",
			"外带商品应直接入包", {"zone": z, "item": item, "owned": owned})
		if item2 != "":
			ok(int(sim.bag.items(sim.selected).get(item2, 0)) == owned2 + 1, "takeout_into_bag",
				"同单第二件应入包", {"zone": z, "item": item2, "owned": owned2})
		ok(int(ui.orders.count()) == 0, "cart_cleared", "结算后购物车应清空",
			{"zone": z, "count": int(ui.orders.count())})
		settle(10.0)
		var a = sim.actor()
		var door := Shops.street(z)
		ok(int(a.zone) == 0 and a.tasks.is_empty() and (a.p as Vector2).distance_to(door) < 2.0,
			"takeout_no_enter", "外带点单不得进屋",
			{"zone": z, "at": int(a.zone), "tasks": a.tasks.size(), "p": pa(a.p), "door": pa(door)})
		close_page()


## B. 远程点单与失效购物车
func order_distance() -> void:
	phase = "order_distance"
	for zone in [0,1,4,5]:
		place(zone, {0:Vector2(10,23),1:Vector2(14,12.4),4:Vector2(-49,-63),5:Vector2(-49,-63)}[zone])
		var money := int(sim.bag.money)
		ui.show_page("采买")
		ok(ui.page != "采买" and ui.local_counter()=="", "no_remote", "远离柜台不展示点单页", {"zone":zone})
		for label in ["便利店","商店街","奶茶店"]:
			var item:String=Catalog.items(label).keys()[0]
			ui.purchase(item,label)
		ok(sim.actor().tasks.is_empty() and sim.bag.money==money,"no_order","拒绝远程扣款和跑腿任务",{"zone":zone})
		close_page()
	for change_person in [true,false]:
		place(0,Shops.street(28))
		tap(KEY_F)
		var money := int(sim.bag.money)
		ui.orders.change(ui,"鹿角奶茶",1)
		ok(ui.orders.count()==1,"cart","门前可以选购",{})
		if change_person:sim.selected=1
		else:sim.actor().p=Vector2(10,23)
		ui.orders.submit(ui)
		ok(sim.bag.money==money and sim.actor().tasks.is_empty(),"stale","换人、离开不能结算旧单",{})
		ui.render()
		ui.rebuild()
		ok(ui.orders.count()==0,"clear","旧单清空",{})
		close_page()


## C. Enter 进出：花舍照常进店；大排档门前 Enter 不得进店（严格反例）
func enter_and_block() -> void:
	phase = "enter_shop"
	place(0, Shops.street(FLOWER_SHOP))
	tap(KEY_ENTER)
	settle(16.0)
	ok(int(sim.actor().zone) == FLOWER_SHOP, "enter_enters", "门前Enter仍应进店",
		{"zone": int(sim.actor().zone), "want": FLOWER_SHOP})
	phase = "diner_enter_blocked"
	place(0, Shops.street(DINER))
	tap(KEY_ENTER)
	settle(12.0)
	var zones: Array = []
	var zero_only := true
	for j in 5:
		zones.append(int(sim.people[j].zone))
		if int(sim.people[j].zone) != 0:
			zero_only = false
	ok(zero_only, "diner_no_enter", "大排档门前 Enter 后五只必须仍在街上（无室内可进）",
		{"zones": zones, "tasks": int(sim.actor().tasks.size())})
	ok(sim.actor().tasks.is_empty(), "diner_no_task", "大排档门前 Enter 不得排队进店行程",
		{"tasks": int(sim.actor().tasks.size())})


## 进门时的吊灯与点单近景处于不同视线上，分别检查两种机位。
func entrance_lamps() -> void:
	if not bake_is_new():
		pend("旧场景没有新版店员，进门镜头待测", {})
		return
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		if not Shops.interior(z):
			continue
		phase = "entrance_%d" % z
		place(z, Shops.landing(z))
		var clerk := room_clerk(z)
		var face := {}
		if not ok(clerk != null and clerk.is_visible_in_tree() and clerk_face_measure(clerk, face),
				"arrival_clerk", "营业时进店应可找到店员面部", face):
			continue
		if not face.has("eye_world_aabb"):
			pend("arrival_eyes_unmeasurable：进门时无法定位眼区", {"zone": z})
			continue
		var lamps := check_lamp_occlusion(portrait_targets(face))
		ok(lamps.lamps > 0 and lamps.blocks.is_empty(), "arrival_lamps",
			"保留室内吊灯，避开进门望向店员脸部的视线", lamps)


## D. 柜台 F：镜头调整、店员居左、菜单居右；Esc 还原
func counter_camera() -> void:
	phase = "counter_F"
	place(FLOWER_SHOP, Shops.checkout(FLOWER_SHOP))
	var cam0 := cam_snapshot()
	tap(KEY_F)
	ok(ui.page == "采买" and ui.shop == Shops.cashier(FLOWER_SHOP), "counter_page",
		"柜台F应开本店采买页", {"page": ui.page, "shop": ui.shop})
	var texts: Array = []
	for b in buttons():
		texts.append(str(b.text).left(14))
	ok(find_plus("小盆栽") != null and find_plus("琉璃花插") != null, "counter_menu",
		"柜台F应显示货架菜单（商品加号可定位）",
		{"page": ui.page, "btns": buttons().size(), "texts": texts.slice(0, 40)})
	var half_w: float = app.get_viewport().get_visible_rect().size.x * 0.5
	var crect: Rect2 = (ui.content as Control).get_global_rect()
	ok(crect.get_center().x > half_w, "menu_right", "柜台取景菜单面板应在画面右侧",
		{"center_x": snappedf(crect.get_center().x, 0.1), "half": snappedf(half_w, 0.1)})
	for k in 30:
		app._process(DT)
	var cam1 := cam_snapshot()
	ok(cam_metric(cam0, cam1) > 0.25, "counter_camera_moves", "柜台F镜头应调整取景",
		{"delta": snappedf(cam_metric(cam0, cam1), 0.01)})
	var clerk := room_clerk(FLOWER_SHOP)
	var bake_new := bake_is_new()
	print("BAKE new=", bake_new, " clerk=", clerk != null)
	if not bake_new:
		# 旧烘焙：店员未按新柜台重排，固定坐标判据已移除，脸部落点待正式烘焙后终验
		pend("district.scn 无 Room6/Clerk/Sleeves 新烘焙标记：店员网格未重排，脸在左/无遮挡判据按 Clerk 实际网格计算，待正式烘焙后终验",
			{"clerk": clerk != null, "clerk_children": (node_child_names(clerk) if clerk else [])})
	elif clerk == null:
		ok(false, "clerk_missing", "新版烘焙 Room%d 店内应有 Clerk" % FLOWER_SHOP, {})
	else:
		measure_counter_face(clerk)
	tap(KEY_ESCAPE)
	ok(ui.page == "", "counter_esc_page", "Esc应关闭柜台页面", {"page": ui.page})
	for k in 40:
		app._process(DT)
	ok(cam_metric(cam0, cam_snapshot()) < 0.4, "camera_restored", "Esc后镜头应还原",
		{"delta": snappedf(cam_metric(cam0, cam_snapshot()), 0.01)})


## 柜台店员脸部测量（2026-12-23 复核版）。证据全部来自数据，无写死坐标。
## 旧实现两处已证实的缺陷在此移除：
## 1) 旧 is_face_row 用「暖白最大体积」选脸，实际选中的是 动物街坊.js resident06 的圆尾巴
##    （ball，'#fff4df'→'j#' tag=21，本地 z=-.403*k≈-.258<0）。现行判据改用 town.gdshader 的
##    人脸图集分支：material=round(INSTANCE_CUSTOM.a)∈[64,96)（streetPaint06 把 '@'+(32+kind)
##    编成 tag=64+kind，Clerk 层只有 cheek 脸行携带该标识）；旧判据保留为反例探测器。
## 2) 旧实现把批网格「基顶点」直接当店员本地数据与脸盒比对；基顶点在基网格系
##    坐标，必须先应用实例矩阵。
## 证据链：
## - .scn 侧：Room23/Clerk 子树逐实例 custom_data.a 选脸，网格顶点 AABB 经真实实例变换展开；
## - scene.json 侧（本机缓存，gitignore，缺席不阻塞 .scn 单独复核）：
##   Shops/Room23/Clerk 行 [mesh,x,y,z,sx,sy,sz,r,g,b,tag,ry,rx] 中 tag∈[64,96) 为脸行，
##   其 shape 基网格 AABB 经 pos/ry/rx/scale 展开为脸盒；
## - 交叉：两份脸盒在店员本地系的中心和尺寸一致，且两侧基网格顶点盒一致；
## - 反例：暖白体积最大行（尾巴）不得入选；基网格盒与实测脸盒必须明显错位。
## 功能断言：脸与朝前眼区（town.gdshader 在 local.z>0.03 前脸带投射五官，villagerInk06
## 眼睛位于 |x|≤.5、|y|≤.3 的前脸中央）在画面左半、视锥内、不背后，脸朝向镜头；
## 柜台镜头到脸/眼区的视线不得穿过任何可见吊灯（吊灯几何同通道实测）。
## 无头说明：实例矩阵与网格顶点数组是 CPU 侧数据，无头可读；pack_snow_street.gd 在打包时
## 已拒绝保存退化矩阵。若实测遇到无人脸实例/矩阵退化/网格不可读，如实 pend 报未测，不判过。
var bake_json := "res://builds/verify".path_join("street-bake/scene.json")
const FACE_REGION_TOL := 0.025  ## scene.json 脸盒与实测脸盒交叉时的烘焙容差
const FACE_TAG_LO := 64.0  ## town.gdshader 人脸图集分支下界（material=round(custom_data.a)）
const FACE_TAG_HI := 96.0  ## 人脸图集分支上界

var bake_data := {}
var bake_ok := false
var bake_tried := false


## 解析并缓存 scene.json（整文件只解析一次）。不存在或不可解析返回 false。
func bake_scene() -> bool:
	if not bake_tried:
		bake_tried = true
		if FileAccess.file_exists(bake_json):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(bake_json))
			if data is Dictionary:
				bake_data = data
				bake_ok = true
	return bake_ok


## 读取 scene.json 的 Shops/Room23/Clerk 层（实例行 [mesh,x,y,z,sx,sy,sz,r,g,b,tag,ry,rx]）
func bake_clerk_rows() -> Array:
	if not bake_scene():
		return []
	var rows: Variant = bake_data.get("layers", {}).get("Shops/Room%d/Clerk" % FLOWER_SHOP, [])
	return rows if rows is Array else []


## 【反例探测器，非现行判据】旧实现的「暖白最大体积选脸」：在本烘焙里选中的是
## resident06 的圆尾巴（'#fff4df'→'j#'，tag=21，本地 z=-.403*k<0）。
## 保留它以持续证明现行 cheek 纹理判据（tag∈[64,96)）与它分歧。
func is_face_row(row: Array) -> bool:
	if row.size() < 10:
		return false
	var r := float(row[7])
	var g := float(row[8])
	var b := float(row[9])
	return r > 0.9 and g > 0.85 and b > 0.72 and r >= g and g >= b


## 旧判据用的烘焙盒 → 含 ry/rx 旋转展开的单位盒（Clerk 本地系）
func bake_box(row: Array) -> AABB:
	var pos := Vector3(float(row[1]), float(row[2]), float(row[3]))
	var basis := Basis(Vector3.UP, float(row[11])) * Basis(Vector3.RIGHT, float(row[12]))
	var half := Vector3(float(row[4]), float(row[5]), float(row[6])) * 0.5
	var aabb := AABB(pos, Vector3.ZERO)
	for cx in [-1.0, 1.0]:
		for cy in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				aabb = aabb.expand(pos + basis * (half * Vector3(cx, cy, cz)))
	return aabb


## scene.json meshes[shape] 的基网格 AABB（顶点按 6 浮点一步长 [x,y,z,nx,ny,nz]）
func bake_mesh_aabb(shape: String) -> AABB:
	var meshes: Dictionary = bake_data.get("meshes", {})
	if not meshes.has(shape):
		return AABB()
	var src: Array = meshes[shape]
	if src.size() < 6:
		return AABB()
	var aabb := AABB(Vector3(float(src[0]), float(src[1]), float(src[2])), Vector3.ZERO)
	for i in range(6, src.size(), 6):
		aabb = aabb.expand(Vector3(float(src[i]), float(src[i + 1]), float(src[i + 2])))
	return aabb


## scene.json 脸行的真实网格盒：基网格 AABB 经 pos/ry/rx/scale 精确展开（Clerk 本地系）
func bake_oriented_box(row: Array, mesh_aabb: AABB) -> AABB:
	var pos := Vector3(float(row[1]), float(row[2]), float(row[3]))
	var basis := Basis(Vector3.UP, float(row[11])) * Basis(Vector3.RIGHT, float(row[12])) \
			* Basis.from_scale(Vector3(float(row[4]), float(row[5]), float(row[6])))
	return Transform3D(basis, pos) * mesh_aabb


## scene.json 侧脸证据（本机缓存，缺席返回 false，由调用方显式标未测）：
## 脸行=tag∈[64,96)；反例行=is_face_row 暖白体积最大者（尾巴）；脸盒=bake_oriented_box。
func bake_face_evidence(out: Dictionary) -> bool:
	if not bake_scene():
		return false
	var rows := bake_clerk_rows()
	if rows.is_empty():
		return false
	var face_rows: Array = []
	var legacy: Array = []
	var legacy_vol := 0.0
	for row in rows:
		if not row is Array or row.size() < 13:
			continue
		var tag := roundf(row[10])
		if tag >= FACE_TAG_LO and tag < FACE_TAG_HI:
			face_rows.append(row)
		if is_face_row(row):
			var vol := bake_box(row).get_volume()
			if vol > legacy_vol:
				legacy_vol = vol
				legacy = row
	out["face_rows"] = face_rows
	out["legacy_row"] = legacy
	if face_rows.size() == 1:
		var row: Array = face_rows[0]
		# JSON 解码把 50 读作 50.0，网格字典使用十进制整数键。
		var mesh_aabb := bake_mesh_aabb(str(int(row[0])))
		if mesh_aabb.size.length() > 0.0:
			out["row_mesh_aabb"] = mesh_aabb
			out["row_box"] = bake_oriented_box(row, mesh_aabb)
	return true


## 基网格顶点证据：整体 AABB + 前脸带 AABB（town.gdshader 以 local.z>0.03 投射五官；
## villagerInk06 的眼睛落在 |x|≤.5、|y|≤.3 的前脸中央，嘴部 y 带不在其内）。
func mesh_evidence(mesh: Mesh, cache: Dictionary) -> Dictionary:
	if cache.has(mesh):
		return cache[mesh]
	var aabb := AABB()
	var has := false
	var eye := AABB()
	var eye_has := false
	var forehead := Vector3.ZERO
	var highest := -INF
	var verts := 0
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		if arrays.is_empty() or arrays.size() <= Mesh.ARRAY_VERTEX or arrays[Mesh.ARRAY_VERTEX] == null:
			continue
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		verts += points.size()
		for v in points:
			# 在基网格朝前上方的支撑点取额头表面，随店员转头一起变换。
			var score := v.z + .75 * v.y
			if score > highest:
				highest = score
				forehead = v
			if has:
				aabb = aabb.expand(v)
			else:
				aabb = AABB(v, Vector3.ZERO)
				has = true
			if v.z > 0.03 and absf(v.x) <= 0.5 and absf(v.y) <= 0.3:
				if eye_has:
					eye = eye.expand(v)
				else:
					eye = AABB(v, Vector3.ZERO)
					eye_has = true
	var md := {}
	if has:
		md = {"aabb": aabb, "eye_aabb": eye, "eye_has": eye_has, "forehead": forehead, "verts": verts}
	cache[mesh] = md
	return md


## Godot 4.8 无头环境的逐实例 getter 会返回单位矩阵和默认颜色。
## 直接读 .scn 保存的 MultiMesh 缓冲。每实例 3 行仿射矩阵，随后是可选的颜色和自定义数据。
func instance_data(mm: MultiMesh) -> Array:
	var result := []
	var stride := 12 + 4 * (int(mm.use_colors) + int(mm.use_custom_data))
	var raw := mm.buffer
	if mm.transform_format != MultiMesh.TRANSFORM_3D or raw.size() != stride * mm.instance_count:
		ok(false, "multi_mesh_layout", "批网格格式与实例缓冲长度不符", {"count": mm.instance_count, "floats": raw.size()})
		return result
	var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	for i in count:
		var j := i * stride
		var xf := Transform3D(
			Vector3(raw[j], raw[j+4], raw[j+8]),
			Vector3(raw[j+1], raw[j+5], raw[j+9]),
			Vector3(raw[j+2], raw[j+6], raw[j+10]),
			Vector3(raw[j+3], raw[j+7], raw[j+11]))
		var tag := roundi(raw[j+stride-1]) if mm.use_custom_data else -1
		result.append({"xf": xf, "tag": tag})
	return result


## 一盏灯的灯罩与吊绳相隔很远。包围盒只做粗筛，视线穿过三角面才算挡住。
func lamp_blocks(mesh: Mesh, xf: Transform3D, eye: Vector3, target: Vector3) -> bool:
	if mesh == null or is_zero_approx(xf.basis.determinant()):
		return false
	var inv := xf.affine_inverse()
	var a := inv * eye
	var b := inv * target
	if mesh.get_aabb().intersects_segment(a, b) == null:
		return false
	var vertices := mesh.get_faces()
	for k in range(0, vertices.size(), 3):
		if Geometry3D.segment_intersects_triangle(a, b, vertices[k], vertices[k+1], vertices[k+2]) != null:
			return true
	return false


## .scn 侧人脸实测：Room<Clerk> 子树里 material=round(custom_data.a)∈[64,96) 的实例为脸
## （town.gdshader 的 portraits 分支），网格顶点盒逐实例经真实变换展开后合并。
## 返回 false 时 out["reason"] 说明原因（无人脸实例/矩阵退化/网格不可读），调用方报未测。
func clerk_face_measure(clerk: Node3D, out: Dictionary) -> bool:
	var cache := {}
	var face := AABB()
	var local_face := AABB()
	var face_has := false
	var eye := AABB()
	var eye_has := false
	var forward := Vector3.ZERO
	var instances := 0
	var degenerate := false
	var to_local: Transform3D = clerk.global_transform.affine_inverse()
	var tag_stats := {}  ## Clerk 子树全部实例的 material 直方图（失败时的证据）
	var mmi_names: Array = []
	var stack: Array = [clerk]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm != null and mm.mesh != null and mm.instance_count > 0 and mm.transform_format == MultiMesh.TRANSFORM_3D:
				mmi_names.append(str(mmi.name))
				var md: Dictionary = mesh_evidence(mm.mesh, cache)
				if md.is_empty():
					out["reason"] = "mesh_arrays_unreadable"
					return false
				for item in instance_data(mm):
					var tag: int = item.tag
					var key := str(int(tag))
					tag_stats[key] = int(tag_stats.get(key, 0)) + 1
					if tag < FACE_TAG_LO or tag >= FACE_TAG_HI:
						continue
					var xf: Transform3D = mmi.global_transform * item.xf
					if xf.basis.determinant() == 0.0:
						degenerate = true
						continue
					var box: AABB = xf * md["aabb"]
					# 先回到店员坐标系再算包围盒，避免世界坐标系旋转后把盒子扩大。
					var local_box: AABB = to_local * xf * md["aabb"]
					if face_has:
						face = face.merge(box)
						local_face = local_face.merge(local_box)
					else:
						face = box
						local_face = local_box
						face_has = true
						out["mesh_aabb"] = md["aabb"]
						out["mesh_verts"] = int(md["verts"])
						out["forehead"] = xf * md.forehead
					if bool(md["eye_has"]):
						var eye_box: AABB = xf * md["eye_aabb"]
						if eye_has:
							eye = eye.merge(eye_box)
						else:
							eye = eye_box
							eye_has = true
					forward = xf.basis * Vector3(0, 0, 1)
					out["instance_local_origin"] = pa3(to_local * xf.origin)
					instances += 1
		for c in n.get_children():
			stack.append(c)
	if degenerate:
		out["reason"] = "instance_matrix_degenerate"
		return false
	if not face_has:
		out["reason"] = "no_portrait_instances"
		out["tag_stats"] = tag_stats
		out["mmi_names"] = mmi_names
		return false
	out["source"] = "portrait_instances"
	out["instances"] = instances
	out["tag_stats"] = tag_stats
	out["face_world_aabb"] = face
	out["clerk_local_aabb"] = local_face
	out["forward"] = (forward as Vector3).normalized()
	if eye_has:
		out["eye_world_aabb"] = eye
	return true


## 琉璃花房进门处随店员动作可能只遮住额头或一侧眼角。
func portrait_targets(face: Dictionary) -> Array[Vector3]:
	var targets: Array[Vector3] = [(face.face_world_aabb as AABB).get_center(), face.forehead]
	if face.has("eye_world_aabb"):
		var eyes: AABB = face.eye_world_aabb
		targets.append(eyes.get_center())
		for corner in 8:
			targets.append(eyes.get_endpoint(corner))
	return targets


## 按当前房间和镜头检查挂灯，忽略因遮挡已让开的灯。
func check_lamp_occlusion(targets: Array) -> Dictionary:
	var lamps := 0
	var blocks: Array = []
	var room: Node3D = app.art.current_room
	var eye: Vector3 = app.camera.global_position
	for lamp in room.get_node("Pendants").get_children():
		if not lamp.is_visible_in_tree():
			continue
		var found := false
		for node in lamp.find_children("*", "GeometryInstance3D", true, false):
			if not node.is_visible_in_tree():
				continue
			var mesh: Mesh
			var transforms: Array[Transform3D] = []
			if node is MultiMeshInstance3D and node.multimesh != null:
				mesh = node.multimesh.mesh
				for part in instance_data(node.multimesh):
					transforms.append(node.global_transform * part.xf)
			elif node is MeshInstance3D:
				mesh = node.mesh
				transforms.append(node.global_transform)
			if mesh == null or transforms.is_empty():
				continue
			found = true
			for xf in transforms:
				for target in targets:
					if lamp_blocks(mesh, xf, eye, target):
						blocks.append({"lamp": String(lamp.name), "mesh": String(node.name), "to": pa3(target)})
		if found:
			lamps += 1
	return {"lamps": lamps, "blocks": blocks}


## 柜台镜头脸部全部判据（几何证据 + 功能断言）。测量不可行时 pend 报未测，绝不判过。
func measure_counter_face(clerk: Node3D) -> void:
	if not clerk.visible:
		pend("counter_face_untested_clerk_hidden：店员未处于柜台演出（shift 未让 Clerk 可见），变换可能是陈旧数据，本轮不测",
			{"visible": false})
		return
	var face := {}
	var has_json := not bake_clerk_rows().is_empty()
	if not clerk_face_measure(clerk, face):
		if has_json:
			ok(false, "clerk_face_unmeasurable", "scene.json 指认了 Clerk 脸行，但 district.scn 实测不到人脸实例——两份证据矛盾",
				{"reason": str(face.get("reason", "")), "evidence": face})
		else:
			pend("counter_face_untested：无 scene.json 且 .scn 实测不可行（无人脸实例/矩阵退化/网格不可读）——本轮未测，不判过", face)
		return
	var local: AABB = face["clerk_local_aabb"]
	var face_center: Vector3 = (face["face_world_aabb"] as AABB).get_center()
	print("FACE ", JSON.stringify({
		"instances": face["instances"], "verts": face["mesh_verts"],
		"world_center": pa3(face_center), "local_center": pa3(local.get_center()),
		"instance_origin": face["instance_local_origin"],
		"eye_center": pa3((face["eye_world_aabb"] as AABB).get_center() if face.has("eye_world_aabb") else Vector3.INF),
	}))
	# 反例 B：基网格顶点不得当作实例变换后数据（旧实现缺陷）
	var raw: AABB = face["mesh_aabb"]
	ok((raw.get_center() - local.get_center()).length() > 0.3,
		"face_not_raw_vertices", "实例变换后的脸盒须与基网格顶点盒明显错位（旧实现曾混用两个坐标系）",
		{"raw_center": pa3(raw.get_center()), "local_center": pa3(local.get_center())})
	# 脸在前半边（圆尾巴反例的运行时判据：尾巴本地 z=-.403*k<0）
	ok(local.get_center().z > 0.0, "face_front_not_tail",
		"实测脸几何应位于店员本地系前半边（z>0），不得落在圆尾巴所在的后半边",
		{"local_center": pa3(local.get_center())})
	# scene.json 交叉证据（本机缓存；缺席时对照项显式标未测，只以 .scn 单独对照）
	var json_items := ["bake_json_readable", "bake_face_row", "legacy_warmwhite_is_tail", "face_excludes_tail", "bake_face_consistent", "bake_mesh_same"]
	var ev := {}
	if not has_json or not bake_face_evidence(ev):
		pend("scene_json_cross_untested：本机无可解析的 street-bake/scene.json，仅 .scn 单独对照；JSON 交叉验证项本轮未测",
			{"items": json_items, "path": bake_json})
	else:
		ok(true, "bake_json_readable", "scene.json 应存在且可解析（脸部落点证据链）", {"path": bake_json})
		var face_rows: Array = ev["face_rows"]
		ok(face_rows.size() == 1, "bake_face_row",
			"scene.json Clerk 层应恰有一条 cheek 脸行（tag∈[64,96) 人脸图集纹理标识）",
			{"count": face_rows.size(), "rows": face_rows})
		var legacy: Array = ev["legacy_row"]
		if legacy.is_empty():
			pend("legacy_counterexample_gone：当前烘焙已无暖白候选行，旧判据反例无对象可证", {})
		else:
			ok(legacy.size() > 10 and float(legacy[3]) < 0.0 and float(legacy[10]) < FACE_TAG_LO,
				"legacy_warmwhite_is_tail", "旧暖白体积判据在本烘焙里选中的仍是圆尾巴（z<0、tag<64）——反例保留",
				{"row": legacy})
			ok(not face_rows.has(legacy), "face_excludes_tail", "cheek 纹理判据不得选中暖白尾巴行",
				{"face_shape": face_rows[0][0] if face_rows.size() == 1 else -1,
				"tail_shape": legacy[0] if legacy.size() > 0 else -1})
		if ev.has("row_box"):
			var row_box: AABB = ev["row_box"]
			ok(row_box.get_center().distance_to(local.get_center()) < FACE_REGION_TOL
				and row_box.size.distance_to(local.size) < FACE_REGION_TOL, "bake_face_consistent",
				".scn 与 scene.json 的脸部中心和尺寸应一致",
				{"row_center": pa3(row_box.get_center()), "runtime_local_center": pa3(local.get_center())})
			var mesh_json: AABB = ev["row_mesh_aabb"]
			var mesh_rt: AABB = face["mesh_aabb"]
			ok((mesh_json.position - mesh_rt.position).length() < 0.001 and (mesh_json.size - mesh_rt.size).length() < 0.001,
				"bake_mesh_same", "scene.json 与 district.scn 的 cheek 基网格顶点盒应一致（同炉证据）",
				{"json": [pa3(mesh_json.position), pa3(mesh_json.size)], "scn": [pa3(mesh_rt.position), pa3(mesh_rt.size)]})
		else:
			pend("bake_face_box_untested：scene.json 可解析但脸行网格盒不可得，盒级交叉未测",
				{"face_rows": ev["face_rows"]})
	# 功能：脸在本店柜台条带上方（阈值不变）
	var cx: float = Shops.counter_x(FLOWER_SHOP)
	ok(absf(face_center.x - cx) <= 3.0 and face_center.y > 0.8 and face_center.y < 2.6,
		"clerk_at_counter", "店员脸部应在本店柜台条带上方",
		{"face": pa3(face_center), "counter_x": snappedf(cx, 0.01), "source": str(face.get("source", ""))})
	# 功能：脸在画面左侧、视锥内、不背后（阈值不变）
	var half := app.get_viewport().get_visible_rect().size.x * 0.5
	var sx: float = app.camera.unproject_position(face_center).x
	ok(not app.camera.is_position_behind(face_center) and app.camera.is_position_in_frustum(face_center) and sx >= 0.0 and sx < half,
		"clerk_left", "柜台取景店员脸部应在画面左侧可见且在视锥内（无遮挡判据）",
		{"sx": snappedf(sx, 0.1), "half": snappedf(half, 0.1),
		"behind": app.camera.is_position_behind(face_center),
		"frustum": app.camera.is_position_in_frustum(face_center),
		"face": pa3(face_center),
		"cam": [snappedf(app.camera.global_position.x, 0.1), snappedf(app.camera.global_position.y, 0.1), snappedf(app.camera.global_position.z, 0.1)]})
	# 功能：朝前眼区在画面左侧可见，脸朝向镜头
	if face.has("eye_world_aabb"):
		var eye_center: Vector3 = (face["eye_world_aabb"] as AABB).get_center()
		var sx_eye: float = app.camera.unproject_position(eye_center).x
		ok(not app.camera.is_position_behind(eye_center) and app.camera.is_position_in_frustum(eye_center) and sx_eye >= 0.0 and sx_eye < half,
			"eye_region_left", "网格朝前眼区（town.gdshader 前脸带）应在画面左侧可见且在视锥内",
			{"sx": snappedf(sx_eye, 0.1), "half": snappedf(half, 0.1), "eye": pa3(eye_center)})
		var fwd: Vector3 = face["forward"]
		var to_cam: Vector3 = (app.camera.global_position - eye_center).normalized()
		ok(fwd.dot(to_cam) > 0.0, "face_forward", "脸（眼区所在前脸）应朝向镜头一侧",
			{"forward": pa3(fwd), "dot": snappedf(fwd.dot(to_cam), 0.01)})
	else:
		pend("eye_region_unmeasurable：cheek 基网格前带无顶点，眼区不可测", {})
	# 功能：柜台镜头到脸/眼区的视线不穿过任何可见吊灯
	var lamps := check_lamp_occlusion(portrait_targets(face))
	ok(lamps.lamps > 0 and (lamps["blocks"] as Array).is_empty(), "counter_no_chandelier", "柜台保留室内吊灯，镜头到脸和眼区的视线不受遮挡",
		{"lamps": lamps["lamps"], "blocks": lamps["blocks"]})


## 新烘焙标记：Room6 下有 Clerk 且 Clerk 子树含 Sleeves，才算店员重排后的正式烘焙
func bake_is_new() -> bool:
	var room: Node = app.art.stores.get_node_or_null("Room%d" % Shops.FIRST)
	if room == null:
		return false
	var clerk: Node = room.get_node_or_null("Clerk")
	if clerk == null:
		return false
	return not scan_named(clerk, "sleeves").is_empty()


func scan_named(root: Node, keyword: String) -> Array:
	var out: Array = []
	var stack: Array = []
	for c in root.get_children():
		stack.append(c)
	while stack.size():
		var n: Node = stack.pop_back()
		if str(n.name).to_lower().contains(keyword):
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


func node_child_names(node: Node) -> Array:
	var out: Array = []
	for c in node.get_children():
		var s := str(c.name)
		var sc: Variant = c.get_script()
		if sc != null:
			s += "(" + str((sc as Script).resource_path) + ")"
		out.append(s)
	return out


func pa3(v: Vector3) -> Array:
	if not v.is_finite():
		return ["INF"]
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


## 单次分享全流程：点按钮→动画窗口(约5.4s)内核对不重复扣→关页推进越过动画→精确一份
func share_once(tag: int, item: String) -> bool:
	if ui.page == "":
		tap(KEY_F)
	var share := find_share(item)
	if share == null:
		ok(false, "share_button_missing", "有食时缺一起享用按钮",
			{"click": tag, "item": item, "page": ui.page, "food": total_food(bag_snapshot()), "ready": art_ready()})
		return false
	var snap0 := bag_snapshot()
	var bal0 := int(sim.bag.money)
	share.emit_signal("pressed")
	settle(1.0)
	var mid := bag_snapshot()
	wait_s(2.5)
	var mid2 := bag_snapshot()
	ok(mid2.money == mid.money and total_food(mid2) == total_food(mid),
		"share_no_repeat", "进食动画期间不得重复扣款",
		{"click": tag, "food": [total_food(mid), total_food(mid2)], "money": [mid.money, mid2.money]})
	wait_s(4.0)  # 累计约7秒，越过5.4秒进食动画
	if ui.page != "":
		ui.show_page("")  # 关页推进
	var after := bag_snapshot()
	var d := item_deltas(snap0, after)
	var ate_ok: bool = d.size() == 1
	for name in d:
		if int(d[name]) != -1 or not Catalog.is_food(str(name)):
			ate_ok = false
		if item != "" and str(name) != item:
			ate_ok = false
	ok(ate_ok, "share_exact_one", "每次分享应恰好消耗所点的一份食物且不重复扣",
		{"click": tag, "item": item, "deltas": d})
	ok(int(sim.bag.money) == bal0, "share_no_pay", "分享不得扣款",
		{"click": tag, "money": [bal0, int(sim.bag.money)]})
	return true


## 跨店/原料同桌分享严格反例：ui.share 必须拒绝，不消耗不记账
func share_refuse(item: String, tag: String) -> void:
	var snap0 := bag_snapshot()
	var book0 := int(sim.book.size())
	ui.share(item)
	var after := bag_snapshot()
	var d := item_deltas(snap0, after)
	ok(d.is_empty(), "share_refused", "非本店现成品不得同桌分享（" + item + "）",
		{"tag": tag, "item": item, "deltas": d})
	ok(int(sim.book.size()) == book0, "share_refused_note", "被拒绝的分享不得记手帐", {"tag": tag, "item": item})
	if ui.page != "":
		close_page()


## E1. 堂食店（月兔堂）入座分享：SERVED 只认本店现成品；原料/别店现成品严格反例
func served_share() -> void:
	phase = "served_share_z%d" % TASTE_SHOP
	var cash := Shops.cashier(TASTE_SHOP)
	var served: Array = Catalog.SERVED.get(cash, [])
	ok(served.size() > 0, "served_list", "堂食店应有 SERVED 清单", {"shop": cash, "served": served})
	place(TASTE_SHOP, Shops.checkout(TASTE_SHOP))
	# 背包实物：月兔团子×2（本店 SERVED）+ 别店现成品 + 原料 + 非食品花束
	bag_add(sim.selected, "月兔团子", cash, 2)
	bag_add(sim.selected, "大排档炒饭", "灯下大排档", 1)
	bag_add(sim.selected, "胡萝卜", "便利店", 2)
	bag_add(sim.selected, "花束", "便利店", 1)
	var carrot := int(sim.bag.items(sim.selected).get("胡萝卜", 0))
	if carrot < 2:
		pend("food_fixture_missing", {"carrot": carrot})
		return
	ok(not Catalog.is_food("花束"), "sanity_flower_not_food", "花束应判为非食品", {})
	ok(not Catalog.can_serve(cash, "胡萝卜") and not Catalog.can_serve(cash, "大排档炒饭"),
		"sanity_served_scope", "胡萝卜/别店现成品不应在本店 SERVED 内", {"served": served})
	tap(KEY_G)
	settle(8.0)
	var diners: Dictionary = app.art.diners
	ok(diners.size() == 5 and not diners.values().has(-1.0), "sit_five", "G应五只落座",
		{"diners": diners, "table": app.art.table_zone})
	tap(KEY_F)
	ok(ui.page == "采买", "seated_page", "入座后F应开面板", {"page": ui.page})
	var desk := false
	for l in labels():
		if str(l.text).contains("送到桌边"):
			desk = true
			break
	ok(desk, "seated_header", "坐下时采买页应提示送到桌边", {"shop": cash})
	# SERVED 之外的一切不得出现在一起享用列表
	var foreign: Array = []
	for b in buttons():
		var t := str(b.text)
		if t.begins_with("一起享用"):
			var hit := false
			for it in served:
				if t.contains(str(it)):
					hit = true
					break
			if not hit:
				foreign.append(t)
	ok(foreign.is_empty(), "share_menu_served_only", "一起享用列表出现非本店 SERVED 品项",
		{"rows": foreign, "served": served, "bag": sim.bag.items(sim.selected)})
	share_refuse("胡萝卜", "ingredient")
	share_refuse("大排档炒饭", "cross_shop")
	var before := bag_snapshot()
	var clicks := 0
	if share_once(1, "月兔团子"):
		clicks += 1
	ok(clicks == 1, "share_clicks", "一次点击应完成一份分享", {"clicks": clicks})
	var after_all := bag_snapshot()
	ok(item_total(after_all, "花束") == item_total(before, "花束"), "share_no_flower",
		"不得吃花束", {"before": item_total(before, "花束"), "after": item_total(after_all, "花束")})
	var nf_ok := true
	var nf_data := {}
	for name in before.items[0]:
		if not Catalog.is_food(name):
			var b: int = item_total(before, name)
			var a2: int = item_total(after_all, name)
			if b != a2:
				nf_ok = false
				nf_data[name] = [b, a2]
	ok(nf_ok, "share_food_only", "非食品不得被消耗", nf_data)
	# 无食不得扣款：可食物全部转进冰箱(box6，非分享来源)，关页重开确认按钮隐藏
	for i in 6:
		for name in sim.bag.items(i).keys():
			if Catalog.is_food(name):
				while int(sim.bag.items(i).get(str(name), 0)) > 0 and sim.bag.transfer(i, 6, str(name)):
					pass
	close_page()
	tap(KEY_F)
	var again := find_share("")
	var bal := int(sim.bag.money)
	var flower := item_total(bag_snapshot(), "花束")
	if again != null:
		again.emit_signal("pressed")
		settle(3.0)
		ok(false, "share_hidden_when_empty", "无食时一起享用应隐藏", {"food": total_food(bag_snapshot())})
		ok(int(sim.bag.money) == bal and item_total(bag_snapshot(), "花束") == flower,
			"no_food_no_pay", "无食不得扣款不得消耗", {"money": bal, "flower": flower})
	else:
		ok(true, "share_hidden_when_empty", "无食时一起享用已隐藏", {})
		ok(int(sim.bag.money) == bal and item_total(bag_snapshot(), "花束") == flower,
			"no_food_no_pay", "无食不得扣款不得消耗", {"money": bal, "flower": flower})
	# 退席
	close_page()
	tap(KEY_G)
	settle(6.0)
	var left: Dictionary = app.art.diners
	ok(left.is_empty() or left.values().all(func(v: Variant) -> bool: return v < 0.0),
		"leave_seat", "退席应清空餐席", {"diners": left})
	# 关店还原
	if ui.page != "" or ui.expanded or ui.visible:
		tap(KEY_ESCAPE)
	if ui.page != "":
		ui.show_page("")
	ok(ui.page == "", "shop_closed", "Esc应关店还原", {"page": ui.page})


## E2. 大排档露天五席：F 点单（即时外带）→ G 五席（table_zone==0）→ 席间点单/分享 → G 离席
func terrace_share() -> void:
	phase = "terrace_z19"
	var cash := Shops.cashier(DINER)
	var served: Array = Catalog.SERVED.get(cash, [])
	place(0, Shops.street(DINER))
	# 门前 F：露天外带，即时结算
	tap(KEY_F)
	ok(ui.page == "采买" and ui.shop == cash, "terrace_takeout_page", "大排档门前F应开本店外带页",
		{"page": ui.page, "shop": ui.shop})
	var bal := int(sim.bag.money)
	var plus := find_plus("烤年糕")
	if plus == null:
		pend("terrace_plus_missing", {"page": ui.page})
		close_page()
		return
	plus.emit_signal("pressed")
	var checkout: BaseButton = ui.orders.checkout
	ok(checkout != null, "terrace_checkout_missing", "露天席间点单缺确认下单按钮", {"page": ui.page})
	if checkout != null:
		checkout.emit_signal("pressed")
	ok(int(sim.bag.money) == bal - Catalog.price(cash, "烤年糕"), "terrace_takeout_pay",
		"露天外带应即时扣款", {"before": bal, "after": int(sim.bag.money)})
	ok(int(sim.actor().zone) == 0 and sim.actor().tasks.is_empty(), "terrace_takeout_stay",
		"露天外带不得进屋不得排队", {"zone": int(sim.actor().zone), "tasks": int(sim.actor().tasks.size())})
	close_page()
	# fixture：别店现成品（不得上露天桌）
	bag_add(sim.selected, "鹿角奶茶", "鹿角奶茶", 1)
	# G 五席入座（新契约：table_zone==0）
	tap(KEY_G)
	settle(8.0)
	var tz := int(app.art.table_zone)
	var diners: Dictionary = app.art.diners
	var seated := diners.size() == 5 and not diners.values().has(-1.0)
	ok(tz == 0, "terrace_table_zone", "露天席 table_zone 应为 0", {"table_zone": tz, "diners": diners})
	ok(seated, "terrace_sit_five", "G 应五只坐上露天五席", {"diners": diners, "table": tz})
	if not seated:
		if not terrace_pend_done:
			terrace_pend_done = true
			pend("露天五席落座未保持：G 已触发入座流程但 diners 为空（桌边落位仍按固定座位核对），露天席间点单/分享/离席待集成后复测",
				{"table_zone": tz, "msg": str(sim.message)})
		for retry in 4:
			if app.allow_ground:
				break
			tap(KEY_G)
			wait_s(0.2)
		ok(app.allow_ground, "ground_restored", "结束时点地开关应恢复开启", {"allow_ground": app.allow_ground})
		return
	# 席间 F：SERVED 只认本店现成品
	tap(KEY_F)
	ok(ui.page == "采买", "terrace_seated_page", "入座后F应开面板", {"page": ui.page})
	var desk := false
	for l in labels():
		if str(l.text).contains("送到桌边"):
			desk = true
			break
	ok(desk, "terrace_seated_header", "露天席间应提示送到桌边", {"shop": cash})
	var foreign: Array = []
	for b in buttons():
		var t := str(b.text)
		if t.begins_with("一起享用"):
			var hit := false
			for it in served:
				if t.contains(str(it)):
					hit = true
					break
			if not hit:
				foreign.append(t)
	ok(foreign.is_empty(), "terrace_menu_served_only", "露天席间列表出现非本店 SERVED 品项",
		{"rows": foreign, "served": served})
	share_refuse("鹿角奶茶", "terrace_cross_shop")
	# 席间点单（街上即时结算）后仍不离席，再分享恰耗一份
	tap(KEY_F)
	if ui.page != "采买":
		tap(KEY_F)
	var plus2 := find_plus("大排档炒饭")
	ok(plus2 != null, "terrace_order_plus", "席间应可再点单", {"page": ui.page})
	if plus2 != null:
		var bal2 := int(sim.bag.money)
		plus2.emit_signal("pressed")
		var co: BaseButton = ui.orders.checkout
		if co != null:
			co.emit_signal("pressed")
		ok(int(sim.bag.money) == bal2 - Catalog.price(cash, "大排档炒饭"), "terrace_order_pay",
			"席间点单应即时扣款", {"before": bal2, "after": int(sim.bag.money)})
		ok(diners.size() == 5 and int(app.art.table_zone) == 0, "terrace_kept",
			"席间点单不得离席", {"diners": app.art.diners, "table": int(app.art.table_zone)})
		if ui.page != "":
			ui.show_page("")
		share_once(2, "大排档炒饭")
	# G 离席
	close_page()
	tap(KEY_G)
	settle(6.0)
	var left: Dictionary = app.art.diners
	ok(left.is_empty() or left.values().all(func(v: Variant) -> bool: return v < 0.0),
		"terrace_leave", "离席应清空餐席", {"diners": left})
	ok(int(app.art.table_zone) == -1, "terrace_leave_zone", "离席后 table_zone 应清空",
		{"table_zone": int(app.art.table_zone)})


## E3. 无座店严格反例：键 G 与采买页签（鼠标/触控可达）都不得入座，买走不摆桌
func no_table_keys() -> void:
	for z in NO_TABLE_SHOPS:
		phase = "no_table_z%d" % z
		var cash := Shops.cashier(z)
		ok(not Shops.has_table(z) and not Catalog.SERVED.has(cash), "no_table_sanity",
			"该店应为无座且无 SERVED", {"z": z, "cashier": cash, "table": Shops.has_table(z)})
		place(z, Shops.checkout(z))
		# 键：G 不得入座
		tap(KEY_G)
		wait_s(0.6)
		var tz := int(app.art.table_zone)
		var to_table := 0
		for j in 5:
			for t in sim.people[j].tasks:
				if str(t.label) == "去窗边坐下":
					to_table += 1
		ok(tz == -1 and to_table == 0 and app.art.diners.is_empty(),
			"no_table_g", "无座店按 G 不得入座（键鼠触控一致）",
			{"z": z, "table_zone": tz, "to_table": to_table, "diners": app.art.diners})
		if tz >= 0 or to_table > 0:
			tap(KEY_G)
			wait_s(2.0)
		# 页签：F 页不得出现任何入座/堂食入口
		tap(KEY_F)
		ok(ui.page == "采买" and ui.shop == cash, "no_table_page", "无座店F应开本店采买页",
			{"z": z, "page": ui.page, "shop": ui.shop})
		var chip := sit_chip()
		ok(chip == "", "no_table_chip", "无座店采买页不应出现坐席/堂食入口", {"z": z, "chip": chip})
		close_page()
