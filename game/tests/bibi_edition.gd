extends SceneTree
## 直接实例化、预览、动作和穿搭都必须保留四视图定稿。
const SCENE:="res://nobi_study/friends.tscn"
const HEAD_RES:="res://nobi_study/bibi_turn.res"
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

## 精修版头网是运行时生成的：包围盒与全部顶点应有限。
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

## 互动相位采样：可见性、精修版头网在位、自身与祖先变换有限、头身连接贴近该动作首相位基准。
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
			if idx==2:check(skull.mesh.get_rid()==round_rid,"%s：Bibi 头网应仍是 精修版"%label)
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
	var models:Array=group.models
	var bibi:Node3D=models[2]
	check(models.size()==5 and group.selected==-1,"默认应全员同框")
	var skull:=skull_of(bibi)
	# 资源名和 RID 一致仍可能装回精修前的网格，另量白耳半侧的颊峰与后脑。
	var cheek:=-INF
	var crown:=INF
	for p:Vector3 in skull.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if p.x>=0.:continue
		if absf(p.y+20.)<2.:cheek=maxf(cheek,p.z*.84)
		if absf(p.y-50.)<2.:crown=minf(crown,p.z*.84)
	check(absf(cheek-63.29)<1.,"Bibi 侧脸颊峰偏离精修轮廓")
	check(absf(crown+51.57)<1.,"Bibi 后脑偏离精修轮廓")
	if skull==null:
		check(false,"Bibi 头关节下应恰好有一个挂网格的 MeshInstance3D")
		print("Bibi edition: 头网格不可定位已上报，跳过后续检查，%d checks，%d failed"%[checks,failed])
		group.free()
		quit(1)
		return
	var refined:=load(HEAD_RES) as Mesh
	var round_rid:=refined.get_rid()
	var direct:=preload("res://nobi_study/nobi.gd").new()
	direct.hero="Bibi"
	root.add_child(direct)
	check(skull.mesh==refined and skull_of(direct).mesh==refined,"直接加载和场景必须使用同一份定稿")
	for model in [direct,bibi]:
		check(model.surface.get_shader_parameter("marking")==2,"Bibi 毛色序号错误")
		check(model.surface.get_shader_parameter("round_bibi")==true,"未启用长垂耳接触变形")
		check(model.outline.get_shader_parameter("folded_ear")==true,"垂耳描边丢失")
		check(model.outline.get_shader_parameter("round_bibi")==true,"描边与毛色不一致")
		mesh_ok(skull_of(model).mesh,"Bibi")
	direct.free()
	group.call("select_hero",2)
	check(hint(group).contains("精修版"),"单看 Bibi 应标明精修版")
	check(v_button(group).contains("背面"),"V 应只查看背面")
	var initial:=snapshot(bibi)
	var outfit:=wardrobe_row(group,2)
	for code in [KEY_H,KEY_G,KEY_V,KEY_V]:
		key(group,code)
		check(skull_of(bibi).mesh==refined,"键盘操作不应改变定稿")
		check(mesh_diff(initial,snapshot(bibi)).is_empty() and added_or_removed(initial,snapshot(bibi))==0,"键盘操作改变了网格")
	check(wardrobe_row(group,2)==outfit,"预览不可改穿搭")
	# 互动四动作×多相位顺序采样（默认顺序，Bibi 为先）：版本保留，只临时收穿搭。
	group.call("pair_action",0)
	check(int(group.pair_index)==0,"应进入贴贴互动")
	check(int(group.pair_a)==2 and int(group.pair_b)!=2 and int(group.pair_b) in [0,1],"单看 Bibi 进互动应以 Bibi 为先且搭档不同：(a=%d,b=%d)"%[int(group.pair_a),int(group.pair_b)])
	var hidden:Array=group.hidden_clothes.duplicate()
	check(hidden.size()>=10,"进入互动应收起小兔们的节日穿搭，实际 %d 件"%hidden.size())
	for obj in hidden:
		check(not (obj as Node3D).visible,"互动中 %s 应收起"%obj.name)
	check(mesh_diff(initial,snapshot(bibi)).is_empty(),"互动中 Bibi 头网仍是 精修版（版本保留，临时原造型只收穿搭）")
	var rows:=wardrobe_row(group,2)
	key(group,KEY_V)
	check(skull_of(bibi).mesh==refined,"互动中按 V 不应切换版本")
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
	check(skull_of(bibi).mesh.get_rid()==round_rid,"退出互动应保留 精修版头网")
	# 精修版头网随单人动作：走路三相位变换有限、头网不变。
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
			check(walking.mesh.get_rid()==round_rid,"走路 %.2f 秒 头网应仍是 精修版"%phase)
	group.call("action",0)
	group.set("clock",0.0)
	group.call("present")
	group.call("select_hero",-1)
	check(skull_of(bibi).mesh==refined,"返回全员仍使用定稿")
	print("Bibi edition: %d checks，%d failed"%[checks,failed])
	group.free()
	quit(1 if failed else 0)
