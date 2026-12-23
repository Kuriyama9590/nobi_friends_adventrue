extends SceneTree
## 在 Windows 试玩包的暂存工程上也运行。按角色核对实际基础网格、关节布局和毛色。
## 更换定稿时先核对四视图和穿戴，再逐个更新发生变化的记录。此脚本只读。
const Cast=preload("res://nobi_study/friend_models.gd")
const ORDER:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const BIBI_HEAD:="cc69164288a681e797f73ee48cc0f215c551a1cfba7f5de89889aea95b862a56"
const APPROVED:={
	"Nobi":"885962881358936b060b74b3fafc30e58c0f3f8395a880ec39e08e0f74bb23e1",
	"Bobo":"f2fbc313947d369c2f3e2028ee09a27c0496d53a8c83ac1c6ecbaef2b3e5236d",
	"Bibi":"f8d69e4ffbefd4300a3ee71d63e485143771c76fe0043aaec3cbf7c0d72097a2",
	"Banban":"f504e3ed507e74e9555a5500b18fba89ba0b032e8a3550a0d31d10e3a29a04a7",
	"Yesbi":"bfaac9d1d78aa3845d3755d28f8936d6066d34f24282e5e7c32206890d0d59b9"
}
var failed:=0

# 对比载入的表面，重新保存时 .res 容器压缩和元数据不会影响判断。
static func geometry(mesh:Mesh)->String:
	var sha:=HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	for surface in mesh.get_surface_count():
		var arrays:=mesh.surface_get_arrays(surface)
		for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
			if arrays[slot]==null:continue
			var bytes:PackedByteArray=arrays[slot].to_byte_array()
			sha.update(PackedInt32Array([slot,bytes.size()]).to_byte_array())
			sha.update(bytes)
	return sha.finish().hex_encode()

static func _parts(parent:Node3D,relative:Transform3D,out:PackedStringArray)->void:
	for child in parent.get_children():
		if not child is Node3D:continue
		var part:Transform3D=relative*child.transform
		if child is MeshInstance3D:
			var mat:=child.material_override as ShaderMaterial
			if not mat or mat.shader!=Cast.Rabbit.Fur:continue
			var values:=[geometry(child.mesh),mat.get_shader_parameter("feature"),mat.get_shader_parameter("marking"),mat.get_shader_parameter("coat")]
			# 呼吸和轻摆在同一时相取样，保留关节及局部缩放。
			for vector in [part.basis.x,part.basis.y,part.basis.z,part.origin]:
				for j in 3:values.append(roundi(vector[j]*1000.))
			out.append(str(values))
		_parts(child,part,out)

static func signature(actor:Node3D)->String:
	var parts:=PackedStringArray()
	_parts(actor,Transform3D.IDENTITY,parts)
	return "\n".join(parts).sha256_text()

func verify(ok:bool,reason:String)->void:
	if not ok:
		failed+=1
		push_error(reason)

func _initialize()->void:
	run.call_deferred()

func run()->void:
	verify(Cast.HEROES==ORDER and Cast.RATIO==[1.,1.,1.,.75,.58],"角色顺序或队伍身高比偏离定稿")
	var head:=geometry(Cast.Rabbit.BibiHead)
	print("Bibi head ",head)
	verify(head==BIBI_HEAD,"Bibi 头模与双侧精修定稿不符")
	var life=load("res://snow_street/life.tscn").instantiate()
	root.add_child(life)
	life.set_process(false)
	var actors:Array=life.art.models
	verify(actors.size()==ORDER.size(),"小屋角色人数不符")
	for i in mini(actors.size(),ORDER.size()):
		var actor=actors[i]
		var hero:String=ORDER[i]
		verify(actor.hero==hero and actor.name==hero,hero+" 身份不符")
		verify(actor.get_script()==(Cast.Carrot if i==4 else Cast.Rabbit),hero+" 加载了错误的角色类型")
		verify(actor.scale.is_equal_approx(Vector3.ONE*(1.06/211.)*Cast.RATIO[i]),hero+" 生活模式缩放不符")
		verify(life.sim.people[i].look==[1,4,3,2,5][i],hero+" 默认穿搭不符")
		life.art.wear(i,0)
		actor.animate({},"smile",0.,false)
		var actual:=signature(actor)
		print("Cast ",hero," ",actual)
		verify(actual==APPROVED[hero],hero+" 的基础几何、关节或毛色偏离定稿")
	life.free()
	print("Approved cast ",actors.size()," actors, ",failed," errors")
	quit(1 if failed else 0)
