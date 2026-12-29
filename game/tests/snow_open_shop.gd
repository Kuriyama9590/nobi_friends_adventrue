extends SceneTree
## 雪灯街坊生活模式 营业/购买/同桌 回归工具（独立QA GLM，只读被测实现）。
##
## 2026-12-23 新契约：商户号 6..28 共 23 家；除 19（灯下大排档，只设露天五席）外
## 22 家有室内；29 仅用于识别旧存档，楼梯与上下楼玩法已删除。本工具随之改造：
## - 逐店（interior 6..28）真实 Enter 进出、F 采买页货架/价格/禁用态、正价购买到
##   Shops.checkout 本店柜台结算入包、余额不足与打烊页面拦截、非食物、背包转交、
##   隔离存读档（沿用原隔离目录 game/builds/verify/open-shop）；
## - G 入座仅限 Shops.has_table == {8,10,11,14,18,19,21,24,28}，营业中允许同桌：
##   五席入座/起身、席间点单送到桌边、「一起享用」恰耗一份；
##   席间分享只认 shop_catalog.gd 的 SERVED（非本店现成品与随身食材严格反例）；
## - 无座店严格反例：键（G）与采买页签（鼠标/触控可达 UI）都不得出现入座/堂食入口，
##   只能买走不摆桌；
## - 白鲸洗衣（27）机位 F 处理洗衣、不误开货单；本工具把 G 机位行程收回落客区后核对货单，
##   机位 F 与洗衣/烘衣/收篮链由 snow_wash.gd 专项覆盖；
## - 19 灯下大排档：街上 F 点单（即时外带，无行程）、Enter 不得进店（严格反例）、
##   G 露天五席（art.table_zone==0）、席间 F 点单与 SERVED 分享、G 离席、打烊拦截；
## - 摊车与自动贩卖机即时购买；远程点单/旧单失效；街上 G 点地基线；
## - 营业时钟专项（2026-12-23 契约细化）：以 19 露天大排档、11 半刻咖啡（普通有座）、
##   9 七宝杂货（无堂食）、24 雪灯便利店（全天店）为代表，覆盖凌晨 01:00、开门前 1 分钟、
##   准点开门、打烊前 1 分钟、准点打烊、23:59→00:00 跨零点与全天店：今日开业前 HUD 与
##   货单表头显示「未开门 · 今天 %02d:00 开门」，营业结束后到午夜显示「已打烊 · 明天开门」；
##   闭店仍可 F 看货单，但加号/确认下单禁用、点击不扣款不排队、不出现入座/堂食入口；
##   准点开门瞬间即可购买与入座（含 19 露天席），全天店凌晨与跨零点前后都可购买；
##   闭店时强按 G 只应答不排队（数「去窗边坐下/去灯笼下坐下」两种行程），且按真实时段
##   分开断言：清晨「还没开门，今天 %02d:00 再来吧」、打烊后「打烊啦，明天再来吧」，
##   与 HUD 提示日界一致不冲突；
## - 店员只在营业时段要求可见；打烊离柜回家由独立工具另测，这里不断言整点瞬间可见性。
##
## 与 snow_shop_walk.gd 的分工：23 家进出/外墙/错门由该工具单独回归（另跑），
## 本工具只做最小进出场（真实 Enter/F/G 按键）以满足室内交互前置，不重复通行测量。
##
## 运行约束：只允许无头静音后台运行，不截图不调用渲染帧不联网；独立 APPDATA 必须放在
## 正式工程 game/builds/verify/ 之下（启动即断言，保护玩家存档；open-shop、evening23 等
## 子目录均可）。报告随各隔离 APPDATA 私有写入 user://snow_open_shop_report/，互不覆盖；
## 不再写共享 res:// 路径，避免空目录与素材扫描误报。
## 命令（仓库根目录 PowerShell，沿用原 open-shop 隔离目录）：
##   New-Item -ItemType Directory -Force game/builds/verify/open-shop/appdata | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/open-shop/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_open_shop.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/open-shop').Path 'open-shop-run.log')

const Sim = preload("res://snow_street/life_state.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
const Catalog = preload("res://snow_street/shop_catalog.gd")
const Art = preload("res://snow_street/life_art.gd")

const DT := 0.05
## 测试档名每轮唯一（进程号与时间戳）：同一隔离 APPDATA 第二轮不会命中上一轮遗留存档，
## 不触发 life.gd 的存档覆盖确认框（save_guard 拦「已存在且非本会话写入」的档）；历史文件保留不删。
var save_tag := "%d_%d" % [OS.get_process_id(), int(Time.get_unix_time_from_system()*1000000.)]
## 报告产物随隔离 APPDATA 私有落盘（user:// 之内），目录缺失即创建；不同 APPDATA 互不冲突
const OUT_DIR := "user://snow_open_shop_report/"
## 采买页会分组显示「招牌现做/食材饮品」的店（与 order_sheet.build 的分组一致）
const SECTIONED := ["灯下大排档", "松风茶屋", "鹿角奶茶", "半刻咖啡", "青岚茶行", "月兔堂", "麦穗巷", "栗香记"]
## 新约定：有五人桌（含大排档露天席）的商户号
const TABLE_ZONES := [8, 10, 11, 14, 18, 19, 21, 24, 28]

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
var terrace_pend_done := false
var no_table_pend_done := false
var closing_pend_done := false
var art_seat_pend_done := false
var cur_clerk: Node = null
var cur_work: Node = null
## 营业时钟专项（clock_section）逐代表结果，随报告输出
var clock_out: Array = []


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
	# 新契约：结算柜台随店可变（Shops.checkout），不再用旧固定点
	return Shops.checkout(z)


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


func goods_audit(label: String, shop_name: String, wants_table: bool, street_page := false) -> Dictionary:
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
		if t.contains(":00") and t.contains("萝卜币"):
			info.header = t
			break
	ok(info.header != "", "header_hours_missing", label + " 采买页缺少营业/余额表头", {"shop": shop_name})
	if info.header != "":
		ok(info.header.contains("%02d:00" % int(h[0])) and info.header.contains("%02d:00" % int(h[1])), "header_hours_text", label + " 表头时段与 Catalog.hours 不符", {"header": info.header, "hours": [int(h[0]), int(h[1])]})
		var want_word := "营业中" if opened else "已打烊"
		ok(info.header.contains(want_word), "header_open_state", label + " 表头营业状态与 sim.open 不符", {"header": info.header, "want": want_word})
		ok(info.header.contains("萝卜币 %d 枚" % sim.bag.money), "header_money", label + " 表头余额显示不对", {"header": info.header, "money": sim.bag.money})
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
				if t2.contains("萝卜币不足"):
					poor_mark = true
					break
			ok(poor_mark, "goods_poor_mark", label + " 余额不足商品缺少角标", {"shop": shop_name, "item": item, "row": to_jsonable(texts)})
	ok(seen.size() == stock.size(), "goods_set", label + " 页面货架与本店 Catalog.items 不一致", {"page": to_jsonable(seen.keys()), "catalog": to_jsonable(stock.keys())})
	ok(not seen.is_empty(), "goods_empty", label + " 采买页没有任何商品按钮", {"shop": shop_name})
	# 分组菜单的排序：招牌现做（非 BASICS）在随手带走（BASICS）之前
	if shop_name in SECTIONED:
		var seen_basics := false
		var order_ok := true
		for it in order:
			if Sim.Pantry.PRICES.has(it):
				seen_basics = true
			elif seen_basics:
				order_ok = false
		ok(order_ok, "menu_section_order", label + " 招牌现做/随手带走分区顺序不对", {"order": to_jsonable(order)})
	# 入座/堂食入口（ui.panel 子树的签，orders.filters；键 G 之外的鼠标/触控入口）
	if Catalog.has_shop(shop_name):
		var sit_btn := ""
		for b2 in collect_buttons(ui.panel):
			var bt := str(b2.text)
			if bt in ["去窗边坐一坐", "一起起身", "堂食", "取餐后入座"]:
				sit_btn = bt
				break
		var indoors := int(sim.actor().zone) >= Shops.FIRST
		if not indoors:
			# 街面页（含大排档露天门前）：不得出现任何坐席/堂食入口，服务方式必须是外带
			ok(sit_btn == "", "page_no_sit_button", label + " 街面外带页不应出现坐席/堂食入口", {"got": sit_btn})
			if info.header != "":
				ok(info.header.contains("外带"), "page_takeout_word", label + " 街面页服务方式应标外带", {"header": info.header})
		elif wants_table:
			var want_sit := "一起起身" if int(app.art.table_zone) == int(sim.actor().zone) else "去窗边坐一坐"
			ok(sit_btn == want_sit, "page_sit_button", label + " 入座/起身签文案不对", {"got": sit_btn, "want": want_sit})
		else:
			ok(sit_btn == "", "page_no_sit_button", label + " 无座店采买页不应出现任何入座/堂食入口（只能买走）", {"got": sit_btn})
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
		ok(goal_ok, "buy_task_goal", label + " 购物行程落点不是本店 Shops.checkout 柜台/所在座位（串单）", {"task_goal": pa(qgoal), "want": pa(want_goal)})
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


func finish_buy_closed(label: String, b: Dictionary, res: Dictionary, expect: String = "已打烊") -> void:
	# 新契约：闭店拦截在点单页上（加号禁用 + 确认按钮显示闭店文案），不入车、不排队、不扣款。
	# 晚间打烊默认仍断言「已打烊」（不得改弱）；清晨未开门由时钟专项传「未开门」。
	var leader: Dictionary = sim.actor()
	var co: BaseButton = ui.orders.checkout
	ok(co != null and str(co.text) == expect, "closed_checkout_text", "闭店点单页确认按钮应显示" + expect, {"text": (str(co.text) if co != null else "null")})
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
		if t.contains("萝卜币不足"):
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


# ---------------- G 坐下 / 起身（仅 has_table 店） ----------------

func probe_shop_sit(z: int, label: String, res: Dictionary) -> bool:
	# 立即读 G 的直接反馈（提示/行程/table_zone），再等五只走到桌边核对各一位，最后起身。
	send_g()
	var to_table := 0
	for i in 5:
		for t in sim.people[i].tasks:
			if str(t.label) == "去窗边坐下":
				to_table += 1
	var table_zone: int = int(app.art.table_zone)
	var queue_msg := str(sim.message)
	ok(queue_msg.contains("去窗边坐"), "sit_msg", label + " 第一次按 G 未提示去桌边坐", {"msg": queue_msg})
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
	ok(seated, "sit_settle_timeout", label + " 五只未在限时内走到桌边座位", {"diners": to_jsonable(diners), "states": states_snapshot()})
	ok(seat_count == 5, "sit_all_five", label + " 五只未各占一位（art.diners）", {"diners": to_jsonable(diners)})
	res.g_sit = {"diners": to_jsonable(diners), "table_zone": table_zone, "msg": queue_msg}
	if seat_count < 5 and not sit_pend_done:
		sit_pend_done = true
		pend("G 坐下未见五只各一位，坐下语义待联调确认", {"zone": z, "diners": to_jsonable(diners)})
	if int(app.art.table_zone) == z and seat_count > 0:
		# 坐席保持：核对起身清桌
		send_g()
		var stood := settle_quiet(4.0)
		ok(str(sim.message).contains("起身"), "stand_msg", label + " 再次按 G 未提示起身", {"msg": str(sim.message)})
		ok(int(app.art.table_zone) == -1, "stand_table_zone", label + " 起身后 table_zone 未清", {"table_zone": int(app.art.table_zone)})
		ok(app.art.diners.is_empty(), "stand_diners_clear", label + " 起身后 diners 未清空", {"diners": to_jsonable(app.art.diners)})
		ok(stood, "stand_settle_timeout", label + " 起身后未停稳", {})
	elif not art_seat_pend_done:
		# 坐席未保持（桌边落位仍按固定座位核对）：起身无从谈起，记一条根因待联调
		art_seat_pend_done = true
		pend("桌边座位未按 Shops.aisle 落位：life_art 仍按固定座位核对入座，入座保持/起身/席间分食待集成后复测", {"zone": z, "table_zone": int(app.art.table_zone), "diners": to_jsonable(app.art.diners)})
	return seat_count >= 5


func probe_no_table(z: int, label: String, res: Dictionary) -> void:
	# 无座店严格反例：键（G）不得开桌，买走不摆桌
	send_g()
	var to_table := 0
	for i in 5:
		for t in sim.people[i].tasks:
			if str(t.label) == "去窗边坐下":
				to_table += 1
	var tz := int(app.art.table_zone)
	var msg := str(sim.message)
	ok(tz == -1, "no_table_sit_zone", label + " 无座店按 G 不应开桌", {"table_zone": tz, "msg": msg})
	ok(to_table == 0, "no_table_sit_tasks", label + " 无座店按 G 不应排座位行程", {"to_table": to_table})
	ok(not msg.contains("坐"), "no_table_sit_msg", label + " 无座店按 G 不应提示入座", {"msg": msg})
	ok(app.art.diners.is_empty(), "no_table_diners", label + " 无座店不应有任何人入座", {"diners": to_jsonable(app.art.diners)})
	res.no_table_g = {"table_zone": tz, "to_table": to_table, "msg": msg}
	if tz >= 0 or to_table > 0:
		# 现状运行时仍开桌：再按 G 起身还原，避免污染后续步骤
		send_g()
		settle_quiet(5.0)
		if not no_table_pend_done:
			no_table_pend_done = true
			pend("无座店按 G 仍入座：按 Shops.has_table 分流尚未接入，待联调后复测", {"zone": z, "table_zone": tz})
	settle_quiet(4.0)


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


## 仅在坐席保持时起身；坐席未保持（桌边落位未集成）直接返回，避免误触重新入座
func leave_if_seated(zone: int, label: String) -> void:
	if int(app.art.table_zone) == zone and not app.art.diners.is_empty():
		stand_up(label)


# ---------------- 同桌分享（SERVED 契约） ----------------

## 严格反例：非本店现成品（item）同桌分享必须被拒绝，不消耗不记账
func try_share_refuse(label: String, item: String) -> void:
	var bag0: Dictionary = sim.bag.items(sim.selected)
	var book0 := int(sim.book.size())
	ui.share(item)
	var bag1: Dictionary = sim.bag.items(sim.selected)
	ok(bags_match(bag1, bag0), "share_cross_refused", label + " 非本店现成品不得同桌分享（" + item + "）", {"bag_after": to_jsonable(bag1), "bag_before": to_jsonable(bag0)})
	ok(int(sim.book.size()) == book0, "share_cross_note", label + " 被拒绝的分享不得记手帐", {"item": item})
	if ui.page != "":
		close_page_quiet()


## 单次分享：按钮必须存在且只消耗一份、不扣款、记手帐、关页（调用方保证页面已开）
func share_once_btn(label: String, item: String) -> void:
	var share: BaseButton = null
	for btn in collect_buttons(ui.content):
		if str(btn.text).begins_with("一起享用") and str(btn.text).contains(item):
			share = btn
			break
	ok(share != null, "share_button_missing", label + " 缺「一起享用 " + item + "」按钮", {"page": ui.page, "bag": to_jsonable(sim.bag.items(sim.selected)), "diners": to_jsonable(app.art.diners)})
	if share == null:
		close_page_quiet()
		return
	var before := int(sim.bag.items(sim.selected).get(item, 0))
	var bal := int(sim.bag.money)
	share.pressed.emit()
	ok(int(sim.bag.items(sim.selected).get(item, 0)) == before - 1, "share_exact_one", label + " 分享未恰好消耗一份 " + item, {"before": before, "after": int(sim.bag.items(sim.selected).get(item, 0))})
	ok(int(sim.bag.money) == bal, "share_no_pay", label + " 分享不得扣款", {"bal": bal, "after": int(sim.bag.money)})
	ok(sim.book.size() > 0 and str(sim.book[0]).contains("大家分着吃了" + item), "share_note", label + " 分享未按所点商品记手帐", {"book0": (str(sim.book[0]) if sim.book.size() else "")})
	ok(ui.page == "", "share_page_closed", label + " 一起享用后点单页未关闭", {"page": ui.page})


## 断言「一起享用」列表只含本店 SERVED 品项（调用方保证页面已开、返回多余行）
func share_rows_outside_served(label: String, cash: String) -> Array:
	var served: Array = Catalog.SERVED.get(cash, [])
	var foreign: Array = []
	for btn in collect_buttons(ui.content):
		var bt := str(btn.text)
		if not bt.begins_with("一起享用"):
			continue
		var hit := false
		for it in served:
			if bt.contains(str(it)):
				hit = true
				break
		if not hit:
			foreign.append(bt)
	ok(foreign.is_empty(), "share_menu_served_only", label + " 一起享用列表出现非本店 SERVED 品项", {"rows": to_jsonable(foreign), "served": to_jsonable(served), "bag": to_jsonable(sim.bag.items(sim.selected))})
	return foreign


# ---------------- 坐下购买 + 本店试吃（首个 SERVED 堂食店） ----------------

func seated_taste_section(label: String, res: Dictionary) -> void:
	phase = label + " 坐下购买/一起享用"
	var zone := int(sim.actor().zone)
	var cash: String = Shops.cashier(zone)
	var served: Array = Catalog.SERVED.get(cash, [])
	ok(not served.is_empty(), "served_missing", label + " 堂食店缺 SERVED 清单", {"shop": cash})
	var food_item := ""
	for item in Catalog.items(cash):
		if item in served:
			food_item = item
			break
	if food_item == "":
		pend(label + " 本店 SERVED 与货架无交集，坐下分食未测", {"cashier": cash})
		return
	sim.bag.money = 9999
	# 混合原料入包：别店可买的食材不属于本店 SERVED，只能外带不得同桌分享
	if not sim.bag.buy(sim.selected, "胡萝卜", "便利店"):
		pend(label + " 混合原料 fixture 失败", {"error": sim.bag.error})
	if not sit_down(zone, label + " 坐下购买"):
		if int(app.art.table_zone) == zone:
			stand_up(label + " 坐下购买")
		elif not art_seat_pend_done:
			art_seat_pend_done = true
			pend("桌边座位未按 Shops.aisle 落位：坐下购买/一起享用待集成后复测", {"zone": zone, "table_zone": int(app.art.table_zone)})
		return
	if not open_page_f(zone, label + " 坐下采买页"):
		if int(app.art.table_zone) == zone:
			stand_up(label + " 坐下购买")
		return
	var desk := false
	for l in collect_labels(ui.content):
		if str(l.text).contains("送到桌边"):
			desk = true
			break
	ok(desk, "seated_header", label + " 坐下时采买页未提示送到桌边", {"shop": cash})
	share_rows_outside_served(label + " 席间列表", cash)
	try_share_refuse(label + " 原料", "胡萝卜")
	# 反例探针收起页面：重开坐姿采买页再席间点单
	if not open_page_f(zone, label + " 重开席间页"):
		leave_if_seated(zone, label + " 坐下购买")
		return
	# 坐下购买：加号点 2 份 → 确认下单批量结算（行程落点=座位，一次消耗验证需要 ≥2 份）
	var b := click_item(label + " 坐下购买", cash, food_item, sim.actor().p, true, 2)
	if not b.is_empty():
		finish_buy_success(label + " 坐下购买", b, zone, res)
		# 重开页面（坐姿 + 持有食物 →「一起享用」按钮出现）
		if open_page_f(zone, label + " 试吃页"):
			share_once_btn(label, food_item)
			close_page_quiet()
	else:
		close_page_quiet()
	leave_if_seated(zone, label + " 坐下购买")
	res.seated = "ok"


# ---------------- 席间跨店分享严格反例（末个 SERVED 堂食店） ----------------

func seated_cross_section(label: String, res: Dictionary) -> void:
	phase = label + " 跨店分享反例"
	var zone := int(sim.actor().zone)
	var cash: String = Shops.cashier(zone)
	var served: Array = Catalog.SERVED.get(cash, [])
	sim.bag.money = 9999
	# fixture：别店现成品 + 混合原料（都不属于本店 SERVED）
	if not sim.bag.buy(sim.selected, "大排档炒饭", "灯下大排档"):
		pend(label + " 跨店现成品 fixture 失败", {"error": sim.bag.error})
	if not sim.bag.buy(sim.selected, "胡萝卜", "便利店"):
		pend(label + " 混合原料 fixture 失败", {"error": sim.bag.error})
	if not sit_down(zone, label + " 跨店分享"):
		if int(app.art.table_zone) == zone:
			stand_up(label + " 跨店分享")
		elif not art_seat_pend_done:
			art_seat_pend_done = true
			pend("桌边座位未按 Shops.aisle 落位：跨店分享反例待集成后复测", {"zone": zone, "table_zone": int(app.art.table_zone)})
		return
	if not open_page_f(zone, label + " 跨店分享页"):
		leave_if_seated(zone, label + " 跨店分享")
		return
	share_rows_outside_served(label + " 席间列表", cash)
	try_share_refuse(label + " 别店现成品", "大排档炒饭")
	try_share_refuse(label + " 原料", "胡萝卜")
	close_page_quiet()
	# 本店现成品仍可席间点单 + 分享
	if not open_page_f(zone, label + " 席间点单"):
		leave_if_seated(zone, label + " 跨店分享")
		return
	var food_item := ""
	for item in Catalog.items(cash):
		if item in served:
			food_item = item
			break
	if food_item == "":
		pend(label + " 本店 SERVED 与货架无交集，本店席间点单未测", {"cashier": cash})
		leave_if_seated(zone, label + " 跨店分享")
		return
	var b := click_item(label + " 席间本店点单", cash, food_item, sim.actor().p, true, 1)
	if not b.is_empty():
		finish_buy_success(label + " 席间本店点单", b, zone, res)
		if open_page_f(zone, label + " 本店分享页"):
			share_once_btn(label, food_item)
			close_page_quiet()
	else:
		close_page_quiet()
	leave_if_seated(zone, label + " 跨店分享")
	res.cross = "ok"


# ---------------- 街面即时购买（摊车 / 贩卖机 / 大排档露天点单共用） ----------------

func street_instant_buy(label: String, item: String, price: int) -> void:
	# 加号入车 → 确认下单 → 当场扣款入包；无跑腿行程、不进屋
	var leader: Dictionary = sim.actor()
	var hero := sim.selected
	var before_money := int(sim.bag.money)
	var bag_before: Dictionary = sim.bag.items(hero)
	var tasks_before := int(leader.tasks.size())
	var target := plus_button(item)
	ok(target != null, "buy_button_missing", label + " 缺商品加号按钮", {"item": item})
	if target == null:
		close_page_quiet()
		return
	target.pressed.emit()
	var co: BaseButton = ui.orders.checkout
	ok(co != null, "checkout_missing", label + " 缺确认下单按钮", {"item": item})
	if co != null:
		co.pressed.emit()
	ok(int(sim.bag.money) == before_money - price, "instant_pay", label + " 街面即时购买扣款金额不对", {"item": item, "before": before_money, "after": int(sim.bag.money), "price": price})
	ok(int(sim.bag.items(hero).get(item, 0)) == int(bag_before.get(item, 0)) + 1, "instant_bag", label + " 街面即时购买商品未入包", {"item": item})
	ok(int(leader.tasks.size()) == tasks_before, "instant_no_task", label + " 街面即时购买不应排队跑腿", {"item": item, "tasks": int(leader.tasks.size())})
	ok(int(sim.actor().zone) == 0, "instant_no_enter", label + " 街面即时购买不得进屋", {"zone": int(sim.actor().zone)})


func street_buys_section() -> void:
	phase = "摊车与贩卖机"
	# 自动贩卖机：正面站定按 F，当场取货
	place_team(Vector2(-27.072, -34.85), 3, 0)
	ok(Sim.Plan.Walk.machine_at(sim.actor().p) >= 0, "vending_spot", "未站进贩卖机正面交易区", {"p": pa(sim.actor().p)})
	send_f()
	if ok(ui.page == "采买" and ui.shop == Catalog.VENDING_NAME, "vending_page", "贩卖机前按 F 应开贩卖机货单", {"page": ui.page, "shop": ui.shop}):
		street_instant_buy("贩卖机购买", "橘子汽水", Catalog.price(Catalog.VENDING_NAME, "橘子汽水"))
	else:
		close_page_quiet()
	# 夜市摊车：Enter 打开本摊专属点单，当场取货
	place_team(Vector2(-19.35, -45.0), 4, 0)
	ok(app.north.stall(sim.actor().p, app.CART_X) == "炭火串烧", "cart_spot", "未站进阿炭串烧摊位区", {"p": pa(sim.actor().p), "stall": app.north.stall(sim.actor().p, app.CART_X)})
	ok(Shops.nearby(sim.actor().p) < 0, "cart_not_shop", "摊位点不得误触商店门", {"nearby": Shops.nearby(sim.actor().p)})
	press_enter()
	if ok(ui.page == "采买" and ui.shop == "阿炭串烧", "cart_page", "摊车前按 Enter 应开本摊点单", {"page": ui.page, "shop": ui.shop}):
		street_instant_buy("摊车购买", "炭火串烧", Catalog.price("阿炭串烧", "炭火串烧"))
	else:
		close_page_quiet()


# ---------------- 各类房间流程 ----------------

func visit_cashier_room(z: int, leader: int, do_storage: bool, seat_flow: String) -> Dictionary:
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
		else:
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
	# G 坐下 / 起身：只允许 has_table 店；无座店按严格反例核对
	if shop_sit_connected:
		if Shops.has_table(z):
			probe_shop_sit(z, label, res)
		else:
			probe_no_table(z, label, res)
			if z == Shops.LAUNDRY:
				# 27 的 G 是去机位洗围巾的捷径，会离开落客区；F 看货单是空机位的另一条交互。
				# 先按夹具回原点，逐项保留闭店/余额拦截与货架检查，机位 F 由 snow_wash.gd 专测。
				place_team(Shops.landing(z), leader, z)
	# F 采买页 + 货架
	if open_page_f(z, label):
		res.goods = goods_audit(label, cash, Shops.has_table(z))
		# 正价购买（页面保持打开：新契约下加号/确认下单都在点单页内）
		var buy1 := click_item(label + " 正价购买", cash, "", counter_spot(z))
		if not buy1.is_empty():
			finish_buy_success(label + " 正价购买", buy1, z, res)
		else:
			close_page_quiet()
		# 闭店（点击即拦截，不排队不扣款）。店员打烊离柜回家由独立工具另测，
		# 这里只核对交易拒绝，不断言整点瞬间店员可见性。
		var ct := closed_time_for(cash)
		if ct == 0:
			# 全天店无打烊流；凌晨/跨零点/全时段营业由 clock_section 专项覆盖（代表 24 号店），
			# 这里不再记 pending，只记 res.closed 供汇总查看。
			res.closed = "all_day_clock_section"
		elif ct > 0:
			sim.minutes = float(ct)
			step_frames(3)
			if open_page_f(z, label):
				var buy2 := click_item(label + " 闭店购买", cash, "", Vector2.INF, false)
				if not buy2.is_empty():
					finish_buy_closed(label + " 闭店购买", buy2, res)
				close_page_quiet()
			sim.minutes = 720.0
			step_frames(3)
			if not closing_pend_done:
				closing_pend_done = true
				pend("打烊离柜回家为独立测试（SNOW-003 另做），本工具不断言整点瞬间店员可见性", {})
		# 余额不足（点击即拦截，不排队不扣款）
		var first_price := int(Catalog.price(cash, String(Catalog.items(cash).keys()[0])))
		sim.bag.money = first_price - 1
		if open_page_f(z, label):
			var buy3 := click_item(label + " 余额不足", cash, "", Vector2.INF, false)
			if not buy3.is_empty():
				finish_buy_insufficient(label + " 余额不足", buy3, res)
			close_page_quiet()
		sim.bag.money = 9999
	if do_storage:
		room6_extras(label, res)
	if seat_flow == "taste":
		seated_taste_section(label, res)
	elif seat_flow == "cross":
		seated_cross_section(label, res)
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
	ok(int(sim.actor().zone) < Shops.UPSTAIRS, "load_zone_range", label + " 读档区号必须落在 0..28（29 只识别旧档）", {"zone": int(sim.actor().zone)})
	res.storage = "ok"


# ---------------- 串单专项（远程与跨店提交） ----------------

func mismatch_section() -> void:
	phase = "串单专项"
	var loc: Array = Sim.Plan.PLACES["商店街"]
	var spot := Vector2(loc[1], loc[2])
	place_team(spot, 2, 0)
	step_frames(4)
	app._update_view(0.0)
	ui.render()
	ok(app.near_name == "商店街", "street_near_name", "到达商店街路口", {})
	send_f()
	ok(ui.page != "采买" and ui.local_counter() == "", "street_remote", "街心不应直接点单", {})
	close_page_quiet()
	place_team(Shops.street(28), 2, 0)
	step_frames(4)
	app._update_view(0.0)
	send_f()
	ok(ui.shop == Shops.cashier(28) and ui.page == "采买", "local_shop", "门前可以外带", {})
	ui.orders.change(ui, "鹿角奶茶", 1)
	ok(ui.orders.count() == 1 and ui.orders.can_pay(ui), "cart_valid", "当前位置可结账", {})
	var before := int(sim.bag.money)
	sim.actor().p = Shops.street(24)
	app._update_view(0.)
	ok(ui.local_counter() == Shops.cashier(24) and not ui.orders.can_pay(ui), "cart_stale", "到便利店后奶茶单失效", {})
	ui.orders.submit(ui)
	ui.purchase("鹿角奶茶", Shops.cashier(28))
	ok(int(sim.bag.money) == before and sim.actor().tasks.is_empty(), "no_cross_charge", "旧单不可扣款或安排跑腿", {})
	close_page_quiet()


# ---------------- G 基线（街上远离大排档时 toggle_ground） ----------------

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
	ok(Shops.NAMES.size() == 23, "names_size", "商户名应恰为 23 家（6..28）", {"size": Shops.NAMES.size()})
	ok(Sim.AREAS.size() == 29, "areas_size", "AREAS 应为 6 区 + 23 店（不再有 29 二楼）", {"size": Sim.AREAS.size()})
	# interior 契约：6..28 除 19 外都是室内；0 与 29 都不是
	for z in range(6, 29):
		ok(Shops.interior(z) == (z != Shops.DINER), "interior_map", "interior(zone) 与新契约不符", {"z": z, "interior": Shops.interior(z)})
	ok(not Shops.interior(0) and not Shops.interior(29), "interior_edge", "0 与 29 不应是室内", {"i0": Shops.interior(0), "i29": Shops.interior(29)})
	# has_table 恰为 8,10,11,14,18,19,21,24,28
	var got_tables: Array = []
	for z in range(6, 29):
		if Shops.has_table(z):
			got_tables.append(z)
	ok(got_tables == TABLE_ZONES, "has_table_map", "has_table 店集与新约定不符", {"got": to_jsonable(got_tables), "want": to_jsonable(TABLE_ZONES)})
	# 楼梯玩法删除：不应再有 is_stairs 等楼梯函数（用实例自省核对）
	var probe: RefCounted = Shops.new()
	ok(not probe.has_method("is_stairs"), "stairs_fn_removed", "原楼梯函数 is_stairs 应已删除", {})
	var prop_names: Array = []
	for p in probe.get_property_list():
		prop_names.append(str(p.get("name", "")))
	ok(not prop_names.has("STAIRS"), "stairs_const_removed", "原楼梯落点常量 STAIRS 应已删除", {})
	# 29 只识别旧存档：无名分店、门点映射回 19、动作提示为空
	ok(Shops.cashier(29) == "", "cashier_29_blank", "cashier(29) 应为空（29 不是营业分店）", {"cashier": Shops.cashier(29)})
	ok(Shops.street(29) == Shops.street(19), "street_29_map", "29 的街面门点应映射回 19", {"s29": pa(Shops.street(29)), "s19": pa(Shops.street(19))})
	ok(Shops.action(29, Vector2(1.32, 5.63)) == "", "action_29_blank", "29 层不应再有下楼动作提示", {"action": Shops.action(29, Vector2(1.32, 5.63))})
	ok(not sim.nav.allows(29, Shops.landing(29)), "zone29_blocked", "29 区不应可通行（旧档迁移后落在街上）", {})
	# 19 无室内：区域不可通行，门点只提供露天点单
	ok(not sim.nav.allows(19, Shops.landing(19)), "diner_zone_blocked", "19 区不应可通行（大排档只有露天席）", {})
	ok(Shops.nearby(Shops.street(19)) == 19, "diner_nearby", "大排档门点 nearby 应指向 19", {"nearby": Shops.nearby(Shops.street(19))})
	var diner_act := Shops.action(0, Shops.street(19))
	ok(diner_act.contains("F 点单") and not diner_act.contains("Enter"), "diner_action", "大排档门点提示只应有露天点单，不得提示 Enter 进店", {"action": diner_act})
	# 逐店静态核对（6..28）
	for z in range(6, 29):
		ok(str(Sim.AREAS[z]) == str(Shops.NAMES[z - Shops.FIRST]), "area_name_map", "AREAS 与 NAMES 店名映射不符", {"z": z, "area": str(Sim.AREAS[z]), "name": str(Shops.NAMES[z - Shops.FIRST])})
		var c: String = Shops.cashier(z)
		cash_map[z] = c
		ok(c == str(Shops.NAMES[z - Shops.FIRST]), "cashier_name", "cashier(zone) 应返回本店真实店名", {"z": z, "cashier": c, "want": str(Shops.NAMES[z - Shops.FIRST])})
		ok(Catalog.has_shop(c), "catalog_has_shop", "Catalog 缺少本店", {"z": z, "cashier": c})
		ok(not Catalog.hours(c).is_empty(), "catalog_hours", "Catalog 缺本店营业时间", {"z": z, "cashier": c})
		ok(not Catalog.items(c).is_empty(), "catalog_items", "Catalog 本店货架为空", {"z": z, "cashier": c})
		ok(Shops.nearby(Shops.street(z)) == z, "street_nearby", "门点 nearby 指向别店", {"z": z, "nearby": Shops.nearby(Shops.street(z))})
		ok(sim.nav.allows(0, Shops.street(z)), "street_walkable", "street 门点不可走", {"z": z, "street": pa(Shops.street(z))})
		if z == Shops.DINER:
			continue
		var room: Node = app.art.stores.get_node_or_null("Room%d" % z)
		ok(room != null, "room_node_missing", "缺少 Room 节点", {"z": z})
		ok(sim.nav.allows(z, Shops.landing(z)), "landing_walkable", "landing 点不可走", {"z": z, "landing": pa(Shops.landing(z))})
		ok(sim.nav.allows(z, counter_spot(z)), "checkout_walkable", "本店 Shops.checkout 柜台结账点不可走（购买无法排队）", {"z": z, "spot": pa(counter_spot(z))})
		# 堂食 ⇔ SERVED（除 19 露天席由大排档货单承担）
		if Shops.has_table(z):
			ok(Catalog.SERVED.has(c), "served_missing", "有桌店缺 SERVED 堂食清单", {"z": z, "cashier": c})
			for i in 5:
				ok(sim.nav.allows(z, Shops.aisle(z, i)), "aisle_walkable", "Shops.aisle 座位接近点不可走（坐下无法到位）", {"z": z, "i": i, "aisle": pa(Shops.aisle(z, i))})
		else:
			ok(not Catalog.SERVED.has(c), "served_on_no_table_shop", "无座店不应有 SERVED 堂食清单（只能外带）", {"z": z, "cashier": c, "served": to_jsonable(Catalog.SERVED.get(c, []))})
	# SERVED 内容自洽：清单里的品项必须本店有售且可食用
	for c2 in Catalog.SERVED:
		for it in Catalog.SERVED[c2]:
			ok(Catalog.sells(str(c2), str(it)) and Catalog.is_food(str(it)), "served_item_valid", "SERVED 清单品项必须本店有售且可食用", {"shop": str(c2), "item": str(it)})
	# 非食物前置：花束上架但不可食用
	ok(not Catalog.is_food("花束"), "bouquet_inedible", "花束应不可食用（非食物回归前置）", {"is_food": Catalog.is_food("花束")})
	ok(Catalog.price("小椿花舍", "花束") == 10, "bouquet_price", "小椿花舍花束价目不符", {"price": Catalog.price("小椿花舍", "花束")})
	shop_sit_connected = app.has_method("shop_sit")
	if not shop_sit_connected:
		pend("life.gd G shop_sit() 未接入：现状 G=toggle_ground，坐下核对未启用", {})
	# Clerk/Work 静态扫描：存在则 enter_room 时逐店核对可见性，未接入记 pending
	var any_clerk := false
	var any_work := false
	for z in range(6, 29):
		if z == Shops.DINER:
			continue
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
	print("MODE shop_sit=", shop_sit_connected, " clerk=", clerk_any, " work=", work_any, " cashier_count=", cash_map.size())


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


# ---------------- 19 灯下大排档 · 露天五席专项 ----------------

func diner_section(leader: int) -> void:
	phase = "z19 灯下大排档 · 露天五席"
	var label := "z19 灯下大排档露天席"
	var start_err := errors
	var cash := Shops.cashier(Shops.DINER)
	var res := {"zone": Shops.DINER, "name": cash, "leader": Sim.HEROES[leader], "cashier": cash, "errors_added": 0}
	place_team(Shops.street(Shops.DINER), leader, 0)
	# 门点提示：只提供露天点单，不得提示 Enter 进店
	var act: String = Shops.action(0, sim.actor().p)
	ok(act.contains("F 点单") and not act.contains("Enter"), "diner_prompt", label + " 门点提示只应有露天点单", {"action": act})
	# Enter 严格反例：五只必须仍留在街上，不得进入任何室内区
	press_enter()
	var enter_settled := settle_quiet(12.0)
	var zones: Array = []
	var zero_only := true
	for i in 5:
		zones.append(int(sim.people[i].zone))
		if int(sim.people[i].zone) != 0:
			zero_only = false
	ok(enter_settled and zero_only, "diner_enter_blocked", label + " 大排档门点 Enter 后五只必须仍在街上", {"zones": to_jsonable(zones), "states": states_snapshot()})
	ok(sim.actor().tasks.is_empty(), "diner_enter_no_task", label + " Enter 不得排队进店行程", {"tasks": int(sim.actor().tasks.size())})
	# 街面外带点单（即时结算，无跑腿行程）
	if open_page_f(Shops.DINER, label):
		res.goods = goods_audit(label, cash, true, true)
		street_instant_buy(label + " 露天外带", "烤年糕", Catalog.price(cash, "烤年糕"))
	# 打烊拦截（大排档 10–23 营业）
	sim.minutes = 23. * 60. + 30.
	step_frames(3)
	if open_page_f(Shops.DINER, label + " 打烊"):
		var ct_target := plus_button("烤年糕")
		ok(ct_target != null and bool(ct_target.disabled), "diner_closed_btn", label + " 打烊后加号按钮应禁用", {"disabled": (bool(ct_target.disabled) if ct_target != null else "null")})
		var co: BaseButton = ui.orders.checkout
		ok(co != null and str(co.text) == "已打烊" and bool(co.disabled), "diner_closed_checkout", label + " 打烊后确认下单应禁用且显示已打烊", {"text": (str(co.text) if co != null else "null")})
		var money_at_closed := int(sim.bag.money)
		if co != null:
			co.pressed.emit()
		ok(int(sim.bag.money) == money_at_closed and sim.actor().tasks.is_empty(), "diner_closed_no_pay", label + " 打烊点击不得扣款或排队", {"money": int(sim.bag.money), "tasks": int(sim.actor().tasks.size())})
		close_page_quiet()
	sim.minutes = 720.0
	step_frames(3)
	# 室外五席：G 入座（table_zone==0）
	send_g()
	var tz := int(app.art.table_zone)
	var to_table := 0
	for i in 5:
		for t in sim.people[i].tasks:
			if str(t.label) == Art.TO_TABLE or str(t.label) == Art.TERRACE_SEAT:
				to_table += 1
	ok(tz == 0, "terrace_table_zone", label + " 入座后 art.table_zone 应为露天席 0", {"table_zone": tz})
	ok(to_table == 5, "terrace_tasks", label + " G 应给五只各排一个露天席位行程", {"to_table": to_table, "msg": str(sim.message)})
	var seated := settle_quiet(9.0)
	var seat_count := 0
	for k in app.art.diners.keys():
		if float(app.art.diners[k]) >= 0.0:
			seat_count += 1
	ok(seated and seat_count == 5, "terrace_seated", label + " 五只未在限时内坐上露天五席", {"diners": to_jsonable(app.art.diners), "table_zone": tz, "states": states_snapshot()})
	res.terrace = {"table_zone": tz, "to_table": to_table, "seats": seat_count}
	if seat_count < 5:
		if not terrace_pend_done:
			terrace_pend_done = true
			pend("露天五席落座未保持：G 已触发入座流程（table_zone=%d）但 diners 为空（桌边落位仍按固定座位核对），露天席间点单/分享/离席待集成后复测" % tz, {"msg": str(sim.message), "diners": to_jsonable(app.art.diners)})
		# 还原点地开关，避免污染后续区段
		for retry in 4:
			if app.allow_ground:
				break
			send_g()
			step_frames(2)
		ok(app.allow_ground, "ground_restored", label + " 结束时点地开关未恢复开启", {"allow_ground": app.allow_ground})
	else:
		# 露天桌只认本店 SERVED：别店现成品不得上桌
		if not sim.bag.buy(sim.selected, "鹿角奶茶", "鹿角奶茶"):
			pend(label + " 跨店现成品 fixture 失败", {"error": sim.bag.error})
		if open_page_f(Shops.DINER, label + " 露天席间"):
			share_rows_outside_served(label + " 露天席间列表", cash)
			try_share_refuse(label + " 别店现成品", "鹿角奶茶")
		# 席间再点单：街上即时扣款入包，不离席
		if open_page_f(Shops.DINER, label + " 席间点单"):
			street_instant_buy(label + " 席间点单", "大排档炒饭", Catalog.price(cash, "大排档炒饭"))
			ok(float(app.art.diners.get(sim.selected, -1.)) >= 0. and int(app.art.table_zone) == 0, "terrace_kept", label + " 席间点单不得离席", {"diners": to_jsonable(app.art.diners), "table_zone": int(app.art.table_zone)})
			if open_page_f(Shops.DINER, label + " 席间分享"):
				share_once_btn(label + " 席间", "大排档炒饭")
			# G 离席
			send_g()
			var stood := settle_quiet(6.0)
			ok(stood, "terrace_leave_settle", label + " 离席未停稳", {"states": states_snapshot()})
			ok(app.art.diners.is_empty(), "terrace_leave_diners", label + " 离席后餐席未清空", {"diners": to_jsonable(app.art.diners)})
			ok(int(app.art.table_zone) == -1, "terrace_leave_zone", label + " 离席后 table_zone 未清", {"table_zone": int(app.art.table_zone)})
			ok(str(sim.message).contains("起身"), "terrace_leave_msg", label + " 离席未提示起身", {"msg": str(sim.message)})
	# 收尾：停稳且仍在大排档露天席旁
	var back := settle_quiet(8.0)
	ok(back, "diner_final_settle", label + " 收尾未停稳", {"states": states_snapshot()})
	ok(Shops.nearby(sim.actor().p) == Shops.DINER, "diner_final_nearby", label + " 收尾时未在大排档露天席旁", {"nearby": Shops.nearby(sim.actor().p), "p": pa(sim.actor().p)})
	res.errors_added = errors - start_err
	results.append(res)
	print("SHOP z=19 灯下大排档 cashier=", cash, " errs+=", res.errors_added)


# ---------------- 营业时钟专项（清晨未开门 / 准点开门 / 打烊 / 跨零点 / 全天店） ----------------
## 2026-12-23 契约细化：
## - 有营业时段的店，凌晨直到今日开业前：HUD（门外与室内同一行）与货单表头显示
##   「未开门」，提示写明「今天 %02d:00 开门」；加号与确认下单禁用，点击不扣款不排队；
## - 当日营业结束（含整点打烊瞬间）到午夜：显示「已打烊」，提示写明「明天 %02d:00 开门」；
## - 闭店仍可 F 看货单；入座/堂食入口消失，can_sit=false，真实按 G 不开桌不排队；
## - 闭店强按 G 只应答：清晨「还没开门，今天 %02d:00 再来吧」，打烊后「打烊啦，明天再来吧」，
##   与 HUD 提示同日界不冲突；座位行程「去窗边坐下/去灯笼下坐下」都不得排队；
## - 准点开门（minutes==h0*60）与打烊前 1 分钟（h1*60-1）按营业中处理：可购买可入座；
## - 跨零点：普通店 23:59→00:00 由「明天」转回「今天」措辞并保持闭店；
##   全天店（0–24）全时段营业，凌晨与跨零点前后都可购买、可入座。
## 代表商户：19 露天大排档（街面页）、11 半刻咖啡（普通有座）、9 七宝杂货（无堂食）、
## 24 雪灯便利店（全天店）；进出场与通行由既有逐店流程覆盖，这里直接落位最小交互。

## 闭店时段的 HUD 提示（门外与室内共用）：店名 + 未开门/已打烊 + 今天/明天开门时刻
func clock_hint_closed(label: String, line: String, shop: String, before_open: bool, open_h: int, no_enter: bool) -> void:
	var status := "未开门" if before_open else "已打烊"
	var day_word := "今天" if before_open else "明天"
	ok(line.contains(shop), "clock_hint_shop", label + " 闭店提示缺少店名", {"line": line})
	ok(line.contains(status), "clock_hint_status", label + " 提示应显示「" + status + "」", {"line": line, "want": status})
	ok(line.contains("%s %02d:00 开门" % [day_word, open_h]), "clock_hint_day", label + " 提示应写明" + day_word + "开门时刻", {"line": line})
	ok(not line.contains("明天" if before_open else "今天"), "clock_hint_day_word", label + " 日界措辞用错天", {"line": line, "want": day_word})
	for word in ["点单", "入座", "外带", "营业中"]:
		ok(not line.contains(word), "clock_hint_no_buy", label + " 闭店提示不应出现「" + word + "」", {"line": line})
	if not ui.phone:
		ok(line.contains("F 看货单"), "clock_hint_menu", label + " 闭店提示应保留 F 看货单入口", {"line": line})
	if no_enter:
		ok(not line.contains("Enter"), "clock_hint_no_enter", label + " 露天店提示不得出现 Enter 进店", {"line": line})
	ok(ui.bottom.visible, "clock_hint_visible", label + " 闭店提示应可见", {"line": line})


## 营业时段的 HUD 提示：不得残留闭店/看货单文案
func clock_hint_open(label: String, line: String, indoor: bool) -> void:
	ok(not line.contains("开门") and not line.contains("打烊") and not line.contains("看货单"), "clock_hint_open", label + " 营业时段提示不应出现闭店/看货单文案", {"line": line})
	if indoor:
		ok(line.contains("F 点单"), "clock_hint_open_menu", label + " 营业时段室内提示应有 F 点单", {"line": line})
	ok(ui.bottom.visible, "clock_hint_visible", label + " 营业提示应可见", {"line": line})


## 闭店时段真实按 G：不得开桌、不得排座位行程（「去窗边坐下」与 19 露天「去灯笼下坐下」
## 都要数）、不得有人入座；有堂食店按真实时段分开断言应答——
## 清晨（今日开业前）「还没开门，今天 %02d:00 再来吧」，打烊后「打烊啦，明天再来吧」；
## 无堂食店任意时段都不得提示入座；应答日界须与同机位 HUD 提示（hint_line）一致不冲突
func clock_g_blocked(label: String, rep: Dictionary, before_open: bool, open_h: int, hint_line: String) -> void:
	send_g()
	var tz := int(app.art.table_zone)
	var to_table := 0
	for i in 5:
		for t in sim.people[i].tasks:
			if str(t.label) == Art.TO_TABLE or str(t.label) == Art.TERRACE_SEAT:
				to_table += 1
	var msg := str(sim.message)
	ok(not app.can_sit(), "clock_g_can_sit", label + " 闭店时 can_sit 应为 false", {"minutes": sim.minutes})
	ok(tz == -1, "clock_g_zone", label + " 闭店按 G 不应开桌", {"table_zone": tz})
	ok(to_table == 0, "clock_g_tasks", label + " 闭店按 G 不应排座位行程（去窗边/去灯笼下都不排）", {"to_table": to_table})
	ok(app.art.diners.is_empty(), "clock_g_diners", label + " 闭店按 G 不应有人入座", {"diners": to_jsonable(app.art.diners)})
	ok(not msg.contains("坐"), "clock_g_msg_no_sit", label + " 闭店按 G 不应提示入座", {"msg": msg})
	if bool(rep.table):
		if before_open:
			ok(msg.contains("还没开门"), "clock_g_msg_morning", label + " 清晨入座应提示还没开门", {"msg": msg})
			ok(msg.contains("今天 %02d:00 再来吧" % open_h), "clock_g_msg_morning_time", label + " 清晨提示应写明今天开门时刻", {"msg": msg, "want": "今天 %02d:00 再来吧" % open_h})
			ok(not msg.contains("明天"), "clock_g_msg_morning_day", label + " 清晨提示不得说明天", {"msg": msg})
		else:
			ok(msg.contains("打烊") and msg.contains("明天"), "clock_g_msg_night", label + " 打烊后入座应提示打烊明天再来", {"msg": msg})
			ok(not msg.contains("今天"), "clock_g_msg_night_day", label + " 打烊提示不得说今天", {"msg": msg})
		var hint_day := "今天" if before_open else "明天"
		ok(hint_line == "" or hint_line.contains(hint_day), "clock_hint_g_day", label + " HUD 提示与 G 应答日界应一致", {"hint": hint_line, "msg": msg})
	else:
		ok(not msg.contains("坐"), "clock_g_msg", label + " 无堂食店按 G 不应提示入座", {"msg": msg})


## 准点开门：真实 G 立即入座（普通有座店 table_zone==z，19 露天席 table_zone==0），五位到齐后起身还原
func clock_g_sit_open(label: String, rep: Dictionary) -> void:
	ok(app.can_sit(), "clock_can_sit_open", label + " 准点开门 can_sit 应为 true", {"minutes": sim.minutes})
	send_g()
	# 露天席的 art.table_zone 约定为 0（大排档无室内区），室内有座店为商户号
	var want_tz: int = 0 if int(rep.z) == Shops.DINER else int(rep.z)
	var tz := int(app.art.table_zone)
	ok(tz == want_tz, "clock_sit_zone", label + " G 后 table_zone 未指向本店席位", {"table_zone": tz, "want": want_tz})
	var seated := settle_quiet(9.0)
	var seat_count := 0
	for k in app.art.diners.keys():
		if float(app.art.diners[k]) >= 0.0:
			seat_count += 1
	ok(seated and seat_count == 5, "clock_sit_five", label + " 五只未各占一位", {"diners": to_jsonable(app.art.diners), "table_zone": tz, "states": states_snapshot()})
	if seat_count == 5 and tz == want_tz:
		send_g()
		var stand_msg := str(sim.message)
		var stood := settle_quiet(5.0)
		ok(stand_msg.contains("起身"), "clock_stand_msg", label + " 起身未提示", {"msg": stand_msg})
		ok(stood and int(app.art.table_zone) == -1 and app.art.diners.is_empty(), "clock_stand", label + " 起身未清席位", {"diners": to_jsonable(app.art.diners), "table_zone": int(app.art.table_zone)})
	else:
		clock_unseat_guard(label)


## 兜底清理：上一时点/上一代表残留席位时直接离桌还原（leave_table 为生产离席路径）
func clock_unseat_guard(label: String) -> void:
	if int(app.art.table_zone) < 0 and app.art.diners.is_empty():
		return
	app.art.leave_table()
	var cleared := settle_quiet(6.0)
	ok(int(app.art.table_zone) < 0 and app.art.diners.is_empty() and cleared, "clock_unseat_guard", label + " 席位状态未还原", {"table_zone": int(app.art.table_zone), "diners": to_jsonable(app.art.diners)})


## 闭店时段货单：表头状态字、时段、余额；加号全禁用；确认下单禁用且显示闭店文案；
## 不出现任何入座/堂食入口；点击加号与确认下单都不入车、不排队、不扣款、不给货
func clock_page_closed(label: String, z: int, shop: String, before_open: bool, res: Dictionary) -> void:
	var want_status := "未开门" if before_open else "已打烊"
	var h: Array = Catalog.hours(shop)
	var header := ""
	for l in collect_labels(ui.content):
		var t := str(l.text)
		if t.contains(":00") and t.contains("萝卜币"):
			header = t
			break
	ok(header != "", "clock_header_missing", label + " 货单缺少营业/余额表头", {"shop": shop})
	if header != "":
		ok(header.contains("%02d:00" % int(h[0])) and header.contains("%02d:00" % int(h[1])), "clock_header_hours", label + " 表头时段与 Catalog.hours 不符", {"header": header})
		ok(header.contains(want_status), "clock_header_status", label + " 表头应显示「" + want_status + "」", {"header": header, "want": want_status})
		ok(header.contains("萝卜币 %d 枚" % sim.bag.money), "clock_header_money", label + " 表头余额显示不对", {"header": header})
	var stock: Dictionary = Catalog.items(shop)
	var btns: Array = plus_buttons(ui.content)
	ok(not btns.is_empty(), "clock_goods_empty", label + " 货单没有任何商品按钮", {"shop": shop})
	for b in btns:
		var item: String = str(b.get_meta("product"))
		var price := int(b.get_meta("price"))
		ok(bool(b.disabled), "clock_plus_disabled", label + " 闭店时段商品加号应禁用", {"item": item})
		ok(stock.has(item) and price == int(stock.get(item, -1)), "clock_goods_price", label + " 商品与货架表不符", {"item": item, "price": price})
	ok(not ui.orders.offers_seat(ui), "clock_offers_seat", label + " 闭店时点单页不应提供入座", {})
	var sit_btn := ""
	for b2 in collect_buttons(ui.panel):
		if str(b2.text) in ["去窗边坐一坐", "一起起身", "堂食", "取餐后入座", "露天五席", "露天入座"]:
			sit_btn = str(b2.text)
			break
	ok(sit_btn == "", "clock_no_sit_chip", label + " 闭店时筛选签不应出现入座/堂食入口", {"got": sit_btn})
	# 点击拦截：与晚间打烊同一套口径，仅确认按钮文案按状态取「未开门/已打烊」
	var b := click_item(label + " 闭店拦截", shop, "", Vector2.INF, false)
	if not b.is_empty():
		finish_buy_closed(label + " 闭店拦截", b, res, want_status)


## 营业时段货单（非重点时点的轻量核对）：表头营业中、加号可用、确认下单可用、入座签按店型出现
func clock_page_open(label: String, shop: String, wants_table: bool) -> void:
	var h: Array = Catalog.hours(shop)
	var header := ""
	for l in collect_labels(ui.content):
		var t := str(l.text)
		if t.contains(":00") and t.contains("萝卜币"):
			header = t
			break
	ok(header != "", "clock_header_missing", label + " 货单缺少营业/余额表头", {"shop": shop})
	if header != "":
		ok(header.contains("%02d:00" % int(h[0])) and header.contains("%02d:00" % int(h[1])), "clock_header_hours", label + " 表头时段与 Catalog.hours 不符", {"header": header})
		ok(header.contains("营业中"), "clock_header_status", label + " 营业时段表头应显示「营业中」", {"header": header})
		ok(header.contains("萝卜币 %d 枚" % sim.bag.money), "clock_header_money", label + " 表头余额显示不对", {"header": header})
	var stock: Dictionary = Catalog.items(shop)
	for b in plus_buttons(ui.content):
		var item: String = str(b.get_meta("product"))
		ok(stock.has(item), "clock_goods_price", label + " 商品不在本店货架", {"item": item})
		ok(not bool(b.disabled), "clock_plus_enabled", label + " 营业时段余额充足商品加号应可用", {"item": item})
	var co: BaseButton = ui.orders.checkout
	# 空购物车时确认下单本来就禁用（can_pay 对空车返回「请回到原柜台」），这里只核对营业文案；
	# 真正「可下单」由购买点的完整购买流证明
	ok(co != null and str(co.text) == "确认下单", "clock_checkout_open", label + " 营业时段确认下单应显示确认下单", {"text": (str(co.text) if co != null else "null")})
	ok(bool(ui.orders.offers_seat(ui)) == wants_table, "clock_offers_seat", label + " 营业时段入座可用性与店型不符", {"offers": bool(ui.orders.offers_seat(ui)), "wants_table": wants_table})


func clock_section() -> void:
	phase = "营业时钟专项"
	var reps: Array = [
		{"z": Shops.DINER, "indoor": false, "table": true, "tag": "露天大排档"},
		{"z": 11, "indoor": true, "table": true, "tag": "普通有座店"},
		{"z": 9, "indoor": true, "table": false, "tag": "无堂食店"},
		{"z": 24, "indoor": true, "table": true, "tag": "全天店"},
	]
	var leader := 1
	for rep in reps:
		var z: int = int(rep.z)
		var shop: String = Shops.cashier(z)
		var h: Array = Catalog.hours(shop)
		var open_min := int(h[0]) * 60
		var close_min := int(h[1]) * 60
		var all_day := open_min == 0 and close_min >= 1440
		var indoor: bool = bool(rep.indoor)
		var wants_table: bool = bool(rep.table)
		var at: Vector2 = Shops.landing(z) if indoor else Shops.street(z)
		var zone: int = z if indoor else 0
		var res := {"zone": z, "shop": shop, "tag": rep.tag, "hours": to_jsonable(h), "errors_added": 0}
		var start_err := errors
		var times: Array = []
		if all_day:
			times = [
				{"t": 60.0, "state": "open", "tag": "凌晨01:00"},
				{"t": 720.0, "state": "open", "tag": "午间12:00"},
				{"t": 1439.0, "state": "open", "tag": "跨零点前23:59", "full": true, "buy": true},
				{"t": 0.0, "state": "open", "tag": "跨零点后00:00", "buy": true},
			]
		else:
			times = [
				{"t": 60.0, "state": "closed_before", "tag": "凌晨01:00"},
				{"t": float(open_min - 1), "state": "closed_before", "tag": "开门前1分钟"},
				{"t": float(open_min), "state": "open", "tag": "准点开门", "full": true, "buy": true, "sit": true},
				{"t": float(close_min - 1), "state": "open", "tag": "打烊前1分钟"},
				{"t": float(close_min), "state": "closed_after", "tag": "准点打烊"},
				{"t": 1439.0, "state": "closed_after", "tag": "跨零点前23:59"},
				{"t": 0.0, "state": "closed_before", "tag": "跨零点后00:00"},
			]
		for pt in times:
			var when: float = float(pt.t)
			var label := "时钟 z%d %s(%s) · %s" % [z, shop, rep.tag, pt.tag]
			phase = label
			place_team(at, leader, zone)
			clock_unseat_guard(label)
			sim.minutes = when
			sim.flash_until = 0.0
			app._update_view(0.0)
			ui.render()
			var line := str(ui.displayed)
			var before_open: bool = when < float(open_min)
			# HUD 提示（页面关闭态）：门外与室内同一行，闭店时给出今天/明天开门时刻
			if pt.state == "open":
				clock_hint_open(label, line, indoor)
				ok(app.can_sit() == wants_table, "clock_can_sit", label + " can_sit 与店型/营业态不符", {"can_sit": bool(app.can_sit()), "wants_table": wants_table})
			else:
				clock_hint_closed(label, line, shop, before_open, int(h[0]), z == Shops.DINER)
				ok(not app.can_sit(), "clock_can_sit", label + " 闭店时 can_sit 应为 false", {"minutes": when})
				clock_g_blocked(label, rep, before_open, int(h[0]), line)
			# 货单页：闭店也可打开（F 看货单）；购买与入座按边界状态核对
			if open_page_f(z, label):
				if pt.state == "open":
					if bool(pt.get("full", false)):
						goods_audit(label, shop, wants_table, not indoor)
					else:
						clock_page_open(label, shop, wants_table)
					if bool(pt.get("buy", false)):
						if indoor:
							var b := click_item(label + " 购买", shop, "", counter_spot(z))
							if not b.is_empty():
								finish_buy_success(label + " 购买", b, z, res)
							else:
								close_page_quiet()
						else:
							street_instant_buy(label + " 露天外带", "烤年糕", Catalog.price(shop, "烤年糕"))
							close_page_quiet()
					else:
						close_page_quiet()
					if bool(pt.get("sit", false)):
						if wants_table:
							clock_g_sit_open(label, rep)
						else:
							# 无堂食店营业中同样不得入座：任意时段都按严格反例核对
							clock_g_blocked(label, rep, before_open, int(h[0]), line)
				else:
					clock_page_closed(label, z, shop, before_open, res)
					close_page_quiet()
			if ui.page != "":
				close_page_quiet()
		clock_unseat_guard("时钟 z%d %s 收尾" % [z, shop])
		res.errors_added = errors - start_err
		clock_out.append(res)
		print("CLOCK z=", z, " ", shop, "(", rep.tag, ") errs+=", res.errors_added)
	# 收尾还原到街上，交还既有逐店流程
	place_team(Vector2(10.0, 21.85), leader, 0)


# ---------------- 主流程 ----------------

func user_dir_is_isolated() -> bool:
	var ud := ProjectSettings.globalize_path("user://").replace("\\", "/")
	# 只要求隔离在正式工程 game/builds/verify/ 之下，具体子目录（open-shop、evening23 等）不限
	return ud.contains("builds/verify/")


func run() -> void:
	print("== snow_open_shop start godot=", Engine.get_version_info().get("string"), " pid=", OS.get_process_id(), " ==")
	print("ENV display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(), " user_dir=", ProjectSettings.globalize_path("user://"))
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		print("FATAL require headless and Dummy audio")
		quit(2)
		return
	if not user_dir_is_isolated():
		print("FATAL user:// must stay under the real project's game/builds/verify/ isolated APPDATA; abort to protect player saves")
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
	app.user_save = "user://snow_open_shop_test_save_%s.cfg" % save_tag
	app.ui.motion_off = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	sim = app.sim
	ui = app.ui
	ok(sim != null and sim.people.size() == 5, "sim_init", "life.tscn sim 未就绪或缺五只", {})
	input_selfcheck()
	static_section()
	g_baseline()
	mismatch_section()
	street_buys_section()
	clock_section()
	# 席间分食店：首个与末个「有桌且有 SERVED」的室内店（跳过 6：花舍房承载存取专项，且无桌）
	var taste_zone := -1
	var cross_zone := -1
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		if z == Shops.DINER or not Shops.has_table(z):
			continue
		if not Catalog.SERVED.has(Shops.cashier(z)):
			continue
		if taste_zone < 0:
			taste_zone = z
		cross_zone = z
	var idx := 0
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		if z == Shops.DINER:
			diner_section(idx % 5)
			idx += 1
			continue
		var leader: int = idx % 5
		idx += 1
		var seat_flow := ""
		if z == taste_zone:
			seat_flow = "taste"
		elif z == cross_zone:
			seat_flow = "cross"
		visit_cashier_room(z, leader, z == 6, seat_flow)
	# ---- 汇总 ----
	var elapsed := float(Time.get_ticks_msec() - start_ms) / 1000.0
	ok(results.size() == 23, "room_coverage", "应覆盖商户 6..28 共 23 家（19 为露天席专项）", {"covered": results.size()})
	var summary := {
		"godot": Engine.get_version_info().get("string"),
		"display": DisplayServer.get_name(),
		"audio": AudioServer.get_driver_name(),
		"user_dir": ProjectSettings.globalize_path("user://"),
		"report_dir": ProjectSettings.globalize_path(OUT_DIR),
		"checks": checks,
		"errors": errors,
		"shops_covered": results.size(),
		"cashier_map": to_jsonable(cash_map),
		"shop_sit_connected": shop_sit_connected,
		"clerk_seen": clerk_any,
		"work_seen": work_any,
		"taste_zone": taste_zone,
		"cross_zone": cross_zone,
		"pending_count": pending.size(),
		"clock_reps": to_jsonable(clock_out),
		"category_counts": to_jsonable(cat_counts),
		"elapsed_s": snappedf(elapsed, 0.01),
	}
	var report := summary.duplicate(true)
	report.shops = results
	report.failures = failures
	report.pending = pending
	var f := FileAccess.open(OUT_DIR + "/report.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(to_jsonable(report), "  "))
		f.close()
	else:
		print("WARN cannot write report.json: ", FileAccess.get_open_error())
	var f2 := FileAccess.open(OUT_DIR + "/failures.txt", FileAccess.WRITE)
	if f2 != null:
		for item in failures:
			f2.store_line(JSON.stringify(to_jsonable(item)))
		f2.close()
	var f3 := FileAccess.open(OUT_DIR + "/pending.txt", FileAccess.WRITE)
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
