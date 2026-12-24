extends RefCounted
## 手帐右页的信件和收藏。目录和点击行为仍由 life_menu 管理。
const Ledger=preload("res://snow_street/errands.gd")
const Sheets=preload("res://snow_street/journal_letters.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const Sim=preload("res://snow_street/life_state.gd")
const TINT:=[["fffaf0","ddc39c"],["edf6ee","b5d4c4"],["fff2ec","e2bba6"]]

static func words(ui,host:Control,text:String,pt:=17,ink:="475e54",strong:=false)->Label:
	var l:Label=ui.label(host,text,pt,ink)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if strong:l.add_theme_font_override("font",Folio.Marker)
	return l

static func centered(ui,message:String)->void:
	var l:=words(ui,ui.content,message,20,Folio.INK)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.y=47
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

static func letter(ui,number:int,key:String)->VBoxContainer:
	var colors:Array=TINT[number%3]
	var card:=Sheets.paper_card(ui.content,colors[0],colors[1],Vector4(13,11,16,12))
	var row:HBoxContainer=ui.bar(card)
	row.add_theme_constant_override("separation",14)
	Sheets.sticker(row,key,ui.phone)
	var body:=VBoxContainer.new()
	body.add_theme_constant_override("separation",5)
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	row.add_child(body)
	return body

static func visitors(ui)->void:
	var d=ui.sim.days
	if d.guest!="":ui.host_guest()
	if d.ledger.history.is_empty():
		Sheets.vignette(ui.content,"mail",ui.phone)
		centered(ui,"信箱里还是空的，去看看谁需要帮忙吧。")
		ui.button(ui.content,"去看街坊来信",ui.section.bind("委托"),true,20)
		return
	ui.header("收到过 %d 位街坊的回信    ·    见过就能邀请"%d.ledger.history.size())
	var index:=0
	for who in Sim.Days.REPLIES:
		var n:int=d.ledger.history.get(who,0)
		if n==0:continue
		var body:=letter(ui,index,who)
		index+=1
		words(ui,body,Ledger.name_of(who)+"   ·   帮忙 %d 次"%n,19,Folio.RED,true)
		words(ui,body,Sim.Days.REPLIES[who],18)
		if d.treats.has(who):
			words(ui,body,"招待 %d 次    ·    回礼是%s"%[d.treats[who],d.TASTES[who].gift],16)
		if d.guest!=who:
			ui.button(body,"邀请"+Ledger.name_of(who)+"来家里    ·    "+d.TASTES[who].dish,ui.invite_guest.bind(who))

static func errands(ui)->void:
	var sim=ui.sim
	var d=sim.days
	words(ui,ui.content,"交给 "+Sim.HEROES[sim.selected]+" 去做    ·    已帮忙 %d 次"%d.ledger.total)
	var number:=0
	for job in d.ledger.offers():
		var body:=letter(ui,number,job.who)
		number+=1
		var met:bool=d.ledger.history.get(job.who,0)>0
		var who:String=Ledger.name_of(job.who)+("  ·  老朋友" if met else "")
		var line:HBoxContainer=ui.bar(body)
		var title:=words(ui,line,who+"   /   "+job.place,19,Folio.RED,true)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui.label(line,"+¥"+str(job.pay),19,Folio.PINE).add_theme_font_override("font",Folio.Marker)
		var carrier:int=d.reserve(sim,job.token)
		var cost:="不花钱  ·  到达后自动帮忙"
		if job.item!="":
			var price:int=Sim.Pantry.PRICES[job.item]
			var held:bool=sim.bag.items(sim.selected).has(job.item) or sim.bag.items(5).has(job.item)
			cost="交出 "+job.item+" × 1" if held else "先去买"+job.item+" ¥%d    ·    净赚 ¥%d"%[price,job.pay-price]
		words(ui,body,cost if carrier<0 else Sim.HEROES[carrier]+" 已接下，可从个人待办取消",16)
		if carrier<0:ui.button(body,Ledger.caption(job.label),ui.claim.bind(job.token),job.item=="",17)
		else:ui.button(body,"去看 "+Sim.HEROES[carrier],ui.follow_order.bind(carrier))
	ui.button(ui.content,"花零钱  ·  家居和新衣",ui.section.bind("家居"))

static func home(ui)->void:
	var d=ui.sim.days
	ui.button(ui.content,"布置房间与玩偶",ui.show_page.bind("房间布置"),true,19)
	words(ui,ui.content,"冬日小铺    /    已收集 %d 件    ·    ¥ %d"%[d.ledger.owned.size(),ui.sim.bag.money])
	var index:=0
	for key in Sim.Days.USE:
		var action:Array=Sim.Days.USE[key]
		var body:=letter(ui,index,key)
		index+=1
		if key in d.ledger.owned:
			words(ui,body,Sim.Days.LABELS[key]+"   ·   "+action[0],19,Folio.PINE,true)
			var row:HBoxContainer=ui.bar(body)
			ui.button(row,"收起" if key in d.placed else "摆好",ui.place_item.bind(key))
			if key in d.placed:
				ui.button(row,action[1],ui.play_item.bind(key),true,16)
				var choices:Dictionary={"globe":["慢雪","旋雪","暴雪"],"tea":["向左","向前","向右"],"lamps":["高挂","低垂","斜挂"]}
				ui.button(row,choices[key][d.night.settings[key]]+" ↻",ui.cycle_setting.bind(key),false,16)
		else:
			words(ui,body,action[0]+"   ·   "+action[1],17)
			ui.button(body,Sim.Days.LABELS[key]+"     ¥ "+str(Sim.Days.Ledger.PRICES[key]),ui.buy_item.bind(key),true)
	words(ui,ui.content,"全家共用，收起来的物品可以再摆回去",16)
	var links:HBoxContainer=ui.bar(ui.content)
	ui.button(links,"去衣橱试试三套新搭配",ui.show_page.bind("衣橱"))
	ui.button(links,"去看街坊来信赚零钱",ui.section.bind("委托"))
