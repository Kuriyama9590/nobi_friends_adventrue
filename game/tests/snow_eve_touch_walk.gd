extends SceneTree
## 37 / A20。独立副本、隔离用户目录、Dummy，参数 -- --isolated --free-life --touch-preview。
## 仅以根视口触摸操作。跳到主线 photo:0，存读档用夹具，随后从菜单进手帐。
## 无头只验证时序和输入。隔离实拍留五组无字样本和一组带纸签的围巾等候过程。
const Story=preload("res://snow_street/eve_story.gd")
const OPTIONS=preload("res://snow_street/eve_memory.gd").OPTIONS
const TARGET={"shared":"tassel","wrist":"bobo","big":"nobi","push":"bobo","peek":"leaf","turn":"bibi",
	"center":"gap","catch":"yesbi","sit":"banban","cheek":"cheek","hug":"bobo","run":"nobi"}
const WAIT={"scarf":"wait","star":"choose","book":"listen","photo":"pick","midnight":"ready"}
# 起势、关键动作、接触、结果。按阶段内归一时间取景，不改变故事时钟或写入选择。
const MARKS={
	"shared":[["unwrap",.03],["unwrap",.47],["tuck",.49],["rest",.25]],
	"wrist":[["wrist",.03],["wrist",.38],["wrist",.79],["rest",.30]],
	"big":[["big",.02],["big",.18],["big",.748],["big",.92]],
	"peek":[["read",.84],["lift",.47],["hold",.28],["cover",.94]],
	"catch":[["rush",.03],["rush",.43],["rush",.86],["snap",.55]]
}
var game
var eve
var sim
var ui
var film:=false
var checks:=0
var failures:=0
var samples:=0
var stills:=0
var endings:=0
var shutters:=0
var main_id:=""
var digest:=""
var context:="主线"

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	film=DisplayServer.get_name()!="headless"
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var app:=OS.get_environment("APPDATA").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var user:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if not user.begins_with(app) or not app.begins_with(base) or AudioServer.get_driver_name()!="Dummy" \
			or "--isolated" not in flags or "--free-life" not in flags or "--touch-preview" not in flags:
		printerr("需要隔离的 builds/verify 用户目录、静音与触屏自由入口")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,why:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",context," ",why)
	return ok

func settle()->void:
	for i in 4:await process_frame

func touch(p:Vector2,down:bool,id:=0,cancel:=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=id
	e.pressed=down
	e.position=p
	e.canceled=cancel
	root.push_input(e,true)

func drag(a:Vector2,b:Vector2,id:=0)->void:
	var e:=InputEventScreenDrag.new()
	e.index=id
	e.position=b
	e.relative=b-a
	root.push_input(e,true)

func button(title:String)->Button:
	for b:Button in ui.panel.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not b.disabled and (b.text==title or b.name==title):return b
	return null

func bounds(c:Control)->Rect2:
	return c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)

# 从手帐可见部分真实拖动，不直接设置滚动条。
func tap_gui(b:Button,what:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,what+" 可用"):return false
	var sc:=b.get_parent()
	while sc!=null and not sc is ScrollContainer:sc=sc.get_parent()
	var view:=root.get_visible_rect()
	if sc!=null:
		view=view.intersection(bounds(sc)).grow(-12.)
		for i in 6:
			if bounds(b).intersection(view).size.y>=28.:break
			var direction:=signf(view.get_center().y-bounds(b).get_center().y)
			var point:=view.get_center()-Vector2.DOWN*direction*view.size.y*.28
			touch(point,true)
			for j in 8:
				var next:=point+Vector2.DOWN*direction*view.size.y*.07
				drag(point,next)
				point=next
			touch(point,false)
			await settle()
	var hit:=bounds(b).intersection(view)
	if not check(hit.has_area(),what+" 触点落在可见区域 "+str(bounds(b))+" / "+str(view)):return false
	print("GUI ",what," ",hit.get_center())
	touch(hit.get_center(),true)
	await process_frame
	touch(hit.get_center(),false)
	await settle()
	return true

func released()->void:
	check(eve.controls.pointer==eve.controls.IDLE and eve.controls.fingers.is_empty() and
		not eve.story.holding and eve.controls.button_rect==Rect2(),"触点、纸签和长按均已释放")

func point(key:String,paper:bool)->Vector2:
	var targets:Dictionary=eve.hud.areas if paper else eve.hot
	if not check(targets.has(key),"缺少触点 "+key+" "+str(targets.keys())):return Vector2.INF
	var p:Vector2
	if paper:
		p=targets[key].get_center()
	else:
		# 金星与三维投影并不重合。尤其是午夜刚切到 next，Banban 的头心还在画外。
		var i:int=eve.hud._anchors_map.keys().find(key)
		if not check(i>=0 and i<eve.hud._anchor_base.size(),"可见金星 "+key):return Vector2.INF
		p=eve.hud._anchor_base[i]
		if not check(eve.hud.star_at(key)==p,"金星绑定当前角色 "+key):return Vector2.INF
		check(p.x>=32. and p.x<=root.get_visible_rect().size.x-32.,"金星两侧保留手指空间 "+key)
		if not root.get_visible_rect().has_point(targets[key]):
			print("EDGE ",context," ",key," world=",targets[key]," star=",p)
		elif not check(eve.controls.pick(eve,targets[key])==key,"角色或道具中心可点 "+key):return Vector2.INF
	if not check(root.get_visible_rect().has_point(p) and eve.controls.pick(eve,p)==key,"可命中 "+key+" "+str(p)):return Vector2.INF
	return p

func act(key:String,paper:=true,dx:=0.,at_center:=false)->void:
	var p:=point(key,paper)
	if not p.is_finite():return
	if at_center and not paper and root.get_visible_rect().grow(-12.).has_point(eve.hot[key]):
		p=eve.hot[key]
		print("WORLD_TOUCH ",context," ",key," ",p)
	print("TOUCH ",context," ",eve.story.phase," ",key," paper=",paper," ",p," dx=",dx)
	touch(p,true)
	check(eve.controls.pointer==0 and eve.controls.target==key and eve.controls.button_rect.has_area()==paper,"按下归属 "+key)
	if dx!=0.:
		var q:=p+Vector2.RIGHT*root.get_visible_rect().size.y*dx
		if key=="nobi":q.x=minf(q.x,root.get_visible_rect().size.x-48.)
		check(root.get_visible_rect().has_point(q),"拖动终点在屏内")
		drag(p,q)
		p=q
		if key=="biscuit":check(absf(eve.story.slide)>.6,"饼干跟手")
		if key=="nobi":check(eve.story.pull>.85,"助跑蓄力")
	elif paper:
		var r:Rect2=eve.controls.button_rect
		var q:=p+Vector2.RIGHT*r.size.x*.32
		drag(p,q)
		p=q
	touch(p,false)
	released()

func advance(phase:String,u:=0.)->bool:
	for i in 400:
		if not eve.active:break
		# 渲染分支恰在 snap .68 开始异步取帧；到点后由 check_print 等待绘制。
		if eve.story.phase==phase and eve.story.u()>=u:return true
		if eve.capturing:break
		var dt:=.08
		if eve.story.phase==phase:
			dt=clampf((u-eve.story.u())*Story.TIMES[eve.story.scene][phase],.001,.04)
		game._process(dt)
	return check(false,"未到 %s %.3f，停在 %s %.3f"%[phase,u,eve.story.phase,eve.story.u()])

func frame(ending:String,index:int)->void:
	var mark:Array=MARKS[ending][index]
	if not advance(mark[0],mark[1]):return
	var name:="sample-%s-%d.png"%["E" if ending=="wrist" else "ABCD"[Story.ORDER.find(eve.story.scene)],index+1]
	eve.hud_hidden=true
	eve.redraw()
	game.story_log.refresh_entry()
	check(absf(eve.story.u()-mark[1])<.002 and not eve.audio and not ui.visible and eve.spoken_line.is_empty()
		and not eve.hud._root.visible and eve.hud.areas.is_empty() and not game.story_log.entry.visible,"静音关字 "+name)
	var actors:Array=game.art.models
	var distance:float
	match ending:
		"shared":
			distance=actors[0].global_position.distance_to(actors[1].global_position)
			check(eve.scene.cloth.visible and (distance>1.1 if index<2 else distance<.94),"拆圈后靠近")
			check(actors[0].ink.cel==["smile","smile","beam","beam"][index],"围巾表情")
		"wrist":
			distance=actors[0].global_position.distance_to(actors[1].global_position)
			check(eve.scene.cloth.visible and not eve.scene.shared and distance>1.1,"绕腕保留两人的间隔")
			check(eve.story.result=="wrist","绕腕不误拆圈")
		"big":
			var food=eve.scene.biscuit
			distance=food.global_position.distance_to(actors[1 if index>=2 else 0].parts.head.global_position)
			check(food.visible==(index<3) and food.mesh==eve.scene.shapes[1 if index<2 else 3],"一口、最后一小口、吃完")
			check(actors[1 if index>=2 else 0].ink.cel==["smile","bite","bite","grin"][index],"先后咬饼干")
		"peek":
			distance=eve.scene.points.ear.distance_to(actors[4].parts.left_hand.global_position)
			check(eve.scene.book.visible and (index!=2 or eve.story.holding),"托耳时绘本仍在")
			check(distance<.06 if index==2 else distance>.10,"耳尖和手在托起时靠近")
		"catch":
			distance=actors[3].global_position.distance_to(actors[4].global_position)
			check(distance>1. if index<2 else distance<.65,"Banban 跑来被接住")
			check(actors[3].ink.cel==("smile" if index<2 else "laugh"),"接住后笑起来")
	print("POSE ",name," ",ending," ",mark[0]," ",eve.story.u()," distance=",distance)
	await record_sample(name)
	eve.hud_hidden=false
	eve.redraw()

func record_sample(name:String)->void:
	samples+=1
	if film:
		await RenderingServer.frame_post_draw
		var pic:Image=root.get_texture().get_image()
		if check(pic!=null and not pic.is_empty() and pic.get_size()==root.size and
				pic.save_png(OS.get_environment("APPDATA").path_join(name))==OK,"实拍 "+name):stills+=1

func scarf_wait()->bool:
	if not advance("give",.84):return false
	await record_sample("scarf-1.png")
	if not advance("wait",1.):return false
	for i in 15:game._process(.05)
	var a:Vector2=eve.hot.tassel
	await record_sample("scarf-2.png")
	for i in 26:game._process(.05)
	var b:Vector2=eve.hot.tassel
	check(absf(b.x-a.x)>8. and eve.story.result=="" and eve.story.waiting_for_choice(),"等满后围巾穗可动，不代选 "+str([a,b]))
	await record_sample("scarf-3.png")
	if not check(root.get_visible_rect().has_point(b) and eve.controls.pick(eve,b)=="tassel","实际穗中心接触"):return false
	touch(b,true)
	for i in 20:game._process(.05)
	check(eve.story.holding and b==eve.hot.tassel and eve.story.result=="","长按原来的位置不漂、不自动拆圈")
	await record_sample("scarf-4.png")
	touch(b,false,0,true)
	released()
	return check(eve.story.phase=="wait" and eve.story.result=="","取消后仍可选")

func rejected()->void:
	var phase:String=eve.story.phase
	var first:String=eve.story.choices()[0][0]
	var p:=point(first,true)
	var q:=point(eve.story.choices()[-1][0],true)
	if not p.is_finite() or not q.is_finite():return
	for mode in ["系统取消","滑出再回","第二指"]:
		touch(p,true)
		match mode:
			"系统取消":touch(p,false,0,true)
			"滑出再回":
				drag(p,q)
				drag(q,p)
				touch(p,false)
			"第二指":
				touch(q,true,1)
				touch(p,false)
				touch(q,false,1)
		released()
		if not check(eve.story.phase==phase and eve.story.result=="",mode+" 不代选"):return
	act("pause")
	var clock:float=eve.story.clock
	touch(p,true)
	touch(p,false)
	game._process(.08)
	check(eve.paused and eve.story.clock==clock and eve.story.result=="","暂停后选项失效")
	act("pause")
	check(not eve.paused,"恢复")
	# 安卓不保证先发应用失焦。每种通知都单独打断一根仍在纸签上的手指。
	for event in [Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_OUT]:
		var before:float=eve.story.clock
		touch(p,true,4)
		check(eve.controls.pointer==4 and eve.story.holding,"失焦前按住纸签")
		game.notification(event)
		released()
		if not check(eve.paused,"失焦暂停演出 "+str(event)):eve.freeze(true)
		touch(p,false,4)
		game._process(.08)
		check(eve.story.clock==before and eve.story.phase==phase and eve.story.result=="","迟到的松手不代选")
		act("pause")
		check(not eve.paused,"失焦恢复首触有效")
	# 旋转窗口丢失了第一指的抬手。下一指不能误判成双指。
	touch(q,true,6)
	root.size_changed.emit()
	released()
	if eve.controls.pointer!=eve.controls.IDLE:eve.controls.reset(eve)
	check(not eve.paused and eve.story.phase==phase and eve.story.result=="","重新排版不选不暂停")
	touch(p,true,7)
	check(eve.controls.pointer==7 and eve.controls.target==first,"重新排版首触有效")
	touch(p,false,7,true)
	released()

func before_choice(key:String,paper:bool,poses:bool)->bool:
	match key:
		"star":
			if not advance("follow"):return false
			if paper:act("bobo")
			else:act("biscuit",false,-.17)
			check(eve.story.phase=="nibble","松开后咬第一口")
		"book":
			if poses:await frame("peek",0)
			var p:=point("ear",paper)
			if not p.is_finite():return false
			touch(p,true)
			check(eve.story.phase=="lift","按下托耳")
			if poses:
				await frame("peek",1)
				await frame("peek",2)
			if not advance("hold",.96):return false
			for i in 6:game._process(.08)
			check(eve.story.holding and eve.story.phase=="hold","长按超过托耳时长仍托住")
			touch(p,false)
			released()
			check(eve.story.phase=="cover","松手落耳")
			if poses:await frame("peek",3)
		"photo":
			act("camera",paper)
			if not check(eve.story.phase=="frame","触摸进入取景框"):return false
			if not advance("frame",.58):return false
			check(eve.scene.pane.visible,"取景框已出现")
			act("reflection",paper)
			check(eve.story.phase=="turn","喊回 Banban")
		"midnight":
			act("bobo",paper)
			check(eve.story.phase=="first","第一抱")
	if not advance(WAIT[key],1.):return false
	for i in 3:game._process(.08)
	if key=="midnight":check(eve.clock_start>0.,"先跨零点")
	if not check(eve.story.waiting_for_choice() and eve.story.result=="" and eve.story.phase==WAIT[key],"满窗等选择"):return false
	var choices:Array=eve.story.choices()
	check(choices.size()==OPTIONS[key].size(),"完整选项")
	for item in choices:
		point(item[0],true)
		point(item[0],false)
	return true

func check_print(before:int,automatic:bool)->void:
	if film:
		check(eve.capturing and not game.story_log.entry.visible and eve.hud.areas.is_empty(),"拍照时没有纸签和总览")
		check(not eve.hud._root.is_visible_in_tree() and not ui.visible,"拍摄时隐藏字幕和生活界面")
		for i in 3:await RenderingServer.frame_post_draw
	check(not eve.capturing and sim.days.photos.size()==before+int(film),"一次快门只新增一张，无头不生成照片")
	if not film or sim.days.photos.size()<=before:return
	var entry:Dictionary=sim.days.photos.front()
	var image:=Image.load_from_file(ProjectSettings.globalize_path(game.photo_path(entry.id)))
	check(image!=null and image.get_size()==root.size and entry.label.ends_with(Story.TITLES[eve.story.scene]),"相片原图、尺寸与幕名")
	check(sim.days.photos.filter(func(x):return x.id==entry.id).size()==1,"冲印号唯一")
	print("PRINT ",context," ",entry.id," auto=",automatic)

func manual()->void:
	# 近景中必须有可见且可触的留影入口，不能退回键盘 P 或直接调 capture。
	if not check(eve.hud.areas.has("capture"),"缺触屏快门，实际纸签 "+str(eve.hud.areas.keys())):return
	var box:Rect2=eve.hud.areas.capture
	check(not box.intersects(bounds(game.story_log.entry)) and root.get_visible_rect().encloses(box),"快门与演出总览互不遮挡")
	var visible_key:=false
	for b:Button in eve.hud.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not b.disabled and b.text=="留影" and bounds(b).has_point(box.get_center()):
			visible_key=true
	check(visible_key,"纸签可见且与留影命中区相符")
	var p:=point("capture",true)
	if not p.is_finite():return
	var before:int=sim.days.photos.size()
	touch(p,true)
	touch(p,false,0,true)
	check(not eve.capturing and sim.days.photos.size()==before,"取消快门不拍")
	released()
	var outside:=point("pause",true)
	touch(p,true)
	drag(p,outside)
	touch(outside,false)
	check(not eve.paused and not eve.capturing and sim.days.photos.size()==before,"滑向暂停不换键、不拍照")
	released()
	for i in 2:
		var count:int=sim.days.photos.size()
		var phase:String=eve.story.phase
		act("capture")
		await check_print(count,false)
		check(eve.story.phase==phase and eve.story.result=="" and game.keepsake.photo_id()==main_id,"普通留影不代选、不替换主线冲印")
		shutters+=1

func snap(already:bool)->bool:
	if not advance("snap",.25):return false
	check(not eve.hud.areas.has("capture"),"自动快门期间不显示手动留影")
	if not advance("snap",.55):return false
	var before:int=sim.days.photos.size()
	check(eve.photo_done==already and not eve.capturing and eve.hud.areas.is_empty(),"快门前关闭按钮，核对旧冲印标记")
	if not advance("snap",.68):return false
	check(eve.photo_done,"越过自动快门")
	if not already:await check_print(before,true)
	else:check(not eve.capturing and sim.days.photos.size()==before,"重入不再触发冲印")
	return advance("after",.12)

func finish(key:String,ending:String)->void:
	for i in 200:
		if not eve.active:break
		game._process(.08)
		if eve.capturing:await RenderingServer.frame_post_draw
	check(not eve.active and ui.visible and game.art.sim==sim,"播完归还演员与界面")
	released()
	if check(sim.days.eve.last(key)==ending and sim.days.eve.seen(key,ending),"结尾写入 "+ending):
		endings+=1
		print("ENDING ",context," ",key,"/",ending)
	await settle()

func reload_slot(slot:String)->bool:
	act("return")
	if not check(not eve.active and sim.days.eve.last("photo")=="","中途退出不写结尾"):return false
	if not check(sim.read_at(slot),"读夹具 "+slot):return false
	game.resume_loaded()
	game.autosave.active=false
	await settle()
	return check(game.tale.st.key=="photo" and game.tale.action=="scene" and not eve.active,"读回合照邀请")

func main_photo()->bool:
	print("FIXTURE skip to photo:0; save_at/read_at + resume_loaded, no process restart")
	var t=game.tale
	t.st.key="photo"
	t.st.line=0
	t.st.auto_read=false
	t.go_to(true)
	game._update_view()
	ui.render()
	await settle()
	for pass_id in 3:
		context="主线%d"%pass_id
		if not await tap_gui(t.paper.primary,"合影邀请"):return false
		if not check(eve.active and t.episode=="photo" and eve.story.phase=="invite","从故事按钮进入合照"):return false
		if not await before_choice("photo",pass_id==1,false):return false
		act(["banban","gap","yesbi"][pass_id],true)
		if not check(eve.story.result==["sit","center","catch"][pass_id],"主线合照选择"):return false
		if pass_id==0:
			# .52 起净框，必须在返回纸签还可见时退出。
			if not advance("snap",.45):return false
			check(not eve.photo_done and sim.days.photos.is_empty(),"快门前没有照片")
			if not check(sim.save_at("user://eve-before.cfg"),"快门前夹具落盘"):return false
			if not await reload_slot("user://eve-before.cfg"):return false
			check(not t.has_print() and sim.days.photos.is_empty() and sim.days.eve.last("photo")=="","重读没有补造合影和结尾")
			continue
		if not await snap(pass_id==2):return false
		if pass_id==1:
			if not film:
				# 无头捕获按设计直接返回。用已有图标模拟已冲印旧档，仅测读回防重，不计作拍摄。
				print("FIXTURE headless only: badges.res placeholder for loaded print")
				var id:="3700000000001"
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://winter_album"))
				var icon:Image=load("res://snow_street/badges.res").get_image()
				if not check(icon!=null and icon.save_png(game.photo_path(id))==OK,"建立已冲印夹具"):return false
				sim.days.add_print(id,"平安夜   ·   "+Story.TITLES.photo,false)
				sim.done.tale_print=id
			main_id=game.keepsake.photo_id()
			if not check(main_id!="" and sim.days.photos.size()==1 and sim.days.photos[0].id==main_id,"主线编号与唯一相纸相符"):return false
			digest=FileAccess.get_sha256(game.photo_path(main_id))
			if not check(sim.save_at("user://eve-after.cfg"),"快门后夹具落盘"):return false
			if not await reload_slot("user://eve-after.cfg"):return false
			check(t.has_print() and game.keepsake.photo_id()==main_id and sim.days.eve.last("photo")=="","已冲印、仍未收结尾")
		else:
			await finish("photo","catch")
			check(sim.days.photos.size()==1 and DirAccess.get_files_at("user://winter_album").size()==1,"主线仍只一张")
			check(game.keepsake.photo_id()==main_id and FileAccess.get_sha256(game.photo_path(main_id))==digest,"原编号和文件不变")
	return true

func journal()->bool:
	ui.motion_off=true
	if not await tap_gui(ui.compact,"菜单"):return false
	if not await tap_gui(ui.post,"冬日手帐"):return false
	if not await tap_gui(button("今晚，挤一挤"),"平安夜页"):return false
	ui.motion_off=false
	return check(ui.page=="手帐" and ui.section_name=="平安夜","进入平安夜页")

func revisit(key:String,ending:String,paper:bool)->bool:
	context=key+"/"+ending+("/纸签" if paper else "/场内")
	var poses:=not paper and MARKS.has(ending)
	var old:Dictionary=sim.days.eve.save()
	var count:int=sim.days.photos.size()
	var original:Transform3D=game.camera.transform
	if not await tap_gui(button(Story.TITLES[key]),Story.TITLES[key]):return false
	if not check(eve.active and eve.story.scene==key and not eve.story.auto_play and not ui.visible,"手帐单幕进入"):return false
	if ending=="shared" and not paper and not await scarf_wait():return false
	if not await before_choice(key,paper,poses):return false
	if ending==OPTIONS[key][0] and not paper:
		rejected()
		await manual()
	if key=="midnight" and ending=="run" and not paper:act("nobi",false,.31)
	else:act(TARGET[ending],paper,0.,ending in ["wrist","turn","sit","hug"])
	if not check(eve.story.result==ending and sim.days.eve.save()==old,"响应正确且没有提前登记"):return false
	if poses and key!="book":
		for i in 4:await frame(ending,i)
	if key=="photo" and not await snap(false):return false
	if key=="midnight":
		if not advance("next"):return false
		act("banban",paper,0.,ending=="hug")
		check(eve.story.joined and eve.story.phase=="group","轮到 Banban")
	await finish(key,ending)
	var extra:=int(key=="photo")+(2 if ending==OPTIONS[key][0] and not paper else 0)
	check(sim.days.photos.size()==count+(extra if film else 0),"重看自动合照和手动重拍分开计数")
	check(game.keepsake.photo_id()==main_id and sim.days.stamps==0,"重看不改主线编号和雪景星标")
	return check(not eve.active and ui.page=="手帐" and ui.section_name=="平安夜" and game.camera.transform.is_equal_approx(original),"返回原页与机位")

func album()->void:
	context="相册"
	var history:Dictionary=sim.days.eve.save()
	var entries:Array=sim.days.photos.duplicate(true)
	check(entries.size()==(17 if film else 1),"主线一张，实拍另含手动十张和回看六张")
	if not check(sim.save_at("user://eve-album.cfg") and sim.read_at("user://eve-album.cfg"),"手帐与相册落盘再读"):return
	check(sim.days.eve.save()==history and sim.days.photos==entries,"全部分支和成片索引重读一致")
	check(game.keepsake.photo_id()==main_id and FileAccess.get_sha256(game.photo_path(main_id))==digest,"普通重拍未改原合影")
	check(DirAccess.get_files_at("user://winter_album").size()==entries.size(),"文件数与相册一致")
	if not await tap_gui(button("相册"),"相册页"):return
	for i in 2:
		if not await tap_gui(button("PhotoThumbButton"),"打开缩略图"):return
		if not check(game.album_viewing(),"大图已开"):return
		var viewer=ui.album_viewer
		for j in entries.size():
			check(viewer.current_index()==j and viewer.picture.texture!=null and viewer.picture.visible
				and viewer.caption_label.text==entries[j].label,"大图和幕名 "+str(j))
			if j+1<entries.size() and not await tap_gui(viewer.next_btn,"下一张"):return
		if entries.size()>1:await tap_gui(viewer.next_btn,"回到第一张")
		await tap_gui(viewer.back_btn,"返回手帐")
		check(not game.album_viewing() and ui.section_name=="留影" and ui.photo_ix==0,"大图返回原页")

func run()->void:
	if not film:
		root.size=Vector2i(1280,800)
		DisplayServer.window_set_size(root.size)
	if change_scene_to_file("res://snow_street/life.tscn")!=OK:
		quit(3)
		return
	await scene_changed
	game=current_scene
	game.set_process(false)
	sim=game.sim
	ui=game.ui
	eve=game.eve
	eve.audio=false
	await settle()
	print("EVE TOUCH ",root.get_visible_rect()," film=",film)
	if check(ui.phone and not game.title.active,"手机自由入口") and await main_photo():
		if await journal():
			for paper in [false,true]:
				if paper:
					await tap_gui(button("小纸条  12/12"),"从收齐的纸条重看")
					check(ui.showing_eve_notes,"重看纸条")
				for key in Story.ORDER:
					for ending in OPTIONS[key]:
						if not await revisit(key,ending,paper):break
					if eve.active:break
				if eve.active:break
			if not eve.active:await album()
	for key in Story.ORDER:
		for ending in OPTIONS[key]:check(sim.days.eve.seen(key,ending),"保留结局 "+ending)
	check(endings==25 and sim.days.eve.count()==5,"主线一次与两轮十二结局")
	check(samples==24 and stills==(24 if film else 0),"前四幕、绕腕和等待各四帧")
	check(shutters==10,"五幕各两次触屏留影")
	print("EVE_TOUCH_WALK ",checks," checks, ",failures," failures, endings=",endings," manual=",shutters,
		" poses=",samples," stills=",stills," album=",sim.days.photos.size()," film=",film)
	game.queue_free()
	await settle()
	quit(int(failures>0))
