extends SceneTree
## 真实 life 场景后台实走、按钮回调和模型节点，不读取渲染帧或相册。
const Life=preload("res://snow_street/life.tscn")
const Garden=preload("res://snow_street/patch_garden.gd")
const SAVE:="user://garden_test.cfg"
var app
var sim
var ui
var art
var checks:=0
var failed:=0

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1

func click(words:String)->bool:
	for b in ui.content.find_children("*","Button",true,false):
		if words in b.text and not b.disabled and b.visible:
			b.pressed.emit()
			return true
	return false

func walk()->bool:
	for j in 2500:
		sim.update(.07,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty() and not a.moving):return true
	return false

## 镜头对准尺子和萝卜：相册应给出对应专属标题。
func aim_title(want:String,label:String)->void:
	var ruler:MeshInstance3D=art.props["尺子"]
	var carrot:MeshInstance3D=art.props["萝卜"]
	var center:Vector3=(ruler.to_global(ruler.get_aabb().get_center())
			+carrot.to_global(carrot.get_aabb().get_center()))*.5
	var keep:Transform3D=app.camera.global_transform
	app.camera.global_transform=Transform3D(Basis.IDENTITY,center+Vector3(1.,.6,1.2))
	app.camera.look_at(center,Vector3.UP)
	var title:String=art.portrait_title(sim,app.photo_subjects(),app.camera)
	check(title==want,"%s（实得 %s）"%[label,title])
	app.camera.global_transform=keep
	app._update_view()

## 镜头转向别处：出画不得给专属标题。
func aim_away()->void:
	var keep:Transform3D=app.camera.global_transform
	var ruler:MeshInstance3D=art.props["尺子"]
	var p:Vector3=ruler.to_global(ruler.get_aabb().get_center())
	app.camera.global_transform=Transform3D(Basis.IDENTITY,p+Vector3(2.4,.9,.4))
	app.camera.look_at(p+Vector3(2.6,.1,-2.2),Vector3.UP)
	check(art.portrait_title(sim,app.photo_subjects(),app.camera)=="","出画无专属标题")
	app.camera.global_transform=keep
	app._update_view()

## 道具底应贴在 _top 实测表面上。
func grounded(m:MeshInstance3D,label:String)->void:
	var box:AABB=m.get_aabb()
	var a:Vector3=m.to_global(box.position)
	var b:Vector3=m.to_global(box.end)
	var bottom:float=minf(a.y,b.y)
	var floor_y:float=art._top(Rect2(minf(a.x,b.x),minf(a.z,b.z),
			absf(b.x-a.x),absf(b.z-a.z)))
	check(absf(bottom-floor_y)<.01,"%s 底 %.3f 贴表面 %.3f"%[label,bottom,floor_y])

## 比身高提示在面板上方，不压任何按钮。
func hint_layout()->void:
	await process_frame
	await process_frame
	var hint:Label
	for node in ui.content.find_children("*","Label",true,false):
		if "哪根更高" in node.text:hint=node
	check(hint!=null,"比身高提示在场")
	if hint==null:return
	var rect:=hint.get_global_rect()
	for b in ui.content.find_children("*","Button",true,false):
		if b.visible:
			check(not rect.intersects(b.get_global_rect()),"提示不挡 "+b.text)
			if "比身高" in b.text:
				check(rect.end.y<=b.get_global_rect().position.y+.001,"提示在比身高按钮上方")

## 收获提示、快门、对话按钮都不得压在 Yesbi 的屏幕投影上。
func unblocked(tag:String)->void:
	var screen:Vector2=app.camera.unproject_position(app.art.models[4].global_position+Vector3.UP*.55)
	var areas:=[] as Array
	if is_instance_valid(ui.current) and ui.current.visible:
		areas.append(["收了N份",ui.current.get_global_rect()])
	if ui.phone and is_instance_valid(ui.touch.shutter) and ui.touch.shutter.visible:
		areas.append(["快门",ui.touch.shutter.get_global_rect()])
	if is_instance_valid(ui.prompt) and ui.prompt.visible:
		areas.append(["对话提示",ui.prompt.get_global_rect()])
	for a in areas:
		check(not a[1].has_point(screen),"%s 的%s 不挡 Yesbi 投影 %s"%[tag,a[0],screen])

func tap_menu(button:Button,label:String)->void:
	var area:Rect2=(button.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,button.size)).intersection(root.get_visible_rect())
	check(button.is_visible_in_tree() and not button.disabled and area.has_area(),"视口内可点 "+label)
	if not area.has_area():return
	for down in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=1
		touch.position=area.get_center()
		touch.pressed=down
		root.push_input(touch,true)
		await process_frame

## 日常快门只允许出现在打开的菜单里。点击后菜单立即收起，再交给 life.take_photo。
func menu_photo(label:String)->void:
	ui.render()
	if ui.page!="":
		ui.show_page("")
		await process_frame
		await process_frame
	check(not ui.expanded and not ui.drawer.drawer.is_visible_in_tree(),"未开菜单时入口收起 "+label)
	if ui.phone:
		check(is_instance_valid(ui.touch.shutter) and ui.touch.shutter==ui.drawer.photo_button,"快门别名指向菜单拍照 "+label)
		check(not ui.touch.shutter.is_visible_in_tree(),"未开菜单不透出日常快门 "+label)
	check(ui.compact.is_visible_in_tree(),"菜单入口可见 "+label)
	# step() 推进生活时间，侧页退场则由真实帧上的 Tween 完成。
	# 退场中的触点不能穿透，关闭后只按一次就应展开。
	if ui.drawer.guard.closing:
		await tap_menu(ui.compact,"退场时的菜单 "+label)
		check(not ui.expanded,"退场时不透点 "+label)
	for i in 90:
		if not ui.drawer.guard.closing:break
		await process_frame
	check(not ui.drawer.guard.closing and not ui.panel.visible,"侧栏退场完成 "+label)
	await tap_menu(ui.compact,"日常菜单 "+label)
	await process_frame
	await process_frame
	check(ui.expanded and ui.drawer.drawer.is_visible_in_tree(),"日常菜单已展开 "+label)
	check(ui.drawer.photo_button.is_visible_in_tree(),"拍照键在菜单内可见 "+label)
	check(ui.drawer.photo_button.get_global_rect().intersects(ui.drawer.drawer.get_global_rect()),"拍照键随菜单遮挡 "+label)
	var photos:Array=sim.days.photos.duplicate(true)
	ui.notice_text=""
	await tap_menu(ui.drawer.photo_button,"拍照 "+label)
	await process_frame
	await process_frame
	check(not ui.expanded and not ui.drawer.drawer.is_visible_in_tree(),"菜单拍照后自动收起 "+label)
	check(not app.snapping and ui.notice_text=="请在图形试玩中拍照" and sim.days.photos==photos,"确实到达快门，无头拒拍不写相册 "+label)
	if ui.phone:
		check(not ui.touch.shutter.is_visible_in_tree(),"收起后不残留日常快门 "+label)
	check(ui.compact.is_visible_in_tree(),"拍照后菜单入口恢复 "+label)

func step(n:int)->void:
	for i in n:app._process(.05)

func open()->void:
	app._update_view()
	ui.render()
	if ui.phone:
		check(ui.touch.first.visible and ui.touch.first.text=="看菜园","触屏入口")
		ui.touch.first.pressed.emit()
	else:
		var event:=InputEventKey.new()
		event.keycode=KEY_F
		event.pressed=true
		app._unhandled_input(event)
	check(ui.page==Garden.PLACE,"田埂互动打开宽面板")
	if ui.phone:check(not ui.touch.shutter.is_visible_in_tree(),"菜园菜单不透出日常快门")

func roundtrip()->void:
	var data:Dictionary=sim.days.garden.save()
	var pantry:Dictionary=sim.bag.dump()
	var diary:Dictionary=sim.days.diary.save()
	check(sim.save_at(SAVE),"写隔离档")
	check(sim.read_at(SAVE) and sim.days.garden.save()==data and sim.bag.dump()==pantry and sim.days.diary.save()==diary,"读回四箱、冰箱、家庭日记")
	check(sim.days.garden.event.is_empty(),"读档不重播")
	app._update_view()

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	ui=app.ui
	art=app.garden_art
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=760.
	app.tale.complete()
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=1
		sim.people[i].p=sim.PARTY[i]
	var teams:Array=sim.teams.duplicate(true)
	sim.visit(Garden.PLACE)
	check(walk() and sim.people.all(func(a):return a.zone==3 and sim.nav.allows(3,a.p)),"五只从一楼过后门走到田埂")
	check(sim.actor().p.distance_to(Garden.LANDING)<.2 and Garden.near(sim.actor()),"站位与互动点一致")
	check(Garden.nearby(sim).size()==4,"五只互相够得着")
	var old:ConfigFile=sim.snapshot()
	var days:Dictionary=old.get_value("life","days")
	days.erase("garden")
	old.set_value("life","days",days)
	check(old.save(SAVE)==OK and sim.read_at(SAVE) and sim.days.garden.beds==[{},{},{},{}],"旧生活档缺菜园字段直接读入")
	for i in Garden.BOXES:
		var half:float=1.325*art.Parts.length_scale(i)
		var x:float=art.Parts.center_x(i)
		var z:float=Garden.BOX_Z[i]
		check(x-half>=.4 and x+half<=3.3 and z-.69>=-8. and z+.69<=-1.5,"暖箱包络 "+str(i))
		for side in [-1.,1.]:
			check(not sim.nav.allows(3,Vector2(x+half+.3,z+side*.68)) and sim.nav.allows(3,Vector2(3.7,z+side*.68)),"暖箱东侧留出角色半径，田埂可走 "+str(i))
	for i in 5:
		for j in i:check(sim.people[i].p.distance_to(sim.people[j].p)>.86,"田埂站位分开 %d/%d"%[i,j])
	check(art.root.is_inside_tree() and art.plants.size()==4 and art.lids.size()==4,"四箱安装完毕")
	check(art.lids[0].get_node("Glass").material_override.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA,"透明暖盖")
	open()
	await process_frame
	await process_frame
	check(ui.content.get_combined_minimum_size().x<=ui.content.get_parent().size.x,"宽面板无横向溢出")
	check(click("种胡萝卜"),"第一箱播种")
	step(14)
	check(art.plants[0].visible and art.props.has("种子") and art.props["种子"].visible and art.lids[0].rotation.z>.1,"种子落下与暖盖开启")
	check(click("请 Yesbi 浇水"),"请求 Yesbi 照料")
	step(17)
	check(art.props.has("水壶") and art.props["水壶"].visible and art.props["水滴"].visible,"水壶与水滴可见")
	check(art.props["水滴"].multimesh.instance_count==22,"同一批水珠")
	check(not click("自己浇水"),"同日无多浇按钮")
	check(click("2 号") and click("种草莓") and click("自己浇水"),"第二箱草莓，亲自浇水")
	ui.show_page("")
	var legacy:ConfigFile=sim.snapshot()
	var record:Dictionary=legacy.get_value("life","days")
	var four:Array=record.garden.beds.duplicate(true)
	record.garden.erase("grove")
	record.garden.version=1
	legacy.set_value("life","days",record)
	check(legacy.save(SAVE)==OK and sim.read_at(SAVE) and sim.days.garden.beds==four and sim.days.garden.grove==[{},{}],"读回已有作物和浇水进度的四箱旧档")
	open()
	check(click("苹果树") and click("请 Bibi 浇水"),"请 Bibi 照料苹果树")
	step(18)
	check(art.props["水滴"].visible and art.lids.all(func(lid):return lid.rotation.z==0.),"浇树时四箱不揭盖")
	check(click("茶花圃") and click("自己浇水"),"照料茶花圃")
	ui.show_page("")
	roundtrip()
	var sapling:Mesh=art.perennials[0].mesh
	var m:Mesh=art.plants[0].mesh
	sim.minutes=1439.97
	step(4)
	check(sim.date==26 and art.plants[0].mesh!=m and sim.days.garden.stage(sim,0)==Garden.SPROUT,"跨日换芽")
	check(art.perennials[0].mesh!=sapling and sim.days.garden.stage(sim,4)==Garden.SPROUT,"果树跨日抽芽")
	open()
	check(click("1 号") and click("自己浇水") and click("2 号") and click("自己浇水"),"第二天两箱照料")
	check(click("苹果树") and click("自己浇水") and click("茶花圃") and click("请 Yesbi 浇水"),"树与花第二次照料")
	step(4)
	var flowers:Mesh=art.perennials[1].mesh
	check(sim.days.garden.stage(sim,5)==Garden.FLOWER and flowers==art.parts.perennial(5,Garden.FLOWER,true),"茶花绽放")
	check(sim.days.garden.caption(sim,1)=="开花了","草莓花")
	sim.minutes=1439.97
	step(5)
	await process_frame
	await process_frame
	check(click("1 号") and sim.days.garden.stage(sim,0)==Garden.READY,"面板打开时跨日成熟")
	check(art.perennials[1].mesh!=flowers and art.perennials[0].mesh==art.parts.perennial(4,Garden.READY,false),"茶树长嫩叶、苹果挂果")
	var before:int=sim.bag.quantity(6,"胡萝卜")
	check(click("一起拔萝卜") and ui.page=="","大家一起拔，退回院子")
	await process_frame
	await process_frame
	check(ui.current.visible,"收获提示在场")
	unblocked("拔萝卜提示")
	step(22)
	check(art.props.has("萝卜") and art.props["萝卜"].visible and app.art.models[0].rotation.x>.01,"拔萝卜发力动作")
	step(50)
	check(art.props.has("尺子") and art.props["尺子"].visible and app.art.models[4].parts.left_foot.rotation.x>.4,"Yesbi 比身高时踮脚")
	check(not art.props.has("书"),"第一趟不垫书")
	grounded(art.props["尺子"],"第一趟尺子")
	check(art.posing(sim),"比身高快门窗口")
	aim_title("哪根更高？","拔萝卜镜头标题")
	aim_away()
	if ui.phone:
		ui.render()
		await menu_photo("首次比身高")
	check(sim.bag.quantity(6,"胡萝卜")==before+2 and sim.days.garden.beds[0].is_empty(),"冷藏两份、菜箱清空")
	var diary:Dictionary=sim.days.diary.pages.get(20261227,{})
	check(not diary.is_empty() and diary.lines.any(func(entry):return entry.kind=="菜园" and entry.who.size()==5 and "胡萝卜" in entry.detail),"日记记下五个实际参与者")
	var original:Dictionary=sim.days.garden.save()
	open()
	await hint_layout()
	check(click("垫本书重赛"),"再量一次")
	await process_frame
	await process_frame
	unblocked("垫书提示")
	step(8)
	check(art.props.has("书") and art.props["书"].visible and absf(app.art.models[4].parts.left_foot.rotation.x)<.05,"给大萝卜垫书")
	grounded(art.props["书"],"垫书")
	var book_top:float=art.props["书"].to_global(art.props["书"].get_aabb().end).y
	var carrot_bottom:float=art.props["萝卜"].to_global(art.props["萝卜"].get_aabb().position).y
	check(absf(carrot_bottom-book_top)<.01,"书顶 %.3f 接触萝卜尖 %.3f"%[book_top,carrot_bottom])
	grounded(art.props["尺子"],"垫书尺子")
	check(art.posing(sim),"垫书快门窗口")
	aim_title("给大萝卜垫本书","垫书镜头标题")
	check(sim.days.garden.save()==original and sim.bag.quantity(6,"胡萝卜")==before+2,"重拍不加库存")
	roundtrip()
	check(not art.props.has("书") or not art.props["书"].visible,"读档撤场")
	if ui.phone:
		ui.render()
		check(not art.posing(sim),"读档不重播比身高")
		await menu_photo("读档日常拍照")
	open()
	check(click("2 号") and click("自己摘草莓") and sim.bag.quantity(6,"草莓")==3,"独自摘草莓")
	step(20)
	check(not art.posing(sim),"普通采收无快门窗口")
	if ui.phone:
		ui.render()
		check(art.portrait_title(sim,app.photo_subjects(),app.camera)=="","普通采收不误记为比身高")
		await menu_photo("普通采收")
	for i in [Garden.TREE,Garden.TEA]:
		var crop:String=Garden.PERENNIALS[i-Garden.BOXES]
		var previous:int=sim.bag.quantity(6,crop)
		open()
		check(click(Garden.site(i)) and click("一起摘苹果" if i==Garden.TREE else "自己采茶叶") and ui.page=="","实收 "+crop)
		step(19)
		check(art.props["采摘"].visible and art.props["采摘"].get_meta("kind")==crop,"采摘道具 "+crop)
		check(sim.bag.quantity(6,crop)==previous+2 and sim.days.garden.stage(sim,i)==Garden.SEED,"采后树留在原处 "+crop)
		var lines:Array=sim.days.diary.pages[20261227].lines
		check(lines.any(func(item):return item.kind=="菜园" and item.who.size()==(5 if i==Garden.TREE else 1) and crop in item.detail and "收了" in item.detail),"记录真实参与者 "+crop)
		ui.show_page("")
		roundtrip()
		check(not sim.days.garden.harvest(sim,i),"读档不可重复采摘 "+crop)
	check(art.root.find_children("*","GeometryInstance3D",true,false).size()<=24,"菜园几何节点不超过 24")
	print("nodes=",art.root.find_children("*","GeometryInstance3D",true,false).size())
	sim.order(3,Vector2(8.2,-6.42),"长椅旁")
	check(walk() and sim.actor().p.distance_to(Vector2(8.2,-6.42))<.2,"五只走到长椅旁")
	if ui.phone:
		ui.render()
		check(not art.posing(sim),"离开田埂没有比身高演出")
		await menu_photo("离开田埂")
	check(art.props.values().all(func(p):return not p.visible),"收工回位撤道具")
	sim.visit("温泉")
	check(walk() and sim.actor().p.distance_to(Vector2(13.75,-4.9))<.2,"五只走到温泉")
	sim.visit(Garden.PLACE)
	check(walk() and Garden.near(sim.actor()),"五只从温泉返回田埂")
	open()
	check(click("去厨房看看食谱") and walk() and sim.people.all(func(a):return a.zone==1),"过后门回到厨房")
	var stock:int=sim.bag.quantity(6,"胡萝卜")
	var plan:=Garden.Food.recipe("胡萝卜浓汤")
	check(sim.days.kitchen.cook(sim,plan)>=0 and sim.bag.quantity(6,"胡萝卜")==stock-2,"真实家庭厨房调用菜谱消耗冰箱两份胡萝卜")
	check(sim.days.kitchen.cook(sim,Garden.Food.recipe("苹果汁"))>=0 and sim.bag.quantity(6,"苹果")==1,"自产苹果打汁")
	check(sim.days.kitchen.cook(sim,Garden.Food.plan("热饮",{"茶叶":1}))>=0 and sim.bag.quantity(6,"茶叶")==1,"自产茶叶泡茶")
	check(sim.teams==teams and sim.selected==0,"队伍与领队保持原样")
	print("snow_patch_garden_scene checks=",checks," failures=",failed)
	app.queue_free()
	await process_frame
	# 给生活场景的 Dummy 混音和退场回调留出释放时间。
	await create_timer(.23).timeout
	quit(1 if failed else 0)
