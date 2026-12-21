extends SceneTree

## 立体样角 friends.gd 无头回归。不渲染图形、不打开窗口、不读写任何存档或文件。
## 覆盖：默认 selected=-1 全体、select_hero 单人可见性与切回全员、
## 五表情×三动作×三相位下各子 MeshInstance3D 顶点、自身与祖先变换有限、五只包围盒体积非空。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/friends_study.gd
## 前置：主实现 res://nobi_study/friends.gd 就绪（五只模型文件齐备，以 nobi_study/yesbi.gd 出现为信号）。
## friends.gd 缺失或无法实例化时报错并以 1 退出。

const TARGET:="res://nobi_study/friends.gd"
const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const MOTIONS:=["idle","walk","wave"]
const PHASES:=[0.0,0.27,0.61]
var checks:=0
var failed:=0

func _initialize() -> void: run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error(message)

func finite_vec(v:Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

func meshes_of(model:Node3D) -> Array:
	return model.find_children("*","MeshInstance3D",true,false)

## 契约：extends Node3D、五只 Node3D、selected 默认 -1、接口齐全、motion/mood/clock 类型正确。
func contract(group:Node3D) -> void:
	var selected:Variant=group.get("selected")
	check(selected is int and int(selected)==-1,"默认 selected 应为 -1（全体），实际 %s"%str(selected))
	var models:Variant=group.get("models")
	check(models is Array and models.size()==5,"models 应按 Nobi Bobo Bibi Banban Yesbi 存五只，实际 %s"%str(models))
	if models is Array:
		for i in mini(models.size(),HEROES.size()):
			var hero:Variant=models[i]
			check(hero is Node3D,"%s 应为 Node3D，实际 %s"%[HEROES[i],str(hero)])
			if hero is Node3D:
				check(hero.get("hero")==HEROES[i],"第 %d 位应为 %s"%[i,HEROES[i]])
				check(models.count(hero)==1,"%s 实例被重复使用"%HEROES[i])
				if i==4:
					check(hero.get_script()==preload("res://nobi_study/yesbi.gd"),"Yesbi 应使用独立的胡萝卜模型")
					if hero.get_script()==preload("res://nobi_study/yesbi.gd"):
						check(hero.blades.size()==3 and hero.parts.size()==4,"Yesbi 应有三片叶子和四个手脚关节")
				check(hero.is_inside_tree(),"%s 应已加入场景树（换算全局变换需要）"%HEROES[i])
	check(group.has_method("select_hero"),"缺少 select_hero(i:int)")
	check(group.has_method("present"),"缺少 present()")
	var motion:Variant=group.get("motion")
	check(motion is String and motion in MOTIONS,"motion 应为 idle/walk/wave 之一，实际 %s"%str(motion))
	var mood:Variant=group.get("mood")
	check(mood is int and int(mood)>=0 and int(mood)<=4,"mood 应为 0..4 整数，实际 %s"%str(mood))
	var clock:Variant=group.get("clock")
	check((clock is float or clock is int) and is_finite(float(clock)),"clock 应为有限浮点，实际 %s"%str(clock))

## 五只都在且为 Node3D 时返回原数组，否则返回空（契约已逐项上报，不再重复计数）。
func usable_models(group:Node3D) -> Array:
	var models:Variant=group.get("models")
	if models is Array and models.size()==5:
		for m in models:
			if not (m is Node3D):
				return []
		return models
	return []

## 选择可见性：单人选择只留自己，切回 -1 五只全亮，selected 同步。
func visibility(group:Node3D,models:Array) -> void:
	var selected:Variant
	group.call("select_hero",-1)
	group.call("present")
	for i in 5:
		check(models[i].visible,"select_hero(-1) 后 %s 应可见"%HEROES[i])
	for i in 5:
		group.call("select_hero",i)
		group.call("present")
		for j in 5:
			var want:=i==j
			check(models[j].visible==want,"select_hero(%d) 后 %s 应%s"%[i,HEROES[j],"可见" if want else "隐藏"])
		selected=group.get("selected")
		check(selected is int and int(selected)==i,"select_hero(%d) 后 selected 应为 %d，实际 %s"%[i,i,str(selected)])
	group.call("select_hero",-1)
	group.call("present")
	selected=group.get("selected")
	check(selected is int and int(selected)==-1,"切回全员后 selected 应为 -1，实际 %s"%str(selected))

## 五表情×三动作×三相位：子网格顶点、自身与祖先变换有限，五只包围盒体积非空。返回待机首相位的五只体积。
func sweep(group:Node3D,models:Array) -> Array:
	var volumes:=[]
	for motion in MOTIONS:
		group.set("motion",motion)
		for mood in 5:
			group.set("mood",mood)
			for phase in PHASES:
				group.set("clock",phase)
				group.call("present")
				for i in 5:
					var where:="%s %s 表情%d 时钟%.2f"%[HEROES[i],motion,mood,phase]
					for node in meshes_of(models[i]):
						instance_ok(node as MeshInstance3D,models[i],"%s/%s"%[where,node.name])
					var volume:=hero_box_volume(models[i])
					check(volume>0.0 and is_finite(volume),"%s 包围盒体积应非空且有限，实际 %.2f"%[where,volume])
					if motion==MOTIONS[0] and mood==0 and phase==PHASES[0]:
						volumes.append(volume)
	return volumes

## 单个网格实例：自身与祖先关节变换有限，mesh 包围盒有限，各表面顶点齐全且全部有限。
func instance_ok(mi:MeshInstance3D,model:Node3D,label:String) -> void:
	var node:Node3D=mi
	while node!=null:
		var t:=node.transform
		check(finite_vec(t.origin) and finite_vec(t.basis.x) and finite_vec(t.basis.y) and finite_vec(t.basis.z),"%s 变换应有限（%s）"%[label,node.name])
		if node==model: break
		var parent:Node=node.get_parent()
		if parent!=null and not (parent is Node3D):
			check(false,"%s 祖先 %s 不是 Node3D"%[label,parent.name])
			break
		node=parent as Node3D
	var mesh:=mi.mesh
	if mesh==null:
		check(false,"%s 缺少 mesh"%label)
		return
	var box:=mesh.get_aabb()
	check(finite_vec(box.position) and finite_vec(box.size),"%s 包围盒应有限"%label)
	var surfaces:=[]
	if mesh is ArrayMesh:
		for s in mesh.get_surface_count():
			surfaces.append(mesh.surface_get_arrays(s))
	elif mesh is PrimitiveMesh:
		surfaces.append(mesh.get_mesh_arrays())
	else:
		check(false,"%s 网格类型 %s 暂不支持读取顶点"%[label,mesh.get_class()])
		return
	var any:=false
	for arrays in surfaces:
		var verts:Variant=arrays[Mesh.ARRAY_VERTEX]
		if verts==null: continue
		any=true
		for v in verts:
			if not finite_vec(v):
				check(false,"%s 顶点含非有限值 %s"%[label,str(v)])
				return
	check(any,"%s 没有可查的顶点"%label)

## 每只把子网格包围盒经全局变换折算回角色局部空间合并，量三轴乘积，得包围盒体积。
## 用 model.global_transform.affine_inverse()*mi.global_transform 换算，网格与角色根之间的父级关节一并计入。
func hero_box_volume(model:Node3D) -> float:
	var total:=AABB()
	var first:=true
	var to_model:Transform3D=model.global_transform.affine_inverse()
	for node in meshes_of(model):
		var mi:=node as MeshInstance3D
		if mi==null or mi.mesh==null: continue
		var box:AABB=to_model*mi.global_transform*mi.mesh.get_aabb()
		total=box if first else total.merge(box)
		first=false
	return total.size.x*total.size.y*total.size.z

func check_expression_page(group,models:Array) -> void:
	var gestures=preload("res://nobi_study/gestures.gd")
	group.open_page(7)
	await process_frame
	var occupied:Array[Rect2]=[]
	for i in gestures.FACES.size():
		var chip:Button=group.picker[i]
		var frame:=chip.get_rect()
		check(chip.visible and chip.text==gestures.WORDS[i],"表情按钮缺失 %s"%i)
		check(Rect2(0,710,1280,90).encloses(frame),"按钮越界 "+chip.text)
		for rect in occupied:
			check(not frame.intersects(rect),"按钮重叠 "+chip.text)
		occupied.append(frame)
		chip.pressed.emit()
		if i>0:
			for model in models:
				check(model.ink.cel==gestures.FACES[i],model.hero+" 表情切换失败 "+chip.text)
	group.expression(0)
	group.open_page(0)
	check(group.picker[0].size.y==53,"切回套装后按钮高度未还原")

func run() -> void:
	if not ResourceLoader.exists(TARGET,"Script"):
		push_error("主实现 %s 不存在，无法回归"%TARGET)
		quit(1)
		return
	var script:=load(TARGET) as GDScript
	if script==null or not script.can_instantiate():
		push_error("主实现 %s 无法作为可实例化脚本加载"%TARGET)
		quit(1)
		return
	var built: Object=script.new()
	check(built is Node3D,"主实现应 extends Node3D，实际 %s"%built.get_class())
	var group:=built as Node3D
	if group==null:
		quit(1)
		return
	root.add_child(group)
	group.set_process(false)
	await process_frame
	contract(group)
	var models:=usable_models(group)
	if models.is_empty():
		print("Friends study: 契约不符已逐项上报，跳过可见性与网格检查，%d checks，%d failed"%[checks,failed])
		group.free()
		quit(1)
		return
	visibility(group,models)
	await check_expression_page(group,models)
	var volumes:=sweep(group,models)
	var line:="Friends study: 包围盒体积（角色局部单位³）"
	for i in volumes.size():
		line+=" %s=%.2f"%[HEROES[i],volumes[i]]
	print(line)
	print("Friends study: %d checks，%d failed"%[checks,failed])
	group.free()
	quit(1 if failed else 0)
