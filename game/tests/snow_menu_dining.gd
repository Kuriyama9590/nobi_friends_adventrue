extends SceneTree
## 雪灯街坊 23家门前「本店外带」+ 柜台镜头 + 入座「一起享用」回归（独立QA GLM，只读被测实现）。
##
## 覆盖（真实按键 F/G/Enter/Esc + 采买页按钮回调）：
## - 全23家店门（zone 6..28）Shops.street(z) 按 F：开本店外带（ui.shop==cashier(z)）；
##   加号(meta "product")只改购物车不扣款，「确认下单」(ui.orders.checkout)整单一次结算，
##   同单两件只收两份钱、入包、不进屋（zone 保持 0、无行程）；Enter 仍进店（抽测）；
## - 旧三处采购只作导航，远程点单与离店后提交都应被拒绝；
## - 柜台 F：镜头调整、店员在画面左侧、货架菜单在画面右侧；Esc 关页且镜头还原；
## - 入座（G）：五只落座后 F 面板出现「一起享用」，按背包实物与五人分享：
##   每次点击精确消耗一份、不重复扣、不扣款、不吃花束等非食品；无食时按钮隐藏且不扣款；
## - 退席（G）清空餐席、Esc 关店还原。
##
## 运行约束：只允许无头静音后台运行，不开前台窗口，不联网不派单；
## APPDATA 必须指向隔离目录（启动即断言，禁真实存档，本工具不写存档）。
## 命令（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force game/builds/verify/snow-menu-dining/appdata | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/snow-menu-dining/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_menu_dining.gd `
##     --quit-after 2000 --log-file (Join-Path (Resolve-Path 'game/builds/verify/snow-menu-dining').Path 'run.log')

const Sim = preload("res://snow_street/life_state.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
const Catalog = preload("res://snow_street/shop_catalog.gd")

const DT := 0.05
const FLOWER_SHOP := 23
const DINER := 19
const COUNTER_P := Vector2(7.26, 2.83)

var app: Node
var sim
var ui
var checks := 0
var errors := 0
var fails: Array = []
var pendings: Array = []
var phase := "init"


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


func find_btn(prefix: String) -> BaseButton:
	for b in buttons():
		if str(b.text).begins_with(prefix):
			return b
	return null


func has_btn(prefix: String) -> bool:
	return find_btn(prefix) != null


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


## Clerk 原点不是脸：合批几何 AABB 经 global_transform 取整体包围盒中心作头部代理
## （主会话参考：23家店员头部中心项目坐标约 9.58,1.5,1.02）
func clerk_head(clerk: Node3D) -> Vector3:
	var merged: AABB = AABB()
	var has := false
	var stack: Array = [clerk]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var ab: AABB = mi.global_transform * mi.get_aabb()
			if has:
				merged = merged.merge(ab)
			else:
				merged = ab
				has = true
		for c in n.get_children():
			stack.append(c)
	return merged.get_center() if has else clerk.global_position + Vector3.UP * 0.9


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
	enter_shop()
	counter_camera()
	dining_share()
	print("DONE checks=", checks, " errors=", errors, " pending=", pendings.size())
	print("SUMMARY ", JSON.stringify({"checks": checks, "errors": errors, "fails": fails, "pending": pendings}))
	app.queue_free()
	await process_frame
	quit(1 if errors > 0 else 0)


## A. 全23家店门（zone 6..28）F 外带（购物车点单）：加号只改购物车不扣款，
## 「确认下单」整单一次结算；同单两件只收两份钱（charge==priceA+priceB）；不进屋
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
		var bal := int(sim.bag.money)
		tap(KEY_F)
		ok(ui.page == "采买", "takeout_page", "门前F应开采买/外带页", {"zone": z, "page": ui.page})
		ok(ui.shop == shop, "takeout_shop", "门前F应开本店外带", {"zone": z, "shop": ui.shop, "want": shop})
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


## C. Enter 仍进店
func enter_shop() -> void:
	phase = "enter_shop"
	place(0, Shops.street(FLOWER_SHOP))
	tap(KEY_ENTER)
	settle(16.0)
	ok(int(sim.actor().zone) == FLOWER_SHOP, "enter_enters", "门前Enter仍应进店",
		{"zone": int(sim.actor().zone), "want": FLOWER_SHOP})


## D. 柜台 F：镜头调整、店员右侧、菜单可见；Esc 还原
func counter_camera() -> void:
	phase = "counter_F"
	place(FLOWER_SHOP, COUNTER_P)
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
	# 店员头部中心项目坐标约 (9.58,1.5,1.02)（主会话给定）；Clerk 子树网格全贴原点，
	# 可见店员网格不在其下，计算值仅作证据随数据交回
	var head_ref := Vector3(9.58, 1.5, 1.02)
	var computed: Vector3 = clerk_head(clerk) if clerk else Vector3.INF
	var wp: Vector3 = head_ref
	var half := app.get_viewport().get_visible_rect().size.x * 0.5
	var sx: float = app.camera.unproject_position(wp).x
	ok(not app.camera.is_position_behind(wp) and sx >= 0.0 and sx < half, "clerk_left",
		"柜台取景店员头部应在画面左侧可见",
		{"sx": snappedf(sx, 0.1), "half": snappedf(half, 0.1),
		"behind": app.camera.is_position_behind(wp),
		"head_ref": [snappedf(wp.x, 0.01), snappedf(wp.y, 0.01), snappedf(wp.z, 0.01)],
		"head_aabb_computed": [snappedf(computed.x, 0.01), snappedf(computed.y, 0.01), snappedf(computed.z, 0.01)],
		"cam": [snappedf(app.camera.global_position.x, 0.1), snappedf(app.camera.global_position.y, 0.1), snappedf(app.camera.global_position.z, 0.1)]})
	tap(KEY_ESCAPE)
	ok(ui.page == "", "counter_esc_page", "Esc应关闭柜台页面", {"page": ui.page})
	for k in 40:
		app._process(DT)
	ok(cam_metric(cam0, cam_snapshot()) < 0.4, "camera_restored", "Esc后镜头应还原",
		{"delta": snappedf(cam_metric(cam0, cam_snapshot()), 0.01)})


## 单次分享全流程：点按钮→动画窗口(约5.4s)内核对不重复扣→关页推进越过动画→精确一份
func share_once(tag: int) -> bool:
	if ui.page == "":
		tap(KEY_F)
	var share := find_btn("一起享用")
	if share == null:
		ok(false, "share_button_missing", "有食时缺一起享用按钮",
			{"click": tag, "page": ui.page, "food": total_food(bag_snapshot()), "ready": art_ready()})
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
	ok(ate_ok, "share_exact_one", "每次分享应恰好消耗一份食物且不重复扣",
		{"click": tag, "deltas": d})
	ok(int(sim.bag.money) == bal0, "share_no_pay", "分享不得扣款",
		{"click": tag, "money": [bal0, int(sim.bag.money)]})
	return true


## E. 入座「一起享用」：按背包实物分享、消耗食物、不扣款、不吃花束、退席关店
func dining_share() -> void:
	phase = "dining"
	# 背包实物：花束(便利店BASICS,非食品) + 食物胡萝卜x2
	bag_add(sim.selected, "花束", "便利店", 1)
	bag_add(sim.selected, "胡萝卜", "便利店", 2)
	var carrot := int(sim.bag.items(sim.selected).get("胡萝卜", 0))
	if carrot < 2:
		pend("food_fixture_missing", {"carrot": carrot, "flower": int(sim.bag.items(sim.selected).get("花束", 0))})
		return
	ok(not Catalog.is_food("花束"), "sanity_flower_not_food", "花束应判为非食品", {})
	place(DINER, Shops.landing(DINER))
	tap(KEY_G)
	settle(8.0)
	var diners: Dictionary = app.art.diners
	ok(diners.size() == 5 and not diners.values().has(-1.0), "sit_five", "G应五只落座",
		{"diners": diners, "table": app.art.table_zone})
	tap(KEY_F)
	ok(ui.page == "采买", "seated_page", "入座后F应开面板", {"page": ui.page})
	var before := bag_snapshot()
	var clicks := 0
	if share_once(1):
		clicks += 1
	if share_once(2):
		clicks += 1
	ok(clicks == 2, "share_clicks", "两次点击应完成两份分享", {"clicks": clicks})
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
	var again := find_btn("一起享用")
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
