extends "res://tests/snow_daily_access.gd"
## 从正式生活场景进入厨房。按实机同样的屏幕坐标点、滑、松手，不直接跳滚动位置。
const R=preload("res://snow_street/kitchen_recipes.gd")
const Finds=preload("res://snow_street/kitchen_finds.gd")
var km
var swipes:=0
var taps:=0

func canvas_rect(c:Control)->Rect2:
	return c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)

func buttons()->Array:
	return ui.content.find_children("*","Button",true,false)

func find_exact(words:String)->Button:
	for b:Button in buttons():
		if is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and not b.disabled and b.text==words:
			return b
	return null

func find_prefix(prefix:String)->Button:
	for b:Button in buttons():
		if is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and not b.disabled and b.text.begins_with(prefix):
			return b
	return null


func scroll()->ScrollContainer:
	return ui.content.get_parent() as ScrollContainer

func visible_rect(target:Control)->Rect2:
	return canvas_rect(target).intersection(canvas_rect(scroll())).intersection(root.get_visible_rect())

func swipe(delta_y:float)->void:
	var area:=canvas_rect(scroll()).intersection(root.get_visible_rect())
	var extent:=area.size.y*.51
	var delta:=clampf(delta_y,-extent,extent)
	var local:=Vector2(area.position.x+area.size.x*.52,area.get_center().y-delta*.5)
	send_pointer(local,true,2)
	await settle(2)
	const STEPS:=7
	for i in STEPS:
		var drag:=InputEventScreenDrag.new()
		drag.index=2
		drag.relative=Vector2(0.,delta/STEPS)
		local+=drag.relative
		drag.position=local
		root.push_input(drag,true)
		await settle(1)
	# 停住再松手，避免上一页的惯性滚动改变下一次点击。
	await settle(8)
	send_pointer(local,false,2)
	swipes+=1
	await settle(6)

func scroll_to(target:Control,item:String)->bool:
	for i in 12:
		if not is_instance_valid(target) or not target.is_visible_in_tree():return false
		var screen:=canvas_rect(scroll()).intersection(root.get_visible_rect())
		var bounds:=canvas_rect(target)
		var visible:=visible_rect(target)
		if visible.size.y>=minf(bounds.size.y*.8,screen.size.y*.8) and visible.size.x>8.:return true
		var old:=scroll().scroll_vertical
		await swipe(screen.get_center().y-bounds.get_center().y)
		print("SCROLL ",item," ",old," -> ",scroll().scroll_vertical)
		if old==scroll().scroll_vertical:break
	return false

func press_at(target:Button,point:Vector2,item:String)->bool:
	if not check(root.get_visible_rect().has_point(point) and visible_rect(target).has_point(point),item+" 落在可见区域",point):return false
	var hit:=[false]
	target.pressed.connect(func():hit[0]=true,CONNECT_ONE_SHOT)
	send_pointer(point,true,3)
	await settle(2)
	send_pointer(point,false,3)
	taps+=1
	await settle(6)
	print("TAP ",item," page=",ui.page," kitchen=",km.screen," id=",km.selected)
	return check(hit[0],item+" 收到点按")

func tap(target:Button,item:String)->bool:
	if not check(is_instance_valid(target) and target.is_visible_in_tree() and not target.disabled,"找到按钮 "+item,[ui.page,km.screen]):return false
	if not check(await scroll_to(target,item),"滑到 "+item):return false
	return await press_at(target,visible_rect(target).get_center(),item)

func tap_exact(words:String)->bool:
	return await tap(find_exact(words),words)

func tap_prefix(prefix:String)->bool:
	return await tap(find_prefix(prefix),prefix)

func prepare()->bool:
	game=Life.instantiate()
	if not check(change_scene_to_node(game)==OK,"进入生活场景"):return false
	await settle(4)
	if not rendered:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(1280,800)
	game.set_process(false)
	game.tick(0.)
	game.eve.audio=false
	game.music.enabled=false
	game.chatter.enabled=false
	await settle(4)
	sim=game.sim
	ui=game.ui
	ui.motion_off=true
	km=ui.kitchen_menu
	if not check(ui.phone and touch,"使用触屏布局"):return false
	await reset_state(1,28,10*60.,true,true,true)
	var data:Dictionary=sim.bag.dump()
	data.money=1000
	var boxes:Array=[]
	for i in 8:boxes.append({})
	data.boxes=boxes
	data.erase("harvest")
	data.erase("cooler")
	if not check(sim.bag.restore(data),"清空隔离背包"):
		return false
	check(sim.days.kitchen.restore({}),"清空厨房手帐")
	var want:Dictionary={
		"牛奶":2,"面粉":2,"鸡蛋":2,"奶油":1,"草莓":2,
		"鲜鱼":2,"浓可可":2,"咖喱块":1,"蘑菇":1,"茶叶":1,
	}
	check(sim.bag.receive_parcel(want),"合法隔离包备齐原料",want)
	for item:String in want:
		check(sim.bag.kitchen_stock(0,item)>=want[item],"库存可见 "+item,sim.bag.kitchen_stock(0,item))
	for i in 6:game._process(1./30.)
	game._update_view()
	check(game.near_name=="厨房","角色在厨房",game.near_name)
	ui.render()
	await settle(3)
	if not await click_control(ui.touch.first,"灶台做饭"):return false
	await settle(8)
	check(ui.page=="家庭厨房","进入家庭厨房",ui.page)
	check(is_equal_approx(ui.panel.size.x,728.) and ui.panel.visible,"手机厨房面板展开",ui.panel.size)
	check(km.screen=="首页","厨房从首页开始",km.screen)
	return ui.page=="家庭厨房"

func dark_plans()->Dictionary:
	return {
		"鱼尾泡泡":R.plan("煎炒",{"鲜鱼":1,"草莓":1}),
		"味道拔河":R.plan("煎炒",{"浓可可":1,"咖喱块":1}),
		"粘勺子":R.plan("搅打",{"鸡蛋":1,"牛奶":1}),
		"可可火山":R.plan("煎炒",{"浓可可":1,"蘑菇":1}),
		"碎碎饼":R.plan("压模",{"面粉":1}),
		"冷锅问号":R.plan("拌装",{"鲜鱼":1}),
		"迷路漩涡":R.plan("搅打",{"茶叶":1}),
	}

func prepare_curios()->Dictionary:
	var wanted:=dark_plans()
	check(Finds.RESPONSES.size()==7,"怪味定义共七种",Finds.RESPONSES.keys())
	var ids:={}
	for kind:String in wanted:
		var plan:Dictionary=wanted[kind]
		if not check(R.valid(plan),"怪味配方有效 "+kind,plan):return {}
		check(sim.bag.receive_parcel(R.needs(plan)),"怪味备料 "+kind)
		var id:int=sim.days.kitchen.cook(sim,plan)
		if not check(id>=0,"合法数据真实开锅 "+kind,sim.days.kitchen.error):return {}
		var result:Dictionary=R.resolve(sim.days.kitchen.entries[id].plan)
		check(result.dish==R.DARK and result.mishap==kind,"怪味匹配 "+kind,result)
		ids[kind]=id
	check(ids.size()==7,"七种怪味都有作品",ids)
	return ids

func cake_shape_point(face:Button)->Vector2:
	var points:PackedVector2Array=face.get("shape")
	if points.is_empty():return face.get_global_transform_with_canvas()*(face.size*.5)
	var sum:=Vector2.ZERO
	for p in points:sum+=p
	var local:=sum/float(points.size())
	if not Geometry2D.is_point_in_polygon(local,points):
		local=points[0].lerp(points[points.size()/2],.5)
	return face.get_global_transform_with_canvas()*local

func tap_slice(piece:int)->bool:
	var face:Button=null
	for b:Button in buttons():
		if is_instance_valid(b) and b.name=="CakePiece%d"%piece:
			face=b
			break
	if not check(face!=null,"3 号切面按钮存在"):
		return false
	var cake:=face.get_parent() as Control
	if not await scroll_to(cake,"蛋糕盘"):return false
	await shot("切成五块")
	var point:=cake_shape_point(face)
	if not await press_at(face,point,"第 3 号切片"):return false
	return check(km._chosen_slice==3 and km.drawer=="递蛋糕","选中 3 号片",[km._chosen_slice,km.drawer])

func cake_case()->int:
	var start_id:int=sim.days.kitchen.entries.size()
	if not check(await tap_exact("手作蛋糕"),"打开手作蛋糕"):return 1
	check(km.screen=="料理台","进入蛋糕料理台",km.screen)
	if not check(await tap_prefix("亲手烤胚"),"打开亲手烤胚"):return 1
	check(km.screen=="合做" and km.stage==0,"进入烤胚第一步",km.screen)
	if not check(await tap_prefix("倒入圆形模具"),"倒入圆形模具"):return 1
	check(km.stage==1,"进入烤箱步骤",km.stage)
	if not check(await tap_exact("放进烤箱"),"放进烤箱"):return 1
	check(km.stage==2,"进入出炉步骤",km.stage)
	if not check(await tap_prefix("戴手套出炉"),"戴手套出炉"):return 1
	var id:int=km.selected
	if not check(id==start_id and km.screen=="出锅","蛋糕胚真实入账",id):return 1
	if not check(await tap_prefix("加夹心，摆装饰"),"加夹心"):return 1
	check(km.screen=="装饰" and km.draft.filling=="草莓","装饰页已选草莓",km.draft)
	if not check(await tap_prefix("就这样，回料理台"),"回料理台"):return 1
	check(km.baked==id,"继续装饰已出炉蛋糕",km.baked)
	if not check(await tap_prefix("抹好奶油，完成装饰"),"抹好奶油，完成装饰"):return 1
	check(km.selected==id and km.screen=="出锅","草莓奶油蛋糕真实完成",km.selected)
	var entry:Dictionary=sim.days.kitchen.entries[id]
	check(R.resolve(entry.plan).dish=="草莓奶油蛋糕","成品为草莓奶油蛋糕",R.resolve(entry.plan))
	check(not entry.cut and sim.days.kitchen.left(id)==5,"完整蛋糕五份",entry)
	if not check(await tap_exact("切成五块"),"切成五块"):return 1
	check(entry.cut and sim.days.kitchen.left(id)==5,"切开后仍是五份",entry)
	if not check(await tap_slice(3),"选指定 3 号切片"):return 1
	await shot("选中切片")
	if not check(await tap_exact("把这块装进便当"),"把 3 号片装进便当"):return 1
	check(km.screen=="装盒","进入装盒页",km.screen)
	if not check(await tap_exact("装好这一份"),"确认装盒"):return 1
	check(sim.days.kitchen.packs.size()==1,"饭盒记录一盒",sim.days.kitchen.packs)
	check(sim.days.kitchen.box_pieces(0,"竹编盒")=={0:3},"0 格实际是 3 号片",sim.days.kitchen.box_pieces(0,"竹编盒"))
	check(entry.slice_order==[3,0,1,2,4],"切片序记录 3 号优先",entry.slice_order)
	check(sim.days.kitchen.left(id)==4,"装盒后剩四份",sim.days.kitchen.left(id))
	if not check(await tap_exact("去看饭盒"),"打开饭盒页"):return 1
	check(km.screen=="饭盒","确认饭盒页",km.screen)
	await shot("便当里的一块")
	if not check(await tap_exact("放回料理台"),"放回料理台"):return 1
	check(sim.days.kitchen.packs.is_empty(),"饭盒已取出",sim.days.kitchen.packs)
	check(sim.days.kitchen.left(id)==5,"取回后恢复五份",sim.days.kitchen.left(id))
	check(entry.slice_order==[3,0,1,2,4],"取回后保留切片序",entry.slice_order)
	return 0

func curio_case(ids:Dictionary)->int:
	if ids.is_empty():return 1
	if km.screen!="手记":
		if not check(await tap_exact("手记"),"从饭盒进入家庭手记"):return 1
	check(km.screen=="手记","旧手记入口已打开",km.screen)
	if not check(await tap_prefix("怪味画册"),"从旧手记进入怪味画册"):return 1
	check(km.screen=="怪味画册","怪味画册已打开",km.screen)
	await shot("怪味画册")
	var sc:=scroll()
	check(sc!=null and sc.get_v_scroll_bar().max_value>sc.get_v_scroll_bar().page,"画册页有滚动范围")
	var before:int=sc.scroll_vertical if sc!=null else 0
	await swipe(-98.)
	check(sc!=null and sc.scroll_vertical>before,"画册手机触屏滚动生效",str(before)+" -> "+str(sc.scroll_vertical))
	for kind:String in ids:
		var id:int=ids[kind]
		var row:=find_exact(kind)
		if row==null:
			for b:Button in buttons():
				if is_instance_valid(b) and b.visible and b.text.begins_with(kind):
					row=b
					break
		if not check(await tap(row,"画册行 "+kind),"打开怪味作品 "+kind):return 1
		check(km.screen=="出锅" and km.selected==id,"作品页对应本锅 "+kind,[km.screen,km.selected,id])
		if kind=="迷路漩涡":await shot(kind)
		var result:Dictionary=R.resolve(sim.days.kitchen.entries[km.selected].plan)
		check(result.dish==R.DARK and result.mishap==kind,"旧手记页显示同种怪味 "+kind,result)
		if not check(await tap_exact("怪味画册"),"从作品返回画册 "+kind):return 1
	check(km.screen=="怪味画册","七条作品都返回画册",km.screen)
	if not check(await tap_prefix("回到家庭手记"),"从画册回家庭手记"):return 1
	check(km.screen=="手记","家庭手记可返回",km.screen)
	if not check(await tap_exact("返回厨房首页"),"从手记回厨房首页"):return 1
	check(km.screen=="首页","厨房首页可返回",km.screen)
	if not check(await tap_exact("回到生活"),"从厨房回生活页"):return 1
	check(ui.page=="生活","最终返回生活页",ui.page)
	return 0

# 无头模式能检查食谱，只有实际画到画布上才能发现轮廓自交等渲染错误。
func recipe_sheet()->void:
	const Plate=preload("res://snow_street/kitchen_print.gd")
	var plans:=dark_plans()
	for dish:String in R.MENU:plans[dish]=R.recipe(dish)
	plans[R.BASE_NAME]=R.recipe(R.BASE_NAME)
	var missing:=[]
	var page:=ColorRect.new()
	page.color=Color("fff9ed")
	root.add_child(page)
	var rect:=root.get_visible_rect()
	page.size=rect.size
	var cols:=ceili(sqrt(float(plans.size())*rect.size.aspect()))
	var rows:=ceili(float(plans.size())/cols)
	var cell:=page.size/Vector2(cols,rows)
	var covered:=0
	for title:String in plans:
		var p:Dictionary=plans[title]
		if not R.valid(p):
			missing.append(title)
			continue
		var result:=R.resolve(p)
		if result.is_empty() or (result.mishap if result.dish==R.DARK else result.dish)!=title:
			missing.append(title)
			continue
		var card:=Plate.new()
		page.add_child(card)
		card.setup(p,false,true,true)
		card.position=cell*Vector2(covered%cols,floori(float(covered)/cols))
		card.size=cell
		covered+=1
	check(missing.is_empty() and covered==plans.size(),"每道食谱都能还原成品，再画到同一页",missing)
	await settle(3)
	await shot("厨房全图")
	print("RECIPE_SHEET dishes=",R.MENU.size()," dark=",dark_plans().size()," total=",covered)
	page.free()

func run()->void:
	if await prepare():
		var ids:=prepare_curios()
		if not ids.is_empty() and (await cake_case())==0:
			check((await curio_case(ids))==0,"从怪味画册逐项查看原作再返回")
	check(swipes>0 and taps>20,"实走点按和滑动",[taps,swipes])
	if is_instance_valid(game):game.free()
	await settle(3)
	await recipe_sheet()
	print("KITCHEN_TOUCH ",checks," checks, ",failed," failures, ",taps," taps, ",swipes," swipes")
	quit(int(failed>0))
