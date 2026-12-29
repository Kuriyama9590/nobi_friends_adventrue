extends RefCounted
## 衣橱只改已拥有的搭配。试穿沿用原先的角色预览，买下才记入账本。
const OUTFIT_ICONS:=["衣橱","礼物","铃铛","花草","雪人","喝茶","兔耳帽","来信","树灯","蛋糕"]

var ui
var sim
var game
var paper

func _start(menu)->void:
	ui=menu
	sim=menu.sim
	game=menu.game
	paper=menu.daily
	paper._start(menu)

func _line(title:String,symbol:String,action:Callable,detail:="",primary:=false,parent:Control=null)->Button:
	return paper._line(title,symbol,action,detail,primary,parent)

func _owned_title(which:int,id:int)->String:
	match which:
		12:return game.art.Wardrobe.Designs.title(22,id)
		11:return game.art.Wardrobe.Designs.title(21,id)
		10:return game.fitting.NAMES[id]
	return ui.Art.OUTFITS[which]

func _match_outfits()->void:
	var look:int=sim.actor().look
	var group:Array=sim.team(sim.selected)
	for member:int in group:
		if not sim.days.has_look(look,member):
			ui.notice("每只的冬装都不一样，等这一队都有了再一起穿吧。")
			return
	for member:int in group:sim.people[member].look=look
	sim.say("已给本队换装")
	ui.rebuild()

func _clear_preview()->void:
	ui.preview=-1
	ui.rebuild()

func _buy_bar()->void:
	var which:int=ui.preview
	var key:String=sim.Days.CLOTHES[which-7]
	var price:int=sim.Days.Ledger.PRICES[key]
	_line("买下"+ui.Art.OUTFITS[which],"买菜",ui.confirm_look.bind(key),"%d 枚萝卜币"%price,true)
	_line("取消试穿","返回",_clear_preview,"还没有扣款")

func _try(which:int)->void:
	ui.try_on(which)
	if ui.preview!=-1:ui.content.get_parent().scroll_vertical=0

func wardrobe(menu)->void:
	_start(menu)
	paper._tabs("dress_tab",["我的衣橱","试衣间"])
	var id:int=sim.selected
	var wearing:int=sim.actor().look
	var preview:bool=ui.preview>=7 and ui.preview<10
	if preview:_buy_bar()
	if paper.dress_tab=="试衣间":
		_line("卧室试衣间","衣橱",game.fitting.visit.bind(1),"回房照镜子",not preview)
		_line("去服装店","木屋",game.fitting.visit.bind(0),"口袋裁缝铺")
		var offers:=0
		for which in range(7,10):
			if sim.days.has_look(which,id):continue
			if offers==0:paper._note("挑一件先试穿，喜欢再买。　萝卜币 %d"%sim.bag.money)
			offers+=1
			var price:int=sim.Days.Ledger.PRICES[sim.Days.CLOTHES[which-7]]
			_line(ui.Art.OUTFITS[which],OUTFIT_ICONS[which],_try.bind(which),"试穿中" if ui.preview==which else "%d 枚"%price)
		if offers==0:paper._note("这批衣服都收进衣橱了。")
		return
	if not preview:
		paper._note("泡澡后会自动穿回这套衣服。")
		_line("全队同款","伙伴",_match_outfits,"穿上"+_owned_title(wearing,id))
	for which:int in [12,11,10]:
		if not sim.days.has_look(which,id):continue
		var kind:String={12:"日常",11:"平安夜",10:"专属冬装"}[which]
		var symbol:String={12:"衣橱",11:"树灯",10:"雪人"}[which]
		_line(kind,symbol,_try.bind(which),_owned_title(which,id),not preview and wearing==which)
	var row:HBoxContainer
	var count:=0
	for which in ui.Art.OUTFITS.size():
		if not sim.days.has_look(which,id):continue
		if count%2==0:row=ui.bar(ui.content)
		count+=1
		_line(ui.Art.OUTFITS[which],OUTFIT_ICONS[which],_try.bind(which),"",not preview and wearing==which,row)
	if count%2!=0:
		var spacer:=Control.new()
		spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
	if preview:return
	paper._note("全家搭配收藏")
	_line("记住全家","照片",ui.favorite.bind(true),"替换收藏" if sim.days.favorite.size()==5 else "收藏五只的搭配")
	if sim.days.favorite.size()==5:_line("穿回收藏","返回",ui.favorite.bind(false),"换回上次搭配")

func _pace(rate:float)->void:
	sim.pace=rate
	ui.rebuild()

func _set_hour(hour:int)->void:
	sim.minutes=hour*60.+(59. if hour==23 else 0.)
	ui.rebuild()

func _toggle_motion()->void:
	ui.motion_off=not ui.motion_off
	ui.rebuild()

func _clock()->void:
	var identity:String=game.stats.local_id if not game.stats.local_id.is_empty() else "玩家 ID"
	var long_name:=identity.length()>(7 if ui.phone else 9)
	var player:=_line("玩家 ID" if long_name else identity,"伙伴",game.welcome.open,game.stats.status(),true)
	if long_name:paper._note("当前玩家　"+identity)
	player.tooltip_text=identity+"　·　"+game.stats.status()
	if game.autosave.active:
		var saves:HBoxContainer=ui.bar(ui.content)
		_line("手动保存","日记",game.save_game,"",false,saves)
		_line("读手动存档","绘本",game.load_game.bind(true),"",false,saves).disabled=not FileAccess.file_exists(game.user_save)
		paper._note("游戏进度会自动保存在本机。" if game.autosave.error.is_empty() else game.autosave.error)
	paper._note("游戏时钟　·　不影响设备时间")
	var rates:HBoxContainer=ui.bar(ui.content)
	for rate:float in [0.,1.,2.,4.]:
		ui.button(rates,"暂停" if rate==0 else "%d×"%rate,_pace.bind(rate),sim.pace==rate)
	var times:HBoxContainer=ui.bar(ui.content)
	for hour:int in [9,18,21,23]:
		ui.button(times,"%02d:%02d"%[hour,59 if hour==23 else 0],_set_hour.bind(hour),false,16)
	_line("平安夜  ·  一起回家","树灯",game.celebrate,"重温团聚")

func _preferences()->void:
	_line("背景音乐","音乐",game.toggle_sound.bind(true),"开" if game.music.enabled else "关")
	_line("互动音效","铃铛",game.toggle_sound.bind(false),"开" if game.eve.audio else "关")
	_line("说话声","说话",game.toggle_chatter,"开" if game.chatter.enabled else "关")
	_line("界面动效","花草",_toggle_motion,"精简" if ui.motion_off else "柔和")
	if game.mobile_budget.active:
		_line("手机画面","雪人",game.mobile_budget.toggle.bind(game),"轻量" if game.mobile_budget.light else "标准")
		if not OS.has_feature("web"):
			_line("复制诊断记录","日记",game.mobile_budget.copy_trace.bind(game),"仅限本机")
			paper._note("出门卡顿时可切换轻量画面。诊断只记场景步骤、耗时与资源用量，不会自动发送。")
	_line("记住跟随镜头","照片",game.remember_view)
	_line("街景 / 斜俯视","出发",game.toggle_view,"" if ui.phone else "C")
	if ui.phone:
		paper._note("左下摇杆控制方向。右下并排两只圆键，点左边互动，按住右边跑步。")
		paper._note("想留张照片时，打开菜单点「拍照」。拍照会自动收起菜单。")
		paper._note("轻点空地走过去，拖动手指画路线。点伙伴换人，按住轻揉能摸摸它。")
		paper._note("点「俯看」看清周围，点「复位」回到跟随镜头。")
	else:
		_line("点地走动","待办",game.toggle_ground,("已开" if game.allow_ground else "已关")+"　G")
		paper._note("右拖转镜调俯角，左键上拖升高，滚轮拉近。按住 Shift 拖动画路线，按住右键滚轮升降。")
		paper._note("1–5 切人　Q / E 转镜　B 背包　H 隐藏\nZ / X 升降　V 俯看　Ctrl + S 存档")
		_line("切到自由看景","木屋",_free_view,"请先保存")

func _free_view()->void:
	ui.get_tree().change_scene_to_file("res://snow_street/street.tscn")

func clock(menu)->void:
	_start(menu)
	paper._tabs("clock_tab",["存档与时间","声音与操作","小记"])
	match paper.clock_tab:
		"存档与时间":_clock()
		"声音与操作":_preferences()
		"小记":
			paper._note("今天的小事")
			if sim.book.is_empty():paper._note("今天还没有写下什么。")
			for entry in sim.book:paper._note(sim.Days.Ledger.caption(entry))
