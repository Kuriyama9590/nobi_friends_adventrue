extends RefCounted
## 预览不从料理台取菜。合盖后只从实际饭盒读取摆位，避免显示已经拿走的一格。
const Skills=preload("res://snow_street/kitchen_practice.gd")
const Dish=preload("res://snow_street/kitchen_print.gd")
const Tray=preload("res://snow_street/kitchen_tray.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
var _extra:={}
var _page:=0
var _feedback:=""
var _move_from:=-1

var _pieces:={}

func _set_piece(k,slot:int,id:int,pick:=-1)->void:
	_pieces.erase(slot)
	var remaining:Array=k._book.plate_pieces(id)
	if remaining.is_empty():return
	if pick>=0:
		_pieces[slot]=pick
		return
	var order:=_preview(k)
	for other:int in _pieces:
		if order.get(other,-1)==id:remaining.erase(_pieces[other])
	if not remaining.is_empty():_pieces[slot]=remaining[0]

func _move_piece(source:int,destination:int)->void:
	if _pieces.has(source):
		_pieces[destination]=_pieces[source]
		_pieces.erase(source)

func _item(id:int,slot:int)->Dictionary:
	var row:={"id":id,"slot":slot}
	if _pieces.has(slot):row.piece=_pieces[slot]
	return row

func begin(k,pick:=-1)->void:
	_pieces.clear()
	_extra.clear()
	_move_from=-1
	_page=0
	_feedback=""
	k.slot=0
	k.box=_box_for(k,k.recipient,k.box)
	var occupied:=_existing(k)
	for n in 3:
		if not occupied.has(n):
			k.slot=n
			break
	_set_piece(k,k.slot,k.selected,pick)

# 伙伴已经带走的格子不能换盒。家里的留饭与随身盒相互独立。
func _box_for(k,who:int,kind:String)->String:
	if kind!="留饭":
		for parcel:Dictionary in k._book.packs:
			if parcel.who==who and parcel.box!="留饭":return parcel.box
	return kind

func _occupied(k,who:int,kind:String)->Dictionary:
	var taken:={}
	for item:Dictionary in k._book.packs:
		if item.who==who and item.box==kind:taken[item.slot]=item.id
	return taken

func _existing(k)->Dictionary:
	return _occupied(k,k.recipient,k.box)

func _preview(k)->Dictionary:
	var order:=_extra.duplicate()
	order[k.slot]=k.selected
	return order

func _choose(k,key:String,value:Variant)->void:
	var who:int=value if key=="recipient" else k.recipient
	var wanted:String=value if key=="box" else k.box
	var kind:=_box_for(k,who,wanted)
	var locked:=_occupied(k,who,kind)
	var order:=_preview(k)
	var name:String=k._sim.HEROES[who]
	_move_from=-1
	_page=0
	_feedback=""
	k.drawer=""
	if order.size()>1 and locked.size()+order.size()>3:
		_feedback="%s 的%s放不下这 %d 份。摆法留着，换个盒子试试吧。"%[name,kind,order.size()]
		k._refresh(true)
		return
	# 先保留不冲突的摆位。只有碰到已锁格时才挪动那份菜，哪怕是同一块蛋糕的两份。
	if locked.size()<3:
		for index:int in order:
			if not locked.has(index):continue
			for free in 3:
				if locked.has(free) or order.has(free):continue
				_move_piece(index,free)
				if index==k.slot:k.slot=free
				else:
					_extra[free]=order[index]
					_extra.erase(index)
				break
	k.recipient=who
	k.box=kind
	if wanted!=kind:_feedback=name+" 的"+kind+"里已经有菜了，先沿用这只盒子。"
	k._refresh(true)

func _move(k,index:int)->void:
	if index==k.slot or _existing(k).has(index):return
	_move_from=k.slot
	var prior:int=_pieces.get(k.slot,-1)
	_pieces.erase(k.slot)
	_move_piece(index,k.slot)
	if prior>=0:_pieces[index]=prior
	if _extra.has(index):
		_extra[k.slot]=_extra[index]
		_extra.erase(index)
	k.slot=index
	_feedback=""
	k._refresh()

func _free(k)->int:
	var taken:=_existing(k)
	for i in 3:
		if i!=k.slot and not taken.has(i) and not _extra.has(i):return i
	return -1

func _add(k,id:int)->void:
	var index:=_free(k)
	if index==-1 or k._book.left(id)<=_preview(k).values().count(id):
		_feedback="这份菜刚好分完了。"
	else:
		_extra[index]=id
		_set_piece(k,index,id)
		_feedback=""
	k.drawer=""
	_page=0
	k._refresh(true)

func _clear(k,index:int)->void:
	_pieces.erase(index)
	_extra.erase(index)
	_feedback=""
	_page=0
	k._refresh()

func _turn(k,n:int)->void:
	_page=n
	k._refresh()

func _suggest(k)->void:
	var ids:=_existing(k).values()+_preview(k).values()
	var picks:=Skills.propose(k._book,k._sim.selected,k.recipient,ids)
	for id:int in picks:
		var i:=_free(k)
		if i==-1:break
		_extra[i]=id
		_set_piece(k,i,id)
	_feedback="台上还没有别的菜，先去做一道吧。" if picks.is_empty() else "按口味和搭配挑好了。确认装盒前，还能换一换。"
	_page=0
	k.drawer=""
	k._refresh(true)

func commit(k)->void:
	var order:=[_item(k.selected,k.slot)]
	for i in 3:
		if _extra.has(i):order.append(_item(_extra[i],i))
	if k._book.pack_meal(k._sim,order,k.recipient,k.box):
		k._go("出锅","",true)
	else:
		_feedback=k._book.error
		k._refresh(true)

func _grid(k,taken:Dictionary,order:Dictionary)->void:
	var cursor:int=k.slot if taken.size()<3 else -1
	var box:=Tray.new()
	var pieces:=_pieces.merged(k._book.box_pieces(k.recipient,k.box),true)
	box.mount(k,k.box,order.merged(taken,true),taken,cursor,_move,pieces)
	if _move_from>=0 and k._ui.get("motion_off")==false:
		box.glide_from(_move_from)
	_move_from=-1

func _heading(k,title:String,subline:String)->void:
	var heading:Label=k._label(title,Folio.PINE,true)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var note:Label=k._label(subline,"865436")
	note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func show_packed(k)->bool:
	var items:={}
	for parcel:Dictionary in k._book.packs:
		if parcel.who==k.recipient and parcel.box==k.box:items[parcel.slot]=parcel.id
	if items.get(k.slot,-1)!=k.selected:return false
	var name:String=k._sim.HEROES[k.recipient]
	var title:=name+" 的"+str(k.box)
	var message:="装好啦！带去河边一起吃吧。"
	if k.box=="留饭":
		if k.recipient==k._sim.selected:message="给自己留好啦，想吃时到一楼开盒。"
		elif k._sim.people[k.recipient].zone in [1,2]:message="给 "+name+" 留好啦，等会儿就能吃。"
		else:message="留在家里，等 "+name+" 回来吃。"
	elif k.recipient!=k._sim.selected:message="装好啦！已经交给 "+name+" 了。"
	_heading(k,title,message)
	Tray.new().mount(k,k.box,items,{},-1,Callable(),k._book.box_pieces(k.recipient,k.box))
	k.Paper.gap(k._ui,8)
	k._button(k._ui.content,"去看饭盒",k._go.bind("饭盒"),true)
	k._link("回到"+k.Recipes.resolve(k._book.entries[k.selected].plan).dish,k._open_entry.bind(k.selected))
	return true

func _chooser(k,stock:Array)->void:
	var last:=maxi(0,(stock.size()-1)/4)
	_page=mini(_page,last)
	var free:=_free(k)
	if free<0:return
	k._label("下一份放在"+k.Book.SLOT_NAMES[free]+"，点格子能换位置。")
	for n in range(_page*4,mini(stock.size(),_page*4+4)):
		var id:int=stock[n]
		var entry:Dictionary=k._book.entries[id]
		var photo:=Dish.new()
		photo.setup(entry.plan,entry.cut,k._ui.phone,true)
		var left:int=k._book.left(id)-_preview(k).values().count(id)
		var word:String=entry.title if entry.title!="" else k.Recipes.resolve(entry.plan).dish
		var line:Button=k._ui.daily._line(word,"",_add.bind(k,id),"剩 %d 份"%left,false,null,photo)
		line.tooltip_text=k._caption(entry)
	var nav:HFlowContainer=k._flow()
	if _page>0:k._link("上一页",_turn.bind(k,_page-1),nav)
	k._link("先不加",k._fold.bind("加菜"),nav)
	if _page<last:k._link("下一页",_turn.bind(k,_page+1),nav)

func page(k)->void:
	var taken:=_existing(k)
	var order:=_preview(k)
	var who:String=k._sim.HEROES[k.recipient]
	var title:=who+" 的"+str(k.box)
	var word:="留在家里，想吃时到一楼开盒。" if k.box=="留饭" else "装给身边的伙伴，能带出去吃。"
	_heading(k,title,word)
	if _feedback!="":k._label(_feedback,Folio.RED)
	var nav:HFlowContainer=k._flow()
	k._link("换一位伙伴",k._fold.bind("送给"),nav)
	k._link("换饭盒或留饭",k._fold.bind("盒子"),nav)
	if k.drawer=="送给":
		var people:HFlowContainer=k._flow()
		for i in 5:k._button(people,k._sim.HEROES[i],_choose.bind(k,"recipient",i),k.recipient==i)
	if k.drawer=="盒子":
		var boxes:HFlowContainer=k._flow()
		for kind:String in k.Book.BOXES:k._button(boxes,kind,_choose.bind(k,"box",kind),k.box==kind)
	_grid(k,taken,order)
	if taken.size()==3:
		k._label("三格都装好啦。可以换一位伙伴，或去饭盒里取回原来的菜。")
		k._link("去看饭盒",k._go.bind("饭盒"))
		k._link("暂时不装",k._open_entry.bind(k.selected))
	else:
		var hint:String="点另一格换位置" if not _extra.is_empty() else "点空格换位置"
		if taken.size()==2:hint="另外两格已装好"
		var main:Dictionary=k._book.entries[k.selected]
		var words:String=main.title if main.title!="" else k._caption(main)
		# 格子下面已有原菜名。自取的长名字单独占一行，整句操作提示一起换行。
		var join:="\n" if words.length()>8 else "　·　"
		var status:Label=k._label(k.Book.SLOT_NAMES[k.slot]+"　"+words+join+hint)
		status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		if not _extra.is_empty():
			var remove:HFlowContainer=k._flow()
			for index in [1,0,2]:
				if not _extra.has(index):continue
				var choice:Dictionary=k._book.entries[_extra[index]]
				var dish:String=k.Recipes.resolve(choice.plan).dish
				k._link("取下"+k.Book.SLOT_NAMES[index]+"的"+dish,_clear.bind(k,index),remove)
		if _free(k)>=0:
			var stock:=Skills._stock(k._book,order.values())
			if not stock.is_empty():
				var add:HFlowContainer=k._flow()
				k._link("再装一道",k._fold.bind("加菜"),add)
				if Skills.learned(k._book,k._sim.selected).size()>=Skills.MIX_AFTER:
					k._link("帮我搭配",_suggest.bind(k),add)
				if k.drawer=="加菜":
					_chooser(k,stock)
					return
			else:k._label("料理台上多做一道，就能把它也放进来。")
		var action:="装好这一份" if _extra.is_empty() else "一起装好 %d 格"%order.size()
		# 横屏时取消和合盖留在同一行，不让取消只露出半行字。
		var buttons:HBoxContainer=k._ui.bar(k._ui.content)
		k._button(buttons,action,k._pack,true).size_flags_stretch_ratio=2.2
		k._link("暂时不装",k._open_entry.bind(k.selected),buttons)

func notes(k)->void:
	var who:int=k._sim.selected
	var learned:=Skills.learned(k._book,who)
	var name:String=k._sim.HEROES[who]
	k._label(name+" 做过 "+str(learned.size())+" 种菜",Folio.PINE,true)
	if learned.size()<Skills.MIX_AFTER:
		k._label("再做 %d 种新菜，就能帮忙配便当了。"%[Skills.MIX_AFTER-learned.size()])
	else:
		k._label(name+" 学会了配便当。装盒时点「帮我搭配」，会优先找收饭人喜欢的菜。")
	if not learned.is_empty():
		k._label("点开常做的菜，能找回上次的配比。")
	for dish:String in Skills.best(learned):
		var info:Dictionary=learned[dish]
		k._recipe_line(dish,"",k._open_entry.bind(info.id),"做过 %d 次"%info.count,k._book.entries[info.id].plan)
	k._label("独自掌勺或一起帮忙都算。给同一道菜改名、试吃、翻手记不会多记一次。")
	k._link("回到手记",k._go.bind("手记"))
