extends RefCounted
## 五小只立体定稿的公共入口。角色名在入树前写入，_ready 才能按角色选对头模和毛色。
const Rabbit=preload("res://nobi_study/nobi.gd")
const Carrot=preload("res://nobi_study/yesbi.gd")
const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const RATIO:=[1.,1.,1.,.75,.58]
const HOLIDAY:=[1,4,3,2,5]
const STUDIO_UNIT:=.8/211.
const HOME_UNIT:=1.06/211.

static func make(i:int)->Rabbit:
	if i<0 or i>=HEROES.size():
		push_error("未知的立体角色序号 %d"%i)
		return null
	var actor:=Carrot.new() if i==4 else Rabbit.new()
	actor.hero=HEROES[i]
	actor.name=HEROES[i]
	return actor

## 0 是原造型，1–5 为共用穿搭。样角的整队组合和小屋的扩展套装分别由入口解释。
static func outfit(i:int,id:int)->Array:
	var skirt:=i in [0,2,3]
	# 上衣、画面左侧、围巾、下装、画面右侧。
	match id:
		1:return [1,1,0,3 if skirt else 1,5 if skirt else 0]
		2:return [2,2,1,4 if skirt else 2,2]
		3:return [3,3,0,4 if skirt else 2,6 if skirt else 0]
		4:return [4,4,3 if skirt else 1,1,7]
		5:return [5,5 if skirt else 4,0,3 if skirt else 1,7 if skirt else 0]
	return [0,0,0,0,0]
