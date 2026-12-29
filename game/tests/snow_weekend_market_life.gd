extends SceneTree
## 走生活场景的真实路线、按钮、摊车叠加层和整档。禁止使用真实存档。
const Market=preload("res://snow_street/weekend_market.gd")
var checks:=0
var failed:=0
var game

func _initialize()->void:
	var dir:=ProjectSettings.globalize_path("res://builds/verify/agent-weekend-market/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in args or "--free-life" not in args or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(dir):
		quit(2)
		return
	_run.call_deferred()

func _check(ok:bool,words:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",words)

func _click(prefix:String)->void:
	for b in game.ui.content.find_children("*","Button",true,false):
		if b.text.begins_with(prefix) and not b.disabled:
			_check(true,prefix)
			b.pressed.emit()
			return
	_check(false,"没有按钮 "+prefix)

func _layout()->void:
	if game.ui.page_motion and game.ui.page_motion.is_running():await game.ui.page_motion.finished
	for i in 4:await process_frame
	var ui=game.ui
	_check(ui.phone==("--touch-preview" in OS.get_cmdline_user_args()) and absf(ui.panel.size.x-(728 if ui.phone else 517))<.001,"面板宽度 "+str(ui.panel.size))
	_check(ui.content.get_combined_minimum_size().x<=ui.content.size.x,"内容不横溢")

func _counter(sim,art)->void:
	# 复现 daily-view 的二号车、五人队形和 counter 镜头，只做投影和深度检查。
	var m:Market=sim.days.market
	sim.minutes=780.
	var front:=Market.landing(1)
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=0
		sim.people[i].p=sim.position_for(0,front,i)
	_check(m.open_stall(sim,1,1,0,1,0) and m.list_good(sim,"g:0:0",3) and m.greet(sim),"二号车五人接待")
	art.update(game)
	game.camera.position=Vector3(-14.,3.32,-40.2)
	game.camera.look_at(Vector3(-16.7,1.,-45.7))
	game.camera.fov=45.
	game.camera.h_offset=0.
	await process_frame
	await process_frame
	var labels:Array=art.display.find_children("*","Label3D",true,false)
	_check(labels.size()==3,"招牌、摊主和价签三处文字")
	for tag:Label3D in labels:
		_check(tag.alpha_cut==Label3D.ALPHA_CUT_DISCARD and not tag.no_depth_test and game.camera.is_position_in_frustum(tag.global_position),"文字参与深度裁剪 "+tag.text)
		var supported:=true
		for c in tag.text:
			if c!=" " and not tag.font.has_char(c.unicode_at(0)):supported=false
		_check(supported and tag.generate_triangle_mesh()!=null,"字库和字面几何 "+tag.text)
		var width:float=tag.font.get_string_size(tag.text,HORIZONTAL_ALIGNMENT_LEFT,-1,tag.font_size).x*tag.pixel_size
		var local:Vector3=art.display.to_local(tag.global_position)
		var limit:=1.36 if local.y>2. else (.39 if tag.text.ends_with("枚") else 1.1)
		_check(tag.get_parent().name in ["SignText","OwnerText","PriceText"],"文字跟随母版挂点 "+tag.text)
		_check(width>0. and width<=limit,"文字贴合牌面 "+tag.text+" "+str(width))
	var at:Vector3=art.customer.global_position
	var point:=Vector2(at.x,at.z)
	var head:Vector2=game.camera.unproject_position(at+Vector3.UP*.8)
	var frame:Vector2=game.camera.get_viewport().get_visible_rect().size
	_check(art.customer.is_visible_in_tree() and sim.nav.allows(0,point) and game.camera.is_position_in_frustum(at),"顾客可见并落地")
	for a in sim.people:
		var screen:Vector2=game.camera.unproject_position(Vector3(a.p.x,.8,a.p.y))
		_check(point.distance_to(a.p)>1. and screen.distance_to(head)>frame.x*.088,"队友与顾客投影错开 "+str([a.p,point,screen,head]))
	_check(head.x<frame.x*.51,"顾客在手帐左侧")
	print("counter customer ",point," -> ",head," / ",frame)
	m.close(sim)

func _run()->void:
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	await process_frame
	await process_frame
	var sim=game.sim
	var ui=game.ui
	var art=game.market_art
	sim.year=2026
	sim.month=12
	sim.date=26
	sim.minutes=600.
	sim.select(0)
	sim.detach(0)
	sim.clear(0)
	sim.actor().zone=0
	sim.actor().p=Vector2(-18.,-42.)
	_check(sim.bag.store_harvest("胡萝卜",2),"收成入库")
	ui.show_page("周末集市")
	await _layout()
	_check(ui.content.find_children("*","Button",true,false).size()<=3,"先推荐一辆车")
	if Market.suggested(sim)!=0:_click("选其他摊位")
	_click("去 1 号摊")
	for i in 4:
		if i>0:sim.order(0,Market.landing(i),"走到摊前")
		for tick in 1200:
			sim.update(.05,Vector2.ZERO,true)
			if sim.actor().tasks.is_empty():break
		# 最后一步已经到达，下一帧才会清掉移动标志，近景要求角色站稳。
		sim.update(.05,Vector2.ZERO,true)
		game._update_view()
		_check(sim.nav.allows(0,Market.landing(i)) and sim.actor().tasks.is_empty() and Market.spot(sim)==i,"到摊 "+str(i)+str(sim.actor().p))
		_check(Market.shortcut(sim)==(i==0),"主动前往才显示摆摊快捷键")
		game.shop_door()
		_check(ui.page=="采买" and ui.shop==Market.Catalog.CART_NAMES[i],"Enter 保留原摊车 "+str(i))
		ui.show_page("")
		if i!=0:
			game.interact()
			_check(game.north.active==game.north.STALLS[i],"普通路过保留 F 近景 "+str(i))
			game.interact()
			continue
		game.interact()
		_check(ui.page=="周末集市","到摊接驳")
		await _layout()
		_check(ui.content.find_children("*","Button",true,false).size()<=5,"开摊默认折叠招牌和搭档")
		_click("更换摊布")
		_click("松叶绿")
		_click("手心礼物")
		_click("选好了")
		_click("选择搭档")
		_click("自己来")
		_click("分工好了")
		_click("开摊")
		_check(sim.days.market.cloth==1 and sim.days.market.sign_id==2 and sim.days.market.helper==-1,"布置与分工保留")
		_click("胡萝卜")
		await _layout()
		_click("-1")
		_click("-1")
		_click("挂价签")
		_click("挑货与改价")
		_click("撤下")
		_check(sim.days.market.shelf.is_empty() and sim.bag.kitchen_stock(0,"胡萝卜")==4,"撤货不扣库存")
		_click("胡萝卜")
		_click("-1")
		_click("-1")
		_click("挂价签")
		_click("招呼 ")
		await _layout()
		_check(ui.content.find_children("*","Button",true,false).size()<=5 and ui.content.size.y<=ui.content.get_parent().size.y+1.,"接客聚焦在一个订单")
		_check(not ui.content.find_children("*","Button",true,false).any(func(b):return b.text.begins_with("撤下") or b.text.begins_with("收摊")),"收摊与撤货不挤占接客页")
		game._update_view()
		_check(art.root.visible and art.display.get_child_count()>0 and is_instance_valid(art.customer),"开张、货品和顾客")
		_check(art.display.find_children("*","CollisionObject3D",true,false).is_empty(),"不加通行碰撞")
		_click("打包一份")
		await _layout()
		var path:="user://market-%d.cfg"%Time.get_ticks_usec()
		var money:int=sim.bag.money
		var n:int=sim.bag.kitchen_stock(0,"胡萝卜")
		var before:Dictionary=sim.days.market.save()
		_check(sim.save_at(path),"打包未找零时存整档")
		_click("找 9 枚")
		_check(sim.bag.money==money+1 and sim.bag.kitchen_stock(0,"胡萝卜")==n-1,"交货一次")
		_check(sim.read_at(path) and sim.days.market.save()==before and sim.bag.money==money and sim.bag.kitchen_stock(0,"胡萝卜")==n,"还原打包前库存和在途订单")
		ui.rebuild()
		_click("找 9 枚")
		_check(sim.bag.money==money+1 and sim.bag.kitchen_stock(0,"胡萝卜")==n-1 and not sim.days.market.checkout(sim,9),"读档继续交货一次")
		_click("账本与收摊")
		_click("收摊")
		game._update_view()
		_check(not art.root.visible and not Market.shortcut(sim),"提前收摊隐藏挂件")
		_click("看原摊车近景")
		_check(game.north.active==game.north.STALLS[0],"白天也能看原摊车 "+str([game.north.active,game.near_name,sim.actor().p,sim.actor().tasks,ui.page,Market.spot(sim)]))
		game.interact()
	var k=sim.days.kitchen
	var craft=sim.days.craft
	var old:Vector2=sim.actor().p
	sim.actor().zone=1
	sim.actor().p=Vector2(14.55,2.05)
	_check(k.cook(sim,Market.Recipes.recipe("胡萝卜浓汤"))==0,"准备汤")
	for item in ["面粉","牛奶","鸡蛋","草莓"]:_check(sim.bag.buy(0,item),"备料 "+item)
	_check(sim.bag.kitchen_order(0,"奶油") and k.cook(sim,Market.Recipes.recipe("草莓奶油蛋糕"))==1,"准备蛋糕")
	_check(craft.stamp(0,Vector2i(120,100),1) and craft.finish(sim)==0 and craft.consign(sim,0),"手作寄售")
	sim.actor().zone=0
	sim.actor().p=old
	_check(sim.days.market.open_stall(sim,3),"换车开摊")
	var m:Market=sim.days.market
	for key in ["k:0:0","c:0:0","k:1:1"]:_check(m.list_good(sim,key,10),"摆出 "+key)
	game._update_view()
	_check(art.root.visible and is_equal_approx(art.root.position.x,Market.X[3]),"第四辆车开张")
	_check(art.display.find_children("*","Label3D",true,false).size()==5,"三张价签与招牌、摊主")
	_check(k.cut(1) and m.unlist(sim,"k:1:1") and m.list_good(sim,"k:1:0",3),"切片另定价")
	game._update_view()
	_check(art.display.find_children("*","Label3D",true,false).any(func(l):return l.text=="3枚"),"切片改价同步实景")
	ui.show_page("周末集市")
	await _layout()
	_click("招呼 ")
	_click("打包一份")
	_check(m.ticket!="","闭市前在途订单")
	sim.minutes=1019.99
	sim.update(.05,Vector2.ZERO,true)
	game._update_view()
	_check(sim.days.market.cart==-1 and not art.root.visible and not Market.shortcut(sim),"傍晚撤摊")
	await create_timer(.55).timeout
	_check(not ui.content.find_children("*","Button",true,false).any(func(b):return b.text.begins_with("找 ") and b.text.ends_with(" 枚")) and k.left(0)==1 and k.left(1)==5,"营业结束自动刷新手帐并留存余货")
	ui.show_page("")
	game.interact()
	_check(game.north.active==game.north.STALLS[3],"夜间恢复近景")
	game.interact()
	game.shop_door()
	_check(ui.page=="采买" and ui.shop==Market.Catalog.CART_NAMES[3],"夜间恢复原店")
	ui.show_page("")
	await _counter(sim,art)
	game.queue_free()
	await process_frame
	await process_frame
	print("snow_weekend_market_life ",checks," checks, ",failed," failures")
	quit(int(failed>0))
