extends RefCounted
## 造型编号与试衣间售卖范围分开。101 起按首批六板的上下排，211 起按第二批板号和排号。
## 五只成组的编号 20、21、22 对应衣橱 10、11、12。角色按 friend_models.HEROES 排列。
const FAMILY:={
	20:["草莓牛奶","蓝莓牛角扣","焦糖小熊","丁香绗缝","鼠尾草背心"],
	21:["双帽小披肩","胡桃夹子礼兵","冬青小精灵","姜饼驯鹿","松针邮差"],
	22:["杏粉毛衫","雾蓝毛衫","蜂蜜毛衫","丁香毛衫","青苔毛衫"],
}
const SOURCE:={
	21:"gala",22:"knits",
	101:"hearth",102:"hearth",103:"hearth",104:"hearth",105:"hearth",106:"hearth",
	107:"school",108:"school",109:"school",110:"school",111:"school",112:"school",
	211:"pine",212:"pine",213:"pine",221:"pine",222:"pine",223:"pine",
	231:"sleepy",232:"sleepy",233:"sleepy",241:"sleepy",242:"sleepy",243:"sleepy",
	251:"field",252:"field",253:"field",261:"field",262:"field",263:"field",
	271:"town",272:"town",273:"town",281:"town",282:"town",283:"town",
	291:"moon",292:"moon",293:"moon",301:"moon",302:"moon",303:"moon",
	311:"wing",312:"wing",313:"wing",321:"wing",322:"wing",323:"wing",
	331:"fruit",332:"fruit",333:"fruit",341:"fruit",342:"fruit",343:"fruit",
	351:"sugar",352:"sugar",353:"sugar",361:"sugar",362:"sugar",363:"sugar",
	371:"ties",372:"ties",373:"ties",381:"ties",382:"ties",383:"ties",391:"ties",392:"ties",393:"ties",
	401:"group",402:"group",403:"group",411:"group",412:"group",
}
# 展示名、原稿角色、图板分类。两人连枝款分别绑定在各自的头和身体上。
const ROWS:={
	101:["黑色连体衣",[0],"扮装"],
	102:["菠萝装",[0],"扮装"],
	103:["圣诞袜",[0],"节庆"],
	104:["红冬衣",[0],"节庆"],
	105:["小黄领结",[0],"节庆"],
	106:["大粉蝶结",[0],"节庆"],
	107:["白色练功服",[0],"日常"],
	108:["白色厨师服",[0],"职业"],
	109:["红领带背心",[0],"日常"],
	110:["黄帽背带裤",[0],"日常"],
	111:["粉衫背带裤",[2],"日常"],
	112:["名牌背心",[3],"日常"],
	211:["圣诞树裙",[0],"节庆"],
	212:["双耳圣诞帽",[0],"节庆"],
	213:["红围巾与粉开衫",[0],"节庆"],
	221:["红围巾与粉开衫",[1],"节庆"],
	222:["蓝色圆点睡衣",[1],"日常"],
	223:["草绿挎包",[1],"配件"],
	231:["粉色圆点睡衣",[0],"日常"],
	232:["黑色拉链棉服",[0],"日常"],
	233:["蓝绒连帽衫",[0],"日常"],
	241:["双耳罩盘扣衣",[0],"日常"],
	242:["小黄鸭蓝衫",[0],"日常"],
	243:["粉花冠波点裙",[0],"日常"],
	251:["蓝圆帽制服",[0],"日常"],
	252:["黄领巾背带裤",[0],"日常"],
	253:["黄帽红书包",[0],"职业"],
	261:["麦色草帽白衫",[0],"职业"],
	262:["草帽条纹绿裤",[0],"日常"],
	263:["青苹果雨衣",[0],"日常"],
	271:["黄色配送服",[0],"职业"],
	272:["深蓝帽餐厅制服",[0],"职业"],
	273:["条纹围裙厨师",[0],"职业"],
	281:["学士帽披领",[0],"职业"],
	282:["黑白花边女仆裙",[0],"职业"],
	283:["运动发带套装",[0],"扮装"],
	291:["玫红宽檐软帽",[0],"日常"],
	292:["胡萝卜纹裹衣",[0],"日常"],
	293:["蓝条纹睡衣",[0],"日常"],
	301:["红披风勇者",[0],"扮装"],
	302:["太空服",[0],"扮装"],
	303:["紫色巫师",[0],"扮装"],
	311:["粉花鱼尾",[0],"扮装"],
	312:["棕色触角玩偶装",[0],"扮装"],
	313:["蓝色蝶翼",[0],"扮装"],
	321:["青色双马尾舞台装",[0],"扮装"],
	322:["绿色墨镜",[0],"配件"],
	323:["黑色耳机",[0],"配件"],
	331:["红苹果壳",[0],"包裹"],
	332:["水蜜桃套",[0],"包裹"],
	333:["菠萝头套",[0],"包裹"],
	341:["香蕉套",[0],"包裹"],
	342:["粽叶包裹",[0],"包裹"],
	343:["半颗苹果壳",[0],"包裹"],
	351:["糖果装",[0],"包裹"],
	352:["糖果装",[1],"包裹"],
	353:["双人荔枝壳",[0,1],"包裹"],
	361:["胸前红蝶结",[0],"配件"],
	362:["粉色耳麦与挎包",[0],"配件"],
	363:["珊瑚蝶结与粉包",[0],"配件"],
	371:["红领巾",[0],"配件"],
	372:["条纹粉围巾",[0],"配件"],
	373:["长红围巾",[0],"配件"],
	381:["小绿叶",[0],"配件"],
	382:["粉色睡眠眼罩",[0],"配件"],
	383:["耳瓣绷带",[0],"配件"],
	391:["温泉毛巾",[0],"配件"],
	392:["天使光环",[0],"配件"],
	393:["红色发结",[0],"配件"],
	401:["垂耳圣诞短外套",[2],"节庆"],
	402:["单耳圣诞帽",[1],"节庆"],
	403:["红色短毛衣",[3],"节庆"],
	411:["双帽红冬衣",[0],"节庆"],
	412:["深灰配送服",[3],"职业"],
}
const STUDIO:=[103,311,331,341,342,343,351,352,353]
const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const OutfitSpec=preload("res://art/outfit_spec.gd")
const AssetLoader=preload("res://art/asset_loader.gd")
static var loaded:={}

static func title(id:int,who:int)->String:
	if FAMILY.has(id) and who in range(5):return FAMILY[id][who]
	if ROWS.has(id) and who in ROWS[id][1]:return ROWS[id][0]
	return ""

static func models(id:int)->Array:
	if FAMILY.has(id):return [0,1,2,3,4]
	return ROWS[id][1] if ROWS.has(id) else []

static func module(id:int)->GDScript:
	if not SOURCE.has(id):return null
	var source:String=SOURCE[id]
	if not loaded.has(source):
		var path:="res://nobi_study/atelier/"+source+".gd"
		if not ResourceLoader.exists(path):return null
		var pattern:=load(path) as GDScript
		if not pattern or not pattern.can_instantiate():return null
		loaded[source]=pattern
	return loaded[source]

static func dress(w,actor:Node3D,slot:int,joint:Node3D,id:int)->void:
	var who:=HEROES.find(actor.hero)
	if who not in models(id):return
	var m:=module(id)
	if m:
		m.dress(w,actor,slot,joint,id)
		return
	# 0.5.0 全衣橱 GLB 兜底：为尚未手写旧 GDScript 模块的 62+ 款接入标准骨骼服装 GLB，
	# 在首个槽位统一挂入整套服装并缩放到旧角色像素坐标系（211 单位/身高），避免重复叠加。
	var spec:=OutfitSpec.get_by_legacy(id)
	if spec.is_empty():return
	var first_slot:=1
	var raw_dict:Dictionary=spec.get("raw",{})
	var slot_ids:Variant=raw_dict.get("slot_ids",{})
	if slot_ids is Dictionary and not slot_ids.is_empty():
		var min_s:=99
		for k in slot_ids.keys():
			min_s=mini(min_s,int(k))
		if min_s<99:first_slot=min_s
	if slot!=first_slot:return
	var gpath:String=str(spec.get("glb_path",""))
	var inst:Node3D=AssetLoader.instantiate(gpath)
	if inst==null:return
	var cloth:=Node3D.new()
	cloth.name=w.PLACE[slot]
	joint.add_child(cloth)
	var ratio:float=1.0 if who<3 else (0.75 if who==3 else 0.58)
	var px_scale:float=211.0/maxf(0.5,1.006*ratio)
	inst.scale=Vector3.ONE*px_scale
	# 抵消 body/head 关节自身的本地 Y 偏移，使服装按脚底原点对齐旧模型躯干
	inst.position=-joint.position
	cloth.add_child(inst)
