extends SceneTree
## 从正式新档起点步行赴约、分工、聚餐。真实渲染只在隔离桌面运行。
const FILE="user://snow_visits_check.cfg"
const DIR="res://builds/verify/north-window/"
var app
var s
var ui
var checks:=0
var failures:=0

func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",why,"  ",s.message)

func capture(name:String)->void:
	app._update_view()
	ui.render()
	if DisplayServer.get_name()=="headless":return
	for i in 6:await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image.save_png(DIR+"visit-"+name+".png")==OK,"截图 "+name)

func travel(invite:bool)->bool:
	for j in 4800:
		s.update(.08,Vector2.ZERO,j%220<88)
		if invite and s.days.night.playing():return true
		if not invite and s.people.all(func(a):return a.tasks.is_empty()):return true
	return false

func load_test()->void:
	check(s.save_at(FILE) and s.read_at(FILE),"读写")
func _initialize()->void:run.call_deferred()

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save=FILE
	s=app.sim
	ui=app.ui
	ui.motion_off=true
	await capture("start")
	ui.open_mail("心愿")
	await capture("wish")
	check(s.days.night.suggest(s)==false,"开场先读小纸条")
	s.time=8.
	check(s.days.night.suggest(s),"空闲主动邀约")
	ui.section("相约")
	await capture("invite")
	s.visit("厨房",false,"","",0.,true)
	check(not s.days.night.join(s) and not s.days.night.prepare(s) and s.actor().tasks.size()==1,"不抢原任务")
	s.cancel()
	check(s.days.night.join(s),"可赴约")
	s.visit("客厅",true,"扫地","",2.,true)
	s.clear(1)
	check(s.days.night.active<0 and s.actor().tasks.size()==1 and s.actor().tasks[0].kind=="扫地","中断保留后续任务")
	s.cancel()
	var team=s.teams.duplicate(true)
	for j in 11:
		var k:=j%10
		ui.pick_trip(k)
		ui.meet_pair()
		check(s.days.night.active==k,"接约 "+str(k))
		if not travel(true):
			check(false,"到场 "+str(k))
			print(s.people)
			break
		var n=s.days.night
		check(s.nearby(n.card()[0],n.card()[1]),"双人同场")
		s.pace=0.
		var old:float=n.elapsed
		s.update(.08,Vector2.ZERO,true)
		check(n.elapsed==old,"暂停")
		s.pace=1.
		s.update(.08,Vector2.ZERO,true)
		app._update_view()
		ui.render()
		check(ui.prompt.visible and ui.speaker.visible,"回应入口")
		for step in 15:s.update(.08,Vector2.ZERO,true)
		await capture("pair"+str(j))
		if j%2==0:
			app.interact()
			check(n.answer,"回应")
			app._update_view()
			ui.render()
			if j==2 and DisplayServer.get_name()!="headless":
				await app.take_photo()
				check(s.days.photos.size()==1 and ui.visible,"留影恢复菜单")
				var photo=Image.load_from_file(app.photo_path(s.days.photos[0].id))
				check(photo!=null and photo.get_width()>0,"照片回读")
		load_test()
		check(s.days.night.active==k and s.days.night.answer==(j%2==0),"读档恢复约定")
		check(travel(false) and s.days.night.active<0,"赴约收尾")
		check(s.days.night.counts[k]==(1 if j<10 else 2),"只记一次")
		check(s.teams==team,"不改编队")
		print("Visit ",j," ",s.days.night.CARDS[k][2]," ",s.clock_text())
	var d=s.days.night
	check(d.collected()==10,"十件纪念")
	d.arrange(0,2)
	check(d.slots==[2,1,0,3,4],"交换")
	d.arrange(9,2)
	d.arrange(3,-1)
	check(d.slots==[2,1,9,-1,4],"替换与收起")
	var broken=d.save()
	broken.slots[1]=9
	check(not s.Days.Visits.new().restore(broken),"拒绝同物多挂")
	var old=s.days.save()
	old.erase("night")
	check(s.Days.new().restore(old),"兼容旧档")
	load_test()
	check(s.days.night.slots==[2,1,9,-1,4],"布置恢复")
	if DisplayServer.get_name()!="headless":check(s.days.photos.size()==1,"读档保留留影")
	ui.prep_together()
	check(s.people.all(func(a):return a.tasks.size()==1),"五只分工")
	check(travel(false) and s.days.warm(s)=="胡萝卜浓汤","汤上桌")
	check(not s.days.night.prepare(s),"缺料不重复安排")
	for item in ["globe","tea","lamps"]:
		check(s.days.buy(s,item),"家具")
		ui.cycle_setting(item)
		check(s.days.night.settings[item]==1,"家居变化")
	ui.open_mail("布置")
	ui.reset_charms()
	ui.pick_charm(2)
	await capture("shelf")
	app.celebrate()
	check(travel(false),"团聚路线")
	app._process(.02)
	check(s.days.visits==1 and s.story>0,"团聚")
	await capture("supper")
	for j in 1200:
		s.update(.025,Vector2.ZERO,true)
		if j==565:await capture("hug")
		if j==731:await capture("choice")
		if j==760:
			check(s.days.night.ending,"转场")
			app.interact()
			load_test()
			check(s.days.night.closer,"选择保留")
		if j==883:await capture("midnight")
		if j==1010:await capture("all")
	check(s.story==0 and s.days.visits==1 and s.dirty_dishes==1,"结尾不重复分餐")
	app.celebrate()
	check(travel(false),"空手重聚")
	app._process(.02)
	for j in 220:s.update(.1,Vector2.ZERO,true)
	check(s.days.night.ending and not s.days.night.closer and s.days.shared=="","空手分支")
	await capture("gentle")
	load_test()
	s.visit("厨房",false,"","",0.,true)
	check(s.story==0 and not s.days.night.ending and s.actor().tasks.size()==1,"新行程打断演出")
	check(s.read_at(FILE) and s.days.night.ending,"读回拥抱")
	var e:=InputEventKey.new()
	e.pressed=true
	e.keycode=KEY_ESCAPE
	app._unhandled_input(e)
	check(s.story==0 and not s.days.night.ending,"可退出")
	print("Winter visits ",checks," checks, ",failures," failures")
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
