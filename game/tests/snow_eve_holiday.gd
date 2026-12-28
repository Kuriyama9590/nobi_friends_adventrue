extends SceneTree
## 仅限无头、静音。停掉生活帧，用本地日期字典驱动真实生活场景中的节日逻辑。
const Holiday=preload("res://snow_street/eve_holiday.gd")
const DIR:="res://builds/verify/evening23/holiday-proof/"
var game
var sim
var checks:=0
var failed:=0

func _initialize():
	run.call_deferred()

func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func reset():
	game.eve.holiday=Holiday.new()
	game.art.moments.halt()
	sim.message=""
	sim.flash_until=0.

## 以本地 12 月 25 日零点为原点，负数表示 24 日夜间。
func tick(second:int,delta:=1.,year:=2026):
	var day:=24 if second<0 else 25
	var t:=posmod(second,86400)
	game.eve.holiday.tick(game,delta,{"year":year,"month":12,"day":day,"hour":t/3600,"minute":t/60%60,"second":t%60})

func snapshot(file:String)->String:
	expect(sim.save_at(DIR+file),"隔离存档 "+file)
	var cfg:=ConfigFile.new()
	expect(cfg.load(DIR+file)==OK,"读回隔离存档 "+file)
	var log:Array=cfg.get_value("life","story_log",[])
	# 进入又退出的片段保留已显示的首句，其他进度仍须逐项相同。
	if file=="before.cfg":
		expect(log.is_empty(),"初次进入前无回顾")
	else:
		var midnight_line:=["先松一下","Nobi","今天还来得及抱一下吗？"]
		var book_line:=["耳朵借我一下","Bibi","小熊躲到了……"]
		expect(log==[midnight_line,book_line,midnight_line],"四次点进即退只保存看到的首句，相邻同句不重复")
		if cfg.has_section_key("life","story_log"):cfg.erase_section_key("life","story_log")
	return cfg.encode_to_text()

func tap_pair(i:int):
	reset()
	tick(-16)
	expect(not game.eve.holiday.inviting and sim.message=="","23:59:44")
	tick(-15)
	expect(game.eve.holiday.can_join(game) and "Nobi" in sim.message,"23:59:45 可加入")
	expect(game.eve.nearby()=="midnight" and not game.eve.active,"邀请优先且不自动推镜")
	sim.message=""
	tick(-14)
	expect(sim.message=="","不重复弹邀请")
	var cam:Camera3D=game.camera
	cam.position=Vector3(5.,2.24,6.45)
	cam.look_at(Vector3(5.,1.06,4.55))
	game.art.paint(cam.position,1)
	var pos:=cam.unproject_position(game.art.models[i].parts.head.global_position)
	expect(game.contact.pick(game,pos).get("id",-1)==i,"命中角色 "+str(i))
	game.point_begin(pos,i==1,false)
	game.point_end(pos)
	expect(game.eve.active and game.eve.story.scene=="midnight","点击进入 "+str(i))
	expect(sim.selected==2,"不换人 "+str(i))
	game.eve.leave()
	tick(-4)
	expect(not game.eve.holiday.inviting and game.art.moments.current.is_empty(),"主动看后不再发邀或靠近")

func unavailable(obj,key:String,value,label:String):
	reset()
	var old=obj.get(key)
	obj.set(key,value)
	tick(-3)
	expect(not game.eve.holiday.inviting and sim.message=="" and game.art.moments.current.is_empty(),label+" 不邀请")
	tick(0)
	expect(sim.message=="" and game.eve.holiday.pulse<0.,label+" 不抢祝福")
	obj.set(key,old)
	tick(8)
	expect("圣诞快乐" in sim.message and game.eve.holiday.pulse<0.,label+" 空闲补祝福不补钟")

func restricted():
	for item in [[game.workshop,"active",true,"工作台"],[game.arcade,"active",true,"游戏机"],
		[game.ui,"page","手帐","菜单"],[game.ui,"expanded",true,"展开菜单"],[game,"snapping",true,"拍照"],
		[sim,"story",3.,"剧情"],[sim,"meeting",true,"团聚"],[sim,"pace",0.,"暂停"]]:
		unavailable(item[0],item[1],item[2],item[3])
	reset()
	tick(-15)
	var home:Vector2=sim.actor().p
	game.contact.multiple=true
	expect(not game.eve.holiday.can_join(game),"多人触点不接手")
	game.contact.multiple=false
	sim.actor().p=Vector2(10.,9.)
	expect(not game.eve.holiday.can_join(game),"已提示后走远立即失效")
	tick(-4)
	expect(not game.eve.holiday.inviting and game.art.moments.current.is_empty(),"走远不靠近")
	sim.actor().p=home
	for item in [[sim,"teams",[[0,2,3,4],[1]]],[sim.people[0],"busy","扫地"],[sim.people[1],"moving",true],
		[sim.people[1],"zone",2],[sim.people[2],"busy","工作"],[game,"navigating",true]]:
		reset()
		var old=item[0].get(item[1])
		item[0].set(item[1],item[2])
		tick(-3)
		expect(not game.eve.holiday.inviting and sim.message=="" and game.art.moments.current.is_empty(),"分队或忙碌 "+item[1])
		item[0].set(item[1],old)
	reset()
	game.art.moments.pending={"kind":"portrait"}
	tick(-3)
	expect(not game.eve.holiday.inviting and not game.art.moments.pending.is_empty(),"不打断排队的合影回应")
	reset()
	expect(game.eve.start("book"),"已有读书片段")
	tick(-4)
	tick(0)
	expect(game.eve.story.scene=="book" and not game.eve.holiday.inviting and sim.message=="","已有演出不抢")
	game.eve.leave()
	tick(119,119.)
	expect("圣诞快乐" in sim.message and game.eve.holiday.pulse<0.,"读书结束后在零点第 119 秒补祝福不补钟")
	sim.message=""
	sim.flash_until=0.
	tick(119)
	expect(sim.message=="","补祝福后不再重复")

func ignored():
	reset()
	var moments=game.art.moments
	tick(-15)
	sim.flash_until=0.
	tick(-6)
	expect(moments.current.is_empty(),"未到靠近时刻")
	tick(-5)
	var event:Dictionary=moments.current
	expect(event.get("kind")=="lean" and event.get("ids")==[0,1],"没人回应时两只靠一下")
	moments.step(game,1.2)
	expect(not moments.frame(game,0).is_empty() and not moments.frame(game,1).is_empty(),"靠近动作有效")
	moments.step(game,6.)
	tick(-1)
	expect(moments.current.is_empty() and not game.eve.active,"不重播、不抢镜")

func midnight():
	reset()
	tick(-15)
	sim.flash_until=0.
	tick(0)
	expect("圣诞快乐" in sim.message and game.eve.holiday.pulse==0.,"跨零点祝福和灯")
	expect(game.eve.sound.get_child_count()==0,"关闭音效不建声部")
	sim.message=""
	sim.flash_until=0.
	tick(1,.24)
	game.art.paint(game.camera.position,1)
	var count:=0
	for lamp in game.art.lights:
		if lamp.is_visible_in_tree() and lamp.scale.x>.10:count+=1
	print("零点亮灯 ",count,"/",game.art.lights.size())
	expect(count>0,"可见树灯已放大")
	tick(4,3.)
	game.art.paint(game.camera.position,1)
	expect(game.eve.holiday.pulse<0. and game.art.lights.all(func(b):return is_equal_approx(b.scale.x,.095)),"灯恢复")
	tick(-12)
	tick(0)
	expect(sim.message=="" and game.eve.holiday.pulse<0. and not game.eve.holiday.inviting,"同年回拨不重复")
	tick(-15,1.,2027)
	expect(game.eve.holiday.can_join(game),"次年可再邀请")
	reset()
	tick(43200)
	expect(sim.message=="" and game.eve.holiday.pulse<0.,"25 日白天启动不补播")
	reset()
	game.ui.expanded=true
	tick(0)
	game.ui.expanded=false
	tick(120,120.)
	expect(sim.message=="" and game.eve.holiday.pulse<0.,"错过两分钟不追发")

func safeguards():
	reset()
	game.save_prompt=game.SavePrompt.new()
	game.add_child(game.save_prompt)
	unavailable(game.save_prompt,"visible",true,"确认存档")
	game.save_prompt.queue_free()
	game.save_prompt=null
	reset()
	var old_elapsed:float=sim.days.night.elapsed
	sim.days.night.elapsed=0.
	unavailable(sim.days.night,"active",0,"街坊任务演出")
	sim.days.night.elapsed=old_elapsed
	reset()
	sim.say("刚拍好的合照")
	tick(0)
	expect(sim.message=="刚拍好的合照" and game.eve.holiday.pulse<0.,"零点不覆盖合影回执")
	sim.flash_until=0.
	tick(4)
	expect("圣诞快乐" in sim.message and game.eve.holiday.pulse==0.,"回执结束再祝福")
	reset()
	game.ui.notice("刚拍好的合照")
	tick(-15)
	expect(sim.message=="刚拍好的合照" and game.ui.notice_text==sim.message,"邀请不覆盖拍照回执")
	sim.flash_until=0.
	tick(-10)
	expect(game.eve.holiday.can_join(game) and "Nobi" in sim.message,"回执结束后仍能接同晚邀请")
	game.ui.notice("进度已保存到本机")
	tick(-5)
	expect(sim.message=="进度已保存到本机","同晚不再覆盖保存回执")
	unavailable(sim.actor(),"busy","扫地","扫地")
	var until:float=sim.days.until
	sim.days.until=sim.time+10.
	unavailable(sim.days,"using","tea","正在使用茶壶")
	sim.days.until=until
	reset()
	tick(-4)
	game.art.moments.step(game,.3)
	game.sim.people[1].moving=true
	game.art.moments.step(game,.1)
	expect(game.art.moments.current.is_empty() and not game.eve.holiday.can_join(game),"开始走路即中断")
	game.sim.people[1].moving=false
	reset()
	tick(-17)
	expect(game.eve.start("midnight"),"提前主动进入")
	game.eve.leave()
	tick(-15)
	expect(not game.eve.holiday.inviting,"提前看过也不重复")

func dark_tree():
	reset()
	sim.tree_on=false
	var lights:Array=game.art.lights
	game.art.paint(game.camera.position,1)
	expect(lights.all(func(b):return not b.visible),"关灯时初始不亮")
	tick(0)
	tick(0,.24)
	game.art.paint(game.camera.position,1)
	expect(lights.any(func(b):return b.is_visible_in_tree() and b.scale.x>.10),"关灯时钟声波峰可见")
	var first:=lights.filter(func(b):return b.visible)
	expect(first.size()<lights.size() and first.all(func(b):return b.scale.x>0.),"仅部分树灯随波峰出现")
	tick(1,.74)
	game.art.paint(game.camera.position,1)
	expect(first.all(func(b):return not b.visible) and lights.any(func(b):return b.visible),"波峰离开后下层先熄灭")
	print("关灯期间可见灯数 ",first.size()," → ",lights.filter(func(b):return b.visible).size())
	expect(not sim.tree_on,"钟声中保留树灯开关")
	tick(4,3.02)
	game.art.paint(game.camera.position,1)
	expect(not sim.tree_on and lights.all(func(b):return not b.visible and is_equal_approx(b.scale.x,.095)),"钟声后恢复关灯")
	sim.tree_on=true

func run():
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	game.user_save=DIR+"untouched.cfg"
	sim=game.sim
	sim.selected=2
	for i in 5:
		sim.people[i].zone=1
		sim.people[i].p=[Vector2(4.37,4.52),Vector2(5.56,4.52),Vector2(4.97,3.48),Vector2(7.,4.),Vector2(7.,5.)][i]
	game._update_view()
	var before:=snapshot("before.cfg")
	tap_pair(0)
	tap_pair(1)
	restricted()
	safeguards()
	ignored()
	midnight()
	dark_tree()
	expect(snapshot("after.cfg")==before,"生活时钟、位置、背包、队伍、手帐等存档内容未变")
	expect(not FileAccess.file_exists(game.user_save),"不触发生活存档")
	print("holiday checks=",checks," failed=",failed)
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
