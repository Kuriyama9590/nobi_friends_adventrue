extends SceneTree
## 雪灯街坊生活模式 营业/购买/坐下 回归工具（独立QA GLM，只读被测实现）。
##
## 覆盖 Room6..Room29 每个房间（基于 life.tscn 真实按键与采买页按钮回调）：
## - F 采买页：ui.shop==Shops.cashier(zone)（真实店名，29同19）、badge 店名、营业表头
##   （Catalog.hours + 营业中/已打烊 + 余额）、货架（商品「＋」按钮 get_meta("product"/"price")）
##   与 Catalog.items 逐一核对价格与禁用态；分类签与入座按钮在 ui.panel 子树（orders.filters）；
## - 购买：点商品「＋」入购物车（不排队）→ 点 ui.orders.checkout「确认下单」→ solo 购物行程
##   （z/柜台落点）→ 到店扣款（Catalog.price）与入包 → 手帐「已装进背包」；
##   坐窗边时行程落点=原地，可直接坐下购买，一次下单可批量多份；
## - 试吃：坐下持有食物出现「一起享用」（原「尝一口」）按钮，验证一次恰好消耗 1 份；
## - 余额不足（按钮禁用+「余额不足」角标，点击提示「余额不足，没扣钱」且不扣款不排队）；
## - 闭店（按钮禁用，点击提示「已打烊，没扣钱」，到店结算二次兜底）；
## - 串单：行程 z/落点必须与点击时的店一致；街心不提供远程点单，离开店门后旧单失效；
## - 非食物（花束不能吃）、背包存取（转交公共包/取回）、存档读档（写入隔离 user://）；
## - G 坐下（shop_sit）：五只各一位（art.diners 五席）、再按 G 起身、随后 Enter 离店；
##   页面内「去窗边坐一坐/一起起身」按钮同源核对；街上 G 保持 toggle_ground 基线；
## - Room 下 Clerk/Work 节点：存在即核对此店可见性并记录，未接入记 pending 待同会话联调。
##
## 与 snow_shop_walk.gd 的分工：23 家进出/回车/外墙四角/错门由该工具单独回归（另跑），
## 本工具只做最小进出场（真实 Enter/F/G 按键）以满足室内交互前置，不重复通行与边界测量。
## 自动贩卖机与夜市摊车的即时购买不在本单房间范围内，另列 pending。
##
## 运行约束：只允许无头静音后台运行，不截图不调用渲染帧不联网；独立 APPDATA 必须指向
## game/builds/verify/open-shop/ 下（启动即断言，保护玩家存档）。
## 命令（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force game/builds/verify/open-shop/appdata | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/open-shop/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_open_shop.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/open-shop').Path 'run.log')

const Sim = preload("res://snow_street/life_state.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
const Catalog = preload("res://snow_street/shop_catalog.gd")

const DT := 0.05
const OUT_RES := "res://builds/verify/open-shop"
const DOWN_LANDING := Vector2(4.89, 6.44)
const MENU_ZONE_SECTIONS := [7, 8, 10, 11, 18, 19, 20, 21, 28, 29]

var app: Node
var sim: Sim
var ui
var checks := 0
var errors := 0
var cat_counts: Dictionary = {}
var cat_printed: Dictionary = {}
var failures: Array = []
var pending: Array = []
var results: Array = []
var phase := "init"
var held_keys: Array = []
var cash_map: Dictionary = {}
var shop_sit_connected := false
var clerk_any := false
var work_any := false
var sit_pend_done := false
var cur_clerk: Node = null
var cur_work: Node = null


func _initialize() -> void:
	run.call_deferred()


func pa(p: Vector2) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]


func to_jsonable(v: Variant) -> Variant:
	if v is Vector2:
		return pa(v)
	if v is Dictionary:
		var d := {}
		for k in v:
			d[str(k)] = to_jsonable(v[k])
		return d
	if v is Array:
		var a: Array = []
		for x in v:
			a.append(to_jsonable(x))
		return a
	return v


func ok(cond: bool, category: String, label: String, data: Variant = null) -> bool:
	checks += 1
	if cond:
		return true
	errors += 1
	cat_counts[category] = int(cat_counts.get(category, 0)) + 1
	var entry := {"cat": category, "phase": phase, "label": label}
	if data != null:
		entry["data"] = data
	if failures.size() < 6000:
		failures.append(entry)
	var printed := int(cat_printed.get(category, 0))
	cat_printed[category] = printed + 1
	if printed < 8:
		print("FAIL [", category, "] ", phase, " | ", label, (" | " + str(data) if data != null else ""))
	return false


func pend(label: String, data: Variant = null) -> void:
	var entry := {"label": label}
	if data != null:
		entry["data"] = to_jsonable(data)
	pending.append(entry)
	print("PENDING ", label, (" | " + str(to_jsonable(data)) if data != null else ""))


# ---------------- 输入模拟（与引擎分发顺序一致） ----------------

func send_key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.echo = false
	app._input(e)
	if down:
		app._unhandled_input(e)


func release_keys() -> void:
	for k in held_keys.duplicate():
		send_key(k, false)
	held_keys.clear()
	app.held.clear()


func tap(k: Key) -> void:
	send_key(k, true)
	send_key(k, false)


func press_enter() -> void:
	tap(KEY_ENTER)


func send_f() -> void:
	tap(KEY_F)


func send_g() -> void:
	tap(KEY_G)


# ---------------- 逐帧推进与停稳 ----------------

func step_once(dt: float = DT) -> void:
	app._process(dt)


func step_frames(n: int) -> void:
	for k in n:
		step_once(DT)


func all_idle() -> bool:
	for a in sim.people:
		if not a.tasks.is_empty():
			return false
		if float(a.remaining) > 0.001:
			return false
		if float(a.stair) >= 0.0:
			return false
		if str(a.busy) != "":
			return false
		if bool(a.moving) or bool(a.waiting):
			return false
	return true


func states_snapshot() -> Array:
	var out: Array = []
	for i in 5:
		var a: Dictionary = sim.people[i]
		out.append({"i": i, "zone": int(a.zone), "p": pa(a.p), "tasks": a.tasks.size(), "busy": str(a.busy)})
	return out


func settle_quiet(timeout_s: float) -> bool:
	release_keys()
	var stable := 0
	for n in int(ceil(timeout_s / DT)):
		step_once(DT)
		if all_idle():
			stable += 1
			if stable >= 6:
				return true
		else:
			stable = 0
	return false


func settle(label: String, timeout_s: float, want_zone: int) -> bool:
	var converged := settle_quiet(timeout_s)
	var at: Array = []
	for i in 5:
		at.append(sim.people[i].p)
	for k in 8:
		step_once(DT)
	var stayed := true
	for i in 5:
		if (sim.people[i].p as Vector2).distance_to(at[i]) > 0.006:
			stayed = false
	ok(converged and stayed, "settle_timeout", label + " 未在限时内停稳或停稳后漂移", {"converged": converged, "stayed": stayed, "states": states_snapshot()})
	var in_zone := true
	for i in 5:
		if int(sim.people[i].zone) != want_zone:
			in_zone = false
	ok(in_zone, "settle_wrong_zone", label + " 五只未全部到达目标区", {"want": want_zone, "states": states_snapshot()})
	ok(not bool(app.arcade.active), "arcade_activated", label + " 电玩小游戏意外激活", {})
	return converged and stayed and in_zone


# ---------------- Fixture（只在开局摆放；之后全部位移来自真实按键/回调） ----------------

func place_team(center: Vector2, leader: int, zone: int) -> void:
	release_keys()
	if ui.page != "":
		ui.show_page("")
	ui.panel.hide()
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
	sim.minutes = 720.0
	sim.selected = leader
	sim.teams = [[0, 1, 2, 3, 4]]
	var slots: Array = []
	for rnk in range(1, 5):
		var q: Vector2 = sim.position_for(zone, center, rnk)
		if not sim.nav.allows(zone, q):
			q = center
		slots.append(q)
	var fi := 0
	for i in 5:
		sim.clear(i)
		var a: Dictionary = sim.people[i]
		a.zone = zone
		a.p = center if i == leader else slots[fi]
		if i != leader:
			fi += 1
		a.moving = false
		a.waiting = false
	sim.bag.money = 9999
	cur_clerk = null
	cur_work = null
	app._update_view(0.0)


func close_page_quiet() -> void:
	if ui.page != "":
		tap(KEY_ESCAPE)
		if ui.page != "":
			ui.show_page("")
	ok(ui.page == "", "page_close", "按 Esc 后采买/背包页未关闭", {"page": ui.page})


# ---------------- UI 内容读取与按钮点击 ----------------

func collect_buttons(node: Node) -> Array:
	var out: Array = []
	if node is BaseButton:
		out.append(node)
	for c in node.get_children():
		out.append_array(collect_buttons(c))
	return out


func collect_labels(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append(node)
	for c in node.get_children():
		out.append_array(collect_labels(c))
	return out


func plus_buttons(node: Node) -> Array:
	# 外卖点单页：每个商品的「＋」按钮带 product / price 两个 meta
	var out: Array = []
	for b in collect_buttons(node):
		if b.has_meta("product"):
			out.append(b)
	return out


func plus_button(item: String) -> BaseButton:
	for b in plus_buttons(ui.content):
		if item == "" or str(b.get_meta("product")) == item:
			return b
	return null


func row_of(btn: Node) -> Node:
	# 从加号按钮上溯到 ui.content 的直接子行（商品行）
	if btn == null:
		return null
	var row: Node = btn
	while row.get_parent() != null and row.get_parent() != ui.content:
		row = row.get_parent()
	return row if row.get_parent() == ui.content else null


func row_texts(btn: Node) -> Array:
	# 商品行内的全部文案（品名、价格/角标行）
	var row: Node = row_of(btn)
	var out: Array = []
	if row == null:
		return out
	for l in collect_labels(row):
		out.append(str(l.text))
	return out


func counter_spot(z: int) -> Vector2:
	return Vector2(7.26, 2.83)


func closed_time_for(name: String) -> int:
	var h: Array = Catalog.hours(name)
	if h.is_empty():
		return -1
	var close_min := int(h[1]) * 60 + 30
	if close_min >= 1440:
		return 0
	if close_min <= int(h[0]) * 60:
		return -1
	return close_min


func goods_audit(label: String, shop_name: String) -> Dictionary:
	var info := {"shop": shop_name, "items": [], "header": "", "badge": str(ui.badge.text)}
	var stock: Dictionary = Catalog.items(shop_name)
	var h: Array = Catalog.hours(shop_name)
	var opened: bool = sim.open(shop_name)
	# 页面标题与店名
	if Catalog.has_shop(shop_name):
		ok(info.badge.contains(shop_name), "badge_shop_name", label + " 采买页标题缺少店名", {"badge": info.badge})
		ok(info.badge.contains(Sim.HEROES[sim.selected]), "badge_hero", label + " 采买页标题缺少当前角色", {"badge": info.badge})
	# 营业表头
	for l in collect_labels(ui.content):
		var t := str(l.text)
		if t.contains(":00") and t.contains("¥"):
			info.header = t
			break
	ok(info.header != "", "header_hours_missing", label + " 采买页缺少营业/余额表头", {"shop": shop_name})
	if info.header != "":
		ok(info.header.contains("%02d:00" % int(h[0])) and info.header.contains("%02d:00" % int(h[1])), "header_hours_text", label + " 表头时段与 Catalog.hours 不符", {"header": info.header, "hours": [int(h[0]), int(h[1])]})
		var want_word := "营业中" if opened else "已打烊"
		ok(info.header.contains(want_word), "header_open_state", label + " 表头营业状态与 sim.open 不符", {"header": info.header, "want": want_word})
		ok(info.header.contains("¥ %d" % sim.bag.money), "header_money", label + " 表头余额显示不对", {"header": info.header, "money": sim.bag.money})
	# 店铺介绍
	if Catalog.has_shop(shop_name) and str(Catalog.intro(shop_name)) != "":
		var intro_found := false
		for l2 in collect_labels(ui.content):
			if str(l2.text).contains(str(Catalog.intro(shop_name))):
				intro_found = true
				break
		ok(intro_found, "intro_missing", label + " 采买页缺少店铺介绍", {"shop": shop_name})
	# 货架逐项核对（加号 meta 的品名/价格、禁用态、行内角标）
	var seen := {}
	var order: Array = []
	for b in plus_buttons(ui.content):
		var item: String = str(b.get_meta("product"))
		var price := int(b.get_meta("price"))
		order.append(item)
		info.items.append(item)
		if seen.has(item):
			ok(false, "goods_dup", label + " 商品重复出现", {"shop": shop_name, "item": item})
		seen[item] = true
		if not stock.has(item):
			ok(false, "goods_unknown", label + " 货架按钮不在本店 Catalog.items 内（串货）", {"shop": shop_name, "item": item, "price": price})
			continue
		if price != int(stock[item]):
			ok(false, "goods_price", label + " 商品价格与货架表不符", {"shop": shop_name, "item": item, "ui": price, "catalog": int(stock[item])})
		var want_disabled: bool = (not opened) or sim.bag.money < int(stock[item])
		ok(bool(b.disabled) == want_disabled, "goods_disabled", label + " 商品加号按钮禁用态不对", {"shop": shop_name, "item": item, "disabled": b.disabled, "want": want_disabled, "money": sim.bag.money})
		var texts: Array = row_texts(b)
		var owned: int = int(sim.bag.items(sim.selected).get(item, 0))
		if owned > 0:
			var owned_mark := false
			for t in texts:
				if t.contains("已有 %d" % owned):
					owned_mark = true
					break
			ok(owned_mark, "goods_owned_mark", label + " 已持有商品缺少角标", {"shop": shop_name, "item": item, "owned": owned, "row": to_jsonable(texts)})
		if opened and sim.bag.money < int(stock[item]):
			var poor_mark := false
			for t2 in texts:
				if t2.contains("余额不足"):
					poor_mark = true
					break
			ok(poor_mark, "goods_poor_mark", label + " 余额不足商品缺少角标", {"shop": shop_name, "item": item, "row": to_jsonable(texts)})
	ok(seen.size() == stock.size(), "goods_set", label + " 页面货架与本店 Catalog.items 不一致", {"page": to_jsonable(seen.keys()), "catalog": to_jsonable(stock.keys())})
	ok(not seen.is_empty(), "goods_empty", label + " 采买页没有任何商品按钮", {"shop": shop_name})
	# 分区菜单的排序：招牌现做（非 BASICS）在随手带走（BASICS）之前
	if int(sim.actor().zone) in MENU_ZONE_SECTIONS:
		var seen_basics := false
		var order_ok := true
		for it in order:
			if Sim.Pantry.PRICES.has(it):
				seen_basics = true
			elif seen_basics:
				order_ok = false
		ok(order_ok, "menu_section_order", label + " 招牌现做/随手带走分区顺序不对", {"order": to_jsonable(order)})
	# 入座按钮（店内页面：分类签/入座签在 ui.panel 子树，不在货架里）
	if Catalog.has_shop(shop_name):
		var sit_btn := ""
		for b2 in collect_buttons(ui.panel):
			var bt := str(b2.text)
			if bt == "去窗边坐一坐" or bt == "一起起身":
				sit_btn = bt
				break
		var want_sit := "一起起身" if int(app.art.table_zone) == int(sim.actor().zone) else "去窗边坐一坐"
		ok(sit_btn == want_sit, "page_sit_button", label + " ui.panel 子树的入座/起身按钮文案不对", {"got": sit_btn, "want": want_sit})
	return info


func open_page_f(z: int, label: String) -> bool:
	send_f()
	var opened: bool = ui.page == "采买"
	if not opened:
		ok(false, "f_page_expect", label + " 按 F 未打开采买页", {"zone": z, "page": ui.page, "cashier": Shops.cashier(z)})
		close_page_quiet()
		return false
	var want_shop: String = Shops.cashier(z)
	ok(str(ui.shop) == want_shop, "page_shop_mismatch", label + " 采买页店铺名不是 cashier(zone) 返回值", {"zone": z, "ui_shop": ui.shop, "cashier": want_shop})
	return true


func click_item(label: String, shop_name: String, want_item: String = "", want_goal: Vector2 = Vector2.INF, expect_task: bool = true, times: int = 1) -> Dictionary:
	# 外卖点单新契约：点「＋」只入购物车（meta product/price），点 ui.orders.checkout 才下单排队
	var target: BaseButton = plus_button(want_item)
	if target == null:
		ok(false, "buy_button_missing", label + " 采买页找不到商品加号按钮", {"want": want_item, "shop": shop_name})
		return {}
	var item: String = str(target.get_meta("product"))
	var price := int(target.get_meta("price"))
	var leader: Dictionary = sim.actor()
	var hero_idx: int = sim.selected
	var out := {
		"item": item, "price": price, "qty": times, "hero": hero_idx,
		"money_before": sim.bag.money,
		"bag_before": sim.bag.items(hero_idx),
		"disabled": bool(target.disabled),
	}
	var tasks_before: int = leader.tasks.size()
	if not expect_task:
		# 闭店/余额不足：加号与确认下单按钮都禁用，点击即拦截，不入车不排队不扣款
		target.pressed.emit()
		ok(ui.orders.cart.is_empty(), "blocked_cart_empty", label + " 点击加号后购物车应保持为空", {"item": item, "cart": to_jsonable(ui.orders.cart)})
		var co0: BaseButton = ui.orders.checkout
		if co0 != null:
			ok(bool(co0.disabled), "blocked_checkout_disabled", label + " 拦截流确认下单按钮应禁用", {"item": item, "text": str(co0.text)})
			co0.pressed.emit()
		ok(leader.tasks.size() == tasks_before, "blocked_no_task", label + " 拦截流不应排队", {"item": item, "tasks": leader.tasks.size()})
		return out
	for k in times:
		# 每次点击都会触发 rebuild 重建货架，必须重新定位加号按钮
		var cur: BaseButton = plus_button(item)
		if cur == null:
			ok(false, "buy_button_missing", label + " 第 %d 次点击时加号按钮丢失" % (k + 1), {"item": item})
			return out
		cur.pressed.emit()
	ok(int(ui.orders.cart.get(item, 0)) == times, "cart_qty", label + " 加号点击后购物车份数不对", {"item": item, "want": times, "cart": to_jsonable(ui.orders.cart)})
	if ui.orders.total != null:
		ok(str(ui.orders.total.text).contains("已选 %d 份" % times), "cart_total", label + " 合计按钮份数显示不对", {"text": str(ui.orders.total.text), "want": times})
	ok(leader.tasks.size() == tasks_before, "plus_no_task", label + " 点加号不应直接排队（确认下单才排队）", {"item": item, "tasks": leader.tasks.size()})
	var checkout: BaseButton = ui.orders.checkout
	if checkout == null:
		ok(false, "checkout_missing", label + " 点单页缺少确认下单按钮", {"item": item})
		return out
	checkout.pressed.emit()
	ok(ui.page == "", "checkout_closes_page", label + " 确认下单后点单页应自动关闭", {"page": ui.page})
	var queued := false
	var qz := -999
	var goal_ok := true
	var qgoal := Vector2.INF
	if leader.tasks.size() > tasks_before:
		var t: Dictionary = leader.tasks.back()
		queued = str(t.kind) == "购物" and str(t.item) == item
		qz = int(t.z)
		qgoal = t.goal if t.goal is Vector2 else Vector2.INF
		if want_goal.is_finite() and qgoal.is_finite():
			goal_ok = qgoal.distance_to(want_goal) < 0.01
	ok(queued, "buy_task_missing", label + " 确认下单未追加购物行程", {"item": item, "zone": int(leader.zone), "msg": str(sim.message)})
	ok(qz == int(leader.zone), "buy_task_zone", label + " 购物行程目标区与下单时的店不符（串单）", {"task_z": qz, "zone": int(leader.zone), "item": item})
	if want_goal.is_finite():
		ok(goal_ok, "buy_task_goal", label + " 购物行程落点不是本店柜台/所在座位（串单）", {"task_goal": pa(qgoal), "want": pa(want_goal)})
	ok(str(sim.message).contains("已安排"), "buy_say", label + " 确认下单没有安排提示", {"msg": str(sim.message)})
	return out


func bags_match(now: Dictionary, was: Dictionary) -> bool:
	if now.size() != was.size():
		return false
	for key in was:
		if int(now.get(key, 0)) != int(was[key]):
			return false
	return true


func finish_buy_success(label: String, b: Dictionary, z: int, res: Dictionary, timeout_s: float = 22.0) -> void:
	close_page_quiet()
	var done := settle_quiet(timeout_s)
	var a: Dictionary = sim.actor()
	var shop_name: String = Shops.cashier(z)
	ok(done, "buy_settle_timeout", label + " 购买行程未在限时内完成", {"item": b.item, "tasks": a.tasks.size(), "busy": str(a.busy), "waiting": to_jsonable([bool(sim.people[0].waiting), bool(sim.people[1].waiting), bool(sim.people[2].waiting), bool(sim.people[3].waiting), bool(sim.people[4].waiting)]), "paths": to_jsonable([sim.people[0].path.size(), sim.people[1].path.size(), sim.people[2].path.size(), sim.people[3].path.size(), sim.people[4].path.size()]), "states": states_snapshot()})
	ok(int(a.zone) == z, "buy_wrong_zone", label + " 购买完成时领队不在目标店（疑似串单）", {"zone": int(a.zone), "want": z, "item": b.item})
	var qty := int(b.get("qty", 1))
	var money_ok: bool = sim.bag.money == int(b.money_before) - int(b.price) * qty
	ok(money_ok, "buy_money", label + " 扣款金额与 Catalog.price 不符", {"before": int(b.money_before), "after": sim.bag.money, "price": int(b.price), "qty": qty, "item": b.item})
	var bag_now: Dictionary = sim.bag.items(int(b.hero))
	ok(int(bag_now.get(b.item, 0)) == int(b.bag_before.get(b.item, 0)) + qty, "buy_bag", label + " 商品未入随身包", {"item": b.item, "qty": qty, "bag": to_jsonable(bag_now)})
	var want_note: String = shop_name + " · " + str(b.item) + " 已装进背包"
	var note_ok: bool = sim.book.size() > 0 and str(sim.book[0]).contains(want_note)
	ok(note_ok, "buy_note", label + " 手帐未按「店名 · 商品 已装进背包」记账", {"want": want_note, "book0": (str(sim.book[0]) if sim.book.size() else "")})
	ok(str(sim.message).contains(str(b.item)), "buy_msg", label + " 完成提示未含商品名", {"msg": str(sim.message)})
	res.buy = {"item": b.item, "price": int(b.price), "money_before": int(b.money_before), "money_after": sim.bag.money, "hero": Sim.HEROES[int(b.hero)]}


func finish_buy_closed(label: String, b: Dictionary, res: Dictionary) -> void:
	# 新契约：闭店拦截在点单页上（加号禁用 + 确认按钮显示「已打烊」），不入车、不排队、不扣款
	var leader: Dictionary = sim.actor()
	var co: BaseButton = ui.orders.checkout
	ok(co != null and str(co.text) == "已打烊", "closed_checkout_text", "闭店点单页确认按钮应显示已打烊", {"text": (str(co.text) if co != null else "null")})
	ok(co == null or bool(co.disabled), "closed_checkout_disabled", "闭店确认下单按钮应禁用", {"text": (str(co.text) if co != null else "null")})
	ok(ui.orders.cart.is_empty(), "closed_cart_kept", "闭店点击不应入车", {"cart": to_jsonable(ui.orders.cart), "item": b.item})
	ok(leader.tasks.is_empty(), "closed_task_blocked", "闭店点击不应排队", {"tasks": to_jsonable(leader.tasks), "item": b.item})
	ok(sim.bag.money == int(b.money_before), "closed_money_kept", "闭店点击不应扣款", {"before": int(b.money_before), "after": sim.bag.money, "item": b.item})
	ok(bags_match(sim.bag.items(int(b.hero)), b.bag_before), "closed_bag_kept", "闭店点击不应给货", {"item": b.item})
	ok(bool(b.disabled), "closed_btn_disabled", "闭店时商品加号按钮应禁用", {"item": b.item})
	res.closed = "ok"


func finish_buy_insufficient(label: String, b: Dictionary, res: Dictionary) -> void:
	var leader: Dictionary = sim.actor()
	var co: BaseButton = ui.orders.checkout
	ok(co == null or bool(co.disabled), "insufficient_checkout_disabled", label + " 余额不足时确认下单按钮应禁用", {"text": (str(co.text) if co != null else "null")})
	var poor_mark := false
	var texts: Array = row_texts(plus_button(b.item))
	for t in texts:
		if t.contains("余额不足"):
			poor_mark = true
			break
	ok(poor_mark, "insufficient_mark", label + " 余额不足商品行缺少角标", {"item": b.item, "row": to_jsonable(texts)})
	ok(ui.orders.cart.is_empty(), "insufficient_cart_kept", label + " 余额不足点击不应入车", {"cart": to_jsonable(ui.orders.cart), "item": b.item})
	ok(leader.tasks.is_empty(), "insufficient_task_blocked", label + " 余额不足点击不应排队", {"tasks": to_jsonable(leader.tasks), "item": b.item})
	ok(sim.bag.money == int(b.money_before), "insufficient_money_kept", label + " 余额不足点击不应扣款", {"before": int(b.money_before), "after": sim.bag.money, "item": b.item})
	ok(bags_match(sim.bag.items(int(b.hero)), b.bag_before), "insufficient_bag_kept", label + " 余额不足点击不应给货", {"item": b.item})
	ok(bool(b.disabled), "insufficient_btn_disabled", label + " 余额不足时商品加号按钮应禁用", {"item": b.item})
	res.insufficient = "ok"


# ---------------- Clerk / Work 观察 ----------------

func scan_extras(room: Node, keyword: String) -> Array:
	var out: Array = []
	var stack: Array = []
	for c in room.get_children():
		stack.append(c)
	while stack.size():
		var n: Node = stack.pop_back()
		if str(n.name).to_lower().contains(keyword):
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


func node_names(arr: Array) -> Array:
	var out: Array = []
	for n in arr:
		var s := str(n.name)
		var sc: Variant = n.get_script()
		if sc != null:
			s += "(" + str((sc as Script).resource_path) + ")"
		out.append(s)
	return out


# ---------------- 进出场（真实按键；只做交互前置，不做通行/边界测量） ----------------

func enter_room(z: int, leader: int, label: String, res: Dictionary) -> bool:
	place_team(Shops.street(z), leader, 0)
	var name: String = Shops.NAMES[z - Shops.FIRST]
	var act: String = Shops.action(0, sim.actor().p)
	ok(act == "Enter 进 " + name, "door_prompt", label + " 门点提示与店名不符", {"action": act, "want": "Enter 进 " + name})
	press_enter()
	var done := settle(label + " 进店", 30.0, z)
	var landing: Vector2 = Shops.landing(z)
	var d: float = sim.actor().p.distance_to(landing)
	ok(d < 0.5, "entry_landing", label + " 领队未停在 landing 点附近", {"p": pa(sim.actor().p), "landing": pa(landing), "d": snappedf(d, 0.01)})
	ok(app.art.stores.visible, "stores_visible", label + " 进店后 stores 容器不可见", {})
	var rn := "Room%d" % z
	var room: Node = app.art.stores.get_node_or_null(rn)
	ok(room != null and app.art.current_room == room, "current_room", label + " 当前房间节点不对", {"want": rn, "got": (str(app.art.current_room.name) if app.art.current_room != null else "null")})
	var cl: Array = []
	var wk: Array = []
	if room != null:
		cl = scan_extras(room, "clerk")
		wk = scan_extras(room, "work")
	cur_clerk = cl[0] if cl.size() else null
	cur_work = wk[0] if wk.size() else null
	if cl.size():
		clerk_any = true
	if wk.size():
		work_any = true
	res.clerk_nodes = node_names(cl)
	res.work_nodes = node_names(wk)
	if not cl.is_empty() or not wk.is_empty():
		# 契约：店内 Clerk/Work 仅在营业时可见（life_art.paint 按 sim.open 切换）
		var vis_ok := true
		for n in cl:
			var vis: Variant = n.get("visible")
			if vis != null and not bool(vis):
				vis_ok = false
		for n in wk:
			var vis2: Variant = n.get("visible")
			if vis2 != null and not bool(vis2):
				vis_ok = false
		ok(vis_ok, "clerk_work_hidden", label + " 营业时段店内 Clerk/Work 节点应可见", {"clerk": res.clerk_nodes, "work": res.work_nodes})
	res.entered = done and d < 0.5
	return res.entered


func exit_room(z: int, leader: int, label: String, res: Dictionary) -> bool:
	close_page_quiet()
	var act: String = Shops.action(z, sim.actor().p)
	ok(act.contains("Enter 出店"), "exit_prompt", label + " 室内落点缺少出店提示", {"action": act})
	press_enter()
	var done := settle(label + " 出店", 30.0, 0)
	var nb: int = Shops.nearby(sim.actor().p)
	ok(nb == z, "exit_door", label + " 出店后未回到本店门口", {"nearby": nb, "want": z, "p": pa(sim.actor().p)})
	res.exited = done and nb == z
	return res.exited


# ---------------- G 坐下 / 起身（shop_sit 已接入） ----------------

func probe_shop_sit(z: int, label: String, res: Dictionary) -> bool:
	# 立即读 G 的直接反馈（提示/行程/table_zone），再等五只走到窗边核对各一位，最后起身。
	send_g()
	var to_table := 0
	for i in 5:
		for t in sim.people[i].tasks:
			if str(t.label) == "去窗边坐下":
				to_table += 1
	var table_zone: int = int(app.art.table_zone)
	var queue_msg := str(sim.message)
	ok(queue_msg.contains("去窗边坐"), "sit_msg", label + " 第一次按 G 未提示去窗边坐", {"msg": queue_msg})
	ok(table_zone == z, "sit_table_zone", label + " G 后 art.table_zone 未指向本店", {"table_zone": table_zone, "want": z})
	ok(to_table == 5, "sit_tasks_five", label + " G 后未给五只各排一个座位行程", {"to_table": to_table})
	var seated := settle_quiet(9.0)
	var diners := {}
	for k in app.art.diners.keys():
		diners[int(k)] = float(app.art.diners[k])
	var seat_count := 0
	for k in diners:
		if diners[k] >= 0.0:
			seat_count += 1
	ok(seated, "sit_settle_timeout", label + " 五只未在限时内走到窗边座位", {"diners": to_jsonable(diners), "states": states_snapshot()})
	ok(seat_count == 5, "sit_all_five", label + " 五只未各占一位（art.diners）", {"diners": to_jsonable(diners)})
	res.g_sit = {"diners": to_jsonable(diners), "table_zone": table_zone, "msg": queue_msg}
	if seat_count < 5 and not sit_pend_done:
		sit_pend_done = true
		pend("G 坐下未见五只各一位，坐下语义待联调确认", {"zone": z, "diners": to_jsonable(diners)})
	# 起身
	send_g()
	var stood := settle_quiet(4.0)
	ok(str(sim.message).contains("起身"), "stand_msg", label + " 再次按 G 未提示起身", {"msg": str(sim.message)})
	ok(int(app.art.table_zone) == -1, "stand_table_zone", label + " 起身后 table_zone 未清", {"table_zone": int(app.art.table_zone)})
	ok(app.art.diners.is_empty(), "stand_diners_clear", label + " 起身后 diners 未清空", {"diners": to_jsonable(app.art.diners)})
	ok(stood, "stand_settle_timeout", label + " 起身后未停稳", {})
	return false


func sit_down(z: int, label: String) -> bool:
	# 只坐下不起身（供坐下购买/试吃复用）；返回领队是否已入座
	send_g()
	settle_quiet(9.0)
	var seated: bool = float(app.art.diners.get(sim.selected, -1.)) >= 0.0
	ok(seated, "sit_leader_seat", label + " 领队未入座", {"diners": to_jsonable(app.art.diners), "table_zone": int(app.art.table_zone)})
	return seated


func stand_up(label: String) -> void:
	send_g()
	var stood := settle_quiet(4.0)
	ok(str(sim.message).contains("起身"), "stand_msg", label + " 再次按 G 未提示起身", {"msg": str(sim.message)})
	ok(int(app.art.table_zone) == -1 and app.art.diners.is_empty(), "stand_table_zone", label + " 起身后座位状态未清", {"table_zone": int(app.art.table_zone), "diners": to_jsonable(app.art.diners)})
	ok(stood, "stand_settle_timeout", label + " 起身后未停稳", {})


# ---------------- 各类房间流程 ----------------

func visit_cashier_room(z: int, leader: int, extra_room6: bool, taste_room: bool) -> Dictionary:
	var name: String = Shops.NAMES[z - Shops.FIRST]
	var label := "z%d %s" % [z, name]
	phase = label
	var start_err := errors
	var cash: String = Shops.cashier(z)
	var res := {"zone": z, "name": name, "leader": Sim.HEROES[leader], "cashier": cash, "errors_added": 0}
	if not Catalog.has_shop(cash) or Catalog.hours(cash).is_empty():
		ok(false, "catalog_missing", label + " cashier 店名不在 Catalog 或缺营业时间，跳过采买流", {"cashier": cash})
		pend(label + " Catalog 缺店铺/营业时间，购买/闭店/余额流未测", {"cashier": cash})
		if not enter_room(z, leader, label, res):
			if int(sim.actor().zone) == z:
				press_enter()
				settle(label + " 兜底出店", 30.0, 0)
			res.errors_added = errors - start_err
			results.append(res)
			return res
		exit_room(z, leader, label, res)
		res.errors_added = errors - start_err
		results.append(res)
		return res
	if not enter_room(z, leader, label, res):
		if int(sim.actor().zone) == z:
			press_enter()
			settle(label + " 兜底出店", 30.0, 0)
		res.errors_added = errors - start_err
		results.append(res)
		return res
	# 室内提示行店名
	app._update_view(0.0)
	ui.render()
	var info_txt := str(ui.current.text)
	res.ui_info = info_txt
	ok(info_txt.contains(name), "info_shop_name", label + " 室内提示行缺少店名", {"info": info_txt})
	# G 坐下 / 起身（每店都测）
	if shop_sit_connected:
		probe_shop_sit(z, label, res)
	# F 采买页 + 货架
	if open_page_f(z, label):
		res.goods = goods_audit(label, cash)
		# 正价购买（页面保持打开：新契约下加号/确认下单都在点单页内）
		var buy1 := click_item(label + " 正价购买", cash, "", counter_spot(z))
		if not buy1.is_empty():
			finish_buy_success(label + " 正价购买", buy1, z, res)
		else:
			close_page_quiet()
		# 闭店（点击即拦截，不排队不扣款）
		var ct := closed_time_for(cash)
		if ct == 0:
			pend(label + " " + cash + " 全天营业，闭店流未测", {"hours": to_jsonable(Catalog.hours(cash))})
			res.closed = "skipped_24h"
		elif ct > 0:
			sim.minutes = float(ct)
			step_frames(3)
			if cur_clerk != null or cur_work != null:
				var open_vis := true
				if cur_clerk != null:
					var v1: Variant = cur_clerk.get("visible")
					if v1 != null and bool(v1):
						open_vis = false
				if cur_work != null:
					var v2: Variant = cur_work.get("visible")
					if v2 != null and bool(v2):
						open_vis = false
				ok(open_vis, "clerk_work_closed_visible", label + " 打烊后 Clerk/Work 应隐藏", {"clerk": res.clerk_nodes, "work": res.work_nodes, "minutes": ct})
			if open_page_f(z, label):
				var buy2 := click_item(label + " 闭店购买", cash, "", Vector2.INF, false)
				if not buy2.is_empty():
					finish_buy_closed(label + " 闭店购买", buy2, res)
				close_page_quiet()
			sim.minutes = 720.0
			step_frames(3)
			if cur_clerk != null or cur_work != null:
				var reopen_vis := true
				if cur_clerk != null:
					var v3: Variant = cur_clerk.get("visible")
					if v3 != null and not bool(v3):
						reopen_vis = false
				if cur_work != null:
					var v4: Variant = cur_work.get("visible")
					if v4 != null and not bool(v4):
						reopen_vis = false
				ok(reopen_vis, "clerk_work_reopen_hidden", label + " 恢复营业后 Clerk/Work 应重新可见", {"clerk": res.clerk_nodes, "work": res.work_nodes})
		# 余额不足（点击即拦截，不排队不扣款）
		var first_price := int(Catalog.price(cash, String(Catalog.items(cash).keys()[0])))
		sim.bag.money = first_price - 1
		if open_page_f(z, label):
			var buy3 := click_item(label + " 余额不足", cash, "", Vector2.INF, false)
			if not buy3.is_empty():
				finish_buy_insufficient(label + " 余额不足", buy3, res)
			close_page_quiet()
		sim.bag.money = 9999
	if extra_room6:
		room6_extras(label, res)
	if taste_room:
		seated_taste_section(label, res)
	exit_room(z, leader, label, res)
	res.errors_added = errors - start_err
	results.append(res)
	var g: Variant = res.get("goods")
	print("SHOP z=", z, " ", name, " cashier=", cash, " goods=", (int(g.items.size()) if g != null else -1), " errs+=", res.errors_added)
	return res


# ---------------- 房间 6 附加：非食物 / 背包存取 / 存档读档 ----------------

func box_button(text: String, dest_group: bool) -> BaseButton:
	var seen_dest_header := false
	for child in ui.content.get_children():
		if child is Label and str(child.text) == "转交到":
			seen_dest_header = true
			continue
		if child is HBoxContainer:
			for c in child.get_children():
				if c is BaseButton and str(c.text) == text:
					if seen_dest_header == dest_group:
						return c
	return null


func press_box(text: String, dest_group: bool, label: String) -> bool:
	var b: BaseButton = box_button(text, dest_group)
	if b == null:
		ok(false, "bag_box_missing", label + " 背包页找不到容器按钮 " + text, {"dest_group": dest_group})
		return false
	b.pressed.emit()
	return true


func find_item_row(item: String) -> Dictionary:
	var out := {"label": "", "eat": null, "transfer": null}
	for child in ui.content.get_children():
		if not (child is HBoxContainer):
			continue
		var lab: Label = null
		var btns: Array = []
		for c in child.get_children():
			if c is Label:
				lab = c
			elif c is BaseButton:
				btns.append(c)
		if lab != null and str(lab.text).begins_with(item):
			out.label = str(lab.text)
			for b in btns:
				if str(b.text) == "吃":
					out.eat = b
				elif str(b.text) == "转交":
					out.transfer = b
			break
	return out


func room6_extras(label: String, res: Dictionary) -> void:
	phase = label + " 非食物/存取"
	var hero_idx: int = sim.selected
	# 主购买已买入花束（本店首件商品）；此处直接对持有花束做非食物与存取核对
	var bag_snap: Dictionary = sim.bag.items(hero_idx)
	ok(int(bag_snap.get("花束", 0)) >= 1, "bouquet_owned", label + " 花束未在包内（非食物/存取前置）", {"bag": to_jsonable(bag_snap)})
	if int(bag_snap.get("花束", 0)) < 1:
		return
	# 账本层：花束不能吃
	var eat_ok: bool = sim.bag.eat(hero_idx, "花束")
	var eat_err: String = str(sim.bag.error)
	var bag_after_eat: Dictionary = sim.bag.items(hero_idx)
	ok(not eat_ok, "inedible_bag_kept", label + " bag.eat 花束竟成功", {"bag": to_jsonable(bag_after_eat)})
	ok(eat_err.contains("不能吃"), "inedible_msg", label + " bag.eat 未提示不能吃", {"error": eat_err})
	ok(int(bag_after_eat.get("花束", 0)) == int(bag_snap.get("花束", 0)), "inedible_bag_kept", label + " 吃花束失败但包变了", {"bag": to_jsonable(bag_after_eat)})
	# 界面层：背包页花束行只有「转交」，没有「吃」按钮（非食物按现行规则隐藏吃）
	tap(KEY_B)
	ok(ui.page == "背包", "bag_page", label + " 按 B 未打开背包页", {"page": ui.page})
	if ui.page != "背包":
		close_page_quiet()
		return
	if press_box(Sim.HEROES[hero_idx], false, label):
		var row := find_item_row("花束")
		ok(row.label != "", "bag_row_missing", label + " 背包页找不到花束行", {})
		ok(row.eat == null, "inedible_no_eat_btn", label + " 非食物花束不应出现「吃」按钮", {"row": row.label})
		# 存入公共包
		if row.transfer != null:
			var before_cnt: int = int(sim.bag.items(hero_idx).get("花束", 0))
			row.transfer.pressed.emit()
			ok(int(sim.bag.items(5).get("花束", 0)) >= 1, "transfer_store", label + " 转交后公共包没有花束", {"public": to_jsonable(sim.bag.items(5))})
			ok(int(sim.bag.items(hero_idx).get("花束", 0)) == before_cnt - 1, "transfer_store", label + " 转交后随身包花束未减一", {"bag": to_jsonable(sim.bag.items(hero_idx))})
			ok(str(sim.message).contains("已转交"), "transfer_msg", label + " 转交成功提示缺失", {"msg": str(sim.message)})
		else:
			ok(false, "bag_row_missing", label + " 花束行缺少「转交」按钮", {"row": row.label})
	# 取回
	if press_box("公共包", false, label) and press_box(Sim.HEROES[hero_idx], true, label):
		var row3 := find_item_row("花束")
		if row3.transfer != null:
			row3.transfer.pressed.emit()
			ok(sim.bag.items(hero_idx).get("花束", 0) >= 1, "transfer_back", label + " 取回后随身包没有花束", {"bag": to_jsonable(sim.bag.items(hero_idx))})
			ok(sim.bag.items(5).get("花束", 0) == 0, "transfer_back", label + " 取回后公共包仍有花束", {"public": to_jsonable(sim.bag.items(5))})
		else:
			ok(false, "bag_row_missing", label + " 公共包行缺少「转交」按钮", {"row": row3.label})
	close_page_quiet()
	# 存档 / 读档（写入隔离 user://）
	var done := settle_quiet(8.0)
	ok(done, "save_settle_timeout", label + " 存档前未停稳", {"states": states_snapshot()})
	var money0: int = sim.bag.money
	var minutes0: float = sim.minutes
	var p0: Vector2 = sim.actor().p
	var bag0: Dictionary = sim.bag.items(hero_idx)
	app.save_game()
	ok(str(sim.message).contains("进度已保存"), "save_msg", label + " 存档提示缺失", {"msg": str(sim.message)})
	ok(FileAccess.file_exists(app.user_save), "save_file", label + " 存档文件未写入隔离 user://", {"path": app.user_save})
	sim.bag.money = 77
	sim.minutes = 1234.0
	app.load_game()
	ok(str(sim.message).contains("已继续上次"), "load_msg", label + " 读档提示缺失", {"msg": str(sim.message)})
	ok(sim.bag.money == money0, "load_money", label + " 读档后金钱未还原", {"want": money0, "got": sim.bag.money})
	ok(sim.minutes == minutes0, "load_minutes", label + " 读档后时钟未还原", {"want": minutes0, "got": sim.minutes})
	ok(bags_match(sim.bag.items(hero_idx), bag0), "load_bag", label + " 读档后随身包未还原", {"want": to_jsonable(bag0), "got": to_jsonable(sim.bag.items(hero_idx))})
	ok(sim.actor().p.distance_to(p0) < 0.01, "load_pos", label + " 读档后领队位置未还原", {"want": pa(p0), "got": pa(sim.actor().p)})
	ok(int(sim.actor().zone) == 6, "load_zone", label + " 读档后不在店内", {"zone": int(sim.actor().zone)})
	res.storage = "ok"


# ---------------- 坐下购买 + 试吃（首个含食物货架的店） ----------------

func seated_taste_section(label: String, res: Dictionary) -> void:
	phase = label + " 坐下购买/试吃"
	var cash: String = Shops.cashier(sim.actor().zone)
	# 选一件本店货架上的食物
	var food_item := ""
	for item in Catalog.items(cash):
		if Catalog.is_food(item):
			food_item = item
			break
	if food_item == "":
		pend(label + " 本店货架无食物，坐下试吃未测", {"cashier": cash})
		return
	sim.bag.money = 9999
	if not sit_down(int(sim.actor().zone), label + " 坐下购买"):
		stand_up(label + " 坐下购买")
		return
	# 坐下状态下开页：表头应改为「送到桌边，取货时扣款」
	if not open_page_f(int(sim.actor().zone), label + " 坐下采买页"):
		stand_up(label + " 坐下购买")
		return
	var desk := false
	for l in collect_labels(ui.content):
		if str(l.text).contains("送到桌边"):
			desk = true
			break
	ok(desk, "seated_header", label + " 坐下时采买页未提示送到桌边", {"shop": cash})
	# 坐下购买：加号点 2 份 → 确认下单批量结算（行程落点=座位，一次消耗验证需要 ≥2 份）
	var b := click_item(label + " 坐下购买", cash, food_item, sim.actor().p, true, 2)
	if not b.is_empty():
		finish_buy_success(label + " 坐下购买", b, int(sim.actor().zone), res)
		# 重开页面（坐姿 + 持有食物 →「一起享用    商品 × 1」按钮出现，原「尝一口」）
		if open_page_f(int(sim.actor().zone), label + " 试吃页"):
			var share_btn: BaseButton = null
			for btn in collect_buttons(ui.content):
				var bt := str(btn.text)
				if bt.begins_with("一起享用") and bt.contains(food_item):
					share_btn = btn
					break
			ok(share_btn != null, "taste_button", label + " 坐下且持有食物时缺少「一起享用」按钮", {"item": food_item, "diners": to_jsonable(app.art.diners), "ready": bool(app.art.ready_to_share(sim.selected))})
			if share_btn != null:
				var bag_before: Dictionary = sim.bag.items(sim.selected)
				var held := int(bag_before.get(food_item, 0))
				ok(held >= 2, "taste_stock", label + " 试吃前置不足：应持有至少 2 份才能验证一次只消耗 1 份", {"item": food_item, "held": held})
				share_btn.pressed.emit()
				var left := int(sim.bag.items(sim.selected).get(food_item, 0))
				ok(left == held - 1, "taste_eat", label + " 一起享用未恰好消耗 1 份", {"item": food_item, "before": held, "after": left, "page": ui.page})
				ok(str(sim.book[0]).contains("大家分着吃了" + food_item), "taste_note", label + " 分享未按所点商品记手帐", {"book0": (str(sim.book[0]) if sim.book.size() else "")})
				ok(ui.page == "", "taste_page_closed", label + " 一起享用后点单页未关闭", {"page": ui.page})
			close_page_quiet()
	# 起身
	stand_up(label + " 坐下购买")
	res.seated = "ok"


# ---------------- 串单专项（远程与跨店提交） ----------------

func mismatch_section() -> void:
	phase = "串单专项"
	var loc:Array=Sim.Plan.PLACES["商店街"]
	var spot:=Vector2(loc[1],loc[2])
	place_team(spot,2,0)
	step_frames(4)
	app._update_view(0.0)
	ui.render()
	ok(app.near_name=="商店街","street_near_name","到达商店街路口",{})
	send_f()
	ok(ui.page!="采买" and ui.local_counter()=="","street_remote","街心不应直接点单",{})
	close_page_quiet()
	place_team(Shops.street(28),2,0)
	step_frames(4)
	app._update_view(0.0)
	send_f()
	ok(ui.shop==Shops.cashier(28) and ui.page=="采买","local_shop","门前可以外带",{})
	ui.orders.change(ui,"鹿角奶茶",1)
	ok(ui.orders.count()==1 and ui.orders.can_pay(ui),"cart_valid","当前位置可结账",{})
	var before:=int(sim.bag.money)
	sim.actor().p=Shops.street(24)
	app._update_view(0.)
	ok(ui.local_counter()==Shops.cashier(24) and not ui.orders.can_pay(ui),"cart_stale","到便利店后奶茶单失效",{})
	ui.orders.submit(ui)
	ui.purchase("鹿角奶茶",Shops.cashier(28))
	ok(int(sim.bag.money)==before and sim.actor().tasks.is_empty(),"no_cross_charge","旧单不可扣款或安排跑腿",{})
	close_page_quiet()


# ---------------- G 基线（街上 toggle_ground） ----------------

func g_baseline() -> void:
	phase = "G 基线"
	var leader := 0
	place_team(Vector2(10.0, 21.85), leader, 0)
	step_frames(4)
	var g0: bool = app.allow_ground
	var msg0 := str(sim.message)
	send_g()
	step_frames(4)
	var g1: bool = app.allow_ground
	var msg := str(sim.message)
	ok(g1 == (not g0), "g_toggle", "街上按 G 未翻转点地开关（现状行为）", {"before": g0, "after": g1, "msg": msg})
	ok(msg.contains("点地走动"), "g_message", "街上 G 提示语缺失", {"msg": msg, "msg0": msg0})
	for retry in 4:
		if app.allow_ground:
			break
		send_g()
		step_frames(2)
	ok(app.allow_ground == true, "g_restored", "G 基线结束点地开关未恢复开启", {"allow_ground": app.allow_ground})


# ---------------- 静态核对与能力探测 ----------------

func static_section() -> void:
	phase = "静态核对"
	ok(Shops.FIRST == 6 and Shops.DINER == 19 and Shops.UPSTAIRS == 29, "shop_const", "店铺常量变动", {"FIRST": Shops.FIRST, "DINER": Shops.DINER, "UPSTAIRS": Shops.UPSTAIRS})
	ok(Sim.AREAS.size() == 30, "areas_size", "AREAS 应为 6 区 + 24 店", {"size": Sim.AREAS.size()})
	for z in range(6, 30):
		ok(str(Sim.AREAS[z]) == str(Shops.NAMES[z - Shops.FIRST]), "area_name_map", "AREAS 与 NAMES 店名映射不符", {"z": z, "area": str(Sim.AREAS[z]), "name": str(Shops.NAMES[z - Shops.FIRST])})
		var room: Node = app.art.stores.get_node_or_null("Room%d" % z)
		ok(room != null, "room_node_missing", "缺少 Room 节点", {"z": z})
		ok(sim.nav.allows(z, Shops.landing(z)), "landing_walkable", "landing 点不可走", {"z": z, "landing": pa(Shops.landing(z))})
		if z <= 28:
			ok(sim.nav.allows(0, Shops.street(z)), "street_walkable", "street 门点不可走", {"z": z, "street": pa(Shops.street(z))})
			ok(Shops.nearby(Shops.street(z)) == z, "street_nearby", "门点 nearby 指向别店", {"z": z, "nearby": Shops.nearby(Shops.street(z))})
	# cashier 契约：真实店名，29同19
	for z in range(6, 29):
		var c: String = Shops.cashier(z)
		cash_map[z] = c
		ok(c == str(Shops.NAMES[z - Shops.FIRST]), "cashier_name", "cashier(zone) 应返回本店真实店名", {"z": z, "cashier": c, "want": str(Shops.NAMES[z - Shops.FIRST])})
		ok(Catalog.has_shop(c), "catalog_has_shop", "Catalog 缺少本店", {"z": z, "cashier": c})
		ok(not Catalog.hours(c).is_empty(), "catalog_hours", "Catalog 缺本店营业时间", {"z": z, "cashier": c})
		ok(not Catalog.items(c).is_empty(), "catalog_items", "Catalog 本店货架为空", {"z": z, "cashier": c})
		ok(sim.nav.allows(z, counter_spot(z)), "counter_spot_walkable", "本店柜台结账点不可走（购买无法排队）", {"z": z, "spot": pa(counter_spot(z))})
		for i in 5:
			ok(sim.nav.allows(z, app.art.AISLE[i]), "aisle_walkable", "窗边座位点不可走（坐下无法到位）", {"z": z, "i": i, "aisle": pa(app.art.AISLE[i])})
	ok(Shops.cashier(29) == Shops.cashier(19) and Shops.cashier(29) != "", "cashier_29_same_19", "29 的收银店名应与 19 相同（29同19）", {"29": Shops.cashier(29), "19": Shops.cashier(19)})
	cash_map[29] = Shops.cashier(29)
	ok(not Catalog.hours(Shops.cashier(29)).is_empty(), "catalog_hours", "29 的收银店（大排档）缺营业时间", {"cashier": Shops.cashier(29)})
	ok(Shops.street(29) == Shops.street(19), "upstairs_street_map", "29 的街面门点应与 19 相同", {"s29": pa(Shops.street(29)), "s19": pa(Shops.street(19))})
	ok(Shops.action(Shops.UPSTAIRS, Vector2(3.5, 5.64)) == "Enter 下楼", "upstairs_action", "29 层提示应为下楼", {"action": Shops.action(Shops.UPSTAIRS, Vector2(3.5, 5.64))})
	ok(Shops.action(Shops.DINER, Shops.landing(19)).contains("Enter 出店"), "diner_action", "19 层落点应提示出店", {"action": Shops.action(Shops.DINER, Shops.landing(19))})
	# 非食物前置：花束上架但不可食用
	ok(not Catalog.is_food("花束"), "bouquet_inedible", "花束应不可食用（非食物回归前置）", {"is_food": Catalog.is_food("花束")})
	ok(Catalog.price("小椿花舍", "花束") == 10, "bouquet_price", "小椿花舍花束价目不符", {"price": Catalog.price("小椿花舍", "花束")})
	shop_sit_connected = app.has_method("shop_sit")
	if not shop_sit_connected:
		pend("life.gd G shop_sit() 未接入：现状 G=toggle_ground，坐下核对未启用", {})
	# Clerk/Work 静态扫描：存在则 enter_room 时逐店核对可见性，未接入记 pending
	var any_clerk := false
	var any_work := false
	for z in range(6, 30):
		var room2: Node = app.art.stores.get_node_or_null("Room%d" % z)
		if room2 == null:
			continue
		if not scan_extras(room2, "clerk").is_empty():
			any_clerk = true
		if not scan_extras(room2, "work").is_empty():
			any_work = true
	clerk_any = any_clerk
	work_any = any_work
	if not clerk_any:
		pend("Room 下未发现 Clerk 节点：店员活动未接入，先回现状", {})
	if not work_any:
		pend("Room 下未发现 Work 节点：店务活动未接入，先回现状", {})
	print("MODE shop_sit=", shop_sit_connected, " clerk=", clerk_any, " work=", work_any, " rooms_with_cashier=", cash_map.size())


func input_selfcheck() -> void:
	phase = "input selftest"
	place_team(Vector2(10.0, 21.85), 0, 0)
	var before: Vector2 = sim.actor().p
	send_key(KEY_D, true)
	held_keys.append(KEY_D)
	for f in 10:
		step_once(DT)
	send_key(KEY_D, false)
	held_keys.erase(KEY_D)
	release_keys()
	var dx: float = sim.actor().p.x - before.x
	ok(dx > 0.8 and app.held.is_empty(), "key_pipeline", "KEY_D 未通过真实输入管线移动领队", {"dx": snappedf(dx, 0.01), "held": to_jsonable(app.held.keys())})


# ---------------- 二楼 29 专项（29同19：采买 + 上下楼） ----------------

func upstairs_section(leader: int) -> void:
	phase = "z29 灯下大排档二楼"
	var label := "z29 灯下大排档二楼"
	var start_err := errors
	var res := {"zone": 29, "name": str(Sim.AREAS[29]), "leader": Sim.HEROES[leader], "cashier": Shops.cashier(29), "errors_added": 0}
	place_team(Shops.street(19), leader, 0)
	press_enter()
	var in19 := settle(label + " 先进19", 30.0, 19)
	ok(in19, "entry_landing", label + " 未能先进入19层", {})
	var best := Vector2.INF
	var best_d := INF
	for ix in range(-16, 17):
		for iy in range(-16, 17):
			var q: Vector2 = Shops.STAIRS + Vector2(float(ix), float(iy)) * 0.1
			if not sim.nav.allows(19, q) or not Shops.is_stairs(19, q):
				continue
			if not sim.nav.clear(19, q, Shops.STAIRS):
				continue
			var d := q.distance_to(Shops.STAIRS)
			if d < best_d:
				best_d = d
				best = q
	ok(best.is_finite(), "stairs_point", label + " 未找到楼梯可站点", {})
	if best.is_finite():
		place_team(best, leader, 19)
		var act: String = Shops.action(19, sim.actor().p)
		ok(act == "Enter 上楼", "stairs_prompt", label + " 楼梯点提示不是上楼", {"action": act})
		press_enter()
		var up := settle(label + " 上楼", 30.0, 29)
		ok(up and sim.actor().p.distance_to(Shops.landing(29)) < 0.6, "up_landing", label + " 上楼后未停在二楼 landing", {"p": pa(sim.actor().p), "landing": pa(Shops.landing(29))})
		ok(app.art.current_room != null and str(app.art.current_room.name) == "Room29", "current_room", label + " 二楼房间节点不对", {"got": (str(app.art.current_room.name) if app.art.current_room != null else "null")})
		app._update_view(0.0)
		ui.render()
		var info := str(ui.current.text)
		res.ui_info = info
		ok(info.contains(str(Sim.AREAS[29])), "info_shop_name", label + " 提示行缺少二楼店名", {"info": info})
		# F 在二楼打开大排档采买页（29同19）
		if open_page_f(29, label):
			res.goods = goods_audit(label, Shops.cashier(29))
			# 二楼购买（页面保持打开：点加号入车 → 确认下单）
			var buy := click_item(label + " 二楼购买", Shops.cashier(29), "", counter_spot(29))
			if not buy.is_empty():
				finish_buy_success(label + " 二楼购买", buy, 29, res)
			else:
				close_page_quiet()
		# Enter 下楼
		press_enter()
		var down := settle(label + " 下楼", 30.0, 19)
		ok(down and sim.actor().p.distance_to(DOWN_LANDING) < 0.6, "down_landing", label + " 下楼后未落在一楼门内", {"p": pa(sim.actor().p), "want": pa(DOWN_LANDING)})
		press_enter()
		var out_done := settle(label + " 离店", 30.0, 0)
		var nb: int = Shops.nearby(sim.actor().p)
		ok(out_done and nb == 19, "exit_door", label + " 离店后未回到大排档门口", {"nearby": nb, "p": pa(sim.actor().p)})
	else:
		pend(label + " 楼梯不可站，上楼/下楼/二楼采买未测", {})
	res.errors_added = errors - start_err
	results.append(res)
	print("SHOP z=29 灯下大排档二楼 cashier=", Shops.cashier(29), " errs+=", res.errors_added)


# ---------------- 主流程 ----------------

func user_dir_is_isolated() -> bool:
	var ud := ProjectSettings.globalize_path("user://").replace("\\", "/")
	return ud.contains("builds/verify/open-shop/")


func run() -> void:
	print("== snow_open_shop start godot=", Engine.get_version_info().get("string"), " pid=", OS.get_process_id(), " ==")
	print("ENV display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(), " user_dir=", ProjectSettings.globalize_path("user://"))
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		print("FATAL require headless and Dummy audio")
		quit(2)
		return
	if not user_dir_is_isolated():
		print("FATAL user:// not inside open-shop isolated APPDATA; abort to protect player saves")
		quit(2)
		return
	var start_ms := Time.get_ticks_msec()
	app = load("res://snow_street/life.tscn").instantiate()
	if app == null:
		print("FATAL cannot instantiate life.tscn")
		quit(2)
		return
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	app.user_save = "user://snow_open_shop_test_save.cfg"
	app.ui.motion_off = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_RES))
	sim = app.sim
	ui = app.ui
	ok(sim != null and sim.people.size() == 5, "sim_init", "life.tscn sim 未就绪或缺五只", {})
	input_selfcheck()
	static_section()
	g_baseline()
	mismatch_section()
	# 试吃店：第一个货架含食物的房间（跳过 6：花束房已承载存取专项）
	var taste_zone := -1
	for z in range(7, 29):
		for item in Catalog.items(Shops.cashier(z)):
			if Catalog.is_food(item):
				taste_zone = z
				break
		if taste_zone >= 0:
			break
	var idx := 0
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		var leader: int = idx % 5
		idx += 1
		visit_cashier_room(z, leader, z == 6, z == taste_zone)
	upstairs_section(1)
	# ---- 汇总 ----
	var elapsed := float(Time.get_ticks_msec() - start_ms) / 1000.0
	ok(results.size() == 24, "room_coverage", "应覆盖 Room6..Room29 共 24 个房间", {"covered": results.size()})
	var summary := {
		"godot": Engine.get_version_info().get("string"),
		"display": DisplayServer.get_name(),
		"audio": AudioServer.get_driver_name(),
		"user_dir": ProjectSettings.globalize_path("user://"),
		"checks": checks,
		"errors": errors,
		"rooms_covered": results.size(),
		"cashier_map": to_jsonable(cash_map),
		"shop_sit_connected": shop_sit_connected,
		"clerk_seen": clerk_any,
		"work_seen": work_any,
		"taste_zone": taste_zone,
		"pending_count": pending.size(),
		"category_counts": to_jsonable(cat_counts),
		"elapsed_s": snappedf(elapsed, 0.01),
	}
	var report := summary.duplicate(true)
	report.rooms = results
	report.failures = failures
	report.pending = pending
	var f := FileAccess.open(OUT_RES + "/report.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(to_jsonable(report), "  "))
		f.close()
	else:
		print("WARN cannot write report.json: ", FileAccess.get_open_error())
	var f2 := FileAccess.open(OUT_RES + "/failures.txt", FileAccess.WRITE)
	if f2 != null:
		for item in failures:
			f2.store_line(JSON.stringify(to_jsonable(item)))
		f2.close()
	var f3 := FileAccess.open(OUT_RES + "/pending.txt", FileAccess.WRITE)
	if f3 != null:
		for item in pending:
			f3.store_line(JSON.stringify(to_jsonable(item)))
		f3.close()
	print("SUMMARY ", JSON.stringify(to_jsonable(summary)))
	for item in pending:
		print("PENDING ", JSON.stringify(to_jsonable(item)))
	print("RESULT: ", "PASS" if errors == 0 else "FAIL")
	app.queue_free()
	await process_frame
	quit(1 if errors > 0 else 0)
