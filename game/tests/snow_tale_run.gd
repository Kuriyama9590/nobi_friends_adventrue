extends SceneTree
## 在隔离档完整走两日。计入对白和动作，转场和走路单独计；不等机器的实际帧率。
var g
var d
var sim
var checks:=0
var faults:=0
var fast:=false
var film:=false
var path:=""
var triggers:=[]
var seen:={}
var minutes:=[0.,0.]
var walked:=[0.,0.]
var snaps:={}
var faults_at:=""
var total:=0.
var station:=0.
var last_time:=0.
var slot:=""
var sample:=0
var tiles:Image

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	film=DisplayServer.get_name()!="headless"
	var folder:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if not ProjectSettings.globalize_path("user://").replace("\\","/").to_lower().begins_with(folder) or AudioServer.get_driver_name()!="Dummy" or (film and "--isolated" not in flags):
		quit(2)
		return
	fast="--fast" in flags
	if film:
		path="res://builds/verify/evening23/" + ("story-phone/" if "--touch-preview" in flags else "story/")
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
		tiles=Image.create(1440,256*14,false,Image.FORMAT_RGB8)
	go.call_deferred()

func check(ok:bool,title:String)->void:
	checks+=1
	if ok:return
	faults+=1
	printerr("FAIL ",title)

func shoot(id:String)->void:
	if not film or snaps.has(id):return
	snaps[id]=true
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var frame:Image=root.get_texture().get_image()
	check(frame.save_png(path+id+".png")==OK,id+" 截图")
	var h:=roundi(360.*frame.get_height()/frame.get_width())
	frame.convert(Image.FORMAT_RGB8)
	frame.resize(360,h,Image.INTERPOLATE_LANCZOS)
	if sample<56:tiles.blit_rect(frame,Rect2i(0,0,360,h),Vector2i(sample%4*360,sample/4*h))
	sample+=1
	if sample%4==0:tiles.save_png(path+"sheet.png")

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://tale_%s.cfg"%Time.get_ticks_usec()
	sim=g.sim
	d=g.tale
	d.begin()
	g._update_view()
	g.ui.render()
	check(sim.people.all(func(a):return a.look==12) and not sim.days.has_look(11,0),"普通毛衫开场，尚未收到圣诞装")
	check(d.st.key=="paper" and sim.date==24 and sim.minutes==620.,"小屋开场")
	check(sim.people.all(func(a):return a.zone==1),"五人在屋里")
	check(not g.ui.bottom.visible and not g.ui.invite_button.visible,"初见只有邀请")
	check(not sim.days.purse.unlocked,"没散场不发币")
	for n in 20:g._process(.08)
	check(d.action=="hello" and d.st.line==0,"等待主人回应")
	if film:await shoot("paper")
	var watch:=""
	var still:=0.
	var ticks:=0
	while d.st.active() and faults<14 and ticks<40000:
		var key:String=d.st.key
		var tag:String="%s-%d-%s-%s-%s-%s"%[key,d.st.line,d.wait_for,d.action,d.episode,d.moving]
		var day:=int(d.st.ORDER.find(key)>=d.st.ORDER.find("morning"))
		if slot!=key:
			slot=key
			print("AT ",key," t=",snappedf(total,.1)," money=",sim.bag.money," date=",sim.date," ",sim.clock_text())
			triggers.append(key)
		if tag!=watch:
			watch=tag
			still=0.
		if still>42.:
			check(false,"卡住 "+tag)
			for a in sim.people:print("P ",a.zone," ",a.p," ",a.busy," -> ",a.tasks," ",a.remaining)
			break
		var dt:=.08
		var transit:bool=d.moving or d.cutting
		if transit:walked[day]+=dt
		else:
			minutes[day]+=dt
			if key in ["answer","encore"]:station+=dt
		if not g.eve.active and not transit and d.wait_for=="":
			if film and not seen.has(key) and d.age>.39:
				await shoot(key)
				seen[key]=true
			if film and key in ["album","parcel","breakfast","meal","paper","sweet","answer","encore","lunch"] and d.st.line in [3,7] and d.age>.4:
				await shoot(key+str(d.st.line))
			if d.action!="" and d.age>.56:
				if d.action=="beat":
					if d.beats.count<3 and d.beats.since>.64:d.choose()
				else:
					if key=="photo":check(sim.date==24 and sim.minutes>1080.,"24日晚拍照")
					d.choose(false)
			elif fast and d.talking and d.age>.55:d.choose()
		elif d.moving and fast and d.age>.7:d.choose()
		if g.eve.active and g.eve.paused:g.eve.freeze(false)
		g._process(dt)
		if g.eve.capturing:
			for unused in 4:await process_frame
		total+=dt
		still+=dt
		ticks+=1
		if ticks%100==0:await process_frame
		if not faults and d.st.away:check(false,"意外退场 "+key)
	check(d.st.key=="end","走到午饭后")
	check(triggers.size()==d.st.ORDER.size()-1,"全部段落")
	check(sim.date==25 and sim.minutes>=720. and sim.minutes<780.,"25号午饭")
	check(sim.bag.money==73,"150 - 10 - 27 - 40")
	check(sim.people.all(func(a):return a.look==11) and sim.days.has_look(11,0),"五只都收到圣诞装并换上")
	check(sim.done.has("tale_red_thread") and not sim.done.tale_red_thread,"蓝色提手")
	check(sim.days.shared=="胡萝卜浓汤","喝掉同一锅汤")
	check(sim.bag.quantity(7,"胡萝卜浓汤")==0,"不剩汤")
	check(sim.done.has("tale_rhythm"),"三下保留")
	check(sim.done.get("tale_album",-1)==0,"餐桌边的礼物")
	check(sim.done.get("shared_bed",false),"一起睡过")
	check(g.art.table_zone==0 and g.art.diners.size()==5,"留在大排档")
	check(sim.days.purse.unlocked and sim.days.purse.coins==0,"自由邀约开启，不送币")
	check(sim.days.photos.size()==int(film),"只冲洗一次合影")
	check(sim.save_at(g.user_save) and sim.read_at(g.user_save),"午餐读档")
	check(sim.days.purse.unlocked and sim.bag.money==73,"读档保留新章")
	if film:
		await shoot("end")
		tiles.save_png(path+"sheet.png")
	print("SECONDS story=",minutes," walk=",walked," hall=",station," total=",total)
	print("TALE_RUN ",checks," checks ",faults," failures")
	g.queue_free()
	await process_frame
	quit(1 if faults else 0)
