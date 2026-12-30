extends SceneTree
## 独立验证目录里的日常登记、三种开局库存、失效按钮和两处用餐。只调用真实页面按钮和模拟行走。
const Life=preload("res://snow_street/life.tscn")
const R=preload("res://snow_street/kitchen_recipes.gd")
const Book=preload("res://snow_street/kitchen_book.gd")
const SOUP:="胡萝卜浓汤"
var app
var ui
var s
var k
var checks:=0
var failed:=0

func _initialize()->void:
	var dir:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		if not OS.get_environment(key).replace("\\","/").simplify_path().to_lower().begins_with(dir):
			quit(2)
			return
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in OS.get_cmdline_user_args() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(dir):
		quit(2)
		return
	_run.call_deferred()

func check(ok:bool,words:String)->bool:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",words)
	return ok

func find(prefix:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b.visible and not b.is_queued_for_deletion() and b.text.begins_with(prefix):return b
	return null

func has_label(words:String)->bool:
	for l in ui.content.find_children("*","Label",true,false):
		if l.visible and words in l.text:return true
	return false

func press(prefix:String,twice:=false)->bool:
	var b:=find(prefix)
	if not check(b!=null and not b.disabled,k.screen+" 点 "+prefix):return false
	b.pressed.emit()
	if twice:b.pressed.emit()
	return true

func walk()->bool:
	for i in 4000:
		s.update(.07,Vector2.ZERO,true)
		if s.people.all(func(a):return a.tasks.is_empty() and not a.moving):return true
	return false

func place(name:String)->void:
	var target:Array=s.Plan.PLACES[name]
	for i in 5:
		s.clear(i)
		s.people[i].zone=target[0]
		s.people[i].p=s.position_for(target[0],Vector2(target[1],target[2]),i)

func close()->void:
	if ui.page!="":ui.show_page("")

func load_slot(slot:int)->bool:
	close()
	if not check(s.read_at("user://stock%d.cfg"%slot),"读取隔离档 %d"%slot):return false
	s.select(0)
	return true

func layout(tag:String)->void:
	await process_frame
	await process_frame
	check(ui.content.get_combined_minimum_size().x<=ui.content.size.x and ui.content.size.x<=ui.panel.size.x,tag+" 宽度 "+str(ui.content.size))
	print("LAYOUT ",tag," phone=",ui.phone," viewport=",root.get_visible_rect().size," panel=",ui.panel.size)

func tap(prefix:String)->void:
	var button:=find(prefix)
	if not check(button!=null and not button.disabled,"根视口点按 "+prefix):return
	ui.content.get_parent().ensure_control_visible(button)
	await process_frame
	var point:Vector2=button.get_global_transform_with_canvas()*(button.size*.5)
	if not check(root.get_visible_rect().has_point(point),"按钮在屏内 "+prefix):return
	for down in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=0
		touch.position=point
		touch.pressed=down
		root.push_input(touch,true)
		await process_frame

func scenario(slot:int)->void:
	if not load_slot(slot):return
	s.visit("冰箱")
	check(walk() and ui.accessible(6) and not s.days.kitchen.at_counter(s),"实际走到冰箱，未到料理台")
	k.open_fridge(ui)
	check(ui.page=="家庭厨房" and k.screen=="冰箱" and has_label(SOUP) and has_label("胡萝卜 2/2"),"显示当前菜和胡萝卜现数")
	await layout("冰箱"+str(slot))
	var money:int=s.bag.money
	var initial:Dictionary=s.bag.dump()
	if slot==0:
		check(has_label("牛奶 1/1") and find("牛奶 ×")==null,"材料齐全无购买")
		if ui.phone:await tap("只看能做的")
		else:press("只看能做的")
		check(find(SOUP)!=null and find("煎蛋")==null,"只列可做菜")
		press("返回冰箱")
	elif slot==1:
		check(has_label("牛奶 0/1") and has_label("还缺  牛奶 ×1") and find("牛奶 ×")==null,"同伴持奶优先交接，不提示买奶")
		if ui.phone:await tap("请 Bobo 转交")
		elif not press("请 Bobo 转交"):return
		check(initial==s.bag.dump(),"确认前不扣")
		var old:=find("确认转交")
		if ui.phone:await tap("取消交接")
		else:press("取消交接")
		if is_instance_valid(old):old.pressed.emit()
		check(initial==s.bag.dump(),"取消后旧确认失效")
		press("请 Bobo 转交")
		press("确认转交",true)
		check(s.bag.quantity(5,"牛奶")==1 and s.bag.quantity(1,"牛奶")==0 and s.bag.money==money,"双击只移一份到公共包")
	else:
		check(has_label("牛奶 0/1") and find("请 ")==null,"真缺奶")
		s.bag.money=3
		ui.rebuild()
		check(has_label("还差 1 枚") and find("只看能做的")!=null and find("牛奶 ×")==null,"钱不够保留替代菜入口")
		press("只看能做的")
		check(find("胡萝卜花")!=null and find(SOUP)==null,"只剩胡萝卜时可改做食谱里的胡萝卜花")
		press("返回冰箱")
		s.bag.money=money
		ui.rebuild()
		var day_shop:=find("牛奶 ×1   ·   先去麦穗巷")
		check(day_shop!=null and "到店选购 4 枚/份" in day_shop.text and day_shop.get_theme_stylebox("normal").border_width_left>0,"只带路，标出单价和可点边框")
		s.minutes=23.*60.
		if check(day_shop!=null,"麦穗巷营业时可前往"):day_shop.pressed.emit()
		check(ui.page=="家庭厨房" and s.bag.money==money and s.actor().tasks.is_empty(),"临时关店，旧入口不再出发或扣钱")
		check(find("牛奶 ×1   ·   先去雪灯便利店")!=null,"夜间选择仍营业的店")
		await layout("夜间便利店")
		s.minutes=9.*60.
		ui.rebuild()
		if not press("牛奶 ×1   ·   先去麦穗巷"):return
		check(initial==s.bag.dump(),"启程不等于付钱买奶")
		if not check(walk() and ui.local_counter()=="麦穗巷","实际走到麦穗巷"):return
		ui.purchase("牛奶","麦穗巷")
		check(walk() and s.bag.quantity(0,"牛奶")==1 and s.bag.money==money-4,"店内采买一次")
		s.visit("冰箱")
		check(walk() and ui.accessible(6),"采买后实走回冰箱")
		k.open_fridge(ui)
		check(has_label(SOUP) and has_label("牛奶 1/1"),"采买后原菜齐料")
		money-=4
	close()
	k.open_fridge(ui)
	if not press("煮浓汤"):return
	check(s.days.kitchen.entries.is_empty() and ui.page=="","离灶只导航，不隔空扣料")
	if not check(walk() and s.days.kitchen.at_counter(s),"实走回料理台"):return
	app._update_view()
	app.interact()
	check(ui.page=="家庭厨房" and k.screen=="冰箱","原厨房实物互动接回原配方")
	if not press("煮浓汤",true):return
	check(s.days.kitchen.entries.size()==1 and s.bag.kitchen_stock(0,"牛奶")==0 and s.bag.kitchen_stock(0,"胡萝卜")==0,"双击只出一锅，只扣一份配方")
	if slot==2:
		press("展开  上桌")
		press("上餐桌",true)
		check(s.days.kitchen.left(0)==0 and s.bag.quantity(7,SOUP)==1,"台上一份移到餐桌")
		close()
		s.visit("餐桌")
		check(walk() and ui.accessible(7) and not s.days.kitchen.at_counter(s),"实际走到餐桌，离开料理台")
		k.open_table(ui)
		await layout("餐桌")
		var stale:=find("一起吃")
		var pos:Vector2=s.actor().p
		s.actor().p=Vector2(14.55,2.05)
		if stale!=null:stale.pressed.emit()
		check(s.bag.quantity(7,SOUP)==1 and s.bag.money==money,"离桌旧按钮不扣餐")
		s.actor().p=pos
		k.open_table(ui)
	elif slot==1:
		close()
		s.visit("餐桌")
		check(walk() and ui.accessible(7),"成品未上桌时来到餐桌")
		k.open_table(ui)
		check(find("一起吃")==null and find("去料理台取餐")!=null,"未上桌不能远程取用")
		press("去料理台取餐")
		check(walk() and s.days.kitchen.at_counter(s),"原编号回料理台分锅")
		ui.show_page("家庭厨房")
	if not press("一起吃",true):return
	check(s.dirty_dishes==5 and s.bag.money==money+2 and s.days.kitchen.left(0)==0 and s.bag.quantity(7,SOUP)==0,"五人分餐，双点只奖 2 枚")
	check(has_label("Nobi、Bobo、Bibi、Banban、Yesbi") and has_label("+2 枚"),"回执列出五人和奖励 "+k.message)
	check(s.days.savings.plates==[SOUP],"首次奖励留痕")
	k.open_table(ui)
	check(has_label("刚才这顿") and has_label("+2 枚") and s.bag.money==money+2,"回餐桌可看本次回执，不再领奖")
	if slot!=0:return
	for item in ["胡萝卜","胡萝卜","牛奶"]:check(s.bag.buy(0,item),"复做备料 "+item)
	var before:int=s.bag.money
	k.open_fridge(ui)
	press("煮浓汤")
	press("一起吃",true)
	check(s.days.kitchen.entries.size()==2 and s.dirty_dishes==10 and s.bag.money==before and not has_label("+2 枚"),"第二锅无重复奖励")

func invalidations()->void:
	for change in ["转走","增量","换人","换菜","补齐","离开","睡着","换档","换页"]:
		if not load_slot(1):return
		k.open_fridge(ui)
		if not press("请 Bobo 转交"):return
		var button:=find("确认转交")
		if not check(button!=null,"交接确认 "+change):return
		match change:
			"转走":s.bag.transfer(1,3,"牛奶")
			"增量":s.bag.buy(1,"牛奶")
			"换人":s.select(2)
			"换菜":k.draft=R.recipe("南瓜汤")
			"补齐":s.bag.buy(0,"牛奶")
			"离开":s.people[1].zone=0
			"睡着":s.people[1].busy="睡觉"
			"换档":s.days.kitchen=Book.new()
			"换页":k.open_table(ui)
		var before:Dictionary=s.bag.dump()
		button.pressed.emit()
		check(s.bag.dump()==before,"确认前"+change+"不转料、不扣钱")

func extras()->void:
	if not load_slot(0):return
	k.open_fridge(ui)
	press("做法与配料")
	press("一起动手")
	press("切好配菜")
	var draft:Dictionary=k.draft.duplicate(true)
	var stage:int=k.stage
	place("冰箱")
	s.bag.transfer(6,1,"牛奶")
	k.open_fridge(ui)
	press("请 Bobo 转交")
	press("确认转交")
	close()
	k.open_fridge(ui)
	press("继续合做")
	check(k.screen=="合做" and stage==1 and k.stage==stage and k.draft==draft and k.pending,"交接后原手作和草稿仍在")
	k.open_fridge(ui)
	check(s.bag.buy(0,"鸡蛋"),"备另一道菜")
	press("只看能做的")
	press("煎蛋")
	check(k.drawer=="换菜" and k.draft==draft and k.stage==stage,"预览替代菜不覆盖手作")
	press("先不换")
	press("返回冰箱")
	press("继续合做")
	check(k.screen=="合做" and k.stage==stage and k.draft==draft,"取消换菜仍续做原步骤")
	place("厨房")
	k._open_plan(R.recipe("蘑菇浓汤"))
	press("配料与采买")
	press("看订货单")
	var bill:=find("确认订货")
	check(s.bag.kitchen_order(1,"蘑菇") and s.bag.transfer(6,1,"蘑菇"),"同伴中途拿到蘑菇")
	var before:Dictionary=s.bag.dump()
	if bill!=null:bill.pressed.emit()
	check(s.bag.dump()==before and find("请 Bobo 转交")!=null and find("缺 黄油")!=null,"订单失效，只能另订缺的黄油")
	press("请 Bobo 转交")
	press("确认转交")
	press("缺 黄油",true)
	check(s.bag.money==before.money-4 and s.bag.quantity(5,"蘑菇")==1 and s.bag.quantity(6,"黄油")==1,"原配料页补齐且不多付")
	close()
	k.open_fridge(ui)
	check(has_label("蘑菇浓汤") and find("直接做好")!=null,"重开仍为蘑菇浓汤")
	k._open_plan(R.recipe(SOUP))
	s.bag.transfer(6,1,"胡萝卜")
	s.bag.transfer(6,1,"胡萝卜")
	k.open_fridge(ui)
	press("请 Bobo 转交")
	press("确认转交",true)
	check(s.bag.quantity(1,"胡萝卜")==0 and s.bag.quantity(5,"胡萝卜")==2,"多份只交一次")
	s.bag.eat(5,"胡萝卜")
	s.days.garden.beds[0]={"crop":"胡萝卜","planted":s.days.garden.today(s)-4,"owner":0,"water":[]}
	k.open_fridge(ui)
	check(find("去菜园看看")!=null and has_label("还缺  胡萝卜 ×1"),"有成熟菜园时显示采收与实际缺量")
	press("去菜园看看")
	check(ui.page=="" and k.draft==R.recipe(SOUP) and ui.garden_menu.selected==0,"前往成熟地块保留原菜")
	if not load_slot(0):return
	place("冰箱")
	k.open_fridge(ui)
	var travel:=find("煮浓汤")
	place("厨房")
	if travel!=null:travel.pressed.emit()
	check(s.days.kitchen.entries.is_empty() and s.bag.quantity(6,"牛奶")==1,"已走到料理台，旧导航不能变成确认用料")
	place("冰箱")
	s.queue(1,1,Vector2(14.55,2.05),"已有行程")
	var previous:Array=s.people[1].tasks.duplicate(true)
	k.open_fridge(ui)
	press("煮浓汤")
	check(ui.page=="家庭厨房" and s.people[1].tasks==previous and s.days.kitchen.entries.is_empty(),"去料理台不覆盖同伴行程")
	place("厨房")
	k.open_fridge(ui)
	press("煮浓汤")
	close()
	k.open_fridge(ui)
	press("一起吃",true)
	check(s.dirty_dishes==5 and s.days.kitchen.left(0)==0,"重开冰箱优先分现成的一锅")

func _run()->void:
	if "--touch-preview" in OS.get_cmdline_user_args():
		root.size=Vector2i(2400,1080)
		await process_frame
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.eve.audio=false
	s=app.sim
	ui=app.ui
	k=ui.kitchen_menu
	app.tale.begin_daily()
	app.welcome.setup(app,true)
	app.stats.endpoint=""
	if not app.welcome.active:app.welcome.open(true)
	app.welcome.panel.opt.button_pressed=false
	app.welcome.panel.edit.text="厨房测试"
	app.welcome.panel.enter.pressed.emit()
	check(not app.welcome.active and not app.stats.allowed and s.days.tale.key==s.days.tale.DAILY,"独立离线登记进入日常")
	check(s.save_at("user://stock0.cfg"),"备齐档")
	check(s.bag.transfer(6,1,"牛奶") and s.save_at("user://stock1.cfg"),"同伴持奶档")
	check(s.bag.eat(1,"牛奶") and s.save_at("user://stock2.cfg"),"真缺奶档")
	for slot in 3:await scenario(slot)
	invalidations()
	extras()
	print("snow_fridge_stock checks=",checks," failures=",failed)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
