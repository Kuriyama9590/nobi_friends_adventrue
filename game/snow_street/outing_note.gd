extends RefCounted
## 小屋通关后邀约笔记的纯内存进度与奖励。
## 只读写 sim.done["outing_note"]、sim.days.wave 与 sim.days.purse.coins；
## 不改约会、现金、衣物、任务或原有领币状态。

const KEY:="outing_note"
const REWARD:=8
const Purse=preload("res://snow_street/carrot_purse.gd")

static func _field(obj:Variant,key:String)->Variant:
	if obj is Dictionary:return obj.get(key)
	if obj is Object:return obj.get(key)
	return null

static func _set_field(obj:Variant,key:String,value:Variant)->void:
	if obj is Dictionary:
		obj[key]=value
	elif obj is Object:
		obj.set(key,value)

static func _days(sim)->Variant:
	return _field(sim,"days")

static func _purse(sim)->Variant:
	var days:Variant=_days(sim)
	if days==null:return null
	return _field(days,"purse")

static func _unlocked(sim)->bool:
	var purse:Variant=_purse(sim)
	if purse==null:return false
	var value:Variant=_field(purse,"unlocked")
	return typeof(value)==TYPE_BOOL and bool(value)

static func _empty()->Dictionary:
	return {"first":-1,"outfit":-1,"car":-1,"kept":false}

## 缺键按空记录；已有记录须四字段齐全且类型、取值、先后关系自洽。
## 损坏整条拒绝，不覆盖坏档，也不误发币。
static func _parse(raw:Variant)->Dictionary:
	if not raw is Dictionary:return {"ok":false,"note":_empty()}
	if raw.size()!=4:return {"ok":false,"note":_empty()}
	for field in ["first","outfit","car","kept"]:
		if not raw.has(field):return {"ok":false,"note":_empty()}
	var note:=_empty()
	for field in ["first","outfit","car"]:
		var value:Variant=raw[field]
		if typeof(value)!=TYPE_INT or int(value)<-1 or int(value)>1:
			return {"ok":false,"note":_empty()}
		note[field]=int(value)
	if typeof(raw["kept"])!=TYPE_BOOL:return {"ok":false,"note":_empty()}
	note["kept"]=bool(raw["kept"])
	var first:=int(note["first"])
	var outfit:=int(note["outfit"])
	var car:=int(note["car"])
	if first==-1 and (outfit!=-1 or car!=-1):return {"ok":false,"note":_empty()}
	if first==0 and outfit<0:return {"ok":false,"note":_empty()}
	if first==1 and car<0:return {"ok":false,"note":_empty()}
	if bool(note["kept"]) and (outfit<0 or car<0):return {"ok":false,"note":_empty()}
	return {"ok":true,"note":note}

static func _read(sim)->Dictionary:
	if sim==null:return {"ok":false,"note":_empty()}
	var done:Variant=_field(sim,"done")
	if not done is Dictionary:return {"ok":false,"note":_empty()}
	if not done.has(KEY):return {"ok":true,"note":_empty()}
	return _parse(done[KEY])

## 返回独立的浅值快照；调用方修改返回值不影响 sim.done。
static func load_note(sim)->Dictionary:
	var parsed:=_read(sim)
	var note:Dictionary=parsed.note
	return {"first":int(note["first"]),"outfit":int(note["outfit"]),"car":int(note["car"]),"kept":bool(note["kept"])}

## 裁缝店 shop=0 记 outfit，玩具店 shop=1 记 car；首个成功的 shop 定 first。
## 已记过或重复不可覆盖；每次成功推进一次日程波次。
static func pick(sim,shop:int,choice:int)->bool:
	if not _unlocked(sim):return false
	if shop<0 or shop>1 or choice<0 or choice>1:return false
	var done:Variant=_field(sim,"done")
	if not done is Dictionary:return false
	var parsed:=_read(sim)
	if not parsed.ok:return false
	var note:Dictionary=parsed.note
	var field:="outfit" if shop==0 else "car"
	if bool(note["kept"]) or int(note[field])!=-1:return false
	note[field]=choice
	if int(note["first"])==-1:note["first"]=shop
	done[KEY]=note.duplicate()
	var days:Variant=_days(sim)
	_set_field(days,"wave",int(_field(days,"wave"))+1)
	return true

## 通关且 outfit、car 都挑过后可领一次 8 枚萝卜币，受 MAX_COINS 上限约束。
## 返回实际新增币数；即使钱包已满也记为已领，之后不再发币。
static func collect(sim)->int:
	if not _unlocked(sim):return 0
	var done:Variant=_field(sim,"done")
	if not done is Dictionary:return 0
	var parsed:=_read(sim)
	if not parsed.ok:return 0
	var note:Dictionary=parsed.note
	if bool(note["kept"]):return 0
	if int(note["outfit"])<0 or int(note["car"])<0:return 0
	var purse:Variant=_purse(sim)
	if purse==null:return 0
	var coins_value:Variant=_field(purse,"coins")
	if typeof(coins_value)!=TYPE_INT:return 0
	var coins:=int(coins_value)
	if coins<0 or coins>Purse.MAX_COINS:return 0
	var added:=mini(REWARD,maxi(0,Purse.MAX_COINS-coins))
	_set_field(purse,"coins",coins+added)
	note["kept"]=true
	done[KEY]=note.duplicate()
	var days:Variant=_days(sim)
	_set_field(days,"wave",int(_field(days,"wave"))+1)
	return added
