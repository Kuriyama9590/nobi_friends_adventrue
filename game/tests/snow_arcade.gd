extends SceneTree
## 在隔离用户目录运行，不用玩家存档。注入按键、检验真实节点、音频时钟与模拟时间。
var app
var sim
var cabinet
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func expect(ok:bool,name:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",name)

func press(code:int)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	app._input(event)
	if not cabinet.active and code==KEY_F:app._unhandled_input(event)
	event.pressed=false
	app._input(event)

func seat(place:String,all_here:=true)->void:
	var spot:Array=sim.Plan.PLACES[place]
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=spot[0] if all_here or i==0 else 0
		a.p=sim.position_for(a.zone,Vector2(spot[1],spot[2]),i) if all_here or i==0 else Vector2(10+i,23)
	app._update_view()
	expect(app.near_name==place,place+" 交互名称")

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	cabinet=app.arcade
	var teams:Array=sim.teams.duplicate(true)
	seat("双鼓舞台")
	sim.visit("观景窗",true)
	sim.pace=4.
	var before:=str(sim.people)
	var now:float=sim.time
	var camera:Transform3D=app.camera.transform
	press(KEY_F)
	expect(cabinet.active and not app.ui.visible,"F 进入")
	press(KEY_TAB)
	expect(cabinet.cast[cabinet.partner]==2,"切换伙伴")
	press(KEY_3)
	press(KEY_E)
	var start:=Time.get_ticks_msec()
	press(KEY_SPACE)
	while cabinet.phase=="loading":
		await process_frame
		cabinet.prepare_music()
	print("track build ms ",Time.get_ticks_msec()-start)
	expect(cabinet.mode==2 and cabinet.song.track!=null and cabinet.track.playing,"本地双人开局")
	await create_timer(.15).timeout
	app._process(.02)
	expect(cabinet.t>0.,"播放时钟前进")
	press(KEY_SPACE)
	var pause_at:float=cabinet.t
	app._process(1.)
	expect(cabinet.paused and cabinet.track.stream_paused and cabinet.t==pause_at,"暂停")
	press(KEY_SPACE)
	cabinet.track.stop()
	for n in cabinet.song.notes:
		cabinet.t=n.t
		press(KEY_D if n.lane==0 else KEY_J)
		expect(n.state==1,"双人鼓心")
	cabinet.t=cabinet.song.duration
	app._process(.02)
	expect(cabinet.phase=="end" and sim.arcade.tickets==8 and sim.arcade.has("stub"),"通关")
	app._process(.6)
	expect(sim.arcade.tickets==8,"不重复领奖")
	press(KEY_SPACE)
	press(KEY_ESCAPE)
	expect(not cabinet.active and not cabinet.track.playing and app.ui.visible,"中退恢复")
	expect(sim.teams==teams and str(sim.people)==before and sim.time==now and sim.pace==4.,"还原原编队、时钟和队列")
	expect(camera.is_equal_approx(app.camera.transform),"镜头恢复")
	seat("抓娃娃")
	press(KEY_F)
	press(KEY_SPACE)
	cabinet.t=PI/2.2
	press(KEY_SPACE)
	cabinet.t=PI/2.84
	press(KEY_SPACE)
	app._process(1.)
	expect(sim.arcade.tickets==11,"抓娃娃命中")
	press(KEY_ESCAPE)
	seat("气垫球")
	press(KEY_F)
	press(KEY_SPACE)
	for k in 3:
		cabinet.puck=Vector2(364,124)
		cabinet.speed=Vector2(300,0)
		app._process(.02)
	expect(cabinet.phase=="end" and sim.arcade.tickets==14,"气垫球")
	press(KEY_ESCAPE)
	seat("兑换台")
	press(KEY_F)
	press(KEY_SPACE)
	press(KEY_SPACE)
	expect(sim.arcade.lamp and sim.arcade.tickets==8,"只扣一盏灯的钱")
	press(KEY_ESCAPE)
	seat("练习鼓",false)
	press(KEY_F)
	press(KEY_3)
	expect(cabinet.mode==0 and cabinet.easy,"只有一只时仍能练习")
	press(KEY_ESCAPE)
	var cfg:="user://test_07_play.cfg"
	expect(sim.save_at(cfg),"存档")
	sim.arcade.clear()
	expect(sim.read_at(cfg) and sim.arcade.get("tickets")==8 and sim.arcade.get("lamp")==true,"读档")
	seat("街角歇脚处")
	var wallet:int=sim.bag.money
	press(KEY_F)
	press(KEY_SPACE)
	expect(sim.bag.money==wallet-5 and sim.bag.items(0).has("热可可"),"暖饮机购买")
	press(KEY_ESCAPE)
	seat("静雪花园")
	press(KEY_F)
	expect(cabinet.active and cabinet.cast.size()==5,"花园合影")
	press(KEY_ESCAPE)
	seat("客厅")
	expect(cabinet.souvenir.visible,"小夜灯陈列")
	sim.people[0].p=Vector2(10.78,8.96)
	app._update_view()
	press(KEY_F)
	app._update_view()
	expect(not cabinet.halo.visible,"小夜灯熄灭")
	expect(sim.save_at(cfg),"保存熄灯状态")
	sim.arcade.clear()
	expect(sim.read_at(cfg) and sim.arcade.get("dark")==true,"读回熄灯状态")
	app._update_view()
	expect(cabinet.near_lamp() and not cabinet.halo.visible,"读档仍在灯旁且灯灭")
	press(KEY_F)
	app._update_view()
	expect(cabinet.halo.visible,"小夜灯亮起")
	check_old_counter()
	print("Arcade ",checks," checks, ",failures," failures")
	app.queue_free()
	await process_frame
	await create_timer(.21).timeout
	quit(1 if failures else 0)

func check_old_counter()->void:
	var sample=app.Sim.new(app.district.get_meta("paths"))
	var slot:="user://test_07_legacy_work.cfg"
	var offer:Dictionary=sample.days.ledger.offers()[2]
	var a:Dictionary=sample.people[0]
	a.p=Vector2(-24.5,-37)
	a.busy="帮大熊猫把信分进邮筒"
	sample.queue(0,0,a.p,a.busy,"街坊委托",offer.token,2.4)
	a.remaining=.36
	sample.queue(1,0,Vector2(46.29,-37),"同行 · 绘本馆")
	expect(sample.save_at(slot) and sample.read_at(slot),"读回正在分信的旧进度")
	a=sample.people[0]
	expect(a.remaining==0. and a.busy=="" and is_equal_approx(a.tasks[0].duration,.36),"保留剩余工时，先到兑换台")
	var partner:Dictionary=sample.people[1].tasks[0]
	expect(partner.label=="同行 · 静雪花园" and partner.goal.is_equal_approx(Vector2(46.29,-37)),"保留同行站位")
	for i in 1800:
		sample.update(.08,Vector2.ZERO,true)
		if a.tasks.is_empty():break
	expect(a.zone==4 and sample.days.ledger.total==1,"旧委托自动到新址结算一次")
