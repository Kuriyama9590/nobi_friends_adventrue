extends SceneTree
const Life=preload("res://snow_street/life.tscn")
const River=preload("res://snow_street/river_park.gd")
const Daily=preload("res://snow_street/daily_pages.gd")
const Shops=preload("res://snow_street/shop_plan.gd")

var game
var sim
var ui
var checks:=0
var failures:=0
var touch:=false
var mode:="desktop"
const CANVAS:=Vector2(1280,800)

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var app:=OS.get_environment("APPDATA").replace("\\","/").to_lower()
	var local:=OS.get_environment("LOCALAPPDATA").replace("\\","/").to_lower()
	var temp:=OS.get_environment("TEMP").replace("\\","/").to_lower()
	var tmp:=OS.get_environment("TMP").replace("\\","/").to_lower()
	touch="--touch-preview" in flags
	mode="touch-preview" if touch else "desktop"
	var isolated:bool="--isolated" in flags and DisplayServer.get_name()=="headless" and AudioServer.get_driver_name()=="Dummy"
	var own_paths:bool=app.contains("/builds/verify/glm-ui/nav-") and local.contains("/builds/verify/glm-ui/nav-")
	own_paths=own_paths and temp.contains("/builds/verify/glm-ui/nav-") and tmp.contains("/builds/verify/glm-ui/nav-")
	own_paths=own_paths and OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(app)
	if "--free-life" not in flags:
		printerr("NAV_ABORT 需要自由生活入口")
		quit(2)
		return
	if not isolated or not own_paths:
		printerr("NAV_ABORT 需要无头、静音和 glm-ui/nav-* 独立目录")
		quit(2)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	run.call_deferred()

func check(ok:bool,item:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL [",mode,"] ",item)
	return ok

func settle(count:=3)->void:
	for i in count:
		await process_frame

func button(title:String,parent:Node=null,exact:=true)->Button:
	var host:Node=game if parent==null else parent
	for node in host.find_children("*","Button",true,false):
		var b:Button=node
		if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:
			continue
		if (exact and b.text==title) or (not exact and title in b.text):
			return b
	return null

func click_at(host:Control,local:Vector2,item:String)->bool:
	if not check(is_instance_valid(host) and host.is_visible_in_tree(),item+" 目标可见"):
		return false
	var canvas:Vector2=host.get_global_transform_with_canvas()*local
	if not check(Rect2(Vector2.ZERO,CANVAS).has_point(canvas),item+" 屏内点 "+str(canvas)):
		return false
	if not check(is_finite(canvas.x) and is_finite(canvas.y),item+" 坐标有效"):
		return false
	await settle()
	var point:Vector2
	point=canvas
	if not touch:
		var motion:=InputEventMouseMotion.new()
		motion.position=point
		motion.global_position=point
		root.push_input(motion,true)
		await process_frame
	for down in [true,false]:
		if touch:
			var tap:=InputEventScreenTouch.new()
			tap.index=1
			tap.position=point
			tap.pressed=down
			root.push_input(tap,true)
		else:
			var click:=InputEventMouseButton.new()
			click.button_index=MOUSE_BUTTON_LEFT
			click.position=point
			click.global_position=point
			click.pressed=down
			click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
			root.push_input(click,true)
		await settle()
	return true

func click(title:String,parent:Node=null,exact:=true,item:="")->bool:
	var label:String=item if item!="" else title
	if not check(button(title,parent,exact)!=null,label+" 按钮存在"):
		return false
	var target:Button=button(title,parent,exact)
	var scroll:=target.get_parent()
	while scroll!=null and not scroll is ScrollContainer:
		scroll=scroll.get_parent()
	if scroll!=null:
		if not await scroll_to(target,scroll,label+" 滚进视口"):
			return false
		return await click_visible(target,scroll,label+" 真实点击")
	return await click_at(target,target.size*.5,label+" 真实点击")

func scroll_to(target:Control,scroll:ScrollContainer,item:String)->bool:
	var view:=scroll.get_global_rect()
	for i in 4:
		scroll.ensure_control_visible(target)
		await settle(2)
		if view.encloses(target.get_global_rect().grow(-3.)):
			return true
		var bar:=scroll.get_v_scroll_bar()
		var delta:float=target.get_global_rect().position.y-scroll.get_global_rect().position.y
		scroll.scroll_vertical=clampi(scroll.scroll_vertical+roundi(delta)-24,0,roundi(bar.max_value-bar.page))
		await settle(2)
	return check(view.encloses(target.get_global_rect().grow(-3.)),item+" 滚动到位")

func stable_scroll(sc:ScrollContainer)->int:
	for i in 8:
		var value:int=sc.scroll_vertical
		await settle(2)
		if sc.scroll_vertical==value:return sc.scroll_vertical
	return sc.scroll_vertical

func visible_rect(target:Control,sc:ScrollContainer)->Rect2:
	var rect:=target.get_global_rect()
	var node:Node=target
	while node!=null:
		if node is Control:
			var ancestor:Control=node
			if ancestor.clip_contents:
				rect=rect.intersection(ancestor.get_global_rect())
		node=node.get_parent()
	if is_instance_valid(sc):rect=rect.intersection(sc.get_global_rect())
	var row:Control=ui.badge.get_parent()
	if row!=null and row.is_visible_in_tree():
		var top:=row.get_global_rect().end.y+8.
		if rect.position.y<top:
			rect.position.y=top
		if rect.end.y<top:rect.end.y=top
	return rect

func click_visible(target:Control,sc:ScrollContainer,item:String)->bool:
	if not check(is_instance_valid(target) and target.is_visible_in_tree(),item+" 目标可见"):return false
	await stable_scroll(sc)
	var safe:=visible_rect(target,sc).grow(-8.)
	if not check(safe.size.x>8. and safe.size.y>8.,item+" 可点击交集"):
		return false
	var local:Vector2=target.get_global_transform_with_canvas().affine_inverse()*safe.get_center()
	return await click_at(target,local,item)

func touch_drag_scroll(sc:ScrollContainer,pixels:int)->int:
	var top:=maxf(sc.get_global_rect().position.y+48.,ui.badge.get_parent().get_global_rect().end.y+24.)
	var point:=Vector2(sc.get_global_rect().get_center().x,top+72.)
	var down:=InputEventScreenTouch.new()
	down.index=4
	down.position=point
	down.pressed=true
	root.push_input(down,true)
	await settle()
	var direction:=signf(float(pixels))
	var steps:=ceili(absf(float(pixels))/18.)
	for i in steps:
		var drag:=InputEventScreenDrag.new()
		drag.index=4
		drag.position=point+Vector2(0,direction*18.0*(i+1))
		drag.relative=Vector2(0,direction*18.0)
		root.push_input(drag,true)
		await settle()
	var up:=InputEventScreenTouch.new()
	up.index=4
	up.position=point+Vector2(0,direction*18.0*steps)
	up.pressed=false
	root.push_input(up,true)
	await settle(5)
	return await stable_scroll(sc)

func drag_target_visible(target:Control,sc:ScrollContainer,item:String)->bool:
	for i in 6:
		await stable_scroll(sc)
		var safe:=visible_rect(target,sc).grow(-8.)
		if safe.size.x>8. and safe.size.y>8.:return true
		var view:=sc.get_global_rect()
		var rect:=target.get_global_rect()
		var pixels:=0
		if rect.end.y<view.position.y+12.:pixels=roundi(view.position.y+12.-rect.end.y)
		elif rect.position.y>view.end.y-12.:pixels=roundi(view.end.y-12.-rect.position.y)
		else:pixels=roundi(maxf(view.position.y+12.,ui.badge.get_parent().get_global_rect().end.y+8.)-rect.position.y)
		if pixels==0:break
		if not check(touch,"拖回目标需要触控模式"):return false
		await touch_drag_scroll(sc,pixels)
	await stable_scroll(sc)
	return check(visible_rect(target,sc).grow(-8.).size.x>8. and visible_rect(target,sc).grow(-8.).size.y>8.,item+" 真实拖回可见")

func scroll_by(sc:ScrollContainer,pixels:int,item:String)->int:
	var bar:=sc.get_v_scroll_bar()
	if not check(bar.max_value>bar.page,item+" 页面可滚动"):
		return sc.scroll_vertical
	var before:=sc.scroll_vertical
	if touch:
		var point:=sc.get_global_rect().get_center()
		var down:=InputEventScreenTouch.new()
		down.index=3
		down.position=point
		down.pressed=true
		root.push_input(down,true)
		await settle()
		for i in ceili(pixels/18.):
			var drag:=InputEventScreenDrag.new()
			drag.index=3
			drag.position=point+Vector2(0,-18.0*(i+1))
			drag.relative=Vector2(0,-18.0)
			root.push_input(drag,true)
			await settle()
		var up:=InputEventScreenTouch.new()
		up.index=3
		up.position=point+Vector2(0,-18.0*ceil(pixels/18.))
		up.pressed=false
		root.push_input(up,true)
	else:
		for i in ceili(pixels/38.):
			var wheel:=InputEventMouseButton.new()
			wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
			wheel.position=sc.get_global_rect().get_center()
			wheel.global_position=wheel.position
			wheel.pressed=true
			root.push_input(wheel,true)
			await settle()
			wheel=InputEventMouseButton.new()
			wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
			wheel.position=sc.get_global_rect().get_center()
			wheel.global_position=wheel.position
			wheel.pressed=false
			root.push_input(wheel,true)
			await settle()
	await settle(4)
	await stable_scroll(sc)
	check(sc.scroll_vertical>before,item+" 滚动生效")
	return sc.scroll_vertical

func page_back(tag:String,parent_page:String,tab_item:String,expected_tab:String)->void:
	var back:Button=ui.daily.back
	if not check(is_instance_valid(back) and back.is_visible_in_tree(),tag+" 圆形返回钮可见"):
		return
	await click_at(back,back.size*.5,tag+" 圆形返回点击")
	await settle(5)
	check(ui.page==parent_page,tag+" 返回上级")
	check(tab_item=="生活" and ui.daily.life_tab==expected_tab or tab_item=="小家的日常" and ui.daily.home_tab==expected_tab or tab_item=="出发" and ui.daily.area==expected_tab,tag+" 恢复页签")

func close_page()->void:
	if ui.page=="":return
	var close:Button=ui.book.title_row.get_node("Close")
	if check(is_instance_valid(close) and close.is_visible_in_tree(),ui.page+" 收起按钮"):
		await click_at(close,Vector2(minf(12.0,close.size.x*.25),close.size.y*.5),ui.page+" 收起")
		check(ui.page=="",ui.page+" 能收起")

func close_drawer()->void:
	if not ui.expanded:return
	var close:=button("收起",ui.drawer.drawer)
	if check(close!=null,"抽屉收起按钮"):
		await click_at(close,close.size*.5,"抽屉收起")
	check(not ui.expanded,"抽屉能收起")

func close_all()->void:
	await close_page()
	await close_drawer()
	await settle()

func open_menu()->bool:
	await close_all()
	if not check(ui.compact.is_visible_in_tree(),"菜单入口可见"):return false
	await click_at(ui.compact,ui.compact.size*.5,"菜单入口点击")
	return check(ui.expanded and ui.drawer.drawer.visible,"菜单抽屉打开")

func menu_tool(page_name:String)->Button:
	var index:int=ui.PAGES.find(page_name)
	return null if index<0 or index>=ui.tools.size() else ui.tools[index]

func open_menu_tool(page_name:String,expected:=true)->bool:
	if not await open_menu():return false
	var target:=menu_tool(page_name)
	if not check(target!=null and target.is_visible_in_tree(),page_name+" 抽屉入口"):
		await close_drawer()
		return false
	await click_at(target,target.size*.5,page_name+" 抽屉点击")
	var actual:String=ui.page
	if page_name=="采买":actual=ui.page
	check(actual==page_name or (page_name=="采买" and ui.page=="出发"),page_name+" 打开对应页")
	await close_drawer()
	if expected:await layout("菜单/"+page_name)
	return true

func audit_text(node:Control,tag:String)->void:
	var text:=""
	if node is Label:text=node.text
	elif node is Button:text=node.text
	elif node is LineEdit:text=node.text
	if text=="":return
	if not check(node.get_combined_minimum_size().x<=node.size.x+2.0,tag+" 横向不截断 "+text.left(24)+" "+str(node.get_combined_minimum_size().x)+">"+str(node.size.x)):
		return
	if node is Label and node.autowrap_mode!=TextServer.AUTOWRAP_OFF:
		var font:Font=node.get_theme_font("font")
		var size:int=node.get_theme_font_size("font_size")
		var needed:Vector2=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,node.size.x,size)
		check(needed.y<=node.size.y+2.0,tag+" 换行完整 "+text.left(24)+" "+str(needed.y)+">"+str(node.size.y))

func layout(tag:String)->void:
	await settle(4)
	var sc:=ui.content.get_parent() as ScrollContainer
	if not check(sc!=null and sc.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,tag+" 禁止横向滚动"):
		return
	check(ui.content.get_combined_minimum_size().x<=sc.size.x+2.0,tag+" 版心无横向溢出")
	check(ui.badge.get_combined_minimum_size().x<=ui.badge.size.x+2.0,tag+" 页签标题完整")
	var row:HBoxContainer=ui.badge.get_parent()
	var marks:Array=[]
	if check(row!=null,tag+" 标题行存在"):
		if is_instance_valid(ui.daily.back) and ui.daily.back.is_visible_in_tree():marks.append(ui.daily.back)
		if ui.badge.is_visible_in_tree():marks.append(ui.badge)
		for child in row.get_children():
			var control:Control=child
			if is_instance_valid(control) and control.is_visible_in_tree() and control.name in ["Close","Remind"]:
				marks.append(control)
		for i in marks.size():
			for j in range(i+1,marks.size()):
				var overlap:Rect2=marks[i].get_global_rect().intersection(marks[j].get_global_rect())
				check(overlap.size.x<=2.0 or overlap.size.y<=2.0,tag+" 标题控件不重叠 "+marks[i].name+"/"+marks[j].name)
	var view:Rect2=sc.get_global_rect()
	for node in ui.content.find_children("*","Control",true,false):
		var control:Control=node
		if not is_instance_valid(control) or not control.is_visible_in_tree():continue
		var rect:=control.get_global_rect()
		if rect.size.x<=1.0 or rect.size.y<=1.0:continue
		check(rect.position.x>=view.position.x-2.0 and rect.end.x<=view.end.x+2.0,tag+" 控件不出横向视口 "+control.name)
		audit_text(control,tag)
		if view.encloses(rect):
			for title_control:Control in marks:
				var overlap:Rect2=rect.intersection(title_control.get_global_rect())
				check(overlap.size.x<=2.0 or overlap.size.y<=2.0,tag+" 内容不盖标题控件 "+control.name+"/"+title_control.name+" "+str(overlap))

func reset_home()->void:
	if ui.page!="":ui.show_page("")
	ui.expanded=false
	ui.drawer.drawer.visible=false
	ui.tray.visible=false
	ui.compact.visible=true
	sim.select(0)
	sim.cancel(true)
	sim.days.market.cart=-1
	for i in 5:
		var actor:Dictionary=sim.people[i]
		actor.zone=1
		actor.stair=-1.
		actor.p=sim.PARTY[i]
		actor.face=0.
		actor.moving=false
		actor.auto=false
		actor.next_idle=sim.time+1000.
	sim.time=12.5*60.
	game.last_zone=-1
	game.tracked=Vector3.INF
	game._update_view()
	ui.render()
	await settle()

func travel_tabs()->void:
	await reset_home()
	if not await open_menu_tool("出发",false):return
	var groups:Array=Daily.GROUPS
	for area:String in groups:
		check(await click(area,ui.content),"出发页签 "+area)
		check(ui.daily.area==area,"出发页签状态 "+area)
		await layout("出发/"+area)
		var expected:Array=[]
		if area=="常去":expected=Daily.FAMILIAR.duplicate()
		elif area=="河滨":expected=River.PLACES.keys()
		elif area=="店铺":
			expected=ui.game.fitting.PLACE.duplicate()
			expected.resize(2)
			for room in range(Shops.FIRST,sim.AREAS.size()):expected.append(sim.AREAS[room])
		else:
			var zones:Array=[1] if area=="家里" else ([0] if area=="街坊" else [4,5])
			for title:String in sim.Plan.PLACES:
				if title in River.PLACES:continue
				if sim.Plan.PLACES[title][0] in zones:expected.append(title)
		for title:String in expected:
			var exact:bool=area!="店铺"
			check(button(title,ui.content,exact)!=null,"目的地可找到 "+area+"/"+title)
		var sample:=""
		match area:
			"常去":sample="客厅"
			"家里":sample="厨房"
			"街坊":sample="便利店"
			"河滨":sample="浅水湾"
			"游乐":sample="抓娃娃"
			"店铺":sample="雪灯便利店"
		if sample!="":
			var target:=button(sample,ui.content,area!="店铺")
			if check(target!=null,"出发样本可点 "+area+"/"+sample):
				var sc:=ui.content.get_parent() as ScrollContainer
				if not await scroll_to(target,sc,"出发样本点击 "+area+"/"+sample):
					await close_all()
					return
				await click_at(target,target.size*.5,"出发样本点击 "+area+"/"+sample)
				check(ui.page=="" and not sim.actor().tasks.is_empty(),"点击后出发 "+area+"/"+sample)
				await reset_home()
				await open_menu_tool("出发",false)
	await close_all()

func menu_pages()->void:
	for page_name:String in ui.PAGES:
		await open_menu_tool(page_name)
		await close_all()
	if not await open_menu():return
	check(await click("冬日手帐",ui.drawer.drawer),"手帐抽屉入口")
	check(ui.page=="手帐","冬日手帐打开手帐")
	await layout("手帐")
	await close_all()

func life_tabs()->void:
	await reset_home()
	if not await open_menu_tool("生活",false):return
	for tab in ["今天","家务","餐桌","身边"]:
		check(await click(tab,ui.content),"生活页签 "+tab)
		check(ui.daily.life_tab==tab,"生活页签状态 "+tab)
		await layout("生活/"+tab)
	await close_all()

func home_tabs()->void:
	await reset_home()
	await open_menu_tool("生活",false)
	check(await click("小家的日常",ui.content),"小家入口")
	check(ui.page=="小家的日常","小家入口对应页")
	for tab in ["在家","出游","街坊"]:
		check(await click(tab,ui.content),"小家页签 "+tab)
		check(ui.daily.home_tab==tab,"小家页签状态 "+tab)
		await layout("小家/"+tab)
	await close_all()

func team_todo_paths()->void:
	await reset_home()
	check(sim.actor().auto==false and sim.team(0).size()==5,"编队初始自由活动和同行")
	if not await open_menu_tool("编队"):return
	check(button("自由活动",ui.content)!=null,"编队自由活动入口")
	check(button("各自行动",ui.content)!=null,"编队各自行动入口")
	check(await click("领队",ui.content),"编队领队页签")
	check(button("Bobo",ui.content)!=null and button("单独行动",ui.content)!=null,"编队点名字换队长和单独行动")
	await layout("编队/领队")
	check(await click("队形",ui.content),"编队队形页签")
	check(button("记住编队",ui.content)!=null and button("两双一单",ui.content)!=null,"编队分组操作")
	await layout("编队/队形")
	await close_all()

	await open_menu_tool("编队",false)
	check(await click("各自行动",ui.content),"编队各自行动点击")
	check(sim.teams.size()==5 and sim.team(0).size()==1,"编队分组为五只独行")
	check(await click("Bobo",ui.content),"邀请 Bobo 入队")
	check(sim.team(0)==[0,1],"Bobo 已入队")
	check(await click("Bobo",ui.content),"Bobo 离队")
	check(sim.team(0)==[0],"Bobo 已离队")
	await close_all()

	await open_menu_tool("编队",false)
	check(await click("Bobo",ui.content),"换队长前 Bobo 入队")
	check(sim.team(0)==[0,1],"Bobo 再次同行")
	check(await click("领队",ui.content),"进入领队页")
	check(await click("Bobo",ui.content),"Bobo 换队长")
	check(sim.selected==1 and sim.team(1)[0]==1,"Bobo 成为领队")
	check(await click("队形",ui.content),"进入队形页")
	check(await click("两双一单",ui.content),"保存测试用分组")
	check(sim.team(0)==[0,1] and sim.team(2)==[2,3] and sim.team(4)==[4],"两双一单分组生效")
	check(await click("各自行动",ui.content),"队形恢复各自行动")
	check(sim.teams.size()==5,"队形恢复完成")
	await close_all()

	await reset_home()
	var table:Array=sim.Plan.PLACES["客厅"]
	sim.queue(0,table[0],Vector2(table[1],table[2]),"测试甲")
	sim.queue(0,table[0],Vector2(table[1],table[2]),"测试乙")
	if not await open_menu_tool("待办",false):return
	check(button("上移",ui.content)==null and button("下移",ui.content)==null and button("删除",ui.content)==null,"待办未选中无操作")
	await layout("待办/未选中")
	check(await click("测试乙",ui.content),"待办选中第二行")
	check(button("上移",ui.content)!=null and button("下移",ui.content)==null and button("删除",ui.content)!=null,"待办末行显示上移和删除")
	await layout("待办/已选中")
	check(await click("上移",ui.content),"待办上移")
	check(sim.actor().tasks[0].label=="测试乙" and sim.actor().tasks[1].label=="测试甲","待办顺序已上移")
	check(button("上移",ui.content)==null,"待办操作后回到未选中")
	check(await click("测试乙",ui.content),"待办选中第一行")
	check(button("上移",ui.content)==null and button("下移",ui.content)!=null and button("删除",ui.content)!=null,"待办首行只显示下移和删除")
	check(await click("下移",ui.content),"待办下移")
	check(sim.actor().tasks[0].label=="测试甲" and sim.actor().tasks[1].label=="测试乙","待办顺序已下移")
	check(await click("测试乙",ui.content),"待办再次选中目标行")
	check(await click("删除",ui.content),"待办删除")
	check(sim.actor().tasks.size()==1 and sim.actor().tasks[0].label=="测试甲","待办目标删除")
	await close_all()

func page_back_paths()->void:
	await reset_home()
	await open_menu_tool("生活",false)
	check(await click("餐桌",ui.content),"餐桌页签")
	var sc:=ui.content.get_parent() as ScrollContainer
	await stable_scroll(sc)
	var saved:int=sc.scroll_vertical
	if not check(button("家庭厨房",ui.content)!=null,"餐桌厨房入口"):
		await close_all()
		return
	check(await click("家庭厨房",ui.content),"餐桌进入厨房")
	check(ui.page=="家庭厨房","厨房对应页")
	await layout("厨房/餐桌来源")
	await page_back("厨房回餐桌","生活","生活","餐桌")
	check(await stable_scroll(sc)==saved,"餐桌滚动位置恢复")
	await layout("餐桌返回后")
	await close_all()

	await reset_home()
	await open_menu_tool("生活",false)
	check(await click("小家的日常",ui.content),"小家入口")
	check(ui.page=="小家的日常","小家入口对应页")
	check(await click("街坊",ui.content),"街坊页签")
	saved=sc.scroll_vertical
	if not check(button("周末集市",ui.content)!=null,"街坊集市入口"):
		await close_all()
		return
	var old_min:Vector2=ui.content.custom_minimum_size
	ui.content.custom_minimum_size.y=900
	await settle(4)
	saved=await scroll_by(sc,18,"街坊/集市前真实滚动")
	var market:=button("周末集市",ui.content)
	if market!=null:
		await drag_target_visible(market,sc,"街坊集市真实拖回")
		saved=await stable_scroll(sc)
	if not check(market!=null and visible_rect(market,sc).grow(-8.).size.x>8. and visible_rect(market,sc).grow(-8.).size.y>8.,"街坊集市滚动后可见"):
		await close_all()
		ui.content.custom_minimum_size=old_min
		return
	if market!=null:await click_visible(market,sc,"街坊进入集市")
	check(ui.page=="周末集市","集市对应页")
	await layout("集市/街坊来源")
	await page_back("集市回街坊","小家的日常","小家的日常","街坊")
	check(await stable_scroll(sc)==saved,"街坊滚动位置恢复")
	await layout("街坊返回后")
	ui.content.custom_minimum_size=old_min
	await close_all()

	await open_menu_tool("生活",false)
	check(await click("小家的日常",ui.content),"收起后小家再进")
	check(ui.daily.back.is_visible_in_tree() and ui.daily.trail.size()==1 and ui.daily.trail[0].page=="生活","收起后只保留生活父层")
	await page_back("收起再进回生活","生活","生活","今天")
	await close_all()

	await reset_home()
	await open_menu_tool("生活",false)
	check(await click("小家的日常",ui.content),"出游路径小家入口")
	check(await click("出游",ui.content),"出游页签")
	await layout("小家/出游")
	if button("去岸边钓鱼",ui.content)!=null:
		check(await click("去岸边钓鱼",ui.content),"出游进入河畔时光")
		check(ui.page=="河畔时光","河畔时光对应页")
		await layout("河畔时光/出游来源")
		await page_back("河畔回出游","小家的日常","小家的日常","出游")
		await layout("出游返回后")
	else:
		check(false,"出游可进入河畔时光")
	await close_all()

func page_back_scroll()->void:
	await reset_home()
	await open_menu_tool("出发",false)
	check(await click("店铺",ui.content),"出发滚动页签")
	var sc:=ui.content.get_parent() as ScrollContainer
	var old_min:Vector2=ui.content.custom_minimum_size
	ui.content.custom_minimum_size.y=1600
	await settle(4)
	var scrolled:int=await scroll_by(sc,72,"出发子页前真实滚动")
	if not check(scrolled>0,"出发父页已滚动"):
		await close_all()
		ui.content.custom_minimum_size=old_min
		return
	var saved:int=sc.scroll_vertical
	var area:String=ui.daily.area
	ui.show_page("家庭日记")
	await settle(4)
	check(ui.page=="家庭日记" and ui.daily.back.is_visible_in_tree(),"出发进入子页")
	await layout("家庭日记/出发来源")
	await page_back("子页回出发","出发","出发",area)
	check(await stable_scroll(sc)==saved,"出发滚动位置恢复")
	await layout("出发滚动恢复后")
	await close_all()
	ui.content.custom_minimum_size=old_min

func calendar_return()->void:
	await reset_home()
	sim.date=26
	sim.days.diary.record(sim,"厨房",[0,1],"测试今天一起做了一碗胡萝卜浓汤。")
	await open_menu_tool("生活",false)
	if not check(await click("冬日日历",ui.content),"日历入口"):return
	check(ui.page=="冬日日历","日历对应页")
	await layout("日历/月历")
	var grid:Control=null
	for node in ui.content.find_children("*","Control",true,false):
		if node.name=="Month":grid=node
	if not check(grid!=null and grid.get("days").size()>=31,"月历网格"):return
	var start:int=grid.get("start")
	var cell_height:float=grid.get("cell_height")
	var local:=Vector2((float((start+14)%7)+.5)*grid.size.x/7.0,float(grid.get("header")+float((start+14)/7)*cell_height+cell_height*.5))
	await click_at(grid,local,"日历 15 日")
	check(button("‹ 返回月历",ui.content)!=null,"日历日期详情")
	await layout("日历/详情")
	check(await click("‹ 返回月历",ui.content),"日历返回")
	check(ui.content.find_child("Month",true,false)!=null,"日历返回月历")
	await close_all()

func diary_history()->void:
	await reset_home()
	sim.date=25
	sim.days.diary.record(sim,"厨房",[1,2],"测试前一天烤好了草莓蛋糕。")
	sim.date=26
	sim.days.diary.record(sim,"厨房",[0,1],"测试今天一起做了一碗胡萝卜浓汤。")
	await open_menu_tool("生活",false)
	if not check(await click("家庭日记",ui.content),"历史入口"):return
	check(ui.family_pages.key==20261226,"历史从今天打开")
	await layout("历史/今天")
	check(await click("‹ 前一页",ui.content),"历史翻上一页")
	check(ui.family_pages.key==20261225,"历史前一页")
	await layout("历史/上一页")
	check(await click("今天",ui.content),"历史回到今天")
	check(ui.family_pages.key==20261226,"历史返回今天")
	await close_all()

func tea_return()->void:
	await reset_home()
	sim.select(0)
	sim.clear(0)
	var actor:Dictionary=sim.people[0]
	actor.zone=Shops.FIRST+1
	actor.stair=-1.
	actor.p=Shops.landing(Shops.FIRST+1)
	game.last_zone=-1
	game._update_view()
	await settle()
	await open_menu_tool("生活",false)
	check(await click("小家的日常",ui.content),"茶行经小家入口")
	check(await click("街坊",ui.content),"茶行经街坊页签")
	if not check(await click("青岚常客",ui.content),"茶行入口"):return
	check(ui.page=="青岚常客","茶行对应页")
	await layout("茶行/茶笺")
	check(await click("告诉店员口味",ui.content),"茶行口味入口")
	await layout("茶行/口味")
	check(await click("回到茶笺",ui.content),"茶行返回")
	check(button("告诉店员口味",ui.content)!=null,"茶行回到茶笺")
	await close_all()

func market_return()->void:
	await reset_home()
	await open_menu_tool("生活",false)
	check(await click("小家的日常",ui.content),"集市经小家入口")
	check(await click("街坊",ui.content),"集市经街坊页签")
	check(await click("周末集市",ui.content),"集市入口")
	check(ui.page=="周末集市","集市对应页")
	await layout("集市")
	check(await click("回到生活",ui.content),"集市返回")
	check(ui.page=="生活","集市回到生活")
	await close_all()

func scroll_safety()->void:
	await reset_home()
	await open_menu_tool("出发",false)
	check(await click("店铺",ui.content),"滚动用店铺页签")
	var sc:=ui.content.get_parent() as ScrollContainer
	if not check(sc!=null and sc.get_v_scroll_bar().max_value>sc.get_v_scroll_bar().page,"页面可滚动"):return
	var point:=sc.get_global_rect().get_center()
	var before_tasks:int=sim.actor().tasks.size()
	if touch:
		var down:=InputEventScreenTouch.new()
		down.index=2
		down.position=point
		down.pressed=true
		root.push_input(down,true)
		await settle()
		for i in 8:
			var drag:=InputEventScreenDrag.new()
			drag.index=2
			drag.position=point+Vector2(0,-18.0*(i+1))
			drag.relative=Vector2(0,-18.0)
			root.push_input(drag,true)
			await settle()
		var up:=InputEventScreenTouch.new()
		up.index=2
		up.position=point+Vector2(0,-18.0*9)
		up.pressed=false
		root.push_input(up,true)
	else:
		for i in 8:
			var wheel:=InputEventMouseButton.new()
			wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
			wheel.position=point
			wheel.global_position=point
			wheel.pressed=true
			root.push_input(wheel,true)
			await settle()
			wheel=InputEventMouseButton.new()
			wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
			wheel.position=point
			wheel.global_position=point
			wheel.pressed=false
			root.push_input(wheel,true)
			await settle()
	await settle(5)
	check(ui.page=="出发","滚动不改页")
	check(ui.daily.area=="店铺","滚动不改页签")
	check(sim.actor().tasks.size()==before_tasks,"滚动不误触出发")
	check(sc.scroll_vertical>0,"滚动移动内容")
	await layout("滚动后/店铺")
	await close_all()

func run()->void:
	game=Life.instantiate()
	if not check(change_scene_to_node(game)==OK,"进入生活场景"):
		quit(3)
		return
	await settle(3)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	game.set_process(false)
	game.tick(0.)
	sim=game.sim
	ui=game.ui
	sim.days.tale.key="end"
	sim.date=26
	sim.time=12.5*60.
	sim.tree_on=true
	game.tale.complete()
	sim.days.purse.unlock()
	ui.motion_off=true
	await reset_home()
	await menu_pages()
	await life_tabs()
	await home_tabs()
	await page_back_paths()
	await page_back_scroll()
	await travel_tabs()
	await calendar_return()
	await diary_history()
	await tea_return()
	await market_return()
	await team_todo_paths()
	await scroll_safety()
	game.music.finish()
	game.chatter.silence()
	game.eve.sound.stop_all()
	game.free()
	await process_frame
	print("DAILY_NAV ",mode," ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
