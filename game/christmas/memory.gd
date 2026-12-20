extends RefCounted

## 每只单独记住第一次穿戴与点心。试戴时只改镜头里的临时值。
const PAIRS := [[1,2],[2,3],[3,4],[4,0],[0,1]]
var home := preload("res://christmas/hearth.gd").new()
var lit := true
var _clothes := [0,0,0,0,0]
var _worn := [0,0,0,0,0]
var _food := [-1,-1,-1,-1,-1]

func share(id: int, food: int) -> int:
	_food[id] = food
	return PAIRS[id][food]

func wear(id: int, hat: bool, scarf: bool) -> void:
	_clothes[id] = int(hat) + 2 * int(scarf)
	if _clothes[id]:
		_worn[id] = _clothes[id]

func knows(id: int) -> bool:
	return _worn[id] != 0 and _food[id] != -1

func outfit(id: int) -> int:
	return _clothes[id]

func last_food(id: int) -> int:
	return _food[id]

func greeting(id: int) -> String:
	if not knows(id):
		return ""
	if _clothes[id] == 0:
		return "回来啦！还记得上次一起试衣服吗？给你留了%s。" % ["星星饼干","草莓"][_food[id]]
	var garment: String = ["","帽子","围巾","帽子和围巾"][_clothes[id]]
	return "回来啦！%s还在，给你留了%s。" % [garment,["星星饼干","草莓"][_food[id]]]

func save_to(path: String) -> bool:
	var cfg := ConfigFile.new()
	home.store(cfg)
	cfg.set_value("room","lit",lit)
	for i in 5:
		cfg.set_value("friends",str(i),[_clothes[i],_worn[i],_food[i]])
	if cfg.save(path + ".tmp") != OK:
		return false
	return DirAccess.rename_absolute(path + ".tmp",path) == OK

func load_from(path: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.get_value("room","lit",null) is bool:
		return false
	var rows := []
	for i in 5:
		var row = cfg.get_value("friends",str(i),null)
		if not row is Array or row.size() != 3:
			return false
		for k in 3:
			if not row[k] is int or row[k] not in ([-1,0,1] if k == 2 else [0,1,2,3]):
				return false
		rows.append(row)
	lit = cfg.get_value("room","lit")
	for i in 5:
		_clothes[i] = rows[i][0]
		_worn[i] = rows[i][1]
		_food[i] = rows[i][2]
	home.restore(cfg,_clothes)
	return true
