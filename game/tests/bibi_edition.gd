extends SceneTree

## Bibi 17/18 版切换无头回归。不渲染图形、不打开窗口、不发声、不读写任何存档或文件。
## 契约：friends.tscn 打开默认 18 版（bibi_new=true），首次即实际使用已缓存的 18 版头网；
## 单看 Bibi（select_hero(2)）按 V 在 18、17 版间原位切换，按 B 无效、不再有 19 版；
## set_bibi_new(on) 与按键等效；models[2] 始终是当前版本的 Bibi，18 版 hero 仍为 Bibi。
## 两版共用原模型节点，仅替换 parts.head 下唯一的头网格（bibi_head.res ↔ bibi_round.gd 变形结果），
## 只改脸颊、耳冠和垂耳，不改衣服、身体与表情，原穿搭保留；退出单看与进出互动都保留版本，
## 互动和 17 版一样只临时收起穿搭，退出穿回。六种搭档顺序的头身连接由 rabbit_pairs/rabbit_join 覆盖，
## 本单以单看 Bibi 的默认顺序采样。
## 覆盖：接口与默认 18 版缓存头网、B 无效、V 切 17 后复用 17/18 切换回归、
## 原位换网且其余网格与四位伙伴分毫不动、退出单看保留版本、
## 全员与互动中按 V 不串扰、互动四动作×多相位顺序采样变换正常且版本保留、重复切换无重复挂网、
## set_bibi_new 幂等、收尾全场景网格与初始 18 版一致。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/bibi_edition.gd
## 前置：res://nobi_study/friends.tscn（挂 friends.gd）、bibi_head.res 与 bibi_round.gd 就绪；缺失时报错并以 1 退出。

const SCENE:="res://nobi_study/friends.tscn"
const HEAD_RES:="res://nobi_study/bibi_head.res"
const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const PAIR_NAMES:=["贴贴","拥抱","举高高","叠高高"]
const PHASES:=[0.0,.27,.61,1.27,2.38,3.06,4.35]
# 互动姿态带来的头心偏移容限，与 rabbit_pairs 相同，只抓真正的脱落。
const H_TOL:=24.0
const V_TOL:=16.0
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

func key(group:Node3D,keycode:int) -> void:
	var e:=InputEventKey.new()
	e.keycode=keycode
	e.pressed=true
	group._unhandled_input(e)

func hint(group:Node3D) -> String:
	var label:=group.get("rail_hint") as Label
	return label.text if label else ""

func v_button(group:Node3D) -> String:
	var list:Variant=group.get("controls")
	if list is Array and list.size()>9:
		var b:=list[9] as Button
		if b:return b.text
	return ""

## 头/身关节：契约在 model.parts 字典里；缺失或不是 Node3D 时返回 null。
func joint_of(model:Node3D,part:String) -> Node3D:
	var parts:Variant=model.get("parts")
	if not (parts is Dictionary):return null
	return parts.get(part) as Node3D

## 头网格实例：头关节直接挂着的 MeshInstance3D。按类型识别，不假设名字或孩子序号，应恰好一个。
func skull_of(model:Node3D) -> MeshInstance3D:
	var head:=joint_of(model,"head")
	if head==null:return null
	var found:=[]
	for child in head.get_children():
		var mi:=child as MeshInstance3D
		if mi and mi.mesh:found.append(mi)
	return found[0] if found.size()==1 else null

## 整只模型的网格快照：模型内相对路径 → mesh。换错部位、增删实例都会在这里显形。
func snapshot(model:Node3D) -> Dictionary:
	var map:={}
	for node in model.find_children("*","MeshInstance3D",true,false):
		var mi:=node as MeshInstance3D
		if mi==null or mi.mesh==null:continue
		map[str(model.get_path_to(mi))]=mi.mesh
	return map

## 换网的路径列表；增删实例另计，不把「重复挂网」混进「换网」。
func mesh_diff(before:Dictionary,after:Dictionary) -> Array:
	var diff:=[]
	for path in before:
		if after.has(path) and (after[path] as Mesh).get_rid()!=before[path].get_rid():
			diff.append(path)
	return diff

func added_or_removed(before:Dictionary,after:Dictionary) -> int:
	var count:=0
	for path in before:
		if not after.has(path):count+=1
	for path in after:
		if not before.has(path):count+=1
	return count

func wardrobe_row(group:Node3D,i:int) -> Array:
	var row:=[]
	for slot in 6:row.append(int(group._current(i,slot)))
	return row

## 头/身体心：可见网格包围盒折算到角色局部后取中心。
func center_under(model:Node3D,joint:Node3D) -> Variant:
	var box:=AABB()
	var first:=true
	var to_model:Transform3D=model.global_transform.affine_inverse()
	for node in joint.find_children("*","MeshInstance3D",true,false):
		var mi:=node as MeshInstance3D
		if mi==null or mi.mesh==null or not mi.is_visible_in_tree():continue
		var part:=to_model*mi.global_transform*mi.mesh.get_aabb()
		box=part if first else box.merge(part)
		first=false
	return null if first else box.get_center()

func gap_of(model:Node3D) -> Variant:
	var head:=joint_of(model,"head")
	var body:=joint_of(model,"body")
	if head==null or body==null:return null
	var hc:Variant=center_under(model,head)
	var bc:Variant=center_under(model,body)
	if hc==null or bc==null:return null
	var delta:Vector3=hc-bc
	return {h=Vector2(delta.x,delta.z).length(),v=delta.y}

## 自身与祖先（到 model 为止）的变换全部有限。
func transforms_ok(node:Node3D,model:Node3D,label:String) -> void:
	var walk:Node3D=node
	while walk:
		var t:=walk.transform
		check(finite_vec(t.origin) and finite_vec(t.basis.x) and finite_vec(t.basis.y) and finite_vec(t.basis.z),"%s 变换应有限（%s）"%[label,walk.name])
		if walk==model:break
		walk=walk.get_parent() as Node3D

## 18 版头网是运行时生成的：包围盒与全部顶点应有限。
func mesh_ok(mesh:Mesh,label:String) -> void:
	var box:=mesh.get_aabb()
	check(finite_vec(box.position) and finite_vec(box.size),"%s 包围盒应有限"%label)
	var surfaces:=[]
	if mesh is ArrayMesh:
		var am:=mesh as ArrayMesh
		for s in am.get_surface_count():surfaces.append(am.surface_get_arrays(s))
	elif mesh is PrimitiveMesh:
		surfaces.append((mesh as PrimitiveMesh).get_mesh_arrays())
	else:
		check(false,"%s 网格类型 %s 暂不支持读取顶点"%[label,mesh.get_class()])
		return
	var any:=false
	for arrays in surfaces:
		var verts:Variant=arrays[Mesh.ARRAY_VERTEX]
		if verts==null:continue
		any=true
		for v in verts:
			if not finite_vec(v):
				check(false,"%s 顶点含非有限值 %s"%[label,str(v)])
				return
	check(any,"%s 没有可查的顶点"%label)

## 互动相位采样：可见性、18 版头网在位、自身与祖先变换有限、头身连接贴近该动作首相位基准。
## 基准取各动作 clock=0（循环在待机姿态衔接），穿搭收起前后头网高度不可比，不用待机值。
func sample_pair(group:Node3D,models:Array,base:Dictionary,round_rid:RID,label:String) -> void:
	var a:int=group.pair_a
	var b:int=group.pair_b
	for j in models.size():
		var want:bool=j==a or j==b
		check(models[j].visible==want,"%s：%s 应%s"%[label,HEROES[j],"可见" if want else "隐藏"])
	for idx in [a,b]:
		var model:Node3D=models[idx]
		var head:=joint_of(model,"head")
		if head==null:
			check(false,"%s：%s 头关节缺失"%[label,HEROES[idx]])
			continue
		var skull:=skull_of(model)
		if skull:
			transforms_ok(skull,model,"%s %s 头网"%[label,HEROES[idx]])
			if idx==2:check(skull.mesh.get_rid()==round_rid,"%s：Bibi 头网应仍是 18 版"%label)
		var gap:Variant=gap_of(model)
		if gap==null:
			check(false,"%s：%s 头/身网格不可测"%[label,HEROES[idx]])
			continue
		var ref:Dictionary=base[idx]
		var dh:float=float(gap.h)-float(ref.h)
		var dv:float=float(gap.v)-float(ref.v)
		check(absf(dh)<=H_TOL,"%s：%s 头心水平距应贴近该动作首相位 %.2f，实际 %.2f，偏移 %.2f"%[label,HEROES[idx],float(ref.h),float(gap.h),dh])
		check(absf(dv)<=V_TOL,"%s：%s 头心垂直差应贴近该动作首相位 %.2f，实际 %.2f，偏移 %.2f"%[label,HEROES[idx],float(ref.v),float(gap.v),dv])
		check(float(gap.v)>20.0,"%s：%s 头心应明显高于身体，垂直差 %.2f"%[label,HEROES[idx],float(gap.v)])

func run() -> void:
	var packed:=load(SCENE) as PackedScene
	if packed==null:
		push_error("主场景 %s 不存在或无法加载，无法回归"%SCENE)
		quit(1)
		return
	var group:=packed.instantiate() as Node3D
	if group==null or group.get_script()==null:
		push_error("主场景 %s 应实例化为挂 friends.gd 的 Node3D"%SCENE)
		if group:group.free()
		quit(1)
		return
	root.add_child(group)
	group.set_process(false)
	await process_frame
	var script:=group.get_script() as GDScript
	var cmap:Dictionary=script.get_script_constant_map() if script else {}
	# 接口契约：成员与方法齐全才继续，避免对缺失实现做动态访问时崩溃。
	var ok_contract:=true
	for member in ["bibi_new","selected","models","face_index","motion","clock","yaw","pair_index","pair_a","pair_b","hidden_clothes"]:
		if not (member in group):
			check(false,"缺少成员 %s"%member)
			ok_contract=false
	for method in ["set_bibi_new","select_hero","present","pair_action","leave_pair","action","_current"]:
		if not group.has_method(method):
			check(false,"缺少方法 %s"%method)
			ok_contract=false
	var flag:Variant=group.get("bibi_new")
	check(flag is bool and flag,"bibi_new 默认应为 true（18 版），实际 %s"%str(flag))
	check(int(group.selected)==-1,"默认应全员同框，selected 实际 %d"%int(group.selected))
	var ready:bool=ok_contract and flag is bool
	var models_v:Variant=group.get("models")
	if models_v is Array and models_v.size()==5:
		for m in models_v:
			if not (m is Node3D):ready=false
	else:
		ready=false
	if not ready:
		print("Bibi edition: 接口契约不符已逐项上报，跳过后续检查，%d checks，%d failed"%[checks,failed])
		group.free()
		quit(1)
		return
	var models:Array=models_v
	for i in 5:
		check(models[i].get("hero")==HEROES[i],"models[%d] 应是 %s"%[i,HEROES[i]])
		check(models.count(models[i])==1,"%s 实例被重复使用"%HEROES[i])
	var bibi:Node3D=models[2]
	var skull:=skull_of(bibi)
	if skull==null:
		check(false,"Bibi 头关节下应恰好有一个挂网格的 MeshInstance3D")
		print("Bibi edition: 头网格不可定位已上报，跳过后续检查，%d checks，%d failed"%[checks,failed])
		group.free()
		quit(1)
		return
	var original_head:=load(HEAD_RES) as Mesh
	if original_head==null:
		check(false,"17 版原头网格 %s 无法加载"%HEAD_RES)
		print("Bibi edition: 原头网格缺失已上报，跳过后续检查，%d checks，%d failed"%[checks,failed])
		group.free()
		quit(1)
		return
	# 首次打开：默认 18 版，头网应已经是缓存的 18 版生成网，而非仅标志为真。
	var first_round:Variant=group.get("bibi_round")
	check(first_round is ArrayMesh,"首次打开应已缓存 18 版 bibi_round 头网")
	if first_round is ArrayMesh:
		var cached_mesh:=first_round as Mesh
		mesh_ok(cached_mesh,"首次 18 版缓存头网")
		check(skull.mesh.get_rid()==cached_mesh.get_rid(),"首次打开头网应为 18 版缓存网")
	check(skull.mesh.get_rid()!=original_head.get_rid(),"首次打开不应仍是 17 版原头网")
	var initial_surface:=bibi.get("surface") as ShaderMaterial
	check(initial_surface!=null and bool(initial_surface.get_shader_parameter("round_bibi")),"默认 18 版应把 round_bibi 着色器参数置真")
	# 基线：默认 18 版五只网格快照、单看 Bibi 与标签，再验 B 无效。
	group.call("select_hero",2)
	check(int(group.selected)==2,"单看 Bibi 应 selected=2，实际 %d"%int(group.selected))
	for j in 5:
		check(models[j].visible==(j==2),"单看 Bibi 时只有 Bibi 可见")
	check(str(v_button(group)).contains("17 版") and not str(v_button(group)).contains("19"),"默认 18 版时右上按钮应提供「看 17 版」且不出现 19 版，实际「%s」"%v_button(group))
	check(str(hint(group)).contains("18 版") and not str(hint(group)).contains("19"),"默认 18 版时单人标签应显示 18 版且不出现 19 版，实际「%s」"%hint(group))
	var all_models:={}
	for i in 5:all_models[i]=snapshot(models[i])
	for node in (group.get("hud") as Node).get_children():
		var button:=node as Button
		if button:
			check(not button.text.contains("19 版"),"单看 Bibi 不应再出现 19 版按钮，实际「%s」"%button.text)
	# 单看 Bibi 按 B 无效：不再有 19 版，版本、头网、标签与网格均不变。
	key(group,KEY_B)
	check(bool(group.bibi_new),"单看 Bibi 按 B 不应退出默认 18 版，实际 bibi_new=%s"%str(group.get("bibi_new")))
	var after_b:=snapshot(bibi)
	check(mesh_diff(all_models[2],after_b).is_empty() and added_or_removed(all_models[2],after_b)==0,"单看 Bibi 按 B 不应更换任何网格")
	if first_round is ArrayMesh:
		check(skull.mesh.get_rid()==(first_round as Mesh).get_rid(),"单看 Bibi 按 B 后头网应仍是默认 18 版缓存网")
	check(str(v_button(group)).contains("17 版") and not str(v_button(group)).contains("19"),"按 B 后按钮仍应提供「看 17 版」且不出现 19 版，实际「%s」"%v_button(group))
	check(str(hint(group)).contains("18 版") and not str(hint(group)).contains("19"),"按 B 后标签仍应显示 18 版且不出现 19 版，实际「%s」"%hint(group))
	key(group,KEY_G)
	check(group.bibi_soft and skull.mesh!=first_round and hint(group).contains("圆颊"),"G 应切到圆颊试样")
	check(group.soft_button.visible and group.soft_button.text.contains("18 版"),"试样应提供回 18 版的按钮")
	key(group,KEY_G)
	check(not group.bibi_soft and skull.mesh==first_round,"再次按 G 应恢复默认 18 版")
	# 再按 V 切到 17 版，接入既有 17/18 切换回归。
	key(group,KEY_V)
	check(not bool(group.bibi_new),"单看 Bibi 首次按 V 应切到 17 版，实际 bibi_new=%s"%str(group.get("bibi_new")))
	check(skull.mesh.get_rid()==original_head.get_rid(),"按 V 切 17 版后头网应回 17 版原资源")
	check(initial_surface==null or initial_surface.get_shader_parameter("round_bibi")==false,"按 V 切 17 版后 round_bibi 应为假")
	check(str(v_button(group)).contains("18 版") and not str(v_button(group)).contains("19"),"17 版时右上按钮应提供「看 18 版」且不出现 19 版，实际「%s」"%v_button(group))
	check(str(hint(group)).contains("17 版") and not str(hint(group)).contains("19"),"17 版时单人标签应显示 17 版且不出现 19 版，实际「%s」"%hint(group))
	# 基线：17 版快照、三只小兔待机头身基准、Bibi 穿搭/表情/动作与五只初始（18 版）网格快照。
	var base17:=snapshot(bibi)
	check(base17.size()>1,"17 版快照应包含头网与身体网格")
	var idle_ok:=true
	for i in 3:
		group.call("select_hero",i)
		group.set("motion","idle")
		group.set("clock",0.0)
		group.call("present")
		var g:Variant=gap_of(models[i])
		if g==null:
			check(false,"%s 待机头/身网格不可测"%HEROES[i])
			idle_ok=false
		else:
			check(float(g.v)>20.0 and float(g.v)<140.0,"%s 待机头心垂直差应在 20～140，实际 %.2f"%[HEROES[i],float(g.v)])
	check(idle_ok,"待机基准应可测")
	group.call("select_hero",2)
	group.call("present")
	var outfit:=wardrobe_row(group,2)
	var face0:=int(group.face_index)
	var motion0:=str(group.motion)
	check(str(v_button(group)).contains("18 版"),"17 版时右上按钮应提供「看 18 版」，实际「%s」"%v_button(group))
	check(str(hint(group)).contains("17 版"),"17 版时单人标签应显示 17 版，实际「%s」"%hint(group))
	# 单看 Bibi 按 V：原位换头网，其余网格、四位伙伴、穿搭、表情分毫不动。
	key(group,KEY_V)
	check(bool(group.bibi_new),"单看 Bibi 按 V 应切到 18 版，实际 bibi_new=%s"%str(group.get("bibi_new")))
	var after:=snapshot(bibi)
	var diff:=mesh_diff(base17,after)
	check(diff.size()==1,"18 版应只替换一张头网，实际 %s"%str(diff))
	check(added_or_removed(base17,after)==0,"18 版不应增删网格实例")
	check(skull_of(bibi)==skull,"换网应发生在原实例上（原位切换，不叠放）")
	if diff.size()==1:
		var swapped:=bibi.get_node(diff[0]) as MeshInstance3D
		check(swapped!=null and swapped.get_parent()==joint_of(bibi,"head"),"被替换的网格应挂在头关节下")
	var round_mesh:Variant=group.get("bibi_round")
	check(round_mesh is ArrayMesh,"切回 18 版应复用已缓存的 bibi_round 网格")
	if round_mesh is ArrayMesh and first_round is ArrayMesh:
		check((round_mesh as Mesh).get_rid()==(first_round as Mesh).get_rid(),"切回 18 版应复用首次缓存的同一张 bibi_round 头网")
	var round_rid:=RID()
	if round_mesh is Mesh:
		round_rid=(round_mesh as Mesh).get_rid()
		check(skull.mesh.get_rid()==round_rid,"头网应换成 18 版生成网")
		mesh_ok(round_mesh as Mesh,"18 版头网")
	var surface:=bibi.get("surface") as ShaderMaterial
	check(surface!=null and bool(surface.get_shader_parameter("round_bibi")),"18 版应把 round_bibi 着色器参数置真")
	check(str(bibi.get("hero"))=="Bibi","18 版 models[2] 的 hero 仍应是 Bibi")
	check(int(group.face_index)==face0 and str(group.motion)==motion0,"切换版本不应改表情与单人动作")
	check(wardrobe_row(group,2)==outfit,"切换版本不应改穿搭")
	for i in 5:
		if i==2:continue
		var cur:=snapshot(models[i])
		check(mesh_diff(all_models[i],cur).is_empty() and added_or_removed(all_models[i],cur)==0,"切换 Bibi 版本不应改动 %s 的网格"%HEROES[i])
	check(str(v_button(group)).contains("17 版"),"18 版时右上按钮应提供「看 17 版」，实际「%s」"%v_button(group))
	check(str(hint(group)).contains("18 版"),"18 版时单人标签应显示 18 版，实际「%s」"%hint(group))
	# 再按 V：完整还原 17 版。
	key(group,KEY_V)
	check(not bool(group.bibi_new),"再按 V 应回 17 版，实际 bibi_new=%s"%str(group.get("bibi_new")))
	var restored:=snapshot(bibi)
	check(mesh_diff(base17,restored).is_empty() and added_or_removed(base17,restored)==0,"切回 17 版应完整还原全部网格（旧版保留）")
	check(skull_of(bibi)==skull and skull.mesh.get_rid()==original_head.get_rid(),"切回后头网应还原为原实例上的 17 版资源")
	check(surface==null or surface.get_shader_parameter("round_bibi")==false,"回 17 版后 round_bibi 应为假")
	check(str(v_button(group)).contains("18 版"),"17 版时右上按钮应提供「看 18 版」")
	check(str(hint(group)).contains("17 版"),"17 版时单人标签应显示 17 版")
	# 重复切换：奇偶一致、实例数恒定、UI 版本标记唯一。
	var base_count:int=base17.size()
	var head_children:int=joint_of(bibi,"head").get_child_count()
	var steady:=true
	for k in 6:
		key(group,KEY_V)
		var on:=k%2==0
		var state:bool=bool(group.bibi_new)
		check(state==on,"第 %d 次按 V 后 bibi_new 应为 %s，实际 %s"%[k+1,str(on),str(state)])
		var cur:=snapshot(bibi)
		steady=steady and cur.size()==base_count and added_or_removed(base17,cur)==0
		var expect:=1 if on else 0
		check(mesh_diff(base17,cur).size()==expect,"第 %d 次按 V 后相对 17 版应换 %d 张头网，实际 %s"%[k+1,expect,str(mesh_diff(base17,cur))])
		if on and round_mesh is Mesh:
			check(skull_of(bibi).mesh.get_rid()==round_rid,"第 %d 次进入 18 版应复用同一张生成网，不重复新建"%(k+1))
		var tip:=str(hint(group))
		var show_new:bool=tip.contains("18 版")
		var show_old:bool=tip.contains("17 版")
		check(show_new==on and show_old!=on,"第 %d 次按 V 后标签版本应唯一，实际「%s」"%[k+1,tip])
	check(steady,"重复切换期间网格实例数不应变化（无重复展示）")
	check(joint_of(bibi,"head").get_child_count()==head_children,"重复切换不应在头关节下重复挂节点")
	check(models.size()==5 and models[2]==bibi,"重复切换不应增减模型或更换 models[2]")
	# 退出单看保留版本；全员按 V 走背面不切版本；重新单看仍是 18 版。
	key(group,KEY_V)
	check(bool(group.bibi_new),"重复切换收尾再按一次应停在 18 版")
	group.call("select_hero",-1)
	check(bool(group.bibi_new),"退出单看不应重置版本")
	check(mesh_diff(base17,snapshot(bibi)).size()==1,"退出单看后 Bibi 仍是 18 版网格")
	for j in 5:
		check(models[j].visible,"回全员后 %s 应可见"%HEROES[j])
	var yaw0:float=float(group.yaw)
	key(group,KEY_V)
	check(bool(group.bibi_new),"全员按 V 不应切换 Bibi 版本")
	check(not is_equal_approx(float(group.yaw),yaw0),"全员按 V 应旋转背面而非切版本")
	group.call("select_hero",2)
	check(bool(group.bibi_new),"重新单看应保留 18 版")
	check(str(hint(group)).contains("18 版"),"重新单看标签应显示 18 版")
	# 互动四动作×多相位顺序采样（默认顺序，Bibi 为先）：版本保留，只临时收穿搭。
	group.call("pair_action",0)
	check(int(group.pair_index)==0,"应进入贴贴互动")
	check(int(group.pair_a)==2 and int(group.pair_b)!=2 and int(group.pair_b) in [0,1],"单看 Bibi 进互动应以 Bibi 为先且搭档不同：(a=%d,b=%d)"%[int(group.pair_a),int(group.pair_b)])
	var hidden:Array=group.hidden_clothes.duplicate()
	check(hidden.size()>=10,"进入互动应收起小兔们的节日穿搭，实际 %d 件"%hidden.size())
	for obj in hidden:
		check(not (obj as Node3D).visible,"互动中 %s 应收起"%obj.name)
	check(mesh_diff(base17,snapshot(bibi)).size()==1,"互动中 Bibi 头网仍是 18 版（版本保留，临时原造型只收穿搭）")
	var rows:=wardrobe_row(group,2)
	key(group,KEY_V)
	check(bool(group.bibi_new),"互动中按 V 不应切换版本")
	var duration:=5.0
	if cmap.has("PAIR_DURATION"):duration=float(cmap["PAIR_DURATION"])
	for action_index in 4:
		group.call("pair_action",action_index)
		check(int(group.pair_index)==action_index,"应能切到「%s」，pair_index=%d"%[PAIR_NAMES[action_index],int(group.pair_index)])
		check(int(group.hidden_clothes.size())==hidden.size(),"同场换动作不应重复收起或穿回穿搭")
		group.set("clock",0.0)
		group.call("present")
		var ref:={}
		for idx in [int(group.pair_a),int(group.pair_b)]:
			var g:Variant=gap_of(models[idx])
			if g==null:
				check(false,"%s 首相位：%s 头/身网格不可测"%[PAIR_NAMES[action_index],HEROES[idx]])
				ref[idx]={h=0.0,v=70.0}
			else:ref[idx]=g
		for phase in PHASES:
			if phase>=duration-.001:continue
			group.set("clock",phase)
			group.call("present")
			sample_pair(group,models,ref,round_rid,"%s %.2f 秒"%[PAIR_NAMES[action_index],phase])
	check(wardrobe_row(group,2)==rows,"互动期间穿搭数据不应被改写")
	group.call("leave_pair")
	check(int(group.pair_index)==-1,"leave_pair 应回到单人画面")
	check(group.hidden_clothes.is_empty(),"退出互动应清空收起记录")
	for obj in hidden:
		check((obj as Node3D).visible,"退出互动应穿回 %s"%obj.name)
	check(wardrobe_row(group,2)==outfit,"退出互动后穿搭应原样保留")
	check(bool(group.bibi_new) and skull_of(bibi).mesh.get_rid()==round_rid,"退出互动应保留 18 版头网")
	# 18 版头网随单人动作：走路三相位变换有限、头网不变。
	group.call("action",1)
	check(str(group.motion)=="walk","应能切到走路，实际 %s"%str(group.motion))
	for phase in [0.0,.27,.61]:
		group.set("clock",phase)
		group.call("present")
		var head:=joint_of(bibi,"head")
		if head:transforms_ok(head,bibi,"走路 %.2f 秒 头关节"%phase)
		var walking:=skull_of(bibi)
		if walking:
			transforms_ok(walking,bibi,"走路 %.2f 秒 头网"%phase)
			check(walking.mesh.get_rid()==round_rid,"走路 %.2f 秒 头网应仍是 18 版"%phase)
	group.call("action",0)
	group.set("clock",0.0)
	group.call("present")
	# set_bibi_new 接口与幂等；收尾完整回到初始场景。
	group.call("set_bibi_new",false)
	check(not bool(group.bibi_new),"set_bibi_new(false) 应回 17 版")
	var off:=snapshot(bibi)
	check(mesh_diff(base17,off).is_empty() and added_or_removed(base17,off)==0,"set_bibi_new(false) 应完整还原网格")
	group.call("set_bibi_new",false)
	check(snapshot(bibi).size()==base_count,"重复 set_bibi_new(false) 不应改动网格")
	group.call("set_bibi_new",true)
	check(bool(group.bibi_new) and mesh_diff(base17,snapshot(bibi)).size()==1,"set_bibi_new(true) 应回 18 版")
	group.call("set_bibi_new",true)
	var again:=snapshot(bibi)
	check(again.size()==base_count and added_or_removed(base17,again)==0,"重复 set_bibi_new(true) 不应重复挂网")
	group.call("select_hero",-1)
	for i in 5:
		var cur:=snapshot(models[i])
		check(mesh_diff(all_models[i],cur).is_empty() and added_or_removed(all_models[i],cur)==0,"收尾后 %s 的网格应与初始场景完全一致"%HEROES[i])
	var final_mesh:=snapshot(bibi)
	check(bool(group.bibi_new) and mesh_diff(base17,final_mesh).size()==1 and added_or_removed(base17,final_mesh)==0,"收尾后应回到默认 18 版（bibi_new=true 且头网为 18 版）")
	print("Bibi edition: %d checks，%d failed"%[checks,failed])
	group.free()
	quit(1 if failed else 0)
