extends SceneTree
## 麦田独立回归。只读 terrain 接口和 wheat.build 返回的每株根点，不依赖 outdoors 集成。无头：Godot --headless --audio-driver Dummy --path game -s res://tests/hills_wheat.gd
const FIELDS:=[[[0,99],[11,104],[9,115],[2,116]],[[1,131],[15,131],[20,144],[1,148]],[[2,163],[19,161],[27,174],[20,188],[1,183]],[[5,189],[22,191],[23,205],[3,205]],[[91,182],[108,178],[113,191],[99,201],[86,198]]]
const Wheat=preload("res://mill_hills/wheat.gd")
var failed:=0
var town
var material:=ShaderMaterial.new()

func _initialize() -> void: _run.call_deferred()
func expect(ok:bool,note:String) -> void:
	if ok:return
	failed+=1
	push_error(note)

# 清掉上一次的 Wheat 再种一遍，返回五组根点。
func _sow() -> Variant:
	var old:Node=town.get_node_or_null("Wheat")
	if old:old.free()
	var start:=Time.get_ticks_msec()
	var roots:Variant=Wheat.build(town,FIELDS,material)
	print("WHEAT build_ms=",Time.get_ticks_msec()-start)
	return roots

# 田包围盒外扩 4 米内的道路段 [起点, 终点, 路面半宽]；压进半宽即算上路。
func _segments(poly:PackedVector2Array) -> Array:
	var box:=Rect2(poly[0],Vector2.ZERO)
	for p in poly:box=box.expand(p)
	var out:=[]
	for road in town.layout.roads:
		var xy:PackedVector2Array=road.xy
		for i in range(1,xy.size()):
			if Rect2(xy[i-1],Vector2.ZERO).expand(xy[i]).grow(road.width*.5).intersects(box.grow(4.)):out.append([xy[i-1],xy[i],road.width*.5])
	return out

# Wheat 下网格数和展开后的三角数，只作规模统计。
func _tally(node:Node) -> Array:
	var found:=node.find_children("*","MultiMeshInstance3D",true,false)
	var tris:=0
	for obj in found:
		var multi:MultiMesh=obj.multimesh
		if multi==null or multi.mesh==null:continue
		for s in multi.mesh.get_surface_count():tris+=multi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX].size()/3*multi.instance_count
	return [found.size(),tris]

func _run() -> void:
	town=preload("res://mill_hills/terrain.gd").new()
	root.add_child(town)
	town.load_ground()
	var first:Variant=_sow()
	if not first is Array or first.size()!=FIELDS.size():expect(false,"build 未返回五组根点 "+str(first));quit(1);return
	var second:Variant=_sow()
	var wheat:Array=town.get_children().filter(func(n):return String(n.name).contains("Wheat"))
	expect(wheat.size()==1,"重复种植后 Wheat 节点数="+str(wheat.size()))
	expect(first==second,"重复种植的根点不可复现")
	for f in FIELDS.size():
		var poly:PackedVector2Array=town.polygon(FIELDS[f])
		var roots:Variant=first[f]
		if not roots is PackedVector2Array:expect(false,"第 %d 组不是 PackedVector2Array"%[f]);continue
		var loose:=0;var segments:=_segments(poly)
		for p:Vector2 in roots:
			# 田内、草地、可站、牧场让位区外、路半宽之外，沿用原 _crops 的取舍。
			if not Geometry2D.is_point_in_polygon(p,poly) or town._surface[town._surface_index(p)]!=0 or not town.walkable(p) or (p.x>=9. and p.y>=195.) or _on_road(p,segments):loose+=1
		expect(roots.size()>0 and loose==0,"第 %d 田 roots=%d，出界、上路或压障碍 %d 株"%[f,roots.size(),loose])
		print("WHEAT field=",f," roots=",roots.size()," road_segments=",segments.size())
	print("WHEAT roots_per_field=",first.map(func(r):return r.size())," meshes/triangles=",_tally(wheat[0]) if wheat.size()==1 else []," failures=",failed)
	quit(int(failed>0))
func _on_road(p:Vector2,segments:Array) -> bool:
	for s in segments:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]))<s[2]-.001:return true
	return false
