extends RefCounted

## 房间坐标和家具占地都以米为单位。前五项是原客厅的独有设施。
const CATALOG = [
	["双人沙发",2.8,1.,1.],["许愿树",1.4,1.4,2.6],["落地镜",.70,1.8,1.72],
	["点心台",.8,2.15,1.18],["合影毯",3.8,2.5,.03],
	["壁炉",1.7,.76,1.48],["唱片机",1.02,.74,1.19],["云朵床",1.65,2.15,1.07],
	["故事书架",1.5,.5,1.72],["小烤箱",1.12,.83,1.12],["可可车",1.18,.72,1.28],
	["花盆",.62,.62,.96],["蘑菇灯",.62,.62,1.31],["惊喜礼盒",.68,.68,.75],
	["小钢琴",1.6,.81,1.29],["雪人",.72,.72,1.18],["餐桌",1.86,1.05,.93],
	["软椅",.78,.79,.99],["星星坐垫",.8,.8,.25],["鱼缸",1.27,.57,1.18],
	["积木火车",1.49,.49,.54],["小熊玩偶",.73,.65,.9],["拼花矮桌",1.35,.8,.56],
	["床头柜",.75,.65,.86],["糖果罐",.58,.58,.72],["盆栽松",.76,.76,1.36],
	["雪花脚垫",1.6,1.,.02],["条纹长毯",2.4,1.,.02],["木马",1.18,.62,1.03],
	["落地钟",.7,.59,1.88],["画架",.94,.72,1.4],["茶壶炉",.85,.73,1.03],
	["胡萝卜篮",.81,.66,.65],["铃铛花架",.85,.58,1.12],["缎带箱",1.04,.74,.74]]
const GROUPS = [[5,6,14,19,29],[7,8,17,18,23],[9,10,16,24,31],[11,12,25,32,33],[13,15,20,21,28],[22,26,27,30,34]]
const CATEGORIES = ["暖冬","休息","餐厨","花灯","玩具","装点"]
const TINTS = ["冬青","樱桃","蓝莓","蜂蜜"]
const FLOORS = ["枫糖木","胡桃木","白桦木","灰橡木"]
const WALLS = ["薄荷绿","草莓奶","海盐蓝","奶油黄"]
const TRIMS = ["冬青与铃铛","香料罐","小幅山景","悬垂花篮"]
const SIZES = [Vector2(8,6),Vector2(10,8),Vector2(12,9),Vector2(14,10)]
const NAMES = ["客厅","厨房","卧室","游戏室","花房","书房"]
const BASE = [Vector2(1.9,1),Vector2(6.8,1.02),Vector2(.35,4.35),Vector2(7.6,4.175),Vector2(4,3.85)]
const ORDERS = [1,8,3,5,7]
const SOFT = [4,26,27]
const LIMIT = 36
const EMPTY = [0,0,0,0]
var rooms := {}
var wear := []
var dyes := [0,0,0,0,0]
# 每件衣饰可覆盖套装主色，-1 表示随套装配色。
const SAME = [-1,-1,-1,-1]
var accents := []
var favorites := []
var stamps := {}
var music := true
var sound := true
var current := 0

func _init() -> void:
	for i in 5:
		wear.append(EMPTY.duplicate())
		accents.append(SAME.duplicate())
	rooms[0] = create(0)

func create(id: int) -> Dictionary:
	var list := []
	if id == 0:
		for k in 5: list.append(piece(k,BASE[k]))
	return {"size":0,"trim":[0,1,2,0,3,2][id],"floor":[0,2,1,0,2,3][id],"wall":[0,3,2,1,0,3][id],"items":list}

func piece(kind: int, at: Vector2, tone := 0) -> Dictionary:
	return {"kind":kind,"at":at,"turn":0,"tone":tone,"on":false}

func area() -> Dictionary:
	return rooms[current]

func bounds(area_data: Dictionary) -> Vector2:
	return SIZES[area_data.size]

func footprint(obj: Dictionary) -> Rect2:
	var meta: Array = CATALOG[obj.kind]
	var extent := Vector2(meta[1],meta[2])
	if obj.turn%2: extent = Vector2(extent.y,extent.x)
	return Rect2(obj.at-extent*.5,extent)

func blocks(data: Dictionary) -> Array:
	var rects := []
	for item in data.items:
		if item.kind not in SOFT: rects.append(footprint(item))
	return rects

func entry(data: Dictionary) -> Vector2:
	var span := bounds(data)
	return Vector2(span.x*.5,span.y-.5)

func error(data: Dictionary, idx: int) -> String:
	var obj: Dictionary = data.items[idx]
	var box := footprint(obj)
	var size := bounds(data)
	if not Rect2(Vector2.ZERO,size).grow(.001).encloses(box): return "挪到屋子里一点"
	if obj.kind not in SOFT and box.intersects(Rect2(entry(data)-Vector2(.6,.4),Vector2(1.2,.91))):
		return "门口要留下进出的地方"
	for i in data.items.size():
		if i==idx: continue
		var other: Dictionary = data.items[i]
		if (obj.kind in SOFT) != (other.kind in SOFT) and 4 not in [obj.kind,other.kind]:
			continue
		if box.grow(-.002).intersects(footprint(other)):
			return "挡住了"+CATALOG[other.kind][0]
	return ""

func expand(data: Dictionary, which: int) -> Dictionary:
	var copy := data.duplicate(true)
	var old := bounds(data)
	copy.size = which
	var span := bounds(copy)
	for obj in copy.items:
		if obj.kind==4 and obj.at.is_equal_approx(BASE[4]+(old-SIZES[0])*.5):
			obj.at += (span-old)*.5
			continue
		# 沿墙家具保持距最近墙面的位置，居中的走道和地毯仍居中。
		for a in 2:
			var f: float = obj.at[a]/old[a]
			obj.at[a] += (span[a]-old[a])*(0. if f<.36 else (1. if f>.69 else .5))
	return copy

func valid(data: Variant, id: int) -> bool:
	if not data is Dictionary: return false
	for key in ["size","floor","wall"]:
		if not data.get(key) is int or data[key] not in range(4): return false
	if data.has("trim") and (not data.trim is int or data.trim not in range(4)): return false
	if not data.get("items") is Array or data.items.size()>LIMIT: return false
	if id==0 and data.items.size()<5: return false
	for i in data.items.size():
		var o = data.items[i]
		if not o is Dictionary or not o.get("kind") is int or o.kind not in range(CATALOG.size()): return false
		if not o.get("at") is Vector2 or not o.at.is_finite() or not o.get("on") is bool: return false
		for key in ["turn","tone"]:
			if not o.get(key) is int or o[key] not in range(4): return false
		if id==0 and i<5:
			if o.kind!=i: return false
		elif o.kind<5: return false
	for i in data.items.size():
		if error(data,i): return false
	return true

func store(cfg: ConfigFile) -> void:
	cfg.set_value("home","rooms",rooms)
	cfg.set_value("home","looks",wear)
	cfg.set_value("home","dyes",dyes)
	cfg.set_value("home","accents",accents)
	cfg.set_value("home","favorites",favorites)
	cfg.set_value("home","moments",stamps)
	cfg.set_value("home","music",music)
	cfg.set_value("home","sound",sound)
	cfg.set_value("home","inside",current)

func valid_styles(row: Variant, tint:=false) -> bool:
	if not row is Array or row.size()!=4: return false
	for j in 4:
		var limits := range(-1,4) if tint else range([8,6,6,5][j])
		if not row[j] is int or row[j] not in limits: return false
	return true

func restore(cfg: ConfigFile, legacy: Array) -> void:
	for i in 5: wear[i] = [legacy[i]&1,(legacy[i]>>1)&1,0,0]
	if not cfg.has_section("home"): return
	var payload = cfg.get_value("home","rooms",{})
	if payload is Dictionary:
		for id in NAMES.size():
			if valid(payload.get(id),id):
				rooms[id] = payload[id]
				if not rooms[id].has("trim"): rooms[id].trim = 0
	var inside = cfg.get_value("home","inside",0)
	if inside is int and rooms.has(inside): current = inside
	var saved = cfg.get_value("home","looks",[])
	if saved is Array and saved.size()==5:
		for i in 5:
			if valid_styles(saved[i]): wear[i] = saved[i]
	var extra = cfg.get_value("home","accents",[])
	if extra is Array and extra.size()==5:
		for i in 5:
			if valid_styles(extra[i],true): accents[i] = extra[i]
	favorites.clear()
	var album = cfg.get_value("home","favorites",[])
	if album is Array:
		for f in album:
			if favorites.size()>=6: break
			if f is Array and f.size()==3 and valid_styles(f[0]) and f[1] is int and f[1] in range(4) and valid_styles(f[2],true):
				favorites.append(f)
	var colors = cfg.get_value("home","dyes",[])
	if colors is Array and colors.size()==5:
		for i in 5:
			if colors[i] is int and colors[i] in range(4): dyes[i] = colors[i]
	var history = cfg.get_value("home","moments",{})
	if history is Dictionary:
		for name in history:
			if (name is String or name is StringName) and history[name] is int: stamps[str(name)] = clampi(history[name],0,9999)
	music = cfg.get_value("home","music",true)==true
	sound = cfg.get_value("home","sound",true)==true

func wishes(id: int) -> Array:
	return ["wear"+str(id),"share%d0"%id,"share%d1"%id,"pal"+str(id)]

func stars(id: int) -> int:
	var done := 0
	for key in wishes(id):
		if stamps.has(key): done += 1
	return done

func complete_count() -> int:
	var count := 0
	for i in 5:
		if stars(i)==4: count += 1
	return count
