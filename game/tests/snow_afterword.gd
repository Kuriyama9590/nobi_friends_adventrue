extends SceneTree
## 走到地方才开局。输入通过实际页面和按钮，三台机器的比赛过程另由 snow_arcade 负责。
var g
var sim
var a
var p
var e
var checks:=0
var failed:=0
var tag:=""
var show:=false
var store:="res://builds/verify/evening23/post/"
var flags:=OS.get_cmdline_user_args()

func balance_is(gain:int)->bool:
	var expected:int=sim.bag.INITIAL_MONEY+gain
	return sim.bag.money==expected and p.coins==expected

func _initialize()->void:
	show=DisplayServer.get_name()!="headless"
	if AudioServer.get_driver_name()!="Dummy" or (show and not ("--isolated" in flags and "evening23" in OS.get_user_data_dir())):
		quit(2)
		return
	tag="touch-" if "--touch-preview" in flags else ""
	if show:DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(store))
	run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		print("FAIL ",what,"  ",sim.message)
		failed+=1

func snap(id:String)->void:
	if not show:return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(store+tag+id+".png")==OK,"保存 "+id)

func push(text:String)->bool:
	for b in g.ui.content.find_children("*","Button",true,false):
		if b.visible and not b.disabled and text in b.text:
			b.pressed.emit()
			return true
	print("没有「",text,"」  ",g.ui.page,"/",g.ui.section_name)
	return false

func arrive()->bool:
	for i in 3300:
		g._process(.08)
		if a.walking<0:break
	return e.active or g.arcade.active

func book()->void:
	g.ui.open_mail("心愿")
	g.ui.render()
	check(g.ui.page=="手帐" and g.ui.section_name=="约好了","手帐打开在便条")

func listen()->void:
	for i in 200:
		if e.phase=="answer" or e.phase=="done":return
		g._process(.08)

func play_home()->void:
	check(e.active,"进厨房才显木勺")
	if not e.active:return
	g._process(.08)
	e.answer(0)
	check(e.count==0,"听的时候不偷按")
	for i in 13:g._process(.08)
	await snap("listen")
	listen()
	var old:Array=e.pattern.duplicate()
	e.answer((old[0]+1)%3)
	check(e.phase=="retry" and e.count==0,"点错原段重敲")
	listen()
	check(e.pattern==old,"重敲没有换题")
	e.again.pressed.emit()
	listen()
	check(e.pattern==old,"再听一遍")
	await snap("answer")
	for stage in 3:
		listen()
		check(e.turn==stage and e.pattern.size()==3+stage,"木勺下一段 "+str(stage))
		for hit in e.pattern:
			var key:=InputEventKey.new()
			key.keycode=KEY_1+hit
			key.pressed=true
			g._input(key)
			g._process(.08)
	check(e.phase=="done" and e.gain==4 and balance_is(4),"过三段得四枚")
	e.answer(0)
	for i in 45:g._process(.08)
	check(balance_is(4),"留在最后一页不补发")
	await snap("done")
	e.again.pressed.emit()
	listen()
	check(e.turn==0 and balance_is(4) and e.phase=="answer","可再玩")
	e.leave()
	check(balance_is(4) and g.ui.visible and not e.active,"中途放下勺子不发币")

func run()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://verify_after_%s.cfg"%Time.get_ticks_usec()
	sim=g.sim
	a=g.after
	e=a.echo
	p=a.purse
	g.tale.begin()
	g.ui.show_page("手帐")
	check(g.ui.section_name=="接着过圣诞" and g.tale.st.away,"开场可离开")
	check(push("回到刚才") and g.tale.guiding(),"手帐回到故事原处")
	check(p.kitchen_round()==0 and not p.accept(0),"剧情期间不发币")
	g.tale.reset()
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=727.
	for i in 5:
		sim.clear(i)
		sim.people[i].p=g.tale.Routes.foot(sim,"walk",i)
		sim.people[i].zone=0
	sim.teams=[[4],[0,2],[1],[3]]
	g.tale.complete()
	g._update_view()
	g.ui.render()
	await process_frame
	book()
	await snap("first")
	check(push("回家玩木勺"),"木勺是第一张")
	check(arrive(),"大排档到厨房，分队同玩")
	await play_home()
	if not e.active and g.ui.page!="":g.ui.show_page("")
	book()
	for i in 3:
		check(push("下一张") and a.page==i,"逐张翻页 "+str(i))
		if i==0:
			await snap("bear")
			check(p.accept(0),"试约")
			g.ui.rebuild()
			check(push("先放回去") and p.quest==-1,"不想玩先收起来")
			a.page=0
			g.ui.rebuild()
		check(push("约好啦"),"点一次就去 "+str(i))
		check(p.quest==i,"只接一个邀请")
		check(arrive() and g.arcade.station==a.SPOT[i],"实走机台 "+str(i))
		if not g.arcade.active:
			print("PARTY ",a.PARTY[i]," selected=",sim.selected," zone=",sim.actor().zone," p=",sim.actor().p," target=",a.destinations," tasks=",sim.actor().tasks)
			break
		if i==0:
			check(g.arcade.machine_id==1,"蜂蜜熊机台")
			g.arcade.leave()
			check(not p.ready and balance_is(4),"中途退出保留便条")
			book()
			check(push("去找蜂蜜熊") and arrive(),"可接着玩")
		else:check(g.arcade.mode==1 and g.arcade.cast[g.arcade.partner]==a.PARTY[i][1],"指名同伴")
		g.arcade.start()
		var started:=Time.get_ticks_msec()
		while g.arcade.phase=="loading" and Time.get_ticks_msec()-started<8000:
			await create_timer(.012).timeout
			g.arcade.update_game(.01)
		check(g.arcade.phase=="play","等到实际开局")
		g.arcade.finish([1,0,4][i],"试玩")
		g.arcade.finish(4,"重复回调")
		check(balance_is([6,14,26][i]) and p.ready,"机台实际奖励 "+str(i))
		g.arcade.leave()
		check(sim.save_at(g.user_save),"保存回信")
		g.load_game()
		p=a.purse
		check(p.ready and p.quest==i,"领取前读回")
		book()
		await snap("reply"+str(i))
		check(push("把便条") and p.quest==-1 and balance_is([14,22,34][i]),"只领一回")
		a.collect(i)
		check(not p.accept(i) and balance_is([14,22,34][i]),"不能反复领")
		if i==0:
			check(push("给小熊挑个位置") and g.display_home.room==2 and g.display_home.slot==4,"Bibi 床头")
			g.ui.show_page("")
			book()
	check(sim.teams==[[4],[0,2],[1],[3]],"保留原来的分队")
	check(p.cleared==7 and balance_is(34),"总额与三份回信")
	await snap("repeat")
	if p.cleared==7:
		check(push("口袋裁缝铺"),"从手帐去试装")
		for i in 3300:
			g._process(.08)
			if sim.actor().tasks.is_empty():break
		g.interact()
		for i in 300:
			if g.fitting.active or sim.actor().tasks.is_empty():break
			g._process(.08)
		check(sim.actor().zone==g.Shops.TAILOR and g.fitting.active,"从机台到服装店，走到镜前试衣")
		if g.fitting.active:
			g.fitting.show_friend(4)
			g.fitting.set_look()
			g.fitting.set_look()
			check(balance_is(22) and p.has(4) and sim.people[4].look==10,"用自己赚的币买衣服")
			g.fitting.leave()
			check(sim.actor().zone==g.Shops.TAILOR,"退出试衣留在店里")
			check(sim.save_at(g.user_save),"保存穿戴")
			g.load_game()
			p=a.purse
			check(balance_is(22) and p.has(4) and sim.people[4].look==10 and sim.actor().zone==g.Shops.TAILOR,"重进穿戴")
			g.shop_door()
			for i in 360:
				g._process(.08)
				if sim.actor().tasks.is_empty():break
			check(sim.actor().zone==0 and sim.actor().p.distance_to(g.fitting.SHOP)<.26,"从店内走回原门口")
	p.coins=p.MAX_COINS-4
	check(p.kitchen_round()==4 and p.kitchen_round()==0 and p.coins==p.MAX_COINS and sim.bag.money==p.MAX_COINS,"厨房奖励恰好到上限，不溢出")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.user_save))
	g.queue_free()
	await process_frame
	await process_frame
	print("AFTERWORD ",checks," checks ",failed," failures")
	quit(1 if failed else 0)
