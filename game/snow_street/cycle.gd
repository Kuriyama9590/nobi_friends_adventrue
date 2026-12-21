extends RefCounted

## 街区外景的纯数值快照：移植 docs/圣诞小屋/街区外景/信号时序.js 的 streetCycle(t)
## 与 动物街坊.js 末尾的 walkers06(t, state)。不含建模、绘制或时间推进以外的逻辑。
## 返回原 streetCycle 字典的全部字段，并追加 walkers 数组（19 位街坊，字段顺序与 JS 一致）。

const CROSSINGS: Array[float] = [-49.0, -25.0, 10.0, 47.0]
const STOPS: Array[float] = [-94.0, -54.25, -30.25, 4.75, 41.75, 138.0]
const CAR_Z := 26.8
const WALKER_GAP := 1.42


static func sample(t: float) -> Dictionary:
	var state: Dictionary = _street_cycle(t)
	state["walkers"] = _walkers06(t, state)
	return state


static func _street_cycle(t: float) -> Dictionary:
	var turn: int = int(floor(t / 24.0))
	var p: float = t - 24.0 * float(turn)
	var light: String = "red" if p < 9.0 or p >= 23.0 else ("green" if p < 21.0 else "amber")
	var walk: bool = p >= 1.0 and p < 8.0
	var cars: Array = []
	var people: Array = []
	var s: float = clampf(p - 9.0, 0.0, 12.0)
	var u: float
	if s < 2.0:
		u = s * s / 4.0
	elif s <= 10.0:
		u = s - 1.0
	else:
		var tail: float = 12.0 - s
		u = 10.0 - tail * tail / 4.0
	u /= 10.0
	var v: float = minf(1.0, minf(s / 2.0, (12.0 - s) / 2.0)) / 10.0
	for i in range(STOPS.size() - 1):
		if (turn - i) % 3 != 0:
			continue
		var distance: float = STOPS[i + 1] - STOPS[i]
		cars.append({
			"id": int((turn - i) / 3.0),
			"x": STOPS[i] + u * distance,
			"z": CAR_Z,
			"speed": v * distance,
		})
	for i in range(CROSSINGS.size()):
		var dir: int = 1 if (turn + i) % 2 != 0 else -1
		var k: float = clampf((p - 1.21 - i * 0.15) / 5.98, 0.0, 1.0)
		people.append({
			"x": CROSSINGS[i],
			"z": CAR_Z + dir * (k - 0.5) * 6.6,
			"dir": dir,
			"moving": k > 0.0 and k < 1.0,
		})
	return {
		"light": light,
		"walk": walk,
		"cars": cars,
		"people": people,
		"crossings": CROSSINGS.duplicate(),
		"phase": p,
	}


static func _walkers06(t: float, state: Dictionary) -> Array:
	var cast: Array = []
	var people: Array = state["people"]
	var phase: float = float(state["phase"])
	for n in range(people.size()):
		var person: Dictionary = people[n]
		var ped_phase: float = phase - 1.21 - n * 0.15
		var pace: float = 0.0
		if bool(person["moving"]):
			pace = minf(1.0, minf(ped_phase, 5.98 - ped_phase) * 6.0)
		var turn: float = clampf((phase - 21.8) / 1.84, 0.0, 1.0)
		var a: float = (0.0 if int(person["dir"]) == 1 else PI) \
			+ PI * turn * turn * (3.0 - 2.0 * turn)
		cast.append({
			"x": float(person["x"]),
			"z": float(person["z"]),
			"n": n,
			"pace": pace,
			"a": a,
			"step": ped_phase * 10.62,
		})
	var radius: float = 1.15
	var straight: float = 43.8
	var arc: float = radius * PI
	var loop_len: float = (straight + arc) * 2.0
	for i in range(6):
		var u: float = _js_mod(t * 1.042 + 9.0 + i * loop_len / 6.0, loop_len)
		var back: bool = u >= straight + arc
		var h: float = _js_mod(u, straight + arc)
		var ang: float = maxf(0.0, h - straight) / radius
		var a: float = (PI if back else 0.0) + ang
		var x: float = -49.0 - radius * cos(a)
		var z: float = -9.0 + (-1.0 if back else 1.0) \
			* (-straight / 2.0 + minf(straight, h) + radius * sin(ang))
		cast.append({
			"x": x,
			"z": z,
			"a": a,
			"n": i + 6,
			"step": t * 10.3 + i * 2.23,
			"pace": 1.0,
		})
	for pair in [[1, 18], [2, 22], [3, 23]]:
		var partner_i: int = pair[0]
		var partner_n: int = pair[1]
		var leader: Dictionary = cast[4 + partner_i]
		var dx: float = cos(float(leader["a"]))
		var dz: float = sin(float(leader["a"]))
		var glance_base: float = maxf(0.0, sin(t * 1.12 + partner_i * 5.91))
		var glance: float = glance_base * glance_base * glance_base
		leader["look"] = -0.26 * glance
		var behind: float = 0.32 * absf(dx)
		cast.append({
			"n": partner_n,
			"x": float(leader["x"]) - WALKER_GAP * dx - behind * dz,
			"z": float(leader["z"]) + WALKER_GAP * dz - behind * dx,
			"a": float(leader["a"]),
			"look": 0.1 + 0.29 * glance,
			"pace": 1.0,
			"step": t * 10.15 + partner_i * 0.97,
			"with": partner_i,
		})
	for i in range(6):
		var side: int = -1 if i % 2 != 0 else 1
		var span: float = 234.0
		var d: float = _js_mod(
			t * 1.16 + (93.0 if side == 1 else 115.0) + floorf(i / 2.0) * span / 3.0,
			span)
		var along: float = d - 97.0 if side == 1 else 137.0 - d
		var approach: float = clampf((-along - 67.0) / 10.0, 0.0, 1.0)
		var edge: float = 4.89 if side > 0 else 4.61
		var margin: float = edge * (1.0 - approach) + 3.01 * approach
		var x: float = along
		var z: float = 26.8 - side * margin
		var a: float = side * PI / 2.0
		if x > 93.0:
			var inset: float = edge - 1.86 * minf(1.0, (x - 93.0) / 6.0)
			z = 26.8 - side * inset
			if x > 99.0:
				var bend: float = minf(PI / 2.0, (along - 99.0) / 12.0)
				x = 99.0 + (12.0 - side * inset) * sin(bend)
				z = 14.8 + (12.0 - side * inset) * cos(bend) \
					- maxf(0.0, along - 99.0 - 6.0 * PI)
				a += bend
		cast.append({
			"x": x,
			"z": z,
			"a": a,
			"n": 12 + i,
			"pace": 1.0,
			"step": t * 10.89 + i,
		})
	return cast


static func _js_mod(a: float, b: float) -> float:
	return fmod(a, b)
