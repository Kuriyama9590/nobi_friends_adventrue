extends RefCounted
const Mail=preload("res://snow_street/family_mail.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const Night=preload("res://snow_street/family_overnight.gd")
const Travel=preload("res://snow_street/travel_post.gd")
const Print=preload("res://snow_street/family_puzzle_print.gd")
const Puzzle=preload("res://snow_street/family_puzzle.gd")
const Plate=preload("res://snow_street/kitchen_print.gd")
const SECTIONS:=["信袋","订货","纪念夹","旅商"]
const ROUTE:=3
var send_pack:Dictionary={}
var send_on:=0
var section:=0
var focus:=-1
var detail:=""
var tracking:=""
var account:=-1
var tab_day:=0
var reader:=-1
var revision:=0

class Letter extends Control:
	var opened:=false
	var package:=false
	func _draw()->void:
		var u:=size.y/48.
		draw_set_transform(Vector2.ZERO,0.,Vector2(u,u))
		var shadow:=Color("7d543237")
		var red:=Color("b54d43")
		var ink:=Color("42695a")
		if package:
			draw_rect(Rect2(6,13,49,29),shadow)
			draw_rect(Rect2(4,9,49,30),Color("cb9661"))
			draw_rect(Rect2(2,6,53,9),Color("e8ba7e"))
			draw_rect(Rect2(25,6,7,33),red)
			draw_line(Vector2(4,15),Vector2(53,15),shadow,2.)
			if not opened:
				for x in [21.,35.]:draw_arc(Vector2(x,6),5.,0.,TAU,16,red,2.,true)
			return
		var a:=[Vector2(4,8),Vector2(54,8),Vector2(54,39),Vector2(4,39)]
		draw_rect(Rect2(6,11,50,31),shadow)
		draw_rect(Rect2(4,8,50,31),Color("fff8dc"))
		draw_rect(Rect2(4,8,50,31),ink,false,1.5)
		for i in [0,1]:
			draw_line(a[i+2],Vector2(29,20),ink,1.25,true)
		var peak:=Vector2(29,1 if opened else 26)
		draw_colored_polygon(PackedVector2Array([a[0],a[1],peak]),Color("d9e8d6"))
		draw_polyline(PackedVector2Array([a[0],peak,a[1]]),ink,1.8,true)
		draw_circle(Vector2(29,25),5.,red if not opened else ink,true,-1.,true)

func _text(ui,words:String,tint:="385449",size:=17)->void:
	var field:Label=ui.label(ui.content,words,size,tint)
	field.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _turn(ui,tab:int,id:=-1)->void:
	send_pack={}
	send_on=0
	section=tab
	focus=id
	detail=""
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func _current(ui,version:int)->bool:
	return ui.page=="家门信箱" and version==revision and ui.sim.days.mail.get_instance_id()==account \
		and reader==ui.sim.selected and tab_day==Diary.day(ui.sim)

func _to_mailbox(ui,version:int)->void:
	if not _current(ui,version):return
	var sim=ui.sim
	if sim.meeting or sim.story>0.:
		detail="等大家忙完，再去玄关吧。"
		ui.rebuild()
		return
	if not sim.has_route(sim.team(sim.selected)):
		ui.travel("家门信箱")
		return
	if not sim.visit("家门信箱",true):
		detail=sim.message
		ui.rebuild()
		return
	ui.show_page("")
	sim.say("去玄关已排在本队待办末尾。")

func _do(ui,version:int,day:int,action:String,id:int,expected:=-1)->void:
	var sim=ui.sim
	var mail=sim.days.mail
	if not _current(ui,version) or day!=tab_day:return
	var ok:=false
	match action:
		"order":
			ok=mail.order(sim,id,expected)
			if ok:
				focus=-1
				section=0
		"open":ok=mail.open(sim,id)
		"reply","invite":ok=mail.respond(sim,id,1 if action=="invite" else 0)
		"pin":ok=mail.pin(sim,id)
	detail="" if ok else mail.error
	ui.rebuild()

func _entry(ui,row:Dictionary)->void:
	var line=ui.bar(ui.content)
	var pic:=Letter.new()
	pic.custom_minimum_size=Vector2(80.,60.) if ui.phone else Vector2(58.,48.)
	pic.mouse_filter=Control.MOUSE_FILTER_IGNORE
	pic.opened=row.opened
	pic.package=row.type in ["parcel","travel"]
	line.add_child(pic)
	var tag:="已收" if row.opened else "在路上" if row.date>=Diary.day(ui.sim) else "待拆"
	if row.reply>=0:tag="已回信"
	var title:=Mail.sender(ui.sim,row)+"    ·    "+tag
	ui.button(line,title,_turn.bind(ui,section,row.id),tag=="待拆")

func _read(ui,row:Dictionary)->void:
	var sim=ui.sim
	var name:=Mail.sender(sim,row)
	_text(ui,name,"7a4236",23)
	_text(ui,Diary.calendar(row.date)+" 寄出　·　"+Night.next_date(row.date)+" 送达","7e6754",15)
	var today:=Diary.day(sim)
	if row.opened:
		if row.type=="travel":_card(ui,row.sender)
		_text(ui,Mail.body(sim,row))
		if row.type=="buddy" and sim.days.craft.letter_note(row,Diary.day(sim)).x>=0:
			ui.daily._line("翻面看留言","手作",ui.craft_menu.from_letter.bind(ui,row.id),"那件手作的背面")
		_text(ui,"已收入冰箱    "+Mail.description(Mail.goods(sim,row)),"805741")
		if row.type=="travel":
			ui.daily._line("把这张拼起来","拼图",ui.games_menu.puzzles.from_mail.bind(ui,row.sender),"挑块数",true)
			_text(ui,"凭这张邮戳，周三订「"+Mail.PARCELS[row.sender][0]+"」省 2 枚萝卜币。")
		if row.type!="parcel":
			var actions=ui.bar(ui.content)
			ui.button(actions,"移出纪念夹" if row.favourite else "放进纪念夹",_do.bind(ui,revision,today,"pin",row.id))
			if row.type=="travel":
				ui.button(actions,"翻邮戳册",_turn.bind(ui,ROUTE))
			elif row.reply<0:
				ui.button(actions,"写回信",_do.bind(ui,revision,today,"reply",row.id),true)
				if row.type=="neighbour":ui.button(ui.content,"回信请"+name+"来吃饭",_do.bind(ui,revision,today,"invite",row.id))
			else:_text(ui,"回信写了「"+Mail.REPLY[row.reply]+"」。")
	elif row.date>=Diary.day(sim):
		_text(ui,"还在路上。等时钟走过午夜，或在「时光」里选「睡到明早」。小憩和调钟都不会快进到明天。" if sim.days.daily_home() else "还在路上。送达当天就能在玄关拆开。")
		if row.type in ["parcel","travel"]:_text(ui,Mail.description(Mail.goods(sim,row)))
	elif not Mail.near(sim):
		_text(ui,"已经送到家了。进门左手边的木信袋旁就能拆开。")
		ui.button(ui.content,"去玄关收件",_to_mailbox.bind(ui,revision),true)
	else:
		ui.button(ui.content,"拆开包裹" if row.type in ["parcel","travel"] else "拆信，收下心意",_do.bind(ui,revision,today,"open",row.id),true)
	ui.button(ui.content,"放回信袋",_turn.bind(ui,0))

func _shop(ui)->void:
	if not Night.tomorrow(ui.sim):
		_text(ui,"已到日历最后一天，无法安排次日送达。")
		return
	if focus>=0 and focus<Mail.PARCELS.size():
		var pack:Array=Mail.PARCELS[focus]
		_text(ui,pack[0],"874636",23)
		_text(ui,Mail.description(pack[1]))
		_text(ui,"订好后付清，%s 送到家。不拆包也不会过期。"%Night.next_date(Diary.day(ui.sim)))
		var price:int=ui.sim.days.mail.quote(ui.sim,focus)
		if price<Mail.price(focus):_text(ui,"带着旅行邮戳，今天这篮省 2 枚萝卜币。")
		ui.button(ui.content,"确认订购  %d 枚萝卜币"%price,_do.bind(ui,revision,Diary.day(ui.sim),"order",focus,price),true)
		ui.button(ui.content,"再看看别的",_turn.bind(ui,1))
		return
	_text(ui,"厨房备料    ·    萝卜币 %d 枚"%ui.sim.bag.money,"7b4936",19)
	_text(ui,"今天订货，%s 送到玄关。"%Night.next_date(Diary.day(ui.sim)))
	for n in Mail.PARCELS.size():
		var price:int=ui.sim.days.mail.quote(ui.sim,n)
		var word:="   ·   已省 2 枚" if price<Mail.price(n) else ""
		ui.button(ui.content,"%s     %d 枚%s"%[Mail.PARCELS[n][0],price,word],_turn.bind(ui,1,n))

func _card(ui,index:int)->void:
	var box:=AspectRatioContainer.new()
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.ratio=1.6
	box.custom_minimum_size.y=234 if ui.phone else 180
	ui.content.add_child(box)
	var frame:=Control.new()
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_child(frame)
	Print.new().install(frame,Puzzle.BASE_COUNT+index,null)

func open_route(ui)->void:
	ui.show_page("家门信箱")
	_turn(ui,ROUTE)

func _preview(ui,parcel:Dictionary,version:int)->void:
	if not _current(ui,version) or section!=ROUTE:return
	send_pack=parcel
	send_on=Diary.day(ui.sim)
	detail=""
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func _send(ui,index:int,parcel:Dictionary,day:int,version:int)->void:
	var mail=ui.sim.days.mail
	if not _current(ui,version) or section!=ROUTE or day!=send_on:return
	if not is_same(send_pack,parcel) or index!=focus or parcel.is_empty():return
	if Travel.send(ui.sim,mail,index,parcel,day):
		var row:=Travel.letter(mail,index)
		_turn(ui,0,row.id)
	else:
		send_pack={}
		detail=mail.error
		ui.rebuild()

func _schedule(ui,today:int)->void:
	var mail=ui.sim.days.mail
	if Travel.sent(mail,today):
		_text(ui,"今天的交换已经寄出，下一趟是下周三。")
	elif Travel.wednesday(today):
		_text(ui,"旅行商人今天在玄关，一家可换一次。")
	else:
		var visit:=Travel.next_visit(today)
		if visit>0:_text(ui,"下次到家　"+Diary.calendar(visit)+"　周三")

func _offer(ui,index:int)->void:
	var sim=ui.sim
	var book=sim.days.kitchen
	var today:=Diary.day(sim)
	_text(ui,"《"+Travel.TITLES[index]+"》和"+Mail.PARCELS[index][0],"874636",21)
	_text(ui,Mail.description(Mail.PARCELS[index][1]))
	_schedule(ui,today)
	if not Travel.available(sim.days.mail,today):
		_text(ui,"先备一份便当。下次见面时从随身盒里挑一格。")
	elif not Mail.near(sim):
		ui.daily._line("去玄关换物","来信",_to_mailbox.bind(ui,revision),"带上便当",true)
	else:
		var choices:Array=book.packs.filter(func(p):return p.who==sim.selected and p.box!="留饭")
		if choices.is_empty():
			_text(ui,"先在厨房做好一道菜，给自己装一格竹编盒或兔耳盒。家里的留饭不会被拿走。")
			ui.daily._line("去做便当","便当",ui.show_page.bind("家庭厨房"),"打开厨房",true)
		elif not send_pack.is_empty() and send_on==today and choices.any(func(p):return is_same(p,send_pack)):
			var entry:Dictionary=book.entries[send_pack.id]
			var name:String=Travel.Recipes.resolve(entry.plan).dish
			_text(ui,"用 "+sim.HEROES[sim.selected]+" 的"+send_pack.box+" · "+book.SLOT_NAMES[send_pack.slot]+"里的"+name+"交换。只取这一格，"+Night.next_date(today)+" 送达。")
			ui.daily._line("交给旅行商人","便当",_send.bind(ui,index,send_pack,today,revision),"确认换物",true)
			ui.button(ui.content,"换一格",_preview.bind(ui,{},revision))
		else:
			_text(ui,"从 "+sim.HEROES[sim.selected]+" 的便当里挑一格。")
			for parcel:Dictionary in choices:
				var plan:Dictionary=book.entries[parcel.id].plan
				var dish:=Plate.new()
				dish.setup(plan,false,ui.phone,true)
				ui.daily._line(Travel.Recipes.resolve(plan).dish,"",_preview.bind(ui,parcel,revision),book.SLOT_NAMES[parcel.slot],false,null,dish)
	ui.button(ui.content,"回到邮戳册",_turn.bind(ui,ROUTE))

func _travel(ui)->void:
	var mail=ui.sim.days.mail
	var today:=Diary.day(ui.sim)
	if focus in range(Travel.TITLES.size()) and Travel.letter(mail,focus).is_empty():
		_offer(ui,focus)
		return
	var count:=Travel.stamped(mail)
	_text(ui,"旅行商人的邮戳册　%d / %d"%[count,Travel.TITLES.size()],"874636",20)
	if count==Travel.TITLES.size():
		_text(ui,"邮戳收齐啦。每逢周三，订货里的六篮食材每篮省 2 枚萝卜币。")
		ui.daily._line("去订货","买菜",_turn.bind(ui,1),"看看今天的价钱")
	else:
		_schedule(ui,today)
		_text(ui,"一格便当换一篮食材和一张明信片。没赶上也没关系，下周还可以挑。")
	for index in Travel.TITLES.size():
		var row:=Travel.letter(mail,index)
		var note:String=Mail.PARCELS[index][0]
		var action:=_turn.bind(ui,ROUTE,index)
		if not row.is_empty():
			note="已盖邮戳" if row.opened else ("在路上" if today<=row.date else "待拆")
			action=_turn.bind(ui,0,row.id)
		ui.daily._line(Travel.TITLES[index],Travel.SYMBOLS[index],action,note)

func hud(ui)->void:
	if ui.page!="家门信箱":
		tracking=""
		return
	var next:=str([Mail.near(ui.sim),Diary.day(ui.sim),ui.sim.days.mail.get_instance_id(),ui.sim.days.mail.serial,ui.sim.bag.money,ui.sim.selected,ui.sim.days.kitchen.packs.size()])
	if tracking==next:return
	tracking=next
	ui.rebuild()

func page(ui)->void:
	revision+=1
	var sim=ui.sim
	var mail=sim.days.mail
	if account!=mail.get_instance_id() or reader!=sim.selected or tab_day!=Diary.day(sim):
		send_pack={}
		send_on=0
		reader=sim.selected
		tab_day=Diary.day(sim)
	if account!=mail.get_instance_id():
		account=mail.get_instance_id()
		section=0
		focus=-1
		detail=""
	ui.dress_page("824236")
	var tabs=ui.bar(ui.content)
	for n in SECTIONS.size():ui.button(tabs,SECTIONS[n],_turn.bind(ui,n),n==section)
	if detail!="":_text(ui,detail,"8f3832")
	if section==1:
		_shop(ui)
	elif section==ROUTE:
		_travel(ui)
	elif focus>=0 and not mail.find(focus).is_empty():
		_read(ui,mail.find(focus))
	else:
		var today:=Diary.day(sim)
		var rows:Array=mail.letters.filter(func(r):return section==0 or r.favourite)
		if rows.is_empty():
			_text(ui,"把喜欢的信装进来吧。" if section==2 else "木信袋里还空着。帮街坊一个忙，或和伙伴一起做点什么，明天再来看。")
		if section==0 and mail.unread(sim)>0 and not Mail.near(sim):
			ui.button(ui.content,"去玄关收件    ·    %d 件"%mail.unread(sim),_to_mailbox.bind(ui,revision),true)
		for state in 3:
			for row in rows:
				if (2 if row.opened else 1 if row.date>=today else 0)==state:_entry(ui,row)
	ui.button(ui.content,"回到小家",ui.show_page.bind("小家的日常"))
