extends SceneTree
## 家常菜灵感独立无头回归。数据层验证 38 条家常提示的解析、互斥与发现，
## UI 段走真实厨房页：三页签、翻页、详情、下厨扣料、黑暗建议与触屏模拟。
const Sim = preload("res://snow_street/life_state.gd")
const Book = preload("res://snow_street/kitchen_book.gd")
const Menu = preload("res://snow_street/kitchen_menu.gd")
const Finds = preload("res://snow_street/kitchen_finds.gd")
const Daily = preload("res://snow_street/daily_pages.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const Picture = preload("res://snow_street/kitchen_print.gd")
const Cake = preload("res://snow_street/kitchen_cake.gd")
const Icon = preload("res://snow_street/daily_icons.gd")
const R = Book.Recipes
const Soup := "胡萝卜浓汤"

var checks := 0
var failed := 0

func check(ok:bool, title:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",title)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_data()
	_discoveries()
	_suggest()
	_harvest_bag()
	_legacy()
	await _ui_flow()
	await _draw_probe()
	print("snow_kitchen_finds ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _home() -> Sim:
	var sim := Sim.new([])
	for i in 5:
		sim.people[i].zone=1
		sim.people[i].p=Vector2(14.55,2.05)+Vector2(i*.31,0)
		sim.people[i].stair=-1.
		sim.people[i].busy=""
	return sim

func _stock(sim:Sim,needs:Dictionary) -> void:
	for item in needs:
		for n in needs[item]:
			var done := false
			if Sim.Pantry.Catalog.KITCHEN_ORDER.has(item):
				done=sim.days.kitchen.order(sim,item)
			else:
				for shop in Sim.Pantry.Catalog.SHOPS:
					if Sim.Pantry.Catalog.sells(shop,item):
						done=sim.bag.buy(sim.selected,item,shop)
						if done:break
			check(done,"购买 "+item)

func _cook_plan(sim:Sim,plan:Dictionary) -> int:
	_stock(sim,R.needs(plan))
	var id:int = sim.days.kitchen.cook(sim,plan)
	check(id>=0,"下厨 "+R.resolve(plan).get("dish","?"))
	return id

func _data() -> void:
	check(Finds.CLUES.size()==38,"家常提示共38道")
	var overlap:Array=Finds.CLUES.keys().filter(func(n):return R.MENU.has(n))
	check(overlap.is_empty(),"家常与书内菜互斥 "+str(overlap))
	check(not Finds.CLUES.has(R.DARK) and not R.MENU.has(R.DARK),"黑暗料理不在家常与书内")
	check(not Finds.CLUES.has(R.SUNKEN),"烤塌不在家常提示内")
	var titles:={}
	for name in Finds.CLUES:
		var row:Array=Finds.CLUES[name]
		titles[row[2]]=titles.get(row[2],0)+1
		var plan:Dictionary=Finds.example(name)
		check(not plan.is_empty(),"示例可构造 "+name)
		check(R.valid(plan),"示例合法 "+name)
		var result:Dictionary=R.resolve(plan)
		check(result.get("dish","")==name,"示例解析成同名家常菜 "+name+"→"+str(result.get("dish","")))
		check(result.dish!=R.DARK and result.dish!=R.SUNKEN,"示例不是黑暗或烤塌 "+name)
		var costs:Dictionary=R.needs(plan)
		check(not costs.is_empty(),"用料可算 "+name)
		var cake:bool=R.cake_body(plan)
		check(cake==(name in ["苹果夹心蛋糕","双层奶油蛋糕"]),"蛋糕款互斥 "+name)
		check(plan.method==row[0],"做法一致 "+name)
		if cake:
			check(plan.filling==row[1].keys()[0],"夹心来自提示 "+name)
		else:
			check(plan.items==row[1],"用料一致 "+name)
	for title in titles:
		check(titles[title]==1,"提示标题不重复 "+str(title))

func _discoveries() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	check(Finds.discoveries(k).is_empty(),"空账本无发现")
	var e1:int=_cook_plan(sim,Finds.example("蛋花汤"))
	var e2:int=_cook_plan(sim,Finds.example("清炖鱼汤"))
	_cook_plan(sim,R.recipe(Soup))
	var dark_plan:Dictionary=R.plan("搅打",{"鲜鱼":1,"草莓":1,"浓可可":1})
	_cook_plan(sim,dark_plan)
	var seen:Dictionary=Finds.discoveries(k)
	check(seen.size()==2,"只记家常发现")
	check(seen.get("蛋花汤",-1)==e1 and seen.get("清炖鱼汤",-1)==e2,"记录最近一次制作编号")
	check(not seen.has(Soup) and not seen.has(R.DARK),"书内菜与黑暗料理不算家常发现")
	check(k.rename(e1,"我的午饭"),"题名成功")
	check(Finds.discoveries(k).get("蛋花汤",-1)==e1 and Finds.discoveries(k).size()==2,"改名不重复解锁")
	var e3:int=_cook_plan(sim,Finds.example("蛋花汤"))
	check(Finds.discoveries(k).get("蛋花汤",-1)==e3,"重做更新编号且不翻倍")
	var snap:Dictionary=k.save()
	var k2 := Book.new()
	check(k2.restore(str_to_var(var_to_str(snap))) and Finds.discoveries(k2).size()==2,"厨房档带回家常发现")

func _suggest() -> void:
	var sim := _home()
	var plain:Dictionary=R.plan("煮汤",{"牛奶":1,"胡萝卜":2})
	check(Finds.suggest(sim,plain).is_empty(),"非黑暗不给建议")
	check(Finds.suggest(sim,{}).is_empty(),"无效计划不给建议")
	var odd:Dictionary=R.plan("搅打",{"鲜鱼":1,"草莓":1,"浓可可":1})
	check(R.resolve(odd).dish==R.DARK,"构造失败食材的黑暗料理")
	var ideas:Array=Finds.suggest(sim,odd)
	check(ideas.size()>=1 and ideas.size()<=2,"建议一至两条 "+str(ideas.size()))
	for idea in ideas:
		check(idea.name!=R.DARK and R.resolve(idea.plan).get("dish","")==idea.name,"建议可解析成同名菜 "+idea.name)
		check(R.valid(idea.plan),"建议计划合法 "+idea.name)
		var common:Array=R.needs(idea.plan).keys().filter(func(item):return odd.items.has(item))
		check(not common.is_empty(),"建议共用失败食材 "+idea.name)
	check(ideas.any(func(idea):return idea.plan.items.has("鲜鱼")),"鱼锅优先给鱼菜")
	if ideas.size()==2:
		var first:Array=R.needs(ideas[0].plan).keys().filter(func(item):return odd.items.has(item))
		var second:Array=R.needs(ideas[1].plan).keys().filter(func(item):return odd.items.has(item))
		check(second.any(func(item):return item not in first),"第二条给出不同思路")

func _harvest_bag() -> void:
	var sim := _home()
	check(sim.bag.store_harvest("鲜鱼",1),"自收鲜鱼记入冰箱")
	sim.select(0)
	_stock(sim,{"鸡蛋":2,"面粉":1})
	check(not sim.bag.preview_harvest(0,R.needs(Finds.example("清炖鱼汤"))).is_empty(),"鲜鱼提示走收成优先")
	check(sim.bag.preview_harvest(0,R.needs(Finds.example("蛋花汤"))).is_empty(),"鸡蛋提示记为备齐")
	var missing:Dictionary={}
	for item in R.needs(Finds.example("烤松糕")):
		var left:int=R.needs(Finds.example("烤松糕"))[item]-sim.bag.kitchen_stock(0,item)
		if left>0:missing[item]=left
	check(missing.has("核桃仁"),"烤松糕缺核桃仁记为缺料")

func _legacy() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	_cook_plan(sim,Finds.example("豆腐汤"))
	var family:Dictionary=sim.days.save()
	check(sim.days.restore(str_to_var(var_to_str(family))),"家庭档往返")
	var k2 := sim.days.kitchen
	check(Finds.discoveries(k2).size()==1,"家庭档保留家常发现")
	var no_kitchen:Dictionary=str_to_var(var_to_str(sim.days.save()))
	no_kitchen.erase("kitchen")
	check(sim.days.restore(no_kitchen) and Finds.discoveries(sim.days.kitchen).is_empty(),"缺厨房档从零发现")

class Host extends ScrollContainer:
	var phone := false
	var content := VBoxContainer.new()
	var menu
	var daily
	var game := {}
	var page := ""
	var destination := ""
	var portable := false
	var bold:Font = Folio.RoundFace
	var regular:Font = Folio.RoundFace
	func build(sim,touch:bool) -> void:
		phone=touch
		menu=Menu.new()
		daily=Daily.new()
		daily.ui=self
		daily.sim=sim
		game={"sim":sim,"near_name":"客厅","celebrate":Callable(self,"_noop"),
			"after":{"go":Callable(self,"_noop")}}
		size=Vector2(420,540)
		horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		add_child(content)
	func _noop(_x=0) -> void: pass
	func button(parent:Node,words:String,action:Callable,_active:bool,pt:int=0) -> Button:
		var b := Button.new()
		b.text=words
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		parent.add_child(b)
		b.pressed.connect(action)
		return b
	func label(parent:Node,words:String,pt:int,color:String) -> Label:
		var l := Label.new()
		l.text=words
		l.add_theme_font_size_override("font_size",pt)
		l.add_theme_color_override("font_color",Color(color))
		parent.add_child(l)
		return l
	func style(color:String,radius:int) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color=Color(color)
		s.set_corner_radius_all(radius)
		s.set_border_width_all(0)
		return s
	func bar(parent:Node) -> HBoxContainer:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",4)
		parent.add_child(row)
		return row
	func show_page(where:String) -> void:
		page=where
		destination=where
		rebuild()
	func travel(place:String) -> void:
		destination=place
	func rebuild() -> void:
		for c in content.get_children():
			content.remove_child(c)
			c.queue_free()
		if portable:menu.packed_page(self)
		else:menu.page(self)
	func find_button(prefix:String) -> Button:
		for b in content.find_children("*","Button",true,false):
			if is_instance_valid(b) and b.text.begins_with(prefix):return b
		return null
	func find_link(words:String) -> Button:
		for b in content.find_children("*","Button",true,false):
			if is_instance_valid(b) and words in b.text:return b
		return null
	func clue_rows() -> Array:
		var rows:Array=[]
		for b in content.find_children("*","Button",true,false):
			if not is_instance_valid(b):continue
			for name in Finds.CLUES:
				if b.text==Finds.CLUES[name][2] or b.text==name:
					rows.append(b)
					break
		return rows
	func clue_texts() -> Array:
		var texts:Array=[]
		for b in clue_rows():texts.append(b.text)
		return texts

func _click_at(b:Button,item:String) -> void:
	var center:Vector2=b.get_global_rect().get_center()
	check(Rect2(Vector2.ZERO,Vector2(root.size)).has_point(center),item+" 屏内位置")
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=center
		click.global_position=center
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click,true)
		await process_frame
	await process_frame

func _touch_at(b:Button,item:String) -> bool:
	var center:Vector2=b.get_global_rect().get_center()
	var hit:=[false]
	b.pressed.connect(func():hit[0]=true)
	for down in [true,false]:
		var tap:=InputEventScreenTouch.new()
		tap.index=2
		tap.position=center
		tap.pressed=down
		root.push_input(tap,true)
		await process_frame
	await process_frame
	check(hit[0],item+" 触屏可按下并触发")
	return hit[0]

func _collect_rows(ui:Host) -> Array:
	# 翻页会 queue_free 旧按钮，这里只收文案，不保留按钮引用。
	var rows:Array=[]
	for page in 12:
		rows.append_array(ui.clue_texts())
		var next:Button=ui.find_button("下一页")
		if next==null:break
		next.pressed.emit()
		await process_frame
	return rows

func _art_cake(filling:String,mold:String,marks:Array) -> Dictionary:
	var plan:Dictionary=R.recipe(R.BASE_NAME)
	plan.filling=filling
	plan.mold=mold
	plan.art={"turn":3,"marks":marks}
	return plan

func _stage(host:Control,ctrl:Control,draw_size:Vector2,key:String,tally:Dictionary,expected:Array) -> void:
	ctrl.size=draw_size
	host.add_child(ctrl)
	expected.append(key)
	ctrl.draw.connect(func():tally[key]=tally.get(key,0)+1)

func _cake_of(plan:Dictionary,cut:bool) -> Control:
	var cake:=Cake.new()
	cake.setup(plan,cut,false,false)
	return cake

func _dump_state(ui:Host,where:String) -> void:
	var words:PackedStringArray=[]
	for b in ui.content.find_children("*","Button",true,false):
		if is_instance_valid(b):words.append(b.text)
	print("DUMP ",where," screen=",ui.menu.screen," finds_page=",ui.menu.finds_page,
		" finds_mode=",ui.menu.finds_mode," clue=",ui.menu.clue," buttons=",words)

func _draw_probe() -> void:
	check(R.MENU.size()==48,"书内菜单共48道")
	var host:=Control.new()
	host.size=Vector2(480,800)
	root.add_child(host)
	await process_frame
	var tally := {}
	var expected:Array=[]
	# 金丝雀先行：确认 headless 帧驱动绘制确实派发，再铺开全量样本。
	var holder:=Button.new()
	holder.size=Vector2(280,140)
	host.add_child(holder)
	var canary:=Picture.new()
	canary.setup(R.recipe("煎蛋"),false,false,true)
	canary.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(canary)
	canary.draw.connect(func():tally["金丝雀"]=tally.get("金丝雀",0)+1)
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	await process_frame
	check(int(tally.get("金丝雀",0))>=1,"headless 帧驱动绘制派发可用")
	if int(tally.get("金丝雀",0))==0:
		printerr("BLOCKER headless 未派发 canvas 绘制，缩略/摆盘/图标段未测")
		host.queue_free()
		return
	var plans:Array=[]
	for dish in R.MENU:plans.append({"tag":"菜单/"+dish,"plan":R.recipe(dish)})
	for name in Finds.CLUES:plans.append({"tag":"家常/"+name,"plan":Finds.example(name)})
	var dark:Dictionary=R.plan("搅打",{"鲜鱼":1,"草莓":1,"浓可可":1})
	var base:Dictionary=R.recipe(R.BASE_NAME)
	var sunken:Dictionary=base.duplicate(true)
	sunken.bake={"mix":"快速搅打","heat":"高温快烤","job":"看烤箱","rescued":false}
	var cup:Dictionary=base.duplicate(true)
	cup.bake={"mix":"快速搅打","heat":"高温快烤","job":"看烤箱","rescued":true}
	plans.append({"tag":"黑暗料理","plan":dark})
	plans.append({"tag":"烤塌胚","plan":sunken})
	plans.append({"tag":"蛋糕碎水果杯","plan":cup})
	check(R.resolve(dark).dish==R.DARK and R.resolve(sunken).dish==R.SUNKEN
		and R.resolve(cup).dish==R.CUP,"黑暗、塌胚与水果杯解析正确")
	check(R.valid(dark) and R.valid(sunken) and R.valid(cup),"三种特殊计划合法可绘制")
	for row in plans:
		var plan:Dictionary=row.plan
		check(R.valid(plan),"缩略计划合法 "+row.tag)
		check(R.resolve(plan).get("dish","")!="","缩略计划可解析 "+row.tag)
		var thumb_holder:=Button.new()
		thumb_holder.text="缩略 "+row.tag
		thumb_holder.size=Vector2(280,140)
		host.add_child(thumb_holder)
		var thumb:=Picture.new()
		thumb.setup(plan,false,false,true)
		check(thumb.thumbnail,"缩略模式生效 "+row.tag)
		thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		thumb_holder.add_child(thumb)
		var thumb_key:String="缩略/"+row.tag
		expected.append(thumb_key)
		thumb.draw.connect(func():tally[thumb_key]=tally.get(thumb_key,0)+1)
	for row in plans:
		var plan:Dictionary=row.plan
		if R.cake_body(plan):
			_stage(host,_cake_of(plan,false),Vector2(460,360),"蛋糕摆盘/"+row.tag,tally,expected)
			_stage(host,_cake_of(plan,true),Vector2(460,360),"蛋糕切面/"+row.tag,tally,expected)
		else:
			var plate:=Picture.new()
			plate.setup(plan,false,false,false)
			check(not plate.thumbnail,"摆盘模式生效 "+row.tag)
			_stage(host,plate,Vector2(320,260),"摆盘/"+row.tag,tally,expected)
	var signed:Array=[
		{"tag":"手绘/圆形小牌","plan":_art_cake("奶油","圆形",[
			{"kind":"小牌","x":0,"y":-500,"text":"谢谢你"},
			{"kind":"奶油花","x":400,"y":400,"text":""}])},
		{"tag":"手绘/方形草莓","plan":_art_cake("苹果","方形",[
			{"kind":"草莓","x":-300,"y":-300,"text":""}])},
	]
	for row in signed:
		check(R.valid(row.plan),"手绘蛋糕计划合法 "+row.tag)
		_stage(host,_cake_of(row.plan,false),Vector2(460,360),"蛋糕摆盘/"+row.tag,tally,expected)
	for symbol in ["喝茶","蛋糕","餐点","菜园","钓鱼"]:
		var icon_holder:=Button.new()
		icon_holder.text=symbol
		icon_holder.size=Vector2(140,56)
		host.add_child(icon_holder)
		var icon:=Icon.new()
		icon.attach(icon_holder,symbol,46.,11.)
		check(icon.kind==symbol and icon.size.x>0.,"图标挂载 "+symbol)
		var icon_key:String="图标/"+symbol
		expected.append(icon_key)
		icon.draw.connect(func():tally[icon_key]=tally.get(icon_key,0)+1)
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	await process_frame
	for key in expected:
		check(int(tally.get(key,0))>=1,"帧驱动已绘制 "+key)
	var total:=0
	for key in tally:total+=int(tally[key])
	print("draw-probe signals total=",total," kinds=",tally.size()," expected=",expected.size())
	check(tally.size()==expected.size()+1,"绘制信号覆盖全部样本")
	holder.free()
	host.queue_free()

func _ui_flow() -> void:
	root.size=Vector2i(480,800)
	var sim := _home()
	var k := sim.days.kitchen
	sim.bag.store_harvest("鲜鱼",1)
	_stock(sim,{"鸡蛋":2,"面粉":1})
	var ui:Host=Host.new()
	root.add_child(ui)
	ui.build(sim,false)
	await process_frame
	await process_frame
	# 与生活菜单一致，先进入家庭厨房再建页，确认用料会核对当前页。
	ui.show_page("家庭厨房")
	await process_frame
	var cookbook:Button=ui.find_button("食谱")
	check(cookbook!=null,"首页有食谱入口")
	if cookbook!=null:cookbook.pressed.emit()
	await process_frame
	var inspire:Button=ui.find_button("家常菜灵感")
	var count_note := ""
	if inspire!=null:
		for l in inspire.find_children("*","Label",true,false):
			count_note+=str(l.text)
	check(inspire!=null and count_note.contains("发现 0 / 38"),"食谱页有家常菜灵感入口且计数为0 "+count_note)
	if inspire!=null:await _click_at(inspire,"真实点击家常菜灵感")
	check(ui.menu.screen=="家常菜","进入灵感页")
	check(ui.find_button("灵感")!=null and ui.find_button("能试的")!=null and ui.find_button("做过的")!=null,"三个页签可点")
	# 第 0 页先验收成行：图标用钓鱼，标注写自家收成，再真实鼠标点进详情。
	var fish_row:Button=ui.find_link(Finds.CLUES["清炖鱼汤"][2])
	check(fish_row!=null,"收成行在第0页")
	var fish_icon_ok := false
	var fish_summary := ""
	if fish_row!=null:
		for c in fish_row.find_children("*","",true,false):
			if c is Icon and c.kind=="钓鱼":fish_icon_ok=true
		for l in fish_row.find_children("*","Label",true,false):
			if l.name=="Summary":fish_summary=l.text
		await _click_at(fish_row,"真实点击收成行")
		await process_frame
	check(ui.menu.clue=="清炖鱼汤" and ui.menu.screen=="家常菜","收成行可点进详情")
	check(fish_icon_ok,"收成行用钓鱼图标")
	check(fish_summary=="有自家收成","收成行标注自家收成 "+fish_summary)
	var flip0:Button=ui.find_button("再翻一翻")
	if flip0!=null:flip0.pressed.emit()
	await process_frame
	check(ui.menu.clue=="" and ui.menu.screen=="家常菜","再翻一翻回到灵感列表")
	var rows:Array=await _collect_rows(ui)
	check(rows.size()==38,"灵感页共38条待发现")
	var order:Array=rows.duplicate()
	check(order[0]==Finds.CLUES["清炖鱼汤"][2],"收成提示排最前")
	check(order.find(Finds.CLUES["蛋花汤"][2])<order.find(Finds.CLUES["烤松糕"][2]),"备齐排在缺料之前")
	for t in rows:
		check(not (t in Finds.CLUES.keys()),"未做行不泄露菜名 "+t)
	# 收集停在末页，顺手验证末行真实可点、可进详情、可翻回列表。
	var tail:Array=ui.clue_rows()
	var tail_row:Button=tail[tail.size()-1] if tail.size()>0 else null
	check(tail_row!=null,"末页仍有可点提示")
	if tail_row!=null:await _click_at(tail_row,"真实点击末页末行提示")
	check(ui.menu.clue!="" and ui.menu.screen=="家常菜","末行可进提示详情")
	var flip_tail:Button=ui.find_button("再翻一翻")
	if flip_tail!=null:flip_tail.pressed.emit()
	await process_frame
	check(ui.menu.clue=="" and ui.menu.screen=="家常菜","末行看完可翻回列表")
	# 收集翻到了最后一页，先退回第 0 页再验翻页按钮。
	_dump_state(ui,"翻页收集后")
	var prev0:Button=ui.find_button("上一页")
	while prev0!=null:
		prev0.pressed.emit()
		await process_frame
		prev0=ui.find_button("上一页")
	check(ui.menu.finds_page==0,"翻页收集后可退回首页")
	var next:Button=ui.find_button("下一页")
	check(next!=null,"可翻下一页")
	if next!=null:next.pressed.emit()
	await process_frame
	check(ui.menu.finds_page==1 and ui.find_button("上一页")!=null,"下一页生效且可返回")
	var prev:Button=ui.find_button("上一页")
	if prev!=null:prev.pressed.emit()
	await process_frame
	check(ui.menu.finds_page==0,"上一页回到首页")
	var try_tab:Button=ui.find_button("能试的")
	if try_tab!=null:try_tab.pressed.emit()
	await process_frame
	check(ui.menu.finds_mode=="能试的" and ui.find_button(Finds.CLUES["烤松糕"][2])==null,"能试的页不含缺料菜")
	var seen_tab:Button=ui.find_button("做过的")
	if seen_tab!=null:seen_tab.pressed.emit()
	await process_frame
	check(ui.menu.finds_mode=="做过的" and ui.clue_rows().is_empty(),"未做过时做过的为空")
	var empty_note := false
	for l in ui.content.find_children("*","Label",true,false):
		if str(l.text).contains("试出一道家常菜"):empty_note=true
	check(empty_note,"空页给出提示文案")
	var idea_tab:Button=ui.find_button("灵感")
	if idea_tab!=null:idea_tab.pressed.emit()
	await process_frame
	var first_page:Button=ui.find_button("上一页")
	while first_page!=null:
		first_page.pressed.emit()
		await process_frame
		first_page=ui.find_button("上一页")
	var egg_row:Button=null
	for b in ui.clue_rows():
		if b.text==Finds.CLUES["蛋花汤"][2]:egg_row=b
	check(egg_row!=null,"灵感页可点蛋花汤提示")
	if egg_row!=null:await _click_at(egg_row,"真实点击蛋花汤提示")
	check(ui.menu.clue=="蛋花汤" and ui.menu.screen=="家常菜","进入提示详情")
	var leak := false
	for l in ui.content.find_children("*","Label",true,false):
		if str(l.text).begins_with("蛋花汤"):leak=true
	check(not leak,"未做详情不泄露菜名")
	check(ui.find_button("我来配")!=null and ui.find_button("想看看一种配法")!=null and ui.find_button("再翻一翻")!=null,"详情可配、可看配法、可返回")
	var see_plan:Button=ui.find_button("想看看一种配法")
	var bag_before:Dictionary=sim.bag.dump()
	if see_plan!=null:see_plan.pressed.emit()
	await process_frame
	check(ui.menu.screen=="料理台" and ui.menu.draft.method=="煮汤","配法页给出真实计划")
	check(k.entries.is_empty() and sim.bag.dump()==bag_before,"看配法不免费复制")
	var back:Button=ui.find_button("回到灵感")
	check(back!=null,"料理台可返回灵感")
	if back!=null:back.pressed.emit()
	await process_frame
	check(ui.menu.clue=="蛋花汤","返回后仍在同一提示")
	var go_make:Button=ui.find_button("我来配")
	if go_make!=null:go_make.pressed.emit()
	await process_frame
	check(ui.menu.screen=="料理台" and ui.menu.draft.items.is_empty(),"我来配从空白自选")
	var back2:Button=ui.find_button("回到灵感")
	if back2!=null:back2.pressed.emit()
	await process_frame
	var see2:Button=ui.find_button("想看看一种配法")
	if see2!=null:see2.pressed.emit()
	await process_frame
	var make:Button=ui.find_button("直接做好")
	check(make!=null and not make.disabled,"备齐后可直接下厨")
	check(k.entries.is_empty() and sim.bag.dump()==bag_before and Finds.discoveries(k).is_empty(),"确认用料前不扣料、不出锅、不发现")
	if make!=null and not make.disabled:
		ui.ensure_control_visible(make)
		await process_frame
		await _click_at(make,"真实点击直接做好")
	check(ui.menu.screen=="出锅" and ui.menu.selected==0,"快捷确认后进入第一锅成品页")
	check(k.entries.size()==1 and R.resolve(k.entries[0].plan).dish=="蛋花汤","真实下厨产出家常菜")
	check(sim.bag.kitchen_stock(0,"鸡蛋")==1,"下厨扣掉一份鸡蛋")
	check(Finds.discoveries(k).get("蛋花汤",-1)==0,"下厨即发现")
	var home_btn:Button=ui.find_button("返回厨房首页")
	check(home_btn!=null,"出锅可返回厨房首页")
	if home_btn!=null:home_btn.pressed.emit()
	await process_frame
	check(ui.menu.screen=="首页","回到首页")
	var cookbook2:Button=ui.find_button("食谱")
	if cookbook2!=null:cookbook2.pressed.emit()
	await process_frame
	var inspire2:Button=ui.find_button("家常菜灵感")
	if inspire2!=null:await _click_at(inspire2,"再进灵感页")
	await process_frame
	# 出锅后提示仍停留在蛋花汤，先翻回列表再切做过的。
	if ui.menu.clue!="":
		var flip_list:Button=ui.find_button("再翻一翻")
		if flip_list!=null:flip_list.pressed.emit()
		await process_frame
	check(ui.menu.clue=="" and ui.menu.screen=="家常菜","再进灵感可翻回列表")
	var made_tab:Button=ui.find_button("做过的")
	if made_tab!=null:made_tab.pressed.emit()
	await process_frame
	var made_rows:Array=ui.clue_rows()
	check(made_rows.size()==1 and made_rows[0].text=="蛋花汤","做过的页直接亮菜名")
	_dump_state(ui,"做过的页")
	var made_row:Button=made_rows[0] if made_rows.size()==1 else null
	if made_row!=null:await _click_at(made_row,"点击做过的蛋花汤")
	await process_frame
	check(ui.menu.clue=="蛋花汤" and ui.find_button("照我的配比改良")!=null and ui.find_button("看看上次的成品")!=null,"已做详情给改良与回看")
	var bag_after:Dictionary=sim.bag.dump()
	var improve:Button=ui.find_button("照我的配比改良")
	if improve!=null:improve.pressed.emit()
	await process_frame
	check(ui.menu.screen=="料理台" and k.entries.size()==1 and ui.menu.draft==k.entries[0].plan,"改良带回上次的真实配比")
	var return_clue:Button=ui.find_button("回到灵感")
	if return_clue!=null:return_clue.pressed.emit()
	await process_frame
	check(ui.menu.screen=="家常菜" and ui.menu.clue=="蛋花汤","改良返回同一道家常菜")
	var see_dish:Button=ui.find_button("看看上次的成品")
	if see_dish!=null:see_dish.pressed.emit()
	await process_frame
	check(ui.menu.screen=="出锅" and ui.menu.selected==0,"回看上次成品")
	check(k.entries.size()==1 and sim.bag.dump()==bag_after,"改良预览与回看不重复出锅或扣料")
	var home2:Button=ui.find_button("返回厨房首页")
	if home2!=null:home2.pressed.emit()
	await process_frame
	var cookbook3:Button=ui.find_button("食谱")
	if cookbook3!=null:cookbook3.pressed.emit()
	await process_frame
	var inspire3:Button=ui.find_button("家常菜灵感")
	if inspire3!=null:await _click_at(inspire3,"三进灵感页")
	await process_frame
	var flip:Button=ui.find_button("再翻一翻")
	check(flip!=null,"列表可再翻一翻复位提示")
	if flip!=null:flip.pressed.emit()
	await process_frame
	check(ui.menu.clue=="","再翻一翻回到列表")
	var dark_plan:Dictionary=R.plan("搅打",{"鲜鱼":1,"草莓":1,"浓可可":1})
	_stock(sim,R.needs(dark_plan))
	var dark_id:int=k.cook(sim,dark_plan)
	check(dark_id>=0,"黑暗料理入账")
	ui.menu._open_entry(dark_id)
	await process_frame
	var more:Button=ui.find_link("下一锅试什么")
	check(more!=null,"黑暗出锅有下一锅入口")
	if more!=null:more.pressed.emit()
	await process_frame
	var ideas:Array=Finds.suggest(sim,dark_plan)
	check(ideas.size()>=1,"展开后给出建议")
	var idea_row:Button=null
	for b in ui.content.find_children("*","Button",true,false):
		if not ideas.is_empty() and b.text==ideas[0].name:idea_row=b
	check(idea_row!=null,"建议行可点且不显示黑暗料理名")
	if idea_row!=null:await _click_at(idea_row,"真实点击下一锅建议")
	check(ui.menu.screen=="料理台" and ui.menu.draft.method==ideas[0].plan.method,"建议直接带入料理台")
	# 手机宽度触屏模拟
	var ui2:Host=Host.new()
	root.add_child(ui2)
	ui2.build(sim,true)
	ui2.size=Vector2(640,550)
	ui2.show_page("家庭厨房")
	await process_frame
	await process_frame
	var book2:Button=ui2.find_button("食谱")
	check(book2!=null,"触屏宿主有食谱入口")
	if book2!=null:await _touch_at(book2,"触屏进入食谱")
	await process_frame
	await process_frame
	var inspire4:Button=ui2.find_button("家常菜灵感")
	check(inspire4!=null,"触屏宿主有家常菜灵感入口")
	if inspire4!=null:await _touch_at(inspire4,"触屏进入家常菜灵感")
	await process_frame
	await process_frame
	var tab2:Button=ui2.find_button("能试的")
	check(tab2!=null,"触屏宿主有页签")
	if tab2!=null:
		var ok:bool=await _touch_at(tab2,"触屏切页签")
		if ok:check(ui2.menu.finds_mode=="能试的","触屏切换页签生效")
	# 旧档与重开状态
	ui.menu._clue("蛋花汤")
	check(ui.menu.clue=="蛋花汤","先停留在一条提示上")
	var family:Dictionary=sim.days.save()
	check(sim.days.restore(str_to_var(var_to_str(family))),"重开读档")
	var k2 := sim.days.kitchen
	check(Finds.discoveries(k2).size()==1,"重开后家常发现保留")
	check(Finds.discoveries(k2).get("蛋花汤",-1)==0,"重开后蛋花汤仍指向第一锅")
	ui.rebuild()
	await process_frame
	check(ui.menu.clue=="" and ui.menu.finds_mode=="灵感" and ui.menu.finds_page==0,"换账本后翻页状态复位")
	var no_kitchen:Dictionary=str_to_var(var_to_str(sim.days.save()))
	no_kitchen.erase("kitchen")
	check(sim.days.restore(no_kitchen),"旧家庭档读入")
	check(Finds.discoveries(sim.days.kitchen).is_empty(),"旧档从零发现")
