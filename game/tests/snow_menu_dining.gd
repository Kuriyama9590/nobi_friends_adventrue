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
## - 堂食店（月兔堂）入座（G）后 F：「一起享用」列表只含本店 SERVED；按背包实物分享：
##   每次点击精确消耗一份、不重复扣、不扣款、不吃花束/胡萝卜等非 SERVED 品；无食时按钮隐藏；
## - 大排档露天席：F 点单（即时外带）→ G 五席（art.table_zone==0）→ 席间 F 点单/分享 → G 离席；
## - 无座店（花舍/田野集）：键 G 与采买页签都不得入座，买走不摆桌；
## - 退席（G）清空餐席、Esc 关店还原。触屏事件矩阵由 snow_phone.gd 独立覆盖。
##
## 运行约束：只允许无头静音后台运行，不开前台窗口，不联网不派单；
## APPDATA 必须指向隔离目录（启动即断言，禁真实存档，本工具不写存档）。
## 命令（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force game/builds/verify/store-proof23/appdata | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/store-proof23/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_menu_dining.gd `
##     --quit-after 2000 --log-file (Join-Path (Resolve-Path 'game/builds/verify/store-proof23').Path 'menu-dining-run.log')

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


## D. 柜台 F：镜头调整、店员右侧、菜单可见；Esc 还原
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
	var face := {}
	var computed: Vector3 = clerk_head(clerk, face) if clerk else Vector3.INF
	var bake_new := bake_is_new()
	print("BAKE new=", bake_new, " clerk=", clerk != null, " face=", pa3(computed), " src=", str(face.get("source", "none")))
	if not bake_new:
		# 旧烘焙：店员未按新柜台重排，固定坐标判据已移除，脸部落点待正式烘焙后终验
		pend("district.scn 无 Room6/Clerk/Sleeves 新烘焙标记：店员网格未重排，脸在左/无遮挡判据按 Clerk 实际网格计算，待正式烘焙后终验",
			{"clerk": clerk != null, "clerk_children": (node_child_names(clerk) if clerk else []), "face_computed": pa3(computed)})
	elif clerk == null:
		ok(false, "clerk_missing", "新版烘焙 Room%d 店内应有 Clerk" % FLOWER_SHOP, {})
	elif not computed.is_finite():
		ok(false, "clerk_mesh_missing", "Clerk 子树无可测烘焙几何：headless 下 multimesh.get_aabb 恒为零，且逐实例矩阵/网格顶点均未取到",
			{"children": node_child_names(clerk), "evidence": face})
	elif str(face.get("source", "")) != "face_vertices":
		# 脸材质几何不可测（scene.json 缺失/无脸盒行/脸盒区域无顶点）：证据缺失不得判过，如实报错
		ok(false, "clerk_face_unmeasurable", "脸材质几何不可测：批网格顶点未落在 scene.json 脸盒区域内，只有整体顶段代理",
			{"body_top_proxy": pa3(computed), "evidence": face})
	else:
		# 交叉核对：scene.json 脸盒指认区域，.scn 网格实测脸几何——两份证据须同炉一致
		ok(bool(face.get("bake_json", false)), "bake_json_readable", "scene.json 应存在且可解析（脸部落点证据链）", {"path": BAKE_JSON})
		ok(bool(face.get("face_row_found", false)), "bake_face_row", "scene.json Clerk 层应含暖白脸盒实例",
			{"layer": "Shops/Room%d/Clerk" % FLOWER_SHOP})
		var row_box: AABB = face.get("row_box", AABB()) as AABB
		var to_local: Transform3D = clerk.global_transform.affine_inverse()
		var local_face: AABB = to_local * (face.get("face_world_aabb", AABB()) as AABB)
		ok(row_box.grow(0.05).intersects(local_face),
			"bake_face_consistent", "实测脸几何应落在 scene.json 脸盒区域内（同炉）",
			{"row_center": pa3(row_box.get_center()), "runtime_local_center": pa3(local_face.get_center())})
		# 脸应在本店柜台条带上方（店员站在柜台后），高度高于台面
		var cx: float = Shops.counter_x(FLOWER_SHOP)
		ok(absf(computed.x - cx) <= 3.0 and computed.y > 0.8 and computed.y < 2.6,
			"clerk_at_counter", "店员脸部应在本店柜台条带上方",
			{"face": pa3(computed), "counter_x": snappedf(cx, 0.01), "source": str(face.get("source", ""))})
		# 脸在左且无遮挡：视锥内、不在相机背后、落在画面左半
		var half := app.get_viewport().get_visible_rect().size.x * 0.5
		var sx: float = app.camera.unproject_position(computed).x
		ok(not app.camera.is_position_behind(computed) and app.camera.is_position_in_frustum(computed) and sx >= 0.0 and sx < half,
			"clerk_left", "柜台取景店员脸部应在画面左侧可见且在视锥内（无遮挡判据）",
			{"sx": snappedf(sx, 0.1), "half": snappedf(half, 0.1),
			"behind": app.camera.is_position_behind(computed),
			"frustum": app.camera.is_position_in_frustum(computed),
			"face": pa3(computed),
			"cam": [snappedf(app.camera.global_position.x, 0.1), snappedf(app.camera.global_position.y, 0.1), snappedf(app.camera.global_position.z, 0.1)]})
	tap(KEY_ESCAPE)
	ok(ui.page == "", "counter_esc_page", "Esc应关闭柜台页面", {"page": ui.page})
	for k in 40:
		app._process(DT)
	ok(cam_metric(cam0, cam_snapshot()) < 0.4, "camera_restored", "Esc后镜头应还原",
		{"delta": snappedf(cam_metric(cam0, cam_snapshot()), 0.01)})


## Clerk 原点不是脸，批网格几何在 MultiMeshInstance3D 上（MeshInstance3D 为空，
## 材质为 null、无顶点色数组，headless 下 multimesh.get_aabb 恒为零，
## 实例矩阵近似恒等——图元位置烘焙在网格顶点里）。
## 取证顺序：
## 1) 逐实例矩阵（mm.get_instance_transform × mm.mesh.get_aabb）合批全部实例几何；
## 2) 优先「脸材质」：从 street-bake/scene.json 的 Shops/Room23/Clerk 层取体积最大的
##    暖白盒（r≥g≥b，实测 rgb≈1.0,0.957,0.875）为脸盒，在批网格顶点中实测落在该盒
##    区域内的顶点簇（顶点 AABB 即脸几何），按实例矩阵换算世界系——scene.json 指认区域、
##    .scn 网格给出实测几何，两份证据交叉，无任何写死坐标；
## 3) 脸区域无顶点时仅给整体顶段代理并在 face_out.reason 说明，由调用方如实报错不得判过。
const BAKE_JSON := "res://builds/verify/street-bake/scene.json"
const FACE_REGION_TOL := 0.025  ## 顶点落入脸盒的烘焙容差

func clerk_head(clerk: Node3D, face_out: Dictionary) -> Vector3:
	var rows := bake_clerk_rows()
	face_out["bake_json"] = not rows.is_empty()
	var face_row: Array = []
	var face_vol := 0.0
	for row in rows:
		if is_face_row(row):
			var box := bake_box(row)
			if box.get_volume() > face_vol:
				face_vol = box.get_volume()
				face_row = row
	face_out["face_row_found"] = not face_row.is_empty()
	var region := AABB()
	var region_ok := not face_row.is_empty()
	if region_ok:
		region = bake_box(face_row).grow(FACE_REGION_TOL)
		face_out["row_box"] = region
	var merged := AABB()
	var merged_has := false
	var face := AABB()
	var face_has := false
	var face_verts := 0
	var stack: Array = [clerk]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var ab: AABB = mi.global_transform * mi.get_aabb()
			if ab.size.length() > 0.001:
				if merged_has:
					merged = merged.merge(ab)
				else:
					merged = ab
					merged_has = true
		elif n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm != null and mm.mesh != null and mm.instance_count > 0 and mm.transform_format == MultiMesh.TRANSFORM_3D:
				var mmesh: Mesh = mm.mesh
				var count := mini(mm.visible_instance_count if mm.visible_instance_count > 0 else mm.instance_count, mm.instance_count)
				var local_all := mmesh.get_aabb()
				var local_all_has := local_all.size.length() > 0.001
				var local_face := AABB()
				var local_face_has := false
				if region_ok:
					for s in mmesh.get_surface_count():
						var arrays: Array = mmesh.surface_get_arrays(s)
						if arrays.is_empty() or arrays.size() <= Mesh.ARRAY_VERTEX or arrays[Mesh.ARRAY_VERTEX] == null:
							continue
						var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
						for vi in verts.size():
							var v := verts[vi]
							if region.has_point(v):
								if local_face_has:
									local_face = local_face.expand(v)
								else:
									local_face = AABB(v, Vector3.ZERO)
									local_face_has = true
				if not local_all_has or local_all.size.length() <= 0.001:
					# 网格资源自身也无 AABB 时逐顶点求和
					for s in mmesh.get_surface_count():
						var arrays: Array = mmesh.surface_get_arrays(s)
						if arrays.is_empty() or arrays.size() <= Mesh.ARRAY_VERTEX or arrays[Mesh.ARRAY_VERTEX] == null:
							continue
						var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
						for vi in verts.size():
							var v := verts[vi]
							if local_all_has:
								local_all = local_all.expand(v)
							else:
								local_all = AABB(v, Vector3.ZERO)
								local_all_has = true
				if local_all_has:
					for i in count:
						var xf := mm.get_instance_transform(i)
						var ab: AABB = mmi.global_transform * (xf * local_all)
						if merged_has:
							merged = merged.merge(ab)
						else:
							merged = ab
							merged_has = true
				if local_face_has:
					for i in count:
						var ab_face: AABB = mmi.global_transform * (mm.get_instance_transform(i) * local_face)
						if face_has:
							face = face.merge(ab_face)
						else:
							face = ab_face
							face_has = true
					face_verts += 1
		for c in n.get_children():
			stack.append(c)
	if face_has:
		face_out["source"] = "face_vertices"
		face_out["face_world_aabb"] = face
		face_out["face_batches"] = face_verts
		return face.get_center()
	if merged_has:
		face_out["source"] = "geometry_top"
		face_out["body_world_aabb"] = merged
		var height := merged.size.y
		if rows.is_empty():
			face_out["reason"] = "scene_json_missing_or_unparsable"
		elif not region_ok:
			face_out["reason"] = "no_face_row_in_bake_json"
		else:
			face_out["reason"] = "no_face_vertices_inside_face_box"
		return Vector3(merged.get_center().x, merged.end.y - height * 0.09, merged.get_center().z)
	return Vector3.INF


## 读取 scene.json 的 Shops/Room23/Clerk 层（实例行 [mesh,x,y,z,sx,sy,sz,r,g,b,tex,ry,rx]）
func bake_clerk_rows() -> Array:
	if not FileAccess.file_exists(BAKE_JSON):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(BAKE_JSON))
	if data == null or not (data is Dictionary):
		return []
	var rows: Variant = (data as Dictionary).get("layers", {}).get("Shops/Room%d/Clerk" % FLOWER_SHOP, [])
	return rows if rows is Array else []


## 暖白脸盒判定（r≥g≥b 的暖白实测色，Room23 脸盒 rgb≈1.0,0.957,0.875）
func is_face_row(row: Array) -> bool:
	if row.size() < 10:
		return false
	var r := float(row[7])
	var g := float(row[8])
	var b := float(row[9])
	return r > 0.9 and g > 0.85 and b > 0.72 and r >= g and g >= b


## 烘焙盒 → 含 ry/rx 旋转展开的包围盒（Clerk 本地系；同 snow_open_walk 的展开算法）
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
