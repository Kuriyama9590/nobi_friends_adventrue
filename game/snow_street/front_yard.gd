extends RefCounted
## 前院属于街面。坐标为世界 X、Z，角色脚心到宅墙、花丛和石灯均留转身余量。
const CENTER:=Vector2(8,16.5)
const LANDING:=[Vector2(6.82,17.61),Vector2(5.58,17.89),Vector2(9.18,17.63),Vector2(10.42,17.91),Vector2(8.05,18.46)]
const WEST_LAMPS:=[Vector2(12.55,17.2),Vector2(12.46,19.05)]

static func allows(p:Vector2)->bool:
	if not p.is_finite() or p.x<5. or p.x>13.4 or p.y<15.5 or p.y>18.6:return false
	# 侧路从两盏矮石灯之间接入原有门道。主路与院门仍由 Walk 判断。
	if p.x>11.5 and (p.y<17.78 or p.y>18.46):return false
	for lamp in WEST_LAMPS:
		if p.distance_squared_to(lamp)<.78*.78:return false
	# 雪人、围巾与球底积雪共用一个占位，空场时也留给滚雪球。
	return p.distance_squared_to(CENTER)>=1.12*1.12
