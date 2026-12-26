extends RefCounted
## 街坊换班时沿用同一套花色。只拷贝实例缓冲，所有猫、熊等共用原有网格和表情图。
## 生活入口保留每位街坊的衣帽、脸部花纹和手持物。整身 GLB 仅供独立对照。
const Walk=preload("res://snow_street/walker_hats.gd")
const Trade=preload("res://snow_street/vendor_hats.gd")
const Counter=preload("res://snow_street/counter_mitts.gd")
const Knits=preload("res://snow_street/neighbor_knits.gd")
const Hoof=preload("res://snow_street/orchard_paws.gd")
const Paddle=preload("res://snow_street/riverside_paws.gd")
const Orchard=preload("res://snow_street/orchard_folk.gd")
const River=preload("res://snow_street/riverside_folk.gd")
# 0..28 是沿原有路线出行的居民，29..39 摊主，40..62 对应各店。栗香记始终是同一位小熊。
# 街口、长街、桥面、北街各留出新旧面孔。参照旧骨架保留交互位置、脚底和营业时间。
# 常来信的六位必须取同一物种。6 和 11 号路人已经换成别的街坊，不能再用回信次序推算。
const REGULARS:={"栗色小熊":0,"赤狐":7,"三花猫":8,"大熊猫":9,"垂耳犬":10,"花栗鼠":17}
const TYPES:={
	2:6,3:9,6:10,11:7,12:8,16:11,
	19:6,21:8,22:9,23:11,24:10,27:7,
	30:10,31:6,36:11,37:7,39:9,
	40:11,42:7,46:9,48:10,49:8,56:6,57:11,59:8,61:10}
const WINTER:=[
	["8a52396d3e2f","a6674666372f","704e48603e38","bb7840854630","916545614032"],
	["efc693ac7045","deb08b965f42","fbdaa5c27b4c","ddad7a9a5c3e","bf9784785540"],
	["9685784f4140","70777d403e44","ae82704e403e","a48c71513f39","888e9043414b"],
	["34486a23334d","49587527324d","2e3949302a36","455b6d2a374f","365269242f43"],
	["a56941834b34","c6916459382c","9f6649693e2b","80503b553122","b08264634433"],
	["c78a53824f38","ba71456e4436","dc9b5d9b5a39","ac7456764535","d2a67a8d573c"]]
const ASH:=[ # 原毛色、爪、衣服、围巾
	["c68762","81523d","9e4439","406e61"],["f2964c","653d34","336f6d","4f8079"],
	["fff5e7","544344","ae454a","ab4350"],["fff9ef","3f3941","52809a","c6544b"],
	["f6d397","82432d","687e51","365d81"],["d49659","8f4a2d","a64632","af4733"]]
# 同一族的不同底毛、耳尖与脚掌。三花猫、熊猫、松鼠等的面部花纹另沿曲面上色。
const FUR:=[
	["c6876281523d","f4e2c4b68158","a969476f4339","ddaa6c814633","b988797a5245","ac896b603d3b","f1cb968f553d","91604b683f31","e6b18d9a6550","d0ab8b815447"],
	["f2964c653d34","d86a4264322c","eedac8a37064","d39767633a2e","f6bf66554038","b66544633730","d2b994896052","ffb67c70413b","e47939784a3c","e9a781774733"],
	["fff5e7544344","ede5d49c6859","f6ce865e4941","f7ede482737b","ffefdab66d48","ebd7bc724741","f2d19484543c","f6f4e99c8166","f7e6cd666370","fff6df744641"],
	["fff9ef3f3941","f3dfc4543836","fff2dd454355","f9ecdd6d473b","fff7e0524242","e5dfd848474c","fffaf8604c40","f7debe794739","f8f3da3b3336","f6e7d44e4656"],
	["f6d39782432d","fff3db856557","e8ab74774a44","d6a97962382e","f4e5cc595360","cea27e805241","ffe6baaa6543","ddb988885e4a","f5d6c2785043","e7c7975c4540"],
	["d496598f4a2d","cb895b7b4634","c5a68e705349","eab36f934531","dc9c77a5573a","b57e5c663937","e6b996805642","d2ad80834a27","bf765c854039","deb283955831"]]
# 不是按物种循环。绒衣与领巾根据当日配饰互相呼应。
const COATS:=[
	"a04439457251","427369edba80","b85a50dcb26a","56849bbc5144","4766809cccd7","99573ace422e",
	"407164d6a344","825570ed9687","647e9ab8464a","4559726c9ec1","af6846ebd68a","a74248edbb90",
	"6c8251be6e3d","ac5469759f98","743944eab665","835051d86757","597650daac47","98533741725f",
	"42745ed24633","9046394a796d","b85362f4ca9b","60768ed18847","d4964d798b49","558096ad4641",
	"535679cc9446","d089536a7450","b8483d457261","417877d75e44","354c72e9aa53"]
const CART:=[
	"8c392fe6bb67","274c6ad57d37","854052ffc797","517758dec587","9a4d37e3c375","38616fefefcc",
	"824133cc9266","3b5b45efd386","a83e39f6ebcd","a2643a538c8a","465578be4d4c"]
const DINING:=[
	"973638f9eacd","335562e7dfbd","7c492cc78436","b76344417e77","507f55ebca8d","935672f3bc81",
	"386778e29950","475684c5564a","cd5f3ad6a658","61816aebd39a"]
const SHOPS:=[
	"477864dcaa79","2e5b4df6d376","b95369eecbb2","747450f2d886","ac653be8c697","784839caa171",
	"2d5167e0e8dd","8e4234f3d799","425979d9d3b0","716155e2b867","457533db9043","ae5036efc46e",
	"963d32f5bb62","","b44151f6dba2","537557d9ad66","355978edb568","317571d3e2d5",
	"337158fcf4da","a5493b6f959f","394756a36a56","407994f6ddd1","79513fc6905a"]
var counts:=[0,0,0,0,0,0,0,0,0,0,0,0]

# ---- 标准 GLB 街坊资产（待办 3.1）----
# 12 种物种编号 → 标准模。测试可单独开启，不根据文件存在与否自动换装。
const PREVIEW_GLB := "winter/preview_neighbor_glb"
const LOOKS := "res://art/creatures/winter_looks.res"
const LOOK_VERSION := 2
const BAKE_LOOKS := "winter/bake_neighbor_looks"
var looks:Dictionary={}
const GLBS:={
	0:"res://art/creatures/neighbor_bear.glb",
	1:"res://art/creatures/neighbor_fox.glb",
	2:"res://art/creatures/neighbor_calico.glb",
	3:"res://art/creatures/neighbor_panda.glb",
	4:"res://art/creatures/neighbor_dog.glb",
	5:"res://art/creatures/neighbor_chipmunk.glb",
	6:"res://art/creatures/neighbor_hedgehog.glb",
	7:"res://art/creatures/neighbor_sheep.glb",
	8:"res://art/creatures/neighbor_raccoon.glb",
	9:"res://art/creatures/neighbor_penguin.glb",
	10:"res://art/creatures/neighbor_otter.glb",
	11:"res://art/creatures/neighbor_deer.glb"}
static var _glb_cache:={} # species → PackedScene（加载失败缓存 null，避免反复重试）
static var _glb_bounds_cache:={} # species → {h, min_y}（资产包围盒，脚底贴地与缩放校准用）

static func _glb_pack(species:int)->PackedScene:
	if _glb_cache.has(species):return _glb_cache[species]
	var scene:PackedScene=null
	var path:String=GLBS.get(species,"")
	if path!="" and ResourceLoader.exists(path):
		var loaded:=ResourceLoader.load(path)
		if loaded is PackedScene:scene=loaded
	_glb_cache[species]=scene
	return scene

# 资产按规范底面中心归零（min_y=0）、面向 +Z。这里只回读实际包围盒，做精确校准。
static func _glb_bounds(species:int)->Dictionary:
	if _glb_bounds_cache.has(species):return _glb_bounds_cache[species]
	var out:={"h":0.,"min_y":0.}
	var scene:=_glb_pack(species)
	if scene!=null:
		var inst:=scene.instantiate()
		if inst!=null:
			var lo:=Vector3.INF
			var hi:=Vector3(-INF,-INF,-INF)
			var stack:=[inst]
			while not stack.is_empty():
				var cur:Node=stack.pop_back()
				for child in cur.get_children():stack.append(child)
				# 只量网格节点；Skeleton3D 也是 VisualInstance3D，会把骨盒算进包围盒。
				if cur is MeshInstance3D:
					var box:=(cur as MeshInstance3D).get_aabb()
					if box.size.length_squared()<=0.:continue
					var rel:=Transform3D.IDENTITY
					var walk:Node=cur
					while walk!=null and walk!=inst:
						if walk is Node3D:rel=(walk as Node3D).transform*rel
						walk=walk.get_parent()
					var wb:=rel*box
					lo=lo.min(wb.position)
					hi=hi.max(wb.end)
			if hi.y>lo.y:out={"h":hi.y-lo.y,"min_y":lo.y}
			inst.free()
	_glb_bounds_cache[species]=out
	return out

func install(g,b)->void:
	# 一次安装只复用本次场景的选择，避免换到预览或重新烘焙时沿用旧库。
	looks={}
	counts.fill(0)
	if not ProjectSettings.get_setting(PREVIEW_GLB,false) and not ProjectSettings.get_setting(BAKE_LOOKS,false) and ResourceLoader.exists(LOOKS):
		var library:=load(LOOKS)
		if library and library.get_meta("format",0)==LOOK_VERSION and library.get_meta("looks",false) is Dictionary:
			looks=library.get_meta("looks")
	for key in g.folk:
		var hat:int=4 if key==22 else (5 if key==23 else (28 if key==18 else key))
		_street(g,b,g.folk[key],hat)
	for i in g.strollers.size():_street(g,b,g.strollers[i],18+i)
	for i in CART.size():
		var clerk:Node3D=g.keepers[12+i]
		var head:Node3D=clerk.get_node("Head")
		var data:=_outfit(clerk,29+i,CART[i])
		if _dressed(clerk,data,g.surface):continue
		b.begin(head,g.surface)
		if data.kind>=6:_wild(b,clerk,data,true)
		b.parent=head
		b.frame=data.pose
		if data.kind in [6,7,11]:_pin(b,data.kind,i)
		else:Trade.cart(b,i)
		# 围裙绑在躯干，器具跟左爪，不受转头影响。
		b.parent=clerk.get_node("Torso")
		b.frame=Transform3D(data.pose.basis,Vector3.UP*.032)
		if data.kind<6:_bib(b,i)
		b.parent=clerk.get_node("PawL")
		_tool(b,i)
		b.finish()
	for zone in range(6,29):
		if zone==19:continue
		var clerk:Node3D=g.art.stores.get_node("Room%d/Clerk"%zone)
		var data:=_outfit(clerk,40+zone-6,SHOPS[zone-6])
		_crown(g,b,clerk,data,zone)
		# 窗口店员在换装之前就已经复制到街景中。晚班新实例会从室内直接继承。
		if g.art.shift.on_street.has(zone):
			var back:Node3D=g.art.shift.on_street[zone]
			_outfit(back,40+zone-6,SHOPS[zone-6],data.which)
			_crown(g,b,back,data,zone)
	for i in g.dining.size():
		_outfit(g.dining[i],63+i,DINING[i])

func _street(g,b,body:Node3D,index:int)->void:
	var data:=_outfit(body,index,COATS[index])
	preload("res://snow_street/neighbor_walk.gd").contact(body,data.pose.basis.x.x)
	if _dressed(body,data,g.surface):return
	b.begin(body.get_node("Head"),g.surface)
	b.frame=data.pose
	if data.kind>=6:
		_wild(b,body,data,true)
		b.parent=body.get_node("Head")
		b.frame=data.pose
		if index in [19,23,24,27]:_pin(b,data.kind,index)
	elif index==28:_postman(b)
	else:Walk.build(b,index)
	if index in [1,4,7,10,13,16,20,22,25,27]:
		b.parent=body.get_node("PawL")
		b.frame=Transform3D(data.pose.basis,Vector3.UP*.032)
		_parcel(b,index)
	b.finish()

func _crown(g,b,body:Node3D,data:Dictionary,zone:int)->void:
	if _dressed(body,data,g.surface):return
	b.begin(body,g.surface)
	if data.kind>=6:_wild(b,body,data,false)
	b.parent=body
	b.frame=data.pose
	if data.kind in [6,7,11]:_pin(b,data.kind,zone)
	else:
		if data.kind>=6:
			Knits.headband(b,zone,data.dye)
			var offset:=Vector3(0.,-.135,-.014) if zone==25 else Vector3(0.,.0,.018)
			b.frame=b.frame.translated_local(offset)
		Trade.shop(b,zone)
	b.finish()

# 离线生成的衣帽、手持物和冬季动物部件只挂到已有的关节上。
# 身份、肤色或关节有变动就整套回退，避免上一版的帽子套在新头型上。
func _dressed(body:Node3D,data:Dictionary,surface:ShaderMaterial)->bool:
	if data.kind>=6:
		if not body.has_node("Tail"):
			var tail:=Node3D.new()
			tail.name="Tail"
			body.add_child(tail)
		if data.uid==61:body.set_meta("laundry_tail","Tail")
	if body.has_meta(&"winter_glb"):return true
	if ProjectSettings.get_setting(BAKE_LOOKS,false):
		body.set_meta(&"winter_pattern",data)
		return false
	var look:Variant=looks.get(data.uid)
	if not look is Dictionary or look.get("pattern")!=data:return false
	var parts:Variant=look.get("parts")
	if not parts is Array or parts.is_empty() or parts.size()!=look.get("count"):return false
	# 先验完整套，再一次挂上。批次缓冲由离线烘焙和进包测试核对，不在绘制时读回。
	var anchors:={}
	for part in parts:
		if not part is Array or part.size()!=3 or not part[0] is NodePath or not part[1] is StringName or not part[2] is MultiMesh:return false
		var path:NodePath=part[0]
		var label:=String(part[1])
		if path.is_empty() or path.is_absolute() or path.get_subname_count()>0 or label.is_empty() or label.validate_node_name()!=label:return false
		var joint:=body.get_node_or_null(path)
		if not joint is Node3D or (joint!=body and not body.is_ancestor_of(joint)):return false
		var key:=str(body.get_path_to(joint))+"/"+label
		if anchors.has(key) or joint.has_node(NodePath(label)):return false
		anchors[key]=joint
		var mm:=part[2] as MultiMesh
		if not mm or not mm.mesh or mm.instance_count<=0 or mm.visible_instance_count==0 or mm.transform_format!=MultiMesh.TRANSFORM_3D or not mm.use_custom_data:return false
	for part in parts:
		var model:=MultiMeshInstance3D.new()
		model.name=part[1]
		model.multimesh=part[2]
		model.material_override=surface
		body.get_node(part[0]).add_child(model)
	body.set_meta(&"winter_look",data.uid)
	return true

# 头部网格自身的尺寸、偏移和朝向来自烘焙数据。相同物种也有大小不同的个体。
func _outfit(root:Node3D,uid:int,dye:String,which:=-1)->Dictionary:
	var parts:=root.find_children("Batch*","MultiMeshInstance3D",true,false)
	var anchor:=Transform3D.IDENTITY
	var kind:=-1
	for item:MultiMeshInstance3D in parts:
		var mm:MultiMesh=item.multimesh
		if mm==null or mm.instance_count<=0:continue
		# 旧烘焙的实例数据在 resource 侧 buffer，新烘焙只写实例接口；两处按序兜底读取。
		var buf:=mm.get_buffer()
		var buffered:=buf.size()>=mm.instance_count*16
		for n in mm.instance_count:
			var xf:Transform3D
			var tag:float
			if buffered:
				var i:=16*n
				xf=Transform3D(
					Vector3(buf[i],buf[i+1],buf[i+2]),Vector3(buf[i+4],buf[i+5],buf[i+6]),
					Vector3(buf[i+8],buf[i+9],buf[i+10]),Vector3(buf[i+3],buf[i+7],buf[i+11]))
				tag=buf[i+15]
			else:
				xf=mm.get_instance_transform(n)
				tag=mm.get_instance_custom_data(n).a
			var t:=roundi(tag)
			if t<64 or t>=70:continue
			kind=t-64
			anchor=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*xf.basis.x.length()),xf.origin)
			break
		if kind>=0:break
	if kind<0:
		# 批次既无本地缓冲也无实例数据（烘焙缺失/并行重烘焙半成品）时降级：
		# 保持程序化模型原样，跳过冬装与标准模接入，不中断场景装载。
		push_warning("winter_neighbors: %s 批次缺实例数据，跳过换装" % str(root.name))
		return {"uid":uid,"dye":dye,"pose":Transform3D(),"which":which,"kind":0,"color":"","shade":""}
	var species:int=TYPES.get(uid,kind)
	# 不继承旧模型的体型。固定身量跟着角色走，摊主和窗内外店员共用自己的比例。
	var k0:=anchor.basis.x.x
	if species>=6 and uid<40:
		var meter:float=[.536,.551,.568,.464,.557,.561][species-6]
		if uid>=18 and uid<29:meter*=1.033 if species in [6,11] else (.989 if species==9 else .96)
		root.scale=Vector3.ONE*meter*(.865 if uid>=29 else 1.)/k0
		var head:Node3D=root.get_node("Head")
		head.scale=Vector3(.956,1.,.956) if species==9 else Vector3.ONE
		root.set_meta(&"winter_kind",species)
		root.set_meta(&"winter_unit",k0)
	var little:=species==9 and uid>=40
	var glb:bool=ProjectSettings.get_setting(PREVIEW_GLB,false) and _glb_pack(species)!=null
	if which<0:
		which=counts[species]
		counts[species]+=1
	var skin:String=WINTER[species-6][which%5] if species>=6 else FUR[kind][which%FUR[kind].size()]
	if uid==52:skin=FUR[0][0] # 炉边的小熊跟店里是同一个
	var coat:=skin.left(6)
	var ear:=skin.right(6)
	var foot:="e1923b" if species==9 else ear
	var pairs:={ASH[kind][0]:coat,ASH[kind][1]:foot,ASH[kind][2]:dye.left(6),ASH[kind][3]:dye.right(6)}
	for wool in ["ca6150","577c96","ce8e37","c46b7b"]:pairs[wool]=dye.right(6)
	if kind==2:
		var spot:String=["ee9d50","b87950","774537","ae8a72","b45e39","d38645","e9ac51"][uid%7]
		for ink in ["ee9d50","e4a355","e49c51"]:pairs[ink]=foot if species>=6 else spot
	for item:MultiMeshInstance3D in parts:
		var old:=item.multimesh
		if old==null:continue
		if glb:
			# 标准模接手躯干后，原程序化身体批次整体退场。骨骼锚点、Shade 节点
			# 与换班/洗衣店元数据都在外层节点上，照旧保留。
			item.hide()
			continue
		var buf:=old.get_buffer()
		var changed:=false
		# 新烘焙的实例数据在渲染服务端，resource 侧 buffer 可能为空：没有可改写的
		# 本地缓冲时整件跳过，保持原批次可见，绝不越界或误隐藏。
		if buf.is_empty():continue
		if item.get_parent().name==&"Shade":
			for row in buf.size()/16:buf[row*16+15]=0.
			changed=true
		# 原模型把购物袋与左爪合在了同一批次。只保留爪，摊主手上不再提一袋菜。
		if species>=6:
			var bone:=item.get_parent().name
			if bone in [&"Left",&"Right",&"PawL",&"PawR",&"Torso",&"Sleeves"]:
				item.hide()
				continue
			# 仅保留脸部椭球。新手脚跟原来的关节，摊主的围裙和店员的柜台动作继续沿用。
			var base:PackedFloat32Array=[]
			var k:=anchor.basis.x.x
			for j in mini(old.instance_count,buf.size()/16):
				var start:=j*16
				var tag:=roundi(buf[start+15])
				var y:=(buf[start+7]-anchor.origin.y)/k
				var z:=buf[start+11]/k
				if uid>=40 and (tag<64 or tag>=70):continue
				if tag in [23,24,25]:continue
				if tag==21 and (y>-.18 or (z<-.36 and absf(y+.83)<.07)):continue
				if little and tag>=64 and tag<70:
					for n in [0,1,2,4,5,6,8,9,10]:buf[start+n]*=.875
					buf[start+7]-=.048*k
					changed=true
				base.append_array(buf.slice(start,start+16))
			if base.is_empty():
				item.hide()
				continue
			if base.size()!=buf.size():
				buf=base
				changed=true
		if item.get_parent().name==&"PawL" and uid<=39 and uid not in [8,14]:
			var keep:=PackedFloat32Array()
			for j in buf.size()/16:
				if absf(buf[j*16+3]/anchor.basis.x.x+.593)<.008:keep.append_array(buf.slice(j*16,j*16+16))
			if keep.is_empty():
				item.hide()
				continue
			if keep.size()!=buf.size():
				buf=keep
				changed=true
		for j in buf.size()/16:
			var i:=j*16+12
			var c:=Color(buf[i],buf[i+1],buf[i+2])
			var key:=c.to_html(false)
			var tag:=roundi(buf[i+3])
			if tag>=64 and tag<70 and species>=6:
				buf[i+3]=64+species+uid/256.
				changed=true
			if species>=6 and item.get_parent().name in [&"Left",&"Right"]:
				c=Color(foot)
				buf[i]=c.r
				buf[i+1]=c.g
				buf[i+2]=c.b
				changed=true
			elif pairs.has(key):
				c=Color(pairs[key])
				buf[i]=c.r
				buf[i+1]=c.g
				buf[i+2]=c.b
				changed=true
			if species<6 and tag>=64 and tag<70:
				buf[i+3]=tag+uid/256.
				changed=true
		if changed:
			var mesh:=old.duplicate() as MultiMesh
			if mesh.instance_count!=buf.size()/16:mesh.instance_count=buf.size()/16
			mesh.buffer=buf
			item.multimesh=mesh
	if little:
		anchor.basis=anchor.basis.scaled(Vector3.ONE*.875)
		anchor.origin.y-=.048*k0
	if glb:
		# 身高沿用原锚点口径：脸椭球顶（原体型可见最高处）＝标准模头顶。
		# 脚底贴地 min_y=0，资产面向 +Z 与原模型一致。
		_mount_glb(root,species,uid,anchor,coat)
	return {"uid":uid,"dye":dye,"pose":anchor,"which":which,"kind":species,"color":coat,"shade":ear}

# 标准模挂到既有 body 下：外层 holder 只管缩放与贴地，内容与骨架由镜像驱动跟进。
# 不动外层 body 的任何锚点、碰撞、排班引用；挂载失败自动保持原程序化批次可见。
func _mount_glb(body:Node3D,species:int,uid:int,anchor:Transform3D,coat:String)->void:
	var packed:=_glb_pack(species)
	var bounds:=_glb_bounds(species)
	var height:float=bounds.h
	if packed==null or height<=0.:return
	var holder:=Node3D.new()
	holder.name="Glb"
	var s:float=(anchor.origin.y+.5*anchor.basis.x.x)/height
	holder.scale=Vector3.ONE*s
	holder.position=Vector3(0.,-bounds.min_y*s,0.)
	body.add_child(holder)
	var inst:=packed.instantiate()
	if inst==null:
		holder.queue_free()
		return
	inst.name="Standard"
	holder.add_child(inst)
	inst.set_meta(&"art_asset_source",GLBS[species])
	_tint_glb(inst,coat)
	# GLB 体需要尾根锚点供随步微摆与经典摆尾引用；缺节点时补一个空 Tail。
	if body.get_node_or_null("Tail")==null:
		var joint:=Node3D.new()
		joint.name="Tail"
		body.add_child(joint)
	var bones:=GlbBones.new()
	bones.name="GlbBones"
	body.add_child(bones)
	body.set_meta(&"winter_glb",species)

# 按个体毛色轻微调色，并补足与圣诞街景一致的暖冬绘本漫射亮度，防止 PBR 在屋檐与室内发黑。
func _tint_glb(inst:Node3D,coat:String)->void:
	var tint:=Color(coat).lerp(Color(1.,1.,1.),.65)
	for mi:MeshInstance3D in inst.find_children("*","MeshInstance3D",true,false):
		var mesh:Mesh=mi.mesh
		if mesh==null:continue
		for s in mesh.get_surface_count():
			var mat:=mi.get_active_material(s)
			# 纯色眼鼻靠原材质保留深色和高光，不能被毛色覆盖或自行发光。
			if not mat is BaseMaterial3D or mat.albedo_texture==null:continue
			var dup:=mat.duplicate()
			if dup is BaseMaterial3D:
				var bm:=dup as BaseMaterial3D
				bm.albedo_color*=tint
				bm.roughness=maxf(bm.roughness,.86)
				bm.metallic=0.
				bm.emission_enabled=true
				bm.emission_texture=bm.albedo_texture
				# 默认相加会给每个像素叠一层亮色，暗纹和衣服都会被冲淡。
				bm.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
				bm.emission=bm.albedo_color
				bm.emission_energy_multiplier=.34
				mi.set_surface_override_material(s,bm)

func _wild(b,body:Node3D,data:Dictionary,moving:bool)->void:
	var species:int=data.kind
	b.family=species
	var detail=Orchard if species<9 else River
	var frame:Transform3D=data.pose
	var dye:String=data.dye
	b.frame=frame
	detail.head(b,species,data.which%5,data.color,data.shade)
	b.parent=body.get_node("Tail")
	b.frame=Transform3D(frame.basis,Vector3.UP*(.032 if moving else .002))
	detail.tail(b,species,data.which%5,data.color,data.shade)
	var limb=Hoof if species in [7,11] else (Paddle if species in [9,10] else Knits)
	for side:int in [-1,1]:
		b.parent=body.get_node("Left" if side<0 else "Right")
		limb.foot(b,species,side,data.color,data.shade)
		if moving:
			b.parent=body.get_node("PawL" if side<0 else "PawR")
			limb.arm(b,species,side,data.color,data.shade,dye.left(6),dye.right(6))
	b.parent=body.get_node("Torso") if moving else body
	if data.uid<29:
		Knits.dress(b,species,dye,data.uid)
	else:
		Knits.uniform_coat(b,dye,data.uid)
	if not moving:
		# 掌心使用交易原有的绝对握点，衣袖在同一关节上转动，橱窗和室内一致。
		b.parent=body.get_node("Sleeves")
		b.frame=Transform3D.IDENTITY
		Counter.present(b,species,data.color,data.shade,dye.left(6),dye.right(6))

func _pin(b,species:int,i:int)->void:
	# 蓬松的羊毛、角和刺不用硬帽圈压扁。胸针系在耳下，留出面颊。
	var x:=.53 if i%2 else -.53
	var y:=.277 if species!=7 else .212
	var p:=Vector3(x,y,.545)
	var col:String=["f805453","fc14a35","f467667","f598ba1","fc88b35"][i%5]
	for side in [-1,1]:
		b.oval(p+Vector3(side*.079,.024,.023),Vector3(.157,.115,.104),col,Basis(Vector3.FORWARD,side*.36))
	b.oval(p+Vector3(0.,.01,.083),Vector3(.081,.076,.066),"me8bf63")

func _bib(b,i:int)->void:
	var hem:String="f"+CART[i].left(6)
	var bias:String="f"+CART[i].right(6)
	b.soft(Vector3(0.,.35,.397),Vector3(.72,.38,.067),hem)
	b.soft(Vector3(-.12,.321,.435),Vector3(.281,.142,.038),bias)
	b.soft(Vector3(-.12,.376,.455),Vector3(.292,.032,.029),"ffde9c8")
	for s in [-1,1]:
		b.rod(Vector3(s*.27,.5,.41),Vector3(s*.39,.62,.312),.038,bias)
		b.ball(Vector3(s*.269,.485,.458),Vector3(.053,.054,.028),"me1ac52")

func _postman(b)->void:
	b.cyl(Vector3(0.,.594,.061),Vector3(1.25,.173,1.14),"f263858")
	b.ball(Vector3(0.,.707,.051),Vector3(1.298,.24,1.183),"f3a5477")
	b.ball(Vector3(0.,.516,.51),Vector3(1.232,.087,.618),"p28324a",Basis(Vector3.RIGHT,.068))
	b.soft(Vector3(0.,.648,.645),Vector3(.223,.136,.021),"me9bb67")
	for s in [-1,1]:
		b.rod(Vector3(s*.102,.703,.662),Vector3(0.,.627,.668),.011,"964527")

# 同行的人有的捧花，有的提点心盒，有的带着热饮。
func _parcel(b,i:int)->void:
	var p:=Vector3(-.614,.396,.196)
	var col:String="f"+COATS[i].right(6)
	match i:
		1,13,20,25:
			var bound:=p+Vector3(-.134,-.052,.027)
			b.cone(bound+Vector3(-.013,.02,0.),Vector3(.206,.335,.168),"eed6b3",Basis(Vector3.FORWARD,-2.72))
			b.rod(bound+Vector3(-.05,.092,.0),bound+Vector3(.028,-.056,.0),.053,col)
			for j in 4:
				var a:=j*2.4
				var flower:=bound+Vector3(-.115+.078*cos(a),.209-.071*cos(a),.095*sin(a))
				b.rod(bound,flower,.014,"3d734b")
				b.ball(flower,Vector3(.111,.116,.101),"bb3437" if (i+j)%2 else "fff1cd")
				b.ball(flower+Vector3(0.,.019,.047),Vector3.ONE*.041,"f9be5d")
		10,16,27:
			p+=Vector3(-.064,-.225,.031)
			b.soft(p,Vector3(.361,.211,.254),col)
			b.soft(p+Vector3.UP*.103,Vector3(.378,.05,.273),"ff7eacf")
			b.soft(p+Vector3.FORWARD*-.138,Vector3(.044,.242,.015),"fff1d2")
			for s in [-1,1]:
				b.rod(p+Vector3(.081*s,.11,0.),p+Vector3(0.,.239,0.),.014,"f623f34")
		_:
			p+=Vector3(-.098,-.157,-.034)
			b.cyl(p,Vector3(.28,.332,.29),"gfff4df")
			b.cyl(p+Vector3.UP*.165,Vector3(.3,.044,.306),col)
			b.cyl(p,Vector3(.284,.155,.298),col)
			b.ball(p+Vector3(0.,.0,.15),Vector3(.082,.078,.021),"ffdd9e")

func _tool(b,i:int)->void:
	var grip:=Vector3(-.648,.397,.178)
	var end:=grip+Vector3(-.15,.224,.131)
	var tip:=end-grip
	if i in [0,3,6]:
		for s in [-1,1]:
			var p:Vector3=end+Vector3(.039,.018,.017)*s
			b.rod(grip,p,.019,"mb6b3a3")
			b.soft(p,Vector3(.041,.068,.076),"ma8a4a1")
	elif i in [2,4,5,10]:
		b.rod(grip-tip*.24,end,.023,"w985d38")
		b.rod(grip+tip*.67,end,.021,"md6cfaa")
		if i==2:
			b.soft(end,Vector3(.194,.109,.039),"wdda965",Basis(Vector3.FORWARD,.48))
		else:
			b.ball(end,Vector3(.186,.088,.144),"m798385")
			b.ball(end+Vector3(0.,.026,.0),Vector3(.155,.042,.125),"mc3d3d3")
	else:
		b.rod(grip-tip*.46,end+tip*.121,.009,"wdbac6a")
		if i==9:
			b.ball(end,Vector3(.196,.203,.184),"gaa2a1a")
			b.ball(end+Vector3(-.043,.041,.072),Vector3(.041,.051,.022),"gffeaba")
		elif i==8:
			b.ball(end,Vector3(.181,.133,.159),"fff1df")
			b.cone(end+Vector3(0.,.076,0.),Vector3(.11,.111,.11),"ga92732")
		else:
			for j in 3:
				b.ball(end-tip*(j*.33),Vector3.ONE*.1,["eb9e93","fff0ce","93af67"][j] if i==7 else "ga66239")

# 轻量骨架/根部随步微摆：把烘焙骨骼锚点（Head/Torso/PawL/…）每帧的旋转与位移
# 增量镜像到标准模骨架。行走步频、呼吸与打烊动作全部沿用现有系统，本类只做
# 只读跟随，不改排班位置，也不写任何外部节点。
class GlbBones:
	extends Node3D

	const TRACK:=[&"Head",&"Torso",&"PawL",&"PawR",&"Left",&"Right",&"Tail",&"Sleeves"]
	# 标准模骨架把双脚命名为 FootL/FootR，对应烘焙骨架的 Left/Right。
	const ALIAS:={&"FootL":&"Left",&"FootR":&"Right"}
	var _skel:Skeleton3D
	var _map:={} # 骨名 → {idx,g0,gp,b0,node}
	var _k:=1. # holder 缩放（body 本地 → 骨架本地），位移增量按它折算
	var beats:=0 # 只增计数，供无头测试确认镜像在跑

	func _ready()->void:
		var body:=get_parent() as Node3D
		if body==null:return
		var found:=body.find_children("*","Skeleton3D",true,false)
		if found.is_empty():
			# 标准模缺失或加载失败时静默自撤，不留空转驱动。
			queue_free()
			return
		_skel=found[0]
		var holder:=body.get_node_or_null("Glb") as Node3D
		if holder!=null and absf(holder.scale.x)>.0001:_k=absf(holder.scale.x)
		for bone in _skel.get_bone_count():
			var nm:=String(_skel.get_bone_name(bone))
			var target:String=nm
			if ALIAS.has(nm):target=String(ALIAS[nm])
			if target in TRACK and not _map.has(nm):
				var node:=body.get_node_or_null(target) as Node3D
				if node!=null:
					var parent:=_skel.get_bone_parent(bone)
					_map[nm]={"idx":bone,"g0":_skel.get_bone_global_rest(bone),
						"gp":_skel.get_bone_global_rest(parent) if parent>=0 else Transform3D.IDENTITY,
						"b0":node.transform,"node":node}

	func _process(_delta:float)->void:
		beats+=1
		if _skel==null or not is_inside_tree():return
		for nm in _map:
			var rec:Dictionary=_map[nm]
			var node:Node3D=rec.node
			if node==null:continue
			var cur:=node.transform
			var rest:Transform3D=rec.b0
			var d:Basis=cur.basis.orthonormalized()*rest.basis.orthonormalized().inverse()
			var g0:Transform3D=rec.g0
			var g:=Transform3D(d*g0.basis,g0.origin+(cur.origin-rest.origin)/_k)
			var local:Transform3D=(rec.gp as Transform3D).affine_inverse()*g
			_skel.set_bone_pose_position(rec.idx,local.origin)
			_skel.set_bone_pose_rotation(rec.idx,local.basis.get_rotation_quaternion())
			_skel.set_bone_pose_scale(rec.idx,local.basis.get_scale())
