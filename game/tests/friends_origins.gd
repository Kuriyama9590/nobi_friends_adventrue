extends SceneTree
## 五小只模型版本 · 跨入口一致性回归。
## 检查顺序：① nobi_study/friends.tscn（默认多人假日组合）→ ② nobi_study/rehearsal.tscn
## （先单人场合，再五人场合；单人按演出惯例不乘身高比，不当作差异）→ ③ snow_street/life.tscn。
## 方法：每个入口取实际运行中的五只节点，排除动态衣装（衣装挂在 head/body/root 关节下的
## Coat/Hat/Scarf/Bottom/HatRight 容器里，这里只读各关节直接挂网的 MeshInstance3D），
## 统一回 canonical 待机姿态 animate({}, "smile", 0, false)，与本次全新构建的原型兔（nobi.gd）
## /原型胡萝卜（yesbi.gd）逐位比较：网格逐表面顶点/法线/UV/索引哈希、关节变换、材质
## feature/marking/毛色/描边厚度。原型几何（网格局部、未缩放）与演出比例（SCALE×RATIO）分开报告。
## 定稿锚点：Bibi 头网是同一份 bibi_turn.res 实例；Nobi 无旧版开关且尾球 .84；
## Banban 尾 = shapes.gd cat_tail()；Yesbi 三片叶。与 bibi_edition/friends_shape 互补，不重复轮廓断言。
## 运行（APPDATA 与日志隔离在 game/builds/verify/evening23/models/glm/）：
## & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/friends_origins.gd

const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const RATIO:=[1.,1.,1.,.75,.58]
const RABBIT:="res://nobi_study/nobi.gd"
const CARROT:="res://nobi_study/yesbi.gd"
const HEAD_RES:="res://nobi_study/bibi_turn.res"
const SHAPES:=preload("res://nobi_study/shapes.gd")
const RABBIT_LABELS:=["head","body","left_hand","right_hand","left_foot","right_foot","tail"]
const CARROT_LABELS:=["fruit","blade0","blade1","blade2","left_hand","right_hand","left_foot","right_foot"]
## 基础部件的 fur 材质 feature 定值（读自 nobi.gd/yesbi.gd，按类型区分）。
const EXPECT_FEATURE:={
	"rabbit":{"head":1,"body":2,"left_hand":3,"right_hand":3,"left_foot":3,"right_foot":3,"tail":0},
	"carrot":{"fruit":5,"blade0":6,"blade1":6,"blade2":6,"left_hand":0,"right_hand":0,"left_foot":0,"right_foot":0}}
var checks:=0
var failed:=0

func _initialize() -> void: run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error(message)

## 网格逐表面指纹：面数 + 顶点/法线/UV/索引哈希。同一生成代码的产物应逐位一致。
func surface_digest(mesh:Mesh) -> String:
	if mesh==null: return "<null>"
	var chunks:=[]
	if mesh is ArrayMesh:
		var am:=mesh as ArrayMesh
		for s in am.get_surface_count():chunks.append(am.surface_get_arrays(s))
	elif mesh is PrimitiveMesh:
		chunks.append((mesh as PrimitiveMesh).get_mesh_arrays())
	else:
		return "<%s>"%mesh.get_class()
	var parts:=PackedStringArray()
	parts.append(str(chunks.size()))
	for arrays in chunks:
		var verts:Variant=arrays[Mesh.ARRAY_VERTEX]
		var size:=0
		if verts!=null:size=(verts as PackedVector3Array).size()
		parts.append("%dx%d/%d/%d/%d"%[size,hash(verts),hash(arrays[Mesh.ARRAY_NORMAL]),
			hash(arrays[Mesh.ARRAY_TEX_UV]),hash(arrays[Mesh.ARRAY_INDEX])])
	return "|".join(parts)

## 关节直接挂网的 MeshInstance3D（衣装是命名 Node3D 容器，不会混入）。
func direct_meshes(node:Node3D) -> Array:
	var out:=[]
	for child in node.get_children():
		var mi:=child as MeshInstance3D
		if mi and mi.mesh:out.append(mi)
	return out

## 部件快照：网格指纹 + 材质类型特征 + 节点引用与变换（值类型复制，节点仅同帧内使用）。
func part_info(mi:MeshInstance3D) -> Dictionary:
	var info:={"node":mi,"digest":surface_digest(mi.mesh),"scale":mi.scale,
		"shader":"","feature":-999,"coat":null,"marking":-999,"edge":"","thickness":-1.,"rounds":{}}
	var mat:=mi.material_override as ShaderMaterial
	if mat==null or mat.shader==null: return info
	info.shader=mat.shader.resource_path
	info.feature=int(mat.get_shader_parameter("feature"))
	info.coat=mat.get_shader_parameter("coat")
	if mat.get_shader_parameter("marking")!=null:
		info.marking=int(mat.get_shader_parameter("marking"))
	for key in ["round_bibi"]:
		var val:Variant=mat.get_shader_parameter(key)
		if val!=null:info.rounds[key]=val==true
	var edge:=mat.next_pass as ShaderMaterial
	if edge and edge.shader:
		info.edge=edge.shader.resource_path
		info.thickness=float(edge.get_shader_parameter("thickness"))
	return info

## 统一回 canonical 待机：空姿态把全部关节推回 BASE/定点，与入口当时的动作、衣装无关。
func pose_canonical(model:Node3D) -> void:
	model.call("animate",{},"smile",0.0,false)

func identity_of(model:Node3D) -> Dictionary:
	var script:=model.get_script() as Script
	return {"name":String(model.name),"hero":str(model.get("hero")),
		"script":script.resource_path if script else "<无脚本>","scale":(model as Node3D).scale}

func collect_rabbit(model:Node3D) -> Dictionary:
	var data:=identity_of(model)
	data.kind="rabbit"
	data.legacy_switch=model.get_property_list().any(func(p):return p.name=="previous")
	data.cat_tail=model.get("cat_tail")
	data.parts={}
	var joints:Dictionary=model.get("parts")
	for label in RABBIT_LABELS:
		var joint:Node3D=joints.get(label) as Node3D
		if joint==null:
			data.parts[label]={}
			continue
		var meshes:=direct_meshes(joint)
		check(meshes.size()==1,"%s %s 关节 %s 直接挂网应恰好一个（其余应为衣装容器），实际 %d"%[
			HEROES[0],model.name,label,meshes.size()])
		if meshes.size()!=1:
			data.parts[label]={}
			continue
		var info:=part_info(meshes[0])
		info.transform=joint.transform
		data.parts[label]=info
	return data

func collect_carrot(model:Node3D) -> Dictionary:
	var data:=identity_of(model)
	data.kind="carrot"
	data.parts={}
	var joints:Dictionary=model.get("parts")
	check(joints.size()==4 and joints.has("left_foot") and not joints.has("head"),
		"Yesbi parts 应只有双手双脚，实际 %s"%str(joints.keys()))
	var root:Node3D=model.get("root_joint") as Node3D
	var fruit:=direct_meshes(root)
	check(fruit.size()==1,"Yesbi root_joint 直接挂网应恰好一个本体，实际 %d"%fruit.size())
	if fruit.size()==1:
		var info:=part_info(fruit[0])
		info.transform=root.transform
		data.parts.fruit=info
	var greens:Node3D=model.get("greens") as Node3D
	var blades:=direct_meshes(greens)
	check(blades.size()==3,"Yesbi 叶丛应恰好三片，实际 %d"%blades.size())
	var listed:Variant=model.get("blades")
	check(listed is Array and (listed as Array).size()==3,"Yesbi blades 数组应记录三片叶")
	for i in blades.size():
		var info:=part_info(blades[i])
		info.transform=(blades[i] as MeshInstance3D).transform
		data.parts["blade%d"%i]=info
		if listed is Array and i<(listed as Array).size():
			check((listed as Array)[i]==blades[i],"Yesbi blades[%d] 应就是叶丛的第 %d 片"%[i,i])
	for label in ["left_hand","right_hand","left_foot","right_foot"]:
		var joint:Node3D=joints.get(label) as Node3D
		if joint==null:
			data.parts[label]={}
			continue
		var meshes:=direct_meshes(joint)
		check(meshes.size()==1,"Yesbi %s 直接挂网应恰好一个，实际 %d"%[label,meshes.size()])
		if meshes.size()!=1:
			data.parts[label]={}
			continue
		var info:=part_info(meshes[0])
		info.transform=joint.transform
		data.parts[label]=info
	data.greens_origin=greens.position if greens else Vector3.INF
	return data

## 原型：按当前源码全新构建的四兔一萝卜，canonical 待机。
func build_prototypes() -> Array:
	var proto:=[]
	var rabbit:=load(RABBIT) as GDScript
	var carrot:=load(CARROT) as GDScript
	for i in 4:
		var doll:Node3D=rabbit.new()
		doll.hero=HEROES[i]
		root.add_child(doll)
		pose_canonical(doll)
		proto.append(collect_rabbit(doll))
	var veg:Node3D=carrot.new()
	root.add_child(veg)
	pose_canonical(veg)
	proto.append(collect_carrot(veg))
	return proto

## 原型自身应有类型差异：精修头网、Banban 圆耳弧、猫尾、三片叶各不相同。
func proto_guards(proto:Array,refined_digest:String) -> void:
	check(proto[2].parts.head.digest==refined_digest,"原型 Bibi 头网应是 bibi_turn.res")
	check(proto[0].parts.head.digest!=refined_digest,"Nobi 头网应是放样几何，不是精修版")
	check(proto[1].parts.head.digest!=refined_digest,"Bobo 头网应是放样几何，不是精修版")
	check(proto[3].parts.head.digest!=proto[0].parts.head.digest,"Banban 头部圆耳弧应不同于 Nobi 放样头网")
	check(proto[3].parts.tail.digest!=proto[0].parts.tail.digest,"Banban 猫尾应不同于普通尾球")
	for i in 3:
		for j in range(i+1,3):
			check(proto[4].parts["blade%d"%i].digest!=proto[4].parts["blade%d"%j].digest,
				"Yesbi 三片叶应互不相同（%d 与 %d）"%[i,j])
	check(proto[4].parts.fruit.digest!=proto[4].parts.blade0.digest,"Yesbi 本体应不同于叶簇")

## 单只跨入口审计：身份、定稿锚点、canonical 姿态与原型逐位一致。
func audit(entry:String,i:int,data:Dictionary,proto:Array,refined:Mesh,refined_digest:String) -> void:
	var hero:String=HEROES[i]
	check(data.hero==hero,"%s #%d 原始模型名 hero 应为 %s，实际 %s"%[entry,i,hero,data.hero])
	check(data.script==(RABBIT if i<4 else CARROT),"%s #%d 脚本应为 %s，实际 %s"%[
		entry,i,RABBIT if i<4 else CARROT,data.script])
	print("  %s #%d 节点名=%s hero=%s 脚本=%s"%[entry,i,data.name,hero,data.script])
	for label:String in data.parts:
		var info:Dictionary=data.parts[label]
		if info.is_empty():continue
		var base:Dictionary=proto[i].parts[label]
		check(info.digest==base.digest,"%s %s %s 网格指纹应与原型一致：入口 %s vs 原型 %s"%[
			entry,hero,label,info.digest,base.digest])
		check(info.transform==base.transform,"%s %s %s canonical 变换应与原型一致"%[entry,hero,label])
		check(int(info.feature)==EXPECT_FEATURE[data.kind][label],"%s %s %s fur feature 应为 %d，实际 %d"%[
			entry,hero,label,EXPECT_FEATURE[data.kind][label],int(info.feature)])
		check(info.shader=="res://nobi_study/fur.gdshader" and info.edge=="res://nobi_study/edge.gdshader",
			"%s %s %s 材质应为 fur+edge，实际 %s/%s"%[entry,hero,label,info.shader,info.edge])
		if base.coat!=null:check(info.coat==base.coat,"%s %s %s 毛色应与原型一致"%[entry,hero,label])
		check(int(info.marking)==int(base.marking),"%s %s %s marking 应与原型一致"%[entry,hero,label])
		check(info.rounds==base.rounds,"%s %s %s 精修参数集应与原型一致：%s vs %s"%[
			entry,hero,label,str(info.rounds),str(base.rounds)])
		check(absf(float(info.thickness)-float(base.thickness))==0.,"%s %s %s 描边厚度应与原型一致"%[entry,hero,label])
	if data.kind=="rabbit":
		check(not data.legacy_switch,"%s %s 不应提供早期版本切换"%[entry,hero])
		if hero=="Banban":
			check(data.cat_tail!=null and data.cat_tail==data.parts.tail.node,
				"%s Banban 尾网格实例应是 cat_tail 本体"%entry)
			var fresh:=SHAPES.cat_tail()
			check(data.parts.tail.digest==surface_digest(fresh),
				"%s Banban 尾应等于 shapes.gd cat_tail()：%s vs %s"%[
					entry,data.parts.tail.digest,surface_digest(fresh)])
		else:
			check(data.cat_tail==null,"%s %s 不应有猫尾"%[entry,hero])
			check(data.parts.tail.scale==Vector3.ONE*.84,"%s %s 尾球缩放应为 .84，实际 %s"%[
				entry,hero,data.parts.tail.scale])
		if hero=="Bibi":
			var skull:=data.parts.head.node as MeshInstance3D
			check(skull.mesh==refined,"%s：Bibi 头网应是同一份 bibi_turn.res 实例"%entry)
			check(data.parts.head.digest==refined_digest,"%s：Bibi 头网指纹应等于 bibi_turn.res"%entry)
			var rounds:Dictionary=data.parts.head.rounds
			check(data.parts.head.marking==2,"%s：Bibi 头部花纹不符"%entry)
			check(rounds.get("round_bibi")==true,"%s：Bibi 头网应带 round_bibi（长垂耳接触变形），实际 %s"%[
				entry,str(rounds)])
	elif data.kind=="carrot":
		check(data.parts.fruit.transform.origin==Vector3(0,102,0),
			"%s Yesbi canonical 本体位置应为 (0,102,0)，实际 %s"%[entry,data.parts.fruit.transform.origin])
		check(data.greens_origin==Vector3(-7,43,-6),"%s Yesbi 叶丛锚点应为 (-7,43,-6)，实际 %s"%[
			entry,data.greens_origin])
		check(data.parts.left_foot.transform.origin==Vector3(-31,10.8,0)
			and data.parts.right_foot.transform.origin==Vector3(31,10.8,0),
			"%s Yesbi canonical 双脚应在 (±31,10.8,0)"%entry)
		check(data.parts.left_hand.transform.origin==Vector3(-60,-24,9)
			and data.parts.right_hand.transform.origin==Vector3(60,-24,9),
			"%s Yesbi canonical 双手应在 (±60,-24,9)"%entry)

## 演出比例：入口各自的世界缩放（原型几何比较不受它影响）。
func check_scale(entry:String,data:Dictionary,i:int,expected:Vector3) -> void:
	var ok:bool=data.scale==expected
	check(ok,"%s %s 演出缩放应为 %s，实际 %s"%[entry,HEROES[i],expected,data.scale])
	if not ok:print("  比例差异 %s %s：期望 %s 实际 %s"%[entry,HEROES[i],expected,data.scale])

func load_entry(path:String) -> Node3D:
	if not ResourceLoader.exists(path,"PackedScene"):
		push_error("入口 %s 不存在，无法回归"%path)
		quit(1)
		return null
	var packed:=load(path) as PackedScene
	if packed==null:
		push_error("入口 %s 无法作为 PackedScene 加载"%path)
		quit(1)
		return null
	var app:=packed.instantiate() as Node3D
	if app==null or app.get_script()==null:
		push_error("入口 %s 实例化失败或缺少脚本"%path)
		if app:app.free()
		quit(1)
		return null
	root.add_child(app)
	await process_frame
	return app

func entry_models(app:Node3D,life:bool) -> Array:
	var holder:Node=app.get("art") as Node if life else app
	var models:Variant=holder.get("models")
	check(models is Array and (models as Array).size()==5,"%s 应有五只模型，实际 %s"%[
		app.name if life else "入口",str(models).left(80)])
	return models as Array if models is Array else []

func run() -> void:
	print("检查顺序 ① friends.tscn（默认多人假日组合）→ ② rehearsal.tscn（单人→五人场合）→ ③ life.tscn")
	print("姿态基线：animate({}, \"smile\", 0, false)；几何=各关节直接挂网（排除衣装），与全新原型逐位比较")
	if not ResourceLoader.exists(HEAD_RES,"Mesh") and not ResourceLoader.exists(HEAD_RES,"Resource"):
		push_error("定稿头网 %s 不存在"%HEAD_RES)
		quit(1)
		return
	var refined:=load(HEAD_RES) as Mesh
	var refined_digest:=surface_digest(refined)
	var proto:=build_prototypes()
	proto_guards(proto,refined_digest)
	var scale_rabbit:=Vector3.ONE*(.8/211.)
	var scale_life:=Vector3.ONE*(1.06/211.)

	# ① friends.tscn：默认假日开场、全员同框，scale=SCALE×RATIO。
	var app:=await load_entry("res://nobi_study/friends.tscn")
	if app==null:return
	app.set_process(false)
	check(app.get("holiday_opening")==true,"friends.tscn 默认应为假日开场")
	check(int(app.get("selected"))==-1,"friends.tscn 默认应全员同框（selected=-1）")
	print("① friends.tscn 演出比例：全员 scale=SCALE(%.6f)×RATIO[1,1,1,.75,.58]"%[scale_rabbit.x])
	var models:=entry_models(app,false)
	for i in models.size():
		pose_canonical(models[i])
		var data:=collect_rabbit(models[i]) if i<4 else collect_carrot(models[i])
		audit("friends",i,data,proto,refined,refined_digest)
		check_scale("friends",data,i,scale_rabbit*RATIO[i])
	app.free()

	# ② rehearsal.tscn：默认单人场合 scale=SCALE（演出惯例不乘身高比）；五人场合乘 RATIO。
	app=await load_entry("res://nobi_study/rehearsal.tscn")
	if app==null:return
	app.set_process(false)
	check(app.get("holiday_opening")==false,"rehearsal.tscn 不应默认假日开场")
	check(int(app.get("clip"))==0,"rehearsal 默认应为单人组（clip=0）")
	var solo:int=int(app.get("solo"))
	print("② rehearsal.tscn 单人场合：只摆 solo=%d 一只，scale=SCALE(%.6f)（演出特写 1:1，不乘 RATIO）；其余未摆台不查比例"%[solo,scale_rabbit.x])
	models=entry_models(app,false)
	for i in models.size():
		pose_canonical(models[i])
		var data:=collect_rabbit(models[i]) if i<4 else collect_carrot(models[i])
		audit("rehearsal-单人",i,data,proto,refined,refined_digest)
		if i==solo:check_scale("rehearsal-单人",data,i,scale_rabbit)
	app.call("choose",2)
	check(int(app.get("clip"))==2,"rehearsal 应能切到五人组（clip=2）")
	print("② rehearsal.tscn 五人场合：scale=SCALE×RATIO（同框恢复身高比）")
	models=entry_models(app,false)
	for i in models.size():
		pose_canonical(models[i])
		var data:=collect_rabbit(models[i]) if i<4 else collect_carrot(models[i])
		audit("rehearsal-五人",i,data,proto,refined,refined_digest)
		check_scale("rehearsal-五人",data,i,scale_rabbit*RATIO[i])
	app.free()

	# ③ life.tscn：生活入口 scale=(1.06/211)×RATIO。
	app=await load_entry("res://snow_street/life.tscn")
	if app==null:return
	app.process_mode=Node.PROCESS_MODE_DISABLED
	print("③ life.tscn 演出比例：全员 scale=(1.06/211)(%.6f)×RATIO"%scale_life.x)
	models=entry_models(app,true)
	for i in models.size():
		pose_canonical(models[i])
		var data:=collect_rabbit(models[i]) if i<4 else collect_carrot(models[i])
		audit("life",i,data,proto,refined,refined_digest)
		check_scale("life",data,i,scale_life*RATIO[i])
	app.free()

	for node in root.get_children():node.free()
	print("Friends origins: %d checks，%d failed"%[checks,failed])
	quit(1 if failed else 0)
