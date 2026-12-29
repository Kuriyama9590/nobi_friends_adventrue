extends SceneTree
const Rig = preload("res://nobi_study/rig_adapter.gd")
## 在隔离档完整走两日。计入对白和动作，转场和走路单独计；不等机器的实际帧率。
var g
var d
var sim
var checks:=0
var faults:=0
var fast:=false
var film:=false
## --review 保留原帧和按实际游玩顺序排的分镜。常规无头检查不生成图片。
var review:=false
var index:FileAccess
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
		review="--review" in flags
		if review:
			path="res://builds/verify/tale/%d-%d/"%[int(Time.get_unix_time_from_system()),OS.get_process_id()]
			var folder_path:=ProjectSettings.globalize_path(path)
			DirAccess.make_dir_recursive_absolute(folder_path)
			index=FileAccess.open(path+"frames.tsv",FileAccess.WRITE)
			if index==null:
				printerr("FAIL 无法创建分镜清单 ",folder_path)
				quit(3)
				return
			print("STORY_FRAMES ",folder_path)
			index.store_csv_line(["原图","分镜","格号","剧情秒","段落","行号","说话人编号","台词","引导","待核角色"],"\t")
		else:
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
	for i in (2 if review else 3):await process_frame
	await RenderingServer.frame_post_draw
	var frame:Image=root.get_texture().get_image()
	var name:=("%04d-"%sample if review else "")+id+".png"
	check(frame.save_png(path+name)==OK,id+" 截图")
	var h:=roundi(360.*frame.get_height()/frame.get_width())
	frame.convert(Image.FORMAT_RGB8)
	frame.resize(360,h,Image.INTERPOLATE_LANCZOS)
	if review:
		if sample%16==0:tiles=Image.create(1440,h*4,false,Image.FORMAT_RGB8)
		tiles.blit_rect(frame,Rect2i(0,0,360,h),Vector2i(sample%4*360,(sample%16)/4*h))
		note_frame(name)
		sample+=1
		if sample%16==0:save_sheet()
		return
	if sample<56:tiles.blit_rect(frame,Rect2i(0,0,360,h),Vector2i(sample%4*360,sample/4*h))
	sample+=1
	if sample%4==0:tiles.save_png(path+"sheet.png")

func save_sheet()->void:
	if sample==0:return
	var name:="sheet-%02d.png"%((sample-1)/16)
	check(tiles.save_png(path+name)==OK,name)
	index.flush()

func note_frame(name:String)->void:
	# 头部落在纸签或画外只作筛选提示，物品与手部特写须回看原图。
	var where:=[]
	var actor:=-1
	var words:=""
	var goal:=""
	if not g.eve.active and not d.sleigh.active:
		if d.current.size()>1:
			actor=int(d.current[0])
			words=str(d.current[1])
		if d.paper.visible:goal=d.paper._chapter
		for i in 5:
			var m=g.art.models[i]
			if not m.is_visible_in_tree():continue
			var world:Vector3=(m.parts.head if i<4 else m.root_joint).global_position
			var pos:Vector2=g.camera.unproject_position(world)
			var under:bool=d.paper.visible and (d.paper._card_rect.has_point(pos) or d.paper._chapter_rect.has_point(pos))
			if g.camera.is_position_behind(world) or not root.get_visible_rect().has_point(pos) or under:
				where.append(("*" if actor==i else "")+str(i))
	index.store_csv_line([name,"sheet-%02d.png"%(sample/16),str(sample%16+1),"%.2f"%total,d.st.key,str(d.st.line),str(actor),words,goal,",".join(where)],"\t")

func sample_story(key:String,still:float)->void:
	if g.eve.active:
		if not g.eve.capturing and g.eve.story.phase!="snap":
			var u:float=g.eve.story.u()
			if u>.04:await shoot("near-%s-%s-%d"%[key,g.eve.story.phase,2 if u>.86 else 1 if u>.45 else 0])
	elif d.sleigh.active:
		await shoot("sleigh-%02d"%int(d.sleigh.elapsed))
	elif d.wait_for=="rhythm":
		if still>.08:await shoot("%s-%d-rhythm-%d"%[key,d.st.line,mini(2,int(still/.8))])
	elif d.moving:
		if still>.45:await shoot(key+"-walk")
	elif not d.cutting and d.wait_for=="":
		var action:String=d.action
		var id:="%s-%d-%s"%[key,d.st.line,action if action!="" else "talk"]
		if action!="":
			if still>.25:await shoot(id)
		elif key in ["coats","spring","sewing","morning","parcels","stockings","prints","parcel","album","mantel"]:
			if still>.09:await shoot(id+("-out" if still>1.62 else "-mid" if still>.68 else "-in"))
		elif still>.66:await shoot(id)

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	var legacy:=0
	var skeleton:=0
	for rig in g.art.rigs:
		if not rig.is_inside_tree():continue
		match rig.backend():
			Rig.Backend.LEGACY_CODE:legacy+=1
			Rig.Backend.SKELETON_GLB:skeleton+=1
	print("STORY_CAST legacy=",legacy," skeleton=",skeleton)
	check(legacy+skeleton==5,"五只角色均有已入树的驱动")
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
	check(not sim.days.purse.unlocked and sim.days.purse.coins==150 and sim.bag.money==150,"初始余额 150 枚，邀约未解锁")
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
		if review:await sample_story(key,still)
		if not g.eve.active and not transit and d.wait_for=="":
			if film and not review and not seen.has(key) and d.age>.39:
				await shoot(key)
				seen[key]=true
			if film and not review and key in ["album","parcel","breakfast","meal","paper","sweet","answer","encore","lunch"] and d.st.line in [3,7] and d.age>.4:
				await shoot(key+str(d.st.line))
			if d.action!="" and d.age>.56:
				if d.action=="beat":
					if d.beats.count<3 and d.beats.since>.64:d.choose()
				else:
					if key=="photo":check(sim.date==24 and sim.minutes>1080.,"24日晚拍照")
					d.choose(false)
			elif fast and d.talking and d.age>(1.78 if review else .55):d.choose()
		elif d.moving and fast and d.age>.7:d.choose()
		if g.eve.active and g.eve.paused:g.eve.freeze(false)
		preload("res://tests/snow_choice_driver.gd").answer(g.eve)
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
	check(sim.days.purse.unlocked and sim.days.purse.coins==sim.bag.money,"自由邀约开启，不送币")
	check(sim.days.photos.size()==int(film),"只冲洗一次合影")
	check(sim.save_at(g.user_save) and sim.read_at(g.user_save),"午餐读档")
	check(sim.days.purse.unlocked and sim.bag.money==73 and sim.days.purse.coins==73,"读档保留新章")
	if film:
		await shoot("end")
		if review:
			if sample%16!=0:save_sheet()
			index.close()
			print("STORY_FRAME_COUNT ",sample)
		else:tiles.save_png(path+"sheet.png")
	print("SECONDS story=",minutes," walk=",walked," hall=",station," total=",total)
	print("TALE_RUN ",checks," checks ",faults," failures")
	g.queue_free()
	await process_frame
	quit(1 if faults else 0)
