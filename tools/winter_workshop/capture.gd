extends SceneTree
## Read the two production PackedScenes and the actual decorative builders, before visibility merging.
## Run trace_sources.py against an isolated copy first. The scene and project are read only.
const TRACE = "res://builds/verify/workbench/"
const BASE = "res://snow_street/"
const NAMES := ["snow_architecture","toy_shopfront","winter_shopfronts","winter_stalls",
	"river_handmade","bridge_handmade","backyard_handmade","yard_stage","arcade_gallery","listening_booth"]
const Plan = preload("res://snow_street/shop_plan.gd")

class TraceJoinery extends "res://snow_street/winter_joinery.gd":
	var key_line := ""
	var events: Array = []
	var notes := {}
	var active_id := {}
	var labels: Array = [""]
	var lookup := {"":0}
	var batches := {}
	func tag(info: String):
		key_line=info
		return self
	func cue(topic: String, args: Array) -> void:
		var params := []
		for arg in args:
			if arg is Vector3:
				params.append([arg.x,arg.y,arg.z])
			elif arg is Basis:
				params.append([arg.x.x,arg.y.x,arg.z.x,arg.x.y,arg.y.y,arg.z.y,arg.x.z,arg.y.z,arg.z.z])
			elif arg is float or arg is int or arg is bool or arg is String:
				params.append(arg)
			else:
				params.append(null)
		active_id[topic]=events.size()+1
		events.append([topic,params])
	func _add(kind:int,p:Vector3,size:Vector3,paint:String,rot:Basis)->void:
		super._add(kind,p,size,paint,rot)
		var pos:=frame*p
		var cell:=Vector2i(floori(pos.x/32.),floori(pos.z/32.)) if street else Vector2i.ZERO
		var key:=[parent,kind,cell]
		if not notes.has(key):notes[key]=PackedInt32Array()
		if not lookup.has(key_line):
			lookup[key_line]=labels.size()
			labels.append(key_line)
		notes[key].append(lookup[key_line])
		notes[key].append(active_id.get(key_line.get_base_dir(),0))
	func close_batch() -> void:
		for k in groups:
			var path: String="Joinery%d_%d_%d"%[k[1],k[2].x,k[2].y]
			var pair := [k[0].get_instance_id(),path]
			assert(not batches.has(pair))
			batches[pair]=notes[k]
		notes.clear()
		active_id.clear()
		key_line=""
		finish()

var shapes := []
var shape_index := {}
var rows := []
var foreign := []
var prefixes := {}
var total := 0
var errors := []
var out:FileAccess
var dst:String
var tracer:TraceJoinery

func _initialize() -> void:
	call_deferred("capture")

func append(bytes:PackedByteArray) -> Array:
	var offset:=out.get_position()
	out.store_buffer(bytes)
	return [offset,bytes.size()]

func shape_id(mesh:Mesh) -> int:
	if shape_index.has(mesh):return shape_index[mesh]
	var id:=shapes.size()
	var data:={"name":mesh.resource_name,"type":mesh.get_class(),"surfaces":[]}
	if mesh.get_surface_count()<1:errors.append("empty shape")
	for i in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(i)
		var mode:int=(mesh as ArrayMesh).surface_get_primitive_type(i) if mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
		var item:={"mode":mode}
		for spec in [["v",Mesh.ARRAY_VERTEX],["n",Mesh.ARRAY_NORMAL],["c",Mesh.ARRAY_COLOR],["uv",Mesh.ARRAY_TEX_UV],["f",Mesh.ARRAY_INDEX]]:
			if a[spec[1]]!=null:
				item[spec[0]]=append(a[spec[1]].to_byte_array())
		data.surfaces.append(item)
	shapes.append(data)
	shape_index[mesh]=id
	return id

func walk(node:Node, path:String, tr:Transform3D, phase:String) -> void:
	if node is Node3D:tr=tr*node.transform
	if node is MultiMeshInstance3D:
		var mm:MultiMesh=node.multimesh
		if mm==null or mm.mesh==null or mm.instance_count==0:
			foreign.append([path,"empty"])
			return
		var key:=[node.get_parent().get_instance_id(),str(node.name)]
		var added:bool=tracer.batches.has(key)
		if (phase=="decor")!=added:return
		var n:=mm.instance_count
		var stride:=12+4*int(mm.use_custom_data)+4*int(mm.use_colors)
		var buf:=mm.buffer
		if mm.transform_format!=MultiMesh.TRANSFORM_3D or buf.size()!=n*stride:
			errors.append("bad buffer "+path)
			return
		var data:={"path":path,"phase":phase,"shape":shape_id(mm.mesh),"count":n,"stride":stride,
			"colors":mm.use_colors,"custom":mm.use_custom_data,"visible":mm.visible_instance_count,
			"buf":append(buf.to_byte_array()),"transform":[tr.basis.x.x,tr.basis.y.x,tr.basis.z.x,tr.origin.x,
			tr.basis.x.y,tr.basis.y.y,tr.basis.z.y,tr.origin.y,tr.basis.x.z,tr.basis.y.z,tr.basis.z.z,tr.origin.z]}
		if added:
			var trace:PackedInt32Array=tracer.batches[key]
			if trace.size()!=n*2:errors.append("trace mismatch "+path)
			data.trace=append(trace.to_byte_array())
		rows.append(data)
		total+=n
		return
	if node is MeshInstance3D and phase=="base":
		if node.mesh!=null:
			foreign.append([path,"mesh",shape_id(node.mesh),[tr.basis.x.x,tr.basis.y.x,tr.basis.z.x,tr.origin.x,
				tr.basis.x.y,tr.basis.y.y,tr.basis.z.y,tr.origin.y,tr.basis.x.z,tr.basis.y.z,tr.basis.z.z,tr.origin.z]])
	for child in node.get_children():
		walk(child,path+"/"+str(child.name),tr,phase)

func builder(title:String):
	return load(TRACE+title+".gd")

func capture() -> void:
	dst=OS.get_environment("SNOW_WORKSHOP")
	if dst.is_empty() or not dst.is_absolute_path() or FileAccess.file_exists(dst.path_join("layout.json")):
		push_error("Choose a new absolute directory in SNOW_WORKSHOP")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(dst)
	out=FileAccess.open(dst.path_join("layout.bin"),FileAccess.WRITE)
	if out==null:
		quit(3)
		return
	var district:Node3D=load(BASE+"district.scn").instantiate()
	var rooms:Node3D=load(BASE+"rooms.scn").instantiate()
	tracer=TraceJoinery.new(district)
	var mat:=ShaderMaterial.new()
	walk(district,"District",Transform3D.IDENTITY,"base")
	walk(rooms,"Rooms",Transform3D.IDENTITY,"base")
	print("BASE ",rows.size()," batches ",total," parts")
	tracer.begin(district,mat,true)
	for title in NAMES:
		tracer.key_line=title+"/build/0"
		if title in ["river_handmade","bridge_handmade"]:tracer.use("Horizon")
		if title=="arcade_gallery":tracer.use("Music")
		if title=="backyard_handmade":
			tracer.use("Garden")
			builder(title).build(tracer,district.get_node("Garden"))
		elif title=="yard_stage":
			builder(title).snowbank(tracer)
		else:builder(title).build(tracer)
	tracer.close_batch()
	tracer.begin(rooms,mat)
	builder("home_handmade").build(tracer)
	tracer.close_batch()
	for zone in range(6,29):
		if not Plan.interior(zone):continue
		tracer.begin(district.get_node("Shops/Room%d"%zone),mat)
		builder("shop_handmade").build(tracer,zone)
		tracer.close_batch()
	walk(district,"District",Transform3D.IDENTITY,"decor")
	walk(rooms,"Rooms",Transform3D.IDENTITY,"decor")
	out.close()
	var extra:=0
	for r in rows:
		if r.phase=="decor":extra+=1
	if extra!=tracer.batches.size():errors.append("missing decorative batches")
	var source_hashes:={}
	for src:String in ["rooms.scn","district.scn","winter_joinery.gd","winter_sun.gd","home_handmade.gd","shop_handmade.gd"]:
		source_hashes[src]=FileAccess.get_sha256(BASE+src)
	for src:String in NAMES:source_hashes[src+".gd"]=FileAccess.get_sha256(BASE+src+".gd")
	var manifest:={"schema":1,"sources":source_hashes,"sha256":FileAccess.get_sha256(dst.path_join("layout.bin")),
		"rows":rows,"meshes":shapes,"labels":tracer.labels,"events":tracer.events,"standalone":foreign,
		"rooms":Plan.NAMES,"errors":errors,"count":total}
	if errors.is_empty() and total>0:
		var index:=FileAccess.open(dst.path_join("layout.json"),FileAccess.WRITE)
		index.store_string(JSON.stringify(manifest,"",true,true))
		index.close()
	else:push_error(str(errors.slice(0,4)))
	print("LAYOUT ",rows.size()," batches ",total," parts ",shapes.size()," shapes ",extra," decorative batches ",tracer.events.size()," events ",errors.size()," errors")
	rooms.free()
	district.free()
	quit(0 if errors.is_empty() else 1)
