extends RefCounted
## 日历按已有的纸页翻阅，不给没上线的日子留空白或补签提示。
const Diary=preload("res://snow_street/family_diary.gd")
const Search=preload("res://snow_street/family_diary_search.gd")
const Letters=preload("res://snow_street/journal_letters.gd")
const Album=preload("res://snow_street/album_view.gd")
const Kitchen=preload("res://snow_street/kitchen_book.gd")
const Plate=preload("res://snow_street/kitchen_print.gd")
const Cake=preload("res://snow_street/kitchen_cake.gd")
const Paper=preload("res://snow_street/kitchen_ui_paper.gd")
const Notes=preload("res://snow_street/family_craft_notes.gd")
var key:=0
var photo:=""
var choosing:=false
var browsing:=false
var search:=Search.new()
var found:=false
var origin:=0
var origin_photo:=""
var shelf:=0
var using_photo:=false
var replace_kind:=-1
var meal:=-1
var replace_draft:=false
var meal_scroll:=0
var leaf_scroll:=0
const PAGE_SIZE:=6

func reset()->void:
	key=0
	meal=-1
	leaf_scroll=0
	meal_scroll=0
	replace_draft=false
	photo=""
	choosing=false
	browsing=false
	search=Search.new()
	found=false
	origin=0
	origin_photo=""
	shelf=0
	using_photo=false
	replace_kind=-1

func _turn(ui,when:int,result:=false,id:="")->void:
	key=when
	meal=-1
	replace_draft=false
	photo=id
	found=result and (search.category!="全部" or search.people!=0)
	choosing=false
	browsing=false
	using_photo=false
	replace_kind=-1
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func _stick(ui,which:int)->void:
	if ui.sim.days.diary.decorate(key,which):
		choosing=false
		ui.rebuild()

func _pick(ui,id:String,cover:bool)->void:
	if cover and not ui.sim.days.diary.set_cover(key,id):return
	photo=id
	using_photo=false
	replace_kind=-1
	ui.rebuild()

func _browse(ui,what:String,which:int)->void:
	if not browsing and not found:
		origin=key
		origin_photo=photo
		search=Search.new()
	browsing=true
	found=false
	search.category=what
	shelf=maxi(0,which)
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func _person(ui,which:int)->void:
	if which<0:search.people=0
	else:search.people^=1<<which
	_browse(ui,search.category,0)

func _names(ui,bits:int)->String:
	var names:=PackedStringArray()
	for i in 5:
		if bits&(1<<i):names.append(ui.sim.HEROES[i])
	return "、".join(names)

func _index(ui)->void:
	ui.badge.text="翻翻家庭日记"
	var row=ui.bar(ui.content)
	for n in Search.TYPES.size():
		if n==3:row=ui.bar(ui.content)
		var kind:String=Search.TYPES[n]
		ui.button(row,kind,_browse.bind(ui,kind,0),search.category==kind)
	ui.daily._note("选几位伙伴，找他们一起做过的事。")
	row=ui.bar(ui.content)
	ui.button(row,"不限",_person.bind(ui,-1),search.people==0)
	for i in 5:
		if i==2:row=ui.bar(ui.content)
		ui.button(row,ui.sim.HEROES[i],_person.bind(ui,i),bool(search.people&(1<<i)))
	var matches:=search.find(ui.sim)
	var shown:=matches.keys()
	shown.sort()
	shown.reverse()
	var count:=shown.size()
	shelf=clampi(shelf,0,maxi(0,(count-1)/PAGE_SIZE))
	if count==0:ui.daily._note("还没有这样的日子。以后记下来了，就能在这里翻到。")
	for i in range(shelf*PAGE_SIZE,mini(count,(shelf+1)*PAGE_SIZE)):
		var date:int=shown[i]
		var view:Dictionary=matches[date]
		var caption:String
		var icon:="日记"
		if view.has("works"):
			caption="%d 件作品"%view.works.size()
			icon="手作"
		else:
			caption="" if view.lines.is_empty() else str(view.lines[-1].kind).left(5)
			if not view.photos.is_empty():
				caption+="　%d 张"%view.photos.size()
				icon="照片"
		var label:="%d.%02d.%02d"%[date/10000,date/100%100,date%100]
		ui.daily._line(label,icon,_turn.bind(ui,date,true),caption,date==key)
	if count>PAGE_SIZE:
		row=ui.bar(ui.content)
		ui.button(row,"更新",_browse.bind(ui,search.category,shelf-1)).disabled=shelf==0
		ui.label(row,"%d / %d"%[shelf+1,1+(count-1)/PAGE_SIZE],16,"38695d")
		ui.button(row,"更早",_browse.bind(ui,search.category,shelf+1)).disabled=(shelf+1)*PAGE_SIZE>=count
	ui.daily._line("回到原来那页","返回",_turn.bind(ui,origin,false,origin_photo))

func _open_work(ui,id:int,n:int)->void:
	if ui.page!="家庭日记" or not found or not ui.sim.days.purse.unlocked or ui.sim.days.tale.active():return
	if search.find(ui.sim,key).get(key,{}).get("works",{}).get(id,-1)!=n:return
	var craft=ui.sim.days.craft
	var event:Array=craft.entry(id).history[n]
	var note:=n if event[0]==craft.GIFT and key<Diary.day(ui.sim) else -1
	ui.craft_menu._bind(ui)
	ui.craft_menu._open_work(ui,Vector2i(id,note))

func _results(ui)->void:
	var row=ui.bar(ui.content)
	ui.button(row,"返回查找",_browse.bind(ui,search.category,shelf))
	ui.button(row,"看这天的日记",_turn.bind(ui,key,false,photo))
	var title:=search.category
	if search.people:title+="　"+_names(ui,search.people)
	ui.daily._note(title)
	var view:Dictionary=search.find(ui.sim,key).get(key,{})
	if view.is_empty():
		ui.daily._note("没有找到相符的记录。")
		return
	if view.has("works"):
		var craft=ui.sim.days.craft
		for id in view.works:
			var n:int=view.works[id]
			var event:Array=craft.entry(id).history[n]
			var text:String=ui.sim.HEROES[event[1]]+" "+event[0]
			if event[0]==craft.GIFT:text+=" "+ui.sim.HEROES[event[2]]
			ui.daily._line(craft.label(id,true),"手作",_open_work.bind(ui,id,n)).disabled=not ui.sim.days.purse.unlocked or ui.sim.days.tale.active()
			ui.daily._note(text)
		return
	_image(ui,view)
	if photo!="":
		if view.framed.has(photo):
			ui.daily._note("风景照" if view.framed[photo]==0 else "入镜　"+_names(ui,view.framed[photo]))
		ui.button(ui.content,"翻翻相册",_album.bind(ui))
	for line in view.lines:_entry(ui,line)

func _album(ui)->void:
	var index:int=ui.sim.days.photos.find_custom(func(pic):return pic.id==photo)
	if index>=0:ui.photo_ix=index
	ui.open_mail("留影")

func _tools(ui)->void:
	using_photo=not using_photo
	choosing=false
	replace_kind=-1
	meal=-1
	replace_draft=false
	ui.rebuild()

func _craft(ui,id:String,kind:int,confirm:=false)->void:
	var draft:Dictionary=ui.sim.days.craft.draft
	if photo!=id or id not in ui.sim.days.diary.pages.get(key,{}).get("photos",[]):return
	if not confirm and ((draft.photo!="" and draft.photo!=id) or (draft.kind!=kind and not draft.marks.is_empty())):
		replace_kind=kind
		ui.rebuild()
		return
	replace_kind=-1
	ui.craft_menu.from_diary(ui,id,kind)

func _use(ui)->void:
	ui.daily._line("收起做法" if using_photo else "用这张照片","照片",_tools.bind(ui),"拼图和手作" if not using_photo else "")
	if not using_photo:return
	if replace_kind>=0:
		ui.daily._note("手工台还有草稿。换上这张照片会保留笔迹和标题，也能撤销。")
		ui.daily._line("换到草稿上","手作",_craft.bind(ui,photo,replace_kind,true),"相框" if replace_kind else "明信片",true)
		ui.daily._line("保留原稿","返回",_tools.bind(ui))
		return
	ui.daily._line("拼成一幅画","拼图",ui.games_menu.puzzles.from_diary.bind(ui,photo),"挑块数")
	var row=ui.bar(ui.content)
	ui.daily._line("做明信片","来信",_craft.bind(ui,photo,0),"",false,row)
	ui.daily._line("做相框","手作",_craft.bind(ui,photo,1),"",false,row)

func _image(ui,leaf:Dictionary,wall_id:="")->void:
	if wall_id!="" and photo not in leaf.photos:
		# 索引已轮换时，不用当天封面顶替墙上那张。其余照片由玩家自己展开。
		if not leaf.photos.is_empty():
			ui.button(ui.content,"看当天的其他照片  ·  %d 张"%leaf.photos.size(),_pick.bind(ui,leaf.photos.front(),false))
		return
	if photo not in leaf.photos:
		photo=leaf.cover if leaf.cover in leaf.photos else ("" if leaf.photos.is_empty() else leaf.photos.front())
	if photo=="":return
	if wall_id!="":
		Letters.label(ui.content,ui,"墙上这张" if photo==wall_id else "当天的其他照片",17,"38695d",true)
	var texture:=Album.household_texture(ui.game,photo)
	if texture:
		var frame:=TextureRect.new()
		frame.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		frame.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.texture=texture
		frame.custom_minimum_size.y=252. if ui.phone else 205.
		frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ui.content.add_child(frame)
	else:
		Letters.label(ui.content,ui,"这台设备上还没有这张照片。",15,"826658")
	var n:int=leaf.photos.find(photo)
	var row=ui.bar(ui.content)
	if leaf.photos.size()>1:
		ui.button(row,"‹ 上一张",_pick.bind(ui,leaf.photos[n-1],false))
	if wall_id!="":
		var count:=Letters.label(row,ui,"%d / %d"%[n+1,leaf.photos.size()],16,"38695d")
		count.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	else:
		var tag:="封面" if photo==leaf.cover else "设为封面"
		var pick:Button=ui.button(row,"%s  %d / %d"%[tag,n+1,leaf.photos.size()],_pick.bind(ui,photo,true),true)
		pick.disabled=photo==leaf.cover
	if leaf.photos.size()>1:
		ui.button(row,"下一张 ›",_pick.bind(ui,leaf.photos[(n+1)%leaf.photos.size()],false))
	if wall_id=="" and texture and ui.sim.days.purse.unlocked and not ui.sim.days.tale.active():_use(ui)

func _flavor(ui,id:int)->void:
	var restore:=replace_draft and id==meal
	var fold:=id<0 and meal>=0
	if meal<0 and id>=0:leaf_scroll=ui.content.get_parent().scroll_vertical
	ui.content.get_parent().scroll_vertical=0
	meal=id
	replace_draft=false
	using_photo=false
	replace_kind=-1
	choosing=false
	ui.rebuild()
	if restore:ui.daily.restore_scroll("家庭日记",meal_scroll)
	elif fold:ui.daily.restore_scroll("家庭日记",leaf_scroll)

func _repeat(ui,id:int,confirm:=false)->void:
	if ui.page!="家庭日记" or id!=meal:return
	if ui.kitchen_menu.has_draft(ui.sim.days.kitchen) and not confirm:
		meal_scroll=ui.content.get_parent().scroll_vertical
		replace_draft=true
		ui.content.get_parent().scroll_vertical=0
		ui.rebuild()
		return
	if confirm and not replace_draft:return
	replace_draft=false
	ui.kitchen_menu.from_diary(ui,key,id,confirm)

func _confirm_recipe(ui)->void:
	var entry:Dictionary=ui.sim.days.kitchen.entries[meal]
	var name:String=entry.title if entry.title!="" else Kitchen.Recipes.resolve(entry.plan).dish
	var note:String=ui.kitchen_menu._amounts(Kitchen.Recipes.needs(entry.plan))
	Paper.new().note(ui,"成品","打算带回厨房",name,note,entry.plan)
	var previous:="饭盒还在摆盘。" if ui.kitchen_menu.screen=="装盒" else "厨房里还有一份草稿。"
	ui.daily._note(previous+"换配方会放弃这次未完成的安排。已做好的菜和装好的格子都保留。")
	var row=ui.bar(ui.content)
	ui.button(row,"保留原来的",_flavor.bind(ui,meal),true)
	ui.button(row,"换用这份配方",_repeat.bind(ui,meal,true))

func _meals(ui)->void:
	var book:Kitchen=ui.sim.days.kitchen
	var ids:=book.cooked_on(key)
	if ids.is_empty():return
	var index:=ids.find(meal)
	if index<0:
		var latest:Dictionary=book.entries[ids[0]]
		var dish:=Plate.new()
		dish.setup(latest.plan,latest.cut,ui.phone,true)
		var word:="今天的味道" if key==Diary.day(ui.sim) else "那天的味道"
		ui.daily._line(word,"",_flavor.bind(ui,ids[0]),"%d 份做法"%ids.size(),false,null,dish,79 if ui.phone else 65)
		return
	var row=ui.bar(ui.content)
	if ids.size()>1:
		ui.button(row,"‹ 上一道",_flavor.bind(ui,ids[maxi(0,index-1)])).disabled=index==0
	ui.button(row,"收起做法　%d / %d"%[index+1,ids.size()],_flavor.bind(ui,-1))
	if ids.size()>1:
		ui.button(row,"下一道 ›",_flavor.bind(ui,ids[mini(index+1,ids.size()-1)])).disabled=index==ids.size()-1
	var entry:Dictionary=book.entries[meal]
	var plan:Dictionary=entry.plan
	var result:=Kitchen.Recipes.resolve(plan)
	var chef:String=ui.sim.HEROES[entry.chef]
	if entry.helper>=0:chef+=" 和 "+ui.sim.HEROES[entry.helper]
	var title:String=result.dish if entry.title=="" else entry.title
	var note:String=plan.method+" / "+plan.finish+"\n"+ui.kitchen_menu._amounts(Kitchen.Recipes.needs(plan))
	if Kitchen.Recipes.cake_body(plan):
		Letters.label(ui.content,ui,chef+" 做的"+title,18,"38695d",true)
		var cake:=Cake.new()
		cake.setup(plan,entry.cut,ui.phone)
		ui.content.add_child(cake)
		Letters.label(ui.content,ui,note,16,"765235")
	else:
		Paper.new().note(ui,"成品",chef+" 做的",title,note,plan)
	if not entry.tasted.is_empty():
		var names:=PackedStringArray()
		for who:int in entry.tasted:names.append(ui.sim.HEROES[who])
		ui.daily._note("尝过这份的伙伴　"+"、".join(names))
	if ui.sim.days.tale.active() and not ui.sim.days.tale.away:return
	ui.daily._line("带回厨房试试","家庭厨房",_repeat.bind(ui,meal),"先看配方")

func _entry(ui,line:Dictionary,read_only:=false)->void:
	var row=ui.bar(ui.content)
	row.set_meta("diary_entry",line)
	row.add_theme_constant_override("separation",7)
	var time:String="%02d:%02d"%[line.time/60,line.time%60]
	ui.label(row,time,15,"897257")
	for i in line.who:
		var face:=Letters.face(row,i,40. if ui.phone else 30.)
		face.tooltip_text=ui.sim.HEROES[i]
	var link:=Vector2i(-1,-1)
	var snow:Array=[]
	if not read_only and ui.sim.days.purse.unlocked and not ui.sim.days.tale.active():
		if line.kind=="手工":link=ui.sim.days.craft.diary_note(line,key,Diary.day(ui.sim))
		elif line.kind=="玩雪":snow=ui.sim.days.diary.snowman(ui.sim,key,line)
	if link.x>=0 or not snow.is_empty():
		var note:="手工  ·  读留言" if link.y>=0 else "手工  ·  看原作"
		if not snow.is_empty():note="玩雪 · 盖章"
		var open:Button=ui.button(row,note,ui.craft_menu.from_entry.bind(ui,key,line),false,15)
		open.size_flags_horizontal=Control.SIZE_SHRINK_END
		open.custom_minimum_size.y=56. if ui.phone else 35.
		open.add_theme_color_override("font_color",Color("285f50"))
		open.add_theme_stylebox_override("normal",ui.style("e2edda",12))
		if snow.is_empty():
			open.tooltip_text=ui.sim.days.craft.label(link.x)
		else:
			var seal:=Notes.Seal.new()
			seal.mark={"motif":Notes.Craft.SNOW,"ink":0,"snow":snow}
			seal.mouse_filter=Control.MOUSE_FILTER_IGNORE
			open.add_child(seal)
			seal.anchor_bottom=1.
			seal.offset_right=66. if ui.phone else 44.
			for state in ["normal","hover","pressed"]:
				var box:=open.get_theme_stylebox(state).duplicate() as StyleBoxFlat
				box.content_margin_left=seal.offset_right
				open.add_theme_stylebox_override(state,box)
			open.tooltip_text="把这天的雪人带去手工台"
	else:
		var tag:=Letters.label(row,ui,line.kind,15,"a34946",true)
		tag.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var block:=MarginContainer.new()
	block.add_theme_constant_override("margin_left",80 if ui.phone else 54)
	block.add_theme_constant_override("margin_bottom",10)
	ui.content.add_child(block)
	Letters.label(block,ui,line.detail,17,"304e46")

# 从别处翻回日记时，只在第一次排好版后定位。玩家接着滚动或翻页不受影响。
func reveal(ui,line:Dictionary)->void:
	if line.is_empty() or not ui.is_inside_tree():return
	var revision:int=ui.album_layout
	await ui.get_tree().process_frame
	if not is_instance_valid(ui) or revision!=ui.album_layout or ui.page!="家庭日记":return
	for item:Control in ui.content.get_children():
		if is_same(item.get_meta("diary_entry",{}),line):
			ui.content.get_parent().scroll_vertical=maxi(0,roundi(item.position.y)-14)
			return

func page(ui)->void:
	var diary=ui.sim.days.diary
	if not ui.daily.trail.is_empty() and ui.daily.trail.back().has("wall_owner"):
		var source:Dictionary=ui.daily.trail.back()
		var wall=ui.sim.days.wall
		ui.daily._start(ui)
		ui.badge.text="家庭日记 · "+Diary.calendar(key).replace(" ","")
		if source.wall_owner!=wall.get_instance_id() or not diary.pages.has(key) \
				or wall.frames[source.wall_slot].get("id")!=source.wall_photo:return
		var book:Dictionary=diary.pages[key]
		_image(ui,book,source.wall_photo)
		var entries:=Diary.visible_lines(book)
		if not entries.is_empty():
			Letters.label(ui.content,ui,"全家这一天  ·  %d 件小事"%entries.size(),18,"38695d",true)
			for line in entries:_entry(ui,line,true)
		return
	var today:=Diary.day(ui.sim)
	var dates:Array=diary.dates()
	if today not in dates:
		dates.append(today)
		dates.sort()
		dates.reverse()
	if key not in dates:
		key=today
		found=false
	var index:=dates.find(key)
	ui.daily._start(ui)
	if browsing:
		_index(ui)
		return
	ui.badge.text="家庭日记   ·   "+Diary.calendar(key)
	if found:
		_results(ui)
		return
	# 横屏下照片和蛋糕可能占掉整页。确认时单独展现新配方与两个选择，取消回到刚才的位置。
	if replace_draft:
		var book:Kitchen=ui.sim.days.kitchen
		if meal in book.cooked_on(key) and ui.kitchen_menu.has_draft(book) and (not ui.sim.days.tale.active() or ui.sim.days.tale.away):
			_confirm_recipe(ui)
			return
		replace_draft=false
	# 展开时给这道菜一整页。照片、贴纸和当天琐事留在原页，收起做法后回到刚才读的位置。
	if meal>=0:
		if meal in ui.sim.days.kitchen.cooked_on(key):
			_meals(ui)
			return
		meal=-1
	var row=ui.bar(ui.content)
	ui.button(row,"‹ 前一页",_turn.bind(ui,dates[mini(index+1,dates.size()-1)])).disabled=index==dates.size()-1
	ui.button(row,"今天",_turn.bind(ui,today),key==today)
	ui.button(row,"后一页 ›",_turn.bind(ui,dates[maxi(index-1,0)])).disabled=index==0
	if not diary.pages.is_empty():ui.button(row,"找一天",_browse.bind(ui,"全部",0))
	if not diary.pages.has(key):
		var blank=ui.bar(ui.content)
		Letters.stamp(blank,1,Vector2(72,84))
		Letters.label(blank,ui,"今天的这一页还空着。拍一张照片，或者一起做点好吃的吧。",18,"406b5d")
		ui.button(ui.content,"翻翻相册",ui.open_mail.bind("留影"))
		return
	var leaf:Dictionary=diary.pages[key]
	var lines:=Diary.visible_lines(leaf)
	row=ui.bar(ui.content)
	if leaf.sticker!=0:
		var motif:=Motif.new()
		motif.n=leaf.sticker
		motif.custom_minimum_size=Vector2.ONE*(68. if ui.phone else 48.)
		motif.mouse_filter=Control.MOUSE_FILTER_IGNORE
		row.add_child(motif)
	Letters.label(row,ui,"%d 件小事　%d 张照片"%[lines.size(),leaf.photos.size()],16,"38695d",true)
	ui.button(row,"收起来" if choosing else ("贴张贴纸" if leaf.sticker==0 else "换张贴纸"),func():choosing=not choosing;using_photo=false;replace_kind=-1;ui.rebuild())
	if choosing:
		for i in Diary.STICKERS.size():
			if i%3==0:row=ui.bar(ui.content)
			ui.button(row,"取下" if i==0 else Diary.STICKERS[i],_stick.bind(ui,i),i==leaf.sticker)
	_meals(ui)
	_image(ui,leaf)
	for line in lines:_entry(ui,line)
	ui.button(ui.content,"翻翻相册",_album.bind(ui))

class Motif extends Control:
	var n:=0
	func _draw()->void:
		var c:=size*.5
		var r:=minf(c.x,c.y)
		draw_circle(c,r*.96,Color("f0dfc2"))
		draw_circle(c,r*.89,Color("fff8e6"))
		var green:=Color("417257")
		var red:=Color("ce5650")
		var width:=r*.105
		match n:
			1:
				for i in 6:
					var v:=Vector2.UP.rotated(i*TAU/6.)*r*.68
					var ice:=Color("659cb3")
					draw_line(c,c+v,ice,width,true)
					for side in [-1,1]:draw_line(c+v*.52,c+v*.52+v.rotated(.8*side)*.36,ice,width,true)
			2:
				var stem:=Vector2(.34,-.65)*r
				draw_line(c-stem,c+stem,Color("865f48"),width,true)
				for i in 5:
					var b:=c-stem*(.74-.32*i)
					for side in [-1,1]:draw_line(b,b+stem.rotated(.96*side)*.68,green,width*1.3,true)
				draw_circle(c+Vector2(.14,.17)*r,r*.16,red)
			3:
				for side in [-1,1]:draw_circle(c+Vector2(.277*side,-.2)*r,r*.36,red)
				draw_colored_polygon(PackedVector2Array([c+Vector2(-.596,-.016)*r,c+Vector2(.596,-.016)*r,c+Vector2(0,.64)*r]),red)
			4:
				var top:=c+Vector2(.17,-.25)*r
				for i in [-1,0,1]:draw_line(top,top+Vector2.UP.rotated(.45+i*.78)*r*.48,green,width*1.35,true)
				var carrot:=Color("e58643")
				draw_circle(top,r*.31,carrot)
				draw_colored_polygon(PackedVector2Array([top+Vector2(-.29,-.13)*r,top+Vector2(.28,.16)*r,c+Vector2(-.45,.61)*r]),carrot)
			5:
				var points:=PackedVector2Array()
				for i in 10:points.append(c+Vector2.UP.rotated(i*PI/5.+.16)*r*(.75 if i%2==0 else .37))
				draw_colored_polygon(points,Color("df9e2e"))
