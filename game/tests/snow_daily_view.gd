extends SceneTree
## 由 verify_render.ps1 在隔离桌面、独立存档和 Dummy 音频下运行。
const Life=preload("res://snow_street/life.tscn")
const River=preload("res://snow_street/river_park.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const KitchenBook=preload("res://snow_street/kitchen_book.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const MarketCard=preload("res://snow_street/weekend_market.gd")
const Craft=preload("res://snow_street/family_craft.gd")
const CraftArt=preload("res://snow_street/family_craft_art.gd")
const PuzzlePrint=preload("res://snow_street/family_puzzle_print.gd")
const Wishes=preload("res://snow_street/snow_wishes.gd")
const Visits=preload("res://snow_street/winter_visits.gd")
const Cover=preload("res://snow_street/winter_title.gd")
const Cake=preload("res://snow_street/kitchen_cake.gd")
const Front=preload("res://snow_street/front_yard.gd")
const Routes=preload("res://snow_street/tale_routes.gd")
var batch:=""
var folder:=""
var game
var sim
var photos:=0
var checks:=0
var errors:=0
const HANDS_WORK:=Vector2(360.,140.)

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var app:=OS.get_environment("APPDATA").replace("\\","/")
	if "--isolated" not in flags or DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" or "/builds/verify/daily-view/" not in app or not OS.get_user_data_dir().replace("\\","/").begins_with(app):
		printerr("请使用 verify_render.ps1 运行日常隔离检查。")
		quit(2)
		return
	batch=flags[flags.find("--batch")+1]
	folder=app.get_base_dir()+"/"
	run.call_deferred()

func verify(ok:bool,item:String)->void:
	checks+=1
	if not ok:
		print("FAIL ",item)
		if item.contains("圆形返回钮"):
			print("VIEW_DIAG page=",game.ui.page," trail=",game.ui.daily.trail," back_visible=",game.ui.daily.back.is_visible_in_tree()," back_rect=",game.ui.daily.back.get_global_rect())
		errors+=1

func capture(label:String)->void:
	if game.ui.visible:game.ui.render()
	for i in 3:await RenderingServer.frame_post_draw
	var pic:Image=root.get_texture().get_image()
	if pic==null or pic.is_empty():
		verify(false,label+" 没有画面")
		return
	verify(pic.save_png(folder+label+".png")==OK,"写入 "+label)
	var avg:=0.
	var avg2:=0.
	for x in 32:
		for y in 20:
			var c:=pic.get_pixel(x*pic.get_width()/32,y*pic.get_height()/20).get_luminance()
			avg+=c/640.
			avg2+=c*c/640.
	verify(avg>.02 and avg<.985 and avg2-avg*avg>.0005,"画面亮度 "+label)
	print("SHOT ",label," ",pic.get_size()," mean=",snappedf(avg,.01))
	photos+=1

func place(zone:int,point:Vector2,angle:float,hour:=13.,leader:=0)->void:
	if game.ui.page!="":game.ui.show_page("")
	game.ui.hide()
	sim.select(leader)
	sim.minutes=hour*60.
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=zone
		a.stair=-1.
		a.p=sim.position_for(zone,point,posmod(i-leader,5))
		verify(sim.nav.allows(zone,a.p),str(a.p)+" 落脚点")
		a.face=angle-.14+.07*i
		a.moving=false
		a.look=12
		a.auto=false
	game.last_zone=-1
	game.tracked=Vector3.INF
	game.reset_camera()
	game.dusk=-1.
	game.flurries=-1.
	game._update_view()
	game.yaw=angle
	game._update_view()

func view(label:String,eye:Vector3,focus:Vector3,fov:=49.) -> void:
	game.camera.position=eye
	game.camera.look_at(focus)
	game.camera.fov=fov
	game.camera.h_offset=0.
	game.art.paint(eye,sim.actor().zone)
	await capture(label)

func river()->void:
	game.ui.motion_off=false
	verify(game.district.has_node("RiverTerrain"),"河岸地形")
	verify(not game.district.get_node("Tram").visible,"线路已并入高架")
	place(0,Vector2(73,12),1.9)
	await capture("lawn-play")
	await view("bend",Vector3(86,17,31),Vector3(70,-1,1),58.)
	await view("slope",Vector3(56,5.8,12),Vector3(74,-2.1,12),52.)
	await view("bridge",Vector3(87,4.8,15),Vector3(72,-.85,22),58.)
	place(0,Vector2(81.55,13.5),1.55)
	for i in 5:
		var z:float=[13.45,12.22,14.68,12.8,14.1][i]
		sim.people[i].p=Vector2(River.shore_x(z)+(2.48 if i<3 else 1.36),z)
		sim.people[i].moving=true
		sim.people[i].stride=.42*i
	game._update_view()
	await capture("swimming-play")
	await view("swimming",Vector3(85.3,-1.37,15.55),Vector3(81.2,-2.55,13.55),50.)
	for a in sim.people:a.moving=false
	game.interact()
	sim.time+=.58
	game._update_view()
	await view("splash",Vector3(84.7,-1.29,16.7),Vector3(81.42,-2.55,13.44),50.)
	place(0,Vector2(58,-4),.72)
	await view("picnic",Vector3(68,4,4),Vector3(58,.1,-4),55.)
	await view("old-rail",Vector3(80,4.5,5),Vector3(80,1,-7),73.)
	place(0,Vector2(60,-26.75),-.95)
	await view("garden-path",Vector3(73,5,-27),Vector3(49,0,-26.65),54.)
	await view("houses",Vector3(80,3.9,-24),Vector3(67,0,-27),56.)
	place(0,Vector2(65.25,-41),1.5)
	await capture("steps-play")
	await view("steps",Vector3(75,4.8,-35),Vector3(62,-.8,-41),53.)
	place(0,Vector2(69.33,-54.),0.,20.5)
	await view("north",Vector3(75,2.,-43),Vector3(73,1.4,-60),65.)
	place(0,Vector2(77.6,9.5),.8,20.5)
	await view("shore-night",Vector3(81,1.8,17),Vector3(73,-1.65,10),55.)

func home()->void:
	place(0,Vector2(6.82,17.61),.2)
	await view("front",Vector3(8.45,3.6,22.6),Vector3(8.1,.8,16.5),55.)
	place(3,Vector2(4.15,-4.75),1.35)
	await capture("patch-play")
	await view("garden",Vector3(8.2,5.5,-1.6),Vector3(2.2,.14,-4.6),51.)
	place(1,Vector2(14.55,2.05),.0)
	game.ui.show()
	game.ui.render()
	game.ui.toggle_menu()
	await capture("drawer")
	game.ui.drawer._settings()
	await capture("settings")
	game.ui.toggle_menu()
	game.ui.show_page("家庭厨房")
	await capture("kitchen")
	game.ui.show_page("")
	sim.days.diary.record(sim,"厨房",[0,1],"两只一起烤了草莓蛋糕。")
	sim.days.diary.record(sim,"玩水",[3,4],"一起打了场小水仗。")
	sim.days.diary.decorate(Diary.day(sim),4)
	game.ui.show_page("家庭日记")
	await capture("diary")
	game.ui.show_page("小家的日常")
	await capture("activities")
	game.ui.show_page("小家的日常")
	await capture("everyday")
	game.ui.show_page("出发")
	await capture("map-index")
	game.ui.show_page("伙伴心情")
	await capture("plans")

func push(word:String)->bool:
	for b in game.ui.content.find_children("*","Button",true,false):
		if b.visible and not b.disabled and word in b.text:
			b.pressed.emit()
			return true
	return false

func duet()->void:
	place(1,Vector2(5.6,5.2),0.,15.,3)
	for i in 5:
		sim.people[i].p=sim.PARTY[i]
		sim.people[i].auto=i in [3,4]
		sim.people[i].next_idle=sim.time+100.
	game.ui.show()
	game.art.moments.halt()
	game.ui.render()
	game._update_view()
	verify(sim.days.duet.remember(sim,3,4,"双鼓舞台",1,0,true),"建立真实搭档记录")
	sim.date=26
	for j in 14:game._process(.05)
	verify(sim.days.duet.action=="invite","次日邀请出现")
	await capture("duet-invite")
	game.ui.open_mail("约好了")
	await capture("duet-book")
	verify(push("接上最后一拍"),"按下手帐中的回应按钮")
	for j in 35:game._process(.05)
	verify(sim.days.duet.state=="answered","接拍结算")
	await capture("duet-answer")
	game.ui.open_mail("约好了")
	await capture("duet-kept")

func fishing()->void:
	place(0,Vector2(77.85,9.52),.19,12.)
	game.ui.show()
	game.ui.render()
	game.interact()
	verify(push("米香团"),"抛竿按钮")
	for i in 13:game._process(.06)
	await capture("fishing")
	for i in 99:
		game._process(.05)
		if sim.days.river.biting():break
	verify(sim.days.river.biting(),"浮漂下沉")
	await capture("bite")
	game.interact()
	await capture("catch")
	verify(push("带回厨房"),"带走鱼获")
	verify(push("鱼册"),"打开鱼册")
	await capture("album")
	place(1,Vector2(14.55,2.05),0.)
	var id:int=sim.days.kitchen.cook(sim,sim.days.kitchen.Recipes.recipe("胡萝卜浓汤"))
	verify(id>=0 and sim.days.kitchen.pack(sim,id,0,"兔耳盒",0),"做便当")
	place(0,Vector2(58.,-4.),.0)
	game.ui.show()
	game._update_view()
	game.interact()
	verify(push("铺开薄荷格"),"打开野餐")
	for i in 15:game._process(.05)
	await capture("picnic-menu")
	verify(push("兔耳盒") and push("给 Bobo"),"递给伙伴")
	for i in 21:game._process(.05)
	game.ui.hide()
	await capture("picnic-play")
	await view("picnic-close",Vector3(58.,2.3,.2),Vector3(58.,.38,-4.1),51.)

func rooms()->void:
	var ui=game.ui
	var family=sim.days
	var c=family.craft
	place(1,Vector2(6.,5.),.18)
	ui.show()
	ui.show_page("小家的日常")
	await capture("hub")
	for n in 6:
		verify(c.stamp(n,Vector2i(82+(n%3)*148,82+(n/3)*146),[0,1,3,2,3,4][n],2),"印章"+str(n))
	ui.show_page("手工台")
	await capture("craft")
	var id:int=c.finish(sim)
	verify(id>=0 and c.display(sim,id,1),"展架")
	place(2,Vector2(14.87,4.4),-1.55)
	await view("shelf",Vector3(13.28,6.63,4.6),Vector3(15.76,6.8,4.35),44.)
	place(1,Vector2(5.45,5.12),.25)
	var sofa=family.furniture
	verify(sofa.try_place(0,0,0) and sofa.commit(),"布置沙发")
	ui.show()
	ui.show_page("家居布置")
	await capture("furniture")
	ui.show_page("")
	verify(sofa.sit(sim,true),"五只休息")
	for i in 108:sim.update(.06,Vector2.ZERO,true)
	for i in 5:verify(sofa.seated(sim,i)>=0,"落座 "+sim.HEROES[i])
	ui.hide()
	game._update_view()
	await capture("sofa-play")
	await view("sofa",Vector3(2.42,3.05,13.04),Vector3(2.42,1.48,10.42),63.)
	sim.days.diary.record(sim,"合奏",[0,1],"一起敲响最后一拍。")
	verify(family.mail.order(sim,1),"订货")
	sim.date=26
	place(1,Vector2(11.13,12.72),.17)
	ui.show()
	ui.show_page("家门信箱")
	await capture("mail")
	verify(push("Bobo") and push("拆信"),"拆信")
	await capture("letter")
	ui.show_page("共同回忆")
	await capture("memories")

func market()->void:
	var m=sim.days.market
	sim.date=26
	place(0,m.landing(1),.16)
	verify(m.travel(sim,1),"选择摊车")
	for n in 3:sim.update(.06,Vector2.ZERO,true)
	verify(m.spot(sim)==1,"周末集市位置")
	game.ui.show()
	game.interact()
	game._update_view()
	await capture("cart-menu")
	verify(game.ui.page=="周末集市","周末集市入口")
	game.ui.show_page("")
	verify(m.open_stall(sim,1,1,0,1,0),"开摊")
	for item in m.goods(sim):
		verify(m.list_good(sim,item.key,item.suggested),"上架 "+item.label)
	verify(m.greet(sim),"招呼顾客")
	game._update_view()
	game.ui.hide()
	await capture("cart-play")
	await view("counter",Vector3(-14.,3.32,-40.2),Vector3(-16.7,1.,-45.7),45.)
	game.ui.show()
	game.interact()
	game._update_view()
	await capture("prices")
	sim.minutes=17.*60.
	m.update(sim,.1)
	verify(m.cart==-1,"自动收摊")
	place(0,m.landing(1),.2,20.)
	await view("back-night",Vector3(-14.,3.32,-40.2),Vector3(-16.7,1.,-45.7),45.)

func press_exact(word:String)->bool:
	for b in game.ui.content.find_children("*","Button",true,false):
		if not b.is_queued_for_deletion() and b.visible and not b.disabled and b.text==word:
			b.pressed.emit()
			await process_frame
			return true
	verify(false,"按钮 "+word)
	return false

func press_contains(word:String)->bool:
	for b in game.ui.content.find_children("*","Button",true,false):
		if not b.is_queued_for_deletion() and b.visible and not b.disabled and word in b.text:
			b.pressed.emit()
			await process_frame
			return true
	if word=="手记与饭盒":
		print("PRESS_DIAG page=",game.ui.page," screen=",game.ui.kitchen_menu.screen," drawer=",game.ui.kitchen_menu.drawer," selected=",game.ui.game.sim.selected)
		for b in game.ui.content.find_children("*","Button",true,false):
			if not b.is_queued_for_deletion() and b.visible:print("PRESS_BUTTON ",b.text)
	verify(false,"按钮包含 "+word)
	return false

func place_control_visible(target:Control,sc:ScrollContainer)->bool:
	var bar:=sc.get_v_scroll_bar()
	var top:int=clampi(roundi(target.get_global_rect().position.y-sc.get_global_rect().position.y+float(sc.scroll_vertical)-16.),0,roundi(bar.max_value-bar.page))
	if sc.scroll_vertical!=top:sc.scroll_vertical=top
	await settle_ui(4)
	var safe:=recipe_visible_rect(target,sc)
	return safe.size.x>8. and safe.size.y>8.

func click_control(target:Control,item:String,auto_scroll:=true)->bool:
	if target==null:
		verify(false,"真实点击目标 "+item)
		return false
	var sc:ScrollContainer=game.ui.content.get_parent() as ScrollContainer
	if sc==null:
		verify(false,"真实点击滚动容器 "+item)
		return false
	var visible:bool=false
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		verify(false,"真实点击目标已释放 "+item)
		return false
	if not auto_scroll or game.ui.content.find_child("CraftPaper",true,false)!=null:
		visible=await place_control_visible(target,sc)
	else:
		visible=await scroll_recipe_last(target,sc,item)
	var safe:=recipe_visible_rect(target,sc)
	if not visible or safe.size.x<=8. or safe.size.y<=8.:
		print("CLICK_BLOCK_DIAG ",item," visible=",visible," target=",target.get_global_rect()," safe=",safe," sc=",sc.get_global_rect()," scroll=",sc.scroll_vertical," header=",game.ui.badge.get_parent().get_global_rect())
		await capture("click-blocked-"+item.replace(" ","_").replace("/","_"))
		verify(false,"真实点击可见 "+item)
		return false
	var point:=safe.get_center()
	if game.ui.phone:
		var down:=InputEventScreenTouch.new()
		down.index=8
		down.position=point
		down.pressed=true
		root.push_input(down,true)
		await settle_ui(3)
		var up:=InputEventScreenTouch.new()
		up.index=8
		up.position=point
		up.pressed=false
		root.push_input(up,true)
	else:
		var down:=InputEventMouseButton.new()
		down.button_index=MOUSE_BUTTON_LEFT
		down.button_mask=MOUSE_BUTTON_MASK_LEFT
		down.position=point
		down.global_position=point
		down.pressed=true
		root.push_input(down,true)
		await settle_ui(3)
		var up:=InputEventMouseButton.new()
		up.button_index=MOUSE_BUTTON_LEFT
		up.position=point
		up.global_position=point
		up.pressed=false
		root.push_input(up,true)
	await settle_ui(4)
	return true

func press_real_exact(word:String)->bool:
	var b:=button_exact(word)
	if b==null:
		verify(false,"真实按钮 "+word)
		return false
	verify(b.is_visible_in_tree() and not b.disabled,"真实按钮可按 "+word)
	return await click_control(b,"触摸 "+word)

func press_real_contains(word:String)->bool:
	var b:=button_contains(word)
	if b==null:
		verify(false,"真实按钮包含 "+word)
		return false
	verify(b.is_visible_in_tree() and not b.disabled,"真实按钮可按 "+word)
	return await click_control(b,"触摸 "+word)

func button_exact(word:String)->Button:
	for b in game.ui.content.find_children("*","Button",true,false):
		if not b.is_queued_for_deletion() and b.visible and not b.disabled and b.text==word:return b
	return null


func button_any_exact(word:String)->Button:
	for b in game.ui.content.find_children("*","Button",true,false):
		if not b.is_queued_for_deletion() and b.visible and b.text==word:return b
	return null


func press_real_unique_exact(word:String)->bool:
	var matches:Array=[]
	for b in game.ui.content.find_children("*","Button",true,false):
		if not b.is_queued_for_deletion() and b.visible and b.text==word:matches.append(b)
	verify(matches.size()==1,"唯一可见按钮 "+word+" count="+str(matches.size()))
	if matches.size()!=1:return false
	var button:Button=matches[0]
	verify(not button.disabled,"真实按钮可按 "+word)
	return await click_control(button,"触摸唯一 "+word)


func button_contains(word:String)->Button:
	for b in game.ui.content.find_children("*","Button",true,false):
		if not b.is_queued_for_deletion() and b.visible and not b.disabled and word in b.text:return b
	return null

func market_goods_text(row:Dictionary)->String:
	var shown:String=row.get("label","")
	if shown.length()>13:
		shown=shown.left(8)+"…"+shown.right(4) if row.get("kind","")=="蛋糕" else shown.left(12)+"…"
	if row.get("source","")!="g":shown+="  #%d"%(int(row.get("id",-1))+1)
	return "%s    ×%d"%[shown,int(row.get("remaining",0))]

func market_goods_button(row:Dictionary)->Button:
	return button_exact(market_goods_text(row))

func press_real_market_goods(row:Dictionary,tag:String)->bool:
	var b:=market_goods_button(row)
	if b==null:
		verify(false,"真实按钮 "+tag)
		return false
	verify(b.is_visible_in_tree() and not b.disabled,"真实按钮可按 "+tag)
	return await click_control(b,"触摸 "+tag)

func label_exact(word:String)->Label:
	for node in game.ui.content.find_children("*","Label",true,false):
		var label:Label=node
		if not label.is_queued_for_deletion() and label.visible and label.text==word:return label
	return null

func assert_complete_label(label:Label,tag:String)->void:
	verify(label!=null and label.is_visible_in_tree(),tag+" 存在且可见")
	if label==null or not label.is_visible_in_tree():return
	var font:Font=label.get_theme_font("font")
	var font_size:int=label.get_theme_font_size("font_size")
	if label.autowrap_mode==TextServer.AUTOWRAP_OFF:
		var needed:Vector2=font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
		verify(needed.x<=label.size.x+2.,tag+" 完整单行显示")
	else:
		var needed:Vector2=font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,label.size.x,font_size)
		verify(needed.y<=label.size.y+2.,tag+" 完整换行显示")

func label_text_rect(label:Label)->Rect2:
	var font:Font=label.get_theme_font("font")
	var font_size:int=label.get_theme_font_size("font_size")
	var needed:Vector2=font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
	var used:Vector2=Vector2(minf(needed.x,label.size.x),minf(needed.y,label.size.y))
	var offset:Vector2=label.size-used
	if label.horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER:offset.x*=.5
	elif label.horizontal_alignment==HORIZONTAL_ALIGNMENT_RIGHT:offset.x=0.
	else:offset.x=0.
	if label.vertical_alignment==VERTICAL_ALIGNMENT_CENTER:offset.y*=.5
	elif label.vertical_alignment==VERTICAL_ALIGNMENT_BOTTOM:offset.y=0.
	else:offset.y=0.
	return Rect2(label.get_global_rect().position+offset,used)

func audit_ui(tag:String)->void:
	var ui=game.ui
	await process_frame
	var sc:=ui.content.get_parent() as ScrollContainer
	verify(sc!=null and sc.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,tag+" 禁止横向滚动")
	if sc==null:return
	verify(ui.content.get_combined_minimum_size().x<=sc.size.x+2.,tag+" 版心无横向溢出")
	verify(ui.badge.get_combined_minimum_size().x<=ui.badge.size.x+2.,tag+" 标题完整")
	var row:Control=ui.badge.get_parent()
	var marks:Array=[]
	verify(row!=null,tag+" 标题行")
	if row!=null:
		if is_instance_valid(ui.daily.back) and ui.daily.back.is_visible_in_tree():marks.append(ui.daily.back)
		if ui.badge.is_visible_in_tree():marks.append(ui.badge)
		for child in row.get_children():
			var control:Control=child
			if is_instance_valid(control) and control.is_visible_in_tree() and control.name in ["Close","Remind"]:marks.append(control)
		for i in marks.size():
			for j in range(i+1,marks.size()):
				var overlap:Rect2=marks[i].get_global_rect().intersection(marks[j].get_global_rect())
				verify(overlap.size.x<=2. or overlap.size.y<=2.,tag+" 标题控件不重叠")
	var view:=sc.get_global_rect()
	for node in ui.content.find_children("*","Control",true,false):
		var control:Control=node
		if not is_instance_valid(control) or not control.is_visible_in_tree():continue
		var rect:=control.get_global_rect()
		if rect.size.x<=1. or rect.size.y<=1.:continue
		verify(rect.position.x>=view.position.x-2. and rect.end.x<=view.end.x+2.,tag+" 控件不出横向视口 "+control.name)
		var text:=""
		if control is Label or control is Button or control is LineEdit:text=control.text
		if text!="":
			verify(control.get_combined_minimum_size().x<=control.size.x+2.,tag+" 横向不截断 "+text.left(24))
			if control is Label and control.autowrap_mode!=TextServer.AUTOWRAP_OFF:
				var font:Font=control.get_theme_font("font")
				var size:int=control.get_theme_font_size("font_size")
				var needed:Vector2=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,control.size.x,size)
				verify(needed.y<=control.size.y+2.,tag+" 换行完整 "+text.left(24))
		for title_control:Control in marks:
			var cover:Rect2=rect.intersection(title_control.get_global_rect())
			if view.encloses(rect):verify(cover.size.x<=2. or cover.size.y<=2.,tag+" 内容不盖标题 "+control.name)

func shot_ui(label:String)->void:
	await audit_ui(label)
	await capture(label)


func click_header_control(target:Control,item:String)->bool:
	if target==null or not is_instance_valid(target) or target.is_queued_for_deletion():
		verify(false,"页头点击目标 "+item)
		return false
	verify(target.visible and not target.disabled,"页头按钮可按 "+item)
	var rect:=target.get_global_rect().grow(-8.)
	verify(rect.size.x>8. and rect.size.y>8.,"页头按钮完整可见 "+item)
	if rect.size.x<=8. or rect.size.y<=8.:return false
	var point:=rect.get_center()
	if game.ui.phone:
		var down:=InputEventScreenTouch.new()
		down.index=7
		down.position=point
		down.pressed=true
		root.push_input(down,true)
		await settle_ui(3)
		var up:=InputEventScreenTouch.new()
		up.index=7
		up.position=point
		up.pressed=false
		root.push_input(up,true)
	else:
		var down:=InputEventMouseButton.new()
		down.button_index=MOUSE_BUTTON_LEFT
		down.button_mask=MOUSE_BUTTON_MASK_LEFT
		down.position=point
		down.global_position=point
		down.pressed=true
		root.push_input(down,true)
		await settle_ui(3)
		var up:=InputEventMouseButton.new()
		up.button_index=MOUSE_BUTTON_LEFT
		up.position=point
		up.global_position=point
		up.pressed=false
		root.push_input(up,true)
	await settle_ui(5)
	return true


func settle_ui(count:=3)->void:
	for i in count:await process_frame

func recipe_visible_rect(target:Control,sc:ScrollContainer)->Rect2:
	if target==null or not is_instance_valid(target) or target.is_queued_for_deletion():return Rect2()
	var rect:=target.get_global_rect().intersection(sc.get_global_rect())
	var top:=maxf(sc.get_global_rect().position.y+8.,game.ui.badge.get_parent().get_global_rect().end.y+8.)
	var bottom:=sc.get_global_rect().end.y-8.
	if rect.position.y<top:rect.position.y=top
	if rect.end.y>bottom:rect.end.y=bottom
	if rect.end.y<=rect.position.y:return Rect2()
	return rect.grow(-8.)

func drag_once(sc:ScrollContainer,pixels:int)->void:
	var view:=sc.get_global_rect()
	var top:=maxf(view.position.y+48.,game.ui.badge.get_parent().get_global_rect().end.y+24.)
	# 裱花画布等交互画布会接管盘中手势。滚动改从版心边缘的空白处起手。
	var point:=Vector2(view.position.x+18.,top+72.)
	var down:=InputEventScreenTouch.new()
	down.index=9
	down.position=point
	down.pressed=true
	root.push_input(down,true)
	await settle_ui(2)
	var steps:=maxi(1,ceili(float(absi(pixels))/18.))
	var step:Vector2=Vector2(0,float(pixels)/float(steps))
	for i in steps:
		var drag:=InputEventScreenDrag.new()
		drag.index=9
		drag.position=point+step*float(i+1)
		drag.relative=step
		root.push_input(drag,true)
		await settle_ui(2)
	var up:=InputEventScreenTouch.new()
	up.index=9
	up.position=point+step*float(steps)
	up.pressed=false
	root.push_input(up,true)
	await settle_ui(5)

func scroll_recipe_last(target:Control,sc:ScrollContainer,item:String)->bool:
	if target==null or not is_instance_valid(target) or target.is_queued_for_deletion():
		print("SCROLL_STALE ",item)
		return false
	var bar:=sc.get_v_scroll_bar()
	var before:int=sc.scroll_vertical
	var target_top:float=target.get_global_rect().position.y-sc.get_global_rect().position.y+float(sc.scroll_vertical)
	var desired:int=clampi(roundi(target_top+target.size.y-sc.size.y+16.),0,roundi(bar.max_value-bar.page))
	if game.ui.phone and desired!=sc.scroll_vertical:
		var distance:=sc.scroll_vertical-desired
		await drag_once(sc,signi(distance)*maxi(absi(distance),112))
		distance=sc.scroll_vertical-desired
		if absi(distance)>8:await drag_once(sc,distance)
	else:
		sc.scroll_vertical=desired
	await settle_ui(4)
	var safe:=recipe_visible_rect(target,sc)
	print("SCROLL ",item," mode=",("touch" if game.ui.phone else "desktop")," before=",before," after=",sc.scroll_vertical," wanted=",desired," max=",roundi(bar.max_value-bar.page)," visible=",safe.size)
	return safe.size.x>8. and safe.size.y>8.


func tap_visible(target:Button,item:String)->bool:
	if target==null:return false
	var sc:ScrollContainer=game.ui.content.get_parent() as ScrollContainer
	if sc==null:return false
	var visible:bool=await scroll_recipe_last(target,sc,item)
	var safe:=recipe_visible_rect(target,sc)
	if not visible or safe.size.x<=8. or safe.size.y<=8.:
		print("TAP_DIAG ",item," visible=",visible," safe=",safe)
		return false
	var point:=safe.get_center()
	var down:=InputEventScreenTouch.new()
	down.index=8
	down.position=point
	down.pressed=true
	root.push_input(down,true)
	await settle_ui(3)
	var up:=InputEventScreenTouch.new()
	up.index=8
	up.position=point
	up.pressed=false
	root.push_input(up,true)
	await settle_ui(4)
	return true

func open_from(source:String,word:String,label:String,expected:String,tab:="")->void:
	game.ui.preview=-1
	if game.ui.page!=source:
		game.ui.show_page(source)
	else:
		game.ui.daily.trail.clear()
	if tab!="":
		if source=="生活":game.ui.daily.life_tab=tab
		elif source=="小家的日常":game.ui.daily.home_tab=tab
		game.ui.rebuild()
		await process_frame
	if not await press_exact(word):return
	await settle_ui(3)
	verify(game.ui.page==expected,label+" 对应页")
	verify(game.ui.daily.back.is_visible_in_tree(),label+" 圆形返回钮")
	await shot_ui(label)
	game.ui.daily.back.pressed.emit()
	await settle_ui(3)
	verify(game.ui.page==source,label+" 返回 "+source)


func label_contains(word:String)->Label:
	for node in game.ui.content.find_children("*","Label",true,false):
		var label:Label=node
		if not label.is_queued_for_deletion() and label.visible and label.text.contains(word):return label
	return null


func disabled_button_contains(word:String)->Button:
	for node in game.ui.content.find_children("*","Button",true,false):
		var button:Button=node
		if not button.is_queued_for_deletion() and button.visible and button.disabled and button.text.contains(word):return button
	return null

func check_stock_icon(b:Button,item:String,plan_icon:bool,tag:String)->void:
	var icon:Control=b.find_child("StockIcon",true,false) as Control
	verify(icon!=null and icon.visible and icon.is_visible_in_tree(),tag+" 图标存在可见")
	if icon==null or not icon.is_visible_in_tree():return
	var script:Script=icon.get_script()
	verify(script!=null,tag+" 图标有脚本")
	if script!=null:
		var expected_file:="kitchen_print.gd" if plan_icon else "kitchen_ingredients.gd"
		verify(script.resource_path.ends_with(expected_file),tag+" 使用"+expected_file)
	if not plan_icon:verify(str(icon.get("icon_item"))==item,tag+" 图标对应食材")
	var expected:float=(71. if game.ui.phone else 56.) if plan_icon else (54. if game.ui.phone else 41.)
	verify(absf(icon.size.x-expected)<.5 and absf(icon.size.y-expected)<.5,tag+" 图标保持紧凑尺寸 "+str(icon.size))
	verify(icon.mouse_filter==Control.MOUSE_FILTER_IGNORE,tag+" 图标不截获点击")
	var icon_rect:=icon.get_global_rect()
	var button_rect:=b.get_global_rect()
	verify(button_rect.encloses(icon_rect),tag+" 图标不出按钮")
	var font:Font=b.get_theme_font("font")
	var font_size:int=b.get_theme_font_size("font_size")
	var text_width:float=font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	verify(text_width+icon.size.x+26.<=b.size.x,tag+" 图标不挤文字 "+b.text)


func diary_line_count(day:int)->int:
	var page:Dictionary=sim.days.diary.pages.get(day,{})
	return page.get("lines",[]).size()


func key_press(key:Key)->void:
	var down:=InputEventKey.new()
	down.keycode=key
	down.physical_keycode=key
	down.pressed=true
	root.push_input(down,true)
	await settle_ui(3)
	var up:=InputEventKey.new()
	up.keycode=key
	up.physical_keycode=key
	up.pressed=false
	root.push_input(up,true)
	await settle_ui(3)


func duplicate_pressed(b:Button,item:String)->void:
	verify(b!=null and is_instance_valid(b),"重复输入控件 "+item)
	if b==null or not is_instance_valid(b):return
	# 第一次已在真实点击后成交；这里把同一控件的同一条 pressed 信号立即重复一次，
	# 对应玩家双击/事件重复时处理函数必须靠空票据挡住第二次。
	b.pressed.emit()
	b.pressed.emit()
	await settle_ui(5)


func open_market_from_hub(tag:String)->bool:
	var ui=game.ui
	ui.show_page("小家的日常")
	ui.daily.home_tab="街坊"
	ui.rebuild()
	await settle_ui(4)
	verify(ui.page=="小家的日常",tag+" 回到街坊页")
	if not await press_real_exact("周末集市"):return false
	await settle_ui(5)
	verify(ui.page=="周末集市",tag+" 进入周末集市")
	return ui.page=="周末集市"


func visible_scroll_button(word:String,tag:String)->bool:
	var b:=button_contains(word)
	verify(b!=null,tag+" 入口存在 "+word)
	if b==null:return false
	var sc:=game.ui.content.get_parent() as ScrollContainer
	verify(sc!=null,tag+" 滚动容器 "+word)
	if sc==null:return false
	var reached:bool=await scroll_recipe_last(b,sc,tag+"/"+word)
	var safe:=recipe_visible_rect(b,sc)
	verify(b.visible and not b.disabled,tag+" 入口可按 "+word)
	verify(reached and safe.size.x>8. and safe.size.y>8.,tag+" 入口完整可见可按 "+word)
	return reached and safe.size.x>8. and safe.size.y>8.


func short_screen_check()->void:
	var ui=game.ui
	root.size=Vector2i(1280,700)
	await settle_ui(8)
	verify(root.size==Vector2i(1280,700),"D4 矮横屏实际尺寸 "+str(root.size))
	place(0,MarketCard.landing(0),.16)
	ui.show()
	ui.render()
	ui.show_page("周末集市")
	await settle_ui(6)
	verify(ui.page=="周末集市","D4 矮屏市场页")
	await shot_ui("d4-short-market")
	await visible_scroll_button("回到生活","D4矮屏市场")
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	ui.show_page("家庭厨房")
	await settle_ui(6)
	verify(ui.page=="家庭厨房","D4 矮屏厨房页")
	verify(ui.kitchen_menu.screen=="首页","D4 矮屏厨房先回首页")
	await shot_ui("d4-short-kitchen")
	await visible_scroll_button("回到生活","D4矮屏厨房")
	await visible_scroll_button("按分类找菜","D4矮屏厨房")


func market_card_review()->void:
	var ui=game.ui
	var m=sim.days.market
	var book=sim.days.kitchen
	verify(sim.year==2026 and sim.month==12,"D4 从隔离年底开始")
	sim.date=26
	sim.minutes=10.*60.
	var ui_day:int=MarketCard.date(sim)
	sim.select(0)
	place(0,MarketCard.landing(0),.16)
	ui.show()
	ui.render()
	verify(m.regulars.is_empty() and m.recipe_cards.is_empty(),"D4 熟客与手抄卡从空档开始")
	# 隔离档的初始两根胡萝卜是唯一潜在货源。按真实厨房结果做成一锅汤并装盒，
	# 使“空库存”代表只剩随身便当，而不是隐性蔬果仍可开摊。
	while sim.bag.kitchen_stock(0,"牛奶")<1:
		verify(sim.bag.buy(0,"牛奶",""),"D4隔离备货 牛奶 "+sim.bag.error)
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	var packed_soup:int=book.cook(sim,book.Recipes.recipe("胡萝卜浓汤"))
	verify(packed_soup>=0,"D4 初始汤真实做好 "+book.error)
	if packed_soup>=0:
		verify(book.pack(sim,packed_soup,0,"兔耳盒",0),"初始汤真实装成便当")
	verify(m.goods(sim).is_empty(),"只剩汤便当时集市空库存")
	place(0,MarketCard.landing(0),.16)
	ui.show()
	ui.render()
	verify(await open_market_from_hub("D4空摊"),"空摊从真实街坊入口进入")
	verify(label_contains("还没备货。画一笔或盖个章，完成后选「交给周末集市」就能摆摊。")!=null,"空摊给玩家备货提示")
	verify(button_contains("去手工台画张明信片")!=null,"空摊页有手工补货入口")
	verify(disabled_button_contains("开摊")==null,"空摊不再显示禁用开摊按钮")
	await shot_ui("d4-market-empty")
	if await press_real_exact("回到生活"):
		await settle_ui(4)
		verify(ui.page=="生活","空摊返回生活")
		verify(button_exact("家庭厨房")!=null,"生活页有备货厨房入口")
		await shot_ui("d4-stock-entry-life")

	# 建立可重复的隔离基线：一锅已做好的胡萝卜浓汤加四样蔬果，保证摆货超过一页。
	sim.bag.money=maxi(sim.bag.money,320)
	for need:Dictionary in [{"胡萝卜":5},{"牛奶":1},{"苹果":2},{"草莓":2},{"茶叶":2}]:
		for item:String in need:
			while sim.bag.kitchen_stock(0,item)<int(need[item]):
				verify(sim.bag.buy(0,item,""),"D4隔离备货 "+item+" "+sim.bag.error)
				if sim.bag.error!="":break
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	var soup:int=book.cook(sim,book.Recipes.recipe("胡萝卜浓汤"))
	verify(soup>=0,"D4 基线浓汤真实做好 "+book.error)
	place(0,MarketCard.landing(0),.16)
	ui.show()
	ui.render()
	verify(m.goods(sim).size()>=5,"D4 摆货页超过一页")
	var mm=ui.market_menu
	var soup_row:Dictionary={}
	for offer:Dictionary in m.goods(sim):
		if offer.source=="k" and offer.flavor=="胡萝卜浓汤":
			soup_row=offer
			break
	verify(not soup_row.is_empty() and soup_row.remaining==1 and soup_row.key.begins_with("k:"),"动态定位真实浓汤库存")

	verify(await open_market_from_hub("D4有货"),"有货摊从真实街坊入口进入")
	verify(await press_real_contains("开摊"),"真实开摊")
	await settle_ui(5)
	verify(m.cart>=0 and m.shelf.is_empty(),"开摊后进入摆货")
	await shot_ui("d4-price-list-page1")
	verify(button_exact("下一页")!=null,"五件货出现翻页")
	verify(await press_real_exact("下一页"),"真实翻到摆货第二页")
	await settle_ui(5)
	verify(mm._sheet==1,"翻页状态真实变化")
	await shot_ui("d4-price-list-page2")
	verify(await press_real_exact("上一页"),"真实翻回摆货第一页")
	await settle_ui(5)
	verify(mm._sheet==0,"翻页返回第一页")
	verify(await press_real_market_goods(soup_row,"动态浓汤选择"),"真实选择浓汤")
	await settle_ui(4)
	verify(mm._key.begins_with("k:"),"首次选中手帐成菜")
	await shot_ui("d4-price-soup-selected")
	verify(await press_real_contains("返回挑货"),"取消标价返回挑货")
	await settle_ui(4)
	verify(mm._editor and mm._key=="" and m.shelf.is_empty(),"取消标价后仍可重选")

	verify(await press_real_market_goods(soup_row,"动态浓汤重选"),"真实选择浓汤")
	await settle_ui(4)
	verify(mm._key.begins_with("k:"),"选中手帐成菜")
	await shot_ui("d4-price-soup")
	verify(await press_real_contains("建议价"),"真实选择建议价")
	verify(await press_real_contains("挂价签"),"真实挂价签")
	await settle_ui(5)
	verify(m.shelf.size()==1 and not mm._editor,"挂价后回接客页")
	verify(m.customer().guest=="阿栗","第一个集市日轮到阿栗")
	await shot_ui("d4-counter-aliku")
	verify(await press_real_exact("招呼 阿栗"),"真实招呼阿栗")
	await settle_ui(4)
	await shot_ui("d4-aliku-choice")

	var soup_before:int=book.left(soup)
	verify(await press_real_contains("打包一份"),"真实打包")
	await settle_ui(4)
	verify(m.ticket!="","打包产生待结账订单")
	await shot_ui("d4-pack-cancel-page")
	verify(await press_real_contains("先放回，重新选"),"真实取消打包")
	await settle_ui(5)
	verify(m.ticket=="" and m.sold==0 and book.left(soup)==soup_before,"取消打包不扣货不记账")
	await shot_ui("d4-after-pack-cancel")
	verify(await press_real_contains("打包一份"),"重新真实打包")
	await settle_ui(4)

	var due:int=m.change_due()
	var checkout:=button_exact("找 %d 枚"%due)
	verify(checkout!=null,"正确找零按钮存在")
	var before_money:int=sim.bag.money
	var before_sold:int=m.sold
	var before_left:int=book.left(soup)
	var before_lines:int=diary_line_count(ui_day)
	if checkout!=null:
		var focused_before:Control=root.gui_get_focus_owner()
		verify(focused_before==null,"找零页没有初始键盘焦点")
		var focusable:=0
		for node in ui.content.find_children("*","Button",true,false):
			var b:Button=node
			if b.focus_mode!=Control.FOCUS_NONE:focusable+=1
		verify(focusable==0,"市场接客页按钮不参与键盘焦点")
		await key_press(KEY_ENTER)
		verify(ui.page=="周末集市","Enter检查保持页面")
		verify(m.sold==before_sold and m.revenue==0 and sim.bag.money==before_money,"键盘Enter不会误结算")
		verify(button_exact("找 %d 枚"%due)!=null,"Enter后正确找零仍可点")
		await shot_ui("d4-keyboard-enter")
		# 同一 Button 的 pressed 连发，验证生产端用 ticket/turn 幂等挡住重复入账。
		var pay:Button=button_exact("找 %d 枚"%due)
		await duplicate_pressed(pay,"正确找零")
		verify(m.sold==1 and m.revenue==14 and sim.bag.money==before_money+14,"双重输入只记一笔账款")
		verify(book.left(soup)==before_left-1,"双重输入只扣一份成菜")
		verify(diary_line_count(ui_day)==before_lines+1,"双重输入只记一行集市日记")
		verify(m.regulars.get("阿栗","")=="胡萝卜浓汤" and m.recipe_cards.is_empty(),"首买只记口味不发卡")
		verify(m.turn==1 and m.ticket=="","成交后订单清空")
		await shot_ui("d4-after-sale-next")

	verify(await press_real_contains("账本与收摊"),"打开当日账本")
	await settle_ui(4)
	await shot_ui("d4-day26-ledger")
	verify(await press_real_contains("收摊"),"真实收摊")
	await settle_ui(5)
	verify(m.cart==-1,"摊位真实收起")

	sim.date=27
	sim.minutes=10.*60.
	for need:Dictionary in [{"胡萝卜":2},{"牛奶":1}]:
		for item:String in need:
			while sim.bag.kitchen_stock(0,item)<int(need[item]):
				verify(sim.bag.buy(0,item,""),"D4次日备货 "+item+" "+sim.bag.error)
				if sim.bag.error!="":break
	place(0,MarketCard.landing(1),.16)
	ui.show()
	ui.render()
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	var soup27:int=book.cook(sim,book.Recipes.recipe("胡萝卜浓汤"))
	verify(soup27>=0,"D4复购浓汤真实做好 "+book.error)
	place(0,MarketCard.landing(1),.16)
	ui.show()
	ui.render()
	verify(await open_market_from_hub("D4次日"),"次日从真实街坊入口进入")
	verify(await press_real_contains("开摊"),"次日真实开摊")
	await settle_ui(4)
	var repeat_soup:Dictionary={}
	for offer:Dictionary in m.goods(sim):
		if offer.source=="k" and offer.flavor=="胡萝卜浓汤":
			repeat_soup=offer
			break
	verify(not repeat_soup.is_empty(),"次日动态定位复购浓汤")
	verify(await press_real_market_goods(repeat_soup,"次日动态浓汤选择"),"次日真实选择浓汤")
	await settle_ui(4)
	verify(await press_real_contains("建议价"),"次日建议价")
	verify(await press_real_contains("挂价签"),"次日挂价签")
	await settle_ui(5)
	verify(m.customer().guest=="小枫","日期换单后首客变为小枫")
	await shot_ui("d4-day27-first-guest")
	verify(await press_real_exact("招呼 小枫"),"招呼次日首客")
	await settle_ui(4)
	verify(await press_real_contains("这次不买，送客"),"真实送客")
	await settle_ui(5)
	verify(m.customer().guest=="花卷","同日换单后下一客变化")
	await shot_ui("d4-day27-rotated-guest")
	for i in 4:
		verify(await press_real_contains("招呼 "),"让过中间客 %d"%i)
		await settle_ui(3)
		verify(await press_real_contains("这次不买，送客"),"送客 %d"%i)
		await settle_ui(4)
	verify(m.customer().guest=="阿栗","次日第六组轮到阿栗")
	await shot_ui("d4-day27-aliku-return")
	verify(await press_real_exact("招呼 阿栗"),"招呼阿栗复购")
	await settle_ui(4)
	verify(await press_real_contains("打包一份"),"复购真实打包")
	await settle_ui(4)
	var repeat_due:int=m.change_due()
	verify(await press_real_exact("找 %d 枚"%repeat_due),"复购真实正确找零")
	await settle_ui(5)
	verify(m.recipe_cards.get("阿栗",-1)==20261227,"复购后阿栗送来手抄卡")
	verify(book.left(soup27)==0,"复购真实扣一份浓汤")
	await shot_ui("d4-day27-card-granted")
	verify(await press_real_contains("账本与收摊"),"次日打开账本")
	verify(await press_real_contains("收摊"),"次日真实收摊")
	await settle_ui(5)
	verify(await open_market_from_hub("D4次日熟客簿"),"复购后重进集市")
	verify(await press_real_contains("熟客上次买了什么"),"打开熟客簿")
	await settle_ui(4)
	verify(label_contains("送过「松子南瓜粥」")!=null,"熟客簿显示手抄卡")
	await shot_ui("d4-day27-regular-book")
	verify(await press_real_contains("收起熟客簿"),"真实收起熟客簿")
	await settle_ui(4)

	# 从生活页真实进入厨房，再从厨房首页走到熟客手抄卡。
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	ui.show_page("生活")
	ui.daily.life_tab="今天"
	ui.rebuild()
	await settle_ui(4)
	verify(await press_real_exact("家庭厨房"),"从生活真实进入厨房")
	await settle_ui(5)
	verify(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="首页","厨房首页路径")
	var recommend:String=ui.kitchen_menu._recommend()
	verify(await press_real_contains("看看做法"),"先建立一份普通草稿")
	await settle_ui(5)
	verify(ui.kitchen_menu.pending,"普通食谱草稿待确认")
	await shot_ui("d4-kitchen-pending")
	verify(await press_real_contains("返回厨房首页"),"普通草稿返回首页")
	await settle_ui(4)
	verify(await press_real_contains("按分类找菜"),"真实打开食谱分类")
	await settle_ui(4)
	verify(await press_real_exact("集市食谱"),"真实打开集市食谱列表")
	await settle_ui(4)
	verify(ui.kitchen_menu.screen=="集市食谱","进入熟客手抄卡列表")
	await shot_ui("d4-card-list")
	verify(await press_real_exact("松子南瓜粥"),"真实打开阿栗手抄卡")
	await settle_ui(5)
	verify(ui.kitchen_menu.screen=="集市食谱" and ui.kitchen_menu.market_guest=="阿栗","手抄卡详情对应阿栗")
	verify(label_contains("南瓜煮到快认不出样子")!=null,"手抄方原文可见")
	verify(label_contains("煮汤   ·   慢炖   ·   暖锅杂烩粥")!=null,"手抄方实际成菜可见")
	await shot_ui("d4-card-detail-pending")
	var replace:=button_contains("换掉厨房里的草稿")
	verify(replace!=null,"有草稿时显示换卡入口")
	if replace!=null:
		verify(await press_real_exact("展开  换掉厨房里的草稿"),"展开换卡抽屉")
		await settle_ui(4)
		verify(ui.kitchen_menu.drawer=="改用手抄方","换卡抽屉真实展开")
		await shot_ui("d4-card-replace-open")
		verify(await press_real_exact("收起  换掉厨房里的草稿"),"收起换卡抽屉")
		await settle_ui(4)
		verify(ui.kitchen_menu.drawer=="" and button_exact("收起原草稿，按这张做")==null,"换卡抽屉可取消")
		await shot_ui("d4-card-replace-cancelled")
		verify(await press_real_exact("展开  换掉厨房里的草稿"),"再次展开换卡抽屉")
		await settle_ui(4)
		verify(await press_real_exact("收起原草稿，按这张做"),"确认把手抄方带入厨房")
		await settle_ui(5)
	verify(ui.kitchen_menu.screen=="料理台","手抄卡进入料理台")
	var card_plan:Dictionary=m.card_plan("阿栗")
	verify(ui.kitchen_menu.draft==card_plan,"料理台草稿等于手抄方")
	verify(ui.kitchen_menu.origin=="集市食谱","料理台保留手抄卡来源")
	await shot_ui("d4-card-worktop")
	var stock_before:Dictionary=sim.bag.dump()
	var entries_before:int=book.entries.size()
	await shot_ui("d4-card-no-deduction")
	verify(sim.bag.dump()==stock_before and book.entries.size()==entries_before,"查看/带入厨房不扣库存不加成品")
	verify(await press_real_contains("回到集市食谱"),"料理台返回手抄卡列表")
	await settle_ui(4)
	verify(ui.kitchen_menu.screen=="集市食谱" and ui.kitchen_menu.market_guest=="阿栗","料理台先返回当前手抄卡")
	await shot_ui("d4-card-detail-return")
	verify(await press_real_contains("翻翻其他集市食谱"),"从当前手抄卡翻回列表")
	await settle_ui(4)
	verify(ui.kitchen_menu.screen=="集市食谱" and ui.kitchen_menu.market_guest=="","翻页后回到手抄卡列表")
	await shot_ui("d4-card-list-return")
	verify(await press_real_exact("松子南瓜粥"),"从列表回到手抄卡")
	await settle_ui(4)
	verify(button_contains("照这张食谱做")!=null,"同配方时可直接照做")
	verify(await press_real_contains("翻翻其他集市食谱"),"详情先翻回手抄卡列表")
	await settle_ui(4)
	verify(await press_real_contains("返回分类"),"列表真实回食谱分类")
	await settle_ui(4)
	verify(ui.kitchen_menu.screen=="食谱","手抄卡返回分类")
	await shot_ui("d4-category-return")
	print("VIEW_DIAG kitchen_category page=",ui.page," screen=",ui.kitchen_menu.screen," trail=",ui.daily.trail," back_visible=",ui.daily.back.is_visible_in_tree()," back_rect=",ui.daily.back.get_global_rect())
	verify(await press_real_contains("返回厨房首页"),"分类页真实返回厨房首页")
	await settle_ui(4)
	verify(ui.kitchen_menu.screen=="首页","测试恢复厨房首页")
	await key_press(KEY_ESCAPE)
	await settle_ui(4)
	verify(ui.page=="","厨房页可被键盘Esc关闭")
	ui.show_page("家庭厨房")
	await settle_ui(4)
	verify(ui.kitchen_menu.screen=="首页","重开厨房保留首页状态")
	await shot_ui("d4-kitchen-after-esc")
	verify(ui.kitchen_menu.screen=="首页","重开厨房保留首页状态")
	await key_press(KEY_ESCAPE)
	await settle_ui(4)
	verify(ui.page=="","厨房首页键盘Esc关闭")

	await short_screen_check()


func market_icon_review()->void:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var book=sim.days.kitchen
	sim.date=26
	sim.minutes=10.*60.
	sim.select(0)
	sim.bag.money=maxi(sim.bag.money,500)
	for item:String in ["麦穗吐司","石磨豆浆"]:
		while sim.bag.kitchen_stock(0,item)<2:
			var shop:="石磨小院"
			if item=="麦穗吐司":shop="麦穗巷"
			verify(sim.bag.buy(0,item,shop),"图标隔离备货 "+item+" "+sim.bag.error)
			if sim.bag.error!="":break
	for item:String in ["胡萝卜","牛奶"]:
		while sim.bag.kitchen_stock(0,item)<2:
			verify(sim.bag.buy(0,item,""),"图标隔离备货 "+item+" "+sim.bag.error)
			if sim.bag.error!="":break
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	ui.show_page("生活")
	ui.daily.life_tab="今天"
	ui.rebuild()
	await settle_ui(4)
	verify(await press_real_exact("家庭厨房"),"图标检查真实进厨房")
	await settle_ui(5)
	verify(menu.screen=="首页","图标检查厨房首页")
	verify(await press_real_exact("手作蛋糕"),"图标检查打开基础配方")
	await settle_ui(5)
	verify(menu.screen=="料理台","图标检查料理台")
	verify(await press_real_contains("配料与采买"),"真实打开配料页")
	await settle_ui(5)
	verify(await press_real_contains("切换食材"),"展开配料分类")
	await settle_ui(4)
	verify(await press_real_exact("谷物"),"真实切到谷物")
	await settle_ui(5)
	var toast_text:="麦穗吐司  ×0 / 2"
	var toast:=button_exact(toast_text)
	verify(toast!=null,"麦穗吐司库存按钮存在")
	if toast!=null:check_stock_icon(toast,"麦穗吐司",false,"麦穗吐司")
	await shot_ui("icon-grain-list")
	verify(await press_real_exact(toast_text),"真实选择麦穗吐司")
	await settle_ui(4)
	verify(menu.ingredient=="麦穗吐司","麦穗吐司选中状态")
	verify(label_contains("麦穗吐司   ·   已选 0   /   库存 2")!=null,"麦穗吐司库存标签可见")
	await shot_ui("icon-toast-detail")
	verify(await press_real_exact("继续挑食材"),"真实回谷物列表")
	await settle_ui(4)
	verify(await press_real_contains("切换食材"),"展开切换蛋奶")
	await settle_ui(4)
	verify(await press_real_exact("蛋奶"),"真实切到蛋奶")
	await settle_ui(5)
	var soy_text:="石磨豆浆  ×0 / 2"
	var soy:=button_exact(soy_text)
	verify(soy!=null,"石磨豆浆库存按钮存在")
	if soy!=null:check_stock_icon(soy,"石磨豆浆",false,"石磨豆浆")
	await shot_ui("icon-dairy-list")
	verify(await press_real_exact(soy_text),"真实选择石磨豆浆")
	await settle_ui(4)
	verify(menu.ingredient=="石磨豆浆","石磨豆浆选中状态")
	verify(label_contains("石磨豆浆   ·   已选 0   /   库存 2")!=null,"石磨豆浆库存标签可见")
	await shot_ui("icon-soy-detail")
	verify(await press_real_contains("回料理台"),"配料检查回料理台")
	await settle_ui(4)

	var soup:int=book.cook(sim,book.Recipes.recipe("胡萝卜浓汤"))
	verify(soup>=0,"图标检查浓汤真实做好 "+book.error)
	place(0,MarketCard.landing(0),.16)
	ui.show()
	ui.render()
	verify(await open_market_from_hub("D4图标摆货"),"图标检查真实进集市")
	verify(await press_real_contains("开摊"),"图标检查真实开摊")
	await settle_ui(5)
	var soup_row:Dictionary={}
	for offer:Dictionary in sim.days.market.goods(sim):
		if offer.source=="k" and offer.flavor=="胡萝卜浓汤":
			soup_row=offer
			break
	var finished:=market_goods_button(soup_row)
	verify(finished!=null,"摆货成品按钮存在")
	if finished!=null:
		check_stock_icon(finished,"",true,"摆货成品")
		verify(finished.text.contains(soup_row.label) and finished.text.contains("×1"),"成品按钮显示真实菜名和份数")
	await shot_ui("icon-market-dish")
	verify(await press_real_contains("回到生活"),"图标检查离开集市")
	await settle_ui(4)


func glm_ui()->void:
	var ui=game.ui
	var long_id:String="隔离测试用中文长玩家标识十六字号"
	game.stats.local_id=long_id
	game.stats.allowed=false
	game.stats.ask=true
	game.stats.endpoint=""
	verify(game.stats.valid_name(long_id),"中文长 ID 有效")
	place(1,Vector2(5.45,5.12),.25)
	ui.show()
	ui.render()
	ui.show_page("时光")
	var id_button:=button_exact("玩家 ID")
	verify(id_button!=null,"长 ID 主按钮固定为玩家 ID")
	verify(button_exact(long_id)==null,"长 ID 不作为主按钮标题")
	verify(id_button==null or id_button.tooltip_text==long_id+"　·　"+game.stats.status(),"长 ID 状态提示完整")
	await shot_ui("time-save-id")
	await assert_complete_label(label_exact("当前玩家　"+long_id),"长 ID 当前玩家行")
	await press_exact("声音与操作")
	await shot_ui("time-sound")
	sim.book=["隔离测试中文小记，这一行用来检查换行和长句是否完整。"]
	await press_exact("小记")
	await shot_ui("time-notes")

	ui.preview=-1
	ui.show_page("衣橱")
	var icons:Array=ui.household.OUTFIT_ICONS
	verify(icons.size()==ui.Art.OUTFITS.size(),"衣橱图标数量")
	var unique:Dictionary={}
	for symbol:String in icons:unique[symbol]=true
	verify(unique.size()==icons.size(),"衣橱每款图标不同")
	var added:Array=[]
	for key:String in sim.days.CLOTHES:
		if key not in sim.days.ledger.owned:
			sim.days.ledger.owned.append(key)
			added.append(key)
	ui.rebuild()
	await shot_ui("wardrobe-owned-id")
	for outfit_name:String in ui.Art.OUTFITS:verify(button_exact(outfit_name)!=null,"衣橱可见 "+outfit_name)
	for key:String in added:sim.days.ledger.owned.erase(key)
	ui.rebuild()
	await press_exact("试衣间")
	await shot_ui("wardrobe-shop")
	var before_look:int=sim.actor().look
	var candidate:=-1
	for which:int in [7,8,9]:
		if not sim.days.has_look(which,sim.selected):candidate=which
	verify(candidate>=0,"试衣间有未拥有服装")
	if candidate>=0:
		var name:String=ui.Art.OUTFITS[candidate]
		if await press_exact(name):
			verify(ui.preview==candidate,"试穿预览生效")
			verify(sim.actor().look==before_look,"试穿不改已拥有造型")
			await shot_ui("wardrobe-preview")
			if await press_exact("取消试穿"):
				verify(ui.preview==-1,"试穿取消")
				verify(not sim.days.has_look(candidate,sim.selected),"取消不写入衣橱")
				verify(sim.actor().look==before_look,"取消恢复造型")
				await shot_ui("wardrobe-cancel")

	sim.choose_preset(0)
	sim.actor().auto=false
	ui.show_page("编队")
	await shot_ui("party-together")
	await press_exact("领队")
	verify(button_exact("Bobo") and button_exact("单独行动"),"领队点名字换队长")
	await shot_ui("party-leader")
	await press_exact("队形")
	await shot_ui("party-groups")

	sim.clear(0)
	var home:Array=sim.Plan.PLACES["客厅"]
	sim.queue(0,home[0],Vector2(home[1],home[2]),"测试甲")
	sim.queue(0,home[0],Vector2(home[1],home[2]),"测试乙")
	ui.show_page("待办")
	await shot_ui("jobs-unselected")
	if await press_exact("测试乙"):
		verify(ui.daily.picked_job.label=="测试乙","待办选中状态")
		await shot_ui("jobs-selected")
		if await press_exact("上移"):
			verify(sim.actor().tasks[0].label=="测试乙","待办上移状态")
			await shot_ui("jobs-moved")

	sim.bag.money=maxi(sim.bag.money,20)
	verify(sim.bag.buy(0,"胡萝卜",""),"测试物品入包")
	ui.show_page("背包")
	await shot_ui("pockets-items")
	await press_exact("其他位置")
	await shot_ui("pockets-target")
	await press_exact("攒一攒")
	await shot_ui("pockets-savings")
	sim.days.savings.goal="rug"
	ui.rebuild()
	await shot_ui("pockets-goal")
	if sim.days.savings.plates.is_empty():sim.days.savings.plates.append("胡萝卜浓汤")
	await press_exact("尝鲜簿")
	await shot_ui("pockets-tastes")

	ui.show_page("小家的日常")
	await shot_ui("life-today")
	await press_exact("家务")
	await shot_ui("life-chores")
	await press_exact("餐桌")
	await shot_ui("life-table")
	await press_exact("身边")
	await shot_ui("life-nearby")

	ui.show_page("小家的日常")
	await shot_ui("home-in")
	await press_exact("出游")
	await shot_ui("home-out")
	await press_exact("街坊")
	await shot_ui("home-street")

	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	if ui.page!="生活":ui.show_page("小家的日常")
	ui.daily.life_tab="今天"
	ui.rebuild()
	await settle_ui(3)
	if await press_exact("家庭厨房"):
		await settle_ui(3)
		verify(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="首页","真实入口进入厨房首页")
		var recommend:String=ui.kitchen_menu._recommend()
		var recipe_button:=button_exact("看看做法    ·    "+recommend)
		var pot_button:=button_exact("自由搭配")
		var cake_button:=button_exact("手作蛋糕")
		var book_button:Button=null
		for node in ui.content.find_children("*","Button",true,false):
			var book_candidate:Button=node
			if not book_candidate.is_queued_for_deletion() and book_candidate.visible and not book_candidate.disabled and book_candidate.text.contains("按分类找菜"):
				book_button=book_candidate
				break
		var book_icon:Control=null
		if book_button!=null:book_icon=book_button.find_child("DailyIcon",true,false) as Control
		var icon_script:Script=book_icon.get_script() if book_icon!=null else null
		var expected_book:=72. if ui.phone else 55.
		verify(book_button!=null,"厨房首页食谱入口")
		verify(book_icon!=null and absf(book_icon.size.x-expected_book)<1. and absf(book_icon.size.y-expected_book)<1.,"厨房首页大翻书图标尺寸")
		for pair:Array in [[pot_button,"汤锅"],[cake_button,"蛋糕"]]:
			var tool_button:Button=pair[0]
			var motif_ok:bool=false
			if tool_button!=null:
				for node in tool_button.find_children("*","Control",true,false):
					var art:Control=node
					var script:Script=art.get_script()
					if script!=null and script.resource_path.ends_with("kitchen_ui_paper.gd") and art.get("motif")==pair[1]:motif_ok=true
			verify(motif_ok,"首页图标 "+str(pair[1]))
		await shot_ui("kitchen-home-icons")
		ui.kitchen_menu.open_boxes(ui)
		await settle_ui(3)
		verify(ui.kitchen_menu.screen=="饭盒","打开便当与留饭")
		await shot_ui("kitchen-boxes")
		if await press_contains("返回厨房首页"):
			await settle_ui(3)
			verify(ui.kitchen_menu.screen=="首页","回厨房首页")
			if await press_contains("食谱"):
				await settle_ui(3)
				verify(ui.kitchen_menu.screen=="食谱","食谱分类页")
				await shot_ui("recipe-categories")
				if await press_contains("家常菜灵感"):
					await settle_ui(3)
					verify(ui.kitchen_menu.screen=="家常菜","家常菜灵感页")
					await shot_ui("recipe-inspiration")
					await press_contains("回到食谱")
					await settle_ui(3)
					verify(ui.kitchen_menu.screen=="食谱","灵感回到分类")
				for group:String in ["家常饭菜","面食与聚餐","烘焙"]:
					if await press_exact(group+"   ·   6"):
						await settle_ui(3)
						verify(ui.kitchen_menu.screen=="菜谱","食谱/"+group)
						await shot_ui("recipe-"+group)
						var sc:=ui.content.get_parent() as ScrollContainer
						var rows:Array=[]
						for row in ui.content.find_children("*","Button",true,false):
							var recipe_row:Button=row
							if not recipe_row.is_queued_for_deletion() and recipe_row.visible and recipe_row.get_node_or_null("Summary")!=null:rows.append(recipe_row)
						verify(rows.size()==6,"食谱六行 "+group)
						rows.sort_custom(func(a:Button,b:Button)->bool:return a.get_global_rect().position.y<b.get_global_rect().position.y)
						for recipe_row:Button in rows:
							var summary:Label=recipe_row.get_node("Summary") as Label
							var icon:Control=recipe_row.find_child("DishIcon",true,false) as Control
							var font:Font=recipe_row.get_theme_font("font")
							var font_size:int=recipe_row.get_theme_font_size("font_size")
							var text_width:float=font.get_string_size(recipe_row.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
							var box:StyleBox=recipe_row.get_theme_stylebox("normal")
							var text_right:float=recipe_row.global_position.x+box.get_margin(SIDE_LEFT)+text_width
							verify(icon!=null and icon.is_visible_in_tree(),"行内成品图标 "+recipe_row.text)
							verify(summary.is_visible_in_tree() and summary.get_combined_minimum_size().x<=summary.size.x+2.,"行内状态完整 "+recipe_row.text)
							verify(text_right<=summary.global_position.x-4.,"菜名不压状态 "+recipe_row.text)
							if icon!=null:verify(icon.get_global_rect().end.x<=summary.global_position.x-4.,"图标不压状态 "+recipe_row.text)
							verify(summary.text=="可以做" or summary.text.begins_with("缺 "),"行内状态格式 "+summary.text)
						if sc!=null and not rows.is_empty():
							var last:Button=rows.back()
							var old_scroll:int=sc.scroll_vertical
							var reached:bool=await scroll_recipe_last(last,sc,"recipe-last/"+group)
							verify(last.disabled==false,"最后一行可按 "+group)
							verify(reached,"最后一行滚入可按区 "+group)
							verify(button_exact("返回分类")!=null,"最后一行不遮返回 "+group)
							await shot_ui("recipe-last-"+group)
							sc.scroll_vertical=old_scroll
							await settle_ui(3)
						await press_exact("返回分类")
						await settle_ui(3)
				if await press_exact("烘焙   ·   6"):
					await settle_ui(3)
					var dish:=button_exact("姜饼")
					verify(dish!=null,"姜饼行存在")
					if dish!=null:
						verify(dish.text=="姜饼","姜饼按钮只显示菜名")
						var summary:Label=dish.get_node("Summary") as Label
						verify(summary!=null and summary.is_visible_in_tree(),"姜饼状态在右侧")
						var status:=summary.text if summary!=null else ""
						verify(status=="可以做" or status.begins_with("缺 "),"姜饼状态格式 "+status)
						var icon:Control=dish.find_child("DishIcon",true,false) as Control
						verify(icon!=null and icon.is_visible_in_tree(),"姜饼成品图标")
						var dish_icon_script:Script=icon.get_script() if icon!=null else null
						verify(dish_icon_script!=null and dish_icon_script.resource_path.ends_with("kitchen_print.gd"),"姜饼图标用成品画")
						await shot_ui("recipe-gingerbread-row")
						dish.pressed.emit()
						await settle_ui(3)
						verify(ui.kitchen_menu.screen=="料理台","姜饼打开料理台")
						await shot_ui("recipe-gingerbread-plan")
						await press_contains("返回厨房首页")
						await settle_ui(3)
						await shot_ui("recipe-home-after")
						verify(ui.kitchen_menu.screen=="首页","食谱检查回到首页")
						if await press_exact("继续配方、手记与饭盒"):
							await settle_ui(3)
							verify(ui.kitchen_menu.drawer=="日常","继续配方入口展开厨房小事")
							verify(button_exact("手记    ·    成品、画片和复做")!=null,"厨房小事展开手记入口")

	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	sim.bag.money=maxi(sim.bag.money,80)
	for need:Dictionary in [{"面粉":2},{"鸡蛋":1},{"牛奶":3},{"黄油":1},{"胡萝卜":2},{"草莓":1}]:
		for item:String in need:
			for i in int(need[item]):
				if item=="黄油":verify(sim.bag.kitchen_order(0,item),"备料 "+item+" "+sim.bag.error)
				else:verify(sim.bag.buy(0,item,""),"备料 "+item+" "+sim.bag.error)
	var plans:Array=[sim.days.kitchen.Recipes.recipe("姜饼"),sim.days.kitchen.Recipes.recipe("胡萝卜浓汤"),sim.days.kitchen.Recipes.recipe("草莓牛奶")]
	var made_ids:Array=[]
	for plan:Dictionary in plans:
		var made:int=sim.days.kitchen.cook(sim,plan)
		verify(made>=0,"真实制作 "+sim.days.kitchen.Recipes.resolve(plan).dish+" "+sim.days.kitchen.error)
		made_ids.append(made)
	ui.show_page("家庭厨房")
	await settle_ui(3)
	verify(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="首页" and ui.kitchen_menu.drawer=="日常","烹饪后回到厨房小事")
	var book_button:=button_exact("手记    ·    成品、画片和复做")
	verify(book_button!=null,"厨房手记入口")
	if await press_exact("手记    ·    成品、画片和复做"):
		await settle_ui(3)
	verify(game.ui.kitchen_menu.screen=="手记","厨房手记")
	if await press_contains("姜饼"):
		await settle_ui(3)
		verify(game.ui.kitchen_menu.screen=="出锅" and game.ui.kitchen_menu.selected==made_ids[0],"姜饼成品页")
		await shot_ui("recipe-gingerbread-made")
		if await press_exact("便当与留饭"):
			await settle_ui(3)
			verify(game.ui.kitchen_menu.screen=="装盒","装盒三格页")
			await shot_ui("bento-single")
			if await press_exact("再装一道"):
				await settle_ui(3)
				verify(await press_exact("胡萝卜浓汤"),"加入胡萝卜浓汤")
				await settle_ui(3)
				if await press_exact("再装一道"):await settle_ui(3)
				verify(await press_exact("草莓牛奶"),"加入草莓牛奶")
				await settle_ui(3)
				verify(game.ui.kitchen_menu.bento._preview(game.ui.kitchen_menu).size()==3,"三格预览已配齐")
				await shot_ui("bento-three-preview")
				if await press_exact("一起装好 3 格"):
					await settle_ui(3)
					verify(game.ui.kitchen_menu.screen=="出锅","三格装盒返回成品")
					verify(button_exact("去看饭盒")!=null,"三格回执入口")
					await shot_ui("bento-receipt")
					var packed:Array=[]
					for parcel:Dictionary in sim.days.kitchen.packs:
						if parcel.who==sim.selected and parcel.box=="竹编盒":packed.append(parcel)
					verify(packed.size()==3,"三格便当真实登记")
				if await press_exact("去看饭盒"):
					await settle_ui(3)
					verify(game.ui.kitchen_menu.screen=="饭盒","三格饭盒页")
					await shot_ui("bento-three-packed")
	await bento_extra()

	await open_from("生活","冬日日历","calendar","冬日日历","今天")
	sim.date=25
	sim.days.diary.record(sim,"厨房",[1,2],"测试前一天烤好了草莓蛋糕。")
	sim.date=26
	sim.days.diary.record(sim,"厨房",[0,1],"测试今天一起做了一碗胡萝卜浓汤。")
	if ui.page!="生活":ui.show_page("小家的日常")
	ui.daily.trail.clear()
	ui.daily.life_tab="今天"
	ui.rebuild()
	if await press_exact("家庭日记"):
		verify(ui.page=="家庭日记","历史对应页")
		verify(ui.daily.back.is_visible_in_tree(),"历史圆形返回钮")
		await shot_ui("history")
		if await press_exact("‹ 前一页"):
			verify(ui.family_pages.key==20261225,"历史上一页")
			await shot_ui("history-page")
			ui.daily.back.pressed.emit()
			await process_frame
			verify(ui.page=="生活","历史返回生活")
	ui.show_page("小家的日常")
	await press_exact("街坊")
	await press_exact("青岚常客")
	verify(ui.daily.back.is_visible_in_tree() and ui.page=="青岚常客","茶行对应页")
	await shot_ui("tea")
	game.ui.daily.back.pressed.emit()
	await process_frame
	verify(ui.page=="小家的日常" and ui.daily.home_tab=="街坊","茶行返回街坊")
	ui.show_page("小家的日常")
	await press_exact("在家")
	await open_from("小家的日常","手工台","craft","手工台","在家")
	await open_from("小家的日常","家居布置","furniture","家居布置","在家")
	ui.show_page("小家的日常")
	await press_exact("街坊")
	await open_from("小家的日常","周末集市","market","周末集市","街坊")

func bento_extra()->void:
	var ui=game.ui
	verify(sim.bag.receive_parcel({"苹果":1,"胡萝卜":1}),"兔耳和留饭备料入包")
	var rabbit_id:int=sim.days.kitchen.cook(sim,sim.days.kitchen.Recipes.recipe("苹果兔子"))
	verify(rabbit_id>=0,"兔耳盒真实备菜 "+sim.days.kitchen.error)
	if rabbit_id<0:return
	if ui.page!="家庭厨房":ui.show_page("家庭厨房")
	await settle_ui(3)
	if not await press_exact("手记"):return
	await settle_ui(3)
	verify(ui.kitchen_menu.screen=="手记","兔耳分支进入手记")
	var rabbit_button:=button_contains("苹果兔子")
	verify(rabbit_button!=null,"兔耳盒手记入口")
	if rabbit_button==null:return
	rabbit_button.pressed.emit()
	await settle_ui(3)
	verify(ui.kitchen_menu.screen=="出锅" and ui.kitchen_menu.selected==rabbit_id,"兔耳盒成品页")
	if not await press_contains("取名、画片与复做"):return
	await settle_ui(3)
	if not await press_exact("取名"):return
	var edit:LineEdit=ui.content.find_children("*","LineEdit",true,false)[0]
	var long_name:="隔离测试用长菜名十六字号完整展示"
	edit.text=long_name
	await shot_ui("dish-long-name-edit")
	if not await press_exact("记在配方上"):return
	verify(sim.days.kitchen.entries[rabbit_id].title==long_name,"长菜名真实保存")
	await settle_ui(3)
	await shot_ui("dish-long-name-made")
	if not await press_exact("便当与留饭"):return
	await settle_ui(3)
	var locked_tray:Control=ui.content.find_child("LunchBox",true,false) as Control
	verify(locked_tray!=null and locked_tray.get("_kind")=="竹编盒","锁格页使用现有竹编盒")
	verify(locked_tray!=null and locked_tray.get("_locked").size()==3,"竹编三格已锁定")
	var locked_count:=0
	for cell in locked_tray.get("_cells"):
		var locked_cell:Button=cell
		if locked_cell.disabled:locked_count+=1
	verify(locked_count==3,"三格锁点不可再按")
	await shot_ui("bento-bamboo-locked")
	if not await press_exact("换一位伙伴"):return
	if not await press_exact(sim.HEROES[1]):return
	await settle_ui(3)
	verify(ui.kitchen_menu.recipient==1,"兔耳盒收饭人真实切换")
	var entry:Dictionary=sim.days.kitchen.entries[rabbit_id]
	var packed_name:String=String(entry.title)
	var status_word:String="主格　"+packed_name+"\n点空格换位置"
	var status_label:Label=label_exact(status_word)
	await assert_complete_label(status_label,"兔耳长菜名状态")
	var long_tray:Control=ui.content.find_child("LunchBox",true,false) as Control
	verify(long_tray!=null and long_tray.get("_kind")=="竹编盒","长菜名页现有竹编盒")
	var long_labels:Array=long_tray.get("_labels") if long_tray!=null else []
	var dish_label:Label=long_labels[0] if long_labels.size()>0 else null
	verify(dish_label!=null and dish_label.text=="苹果兔子" and dish_label.is_visible_in_tree(),"格下原菜名苹果兔子")
	await assert_complete_label(dish_label,"格下原菜名")
	if status_label!=null and long_tray!=null:
		verify(absf(status_label.get_global_rect().get_center().x-long_tray.get_global_rect().get_center().x)<=8.,"长菜名状态水平对齐")
		verify(status_label.get_global_rect().position.y>=long_tray.get_global_rect().end.y-2.,"长菜名状态在托盘下方")
		for caption_label:Label in long_tray.get("_labels"):
			var overlap:Rect2=status_label.get_global_rect().intersection(caption_label.get_global_rect())
			verify(overlap.size.x<=2. and overlap.size.y<=2.,"长菜名状态不压格子文字")
	await shot_ui("bento-rabbit-long-name")
	if not await press_exact("换饭盒或留饭"):return
	if not await press_exact("兔耳盒"):return
	await settle_ui(3)
	var rabbit_tray:Control=ui.content.find_child("LunchBox",true,false) as Control
	verify(rabbit_tray!=null and rabbit_tray.get("_kind")=="兔耳盒" and rabbit_tray.get("_filled").size()==1,"兔耳盒俯视状态")
	verify(rabbit_tray!=null and rabbit_tray.get("_locked").is_empty(),"兔耳盒新格未锁")
	await shot_ui("bento-rabbit-page")
	if await press_exact("装好这一份"):
		await settle_ui(3)
		verify(ui.kitchen_menu.screen=="出锅" and ui.kitchen_menu.just_packed,"兔耳盒装好回执")
		var rabbit_receipt:Control=ui.content.find_child("LunchBox",true,false) as Control
		verify(rabbit_receipt!=null and rabbit_receipt.get("_kind")=="兔耳盒" and rabbit_receipt.get("_filled").size()==1,"兔耳盒回执俯视")
		await shot_ui("bento-rabbit-receipt")
		if await press_exact("去看饭盒"):
			await settle_ui(3)
			verify(ui.kitchen_menu.screen=="饭盒","兔耳盒后回饭盒")
	var rabbit_packed:int=0
	for parcel:Dictionary in sim.days.kitchen.packs:
		if parcel.id==rabbit_id and parcel.who==1 and parcel.box=="兔耳盒":rabbit_packed+=1
	verify(rabbit_packed==1,"兔耳盒真实登记")
	sim.select(1)
	ui.show_page("背包")
	await settle_ui(3)
	verify(ui.page=="背包","背包对应页")
	var pocket_tray:Control=ui.content.find_child("LunchBox",true,false) as Control
	verify(pocket_tray!=null and pocket_tray.get("_kind")=="兔耳盒" and pocket_tray.get("_filled").size()==1,"背包显示兔耳便当")
	verify(label_exact("Bobo 的随身包里还空着。")==null,"背包有便当不显示随身包空")
	await shot_ui("pocket-rabbit-bento")
	sim.select(0)
	var leftover_id:int=sim.days.kitchen.cook(sim,sim.days.kitchen.Recipes.recipe("胡萝卜花"))
	verify(leftover_id>=0,"留饭真实备菜 "+sim.days.kitchen.error)
	if leftover_id<0:return
	if ui.page!="家庭厨房":ui.show_page("家庭厨房")
	await settle_ui(3)
	if not await press_exact("手记"):return
	await settle_ui(3)
	verify(ui.kitchen_menu.screen=="手记","留饭分支进入手记")
	var leftover_button:=button_contains("胡萝卜花")
	verify(leftover_button!=null,"留饭手记入口")
	if leftover_button==null:return
	leftover_button.pressed.emit()
	await settle_ui(3)
	verify(ui.kitchen_menu.screen=="出锅" and ui.kitchen_menu.selected==leftover_id,"留饭成品页")
	if not await press_exact("便当与留饭"):return
	if not await press_exact("换饭盒或留饭"):return
	if not await press_exact("留饭"):return
	await settle_ui(3)
	verify(ui.kitchen_menu.box=="留饭","留饭真实状态")
	var leftover_tray:Control=ui.content.find_child("LunchBox",true,false) as Control
	verify(leftover_tray!=null and leftover_tray.get("_kind")=="留饭" and leftover_tray.get("_filled").size()==1,"留饭俯视状态")
	await shot_ui("bento-leftover-page")
	if await press_exact("装好这一份"):
		await settle_ui(3)
		verify(ui.kitchen_menu.screen=="出锅" and ui.kitchen_menu.just_packed,"留饭装好回执")
		var leftover_receipt:Control=ui.content.find_child("LunchBox",true,false) as Control
		verify(leftover_receipt!=null and leftover_receipt.get("_kind")=="留饭" and leftover_receipt.get("_filled").size()==1,"留饭回执俯视")
		await shot_ui("bento-leftover-receipt")
		if await press_exact("去看饭盒"):
			await settle_ui(3)
			var kinds:Array=[]
			var kitchen_trays:Array=[]
			for box_node in ui.content.get_children():
				var box_control:Control=box_node
				var box_script:Script=box_control.get_script()
				if box_script!=null and box_script.resource_path.ends_with("kitchen_tray.gd"):
					kitchen_trays.append(box_control)
					kinds.append(box_control.get("_kind"))
			verify(kitchen_trays.size()==3,"饭盒页三个托盘")
			verify("竹编盒" in kinds and "兔耳盒" in kinds and "留饭" in kinds,"饭盒页三盒汇总")
			if kitchen_trays.size()>0:
				var first_tray:Control=kitchen_trays[0]
				verify(first_tray.get("_kind")=="留饭" and first_tray.get("_filled").values().count(leftover_id)==1,"刚装好托盘排第一")
			await shot_ui("bento-all-kinds-packed")
	var leftover_packed:int=0
	for parcel:Dictionary in sim.days.kitchen.packs:
		if parcel.id==leftover_id and parcel.who==0 and parcel.box=="留饭":leftover_packed+=1
	verify(leftover_packed==1,"留饭真实登记")


func slice_label(text:String,tag:String)->void:
	var label:=label_exact(text)
	verify(label!=null and label.is_visible_in_tree(),tag+" 可见")
	if label!=null:await assert_complete_label(label,tag+" 完整显示")


func slice_entry(id:int,tag:String)->bool:
	var ui=game.ui
	var book=sim.days.kitchen
	ui.kitchen_menu._open_entry(id)
	await settle_ui(5)
	verify(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="出锅" and ui.kitchen_menu.selected==id,tag+" 成品页")
	var entry:Dictionary=book.entries[id]
	var result:Dictionary=book.Recipes.resolve(entry.plan)
	var caption:String=entry.title+" · "+result.dish if entry.title!="" else result.dish
	await slice_label(caption,tag+" 标题")
	return ui.kitchen_menu.screen=="出锅" and ui.kitchen_menu.selected==id


func pass_slice_run(tag:String,id:int,target:int,gives:int)->int:
	var ui=game.ui
	var book=sim.days.kitchen
	if not await slice_entry(id,tag+" 初始"):return -1
	if not await press_real_exact("切成五块"):return -1
	await settle_ui(5)
	verify(book.entries[id].cut and book.left(id)==5,tag+" 真实切开")
	var entry_after:Dictionary=book.entries[id]
	var result_after:Dictionary=book.Recipes.resolve(entry_after.plan)
	var variant:String="家传做法" if book.Recipes.recipe(result_after.dish)==entry_after.plan else "自家新做法"
	await slice_label("Nobi   ·   "+variant+"   ·   "+entry_after.plan.method+" / "+entry_after.plan.finish,tag+" 厨师做法")
	var expand:=button_exact("展开  取名、画片与复做")
	verify(expand!=null and expand.visible and not expand.disabled,tag+" 展开配料入口")
	if expand==null or not await click_control(expand,"触摸 展开配料",false):return -1
	await settle_ui(4)
	var amounts:String=ui.kitchen_menu._amounts(book.Recipes.needs(book.entries[id].plan))
	await slice_label(amounts,tag+" 配料数量")
	await shot_ui(tag+"-cut-title-ingredients")
	for step in gives:
		var remaining:int=book.left(id)
		var picker_title:String="第一块想给谁？" if remaining==5 else "这一块想给谁？"
		var cake:Control=null
		var pass_button:=named_button("PassSlice")
		verify(pass_button!=null and pass_button.is_visible_in_tree(),tag+" 小碟按钮 剩%d"%remaining)
		if pass_button!=null:
			cake=pass_button.get_parent() as Control
			verify(String(pass_button.accessibility_name)=="挑一位伙伴分蛋糕",tag+" 小碟可达名")
			verify(String(pass_button.tooltip_text)=="分一块给身边的伙伴",tag+" 小碟提示")
			verify(cake!=null and int(cake.get("on_plate"))==remaining,tag+" 盘面块数")
		if remaining==1:
			verify(button_any_exact("我来吃")!=null and not button_any_exact("我来吃").disabled,tag+" 只剩一块可自己吃")
			var together:=button_any_exact("一起吃")
			verify(together!=null and together.disabled,tag+" 只剩一块禁用一起吃")
			verify(button_exact("便当与留饭")!=null,"只剩一块便当入口")
			await slice_label("还剩 1 块    ·    每人一块","剩一块状态")
			await shot_ui(tag+"-last-one")
		if not await press_named("PassSlice",tag+" 打开小碟 剩%d"%remaining):return -1
		await settle_ui(4)
		verify(ui.kitchen_menu.drawer=="递蛋糕",tag+" 打开分餐抽屉")
		verify(label_exact(picker_title)!=null,tag+" 选人标题")
		await slice_label(picker_title,tag+" 选人标题完整")
		await shot_ui(tag+"-picker-%d"%remaining)
		if not await press_real_exact("先放回盘里"):return -1
		await settle_ui(4)
		verify(ui.kitchen_menu.drawer=="" and book.left(id)==remaining,tag+" 放回不扣块")
		if not await press_named("PassSlice",tag+" 重新打开小碟 剩%d"%remaining):return -1
		await settle_ui(4)
		verify(label_exact(picker_title)!=null,tag+" 放回后可选人")
		await shot_ui(tag+"-%d-before"%remaining)
		if not await press_real_exact("给 "+sim.HEROES[target]):return -1
		await settle_ui(5)
		verify(book.left(id)==remaining-1,tag+" 剩余块数")
		verify(book.entries[id].used==5-remaining+1,tag+" 实吃计数")
		verify(target in book.entries[id].tasted,tag+" 记录真实分给"+sim.HEROES[target])
	if gives==5:
		verify(named_button("PassSlice")==null,"分光后没有小碟")
		verify(label_exact("料理台上已分完，复做要重新备料。")!=null,"分光状态提示")
		await shot_ui(tag+"-empty")
	return book.left(id)


func slice_box()->void:
	var ui=game.ui
	var book=sim.days.kitchen
	verify(sim.bag.receive_parcel({"面粉":10,"鸡蛋":10,"牛奶":10,"奶油":4,"草莓":2,"浓可可":2}),"切片盒备料入冰箱")
	sim.select(0)
	place(1,Vector2(14.55,2.05),.2)
	book.entries.clear()
	book.packs.clear()
	book.favorites.clear()
	var specs:Array=[
		{"plan":book.Recipes.recipe(book.Recipes.BASE_NAME),"mold":"圆形","title":"圆模基础对照","dish":"基础蛋糕胚"},
		{"plan":book.Recipes.recipe(book.Recipes.BASE_NAME),"mold":"方形","title":"方模基础对照","dish":"基础蛋糕胚"},
		{"plan":book.Recipes.recipe("草莓奶油蛋糕"),"mold":"圆形","title":"","dish":"草莓奶油蛋糕"},
		{"plan":book.Recipes.recipe("可可夹心蛋糕"),"mold":"方形","title":"","dish":"可可夹心蛋糕"},
	]
	var ids:Array=[]
	for spec:Dictionary in specs:
		var plan:Dictionary=spec.plan
		plan.mold=spec.mold
		verify(book.Recipes.valid(plan),"真实蛋糕配方可按 "+spec.mold+"模校验")
		var made:int=book.cook(sim,plan)
		verify(made>=0,"真实烤制 "+spec.dish+" "+book.error)
		if made<0:return
		if spec.title!="":verify(book.rename(made,spec.title),"设置对照名 "+spec.title)
		var result:Dictionary=book.Recipes.resolve(book.entries[made].plan)
		verify(result.dish==spec.dish and result.portions==5,spec.dish+" 5份切片")
		ids.append(made)
	verify(ids.size()==4,"四只蛋糕夹具完整")
	ui.show()
	ui.render()
	ui.show_page("家庭厨房")
	await settle_ui(5)
	verify(book.at_counter(sim),"分餐在真实料理台")

	var round_left:int=await pass_slice_run("slice-round",ids[0],1,5)
	verify(round_left==0,"圆模五块分光")
	if round_left!=0:return
	var square_left:int=await pass_slice_run("slice-square",ids[1],1,1)
	verify(square_left==4,"方模真实分出一块")
	if square_left!=4:return
	verify(book.cut(ids[2]),"草莓真实切开")
	verify(book.cut(ids[3]),"可可真实切开")
	verify(book.left(ids[2])==5 and book.left(ids[3])==5,"切开不提前扣份")

	# 三格盒页保留圆草莓、方可可和方基础三种切面；同一只方基础可装多格。
	var choices:Array=[
		{"id":ids[2],"slot":0},
		{"id":ids[3],"slot":1},
		{"id":ids[1],"slot":2},
	]
	verify(book.pack_meal(sim,choices,1,"竹编盒"),"三片装同一竹编盒 "+book.error)
	verify(book.packs.size()==3,"切片盒登记三格")
	verify(book.left(ids[2])==4 and book.left(ids[3])==4 and book.left(ids[1])==3,"装盒后份数")
	ui.show_page("家庭厨房")
	await settle_ui(3)
	ui.kitchen_menu.open_boxes(ui)
	await settle_ui(5)
	verify(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="饭盒","切片盒进入饭盒页")
	var tray:Control=ui.content.find_child("LunchBox",true,false) as Control
	verify(tray!=null and tray.get("_kind")=="竹编盒" and tray.get("_filled").size()==3,"饭盒页显示三格切片盒")
	if tray==null:return
	var expected:Array=["草莓奶油蛋糕","可可夹心蛋糕","基础蛋糕胚"]
	for i in 3:
		var picture:Control=tray.get("_pictures")[i]
		var script:Script=picture.get_script() if picture!=null else null
		verify(script!=null and script.resource_path.ends_with("kitchen_print.gd"),"切片图使用厨房手帐画")
		verify(picture!=null and bool(picture.get("sliced")),"第"+str(i+1)+"格画切片面")
		var caption:Label=tray.get("_labels")[i]
		verify(caption!=null and caption.text==expected[i],"第"+str(i+1)+"格菜名")
		await assert_complete_label(caption,"切片盒第"+str(i+1)+"格菜名")
	verify(label_contains("方模基础对照")!=null,"右格自取长名可见")
	await assert_complete_label(label_contains("方模基础对照"),"右格自取长名完整")
	for i in 3:
		for j in range(i+1,3):
			var a:Label=tray.get("_labels")[i]
			var b:Label=tray.get("_labels")[j]
			var a_rect:Rect2=label_text_rect(a)
			var b_rect:Rect2=label_text_rect(b)
			var overlap:Rect2=a_rect.intersection(b_rect)
			if overlap.size.x>2. or overlap.size.y>2.:
				print("CAPTION_OVERLAP ",i,"->",j," a=",a_rect," b=",b_rect," overlap=",overlap.size)
			verify(overlap.size.x<=2. and overlap.size.y<=2.,"切片菜名不互相压线")
	await shot_ui("slice-box-page")


func named_button(name:String)->Button:
	var node:=game.ui.content.find_child(name,true,false) as Button
	if node==null or node.is_queued_for_deletion():return null
	return node


func press_named(name:String,item:String)->bool:
	var b:=named_button(name)
	if b==null:
		verify(false,item+" 按钮 "+name)
		return false
	verify(b.visible and not b.disabled,item+" 可按 "+name)
	if not b.visible or b.disabled:return false
	return await click_control(b,item)


func icon_on(host:Control)->Control:
	if host==null:return null
	for node in host.find_children("*","Control",true,false):
		var art:Control=node
		if art.get_script()!=null and (art.get_script() as Script).resource_path.ends_with("daily_icons.gd"):
			return art
	return null


func check_icon(host:Control,kind:String,tag:String)->void:
	var art:=icon_on(host)
	verify(art!=null and art.is_visible_in_tree(),tag+" 矢量图标存在")
	if art==null:return
	var script:Script=art.get_script()
	verify(script!=null and script.resource_path.ends_with("daily_icons.gd"),tag+" 用 daily_icons")
	verify(String(art.get("kind"))==kind,tag+" 图标是 "+kind)


func shelf_record(id:int,date:int,first:bool)->void:
	sim.date=date
	sim.minutes=14.*60.
	sim.days.diary.record(sim,"冬日邀约",Visits.CARDS[id].slice(0,2),Visits.memory_line(id))
	if first:sim.days.night.counts[id]=1
	else:sim.days.night.counts[id]+=1


func open_shelf(tag:String)->bool:
	var ui=game.ui
	ui.show()
	ui.render()
	ui.show_page("房间布置")
	await settle_ui(4)
	await shot_ui(tag+"-room-entry")
	if not await press_real_exact("查看客厅纪念架"):return false
	await settle_ui(5)
	verify(ui.page=="手帐" and ui.section_name=="布置",tag+" 进入纪念架")
	return ui.page=="手帐" and ui.section_name=="布置"


func solve_puzzle(total:int,tag:String)->bool:
	var ui=game.ui
	var puzzle=sim.days.puzzle
	verify(not puzzle.board.is_empty() and puzzle.size()==total,tag+" 拼图开成 %d 块"%total)
	if puzzle.board.is_empty() or puzzle.size()!=total:return false
	var board:=ui.content.find_child("PuzzleBoard",true,false) as Control
	verify(board!=null and board.is_visible_in_tree(),tag+" 拼图棋盘")
	var columns:int=3 if total==6 else 4
	verify("columns" in board and int(board.get("columns"))==columns,tag+" 拼图列数")
	verify(board.find_child("Piece0",true,false)!=null and board.find_child("Piece%d"%(total-1),true,false)!=null,tag+" 纸扣格子完整")
	await shot_ui(tag+"-initial")
	for target in total/2:
		var pieces:Array=puzzle.board.pieces
		if pieces[target]!=target:
			var from:int=pieces.find(target)
			var first:=board.find_child("Piece%d"%target,true,false) as Button
			var second:=board.find_child("Piece%d"%from,true,false) as Button
			verify(first!=null and second!=null,tag+" 半拼按钮")
			if first==null or second==null:return false
			verify(await click_control(first,tag+" 半拼目标"),"半拼目标真实可按")
			verify(await click_control(second,tag+" 半拼来源"),"半拼来源真实可按")
			await settle_ui(3)
		if target==total/2-1:
			verify(puzzle.placed()>=total/2,tag+" 半拼状态")
			await shot_ui(tag+"-half")
	var solved:=false
	for target in total:
		if puzzle.solved():
			solved=true
			break
		var pieces:Array=puzzle.board.pieces
		if pieces[target]==target:continue
		var from:int=pieces.find(target)
		var first:=board.find_child("Piece%d"%target,true,false) as Button
		var second:=board.find_child("Piece%d"%from,true,false) as Button
		verify(first!=null and second!=null,tag+" 完成按钮")
		if first==null or second==null:return false
		verify(await click_control(first,tag+" 收尾目标"),"收尾目标真实可按")
		verify(await click_control(second,tag+" 收尾来源"),"收尾来源真实可按")
		await settle_ui(4)
		if puzzle.solved():
			solved=true
			break
		if not is_instance_valid(board) or board.is_queued_for_deletion():
			board=ui.content.find_child("PuzzleBoard",true,false) as Control
	verify(solved and puzzle.solved(),tag+" 全部归位")
	verify(puzzle.board.moves>0,tag+" 记录真实交换")
	await settle_ui(4)
	await shot_ui(tag+"-solved")
	if total==6:
		verify(puzzle.clears[0]==1 and puzzle.clears[1]==0,tag+" 六块计数")
	else:
		verify(puzzle.clears[0]==1 and puzzle.clears[1]==1,tag+" 十二块计数")
	return solved


func diary_stamp_review()->void:
	var ui=game.ui
	var book=sim.days.craft
	book.entries.clear()
	book.draft=Craft.blank()
	# 旧页用生产原文生成；26日回看时仍按当页造型盖章。
	sim.done["yard_snow"]={"v":1,"scarf":0,"face":0,"hat":0,"memory":-1,"rounds":0,"bare":true}
	var look:Array=Wishes.current(sim)
	verify(look==[0,0,-1],"旧雪人夹具当前造型")
	var wanted:String=Wishes.diary_line(look)
	sim.date=16
	sim.minutes=14.*60.
	sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],wanted)
	verify(sim.days.diary.pages.has(20261216),"16日玩雪页写入")
	verify(not sim.days.diary.pages[20261216].lines.is_empty(),"16日玩雪记录存在")
	if sim.days.diary.pages[20261216].lines.is_empty():return
	var source_line:Dictionary=sim.days.diary.pages[20261216].lines[0]
	var source:= {"date":20261216,"line":source_line.duplicate(true)}
	verify(Craft.stamp_look(sim,source)==look,"旧页通过生产识别为雪人")
	sim.date=26
	sim.minutes=10.*60.

	place(1,Vector2(14.55,2.05),.2,10.)
	ui.show()
	ui.render()
	ui.show_page("生活")
	await settle_ui(5)
	verify(ui.page=="生活","生产入口进入生活页")
	verify(await press_real_exact("家庭日记"),"真实进入家庭日记")
	await settle_ui(5)
	verify(ui.page=="家庭日记" and ui.family_pages.key==20261226,"家庭日记落在26日")
	verify(await press_real_exact("‹ 前一页"),"真实翻回上一页")
	await settle_ui(5)
	verify(ui.page=="家庭日记" and ui.family_pages.key==20261216,"家庭日记精确到16日")
	verify(button_exact("玩雪 · 盖章")!=null,"旧玩雪行出现盖章入口")
	await shot_ui("stamp-diary-line")
	verify(await press_real_exact("玩雪 · 盖章"),"真实点击玩雪盖章入口")
	await settle_ui(6)
	verify(ui.page=="手工台","入口落到手工台")
	verify(ui.craft_menu._tool==Craft.SNOW,"入口选中雪人章")
	verify(ui.craft_menu._snow_from.get("date")==20261216,"来源保留16日")
	var pad:=ui.content.find_child("CraftPaper",true,false) as Control
	verify(pad!=null and pad.is_visible_in_tree(),"手工画布可见")
	await shot_ui("stamp-diary-craft")
	if pad!=null:verify(await click_control(pad,"在旧雪人来源上盖章",false),"真实盖章")
	await settle_ui(6)
	verify(book.draft.marks.size()==1,"旧页只盖一枚章")
	if not book.draft.marks.is_empty():
		var mark:Dictionary=book.draft.marks[0]
		verify(int(mark.motif)==Craft.SNOW,"章型为雪人")
		verify(Array(mark.get("snow",[]))==look,"章记保留旧造型")
	await shot_ui("stamp-diary-done")


func shelf_snow_review()->void:
	var ui=game.ui
	var book=sim.days.craft
	place(1,Vector2(14.55,2.05),.2)
	verify(sim.days.purse.unlocked and not sim.days.tale.active(),"纪念架在日常解锁状态")

	var cover:=Cover.new()
	root.add_child(cover)
	cover.present(game,false,false,true)
	await settle_ui(4)
	check_icon(cover.story_tab,"雪人","封面标题")
	var story_rect:Rect2=cover.story_tab.get_global_rect()
	var daily_rect:Rect2=cover.daily_tab.get_global_rect()
	var overlap:Rect2=story_rect.intersection(daily_rect)
	verify(overlap.size.x<=2. or overlap.size.y<=2.,"封面页签不重叠")
	await capture("shelf-snow-title")
	cover.free()
	await settle_ui(3)

	sim.days.night.slots=[0,1,2,3,-1]
	sim.days.night.counts=[0,0,0,0,0,0,0,0,0,0]
	for id in 9:shelf_record(id,16+id,true)
	shelf_record(0,26,false)
	sim.date=26
	sim.minutes=10.*60.
	sim.days.night.active=-1
	sim.days.night.elapsed=-1.
	for person in sim.people:person.tasks.clear()
	if not await open_shelf("shelf-entry"):return
	await shot_ui("shelf-held-nine")
	for j in 5:verify(named_button("Hook%d"%j)!=null,"五个挂钩可见 "+str(j))
	for j in 9:verify(named_button("Charm%d"%j)!=null,"九件纪念物可见 "+str(j))
	verify(named_button("Charm9")==null,"未收集页不混入已持有格")
	verify(button_exact("纪念盒   ·   9")!=null,"已收集页签")
	verify(button_exact("还没收集   ·   1")!=null,"未收集页签")
	if await press_real_exact("还没收集   ·   1"):
		await settle_ui(4)
		verify(named_button("Charm9")!=null,"未收集第十件")
		verify(named_button("Charm0")==null,"未收集页不显示已持有")
		var hidden:=named_button("Charm9")
		if hidden!=null:
			var ink:Control=hidden.find_child("CharmInk",true,false)
			verify(ink!=null and bool(ink.get("locked")),"未收集纪念物锁定")
			verify(hidden.disabled==false,"未收集纪念物可点去赴约")
		await shot_ui("shelf-missing-one")
		verify(await press_real_exact("纪念盒   ·   9"),"回到已收集页")
		await settle_ui(4)

	verify(await press_named("Charm0","选中小银铃"),"选中第一件")
	verify(ui.placement==0,"选中状态写入 ui.placement")
	await shot_ui("shelf-focus-charm0")
	verify(button_exact("选别的")!=null,"取消入口可见")
	var before:Array=sim.days.night.slots.duplicate()
	verify(await press_real_exact("选别的"),"取消选中")
	await settle_ui(3)
	verify(ui.placement==-1 and sim.days.night.slots==before,"取消不改挂钩")

	verify(await press_named("Charm8","选择橘子灯"),"选中待挂纪念物")
	verify(await press_named("Hook4","挂到空钩"),"真实挂上空钩")
	await settle_ui(4)
	verify(sim.days.night.slots[4]==8,"空钩登记橘子灯")
	verify(ui.placement==-1,"挂好回到架子")
	await shot_ui("shelf-hanged")
	verify(await press_named("Charm0","选中已挂小银铃"),"选中已挂第一件")
	verify(await press_named("Hook4","和第5格占用钩交换"),"选择占用钩")
	await settle_ui(4)
	verify(sim.days.night.slots[0]==8 and sim.days.night.slots[4]==0,"两件真实交换")
	await shot_ui("shelf-swapped")
	verify(await press_named("Hook0","选中第1格橘子灯"),"点挂钩选中")
	if button_exact("收进盒里")==null:
		verify(await press_named("Charm8","重新选中橘子灯"),"恢复选中橘子灯")
	verify(await press_real_exact("收进盒里"),"收进纪念盒")
	await settle_ui(4)
	verify(sim.days.night.slots[0]==-1 and ui.placement==-1,"摘取清格")

	verify(await press_named("Charm0","选中第一件看日记"),"再次选中第一件")
	var link:=named_button("ReadCharmDay")
	verify(link!=null and link.text.contains("2026 年 12 月 26 日"),"默认最近日记")
	var latest_day:String=link.text if link!=null else ""
	await shot_ui("shelf-diary-link")
	link=button_exact(latest_day)
	var latest_clicked:bool=false
	if link!=null:latest_clicked=await click_control(link,"跳到12月26日")
	print("SHELF_LINK_DIAG stage=latest clicked=",latest_clicked," text=",latest_day," page=",ui.page," key=",ui.family_pages.key)
	verify(latest_clicked,"真实跳转最近日记")
	await settle_ui(5)
	verify(ui.page=="家庭日记" and ui.family_pages.key==20261226,"日记落在26日")
	verify(label_contains(Visits.memory_line(0))!=null,"找到完整日记原文")
	await shot_ui("shelf-diary-day26")
	verify(ui.daily.back.is_visible_in_tree(),"日记圆形返回钮")
	await click_header_control(ui.daily.back,"纪念架返回")
	await settle_ui(5)
	verify(ui.page=="手帐" and ui.section_name=="布置","返回纪念架")
	verify(ui.placement==0 and named_button("ReadCharmDay")!=null,"保留同一纪念物")
	verify(await press_real_exact("更早一天"),"切到更早日期")
	await settle_ui(3)
	link=named_button("ReadCharmDay")
	verify(link!=null and link.text.contains("2026 年 12 月 16 日"),"切到16日")
	if link!=null:
		var old_day:String=link.text
		var old_clicked:bool=await press_real_exact(old_day)
		print("SHELF_LINK_DIAG stage=old clicked=",old_clicked," text=",old_day," page=",ui.page," key=",ui.family_pages.key)
		verify(old_clicked,"真实跳转旧日记")
	await settle_ui(5)
	verify(ui.page=="家庭日记" and ui.family_pages.key==20261216,"精确落在16日")
	await shot_ui("shelf-diary-day16")
	await click_header_control(ui.daily.back,"旧日记返回")
	await settle_ui(4)
	verify(ui.page=="手帐" and ui.section_name=="布置","旧日记返回纪念架")

	shelf_record(9,25,true)
	sim.date=26
	verify(await press_real_exact("选别的"),"全收检查前取消焦点")
	await settle_ui(4)
	ui.rebuild()
	await settle_ui(5)
	verify(sim.days.night.collected()==10,"十件纪念物收集完成")
	verify(button_exact("还没收集   ·   1")==null,"全收后隐藏页签")
	for j in 10:verify(named_button("Charm%d"%j)!=null,"十件齐全 "+str(j))
	await shot_ui("shelf-all-ten")
	verify(await press_real_exact("按编号摆前五件"),"自动摆前五件")
	await settle_ui(4)
	verify(sim.days.night.slots==[0,1,2,3,4],"自动摆放状态")
	verify(button_exact("撤回摆放")!=null,"出现撤回入口")
	await shot_ui("shelf-auto")
	verify(await press_real_exact("撤回摆放"),"真实撤回摆放")
	await settle_ui(4)
	verify(button_exact("撤回摆放")==null,"撤回入口消失")

	var save_slots:Array=sim.days.night.slots.duplicate()
	var save_counts:Array=sim.days.night.counts.duplicate()
	game.user_save="user://shelf_snow_%d.cfg"%OS.get_process_id()
	game.save_game()
	await settle_ui(6)
	verify(FileAccess.file_exists(game.user_save),"隔离存档写入")
	game.load_game()
	await settle_ui(8)
	sim=game.sim
	book=sim.days.craft
	verify(sim.days.night.slots==save_slots,"读档恢复挂钩")
	verify(sim.days.night.counts==save_counts,"读档恢复收集数")
	verify(sim.days.diary.pages.has(20261216) and sim.days.diary.pages.has(20261226),"读档保留日记页")
	if not await open_shelf("shelf-reload"):return
	await shot_ui("shelf-after-load")
	for j in 5:verify(named_button("Hook%d"%j)!=null,"读档五钩可见 "+str(j))

	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	sim.days.savings.goal=""
	ui.show_page("背包")
	await settle_ui(4)
	if await press_real_exact("攒一攒"):
		await settle_ui(3)
		verify(await press_real_exact("纪念品"),"打开纪念品心愿")
		await settle_ui(3)
		var globe:=button_exact("雪夜水晶球")
		verify(globe!=null,"水晶球入口")
		check_icon(globe,"雪人","水晶球")
		var globe_text:String=globe.text if globe!=null else ""
		await shot_ui("snow-globe-entry")
		globe=button_exact(globe_text)
		var globe_clicked:bool=false
		if globe!=null:globe_clicked=await click_control(globe,"选择水晶球心愿")
		print("GLOBE_DIAG clicked=",globe_clicked," text=",globe_text," goal=",sim.days.savings.goal," page=",ui.page," pocket=",ui.daily.pocket_tab)
		verify(globe_clicked,"真实选择水晶球")
		await settle_ui(4)
		verify(sim.days.savings.goal=="globe","水晶球心愿生效")
		await shot_ui("snow-globe-goal")

	sim.done["yard_snow"]={"v":1,"scarf":0,"face":0,"hat":0,"memory":-1,"rounds":0,"bare":true}
	verify(Craft.stamp_look(sim).size()==3,"雪人夹具可用")
	book.entries.clear()
	book.draft=Craft.blank()
	ui.show_page("手工台")
	await settle_ui(5)
	verify(ui.page=="手工台" and ui.craft_menu._tab==0,"手工台创作页")
	if not await press_real_exact("雪人"):return
	await settle_ui(3)
	verify(ui.craft_menu._tool==Craft.SNOW,"选中雪人章")
	var pad:=ui.content.find_child("CraftPaper",true,false) as Control
	verify(pad!=null,"手工画布")
	if pad==null or not await click_control(pad,"盖雪人章",false):return
	await settle_ui(5)
	verify(book.draft.marks.size()==1,"只有一枚雪人章")
	if not book.draft.marks.is_empty():
		var mark:Dictionary=book.draft.marks[0]
		verify(int(mark.motif)==Craft.SNOW,"章型为雪人")
		verify(mark.snow.size()==3 and int(mark.snow[0])==0 and int(mark.snow[2])==-1,"章记下完整造型")
	await shot_ui("craft-snow-only")
	if not await press_real_exact("预览"):return
	await settle_ui(4)
	var title_edit:LineEdit=null
	for edit_node in ui.content.find_children("*","LineEdit",true,false):
		var candidate:=edit_node as LineEdit
		if candidate!=null and candidate.is_visible_in_tree():
			title_edit=candidate
			break
	verify(title_edit!=null,"作品名输入框")
	if title_edit==null:return
	title_edit.text="雪人拼图样"
	title_edit.text_changed.emit(title_edit.text)
	await settle_ui(3)
	await shot_ui("craft-snow-preview")
	if not await press_real_exact("完成作品"):return
	await settle_ui(6)
	verify(book.entries.size()==1 and ui.craft_menu._tab==2,"进入作品册")
	if book.entries.size()!=1:return
	verify(book.entry(0).state==Craft.HOME and book.entry(0).owner==sim.selected,"作品归属当前角色")
	var saved_marks:Array=book.entry(0).design.marks
	verify(saved_marks.size()==1 and int(saved_marks[0].motif)==Craft.SNOW,"存档作品只有雪人章")
	await shot_ui("craft-album-front")

	# 目录入口只在两件以上出现。用另一件普通作品做对照，也验证筛选不混行。
	if not await press_real_exact("创作"):return
	await settle_ui(4)
	verify(ui.craft_menu._tab==0,"回到创作做对照作品")
	if not await press_real_exact("星星"):return
	await settle_ui(3)
	verify(ui.craft_menu._tool==2,"选中普通星星章")
	pad=ui.content.find_child("CraftPaper",true,false) as Control
	verify(pad!=null,"对照画布")
	if pad==null or not await click_control(pad,"盖星星章",false):return
	await settle_ui(5)
	verify(book.draft.marks.size()==1 and int(book.draft.marks[0].motif)==2,"普通作品只有星星章")
	if not await press_real_exact("预览"):return
	await settle_ui(4)
	title_edit=null
	for edit_node in ui.content.find_children("*","LineEdit",true,false):
		var candidate:=edit_node as LineEdit
		if candidate!=null and candidate.is_visible_in_tree():
			title_edit=candidate
			break
	verify(title_edit!=null,"对照作品名输入框")
	if title_edit==null:return
	title_edit.text="普通对照样"
	title_edit.text_changed.emit(title_edit.text)
	await settle_ui(3)
	await shot_ui("craft-control-preview")
	if not await press_real_exact("完成作品"):return
	await settle_ui(6)
	verify(book.entries.size()==2 and ui.craft_menu._tab==2,"进入两件作品册")
	if book.entries.size()!=2:return
	verify(int(book.entry(1).design.marks[0].motif)==2,"对照作品编号稳定")
	verify(Craft.notes(book.entry(1),20261226).is_empty(),"对照作品没有虚构留言")

	if not await press_real_exact("目录"):return
	await settle_ui(4)
	verify(ui.craft_menu._browsing,"作品目录")
	verify(button_exact("1号  雪人拼图样")!=null,"目录雪人行")
	verify(button_exact("2号  普通对照样")!=null,"目录对照行")
	await shot_ui("craft-directory")
	if not await press_real_exact("雪人"):return
	await settle_ui(3)
	verify(ui.craft_menu._group==Craft.ShelfView.SNOWMEN,"雪人筛选")
	verify(button_exact("1号  雪人拼图样")!=null,"雪人筛选保留目标")
	verify(button_exact("2号  普通对照样")==null,"雪人筛除对照件")
	await shot_ui("craft-directory-snow")
	if not await press_real_exact("1号  雪人拼图样"):return
	await settle_ui(4)
	verify(ui.craft_menu._browsing==false and ui.craft_menu._selected==0 and ui.craft_menu._tab==2,"目录回到雪人件")
	await shot_ui("craft-album-selected")

	# place 会收起页面。重新打开同一件作品后，再在26日真实赠送。
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	sim.date=26
	sim.minutes=17.*60.
	ui.show_page("手工台")
	await settle_ui(5)
	verify(ui.page=="手工台" and ui.craft_menu._tab==2 and ui.craft_menu._selected==0,"赠送前保留雪人件")
	await shot_ui("craft-gift-entry")
	if not await press_real_exact("送给 Bobo"):return
	await settle_ui(6)
	var gifted:Dictionary=book.entry(0)
	print("SHELF_GIFT_DIAG owner=",gifted.get("owner",-9)," history=",gifted.get("history",[]))
	verify(gifted.owner==1,"作品归属Bobo")
	verify(gifted.history.any(func(e):return e[0]==Craft.GIFT and e[1]==0 and e[2]==1 and e[3]==20261226),"赠送记录")
	var gift_text:String=book.gift_text(0,1)
	verify(sim.days.diary.pages[20261226].lines.any(func(line):return line.detail==gift_text),"赠送写入家庭日记数据")
	ui.show_page("家庭日记")
	await settle_ui(5)
	verify(ui.page=="家庭日记" and ui.family_pages.key==20261226,"赠送后日记落26日")
	verify(label_exact(gift_text)!=null,"赠送写入家庭日记页面")
	await shot_ui("craft-gift-diary")
	ui.show_page("手工台")
	await settle_ui(5)

	# 生产只在跨日后从赠送事件生成留言背面。
	sim.date=27
	sim.minutes=10.*60.
	ui.rebuild()
	await settle_ui(5)
	verify(Craft.notes(gifted,20261227).size()==1,"27日出现可读赠送事件")
	verify(button_exact("送给 Bobo")==null,"已赠作品不再重复送礼")
	if not await press_real_exact("翻面看留言"):return
	await settle_ui(5)
	verify(ui.content.find_child("CraftBack",true,false)!=null,"留言背面页")
	verify(label_exact("给 Nobi")!=null,"留言收件人是赠送人")
	verify(label_exact("Bobo")!=null,"留言署名Bobo")
	verify(label_exact("这条莓果红围巾，我一眼就认出来了。等天冷了，我也想给你围一条。")!=null,"Bobo真实回信")
	verify(label_exact("2026 年 12 月 26 日  收到")!=null,"留言收到日期")
	await shot_ui("craft-message-back")
	if not await press_real_exact("翻回正面"):return
	await settle_ui(4)
	await shot_ui("craft-album-before-puzzle")
	if not await press_real_exact("做成拼图"):return
	await settle_ui(5)
	verify(ui.page=="家庭游戏" and ui.daily.game_tab=="家庭拼图","拼图页")
	var puzzle_menu=ui.games_menu.puzzles
	verify(puzzle_menu.work==0 and puzzle_menu.mode=="选画","拼图使用同一作品")
	verify(label_exact("1号  雪人拼图样")!=null,"拼图标题保留完整名")
	await shot_ui("puzzle-work-source")
	if not await press_real_exact("6 块　随手拼"):return
	await settle_ui(3)
	verify(puzzle_menu.count==6,"选择六块")
	if not await press_real_exact("摊开拼图"):return
	await settle_ui(5)
	if not await solve_puzzle(6,"shelf-snow-puzzle6"):return
	if not await press_real_exact("再挑一幅"):return
	await settle_ui(4)
	if not await press_real_exact("12 块　慢慢拼"):return
	await settle_ui(3)
	verify(puzzle_menu.count==12,"选择十二块")
	if not await press_real_exact("摊开拼图"):return
	await settle_ui(5)
	if not await solve_puzzle(12,"shelf-snow-puzzle12"):return
	if not await press_real_exact("再挑一幅"):return
	await settle_ui(4)
	verify(puzzle_menu.mode=="选画","十二块完成回到选画")
	verify(ui.daily.back.is_visible_in_tree(),"拼图返回入口")
	await click_header_control(ui.daily.back,"拼图返回手工台")
	await settle_ui(5)
	verify(ui.page=="手工台" and ui.craft_menu._tab==2,"返回作品册")
	await shot_ui("craft-return-from-puzzle")


func b3_day(remainder:int)->int:
	for day in range(1,29):
		var stamp:int=int(Time.get_unix_time_from_datetime_dict({"year":sim.year,"month":sim.month,"day":day}))
		if int(floor(float(stamp)/86400.))%4==remainder:return day
	verify(false,"日序 "+str(remainder))
	return 24


func b3_card_text(card:Dictionary,key:String)->String:
	# 属性式 card.tag 会写入 StringName 键；普通字典字面量则是 String 键。
	# 两类卡片都只有一个字符串值，就是纸签标题。
	for value:Variant in card.values():
		if value is String or value is StringName:return String(value)
	return ""

func b3_review()->void:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var book=sim.days.kitchen
	verify(book.entries.is_empty(),"B3 从空手帐开始")
	var appdata:String=OS.get_environment("APPDATA").replace("\\","/")
	var allowed_userdata:String=folder.path_join("userdata").replace("\\","/").simplify_path()
	var actual_userdata:String=appdata.replace("\\","/").simplify_path()
	var godot_user:String=OS.get_user_data_dir().replace("\\","/").simplify_path()
	verify(actual_userdata==allowed_userdata,"B3 APPDATA在本轮唯一目录")
	verify(godot_user.begins_with(actual_userdata),"B3 Godot用户目录在隔离APPDATA内")
	verify(sim.bag.receive_parcel({"胡萝卜":8,"牛奶":8,"鸡蛋":2,"玉米":4}),"B3 备料入隔离档")
	verify(sim.bag.store_harvest("胡萝卜",12),"B3 记录真实后院收成")
	sim.days.tale.key=sim.days.tale.DAILY
	sim.select(0)
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	ui.show_page("家庭厨房")
	await settle_ui(4)
	var first_card:={}
	var first_stock:Dictionary=sim.bag.dump()
	verify(menu._recommend(first_card)=="胡萝卜浓汤" and first_card.is_empty(),"日常首次推荐胡萝卜浓汤")
	verify(sim.bag.dump()==first_stock,"首次推荐不扣库存")
	var base_plan:Dictionary=book.Recipes.recipe("胡萝卜浓汤")
	var base_id:int=book.cook(sim,base_plan)
	verify(base_id>=0,"B3 真实煮汤 "+book.error)
	if base_id<0:return
	print("B3_BASE id=",base_id," plan_equal=",book.entries[base_id].plan==base_plan," left=",book.left(base_id)," portions=",book.Recipes.resolve(base_plan).portions)
	verify(book.entries[base_id].plan==base_plan,"胡萝卜浓汤真实配方")
	verify(book.left(base_id)==1,"一锅汤只占一份")
	verify(book.practice(0)==1,"真实下厨记熟练")
	menu._open_entry(base_id)
	await settle_ui(4)
	verify(menu.screen=="出锅" and menu.selected==base_id,"B3 成品页")
	verify(await press_contains("上桌、送给伙伴或试味"),"展开分餐")
	verify(await press_exact("Bobo 尝尝"),"真实请 Bobo 尝味")
	print("B3_TASTE tasted=",book.entries[base_id].tasted," left=",book.left(base_id)," menu_message=",menu.message)
	verify(book.entries[base_id].tasted==[1],"Bobo试味记录本人")
	verify(book.left(base_id)==1,"试味不消耗份数")
	var corn_idea:Dictionary=book.Practice.variation(base_plan,1)
	verify(corn_idea.change=="加玉米 ×1" and int(corn_idea.plan.items.get("玉米",0))==1,"Bobo建议加玉米")
	verify(label_exact("Bobo　咬到玉米粒的时候，会不会更甜？")!=null,"Bobo建议文字可见")
	verify(button_contains("加玉米 ×1")!=null,"Bobo建议卡片入口")
	await press_exact("Bobo")
	verify(book.favorites.get(1,-1)==base_id,"记下Bobo真实偏爱")
	var corn_button:=button_contains("加玉米 ×1")
	var corn_scroll:=ui.content.get_parent() as ScrollContainer
	verify(corn_button!=null and corn_scroll!=null,"Bobo建议入口和滚动容器")
	if corn_button!=null and corn_scroll!=null:
		verify(await scroll_recipe_last(corn_button,corn_scroll,"B3 Bobo建议入口"),"Bobo建议入口完整可见")
	await shot_ui("b3-bobo-corn-card")
	await press_exact("Bobo")
	verify(not book.favorites.has(1),"Bobo偏爱可取消")
	await press_exact("Bobo")
	verify(book.favorites.get(1,-1)==base_id,"取消后重新记偏爱")

	var improved_id:int=book.cook(sim,corn_idea.plan)
	verify(improved_id>=0,"照Bobo建议真实煮汤 "+book.error)
	if improved_id<0:return
	menu._open_entry(improved_id)
	await settle_ui(4)
	verify(await press_contains("上桌、送给伙伴或试味"),"改良汤展开分餐")
	verify(await press_exact("Bobo 尝尝"),"改良汤请本人Bobo尝")
	var recognized:String=book.Practice.recognize(book,improved_id,1)
	verify("玉米" in menu.message and "尝出来了" in menu.message,"Bobo本人认出加玉米")
	verify("玉米" in recognized and "多放了玉米" in recognized,"识别记录含加玉米")
	verify(book.Practice.recognize(book,improved_id,2)=="" and book.entries[improved_id].tasted==[1],"识别只认本人")
	await press_exact("Bobo")
	verify(book.favorites.get(1,-1)==improved_id,"偏爱切换到改良汤")

	var stable_entries:int=book.entries.size()
	var stable_practice:int=book.practice(0)
	var stable_bag:Dictionary=sim.bag.dump()
	sim.date=b3_day(0)
	menu.hints=true
	var favorite_card:={}
	var favorite_name:String=menu._recommend(favorite_card)
	print("B3_FAVORITE card=",favorite_card," improved=",book.entries[improved_id].plan)
	verify(favorite_card.get("tag","")=="Bobo 喜欢的做法","首页偏爱标签")
	verify(favorite_card.plan==book.entries[improved_id].plan,"首页轮到真实偏爱")
	verify(favorite_name=="胡萝卜浓汤","偏爱卡片仍是真实汤名")
	menu._go("首页")
	await settle_ui(4)
	await shot_ui("b3-favorite-card")
	verify(await press_exact("看看做法    ·    "+favorite_name),"打开偏爱卡片")
	verify(menu.screen=="料理台" and menu.draft==favorite_card.plan,"卡片保留改良配方")
	verify(sim.bag.dump()==stable_bag and book.entries.size()==stable_entries and book.practice(0)==stable_practice,"打开偏爱不扣库存不涨记录")
	menu._go("首页")

	sim.date=b3_day(2)
	var try_card:={}
	var try_name:String=menu._recommend(try_card)
	var expected_try:Dictionary=book.Practice.variation(book.entries[improved_id].plan,1)
	print("B3_TRY card=",try_card," expected=",expected_try)
	verify(try_card.get("tag","").begins_with("Bobo 的主意"),"首页试味标签")
	verify(try_card.plan==expected_try.plan,"首页轮到试味主意")
	menu._go("首页")
	await settle_ui(4)
	await shot_ui("b3-nexttry-card")
	var try_stock:Dictionary=sim.bag.dump()
	verify(await press_exact("看看做法    ·    "+try_name),"打开试味卡片")
	verify(menu.draft==expected_try.plan and expected_try.plan!=book.entries[improved_id].plan,"试味卡片保留新改良")
	verify(sim.bag.dump()==try_stock and book.entries.size()==stable_entries and book.practice(0)==stable_practice,"打开试味不扣库存不涨记录")
	menu._go("首页")

	sim.date=b3_day(1)
	var fresh_card:={}
	var fresh_name:String=menu._recommend(fresh_card)
	print("B3_FRESH card=",fresh_card," name=",fresh_name," harvest_carrot=",sim.bag.harvested(0,"胡萝卜")," stock_carrot=",sim.bag.kitchen_stock(0,"胡萝卜"))
	var fresh_tag:String=b3_card_text(fresh_card,"tag")
	var fresh_plan:Dictionary=menu.Recipes.recipe(fresh_name)
	var fresh_needs:Dictionary=menu.Recipes.needs(fresh_plan)
	var fresh_source:Dictionary=sim.bag.preview_harvest(0,fresh_needs)
	print("B3_FRESH_SOURCE needs=",fresh_needs," source=",fresh_source)
	verify(fresh_tag=="用上后院的收成" or fresh_tag=="用上河里钓的鱼","收成推荐使用完整短句")
	verify(not fresh_source.is_empty(),"收成推荐有真实采收来源")
	var expected_fresh_tag:String="用上河里钓的鱼" if fresh_source.has("鲜鱼") else "用上后院的收成"
	verify(fresh_tag==expected_fresh_tag,"收成短句匹配实际取料来源")
	for source_item:Variant in fresh_source:
		var source_key:String=String(source_item)
		verify(source_key in sim.bag.HARVEST and fresh_needs.has(source_key),"收成来源是配方原料")
		verify(int(fresh_source[source_item])>0 and int(fresh_source[source_item])<=int(fresh_needs[source_key]),"收成用量不超过配方")
	verify(book.Recipes.valid(menu.Recipes.recipe(fresh_name)) and menu._short(menu.Recipes.needs(menu.Recipes.recipe(fresh_name))).is_empty(),"收成推荐可做")
	verify(sim.bag.dump()==stable_bag,"收成预览不扣库存")
	sim.date=b3_day(3)
	var normal_card:={}
	var normal_name:String=menu._recommend(normal_card)
	var normal_plan:Dictionary=menu.Recipes.recipe(normal_name)
	verify(normal_card.is_empty() and book.Recipes.valid(normal_plan) and menu._short(menu.Recipes.needs(normal_plan)).is_empty(),"首页可轮到普通食谱")
	verify(sim.bag.dump()==stable_bag and book.entries.size()==stable_entries and book.practice(0)==stable_practice,"推荐轮换不涨记录")

	sim.date=b3_day(2)
	menu.hints=false
	var hidden_card:={}
	var hidden_name:String=menu._recommend(hidden_card)
	var hidden_plan:Dictionary=menu.Recipes.recipe(hidden_name)
	var hidden_tag:String=b3_card_text(hidden_card,"tag")
	print("B3_HIDDEN card=",hidden_card," name=",hidden_name)
	verify(not hidden_tag.begins_with("Bobo 的主意"),"关闭提示不露出伙伴主意")
	verify(book.Recipes.valid(hidden_plan) and menu._short(menu.Recipes.needs(hidden_plan)).is_empty(),"关闭提示仍推荐可做菜")
	menu._go("首页")
	await settle_ui(4)
	verify(button_contains(" 的主意　·　")==null,"关闭提示不显示未知建议")
	menu.hints=true

	var corn_count:int=sim.bag.kitchen_stock(0,"玉米")
	verify(corn_count>0 and sim.bag.take_ingredients(0,{"玉米":corn_count}),"移除玉米构造缺料")
	sim.date=b3_day(2)
	var missing_card:={}
	var missing_name:String=menu._recommend(missing_card)
	var missing_plan:Dictionary=menu.Recipes.recipe(missing_name)
	var missing_tag:String=b3_card_text(missing_card,"tag")
	print("B3_MISSING card=",missing_card," name=",missing_name)
	verify(not missing_tag.begins_with("Bobo 的主意"),"缺原料不抢出伙伴主意")
	verify(book.Recipes.valid(missing_plan) and menu._short(menu.Recipes.needs(missing_plan)).is_empty(),"缺原料时推荐能做的菜")
	menu.hints=true

	var saved:Dictionary=book.save()
	var isolated:KitchenBook=KitchenBook.new()
	verify(isolated.restore(saved),"家庭手帐独立读档")
	verify(isolated.favorites==book.favorites,"读档保留真实偏爱")
	isolated.favorites.clear()
	isolated.entries.append({})
	verify(book.favorites.get(1,-1)==improved_id and book.entries.size()==stable_entries,"修改副本不影响家庭")
	verify(book.restore(saved),"原家庭读回相同状态")
	verify(book.favorites.get(1,-1)==improved_id and book.entries.size()==stable_entries,"家庭状态复开不涨")


func b6_cook(book:KitchenBook,plan:Dictionary,day:int,label:String)->int:
	sim.date=day%100
	sim.minutes=12.*60.
	var id:int=book.cook(sim,plan)
	verify(id>=0,"B6 真实做 "+label+" "+book.error)
	if id<0:return -1
	var entry:Dictionary=book.entries[id]
	var result:Dictionary=book.Recipes.resolve(plan)
	print("B6_COOK ",label," day=",day," id=",id," dish=",result.dish," prepared=",entry.get("prepared",-1))
	verify(entry.get("prepared",-1)==day,"B6 "+label+"写入真实开锅日期")
	var leaf:Dictionary=sim.days.diary.pages.get(day,{})
	var recorded:bool=false
	for line in leaf.get("lines",[]):
		if line.kind=="厨房" and String(line.detail).begins_with("做了"):recorded=true
	verify(recorded,"B6 "+label+"进入真实日记")
	return id


func b6_restricted(tale_key:String)->void:
	var old_key:String=sim.days.tale.key
	var old_line:int=sim.days.tale.line
	var old_away:bool=sim.days.tale.away
	sim.days.tale.key=tale_key
	sim.days.tale.line=0
	sim.days.tale.away=false
	game.ui.rebuild()
	await settle_ui(4)
	print("B6_ACTIVE key=",tale_key," active=",sim.days.tale.active()," page=",game.ui.page," meal=",game.ui.family_pages.meal)
	verify(game.ui.page=="家庭日记","活动中仍在原日记页")
	verify(button_exact("带回厨房试试")==null,"活动中隐藏带回厨房")
	var before_page:String=game.ui.page
	game.ui.kitchen_menu.from_diary(game.ui,game.ui.family_pages.key,game.ui.family_pages.meal,false)
	await settle_ui(3)
	verify(game.ui.page==before_page,"活动中不能直接带入厨房")
	sim.days.tale.key=old_key
	sim.days.tale.line=old_line
	sim.days.tale.away=old_away
	game.ui.rebuild()
	await settle_ui(4)
	verify(button_exact("带回厨房试试")!=null,"离开活动恢复带回厨房")


func b6_review()->void:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var diary=sim.days.diary
	var book=sim.days.kitchen
	var appdata:String=OS.get_environment("APPDATA").replace("\\","/")
	var actual_userdata:String=appdata.replace("\\","/").simplify_path()
	var allowed_userdata:String=folder.path_join("userdata").replace("\\","/").simplify_path()
	var godot_user:String=OS.get_user_data_dir().replace("\\","/").simplify_path()
	verify(actual_userdata==allowed_userdata,"B6 APPDATA在本轮唯一目录")
	verify(godot_user.begins_with(actual_userdata),"B6 Godot用户目录在隔离APPDATA内")
	verify(book.entries.is_empty() and diary.pages.is_empty(),"B6 从隔离空档开始")
	sim.select(0)
	sim.days.tale.key="end"
	place(1,Vector2(14.55,2.05),.2)
	verify(sim.bag.receive_parcel({"胡萝卜":6,"牛奶":5,"鲜鱼":2,"草莓":2,"面粉":2,"鸡蛋":2,"玉米":2}),"B6 隔离备料")

	var yesterday:int=Diary.day(sim)-1
	var today:int=Diary.day(sim)
	var old_soup:Dictionary=book.Recipes.recipe("胡萝卜浓汤")
	var plain_soup:Dictionary=book.Recipes.recipe("胡萝卜浓汤")
	var corn_soup:Dictionary=book.Recipes.recipe("胡萝卜浓汤")
	var dark_plan:Dictionary=book.Recipes.plan("煎炒",{"鲜鱼":1,"草莓":1})
	var cake_plan:Dictionary=book.Recipes.recipe(book.Recipes.BASE_NAME)
	corn_soup.items["玉米"]=1
	verify(book.Recipes.valid(old_soup) and book.Recipes.valid(plain_soup) and book.Recipes.valid(corn_soup),"B6 汤配方有效")
	verify(book.Recipes.valid(dark_plan) and book.Recipes.resolve(dark_plan).dish==book.Recipes.DARK,"B6 自由配方判定黑暗料理")
	verify(book.Recipes.valid(cake_plan) and book.Recipes.resolve(cake_plan).portions==5,"B6 基础胚是5份蛋糕")

	var old_id:int=b6_cook(book,old_soup,yesterday,"昨天的汤")
	if old_id<0:return
	var cake_id:int=b6_cook(book,cake_plan,yesterday,"昨天的蛋糕")
	if cake_id<0:return
	var dark_id:int=b6_cook(book,dark_plan,today,"黑暗料理")
	if dark_id<0:return
	var plain_id:int=b6_cook(book,plain_soup,today,"今天普通汤")
	if plain_id<0:return
	var corn_id:int=b6_cook(book,corn_soup,today,"今天玉米汤")
	if corn_id<0:return
	verify(book.cut(cake_id),"B6 真实切开蛋糕")
	verify(book.entries[cake_id].cut and book.left(cake_id)==5,"B6 切片后有5份")
	verify(book.Recipes.resolve(book.entries[old_id].plan).dish=="胡萝卜浓汤","昨天同名汤")
	verify(book.Recipes.resolve(book.entries[plain_id].plan).dish=="胡萝卜浓汤","今天同名普通汤")
	verify(book.Recipes.resolve(book.entries[corn_id].plan).dish=="胡萝卜浓汤","今天同名玉米汤")
	verify(book.entries[plain_id].plan!=book.entries[corn_id].plan,"同名汤配料不同")
	verify(book.cooked_on(today)==[corn_id,plain_id,dark_id],"今天先放最近一锅")
	verify(book.cooked_on(yesterday)==[cake_id,old_id],"昨天先放最近一锅")
	verify(book.practice(0)==5,"真实下厨记录5次")
	verify(not book.pack_meal(sim,[{"id":dark_id,"slot":0}],1,"竹编盒"),"黑暗料理不能装盒")
	verify(book.packs.is_empty(),"黑暗料理误触不产生饭盒")

	var saved_days:Dictionary=sim.days.save()
	var save_path:String=folder.path_join("b6-save.cfg")
	verify(sim.save_at(save_path),"B6 写隔离存档 "+save_path)
	verify(FileAccess.file_exists(save_path),"B6 存档文件存在")
	sim.date=1
	verify(sim.read_at(save_path),"B6 读回隔离存档")
	verify(sim.date==today%100,"B6 读回游戏日期")
	book=sim.days.kitchen
	diary=sim.days.diary
	verify(book.save()==saved_days.kitchen,"B6 厨房日期和做法完整读回")
	verify(diary.save()==saved_days.diary,"B6 日记完整读回")
	verify(book.cooked_on(today)==[corn_id,plain_id,dark_id],"读回后今天仍是最新优先")
	verify(book.cooked_on(yesterday)==[cake_id,old_id],"读回后昨天仍是最新优先")
	print("B6_SAVE ",save_path)

	for bad:int in [20260230,20260132,20261301,20260100,20251231]:
		verify(not Diary._date_ok(bad),"B6 拒绝不合法日期 "+str(bad))
		verify(book.cooked_on(bad).is_empty(),"B6 非法日期找不到菜")
	var bad_diary:Diary=Diary.new()
	var invalid_leaf:Dictionary={"lines":[],"photos":[],"cover":"","sticker":0}
	var bad_pages:Dictionary={"version":1}
	bad_pages.pages={20260230:invalid_leaf}
	verify(not bad_diary.restore(bad_pages) and bad_diary.pages.is_empty(),"B6 日记拒绝非法页键")
	var bad_book_data:Dictionary=book.save()
	bad_book_data.entries[0]["prepared"]=20260230
	var bad_book:KitchenBook=KitchenBook.new()
	verify(not bad_book.restore(bad_book_data) and bad_book.entries.is_empty(),"B6 厨房拒绝非法prepared")

	var legacy:Dictionary=book.save()
	for entry in legacy.entries:entry.erase("prepared")
	var legacy_book:KitchenBook=KitchenBook.new()
	verify(legacy_book.restore(legacy),"B6 接受旧档无prepared")
	verify(legacy_book.entries.size()==book.entries.size(),"B6 旧档条目保留")
	var no_guess:bool=true
	for entry in legacy_book.entries:no_guess=no_guess and not entry.has("prepared")
	verify(no_guess,"B6 旧档不虚构日期")
	verify(legacy_book.cooked_on(today).is_empty() and legacy_book.cooked_on(yesterday).is_empty(),"B6 旧日记不猜菜")

	for i in range(20):
		sim.days.diary.record(sim,"隔离滚动",[0],"第%02d行　这一行用于检查真实可滚页面中的触屏手势。"%[i+1])
	verify(sim.days.diary.pages[today].lines.size()>=20,"B6 隔离日记有足够行数")

	ui.show()
	ui.render()
	ui.show_page("小家的日常")
	await settle_ui(4)
	verify(ui.page=="生活","B6 进入生活今天")
	verify(await press_exact("家庭日记"),"B6 通过真实入口打开日记")
	await settle_ui(4)
	verify(ui.page=="家庭日记","B6 家庭日记页")
	verify(ui.daily.back.is_visible_in_tree(),"B6 日记圆形返回钮")
	verify(ui.family_pages.key==today,"B6 首次进入今天")
	ui.daily.back.pressed.emit()
	await settle_ui(4)
	verify(ui.page=="生活","B6 日记返回生活")
	verify(await press_exact("家庭日记"),"B6 旧档检查前真实进入日记")
	await settle_ui(4)
	var real_kitchen:KitchenBook=sim.days.kitchen
	sim.days.kitchen=legacy_book
	ui.family_pages.key=yesterday
	ui.family_pages.meal=-1
	ui.rebuild()
	await settle_ui(4)
	verify(ui.page=="家庭日记" and button_contains("的味道")==null,"旧档日记页不显示味道")
	sim.days.kitchen=real_kitchen
	book=real_kitchen
	ui.family_pages.key=today
	ui.family_pages.meal=-1
	ui.rebuild()
	await settle_ui(4)
	verify(ui.page=="家庭日记" and ui.family_pages.key==today,"旧档检查后恢复今天页")
	ui.show_page("小家的日常")
	await settle_ui(4)
	verify(await press_exact("家庭日记"),"B6 再次通过真实入口打开日记")
	await settle_ui(4)
	verify(ui.page=="家庭日记" and ui.family_pages.key==today,"B6 重新进入今天")

	var collapsed:=button_exact("今天的味道")
	var collapsed_scroll:ScrollContainer=ui.content.get_parent() as ScrollContainer
	verify(collapsed!=null and collapsed_scroll!=null,"B6 今天味道入口")
	if collapsed!=null and collapsed_scroll!=null:
		verify(await scroll_recipe_last(collapsed,collapsed_scroll,"B6今天味道"),"今天味道入口可见")
	await shot_ui("b6-flavor-collapsed")
	if ui.phone:
		var before_swipe:int=collapsed_scroll.scroll_vertical
		var swipe_bar:=collapsed_scroll.get_v_scroll_bar()
		var scroll_range:int=roundi(swipe_bar.max_value-swipe_bar.page)
		print("B6_TOUCH_SCROLL before=",before_swipe," range=",scroll_range)
		if scroll_range>0:
			await drag_once(collapsed_scroll,-112)
			print("B6_TOUCH_SCROLL after=",collapsed_scroll.scroll_vertical," delta=",collapsed_scroll.scroll_vertical-before_swipe)
			verify(collapsed_scroll.scroll_vertical>before_swipe,"家庭日记触屏滑动生效")
			verify(collapsed_scroll.scroll_vertical<=scroll_range,"家庭日记触屏滚动不超过上限")
		else:
			await settle_ui(4)
			verify(collapsed_scroll.scroll_vertical==before_swipe,"家庭日记无可滚空间时不误滚")
		verify(ui.page=="家庭日记" and ui.family_pages.meal==-1,"滑动不误触味道")
		verify(await scroll_recipe_last(collapsed,collapsed_scroll,"B6今天味道回位"),"滑动后入口可按")
	if not await press_real_exact("今天的味道"):return
	await settle_ui(4)
	verify(ui.family_pages.meal==corn_id,"B6 今天先开最近一锅")
	verify(book.entries[ui.family_pages.meal].plan==corn_soup,"B6 展开保留玉米汤配料")
	await shot_ui("b6-flavor-expanded")
	var previous:=button_any_exact("‹ 上一道")
	verify(previous!=null and previous.disabled,"B6 最新一锅无上一道")
	verify(await press_real_exact("下一道 ›"),"B6 翻到今天普通汤")
	await settle_ui(4)
	verify(ui.family_pages.meal==plain_id and book.entries[plain_id].plan==plain_soup,"B6 同日第二锅配料正确")
	verify(await press_real_exact("下一道 ›"),"B6 翻到黑暗料理")
	await settle_ui(4)
	verify(ui.family_pages.meal==dark_id and book.entries[dark_id].plan==dark_plan,"B6 同日第三锅保留自由配方")
	verify(await press_real_exact("‹ 上一道"),"B6 返回上一锅")
	await settle_ui(4)
	verify(ui.family_pages.meal==plain_id,"B6 同日翻回普通汤")
	verify(await press_real_contains("收起做法"),"B6 收起同日做法")
	await settle_ui(4)
	verify(ui.family_pages.meal==-1,"B6 收起后回到列表")

	verify(await press_exact("‹ 前一页"),"B6 真实翻到昨天")
	await settle_ui(4)
	verify(ui.family_pages.key==yesterday and ui.family_pages.meal==-1,"B6 昨天页状态")
	verify(button_exact("那天的味道")!=null,"B6 昨天显示那天的味道")
	verify(await press_real_exact("那天的味道"),"B6 打开昨天最新一锅")
	await settle_ui(4)
	verify(ui.family_pages.meal==cake_id,"B6 昨天先开蛋糕")
	verify(book.entries[cake_id].cut and book.left(cake_id)==5,"B6 甜品页保留切片状态")
	var cake_nodes:Array=[]
	for node in ui.content.find_children("*","Control",true,false):
		var control:Control=node
		var script:Script=control.get_script()
		if script!=null and script.resource_path.ends_with("kitchen_cake.gd"):cake_nodes.append(control)
	verify(not cake_nodes.is_empty(),"B6 甜品页有真实蛋糕画")
	await shot_ui("b6-flavor-dessert")
	verify(await press_real_exact("下一道 ›"),"B6 昨天翻到旧汤")
	await settle_ui(4)
	verify(ui.family_pages.meal==old_id and book.entries[old_id].prepared==yesterday,"B6 昨天第二锅日期正确")
	verify(await press_real_contains("收起做法"),"B6 收起昨天做法")
	await settle_ui(4)
	verify(button_exact("今天")!=null and await press_exact("今天"),"B6 真实回到今天")
	await settle_ui(4)
	verify(ui.family_pages.key==today and ui.family_pages.meal==-1,"B6 今天页恢复")
	verify(await press_exact("‹ 前一页"),"B6 再次翻回昨天")
	await settle_ui(4)
	verify(ui.family_pages.key==yesterday and ui.family_pages.meal==-1,"B6 回到那天仍是那一页")
	var reopen_cake:=button_exact("那天的味道")
	var reopen_scroll:ScrollContainer=ui.content.get_parent() as ScrollContainer
	var expected_return_scroll:=-1
	if reopen_cake!=null and reopen_scroll!=null:
		verify(await scroll_recipe_last(reopen_cake,reopen_scroll,"B6蛋糕展开前"),"B6 蛋糕入口滚到可见位置")
		expected_return_scroll=reopen_scroll.scroll_vertical
		print("B6_REOPEN_SCROLL expected=",expected_return_scroll," max=",roundi(reopen_scroll.get_v_scroll_bar().max_value-reopen_scroll.get_v_scroll_bar().page))
	verify(await press_real_exact("那天的味道"),"B6 重新展开甜品")
	await settle_ui(4)
	verify(ui.family_pages.meal==cake_id,"B6 回到那天仍开甜品")

	var cake_close:=button_contains("收起做法")
	verify(cake_close!=null and cake_close.is_visible_in_tree(),"B6 蛋糕页收起按钮可按")
	if cake_close!=null:
		if ui.phone:verify(await tap_visible(cake_close,"触摸 蛋糕收起"),"B6 触屏真实收起蛋糕")
		else:
			cake_close.pressed.emit()
			await process_frame
	await settle_ui(5)
	verify(ui.family_pages.meal==-1,"B6 蛋糕页真实收起")
	if expected_return_scroll>=0:verify(collapsed_scroll.scroll_vertical==expected_return_scroll,"B6 收起恢复真实列表滚动")
	print("B6_RETURN_SCROLL expected=",expected_return_scroll," actual=",collapsed_scroll.scroll_vertical)
	verify(await press_real_exact("那天的味道"),"B6 恢复滚动后重新打开蛋糕")

	await b6_restricted("paper")
	var stable_bag:Dictionary=sim.bag.dump()
	var stable_entries:int=book.entries.size()
	var stable_practice:int=book.practice(0)
	verify(await press_contains("收起做法"),"B6 活动检查后收起做法")
	await settle_ui(4)
	ui.show_page("家庭厨房")
	await settle_ui(4)
	verify(await press_contains("看看做法"),"B6 制造未完成料理草稿")
	verify(menu.has_draft(book) and menu.pending,"B6 料理草稿存在")
	var old_draft:Dictionary=menu.draft.duplicate(true)
	ui.show_page("家庭日记")
	await settle_ui(4)
	verify(ui.page=="家庭日记" and ui.family_pages.key==yesterday,"B6 草稿期间返回原日记页")
	verify(button_exact("那天的味道")!=null,"B6 草稿期间昨天列表可见")
	verify(await press_real_exact("那天的味道"),"B6 草稿期间重新展开甜品")
	await settle_ui(4)
	verify(ui.family_pages.meal==cake_id,"B6 草稿期间展开原甜品")
	verify(button_exact("带回厨房试试")!=null,"B6 草稿期间入口仍在")
	var recipe_confirm_entry:=button_exact("带回厨房试试")
	var recipe_confirm_scroll:ScrollContainer=ui.content.get_parent() as ScrollContainer
	var recipe_return_scroll:=-1
	if recipe_confirm_entry!=null and recipe_confirm_scroll!=null:
		verify(await scroll_recipe_last(recipe_confirm_entry,recipe_confirm_scroll,"B6确认入口"),"B6 确认入口滚到底部")
		recipe_return_scroll=recipe_confirm_scroll.scroll_vertical
	verify(await press_exact("带回厨房试试"),"B6 打开料理草稿确认")
	await settle_ui(4)
	await shot_ui("b6-import-confirm")
	verify(button_exact("保留原来的")!=null and button_exact("换用这份配方")!=null,"B6 料理必须选择保留或换用")
	verify(await press_real_exact("保留原来的"),"B6 保留原料理草稿")
	await settle_ui(4)
	verify(ui.page=="家庭日记" and ui.family_pages.meal==cake_id,"B6 保留后仍在甜品页")
	if recipe_return_scroll>=0:verify((ui.content.get_parent() as ScrollContainer).scroll_vertical==recipe_return_scroll,"B6 取消恢复滚动位置")
	verify(menu.pending and menu.draft==old_draft,"B6 保留未覆盖料理草稿")
	menu.from_diary(ui,yesterday,cake_id,false)
	await settle_ui(3)
	verify(ui.page=="家庭日记" and menu.draft==old_draft,"B6 料理未确认不能直接覆盖")
	ui.show_page("家庭厨房")
	await settle_ui(4)
	menu._go("装盒")
	await settle_ui(4)
	menu.pending=false
	await settle_ui(2)
	verify(menu.screen=="装盒" and menu.has_draft(book),"B6 未完成便当也视为草稿")
	ui.show_page("家庭日记")
	await settle_ui(4)
	verify(ui.page=="家庭日记" and ui.family_pages.key==yesterday and ui.family_pages.meal==cake_id,"B6 便当草稿期间原页保留")
	verify(await press_exact("带回厨房试试"),"B6 打开便当草稿确认")
	await settle_ui(4)
	verify(button_exact("保留原来的")!=null and button_exact("换用这份配方")!=null,"B6 便当必须选择保留或换用")
	var import_button:=button_exact("换用这份配方")
	var diary_scroll:ScrollContainer=ui.content.get_parent() as ScrollContainer
	verify(import_button!=null and diary_scroll!=null,"B6 换用入口和滚动容器")
	if import_button!=null and diary_scroll!=null:
		if ui.phone:verify(await tap_visible(import_button,"B6换用配方"),"触屏真实按下换用")
		else:verify(await press_exact("换用这份配方"),"桌面按下换用")
	await settle_ui(5)
	verify(ui.page=="家庭厨房" and menu.screen=="料理台","B6 确认后带回厨房")
	verify(menu.origin=="家庭日记","B6 带回记录来源")
	verify(menu.draft==book.entries[cake_id].plan,"B6 显式确认才覆盖为甜品配方")
	await shot_ui("b6-bring-back-kitchen")
	verify(sim.bag.dump()==stable_bag,"B6 浏览和带回不扣料")
	verify(book.entries.size()==stable_entries and book.practice(0)==stable_practice,"B6 浏览和带回不加次数")
	verify(ui.daily.back.is_visible_in_tree(),"B6 厨房返回钮")
	ui.daily.back.pressed.emit()
	await settle_ui(5)
	verify(ui.page=="家庭日记","B6 厨房返回原日记")
	verify(ui.family_pages.key==yesterday and ui.family_pages.meal==cake_id,"B6 返回后仍在那天和同一道")
	verify(menu.draft==book.entries[cake_id].plan and menu.has_draft(book),"B6 返回日记不丢配方")


func draw_craft_line(label:String)->void:
	var ui=game.ui
	var pad:=ui.content.find_child("CraftPaper",true,false) as Control
	var sc:=ui.content.get_parent() as ScrollContainer
	verify(pad!=null and sc!=null,"手工画布 "+label)
	if pad==null or sc==null:return
	verify(pad.mouse_filter==Control.MOUSE_FILTER_STOP,"手工画布可画 "+label)
	verify(await place_control_visible(pad,sc),"手工画布可见 "+label)
	var safe:=recipe_visible_rect(pad,sc)
	verify(safe.size.x>80. and safe.size.y>50.,"手工画布有效区域 "+label)
	var start:=safe.position+safe.size*Vector2(.28,.32)
	var end:=safe.position+safe.size*Vector2(.72,.68)
	if ui.phone:
		var down:=InputEventScreenTouch.new()
		down.index=7
		down.position=start
		down.pressed=true
		root.push_input(down,true)
		await settle_ui(2)
		var steps:=8
		for i in steps:
			var drag:=InputEventScreenDrag.new()
			drag.index=7
			drag.position=start.lerp(end,float(i+1)/float(steps))
			drag.relative=(end-start)/float(steps)
			root.push_input(drag,true)
			await settle_ui(2)
		var up:=InputEventScreenTouch.new()
		up.index=7
		up.position=end
		up.pressed=false
		root.push_input(up,true)
	else:
		var down:=InputEventMouseButton.new()
		down.button_index=MOUSE_BUTTON_LEFT
		down.button_mask=MOUSE_BUTTON_MASK_LEFT
		down.position=start
		down.global_position=start
		down.pressed=true
		root.push_input(down,true)
		await settle_ui(2)
		var steps:=8
		for i in steps:
			var move:=InputEventMouseMotion.new()
			move.button_mask=MOUSE_BUTTON_MASK_LEFT
			move.position=start.lerp(end,float(i+1)/float(steps))
			move.global_position=move.position
			move.relative=(end-start)/float(steps)
			root.push_input(move,true)
			await settle_ui(2)
		var up:=InputEventMouseButton.new()
		up.button_index=MOUSE_BUTTON_LEFT
		up.position=end
		up.global_position=end
		up.pressed=false
		root.push_input(up,true)
	await settle_ui(5)


func craft_review()->void:
	var ui=game.ui
	var craft=ui.craft_menu
	var book=sim.days.craft
	place(1,Vector2(14.55,2.05),.2)
	verify(sim.days.purse.unlocked and not sim.days.tale.active(),"手工台解锁")
	var photo_id:="900260122000000000001"
	var album_dir:String=OS.get_user_data_dir().path_join("winter_album")
	var photo_path:String=album_dir.path_join(photo_id+".png")
	verify(DirAccess.make_dir_recursive_absolute(album_dir)==OK,"隔离相册目录")
	var source:=Image.create_empty(360,220,false,Image.FORMAT_RGBA8)
	source.fill(Color("5f8ea8"))
	source.fill_rect(Rect2i(36,28,288,164),Color("e8d8b2"))
	source.fill_rect(Rect2i(64,58,232,104),Color("456d58"))
	verify(source.save_png(photo_path)==OK,"写入隔离测试照片")
	sim.days.photos.push_front({"id":photo_id,"label":"隔离手工底图"})
	verify(game.photo_path(photo_id).ends_with("/winter_album/"+photo_id+".png"),"照片路径在用户目录")
	verify(FileAccess.file_exists(game.photo_path(photo_id)),"隔离照片存在")
	verify(CraftArt._photo_data(game,photo_id).size()>0,"隔离照片可读")
	verify(book.entries.is_empty() and book.draft.marks.is_empty() and book.draft.photo=="","手工台从空档开始")

	ui.show()
	ui.render()
	ui.show_page("小家的日常")
	await settle_ui(4)
	ui.daily.home_tab="在家";ui.rebuild();await settle_ui(3);verify(ui.page=="小家的日常","手工台从小家的日常进入")
	verify(await press_real_exact("手工台"),"真实进入手工台")
	await settle_ui(5)
	verify(ui.page=="手工台" and ui.daily.back.is_visible_in_tree(),"手工台页与返回钮")
	await shot_ui("craft-blank")
	var blank_scroll:=ui.content.get_parent() as ScrollContainer
	print("CRAFT_SCROLL blank range=",roundi(blank_scroll.get_v_scroll_bar().max_value-blank_scroll.get_v_scroll_bar().page))

	verify(await press_real_exact("作品册"),"打开空作品册")
	await settle_ui(4)
	verify(craft._tab==2 and book.entries.is_empty(),"空作品册状态")
	await shot_ui("craft-album-empty")
	verify(await press_real_exact("开始制作"),"从空作品册返回创作")
	await settle_ui(4)
	verify(craft._tab==0,"回到创作页")

	verify(await press_real_exact("红莓"),"选择红莓")
	verify(await press_real_exact("粗"),"选择粗笔")
	await draw_craft_line("craft-stroke")
	verify(book.draft.marks.size()==1,"手绘落笔")
	if not book.draft.marks.is_empty():
		verify(book.draft.marks[0].motif==-1 and book.draft.marks[0].ink==1 and book.draft.marks[0].size==2,"手绘参数正确")
	await shot_ui("craft-stroke")

	verify(await press_real_exact("爱心"),"选择爱心图章")
	verify(await press_real_exact("金橙"),"下一笔换成金橙")
	var pad:=ui.content.find_child("CraftPaper",true,false) as Control
	if pad!=null:verify(await click_control(pad,"放置爱心",false),"真实放置图章")
	await settle_ui(5)
	verify(book.draft.marks.size()==2,"图章落笔")
	if book.draft.marks.size()==2:
		verify(book.draft.marks[0].ink==1 and book.draft.marks[1].ink==3,"换色不改旧笔迹")
		verify(book.draft.marks[1].motif==1 and book.draft.marks[1].points.size()==1,"图章参数正确")
	await shot_ui("craft-stamp")

	verify(await press_real_exact("调笔迹"),"进入调笔迹")
	await settle_ui(4)
	print("CRAFT_EDIT_DIAG mark=",craft._mark," moving=",craft._moving," count=",book.draft.marks.size()," marks=",book.draft.marks)
	verify(craft._mark==1 and craft._moving==false,"调笔迹默认选中最后一笔")
	verify(book.draft.marks[0].ink==1 and book.draft.marks[1].ink==3,"调色前两笔索引墨色")
	await shot_ui("craft-adjust-select")
	verify(await press_real_exact("松绿"),"只改选中旧笔迹颜色")
	await settle_ui(4)
	print("CRAFT_EDIT_AFTER marks=",book.draft.marks)
	verify(book.draft.marks.size()==2 and book.draft.marks[0].ink==1 and book.draft.marks[1].ink==2,"第2笔改松绿且第1笔保持红莓")
	await shot_ui("craft-adjusted")
	verify(await press_real_exact("调好了"),"完成调整")
	await settle_ui(4)
	verify(craft._mark==-1,"调整后回画笔")

	verify(await press_real_exact("纸色与边框"),"打开纸色与边框")
	await settle_ui(4)
	verify(craft._palette,"纸色边框页状态")
	verify(await press_real_exact("冰蓝"),"选择冰蓝纸")
	verify(await press_real_exact("松绿"),"选择松绿边框")
	verify(book.draft.paper==1 and book.draft.frame==1,"纸色边框写入")
	await shot_ui("craft-paper-frame")
	var rendered:Image=CraftArt.render(book.draft,CraftArt._photo(game,book.draft.photo))
	verify(rendered.get_pixel(1,1).is_equal_approx(Color(Craft.FRAMES[1])),"渲染边框颜色")
	verify(rendered.get_pixel(10,10).is_equal_approx(Color(Craft.PAPERS[1])),"渲染纸面颜色")
	verify(await press_real_exact("回到画笔"),"回到画笔")
	await settle_ui(4)

	verify(await press_real_exact("下一张"),"添加隔离底图")
	await settle_ui(5)
	verify(book.draft.photo==photo_id,"隔离底图选中")
	await shot_ui("craft-with-photo")

	verify(await press_real_exact("预览"),"打开作品预览")
	await settle_ui(5)
	var title_edit:Variant=null
	for node in ui.content.find_children("*","LineEdit",true,false):
		title_edit=node
		break
	verify(title_edit!=null and title_edit.is_visible_in_tree(),"作品名输入框")
	if title_edit!=null:
		title_edit.text="隔离手工作品"
		title_edit.text_changed.emit(title_edit.text)
		await settle_ui(4)
	verify(book.draft.title=="隔离手工作品","作品名写入草稿")
	await shot_ui("craft-preview")
	verify(await press_real_exact("完成作品"),"完成手工")
	await settle_ui(6)
	verify(book.entries.size()==1 and craft._tab==2,"完成进入作品册")
	if not book.entries.is_empty():
		verify(book.entry(0).state==Craft.HOME and book.entry(0).owner==sim.selected,"作品归属")
		verify(book.label(0).begins_with("隔离手工作品"),"作品册标题")
		verify(book.entry(0).history.size()==1 and book.entry(0).history[0][0]==Craft.MADE,"作品历史")
	await shot_ui("craft-album-finished")
	print("CRAFT_SCROLL finished range=",roundi((ui.content.get_parent() as ScrollContainer).get_v_scroll_bar().max_value-(ui.content.get_parent() as ScrollContainer).get_v_scroll_bar().page))

func ui_visible_rect(sc:ScrollContainer)->Rect2:
	var view:=sc.get_global_rect()
	var top:=maxf(view.position.y+2.,game.ui.badge.get_parent().get_global_rect().end.y+2.)
	var bottom:=view.end.y-2.
	return Rect2(Vector2(view.position.x,top),Vector2(view.size.x,maxf(0.,bottom-top)))

func hands_board(tag:String)->Control:
	var board:=game.ui.content.find_child("KitchenHands",true,false) as Control
	verify(board!=null and board.visible and board.is_visible_in_tree(),tag+" 案板存在")
	if board==null:return null
	var script:Script=board.get_script()
	verify(script!=null and script.resource_path.ends_with("kitchen_hands.gd"),tag+" 使用真实手势案板")
	var sc:=game.ui.content.get_parent() as ScrollContainer
	verify(sc!=null,tag+" 手势页滚动容器")
	if board==null or sc==null:return null
	verify(await place_control_visible(board,sc),tag+" 案板滚入可按区")
	var view:=ui_visible_rect(sc)
	var rect:=board.get_global_rect()
	verify(rect.position.y>=view.position.y-1. and rect.end.y<=view.end.y+1.,tag+" 案板不被上下裁切")
	verify(sc.get_global_rect().encloses(rect),tag+" 案板不被水平裁切")
	return board

func hands_screen(board:Control,p:Vector2)->Vector2:
	var zoom:float=board._zoom()
	return board.get_global_rect().position+board.size*.5+(p-HANDS_WORK*.5)*zoom

func input_down(point:Vector2)->void:
	if game.ui.phone:
		var down:=InputEventScreenTouch.new()
		down.index=7
		down.position=point
		down.pressed=true
		root.push_input(down,true)
	else:
		var down:=InputEventMouseButton.new()
		down.button_index=MOUSE_BUTTON_LEFT
		down.button_mask=MOUSE_BUTTON_MASK_LEFT
		down.position=point
		down.global_position=point
		down.pressed=true
		root.push_input(down,true)
	await settle_ui(2)

func input_move(point:Vector2,relative:=Vector2.ZERO)->void:
	if game.ui.phone:
		var drag:=InputEventScreenDrag.new()
		drag.index=7
		drag.position=point
		drag.relative=relative
		root.push_input(drag,true)
	else:
		var move:=InputEventMouseMotion.new()
		move.button_mask=MOUSE_BUTTON_MASK_LEFT
		move.position=point
		move.global_position=point
		move.relative=relative
		root.push_input(move,true)
	await settle_ui(2)

func input_up(point:Vector2)->void:
	if game.ui.phone:
		var up:=InputEventScreenTouch.new()
		up.index=7
		up.position=point
		up.pressed=false
		root.push_input(up,true)
	else:
		var up:=InputEventMouseButton.new()
		up.button_index=MOUSE_BUTTON_LEFT
		up.position=point
		up.global_position=point
		up.pressed=false
		root.push_input(up,true)
	await settle_ui(3)

func hand_tap(board:Control,p:Vector2,tag:String)->bool:
	if board==null:
		verify(false,tag+" 案板缺失")
		return false
	var sc:=game.ui.content.get_parent() as ScrollContainer
	var view:=ui_visible_rect(sc)
	var point:=hands_screen(board,p)
	verify(view.has_point(point),tag+" 手势点可见")
	await input_down(point)
	await input_up(point)
	await settle_ui(3)
	return true

func hand_drag(board:Control,path:Array,midshot:="")->bool:
	if board==null or path.size()<2:
		verify(false,"手势路径 "+midshot)
		return false
	var sc:=game.ui.content.get_parent() as ScrollContainer
	var view:=ui_visible_rect(sc)
	var first:Vector2=path[0]
	var last:Vector2=path.back()
	var a:=hands_screen(board,first)
	var b:=hands_screen(board,last)
	verify(view.has_point(a) and view.has_point(b),midshot+" 手势首尾可见")
	await input_down(a)
	var steps:=path.size()-1
	var previous:=a
	for i in steps:
		var q:Vector2=path[i+1]
		var point:=hands_screen(board,q)
		await input_move(point,point-previous)
		previous=point
		if midshot!="" and i==steps/2:await shot_ui(midshot)
	await input_up(b)
	await settle_ui(4)
	return true

func choose_taste(word:String,tag:String)->void:
	var b:=button_exact(word)
	verify(b!=null and b.visible and not b.disabled,tag+" 口感入口 "+word)
	if b==null:return
	verify(await press_real_exact(word),tag+" 换口感 "+word)
	await settle_ui(4)
	verify(game.ui.kitchen_menu.draft.finish==word,tag+" 口感真实写入")
	await shot_ui(tag+"-"+word)

func cook_recipe(tag:String,dish:String,group:String,finish:="",finish_after:=false,mold:=false)->int:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var book=sim.days.kitchen
	if ui.page!="家庭厨房" or menu.screen!="首页":
		if ui.page=="家庭厨房" and button_exact("返回厨房首页")!=null:
			verify(await press_real_exact("返回厨房首页"),tag+" 返回厨房首页")
		else:
			ui.show_page("家庭厨房")
			await settle_ui(4)
		if menu.screen!="首页":
			ui.kitchen_menu.screen="首页"
			ui.kitchen_menu._refresh(true)
			await settle_ui(4)
	verify(ui.page=="家庭厨房" and menu.screen=="首页",tag+" 从厨房首页开始")
	verify(await press_real_contains("按分类找菜"),tag+" 打开食谱分类")
	await settle_ui(4)
	verify(menu.screen=="食谱",tag+" 食谱分类页")
	verify(await press_real_exact(group+"   ·   6"),tag+" 打开 "+group)
	await settle_ui(4)
	verify(menu.screen=="菜谱",tag+" 菜谱页")
	await shot_ui(tag+"-recipe-list")
	verify(await press_real_exact(dish),tag+" 食谱行 "+dish)
	await settle_ui(4)
	verify(menu.screen=="料理台",tag+" 打开料理台")
	var plan:Dictionary=menu.draft
	var before:= {}
	for item:String in plan.items:before[item]=sim.bag.kitchen_stock(0,item)
	await shot_ui(tag+"-plan")
	if finish!="" and not finish_after:
		await choose_taste(finish,tag)
	verify(await press_real_exact("一起动手"),tag+" 进入一起动手")
	await settle_ui(4)
	verify(menu.screen=="合做" and menu.stage==0,tag+" 合做第一步")
	var board:=await hands_board(tag+"-切配")
	if board==null:return -1
	await shot_ui(tag+"-cut-before")
	for i in 3:
		var at:Vector2=board.station(i)
		verify(await hand_tap(board,at,tag+"-切配%d"%[i+1]),tag+" 切配手势 %d"%[i+1])
		await settle_ui(4)
		if i<2:await shot_ui(tag+"-cut-%d"%[i+1])
	await settle_ui(5)
	verify(menu.stage==1,tag+" 切配完成换步")
	board=await hands_board(tag+"-第二步")
	if board==null:return -1
	await shot_ui(tag+"-second-before")
	if mold:
		for i in 3:
			var at:Vector2=board.station(i)
			verify(await hand_tap(board,at,tag+"-压形%d"%[i+1]),tag+" 压形手势 %d"%[i+1])
			await settle_ui(4)
			await shot_ui(tag+"-press-%d"%[i+1])
	else:
		var ring:Array=[]
		for i in 17:ring.append(Vector2(171.,68.)+Vector2.RIGHT.rotated(TAU*i/16.)*56.)
		verify(await hand_drag(board,ring,tag+"-stir-drag"),tag+" 搅拌真实手势")
	await settle_ui(5)
	verify(menu.stage==2,tag+" 第二步完成换步")
	board=await hands_board(tag+"-试味")
	if board==null:return -1
	await shot_ui(tag+"-taste-before")
	var drags:=3 if mold else 1
	for i in drags:
		var source:Vector2=board.SOURCE if mold else Vector2(98.,68.)
		var dest:Vector2=board.DEST if mold else Vector2(264.,68.)
		if mold:
			source+=board.COOKIE_POINTS[i]
			dest+=board.COOKIE_POINTS[i]
		verify(await hand_drag(board,[source,(source+dest)*.5,dest],tag+"-taste-drag-%d"%[i+1]),tag+" 试味/摆盘手势 %d"%[i+1])
		await settle_ui(5)
		if mold and i<drags-1:await shot_ui(tag+"-plate-%d"%[i+1])
	if finish_after and finish!="":await choose_taste(finish,tag)
	await shot_ui(tag+"-tasted")
	var confirm:=button_exact("确认做好，取用食材")
	verify(confirm!=null and confirm.visible and not confirm.disabled,tag+" 最终确认可按")
	verify(await press_real_exact("确认做好，取用食材"),tag+" 确认用料")
	await settle_ui(6)
	var made:int=menu.selected
	verify(menu.screen=="出锅" and made>=0,tag+" 确认后回成品")
	if made<0:return -1
	verify(book.entries[made].chef==0 and book.entries[made].helper==-1,tag+" 主厨记录")
	verify(book.entries[made].plan==menu.draft,tag+" 成品配方一致")
	if finish!="":verify(book.entries[made].plan.finish==finish,tag+" 成品口感一致")
	for item:String in plan.items:
		verify(sim.bag.kitchen_stock(0,item)==int(before[item])-int(plan.items[item]),tag+" 扣料 "+item)
	await shot_ui(tag+"-made")
	return made

func bento_preview_review(expected:Array)->void:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var book=sim.days.kitchen
	verify(await press_real_exact("便当与留饭"),"饭盒准备入口")
	await settle_ui(5)
	verify(menu.screen=="装盒" and menu.bento._preview(menu).size()==1,"单格便当预览")
	await shot_ui("bento-single-preview")
	for dish:String in expected:
		verify(await press_real_exact("再装一道"),"打开加菜")
		await settle_ui(4)
		verify(await press_real_exact(dish),"加菜行 "+dish)
		await settle_ui(5)
	verify(menu.bento._preview(menu).size()==3,"三格便当预览")
	var action:=button_exact("一起装好 3 格")
	var cancel:=button_exact("暂时不装")
	verify(action!=null and action.visible and not action.disabled,"三格合盖可按")
	verify(cancel!=null and cancel.visible and not cancel.disabled,"暂时不装可按")
	if action!=null and cancel!=null:
		var a:=action.get_global_rect()
		var c:=cancel.get_global_rect()
		verify(absf(a.get_center().y-c.get_center().y)<3.,"合盖与取消同行")
		var sc:=ui.content.get_parent() as ScrollContainer
		var view:=ui_visible_rect(sc)
		verify(view.has_point(a.get_center()) and view.has_point(c.get_center()),"合盖取消完整可见")
	await shot_ui("bento-three-preview")
	var packs_before:int=book.packs.size()
	verify(await press_real_exact("暂时不装"),"取消三格便当")
	await settle_ui(5)
	verify(menu.screen=="出锅" and book.packs.size()==packs_before,"取消不写入饭盒")
	verify(await press_real_exact("便当与留饭"),"重开便当页")
	await settle_ui(5)
	for dish:String in expected:
		verify(await press_real_exact("再装一道"),"重开加菜")
		await settle_ui(4)
		verify(await press_real_exact(dish),"重选加菜 "+dish)
		await settle_ui(5)
	verify(menu.bento._preview(menu).size()==3,"重配三格预览")
	await shot_ui("bento-three-confirm")
	verify(await press_real_exact("一起装好 3 格"),"确认三格便当")
	await settle_ui(6)
	verify(menu.screen=="出锅" and menu.just_packed,"便当确认回执")
	verify(book.packs.size()==packs_before+3,"三格便当真实登记")
	await shot_ui("bento-receipt")
	verify(await press_real_exact("去看饭盒"),"打开饭盒")
	await settle_ui(5)
	verify(menu.screen=="饭盒","三格饭盒页")
	await shot_ui("bento-three-packed")

func cook_review()->void:
	var ui=game.ui
	var book=sim.days.kitchen
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	sim.bag.money=maxi(sim.bag.money,240)
	for need:Dictionary in [{"胡萝卜":2},{"牛奶":5},{"草莓":1},{"面粉":4},{"鸡蛋":2}]:
		for item:String in need:
			while sim.bag.kitchen_stock(0,item)<int(need[item]):
				verify(sim.bag.buy(0,item,""),"隔离备料 "+item+" "+sim.bag.error)
				if sim.bag.error!="":break
	verify(book.at_counter(sim),"厨房分支在料理台")
	ui.show_page("家庭厨房")
	await settle_ui(4)
	var soup:int=await cook_recipe("soup","胡萝卜浓汤","汤与炖菜","打细",true,false)
	verify(soup>=0,"胡萝卜浓汤完成")
	var milk:int=await cook_recipe("milk","草莓牛奶","饮料","多留果粒",true,false)
	verify(milk>=0,"草莓牛奶完成")
	var rabbit:int=await cook_recipe("ginger-rabbit","姜饼","烘焙","小兔",true,true)
	verify(rabbit>=0,"小兔姜饼完成")
	var snow:int=await cook_recipe("ginger-snow","姜饼","烘焙","雪花",true,true)
	verify(snow>=0,"雪花姜饼完成")
	if soup>=0 and milk>=0 and rabbit>=0 and snow>=0:
		await bento_preview_review(["胡萝卜浓汤","草莓牛奶"])
	else:
		verify(false,"便当检查前置成品不足")

func oven_board(tag:String)->Control:
	var board:=game.ui.content.find_child("KitchenOven",true,false) as Control
	verify(board!=null and board.visible and board.is_visible_in_tree(),tag+" 烤箱画板存在")
	if board==null:return null
	var script:Script=board.get_script()
	verify(script!=null and script.resource_path.ends_with("kitchen_oven.gd"),tag+" 使用 KitchenOven")
	var sc:=game.ui.content.get_parent() as ScrollContainer
	verify(sc!=null,tag+" 烤箱滚动容器")
	if sc==null:return null
	verify(await place_control_visible(board,sc),tag+" 烤箱画板滚入可按区")
	var view:=ui_visible_rect(sc)
	var rect:=board.get_global_rect()
	verify(rect.position.y>=view.position.y-1. and rect.end.y<=view.end.y+1.,tag+" 烤箱画板不被上下裁切")
	verify(sc.get_global_rect().encloses(rect),tag+" 烤箱画板不被水平裁切")
	return board

func oven_prepare(tag:String)->bool:
	var ui=game.ui
	var menu=ui.kitchen_menu
	if ui.page!="家庭厨房" or menu.screen!="首页":
		if ui.page=="家庭厨房" and button_exact("返回厨房首页")!=null:
			verify(await press_real_exact("返回厨房首页"),tag+" 返回厨房首页")
		else:
			ui.show_page("家庭厨房")
			await settle_ui(4)
		if menu.screen!="首页":
			menu.screen="首页"
			menu._refresh(true)
			await settle_ui(4)
	verify(ui.page=="家庭厨房" and menu.screen=="首页",tag+" 从厨房首页开始")
	verify(await press_real_exact("手作蛋糕"),tag+" 打开手作蛋糕")
	await settle_ui(5)
	verify(menu.screen=="料理台" and Recipes.is_base(menu.draft),tag+" 基础蛋糕胚料理台")
	await shot_ui(tag+"-cake-plan")
	verify(await press_real_exact("亲手烤胚    ·    打发、炉温和分工"),tag+" 进入亲手烤胚")
	await settle_ui(5)
	verify(menu.screen=="合做" and menu.stage==0 and menu.draft.has("bake"),tag+" 烤胚第一步")
	return true

func oven_run(tag:String,mix:String,mold:String,target_heat:String,rescue:bool)->int:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var book=sim.days.kitchen
	if not await oven_prepare(tag):return -1
	var plan:Dictionary=menu.draft.duplicate(true)
	var before:= {}
	for item:String in plan.items:before[item]=sim.bag.kitchen_stock(0,item)
	verify(await press_real_exact(mix),tag+" 选择打发方式 "+mix)
	await settle_ui(5)
	verify(menu.draft.bake.mix==mix,tag+" 打发方式真实写入")
	verify(await press_real_exact(mold),tag+" 选择模具 "+mold)
	await settle_ui(5)
	verify(menu.draft.mold==mold,tag+" 模具真实写入")
	var board:=await oven_board(tag+"-打发")
	if board==null:return -1
	verify(board._note.visible and board._note.text.begins_with("沿碗边转一圈"),tag+" 打发提示可见")
	await shot_ui(tag+"-whip-before")
	var ring:Array=[]
	for i in 17:ring.append(Vector2(171.,68.)+Vector2.RIGHT.rotated(TAU*i/16.)*56.)
	verify(await hand_drag(board,ring,tag+"-whip-drag"),tag+" 打发真实手势")
	await settle_ui(5)
	verify(is_instance_valid(board) and board.stirred>=.999,tag+" 打发完成")
	var whip_done:String="大泡泡破掉了，放低一点炉温吧。" if mix=="快速搅打" else "打好了！挑个模具把面糊倒进去吧。"
	verify(board._note.text==whip_done,tag+" 打发完成提示")
	await shot_ui(tag+"-whip-done")
	verify(await press_real_exact("倒入"+mold+"模具"),tag+" 倒入模具")
	await settle_ui(5)
	verify(menu.stage==1 and menu.draft.bake.heat=="中温烤透",tag+" 烤箱旋钮页")
	board=await oven_board(tag+"-旋钮")
	if board==null:return -1
	verify(board._note.text=="转动旋钮选火候　·　中温烤透",tag+" 旋钮提示可见")
	await shot_ui(tag+"-knob-medium")
	var low:Vector2=board.KNOB+Vector2.UP.rotated(-1.07)*46.
	var high:Vector2=board.KNOB+Vector2.UP.rotated(1.07)*46.
	verify(await hand_tap(board,low,tag+"-旋钮低温"),tag+" 旋钮调低温")
	await settle_ui(5)
	verify(menu.draft.bake.heat=="低温慢烤",tag+" 低温真实写入")
	await shot_ui(tag+"-knob-low")
	if target_heat=="中温烤透":
		board=await oven_board(tag+"-旋钮低温回中")
		if board==null:return -1
		verify(await hand_tap(board,board.KNOB,tag+"-旋钮递增"),tag+" 旋钮递增回中温")
		await settle_ui(5)
		verify(menu.draft.bake.heat=="中温烤透",tag+" 中温真实写入")
	elif target_heat=="高温快烤":
		board=await oven_board(tag+"-旋钮高温")
		if board==null:return -1
		verify(await hand_tap(board,high,tag+"-旋钮从低温调高温"),tag+" 旋钮从低温调高温")
		await settle_ui(5)
		verify(menu.draft.bake.heat=="高温快烤",tag+" 高温真实写入")
		await shot_ui(tag+"-knob-high")
	else:
		verify(false,"烤箱目标档位未覆盖 "+target_heat)
	board=await oven_board(tag+"-烤前")
	if board==null:return -1
	await shot_ui(tag+"-oven-ready")
	verify(await press_real_exact("放进烤箱"),tag+" 放进烤箱")
	await settle_ui(5)
	verify(menu.stage==2,tag+" 竹签检查页")
	board=await oven_board(tag+"-竹签")
	if board==null:return -1
	verify(board._note.text=="点一下蛋糕中心，或把竹签拖过来。",tag+" 竹签提示可见")
	await shot_ui(tag+"-skewer-before")
	var pick:Vector2=board.PICK
	var center:Vector2=board.CENTER
	verify(await hand_drag(board,[pick,(pick+center)*.5,center],tag+"-skewer-drag"),tag+" 竹签真实手势")
	await settle_ui(5)
	verify(is_instance_valid(board) and board.placed==1,tag+" 竹签检查完成")
	var failed_preview:bool=Recipes.failed_bake(board.recipe)
	verify(board._note.text==("签子上沾了碎屑，留着做水果杯吧。" if failed_preview else "竹签干干净净，可以出炉啦！"),tag+" 竹签结果提示")
	await shot_ui(tag+"-skewer-done")
	var failed:bool=Recipes.failed_bake(menu.draft)
	verify(failed==rescue,tag+" 烤胚结果符合预期")
	var apples_before:int=sim.bag.kitchen_stock(0,"苹果")
	verify(await press_real_exact("戴手套出炉  ·  确认用料"),tag+" 戴手套出炉")
	await settle_ui(6)
	var made:int=menu.selected
	verify(menu.screen=="出锅" and made>=0,tag+" 烤胚回成品")
	if made<0:return -1
	var result:String=book.Recipes.resolve(book.entries[made].plan).dish
	verify(result==("塌陷的蛋糕胚" if failed else "基础蛋糕胚"),tag+" 烤胚真实结果")
	verify(book.entries[made].plan.bake.mix==mix and book.entries[made].plan.bake.heat==menu.draft.bake.heat,tag+" 烤胚参数读回")
	verify(book.entries[made].plan.items==plan.items,tag+" 烤胚用料一致")
	for item:String in plan.items:
		verify(sim.bag.kitchen_stock(0,item)==int(before[item])-int(plan.items[item]),tag+" 烤胚扣料 "+item)
	await shot_ui(tag+"-baked")
	if rescue:
		var rescue_button:=button_exact("救成杯装甜点    ·    苹果 ×1")
		verify(rescue_button!=null and rescue_button.visible and not rescue_button.disabled,"塌胚救回入口可按")
		await shot_ui(tag+"-rescue-entry")
		verify(await press_real_exact("救成杯装甜点    ·    苹果 ×1"),"确认塌胚救回")
		await settle_ui(6)
		verify(menu.screen=="出锅" and menu.selected==made,"救回后回成品")
		verify(book.Recipes.resolve(book.entries[made].plan).dish=="蛋糕碎水果杯","塌胚真实救回")
		verify(book.entries[made].plan.bake.rescued,"救回状态写入")
		verify(sim.bag.kitchen_stock(0,"苹果")==apples_before-1,"救回扣苹果")
		await shot_ui(tag+"-rescued")
	return made

func oven_review()->void:
	var ui=game.ui
	var book=sim.days.kitchen
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	sim.bag.money=maxi(sim.bag.money,160)
	for need:Dictionary in [{"面粉":2},{"鸡蛋":2},{"牛奶":2},{"苹果":1}]:
		for item:String in need:
			while sim.bag.kitchen_stock(0,item)<int(need[item]):
				verify(sim.bag.buy(0,item,""),"隔离备料 "+item+" "+sim.bag.error)
				if sim.bag.error!="":break
	verify(book.entries.is_empty() and book.at_counter(sim),"烤箱分支在厨房空档开始")
	ui.show_page("家庭厨房")
	await settle_ui(4)
	var normal:int=await oven_run("oven-normal","蛋白打发","圆形","中温烤透",false)
	verify(normal>=0,"正常烤胚完成")
	var failed:int=await oven_run("oven-failed","快速搅打","方形","高温快烤",true)
	verify(failed>=0,"塌胚救回完成")

func action_board(tag:String,expected:String)->Control:
	var board:=game.ui.content.find_child("KitchenHands",true,false) as Control
	verify(board!=null and board.visible and board.is_visible_in_tree(),tag+" 手势画板存在")
	if board==null:return null
	var script:Script=board.get_script()
	verify(script!=null and script.resource_path.ends_with(expected),tag+" 使用 "+expected)
	var sc:=game.ui.content.get_parent() as ScrollContainer
	verify(sc!=null,tag+" 手势滚动容器")
	if board==null or sc==null:return null
	verify(await place_control_visible(board,sc),tag+" 画板滚入可按区")
	var view:=ui_visible_rect(sc)
	var rect:=board.get_global_rect()
	verify(rect.position.y>=view.position.y-1. and rect.end.y<=view.end.y+1.,tag+" 画板上下完整")
	verify(sc.get_global_rect().encloses(rect),tag+" 画板横向完整")
	verify(board.get("_note")!=null and board._note.visible,tag+" 操作提示可见")
	return board

func courses_home(tag:String)->bool:
	var ui=game.ui
	var menu=ui.kitchen_menu
	if ui.page!="家庭厨房":
		ui.show_page("家庭厨房")
		await settle_ui(4)
	if menu.screen!="首页":
		if button_exact("返回厨房首页")!=null:
			if not await press_real_exact("返回厨房首页"):return false
		else:
			menu.screen="首页"
			menu._refresh(true)
			await settle_ui(4)
	verify(ui.page=="家庭厨房" and menu.screen=="首页",tag+" 回厨房首页")
	return ui.page=="家庭厨房" and menu.screen=="首页"

func courses_set_hints(hidden:bool,tag:String)->bool:
	var menu=game.ui.kitchen_menu
	if menu.hints==(not hidden):return true
	var word:="隐藏提示" if menu.hints else "看看提示"
	if not await press_real_exact(word):return false
	await settle_ui(4)
	verify(menu.hints==(not hidden),tag+" 提示开关真实写入")
	return menu.hints==(not hidden)

func course_open(spec:Dictionary,tag:String)->Dictionary:
	var ui=game.ui
	var menu=ui.kitchen_menu
	if not await courses_home(tag+"-首页"):return {}
	if spec.has("plan"):
		menu._open_plan(spec.plan.duplicate(true))
		await settle_ui(5)
	else:
		verify(await press_real_contains("按分类找菜"),tag+" 打开食谱分类")
		await settle_ui(4)
		verify(menu.screen=="食谱",tag+" 食谱分类页")
		var group_index:int=spec.group
		if not await press_real_exact(Recipes.GROUPS[group_index]+"   ·   6"):return {}
		await settle_ui(4)
		verify(menu.screen=="菜谱" and menu.group==group_index,tag+" 打开食谱组")
		if int(spec.get("page",0))>0:
			for i in int(spec.page):
				if not await press_real_exact("下一页"):return {}
				await settle_ui(4)
			verify(menu.recipe_page==int(spec.page),tag+" 食谱翻页")
		if not await press_real_exact(spec.dish):return {}
		await settle_ui(5)
	verify(menu.screen=="料理台",tag+" 进入料理台")
	var plan:Dictionary=menu.draft
	verify(Recipes.valid(plan),tag+" 配方有效")
	var result:Dictionary=Recipes.resolve(plan)
	verify(result.get("dish","")==spec.expect,tag+" 预期成品")
	if result.get("dish","")!=spec.expect:return {}
	if not await courses_set_hints(bool(spec.get("hidden",false)),tag):return {}
	if bool(spec.get("hidden",false)):
		var covered:=label_exact("开锅再揭晓")
		verify(covered!=null and covered.is_visible_in_tree(),tag+" 隐藏成品标题")
		verify(label_contains(result.dish)==null,tag+" 开锅前不露成品名")
		verify(label_contains(result.flavor)==null,tag+" 开锅前不露评语")
	await shot_ui(tag+"-plan")
	return plan

func course_stage_board(tag:String,expected:String,prompt:String)->Control:
	var board:=await action_board(tag,expected)
	if board==null:return null
	verify(board._note.text==prompt,tag+" 操作提示精确")
	if board._note.text!=prompt:return null
	return board

func course_prep(plan:Dictionary,tag:String)->bool:
	var menu=game.ui.kitchen_menu
	verify(await press_real_exact("一起动手"),tag+" 进入一起动手")
	await settle_ui(5)
	verify(menu.screen=="合做" and menu.stage==0,tag+" 切配首步")
	var first:String=plan.items.keys()[0]
	var prompt:="点一下或划过食材　%s × %d　0 / %d"%[first,plan.items[first],plan.items.size()]
	var board:=await course_stage_board(tag+"-切配","kitchen_course.gd",prompt)
	if board==null:return false
	var keys:Array=board.get("_keys")
	verify(keys==plan.items.keys(),tag+" 案板原料顺序一致")
	await shot_ui(tag+"-prep")
	if plan.items.size()>4:
		verify(plan.items.size()==8,tag+" 八料分支")
		for i in plan.items.size():
			var at:Vector2=board.station(i)
			if i<4:verify(absf(at.y-41.)<.1 and at.x>0. and at.x<360.,"八料上排位置 "+str(i))
			else:verify(absf(at.y-94.)<.1 and at.x>0. and at.x<360.,"八料下排位置 "+str(i))
		for i in plan.items.size()-1:
			if not await hand_tap(board,board.station(i),tag+"-prep-touch-%d"%[i+1]):return false
			await settle_ui(3)
		await shot_ui(tag+"-prep-seven")
		if not await hand_tap(board,board.station(plan.items.size()-1),tag+"-prep-last"):return false
	else:
		for i in plan.items.size():
			if not await hand_tap(board,board.station(i),tag+"-prep-touch-%d"%[i+1]):return false
			await settle_ui(3)
	await settle_ui(5)
	verify(menu.stage==1,tag+" 切配完成换步")
	return true

func course_second(plan:Dictionary,tag:String)->bool:
	var menu=game.ui.kitchen_menu
	var method:String=plan.method
	if method=="煎炒" or method=="蒸煮":
		var first_prompt:="上推锅铲，或点锅翻面　1 / 2" if method=="煎炒" else "把右边的盖子拖到锅上，或点一下锅盖　1 / 2"
		var board:=await course_stage_board(tag+"-锅前","kitchen_stove.gd",first_prompt)
		if board==null:return false
		await shot_ui(tag+"-pan-before")
		var from:Vector2=board.PAN_AT+Vector2(0,30.) if method=="煎炒" else board.DEST
		var to:Vector2=board.PAN_AT+Vector2(0,-36.) if method=="煎炒" else board.SOURCE
		var first_label:="flip-mid" if method=="煎炒" else "lid-on-mid"
		if not await hand_drag(board,[from,(from+to)*.5,to],tag+"-"+first_label):return false
		await settle_ui(10)
		var second_prompt:="翻好啦！再推一下或点锅铲起　2 / 2" if method=="煎炒" else "冒汽啦！把盖子拖回右边，或点一下掀开　2 / 2"
		board=await course_stage_board(tag+"-收尾","kitchen_stove.gd",second_prompt)
		if board==null:return false
		await shot_ui(tag+"-pan-second")
		from=board.PAN_AT+Vector2(0,30.) if method=="煎炒" else board.SOURCE
		to=board.PAN_AT+Vector2(0,-36.) if method=="煎炒" else board.DEST
		var second_label:="scoop-mid" if method=="煎炒" else "lid-off-mid"
		if not await hand_drag(board,[from,(from+to)*.5,to],tag+"-"+second_label):return false
		await settle_ui(5)
		verify(menu.stage==2,tag+" 煎炒/盖锅完成")
		return true
	var prompt:=""
	if method=="烘烤":prompt="把烤盘拖进右边的烤箱，也能分两次点。"
	elif method=="压模":prompt="点一块，压出%s　0 / 3"%plan.finish
	else:
		var stir:String={"拌装":"拌匀","煮汤":"搅汤","热饮":"搅热饮","搅打":"打匀"}[method]
		prompt="沿边转一圈%s，也能点四下　0 / 4"%stir
	var board:=await course_stage_board(tag+"-第二步","kitchen_course.gd",prompt)
	if board==null:return false
	await shot_ui(tag+"-second-before")
	if method=="烘烤":
		if not await hand_drag(board,[board.SOURCE,(board.SOURCE+board.DEST)*.5,board.DEST],tag+"-oven-mid"):return false
	elif method=="压模":
		for i in 2:
			if not await hand_tap(board,board.station(i),tag+"-mold-%d"%[i+1]):return false
			await settle_ui(3)
		await shot_ui(tag+"-mold-two")
		if not await hand_tap(board,board.station(2),tag+"-mold-last"):return false
	else:
		var ring:Array=[]
		for i in 17:ring.append(Vector2(171.,68.)+Vector2.RIGHT.rotated(TAU*i/16.)*56.)
		if not await hand_drag(board,ring,tag+"-mix-mid"):return false
	await settle_ui(5)
	verify(menu.stage==2,tag+" 第二步完成换步")
	return true

func course_finish(spec:Dictionary,plan:Dictionary,before:Dictionary,tag:String)->int:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var book=sim.days.kitchen
	var where:="倒进杯子" if plan.method in ["热饮","搅打"] else ("舀到碗里" if plan.method=="煮汤" else "装到盘里")
	var prompt:="从左拖到右，%s。也能先点左边再点右边。"%where
	var board:=await course_stage_board(tag+"-摆前","kitchen_course.gd",prompt)
	if board==null:return -1
	verify(bool(board.get("hidden_dish"))==bool(spec.get("hidden",false)),tag+" 成品可见性")
	await shot_ui(tag+"-plate-before")
	if not await hand_drag(board,[board.SOURCE,(board.SOURCE+board.DEST)*.5,board.DEST],tag+"-plate-mid"):return -1
	await settle_ui(5)
	board=game.ui.content.find_child("KitchenHands",true,false) as Control
	verify(board!=null and int(board.get("placed"))>0 and bool(menu._handwork.get("done",false)),tag+" 摆盘完成")
	if board!=null and bool(spec.get("hidden",false)):
		verify(bool(board.get("hidden_dish")),"黑暗料理仍被盖住")
		await shot_ui(tag+"-covered-done")
	var confirm:=button_exact("确认做好，取用食材")
	verify(confirm!=null and confirm.visible and not confirm.disabled,tag+" 最终确认可按")
	if confirm==null or not await press_real_exact("确认做好，取用食材"):return -1
	await settle_ui(6)
	var made:int=menu.selected
	verify(menu.screen=="出锅" and made>=0,tag+" 确认后回成品")
	if made<0:return -1
	var result:Dictionary=Recipes.resolve(book.entries[made].plan)
	verify(result.get("dish","")==spec.expect,tag+" 真实成品")
	verify(int(result.get("portions",0))==int(spec.get("portions",1)),tag+" 份数")
	verify(book.entries[made].plan==menu.draft,tag+" 成品配方读回")
	verify(book.entries[made].plan.method==plan.method and book.entries[made].plan.finish==plan.finish,tag+" 手法口感读回")
	verify(book.entries[made].chef==0 and book.entries[made].helper==-1,tag+" 主厨记录")
	for item:String in plan.items:
		verify(sim.bag.kitchen_stock(0,item)==int(before[item])-int(plan.items[item]),tag+" 扣料 "+item)
	await shot_ui(tag+"-made")
	return made

func course_run(spec:Dictionary)->int:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var book=sim.days.kitchen
	var tag:String=spec.tag
	var plan:Dictionary=await course_open(spec,tag)
	if plan.is_empty():return -1
	verify(book.at_counter(sim),tag+" 在料理台")
	var before:= {}
	for item:String in plan.items:before[item]=sim.bag.kitchen_stock(0,item)
	if not await course_prep(plan,tag):return -1
	if not await course_second(plan,tag):return -1
	var made:int=await course_finish(spec,plan,before,tag)
	if made>=0:menu.selected=-1
	await courses_home(tag+"-收尾")
	return made

func courses_review()->void:
	var ui=game.ui
	var book=sim.days.kitchen
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	book.entries.clear()
	book.packs.clear()
	book.favorites.clear()
	sim.bag.money=maxi(sim.bag.money,320)
	for item:String in ["白菜","香菇","土豆"]:
		while sim.bag.kitchen_stock(0,item)<2:
			verify(sim.bag.buy(0,item,"田野集"),"隔离购买 "+item+" "+sim.bag.error)
	verify(sim.bag.receive_parcel({
		"米饭":4,"鸡蛋":2,"番茄":2,"鲜鱼":2,"浓可可":2,
		"南瓜":1,"咖喱块":1,"苹果":2,"面粉":3,
		"黄油":2,"牛奶":1,"海苔":1
	}),"通用做法隔离备料")
	for item:String in ["米饭","鸡蛋","番茄","鲜鱼","浓可可","香菇","土豆","白菜","南瓜","咖喱块","苹果","面粉","黄油","牛奶","海苔"]:
		verify(sim.bag.kitchen_stock(0,item)>0,"隔离库存 "+item)
	verify(book.entries.is_empty() and book.at_counter(sim),"通用做法从空料理台开始")
	ui.show_page("家庭厨房")
	await settle_ui(5)
	var dark_items:Dictionary={"鲜鱼":1,"浓可可":1,"番茄":1,"香菇":1,"米饭":1,"土豆":1,"白菜":1,"南瓜":1}
	var mold_items:Dictionary={"面粉":1,"鸡蛋":1,"鲜鱼":1}
	var specs:Array=[
		{"tag":"courses-dark","plan":Recipes.plan("煮汤",dark_items),"expect":Recipes.DARK,"hidden":true,"portions":1},
		{"tag":"courses-omelette","dish":"蛋包饭","group":2,"page":0,"expect":"蛋包饭","portions":1},
		{"tag":"courses-curry","dish":"咖喱饭","group":2,"page":0,"expect":"咖喱饭","portions":1},
		{"tag":"courses-apple-pie","dish":"苹果派","group":5,"page":0,"expect":"苹果派","portions":1},
		{"tag":"courses-apple-juice","dish":"苹果汁","group":7,"page":0,"expect":"苹果汁","portions":1},
		{"tag":"courses-hot-cocoa","dish":"热可可","group":7,"page":0,"expect":"热可可","portions":1},
		{"tag":"courses-course-mold","plan":Recipes.plan("压模",mold_items),"expect":Recipes.DARK,"portions":1},
		{"tag":"courses-rice-ball","dish":"三角饭团","group":4,"page":0,"expect":"三角饭团","portions":1},
	]
	var methods:Array=[]
	var made_count:int=0
	for spec:Dictionary in specs:
		var made:int=await course_run(spec)
		verify(made>=0,spec.tag+" 完整确认")
		if made>=0:
			made_count+=1
			methods.append(sim.days.kitchen.entries[made].plan.method)
	verify(methods.size()==8,"八种手法各完成一道")
	for method:String in Recipes.METHODS.keys():
		verify(method in methods,"覆盖手法 "+method)
	verify(made_count==8,"八道成品完成")
	await shot_ui("courses-final")

func fridge_review()->void:
	var ui=game.ui
	var menu=ui.kitchen_menu
	var book=sim.days.kitchen
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	book.entries.clear()
	book.packs.clear()
	book.favorites.clear()
	book.fridge={}
	sim.bag.money=maxi(sim.bag.money,180)
	verify(book.fridge.is_empty() and book.at_counter(sim),"冰箱纸签从空档开始")
	verify(await courses_home("fridge-首页"),"进入厨房首页")
	var juice:Dictionary=Recipes.plan("搅打",{"苹果":1})
	var cocoa:Dictionary=Recipes.plan("热饮",{"浓可可":1,"牛奶":1})
	menu._open_plan(juice)
	await settle_ui(5)
	verify(menu.screen=="料理台" and menu.draft==juice,"苹果饮料理台夹具")
	var magnet:=named_button("FridgeMagnet")
	verify(magnet!=null and magnet.is_visible_in_tree() and magnet.text=="贴冰箱","空冰箱出现贴冰箱磁贴")
	if magnet!=null:check_icon(magnet,"菜园","贴冰箱磁贴")
	await shot_ui("fridge-blank-worktop")
	verify(await press_named("FridgeMagnet","贴第一张冰箱纸"),"贴冰箱真实生效")
	await settle_ui(5)
	verify(not book.fridge.is_empty() and book.fridge.plan==juice and not bool(book.fridge.secret),"只夹一张明配方")
	verify(book.fridge.has_all(["who","date","plan","base","secret"]) and int(book.fridge.who)==0,"冰箱纸条字段完整")
	verify(menu.message=="冰箱贴    ·    贴好了。下次可以接着做，食材还没动。","贴冰箱回执")
	await shot_ui("fridge-pinned-worktop")

	magnet=named_button("FridgeMagnet")
	verify(magnet!=null and magnet.text=="取下来","同一配方出现取下磁贴")
	verify(await press_named("FridgeMagnet","打开取下确认"),"取下确认打开")
	await settle_ui(5)
	verify(menu.drawer=="换冰箱贴" and label_contains("把冰箱上的纸条取下来吗？")!=null,"取下提示可见")
	verify(button_exact("取下冰箱贴")!=null and button_exact("先不动")!=null,"取下与取消同行可见")
	await shot_ui("fridge-remove-confirm")
	verify(await press_real_exact("先不动"),"取消取下")
	await settle_ui(5)
	verify(menu.drawer=="" and not book.fridge.is_empty() and book.fridge.plan==juice,"取消不拆纸签")
	await shot_ui("fridge-remove-cancelled")
	magnet=named_button("FridgeMagnet")
	verify(magnet!=null and magnet.text=="取下来","取消后仍可再取")
	verify(await press_named("FridgeMagnet","重新打开取下确认"),"再次打开取下")
	await settle_ui(5)
	verify(await press_real_exact("取下冰箱贴"),"真实取下冰箱纸")
	await settle_ui(5)
	verify(book.fridge.is_empty() and menu.message=="冰箱贴    ·    取下来啦，配方还在料理台上。","取下后只清纸签")
	await shot_ui("fridge-removed")

	verify(await press_named("FridgeMagnet","重新贴苹果饮"),"重新贴纸")
	await settle_ui(5)
	verify(not book.fridge.is_empty() and book.fridge.plan==juice,"重启纸签夹具")
	if await courses_home("fridge-首页切换"):
		await settle_ui(5)
		magnet=named_button("FridgeMagnet")
		verify(magnet!=null and magnet.text=="今日推荐","冰箱首页优先显示纸签")
		verify(label_contains("还缺") != null or label_contains("材料齐啦，随时可以做。")!=null,"纸签缺料状态可见")
		await shot_ui("fridge-home-note")
		verify(await press_named("FridgeMagnet","切换到今日推荐"),"切到今日推荐")
		await settle_ui(5)
		magnet=named_button("FridgeMagnet")
		verify(magnet!=null and magnet.text=="冰箱贴","推荐纸可切回冰箱贴")
		verify(menu.drawer=="今日推荐","今日推荐状态")
		await shot_ui("fridge-home-recommend")
		verify(await press_named("FridgeMagnet","切回冰箱纸签"),"切回冰箱纸签")
		await settle_ui(5)
		magnet=named_button("FridgeMagnet")
		verify(magnet!=null and magnet.text=="今日推荐","回到冰箱纸签首页")
		await shot_ui("fridge-home-note-return")

	if ui.page!="家庭厨房":
		ui.show_page("家庭厨房")
		await settle_ui(4)
	menu._open_plan(cocoa)
	await settle_ui(5)
	verify(menu.draft==cocoa and book.fridge.plan==juice,"准备替换另一配方")
	magnet=button_exact("换一张")
	verify(magnet!=null and magnet.is_visible_in_tree(),"不同配方出现换一张")
	verify(await press_real_exact("换一张"),"替换确认打开")
	await settle_ui(5)
	verify(menu.drawer=="换冰箱贴" and label_contains("冰箱上贴着Nobi的「苹果汁」")!=null,"替换提示带旧标题")
	verify(button_exact("换成这份配方")!=null and button_exact("先不动")!=null,"替换与取消可见")
	await shot_ui("fridge-replace-confirm")
	verify(await press_real_exact("先不动"),"取消替换")
	await settle_ui(5)
	verify(not book.fridge.is_empty() and book.fridge.plan==juice and menu.draft==cocoa,"取消替换保留原纸")
	await shot_ui("fridge-replace-cancelled")
	magnet=button_exact("换一张")
	verify(magnet!=null,"取消后仍可替换")
	verify(await press_real_exact("换一张"),"重新打开替换")
	await settle_ui(5)
	verify(await press_real_exact("换成这份配方"),"真实替换纸签")
	await settle_ui(5)
	verify(not book.fridge.is_empty() and book.fridge.plan==cocoa,"替换后仍只有一张")
	verify(menu.message=="冰箱贴    ·    贴好了。下次可以接着做，食材还没动。","替换回执")
	await shot_ui("fridge-replaced")

	magnet=button_exact("取下来")
	verify(magnet!=null,"新纸签可取下")
	verify(await press_real_exact("取下来"),"打开第二张取下")
	await settle_ui(5)
	verify(await press_real_exact("取下冰箱贴"),"清理纸签后进入订货夹具")
	await settle_ui(5)
	verify(book.fridge.is_empty(),"订货前冰箱无纸签")

	var garden=sim.days.garden
	garden.beds[0]={"crop":"胡萝卜","planted":int(garden.today(sim))-3,"owner":sim.selected,"water":[]}
	var order_plan:Dictionary=Recipes.plan("煮汤",{"胡萝卜":3,"米饭":1,"咖喱块":1})
	menu._open_plan(order_plan)
	await settle_ui(5)
	verify(menu.screen=="料理台" and menu.draft==order_plan,"订货配方夹具")
	verify(book.ticket(sim,order_plan).get("count",0)==2 and int(book.ticket(sim,order_plan).get("cost",0))==7,"整单预览两份七元")
	verify(await press_real_exact("配料与采买"),"进入配料与采买")
	await settle_ui(5)
	verify(menu.screen=="配料","配料页状态")
	verify(label_contains("缺料  ·  订货直接送进冰箱，到店另买。")!=null,"缺料提示完整")
	var garden_link:=button_exact("去菜园看看    ·    保留配方")
	verify(garden_link!=null and garden_link.is_visible_in_tree(),"菜园快捷入口可见")
	if garden_link!=null:verify(garden_link.get_global_rect().size.x>8. and garden_link.get_global_rect().size.y>8.,"菜园入口可按")
	verify(button_contains("看订货单")!=null and button_contains("看订货单").text.contains("2 份") and button_contains("看订货单").text.contains("7 枚"),"整单入口和总价")
	await shot_ui("fridge-order-pantry")
	verify(await press_real_exact("去菜园看看    ·    保留配方"),"真实走菜园入口")
	for i in 600:
		if sim.actor().zone==3 and sim.actor().tasks.is_empty():break
		game._process(1.0/30.0)
		await process_frame
	game.set_process(false)
	verify(sim.actor().zone==3 and ui.page=="","菜园入口真实出发")
	verify(menu.pending and menu.draft==order_plan,"菜园入口保留配方")
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	ui.show_page("家庭厨房")
	await settle_ui(5)
	verify(menu.screen=="配料" and menu.draft==order_plan,"回到厨房保留配料")
	var money_before:int=sim.bag.money
	var rice_before:int=sim.bag.kitchen_stock(0,"米饭")
	var curry_before:int=sim.bag.kitchen_stock(0,"咖喱块")
	verify(await press_real_contains("看订货单"),"打开整单订货")
	await settle_ui(5)
	verify(menu.drawer=="订货单","订货单页状态")
	verify(label_contains("送到冰箱    ·    2 份    7 枚")!=null,"订货单总价")
	verify(label_contains("米饭 ×1  咖喱块 ×1")!=null,"订货单用量完整")
	verify(label_contains("另外准备    胡萝卜 ×1")!=null,"非订货缺料单列")
	verify(button_exact("确认订货    ·    7 枚")!=null and button_exact("先不订，回到配料")!=null,"整单确认与取消可见")
	await shot_ui("fridge-order-bill")
	verify(await press_real_exact("先不订，回到配料"),"取消整单")
	await settle_ui(5)
	verify(menu.drawer=="" and sim.bag.money==money_before and sim.bag.kitchen_stock(0,"米饭")==rice_before,"取消不扣钱不进货")
	await shot_ui("fridge-order-cancelled")
	verify(await press_real_contains("看订货单"),"重开整单")
	await settle_ui(5)
	var rice_line:=button_contains("米饭    ·    单订一份")
	verify(rice_line!=null and rice_line.text=="米饭    ·    单订一份 3 枚","单订米饭行")
	verify(await press_real_exact("米饭    ·    单订一份 3 枚"),"真实单订米饭")
	await settle_ui(6)
	verify(sim.bag.money==money_before-3 and sim.bag.kitchen_stock(0,"米饭")==rice_before+1,"单订米饭扣款到货")
	verify(menu.screen=="配料" and menu.drawer=="","单订后回配料")
	await shot_ui("fridge-order-rice-single")
	var curry_line:=button_exact("缺 咖喱块 ×1   ·   订一份 4 枚")
	verify(curry_line!=null,"剩余咖喱可单订")
	verify(await press_real_exact("缺 咖喱块 ×1   ·   订一份 4 枚"),"真实单订咖喱块")
	await settle_ui(6)
	verify(sim.bag.money==money_before-7 and sim.bag.kitchen_stock(0,"咖喱块")==curry_before+1,"第二单扣款到货")
	await shot_ui("fridge-order-curry-single")

	var repeat_plan:Dictionary=Recipes.plan("煮汤",{"胡萝卜":3,"米饭":2,"咖喱块":2})
	menu._open_plan(repeat_plan)
	await settle_ui(5)
	verify(book.ticket(sim,repeat_plan).get("count",0)==2 and int(book.ticket(sim,repeat_plan).get("cost",0))==7,"第二次整单预览")
	verify(await press_real_exact("配料与采买"),"再次进入配料")
	await settle_ui(5)
	verify(await press_real_contains("看订货单"),"打开确认整单")
	await settle_ui(5)
	verify(await press_real_exact("确认订货    ·    7 枚"),"真实确认订货")
	await settle_ui(6)
	verify(sim.bag.money==money_before-14 and sim.bag.kitchen_stock(0,"米饭")==rice_before+2 and sim.bag.kitchen_stock(0,"咖喱块")==curry_before+2,"整单确认扣款到货")
	verify(menu.message.contains("已送到冰箱。"),"订货成功回执")
	await shot_ui("fridge-order-confirmed")

func snow_stamp_puzzle_review()->void:
	var ui=game.ui
	var book=sim.days.craft
	var puzzle=sim.days.puzzle
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	sim.done["yard_snow"]={"v":1,"scarf":0,"face":0,"hat":0,"memory":-1,"rounds":0,"bare":true}
	verify(Craft.stamp_look(sim)==[0,0,-1],"雪人造型夹具")
	book.entries.clear()
	book.draft=Craft.blank()
	puzzle.restore({})
	puzzle.clears=[0,0]
	ui.show_page("手工台")
	await settle_ui(5)
	verify(ui.page=="手工台" and ui.craft_menu._tab==0,"单章作品从创作页开始")
	verify(await press_real_exact("雪人"),"选择雪人章")
	await settle_ui(4)
	verify(ui.craft_menu._tool==Craft.SNOW,"生产雪人工具选中")
	var pad:=ui.content.find_child("CraftPaper",true,false) as Control
	verify(pad!=null and pad.is_visible_in_tree(),"单章画布可见")
	await shot_ui("stamp-puzzle-blank")
	if pad==null or not await click_control(pad,"真实盖单枚雪人章",false):return
	await settle_ui(6)
	verify(book.draft.marks.size()==1,"只有一枚雪人章")
	if book.draft.marks.is_empty():return
	var mark:Dictionary=book.draft.marks[0]
	verify(int(mark.motif)==Craft.SNOW and Array(mark.snow)==[0,0,-1],"单章造型写入")
	await shot_ui("stamp-puzzle-stamped")
	verify(await press_real_exact("预览"),"打开作品预览")
	await settle_ui(5)
	var title_edit:LineEdit=null
	for node in ui.content.find_children("*","LineEdit",true,false):
		var candidate:=node as LineEdit
		if candidate!=null and candidate.is_visible_in_tree():title_edit=candidate
	verify(title_edit!=null,"单章作品名输入框")
	if title_edit==null:return
	title_edit.text="单章雪人特写"
	title_edit.text_changed.emit(title_edit.text)
	await settle_ui(4)
	await shot_ui("stamp-puzzle-preview")
	verify(await press_real_exact("完成作品"),"真实完成单章作品")
	await settle_ui(6)
	verify(book.entries.size()==1,"单章作品入库")
	if book.entries.size()!=1:return
	var original_before:Dictionary=book.entry(0).design.duplicate(true)
	verify(PuzzlePrint.snow_portrait(sim,0).size()>0 and PuzzlePrint.snow_portrait(sim,0).has("mark"),"生产识别单章特写")
	await shot_ui("stamp-puzzle-album")

	puzzle.restore({})
	puzzle.clears=[0,0]
	ui.show_page("家庭游戏")
	await settle_ui(5)
	ui.daily.game_tab="家庭拼图"
	ui.rebuild()
	await settle_ui(6)
	var puzzle_menu=ui.games_menu.puzzles
	verify(ui.page=="家庭游戏" and ui.daily.game_tab=="家庭拼图","进入家庭拼图")
	verify(await press_real_exact("作品册"),"选择单章作品源")
	await settle_ui(6)
	verify(puzzle_menu.work==0 and puzzle_menu.photo=="" and puzzle_menu.mode=="桌上","作品源绑定单章")
	verify(PuzzlePrint.snow_portrait(sim,puzzle_menu.work).size()>0,"预览仍是单章特写")
	await shot_ui("stamp-puzzle-source")
	for total:int in [6,12]:
		var word:="6 块　随手拼" if total==6 else "12 块　慢慢拼"
		verify(await press_real_exact(word),"选择 %d 块"%total)
		await settle_ui(4)
		verify(puzzle_menu.count==total,"%d 块状态"%total)
		verify(await press_real_exact("摊开拼图"),"摊开 %d 块"%total)
		await settle_ui(6)
		var snow_card:Dictionary=PuzzlePrint.snow_portrait(sim,puzzle.board.get("work",-1))
		verify(snow_card.has("mark") and Array(snow_card.mark.points)==[Vector2i.ZERO],"%d 块使用特写画"%total)
		var board:=ui.content.find_child("PuzzleBoard",true,false) as Control
		verify(board!=null and board.is_visible_in_tree(),"%d 块棋盘可见"%total)
		for piece_node in board.find_children("*","Control",true,false):
			var art:=piece_node as Control
			var script:Script=art.get_script() if art!=null else null
			if script!=null and script.resource_path.ends_with("family_puzzle_print.gd"):
				verify(art.get("portrait").size()>0,"%d 块纸扣不是空白"%total)
				verify(int(art.get("across"))==(3 if total==6 else 4) and int(art.get("rows"))==(2 if total==6 else 3),"%d 块切分正确"%total)
		verify(await solve_puzzle(total,"stamp-snow-close-%d"%total),"%d 块真实拼完"%total)
		if not await press_real_exact("再挑一幅"):return
		await settle_ui(5)
	var original_after:Dictionary=book.entry(0).design.duplicate(true)
	verify(original_after==original_before,"拼图不改动原作")
	verify(original_after.marks.size()==1 and int(original_after.marks[0].motif)==Craft.SNOW,"原作仍是单章雪人")
	verify(puzzle.clears==[1,1],"两种尺寸完成计数")
	await shot_ui("stamp-puzzle-original-final")

func sign_detail(plan:Dictionary,tag:String,look:Array,serving:int)->Dictionary:
	var index:int=Cake.sign_index(plan)
	verify(index>=0,tag+" 雪人牌存在")
	if index<0:return {}
	var marks:Array=plan.get("art",{}).get("marks",[])
	var mark:Dictionary=marks[index]
	verify(String(mark.get("kind",""))==Recipes.SNOW_SIGN,tag+" 牌型正确")
	verify(Array(mark.get("snow",[]))==look,tag+" 牌上造型读回")
	verify(Recipes.inside(plan.mold,int(mark.get("x",0)),int(mark.get("y",0))),tag+" 牌脚在盘内")
	verify(Cake.snow_serving(plan)==serving,tag+" 牌所在切片")
	return mark

func marks_without_sign(plan:Dictionary)->Array:
	var out:Array=[]
	for mark:Dictionary in plan.get("art",{}).get("marks",[]):
		if String(mark.get("kind",""))!=Recipes.SNOW_SIGN:out.append(mark.duplicate(true))
	return out

func studio_canvas(tag:String)->Control:
	var canvas:=game.ui.content.find_child("CakeStudio",true,false) as Control
	verify(canvas!=null and canvas.is_visible_in_tree(),tag+" 裱花画布存在")
	if canvas==null:return null
	var script:Script=canvas.get_script()
	verify(script!=null and script.resource_path.ends_with("kitchen_cake.gd"),tag+" 使用真实蛋糕画布")
	var sc:=game.ui.content.get_parent() as ScrollContainer
	verify(sc!=null,tag+" 裱花滚动容器")
	if sc==null:return null
	verify(await place_control_visible(canvas,sc),tag+" 裱花画布滚入")
	var view:=ui_visible_rect(sc)
	var rect:=canvas.get_global_rect()
	verify(view.encloses(rect),tag+" 裱花画布不裁切")
	return canvas

func cake_screen(canvas:Control,p:Vector2)->Vector2:
	var zoom:float=canvas._scale_factor()
	var local:Vector2=(Vector2(p.x,p.y)*.1).rotated(canvas._angle())
	return canvas.get_global_rect().position+canvas._center()+local*zoom

func check_sign_picture(canvas:Control,p:Vector2,tag:String)->void:
	var foot:=cake_screen(canvas,p)
	var head:=cake_screen(canvas,p+Vector2(0,-390.))
	var rect:=canvas.get_global_rect().grow(-3.)
	verify(rect.has_point(foot),tag+" 牌脚在画面内 "+str(foot))
	verify(rect.has_point(head),tag+" 纸牌不出画 "+str(head))

func expand_tools(tag:String)->bool:
	if game.ui.kitchen_menu.drawer=="工具":return true
	var opener:=button_exact("工具")
	if opener==null:opener=button_contains("换工具")
	verify(opener!=null and opener.visible and not opener.disabled,tag+" 换工具入口")
	if opener==null:return false
	return await click_control(opener,"触摸换工具 "+tag)

func assert_tool_icon(button:Button,look:Array,tag:String)->void:
	var icon:Control=null
	for node in button.find_children("*","Control",true,false):
		var candidate:Control=node
		if candidate is Cake.SnowIcon:
			icon=candidate
			break
	verify(icon!=null and icon.is_visible_in_tree(),tag+" 雪人牌图标可见")
	if icon==null:return
	verify(Array(icon.get("look"))==look,tag+" 图标造型与院子一致")

func choose_tool(tool:String,look:Array,tag:String)->bool:
	if not await expand_tools(tag):return false
	await settle_ui(4)
	var button:=button_exact(tool)
	verify(button!=null and button.visible and not button.disabled,tag+" 工具 "+tool)
	if button==null:return false
	if tool==Recipes.SNOW_SIGN:assert_tool_icon(button,look,tag)
	if not await click_control(button,"选择"+tool+" "+tag):return false
	await settle_ui(5)
	verify(game.ui.kitchen_menu.brush==tool,tag+" 工具真实选中 "+tool)
	var canvas:=await studio_canvas(tag+"-"+tool)
	if canvas==null:return false
	verify(String(canvas.get("tool"))==tool,tag+" 画布工具真实选中")
	return true


func check_tool_grid(tag:String,with_snow:=true)->void:
	var grids:Array=game.ui.content.find_children("*","GridContainer",true,false)
	var grid:GridContainer=grids[0] if not grids.is_empty() else null
	verify(grid!=null and grid.visible and grid.is_visible_in_tree(),tag+" 工具网格存在")
	if grid==null:return
	verify(grid.columns==4,tag+" 工具网格为4列 columns="+str(grid.columns))
	verify(grid.get_child_count()==(8 if with_snow else 7),tag+" 工具网格数量 count="+str(grid.get_child_count()))
	var snow_zone:=false
	for node in grid.get_children():
		var button:Button=node
		verify(button.visible and not button.disabled and button.is_visible_in_tree(),tag+" 工具按钮可见 "+button.text)
		verify(button.size.x>8. and button.size.y>24.,tag+" 工具有真实点击区 "+button.text+" "+str(button.size))
		if button.text==Recipes.SNOW_SIGN:snow_zone=true
		var font:Font=button.get_theme_font("font")
		var font_size:int=button.get_theme_font_size("font_size")
		var text_width:float=font.get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		verify(button.get_combined_minimum_size().x<=button.size.x+2.,tag+" 工具不横向截断 "+button.text)
		var icon:Control=button.find_child("ToolIcon",true,false) as Control
		verify(icon!=null and icon.visible and icon.is_visible_in_tree(),tag+" 工具图标存在 "+button.text)
		if icon==null:continue
		var icon_rect:=icon.get_global_rect()
		var button_rect:=button.get_global_rect()
		verify(button_rect.encloses(icon_rect),tag+" 图标不出按钮 "+button.text+" icon="+str(icon_rect)+" button="+str(button_rect))
		verify(icon.mouse_filter==Control.MOUSE_FILTER_IGNORE,tag+" 图标不截获点击 "+button.text)
		verify(text_width+float(icon.get("offset_right"))+3.<=button.size.x,tag+" 图标不挤文字 "+button.text)
		if button.text==Recipes.SNOW_SIGN:
			verify(icon is Cake.SnowIcon,tag+" 雪人牌用 SnowIcon")
			verify(not Array(icon.get("look")).is_empty(),tag+" 雪人牌图标有造型")
		else:
			verify(icon is Cake,tag+" 普通工具用 Cake 图标 "+button.text)
			verify(bool(icon.get("_swatch")),tag+" 普通工具进入色板模式 "+button.text)
			verify(String(icon.get("tool"))==button.text,tag+" 工具图标对应菜料 "+button.text)
	verify(snow_zone==with_snow,tag+" 雪人牌热区正确")


func assert_button_no_scroll(button:Button,tag:String)->void:
	var sc:=game.ui.content.get_parent() as ScrollContainer
	verify(sc!=null,tag+" 滚动容器存在")
	if sc==null or button==null:return
	var view:=sc.get_global_rect()
	var title_bottom:=view.position.y
	var titles:Array=[game.ui.badge]
	if is_instance_valid(game.ui.daily.back):titles.append(game.ui.daily.back)
	var header:Control=game.ui.badge.get_parent()
	if header!=null:
		for child in header.get_children():
			var control:Control=child
			if is_instance_valid(control) and control.is_visible_in_tree() and control.name in ["Close","Remind"]:titles.append(control)
	for item in titles:
		var control:Control=item
		if is_instance_valid(control) and control.is_visible_in_tree():title_bottom=maxf(title_bottom,control.get_global_rect().end.y)
	var top:=maxf(view.position.y+8.,title_bottom+8.)
	var bottom:=view.end.y-8.
	var rect:=button.get_global_rect()
	verify(sc.scroll_vertical==0,tag+" 无需滚动 scroll="+str(sc.scroll_vertical))
	verify(rect.position.y>=top and rect.end.y<=bottom,tag+" 按钮完整在可视区 rect="+str(rect)+" view_y="+str(Vector2(top,bottom)))
	verify(rect.position.x>=view.position.x+2. and rect.end.x<=view.end.x-2.,tag+" 按钮不出横向可视区")

func place_discrete(canvas:Control,p:Vector2,look:Array,tag:String)->bool:
	if canvas==null:return false
	var point:=cake_screen(canvas,p)
	var sc:=game.ui.content.get_parent() as ScrollContainer
	verify(sc!=null and ui_visible_rect(sc).has_point(point),tag+" 落点可见 "+str(point))
	if sc==null:return false
	await input_down(point)
	await input_move(point+Vector2(2,-2),Vector2(2,-2))
	if tag.contains("雪人牌"):await shot_ui(tag+"-preview")
	await input_move(point,Vector2(-2,2))
	await input_up(point)
	await settle_ui(5)
	if tag.contains("雪人牌"):check_sign_picture(canvas,p,tag)
	return true

func place_flower(canvas:Control,from:Vector2,to:Vector2,tag:String)->bool:
	if canvas==null:return false
	var a:=cake_screen(canvas,from)
	var b:=cake_screen(canvas,to)
	var sc:=game.ui.content.get_parent() as ScrollContainer
	var view:=ui_visible_rect(sc) if sc!=null else Rect2()
	verify(view.has_point(a) and view.has_point(b),tag+" 花路径可见")
	if sc==null or not view.has_point(a) or not view.has_point(b):return false
	await input_down(a)
	await input_move((a+b)*.5,b-a)
	await shot_ui(tag+"-mid")
	await input_move(b,b-a)
	await input_up(b)
	await settle_ui(5)
	return true

func yard_ready(tag:String)->bool:
	if game.ui.page!="":game.ui.show_page("")
	game.ui.hide()
	sim.select(0)
	sim.minutes=13.*60.
	for i in 5:
		var a:Dictionary=sim.people[i]
		sim.clear(i)
		a.p=Front.LANDING[i]
		a.zone=0
		a.stair=-1.
		a.face=atan2(Front.CENTER.x-a.p.x,Front.CENTER.y-a.p.y)
		a.moving=false
		a.look=12
		a.auto=false
		verify(sim.nav.allows(a.zone,a.p),str(a.p)+" 前院落脚点")
	game.last_zone=-1
	game.tracked=Vector3.INF
	game.reset_camera()
	game.dusk=-1.
	game.flurries=-1.
	game._update_view()
	game.yaw=.3
	game._update_view()
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.face=atan2(Front.CENTER.x-a.p.x,Front.CENTER.y-a.p.y)
		a.stair=-1.
	verify(Routes.arrived(sim,"front_yard"),tag+" 五人在前院落点")
	return Routes.arrived(sim,"front_yard")

func yard_render(frames:=30)->void:
	for i in frames:
		game.yard.frame(minf(1./30.,.08))
		await process_frame
	for i in 3:await RenderingServer.frame_post_draw

func yard_visual_ready(look:Array,tag:String)->void:
	var snow:Node3D=game.yard.stage.snowman
	verify(is_instance_valid(snow) and snow.visible,tag+" 雪人舞台可见")
	verify(game.yard.stage.last_stack>.99,tag+" 前院堆叠完成渲染 "+str(game.yard.stage.last_stack))
	if is_instance_valid(snow):
		verify(snow.head.visible,tag+" 雪人头可见")
		verify(absf(snow.belly.transform.basis.get_scale().x-1.)<.02,tag+" 大雪球完整 "+str(snow.belly.transform.basis.get_scale()))
		var head_scale:Vector3=snow.head_rest.basis.get_scale()
		verify((snow.head.transform.basis.get_scale()-head_scale).length()<.02,tag+" 小雪球完整 "+str(snow.head.transform.basis.get_scale())+" rest="+str(head_scale))
	verify(Array(game.yard.outfit)==look,tag+" 前院渲染造型与状态一致")

func yard_complete(look:Array,remake:bool,tag:String)->bool:
	if not await yard_ready(tag):return false
	game.ui.hide()
	game.yard.begin(false)
	await yard_render(12)
	verify(game.yard.active,tag+" 前院玩法开启")
	if not game.yard.active:return false
	if remake:
		game.yard.alternate()
		await yard_render(12)
		verify(int(game.yard.phase)==11,tag+" 只换装扮进入挑选")
	else:
		game.yard.advance()
		await yard_render(6)
		for i in 24:
			var phase:int=int(game.yard.phase)
			if phase==11:break
			if phase in [1,2,3,5,6,7,8,9,10]:game.yard.advance()
			else:
				verify(false,tag+" 前院步骤受阻 phase="+str(phase))
				return false
			await yard_render(6)
		verify(int(game.yard.phase)==11,tag+" 滚雪球完成")
	if int(game.yard.phase)!=11:return false
	for slot in 3:
		for attempt in 8:
			if Array(game.yard.outfit)[slot]==look[slot]:break
			game.yard.change(slot)
			await yard_render(6)
		verify(Array(game.yard.outfit)[slot]==look[slot],tag+" 装扮项真实切换 "+str(slot))
	if Array(game.yard.outfit)!=look:return false
	await yard_render(30)
	yard_visual_ready(look,tag)
	await capture(tag+"-yard-dress")
	game.yard.advance()
	await yard_render(30)
	yard_visual_ready(look,tag)
	verify(int(game.yard.phase)==12 and Wishes.current(sim)==look,tag+" 前院造型写入")
	await capture(tag+"-yard-finish")
	game.yard.advance()
	await settle_ui(5)
	verify(not game.yard.active,tag+" 前院返回院子")
	return not game.yard.active and Wishes.current(sim)==look

func open_decorate(id:int,tag:String)->bool:
	if game.ui.page!="家庭厨房":
		game.ui.show_page("家庭厨房")
		await settle_ui(5)
	game.ui.kitchen_menu._open_entry(id)
	await settle_ui(5)
	verify(game.ui.page=="家庭厨房" and game.ui.kitchen_menu.screen=="出锅",tag+" 打开成品")
	if game.ui.page!="家庭厨房" or game.ui.kitchen_menu.screen!="出锅":
		print("OPEN_DECORATE_DIAG page=",game.ui.page," screen=",game.ui.kitchen_menu.screen," selected=",game.ui.kitchen_menu.selected," wanted=",id)
	if not await press_real_exact("加夹心，摆装饰"):return false
	await settle_ui(5)
	verify(game.ui.kitchen_menu.screen=="装饰" and game.ui.kitchen_menu.baked==id,tag+" 进入装饰")
	if not await press_real_exact("自由裱花    ·    摆水果、插小牌"):return false
	await settle_ui(5)
	verify(game.ui.kitchen_menu.screen=="裱花台",tag+" 进入裱花台")
	return true

func check_right_caption(canvas:Control,tag:String)->void:
	var zoom:float=canvas._scale_factor()
	var center:Vector2=canvas._center()
	var origin:Vector2=canvas.get_global_rect().position
	var cross:=origin+center+Vector2(228.,-21.)*zoom
	var words:=Rect2(cross+Vector2(-70.,84.),Vector2(140.,24.))
	var pass_button:=named_button("PassSlice")
	if pass_button==null:return
	var button_rect:=pass_button.get_global_rect()
	var cover:=words.intersection(button_rect)
	print("SIGN_CAPTION_DIAG words=",words," button=",button_rect," cover=",cover.size)
	verify(cover.size.x<=2. or cover.size.y<=2.,tag+" 右侧切面文字不被小碟挡住")

func snow_pass(tag:String,id:int)->bool:
	var book=sim.days.kitchen
	if not await slice_entry(id,tag+" 成品"):return false
	if not await press_real_exact("切成五块"):return false
	await settle_ui(6)
	verify(book.entries[id].cut and book.left(id)==5,tag+" 真实切开")
	verify(Cake.snow_serving(book.entries[id].plan)==1,tag+" 雪人牌在第二片")
	var first:=named_button("PassSlice")
	verify(first!=null and first.is_visible_in_tree(),tag+" 小碟可见")
	if first==null:return false
	verify(String(first.tooltip_text)=="分一块给身边的伙伴",tag+" 首片普通提示")
	verify(String(first.accessibility_name)=="挑一位伙伴分蛋糕",tag+" 首片可达名")
	if not await press_named("PassSlice",tag+" 打开首片"):return false
	await settle_ui(4)
	verify(label_exact("第一块想给谁？")!=null,tag+" 首片标题")
	if not await press_real_exact("给 "+sim.HEROES[2]):return false
	await settle_ui(6)
	verify(book.left(id)==4 and book.entries[id].used==1,tag+" 首片真实分出")
	var second:=named_button("PassSlice")
	verify(second!=null and second.is_visible_in_tree(),tag+" 第二片小碟")
	if second==null:return false
	var cake:Control=second.get_parent() as Control
	verify(cake!=null and int(cake.get("on_plate"))==4,tag+" 盘上剩四片")
	verify(String(second.tooltip_text)=="把有雪人牌的这块分给谁？",tag+" 雪人片提示")
	verify(String(second.accessibility_name)=="把有雪人牌的这块分给谁？",tag+" 雪人片可达名")
	if cake!=null:check_right_caption(cake,tag)
	if not await press_named("PassSlice",tag+" 打开雪人片"):return false
	await settle_ui(4)
	verify(label_exact("这块插着小雪人，想给谁？")!=null,tag+" 雪人片标题")
	await shot_ui(tag+"-picker")
	if not await press_real_exact("先放回盘里"):return false
	await settle_ui(4)
	verify(book.left(id)==4,tag+" 取消不扣片")
	if not await press_named("PassSlice",tag+" 重开雪人片"):return false
	await settle_ui(4)
	verify(label_exact("这块插着小雪人，想给谁？")!=null,tag+" 重开后雪人片标题")
	if not await press_real_exact("给 "+sim.HEROES[1]):return false
	await settle_ui(6)
	verify(book.left(id)==3 and book.entries[id].used==2 and 1 in book.entries[id].tasted,tag+" 雪人片真实送出")
	var after:=named_button("PassSlice")
	if after!=null:
		var after_cake:Control=after.get_parent() as Control
		verify(after_cake!=null and int(after_cake.get("on_plate"))==3,tag+" 送出后盘面状态")
		verify(after_cake==null or Cake.snow_serving(book.entries[id].plan)<5-int(after_cake.get("on_plate")),tag+" 送出后不再显示雪人牌")
	await shot_ui(tag+"-after-give")
	if not await press_real_exact("便当与留饭"):return false
	await settle_ui(5)
	await shot_ui(tag+"-box-preview")
	if not await press_real_exact("装好这一份"):return false
	await settle_ui(6)
	verify(game.ui.kitchen_menu.just_packed and book.left(id)==2,tag+" 普通片装盒")
	await shot_ui(tag+"-box-receipt")
	var packed:=0
	for parcel:Dictionary in book.packs:
		if parcel.get("id")==id:packed+=1
	verify(packed==1,tag+" 装盒登记")
	if not await press_real_exact("去看饭盒"):return false
	await settle_ui(5)
	verify(game.ui.kitchen_menu.screen=="饭盒",tag+" 打开饭盒")
	var has_cake:=false
	for node in game.ui.content.find_children("*","Control",true,false):
		var picture:Control=node
		var script:Script=picture.get_script()
		if script!=null and script.resource_path.ends_with("kitchen_cake.gd"):has_cake=true
	verify(not has_cake,tag+" 装盒页不把切片画成整只雪人牌")
	await shot_ui(tag+"-packed")
	return true

func snow_sign_review()->void:
	var ui=game.ui
	var book=sim.days.kitchen
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	sim.done.erase("yard_snow")
	book.entries.clear()
	book.packs.clear()
	book.favorites.clear()
	book.fridge={}
	verify(Wishes.current(sim).is_empty(),"未做雪人时无造型")
	verify(sim.bag.receive_parcel({"面粉":4,"鸡蛋":4,"牛奶":4,"草莓":4,"奶油":4}),"雪人牌备料")
	ui.show_page("家庭厨房")
	await settle_ui(5)
	var round_id:int=await oven_run("sign-round","轻轻翻拌","圆形","中温烤透",false)
	verify(round_id>=0,"圆模真实烤胚")
	if round_id<0:return
	if not await open_decorate(round_id,"无雪人"):return
	if not await expand_tools("无雪人"):return
	await settle_ui(4)
	verify(button_exact(Recipes.SNOW_SIGN)==null,"未做雪人没有雪人牌入口")
	check_tool_grid("未做雪人工具",false)
	await shot_ui("sign-absent-tools")
	ui.kitchen_menu._open_entry(round_id)
	await settle_ui(5)

	var bare:Array=[0,1,-1]
	if not await yard_complete(bare,false,"sign-bare"):return
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	await settle_ui(4)
	if not await open_decorate(round_id,"裸头装饰"):return
	var canvas:=await studio_canvas("裸头装饰")
	if canvas==null:return
	if not await expand_tools("裸头装饰"):return
	await settle_ui(4)
	var snow_button:=button_exact(Recipes.SNOW_SIGN)
	verify(snow_button!=null,"做雪人后出现雪人牌")
	if snow_button!=null:assert_tool_icon(snow_button,bare,"裸头雪人牌")
	check_tool_grid("裸头工具")
	await shot_ui("sign-bare-tools")
	if not await press_real_contains("套用模板"):return
	await shot_ui("sign-bare-template")
	if not await press_real_contains("换工具"):return
	await settle_ui(4)
	if not await choose_tool("小牌",bare,"小牌工具页"):return
	verify(game.ui.kitchen_menu.brush=="小牌","小牌工具真实选中")
	await shot_ui("sign-bare-sign-text")
	if not await choose_tool(Recipes.SNOW_SIGN,bare,"裸头雪人牌"):return
	canvas=await studio_canvas("裸头落牌")
	if canvas==null:return
	var before:int=Array(menu_draft_marks()).size()
	if not await place_discrete(canvas,Vector2(300,300),bare,"sign-bare-雪人牌"):return
	await settle_ui(4)
	verify(Array(menu_draft_marks()).size()==before+1,"落牌只加一笔")
	var draft_mark:=sign_detail(game.ui.kitchen_menu.draft,"裸头草稿",bare,1)
	verify(not draft_mark.is_empty(),"裸头草稿有牌")
	await shot_ui("sign-bare-placed")

	if not await choose_tool("草莓",bare,"草莓工具"):return
	canvas=await studio_canvas("草莓")
	if canvas==null or not await place_discrete(canvas,Vector2(-300,-220),bare,"sign-bare-strawberry"):return
	if not await choose_tool("奶油花",bare,"奶油花工具"):return
	canvas=await studio_canvas("奶油花")
	if canvas==null or not await place_flower(canvas,Vector2(-120,170),Vector2(0,180),"sign-bare-flower"):return
	await settle_ui(4)
	verify(Array(game.ui.kitchen_menu.draft.get("art",{}).get("marks",[])).size()>=4,"草莓和奶油花落盘")
	var old_marks:Array=marks_without_sign(game.ui.kitchen_menu.draft)
	var turn:=button_exact("转动")
	verify(turn!=null,"转动按钮存在")
	if turn!=null:assert_button_no_scroll(turn,"新裱花转动")
	if turn==null:return
	if not await click_header_control(turn,"触摸 转动"):return
	await settle_ui(4)
	verify(int(game.ui.kitchen_menu.draft.get("art",{}).get("turn",0))==1,tag_turn_check("转动"))
	verify(marks_without_sign(game.ui.kitchen_menu.draft)==old_marks,"转动不改配料坐标")
	await shot_ui("sign-bare-turned")
	if not await choose_tool(Recipes.SNOW_SIGN,bare,"移动雪人牌"):return
	canvas=await studio_canvas("移动雪人牌")
	if canvas==null or not await place_discrete(canvas,Vector2(-320,300),bare,"sign-move-雪人牌"):return
	await settle_ui(4)
	verify(sign_detail(game.ui.kitchen_menu.draft,"移动牌",bare,2).get("x",-1)==-320,"雪人牌真实移动")
	verify(marks_without_sign(game.ui.kitchen_menu.draft)==old_marks,"移动牌不动花")
	var turn_after_move:=button_exact("转动")
	verify(turn_after_move!=null,"移动后转动按钮存在")
	if turn_after_move!=null:assert_button_no_scroll(turn_after_move,"移动后转动")
	await shot_ui("sign-bare-moved")
	if not await press_real_exact("撤销"):return
	await settle_ui(5)
	verify(sign_detail(game.ui.kitchen_menu.draft,"撤销牌",bare,1).get("x",-1)==300,"撤销恢复牌位")
	verify(marks_without_sign(game.ui.kitchen_menu.draft)==old_marks,"撤销恢复花")
	await shot_ui("sign-bare-undo")
	if not await press_real_unique_exact("完成裱花"):return
	await settle_ui(5)
	if not await press_real_exact("就这样，回料理台"):return
	await settle_ui(5)
	if not await press_real_exact("抹好奶油，完成装饰"):return
	await settle_ui(7)
	verify(game.ui.kitchen_menu.screen=="出锅" and game.ui.kitchen_menu.selected==round_id,"裸头蛋糕完成")
	sign_detail(book.entries[round_id].plan,"裸头成品",bare,1)
	verify(Recipes.valid(book.entries[round_id].plan),"裸头成品配方有效")
	await shot_ui("sign-round-made")

	if not await press_real_exact("收藏画片"):return
	await settle_ui(5)
	verify(book.entries[round_id].prints==[false],"收藏整只原作")
	if not await press_real_exact("展开  取名、画片与复做"):return
	await settle_ui(4)
	if not await press_real_exact("翻画片"):return
	await settle_ui(5)
	verify(game.ui.kitchen_menu.screen=="成品画" and label_exact("刚做好时")!=null,"画片页读原作")
	await shot_ui("sign-round-album")
	if not await press_real_exact("回到这一页"):return
	await settle_ui(5)

	ui.show_page("生活")
	await settle_ui(4)
	ui.daily.life_tab="今天"
	ui.rebuild()
	await settle_ui(4)
	if not await press_real_exact("家庭日记"):return
	await settle_ui(5)
	var diary_day:int=Diary.day(sim)
	verify(ui.page=="家庭日记" and ui.family_pages.key==diary_day,"裸头日记落在今天")
	verify(label_contains(Wishes.diary_line(bare))!=null,"今日日记读裸头原文")
	await shot_ui("sign-bare-diary")
	verify(await click_header_control(ui.daily.back,"返回生活"),"家庭日记返回钮可按")
	await settle_ui(4)
	verify(ui.page=="生活","裸头日记返回生活")
	ui.show_page("家庭厨房")
	await settle_ui(5)

	var old_plan:Dictionary=book.entries[round_id].plan.duplicate(true)
	var old_album:Array=book.entries[round_id].prints.duplicate(true)
	var antler:Array=[1,1,1]
	if not await yard_complete(antler,true,"sign-antler"):return
	place(1,Vector2(14.55,2.05),.2)
	ui.show()
	ui.render()
	var square_base:Dictionary=Recipes.recipe(Recipes.BASE_NAME)
	square_base.mold="方形"
	if old_plan.has("bake"):square_base.bake=old_plan.bake.duplicate(true)
	verify(square_base.get("bake",{})==old_plan.get("bake",{}),"方形基胚沿用旧烤法")
	var square_id:int=book.cook(sim,square_base)
	verify(square_id>=0,"方模基胚真实备料 "+book.error)
	if square_id<0:return
	ui.show_page("家庭厨房")
	await settle_ui(5)
	var square_old:Dictionary=old_plan.duplicate(true)
	square_old.mold="方形"
	verify(Recipes.valid(square_old),"复做旧设计改方模仍有效")
	game.ui.kitchen_menu._open_plan(square_old,square_id)
	await settle_ui(5)
	verify(game.ui.kitchen_menu.baked==square_id,"旧设计绑定新基胚")
	if not await press_real_exact("模具、夹心与装饰  ·  方形 草莓"):return
	await settle_ui(5)
	if not await press_real_exact("自由裱花    ·    摆水果、插小牌"):return
	await settle_ui(5)
	canvas=await studio_canvas("复做旧牌")
	if canvas==null:return
	sign_detail(game.ui.kitchen_menu.draft,"复做旧牌仍是裸头",bare,1)
	await shot_ui("sign-square-old")
	if not await choose_tool(Recipes.SNOW_SIGN,bare,"摘牌前选工具"):return
	canvas=await studio_canvas("摘牌")
	if canvas==null:return
	if not await press_real_exact("摘下雪人牌"):return
	await settle_ui(5)
	verify(Cake.sign_index(game.ui.kitchen_menu.draft)<0,"旧牌真实摘下")
	verify(marks_without_sign(game.ui.kitchen_menu.draft)==marks_without_sign(square_old),"摘牌保留原花")
	await shot_ui("sign-square-removed")
	if not await choose_tool(Recipes.SNOW_SIGN,antler,"鹿角雪人牌"):return
	canvas=await studio_canvas("鹿角落牌")
	if canvas==null or not await place_discrete(canvas,Vector2(300,300),antler,"sign-antler-雪人牌"):return
	await settle_ui(4)
	sign_detail(game.ui.kitchen_menu.draft,"鹿角新牌",antler,1)
	verify(marks_without_sign(game.ui.kitchen_menu.draft)==marks_without_sign(square_old),"换牌保留原花")
	await shot_ui("sign-square-antler")
	if not await press_real_unique_exact("完成裱花"):return
	await settle_ui(5)
	if not await press_real_exact("就这样，回料理台"):return
	await settle_ui(5)
	if not await press_real_exact("抹好奶油，完成装饰"):return
	await settle_ui(7)
	verify(game.ui.kitchen_menu.selected==square_id,"鹿角蛋糕完成")
	sign_detail(book.entries[square_id].plan,"鹿角成品",antler,1)
	verify(book.entries[round_id].plan==old_plan,"复做不改旧蛋糕配方")
	verify(book.entries[round_id].prints==old_album,"复做不改旧画片")
	await shot_ui("sign-square-made")
	verify(book.entries[round_id].plan.get("art",{}).get("turn",0)==1,"旧设计转动读回")
	var bare_diary:String=Wishes.diary_line(bare)
	var bare_day:int=Diary.day(sim)
	verify(sim.days.diary.pages.has(bare_day),"裸头日记页存在")
	if sim.days.diary.pages.has(bare_day):
		verify(sim.days.diary.pages[bare_day].lines.any(func(line):return line.detail==bare_diary),"日记保留裸头原文")
	if not await snow_pass("sign-pass",round_id):return

func tag_turn_check(item:String)->String:
	return item+" 真实写入"

func menu_draft_marks()->Array:
	return game.ui.kitchen_menu.draft.get("art",{}).get("marks",[])

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.tick(0.)
	sim=game.sim
	sim.days.tale.key="end"
	sim.date=25
	sim.time=10.
	sim.tree_on=true
	game.tale.complete()
	sim.days.purse.unlock()
	game.ui.motion_off=true
	await process_frame
	if OS.get_environment("GLM_DAILY_B3")=="1":
		await b3_review()
	elif OS.get_environment("GLM_DAILY_B6")=="1":
		await b6_review()
	elif OS.get_environment("GLM_DAILY_CRAFT")=="1":
		await craft_review()
	elif OS.get_environment("GLM_DAILY_COOK")=="1":
		await cook_review()
	elif OS.get_environment("GLM_DAILY_OVEN")=="1":
		await oven_review()
	elif OS.get_environment("GLM_DAILY_COURSES")=="1":
		await courses_review()
	elif OS.get_environment("GLM_DAILY_FRIDGE")=="1":
		await fridge_review()
	elif OS.get_environment("GLM_DAILY_STAMP_PUZZLE")=="1":
		await snow_stamp_puzzle_review()
	elif OS.get_environment("GLM_DAILY_SNOW_SIGN")=="1":
		await snow_sign_review()
	elif OS.get_environment("GLM_DIARY_STAMP")=="1":
		await diary_stamp_review()
	elif OS.get_environment("GLM_DAILY_SHELF")=="1":
		await shelf_snow_review()
	elif OS.get_environment("GLM_DAILY_MARKET_CARD")=="1":
		await market_card_review()
	elif OS.get_environment("GLM_DAILY_MARKET_ICONS")=="1":
		await market_icon_review()
	elif OS.get_environment("GLM_DAILY_SLICE")=="1":
		await slice_box()
	else:
		match batch:
			"river":await river()
			"home","phone":await home()
			"glm-ui","glm-touch":await glm_ui()
			"duet":await duet()
			"fishing":await fishing()
			"rooms":await rooms()
			"market":await market()
			_:verify(false,"未定义日常检查批次")
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("DAILY_VIEW_CHECKS ",checks," checks")
	print("DAILY_VIEW ",photos," photos, ",errors," failures")
	quit(0 if errors==0 else 1)
