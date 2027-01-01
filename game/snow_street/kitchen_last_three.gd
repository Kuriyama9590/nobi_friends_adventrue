extends RefCounted
## N01 冰箱里的最后三样。只读厨房库存，选择和预览不扣料，确认后接回现有备菜页。
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Pantry=preload("res://snow_street/pantry.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const Paper=preload("res://snow_street/kitchen_ui_paper.gd")
const Ingredients=preload("res://snow_street/kitchen_ingredients.gd")

const LINES := [
	"肚子才没叫，快挑好开火嘛。",
	"就剩这几位，慢慢挑，我打下手。",
	"冷气要跑光了，你早想好了吧？",
	"再对着冰箱发呆，我可偷拍了。",
	"这顿不能马虎，我陪你认真挑！",
]
const ACTIONS := [
	"Nobi 把食材往前排了排，又忍住没先拿。",
	"Bobo 把碟边擦干，往你这边推了推。",
	"Bibi 退开半步，把食材都照得清清楚楚。",
	"Banban 把相机挂回胸前，认真盯着食材。",
	"Yesbi 挺直身子守在冰箱边，等你拍板。",
]

var stage:=""
var partner:=-1
var offered:Array=[]
var picked:Array=[]
var notice:=""
var note:Dictionary={}
var _replace_plan:Dictionary={}
var _replace_dish:=""
var _replace_remaining:=""
var _scope:Dictionary={}

func opened(k)->void:
	_reset_flow()
	_ensure_scope(k)
	_revalidate_note(k)

func render_active(k)->bool:
	_ensure_scope(k)
	if stage=="":
		return false
	var revision:int=k._pantry_revision
	if stage=="replace":
		_render_replace(k,revision,_replace_snapshot(k))
	else:
		_render_choose(k,revision,_choose_snapshot(k))
	return true

func render_entry(k)->void:
	_ensure_scope(k)
	_revalidate_note(k)
	Paper.gap(k._ui,12)
	k._label("最后三样    ·    从现有库存里挑两样",Folio.PINE,true)
	if not note.is_empty():
		var item:String=str(note.get("item",""))
		var count:int=k._sim.bag.kitchen_stock(k._sim.selected,item)
		if count>0:
			_render_kept_note(k,item,count)
	if notice!="":
		k._label(notice,Folio.RED)
	var stock:=_available(k)
	if stock.size()<3:
		k._label(_short_prompt(stock.size()))
		return
	var idle:=_idle_partners(k)
	if idle.is_empty():
		k._label("身边暂时没有空闲伙伴，等谁忙完再一起挑。")
		return
	k._label("现有可用食材 %d 样，邀一位空闲伙伴挑出三样。"%stock.size())
	var row:Control=k._flow()
	var shown:=_entry_snapshot(k)
	for who:int in idle:
		k._button(row,"邀 %s 一起挑"%k._sim.HEROES[who],_invite.bind(
			k,k._pantry_revision,shown,who))

func _render_choose(k,revision:int,shown:Dictionary)->void:
	var s=k._sim
	var hero:String=s.HEROES[partner] if partner>=0 and partner<Pantry.CHARACTER_COUNT else "伙伴"
	k._label("%s 陪你挑冰箱里的最后几样"%hero,Folio.PINE,true)
	if partner>=0 and partner<LINES.size():
		k._label("「%s」"%LINES[partner],Folio.PINE,true)
		k._label(ACTIONS[partner])
	if notice!="":
		k._label(notice,Folio.RED)
	var stock:=_available(k)
	var count_text:String="三样" if offered.size()>=3 else "这两样"
	k._label("从%s里选两样。当前库存    %s    ·    选菜和预览不会扣食材。"%[
		count_text,_counts_text(k,offered)])
	for item_variant in offered:
		var item:String=str(item_variant)
		var count:int=int(stock.get(item,0))
		var chosen:bool=item in picked
		var suffix:String="已选" if chosen else ("库存用完" if count<=0 else "点选")
		var button:Button=k._button(k._ui.content,"%s    ×%d    ·    %s"%[item,count,suffix],
			_toggle.bind(k,revision,shown,item))
		Paper.stock_line(button,k._ui.phone,item,{},false,true,chosen)
		button.disabled=count<=0
	if picked.size()==1:
		k._label("已选 1 / 2    ·    %s。再点一样看看真实配方与份数。"%str(picked[0]))
	elif picked.size()==2:
		var remaining:=_remaining()
		var kept_count:int=int(stock.get(remaining,0)) if remaining!="" else 0
		if kept_count>0:
			_render_kept_note(k,remaining,kept_count)
		var previews:=_previews(k,str(picked[0]),str(picked[1]))
		if previews.is_empty():
			k._label("这两样没有只用它们就能做的现成菜谱。可以换搭配，或直接退出。",Folio.RED)
		else:
			for preview:Dictionary in previews:
				_render_preview(k,revision,shown,preview,remaining)
	else:
		k._label("点两样食材后再下结论；现在还没有动任何库存。")
	var actions:Control=k._flow()
	if not picked.is_empty():
		k._link("重选两样",_clear_picked.bind(k,revision,shown),actions)
	k._link("换一位伙伴",_another.bind(k,revision,shown),actions)
	k._link("先不做    ·    直接退出",_exit.bind(k,revision,shown),actions)
	k._link("返回厨房首页",_exit_home.bind(k,revision,shown),actions)

func _render_kept_note(k,item:String,count:int)->void:
	var phone:bool=k._ui.phone
	var paper:=PanelContainer.new()
	paper.name="LastThreePaperNote"
	paper.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	paper.mouse_filter=Control.MOUSE_FILTER_PASS
	var bg:=Folio.box("fcf0d8","e4cca5",13,16 if phone else 12,9 if phone else 7)
	bg.border_width_left=5
	bg.border_color=Color("dbba85")
	paper.add_theme_stylebox_override("panel",bg)
	k._ui.content.add_child(paper)
	var row:=HBoxContainer.new()
	row.name="Row"
	row.mouse_filter=Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation",8 if phone else 6)
	paper.add_child(row)
	var copy:=VBoxContainer.new()
	copy.name="Copy"
	copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	copy.alignment=BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation",3 if phone else 2)
	copy.mouse_filter=Control.MOUSE_FILTER_PASS
	row.add_child(copy)
	var title:Label=k._ui.label(copy,"留到下次 · %s ×%d"%[item,count],
		29 if phone else 22,Folio.PINE)
	title.name="Title"
	title.add_theme_font_override("font",Folio.Marker)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	title.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var line:Label=k._ui.label(copy,"还在冰箱里。读档后便条会收起。",
		22 if phone else 17,"694b37")
	line.name="Line"
	line.add_theme_font_override("font",Folio.RoundFace)
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var food:=Ingredients.new()
	food.name="LastThreeIngredient"
	food.icon_item=item
	food.mouse_filter=Control.MOUSE_FILTER_IGNORE
	food.custom_minimum_size=Vector2.ONE*(68. if phone else 50.)
	food.size_flags_horizontal=Control.SIZE_SHRINK_END
	food.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	row.add_child(food)

func _render_preview(k,revision:int,shown:Dictionary,preview:Dictionary,remaining:String)->void:
	var s=k._sim
	var plan:Dictionary=preview.plan
	var needs:Dictionary=preview.needs
	var missing:Dictionary=preview.missing
	var result:Dictionary=preview.result
	var dish:String=str(preview.dish)
	var portions:int=int(result.get("portions",1))
	var batches:int=int(preview.batches)
	var have:Dictionary={}
	for item in needs:
		have[item]=s.bag.kitchen_stock(s.selected,str(item))
	var body:String="需  "+k._amounts(needs)+"\n现有  "+k._amounts(have)
	if missing.is_empty():
		body+="\n本锅 %d 份，按当前库存可做 %d 锅（共 %d 份）。本次只备 1 锅。"%[
			portions,batches,batches*portions]
	else:
		body+="\n还缺 %s；可换搭配或直接退出，不会扣料。"%k._amounts(missing)
	var kind:String="汤锅" if str(plan.get("method",""))=="煮汤" else "成品"
	Paper.new().note(k._ui,kind,"现有可做" if missing.is_empty() else "食材不足",
		"%s    ·    本锅 %d 份"%[dish,portions],body,plan)
	if missing.is_empty():
		k._button(k._ui.content,"选这道    ·    %s    ·    去备菜"%dish,
			_choose_recipe.bind(k,revision,shown,plan.duplicate(true),dish,remaining),true)

func _render_replace(k,revision:int,shown:Dictionary)->void:
	var s=k._sim
	var hero:String=s.HEROES[partner] if partner>=0 and partner<Pantry.CHARACTER_COUNT else "伙伴"
	k._label("换成 %s 吗？"%_replace_dish,Folio.PINE,true)
	if notice!="":
		k._label(notice,Folio.RED)
	k._label("料理台上还有一份没做完的草稿。换菜只改接下来的配方；已经用掉的食材不会退回，确认下锅才会重新取料。")
	Paper.new().note(k._ui,"汤锅" if str(_replace_plan.get("method",""))=="煮汤" else "成品",
		"%s 看中的搭配"%hero,"%s    ·    本锅 %d 份"%[
			_replace_dish,int(_preview_portions(_replace_plan))],
		"需  "+k._amounts(Recipes.needs(_replace_plan)),_replace_plan)
	var row:Control=k._flow()
	k._button(row,"换成这份    ·    去备菜",_confirm_replace.bind(k,revision,shown),true)
	k._link("先不换    ·    回到三选二",_cancel_replace.bind(k,revision,shown),row)
	k._link("先不做    ·    直接退出",_exit.bind(k,revision,shown),row)

func _invite(k,revision:int,shown:Dictionary,who:int)->void:
	if not _context(k,revision):
		return
	if shown!=_entry_snapshot(k) or not k.stock._available(k,who) or _available(k).size()<3:
		notice="伙伴或库存有变化，重新看了看冰箱；没有拿动食材。"
		if _available(k).size()<3:
			notice=_short_prompt(_available(k).size())
		elif not k.stock._available(k,who):
			notice="伙伴刚去忙了；这次没有开始，也没扣料。"
		k._refresh(true)
		return
	partner=who
	offered=_offer(k,who)
	picked.clear()
	notice=""
	stage="choose"
	k._refresh(true)

func _toggle(k,revision:int,shown:Dictionary,item:String)->void:
	if not _context(k,revision):
		return
	if shown!=_choose_snapshot(k):
		_recover(k,"库存或伙伴状态变了，已经重新核对；没有扣料。")
		return
	if not k.stock._available(k,partner):
		_reset_flow()
		notice="伙伴刚去忙了，这次没有选成，也没有动食材。"
		k._refresh(true)
		return
	var stock:=_available(k)
	if not offered.has(item) or int(stock.get(item,0))<=0:
		_recover(k,"这一样已经没有库存，重新核对了候选；没有扣料。")
		return
	if item in picked:
		picked.erase(item)
		notice=""
	elif picked.size()<2:
		picked.append(item)
		notice=""
	else:
		notice="已经选好两样，先点掉一样再换搭配。"
	k._refresh()

func _clear_picked(k,revision:int,shown:Dictionary)->void:
	if not _context(k,revision):
		return
	if shown!=_choose_snapshot(k):
		_recover(k,"库存或伙伴状态变了，已经重新核对；没有扣料。")
		return
	picked.clear()
	notice=""
	k._refresh()

func _another(k,revision:int,shown:Dictionary)->void:
	if not _context(k,revision):
		return
	if shown!=_choose_snapshot(k):
		_recover(k,"库存或伙伴状态变了，已经重新核对；没有扣料。")
		return
	_reset_flow()
	k._refresh(true)

func _exit(k,revision:int,shown:Dictionary)->void:
	if not _context(k,revision):
		return
	if stage=="choose" and shown!=_choose_snapshot(k):
		_reset_flow()
		k._go("冰箱","库存或伙伴状态变了，这次没有扣料。")
		return
	if stage=="replace" and shown!=_replace_snapshot(k):
		_reset_flow()
		k._go("冰箱","库存或伙伴状态变了，这次没有扣料。")
		return
	_reset_flow()
	k._go("冰箱")

func _exit_home(k,revision:int,shown:Dictionary)->void:
	if not _context(k,revision):
		return
	if stage=="choose" and shown!=_choose_snapshot(k):
		_reset_flow()
		k._go("首页","库存或伙伴状态变了，这次没有扣料。")
		return
	if stage=="replace" and shown!=_replace_snapshot(k):
		_reset_flow()
		k._go("首页","库存或伙伴状态变了，这次没有扣料。")
		return
	_reset_flow()
	k._go("首页")

func _choose_recipe(k,revision:int,shown:Dictionary,plan:Dictionary,dish:String,remaining:String)->void:
	if not _context(k,revision):
		return
	if shown!=_choose_snapshot(k) or picked.size()!=2 or not Recipes.valid(plan):
		_recover(k,"库存或伙伴状态变了，先核对配方；没有扣料。")
		return
	if not k.stock._available(k,partner):
		_reset_flow()
		notice="伙伴刚去忙了，这次没有开始备菜，也没有扣料。"
		k._refresh(true)
		return
	var needs:=Recipes.needs(plan)
	if needs.size()!=2 or not needs.has(str(picked[0])) or not needs.has(str(picked[1])):
		_recover(k,"这两样与当前配方对不上了，请重新核对；没有扣料。")
		return
	var missing:Dictionary=k._short(needs)
	if not missing.is_empty():
		_recover(k,"食材刚好不够，还缺 "+k._amounts(missing)+"；没有扣料。")
		return
	if k.pending or k.baked>=0 or k.stock.resume!="":
		_replace_plan=plan.duplicate(true)
		_replace_dish=dish
		_replace_remaining=remaining
		stage="replace"
		notice=""
		k._refresh(true)
		return
	_finish_choice(k,plan,dish,remaining)

func _confirm_replace(k,revision:int,shown:Dictionary)->void:
	if not _context(k,revision):
		return
	if shown!=_replace_snapshot(k) or _replace_plan.is_empty():
		_recover(k,"料理台或库存有变化，先重新核对；没有扣料。")
		return
	if not k.stock._available(k,partner):
		_reset_flow()
		notice="伙伴刚去忙了，这次没有换菜，也没有动食材。"
		k._refresh(true)
		return
	var missing:Dictionary=k._short(Recipes.needs(_replace_plan))
	if not missing.is_empty():
		_recover(k,"食材刚好不够，还缺 "+k._amounts(missing)+"；没有扣料。")
		return
	_finish_choice(k,_replace_plan.duplicate(true),_replace_dish,_replace_remaining)

func _cancel_replace(k,revision:int,shown:Dictionary)->void:
	if not _context(k,revision):
		return
	if shown!=_replace_snapshot(k):
		_recover(k,"库存或伙伴状态变了，已经重新核对；没有扣料。")
		return
	stage="choose"
	_replace_plan={}
	_replace_dish=""
	_replace_remaining=""
	notice=""
	k._refresh(true)

func _finish_choice(k,plan:Dictionary,dish:String,remaining:String)->void:
	var who:=partner
	var pair:=picked.duplicate()
	var kept:Dictionary={}
	if remaining!="" and k._sim.bag.kitchen_stock(k._sim.selected,remaining)>0:
		kept={"item":remaining,"who":who,"dish":dish,"pair":pair}
	note=kept
	_reset_flow()
	k._open_plan(plan)

func _recover(k,words:String)->void:
	notice=words
	var stock:=_available(k)
	if stock.size()<3:
		_reset_flow()
		notice=_short_prompt(stock.size())
		k._refresh(true)
		return
	if partner<0 or partner>=Pantry.CHARACTER_COUNT or not k.stock._available(k,partner):
		_reset_flow()
		notice=words
		k._refresh(true)
		return
	if stage=="replace" and not (k.pending or k.baked>=0 or k.stock.resume!=""):
		stage="choose"
		_replace_plan={}
		_replace_dish=""
		_replace_remaining=""
	var invalid:=false
	for item in offered:
		if int(stock.get(str(item),0))<=0:
			invalid=true
			break
	if invalid or offered.is_empty():
		offered=_offer(k,partner)
	var kept:Array=[]
	for item in picked:
		if item in offered and stock.has(item):
			kept.append(item)
	picked=kept.slice(0,mini(2,kept.size()))
	k._refresh(true)

func _offer(k,who:int)->Array:
	var candidates:Array=[]
	var stock:=_available(k)
	for item in Recipes.MATERIALS:
		if stock.has(item):
			candidates.append(item)
	if candidates.size()<=3:
		return candidates
	var weights:=_pair_weights(k)
	var favorite:Array=[]
	var favorite_id:int=int(k._book.favorites.get(who,-1))
	if favorite_id>=0 and favorite_id<k._book.entries.size():
		var favorite_plan:Dictionary=k._book.entries[favorite_id].plan
		for item in candidates:
			if favorite_plan.get("items",{}).has(item):
				favorite.append(item)
	var start:=_day_seed(k)+who*5
	var rotated:Array=[]
	for offset in candidates.size():
		var item=candidates[(start+offset)%candidates.size()]
		if favorite.has(item):
			rotated.push_front(item)
		else:
			rotated.append(item)
	var basket:Array=[]
	var note_item:String=str(note.get("item",""))
	if note_item!="" and rotated.has(note_item):
		basket.append(note_item)
	elif not favorite.is_empty():
		basket.append(favorite[0])
	while basket.size()<3:
		var best:=""
		var best_score:=-1000000
		for index in rotated.size():
			var item:String=str(rotated[index])
			if item in basket:
				continue
			var score:int=0
			if basket.is_empty():
				for other in rotated:
					if str(other)!=item:
						score+=int(weights.get(_pair_key(item,str(other)),0))
			else:
				for previous in basket:
					score+=int(weights.get(_pair_key(item,str(previous)),0))
			if favorite.has(item):
				score+=2
			score=score*100-index
			if score>best_score:
				best_score=score
				best=item
		if best=="":
			break
		basket.append(best)
	return basket

func _pair_weights(k)->Dictionary:
	var weights:Dictionary={}
	for dish in Recipes.MENU:
		var plan:Dictionary=Recipes.recipe(dish)
		var needs:Dictionary=Recipes.needs(plan)
		if needs.size()!=2:
			continue
		var keys:Array=needs.keys()
		var key:=_pair_key(str(keys[0]),str(keys[1]))
		var ready:int=3 if k._short(needs).is_empty() else 1
		weights[key]=int(weights.get(key,0))+ready
	return weights

func _pair_key(a:String,b:String)->String:
	return a+"\u0001"+b if a<b else b+"\u0001"+a

func _previews(k,a:String,b:String)->Array:
	var out:Array=[]
	var order:=0
	for dish in Recipes.MENU:
		var plan:Dictionary=Recipes.recipe(dish)
		var needs:Dictionary=Recipes.needs(plan)
		if needs.size()!=2 or not needs.has(a) or not needs.has(b):
			continue
		var result:Dictionary=Recipes.resolve(plan)
		if result.is_empty():
			continue
		var missing:Dictionary=k._short(needs)
		out.append({"dish":str(result.get("dish",dish)),"plan":plan,"result":result,
			"needs":needs,"missing":missing,"batches":_batches(k,needs),"order":order})
		order+=1
	out.sort_custom(_preview_order)
	return out

func _preview_order(left:Dictionary,right:Dictionary)->bool:
	var left_ready:bool=left.missing.is_empty()
	var right_ready:bool=right.missing.is_empty()
	if left_ready!=right_ready:
		return left_ready
	if int(left.batches)!=int(right.batches):
		return int(left.batches)>int(right.batches)
	return int(left.order)<int(right.order)

func _batches(k,needs:Dictionary)->int:
	var best:=2147483647
	for item in needs:
		var need:int=int(needs[item])
		if need<=0:
			return 0
		var have:int=k._sim.bag.kitchen_stock(k._sim.selected,str(item))
		best=mini(best,int(have/need))
	return 0 if best==2147483647 else best

func _preview_portions(plan:Dictionary)->int:
	var result:=Recipes.resolve(plan)
	return int(result.get("portions",1))

func _available(k)->Dictionary:
	var out:Dictionary={}
	for item in Recipes.MATERIALS:
		var count:int=k._sim.bag.kitchen_stock(k._sim.selected,item)
		if count>0:
			out[item]=count
	return out

func _idle_partners(k)->Array:
	var ids:Array=[]
	for who in Pantry.CHARACTER_COUNT:
		if k.stock._available(k,who):
			ids.append(who)
	return ids

func _counts_text(k,items:Array)->String:
	var pieces:=PackedStringArray()
	for item in items:
		var name:=str(item)
		pieces.append("%s ×%d"%[name,k._sim.bag.kitchen_stock(k._sim.selected,name)])
	return "、".join(pieces)

func _remaining()->String:
	if offered.size()<=2 or picked.size()!=2:
		return ""
	for item in offered:
		if item not in picked:
			return str(item)
	return ""

func _day_seed(k)->int:
	var s=k._sim
	return absi(s.year+s.month*31+s.date*7+s.selected*11)

func _revalidate_note(k)->void:
	if note.is_empty():
		return
	var item:String=str(note.get("item",""))
	if item=="" or k._sim.bag.kitchen_stock(k._sim.selected,item)<=0:
		note={}

func _context(k,revision:int)->bool:
	return k.screen=="冰箱" and revision==k._pantry_revision \
		and k._ui.page=="家庭厨房" and k._ui.accessible(Pantry.FRIDGE_BOX) \
		and _same_scope(k) and is_same(k._sim,k._ui.game.sim) \
		and is_same(k._book,k._sim.days.kitchen) \
		and is_same(k.stock.last_three,self)

func _scope_now(k)->Dictionary:
	return {"selected":k._sim.selected,"days":k._sim.days.get_instance_id(),
		"kitchen":k._sim.days.kitchen.get_instance_id(),"bag":k._sim.bag.get_instance_id()}

func _ensure_scope(k)->bool:
	var current:=_scope_now(k)
	if _scope.is_empty():
		_scope=current
		return true
	if _scope==current:
		return true
	_reset_flow()
	note={}
	_scope=current
	return false

func _same_scope(k)->bool:
	return not _scope.is_empty() and _scope==_scope_now(k)

func _short_prompt(count:int)->String:
	if count<=0:
		return "冰箱里现在没有可用食材。先用普通厨房入口准备一些，凑齐三样再来。"
	return "冰箱里现在只有 %d 样可用食材。先用普通厨房入口做菜，凑齐三样再来挑两样。"%count

func _entry_snapshot(k)->Dictionary:
	return {"selected":k._sim.selected,"stock":_available(k),"idle":_idle_partners(k),
		"note":str(note.get("item",""))}

func _choose_snapshot(k)->Dictionary:
	return {"stage":"choose","stock":_available(k),"partner":partner,
		"idle":k.stock._available(k,partner) if partner>=0 and partner<Pantry.CHARACTER_COUNT else false,
		"offered":offered.duplicate(),"picked":picked.duplicate(),
		"pending":[k.pending,k.baked,str(k.stock.resume)]}

func _replace_snapshot(k)->Dictionary:
	return {"stage":"replace","stock":_available(k),"partner":partner,
		"idle":k.stock._available(k,partner) if partner>=0 and partner<Pantry.CHARACTER_COUNT else false,
		"offered":offered.duplicate(),"picked":picked.duplicate(),
		"pending":[k.pending,k.baked,str(k.stock.resume)],
		"plan":_replace_plan.duplicate(true),"dish":_replace_dish}

func _reset_flow()->void:
	stage=""
	partner=-1
	offered.clear()
	picked.clear()
	notice=""
	_replace_plan={}
	_replace_dish=""
	_replace_remaining=""
