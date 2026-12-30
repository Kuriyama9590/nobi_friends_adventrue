extends RefCounted
const Puzzle=preload("res://snow_street/family_puzzle.gd")
const Board=preload("res://snow_street/family_puzzle_board.gd")
const Print=preload("res://snow_street/family_puzzle_print.gd")
const Album=preload("res://snow_street/album_view.gd")
var ui
var sim
var puzzle:Puzzle
var board:Board
var info:Label
var note:Label
var mode:="桌上"
var scene:=0
var photo:=""
var work:=-1
var count:=6
var _owner:=-1

func reset()->void:
	mode="桌上"
	scene=0
	photo=""
	work=-1
	count=6

# 跨页只选好画面，桌上的半幅仍要玩家点「换一幅」确认。
func from_diary(menu,id:String)->void:
	if not Puzzle.Diary._photo_id(id) or Puzzle.picture(menu.game.sim,id).is_empty():return
	_select(menu,0,id,-1)

func from_mail(menu,index:int)->void:
	var days=menu.game.sim.days
	if index not in range(Puzzle.Travel.TITLES.size()) or not Puzzle.Travel.collected(days.mail,index):return
	_select(menu,Puzzle.BASE_COUNT+index,"",-1)

func from_work(menu,index:int)->void:
	if menu.game.sim.days.craft.entry(index).is_empty():return
	_select(menu,0,"",index)

func _select(menu,index:int,id:String,art_id:int)->void:
	var days=menu.game.sim.days
	if days.games.active():
		menu.notice("先结束躲猫猫，桌上的拼图会等着你。")
		return
	if menu.page!="家庭游戏":menu.show_page("家庭游戏")
	menu.daily.game_tab="家庭拼图"
	_owner=days.puzzle.get_instance_id()
	photo=id
	scene=index
	work=art_id
	mode="选画"
	menu.rebuild()

func _line(text:String,icon:String,run:Callable,detail:="",main:=false,parent:Control=null)->Button:
	return ui.daily._line(text,icon,run,detail,main,parent)

func _go(where:String)->void:
	mode=where
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func _texture(id:String,art_id:=-1)->Texture2D:
	if art_id>=0:return ui.craft_menu.puzzle_copy(ui,art_id)
	if id=="" or not Puzzle.Diary._photo_id(id) or Puzzle.picture(sim,id).is_empty():return null
	return Album.cached_photo_texture(ui.game.photo_path(id))

func _card(index:int,texture:Texture2D,full:=false,snow_card:Dictionary={})->void:
	var frame:=Control.new()
	frame.clip_contents=true
	frame.custom_minimum_size.y=(364 if ui.phone else 269) if full else (246 if ui.phone else 175)
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var box:=AspectRatioContainer.new()
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.ratio=1.6
	box.custom_minimum_size.y=frame.custom_minimum_size.y
	ui.content.add_child(box)
	box.add_child(frame)
	Print.new().install(frame,index,texture,1,1,snow_card)

func _turn(by:int)->void:
	if work>=0:
		var entries:Array=sim.days.craft.entries
		var at:=entries.find_custom(func(item:Dictionary):return item.id==work)
		if at<0:at=-1 if by>=0 else 0
		work=int(entries[posmod(at+by,entries.size())].id) if not entries.is_empty() else -1
	elif photo=="":
		for step in Puzzle.SCENES.size():
			scene=posmod(scene+by,Puzzle.SCENES.size())
			if Puzzle.unlocked(sim.days.mail,scene):break
	else:
		var photos:Array=sim.days.photos
		if photos.is_empty():photo=""
		else:
			var at:=photos.find_custom(func(pic):return pic.id==photo)
			photo=photos[posmod(at+by,photos.size())].id
	ui.rebuild()

func _source()->void:
	work=-1
	if photo=="" and not sim.days.photos.is_empty():photo=sim.days.photos[0].id
	else:photo=""
	ui.rebuild()

func _art_source(kind:String)->void:
	if kind=="作品册" and work>=0:return
	if kind=="相册" and photo!="":return
	if kind=="雪景小画" and work<0 and photo=="":return
	photo=""
	work=-1
	scene=0
	if kind=="作品册" and not sim.days.craft.entries.is_empty():work=int(sim.days.craft.entries.back().id)
	if kind=="相册" and not sim.days.photos.is_empty():photo=sim.days.photos[0].id
	ui.rebuild()

func _change(level:int)->void:
	count=level
	ui.rebuild()

func _begin(replace:bool)->void:
	if (photo!="" or work>=0) and _texture(photo,work)==null:
		ui.notice("找不到这幅作品的底图，换一张试试。" if work>=0 else "这张留影不在这台设备上，换一张试试。")
		return
	if not replace and not puzzle.board.is_empty() and not puzzle.solved():
		_go("换画")
		return
	if not puzzle.start(sim,count,scene,photo,replace,work):
		ui.notice(puzzle.message)
		return
	_go("桌上")

func _pick()->void:
	if mode=="换画":
		ui.daily._note("桌上的《%s》还差 %d 块。换一幅会收走这一盘。"%[puzzle.title(sim),puzzle.size()-puzzle.placed()])
		_line("接着拼原来的","拼图",_go.bind("桌上"),"保留进度",true)
		_line("收走，换一幅","照片",_begin.bind(true),"%d 块"%count)
		return
	var art:=_texture(photo,work)
	var present:=(photo=="" and work<0) or art!=null
	var title:String=Puzzle.SCENES[scene] if photo=="" else Puzzle.picture(sim,photo)
	if work>=0:title=sim.days.craft.label(work,true)
	var lock:=Puzzle.available(sim)
	var has_works:bool=not sim.days.craft.entries.is_empty()
	if has_works:
		var sources:HBoxContainer=ui.bar(ui.content)
		ui.button(sources,"雪景小画",_art_source.bind("雪景小画"),work<0 and photo=="")
		if not sim.days.photos.is_empty():
			ui.button(sources,"相册",_art_source.bind("相册"),photo!="")
		ui.button(sources,"作品册",_art_source.bind("作品册"),work>=0)
	var snow_card:=Print.snow_portrait(sim,work)
	if present:_card(scene,art,false,snow_card)
	elif work>=0:ui.daily._note("这件手作的底图不在这台设备上。找回原照片，就可以拼啦。")
	else:ui.daily._note("这张照片在相册里有记录，这台设备上缺少原图。")
	var picker:HBoxContainer=ui.bar(ui.content)
	var single:bool=(work>=0 and sim.days.craft.entries.size()==1) or (photo!="" and sim.days.photos.size()==1)
	if not single:ui.button(picker,"上一张",_turn.bind(-1))
	var caption:Label=ui.label(picker,title,17,"315e53")
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	caption.size_flags_stretch_ratio=2.3
	caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.clip_text=true
	caption.tooltip_text=title
	if not single:ui.button(picker,"下一张",_turn.bind(1))
	var levels:HBoxContainer=ui.bar(ui.content)
	for n:int in Puzzle.SIZES:
		ui.button(levels,"6 块　随手拼" if n==6 else "12 块　慢慢拼",_change.bind(n),count==n)
	if lock!="":ui.daily._note(lock)
	var brief:=("%d 块"%count) if snow_card.is_empty() else ("雪人特写 · %d 块"%count)
	_line("摊开拼图","拼图",_begin.bind(false),brief,true).disabled=not present or lock!=""
	if not has_works:
		if not sim.days.photos.is_empty():_line("从相册挑一张" if photo=="" else "看看雪景小画","照片",_source)
		else:ui.daily._note("出去拍张照，就能把留影也做成拼图。")
	if not puzzle.board.is_empty():_line("回到桌上","返回",_go.bind("桌上"),puzzle.title(sim).left(10))
	if puzzle.clears!=[0,0]:ui.daily._note("拼好过　六块 %d 幅　·　十二块 %d 幅"%puzzle.clears)

func _progress()->String:
	return "%d / %d 块归位　·　换了 %d 次"%[puzzle.placed(),puzzle.size(),puzzle.board.moves]

func _tip()->String:
	if puzzle.board.has("work"):return "轻点两块交换位置，把同色的半枚纸扣拼成圆。"
	return "轻点两块交换位置，点同一块取消。"

func _exchange(a:int,b:int)->bool:
	if not _same_table():return false
	if not puzzle.swap(sim,a,b):
		ui.notice(puzzle.message)
		return false
	if puzzle.solved():
		_go("桌上")
		return true
	info.text=_progress()
	note.text=_tip()
	return true

func _same_table()->bool:
	return ui.page=="家庭游戏" and ui.daily.game_tab=="家庭拼图" and mode=="桌上" \
			and is_instance_valid(board) and board.is_inside_tree() and is_same(sim.days.puzzle,puzzle) \
			and is_same(sim,ui.game.sim) and board.order==puzzle.board.get("pieces",[])

func _peek()->void:
	if not _same_table():return
	if puzzle.peek(sim):_go("原图")
	else:ui.notice(puzzle.message)

func _ask()->void:
	if not _same_table():return
	var friends:=puzzle.helpers(sim)
	if friends.is_empty():
		ui.notice("等伙伴在身边歇下时再问问吧。")
		return
	var pair:=puzzle.hint(sim,friends[puzzle.board.hints%friends.size()],board.first)
	if pair.is_empty():
		ui.notice(puzzle.message)
		return
	board.hint(pair)
	note.text=puzzle.message

func _table()->void:
	var art_id:int=puzzle.board.get("work",-1)
	var art:=_texture(puzzle.board.photo,art_id)
	if (puzzle.board.photo!="" or art_id>=0) and art==null:
		var source:="这一幅用的是手作里的留影。" if art_id>=0 else "这一幅用的是相册留影。"
		ui.daily._note(source+"找回原照片后可以接着拼，拼图位置都还在。")
		_line("挑另一幅","照片",_go.bind("选画"))
		return
	var snow_card:=Print.snow_portrait(sim,art_id)
	if puzzle.solved() or mode=="原图":
		_card(puzzle.board.scene,art,true,snow_card)
		if puzzle.solved():
			ui.daily._note("拼好啦！《%s》　·　换了 %d 次"%[puzzle.title(sim),puzzle.board.moves])
			_line("再挑一幅","拼图",_go.bind("选画"),"看看别的画",true)
			_line("翻翻家庭日记","日记",ui.show_page.bind("家庭日记"))
		else:
			_line("接着拼","拼图",_go.bind("桌上"),_progress(),true)
		return
	var lock:=Puzzle.available(sim)
	if lock!="":
		ui.daily._note(lock+"　拼到的位置都留着。")
		_line("再试试","返回",_go.bind("桌上"))
		return
	info=ui.label(ui.content,_progress(),17,"316456")
	info.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	board=Board.new()
	board.install(ui.content,puzzle.board,art,_exchange,ui.phone,ui.motion_off,snow_card)
	note=ui.label(ui.content,_tip(),16,"735a48")
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var tools:HBoxContainer=ui.bar(ui.content)
	_line("看原图","照片",_peek,"",false,tools)
	_line("问问伙伴","说话",_ask,"",false,tools)
	_line("换一幅","拼图",_go.bind("选画"),"随时可以收起")

func page(menu)->void:
	ui=menu
	sim=ui.game.sim
	puzzle=sim.days.puzzle
	if puzzle.get_instance_id()!=_owner:
		_owner=puzzle.get_instance_id()
		reset()
	if puzzle.board.is_empty() or mode in ["选画","换画"]:_pick()
	else:_table()
