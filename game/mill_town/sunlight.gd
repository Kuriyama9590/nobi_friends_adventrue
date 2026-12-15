extends ColorRect
## 将当前视野里的投影体与灯泡交给同一次全屏合成。屋檐按地面占地，树冠按根部落影。
var light:=ShaderMaterial.new()
var _shapes:=PackedVector4Array()
var _canopy:=PackedVector4Array()
var _lamps:=PackedVector4Array()
var _around: Array[Vector3]=[]
var _last:=Vector2.INF


func _ready() -> void:
	size=Vector2(1280,800)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	z_index=3900
	light.shader=preload("res://mill_town/sunlight.gdshader")
	material=light
	_shapes.resize(16)
	_canopy.resize(32)
	_lamps.resize(24)


func setup(land: Node2D) -> void:
	light.set_shader_parameter("noise_map",land.land.texture_material.get_shader_parameter("paper"))
	for tree in land.forest:
		if tree.kind=="fir": _around.append(Vector3(tree.position.x,tree.position.y,117*tree.scale.x))


func update_view(land: Node2D,foot: Vector2,minute: float,night: float,t: float) -> void:
	var view:=land.get_global_transform().affine_inverse()*Rect2(Vector2.ZERO,size)
	var box:=view.grow(320)
	var x:=clampf((minute-720.0)/360.0,-1,1)
	var gold:=1-smoothstep(22,162,absf(absf(minute-720)-360))
	var dir:=Vector2(-144*x,53+32*absf(x)).lerp(Vector2(34,47),night)
	var p:=Vector2.ZERO
	var buildings:=0
	var lamps:=0
	for s in land.sites:
		if not s.bounds.intersects(box): continue
		var r: Rect2=s.info.rect
		if s.info.levels>0 and s.key!="08" and buildings<16:
			p=r.get_center()
			_shapes[buildings]=Vector4(p.x,p.y,r.size.x*.49,r.size.y*.49)
			buildings+=1
		if s.lit:
			for b in s.bulbs:
				if lamps>=24: break
				p=s.position+b
				_lamps[lamps]=Vector4(p.x,p.y,222,.13+.86*night)
				lamps+=1
	if night>.08 and "lanterns" in land:
		for bulb in land.lanterns:
			if lamps>=24: break
			if not box.has_point(bulb): continue
			_lamps[lamps]=Vector4(bulb.x,bulb.y,209,smoothstep(.1,.65,night))
			lamps+=1
	if _last.distance_squared_to(foot)>10000:
		_around.sort_custom(func(a: Vector3,b: Vector3):
			return Vector2(a.x,a.y).distance_squared_to(foot)<Vector2(b.x,b.y).distance_squared_to(foot))
		_last=foot
	var trees:=0
	for tree in _around:
		if trees>=32: break
		if not box.has_point(Vector2(tree.x,tree.y)): continue
		_canopy[trees]=Vector4(tree.x,tree.y,tree.z,0)
		trees+=1
	light.set_shader_parameter("view",Vector4(view.position.x,view.position.y,view.size.x,view.size.y))
	light.set_shader_parameter("cast",dir)
	light.set_shader_parameter("dark",night)
	light.set_shader_parameter("leader",foot)
	light.set_shader_parameter("evening",gold)
	light.set_shader_parameter("clock_time",t)
	light.set_shader_parameter("wall_count",buildings)
	light.set_shader_parameter("walls",_shapes)
	light.set_shader_parameter("tree_count",trees)
	light.set_shader_parameter("trees",_canopy)
	light.set_shader_parameter("glow_count",lamps)
	light.set_shader_parameter("glow",_lamps)
