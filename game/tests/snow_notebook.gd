extends SceneTree
## 从实际场景点击手帐和衣橱，验证按键、分工、集合及新版读档。
var app
var ui
var s
var checks:=0
var errors:=0
## 测试档名每轮唯一（进程号与时间戳）：同一隔离 APPDATA 第二轮不会命中上一轮遗留存档，
## 不触发 life.gd 的存档覆盖确认框（save_guard 拦「已存在且非本会话写入」的档）；历史文件保留不删。
var save_tag:="%d_%d"%[OS.get_process_id(),int(Time.get_unix_time_from_system()*1000000.)]
func check(ok:bool,item:String)->void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL ",item,"  ",s.message)
func tap(word:String)->bool:
	var buttons=ui.content.find_children("*","Button",true,false)
	if ui.page=="手帐":buttons.append_array(ui.index_page.find_children("*","Button",true,false))
	for node in buttons:
		if word in node.text:
			node.pressed.emit()
			return true
	check(false,"缺少按钮 "+word)
	return false
func key(which:int)->void:
	var e:=InputEventKey.new()
	e.keycode=which
	e.pressed=true
	app._unhandled_input(e)
	e.pressed=false
	app._input(e)
func finish():
	for j in 2600:
		s.update(.1,Vector2.ZERO,j%240<70)
		if s.people.all(func(a):return a.tasks.is_empty()):return
	check(false,"等候超时")
func _initialize():run.call_deferred()
func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save="user://winter_manual_test_%s.cfg"%save_tag
	ui=app.ui
	s=app.sim
	key(KEY_J)
	check(ui.page=="手帐","J 开手帐")
	tap("房间布置")
	check(ui.page=="房间布置","手帐直达布置")
	tap("台灯")
	tap("转向")
	check(app.display_home.item(s.arcade,0)==2 and s.arcade.turns[0]==1,"摆灯转向")
	tap("下一处")
	tap("松针")
	check(app.display_home.style(s.arcade,1)==1,"独立选色")
	tap("查看客厅纪念架")
	check(ui.page=="手帐" and ui.section_name=="布置","纪念架入口")
	tap("街坊来信")
	tap("帮阿栗")
	check(s.actor().tasks.size()==1 and s.days.reserve(s,"slot0:0")==0,"接第一封信")
	key(KEY_3)
	check(s.selected==2,"切换伙伴")
	tap("给小枫")
	check(s.actor().tasks.size()==2,"安排先买后送")
	key(KEY_5)
	tap("帮阿竹")
	check(ui.free_letters()==0,"三封全接")
	app.save_game()
	finish()
	check(s.bag.money==176 and s.days.ledger.total==3,"三人分工")
	var amount:int=s.bag.money
	app.load_game()
	check(app.display_home.item(s.arcade,0)==2 and s.arcade.turns[0]==1 and app.display_home.style(s.arcade,1)==1,"从生活存档恢复布置")
	check(s.bag.money==150 and s.days.ledger.total==0 and ui.free_letters()==0,"恢复三人行程")
	finish()
	check(s.bag.money==amount and s.days.ledger.total==3,"相同进度只结算一次")
	ui.open_mail("朋友")
	tap("邀请阿栗")
	check(s.days.guest=="栗色小熊","邀请街坊")
	tap("家居与新衣")
	tap("雪夜水晶球")
	check(s.bag.money==amount-32 and "globe" in s.days.placed,"实扣买入")
	tap("收起")
	check("globe" not in s.days.placed,"收起成功")
	tap("摆好")
	tap("摇一摇")
	finish()
	check(s.days.using=="globe" and s.actor().zone==1,"回家互动")
	ui.show_page("衣橱")
	var current:int=s.actor().look
	ui.try_on(7)
	app._update_view()
	check(app.art.clothes[4]==7 and s.actor().look==current and s.bag.money==amount-32,"试穿没有扣款")
	key(KEY_2)
	check(ui.preview==-1 and s.people[4].look==current,"换人取消")
	ui.try_on(9)
	tap("买下")
	check(s.actor().look==9 and s.bag.money==amount-72,"确认买衣服")
	tap("记住全家")
	ui.try_on(1)
	tap("穿回收藏")
	check(s.actor().look==9,"收藏还原")
	ui.open_mail("心愿")
	tap("煮胡萝卜浓汤")
	finish()
	check(s.days.warm(s)=="胡萝卜浓汤","端上桌")
	ui.rebuild()
	tap("回家吃饭")
	finish()
	app._process(.02)
	check(s.story>0 and s.days.visiting=="栗色小熊" and s.days.shared=="胡萝卜浓汤","邀请团聚")
	check(app.art.visitors.has("栗色小熊"),"客人已到")
	app.save_game()
	app.load_game()
	check(s.story>0 and s.days.visiting=="栗色小熊" and s.days.visits==1 and s.days.warm(s)=="","中途存档不重复分餐")
	check(s.bag.items(5).get("苹果")==1 and s.days.treats.get("栗色小熊")==1,"回礼只收一次")
	key(KEY_ESCAPE)
	ui.open_mail("朋友")
	tap("邀请阿竹")
	tap("买齐再做")
	check(s.actor().tasks.size()==5 and s.actor().tasks.back().item=="姜饼","朋友页下单")
	app.save_game()
	app.load_game()
	finish()
	ui.open_mail("朋友")
	tap("一起开饭")
	finish()
	app._process(.02)
	check(s.days.shared=="姜饼" and s.bag.items(5).get("茶叶")==1,"招待大熊猫")
	app.save_game()
	app.load_game()
	check(s.days.visits==2 and s.bag.items(5).get("茶叶")==1 and s.days.shared=="姜饼","读档不重复回礼")
	key(KEY_ESCAPE)
	ui.open_mail("朋友")
	tap("邀请小枫")
	tap("带回热可可")
	var cash:int=s.bag.money
	tap("空手团聚")
	check(app.routes.visible and s.actor().tasks.size()>0,"集合前等待确认，仍保留备餐")
	for b in app.routes.find_children("*","Button",true,false):
		if b.text=="更改行程" and b.is_visible_in_tree():b.pressed.emit()
	finish()
	app._process(.02)
	check(s.story>0 and s.days.visiting=="赤狐" and s.days.shared=="" and s.bag.money==cash and not s.days.treats.has("赤狐"),"提前集合取消备餐，不扣钱不发礼")
	key(KEY_ESCAPE)
	key(KEY_SPACE)
	var last:float=s.minutes
	app._process(.04)
	check(s.minutes==last,"时钟暂停")
	key(KEY_SPACE)
	s.pace=4.
	app._process(.05)
	check(is_equal_approx(s.minutes-last,.2),"四倍时钟")
	ui.open_mail("委托")
	ui.claim(s.days.ledger.offers()[0].token)
	s.cancel(false)
	check(ui.free_letters()==3,"取消任务")
	print("snow_notebook ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
