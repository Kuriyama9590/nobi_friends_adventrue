extends RefCounted
## 日常和目的地用同一套纸页。页签只在当前页切换，不启动行动或更改队伍。
const Icon=preload("res://snow_street/daily_icons.gd")
const Warm=preload("res://snow_street/ui/warm_ui.gd")
const River=preload("res://snow_street/river_park.gd")
const Focus=preload("res://snow_street/daily_focus.gd")
const Breakfast=Focus.Breakfast
const INK:="2c6153"
const FAMILIAR:=["客厅","后院菜园","电玩城","双鼓舞台","雪灯夜市","浅水湾"]
const GROUPS:=["常去","家里","街坊","河滨","游乐","店铺"]
const SUMMARIES:={
	"客厅":"回家歇歇脚","后院菜园":"照料蔬果","电玩城":"抓娃娃、气垫球",
	"双鼓舞台":"去二楼合奏","雪灯夜市":"北口逛摊","浅水湾":"下河游泳",
	"河畔野餐亭":"带上便当","河边钓鱼":"直接在岸边抛竿",
	"夜市河阶":"从夜市下坡","花园小径":"从静雪花园下坡","北端观景点":"看高架电车","河畔草地":"沿岸散步",
}
const ICONS:={
	"客厅":"木屋","后院菜园":"菜园","电玩城":"游戏","双鼓舞台":"鼓",
	"雪灯夜市":"买菜","浅水湾":"游泳","河畔野餐亭":"便当","河边钓鱼":"钓鱼",
	"夜市河阶":"买菜","花园小径":"花草","北端观景点":"列车","河畔草地":"花草"
}
var life_tab:="今天"
var home_tab:="在家"
var area:="常去"
var pocket_tab:="物品"
var dress_tab:="我的衣橱"
var clock_tab:="存档与时间"
var game_tab:="躲猫猫"
var team_tab:="同行"
var picked_job:Dictionary={}
var ui
var sim
var trail:Array[Dictionary]=[]
var back:Button
var _clock:Label
var _clock_at:=-1
var _shown_today:Dictionary={}
var _today_stamp:Array=[]

func mount(menu,head:HBoxContainer)->void:
	ui=menu
	back=ui.button(head,"",_up)
	back.name="PageBack"
	back.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	back.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var d:=78 if ui.phone else 42
	back.custom_minimum_size=Vector2.ONE*d
	for state:String in ["normal","hover","pressed"]:
		var pill:StyleBoxFlat=ui.style({"normal":"e5f1e2","hover":"d3ebd6","pressed":"afd5c2"}[state],0)
		pill.set_corner_radius_all(d/2)
		pill.set_border_width_all(0)
		back.add_theme_stylebox_override(state,pill)
	Icon.new().attach(back,"返回",d*.72,d*.14)
	back.hide()

func _up()->void:
	if not return_one() and ui.page!="":ui.show_page("")

# 同一纸页里的确认、选画和账单先退一步。点标题返回与安卓系统返回共用这一层级。
func _inner(page:String)->String:
	match page:
		"客厅照片墙":return "照片墙" if ui.wall_menu.mode=="选照" else ""
		"家庭厨房":return ui.kitchen_menu.parent_screen()
		"家庭游戏":
			if game_tab=="家庭拼图" and not ui.sim.days.puzzle.board.is_empty():
				match ui.games_menu.puzzles.mode:
					"换画":return "选画"
					"原图","选画":return "桌上"
		"采买":
			if ui.orders.group=="已选" and ui.orders.current(ui):return "点单"
	return ""

func return_one()->bool:
	var inner:=_inner(ui.page)
	if inner!="":
		match ui.page:
			"客厅照片墙":ui.wall_menu.back(ui)
			"家庭厨房":ui.kitchen_menu.return_one()
			"家庭游戏":ui.games_menu.puzzles._go(inner)
			"采买":ui.orders.choose(ui,ui.orders.menu_group)
		return true
	if trail.is_empty():return false
	var prior:Dictionary=trail.back()
	if prior.has("wall_owner") and prior.wall_owner!=ui.sim.days.wall.get_instance_id():
		trail.clear()
		return false
	if prior.page=="采买" and (ui.local_counter()!=prior.counter or ui.sim.selected!=prior.actor):
		trail.pop_back()
		return false
	ui.show_page(prior.page)
	return true

# 只保存目录位置，不重放下单、出发、布置等操作。收起后从全新的目录开始。
func navigate(menu,source:String,target:String,diary_date:=0)->Dictionary:
	var prior:={}
	if source=="客厅照片墙" and target=="家庭日记" and diary_date>0:
		# 墙内只翻这一天。保留原来的目录栈和该户手选的格位，不重放贴照。
		var wall=menu.sim.days.wall
		var slot:int=menu.wall_menu.slot
		trail.append({"page":source,"wall_owner":wall.get_instance_id(),"wall_slot":slot,
			"wall_photo":wall.frames[slot].get("id",""),"scroll":menu.content.get_parent().scroll_vertical})
		return prior
	var rack:bool=source=="手帐" and target=="家庭日记" and menu.section_name=="布置"
	var to_rack:bool=source=="家庭日记" and target=="手帐" and menu.section_name=="布置" and not trail.is_empty() and trail.back().page=="手帐"
	if target=="" or source=="" or (target not in menu.WIDE_PAGES and not to_rack):
		trail.clear()
	else:
		for i in range(trail.size()-1,-1,-1):
			if trail[i].page==target:
				prior=trail[i]
				trail.resize(i)
				break
		var stocking:=source=="周末集市" and target in ["手工台","家庭厨房"]
		var keepsake:=(source=="家门信箱" and target in ["手工台","家庭游戏"]) or (source=="手工台" and target=="家庭游戏")
		var calendar:=source=="冬日日历" and target in ["家庭日记","家门信箱"]
		var tea:bool=source=="采买" and target=="青岚常客" and menu.local_counter()=="青岚茶行"
		if prior.is_empty() and (tea or stocking or keepsake or calendar or rack or (not to_rack and source in ["生活","小家的日常","出发","背包","家庭日记"])):
			trail.append({"page":source,"life":life_tab,"home":home_tab,"area":area,
				"pocket":pocket_tab,"origin":menu.origin,"dest":menu.dest,
				"scroll":menu.content.get_parent().scroll_vertical,"append":source=="出发" and menu.append})
			if tea:
				trail.back().counter=menu.local_counter()
				trail.back().actor=menu.sim.selected
	match target:
		"生活":life_tab=prior.get("life","今天")
		"小家的日常":home_tab=prior.get("home","在家")
		"出发":area=prior.get("area","常去")
		"背包":pocket_tab=prior.get("pocket","物品")
		"衣橱":dress_tab="我的衣橱"
		"时光":clock_tab="存档与时间"
		"家庭游戏":
			game_tab="躲猫猫"
			menu.games_menu.puzzles.reset()
		"编队":team_tab="同行"
		"待办":picked_job={}
	return prior

func heading(page:String)->void:
	if page=="":trail.clear()
	if back==null:return
	var inner:=_inner(page)
	back.visible=page in ui.WIDE_PAGES and (inner!="" or (not trail.is_empty() and page!=trail.back().page))
	if back.visible:
		var target:String=inner if inner!="" else trail.back().page
		back.tooltip_text="回到纪念架" if target=="手帐" else "回到"+target

func restore_scroll(page:String,offset:int)->void:
	if not ui.is_inside_tree():return
	var revision:int=ui.album_layout
	await ui.get_tree().process_frame
	if is_instance_valid(ui) and page==ui.page and revision==ui.album_layout:
		ui.content.get_parent().scroll_vertical=offset

func _start(menu)->void:
	ui=menu
	sim=menu.sim
	ui.dress_page(INK)

func _select(key:String,choice:String)->void:
	if key=="dress_tab" and choice!=dress_tab:ui.preview=-1
	set(key,choice)
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func _tabs(key:String,words:Array)->void:
	var row:HBoxContainer=ui.bar(ui.content)
	row.add_theme_constant_override("separation",8)
	var dense:bool=words.size()>=5
	var ml:int=12 if dense else 16
	for word:String in words:
		var current:bool=get(key)==word
		var b:Button=ui.button(row,word,_select.bind(key,word),current,17)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio=1.0
		Warm.dress_button(b,"tab_on" if current else "tab_off",(21 if dense else 22) if ui.phone else (17 if dense else 18),64 if ui.phone else 44,ui.phone)
		for st:String in ["normal","hover","pressed","disabled"]:
			var sb:=b.get_theme_stylebox(st)
			if sb is StyleBoxFlat:
				var cp:=(sb as StyleBoxFlat).duplicate() as StyleBoxFlat
				cp.content_margin_left=ml
				cp.content_margin_right=ml
				b.add_theme_stylebox_override(st,cp)

func _note(text:String)->Label:
	var l:Label=ui.label(ui.content,text,19 if not ui.phone else 23,"7A6250")
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.y=48 if ui.phone else 30
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return l

# 只改页眉的文字。钟表走动时不重排按钮，以免打断正在按住的菜名。
func refresh_clock()->void:
	if life_tab!="今天" or not is_instance_valid(_clock):return
	var stamp:int=(sim.month*32+sim.date)*1440+int(sim.minutes)
	if stamp==_clock_at:return
	_clock_at=stamp
	var sky:Dictionary=sim.days.Calendar.weather(sim)
	_clock.text="%d 月 %d 日    ·    %s    ·    %s"%[sim.month,sim.date,sim.clock_text(),sky.label]

# 图标、标题、状态和指向符在同一热区内。分隔线从标题起笔，避免给图标套方框。
class Chevron extends Control:
	var bright:=false
	func _draw()->void:
		var half:=size*.5
		var c:=Color("ffe5b3" if bright else "b49a76")
		draw_polyline(PackedVector2Array([half+Vector2(-2.5,-5),half+Vector2(2.5,0),half+Vector2(-2.5,5)]),c,2.2,true)

func _line(word:String,symbol:String,to:Callable,detail:="",first:=false,parent:Control=null,stamp:Control=null,icon_size:=0.)->Button:
	var host:Control=parent if parent!=null else ui.content
	var b:Button=ui.button(host,word,to,first,21 if first else 19)
	var wide:=parent==null
	var phone:bool=ui.phone
	var radius:float=(65. if phone else 54.) if first else (57. if phone else 45.)
	if icon_size>0.:radius=icon_size
	var inset:=18 if phone else 13
	var tail:=35 if wide else 10
	if detail!="":
		var l:Label=ui.label(b,detail,15,"3A2410" if first else "826C5B")
		l.name="Summary"
		l.mouse_filter=Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size",21 if phone else 16)
		l.size=l.get_combined_minimum_size()
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT,Control.PRESET_MODE_KEEP_SIZE)
		l.position.x-=tail
		tail+=ceili(l.size.x)+12
		if not first:
			b.button_down.connect(func():l.add_theme_color_override("font_color",Color("5A2E12")))
			b.button_up.connect(func():l.add_theme_color_override("font_color",Color("826C5B")))
	var start:=roundi(radius)+inset+(19 if phone else 15) if symbol!="" or stamp!=null else inset
	if stamp!=null:
		stamp.name="DishIcon"
		stamp.mouse_filter=Control.MOUSE_FILTER_IGNORE
		b.add_child(stamp)
		stamp.anchor_top=.5
		stamp.anchor_bottom=.5
		stamp.position=Vector2(inset,b.size.y*.5-radius*.5)
		stamp.size=Vector2.ONE*radius
	elif symbol!="":Icon.new().attach(b,symbol,radius,inset)
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text=true
	b.custom_minimum_size.y=(104 if phone else 84) if first else (90 if phone else 70)
	b.add_theme_font_override("font",ui.bold if first or wide else ui.regular)
	b.add_theme_font_size_override("font_size",(27 if first else 24) if phone else (21 if first else 19))
	b.add_theme_color_override("font_color",Color("3A2415" if first else "4A3525"))
	b.add_theme_color_override("font_hover_color",Color("3A2415" if first else "2A513B"))
	b.add_theme_color_override("font_pressed_color",Color("3A2415" if first else "2A513B"))
	for state:String in ["normal","hover","pressed","disabled"]:
		var color:String={"normal":"E88846" if first else "FFF9F1","hover":"F39B57" if first else "FFF0D9","pressed":"D57633" if first else "F1DFC5","disabled":"EDE6DA"}[state]
		var box:StyleBoxFlat=ui.style(color,0)
		box.set_corner_radius_all(22 if first else 20)
		box.set_border_width_all(2)
		box.border_color=Color("C96F2E" if first else "E4D1B7")
		box.border_width_bottom=4 if first else 2
		box.content_margin_left=start
		box.content_margin_right=tail
		box.shadow_color=Color("4A28161F") if state=="normal" else Color(0,0,0,0)
		box.shadow_size=6 if state=="normal" else 0
		box.shadow_offset=Vector2(0,3)
		b.add_theme_stylebox_override(state,box)
	if wide:
		var arrow:=Chevron.new()
		arrow.mouse_filter=Control.MOUSE_FILTER_IGNORE
		arrow.bright=first
		b.add_child(arrow)
		arrow.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		arrow.offset_left=-34.
		arrow.offset_right=-7.
		if not first:
			var rule:=ColorRect.new()
			rule.mouse_filter=Control.MOUSE_FILTER_IGNORE
			rule.color=Color("a9876231")
			b.add_child(rule)
			rule.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			rule.offset_left=start
			rule.offset_right=-12
			rule.offset_top=-1
	return b

func _page(title:String,symbol:String,detail:="",first:=false)->Button:
	return _line(title,symbol,ui.show_page.bind(title),detail,first)

func _today_content()->Dictionary:
	return Focus.read(ui)

func today_changed()->bool:
	# 真实入口变化才换行。按住旧入口时不让另一个行动来到指尖。
	var stamp:=Focus.stamp(ui)
	if stamp==_today_stamp:return false
	for button:Button in ui.content.find_children("*","Button",true,false):
		if button.is_pressed():return false
	_today_stamp=stamp
	return _shown_today!=_today_content()

func _first_today(focus:Dictionary)->bool:
	match focus.place:
		"信箱":_page("家门信箱","来信",focus.detail,true)
		"雪人":_line("去前院堆个雪人","雪人",ui.game.yard.visit,focus.detail,true)
		"出游":_line("去河畔出游","钓鱼",_open_outing,focus.detail,true)
		"菜园":
			if sim.days.Garden.near(sim.actor()):_page("后院菜园","菜园",focus.detail,true)
			else:_line("去后院菜园","菜园",ui.travel.bind("后院菜园"),focus.detail,true)
		"集市":_page("周末集市","买菜",focus.detail,true)
		"读书":_page("家居布置","木屋",focus.detail,true)
		"游戏":_page("家庭游戏","游戏",focus.detail,true)
		_:return false
	return true

func _open_outing()->void:
	ui.show_page("小家的日常")
	home_tab="出游"
	ui.rebuild()

func _change_goal(state:String)->void:
	if ui.page!="生活" or ui.game.sim!=sim or Breakfast.status(sim)=="":return
	Breakfast.set_goal(sim,state)
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func _breakfast()->void:
	if ui.page!="生活" or Breakfast.status(sim) not in ["active","folded"]:return
	var goal:=Breakfast.focus(sim)
	var k=ui.kitchen_menu
	match goal.step:
		"餐桌":k.open_table(ui)
		"饭盒":k.open_boxes(ui)
		"出锅":k.open_fridge(ui)
		_:k.open_breakfast(ui)

func _today()->void:
	_shown_today=_today_content()
	_today_stamp=Focus.stamp(ui)
	var focus:Dictionary=_shown_today.focus
	var breakfast:bool=focus.has("step")
	var invited:bool=_shown_today.lead>=0 and not breakfast
	_clock=_note("")
	_clock_at=-1
	refresh_clock()
	var extra:=_first_today(focus) if not invited else false
	if invited:
		_line("新邀请","来信",ui.show_page.bind("伙伴心情"),sim.HEROES[_shown_today.lead]+" 在等 "+sim.HEROES[_shown_today.mate],true)
	if breakfast:
		_line("胡萝卜浓汤","家庭厨房",_breakfast,focus.detail,true)
		var buttons:HBoxContainer=ui.bar(ui.content)
		var folded:=Breakfast.status(sim)=="folded"
		ui.button(buttons,"展开提醒" if folded else "收起提醒",_change_goal.bind("active" if folded else "folded"))
		ui.button(buttons,"先做别的",_change_goal.bind("later"))
		if _shown_today.lead>=0:_page("伙伴心情","伙伴","有新邀请")
	if _shown_today.cook:
		var hint:String=_shown_today.hint
		if focus.place=="留饭":
			_line("晚归的那份饭","便当",ui.kitchen_menu.open_boxes.bind(ui),hint,true)
		var detail:String=focus.detail if focus.place=="厨房" and focus.detail!="" else _shown_today.kitchen
		_page("家庭厨房","家庭厨房","做别的菜、翻手记" if breakfast else detail,not breakfast and not invited and not extra and focus.place!="留饭")
		if Breakfast.status(sim)=="later":_line("接着做浓汤","餐点",_change_goal.bind("active"),"恢复提醒")
		if hint!="" and focus.place!="留饭":
			_line("晚归的那份饭","便当",ui.kitchen_menu.open_boxes.bind(ui),hint)
	if _shown_today.free:
		var unread:int=_shown_today.mail
		_page("小家的日常","木屋","%d 件信和包裹"%unread if unread and focus.place!="信箱" else "手作、布置和出游")
		if _shown_today.lead<0:_page("伙伴心情","伙伴","看看谁想一起玩")
	if extra:
		# 这两本册子并排，给今天的那一件事让出一行。
		var books:HBoxContainer=ui.bar(ui.content)
		_line("家庭日记","日记",ui.show_page.bind("家庭日记"),"",false,books)
		_line("冬日日历","日历",ui.show_page.bind("冬日日历"),"",false,books)
	else:
		_page("家庭日记","日记","把今天记下来")
		_page("冬日日历","日历","约会和节日")
	if _shown_today.spoons:
		_line("木勺、锅盖和小碗","餐点",ui.game.after.go.bind(3),"一起玩")
	elif not _shown_today.free:
		_line("平安夜","树灯",ui.game.celebrate,"一起回家")

func _chores()->void:
	const Work=preload("res://snow_street/family_housework.gd")
	var sleeping:bool=sim.actor().busy=="睡觉"
	var daily:bool=sim.days.daily_home()
	var rest:="五只一起小憩" if daily else "五只一起睡"
	var reserved:bool=sim.is_bedtime()
	var waiting:=reserved and not sleeping
	var beds:int=sim.people.filter(func(a):return a.busy in ["睡觉","等伙伴上床"]).size()
	var detail:="短睡一会儿" if daily else "卧室 · 5 位"
	if reserved:detail="已到床边 %d/5"%beds if waiting else "已入睡 %d/5"%beds
	_line("一起起床" if sleeping else rest,"睡觉",ui.bed_action,detail,not waiting).disabled=waiting
	if daily and not reserved:
		_line("睡到明早","睡觉",ui.show_page.bind("时光"),"到时光里确认行程")
	_line("换成分床" if sim.done.get("shared_bed",true) else "拼成大通铺","睡觉",ui.switch_bed,"起床后可换" if reserved else "5 个床位").disabled=reserved
	var folded:bool=sim.done.get("folded",false)
	var quilt:="铺被子" if folded else "叠被子"
	var who:=Work.owner(sim,quilt)
	detail="已叠好" if folded else "已铺平"
	_line(quilt,"被子" if folded else "睡觉",ui.task.bind("卧室",quilt,3.),detail if who=="" else who+" 已接手").disabled=reserved or who!=""
	who=Work.owner(sim,"扫地")
	detail="桌旁有碎屑" if sim.dirt else "地面干净"
	_line("扫地" if sim.dirt else "再扫一遍","扫地" if sim.dirt else "清洁",ui.task.bind("客厅","扫地",4.),detail if who=="" else who+" 已接手").disabled=who!=""
	who=Work.owner(sim,"洗碗")
	var dirty:bool=sim.dirty_dishes>0
	detail="%d 只脏碗"%sim.dirty_dishes if dirty else "碗都干净了"
	if dirty and who!="":detail="%s · %d 只待洗"%[who,sim.dirty_dishes]
	_line("洗碗","餐点" if dirty else "洗碗",ui.task.bind("厨房","洗碗",3.),detail).disabled=not dirty or who!=""
	_line("关上树灯" if sim.tree_on else "点亮树灯","树灯",ui.task.bind("圣诞树","点树灯",.7))
	_bath_row(false)
	_bath_row(true)

func _bath_row(spring:bool)->void:
	const Work=preload("res://snow_street/family_housework.gd")
	var place:="温泉" if spring else "浴室"
	var title:="一起泡温泉" if spring else "双人浴缸"
	var icon:="温泉" if spring else "清洁"
	var a:Dictionary=sim.actor()
	var job:=Work.bath_job(a,place)
	var count:=Work.bathing(sim,place)
	var seats:="%d/%d"%[count,5 if spring else 2]
	if job.is_empty():
		var status:="后院" if spring else "满员需排队" if count==2 else "二楼浴室"
		_line(title,icon,ui.bath.bind(spring),status+" · "+seats)
		return
	var first:=is_same(a.tasks[0],job)
	title="取消去"+place
	var detail:="待办第 %d 项"%(a.tasks.find(job)+1)
	if first and a.busy.begins_with("泡澡"):
		title="离开"+place
		detail="泡澡中 · "+seats
	elif first and a.bath_wait:
		title="退出排队"
		detail=place+" · "+seats
	_line(title,icon,Work.leave_bath.bind(ui,job),detail).disabled=job.has("tale_pose") or job.has("tale_route")

func _table()->void:
	if not sim.days.tale.active() or sim.days.tale.away:
		_page("家庭厨房","家庭厨房","亲手做一顿",true)
	if not sim.bag.items(7).is_empty():
		_note("餐桌上")
		for food:String in sim.bag.items(7):
			var drink:=food in ["胡萝卜浓汤","热可可","草莓牛奶"]
			_line(("去餐桌喝" if drink else "去餐桌吃")+food,food,ui.task.bind("餐桌","吃饭",5.6 if drink else 3.,food,true))
	_note("交给 "+sim.HEROES[sim.selected]+" 做，排进个人待办")
	for food:String in sim.Pantry.RECIPES:
		var dish:Dictionary=sim.Pantry.RECIPES[food]
		var parts:=[]
		for ingredient in dish:parts.append(ingredient+"×"+str(dish[ingredient]))
		_line("做"+food,food,ui.task.bind("厨房","烹饪",5.,food,true),"  ".join(parts))

func _nearby()->void:
	if sim.days.purse.unlocked:
		_page("伙伴心情","伙伴","今天想做什么",true)
		_page("共同回忆","照片","两只的故事")
	var found:=false
	for j in 5:
		if j==sim.selected or not sim.nearby(j,sim.selected):continue
		if not found:_note("就在身边")
		found=true
		var row:HBoxContainer=ui.bar(ui.content)
		var b:=_line(sim.HEROES[j],"伙伴",ui.high_five.bind(j),"击掌",false,row)
		b.size_flags_stretch_ratio=1.45
		_line("送礼","礼物",ui.give.bind(j),"",false,row)
	if not found:_note("走近伙伴，就能击掌或送份礼物。")
	if sim.days.daily_home():_line("一起回家","木屋",ui.game.celebrate,"叫大家团聚")
	else:_line("平安夜","树灯",ui.game.celebrate,"一起回家")

func life(menu)->void:
	_start(menu)
	_tabs("life_tab",["今天","家务","餐桌","身边"])
	match life_tab:
		"今天":_today()
		"家务":_chores()
		"餐桌":_table()
		"身边":_nearby()

func home(menu)->void:
	_start(menu)
	_tabs("home_tab",["在家","出游","街坊"])
	match home_tab:
		"在家":
			var unread:int=sim.days.mail.unread(sim)
			var merchant:bool=sim.days.Mail.Travel.wednesday(sim.days.Diary.day(sim))
			var post_hint:="旅行商人到家" if merchant else "收信、订货"
			_page("家门信箱","来信","%d 件待拆"%unread if unread else post_hint,unread>0)
			if sim.days.Wall.available(sim):_page("客厅照片墙","照片","贴照片、摆小物")
			_page("家庭游戏","游戏","躲猫猫、拼照片")
			_page("小家音乐会","游戏","两只领奏，一起跟拍")
			_page("手工台","手作",sim.days.craft.home_hint(sim))
			if sim.actor().zone==1:
				var fresh:bool=sim.days.furniture.reading.new_story(sim)
				_page("家居布置","木屋","沙发上有新绘本" if fresh else "布置客厅、读绘本")
			elif sim.actor().zone==2 and sim.days.purse.unlocked:_page("家居布置","被子","窗帘与被套")
			else:_line("回客厅布置","木屋",ui.travel.bind("客厅"))
			if sim.days.Garden.near(sim.actor()):_page("后院菜园","菜园","照料蔬果")
			else:_line("去后院菜园","菜园",ui.travel.bind("后院菜园"))
			_page("共同回忆","照片","两只的故事")
			_line("玩小火车","列车",ui.task.bind("游戏室","玩小火车",5.),"二楼游戏室")
		"出游":
			if sim.days.river.active(sim):
				_line("去岸边钓鱼" if sim.days.river.caught.is_empty() else "看看鱼获","钓鱼",ui.river_menu.open.bind(ui,0),"河滨公园",true)
				_line("河畔野餐","便当",ui.river_menu.open.bind(ui,2),"带好便当")
				_line("去浅水湾","游泳",ui.river_menu.travel.bind(ui,"浅水湾"),"排到本队待办末尾" if sim.has_route(sim.team(sim.selected)) else "游泳、泼水")
			_line("去前院"+ui.game.yard.label(),"雪人",ui.game.yard.visit)
			_page("雪地寻脚印","雪人","问问路，猜猜是谁" if ui.game.tracks.active() else "从家门口分开走",ui.game.tracks.active())
			_line("拉铃祈愿","铃铛",ui.task.bind("听雪亭","拉铃",1.),"听雪亭")
			_line("一起泡温泉","温泉",ui.bath.bind(true),"后院")
		"街坊":
			_page("周末集市","买菜","周末 9 时到 17 时",true)
			_page("青岚常客","喝茶","喝茶、约客")
			_line("逛逛店铺","买菜",_shops,"街坊和夜市")
			_line("双鼓合奏","鼓",ui.travel.bind("双鼓舞台"),"电玩城二楼")
			_line("去抓娃娃","游戏",ui.travel.bind("抓娃娃"),"电玩城一楼")
	_line("回到生活","返回",ui.show_page.bind("生活"))

const CHARMS:=["餐点","蛋糕","绘本","鼓","菜园"]

func _toggle_auto()->void:
	var actor:Dictionary=sim.actor()
	actor.auto=not actor.auto
	ui.rebuild()

func _team_do(operation:Callable)->void:
	operation.call()
	ui.rebuild()

func _remember_team()->void:
	sim.saved_teams=sim.teams.duplicate(true)
	sim.say("记住现在的队形啦。")
	ui.rebuild()

func _party_line(members:Array)->String:
	var names:=PackedStringArray()
	for j in members:names.append(sim.HEROES[j])
	return "　".join(names)

func party(menu)->void:
	_start(menu)
	_tabs("team_tab",["同行","领队","队形"])
	var id:int=sim.selected
	var group:Array=sim.team(id)
	match team_tab:
		"同行":
			_line("自由活动",CHARMS[id],_toggle_auto,sim.HEROES[id]+("  ·  已开启" if sim.actor().auto else "  ·  未开启"),true)
			_note("开启后，独行的伙伴会自己找事做。")
			var actions:HBoxContainer=ui.bar(ui.content)
			_line("各自行动","出发",_team_do.bind(sim.choose_preset.bind(0)),"",false,actions)
			_line("五只集合","伙伴",_team_do.bind(sim.gather),"",false,actions)
			_note("和 "+sim.HEROES[id]+" 一起走　·　"+str(group.size())+" 只同行")
			for j in 5:
				if j==id:continue
				var same:=j in group
				_line(sim.HEROES[j],CHARMS[j],ui.team_change.bind(j,same),"同行中　·　离队" if same else "邀请入队")
		"领队":
			_note("点名字就能换它带队。各队的成员保持不变。")
			for j in 5:
				var companions:Array=sim.team(j)
				var word:="独自行动" if companions.size()==1 else "%d 只同行"%companions.size()
				if j==companions[0]:word+="　·　领队"
				_line(sim.HEROES[j],CHARMS[j],_team_do.bind(sim.lead.bind(j)),word,j==id)
			_line("单独行动","木屋",_team_do.bind(sim.detach.bind(id)),sim.HEROES[id])
		"队形":
			_note("现在的队伍")
			for companions:Array in sim.teams:_note(_party_line(companions))
			_line("记住编队","照片",_remember_team,"保存当前搭配",true)
			if not sim.saved_teams.is_empty():
				_line("恢复编队","返回",_team_do.bind(sim.choose_preset.bind(2)),"上一次记下的队形")
			_line("两双一单","伙伴",_team_do.bind(sim.choose_preset.bind(1)),"两对同行，一只独自玩")
			_line("各自行动","出发",_team_do.bind(sim.choose_preset.bind(0)))

func _choose_job(job:Dictionary)->void:
	picked_job={} if is_same(picked_job,job) else job
	ui.rebuild()

func _reorder(job:Dictionary,move:int)->void:
	# 行走中队首可能已完成，按任务本身定位，绝不按过期序号删除下一项。
	var tasks:Array=sim.actor().tasks
	for i in tasks.size():
		if is_same(job,tasks[i]):
			picked_job={}
			ui.shift_job(i,move)
			return
	ui.rebuild()

func _drop_jobs()->void:
	picked_job={}
	sim.clear(sim.selected)
	ui.rebuild()

func jobs(menu)->void:
	_start(menu)
	var tasks:Array=sim.actor().tasks
	if tasks.is_empty():
		_note("现在有空，想去哪里呢？")
		_line("选个地方","出发",ui.show_page.bind("出发"),"安排下一站",true)
		_line("在家玩","木屋",ui.show_page.bind("生活"),"看看今天")
		return
	_note("%s 的安排　　%d / 24　　点开一项可以调整"%[sim.HEROES[sim.selected],tasks.size()])
	var found:=false
	for i in tasks.size():
		var job:Dictionary=tasks[i]
		var chosen:=is_same(picked_job,job)
		var word:String=sim.Days.Ledger.caption(job.label)
		var b:=_line(word,"时光" if i==0 else "待办",_choose_job.bind(job),"现在" if i==0 else "%02d"%(i+1),chosen)
		b.tooltip_text=word
		if chosen:
			found=true
			if word.length()>12:_note(word)
			var options:HBoxContainer=ui.bar(ui.content)
			if i>0:ui.button(options,"上移",_reorder.bind(job,-1))
			if i+1<tasks.size():ui.button(options,"下移",_reorder.bind(job,1))
			ui.button(options,"删除",_reorder.bind(job,0))
	if not found:picked_job={}
	_line("清空个人待办","清洁",_drop_jobs,"只清 "+sim.HEROES[sim.selected]+" 的安排")

func _shops()->void:
	ui.show_page("出发")
	_select("area","店铺")

func _route_kind()->void:
	ui.append=not ui.append
	ui.rebuild()

func _route(spot:String,parent:Control=null)->void:
	_line(spot,ICONS.get(spot,"") if parent==null else "",ui.travel.bind(spot),SUMMARIES.get(spot,"") if parent==null else "",false,parent)

func _block(places:Array)->void:
	var row:HBoxContainer
	for i in places.size():
		if i%2==0:row=ui.bar(ui.content)
		_route(places[i],row)

func travel(menu)->void:
	_start(menu)
	_tabs("area",GROUPS)
	var mode:=_line("追加到待办末尾" if ui.append else "直接出发","出发",_route_kind,"切换出发方式",true)
	mode.tooltip_text="选择地点后追加到当前路线" if ui.append else "选择地点后直接出发"
	match area:
		"常去":
			for spot:String in FAMILIAR:_route(spot)
		"家里","街坊","游乐":
			var zones:Array=[1,2,3] if area=="家里" else ([0] if area=="街坊" else [4,5])
			for z:int in zones:
				_note(sim.AREAS[z])
				var section:=[]
				for spot:String in sim.Plan.PLACES:
					if sim.Plan.PLACES[spot][0]!=z or spot in River.PLACES:continue
					section.append(spot)
				_block(section)
		"河滨":
			for spot:String in River.PLACES:_route(spot)
		"店铺":
			_note("试衣间")
			var row:HBoxContainer=ui.bar(ui.content)
			for i in 2:_line(ui.game.fitting.PLACE[i],"",ui.game.fitting.visit.bind(i),"",false,row)
			_note("进店逛逛    ·    进门后点「出店」返回" if ui.phone else "进店逛逛    ·    进门后按 Enter 返回")
			for room in range(sim.Plan.Shops.FIRST,sim.AREAS.size()):
				if (room-sim.Plan.Shops.FIRST)%2==0:row=ui.bar(ui.content)
				var door:String=sim.AREAS[room]
				_line(door+(" · 露天" if room==sim.Plan.Shops.DINER else ""),"",ui.visit_shop.bind(room),"",false,row)
