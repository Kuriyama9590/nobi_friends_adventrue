extends SceneTree
## 在独立 APPDATA 下走生活场景、主菜单和整档，禁止使用真实存档。
var checks := 0
var failed := 0
var game

func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in args or "--free-life" not in args or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(dir):
		quit(2)
		return
	_run.call_deferred()

func _check(ok:bool,words:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",words)

func _click(prefix:String) -> void:
	for b in game.ui.content.find_children("*","Button",true,false):
		if b.text.begins_with(prefix) and not b.disabled:
			_check(true,prefix)
			b.pressed.emit()
			return
	_check(false,"找不到可点击的 "+prefix)

func _touch(point:Vector2,down:bool) -> void:
	var e:=InputEventScreenTouch.new()
	e.index=0
	e.position=point
	e.pressed=down
	root.push_input(e,true)

func _drag(a:Vector2,b:Vector2) -> void:
	var e:=InputEventScreenDrag.new()
	e.index=0
	e.position=b
	e.relative=b-a
	root.push_input(e,true)

func _pipe() -> void:
	_click("自由裱花")
	for frame in 10:await process_frame
	var ui=game.ui
	var canvas:=ui.content.get_node("CakeStudio") as Control
	var scroll:=ui.content.get_parent() as ScrollContainer
	var before:=scroll.scroll_vertical
	var start:Vector2=canvas.get_global_transform_with_canvas()*(canvas.size*.5)
	var end:=start-Vector2(0,75)
	var pos:Vector2=game.sim.actor().p
	_touch(start,true)
	_drag(start,start-Vector2(0,25))
	_drag(start-Vector2(0,25),end)
	_touch(end,false)
	for frame in 3:await process_frame
	var marks:int=ui.kitchen_menu.draft.get("art",{}).get("marks",[]).size()
	print("pipe at=",start," marks=",marks," scroll=",before," -> ",scroll.scroll_vertical)
	_check(marks>=6 and scroll.scroll_vertical==before,"生活页面触控连挤不滚页")
	_check(game.sim.actor().p==pos and not game.pointing and game.sim.actor().tasks.is_empty(),"触控不触发地图移动")
	_click("完成裱花")

func _mouse(point:Vector2,down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=point
	e.global_position=point
	e.pressed=down
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e,true)

## 装盒回执是新版生产入口。关键路径用根视口真实点按，不再绕过控件。
func _real_click(prefix:String) -> void:
	var target:Button=null
	for b in game.ui.content.find_children("*","Button",true,false):
		if b.text.begins_with(prefix) and not b.disabled and b.is_visible_in_tree():
			target=b
			break
	_check(target!=null,"可以真实点击 "+prefix)
	if target==null:return
	var scroll:=game.ui.content.get_parent() as ScrollContainer
	if scroll!=null:
		scroll.ensure_control_visible(target)
		await process_frame
	var point:Vector2=target.get_global_transform_with_canvas()*(target.size*.5)
	_check(root.get_visible_rect().has_point(point),"回执按钮在屏内 "+prefix)
	if not root.get_visible_rect().has_point(point):return
	for down in [true,false]:
		if game.ui.phone:_touch(point,down)
		else:_mouse(point,down)
		await process_frame

func _run() -> void:
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	# 先结清首次视口与手帐布局事件，再模拟交互。
	await process_frame
	await process_frame
	var sim=game.sim
	var ui=game.ui
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=1
		sim.people[i].p=Vector2(14.55,2.05)+Vector2(i*.35,0)
	sim.select(0)
	game._update_view()
	game.interact()
	_check(ui.page=="家庭厨房","厨房附近互动")
	_check(ui.phone==("--touch-preview" in OS.get_cmdline_user_args()) and ui.panel.size.x==(728 if ui.phone else 517),"家庭厨房面板宽度")
	if ui.page!="家庭厨房":ui.show_page("家庭厨房")
	for frame in 10:await process_frame
	_check(ui.content.get_combined_minimum_size().x<=ui.content.size.x and ui.content.size.y<=ui.content.get_parent().size.y+1.,"厨房主页无需滚动")
	_check(ui.content.find_children("*","Button",true,false).size()<=6,"主页收起分类和次要操作")
	print("home=",ui.content.size," available=",ui.content.get_parent().size)
	_click("看看做法")
	_click("直接做好")
	_click("一起吃")
	_check(sim.dirty_dishes==5 and sim.days.kitchen.left(0)==0,"五人用餐")
	_click("返回厨房首页")
	_click("回到生活")
	_check(ui.page=="生活","返回生活")
	_click("家庭厨房")
	_click("手作蛋糕")
	for item in ["面粉","鸡蛋","牛奶","草莓"]:_check(sim.bag.buy(0,item),"买"+item)
	_check(sim.days.kitchen.order(sim,"奶油"),"订货")
	ui.rebuild()
	_click("直接做好")
	_click("加夹心")
	await _pipe()
	_click("就这样")
	_click("抹好奶油")
	_click("收藏画片")
	_click("切成五块")
	_click("收藏画片")
	_click("便当与留饭")
	await _real_click("装好这一份")
	_check(sim.days.kitchen.left(1)==4 and sim.days.kitchen.packs.size()==1,"装盒立即占菜")
	await _real_click("回到草莓奶油蛋糕")
	await _real_click("展开  上桌")
	await _real_click("上餐桌")
	for frame in 4:await process_frame
	print("panel=",ui.panel.size," content=",ui.content.size," min=",ui.content.get_combined_minimum_size())
	_check(ui.page=="家庭厨房" and ui.content.get_combined_minimum_size().x<=ui.content.size.x and ui.panel.size.x==(728 if ui.phone else 517),"分餐页宽度")
	_check(sim.days.kitchen.left(1)==3 and sim.bag.quantity(7,"草莓奶油蛋糕")==1,"场景中的蛋糕份数")
	var path := "user://kitchen_%d.cfg"%Time.get_ticks_usec()
	var kitchen:Dictionary=sim.days.kitchen.save()
	var pantry:Dictionary=sim.bag.dump()
	_check(sim.save_at(path),"隔离整档写入")
	_check(sim.days.kitchen.eat_pack(sim,0),"带走一块")
	_check(sim.read_at(path) and sim.days.kitchen.save()==kitchen and sim.bag.dump()==pantry,"整档重载、餐桌和便当守恒")
	ui.rebuild()
	_click("手记与饭盒")
	_click("饭盒")
	_click("吃这一份")
	_check(sim.days.kitchen.packs.is_empty() and sim.days.kitchen.left(1)==3,"读档后按新对象操作")
	game.queue_free()
	await process_frame
	print("snow_kitchen_life ",checks," checks, ",failed," failures")
	quit(int(failed>0))
