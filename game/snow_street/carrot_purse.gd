extends RefCounted
## 生活存档共用萝卜币。unlocked 只控制冬装、支线和额外奖励。
## 独立衣橱从 0 开始，旧格式仍须校验原来的上限和未解锁状态。

## 每只伙伴买下自己的冬装所需萝卜币。
const PRICE:=12
const VERSION:=1
const SHARED_VERSION:=2
const LEGACY_MAX_COINS:=9999
const MAX_COINS:=9223372036854775807
const FULL_NOTICE:="萝卜币放不下了，先花掉一些再来吧"
const MAX_TICKETS:=1000000
const CLOTHES:=5
const CLOTHES_MASK:=31
const QUEST_COUNT:=3
const QUEST_MASK:=7
const SIDE_REWARD:=8
const ERRAND_REWARD:=3
const SPOON_REWARD:=4
const COURSE_REWARD:=2
const PRIZE_COUNT:=13
const HONEY_BEAR:=1
## 气垫球一局获胜时奖券至少 3 张（经典 3、进阶 5）；输球只拿 0～2 张慰劳券。
const HOCKEY_WIN_TICKETS:=3
const KINDS:=["抓娃娃","气垫球","双鼓舞台","练习鼓","选曲台"]
const FIELDS:=["version","unlocked","coins","owned","quest","ready","cleared"]

var unlocked:bool=false
var coins:int=0
var _bound_to_bag:=false
var _loaded_version:=VERSION
## 低五位对应五只是否拥有自己的冬装。
var owned:int=0
## 当前支线：-1 无，0 蜂蜜熊，1 气垫球，2 双鼓舞台。
var quest:int=-1
## 当前支线已达成、等待交付奖励。
var ready:bool=false
## 已领过奖励的支线位图（0～2 位）。
var cleared:int=0
var error:String=""

func bind_to_bag()->void:
	_bound_to_bag=true

func uses_shared_balance()->bool:
	return _bound_to_bag or _loaded_version==SHARED_VERSION

static func can_credit(balance:int,gain:int)->bool:
	return balance>=0 and gain>=0 and balance<=MAX_COINS-gain

func _credit(gain:int)->bool:
	if not can_credit(coins,gain):
		_reject(FULL_NOTICE)
		return false
	coins+=gain
	error=""
	return true

func unlock()->void:
	unlocked=true
	error=""

func has(who:int)->bool:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return false
	if who<0 or who>=CLOTHES:
		_reject("没有这位伙伴的冬装")
		return false
	error=""
	return (owned&(1<<who))!=0

func buy(who:int)->bool:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return false
	if who<0 or who>=CLOTHES:
		_reject("没有这位伙伴的冬装")
		return false
	var bit:=1<<who
	if (owned&bit)!=0:
		_reject("已经拥有这套冬装了")
		return false
	if coins<PRICE:
		_reject("萝卜币不够：还差 %d 枚"%(PRICE-coins))
		return false
	coins-=PRICE
	owned|=bit
	error=""
	return true

func accept(id:int)->bool:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return false
	if id<0 or id>=QUEST_COUNT:
		_reject("没有这条支线")
		return false
	if (cleared&(1<<id))!=0:
		_reject("这条支线已经领过奖励了")
		return false
	if quest!=-1:
		_reject("手头还有一条支线没放下")
		return false
	quest=id
	ready=false
	error=""
	return true

## 暂放当前支线：清掉进行中的支线与待交状态，不动萝卜币、已购冬装和已领位图，之后可再接。
func cancel()->void:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return
	quest=-1
	ready=false
	error=""

## 主会话在持有蜂蜜熊（含已摆放在家）时调用；只有接了 0 号支线才置为待交，达成后不撤销。
func check_bear(has_honey:bool)->void:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return
	error=""
	if quest==0 and has_honey:
		ready=true

## 主会话仅在真实结算时调用一次。
## kind 仅限抓娃娃/气垫球/双鼓舞台/练习鼓/选曲台；won 为实际奖券数（非负）；
## who 主玩家 0～4；mate 队友 -1 或 0～4（不能是自己）；prize 实际抓中奖品 0～12，否则 -1。
## 只有赢得奖券才加萝卜币（抓中 2、气垫球获胜 4、打鼓拿到奖券 4），同时推进已接的支线。
func game_finished(kind:String,won:int,who:int,mate:int,prize:Variant=-1)->int:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return 0
	if kind not in KINDS:
		_reject("未知的小游戏类型「%s」"%kind)
		return 0
	if won<0 or won>MAX_TICKETS:
		_reject("奖券数无效")
		return 0
	if who<0 or who>=CLOTHES:
		_reject("主玩家无效")
		return 0
	if mate<-1 or mate>=CLOTHES or mate==who:
		_reject("队友无效")
		return 0
	if typeof(prize)!=TYPE_INT:
		_reject("奖品类型无效")
		return 0
	var item:int=int(prize)
	if item<-1 or item>=PRIZE_COUNT:
		_reject("奖品类型越界")
		return 0
	if kind=="抓娃娃":
		if won>0 and item<0:
			_reject("抓中时必须给出奖品类型")
			return 0
		if won==0 and item!=-1:
			_reject("没抓到奖品时奖品类型应为 -1")
			return 0
	elif item!=-1:
		_reject("只有抓娃娃才有奖品类型")
		return 0
	var gain:=0
	if won>0:
		if kind=="抓娃娃":
			gain=2
		elif kind=="气垫球":
			if won>=HOCKEY_WIN_TICKETS:
				gain=4
		else:
			gain=4
	# 约定看本局是否做到了。即使钱包暂时放不下，仍然能记住和谁一起玩过。
	if quest==0 and kind=="抓娃娃" and item==HONEY_BEAR:
		ready=true
	elif quest==1 and kind=="气垫球" and ((who==0 and mate==1) or (who==1 and mate==0)):
		ready=true
	elif quest==2 and kind=="双鼓舞台" and ((who==3 and mate==4) or (who==4 and mate==3)) and won>0:
		ready=true
	return gain if _credit(gain) else 0

## 独立衣橱保留此接口。生活中的委托由 Errands 将这 3 枚和基础报酬一起结算。
func errand()->int:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return 0
	return ERRAND_REWARD if _credit(ERRAND_REWARD) else 0

## 只可结算当前已达成且未领过的支线一次：加 8（返回实际新增），清空 quest 与 ready，记入 cleared。
func claim()->int:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return 0
	if quest<0 or quest>=QUEST_COUNT:
		_reject("没有可交付的支线")
		return 0
	if not ready:
		_reject("这条支线还没达成")
		return 0
	var bit:=1<<quest
	if (cleared&bit)!=0:
		_reject("这条支线已经领过奖励了")
		return 0
	if not _credit(SIDE_REWARD):return 0
	cleared|=bit
	quest=-1
	ready=false
	return SIDE_REWARD

func first_course()->int:
	if not unlocked:return 0
	return COURSE_REWARD if _credit(COURSE_REWARD) else 0

func kitchen_round()->int:
	if not unlocked:return 0
	return SPOON_REWARD if _credit(SPOON_REWARD) else 0

func save()->Dictionary:
	var version:=SHARED_VERSION if uses_shared_balance() or coins>LEGACY_MAX_COINS else VERSION
	return {"version":version,"unlocked":unlocked,"coins":coins,"owned":owned,"quest":quest,"ready":ready,"cleared":cleared}

## 严格校验字段、类型、范围与状态关系；任何一项不合格都整体拒绝，不污染现有状态。
func restore(data:Variant)->bool:
	if not data is Dictionary:
		_reject("读档失败：萝卜币账本不是字典")
		return false
	var source:Dictionary=data
	if source.size()!=FIELDS.size() or not source.has_all(FIELDS):
		_reject("读档失败：萝卜币账本字段缺失或包含多余字段")
		return false
	if typeof(source["version"])!=TYPE_INT or source.version not in [VERSION,SHARED_VERSION]:
		_reject("读档失败：萝卜币账本版本无效")
		return false
	var shared:bool=source.version==SHARED_VERSION
	if typeof(source["unlocked"])!=TYPE_BOOL:
		_reject("读档失败：解锁状态类型损坏")
		return false
	if typeof(source["coins"])!=TYPE_INT:
		_reject("读档失败：萝卜币数量类型损坏")
		return false
	var next_coins:int=int(source["coins"])
	if next_coins<0 or (not shared and next_coins>LEGACY_MAX_COINS):
		_reject("读档失败：萝卜币数量越界")
		return false
	if typeof(source["owned"])!=TYPE_INT:
		_reject("读档失败：冬装位图类型损坏")
		return false
	var next_owned:int=int(source["owned"])
	if next_owned<0 or next_owned>CLOTHES_MASK:
		_reject("读档失败：冬装位图越界")
		return false
	if typeof(source["quest"])!=TYPE_INT:
		_reject("读档失败：当前支线类型损坏")
		return false
	var next_quest:int=int(source["quest"])
	if next_quest<-1 or next_quest>=QUEST_COUNT:
		_reject("读档失败：当前支线越界")
		return false
	if typeof(source["ready"])!=TYPE_BOOL:
		_reject("读档失败：待交状态类型损坏")
		return false
	if typeof(source["cleared"])!=TYPE_INT:
		_reject("读档失败：已领支线位图类型损坏")
		return false
	var next_cleared:int=int(source["cleared"])
	if next_cleared<0 or next_cleared>QUEST_MASK:
		_reject("读档失败：已领支线位图越界")
		return false
	var next_unlocked:bool=bool(source["unlocked"])
	var next_ready:bool=bool(source["ready"])
	if not next_unlocked and ((not shared and next_coins!=0) or next_owned!=0 or next_quest!=-1 or next_ready or next_cleared!=0):
		_reject("读档失败：衣橱记录与解锁进度不符")
		return false
	if next_quest>=0 and (next_cleared&(1<<next_quest))!=0:
		_reject("读档失败：当前支线已经领取过奖励")
		return false
	if next_ready and next_quest<0:
		_reject("读档失败：没有进行中的支线却已达成待交")
		return false
	unlocked=next_unlocked
	# 局部还原旧衣橱没有配套背包，不可用旧奖励余额覆盖共用余额。
	if shared or not _bound_to_bag:coins=next_coins
	_loaded_version=source.version
	owned=next_owned
	quest=next_quest
	ready=next_ready
	cleared=next_cleared
	error=""
	return true

func _reject(message:String)->void:
	error=message
