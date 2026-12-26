extends SceneTree
## 从真实生活入口核对预制衣饰与原工艺。既验运行时确实挂载，也验缺件整套回退。
const Winter = preload("res://snow_street/winter_neighbors.gd")
var errors := 0
var checks := 0

func _initialize() -> void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base) \
			or "--free-life" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func check(ok:bool, what:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",what)

func capture(source:bool) -> Dictionary:
	ProjectSettings.set_setting(Winter.BAKE_LOOKS,source)
	var scene:=load("res://snow_street/life.tscn") as PackedScene
	var game=scene.instantiate()
	root.add_child(game)
	game.set_process(false)
	var actors:Array=game.folk.values()+game.strollers+game.keepers.slice(12)
	for z in range(6,29):
		if z!=19:actors.append(game.art.stores.get_node("Room%d/Clerk"%z))
	for z in range(6,18):actors.append(game.art.shift.on_street[z])
	check(actors.size()==74,"街坊和橱窗实例数")
	var result:={}
	var ids:={}
	for i in actors.size():
		var body:Node3D=actors[i]
		check(not body.has_meta(&"winter_glb"),"不应替换成整身对照模 %d"%i)
		var uid:int=body.get_meta(&"winter_pattern",{}).get("uid",-1) if source else body.get_meta(&"winter_look",-1)
		check(uid>=0,"缺失预制外观 %d %s"%[i,body.name])
		ids[uid]=true
		var layers:=body.find_children("Joinery*","MultiMeshInstance3D",true,false)
		check(not layers.is_empty(),"空衣装 %d"%uid)
		for node:MultiMeshInstance3D in layers:
			var key:="%d/%d/%s"%[i,uid,body.get_path_to(node)]
			check(node.material_override==game.surface and node.visible,key+" 材质与显示")
			var mm:=node.multimesh
			result[key]=[mm.get_buffer(),mm.mesh.get_aabb(),mm.mesh.get_faces().size()]
	check(ids.size()==62,"62 个独立身份")
	game.free()
	return result

# Windows 烘焙的 1,186 批中，官方 Linux x86_64 4.8 重建时有 15 个接近零的
# 变换分量不同，最大绝对差 2.14e-21。按实例、分量和两侧 IEEE 754 位型核准。
# 其它分量（包括颜色）、批次长度、包围盒与顶点数均须完全一致。
const LINUX_COMPONENTS:={
	"3/3/Torso/Joinery3_0_0":{
		145:[587541788,587542076],146:[607501825,607502217],147:[579153179,579153467],
		148:[2715214709,2715215173],152:[607501825,607502217]},
	"7/9/Head/Joinery2_0_0":{83:[598117991,598118352],131:[2759447963,2759448504]},
	"19/18/Head/Joinery0_0_0":{35:[613761418,613761741]},
	"23/22/Torso/Joinery3_0_0":{
		145:[586953420,586953965],146:[606868891,606869263],147:[578564810,578565355],
		148:[2714466340,2714466779],152:[606868891,606869263]},
	"30/30/Head/Joinery1_0_0":{67:[607142119,607142501]},
	"35/35/Head/Joinery1_0_0":{51:[606925556,606925931]}
}

func matches_batch(key:String, actual:Variant, source:Array) -> bool:
	if actual==source:return true
	if actual==null or OS.get_name()!="Linux" or not OS.has_feature("x86_64") \
			or not str(Engine.get_version_info().hash).begins_with("6b1d9928d") \
			or not LINUX_COMPONENTS.has(key) or actual[1]!=source[1] or actual[2]!=source[2]:
		return false
	var baked:PackedByteArray=actual[0].to_byte_array()
	var rebuilt:PackedByteArray=source[0].to_byte_array()
	if baked.size()!=rebuilt.size():return false
	for idx:int in LINUX_COMPONENTS[key]:
		var pair:Array=LINUX_COMPONENTS[key][idx]
		var offset:=idx*4
		if offset+4>baked.size() or baked.decode_u32(offset)!=pair[0] or rebuilt.decode_u32(offset)!=pair[1]:
			return false
		rebuilt.encode_u32(offset,pair[0])
	return baked==rebuilt

func run() -> void:
	var actual:=capture(false)
	var source:=capture(true)
	check(actual.size()==source.size() and not actual.is_empty(),"实挂批次数")
	for key in source:check(matches_batch(key,actual.get(key),source[key]),key)
	ProjectSettings.set_setting(Winter.BAKE_LOOKS,false)
	var body:=Node3D.new()
	var winter:=Winter.new()
	var data:={"kind":1,"uid":0}
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=BoxMesh.new()
	mm.instance_count=1
	mm.set_instance_transform(0,Transform3D.IDENTITY)
	var surface:=ShaderMaterial.new()
	var a:=[NodePath("."),&"A",mm]
	var b:=[NodePath("."),&"B",mm]
	var empty:=MultiMesh.new()
	empty.mesh=BoxMesh.new()
	for bad in [null,{},{"pattern":data,"parts":false},{"pattern":data,"count":2,"parts":[a]}]:
		winter.looks[0]=bad
		check(not winter._dressed(body,data,surface) and body.get_child_count()==0,"坏记录或缺少批次")
	for bad in [null,[],a,[NodePath("Missing"),&"B",mm],[NodePath("."),&"B",empty],
			[".",&"B",mm],[NodePath("."),&"A/B",mm],[NodePath("."),&"B",false]]:
		winter.looks[0]={"pattern":data,"parts":[a,bad],"count":2}
		check(not winter._dressed(body,data,surface) and body.get_child_count()==0,"关节、名称或部件失配时不留半套")
	winter.looks[0]={"pattern":data,"parts":[a,b],"count":2}
	check(winter._dressed(body,data,surface) and body.get_child_count()==2,"补全后一次挂齐")
	body.free()
	print("NEIGHBOR_LOOKS batches=%d checks=%d errors=%d"%[actual.size(),checks,errors])
	quit(1 if errors else 0)
