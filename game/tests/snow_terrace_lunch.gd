extends SceneTree
## 隔离的 life.tscn 实测。只跳至 walk:11，此后通过故事按钮、G/F 和点餐页操作。
const DT:=.08
const Catalog=preload("res://snow_street/shop_catalog.gd")
var g
var sim
var d
var art
var pot:Node3D
var paid:int
var checks:=0
var ticks:=0

func _initialize()->void:
	var folder:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	if not user.begins_with(folder) or AudioServer.get_driver_name()!="Dummy" or DisplayServer.get_name()!="headless" or "--free-life" not in OS.get_cmdline_user_args():
		printerr("ENV_FAIL 需要隔离 APPDATA、headless、Dummy 音频和 --free-life")
		quit(2)
		return
	go.call_deferred()

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://snow_terrace_lunch_main.cfg"
	g.eve.audio=false
	g.tick(0.)
	await process_frame
	d=g.tale
	sim=g.sim
	art=g.art
	pot=g.district.get_node_or_null("StreetSupper/Hotpot")
	var passed:bool=run_story()
	if passed:passed=free_order()
	g.queue_free()
	await process_frame
	print("TERRACE_LUNCH ", "PASS" if passed else "FAIL", " checks=",checks," ticks=",ticks)
	quit(0 if passed else 1)

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		printerr("FAIL ",label," ",d.st.key,":",d.st.line," action=",d.action," wait=",d.wait_for," money=",sim.bag.money," zone=",art.table_zone," diners=",art.diners," page=",g.ui.page)
	else:print("OK ",label)
	return ok

func tick()->bool:
	g._process(DT)
	ticks+=1
	return true

func seated()->bool:
	return art.table_zone==0 and art.diners.size()==5 and art.diners.values().all(func(t):return t>=0.)

func dishes(ending:=false)->bool:
	var plates:Node3D=d.stage.lunch.plates
	if not is_instance_valid(plates) or not plates.is_visible_in_tree() or pot.visible or art.meal.visible:return false
	for path in ["fried_rice","noodles","hotpot","noodle_cup","noodle_cup/Content"]:
		var part:=plates.get_node_or_null(path) as Node3D
		if not part or part.is_visible_in_tree()!=(not ending or path!="noodle_cup/Content"):return false
	return true

func click()->bool:
	var button:Button=d.paper.primary
	if not button.is_visible_in_tree() or button.disabled or button.text.is_empty():return false
	button.pressed.emit()
	return true

# 固定上限，任何一步异常或条件不符即返回。等待入座不允许手动清空行程或跳过等待。
func advance(line:int,action:String)->bool:
	for i in 400:
		if not tick() or sim.bag.money!=paid or d.st.key!="lunch" or d.wait_for=="blocked":return false
		if d.wait_for!="" or d.cutting or d.moving or d.pause_for>0. or d.age<.64:continue
		if not seated():return false
		if d.st.line==line and d.action==action:return true
		if d.st.line>line or not d.talking or not click():return false
	return false

func reload_at(line:int)->bool:
	if not sim.save_at(g.user_save):return false
	# 让读档必须真正恢复余额与餐席，不能靠沿用内存状态通过。
	sim.bag.money-=1
	art.leave_table()
	if not tick():return false
	g.load_game()
	return tick() and sim.bag.money==paid and d.st.line==line

func run_story()->bool:
	d.begin()
	g.ui.render()
	if not check(is_instance_valid(pot) and d.st.key=="paper" and d.st.active(),"新档及原桌面"):return false
	d.st.key="walk"
	d.st.line=11
	d.st.auto_read=false
	sim.done.erase("tale_cue")
	sim.select(2)
	sim.clear(2)
	d.go_to(true)
	for i in 10:
		if not tick():return false
	if not check(d.visible() and d.guiding() and d.action=="order" and d.paper.primary.text=="五只入座  40 枚萝卜币","walk:11 五只入座  ¥40"):return false
	paid=sim.bag.money-40
	if not check(click() and d.st.key=="lunch" and d.st.line==0 and sim.bag.money==paid and sim.done.get("tale_cue","")=="walk:11","点击入座扣款 40 元"):return false
	if not check(d.wait_for=="lunch" and art.table_zone==0 and art.diners.size()==5 and not seated() and not is_instance_valid(d.stage.lunch.plates),"五只排队，未提前摆菜"):return false
	if not check(advance(0,"") and art.meal.since>=0. and dishes(),"五人落座，三道菜及小碗替换原桌面"):return false
	var stamp:=[sim.time,d.age,d.timer,d.st.line,art.meal.since,art.diners.duplicate()]
	g.pause_game()
	for i in 8:
		if not tick():return false
	if not check(sim.pace==0. and stamp==[sim.time,d.age,d.timer,d.st.line,art.meal.since,art.diners] and dishes(),"暂停保持时钟、对白和桌面"):return false
	g.pause_game()
	if not check(tick() and sim.pace>0. and sim.time>stamp[0] and d.age>stamp[1] and seated(),"恢复后继续用餐"):return false
	if not check(advance(4,"note") and dishes(),"lunch:4 抽出买菜单"):return false
	if not check(reload_at(4) and advance(4,"note") and dishes(),"途中读档回到 note，五只同席且未再次扣款"):return false
	if not check(click() and sim.done.get("tale_cue","")=="lunch:4" and advance(14,"draw"),"抽出纸条后到 lunch:14 添碗"):return false
	if not check(click() and sim.done.get("tale_cue","")=="lunch:14" and advance(17,"end"),"添碗后到 lunch:17 吃好啦"):return false
	if not check(click() and tick() and d.st.key=="end" and not d.guiding() and seated() and dishes(true) and sim.bag.money==paid and sim.done.get("tale_terrace",false),"收尾后仍同桌，三道菜保留，小碗空了"):return false
	if not check(reload_at(d.st.line) and d.st.key=="end","结局存读档，余额不变"):return false
	for i in 100:
		if not tick():return false
		if seated():break
	return check(seated() and dishes(true) and sim.bag.money==paid and sim.done.get("tale_terrace",false),"结局读档后仍同桌并保留三道菜")

func tap(key:Key)->bool:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=key
		event.physical_keycode=key
		event.pressed=down
		g._unhandled_input(event)
	return tick()

func free_order()->bool:
	if not check(tap(KEY_G) and art.table_zone==-1 and art.diners.is_empty() and pot.visible and art.meal.visible and not d.stage.lunch.plates.visible and not sim.done.get("tale_terrace",false),"G 离席还原原桌面"):return false
	if not check(reload_at(d.st.line) and art.table_zone==-1 and art.diners.is_empty() and pot.visible and not d.stage.lunch.plates.visible,"离席后再读档不会被拉回座位"):return false
	if not tap(KEY_G):return false
	for i in 100:
		if not tick():return false
		if art.ready_to_share(sim.selected):break
	if not check(art.table_zone==0 and art.ready_to_share(sim.selected) and pot.visible and not d.stage.lunch.plates.visible,"G 自由入座，普通桌面可分享"):return false
	if not check(tap(KEY_F) and g.ui.page=="采买" and g.ui.shop=="灯下大排档","F 打开席间点单"):return false
	var item:="大排档炒饭"
	var plus:Button
	for b in g.ui.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.get_meta("product","")==item and b.text in ["＋","+"]:
			plus=b
			break
	if not check(plus!=null and not plus.disabled,"炒饭可选"):return false
	plus.pressed.emit()
	var checkout:Button=g.ui.orders.checkout
	if not check(checkout!=null and checkout.is_visible_in_tree() and not checkout.disabled,"点餐可结算"):return false
	checkout.pressed.emit()
	var price:int=Catalog.price("灯下大排档",item)
	if not check(tick() and price>0 and sim.bag.money==paid-price and art.table_zone==0 and art.diners.get(sim.selected,-1.)>=0.,"自由点餐按价扣款，保留座位"):return false
	if g.ui.page=="" and not tap(KEY_F):return false
	var share:Button
	for b in g.ui.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.text.begins_with("一起享用") and b.text.contains(item):
			share=b
			break
	if not check(share!=null and not share.disabled,"点好的炒饭可一起享用"):return false
	share.pressed.emit()
	if not check(tick() and art.meal.since>=0. and art.meal.cups.size()==5 and pot.visible and not d.stage.lunch.plates.visible,"恢复普通餐盘，剧情餐具不再出现"):return false
	for i in 5:
		if art.meal.cups[i].is_visible_in_tree()!=art.diners.has(i):return check(false,"餐盘与入座者不符")
	for i in 90:
		if not tick():return false
	return check(art.meal.cups.is_empty() and art.ready_to_share(sim.selected) and sim.bag.money==paid-price,"分享完收起餐盘，未二次扣款")
