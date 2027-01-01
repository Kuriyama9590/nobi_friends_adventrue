extends RefCounted
## 仅装配雪杉、坡地树林和茶屋花坛母版。旧街区保留灯光和分层显隐。
const TREES:Resource=preload("res://snow_street/library/spruces.res")
const SPRUCE=preload("res://snow_street/spruce.gdshader")
const CUTOVER:=26.
# 合影通道净空 X43.5–49.5：左杉移到东雪缘框景位，全冠靠通道侧 X≥51.48，不压五人轮廓。
# 右带灯雪杉沿原栅栏床带南移，保持左右框景平衡，14 颗枝灯与灯球同步平移。
const LEFT_KEY:="ridgeFir24#193"
const RIGHT_KEY:="snowCedar#94"
const LEFT_OLD:=Vector3(49.04929,-0.18,-36.96833)
const LEFT_NEW:=Vector3(53.0,-0.18,-34.8)
const RIGHT_OLD:=Vector3(41.85,0.0,-34.55)
const RIGHT_NEW:=Vector3(41.85,0.0,-32.5)
var surfaces:={}
var last_sites:Dictionary={}
var last_report:Dictionary={}

func _buf_xf(buf:PackedFloat32Array,o:int)->Transform3D:
	return Transform3D(Basis(Vector3(buf[o],buf[o+4],buf[o+8]),Vector3(buf[o+1],buf[o+5],buf[o+9]),Vector3(buf[o+2],buf[o+6],buf[o+10])),Vector3(buf[o+3],buf[o+7],buf[o+11]))

func _tree_kind(mm:MultiMesh)->String:
	if mm==null or mm.instance_count!=1 or not mm.use_custom_data:return ""
	var buf:PackedFloat32Array=mm.buffer
	if buf.size()<16:return ""
	var xz:=Vector2(buf[3],buf[11])
	if absf(buf[13]-LEFT_OLD.y)<0.01 and absf(buf[14]-1.0/5.1305848)<0.002 and xz.distance_to(Vector2(LEFT_OLD.x,LEFT_OLD.z))<0.12:
		return "left"
	if absf(buf[13]-RIGHT_OLD.y)<0.01 and absf(buf[14]-1.0/4.279704)<0.002 and xz.distance_to(Vector2(RIGHT_OLD.x,RIGHT_OLD.z))<0.12:
		return "right"
	return ""

func _mm_full_aabb(mm:MultiMesh)->AABB:
	var buf:PackedFloat32Array=mm.buffer
	var stride:=16 if mm.use_custom_data else 12
	if mm.mesh==null or mm.instance_count==0 or buf.size()<mm.instance_count*stride:return AABB()
	var box:=_buf_xf(buf,0)*mm.mesh.get_aabb()
	for i in range(1,mm.instance_count):
		box=box.merge(_buf_xf(buf,i*stride)*mm.mesh.get_aabb())
	return box

func _shifted_multimesh(mm:MultiMesh,delta:Vector3)->MultiMesh:
	var copy_mm:MultiMesh=mm.duplicate()
	var buf:PackedFloat32Array=copy_mm.buffer.duplicate()
	for i in copy_mm.instance_count:
		var o:=i*(16 if copy_mm.use_custom_data else 12)
		if buf.size()<o+12:break
		buf[o+3]+=delta.x
		buf[o+7]+=delta.y
		buf[o+11]+=delta.z
		if copy_mm.use_custom_data and buf.size()>=o+14:
			buf[o+13]+=delta.y
	copy_mm.buffer=buf
	return copy_mm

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
	var moved_parts:={"left":0,"right":0}
	var right_shifted_boxes:=0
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
		var kind:=""
		if part!="support":
			kind=_tree_kind(piece.multimesh)
		if kind=="left":
			piece.multimesh=_shifted_multimesh(piece.multimesh,LEFT_NEW-LEFT_OLD)
			moved_parts.left+=1
		elif kind=="right":
			piece.multimesh=_shifted_multimesh(piece.multimesh,RIGHT_NEW-RIGHT_OLD)
			moved_parts.right+=1
		if distant:
			piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif lod==0:
			piece.visibility_range_end=CUTOVER
		else:
			piece.visibility_range_begin=CUTOVER
			piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bins[layer].add_child(piece)
		if kind!="":
			piece.custom_aabb=piece.global_transform.affine_inverse()*_mm_full_aabb(piece.multimesh)
			if kind=="left":
				piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				piece.visibility_range_begin=0.
				piece.visibility_range_end=0.
	for material:ShaderMaterial in surfaces.values():
		material.set_shader_parameter("radiance_grid",street_surface.get_shader_parameter("radiance_grid"))
	# 运行时 site 清单一并同步，避免只移动渲染实例而站点数据留在旧位置。
	last_sites=(TREES.get_meta("sites") as Dictionary).duplicate(true)
	last_sites[LEFT_KEY][0]=LEFT_NEW
	last_sites[RIGHT_KEY][0]=RIGHT_NEW
	district.set_meta("spruce_sites",last_sites)
	for layer_name in bins:
		(bins[layer_name] as Node3D).set_meta("sites",last_sites)
	# 灯点与枝灯网格同步移动：只命中旧右树半径内、灯径 0.085 的暖色灯点与枝灯球。
	var bulb_info:=_move_right_bulbs(district,RIGHT_NEW-RIGHT_OLD)
	# 镜头避让框同步：右树原有两组框按 delta 平移；左树新位按同公式补两组框，防机位退入新树冠。
	var source_occ:PackedVector3Array=TREES.get_meta("occluders")
	var adjusted_occ:=PackedVector3Array()
	for i in range(0,source_occ.size(),3):
		var center:=source_occ[i]
		var half:=source_occ[i+1]
		var rot:=source_occ[i+2]
		if Vector2(center.x-RIGHT_OLD.x,center.z-RIGHT_OLD.z).length()<0.25 and center.y>0.4 and center.y<4.3:
			center+=RIGHT_NEW-RIGHT_OLD
			right_shifted_boxes+=1
		adjusted_occ.append_array(PackedVector3Array([center,half,rot]))
	for extra:PackedVector3Array in _crown_occluders(LEFT_NEW,1.6067942,5.1305848):
		adjusted_occ.append_array(extra)
	var shapes:Dictionary=district.get_meta("occluders").duplicate()
	var street:PackedVector3Array=shapes.street.duplicate()
	street.append_array(adjusted_occ)
	shapes.street=street
	district.set_meta("occluders",shapes)
	last_report={"left_root":LEFT_NEW,"right_root":RIGHT_NEW,"moved_parts":moved_parts,"bulbs":bulb_info,"right_occluders_shifted":right_shifted_boxes,"left_occluders_added":2}
	district.set_meta("spruce_site_adjustments",last_report)

func _crown_occluders(root_pos:Vector3,radius:float,height:float)->Array[PackedVector3Array]:
	var out:Array[PackedVector3Array]=[]
	out.append(PackedVector3Array([Vector3(root_pos.x,root_pos.y+height*.31,root_pos.z),Vector3(radius*.47,height*.265,radius*.47),Vector3.ZERO]))
	out.append(PackedVector3Array([Vector3(root_pos.x,root_pos.y+height*.686,root_pos.z),Vector3(radius*.251,height*.184,radius*.251),Vector3.ZERO]))
	return out

func _move_right_bulbs(district:Node3D,delta:Vector3)->Dictionary:
	var source_bulbs:PackedVector4Array=district.get_meta("bulbs",PackedVector4Array())
	var bulbs:PackedVector4Array=source_bulbs.duplicate()
	var old_points:=PackedVector3Array()
	var indices:Array[int]=[]
	for i in source_bulbs.size():
		var p:=source_bulbs[i]
		if absf(p.w-0.085)<0.002 and Vector2(p.x-RIGHT_OLD.x,p.z-RIGHT_OLD.z).length()<2.2 and p.y>0.3 and p.y<4.3:
			indices.append(i)
			old_points.append(Vector3(p.x,p.y,p.z))
	for i in indices:
		var p:=bulbs[i]
		bulbs[i]=Vector4(p.x+delta.x,p.y+delta.y,p.z+delta.z,p.w)
	district.set_meta("bulbs",bulbs)
	var mesh_nodes:Array[String]=[]
	var moved_balls:=0
	var rest_branch:=district.get_node_or_null("Rest")
	if rest_branch==null:return {"bulb_points":indices.size(),"bulb_mesh_instances":0,"mesh_nodes":mesh_nodes}
	for node in rest_branch.find_children("*","MultiMeshInstance3D",true,false):
		var mmn:=node as MultiMeshInstance3D
		var mm:=mmn.multimesh
		if mm==null or not mm.use_custom_data or mm.mesh==null:continue
		var buf:PackedFloat32Array=mm.buffer
		if buf.size()<mm.instance_count*16:continue
		var hit_ids:Array[int]=[]
		for j in mm.instance_count:
			var o:=j*16
			if absf(buf[o]-0.085)>0.001:continue
			var pos:=Vector3(buf[o+3],buf[o+7],buf[o+11])
			for target:Vector3 in old_points:
				if pos.distance_to(target)<0.06:
					hit_ids.append(j)
					break
		if hit_ids.is_empty():continue
		var copy_mm:MultiMesh=mm.duplicate()
		var next_buf:PackedFloat32Array=copy_mm.buffer.duplicate()
		for j in hit_ids:
			var o:=j*16
			next_buf[o+3]+=delta.x
			next_buf[o+7]+=delta.y
			next_buf[o+11]+=delta.z
		copy_mm.buffer=next_buf
		mmn.multimesh=copy_mm
		mmn.custom_aabb=mmn.global_transform.affine_inverse()*_mm_full_aabb(copy_mm)
		mesh_nodes.append(str(mmn.get_path()))
		moved_balls+=hit_ids.size()
	return {"bulb_points":indices.size(),"bulb_mesh_instances":moved_balls,"mesh_nodes":mesh_nodes}

func light(ray:Vector4)->void:
	for material:ShaderMaterial in surfaces.values():material.set_shader_parameter("sun_ray",ray)
