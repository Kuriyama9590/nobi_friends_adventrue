extends RefCounted
## 豆豆手没有手臂。按躯干局部截面收住手心，身体起跳、俯身、转动都不改变可及范围。
## 距离单位与样角一致，预留手掌半径以内的余量，让轮廓始终相连。
static func fit(point:Vector3, fruit:bool) -> Vector3:
	var p := point
	var radius:Vector2
	if fruit:
		p.y = clampf(p.y,-32.0,16.0)
		var taper := smoothstep(-15.0,-34.0,p.y)
		radius = Vector2(68.0-5.0*taper,58.0-5.0*taper)
	else:
		p.y = clampf(p.y,-16.0,21.0)
		var taper := smoothstep(12.0,22.0,p.y)
		radius = Vector2(69.0-2.5*taper,50.0-3.5*taper)
		if p.z<0.0: radius.y -= 4.0
	var length := Vector2(p.x/radius.x,p.z/radius.y).length()
	if length>1.0:
		p.x /= length
		p.z /= length
	return p

static func follow(parts:Dictionary, fruit:bool) -> void:
	var body:Transform3D = Transform3D.IDENTITY if fruit else parts.body.transform
	var inv := body.affine_inverse()
	for name in ["left_hand","right_hand"]:
		var paw:Node3D = parts[name]
		paw.position = body*fit(inv*paw.position,fruit)
