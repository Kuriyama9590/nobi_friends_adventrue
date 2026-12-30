extends RefCounted
## 前院雪人长期玩法的纯规则组件。沿用旧档的 yard_snow 键和版本。
## 只读写 sim.done["yard_snow"]；唯一会写 sim.days.purse.coins 的时机是通关后
## 完整重堆、匹配当前心愿且钱包状态合法的成功 commit。不读写文件、不碰时钟、
## 随机数、界面、输入或音频，也不依赖其他脚本。
##
## yard_snow 记录：{"v":1,"scarf":0..3,"face":0..2,"hat":0..3,
##                 "memory":-1或0..3,"rounds":已完成心愿数}。不戴帽子时另写 bare=true，hat 固定为 0。
## 第一次完成平安夜作品时，keepsake 另存 [表情, 帽子或 -1]，与 memory 一起留给雪景球。
## 损坏记录一律按空记录只读，不覆盖坏值，也不发币。作品 hat 必须小于当前
## rounds 对应的可选帽子数，防止坏记录保存尚未开放的帽子。

const KEY:="yard_snow"
const SCARVES:=["莓果红","松针绿","晴空蓝","葡萄紫"]
const EXPRESSIONS:=["眯着眼睛笑","睁着圆圆的眼睛","朝我们眨了一下眼"]
const HEADWEAR:=["没戴帽子，头顶落了点雪","戴着一顶绒线帽","顶着一对小鹿角","头顶放了个小橘子","扣着一只小黄桶"]
const VERSION:=1
const Purse=preload("res://snow_street/carrot_purse.gd")
const FIELDS:=["v","scarf","face","hat","memory","rounds"]
const MIN_GOOD:=0.75
const BASE_REWARD:=3
const BONUS_REWARD:=1
const ORANGE_HAT:=2
const BUCKET_HAT:=3
const HAT_COUNT_BASE:=2
const HAT_COUNT_ORANGE:=3
const HAT_COUNT_BUCKET:=4
const UNLOCK_ORANGE_AT:=2
const UNLOCK_BUCKET_AT:=5
## 第 5 轮（rounds>=5）以后心愿每 60 轮循环一次；前两轮只有 1 项要求。
const WISH_CYCLE:=60

func _init()->void:
	_reset()

# ---------------------------------------------------------------------------
# 字段访问与记录解析
# ---------------------------------------------------------------------------

static func _field(obj:Variant,key:String)->Variant:
	if obj is Dictionary:return obj.get(key)
	if obj is Object:return obj.get(key)
	return null

static func _set_field(obj:Variant,key:String,value:Variant)->void:
	if obj is Dictionary:
		obj[key]=value
	elif obj is Object:
		obj.set(key,value)

static func _blank()->Dictionary:
	return {"scarf":0,"face":0,"hat":0,"memory":-1,"rounds":0}

static func _bad_record()->Dictionary:
	return {"ok":false,"present":false,"rec":_blank()}

static func _hats_for(done_rounds:int)->int:
	if done_rounds>=UNLOCK_BUCKET_AT:return HAT_COUNT_BUCKET
	if done_rounds>=UNLOCK_ORANGE_AT:return HAT_COUNT_ORANGE
	return HAT_COUNT_BASE

## 缺键时 present=false；已有记录须六字段齐全、类型/范围/帽子可选关系自洽。
## 损坏记录整条拒绝，不覆盖坏值。
static func _parse(raw:Variant)->Dictionary:
	if not raw is Dictionary:return _bad_record()
	var source:Dictionary=raw
	if source.size()!=FIELDS.size()+int(source.has("bare"))+int(source.has("keepsake")) or not source.has_all(FIELDS):return _bad_record()
	if source.has("bare") and not is_same(source.bare,true):return _bad_record()
	if typeof(source["v"])!=TYPE_INT or int(source["v"])!=VERSION:return _bad_record()
	for field in ["scarf","face","hat","memory","rounds"]:
		if typeof(source[field])!=TYPE_INT:return _bad_record()
	var scarf:=int(source["scarf"])
	var face:=int(source["face"])
	var hat:=int(source["hat"])
	var memo:=int(source["memory"])
	var done_rounds:=int(source["rounds"])
	if scarf<0 or scarf>3:return _bad_record()
	if face<0 or face>2:return _bad_record()
	if hat<0 or hat>3:return _bad_record()
	if memo<-1 or memo>3:return _bad_record()
	if done_rounds<0:return _bad_record()
	if hat>=_hats_for(done_rounds):return _bad_record()
	if source.has("bare") and hat!=0:return _bad_record()
	var kept:Array=[]
	if source.has("keepsake"):
		var pair:Variant=source.keepsake
		if memo<0 or not pair is Array or pair.size()!=2:return _bad_record()
		if typeof(pair[0])!=TYPE_INT or pair[0] not in range(3):return _bad_record()
		if typeof(pair[1])!=TYPE_INT or pair[1]<-1 or pair[1]>=_hats_for(done_rounds):return _bad_record()
		kept=[pair[0],pair[1]]
	return {"ok":true,"present":true,
		"rec":{"scarf":scarf,"face":face,"hat":hat,"bare":source.has("bare"),"memory":memo,"rounds":done_rounds,"keepsake":kept}}

static func _read(sim)->Dictionary:
	if sim==null:return _bad_record()
	var done:Variant=_field(sim,"done")
	if not done is Dictionary:return _bad_record()
	if not done.has(KEY):return {"ok":true,"present":false,"rec":_blank()}
	return _parse(done[KEY])

static func _signature(parsed:Dictionary)->String:
	if not parsed.ok:return "!"
	if not parsed.present:return "none"
	var rec:Dictionary=parsed.rec
	return "%d:%d:%d:%d:%d:%s" % [int(rec.scarf),int(rec.face),-1 if rec.bare else int(rec.hat),int(rec.memory),int(rec.rounds),str(rec.keepsake)]

# ---------------------------------------------------------------------------
# 只读查询
# ---------------------------------------------------------------------------

## 纸上的雪人是拓下来的旧装扮。只检查款式范围，不向现在的院子借衣帽。
static func valid_look(look:Variant)->bool:
	if not look is Array or look.size()!=3:return false
	return look[0] is int and look[0]>=0 and look[0]<SCARVES.size() \
		and look[1] is int and look[1]>=0 and look[1]<EXPRESSIONS.size() \
		and look[2] is int and look[2]>=-1 and look[2]<=BUCKET_HAT

## 日记原文也是旧页的完整造型记录。改对白时需要保留旧版对照。
static func diary_line(look:Array)->String:
	return "五只一起在前院堆了个雪人。它围着%s围巾，%s。它%s，举着树枝跟我们打招呼。"%[
		SCARVES[look[0]],HEADWEAR[look[2]+1],EXPRESSIONS[look[1]]]

## 当前作品 [围巾0..3, 表情0..2, 帽子0..3或不戴帽子-1]；从未堆过或记录损坏返回 []。
static func current(sim)->Array:
	var parsed:=_read(sim)
	if not parsed.ok or not parsed.present:return []
	var rec:Dictionary=parsed.rec
	return [int(rec.scarf),int(rec.face),-1 if rec.bare else int(rec.hat)]

## 首个平安夜主线作品的围巾编号；没做过主线返回 -1。
static func memory(sim)->int:
	var parsed:=_read(sim)
	if not parsed.ok or not parsed.present:return -1
	return int(parsed.rec.memory)

## 没有留下过表情和帽子的旧档，沿用旧礼物的眯眼和绒帽。绝不借用后来在院子里的穿戴。
static func memory_look(sim)->Array:
	var parsed:=_read(sim)
	if not parsed.ok or not parsed.present or parsed.rec.memory<0:return [0,0,0]
	var rec:Dictionary=parsed.rec
	if rec.keepsake.is_empty():return [rec.memory,0,0]
	return [rec.memory,rec.keepsake[0],rec.keepsake[1]]

## 已完成的通关后心愿数；损坏或未开始时为 0。
static func rounds(sim)->int:
	var parsed:=_read(sim)
	if not parsed.ok or not parsed.present:return 0
	return int(parsed.rec.rounds)

## 当前可选帽子数：初始 0、1 两顶，完成 2 个心愿开放 2 号橘子帽，完成 5 个开放 3 号小桶。
static func hats(sim)->int:
	return _hats_for(rounds(sim))

## 始终返回 {who,scarf,face,hat}；不读时钟或随机数。
## who 按 Nobi、Bobo、Bibi、Banban、Yesbi 轮回；前两轮仅 1 项要求，之后 2 项；
## 不限部位置 -1，要求的帽子必定在当前可选范围内。
## 装扮要求序列：单要求轮 0 围巾、1 表情；双要求轮依次轮换
## 围巾+表情、表情+帽子、帽子+围巾，取值按轮次确定性轮转。
static func wish(sim)->Dictionary:
	var n:=maxi(0,rounds(sim))
	var available:=hats(sim)
	var who:=n%5
	var scarf:=-1
	var face:=-1
	var hat:=-1
	if n<2:
		if n==0:
			scarf=n%4
		else:
			face=(n+1)%3
	else:
		var mode:=(n-2)%3
		if mode==0:
			scarf=n%4
			face=(n+1)%3
		elif mode==1:
			face=(n+1)%3
			hat=n%available
		else:
			scarf=n%4
			hat=n%available
	return {"who":who,"scarf":scarf,"face":face,"hat":hat}

# ---------------------------------------------------------------------------
# 单局会话
# ---------------------------------------------------------------------------

var _open:=false
var _story:=false
var _remake:=false
var _round:=-1
var _rolls:Array[bool]=[]
var _stacked:=false
var _submitted:=false
var wallet_full:=false
var _sig:=""
var _source:Dictionary={}

func _reset()->void:
	_open=false
	_story=false
	_remake=false
	_round=-1
	_rolls.clear()
	_stacked=false
	_submitted=false
	wallet_full=false
	_sig=""
	_source={}

## 开放新局。story=主线；remake=true 仅单纯改装且须已有旧作；两者不得同时为真。
## 新局总先关闭旧会话；记录损坏或条件不满足时保持未开局。
func begin(sim,story:bool,remake:bool)->void:
	_reset()
	if story and remake:return
	var parsed:=_read(sim)
	if not parsed.ok:return
	if remake and not parsed.present:return
	_story=story
	_remake=remake
	_round=int(parsed.rec.rounds)
	_sig=_signature(parsed)
	_source=_field(sim,"done")
	_open=true

## 完整滚出球后调用一次；每局最多受理两次（身体、头）。越界或非有限值拒绝且不计数。
## 0.75 及以上算好球。
func roll(accuracy:float)->bool:
	if not _open or _submitted or _remake or _rolls.size()>=2:return false
	if not is_finite(accuracy) or accuracy<0.0 or accuracy>1.0:return false
	_rolls.append(accuracy>=MIN_GOOD)
	return true

## 只有两球都滚完后才可叠一次雪球；改装局不可叠。
func stack()->bool:
	if not _open or _submitted or _remake or _stacked:return false
	if _rolls.size()!=2:return false
	_stacked=true
	return true

## 只撤销本局最后一步，不重开会话，原作签名和开局心愿继续有效。
func undo_step()->bool:
	if not _open or _submitted or _remake:return false
	if _stacked:
		_stacked=false
	elif not _rolls.is_empty():
		_rolls.pop_back()
	else:return false
	return true

func good_count()->int:
	return _rolls.count(true)

## 取消本局，保留原作与全部进度。
func cancel()->void:
	_reset()

static func _result(ok:bool,matched:bool,coins:int,unlocked:int)->Dictionary:
	return {"ok":ok,"matched":matched,"coins":coins,"unlocked":unlocked}

static func _unlock_at(old_rounds:int,new_rounds:int)->int:
	if old_rounds<UNLOCK_ORANGE_AT and new_rounds>=UNLOCK_ORANGE_AT:return ORANGE_HAT
	if old_rounds<UNLOCK_BUCKET_AT and new_rounds>=UNLOCK_BUCKET_AT:return BUCKET_HAT
	return -1

static func _graduated(sim)->bool:
	var days:Variant=_field(sim,"days")
	if days==null:return false
	var tale:Variant=_field(days,"tale")
	if tale==null:return false
	var key:Variant=_field(tale,"key")
	return key is String and key in ["end","daily"]

## 通关后钱包必须已解锁且余额类型、范围合法，才允许结算；否则只保存不推进。
static func _can_pay(sim)->bool:
	if not _graduated(sim):return false
	var days:Variant=_field(sim,"days")
	if days==null:return false
	var purse:Variant=_field(days,"purse")
	if purse==null:return false
	var unlocked_value:Variant=_field(purse,"unlocked")
	if typeof(unlocked_value)!=TYPE_BOOL or not bool(unlocked_value):return false
	var coins_value:Variant=_field(purse,"coins")
	if typeof(coins_value)!=TYPE_INT:return false
	var coins:=int(coins_value)
	return coins>=0 and coins<=Purse.MAX_COINS

static func _matches(target:Dictionary,scarf:int,face:int,hat:int)->bool:
	var need_scarf:=int(target["scarf"])
	var need_face:=int(target["face"])
	var need_hat:=int(target["hat"])
	if need_scarf>=0 and need_scarf!=scarf:return false
	if need_face>=0 and need_face!=face:return false
	if need_hat>=0 and need_hat!=hat:return false
	return true

## 纸签和提交共用同一份发放条件。旧档可能已开钱包，故事却还没结束。
static func available_wish(sim)->Dictionary:
	if not _can_pay(sim) or not _read(sim).ok:return {}
	return wish(sim)

func _reward(matched:bool)->int:
	if not _open or _story or _remake or not _stacked or not matched:return 0
	return BASE_REWARD+(BONUS_REWARD if good_count()==2 else 0)

func reward_for(target:Dictionary,look:Array)->int:
	if target.is_empty() or not valid_look(look):return 0
	return _reward(_matches(target,look[0],look[1],look[2]))

## 单次提交；重堆（主线/自由重堆）须滚完两球并叠球，单纯改装直接提交。
## 提交成功即保存造型并关闭本局；第二次提交、取消后提交、状态已变的旧局均拒绝。
## 仅在通关后完整重堆且匹配当前心愿时发币并推进下一轮：
## 基础 3 枚，两球都好再 +1，放不下时保留当前局，不换题、不解锁。
## 不匹配/未通关/主线/改装的提交仍保存造型，但 0 枚且不换题。
func commit(sim,scarf:int,face:int,hat:int,bare:=false)->Dictionary:
	wallet_full=false
	var fail:=_result(false,false,0,-1)
	if not _open or _submitted:return fail
	var parsed:=_read(sim)
	if not parsed.ok:
		_reset()
		return fail
	# 开局后存档状态被改写（或读成了另一份档）：旧局失效，不能领奖或覆盖。
	if not is_same(_source,_field(sim,"done")) or _signature(parsed)!=_sig or int(parsed.rec.rounds)!=_round:
		_reset()
		return fail
	if not _remake and (_rolls.size()!=2 or not _stacked):return fail
	var available:=_hats_for(int(parsed.rec.rounds))
	if scarf<0 or scarf>3 or face<0 or face>2 or hat<0 or hat>=available:
		return fail
	if bare and hat!=0:return fail
	var target:=wish(sim)
	var matched:=_matches(target,scarf,face,-1 if bare else hat)
	var rec:Dictionary=parsed.rec.duplicate()
	rec["scarf"]=scarf
	rec["face"]=face
	rec["hat"]=hat
	# 只记首个主线作品；已有 memory 时不被再次主线覆盖。
	if _story and int(rec["memory"])<0:
		rec["memory"]=scarf
		rec["keepsake"]=[face,-1 if bare else hat]
	var added:=_reward(matched) if _can_pay(sim) else 0
	var unlocked:=-1
	var next_rounds:=int(rec["rounds"])
	var purse:Variant=null
	var next_coins:=0
	if added>0:
		purse=_field(_field(sim,"days"),"purse")
		var coins:=int(_field(purse,"coins"))
		if not Purse.can_credit(coins,added):
			wallet_full=true
			return fail
		if next_rounds==9223372036854775807:return fail
		next_coins=coins+added
		next_rounds+=1
		rec["rounds"]=next_rounds
		unlocked=_unlock_at(int(parsed.rec.rounds),next_rounds)
	var written:Dictionary={
		"v":VERSION,
		"scarf":int(rec["scarf"]),
		"face":int(rec["face"]),
		"hat":int(rec["hat"]),
		"memory":int(rec["memory"]),
		"rounds":next_rounds,
	}
	if bare:written.bare=true
	if not rec.get("keepsake",[]).is_empty():written.keepsake=rec.keepsake.duplicate()
	var done:Variant=_field(sim,"done")
	if not done is Dictionary:
		_reset()
		return fail
	if added>0:_set_field(purse,"coins",next_coins)
	done[KEY]=written
	_submitted=true
	_open=false
	_source={}
	return _result(true,matched,added,unlocked)
