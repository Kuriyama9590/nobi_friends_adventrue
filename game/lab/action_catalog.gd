extends RefCounted

## 动作目录。快捷键的顺序独立于菜单排序，未分配按键的新动作也能出现在菜单里。
const Actor = preload("res://actor/actor.gd")
const Showcase = preload("res://actor/showcase.gd")
const Motion = preload("res://world/battle_motion.gd")
const BASIC := ["idle","walk","jump","cheer","hit","cast","run"]
const DAILY := ["nod","shake","wonder","clap","heart","yawn","doze","eat","nap"]
const SUPPORT := {"hit":"wave","cast":"find"}
const ALL := [0,1,2,3,4]
const FIGHTERS := [0,1,2,3]
const BATTLE := "战斗动作"

# 同名动作共用拼音首字母和别名。不同版本的收藏仍由独立的 id 区分。
const KEYWORDS := {
	"待机":"dj 站立 休息", "走路":"zl 行走 散步", "跑步":"pb 奔跑",
	"跳跃":"ty 跳起", "欢呼":"hh 庆祝", "受击":"sj 受伤 挨打", "施法":"sf 魔法 聚光",
	"招手":"zs 挥手", "找星星":"zxx 捧星星",
	"点头":"dt 同意", "摇头":"yt 拒绝", "疑惑":"yh 歪头 问号",
	"鼓掌":"gz 拍手", "比心":"bx 爱心", "打哈欠":"dhq 犯困",
	"打盹":"dd 睡觉 站着睡 犯困", "吃东西":"cdx 吃饼干 鼓腮",
	"趴睡":"ps 睡觉 午睡 趴下", "倒头睡":"dts 睡觉 午睡 侧睡",
	"击掌":"jz 碰掌", "贴贴":"tt 蹭蹭", "分饼干":"fbg 分享 递饼干",
	"拿出":"nc 取出", "收好":"sh 收起", "举剑出发":"jjcf 木剑",
	"举盾":"jd 防御", "盾击":"dj 撞击", "念咒":"nz 魔法",
	"双刃亮相":"srlx 双刀", "找饼干":"zbg 布包",
	"近战":"jz 接近", "轮流演示":"llys 轮播"
}

var entries := {}
var _by_clip := {}


func _init() -> void:
	var base := Actor.CLIPS.merged(Actor.RUN).merged(Actor.SUPPORT)
	for key in base:
		var heroes := ALL
		var slot := BASIC.find(key)
		if key in SUPPORT:
			heroes = FIGHTERS
		elif key in Actor.SUPPORT:
			heroes = [4]
			slot = BASIC.find(SUPPORT.find_key(key))
		_add(key,base[key].title,"基础动作",heroes,str(slot+1) if slot >= 0 else "")
	for key in Actor.Daily.CLIPS:
		var slot := DAILY.find(key)
		var shortcut := "Shift + %d" % (slot+1) if slot >= 0 else ""
		_add(key,Actor.Daily.CLIPS[key].title,"日常动作",FIGHTERS if key == "nap" else ALL,shortcut)
		if key == "nap":
			_add(key,"倒头睡","日常动作",[4],shortcut,"yesbi")
	for key in Showcase.PAIRS:
		_add(key,Showcase.CLIPS[key].title,"双人互动",ALL)
	for key in Showcase.SOLO:
		if key == "gesture":
			for i in Showcase.MOVES.size():
				_add(key,Showcase.MOVES[i],"装备动作",[i],"",Actor.HEROES[i].to_lower())
		else:
			_add(key,Showcase.CLIPS[key].title,"装备动作",ALL)
	_add(Showcase.SHIELD_MOVE,Showcase.CLIPS.bump.title,"装备动作",[1])
	_add("hold",Showcase.CLIPS.hold.title,BATTLE,FIGHTERS,"1")
	_add("gesture",Motion.TITLES[0],BATTLE,[0,3],"2","melee")
	for i in [1,2]:
		_add("gesture",Motion.TITLES[i],BATTLE,[i],"2",Actor.HEROES[i].to_lower())
	_add(Showcase.SHIELD_MOVE,Showcase.CLIPS.bump.title,BATTLE,[1],"3")
	_add("relay","轮流演示",BATTLE,FIGHTERS,"4")


func _add(key: String, title: String, category: String, heroes: Array, shortcut := "", variant := "") -> void:
	var battle := category == BATTLE
	var id := ("battle." if battle else "") + key
	if variant:
		id += "." + variant
	var entry := {"id":id, "key":key, "title":title, "category":category,
		"battle":battle, "heroes":heroes, "shortcut":shortcut}
	entries[id] = entry
	if not _by_clip.has(key):
		_by_clip[key] = []
	_by_clip[key].append(entry)


static func basic_key(index: int, hero: int) -> String:
	var key: String = BASIC[index]
	return SUPPORT.get(key,key) if hero == 4 else key


func lookup(key: String, hero: int, battle: bool) -> Dictionary:
	for entry in _by_clip.get(key,[]):
		if entry.battle == battle and hero in entry.heroes:
			return entry
	return {}


func search(query: String) -> Array:
	var words := query.strip_edges().to_lower().split(" ",false)
	if words.is_empty():
		return entries.values()
	var direct := []
	var related := []
	for entry in entries.values():
		var matches := true
		var by_title := true
		for word in words:
			if word in entry.title:
				continue
			by_title = false
			if word in entry.category or word in KEYWORDS.get(entry.title,"") or word.is_subsequence_of(entry.title):
				continue
			matches = false
			break
		if matches:
			if by_title:
				direct.append(entry)
			else:
				related.append(entry)
	direct.append_array(related)
	return direct
