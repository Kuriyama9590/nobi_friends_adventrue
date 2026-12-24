extends SceneTree
## 两天故事独立存档 tale_state.gd、买菜账本接口与 winter_days.gd 接入的局部无头检查。
## 不写文件、不联网、不打开窗口；只使用 --headless --audio-driver Dummy 与隔离 APPDATA。

const Tale=preload("res://snow_street/tale_state.gd")
const Days=preload("res://snow_street/winter_days.gd")
const Pantry=preload("res://snow_street/pantry.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const ShopPlan=preload("res://snow_street/shop_plan.gd")
const FIELD_ZONE:=ShopPlan.FIRST+10
const STORE_ZONE:=ShopPlan.FIRST+18
const PUBLIC_BOX:=5
const FRIDGE_BOX:=6
const TABLE_BOX:=7
const CHEF:=4

var checks:=0
var failed:=0

class Probe extends RefCounted:
	const C=preload("res://snow_street/shop_catalog.gd")
	var bag
	var zone:=0
	var minutes:=600.0
	var selected:=0

	func _init(p_bag=null)->void:
		bag=p_bag

	func actor()->Dictionary:
		return {"zone":zone,"p":Vector2.ZERO,"tasks":[]}

	func open(shop:String)->bool:
		var h:Array=C.hours(shop)
		return h.size()>=2 and minutes>=float(h[0])*60. and minutes<float(h[1])*60.

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",msg)

func _has_chinese(text:String)->bool:
	for i in text.length():
		var code:int=text.unicode_at(i)
		if code>=0x4E00 and code<=0x9FFF:return true
	return false

func _empty_bag(money:int=0)->RefCounted:
	var p= Pantry.new()
	var boxes:Array=[]
	for _i in 8:boxes.append({})
	check(p.restore({"version":1,"money":money,"boxes":boxes}),"准备空白词袋")
	return p

func _box(bag,index:int,item:String)->int:
	return int(bag.items(index).get(item,0))

func _bad_tale(target,base:Dictionary,mutate:Callable,label:String)->void:
	var before:Dictionary=target.save()
	var bad:Dictionary=base.duplicate(true)
	mutate.call(bad)
	var result:bool=target.restore(bad)
	check(not result,"tale 拒绝 "+label)
	check(_has_chinese(target.error),"tale 中文错误 "+label)
	check(target.save()==before,"tale 失败不污染 "+label)

func run()->void:
	check(DisplayServer.get_name()=="headless","必须无头运行")
	check(AudioServer.get_driver_name()=="Dummy","必须使用 Dummy 音频")
	_test_interface()
	_test_tale_restore()
	_test_days_integration()
	_test_needed_and_cost()
	_test_purchase()
	_test_gather()
	print("snow_tale_state_check ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)

func _test_interface()->void:
	var t:=Tale.new()
	check(t is RefCounted,"Tale 继承 RefCounted")
	check(t.key=="" and t.line==0 and t.away==false and t.auto_read==true,"初始字段默认值")
	check(t.bear==-1 and t.puck==-1 and t.bowl==-1,"故事结果初始 -1")
	check(t.error=="" and t.error is String,"初始 error 为空中文接口")
	check(not t.active(),"空 key 非活动")
	t.key="end"
	check(not t.active(),"end 非活动")
	check(Tale.ORDER.size()==42 and Tale.ORDER[0]=="paper" and Tale.ORDER.back()=="end","节点列表顺序")
	t.key="paper"
	t.away=true
	check(t.active(),"away 不影响 active")
	t.key="menu"
	t.away=false
	check(t.active(),"非 end 节点活动")
	var dawn:int=Tale.ORDER.find("morning")
	check(dawn>=0 and Tale.ORDER.slice(dawn,dawn+4)==["morning","hearth","parcels","breakfast"],"先开窗台上的红盒，再下楼取壁炉边的绿盒，最后大家互送礼物")
	for i in Tale.ORDER.size():
		t.key=Tale.ORDER[i]
		t.line=7
		if i+1<Tale.ORDER.size():
			t.advance()
			check(t.key==Tale.ORDER[i+1],"advance 顺序 %s"%Tale.ORDER[i])
			check(t.line==0,"advance 重置 line %s"%Tale.ORDER[i])
		else:
			t.advance()
			check(t.key=="end" and t.line==7,"end 上 advance 无操作")
	t.key=""
	t.line=5
	t.advance()
	check(t.key=="" and t.line==5,"空 key advance 无操作")
	check(t.error=="","advance 不改 error")
	check(t.save()=={"key":"","line":5,"away":false,"auto_read":true,"bear":-1,"puck":-1,"bowl":-1},"save 字段完整")

func _test_tale_restore()->void:
	var t:=Tale.new()
	var base:Dictionary={"key":"market","line":3,"away":true,"auto_read":false,"bear":0,"puck":1,"bowl":0}
	check(t.restore(base),"合法存档可还原")
	check(t.key=="market" and t.line==3 and t.away and not t.auto_read,"还原基础字段")
	check(t.bear==0 and t.puck==1 and t.bowl==0 and t.error=="","还原结果字段")
	var legal_edges:Array=[
		{"key":"","line":0,"away":false,"auto_read":true,"bear":-1,"puck":-1,"bowl":-1},
		{"key":"end","line":128,"away":true,"auto_read":false,"bear":1,"puck":0,"bowl":1},
	]
	for edge in legal_edges:
		check(t.restore(edge),"边界合法存档")
		check(t.save()==edge,"边界字段原样")
	var copy:Dictionary=base.duplicate(true)
	t.restore(base)
	var snapshot:Dictionary=t.save()
	snapshot["key"]="paper"
	check(t.key=="market","外部改动存档不影响实例")
	t.restore(base)
	check(not t.restore([]) and _has_chinese(t.error),"非字典拒绝")
	check(not t.restore(null) and t.save()==base,"null 拒绝且不变")
	check(not t.restore("market") and t.save()==base,"字符串拒绝且不变")
	for field in Tale.FIELDS:
		_bad_tale(t,base,func(d):d.erase(field),"缺 "+field)
	_bad_tale(t,base,func(d):d["extra"]=1,"多字段")
	_bad_tale(t,base,func(d):d["key"]=StringName("market"),"key 字符串名")
	_bad_tale(t,base,func(d):d["key"]=1,"key 整数")
	_bad_tale(t,base,func(d):d["key"]=null,"key 空值")
	_bad_tale(t,base,func(d):d["key"]="ending","key 未知")
	_bad_tale(t,base,func(d):d["key"]=" paper","key 空白")
	for bad_line in [-1,129,1000,"1",1.0,true,null]:
		var tag=str(bad_line)
		_bad_tale(t,base,func(d):d["line"]=bad_line,"line "+tag)
	for field in ["away","auto_read"]:
		for bad_bool in [0,1,"true",null]:
			var tag=field+" "+str(bad_bool)
			_bad_tale(t,base,func(d):d[field]=bad_bool,tag)
	for field in ["bear","puck","bowl"]:
		for bad_value in [-2,2,99,"0",0.0,true,null]:
			var tag=field+" "+str(bad_value)
			_bad_tale(t,base,func(d):d[field]=bad_value,tag)
	check(t.restore(copy),"失败后仍可合法读档")
	check(t.key=="market" and t.line==3 and t.bear==0,"合法读档恢复 key、line 与结果")
	check(t.error=="","成功读档清空 error")

func _test_days_integration()->void:
	var days=Days.new()
	var raw:Dictionary=days.save()
	check(raw.has("tale") and raw["tale"] is Dictionary,"WinterDays.save 含 tale")
	days.tale.key="market"
	days.tale.line=4
	days.tale.away=true
	days.tale.auto_read=false
	days.tale.bear=1
	days.tale.puck=0
	days.tale.bowl=1
	var before:Dictionary=days.save()
	var again:Dictionary=days.save()
	check(before==again,"save 不改 tale 状态")
	check(days.tale.key=="market" and days.tale.line==4,"save 不改 tale 字段")
	var clone=Days.new()
	var payload:Dictionary=before.duplicate(true)
	check(clone.restore(payload),"WinterDays 还原含 tale 存档")
	check(payload==before,"WinterDays 读档不改原存档字典")
	check(clone.tale.save()==days.tale.save(),"tale 数据还原一致")
	check(clone.tale.key=="market" and clone.tale.bowl==1,"tale 活动字段还原")
	before["tale"]["key"]="paper"
	check(clone.tale.key=="market","改动外部存档不改已还原 tale")
	var legacy=days.save()
	legacy.erase("tale")
	var target=Days.new()
	target.tale.key="scarf"
	target.tale.line=9
	check(target.restore(legacy),"旧档缺 tale 可还原")
	check(not legacy.has("tale"),"旧档读档不改原字典")
	check(target.tale.key=="" and target.tale.line==0 and not target.tale.active(),"旧档缺字段回到干净默认")
	check(target.tale.auto_read==true and target.tale.bear==-1,"旧档默认值完整")
	var stable=Days.new()
	stable.tale.key="milk"
	stable.tale.line=2
	stable.tale.away=true
	var previous:Dictionary=stable.save()
	var bad:Dictionary=days.save()
	bad["tale"]={"key":"unknown","line":0,"away":false,"auto_read":true,"bear":-1,"puck":-1,"bowl":-1}
	check(not stable.restore(bad),"WinterDays 拒绝坏 tale")
	check(stable.save()==previous,"WinterDays 拒绝坏 tale 不污染其他账本或当前 tale")
	var bad_type:Dictionary=days.save()
	bad_type["tale"]="broken"
	check(not stable.restore(bad_type) and stable.save()==previous,"WinterDays 拒绝非字典 tale 且全量不污染")

func _test_needed_and_cost()->void:
	var bag=_empty_bag(100)
	var sim=Probe.new(bag)
	var t:=Tale.new()
	check(t.needed(sim,"胡萝卜")==2 and t.needed(sim,"牛奶")==1,"空包所需 2 胡萝卜 1 牛奶")
	check(t.needed(sim,"面粉")==0 and t.needed(sim,"胡萝卜浓汤")==0 and t.needed(null,"胡萝卜")==0,"非食谱或无效 sim 为 0")
	check(t.cost(sim,"胡萝卜")==6 and t.cost(sim,"牛奶")==4,"空包成本按田野集与便利店")
	check(Catalog.price("田野集","胡萝卜")==3 and Catalog.price("雪灯便利店","牛奶")==4,"货价核对")
	check(t.cost(sim,"面粉")==0,"非食谱成本为 0")
	bag.buy(0,"胡萝卜","田野集")
	check(t.needed(sim,"胡萝卜")==1 and t.cost(sim,"胡萝卜")==3,"本人包计入所需")
	bag.transfer(0,PUBLIC_BOX,"胡萝卜")
	check(t.needed(sim,"胡萝卜")==1,"公共包计入所需")
	bag.transfer(PUBLIC_BOX,1,"胡萝卜")
	check(t.needed(sim,"胡萝卜")==1,"他人随手包也可计入总持有")
	bag.transfer(1,FRIDGE_BOX,"胡萝卜")
	check(t.needed(sim,"胡萝卜")==1,"冰箱计入所需")
	bag.buy(2,"胡萝卜","田野集")
	check(t.needed(sim,"胡萝卜")==0 and t.cost(sim,"胡萝卜")==0,"已齐不差额")
	bag.buy(3,"胡萝卜","田野集")
	check(t.needed(sim,"胡萝卜")==0 and t.cost(sim,"胡萝卜")==0,"多余不出现负数")
	# 桌上浓汤直接视为齐全，空包也不再要料。
	var empty=_empty_bag(0)
	empty.restore({"version":1,"money":0,"boxes":[{},{},{},{},{},{},{},{"胡萝卜浓汤":1}]})
	check(t.needed(Probe.new(empty),"胡萝卜")==0 and t.needed(Probe.new(empty),"牛奶")==0,"已有浓汤所需为 0")
	check(t.cost(Probe.new(empty),"胡萝卜")==0 and t.cost(Probe.new(empty),"牛奶")==0,"已有浓汤成本为 0")
	# 冰箱初始材料足以做一碗，不需要买。
	var fresh=Probe.new(Pantry.new())
	check(t.needed(fresh,"胡萝卜")==0 and t.needed(fresh,"牛奶")==0,"初始冰箱材料齐全")
	check(t.cost(fresh,"胡萝卜")==0 and t.cost(fresh,"牛奶")==0,"材料齐全不计成本")

func _test_purchase()->void:
	var t:=Tale.new()
	var bag=_empty_bag(10)
	var sim=Probe.new(bag)
	var base:Dictionary=bag.dump()
	t.key="paper"
	check(not t.purchase(sim,"胡萝卜") and _has_chinese(t.error),"非 market 不能下单")
	check(t.key=="paper" and bag.dump()==base,"拒绝不改 key 或钱物")
	t.key="market"
	check(not t.purchase(sim,"牛奶") and _has_chinese(t.error),"market 只买胡萝卜")
	check(bag.dump()==base,"错商品不扣钱")
	t.key="milk"
	check(not t.purchase(sim,"胡萝卜") and _has_chinese(t.error),"milk 只买牛奶")
	check(bag.dump()==base,"milk 错商品不扣钱")
	t.key="market"
	sim.zone=STORE_ZONE
	check(not t.purchase(sim,"胡萝卜") and _has_chinese(t.error),"market 店外不能下单")
	sim.zone=FIELD_ZONE
	sim.minutes=19.*60.
	check(not t.purchase(sim,"胡萝卜") and _has_chinese(t.error),"田野集打烊不能下单")
	sim.minutes=7.*60.-1.
	check(not t.purchase(sim,"胡萝卜") and _has_chinese(t.error),"田野集开门前不能下单")
	check(bag.dump()==base and t.error!="","店外/打烊均不改钱物")
	sim.minutes=7.*60.
	var before_money:int=bag.money
	check(t.purchase(sim,"胡萝卜"),"market 店内营业可买胡萝卜")
	check(bag.money==before_money-6 and bag.money==4,"买两根胡萝卜扣 6 元")
	check(_box(bag,sim.selected,"胡萝卜")==0 and _box(bag,PUBLIC_BOX,"胡萝卜")==2,"买到公共包")
	check(t.key=="market" and t.line==0 and t.bear==-1,"购买不推进故事")
	var paid:Dictionary=bag.dump()
	check(t.purchase(sim,"胡萝卜") and t.error=="","已齐全重复下单幂等")
	check(bag.dump()==paid,"已齐全不重复扣款或入库")
	check(t.purchase(sim,"胡萝卜") and bag.dump()==paid,"幂等第二次仍不扣")
	# 便利店全天：零点和 23:59 均可买牛奶。
	t.key="milk"
	sim.zone=STORE_ZONE
	sim.minutes=0.
	var milk_bag=_empty_bag(10)
	var milk_sim=Probe.new(milk_bag)
	milk_sim.zone=STORE_ZONE
	milk_sim.minutes=23.*60.+59.
	check(t.purchase(milk_sim,"牛奶"),"便利店 23:59 可买牛奶")
	check(milk_bag.money==6 and _box(milk_bag,PUBLIC_BOX,"牛奶")==1,"牛奶扣 4 元进公共包")
	check(t.key=="milk" and milk_sim.selected==0,"牛奶购买不改 key")
	var milk_paid:Dictionary=milk_bag.dump()
	check(t.purchase(milk_sim,"牛奶") and milk_bag.dump()==milk_paid,"牛奶已齐全幂等不扣")
	# 部分已有：只补缺额。
	var part_bag=_empty_bag(8)
	part_bag.buy(0,"胡萝卜","田野集")
	var part_sim=Probe.new(part_bag)
	part_sim.zone=FIELD_ZONE
	part_sim.minutes=12.*60.
	t.key="market"
	check(t.purchase(part_sim,"胡萝卜"),"只缺一根时补买一根")
	check(part_bag.money==2 and _box(part_bag,PUBLIC_BOX,"胡萝卜")==1 and _box(part_bag,0,"胡萝卜")==1,"补买只扣 3 元且不动已有")
	# 钱不够原子不变。
	var poor=_empty_bag(5)
	var poor_sim=Probe.new(poor)
	poor_sim.zone=FIELD_ZONE
	var poor_before:Dictionary=poor.dump()
	t.key="market"
	check(not t.purchase(poor_sim,"胡萝卜") and _has_chinese(t.error),"差 1 元买胡萝卜拒绝")
	check(poor.dump()==poor_before,"钱不够不扣不变")
	# 余额刚好 6 元归零也成功。
	var exact=_empty_bag(6)
	var exact_sim=Probe.new(exact)
	exact_sim.zone=FIELD_ZONE
	check(t.purchase(exact_sim,"胡萝卜") and exact.money==0,"恰好够钱买齐归零")
	# 便利店不是营业中拒绝。
	var closed_bag=_empty_bag(50)
	var closed_sim=Probe.new(closed_bag)
	closed_sim.zone=STORE_ZONE
	# 便利店 0-24：24:00 理解为下一日 00:00，不落在当天 minutes。
	closed_sim.minutes=24.*60.
	t.key="milk"
	var closed_before:Dictionary=closed_bag.dump()
	check(not t.purchase(closed_sim,"牛奶") and _has_chinese(t.error),"闭店时便利店拒绝")
	check(closed_bag.dump()==closed_before,"闭店拒绝不扣钱")
	# 冰箱已足时即使钱为 0 也视为已齐全，幂等成功。
	var no_money=_empty_bag(0)
	var no_sim=Probe.new(no_money)
	no_sim.zone=FIELD_ZONE
	check(t.purchase(no_sim,"胡萝卜")==false,"空材料但 key milk 不可买胡萝卜")
	t.key="market"
	var fridge_bag=Pantry.new()
	fridge_bag.money=0
	var fridge_sim=Probe.new(fridge_bag)
	fridge_sim.zone=FIELD_ZONE
	var full_before:Dictionary=fridge_bag.dump()
	check(t.purchase(fridge_sim,"胡萝卜") and fridge_bag.dump()==full_before,"初始冰箱已齐时零钱幂等")
	check(t.error=="","幂等成功清空 error")

func _test_gather()->void:
	var t:=Tale.new()
	t.key="kitchen"
	# 材料不足：不动任何包，不自动开锅或推进。
	var lacking=_empty_bag(0)
	lacking.buy(0,"胡萝卜","田野集")
	lacking.transfer(0,1,"胡萝卜")
	var lack_sim=Probe.new(lacking)
	lack_sim.zone=1
	var lack_before:Dictionary=lacking.dump()
	check(not t.gather_food(lack_sim) and _has_chinese(t.error),"缺牛奶聚集失败")
	check(lacking.dump()==lack_before and t.key=="kitchen" and t.error!="","聚集失败不改包与 key")
	# 齐全但只在厨师本人+公共+冰箱可见：无需搬运。
	var ready=Pantry.new()
	var ready_sim=Probe.new(ready)
	ready_sim.zone=1
	var ready_before:Dictionary=ready.dump()
	check(t.gather_food(ready_sim) and t.error=="","厨师/公共/冰箱齐全时成功")
	check(ready.dump()==ready_before and t.key=="kitchen","齐全无需搬运也不开锅不改 key")
	# 一人带一份胡萝卜，厨师带牛奶，公共牛奶多余不动；只转过多的缺口。
	var mix=_empty_bag(0)
	mix.restore({"version":1,"money":0,"boxes":[
		{"胡萝卜":2,"牛奶":2},
		{"胡萝卜":1},
		{"牛奶":1},
		{"胡萝卜":1},
		{"牛奶":1},
		{"胡萝卜":1},
		{},
		{},
	]})
	var mix_sim=Probe.new(mix)
	mix_sim.zone=1
	var mix_before:Dictionary=mix.dump()
	check(t.gather_food(mix_sim),"混合持有可聚集材料")
	# 可见：厨师0胡萝卜1牛奶，公共1胡萝卜，冰箱0。缺1胡萝卜，从人物0拿1份。
	check(_box(mix,0,"胡萝卜")==1 and _box(mix,0,"牛奶")==2,"只从第一只转走一份胡萝卜，不动多余牛奶")
	check(_box(mix,1,"胡萝卜")==1 and _box(mix,2,"牛奶")==1 and _box(mix,3,"胡萝卜")==1,"其他随身包不动")
	check(_box(mix,PUBLIC_BOX,"胡萝卜")==2 and _box(mix,PUBLIC_BOX,"牛奶")==0,"公共包只增缺的胡萝卜，不动牛奶")
	check(_box(mix,CHEF,"牛奶")==1 and _box(mix,TABLE_BOX,"胡萝卜浓汤")==0,"厨师牛奶不动，桌上无新汤")
	check(t.key=="kitchen" and t.line==0 and t.error=="","聚集不改 key/line，不开锅")
	# 再次聚集幂等无变动。
	var after_mix:Dictionary=mix.dump()
	check(t.gather_food(mix_sim) and mix.dump()==after_mix,"再次聚集幂等")
	# 冰箱可提供缺口，不转冰箱；厨师已有一份时只补另一份。
	var fridge_case=_empty_bag(0)
	fridge_case.restore({"version":1,"money":0,"boxes":[
		{},{},{},{},
		{"胡萝卜":1,"牛奶":1},
		{},
		{"胡萝卜":2,"牛奶":1},
		{},
	]})
	var fridge_sim=Probe.new(fridge_case)
	fridge_sim.zone=1
	var fridge_before:Dictionary=fridge_case.dump()
	check(t.gather_food(fridge_sim),"冰箱和厨师足够时无需从伙伴拿")
	check(fridge_case.dump()==fridge_before,"冰箱和厨师足够不移动任何包")
	# 公共包缺量、厨师已有部分时，从伙伴取到公共包。
	var partial=_empty_bag(0)
	partial.restore({"version":1,"money":0,"boxes":[
		{"胡萝卜":2,"牛奶":3},
		{"胡萝卜":1},
		{},{},
		{"胡萝卜":1},
		{"牛奶":1},
		{},
		{},
	]})
	var partial_sim=Probe.new(partial)
	partial_sim.zone=1
	check(t.gather_food(partial_sim),"厨师缺的胡萝卜从伙伴补充")
	check(_box(partial,0,"胡萝卜")==1 and _box(partial,0,"牛奶")==3,"仅转一份胡萝卜，多余牛奶不动")
	check(_box(partial,1,"胡萝卜")==1 and _box(partial,CHEF,"胡萝卜")==1,"其他伙伴不动且厨师已有不动")
	check(_box(partial,PUBLIC_BOX,"胡萝卜")==1 and _box(partial,PUBLIC_BOX,"牛奶")==1,"公共包补到一胡萝卜并保留牛奶")
	# 无效 sim 报中文错。
	var broken:=Tale.new()
	check(not broken.gather_food(null) and _has_chinese(broken.error),"gather_food 无效 sim 报错")
	check(not broken.purchase(null,"胡萝卜") and _has_chinese(broken.error),"purchase 无效 sim 报错")
