extends SceneTree
## N01 专属隔离验收：真实生活场景、家庭厨房菜单、背包账本、整档存读与两画幅触屏预览。
## 只在 builds/verify 的独立用户目录运行；渲染批次只交不可见 Windows 桌面启动。
const Life=preload("res://snow_street/life.tscn")
const R=preload("res://snow_street/kitchen_recipes.gd")
const Pantry=preload("res://snow_street/pantry.gd")
const FoodArt=preload("res://snow_street/kitchen_ingredients.gd")
const PaperArt=preload("res://snow_street/kitchen_ui_paper.gd")
const BASE:="user://n01_base.cfg"
const DONE:="user://n01_done.cfg"
const SELECTED:="user://n01_selected.cfg"
const DRAFT:="user://n01_draft.cfg"
var app
var ui
var s
var k
var checks:=0
var failed:=0
var rendered:=false
var touch:=""
var shot_dir:=""
var layout_name:=""
var expected_size:=Vector2i.ZERO
var shots:=0
var taps:=0

func _initialize()->void:
	var dir:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		var env:=OS.get_environment(key).replace("\\","/").to_lower()
		if not env.begins_with(dir):
			quit(2)
			return
	if AudioServer.get_driver_name()!="Dummy" or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(dir):
		quit(2)
		return
	var args:=OS.get_cmdline_user_args()
	rendered=DisplayServer.get_name()!="headless"
	touch="touch-preview" if "--touch-preview" in args else "desktop"
	if rendered:
		if "--isolated" not in args or touch!="touch-preview":
			quit(3)
			return
		for arg in args:
			if str(arg).begins_with("--layout="):
				layout_name=str(arg).trim_prefix("--layout=")
			elif str(arg)=="--shot-dir":
				pass
		var at:=args.find("--shot-dir")
		if at>=0 and at+1<args.size():
			shot_dir=str(args[at+1]).replace("\\","/")
		if layout_name=="" or shot_dir=="" or not shot_dir.is_absolute_path():
			quit(3)
			return
		var parts:=layout_name.split("x")
		if parts.size()!=2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			quit(3)
			return
		expected_size=Vector2i(int(parts[0]),int(parts[1]))
		DirAccess.make_dir_recursive_absolute(shot_dir)
	_run.call_deferred()

func check(ok:bool,words:String)->bool:
	checks+=1
	if not ok:
		failed+=1
	print("PASS " if ok else "FAIL ",words)
	return ok

func frames(count:int=1)->void:
	for i in count:
		await process_frame

func find(prefix:String,exact:=false)->Button:
	for child in ui.content.find_children("*","Button",true,false):
		var b:=child as Button
		if b==null or not b.is_visible_in_tree() or b.is_queued_for_deletion() or b.disabled:
			continue
		var matched:bool=b.text==prefix if exact else b.text.begins_with(prefix)
		if matched:
			return b
	return null

func find_any(prefix:String)->Button:
	for child in ui.content.find_children("*","Button",true,false):
		var b:=child as Button
		if b!=null and b.is_visible_in_tree() and not b.is_queued_for_deletion() and b.text.begins_with(prefix):
			return b
	return null

func has_label(words:String)->bool:
	for child in ui.content.find_children("*","Label",true,false):
		var label:=child as Label
		if label!=null and label.is_visible_in_tree() and words in label.text:
			return true
	return false

func has_ui_text(words:String)->bool:
	if has_label(words):
		return true
	for child in ui.content.find_children("*","Button",true,false):
		var button:=child as Button
		if button!=null and button.is_visible_in_tree() and words in button.text:
			return true
	return false

func kept_title()->String:
	var label:=ui.content.get_node_or_null("LastThreePaperNote/Row/Copy/Title") as Label
	return label.text if label!=null and label.is_visible_in_tree() else ""

func kept_line()->String:
	var label:=ui.content.get_node_or_null("LastThreePaperNote/Row/Copy/Line") as Label
	return label.text if label!=null and label.is_visible_in_tree() else ""

func kept_icon_item()->String:
	var icon:=ui.content.get_node_or_null("LastThreePaperNote/Row/LastThreeIngredient") as Control
	return str(icon.get("icon_item")) if icon!=null else ""

func control_center(b:Control)->Vector2:
	return b.get_global_transform_with_canvas()*(b.size*.5)

func press(prefix:String,times:=1,exact:=false)->bool:
	var b:=find(prefix,exact)
	if not check(b!=null,"可点按钮 "+prefix):
		var texts:=PackedStringArray()
		for child in ui.content.find_children("*","Button",true,false):
			var item:=child as Button
			if item!=null and item.is_visible_in_tree() and not item.is_queued_for_deletion():
				texts.append(("[停]" if item.disabled else "")+item.text)
		print("BUTTONS screen=",k.screen," drawer=",k.drawer," ",texts)
		return false
	for i in times:
		b.pressed.emit()
	return true

func actual(item:String)->int:
	return s.bag.kitchen_stock(s.selected,item)

func place(place_name:String)->void:
	var target:Array=s.Plan.PLACES[place_name]
	for i in 5:
		s.clear(i)
		s.people[i].zone=target[0]
		s.people[i].p=s.position_for(target[0],Vector2(target[1],target[2]),i)

func close_page()->void:
	if ui.page!="":
		ui.show_page("")

func load_base()->bool:
	close_page()
	if not check(s.read_at(BASE),"读取隔离基线"):
		return false
	s.select(0)
	ui.motion_off=true
	return true

func set_stock(fridge:Dictionary,personal:Dictionary={},public:Dictionary={})->bool:
	var boxes:Array=[]
	for i in 8:
		boxes.append({})
		boxes[i]=Dictionary()
	for item in personal:
		boxes[0][item]=int(personal[item])
	for item in public:
		boxes[Pantry.PUBLIC_BOX][item]=int(public[item])
	for item in fridge:
		boxes[Pantry.FRIDGE_BOX][item]=int(fridge[item])
	var data:Dictionary=s.bag.dump()
	data["boxes"]=boxes
	data.erase("harvest")
	data.erase("cooler")
	var ok:bool=s.bag.restore(data)
	if not ok:
		check(false,"设置隔离库存失败 "+s.bag.error)
	return ok

func packed() -> Dictionary:
	return s.bag.dump()

func invite(name:String)->bool:
	return press("邀 %s 一起挑"%name)

func pair(a:String,b:String)->bool:
	return press(a) and press(b)

func opened_three(partner_name:="Bobo")->bool:
	k.open_fridge(ui)
	return invite(partner_name)

func boot()->bool:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.eve.audio=false
	app.music.enabled=false
	app.chatter.enabled=false
	s=app.sim
	ui=app.ui
	ui.motion_off=true
	k=ui.kitchen_menu
	app.tale.begin_daily()
	app.welcome.setup(app,true)
	app.stats.endpoint=""
	if not app.welcome.active:
		app.welcome.open(true)
	app.welcome.panel.opt.button_pressed=false
	app.welcome.panel.edit.text="冰箱隔离测试"
	app.welcome.panel.enter.pressed.emit()
	if not check(not app.welcome.active and not app.stats.allowed and s.days.tale.key==s.days.tale.DAILY,"独立离线登记进入日常"):
		return false
	place("冰箱")
	if not check(s.save_at(BASE),"保存隔离基线"):
		return false
	return true

func entry_and_idle()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1},{"胡萝卜":2},{"牛奶":1})
	k.open_fridge(ui)
	check(ui.page=="家庭厨房" and k.screen=="冰箱","从真实冰箱页进入")
	check(has_label("最后三样") and has_label("现有可用食材 3 样，邀一位空闲伙伴挑出三样"),"冰箱页主动显示邀约")
	check(find("邀 Nobi 一起挑")==null,"不邀请当前操作的 Nobi")
	for name in ["Bobo","Bibi","Banban","Yesbi"]:
		check(find("邀 %s 一起挑"%name)!=null,"空闲伙伴可邀请 "+name)
	for entry in [[{}, {"胡萝卜":1},"1"], [{"牛奶":1},{"胡萝卜":2},"2"]]:
		set_stock(entry[0],entry[1])
		k.open_fridge(ui)
		check(has_label("只有 %s 样可用食材"%entry[2]) and has_label("凑齐三样"),"少于三种只提示 %s 样"%entry[2])
		check(find("邀 ")==null,"少于三种不出现邀约按钮 %s"%entry[2])
	set_stock({})
	k.open_fridge(ui)
	check(has_label("没有可用食材") and find("邀 ")==null,"零种可用食材不启动")
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1},{"胡萝卜":2},{"牛奶":1})
	check(s.queue(1,1,s.actor().p,"测试忙碌","日常","",5.0),"真实排入忙碌行程")
	s.detach(2)
	s.people[3].p+=Vector2(20,0)
	s.people[4].bath_wait=true
	k.open_fridge(ui)
	check(has_label("身边暂时没有空闲伙伴") and find("邀 ")==null,"忙、离队、走远、等浴都不算空闲")
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1},{"胡萝卜":2},{"牛奶":1})
	check(s.queue(1,1,s.actor().p,"测试忙碌","日常","",5.0),"仅让 Bobo 忙")
	s.detach(2)
	k.open_fridge(ui)
	check(find("邀 Bobo 一起挑")==null and find("邀 Bibi 一起挑")==null,"失效伙伴从邀约名单移除")
	check(find("邀 Banban 一起挑")!=null and find("邀 Yesbi 一起挑")!=null,"其余空闲伙伴仍可选")

func real_stock_three()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1,"草莓":2,"浓可可":1},{"胡萝卜":2,"牛奶":1})
	k.open_fridge(ui)
	if not invite("Yesbi"):return
	var flow=k.stock.last_three
	check(flow.stage=="choose" and flow.partner==4,"邀 Yesbi 进入三选二")
	check(flow.offered.size()==3 and flow.offered.duplicate().size()==3,"共享库存六样只摆出三样")
	var unique:={}
	for item in flow.offered:
		unique[item]=true
		check(actual(str(item))>0 and item in R.MATERIALS,"候选来自真实库存 "+str(item))
		check(find_any(str(item)+"    ×%d"%actual(str(item)))!=null,"候选显示真实数量 "+str(item))
	check(unique.size()==3,"三样候选互不重复")
	var rows:=0
	for child in ui.content.find_children("*","Button",true,false):
		var b:=child as Button
		if b!=null and b.is_visible_in_tree() and not b.is_queued_for_deletion() and "×" in b.text and ("点选" in b.text or "已选" in b.text or "库存用完" in b.text):
			rows+=1
	check(rows==3,"选料区恰好三行")

func choose_note_and_live_stock()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":2},{"胡萝卜":2},{"牛奶":1})
	if not opened_three("Bobo"):return
	check(has_label("「就剩这几位，慢慢挑，我打下手。」") or has_label("就剩这几位，慢慢挑，我打下手。"),"沿用既有获准的开场句")
	var start:=packed()
	press("胡萝卜")
	press("牛奶")
	check(k.stock.last_three.picked==["胡萝卜","牛奶"],"玩家三选二保留选择顺序")
	check(packed()==start,"选两样与预览不扣料")
	var slip:=ui.content.get_node_or_null("LastThreePaperNote") as Control
	check(slip is PanelContainer and slip.is_inside_tree() and slip.is_visible_in_tree() and ui.content.is_ancestor_of(slip),"选满两样出现第三样短便条")
	check(slip!=null and slip.name!="DoorNote" and app.find_child("DoorNote",true,false)==null,"便条独立于 3D DoorNote")
	check(kept_title()=="留到下次 · 鸡蛋 ×2" and kept_line()=="还在冰箱里。读档后便条会收起。","便条短句写明第三样余量、库存位置与读档范围")
	var icon:=ui.content.get_node_or_null("LastThreePaperNote/Row/LastThreeIngredient") as Control
	check(icon!=null and icon.get_script()==FoodArt and str(icon.get("icon_item"))=="鸡蛋","便条复用第三样自身的食材图标")
	var legacy_art:=false
	if slip!=null:
		for child in slip.find_children("*","Control",true,false):
			if child.get_script()==PaperArt:
				legacy_art=true
	check(not legacy_art,"便条不显示礼包纸面插画")
	var words:=kept_title()+"\n"+kept_line()
	check(not "仅本次会话" in words and not "真实库存" in words and not "预扣" in words and not "不写进存档" in words and not "第三样便条" in words and not "胡萝卜 + 牛奶" in words,"便条不含开发措辞和重复已选项")
	check(find_any("胡萝卜    ×2    ·    已选")!=null and find_any("牛奶    ×1    ·    已选")!=null,"两样选择在真实按钮上高亮")
	check(not has_label("已选两样") and not has_ui_text("胡萝卜 + 牛奶"),"已选状态不再另列重复行")
	check(find_any("选这道    ·    胡萝卜浓汤    ·    去备菜")!=null,"两样预览接回现有胡萝卜浓汤")
	s.bag.take_ingredients(s.selected,{"鸡蛋":1},{})
	k._refresh()
	check(kept_title()=="留到下次 · 鸡蛋 ×1" and kept_icon_item()=="鸡蛋" and ui.content.get_node_or_null("LastThreePaperNote")!=null,"库存减一便条同步真实余量")
	s.bag.take_ingredients(s.selected,{"鸡蛋":1},{})
	k._refresh()
	check(ui.content.get_node_or_null("LastThreePaperNote")==null and not has_label("留到下次"),"第三样耗尽不显示旧便条")
	check(actual("胡萝卜")==2 and actual("牛奶")==1 and s.days.kitchen.entries.is_empty(),"便条变化不扣所选材料且不入锅")
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":3},{"胡萝卜":2,"牛奶":1})
	if not opened_three("Bobo"):return
	var offered:Array=k.stock.last_three.offered.duplicate()
	if not check(offered.size()==3,"三样实际库存可核对第三样图标"):return
	var before_swap:=packed()
	pair(str(offered[0]),str(offered[1]))
	var first_third:=str(offered[2])
	check(kept_title()=="留到下次 · %s ×%d"%[first_third,actual(first_third)] and kept_icon_item()==first_third,"任选两样后便条标题和图标跟随真实第三样")
	press(str(offered[0]))
	check(kept_title()=="" and kept_icon_item()=="","改选途中收起旧第三样便条")
	press(str(offered[2]))
	var second_third:=str(offered[0])
	check(second_third!=first_third and kept_title()=="留到下次 · %s ×%d"%[second_third,actual(second_third)] and kept_icon_item()==second_third,"改选搭配后便条改用新的第三样与余量")
	check(packed()==before_swap,"改选第三样前后库存不变")

func cancellation_paths()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":2},{"胡萝卜":2},{"牛奶":1})
	var start:=packed()
	if not opened_three("Bobo"):return
	pair("胡萝卜","牛奶")
	press("重选两样")
	check(k.stock.last_three.picked.is_empty() and ui.content.get_node_or_null("LastThreePaperNote")==null,"重选清空两样与临时便条")
	check(packed()==start,"重选不扣料")
	pair("胡萝卜","牛奶")
	press("换一位伙伴")
	check(k.stock.last_three.stage=="" and k.stock.last_three.partner==-1 and packed()==start,"换伙伴回邀约且不扣料")
	if not invite("Bibi"):return
	pair("胡萝卜","牛奶")
	press("选这道")
	check(k.screen=="料理台" and k.pending and k.draft==R.recipe("胡萝卜浓汤") and k.stock.last_three.note.get("item","")=="鸡蛋","选这道只建备菜草稿并记会话第三样")
	check(packed()==start and s.days.kitchen.entries.is_empty(),"进入备菜仍未扣料")
	press("返回厨房首页")
	check(k.screen=="首页" and packed()==start,"返回首页保留原库存")
	if not opened_three("Bobo"):return
	pair("胡萝卜","牛奶")
	press("先不做")
	check(k.screen=="冰箱" and k.stock.last_three.stage=="" and packed()==start,"直接退出回冰箱且不扣料")
	if not opened_three("Bobo"):return
	press("胡萝卜")
	ui.show_page("")
	check(packed()==start,"中途收起整页不扣料")
	k.open_fridge(ui)
	check(k.stock.last_three.stage=="" and k.stock.last_three.picked.is_empty(),"收起后重开回到邀约入口")

func draft_replace_and_leave()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1},{"胡萝卜":2},{"牛奶":1})
	var old_plan:Dictionary=R.recipe("南瓜汤")
	k.open_fridge(ui)
	k._open_plan(old_plan)
	check(k.pending and k.draft==old_plan,"先备有另一份未完成草稿")
	k.open_fridge(ui)
	var start:=packed()
	if not invite("Bobo"):return
	pair("胡萝卜","牛奶")
	press("选这道")
	check(k.stock.last_three.stage=="replace" and k.draft==old_plan and packed()==start,"已有草稿先确认换菜且不覆盖")
	check(has_label("换成 胡萝卜浓汤 吗") and find("先不换")!=null,"换菜页给出取消入口")
	check(k.stock.last_three.note.is_empty() and ui.content.get_node_or_null("LastThreePaperNote")==null,"未确认换菜不写第三样便条")
	press("先不换")
	check(k.stock.last_three.stage=="choose" and k.draft==old_plan and packed()==start,"先不换回三选二且保留旧草稿")
	press("选这道")
	press("先不做")
	check(k.screen=="冰箱" and k.pending and k.draft==old_plan and packed()==start,"换菜确认前离开保留原草稿与原库存")
	if not invite("Bobo"):return
	pair("胡萝卜","牛奶")
	press("选这道")
	press("换成这份")
	check(k.screen=="料理台" and k.pending and k.draft==R.recipe("胡萝卜浓汤") and packed()==start,"确认换菜只改备菜配方不扣料")
	check(k.stock.last_three.note.get("item","")=="鸡蛋" and s.days.kitchen.entries.is_empty(),"确认换菜后才记会话第三样")
	k.open_fridge(ui)
	check(kept_title()=="留到下次 · 鸡蛋 ×1" and kept_line()=="还在冰箱里。读档后便条会收起。" and kept_icon_item()=="鸡蛋","回冰箱的短便条保留读档范围与实时余量")

func stale_entry()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1},{"胡萝卜":2},{"牛奶":1})
	k.open_fridge(ui)
	var old:=find("邀 Bobo 一起挑")
	if not check(old!=null,"旧邀约按钮已生成"):return
	s.bag.take_ingredients(s.selected,{"鸡蛋":1},{})
	var changed:=packed()
	old.pressed.emit()
	check(k.stock.last_three.stage=="" and k.stock.last_three.partner==-1,"邀请前库存跌破三种使旧邀约失效")
	check(has_label("只有 2 样可用食材") and packed()==changed,"失效邀约只重核不扣料")
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1,"草莓":1,"浓可可":1},{"胡萝卜":2,"牛奶":1})
	k.open_fridge(ui)
	old=find("邀 Bobo 一起挑")
	if not check(old!=null,"库存变动前邀约按钮已生成"):return
	s.bag.take_ingredients(s.selected,{"鸡蛋":1},{})
	check(s.bag.receive_parcel({"苹果":1}),"现实库存换入苹果")
	changed=packed()
	old.pressed.emit()
	check(k.stock.last_three.stage=="" and has_label("伙伴或库存有变化") and packed()==changed,"仍够三种但清单已变也不沿用旧快照")
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1},{"胡萝卜":2},{"牛奶":1})
	k.open_fridge(ui)
	old=find("邀 Bobo 一起挑")
	s.queue(1,1,s.actor().p,"测试忙碌","日常","",5.0)
	changed=packed()
	if check(old!=null,"邀约后 Bobo 才变忙"):
		old.pressed.emit()
	check(k.stock.last_three.stage=="" and has_label("伙伴刚去忙了") and packed()==changed,"伙伴刚忙时邀约失效且不扣料")

func stale_choose()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"胡萝卜":1,"牛奶":1,"鸡蛋":1,"草莓":1,"浓可可":1})
	k.open_fridge(ui)
	if not invite("Bobo"):return
	var offered:Array=k.stock.last_three.offered.duplicate()
	var gone:=str(offered[2])
	var old:=find(gone)
	s.bag.take_ingredients(s.selected,{gone:1},{})
	var changed:=packed()
	if check(old!=null,"候选耗尽前按钮已生成"):
		old.pressed.emit()
	check(k.stock.last_three.stage=="choose" and not k.stock.last_three.offered.has(gone),"候选耗尽立即重算真实三种")
	check(actual(gone)==0 and k.stock.last_three.offered.all(func(item):return actual(str(item))>0),"重算候选不含零库存")
	check(has_label("重新核对") and packed()==changed and s.days.kitchen.entries.is_empty(),"候选变化不扣额外材料")
	for mode in ["busy","away"]:
		if not load_base():return
		place("冰箱")
		set_stock({"鸡蛋":1},{"胡萝卜":2},{"牛奶":1})
		k.open_fridge(ui)
		if not invite("Bobo"):return
		var button:=find("胡萝卜")
		if mode=="busy":
			s.queue(1,1,s.actor().p,"测试忙碌","日常","",5.0)
		else:
			s.people[1].p+=Vector2(20,0)
		changed=packed()
		if check(button!=null,"选择中伙伴失效前按钮已生成 "+mode):
			button.pressed.emit()
		check(k.stock.last_three.stage=="" and k.stock.last_three.partner==-1,"选择中伙伴%s使流程失效"%("变忙" if mode=="busy" else "走远"))
		check(packed()==changed and s.days.kitchen.entries.is_empty() and not has_label("留到下次"),"伙伴失效不选成也不记第三样")
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":2},{"胡萝卜":2},{"牛奶":1})
	k.open_fridge(ui)
	if not invite("Bobo"):return
	pair("胡萝卜","牛奶")
	var preview:=find("选这道")
	s.bag.take_ingredients(s.selected,{"鸡蛋":1},{})
	s.bag.take_ingredients(s.selected,{"鸡蛋":1},{})
	changed=packed()
	if check(preview!=null,"预览按钮已生成"):
		preview.pressed.emit()
	check(k.stock.last_three.stage=="" and k.stock.last_three.note.is_empty(),"预览期间第三样耗尽使旧确认失效")
	check(has_label("只有 2 样可用食材") and packed()==changed and s.days.kitchen.entries.is_empty(),"第三样耗尽不绕过快照也不扣料")

func quick_cook_taste_readback()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":2},{"胡萝卜":4},{"牛奶":2})
	var start:=packed()
	if not opened_three("Bobo"):return
	pair("胡萝卜","牛奶")
	press("选这道")
	check(k.pending and k.draft==R.recipe("胡萝卜浓汤") and packed()==start,"快捷入口沿用原配方仍不扣料")
	place("厨房")
	k._refresh(true)
	var direct:=find("直接做好")
	if not check(direct!=null and not direct.disabled,"到料理台可快捷确认用料"):return
	for i in 2:
		direct.pressed.emit()
	check(s.days.kitchen.entries.size()==1 and s.dirty_dishes==0,"双击快捷只出一锅且未记吃过")
	var entry:Dictionary=s.days.kitchen.entries[0]
	check(entry.plan==R.recipe("胡萝卜浓汤") and s.days.kitchen.left(0)==1,"快捷沿用现有配方并留一份")
	check(actual("胡萝卜")==2 and actual("牛奶")==1 and actual("鸡蛋")==2,"只扣一次两样配方且不动第三样")
	check(entry.tasted.is_empty() and s.days.kitchen.favorites.is_empty(),"刚出锅尚未记口味或偏爱")
	check(not s.days.kitchen.prefer(0,0) and s.days.kitchen.favorites.is_empty(),"未尝不能记偏爱")
	check(k.stock.last_three.note.get("item","")=="鸡蛋" and k.stock.last_three.note.get("who",-1)==1,"做完保留真实第三样会话便条")
	var after_cook:=packed()
	k.open_fridge(ui)
	check(kept_title()=="留到下次 · 鸡蛋 ×2" and kept_line()=="还在冰箱里。读档后便条会收起。" and kept_icon_item()=="鸡蛋","同会话重开冰箱短便条仍在且更新现数")
	check(app.find_child("DoorNote",true,false)==null,"会话便条不生成 DoorNote 节点")
	press("返回厨房首页")
	press("手记与饭盒")
	press("手记")
	check(k.screen=="手记" and find("胡萝卜浓汤")!=null,"从真实手记找回刚做的菜")
	press("胡萝卜浓汤")
	check(k.screen=="出锅" and k.selected==0 and s.days.kitchen.entries[0].tasted.is_empty(),"手记重开成品仍未记口味")
	press("我来吃")
	check(s.days.kitchen.left(0)==0 and s.dirty_dishes==1 and packed()==after_cook,"实际入口吃一份才记用餐")
	check(entry.tasted==[0] and s.days.kitchen.favorites.is_empty(),"只记实际吃到的 Nobi，不替邀请人记口味")
	press("展开  记录最喜欢的做法与改良建议")
	press("Nobi",1,true)
	check(int(s.days.kitchen.favorites.get(0,-1))==0,"尝过之后才可记下偏爱")
	var saved_bag:=packed()
	var saved_plan:Dictionary=entry.plan.duplicate(true)
	if not check(s.save_at(DONE),"完成真实整档保存"):return
	var cfg:=ConfigFile.new()
	check(cfg.load(DONE)==OK and not "last_three" in str(cfg.get_value("life","days")).to_lower(),"存档不含 N01 会话便条字段")
	if not check(s.read_at(DONE),"完成真实整档读回"):return
	check(s.days.kitchen.entries.size()==1 and s.days.kitchen.entries[0].plan==saved_plan,"读回保留原配方")
	check(s.days.kitchen.entries[0].tasted==[0] and int(s.days.kitchen.favorites.get(0,-1))==0 and packed()==saved_bag,"读回保留实际口味与库存")
	k.open_fridge(ui)
	check(k.stock.last_three.note.is_empty() and ui.content.get_node_or_null("LastThreePaperNote")==null and kept_title()=="" and not has_label("留到下次"),"完整读档清掉会话第三样便条")
	press("返回厨房首页")
	press("手记与饭盒")
	press("手记")
	press("胡萝卜浓汤")
	check(k.screen=="出锅" and k.selected==0,"读档后可从手记打开旧菜")
	press("展开  取名、画片与复做")
	var repeat:=find("照原配比再做一份")
	if not check(repeat!=null and not repeat.disabled,"读档后备料充足可复做原配方"):
		var texts:=PackedStringArray()
		for child in ui.content.find_children("*","Button",true,false):
			var item:=child as Button
			if item!=null and item.is_visible_in_tree() and not item.is_queued_for_deletion():
				texts.append(("[停]" if item.disabled else "")+item.text)
		print("DBG_REPEAT screen=",k.screen," selected=",k.selected," at_counter=",s.days.kitchen.at_counter(s)," short=",k._short(R.needs(R.recipe("胡萝卜浓汤")))," stock=",s.bag.dump()," buttons=",texts)
		return
	repeat.pressed.emit()
	repeat.pressed.emit()
	check(s.days.kitchen.entries.size()==2 and s.days.kitchen.entries[1].plan==saved_plan,"旧菜复做沿用同一配方并只加一锅")
	check(actual("胡萝卜")==0 and actual("牛奶")==0 and actual("鸡蛋")==2,"复做再扣一次同配方且仍不动第三样")
	check(s.days.kitchen.entries[0].tasted==[0] and s.days.kitchen.entries[1].tasted.is_empty(),"复做的新锅不继承旧锅试吃记录")
	check(k.selected==1 and s.days.kitchen.left(1)==1,"复做后停在新的成品")

func manual_cook_once()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":1,"胡萝卜":2,"牛奶":1})
	var start:=packed()
	if not opened_three("Yesbi"):return
	pair("胡萝卜","牛奶")
	press("选这道")
	place("厨房")
	k._refresh(true)
	press("一起动手")
	check(k.screen=="合做" and k.stage==0 and packed()==start,"手动路径进入原合做步骤且未扣料")
	press("切好配菜")
	check(k.stage==1 and packed()==start,"手动第二步前仍不扣料")
	press("沿锅边搅拌")
	check(k.stage==2 and packed()==start,"手动第三步确认前仍不扣料")
	var confirm:=find("舀一勺尝味")
	check(confirm!=null and "确认用料" in confirm.text,"手动末步沿用确认用料")
	if confirm!=null:
		confirm.pressed.emit()
		confirm.pressed.emit()
	check(s.days.kitchen.entries.size()==1 and s.days.kitchen.entries[0].plan==R.recipe("胡萝卜浓汤"),"手动确认只做成一锅")
	check(actual("胡萝卜")==0 and actual("牛奶")==0 and actual("鸡蛋")==1,"手动与快捷同样只扣一次配方")
	check(s.days.kitchen.entries[0].tasted.is_empty(),"手动做完仍未提前记口味")
	check(k.stock.last_three.note.get("item","")=="鸡蛋","手动做完保留会话第三样")

func save_during_flow()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":2},{"胡萝卜":2},{"牛奶":1})
	var start:=packed()
	if not opened_three("Bobo"):return
	pair("胡萝卜","牛奶")
	var choose_state:=packed()
	if not check(s.save_at(SELECTED) and s.read_at(SELECTED),"选择页保存并读回"):return
	k.open_fridge(ui)
	check(k.stock.last_three.stage=="" and k.stock.last_three.picked.is_empty(),"读档清未确认的三选二")
	check(packed()==start and choose_state==start and s.days.kitchen.entries.is_empty(),"选择页读档不扣料")
	if not opened_three("Bobo"):return
	pair("胡萝卜","牛奶")
	press("选这道")
	check(k.pending and k.stock.last_three.note.get("item","")=="鸡蛋","保存前已有未下锅草稿与会话便条")
	var draft_state:=packed()
	if not check(draft_state==start and s.save_at(DRAFT) and s.read_at(DRAFT),"备菜草稿保存并读回"):return
	k.open_fridge(ui)
	check(not k.pending and k.draft==R.recipe("胡萝卜浓汤") and k.stock.last_three.note.is_empty(),"读档重建菜单状态并清会话草稿标记")
	check(packed()==start and s.days.kitchen.entries.is_empty() and kept_title()=="" and not has_label("留到下次"),"备菜页读档仍未扣料且无旧便条")

func full_suite()->void:
	entry_and_idle()
	real_stock_three()
	choose_note_and_live_stock()
	cancellation_paths()
	draft_replace_and_leave()
	stale_entry()
	stale_choose()
	quick_cook_taste_readback()
	manual_cook_once()
	save_during_flow()

func touch_at(b:Button)->bool:
	var scroll:=ui.content.get_parent() as ScrollContainer
	if scroll!=null:
		scroll.ensure_control_visible(b)
		await frames(2)
	var point:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	if not check(root.get_visible_rect().has_point(point),"触控点在画幅内 "+b.text):
		return false
	taps+=1
	for down in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=7
		event.position=point
		event.pressed=down
		root.push_input(event,true)
		await process_frame
	await frames(2)
	return true

func touch_press(prefix:String)->bool:
	var b:=find(prefix)
	if not check(b!=null,"真实触控可点 "+prefix):
		return false
	return await touch_at(b)

func view_layout(tag:String)->void:
	await frames(2)
	var combined:Vector2=ui.content.get_combined_minimum_size()
	var view:Vector2=root.get_visible_rect().size
	check(ui.phone and touch=="touch-preview","采用触屏布局 "+tag)
	check(combined.x<=ui.content.size.x+1.0,"内容最小宽不溢出 "+tag+" "+str(combined.x)+"/"+str(ui.content.size.x))
	check(ui.content.size.x<=ui.panel.size.x+1.0,"内容宽不超面板 "+tag)
	check(ui.panel.position.x>=-1.0 and ui.panel.position.x+ui.panel.size.x<=view.x+1.0,"面板在可见画幅内 "+tag)
	print("FRAME ",tag," viewport=",root.size," visible=",view," panel=",ui.panel.size," content=",ui.content.size," min=",combined)

func shot(name:String,required:Array=[])->bool:
	await frames(4)
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	if not check(image!=null and not image.is_empty(),"隔离画面非空 "+name):
		return false
	check(image.get_size()==expected_size,"隔离画面尺寸 "+name+" "+str(image.get_size()))
	var average:=0.0
	var average2:=0.0
	for x in 32:
		for y in 20:
			var value:float=image.get_pixel(x*image.get_width()/32,y*image.get_height()/20).get_luminance()
			average+=value/640.0
			average2+=value*value/640.0
	check(average>0.02 and average<0.99 and average2-average*average>0.0002,"隔离画面明暗变化 "+name)
	for words in required:
		check(has_ui_text(str(words)),"画面文字 "+name+" "+str(words))
	var path:=shot_dir.path_join("%s-%s.png"%[name,layout_name])
	if not check(image.save_png(path)==OK,"写入隔离图 "+path):
		return false
	shots+=1
	print("SHOT ",name," ",image.get_size()," mean=",snappedf(average,0.01)," path=",path)
	return true

func render_touch_flow()->void:
	if not load_base():return
	place("冰箱")
	set_stock({"鸡蛋":2},{"胡萝卜":2},{"牛奶":1})
	k.open_fridge(ui)
	await frames(4)
	var entry:=find("邀 Bobo 一起挑")
	if entry!=null:
		(ui.content.get_parent() as ScrollContainer).ensure_control_visible(entry)
		await frames(2)
	await view_layout("邀约")
	await shot("01-entry",["最后三样","邀 Bobo 一起挑"])
	if not await touch_press("邀 Bobo 一起挑"):return
	check(k.stock.last_three.stage=="choose" and k.stock.last_three.partner==1,"触控点按进入 Bobo 三选二")
	await view_layout("三选二")
	await shot("02-choose",["陪你挑冰箱里的最后几样","当前库存"])
	if not await touch_press("胡萝卜"):return
	if not await touch_press("牛奶"):return
	var slip:=ui.content.get_node_or_null("LastThreePaperNote") as Control
	if slip!=null:
		(ui.content.get_parent() as ScrollContainer).ensure_control_visible(slip)
		await frames(3)
	await view_layout("选中与第三样")
	check(k.stock.last_three.picked==["胡萝卜","牛奶"] and slip is PanelContainer and kept_title()=="留到下次 · 鸡蛋 ×2" and kept_icon_item()=="鸡蛋","触控选满两样并显示第三样短便条与自身食材图标")
	check(kept_line()=="还在冰箱里。读档后便条会收起。" and not has_label("已选两样") and not has_label("仅本次会话") and not has_label("真实库存") and not has_label("预扣") and not has_label("不写进存档") and not has_ui_text("胡萝卜 + 牛奶"),"短便条保留读档范围且不含重复已选项与开发措辞")
	await shot("03-third-note",["留到下次 · 鸡蛋 ×2","还在冰箱里。读档后便条会收起。"])
	var select_dish:=find("选这道")
	if select_dish!=null:
		(ui.content.get_parent() as ScrollContainer).ensure_control_visible(select_dish)
		await frames(3)
	await view_layout("预览与选菜")
	await shot("03b-preview",["胡萝卜浓汤","选这道    ·    胡萝卜浓汤    ·    去备菜"])
	var before:=packed()
	if not await touch_press("先不做"):return
	check(k.screen=="冰箱" and packed()==before and k.stock.last_three.note.is_empty(),"触控取消回冰箱不扣料")
	if not await touch_press("邀 Bobo 一起挑"):return
	if not await touch_press("胡萝卜"):return
	if not await touch_press("牛奶"):return
	if not await touch_press("选这道"):return
	check(k.screen=="料理台" and k.pending and k.draft==R.recipe("胡萝卜浓汤") and packed()==before,"触控选菜接回备菜且未扣料")
	place("厨房")
	k._refresh(true)
	await frames(3)
	var direct:=find("直接做好")
	var together:=find("一起动手")
	var scroll:=ui.content.get_parent() as ScrollContainer
	if direct!=null:
		scroll.ensure_control_visible(direct)
		await frames(3)
	check(direct!=null and together!=null and direct.is_visible_in_tree() and together.is_visible_in_tree() and not direct.disabled and not together.disabled,"料理台同时提供快捷与手动入口")
	var scroll_tf:=scroll.get_global_transform_with_canvas()
	var scroll_rect:=Rect2(scroll_tf*Vector2.ZERO,scroll_tf*scroll.size-scroll_tf*Vector2.ZERO)
	var view_rect:=root.get_visible_rect()
	var direct_point:=control_center(direct) if direct!=null else Vector2.ZERO
	var together_point:=control_center(together) if together!=null else Vector2.ZERO
	print("WORKTOP scroll=",scroll_rect," view=",view_rect," direct=",direct_point," together=",together_point)
	check(direct!=null and together!=null and scroll_rect.has_point(direct_point) and scroll_rect.has_point(together_point) and view_rect.has_point(direct_point) and view_rect.has_point(together_point),"快捷与手动入口同屏可触")
	await view_layout("料理台双入口")
	await shot("04-worktop",["直接做好","一起动手"])
	if not await touch_press("一起动手"):return
	check(k.screen=="合做" and k.stage==0 and packed()==before,"触控可进入手动合做且未扣料")
	if not await touch_press("回料理台调整"):return
	check(k.screen=="料理台" and k.pending and packed()==before,"手动入口可返回料理台保留用料")
	if not await touch_press("直接做好"):return
	check(s.days.kitchen.entries.size()==1 and actual("胡萝卜")==0 and actual("牛奶")==0 and actual("鸡蛋")==2,"触控快捷做成只扣一次")
	await frames(4)
	await shot("05-cooked",["胡萝卜浓汤","我来吃"])
	if not await touch_press("我来吃"):return
	check(s.days.kitchen.entries[0].tasted==[0] and s.days.kitchen.left(0)==0,"触控实际吃掉才记下 Nobi 口味")
	check(taps>=12 and shots>=6,"完成两画幅真实触控与截图")

func _run()->void:
	if not boot():
		quit(1)
		return
	full_suite()
	if rendered:
		await render_touch_flow()
	print("snow_fridge_last_three checks=",checks," failures=",failed," rendered=",rendered," layout=",layout_name," shots=",shots," taps=",taps)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
