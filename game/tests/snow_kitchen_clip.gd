extends SceneTree
## 厨房冰箱贴后台回归：真实 life 场景与真实料理台「贴冰箱」磁贴。
## 覆盖 kitchen_book.fridge/pin_plan/unpin/fridge_base/fridge_status、
## 猜菜保密、跨夜库存与后院收成、换人换档重载、旧档与坏纸条防护、
## 今日推荐来回与跨夜换推荐。无图形帧依赖，headless + Dummy。
const Life=preload("res://snow_street/life.tscn")
const Garden=preload("res://snow_street/patch_garden.gd")
const Book=preload("res://snow_street/kitchen_book.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const R=preload("res://snow_street/kitchen_recipes.gd")
const PIN_OK:="冰箱贴    ·    "
var app
var sim
var ui
var km
var checks:=0
var failed:=0

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1

func find(exact:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b is Button and is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and b.text==exact:
			return b
	return null

func find_prefix(prefix:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b is Button and is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and b.text.begins_with(prefix):
			return b
	return null

func press(prefix:String)->bool:
	var b:Button=find_prefix(prefix)
	check(b!=null and not b.disabled,"可以点击 "+prefix+" @"+str(ui.page)+"/"+km.screen)
	if b==null or b.disabled:return false
	b.pressed.emit()
	return true

func press_exact(words:String)->bool:
	var b:Button=find(words)
	check(b!=null and not b.disabled,"可以点击 "+words+" @"+str(ui.page)+"/"+km.screen)
	if b==null or b.disabled:return false
	b.pressed.emit()
	return true

func double_press(words:String,label:String)->bool:
	var b:Button=find(words)
	var ready:=b!=null and b.is_visible_in_tree() and not b.disabled
	check(ready,label)
	if not ready:return false
	# 第一次点击重建菜单，第二次必须仍发给同一帧的旧按钮。
	b.pressed.emit()
	b.pressed.emit()
	return true

func has_label(part:String)->bool:
	for l in ui.content.find_children("*","Label",true,false):
		if l is Label and is_instance_valid(l) and part in l.text:return true
	return false

func step(n:int)->void:
	for i in n:app._process(.05)

func sunrise()->void:
	sim.minutes=1439.97
	step(5)

func kitchen_place()->void:
	for i in 5:sim.clear(i)
	var place:Array=sim.Plan.PLACES["厨房"]
	for i in 5:
		sim.people[i].zone=place[0]
		sim.people[i].p=Vector2(place[1],place[2])

func garden_place()->void:
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=3
		sim.people[i].stair=-1.
		sim.people[i].p=Garden.LANDING+Vector2(.22*i,0)

func reset_pantry(money:int,boxes:Array)->void:
	var data:Dictionary=sim.bag.dump()
	data.money=money
	var fresh:Array=[]
	for i in 8:
		fresh.append({} if i>=boxes.size() else boxes[i].duplicate(true))
	data.erase("harvest")
	data.boxes=fresh
	check(sim.bag.restore(data),"账本重置 money=%d"%money)

func kitchen_page()->void:
	if ui.page!="家庭厨房":ui.show_page("家庭厨房")
	else:ui.rebuild()
	ui.render()
	await process_frame
	await process_frame

func garden_page()->void:
	if ui.page!=Garden.PLACE:ui.show_page(Garden.PLACE)
	else:ui.rebuild()
	ui.render()
	await process_frame
	await process_frame

func recommend_name()->String:
	var b:Button=find_prefix("看看做法    ·    ")
	return "" if b==null else b.text.trim_prefix("看看做法    ·    ")

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	ui=app.ui
	km=ui.kitchen_menu
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=760.
	app.tale.complete()
	kitchen_place()
	reset_pantry(150,[])
	sim.days.kitchen.restore({})
	sim.days.garden.restore({})
	km.pending=false
	await kitchen_page()

	# S1 自配草稿贴冰箱：磁贴只抄配方，不花钱不记厨艺。
	await press_exact("自由搭配")
	check(km.screen=="料理台" and km.draft.method=="煮汤","自由搭配开汤锅")
	check(find("贴冰箱")==null,"空草稿不出磁贴")
	await press("配料与采买")
	await press("蘑菇  ×0 / 0")
	await press_exact("加一份")
	await press_exact("继续挑食材")
	await press("回料理台")
	check(km.screen=="料理台" and km.draft.items=={"蘑菇":1},"自配草稿含蘑菇")
	var pr0:int=sim.days.kitchen.practice(0)
	var pin_btn:Button=find("贴冰箱")
	check(pin_btn!=null,"料理台出现贴冰箱磁贴")
	pin_btn.pressed.emit()
	await process_frame
	var clip:Dictionary=sim.days.kitchen.fridge
	check(km.message==PIN_OK+"贴好了。下次可以接着做，食材还没动。","贴好提示原文")
	check(not clip.is_empty() and clip.who==0 and clip.base==-1 and clip.secret==false,"磁贴记主厨、空胚与明示")
	check(clip.date==Diary.day(sim),"磁贴记当天日期")
	check(clip.plan==km.draft,"磁贴抄完整配方")
	check(sim.days.kitchen.fridge_status(sim).missing=={"蘑菇":1},"磁贴状态按库存核算缺口")
	check(sim.bag.money==150 and sim.days.kitchen.practice(0)==pr0,"贴磁贴不花钱不记厨艺")
	await press_exact("返回厨房首页")
	check(km.screen=="首页","回厨房首页")
	check(has_label("贴的  ·  12 月 25 日"),"首页纸签写主厨与日期")
	check(has_label(R.resolve(clip.plan).dish),"首页明示菜名")
	check(has_label("蘑菇 ×1"),"首页列出缺口")
	check(find("今日推荐")!=null,"冰箱纸签带今日推荐磁贴")
	check(find_prefix("从冰箱贴接着做")!=null,"首页有接着做入口")
	check(sim.days.kitchen.kitchen_hint(sim)=="冰箱贴  ·  还缺 1 样","家庭厨房副标题提示缺口")
	ui.show_page("生活")
	ui.render()
	await process_frame
	await process_frame
	check(has_label("冰箱贴  ·  还缺 1 样"),"今天页副标题与磁贴同步")
	await kitchen_page()

	# S2 猜菜磁贴不泄密，换贴先确认，可取消。
	await press_exact("从冰箱贴接着做")
	check(km.screen=="料理台","从磁贴回料理台")
	await press_exact("隐藏提示")
	check(km.hints==false,"切到猜菜模式")
	await press_exact("返回厨房首页")
	await press_exact("自由搭配")
	await press("配料与采买")
	await press("番茄  ×0 / 0")
	await press_exact("加一份")
	await press_exact("继续挑食材")
	await press("回料理台")
	var swap_btn:Button=find("换一张")
	check(swap_btn!=null,"不同草稿时磁贴为换一张")
	swap_btn.pressed.emit()
	await process_frame
	check(km.drawer=="换冰箱贴" and has_label("换成这一份吗？"),"换贴先确认")
	check(find("先不动")!=null,"可以取消换贴")
	var old_clip:Dictionary=sim.days.kitchen.fridge.duplicate(true)
	await press_exact("先不动")
	check(sim.days.kitchen.fridge==old_clip and km.drawer=="","取消换贴不动磁贴")
	swap_btn=find("换一张")
	swap_btn.pressed.emit()
	await process_frame
	await press_exact("换成这份配方")
	clip=sim.days.kitchen.fridge
	check(km.message==PIN_OK+"贴好了。下次可以接着做，食材还没动。","换贴成功提示")
	check(clip.secret==true and clip.plan==km.draft and clip.base==-1,"猜菜草稿按猜菜贴上")
	await press_exact("返回厨房首页")
	check(has_label("开锅再揭晓"),"猜菜首页不写菜名")
	check(not has_label(R.resolve(clip.plan).dish),"首页不泄漏菜名")
	await press_exact("从冰箱贴接着做")
	check(km.hints==false and km.screen=="料理台","猜菜续做保持猜菜")
	check(km.draft==clip.plan,"续做还原配方")

	# S3 磁贴旧回调双点防护：同一帧内二次触发只算一次。
	reset_pantry(150,[{},{},{},{},{},{},{"番茄":1}])
	var pantry3:Dictionary=sim.bag.dump()
	var clip3:Dictionary=sim.days.kitchen.fridge.duplicate(true)
	if not double_press("取下来","同草稿同猜菜磁贴为取下来"):
		await finish()
		return
	check(is_same(sim.days.kitchen.fridge,clip) and sim.days.kitchen.fridge==clip3 and sim.bag.dump()==pantry3,"同帧双点不换贴、不扣钱料")
	await process_frame
	check(is_same(sim.days.kitchen.fridge,clip) and sim.days.kitchen.fridge==clip3,"取下双点不改磁贴")
	check(sim.bag.dump()==pantry3 and km.draft==clip3.plan,"确认前保留钱料和草稿")
	check(find("取下来")!=null,"双点后磁贴仍在")
	# 抽屉已打开，再点新建的「取下来」会把它收起。
	check(km.drawer=="换冰箱贴" and has_label("把冰箱上的纸条取下来吗？"),"旧按钮第二次点击不收起确认")
	if not double_press("取下冰箱贴","取下需确认"):
		await finish()
		return
	await process_frame
	check(sim.days.kitchen.fridge.is_empty() and km.draft==clip3.plan and km.message==PIN_OK+"取下来啦，配方还在料理台上。","取下只执行一次且保留配方")
	if not double_press("贴冰箱","取下后可重新贴冰箱"):
		await finish()
		return
	await process_frame
	check(sim.days.kitchen.fridge==clip3 and km.message==PIN_OK+"贴好了。下次可以接着做，食材还没动。","贴贴只执行一次")
	check(not sim.days.kitchen.unpin(sim,clip) and sim.days.kitchen.fridge==clip3,"过期取下请求不能移除同配方的新贴")
	check(sim.bag.dump()==pantry3,"取下和重新贴回不消费钱料")

	# S4 新草稿与磁贴冲突：首页先问再换，可回退。
	km._open_plan(R.recipe("蘑菇浓汤"))
	await press_exact("返回厨房首页")
	await press_exact("从冰箱贴接着做")
	check(km.drawer=="接着做" and has_label("要换成冰箱上的做法吗？"),"首页提示草稿冲突")
	check(find("换成冰箱上的配方")!=null and find("继续原来的草稿")!=null,"冲突给出两个选择")
	await press_exact("继续原来的草稿")
	check(km.screen=="料理台" and not sim.days.kitchen.fridge.is_empty(),"保留草稿磁贴未动")
	await press_exact("返回厨房首页")
	await press_exact("从冰箱贴接着做")
	await press_exact("换成冰箱上的配方")
	check(km.draft==clip.plan,"换成磁贴配方")
	check(km.hints==false,"换回猜菜配方保持猜菜")

	# S5 既有胚只需装饰；胚切开后按全量备料。
	reset_pantry(150,[{},{},{},{},{},{},{"牛奶":2,"面粉":2,"鸡蛋":2,"草莓":1,"奶油":1}])
	sim.days.kitchen.restore({})
	km.pending=false
	await kitchen_page()
	await press_exact("返回厨房首页")
	await press_exact("手作蛋糕")
	await press("亲手烤胚")
	await press_exact("倒入圆形模具")
	await press_exact("放进烤箱")
	await press_exact("戴手套出炉  ·  确认用料")
	var kbook:Book=sim.days.kitchen
	check(kbook.entries.size()==1 and R.cake_body(kbook.entries[0].plan),"蛋糕胚出炉")
	await press_exact("加夹心，摆装饰")
	check(km.screen=="装饰" and km.draft.filling=="草莓","装饰页选夹心")
	await press_exact("就这样，回料理台")
	var cake_pin:Button=find("贴冰箱")
	check(cake_pin!=null,"胚草稿可贴")
	cake_pin.pressed.emit()
	await process_frame
	clip=sim.days.kitchen.fridge
	check(clip.base==0 and kbook.fridge_base()==0,"磁贴带出炉胚")
	var st:Dictionary=kbook.fridge_status(sim)
	check(st.base==0 and st.missing.is_empty() and st.crop=="","胚贴状态齐料")
	await press_exact("返回厨房首页")
	check(has_label("蛋糕胚已出炉。"),"首页注明胚已出炉")
	await press_exact("从冰箱贴接着做")
	check(km.baked==0,"续做认领胚")
	check(km.draft==clip.plan,"装饰炉温随贴原样还原")
	check(R.needs(km.draft,true)=={"奶油":1,"草莓":1},"胚只需补夹心与抹面")
	check(kbook.cut(0),"切开蛋糕胚")
	check(kbook.fridge_base()==-1,"切开后磁贴不再认胚")
	check(sim.bag.transfer(6,1,"面粉"),"面粉挪进队友背包备料核算")
	st=kbook.fridge_status(sim)
	check(st.base==-1 and st.missing=={"面粉":1},"切开后按全量备料 实际缺 "+str(st.missing))
	await press_exact("返回厨房首页")
	check(has_label("那只胚已经用过，重新烤一只吧。"),"首页提示重烤胚")

	# S6 换人、换档、重载、坏纸条与旧档。
	sim.select(1)
	await kitchen_page()
	check(has_label("贴的  ·  12 月 25 日"),"换人后首页仍是原贴")
	await press_exact("从冰箱贴接着做")
	check(km.drawer=="接着做","胚切开后续做先确认")
	await press_exact("换成冰箱上的配方")
	check(km.screen=="料理台" and km.draft==clip.plan,"另一位主厨可从共用磁贴续做")
	sim.select(0)
	await kitchen_page()
	var saved:Book=sim.days.kitchen
	sim.days.kitchen=Book.new()
	var fresh_book:Book=sim.days.kitchen
	check(not saved.pin_plan(sim,km.draft,-1,false,fresh_book.fridge),"换档后旧手帐不能贴")
	check(saved.error=="冰箱上的配方变了，再看一眼吧。","换档贴贴提示原文")
	check(not saved.unpin(sim,fresh_book.fridge),"换档后旧手帐不能取下")
	check(fresh_book.fridge.is_empty(),"新档磁贴为空")
	sim.days.kitchen=saved
	check(sim.days.kitchen==saved and not saved.fridge.is_empty(),"换回后磁贴还在")
	clip=saved.fridge.duplicate(true)
	var data:Dictionary=saved.save()
	check(data.has("fridge"),"存档携带磁贴")
	check(saved.restore(data),"重载读回成功")
	check(saved.fridge==clip,"重载磁贴内容一致")
	check(saved.fridge.date==Diary.day(sim) and saved.fridge.secret==true,"重载保留日期与猜菜")
	var good:Dictionary=saved.save()
	var bad:Dictionary=good.duplicate(true)
	bad.fridge.plan="坏掉的纸条"
	var before_clip:Dictionary=saved.fridge.duplicate(true)
	var entries_n:int=saved.entries.size()
	check(not saved.restore(bad),"坏纸条拒读")
	check(saved.error=="冰箱上的配方不完整。","坏纸条提示原文")
	check(saved.fridge==before_clip and saved.entries.size()==entries_n,"拒读后原档不变")
	var legacy:Dictionary={"version":1,"entries":[],"packs":[],"favorites":{}}
	check(saved.restore(legacy),"旧档可读")
	check(saved.fridge.is_empty(),"旧档没有磁贴")
	var again:Dictionary=saved.save()
	check(not again.has("fridge") and again.size()==4,"无磁贴存档保持原样")
	check(saved.restore(again),"无磁贴存档读回成功")

	# S7 跨夜库存、后院收成与跨夜推荐。
	reset_pantry(150,[])
	sim.days.kitchen.restore({})
	sim.days.garden.restore({})
	km.pending=false
	kitchen_place()
	await kitchen_page()
	var cbook:Book=sim.days.kitchen
	km._open_plan(R.recipe("胡萝卜浓汤"))
	await press_exact("贴冰箱")
	check(cbook.fridge_status(sim).missing=={"胡萝卜":2,"牛奶":1},"浓汤磁贴缺口")
	check(cbook.kitchen_hint(sim)=="冰箱贴  ·  还缺 2 样","副标题按缺口数")
	sim.bag.buy(0,"牛奶")
	check(sim.bag.transfer(0,6,"牛奶"),"牛奶补入冰箱")
	check(cbook.fridge_status(sim).missing=={"胡萝卜":2},"补货后磁贴实时核算")
	garden_place()
	await garden_page()
	await press_exact("种胡萝卜")
	await press_exact("自己浇水")
	sunrise()
	await garden_page()
	await press_exact("自己浇水")
	sunrise()
	check(sim.days.garden.stage(sim,0)==Garden.READY,"两水两夜胡萝卜成熟")
	check(cbook.fridge_status(sim).crop=="胡萝卜","磁贴认出后院收成")
	check(cbook.kitchen_hint(sim)=="冰箱贴  ·  胡萝卜熟啦","成熟副标题")
	await kitchen_page()
	await press_exact("返回厨房首页")
	check(has_label("后院可以摘胡萝卜了。"),"首页提示可摘收成")
	ui.show_page("生活")
	ui.render()
	await process_frame
	await process_frame
	check(has_label("冰箱贴  ·  胡萝卜熟啦"),"今天页副标题随收成")
	await kitchen_page()
	await press_exact("从冰箱贴接着做")
	await press_exact("取下来")
	await press_exact("取下冰箱贴")
	check(cbook.fridge.is_empty() and km.message==PIN_OK+"取下来啦，配方还在料理台上。","收菜前取下磁贴")
	check(cbook.kitchen_hint(sim)=="做菜、烘焙、装便当","无贴默认副标题")
	reset_pantry(150,[{},{},{},{},{},{},{"苹果":1,"南瓜":1,"茶叶":1,"牛奶":3,"蘑菇":1,"黄油":1}])
	await press_exact("返回厨房首页")
	var money0:int=sim.bag.money
	var day1:String=recommend_name()
	check(day1!="","首页出今日推荐 "+day1)
	await kitchen_page()
	check(recommend_name()==day1,"同一天反复打开不抽签")
	var pr7:int=cbook.practice(0)
	sunrise()
	check(km.next_morning(),"跨夜后推荐待刷新")
	await kitchen_page()
	var day2:String=recommend_name()
	check(day2!="" and day2!=day1,"跨夜推荐换菜 "+day1+" → "+day2)
	check(km.next_morning()==false,"刷新后提示消失")
	check(sim.bag.money==money0 and cbook.practice(0)==pr7,"看推荐不花钱不记厨艺")

	await finish()

func finish()->void:
	print("snow_kitchen_clip checks=",checks," failures=",failed)
	app.queue_free()
	await process_frame
	await create_timer(.23).timeout
	quit(1 if failed else 0)
