extends SceneTree
## 厨房冰箱贴隔夜回信后台回归：真实 life 场景与真实料理台回信入口。
## 覆盖 kitchen_book.fridge_reply 与 kitchen_practice.fridge_reply：当天无信、跨年次日、
## 猜菜/已烤胚/黑暗料理不泄题、真搭档优先于常伴、换人读同一封、看信只读守恒、
## 有草稿先确认、按建议做与同名异方冒领、雪人牌夹心蛋糕建议、真尝/分享/便当/留饭
## 才记日记与重复防护、存读与坏档。无图形帧依赖，headless + Dummy。
const Life=preload("res://snow_street/life.tscn")
const Book=preload("res://snow_street/kitchen_book.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const R=preload("res://snow_street/kitchen_recipes.gd")
var app
var sim
var ui
var km
var kbook:Book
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

func find_contains(part:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b is Button and is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and part in b.text:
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

func has_label(part:String)->bool:
	for c in ui.content.find_children("*","Label",true,false):
		if c is Label and is_instance_valid(c) and part in c.text:return true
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

func living_place()->void:
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=1
		sim.people[i].p=Vector2(3.0+0.3*i,4.0)

func reset_pantry(money:int,boxes:Array)->void:
	var data:Dictionary=sim.bag.dump()
	data.money=money
	var fresh:Array=[]
	for i in 8:
		fresh.append({} if i>=boxes.size() else boxes[i].duplicate(true))
	data.erase("harvest")
	data.boxes=fresh
	check(sim.bag.restore(data),"账本重置 money=%d"%money)

func buy(who:int,item:String,times:int)->void:
	for i in times:check(sim.bag.buy(who,item),"购买 "+item)

func kitchen_page()->void:
	if ui.page!="家庭厨房":ui.show_page("家庭厨房")
	else:ui.rebuild()
	ui.render()
	await process_frame
	await process_frame

func reply_now()->Dictionary:
	return kbook.fridge_reply(sim)

func diary_details()->Array:
	var out:Array=[]
	var pages:Dictionary=sim.days.diary.save().pages
	for key in pages:
		for line in pages[key].lines:
			out.append(line.detail)
	return out

func reply_diary_count()->int:
	var n:=0
	for d in diary_details():
		if "尝到了冰箱贴上说的" in d:n+=1
	return n

func find_exact_reply()->Button:
	return find("Bobo 的回信")

func state_snap()->Dictionary:
	return {"bag":sim.bag.dump(),"money":sim.bag.money,"diary":sim.days.diary.save(),
		"book":kbook.save(),"fridge":kbook.fridge.duplicate(true),
		"pr0":kbook.practice(0),"pr1":kbook.practice(1)}

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	ui=app.ui
	km=ui.kitchen_menu
	kbook=sim.days.kitchen
	sim.days.tale.key="end"
	app.tale.complete()
	kitchen_place()
	await _suite_data()
	await _suite_letter()
	await _suite_confirm()
	await _suite_cook()
	await _suite_diary()
	await _suite_save()
	print("snow_kitchen_reply checks=",checks," failures=",failed)
	app.queue_free()
	await process_frame
	await create_timer(.23).timeout
	quit(1 if failed else 0)

func _suite_data() -> void:
	sim.year=2026
	sim.month=12
	sim.date=26
	sim.minutes=760.
	reset_pantry(400,[])
	kbook.restore({})
	sim.days.garden.restore({})
	km.pending=false
	var soup:Dictionary=R.recipe("胡萝卜浓汤")
	check(R.resolve(soup).dish=="胡萝卜浓汤","浓汤配方有效")
	check(kbook.pin_plan(sim,soup,-1,false,kbook.fridge),"贴当日浓汤 "+kbook.error)
	var clip_a:Dictionary=kbook.fridge.duplicate(true)
	check(not clip_a.is_empty() and clip_a.who==0 and clip_a.date==20261226,"磁贴记主厨与当日")
	check(reply_now().is_empty(),"当天无信")
	sunrise()
	var r0:Dictionary=reply_now()
	check(not r0.is_empty(),"次日有信 贴="+str(not kbook.fridge.is_empty())+" 日="+str(Diary.day(sim)))
	check(r0.who==1 and r0.made==-1 and r0.tasted==false,"默认回信人是常伴 Bobo")
	check(r0.change=="加玉米 ×1" and r0.words=="咬到玉米粒的时候，会不会更甜？","Bobo 的玉米主意原文")
	check(r0.answer=="尝到玉米啦！我就等着这一口。","回信答句原文")
	var want:Dictionary=soup.duplicate(true)
	want.items["玉米"]=1
	check(r0.plan==want and r0.plan!=soup,"回信配方在原方上加玉米 ×1")
	check(R.resolve(r0.plan).dish=="胡萝卜浓汤","加玉米后仍是同名浓汤")
	check(kbook.pin_plan(sim,soup,-1,true,kbook.fridge),"换猜菜贴")
	var clip_s:Dictionary=kbook.fridge.duplicate(true)
	sunrise()
	check(reply_now().is_empty(),"猜菜贴次日也不泄题")
	var dark:Dictionary=R.plan("煮汤",{"鲜鱼":1,"草莓":1})
	check(R.resolve(dark).dish==R.DARK,"黑暗配方核对")
	check(kbook.pin_plan(sim,dark,-1,false,kbook.fridge),"贴黑暗配方")
	var clip_d:Dictionary=kbook.fridge.duplicate(true)
	sunrise()
	check(reply_now().is_empty(),"黑暗料理不泄题")
	buy(0,"牛奶",1)
	buy(0,"面粉",1)
	buy(0,"鸡蛋",1)
	var base_plan:Dictionary=R.plan("烘烤",R.BASE)
	var base_id:int=kbook.cook(sim,base_plan)
	check(base_id>=0 and R.cake_body(kbook.entries[base_id].plan),"烤出干净蛋糕胚")
	check(kbook.pin_plan(sim,base_plan,base_id,false,kbook.fridge),"贴带胚配方")
	var clip_b:Dictionary=kbook.fridge.duplicate(true)
	check(clip_b.base==base_id,"胚贴记下胚号")
	sunrise()
	check(reply_now().is_empty(),"已烤的胚不回信")
	check(kbook.unpin(sim,kbook.fridge),"取下胚贴")
	var berry:Dictionary=R.recipe("草莓牛奶")
	buy(0,"草莓",2)
	buy(0,"牛奶",2)
	check(kbook.cook(sim,berry)>=0,"独做草莓牛奶")
	check(kbook.pin_plan(sim,berry,-1,false,kbook.fridge),"贴草莓牛奶")
	var clip_e:Dictionary=kbook.fridge.duplicate(true)
	check(reply_now().is_empty(),"草莓牛奶当天无信")
	sunrise()
	var rb:Dictionary=reply_now()
	check(not rb.is_empty(),"草莓牛奶次日有信")
	check(rb.who==1 and rb.change=="多放草莓 ×1","常伴主意在原方上加量")
	check(kbook.cook(sim,berry,2)>=0,"贴后与 Bibi 合做同方")
	check(reply_now()==rb,"贴后合做不改回信内容")
	buy(0,"胡萝卜",2)
	buy(0,"牛奶",1)
	check(kbook.cook(sim,soup,3)>=0,"与 Banban 合做浓汤")
	check(kbook.pin_plan(sim,soup,-1,false,kbook.fridge),"再贴浓汤")
	var clip_f:Dictionary=kbook.fridge.duplicate(true)
	check(reply_now().is_empty(),"新贴当天无信")
	sunrise()
	var rf:Dictionary=reply_now()
	check(Diary.calendar(Diary.day(sim))=="2027 年 1 月 1 日","跨年次日是 2027 年 1 月 1 日")
	check(rf.who==3,"真搭档 Banban 优先于常伴")
	check(rf.change=="加番茄 ×1" and int(rf.plan.items.get("番茄",0))==1,"Banban 的番茄主意")
	check(rf.words=="加点红色，拍起来一定好看！","Banban 回信原文")
	check(rf.answer=="尝到番茄啦！我就等着这一口。","番茄答句原文")
	var rf2:Dictionary=reply_now()
	sim.select(2)
	check(reply_now()==rf2,"换人读同一封")
	sim.select(0)
	check(reply_now()==rf2,"换回主厨内容不变")
	check(kbook.unpin(sim,kbook.fridge),"清帖进入界面段")

func _suite_letter() -> void:
	reset_pantry(400,[{},{},{},{},{},{"胡萝卜":5,"牛奶":4,"玉米":1,"番茄":1},{}])
	kbook.restore({})
	km.pending=false
	sim.year=2026
	sim.month=12
	sim.date=26
	sim.minutes=760.
	kitchen_place()
	var soup:Dictionary=R.recipe("胡萝卜浓汤")
	await kitchen_page()
	km._open_plan(soup)
	await press_exact("贴冰箱")
	var clip:Dictionary=kbook.fridge.duplicate(true)
	check(not clip.is_empty() and clip.date==20261226,"界面贴好当日浓汤")
	await press_exact("返回厨房首页")
	check(find_contains("的回信")==null and find_prefix("从冰箱贴接着做")!=null,"无信时不出现回信入口")
	var snap0:Dictionary=state_snap()
	sunrise()
	await kitchen_page()
	check(find_exact_reply()!=null,"次日出现 Bobo 的回信入口")
	await press_exact("Bobo 的回信")
	check(km.drawer=="冰箱回信","回信页打开")
	check(has_label("Bobo 的回信") and has_label("胡萝卜浓汤"),"回信标题与菜名")
	check(has_label("咬到玉米粒的时候，会不会更甜？") and has_label("加玉米 ×1"),"主意与改动原文")
	check(find("试试 Bobo 的做法")!=null and find("看做好的这一份")==null,"未做时只有试做按钮")
	check(find("返回厨房首页")!=null and has_label("原配方还贴在冰箱上。"),"回信页明示原纸条")
	check(not has_label("还缺"),"回信页按库存不写缺口")
	await press_exact("返回厨房首页")
	check(km.drawer=="","翻回纸签页")
	await press_exact("Bobo 的回信")
	await press_exact("返回厨房首页")
	await press_exact("Bobo 的回信")
	await press_exact("返回厨房首页")
	var snap1:Dictionary=state_snap()
	check(snap1==snap0,"看信与翻页不改账本日记手档")
	check(kbook.fridge==clip,"原纸条不变")
	sim.select(2)
	await press_exact("Bobo 的回信")
	check(km.drawer=="" and not has_label("咬到玉米粒的时候，会不会更甜？"),"换人后旧入口不代人开信")
	await kitchen_page()
	await press_exact("Bobo 的回信")
	check(km.drawer=="冰箱回信" and has_label("加玉米 ×1"),"Bibi 读到同一封")
	await press_exact("返回厨房首页")
	sim.select(0)
	await kitchen_page()
	await press_exact("Bobo 的回信")
	check(km.drawer=="冰箱回信","主厨再开同一封")
	await press_exact("返回厨房首页")
	check(km.drawer=="","主厨收起回信页")

func _suite_confirm() -> void:
	km._open_plan(R.recipe("厚松饼"))
	check(km.pending and km.draft==R.recipe("厚松饼"),"料理台已有草稿")
	await kitchen_page()
	await press_exact("返回厨房首页")
	await press_exact("Bobo 的回信")
	await press_exact("试试 Bobo 的做法")
	check(km.drawer=="确认回信" and has_label("换掉料理台的草稿吗？冰箱上的原配方会留着。"),"有草稿先确认")
	check(find("换成回信里的做法")!=null and find("继续原来的草稿")!=null,"确认页给出两个选择")
	await press_exact("继续原来的草稿")
	check(km.screen=="料理台" and km.draft==R.recipe("厚松饼"),"保留原草稿")
	await kitchen_page()
	await press_exact("返回厨房首页")
	await press_exact("Bobo 的回信")
	await press_exact("试试 Bobo 的做法")
	km._prepare(R.recipe("蘑菇浓汤"),-1)
	await press_exact("换成回信里的做法")
	check(km.draft==R.recipe("蘑菇浓汤"),"改草稿后旧确认不生效")
	check(km.screen=="首页" and km.drawer=="确认回信","旧确认页保持原状")
	await kitchen_page()
	await press_exact("换成回信里的做法")
	check(km.screen=="料理台" and km.draft==reply_now().plan and km.hints,"确认后换成回信配方")

func _suite_cook() -> void:
	sunrise()
	kitchen_place()
	var clip:Dictionary=kbook.fridge
	var reply:Dictionary=reply_now()
	check(not reply.is_empty() and reply.made==-1,"新一天仍无冒领")
	kitchen_place()
	check(kbook.cook(sim,R.recipe("胡萝卜浓汤"))>=0,"同名异方先开一锅 "+kbook.error)
	check(reply_now().made==-1,"同名菜不算照信开锅")
	await kitchen_page()
	await press_exact("返回厨房首页")
	await press_exact("Bobo 的回信")
	await press_exact("试试 Bobo 的做法")
	check(km.screen=="料理台" and km.draft==reply.plan,"信中配方上料理台")
	var need:Dictionary=R.needs(reply.plan)
	var have0:Dictionary={}
	for key in need:have0[key]=sim.bag.kitchen_stock(0,key)
	await press("直接做好")
	var made:int=kbook.entries.size()-1
	if made>=0:
		check(kbook.entries[made].plan==reply.plan,"照信成品入账")
		check(kbook.entries[made].prepared==Diary.day(sim),"成品记开锅日")
	var ok_spend:=true
	for key in need:
		if sim.bag.kitchen_stock(0,key)!=int(have0[key])-int(need[key]):ok_spend=false
	check(ok_spend,"开锅恰好扣除回信配方用料")
	check(reply_now().made==made,"成品被回信认领")
	await press_exact("返回厨房首页")
	await press_exact("Bobo 的回信")
	check(find("看做好的这一份")!=null and has_label("已经做好了，留一份给 Bobo 尝尝吧。"),"回信改指成品")
	km._try_reply(clip,reply,0,reply.plan.duplicate(true),-1,"冰箱回信")
	check(km.drawer=="冰箱回信" and km.screen=="首页","过时试做回调不生效")
	await press_exact("看做好的这一份")
	check(km.screen=="出锅","看做好的成品")
	km._open_plan(R.recipe("胡萝卜浓汤"))
	km.pending=false
	var cake:Dictionary=R.plan("烘烤",R.BASE)
	cake.filling="草莓"
	cake.art={"turn":0,"marks":[{"kind":"雪人牌","x":-100,"y":200,"text":"","snow":[3,2,1]}]}
	check(R.valid(cake) and R.needs(cake).has("奶油"),"带牌夹心蛋糕配方有效")
	check(kbook.pin_plan(sim,cake,-1,false,kbook.fridge),"贴雪人牌蛋糕")
	var cake_clip:Dictionary=kbook.fridge.duplicate(true)
	check(reply_now().is_empty(),"蛋糕贴当天无信")
	await kitchen_page()
	check(find_contains("的回信")==null,"蛋糕贴当天无回信入口")
	sunrise()
	var rc:Dictionary=reply_now()
	check(rc.who==1 and rc.change=="苹果夹心","蛋糕回信换夹心主意")
	check(rc.plan.filling=="苹果" and rc.plan.art.marks.size()==1 and rc.plan.art.marks[0].snow==[3,2,1],"建议保留雪人牌换苹果夹心")
	check(rc.words=="把苹果藏在里面，切开再告诉大家。" and rc.answer=="切到这一块啦，里面藏着苹果！","夹心回信原文")
	buy(0,"牛奶",1)
	buy(0,"面粉",1)
	buy(0,"鸡蛋",1)
	buy(0,"苹果",1)
	check(kbook.order(sim,"奶油"),"订购奶油")
	var cake_id:int=kbook.cook(sim,rc.plan)
	check(cake_id>=0 and kbook.entries[cake_id].plan==rc.plan,"照信做出带牌蛋糕")
	check(reply_now().made==cake_id,"蛋糕成品被认领")
	check(kbook.fridge==cake_clip and kbook.fridge.plan==cake,"原纸条仍是草莓夹心")

func _suite_diary() -> void:
	var cake_id:int=kbook.entries.size()-1
	check(kbook.cut(cake_id),"切开照信蛋糕")
	kitchen_place()
	var d0:int=reply_diary_count()
	var taste_words:String=kbook.taste(sim,cake_id,1)
	check(taste_words.contains("Bobo") and taste_words.contains("切到这一块啦，里面藏着苹果！"),"Bobo 尝出信中夹心")
	check(reply_diary_count()==d0+1,"真尝才记回信日记")
	check(kbook.entries[cake_id].tasted==[1],"试吃记录一份")
	check(reply_now().tasted,"回信转为已尝")
	var words2:String=kbook.taste(sim,cake_id,1)
	check(words2=="" and kbook.error=="已经尝过这份了。","重复尝被拒绝")
	check(reply_diary_count()==d0+1,"重读不重复记")
	check(kbook.share(sim,cake_id,[3]),"分给 Banban")
	check(reply_diary_count()==d0+1,"分享不再重复回信日记")
	check(kbook.entries[cake_id].tasted.has(3),"分享试吃入账")
	check(kbook.pack(sim,cake_id,1,"竹编盒",0),"装便当给 Bobo")
	check(kbook.entries[cake_id].tasted.size()==2,"装盒本身不算尝")
	sim.select(1)
	var pack_idx:int=kbook.packs.size()-1
	check(kbook.eat_pack(sim,pack_idx),"Bobo 出门吃掉便当")
	check(reply_diary_count()==d0+1,"已尝回信不重复记")
	sim.select(0)
	kitchen_place()
	buy(0,"牛奶",1)
	buy(0,"面粉",1)
	buy(0,"鸡蛋",1)
	buy(0,"苹果",1)
	check(kbook.order(sim,"奶油"),"再订奶油")
	var rc2:Dictionary=reply_now().plan
	var cake2:int=kbook.cook(sim,rc2)
	check(cake2>=0,"再照信做一份")
	check(kbook.cut(cake2),"切开第二份照信蛋糕")
	check(kbook.pack(sim,cake2,0,"留饭",0),"留一份给自己")
	living_place()
	var box_idx:int=kbook.packs.size()-1
	check(kbook.eat_pack(sim,box_idx),"本人吃到留饭")
	check(kbook.entries[cake2].tasted.has(0),"本人试吃入账")
	check(reply_diary_count()==d0+1,"本人留饭不算回信试吃")
	sunrise()
	await kitchen_page()
	await press_exact("返回厨房首页")
	var r2:Dictionary=reply_now()
	check(r2.tasted and r2.made>=0,"跨日后回信仍指向真尝那份")
	await press_exact("Bobo 的回信")
	check(has_label("切到这一块啦，里面藏着苹果！"),"已尝后回信显示答句")
	check(find("照回信再做一份")!=null,"已尝后按钮改照做")
	var d_before:Dictionary=sim.days.diary.save()
	await press_exact("返回厨房首页")
	await press_exact("Bobo 的回信")
	await press_exact("返回厨房首页")
	check(sim.days.diary.save()==d_before,"跨日重读不新增日记")

func _suite_save() -> void:
	var data:Dictionary=kbook.save()
	var ok_keys:=true
	for k in data.keys():
		if not (k in ["version","entries","packs","favorites","fridge","homecoming"]):ok_keys=false
	check(ok_keys and data.has("fridge"),"存档无新增字段")
	var reply0:Dictionary=reply_now()
	check(kbook.restore(data),"存档读回")
	check(reply_now()==reply0,"读回后回信一致")
	var bad:Dictionary=data.duplicate(true)
	bad.fridge.plan.items={"石头":1}
	var fridge0:Dictionary=kbook.fridge.duplicate(true)
	var entries_n:int=kbook.entries.size()
	check(not kbook.restore(bad),"坏纸条拒读")
	check(kbook.error=="冰箱上的配方不完整。","坏纸条提示原文")
	check(kbook.fridge==fridge0 and kbook.entries.size()==entries_n,"拒读后原档不变")
	var legacy:Dictionary={"version":1,"entries":[],"packs":[],"favorites":{}}
	check(kbook.restore(legacy),"旧档可读")
	check(kbook.fridge.is_empty() and reply_now().is_empty(),"旧档无信")
