extends SceneTree
## 独立验收：磨坊镇外景逐栋正门 E 互动（只读，不改游戏）。

const DT: float = 1.0 / 30.0
const WALK: float = 3.5   # 与 hills.gd 步速一致
const RUN: float = 6.5    # 与 hills.gd 跑速一致
const KEEP: float = 2.05  # 走向门口时与 stop 保持的距离（小于 _nearest 半径 2.35）

var town: Node = null
var bad: int = 0
var frames: int = 0
var warned: bool = false

func _initialize() -> void:
	var packed: PackedScene = load("res://mill_hills/hills.tscn")
	if packed == null:
		print("HILLS_DOORS FATAL 无法加载 res://mill_hills/hills.tscn")
		quit(1)
		return
	town = packed.instantiate()
	root.add_child(town)
	process_frame.connect(_tick)

func _tick() -> void:
	frames += 1
	var houses: Array = town.houses
	if houses.is_empty():
		if not warned and frames >= 30:
			warned = true
			print("HILLS_DOORS houses仍为空 frame=%d" % frames)
		if frames > 150:
			print("HILLS_DOORS FATAL houses 始终为空（%d帧）" % frames)
			quit(1)
		return
	process_frame.disconnect(_tick)
	if not (houses[0] is Dictionary):
		print("HILLS_DOORS FATAL houses 元素类型不符 typeof=%d" % typeof(houses[0]))
		quit(1)
		return
	if houses.size()!=81:
		push_error("应有 81 栋，实得 %d" % houses.size())
		quit(1)
		return
	print("HILLS_DOORS 栋数=%d（预期 81）就绪于第%d帧" % [houses.size(), frames])
	for h in houses:
		_check(h)
	print("HILLS_DOORS RESULT %s 异常=%d" % ["PASS" if bad == 0 else "FAIL", bad])
	quit(0 if bad == 0 else 1)

func _check(h: Dictionary) -> void:
	var id: String = h.id
	var stop: Vector2 = h.stop
	var door: Vector2 = h.door
	var ev: Array[String] = []
	var sp: Vector2 = _standable(stop)
	town.reset_at(sp)
	if town.pos != sp:
		ev.append("reset未站位 pos=%s stop可站=%s" % [town.pos, town.walkable(sp)])
		_report(id, ev)
		return
	# 1 从可站处走向门口（步速），保持可触发半径
	var stalls: int = 0
	for i in 60:
		if town.pos.distance_to(door) <= 1.05 or town.pos.distance_to(stop) >= KEEP:
			break
		var before: Vector2 = town.pos
		town.pos = town.move_step(town.pos, (door - town.pos).normalized() * DT * WALK)
		town._process(DT)
		if not town.walkable(town.pos):
			ev.append("步行落点不可站 %s" % town.pos)
			break
		if town.pos.distance_to(before) < 0.0001:
			stalls += 1
			if stalls >= 6:
				break
	# 2 门口跑动（跑速顶门）：不得越过门线、不得出可站区
	var flat: bool = stop.distance_to(door) <= 0.01
	for i in 10:
		if flat or town.pos.distance_to(door) <= 0.45:
			break
		town.pos = town.move_step(town.pos, (door - town.pos).normalized() * DT * RUN)
		town._process(DT)
		if not town.walkable(town.pos):
			ev.append("跑动落点不可站 %s" % town.pos)
			break
		if (town.pos - door).dot(stop - door) <= 0.0:
			ev.append("跑动越过门线 pos=%s door=%s" % [town.pos, door])
			break
	# 3 转向后队伍可站
	town.yaw = wrapf(town.yaw + 1.1, -PI, PI)
	for i in 3:
		town._process(DT)
	for foot in town.party.soles:
		var f: Vector3 = foot
		if not town.walkable(Vector2(f.x, f.z)):
			ev.append("队伍落点不可站 %s" % Vector2(f.x, f.z))
			break
	# 4 正门 E 互动目标
	town.interact()
	town._process(DT)
	if town.focus != id:
		ev.append("E目标不符 focus=%s 最近=%s pos=%s 距stop=%.2f" % [town.focus, town._nearest(), town.pos, town.pos.distance_to(stop)])
		_press_esc()
		if town.focus != "":
			ev.append("Esc未取消 focus=%s" % town.focus)
		_report(id, ev)
		return
	var site: Dictionary = town.sites[id]
	var want: Vector3 = town.xyz(site.door, 1.55)
	if town._target.distance_to(want) > 0.01:
		ev.append("镜头目标偏离门 %s 应为 %s" % [town._target, want])
	if absf(town._target_yaw + deg_to_rad(site.angle)) > 0.001:
		ev.append("目标朝向不符 %.4f 应为 %.4f" % [town._target_yaw, -deg_to_rad(site.angle)])
	if not town.prompt.visible:
		ev.append("聚焦时提示未显示")
	# 5 Esc 取消
	_press_esc()
	if town.focus != "":
		ev.append("Esc未取消 focus=%s" % town.focus)
	# 6 重复互动并完成聚焦与集章
	town.interact()
	if town.focus != id:
		ev.append("重复互动失败 focus=%s" % town.focus)
	else:
		for i in 40:
			town._process(DT)
			if town.fader >= 1.0:
				break
		if town.fader < 1.0:
			ev.append("聚焦未完成 fader=%.2f" % town.fader)
		elif town.visited.has(id) != town.STAMPS.has(id):
			ev.append("集章状态异常 已集=%s" % town.visited.has(id))
	# 7 E 返回并收镜
	town.interact()
	if town.focus != "":
		ev.append("E未返回 focus=%s" % town.focus)
	for i in 40:
		town._process(DT)
		if town.fader <= 0.0:
			break
	if town.fader > 0.0:
		ev.append("返回未收镜 fader=%.2f" % town.fader)
	_report(id, ev)

func _press_esc() -> void:
	var esc: InputEventKey = InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	town._input(esc)

func _report(id: String, ev: Array[String]) -> void:
	if ev.is_empty():
		print("%s OK" % id)
	else:
		bad += 1
		for e in ev:
			print("%s 异常 %s" % [id, e])

func _standable(stop: Vector2) -> Vector2:
	if town.walkable(stop):
		return stop
	var rings: Array[float] = [0.5, 1.0, 1.5, 2.0]
	for ri in rings.size():
		var r: float = rings[ri]
		for k in 12:
			var a: float = TAU * float(k) / 12.0
			var p: Vector2 = stop + Vector2(sin(a), cos(a)) * r
			if town.walkable(p):
				return p
	return stop
