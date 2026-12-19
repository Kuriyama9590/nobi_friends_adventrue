extends RefCounted
## 写入本次追加的草木顶点。UV.x 的负值表示最大偏移米数，根部固定。
static func bend(k,start:int,base:float,span:float,reach:float) -> void:
	for i in range(start,k._vertices.size()):
		var lift:=clampf((k._vertices[i].y-base)/span,0.,1.)
		k._uv[i]=Vector2(-reach*lift,0.)

static func leaf(k,start:int,stem:Vector3,tip:Vector3,reach:float) -> void:
	var axis:=tip-stem
	var along:=axis/maxf(axis.length_squared(),.00001)
	for i in range(start,k._vertices.size()):
		var weight:=clampf(along.dot(k._vertices[i]-stem),0.,1.)
		k._uv[i]=Vector2(-reach*weight,0.)
