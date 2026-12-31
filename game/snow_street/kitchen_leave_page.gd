extends RefCounted
## 装盒页只预览。沿用便当的格子和切块，确认时才交给厨房整盒扣留。
const Late=preload("res://snow_street/kitchen_homecoming.gd")
const DRAWER:="给晚归的你"
var _sender:=-1
var _who:=-1
var _place:=""
var _paper:=-1
var _choices:Array=[]
var _entries:Array=[]
var _receipt_revision:=-1
var _receipt_key:=-1
var _receipt_actor:=-1
var _receipt_screen:=""
var _receipt_eaten:=false
var _returned:Dictionary={}
var _placed_ms:=-1

func _order(k)->Array:
	var order:=[k.bento._item(k.selected,k.slot)]
	for i in 3:
		if k.bento._extra.has(i):order.append(k.bento._item(k.bento._extra[i],i))
	return order

func _current(k,revision:int,actor:int)->bool:
	return k.stock.current(k,revision) and k._sim.selected==actor

# 只在刚放好、打开或吃完的这一页，给镜头指明刚才那格。随翻页、换人和读档失效。
func receipt(k)->int:
	return _receipt_key if k.screen==_receipt_screen and _current(k,_receipt_revision,_receipt_actor) else -1

func just_ate(k)->bool:
	return _receipt_eaten and receipt(k)>=0

func _remember(k,who:int,slot:int,eaten:=false)->void:
	_placed_ms=-1
	_receipt_key=who*3+slot
	_receipt_actor=k._sim.selected
	_receipt_revision=k._pantry_revision
	_receipt_screen=k.screen
	_receipt_eaten=eaten
	_returned={}

func handoff(k)->Dictionary:
	if k.screen=="装盒" and k.drawer==DRAWER and _place!="" and _paper>=0 and _same_preview(k):
		return {"who":_who,"id":_choices[0].id}
	if receipt(k)>=0 and not _returned.is_empty():return _returned
	return {}

func _begin(k,revision:int,actor:int,who:int)->void:
	if not _current(k,revision,actor) or k.screen!="装盒" or k.box!="留饭" or who!=k.recipient:return
	_sender=actor
	_who=who
	_place=""
	_paper=-1
	_choices=_order(k)
	_entries=_choices.map(func(c):return k._book.entries[c.id])
	k.drawer=DRAWER
	k._refresh(true)

func _same_preview(k)->bool:
	if k.box!="留饭" or k.recipient!=_who or k._sim.selected!=_sender or _order(k)!=_choices:return false
	for i in _choices.size():
		var id:int=_choices[i].id
		if id>=k._book.entries.size() or not is_same(k._book.entries[id],_entries[i]):return false
	return true

func _choose(k,revision:int,place:String,paper:int)->void:
	if not _current(k,revision,_sender) or k.screen!="装盒" or k.drawer!=DRAWER:return
	if not _same_preview(k):return
	_place=place
	_paper=paper
	k._refresh()

func _commit(k,revision:int)->void:
	if not _current(k,revision,_sender) or k.screen!="装盒" or k.drawer!=DRAWER:return
	if not _same_preview(k) or _place=="" or _paper<0:return
	if k._book.pack_meal(k._sim,_choices,_who,"留饭",_place,_paper):
		k._go("饭盒",k._sim.message)
		_remember(k,_who,_choices[0].slot)
		_placed_ms=Time.get_ticks_msec()
	else:
		k.message=k._book.error
		k._refresh(true)

# 返回 false 时由原便当页继续画格子，旧的普通留饭仍可用。
func packing(k)->bool:
	var revision:int=k._pantry_revision
	if k.drawer!=DRAWER:
		if k.drawer=="" and k.box=="留饭" and k.recipient!=k._sim.selected and not Late.home(k._sim.people[k.recipient]):
			k._button(k._ui.content,"给晚归的你　·　选位置、写纸条",
				_begin.bind(k,revision,k._sim.selected,k.recipient),true)
		return false
	if not _same_preview(k) or Late.home(k._sim.people[_who]):
		k._label("伙伴或饭盒变了，回去重新选吧。")
	else:
		k._label("给 "+k._sim.HEROES[_who]+" 留饭",k.Folio.PINE,true)
		for c in _choices:
			k._label(k.Book.SLOT_NAMES[c.slot]+"　"+k._caption(k._book.entries[c.id]))
		var places:HFlowContainer=k._flow()
		for place:String in Late.PLACES:
			k._button(places,"放在"+place,_choose.bind(k,revision,place,_paper),_place==place)
		if _place=="冰箱":k._label("纸条贴在门上。回来后，到冰箱旁的台面开饭。")
		k._label("夹一张纸条")
		for i in Late.PAPERS.size():
			k._button(k._ui.content,Late.PAPERS[i],_choose.bind(k,revision,_place,i),_paper==i)
		if _place!="" and _paper>=0:
			k._button(k._ui.content,"把饭留在"+_place,_commit.bind(k,revision),true)
	k._link("返回装盒",k._fold.bind(DRAWER))
	return true

func _act(k,revision:int,actor:int,parcel:Dictionary,action:String)->void:
	if not _current(k,revision,actor) or k.screen not in ["饭盒",parcel.place]:return
	var index:int=k._book.packs.find_custom(func(p):return is_same(p,parcel))
	if index<0:return
	var ok:=false
	match action:
		"开盒":ok=k._book.open_leave(k._sim,parcel)
		"吃饭":ok=k._book.eat_pack(k._sim,index)
		"取回":ok=k._book.reclaim(k._sim,index)
	var entry:Dictionary=k._book.entries[parcel.id]
	var words:String=k._sim.message
	if action=="取回":
		words="%s 把留给 %s 的%s从%s收回料理台。"%[
			k._sim.HEROES[parcel.sender],k._sim.HEROES[parcel.who],k._caption(entry),parcel.place]
	elif action=="吃饭":
		words=Late.Words.eaten(k._sim,entry,parcel)
	if action=="开盒":words="" # 纸条随这一格显示一次，日记仍记录开盒。
	if ok and action=="取回":
		_remember(k,parcel.who,parcel.slot)
		_returned=parcel
		_receipt_revision+=1
	elif ok and action in ["开盒","吃饭"] and k.screen==parcel.place:
		# _go 同步重画，page 先递增页号再排按钮。让这一次的回执和取景共用同一页。
		_remember(k,parcel.who,parcel.slot,action=="吃饭")
		_receipt_revision+=1
	k._go(k.screen,words if ok else k._book.error)

# 背包只指路，饭盒页与实物页共享同一份本人操作。
func portion(k,parcel:Dictionary,portable:bool)->bool:
	if not parcel.has("place"):return false
	var sim=k._sim
	var row:Dictionary=k._book.homecoming._match(parcel)
	if row.is_empty():return true
	var title:String=k.Book.SLOT_NAMES[parcel.slot]+"　"+k._caption(k._book.entries[parcel.id])
	k._label("%s　·　%s 给 %s 留在%s"%[title,sim.HEROES[parcel.sender],sim.HEROES[parcel.who],parcel.place])
	if sim.selected not in [parcel.who,parcel.sender]:return true
	if sim.selected==parcel.sender or row.unsealed!=0:
		k._label("「"+Late.PAPERS[row.paper]+"」",k.Folio.PINE)
	if portable:return true
	var action:String
	var label:String
	if sim.selected==parcel.sender:
		if row.unsealed!=0:
			k._label(sim.HEROES[parcel.who]+" 已经打开了饭盒。")
			return true
		if not k._book.at_counter(sim) and not Late.near(sim,parcel.place):
			k._label("开盒前，能在厨房或"+parcel.place+"旁取回。")
			return true
		action="取回"
		label="取回这份饭"
	else:
		if not Late.near(sim,parcel.place):
			k._label("走到一楼的"+parcel.place+"旁看看吧。")
			return true
		action="开盒" if row.unsealed==0 else "吃饭"
		label="亲手打开饭盒" if row.unsealed==0 else "吃这一份"
	k._button(k._ui.content,label,_act.bind(k,k._pantry_revision,sim.selected,parcel,action),true)
	return true

func nearby(k,place:String)->void:
	if not Late.near(k._sim,place):return
	var first:=true
	for parcel:Dictionary in k._book.packs:
		if parcel.get("place","")==place and k._sim.selected in [parcel.who,parcel.sender]:
			if first and parcel.who==k._sim.selected and receipt(k)<0:
				var row:Dictionary=k._book.homecoming._match(parcel)
				if row.get("unsealed",-1)==0:
					k._label(k._sim.HEROES[parcel.who]+"　“"+Late.Words.FIND[parcel.who]+"”",k.Folio.PINE)
				first=false
			portion(k,parcel,false)
