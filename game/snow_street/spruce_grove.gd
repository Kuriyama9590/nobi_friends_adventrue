extends RefCounted
## 仅装配雪杉、坡地树林和茶屋花坛母版。旧街区保留灯光和分层显隐。
const TREES:Resource=preload("res://snow_street/library/spruces.res")
const SPRUCE=preload("res://snow_street/spruce.gdshader")
const CUTOVER:=26.
var surfaces:={}

func _material(slot:int,part:String)->ShaderMaterial:
	var channel:=2 if part=="snow" else (1 if part=="needles" else 0)
	var key:=Vector2i(slot if channel==1 else 0,channel)
	if not surfaces.has(key):
		var surface:=ShaderMaterial.new()
		surface.shader=SPRUCE
		surface.set_shader_parameter("part",channel)
		if channel==1:
			surface.set_shader_parameter("needles",TREES.get_meta("textures")[slot])
			surface.set_shader_parameter("family",slot >> 1)
		surfaces[key]=surface
	return surfaces[key]

func install(district:Node3D,street_surface:ShaderMaterial)->void:
	var bins:={}
	var bank:=district.get_node_or_null("RiverTerrain/Ground") as MultiMeshInstance3D
	if bank and bank.material_override is ShaderMaterial:
		bank.material_override.set_shader_parameter("planting_contact",TREES.get_meta("contact"))
	var base:=Node3D.new()
	base.name="TeaPlanterBase"
	district.get_node("North").add_child(base)
	for mesh:MultiMesh in TREES.get_meta("foundation"):
		var stone:=MultiMeshInstance3D.new()
		stone.multimesh=mesh
		stone.material_override=street_surface
		base.add_child(stone)
	for row:Array in TREES.get_meta("batches"):
		var layer:String=row[0]
		var distant:bool=row[1]
		var lod:int=row[2]
		var part:String=row[3]
		if not bins.has(layer):
			var root:=Node3D.new()
			root.name="SnowSpruces"
			district.get_node(NodePath(layer)).add_child(root)
			bins[layer]=root
		var piece:=MultiMeshInstance3D.new()
		piece.name="Fir_"+part+"_"+str(bins[layer].get_child_count())
		piece.multimesh=row[4]
		piece.material_override=_material(row[5],part)
		if distant:
			piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif lod==0:
			piece.visibility_range_end=CUTOVER
		else:
			piece.visibility_range_begin=CUTOVER
			piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bins[layer].add_child(piece)
	for material:ShaderMaterial in surfaces.values():
		material.set_shader_parameter("radiance_grid",street_surface.get_shader_parameter("radiance_grid"))
	var shapes:Dictionary=district.get_meta("occluders").duplicate()
	var street:PackedVector3Array=shapes.street.duplicate()
	street.append_array(TREES.get_meta("occluders"))
	shapes.street=street
	district.set_meta("occluders",shapes)

func light(ray:Vector4)->void:
	for material:ShaderMaterial in surfaces.values():material.set_shader_parameter("sun_ray",ray)
