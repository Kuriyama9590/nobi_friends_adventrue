extends SceneTree

## 全衣橱无头模型批检（GLM-5.3 Flash 独立测试单，本文件是本单唯一可写源码）。
## wardrobe.gd / winter_clothes.gd / nobi.gd / friend_models.gd 等实现一律只读。
##
## 预期清单是独立整理的常量，运行时不读取任何素材目录，依据：
##   · 第二册 game/builds/表情包衣橱-02/data.json —— 21 板每板 1-3 排，id = 200 + 板号*10 + 排
##   · 第一册 game/builds/表情包衣橱-01/来源索引.csv —— 六板上下两排，id = 100 + 板号*10 + 排
##   · 转面 game/builds/五小只服装转面-01/建模交接.md —— 上排圣诞 / 下排日常
##   · id20 五只日常冬装（已实现）；id21 五只上排圣诞；id22 另作的开场五只日常
##   · 353 双人荔枝壳按两只审计：Nobi 与 Bobo 各自出衣、各自全检
##
## 运行（Windows 后台隔离，静音、独立 APPDATA 与日志，不开任何前台窗口）：
##   $iso = "game/builds/verify/evening23/snow-clothescheck23"
##   New-Item -ItemType Directory -Force "$iso/appdata","$iso/logs"
##   $env:APPDATA = "$iso/appdata"
##   Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy `
##     --path game --script res://tests/snow_costume_audit.gd -- --ids 20,21,211
##   省略 --ids 即全量检查清单内全部款号；模型脚本分批落地期间未实现一律报 FAIL。
##
## 每款检查：对清单角色五槽轮换 gear.change(actor, slot, id)，核对
##   新增可渲染合法网格、材质、位置与三角形数量、关节下挂、重复换装不叠加、
##   换回原身（id=0）无遗留；再跑走路/点头/坐下/举手/转身，查脱落、
##   残留与非有限变换，最后还原复查。
## 过宽、极端面数、疑似挡眼、超界只记入风险清单供人工看，不当硬失败。
##
## 兜底说明：wardrobe 对 >6 的未知帽类 id 会落到 7 号雪花挂件（_hat 的 else
## 分支），未实现的款也会在两耳槽出网格。审计先对同一角色取 7 号挂件的
## 三角数与包围盒签名，再剔除两耳槽中命中的兜底网格，只有剔除后仍有内容的
## 款才算已实现；正式实现各自的帽类后几何不会再与兜底完全一致。

const Cast := preload("res://nobi_study/friend_models.gd")
const Wardrobe := preload("res://nobi_study/wardrobe.gd")
const Gestures := preload("res://nobi_study/gestures.gd")
const Ensemble := preload("res://nobi_study/ensemble.gd")

const HEROES := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
const PLACE := ["", "Coat", "Hat", "Scarf", "Bottom", "HatRight"]
const SLOTS := [1, 2, 3, 4, 5]
const CATCHALL_ID := 7

# ---- 预期清单 ----
# strict=true 的款要求实测槽位与预期完全一致（目前只有已实现的 id20）。
const ENSEMBLE := {
	20: {
		"name": "五只日常冬装（转面下排）",
		"strict": true,
		"slots": {"Nobi": [1, 2, 4, 5], "Bobo": [1, 2, 3, 4], "Bibi": [1, 2, 4], "Banban": [1, 2, 3, 4, 5], "Yesbi": [1, 3, 4]},
	},
	21: {
		"name": "五只上排圣诞（转面上排）",
		"strict": false,
		"slots": {"Nobi": [1, 2, 4, 5], "Bobo": [1, 2, 4], "Bibi": [1, 2, 4, 5], "Banban": [1, 2, 4, 5], "Yesbi": [1, 3, 4]},
	},
	22: {"name": "开场五只日常（另作，槽位未定）", "strict": false, "slots": {}},
}

# 行款：[id, 角色（+ 连用）, 款名, 来源备注]。
const ROWS := [
	[101, "Nobi", "黑色连体衣", "头罩贴合两耳瓣只留椭圆脸口"],
	[102, "Nobi", "菠萝装", "金黄菱格只包小躯干"],
	[103, "Nobi", "圣诞袜", "双耳小帽绿边蝴蝶结，藏双脚"],
	[104, "Nobi", "红冬衣", "单顶毛球帽白毛领"],
	[105, "Nobi", "小黄领结", "额前小帽带黄波纹"],
	[106, "Nobi", "大粉蝶结", "粉色宽结横跨胸口"],
	[107, "Nobi", "白色练功服", "黑腰带贴腰绕一圈"],
	[108, "Nobi", "白色厨师服", "白色高帽双排扣"],
	[109, "Nobi", "红领带背心", "米杏 V 领露白衬衣"],
	[110, "Nobi", "黄帽背带裤", "小黄帽戴前额天蓝背带"],
	[111, "Bibi", "粉衫背带裤", "靛蓝背带五边形前袋"],
	[112, "Banban", "名牌背心", "菱形领结黄名牌，眼罩带绕后脑"],
	[211, "Nobi", "星星树裙", "星星居中绿裙后侧白尾孔"],
	[212, "Nobi", "双耳圣诞帽", "每个耳瓣一顶正侧面重合"],
	[213, "Nobi", "红围巾与粉开衫", "口袋与短结分层"],
	[221, "Bobo", "红围巾与粉开衫", "领巾结压开衫上方"],
	[222, "Bobo", "蓝色圆点睡衣", "小睡帽固定棕色耳瓣"],
	[223, "Bobo", "草绿挎包", "翻盖包斜跨背带过白尾上方"],
	[231, "Nobi", "粉色圆点睡衣", "与 Bobo 同款睡帽换边"],
	[232, "Nobi", "黑色拉链棉服", "三段绗缝整颗头露出"],
	[233, "Nobi", "蓝绒连帽衫", "白球抽绳帽沿顺脸型"],
	[241, "Nobi", "双耳罩盘扣衣", "两片软帽各包一个耳瓣"],
	[242, "Nobi", "小黄鸭蓝衫", "小鸭固定正面右侧背面干净"],
	[243, "Nobi", "粉花冠波点裙", "花冠绕到脑后裙摆略收"],
	[251, "Nobi", "蓝圆帽制服", "白翻领小胸牌帽子轻压额前"],
	[252, "Nobi", "黄领巾背带裤", "领巾前打结背后成三角"],
	[253, "Nobi", "黄帽红书包", "书包下缘避开尾根"],
	[261, "Nobi", "麦色草帽白衫", "草帽随双耳起伏"],
	[262, "Nobi", "草帽条纹绿裤", "中分短发绿帽带呼应裤装"],
	[263, "Nobi", "青苹果雨衣", "大翻领短摆红伞单列"],
	[271, "Nobi", "黄色配送服", "小帽固定前额深色带绕后脑"],
	[272, "Nobi", "深蓝帽餐厅制服", "帽檐裤腰留原图图案"],
	[273, "Nobi", "条纹围裙厨师", "白色小高帽系带尾根上打结"],
	[281, "Nobi", "学士帽披领", "原图仅帽与披领保留白身"],
	[282, "Nobi", "黑白花边女仆裙", "发箍围裙分开白结盖尾根"],
	[283, "Nobi", "运动发带套装", "白色窄发带灰短裤双条纹"],
	[291, "Nobi", "玫红宽檐软帽", "帽带颌下系结"],
	[292, "Nobi", "胡萝卜纹裹衣", "蓝色头饰按冰袋补画用途待核"],
	[293, "Nobi", "蓝条纹睡衣", "暂按绒球睡帽色值待核"],
	[301, "Nobi", "红披风勇者", "短结胸前背面遮尾"],
	[302, "Nobi", "太空服", "蓝灰透明圆盔氧气盒补画"],
	[303, "Nobi", "紫色巫师", "金球帽尖小黄领结"],
	[311, "Nobi", "粉花鱼尾", "鱼鳞尾鳍替代双脚"],
	[312, "Nobi", "棕色触角玩偶装", "暂按双翅设计"],
	[313, "Nobi", "蓝色蝶翼", "金触角独立四翼露白尾"],
	[321, "Nobi", "青色双马尾舞台装", "耳麦假发分件"],
	[322, "Nobi", "绿色墨镜", "椭圆镜片贴脸镜腿收住"],
	[323, "Nobi", "黑色耳机", "头梁跨两耳上方留凹槽"],
	[331, "Nobi", "红苹果壳", "包住全身只露小脚尖"],
	[332, "Nobi", "水蜜桃套", "桃尖向上叶片颈部合拢"],
	[333, "Nobi", "菠萝头套", "菱格在头罩小身体露出"],
	[341, "Nobi", "香蕉套", "只露脸与手包住双脚"],
	[342, "Nobi", "粽叶包裹", "叶片交叠红绳侧前打结"],
	[343, "Nobi", "半颗苹果壳", "后高前低坐壳苹果梗独立"],
	[351, "Nobi", "糖果装", "糖纸两端紫色束环固定"],
	[352, "Bobo", "糖果装", "咖色斑块沿用原身糖纸共用"],
	[353, "Nobi+Bobo", "双人荔枝壳", "两颗果壳一枝相连侧向错开，需两只"],
	[361, "Nobi", "胸前红蝶结", "两条短飘带止于腹上"],
	[362, "Nobi", "粉色耳麦与挎包", "腰侧按扩音器理解话筒避嘴"],
	[363, "Nobi", "珊瑚蝶结与粉包", "蝶结在额一侧包带斜跨"],
	[371, "Nobi", "红领巾", "轻薄三角巾侧边短结"],
	[372, "Nobi", "条纹粉围巾", "围领竖纹垂下横纹"],
	[373, "Nobi", "长红围巾", "胸前蝴蝶结背后飘带避尾"],
	[381, "Nobi", "小绿叶", "单片贴正面右耳瓣"],
	[382, "Nobi", "粉色睡眠眼罩", "推上额头戴法松紧带绕后脑"],
	[383, "Nobi", "耳瓣绷带", "仅绕正面左耳瓣背面换边"],
	[391, "Nobi", "温泉毛巾", "折叠横放双耳之间"],
	[392, "Nobi", "天使光环", "金色悬浮头饰"],
	[393, "Nobi", "红色发结", "固定前额背后不重复"],
	[401, "Bibi", "垂耳圣诞短外套", "帽落垂耳根部耳尖露出"],
	[402, "Bobo", "单耳圣诞帽", "只戴咖色耳瓣远侧露白球"],
	[403, "Banban", "红色短毛衣", "针织边背后保留长猫尾"],
	[411, "Nobi", "双帽红冬衣", "与 01 板双耳帽搭配"],
	[412, "Banban", "深灰配送服", "黄帽避开眼罩带猫尾出后腰"],
]

# 眼部附件：挡眼属设计预期，仍列风险供人工确认遮挡范围。
const FACE_ACCESSORY := {322: "绿色墨镜", 382: "粉色睡眠眼罩", 383: "耳瓣绷带"}

# ---- 风险阈值（只列风险不当失败） ----
const TRI_SLOT_MAX := 26000.0
const TRI_OUTFIT_MAX := 62000.0
const BBOX_RATIO_MAX := 1.6
const OFFSET_MAX := 400.0
# 疑似挡眼判定盒：兔形角色头部关节局部，眉眼约在 |x|<34、y∈[-32,40]、z>50。
const FACE_BOX := AABB(Vector3(-34, -32, 50), Vector3(68, 72, 60))

var gear = Wardrobe.new()
var wanted: Array = []
var fails: Array = []
var failed_ids: Array = []
var risks: Array = []
var passed := 0


func _initialize() -> void:
	run.call_deferred()


# ---------------- 清单与参数 ----------------

func catalog() -> Array:
	var out: Array = []
	for id in ENSEMBLE:
		var e: Dictionary = ENSEMBLE[id]
		out.append({"id": int(id), "name": str(e["name"]), "heroes": HEROES.duplicate(),
			"slots": e["slots"], "strict": bool(e["strict"]), "ensemble": true})
	for row in ROWS:
		out.append({"id": int(row[0]), "name": str(row[2]), "heroes": Array(str(row[1]).split("+")),
			"slots": {}, "strict": false, "ensemble": false})
	out.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
	return out


func parse_args() -> int:
	var args := OS.get_cmdline_user_args()
	var k := 0
	while k < args.size():
		var a := str(args[k])
		if a == "--ids":
			if k + 1 >= args.size():
				print("配置错误：--ids 需要编号列表，例如 -- --ids 20,21,211")
				return 2
			k += 1
			if not feed_ids(str(args[k])):
				return 2
		elif a.begins_with("--ids="):
			if not feed_ids(a.substr(6)):
				return 2
		else:
			print("忽略参数 " + a)
		k += 1
	return 0


func feed_ids(raw: String) -> bool:
	for part in raw.split(","):
		var s := str(part).strip_edges()
		if s.is_empty():
			continue
		if not s.is_valid_int():
			print("配置错误：编号 %s 不是整数" % s)
			return false
		wanted.append(int(s))
	return true


func run() -> void:
	var cfg := parse_args()
	if cfg != 0:
		quit(cfg)
		return
	var items := catalog()
	var picked: Array = []
	if wanted.is_empty():
		picked = items
	else:
		var known := {}
		for item in items:
			known[int(item["id"])] = true
		var missing: Array = []
		for id in wanted:
			var found := false
			for item in items:
				if int(item["id"]) == id:
					picked.append(item)
					found = true
					break
			if not found and not known.has(id):
				missing.append(id)
		if not missing.is_empty():
			print("配置错误：清单外编号 %s。可用范围：20、21、22，101..112，211..412（200+板号*10+排）。" % str(missing))
			quit(2)
			return
	print("== 全衣橱无头批检 ==  %s" % Time.get_datetime_string_from_system())
	print("清单 %d 款，本次 %d 款%s。" % [items.size(), picked.size(), "（全量）" if wanted.is_empty() else ""])
	for item in picked:
		await audit_item(item)
	summary(picked.size())
	quit(1 if failed_ids.size() > 0 else 0)


func summary(total: int) -> void:
	print("== 结果 ==")
	print("检查 %d 款，PASS %d，FAIL %d。" % [total, passed, failed_ids.size()])
	if failed_ids.is_empty():
		print("失败编号：无")
	else:
		failed_ids.sort()
		var ids: Array = []
		for id in failed_ids:
			ids.append(str(id))
		print("失败编号：" + " ".join(ids))
	if not fails.is_empty():
		print("失败明细：")
		for f in fails:
			print("  - " + str(f))
	var undone: Array = []
	for f in fails:
		if String(f).contains("未实现"):
			undone.append(String(f))
	if not undone.is_empty():
		print("其中未实现 %d 处（等分批制作，落地后重跑即消）：" % undone.size())
		for f in undone:
			print("  - " + str(f))
	if risks.is_empty():
		print("风险：无")
	else:
		print("风险 %d 条（仅提示供人工看，不当失败）：" % risks.size())
		for r in risks:
			print("  - " + str(r))


func mark_failed(id: int) -> void:
	if not failed_ids.has(id):
		failed_ids.append(id)


# ---------------- 单款审计 ----------------

func audit_item(item: Dictionary) -> void:
	var id: int = item["id"]
	var item_why: Array = []
	for hero in item["heroes"]:
		var i := HEROES.find(str(hero))
		if i < 0:
			item_why.append("清单角色 %s 不在五只之列" % str(hero))
			continue
		var res: Dictionary = await audit_hero(id, item, i)
		for w in res["why"]:
			item_why.append("%s %s" % [hero, w])
	if item_why.is_empty():
		passed += 1
	else:
		mark_failed(id)
		for w in item_why:
			fails.append("id=%d %s" % [id, w])
			push_error("id=%d %s" % [id, w])
	# 借穿探针：只对已实现的单角色行款做一次，全套款覆盖五只无需探针。
	if item_why.is_empty() and not bool(item["ensemble"]) and item["heroes"].size() == 1:
		await probe_wrong_hero(id, item)


func audit_hero(id: int, item: Dictionary, i: int) -> Dictionary:
	var hero: String = HEROES[i]
	var fruit := hero == "Yesbi"
	var actor = Cast.make(i)
	actor.name = "audit_%d_%s" % [id, hero]
	actor.scale = Vector3.ONE * float(Cast.RATIO[i])
	root.add_child(actor)
	await process_frame
	actor.animate({}, "smile", 0.0, false)
	var baseline := snapshot(actor)
	var body_box := actor_box(actor)

	# 兜底挂件签名：wardrobe 对 >6 的未知 id 会在两耳槽落下 7 号雪花挂件。
	var catchall := {}
	for slot in [2, 5]:
		gear.change(actor, slot, CATCHALL_ID)
		var probe: Dictionary = measure_slot(actor, slot)
		if bool(probe["has"]) and int(probe["meshes"]) > 0:
			var ps: Vector3 = (probe["aabb"] as AABB).size
			catchall[slot] = [int(probe["tris"]), ps.x, ps.y, ps.z]
		gear.change(actor, slot, 0)

	# 五槽轮换换装并逐槽测量。
	var got := {}
	var outfit_tris := 0
	var outfit_box := AABB()
	var has_box := false
	for slot in SLOTS:
		gear.change(actor, slot, id)
		var info: Dictionary = measure_slot(actor, slot)
		if catchall.has(slot) and bool(info["has"]) and int(info["meshes"]) > 0:
			var sig: Array = catchall[slot]
			var ss: Vector3 = (info["aabb"] as AABB).size
			if int(info["tris"]) == int(sig[0]) and near_box(ss, Vector3(sig[1], sig[2], sig[3])):
				info["catchall"] = true
		got[slot] = info
		if is_real(info):
			outfit_tris += int(info["tris"])
			var jb: AABB = (info["aabb"] as AABB) * joint_of(actor, slot).transform
			outfit_box = jb if not has_box else outfit_box.merge(jb)
			has_box = true
	var real_slots: Array = []
	for slot in SLOTS:
		if is_real(got[slot]):
			real_slots.append(slot)

	# 逐槽缺陷与整体结论。
	var why: Array = []
	for slot in SLOTS:
		for w in got[slot]["why"]:
			why.append("槽%d %s" % [slot, w])
	var expect: Array = item["slots"].get(hero, [])
	var note := ""
	if not expect.is_empty() and not same_slots(real_slots, expect):
		var msg := "槽位实测 %s 与预期 %s 不同" % [slot_list(real_slots), slot_list(expect)]
		if bool(item["strict"]):
			why.append(msg)
		else:
			note = msg
	if real_slots.is_empty():
		why = ["未实现：五槽均无有效内容"]
	collect_risks(id, hero, got, real_slots, outfit_tris, outfit_box, body_box, has_box, fruit, actor)

	# 动作压测与还原复查（只有出衣才跑）。
	if not real_slots.is_empty():
		why.append_array(animation_pass(actor, real_slots, i))
		for slot in real_slots:
			gear.change(actor, slot, id)
			gear.change(actor, slot, id)
		var tris2 := 0
		for slot in real_slots:
			var again: Dictionary = measure_slot(actor, slot)
			tris2 += int(again["tris"])
			for w in again["why"]:
				why.append("重穿 槽%d %s" % [slot, w])
		if tris2 != outfit_tris:
			why.append("重穿后三角数 %d 与首次 %d 不一致" % [tris2, outfit_tris])
	for slot in SLOTS:
		gear.change(actor, slot, 0)
	for w in residue_check(actor, baseline):
		why.append("换回原身后" + w)
	for bad in finite_scan(actor):
		why.append("还原后 %s 变换非有限" % bad)
	actor.free()

	var ok := why.is_empty()
	print("%s id=%d %s 槽=%d %s 三角=%d 盒=%s" % [
		"PASS" if ok else "FAIL", id, hero, real_slots.size(),
		slot_list_named(real_slots), outfit_tris, fmt_box(outfit_box) if has_box else "-"])
	if not note.is_empty():
		print("NOTE id=%d %s %s" % [id, hero, note])
	return {"ok": ok, "why": why, "slots": real_slots, "tris": outfit_tris, "box": outfit_box}


func probe_wrong_hero(id: int, item: Dictionary) -> void:
	var others: Array = []
	for h in HEROES:
		if not item["heroes"].has(h):
			others.append(h)
	if others.is_empty():
		return
	var i := HEROES.find(str(others[0]))
	var actor = Cast.make(i)
	actor.name = "probe_%d_%s" % [id, HEROES[i]]
	root.add_child(actor)
	await process_frame
	var baseline := snapshot(actor)
	var produced := false
	for slot in SLOTS:
		gear.change(actor, slot, id)
		var info: Dictionary = measure_slot(actor, slot)
		if bool(info["has"]) and int(info["meshes"]) > 0:
			produced = true
	for slot in SLOTS:
		gear.change(actor, slot, 0)
	var leftover := residue_check(actor, baseline)
	if produced:
		risks.append("id=%d 向 %s 借穿也出衣，请确认跨角色复用是否符合设计" % [id, HEROES[i]])
	for w in leftover:
		mark_failed(id)
		fails.append("id=%d 借穿探针 %s %s" % [id, HEROES[i], w])
		push_error("id=%d 借穿探针 %s %s" % [id, HEROES[i], w])
	actor.free()


# ---------------- 逐槽测量 ----------------

func joint_of(actor, slot: int) -> Node3D:
	if str(actor.hero) == "Yesbi":
		return actor.root_joint
	return actor.parts.head if (slot == 2 or slot == 5) else actor.parts.body


func is_real(info: Dictionary) -> bool:
	return bool(info["has"]) and int(info["meshes"]) > 0 and not bool(info["catchall"])


func measure_slot(actor, slot: int) -> Dictionary:
	var joint: Node3D = joint_of(actor, slot)
	var info := {"slot": slot, "has": false, "meshes": 0, "tris": 0, "aabb": AABB(), "why": [], "catchall": false}
	var cloth: Node3D = joint.get_node_or_null(PLACE[slot])
	if cloth == null:
		return info
	info["has"] = true
	if cloth.get_parent() != joint:
		info["why"].append("%s 未挂在预期关节 %s 下" % [PLACE[slot], joint.name])
	if not finite_xf(cloth.transform):
		info["why"].append("%s 节点变换非有限" % PLACE[slot])
	if cloth.position.length() > OFFSET_MAX:
		info["why"].append("%s 挂点离关节 %.0f，位置异常" % [PLACE[slot], cloth.position.length()])
	var list: Array = []
	if cloth is MeshInstance3D:
		list.append(cloth)
	list.append_array(cloth.find_children("*", "MeshInstance3D", true, false))
	info["meshes"] = list.size()
	if list.is_empty():
		info["why"].append("挂点存在但无新增网格")
		return info
	var first := true
	for mi in list:
		var m := mi as MeshInstance3D
		var st: Dictionary = mesh_stats(m, joint)
		info["tris"] += int(st["tris"])
		for w in st["why"]:
			info["why"].append(w)
		if not bool(st["mat"]):
			info["why"].append("网格 %s 缺材质" % m.name)
		var ab: AABB = st["aabb"]
		info["aabb"] = ab if first else (info["aabb"] as AABB).merge(ab)
		first = false
	return info


func mesh_stats(m: MeshInstance3D, base: Node3D) -> Dictionary:
	var out := {"tris": 0, "why": [], "mat": true, "aabb": AABB(), "ok": true}
	if m.mesh == null:
		out["ok"] = false
		out["why"].append("mesh 为空")
		return out
	var xf := rel_xf(m, base)
	if not finite_xf(xf):
		out["ok"] = false
		out["why"].append("网格 %s 变换非有限" % m.name)
	if not has_material(m):
		out["mat"] = false
	var ab: AABB = m.mesh.get_aabb()
	if not (ab.size.is_finite() and ab.position.is_finite()):
		out["ok"] = false
		out["why"].append("网格 %s 包围盒非有限" % m.name)
	for s in m.mesh.get_surface_count():
		var arrays: Array = m.mesh.surface_get_arrays(s)
		var verts = arrays[Mesh.ARRAY_VERTEX]
		if verts == null or (verts as PackedVector3Array).size() < 3:
			out["ok"] = false
			out["why"].append("网格 %s 面 %d 顶点不足" % [m.name, s])
			continue
		var va := verts as PackedVector3Array
		for v in va:
			if not v.is_finite():
				out["ok"] = false
				out["why"].append("网格 %s 面 %d 顶点非有限" % [m.name, s])
				break
		var idx = arrays[Mesh.ARRAY_INDEX]
		if idx == null:
			if va.size() % 3 != 0:
				out["ok"] = false
				out["why"].append("网格 %s 面 %d 非索引顶点数非 3 倍" % [m.name, s])
			out["tris"] += va.size() / 3
		else:
			var ia := idx as PackedInt32Array
			if ia.size() % 3 != 0:
				out["ok"] = false
				out["why"].append("网格 %s 面 %d 索引数非 3 倍" % [m.name, s])
			var vmax := 0
			for k in ia:
				vmax = maxi(vmax, k)
			if vmax >= va.size():
				out["ok"] = false
				out["why"].append("网格 %s 面 %d 索引越界" % [m.name, s])
			out["tris"] += ia.size() / 3
	if not bool(out["ok"]):
		return out
	out["aabb"] = ab * xf
	return out


func has_material(m: MeshInstance3D) -> bool:
	if m.material_override != null:
		return true
	if m.mesh == null:
		return false
	for s in m.mesh.get_surface_count():
		if m.get_active_material(s) != null:
			return true
	return false


func rel_xf(node: Node3D, base: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != base:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


# ---------------- 风险清单（不当失败） ----------------

func collect_risks(id: int, hero: String, got: Dictionary, real_slots: Array, outfit_tris: int,
		outfit_box: AABB, body_box: AABB, has_box: bool, fruit: bool, actor) -> void:
	if real_slots.is_empty():
		return
	var tag := "id=%d %s" % [id, hero]
	if outfit_tris > int(TRI_OUTFIT_MAX):
		risks.append("%s 整套三角数 %d 超常（阈值 %.0f），请人工看" % [tag, outfit_tris, TRI_OUTFIT_MAX])
	for slot in real_slots:
		var info: Dictionary = got[slot]
		if float(info["tris"]) > TRI_SLOT_MAX:
			risks.append("%s 槽%d 三角数 %d 超常" % [tag, slot, info["tris"]])
	# 疑似挡眼：两耳槽内容探进面部盒（兔形头部局部）；眼饰类为预期仍列出。
	if not fruit:
		for slot in [2, 5]:
			if slot in real_slots and (got[slot]["aabb"] as AABB).intersects(FACE_BOX):
				var tag2 := "（眼饰属预期）" if FACE_ACCESSORY.has(id) else ""
				risks.append("%s 槽%d 疑似挡眼%s，请人工确认遮挡范围" % [tag, slot, tag2])
	# 过宽 / 超界：实测包围盒相对原身包围盒的倍率。
	if has_box and body_box.size.x > 1.0:
		var labels := [["宽(X)", outfit_box.size.x, body_box.size.x], ["高(Y)", outfit_box.size.y, body_box.size.y], ["厚(Z)", outfit_box.size.z, body_box.size.z]]
		for row in labels:
			var ratio: float = float(row[1]) / float(row[2])
			if ratio > BBOX_RATIO_MAX:
				var kind := "过宽" if row[0].begins_with("宽") else "超界"
				risks.append("%s %s：%.1f 倍原身（%.0f/%.0f），请人工确认" % [tag, kind, ratio, row[1], row[2]])


# ---------------- 动作压测 ----------------

func animation_pass(actor, real_slots: Array, i: int) -> Array:
	var why: Array = []
	var labels := {"walk": "走路", "bow": "点头", "sit": "坐下", "dance": "举手", "turn": "转身"}
	for kind in labels.keys():
		for f in build_frames(str(kind), i):
			actor.animate(f["pose"], f["cel"], float(f["t"]), bool(f["walking"]))
			gear.follow(actor, float(f["t"]), str(f["follow"]))
			if kind == "turn":
				actor.rotation.y = float(f["yaw"])
			for bad in finite_scan(actor):
				why.append("%s 动画中 %s 变换非有限" % [labels[kind], bad])
			for slot in real_slots:
				var joint: Node3D = joint_of(actor, slot)
				if joint.get_node_or_null(PLACE[slot]) == null:
					why.append("%s 动画中槽%d %s 脱落" % [labels[kind], slot, PLACE[slot]])
		if kind == "turn":
			actor.rotation.y = 0.0
	actor.animate({}, "smile", 0.0, false)
	for bad in finite_scan(actor):
		why.append("收尾 %s 变换非有限" % bad)
	return why


func build_frames(kind: String, i: int) -> Array:
	var fruit: bool = HEROES[i] == "Yesbi"
	var out: Array = []
	if kind == "walk":
		# 复用队伍踏步段做走路压测：双脚交替、躯干起伏、结尾抬手。
		var dur: float = Ensemble.DURATIONS[1]
		for k in 15:
			var t := dur * float(k) / 14.0
			var r: Dictionary = Ensemble.sample(1, i, t)
			out.append({"pose": r["pose"], "cel": r["face"], "t": t, "walking": true, "follow": "walk", "yaw": 0.0})
	elif kind == "bow":
		for k in 10:
			var t := 2.7 * float(k) / 9.0
			out.append({"pose": Gestures.sample("bow", t, fruit), "cel": Gestures.face("bow", t, 0),
				"t": t, "walking": false, "follow": "idle", "yaw": 0.0})
	elif kind == "sit":
		for k in 3:
			out.append({"pose": sit_pose(k), "cel": "smile", "t": float(k) * 0.5,
				"walking": false, "follow": "idle", "yaw": 0.0})
	elif kind == "dance":
		for k in 9:
			var t := 2.4 * float(k) / 8.0
			out.append({"pose": Gestures.sample("dance", t, fruit), "cel": Gestures.face("dance", t, 0),
				"t": t, "walking": false, "follow": "dance", "yaw": 0.0})
	elif kind == "turn":
		for k in 9:
			out.append({"pose": {}, "cel": "smile", "t": float(k) * 0.1,
				"walking": false, "follow": "idle", "yaw": TAU * float(k) / 8.0})
	return out


# 坐姿合成姿态：躯干下沉、双脚前伸、手搭身前。样角没有现成坐姿动作源。
func sit_pose(k: int) -> Dictionary:
	var drop: float = [-30.0, -33.0, -30.5][k]
	var fwd: float = [56.0, 58.0, 57.0][k]
	var shape := Basis.from_scale(Vector3(1.04, 0.9, 1.06))
	var off := Vector3(0.0, drop, 4.0)
	var pose := {}
	pose.body = Transform3D(shape, off)
	pose.tail = Transform3D(Basis.IDENTITY, off)
	var neck := Vector3.UP * 70.0
	pose.head = Transform3D(Basis(Vector3.RIGHT, 0.05), shape * neck + off - neck)
	for s in [-1.0, 1.0]:
		var foot: String = "left_foot" if s < 0.0 else "right_foot"
		pose[foot] = Transform3D(Basis(Vector3.RIGHT, -0.42), Vector3(0.0, 6.0, fwd))
		var hand: String = "left_hand" if s < 0.0 else "right_hand"
		pose[hand] = Transform3D(Basis.IDENTITY, Vector3(s * 6.0, drop + 6.0, 24.0))
	return pose


# ---------------- 基线与还原 ----------------

func joints_all(actor) -> Array:
	var out: Array = []
	for key in actor.parts:
		out.append(actor.parts[key])
	if actor.get("root_joint") != null:
		out.append(actor.get("root_joint"))
	return out


func snapshot(actor) -> Dictionary:
	var joints := {}
	for j in joints_all(actor):
		joints[str(j.name)] = int(j.get_child_count())
	return {"joints": joints, "meshes": mesh_count(actor)}


func mesh_count(actor) -> int:
	return actor.find_children("*", "MeshInstance3D", true, false).size()


func residue_check(actor, baseline: Dictionary) -> Array:
	var why: Array = []
	for n in actor.find_children("*", "Node3D", true, false):
		var nm := str((n as Node3D).name)
		if nm in ["Coat", "Hat", "Scarf", "Bottom", "HatRight"]:
			why.append("遗留节点 " + nm)
	var joints := {}
	for j in joints_all(actor):
		joints[str(j.name)] = int(j.get_child_count())
	for key in baseline["joints"]:
		var now: int = joints.get(key, -1)
		if now != int(baseline["joints"][key]):
			why.append("%s 子节点 %d→%d" % [key, int(baseline["joints"][key]), now])
	var now_meshes := mesh_count(actor)
	if now_meshes != int(baseline["meshes"]):
		why.append("网格实例 %d→%d" % [int(baseline["meshes"]), now_meshes])
	return why


func actor_box(actor) -> AABB:
	var out := AABB()
	var first := true
	for n in actor.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null:
			continue
		var ab: AABB = m.mesh.get_aabb() * rel_xf(m, actor)
		out = ab if first else out.merge(ab)
		first = false
	return out


func finite_scan(actor) -> Array:
	var bad: Array = []
	for n in actor.find_children("*", "Node3D", true, false):
		var nd := n as Node3D
		if not finite_xf(nd.transform):
			bad.append(str(nd.name))
	return bad


func finite_xf(t: Transform3D) -> bool:
	return t.origin.is_finite() and t.basis.x.is_finite() and t.basis.y.is_finite() and t.basis.z.is_finite()


# ---------------- 小工具 ----------------

func same_slots(got: Array, expect: Array) -> bool:
	if got.size() != expect.size():
		return false
	for s in expect:
		if not got.has(s):
			return false
	return true


func slot_list(slots: Array) -> String:
	var txt: Array = []
	for s in slots:
		txt.append(str(s))
	return "[" + ",".join(txt) + "]"


func slot_list_named(slots: Array) -> String:
	var txt: Array = []
	for s in slots:
		txt.append("%d.%s" % [s, PLACE[s]])
	return "[" + " ".join(txt) + "]"


func fmt_box(ab: AABB) -> String:
	return "%.0fx%.0fx%.0f" % [ab.size.x, ab.size.y, ab.size.z]


func near_box(v: Vector3, ref: Vector3) -> bool:
	var pairs := [[v.x, ref.x], [v.y, ref.y], [v.z, ref.z]]
	for pair in pairs:
		var tol := maxf(0.02 * absf(float(pair[1])), 0.5)
		if absf(float(pair[0]) - float(pair[1])) > tol:
			return false
	return true
