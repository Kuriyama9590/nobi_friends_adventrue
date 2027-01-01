extends RefCounted
## 本局可见印迹。只接管前院两个批次的材质引用，街道共享材质、网格与实例缓冲始终只读。
const Library=preload("res://snow_street/winter_library.gd")
const PRESSURE=preload("res://snow_street/family_tracks_snow.gdshaderinc")
const REGION:=Rect2(5.,15.,10.4,7.2)
const BATCHES=["House/Batch0","House/C0_1/Batch0"]
var mode:="" # snow 原雪面、fallback 备用印模，空串表示未提交
var source:ShaderMaterial
var skins:Array[ShaderMaterial]=[]
var receivers:Array[MultiMeshInstance3D]=[]
var _batches:Array[MultiMesh]=[]
var _program:Shader
var _keys:Array[StringName]=[]
var _last:Dictionary={}
var _ring:MeshInstance3D
var _fallback:Array[MeshInstance3D]=[]
var _ink:StandardMaterial3D
var _submitted:Array[Transform3D]=[]
var _blocked:=false
var cache:Array[Transform3D]=[]
var steps:=PackedVector4Array()
var cells:Image
var grid:ImageTexture

## 与可见性分开测视锥和遮挡。返回原步向和导航面高度，实际压痕直接沿承接面着色。
func visible_landings()->Array[Transform3D]:
	return _submitted.duplicate()

func clear()->void:
	if mode=="snow":
		if RenderingServer.frame_pre_draw.is_connected(_sync):
			RenderingServer.frame_pre_draw.disconnect(_sync)
		for i in receivers.size():
			var node:=receivers[i]
			if is_instance_valid(node) and node.material_override==skins[i]:node.material_override=source
	for piece in _fallback:
		if is_instance_valid(piece):
			piece.hide()
			piece.queue_free()
	_fallback.clear()
	_submitted.clear()
	mode=""

func _visibility()->void:
	if not is_instance_valid(_ring) or not _ring.is_visible_in_tree():clear()

# 单次读取两批的实例元数据。仅接收层号 5 的前院底雪和铺雪薄砖，剔除门外褐石、墙面和立边。
func _mask(node:MultiMeshInstance3D,field:bool)->Vector4i:
	var mm:=node.multimesh
	if mm==null or mm.mesh==null or not mm.use_custom_data or mm.instance_count>128 or mm.transform_format!=MultiMesh.TRANSFORM_3D:return Vector4i.ZERO
	var stride:=20 if mm.use_colors else 16
	var data:=mm.buffer
	if data.size()!=stride*mm.instance_count or not mm.mesh.get_aabb().size.is_equal_approx(Vector3.ONE):return Vector4i.ZERO
	var mask:=Vector4i.ZERO
	for i in mm.instance_count:
		var j:=i*stride
		if absf(data[j+stride-1]-.078125)>.0005:continue
		var top:=data[j+7]+.5*data[j+5]
		var height:=data[j+5]
		var width:=absf(data[j])
		var length_m:=absf(data[j+10])
		var extent:=Vector2(width,length_m)
		var center:=Vector2(data[j+3],data[j+11])
		if not REGION.intersects(Rect2(center-extent*.5,extent)):continue
		if field:
			if absf(top-.03)>.001 or absf(height-.05)>.001 or width<8. or length_m<4.:continue
		else:
			var brick:=absf(top-.07)<.001 and absf(height-.05)<.001 and absf(length_m-.585)<.002
			var sill:=absf(top-.095)<.001 and absf(height-.07)<.001 and absf(length_m-.48)<.002
			if not (brick or sill) or width<2. or width>2.41:continue
		mask[i>>5]|=1<<(i&31)
	return mask

func _bind(game)->bool:
	if not game is Node or not is_instance_valid(game.district) or game.surface==null:return false
	source=game.surface
	_program=source.shader
	if not _program or PRESSURE==null:return false
	var masks:Array[Vector4i]=[]
	for path in BATCHES:
		var node:=game.district.get_node_or_null(path) as MultiMeshInstance3D
		if not node or node.material_override!=source:return false
		var mask:=_mask(node,receivers.is_empty())
		if mask==Vector4i.ZERO:return false
		masks.append(mask)
		receivers.append(node)
		_batches.append(node.multimesh)
	# 保留 winter_web 等上游平台宏。独立变体只在首次接到本局任务时编译。
	var variant:=Shader.new()
	variant.code="#define FAMILY_TRACKS_SNOW\n"+_program.code
	if not variant.get_shader_uniform_list().any(func(p):return p.name==&"snow_mask"):return false
	for prop in _program.get_shader_uniform_list():_keys.append(prop.name)
	steps.resize(64)
	cells=Image.create(52,36,false,Image.FORMAT_RGBA8)
	grid=ImageTexture.create_from_image(cells)
	for mask in masks:
		var skin:=ShaderMaterial.new()
		skin.shader=variant
		skin.set_shader_parameter("snow_mask",mask)
		skin.set_shader_parameter("snow_cells",grid)
		skins.append(skin)
	return true

# life 在追踪绘制后还会更新接触阴影，提交前再读本帧最终参数，不维护手写白名单。
func _sync()->void:
	for key in _keys:
		var value:Variant=source.get_shader_parameter(key)
		if _last.get(key)==value:continue
		for skin in skins:skin.set_shader_parameter(key,value)
		_last[key]=value

func _ready_for(game)->bool:
	if _blocked:return false
	if skins.is_empty() and not _bind(game):
		_blocked=true
		return false
	if source!=game.surface or _program!=source.shader:return false
	for i in receivers.size():
		var node:=receivers[i]
		if not is_instance_valid(node) or not node.is_inside_tree() or node.multimesh!=_batches[i]:return false
		if node.material_override!=(skins[i] if mode=="snow" else source):return false
	return true

# 每个 20 cm 方格最多四个邻印。落点或可见范围改变才更新同一张 52×36 索引图。
func _upload(points:Array[Transform3D])->bool:
	if points.size()>steps.size():return false
	cells.fill(Color(0,0,0,0))
	var lo:=REGION.end
	var hi:=REGION.position
	const RADIUS:=Vector2(.27,.27)
	const ORIGIN:=REGION.position
	for i in points.size():
		var t:=points[i]
		if not t.is_finite():return false
		var p:=Vector2(t.origin.x,t.origin.z)
		var axis:=t.basis.x.normalized()
		steps[i]=Vector4(p.x,p.y,axis.x,axis.z)
		lo=lo.min(p-RADIUS)
		hi=hi.max(p+RADIUS)
		var a:=Vector2i(((p-RADIUS-ORIGIN)*5.).floor())
		var b:=Vector2i(((p+RADIUS-ORIGIN)*5.).floor())
		if a.x<0 or a.y<0 or b.x>=cells.get_width() or b.y>=cells.get_height():return false
		for y in range(a.y,b.y+1):
			for x in range(a.x,b.x+1):
				var old:=cells.get_pixel(x,y)
				if old.a!=0.:return false
				cells.set_pixel(x,y,Color(float(i+1)/255.,old.r,old.g,old.b))
	grid.update(cells)
	for skin in skins:
		skin.set_shader_parameter("snow_rect",Vector4(lo.x,lo.y,hi.x,hi.y))
		skin.set_shader_parameter("snow_steps",steps)
	cache.assign(points)
	return true

# 没有可用雪批次或容量不足时，只在脚下圈挂浅蓝半透的既有备用印模。
func _backup(points:Array[Transform3D])->void:
	if mode=="snow":clear()
	if mode=="fallback" and points==_submitted and _fallback.all(func(m):return is_instance_valid(m)):return
	if not _fallback.all(func(m):return is_instance_valid(m)):clear()
	if not _ink:
		_ink=StandardMaterial3D.new()
		_ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink.albedo_color=Color(.38,.48,.64,.52)
	_submitted.clear()
	for t in points:
		if not t.is_finite():continue
		var i:=_submitted.size()
		if i==_fallback.size():
			var piece:MeshInstance3D
			if i==0:
				var library:=load("res://snow_street/library/sleigh_props.res")
				piece=Library.single(library,"屋顶蹄印",{},{"solid":_ink})
			else:piece=_fallback[0].duplicate()
			piece.top_level=true
			piece.layers=_ring.layers
			piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_ring.add_child(piece)
			_fallback.append(piece)
		var mark:=_fallback[i]
		var placement:=t.scaled_local(Vector3(2.7,1.,2.3))
		placement.origin.y=.098 if t.origin.z>20.78 else .073 if t.origin.x>12.88 else .033
		mark.global_transform=placement
		mark.show()
		_submitted.append(t)
	while _fallback.size()>_submitted.size():
		var extra:MeshInstance3D=_fallback.pop_back()
		extra.hide()
		extra.queue_free()
	mode="fallback" if not _fallback.is_empty() else ""

func paint(game,points:Array[Transform3D])->void:
	var ring:MeshInstance3D=game.art.ring
	if not is_instance_valid(ring) or game.snapping or game.ui.page!="" or game.sim.actor().zone!=0 or game.yard.active or not ring.is_visible_in_tree():
		clear()
		return
	if ring!=_ring:
		clear()
		if is_instance_valid(_ring) and _ring.visibility_changed.is_connected(_visibility):
			_ring.visibility_changed.disconnect(_visibility)
		_ring=ring
		_ring.visibility_changed.connect(_visibility)
	var ready:=_ready_for(game)
	if points.is_empty():
		clear()
		return
	if not ready or (points!=cache and not _upload(points)):
		_backup(points)
		return
	if mode!="snow":
		clear()
		for i in receivers.size():receivers[i].material_override=skins[i]
		mode="snow"
		_sync()
		RenderingServer.frame_pre_draw.connect(_sync)
	if points!=_submitted:_submitted.assign(points)
