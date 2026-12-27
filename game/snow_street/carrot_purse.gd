extends RefCounted
## 圣诞小屋散场后的「萝卜币衣橱」账本：纯内存规则与校验。
## 不读写文件、不联网、不碰界面/时钟/音频，也不依赖其他脚本。由主会话接入存档与演出。
## 约定：未解锁时所有操作均无结果；被拒绝的调用保持全部字段不变并在 error 写入中文提示；
## 成功调用清空 error。每个返回 int 的结算方法返回实际新增的萝卜币（受 MAX_COINS 上限约束）。

## 每只伙伴买下自己的冬装所需萝卜币。
const PRICE:=12
const VERSION:=1
const MAX_COINS:=9999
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
## 低五位对应五只是否拥有自己的冬装。
var owned:int=0
## 当前支线：-1 无，0 蜂蜜熊，1 气垫球，2 双鼓舞台。
var quest:int=-1
## 当前支线已达成、等待交付奖励。
var ready:bool=false
## 已领过奖励的支线位图（0～2 位）。
var cleared:int=0
var error:String=""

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

## 暂放当前支线：清掉进行中的支线与待交状态，不动金币、已购冬装和已领位图，之后可再接。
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
	var added:=mini(gain,maxi(0,MAX_COINS-coins))
	coins+=added
	if quest==0 and kind=="抓娃娃" and item==HONEY_BEAR:
		ready=true
	elif quest==1 and kind=="气垫球" and ((who==0 and mate==1) or (who==1 and mate==0)):
		ready=true
	elif quest==2 and kind=="双鼓舞台" and ((who==3 and mate==4) or (who==4 and mate==3)) and won>0:
		ready=true
	error=""
	return added

## 主会话仅在真实的街坊委托完成一次时调用，每次给 3 枚。
func errand()->int:
	if not unlocked:
		_reject("还没解锁萝卜币衣橱")
		return 0
	var added:=mini(ERRAND_REWARD,maxi(0,MAX_COINS-coins))
	coins+=added
	error=""
	return added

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
	var added:=mini(SIDE_REWARD,maxi(0,MAX_COINS-coins))
	coins+=added
	cleared|=bit
	quest=-1
	ready=false
	error=""
	return added

func first_course()->int:
	if not unlocked:return 0
	error=""
	var added:=mini(COURSE_REWARD,maxi(0,MAX_COINS-coins))
	coins+=added
	return added

func kitchen_round()->int:
	if not unlocked:return 0
	error=""
	var added:=mini(SPOON_REWARD,MAX_COINS-coins)
	coins+=added
	return added

func save()->Dictionary:
	return {"version":VERSION,"unlocked":unlocked,"coins":coins,"owned":owned,"quest":quest,"ready":ready,"cleared":cleared}

## 严格校验字段、类型、范围与状态关系；任何一项不合格都整体拒绝，不污染现有状态。
func restore(data:Variant)->bool:
	if not data is Dictionary:
		_reject("读档失败：萝卜币账本不是字典")
		return false
	var source:Dictionary=data
	if source.size()!=FIELDS.size() or not source.has_all(FIELDS):
		_reject("读档失败：萝卜币账本字段缺失或包含多余字段")
		return false
	if typeof(source["version"])!=TYPE_INT or int(source["version"])!=VERSION:
		_reject("读档失败：萝卜币账本版本无效")
		return false
	if typeof(source["unlocked"])!=TYPE_BOOL:
		_reject("读档失败：解锁状态类型损坏")
		return false
	if typeof(source["coins"])!=TYPE_INT:
		_reject("读档失败：萝卜币数量类型损坏")
		return false
	var next_coins:int=int(source["coins"])
	if next_coins<0 or next_coins>MAX_COINS:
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
	if not next_unlocked and (next_coins!=0 or next_owned!=0 or next_quest!=-1 or next_ready or next_cleared!=0):
		_reject("读档失败：未解锁时不能已有萝卜币、冬装或支线记录")
		return false
	if next_quest>=0 and (next_cleared&(1<<next_quest))!=0:
		_reject("读档失败：当前支线已经领取过奖励")
		return false
	if next_ready and next_quest<0:
		_reject("读档失败：没有进行中的支线却已达成待交")
		return false
	unlocked=next_unlocked
	coins=next_coins
	owned=next_owned
	quest=next_quest
	ready=next_ready
	cleared=next_cleared
	error=""
	return true

func _reject(message:String)->void:
	error=message
