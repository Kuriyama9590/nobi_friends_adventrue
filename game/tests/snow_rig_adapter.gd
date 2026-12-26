extends SceneTree
## game/nobi_study/rig_adapter.gd 无头自测（docs/圣诞小屋/骨骼演出接口契约.md §4）。
## 覆盖：旧程序化模型后端（Cast.make 五只）与 Bibi Skeleton3D .glb 后端的实例化、
## drive/play 动作播放、表情切换与说话通道、挂点查询与道具挂载、衣装、快照恢复、
## 手部 IK、遮挡/射线查询，以及缺动作、缺骨架、缺 .glb 等安全降级路径。
## 不渲染图形、不开窗口、不播放声音、不读写存档。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/snow_rig_adapter.gd

const Rig=preload("res://nobi_study/rig_adapter.gd")
const Cast=preload("res://nobi_study/friend_models.gd")
const Spec=preload("res://art/outfit_spec.gd")
const HOME_UNIT:=1.06/211.
const GLB_PATH:="res://art/characters/bibi/bibi_rig.glb"
var checks:=0
var failed:=0
var face_events:=[]
var done_actions:=[]

func _initialize() -> void: run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error(message)

func section(title:String) -> void:
	print("SECTION "+title)

func close(a:Vector3,b:Vector3,tol:float) -> bool:
	return a.distance_to(b)<=tol

func _watch(a:RigAdapter) -> void:
	face_events.clear()
	done_actions.clear()
	a.face_changed.connect(func(face:int):face_events.append(face))
	a.action_finished.connect(func(action:StringName):done_actions.append(action))

func _outfit_sig(rig: RigAdapter) -> Array:
	var out := []
	for n in rig._glb_outfit_nodes:
		out.append(str(n.name) if is_instance_valid(n) else "<freed>")
	out.sort()
	return out

## 独立按目录 slot_ids 与 GLB 网格后缀算应有网格名/衣装行（不调用适配器私有映射）。
func _expected_outfit(spec: Dictionary) -> Dictionary:
	var row := [0, 0, 0, 0, 0]
	var names: Array = []
	var by_slot: Array = [[], [], [], [], []]
	var raw: Dictionary = spec.get("raw", {})
	var slot_ids: Dictionary = raw.get("slot_ids", {})
	var oid := str(spec.get("id", ""))
	var gpath := str(spec.get("glb_path", ""))
	if gpath.is_empty():
		gpath = "res://art/outfits/meshes/%s.glb" % oid
	var src := Rig.load_glb(gpath)
	if src == null:
		return {"row": row, "names": names, "by_slot": by_slot}
	for m in src.find_children("*", "MeshInstance3D", true, false):
		var nm := str(m.name)
		names.append(nm)
		var stem := nm.substr(oid.length() + 1) if nm.begins_with(oid + "_") \
			else nm.get_slice("_", nm.get_slice_count("_") - 1)
		var slots: Array = []
		match stem:
			"Body":
				if slot_ids.has("1"): slots = [1]
			"Bottom":
				if slot_ids.has("4"): slots = [4]
			"Neck", "Bag":
				if slot_ids.has("3"):
					slots = [3]
				else:
					for key in ["1", "2", "4", "5"]:
						if slot_ids.has(key):
							slots = [int(key)]
							break
			"Headgear", "FaceWear", "Headphone":
				if slot_ids.has("2"): slots.append(2)
				if slot_ids.has("5"): slots.append(5)
		for slot: int in slots:
			row[slot - 1] = int(slot_ids.get(str(slot), 0))
			if not by_slot[slot - 1].has(nm):
				by_slot[slot - 1].append(nm)
	src.free()
	names.sort()
	for slot_names in by_slot:
		slot_names.sort()
	return {"row": row, "names": names, "by_slot": by_slot}

func _wear_case(rig: RigAdapter, item: Dictionary, expected: Dictionary) -> bool:
	var oid := str(item.get("id", ""))
	var tag := "%s/%s" % [rig.hero_id(), oid]
	var before: Array = rig._glb_outfit_nodes.duplicate()
	var ok := rig.wear_outfit_id(oid)
	check(ok, "wear_outfit_id %s 应成功" % tag)
	if not ok:
		return false
	var old_hidden := true
	for n in before:
		if is_instance_valid(n) and n.is_visible_in_tree():
			old_hidden = false
	check(old_hidden, "%s 换装后旧衣片应在同帧隐藏" % tag)
	check(_outfit_sig(rig) == expected.names, "%s 可见衣片应为 %s 实测 %s" % [tag, str(expected.names), str(_outfit_sig(rig))])
	check(rig.outfit_row() == expected.row, "%s 衣装行应为 %s 实测 %s" % [tag, str(expected.row), str(rig.outfit_row())])
	check(rig._glb_outfit_id == oid, "%s _glb_outfit_id 应为 %s 实测 %s" % [tag, oid, rig._glb_outfit_id])
	var bad := ""
	for m in rig._glb_outfit_nodes:
		if not is_instance_valid(m):
			bad = "invalid"
			break
		if m.get_parent() != rig._skeleton:
			bad = "parent"
			break
		if m.skeleton != NodePath("..") or m.get_node_or_null(m.skeleton) != rig._skeleton:
			bad = "skeleton"
			break
		if not m.is_visible_in_tree():
			bad = "hidden"
			break
		if not m.transform.is_equal_approx(Transform3D.IDENTITY):
			bad = "transform"
			break
		if m.mesh == null or m.skin == null or m.get_skin_reference() == null:
			bad = "mesh-skin"
			break
	check(bad == "", "%s 衣片节点挂载非法：%s" % [tag, bad])
	var prev: Array = rig._glb_outfit_nodes.duplicate()
	check(rig.wear_outfit_id(oid) and rig._glb_outfit_nodes == prev, "%s 重复整套调用应幂等" % tag)
	return true

func run() -> void:
	# ---- 旧模型后端：五只实例化与身份 ----
	section("legacy wrap x5")
	var legacy:Array[RigAdapter]=[]
	for i in 5:
		var actor:=Cast.make(i)
		check(actor!=null,"Cast.make(%d) 失败"%i)
		var ad:=Rig.wrap(actor)
		check(ad!=null,"wrap(%d) 失败"%i)
		root.add_child(ad)
		check(ad.hero_id()==Rig.HEROES[i],"hero_id %s != %s"%[ad.hero_id(),Rig.HEROES[i]])
		check(ad.hero_index()==i,"hero_index %d != %d"%[ad.hero_index(),i])
		check(is_equal_approx(ad.ratio(),Rig.RATIO[i]),"ratio %s != %s"%[ad.ratio(),Rig.RATIO[i]])
		check(ad.backend()==Rig.Backend.LEGACY_CODE,"backend 应为 LEGACY_CODE")
		check(ad.is_fruit()==(i==4),"is_fruit 判定错误")
		legacy.append(ad)
	check(Rig.wrap(null)==null,"wrap(null) 应安全返回 null")
	check(is_equal_approx(Rig.ratio_of(3),0.75) and is_equal_approx(Rig.ratio_of(99),1.0),"ratio_of 越界降级错误")
	check(Rig.face_cel(Rig.Face.JOY)=="joy" and Rig.cel_face("love")==Rig.Face.LOVE,"Face↔cel 互转错误")
	check(Rig.face_cel(Rig.Face.AUTO)=="" and Rig.cel_face("nope")==Rig.Face.AUTO,"AUTO/未知 cel 转换错误")
	check(Rig.anchor_of("PawR")==Rig.Anchor.PAW_R and Rig.anchor_of("pawr")==Rig.Anchor.PAW_R \
		and Rig.anchor_of(Rig.Anchor.MOUTH)==Rig.Anchor.MOUTH and Rig.anchor_of("Bogus")==-1,"挂点名解析错误")

	# ---- 旧后端 drive/表情/挂点 ----
	section("legacy drive/face/anchors")
	for i in 5:
		var ad:=legacy[i]
		ad.drive({},Rig.Face.SMILE,0.0,false)
		check(ad.current_face()==Rig.Face.SMILE,"current_face 应为 SMILE")
		check(str(ad._actor.ink.cel)=="smile","%s 静置表情应为 smile"%ad.hero_id())
		var head:Vector3=Vector3(0,109,0) if i<4 else Vector3(0,102,0)
		check(ad._actor.parts.head.position.distance_to(head)<0.001 if i<4 else true,"%s 头关节静止位错误"%ad.hero_id())
		var paw:=ad.attach_prop(Rig.Anchor.PAW_R,Node3D.new())
		check(paw!=null and paw==ad.anchor(Rig.Anchor.PAW_R),"attach_prop 未挂到 PAW_R")
		check(ad.anchor(Rig.Anchor.PAW_R).get_child_count()>0,"PAW_R 下没有道具子节点")
		check(close(ad.paws_center_world(),(ad.anchor_global(Rig.Anchor.PAW_L).origin+ad.anchor_global(Rig.Anchor.PAW_R).origin)*.5,.0001),"paws_center_world 错误")
	# 头部通道：Nobi 位移直写 parts.head，Yesbi 走 root_joint。
	var nb: RigAdapter = legacy[0]
	var shifted:=Transform3D(Basis.IDENTITY,Vector3(0,10,0))
	nb.drive({Rig.CH_HEAD:shifted},Rig.Face.WOW,0.0,false)
	check(close(nb.anchor_global(Rig.Anchor.HEAD).origin,nb.to_global(Vector3(0,119,0)),.001),"Nobi Head 通道位移错误")
	check(str(nb._actor.ink.cel)=="wow","drive(WOW) 表情未生效")
	nb.drive({Rig.CH_HEAD:shifted,&"Bogus":shifted},Rig.Face.AUTO,0.0,false) # 未知通道：警告一次，不中断
	nb.drive({Rig.CH_WAIST:shifted},Rig.Face.AUTO,0.0,false)                 # Waist 旧后端忽略
	var ys: RigAdapter = legacy[4]
	check(ys.anchor(Rig.Anchor.HEAD)==ys._actor.root_joint,"Yesbi HEAD 挂点应映射 root_joint")
	check(ys.anchor(Rig.Anchor.BACK)==ys._actor.root_joint,"Yesbi BACK 挂点应映射 root_joint")
	ys.drive({},Rig.Face.SMILE,0.0,false)
	check(close(ys.anchor_global(Rig.Anchor.MOUTH).origin,ys.to_global(Vector3(0,74,61)),.001),"Yesbi Mouth 挂点应为 root 局部 (0,-28,61)")
	# Mouth/Ear 合成挂点（契约 §3.1 偏移）。
	var bb: RigAdapter = legacy[2]
	bb.drive({},Rig.Face.SMILE,0.0,false)
	check(close(bb.anchor_global(Rig.Anchor.MOUTH).origin,bb.to_global(bb._actor.parts.head.transform*Vector3(0,-28,84)),.001),"Bibi Mouth 挂点偏移错误")
	check(close(bb.anchor_global(Rig.Anchor.EAR_R).origin,bb.to_global(bb._actor.parts.head.transform*Vector3(42,51,38)),.001),"Bibi EarR 铰点偏移错误")
	check(bb.anchor(Rig.Anchor.WAIST)==bb.anchor(Rig.Anchor.BACK),"旧后端 Waist 应映射回 Back")

	# ---- 表情切换与说话通道 ----
	section("legacy face/speak")
	_watch(bb)
	bb.set_face(Rig.Face.WINK)
	check(bb.current_face()==Rig.Face.WINK and face_events==[Rig.Face.WINK],"set_face 未发 face_changed")
	check(str(bb._actor.ink.cel)=="wink","set_face(WINK) 后 cel 应为 wink")
	bb.speak(Vector2(.9,.8),Vector2.ZERO,Rig.Face.AUTO,true)
	check(str(bb._actor.ink.cel)=="wow","旧墨迹降级：说话张口应显示 wow")
	bb.speak(Vector2.ZERO,Vector2.ZERO,Rig.Face.BEAM,false)
	check(str(bb._actor.ink.cel)=="beam","旧墨迹降级：眼睑应整脸替换为 beam")
	bb.speak(Vector2.ZERO,Vector2.ZERO,Rig.Face.AUTO,false)
	check(str(bb._actor.ink.cel)=="wink","说话结束后应还原当前表情 wink")

	# ---- 特效通道 ----
	section("legacy effect channels")
	var xf:=Transform3D(Basis(Vector3.RIGHT,.3),Vector3(1,2,3))
	bb.set_ear_motion(xf)
	var mats:ShaderMaterial=bb._actor.surface
	check(bb._actor.ear_motion.is_equal_approx(xf),"set_ear_motion 未写入 actor.ear_motion")
	check((mats.get_shader_parameter("ear_motion") as Transform3D).is_equal_approx(xf),"ear_motion shader 参数未写入")
	check(close(bb.anchor_global(Rig.Anchor.EAR_L).origin,bb.to_global(bb._actor.parts.head.transform*(xf*Vector3(-42,51,38))),.001),"EarL 挂点未合成 ear_motion")
	bb.set_ear_touch(.5)
	check(is_equal_approx(mats.get_shader_parameter("ear_touch"),.5),"ear_touch 参数未写入")
	bb.set_cheek_plane(Vector4(0,1,0,.5))
	check(mats.get_shader_parameter("cheek_plane")==Vector4(0,1,0,.5),"cheek_plane 参数未写入")
	bb.set_tint(Vector3(1.2,1,.9))
	check(mats.get_shader_parameter("environment_tint")==Vector3(1.2,1,.9),"environment_tint 未写入")
	legacy[0].set_ear_motion(xf) # 非 Bibi：仅提醒，不动状态
	check(legacy[0]._actor.ear_motion==Transform3D.IDENTITY,"非 Bibi 不应写入 ear_motion")

	# ---- 尾巴/叶丛覆盖与衣装 ----
	section("legacy tail/leaf/wardrobe")
	var ban: RigAdapter = legacy[3]
	ban.set_tail_sway(.4,-.2)
	check(is_equal_approx(ban._actor.cat_tail.rotation.y,.4) and is_equal_approx(ban._actor.cat_tail.rotation.z,-.2),"猫尾摆动覆盖未生效")
	var blade_before:Basis=ys._actor.blades[1].basis
	ys.set_leaf_bend(1,.3)
	var delta:Basis=ys._actor.blades[1].basis*blade_before.inverse()
	check(absf(delta.get_euler().z-.3)<.02,"叶丛弯曲未叠加")
	ys.wear(Rig.Slot.HAT_L,1)
	check(ys.anchor(Rig.Anchor.HEAD).get_node_or_null("Hat")!=null,"Yesbi 帽子应挂 root_joint 下")
	ys.wear(Rig.Slot.HAT_L,0)
	check(ys.anchor(Rig.Anchor.HEAD).get_node_or_null("Hat")==null,"脱帽未移除节点")
	check(ys.outfit_row()==[0,0,0,0,0],"outfit_row 应复位")
	nb.wear(Rig.Slot.SCARF,1)
	check(nb.outfit_row()==[0,0,1,0,0] and nb._actor.parts.body.get_node_or_null("Scarf")!=null,"围巾挂 body 失败")
	nb.follow(1.0,&"walk") # 帽球/垂尾次级摆动入口
	nb.wear(Rig.Slot.SCARF,0)
	check(nb._actor.parts.body.get_node_or_null("Scarf")==null,"脱围巾未移除节点")

	# ---- 动作播放（程序帧表 + 自动表情 + 非循环完成） ----
	section("legacy play/seek")
	var wv:=Rig.wrap(Cast.make(0))
	root.add_child(wv)
	_watch(wv)
	check(is_equal_approx(wv.action_length(&"walk"),.8) and is_equal_approx(wv.action_length(&"doze"),3.6),"动作时长表错误")
	wv.play(&"wave")
	check(wv.is_playing(&"wave") and wv.current_action()==&"wave","play(wave) 状态错误")
	wv.seek(1.0)
	check(str(wv._actor.ink.cel)=="beam","wave 自动表情窗口 .5–1.86 应为 beam")
	check(wv._actor.parts.right_hand.position.y>wv._actor.parts.left_hand.position.y,"wave 抬手帧右手应高于左手")
	wv.drive({},Rig.Face.AUTO,1.0,false)
	check(str(wv._actor.ink.cel)=="smile","离开动作后 AUTO 应回退待机表情（t=1 无眨眼窗）")
	wv.play(&"hop",0)
	wv.seek(1.7)
	check(done_actions==[&"hop"],"非循环 hop 到时未发 action_finished")
	check(not wv.is_playing() and wv.current_action()==&"","hop 完成后应停止")
	wv.play(&"bath_tub") # §2.3 未烘焙：安全降级为待机采样
	check(wv.is_playing(&"bath_tub"),"降级动作应保持播放状态")
	check(is_equal_approx(wv.action_length(&"bath_tub"),14.0),"契约时长应可查询")
	wv.stop()
	check(not wv.is_playing(),"stop 后不应在播放")
	wv.play(&"walk")
	wv.seek(.1)
	check(absf(wv._actor.parts.head.position.y-109.)>.5,"walk 帧 head bob 应生效")

	# ---- 手部 IK 与遮挡 ----
	section("legacy reach/occludes/ray")
	var rb:=Rig.wrap(Cast.make(2))
	root.add_child(rb)
	rb.drive({},Rig.Face.SMILE,0.,false)
	var before:Vector3=rb.anchor_global(Rig.Anchor.PAW_R).origin
	var target:Vector3=before+Vector3(.02,-.01,.03)
	rb.reach(target,1)
	var err:float=rb.anchor_global(Rig.Anchor.PAW_R).origin.distance_to(target)
	check(err<before.distance_to(target),"reach 应单调靠近目标（err=%s）"%err)
	rb.reach_offset(-1,Vector3(0,5,0))
	check(rb.anchor_global(Rig.Anchor.PAW_L).origin.y>before.y-1.,"reach_offset 抬爪未生效")
	rb.scale=Vector3.ONE*HOME_UNIT # 生活层比例：遮挡按现网 2m 守卫语义
	rb.drive({},Rig.Face.SMILE,0.,false)
	check(rb.occludes(rb.to_global(Vector3(0,95,0))),"头椭球内应命中")
	check(not rb.occludes(rb.to_global(Vector3(500,0,0))),"椭球外不应命中")
	var paw_p:Vector3=rb.anchor_global(Rig.Anchor.PAW_R).origin
	var hit:float=rb.ray_hit_part(paw_p-Vector3(.1,0,0),Vector3(1,0,0),Rig.Anchor.PAW_R)
	check(hit>0.,"射向爪子的射线应命中")
	check(rb.ray_hit_part(paw_p-Vector3(.1,0,0),Vector3(-1,0,0),Rig.Anchor.PAW_R)<=0.,"反向射线不应命中")
	ys.occludes(rb.to_global(Vector3.ZERO)) # Yesbi 果实椭球路径不中断

	# ---- 快照/恢复（含表情、衣装、特效、pose） ----
	section("legacy snapshot/restore")
	var snap_bibi:=Rig.wrap(Cast.make(2))
	root.add_child(snap_bibi)
	_watch(snap_bibi)
	var snaps:=[]
	snap_bibi.snapshot_taken.connect(func(state:Dictionary):snaps.append(state))
	snap_bibi.drive({Rig.CH_HEAD:Transform3D(Basis.IDENTITY,Vector3(0,10,0))},Rig.Face.GRIN,0.,false)
	snap_bibi.wear(Rig.Slot.SCARF,2)
	snap_bibi.set_ear_touch(.5)
	snap_bibi.set_cheek_plane(Vector4(0,1,0,.5))
	snap_bibi.set_tint(Vector3(1.2,1,.9))
	var snap:=snap_bibi.snapshot()
	check(snaps.size()==1,"snapshot 应发 snapshot_taken 信号")
	snap_bibi.drive({},Rig.Face.SMILE,0.,false)
	snap_bibi.wear(Rig.Slot.SCARF,0)
	snap_bibi.set_ear_touch(0.)
	snap_bibi.set_cheek_plane(Vector4.ZERO)
	snap_bibi.set_tint(Vector3.ONE)
	snap_bibi.restore(snap)
	check(str(snap_bibi._actor.ink.cel)=="grin","恢复后表情应为 grin")
	check(close(snap_bibi._actor.parts.head.position,Vector3(0,119,0),.001),"恢复后 Head 通道未还原")
	check(snap_bibi.outfit_row()==[0,0,2,0,0],"恢复后衣装行未还原")
	check(snap_bibi._actor.parts.body.get_node_or_null("Scarf")!=null,"恢复后围巾节点缺失")
	var mats2:ShaderMaterial=snap_bibi._actor.surface
	check(is_equal_approx(mats2.get_shader_parameter("ear_touch"),.5),"恢复后 ear_touch 未还原")
	check(mats2.get_shader_parameter("cheek_plane")==Vector4(0,1,0,.5),"恢复后 cheek_plane 未还原")
	check(mats2.get_shader_parameter("environment_tint")==Vector3(1.2,1,.9),"恢复后 environment_tint 未还原")
	var foreign:Dictionary=snap.duplicate(); foreign["hero"]="Bobo"
	snap_bibi.restore(foreign) # 不匹配快照：警告并忽略
	check(str(snap_bibi._actor.ink.cel)=="grin","不匹配快照不应改动状态")

	# ---- 骨架后端：Bibi .glb ----
	section("skeleton wrap_glb bibi_rig")
	var glb:=Rig.load_glb(GLB_PATH)
	check(glb!=null,".glb 运行时加载失败")
	var sk:=Rig.wrap_glb(glb,"Bibi")
	check(sk!=null,"wrap_glb 失败")
	root.add_child(sk)
	for f in 2: await process_frame
	check(sk.backend()==Rig.Backend.SKELETON_GLB,"骨架后端枚举错误")
	check(sk.hero_id()=="Bibi" and sk.hero_index()==2 and sk.is_fruit()==false,"骨架后端身份错误")
	for which in [Rig.Anchor.HEAD,Rig.Anchor.EAR_L,Rig.Anchor.EAR_R,Rig.Anchor.PAW_L,Rig.Anchor.PAW_R,
			Rig.Anchor.MOUTH,Rig.Anchor.BACK,Rig.Anchor.WAIST,Rig.Anchor.TAIL,
			Rig.Anchor.FOOT_L,Rig.Anchor.FOOT_R]:
		var node:=sk.anchor(which)
		check(node!=null and node.global_transform.origin.is_finite(),"骨架挂点 %s 不可用"%Rig.ANCHOR_NAMES[which])
	var paw_bone:=sk.anchor(Rig.Anchor.PAW_L) as BoneAttachment3D
	check(paw_bone!=null and paw_bone.bone_name=="PawL","PAW_L 应绑定 PawL 骨")
	var mouth_label:=String(sk.anchor(Rig.Anchor.MOUTH).bone_name) if sk.anchor(Rig.Anchor.MOUTH) is BoneAttachment3D \
		else String(sk.anchor(Rig.Anchor.MOUTH).name)
	check(mouth_label.contains("Attach_Face"),"MOUTH 应回退 Attach_Face（实测 %s）"%mouth_label)
	check((sk.anchor(Rig.Anchor.WAIST) as BoneAttachment3D).bone_name=="Spine","WAIST 应回退 Spine")
	check((sk.anchor(Rig.Anchor.EAR_L) as BoneAttachment3D).bone_name=="EarL_01","EAR_L 应回退 EarL_01")

	# ---- 骨架 drive 写骨与复位 ----
	section("skeleton drive")
	var skeleton:Skeleton3D=sk._skeleton
	var paw_idx:int=skeleton.find_bone("PawL")
	var head_idx:int=skeleton.find_bone("Head")
	var paw_rest:Vector3=skeleton.get_bone_rest(paw_idx).origin
	sk.drive({},Rig.Face.SMILE,0.,false)
	check(close(skeleton.get_bone_pose_position(paw_idx),paw_rest,.0001),"drive({}) 后 PawL 应在静止位")
	await process_frame
	var paw0:Vector3=sk.anchor_global(Rig.Anchor.PAW_L).origin
	sk.drive({Rig.CH_PAW_L:Transform3D(Basis.IDENTITY,Vector3(0,20,0))},Rig.Face.SMILE,0.,false)
	await process_frame
	var paw1:Vector3=sk.anchor_global(Rig.Anchor.PAW_L).origin
	check(close(paw1-paw0,Vector3(0,20,0),.6),"骨架 PawL 通道 20px 位移应为 20 世界单位（实测 %s）"%str(paw1-paw0))
	check(close(skeleton.get_bone_pose_position(head_idx),skeleton.get_bone_rest(head_idx).origin,.0001),"未提供通道应回静止位")
	sk.drive({},Rig.Face.SMILE,0.,false)
	check(close(skeleton.get_bone_pose_position(paw_idx),paw_rest,.0001),"空 pose 应复位 PawL")

	# ---- 骨架动作播放：库内、近似回退、程序帧降级、非循环完成 ----
	section("skeleton play/fallback")
	_watch(sk)
	sk.play(&"idle")
	check(sk.is_playing(&"idle") and sk._anim.is_playing(),"骨架 idle 应经 AnimationPlayer 播放")
	check(sk.action_length(&"idle")>0.,"骨架 idle 时长应来自动画资源")
	sk.play(&"bow")
	var short:=String(sk._anim.current_animation).get_slice("/",String(sk._anim.current_animation).get_slice_count("/")-1)
	check(short=="nod","骨架缺 bow 应近似回退 nod（实测 %s）"%short)
	check(sk.is_playing(&"bow"),"回退播放应保留业务请求名")
	sk.play(&"no_such_action")
	check(sk.current_action()==&"no_such_action","程序帧降级应保留动作名")
	sk.stop()
	check(not sk.is_playing(),"骨架 stop 后不应在播放")
	sk.play(&"wave",0,50.0)
	var finished:=false
	for f in 600:
		if not done_actions.is_empty():
			finished=true
			break
		await process_frame
	check(finished and done_actions.has(&"wave"),"骨架 wave 播完未发 action_finished")

	# ---- 骨架表情/说话/衣装/快照（记账降级） ----
	section("skeleton face/speak/wear/snapshot")
	face_events.clear()
	sk.set_face(Rig.Face.LAUGH)
	check(sk.current_face()==Rig.Face.LAUGH,"骨架 set_face 应记录当前表情（实测 %s）"%sk.current_face())
	check(face_events==[Rig.Face.LAUGH],"骨架 face_changed 应广播（实测 %s）"%str(face_events))
	sk.speak(Vector2(1,1),Vector2(1,0),Rig.Face.BLINK,true) # 贴图集待美术：只记账，不中断
	var sk_snap:=sk.snapshot()
	sk.drive({Rig.CH_PAW_L:Transform3D(Basis.IDENTITY,Vector3(0,20,0))},Rig.Face.SMILE,0.,false)
	sk.wear(Rig.Slot.HAT_L,1)
	check(sk.outfit_row()==[0,0,0,0,0],"骨架后端无内置 1 号衣片：应拒绝且不改衣装行")
	sk.wear(Rig.Slot.COAT,401)
	check(sk.outfit_row()==[401,0,0,0,0],"骨架衣装按旧编号 401 逐槽穿戴并同步衣装行（实测 %s）"%str(sk.outfit_row()))
	check(_outfit_sig(sk)==["outfit_401_Body"],"401 上衣槽应只挂 Body 网格（实测 %s）"%str(_outfit_sig(sk)))
	sk.restore(sk_snap)
	check(sk.current_face()==Rig.Face.LAUGH,"骨架快照应还原表情")
	check(sk.outfit_row()==[0,0,0,0,0] and sk._glb_outfit_nodes.is_empty(),"骨架快照应还原空衣装")
	sk.drive({},Rig.Face.SMILE,0.,false)
	check(close(skeleton.get_bone_pose_position(paw_idx),paw_rest,.0001),"骨架快照应还原 PawL 骨位")
	sk.play_parametric(&"waltz",{"soft":true}) # §2.5 参数帧：降级待机
	check(sk.current_action()==&"idle" or sk.is_playing(&"idle"),"参数帧动作应安全降级")

	# ---- 骨架遮挡与挂点对数证据 ----
	section("skeleton occludes/parity")
	sk.drive({},Rig.Face.SMILE,0.,false)
	await process_frame
	check(sk.occludes(sk.anchor_global(Rig.Anchor.HEAD).origin),"骨架头椭球内应命中")
	check(not sk.occludes(sk.anchor_global(Rig.Anchor.HEAD).origin+Vector3(200,0,0)),"骨架椭球外不应命中")
	print("PARITY px-local legacy Head=%s glb Head=%s"%[str(bb.to_local(bb.anchor_global(Rig.Anchor.HEAD).origin)),str(sk.to_local(sk.anchor_global(Rig.Anchor.HEAD).origin))])
	print("PARITY px-local legacy PawL=%s glb PawL=%s"%[str(bb.to_local(bb.anchor_global(Rig.Anchor.PAW_L).origin)),str(sk.to_local(sk.anchor_global(Rig.Anchor.PAW_L).origin))])

	# ---- 骨架衣装：全衣橱、逐槽混搭、坏 ID、同帧隐藏与快照恢复 ----
	section("skeleton wardrobe catalog/mixing/bad-id/restore")
	var items:Array=Spec.load_catalog(true)
	check(items.size()==84,"衣橱目录应为 84 款（实测 %d）"%items.size())
	var rigs:={}
	for hero in ["Nobi","Bobo","Bibi","Banban","Yesbi"]:
		var r:=Rig.spawn_default_glb(hero)
		check(r!=null and r.backend()==Rig.Backend.SKELETON_GLB and r.hero_id()==hero,"骨架衣装回归 rig 创建失败 %s"%hero)
		if r:
			root.add_child(r)
			r.set_process(false)
			rigs[hero]=r
	var coverage:=0
	for item in items:
		var expected:=_expected_outfit(item)
		check(not expected.names.is_empty(),"目录款 %s 未读到源 GLB 网格"%str(item.id))
		if str(item.id)=="outfit_311":
			check(expected.row==[0,311,0,311,0],"311 新版源 GLB 应含头饰与下装，行应为 [0,311,0,311,0]（实测 %s）"%str(expected.row))
		for hero in item.get("heroes", []):
			if rigs.has(hero) and _wear_case(rigs[hero],item,expected):
				coverage+=1
		if item.get("rabbit_shared", false):
			for hero in ["Nobi","Bobo","Bibi"]:
				if hero not in item.get("heroes", []):
					if _wear_case(rigs[hero],item,expected):
						coverage+=1
	check(coverage==187,"衣橱全量衣装组合应为 187（实测 %d 成功）"%coverage)
	await process_frame

	var nb_rig:RigAdapter=rigs.get("Nobi")
	var yb_rig:RigAdapter=rigs.get("Yesbi")
	var bibi_rig:RigAdapter=rigs.get("Bibi")
	if nb_rig==null or yb_rig==null or bibi_rig==null:
		check(false,"缺少 Nobi/Yesbi/Bibi 骨架 rig")
	else:
		# 逐槽混搭：20 上衣 + 21 头饰 + 213 围巾，再局部脱下
		nb_rig.wear_outfit_id("")
		check(nb_rig.outfit_row()==[0,0,0,0,0] and nb_rig._glb_outfit_nodes.is_empty() and nb_rig._glb_outfit_id=="","清空整套后骨架衣装应为空")
		check(nb_rig.wear_outfit_id(""),"空串整套脱下应返回 true")
		nb_rig.wear(Rig.Slot.COAT, 20)
		check(nb_rig.outfit_row()==[20,0,0,0,0],"Nobi 上衣槽 20 行应为 [20,0,0,0,0]（实测 %s）"%str(nb_rig.outfit_row()))
		check(nb_rig._glb_outfit_id=="outfit_020_nobi" and _outfit_sig(nb_rig)==["outfit_020_nobi_Body"],
			"上衣槽 20 应只挂 020 Body（实测 %s / %s）"%[nb_rig._glb_outfit_id,str(_outfit_sig(nb_rig))])
		var coat_nodes:Array=nb_rig._glb_outfit_nodes.duplicate()
		nb_rig.wear(Rig.Slot.HAT_L, 21)
		check(nb_rig.outfit_row()==[20,21,0,0,21],"20 上衣 + 21 头饰行应为 [20,21,0,0,21]（实测 %s）"%str(nb_rig.outfit_row()))
		check(nb_rig._glb_outfit_id=="outfit_021_nobi","混搭后代表 id 应为最近换上的 021（实测 %s）"%nb_rig._glb_outfit_id)
		check(_outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_021_nobi_Headgear"],
			"混搭应同时保留 020 Body 与 021 Headgear（实测 %s）"%str(_outfit_sig(nb_rig)))
		var coat_kept:=true
		for n in coat_nodes:
			if not (is_instance_valid(n) and n.is_visible_in_tree()):
				coat_kept=false
		check(coat_kept,"换 21 头饰不得隐藏原 020 上衣")
		nb_rig.wear(Rig.Slot.SCARF, 213)
		check(nb_rig.outfit_row()==[20,21,213,0,21],"再加 213 围巾行应为 [20,21,213,0,21]（实测 %s）"%str(nb_rig.outfit_row()))
		check(_outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_021_nobi_Headgear","outfit_213_Neck"],
			"三槽混搭节点错误（实测 %s）"%str(_outfit_sig(nb_rig)))
		var hat_nodes:Array=nb_rig._glb_slot_nodes[1].duplicate()
		nb_rig.wear(Rig.Slot.HAT_L, 0)
		var hat_hidden:=true
		for n in hat_nodes:
			if is_instance_valid(n) and n.is_visible_in_tree():
				hat_hidden=false
		check(hat_hidden,"局部脱帽后旧头饰网格应同帧隐藏")
		check(nb_rig.outfit_row()==[20,0,213,0,0],"局部脱帽行应为 [20,0,213,0,0]（实测 %s）"%str(nb_rig.outfit_row()))
		check(nb_rig._glb_outfit_id=="outfit_213","脱掉 021 后代表 id 应回到仍穿着的最近 213（实测 %s）"%nb_rig._glb_outfit_id)
		check(_outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_213_Neck"],"脱帽不得影响其他槽位（实测 %s）"%str(_outfit_sig(nb_rig)))
		# 独立左右头饰互不干扰；共用头饰从右帽槽穿脱会同时占/清 2、5 槽
		nb_rig.wear(Rig.Slot.HAT_L, 393)
		nb_rig.wear(Rig.Slot.HAT_R, 381)
		check(nb_rig.outfit_row()==[20,393,213,0,381],"左右独立头饰行应为 [20,393,213,0,381]（实测 %s）"%str(nb_rig.outfit_row()))
		check(_outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_213_Neck","outfit_381_Headgear","outfit_393_Headgear"],
			"左右独立头饰节点错误（实测 %s）"%str(_outfit_sig(nb_rig)))
		nb_rig.wear(Rig.Slot.HAT_L, 0)
		check(nb_rig.outfit_row()==[20,0,213,0,381],"只脱左头饰应保留右头饰（实测 %s）"%str(nb_rig.outfit_row()))
		nb_rig.wear(Rig.Slot.HAT_R, 20)
		check(nb_rig.outfit_row()==[20,20,213,0,20] and _outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_020_nobi_Headgear","outfit_213_Neck"],
			"从右帽槽穿 020 应同时占 2、5 槽（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		nb_rig.wear(Rig.Slot.HAT_R, 0)
		check(nb_rig.outfit_row()==[20,0,213,0,0] and _outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_213_Neck"],
			"脱共用头饰应同时清 2、5 槽（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		nb_rig.wear(Rig.Slot.SCARF, 0)
		check(nb_rig.outfit_row()==[20,0,0,0,0] and nb_rig._glb_outfit_id=="outfit_020_nobi",
			"脱掉最近 213 后代表 id 应回退到仍穿着的 020（id %s）"%nb_rig._glb_outfit_id)
		nb_rig.wear(Rig.Slot.COAT, 0)
		check(nb_rig.outfit_row()==[0,0,0,0,0] and nb_rig._glb_outfit_nodes.is_empty() and nb_rig._glb_outfit_id=="",
			"逐槽脱完后骨架衣装应为空（行 %s）"%str(nb_rig.outfit_row()))

		# 原 review_rig_probe 已知 P2：20 上衣 + 21 双帽混搭，局部脱帽后不得覆盖 020 或丢失代表 id
		nb_rig.wear(Rig.Slot.COAT, 20)
		nb_rig.wear(Rig.Slot.HAT_L, 21)
		check(nb_rig.outfit_row()==[20,21,0,0,21] and nb_rig._glb_outfit_id=="outfit_021_nobi",
			"P2 混合槽位穿戴后行/代表 id 错误（行 %s id %s）"%[str(nb_rig.outfit_row()),nb_rig._glb_outfit_id])
		nb_rig.wear(Rig.Slot.HAT_L, 0)
		check(nb_rig.outfit_row()==[20,0,0,0,0] and _outfit_sig(nb_rig)==["outfit_020_nobi_Body"] \
			and nb_rig._glb_outfit_id=="outfit_020_nobi",
			"P2 混合槽位局部脱下应保留 020 上衣并回退代表 id（行 %s 画面 %s id %s）" \
			%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig)),nb_rig._glb_outfit_id])
		nb_rig.wear(Rig.Slot.COAT, 0)

		# 目录未列 3 槽但 GLB 带 Neck 的整套（109）；同槽多网格（363）
		check(nb_rig.wear_outfit_id("outfit_109"),"Nobi 整装 109 应可穿")
		check(nb_rig.outfit_row()==[109,0,0,109,0] and _outfit_sig(nb_rig)==["outfit_109_Body","outfit_109_Bottom","outfit_109_Neck"],
			"109 整装应挂齐 Body/Bottom/Neck（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		nb_rig.wear(Rig.Slot.COAT, 0)
		check(nb_rig.outfit_row()==[0,0,0,109,0] and _outfit_sig(nb_rig)==["outfit_109_Bottom"],
			"脱 109 上衣应同时收走随衣身管理的 Neck（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		nb_rig.wear(Rig.Slot.COAT, 109)
		check(nb_rig.outfit_row()==[109,0,0,109,0] and _outfit_sig(nb_rig)==["outfit_109_Body","outfit_109_Bottom","outfit_109_Neck"],
			"逐槽穿回 109 上衣应带 Neck（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		check(nb_rig.wear_outfit_id("outfit_363"),"Nobi 整装 363 应可穿")
		check(nb_rig.outfit_row()==[0,363,363,0,0] and _outfit_sig(nb_rig)==["outfit_363_Bag","outfit_363_Headgear","outfit_363_Neck"],
			"363 整装应挂齐三片（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		nb_rig.wear(Rig.Slot.SCARF, 0)
		check(nb_rig.outfit_row()==[0,363,0,0,0] and _outfit_sig(nb_rig)==["outfit_363_Headgear"],
			"脱 363 围巾槽应同时收走 Bag 与 Neck（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])

		# 新版 311 含 Bottom：整套与逐槽都必须真实挂出下装
		check(nb_rig.wear_outfit_id("outfit_311"),"Nobi 新版整装 311 应可穿")
		check(nb_rig.outfit_row()==[0,311,0,311,0] and _outfit_sig(nb_rig)==["outfit_311_Bottom","outfit_311_Headgear"],
			"311 整装应为 [0,311,0,311,0] 并挂 Headgear+Bottom（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		nb_rig.wear_outfit_id("")
		nb_rig.wear(Rig.Slot.COAT, 20)
		nb_rig.wear(Rig.Slot.HAT_L, 21)
		nb_rig.wear(Rig.Slot.BOTTOM, 311)
		check(nb_rig.outfit_row()==[20,21,0,311,21] and _outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_021_nobi_Headgear","outfit_311_Bottom"],
			"311 逐槽下装应独立替换（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])

		# 坏 ID / 角色不适配 / 原设计无此槽 / 缺件：拒绝且不改状态
		nb_rig.wear_outfit_id("")
		nb_rig.wear(Rig.Slot.COAT, 20)
		nb_rig.wear(Rig.Slot.HAT_L, 21)
		var keep_row:Array=nb_rig.outfit_row()
		var keep_sig:Array=_outfit_sig(nb_rig)
		var keep_id:String=nb_rig._glb_outfit_id
		check(not nb_rig.wear_outfit_id("outfit_missing"),"不存在的 outfit_id 应返回 false")
		check(not nb_rig.wear_outfit_id("101"),"旧编号不应被 wear_outfit_id 当作 outfit_id 接受")
		check(not nb_rig.wear_outfit_id("outfit_401"),"Bibi 专属 401 不应穿到 Nobi")
		nb_rig.wear(Rig.Slot.COAT, 1)      # 旧内置配色号，无对应 GLB
		nb_rig.wear(Rig.Slot.COAT, 22)     # 目录无 022
		nb_rig.wear(Rig.Slot.COAT, -3)     # 负编号
		nb_rig.wear(Rig.Slot.COAT, 9999)   # 不存在编号
		nb_rig.wear(Rig.Slot.SCARF, 20)    # 020_nobi 原设计无围巾槽
		nb_rig.wear(Rig.Slot.HAT_L, 401)   # 角色不匹配
		nb_rig.wear(Rig.Slot.BOTTOM, 102)  # 102 原设计不含下装槽
		nb_rig.wear(0, 20)                 # 非法槽位
		nb_rig.wear(6, 20)
		check(nb_rig.outfit_row()==keep_row and _outfit_sig(nb_rig)==keep_sig and nb_rig._glb_outfit_id==keep_id,
			"坏 ID/不适用衣片调用不得改动状态（行 %s 画面 %s id %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig)),nb_rig._glb_outfit_id])

		# 多英雄与旧编号：20/21 按角色专属 key 解析；共享款可跨兔系；专属款跨角色拒绝
		for hero in ["Nobi","Bobo","Bibi","Banban","Yesbi"]:
			var r:RigAdapter=rigs.get(hero)
			r.wear_outfit_id("")
			var exp20:=_expected_outfit(Spec.get_by_legacy("20:%s"%hero))
			r.wear(Rig.Slot.COAT, 20)
			check(r.outfit_row()==[20,0,0,0,0] and _outfit_sig(r)==exp20["by_slot"][0],
				"%s 旧编号 20 上衣槽映射错误（行 %s 画面 %s）"%[hero,str(r.outfit_row()),str(_outfit_sig(r))])
			var exp21:=_expected_outfit(Spec.get_by_legacy("21:%s"%hero))
			r.wear(Rig.Slot.COAT, 21)
			check(r.outfit_row()==[21,0,0,0,0] and _outfit_sig(r)==exp21["by_slot"][0],
				"%s 旧编号 21 上衣槽映射错误（行 %s 画面 %s）"%[hero,str(r.outfit_row()),str(_outfit_sig(r))])
			r.wear(Rig.Slot.COAT, 0)
			check(r.outfit_row()==[0,0,0,0,0] and r._glb_outfit_nodes.is_empty(),"%s 脱下上衣后应为空"%hero)
		bibi_rig.wear_outfit_id("")
		bibi_rig.wear(Rig.Slot.COAT, 102)
		check(bibi_rig.outfit_row()==[102,0,0,0,0] and _outfit_sig(bibi_rig)==["outfit_102_Body"],
			"Bibi 共享款 102 上衣应可穿（行 %s 画面 %s）"%[str(bibi_rig.outfit_row()),str(_outfit_sig(bibi_rig))])
		check(not bibi_rig.wear_outfit_id("outfit_101"),"Nobi 专属 101 不应穿到 Bibi")
		bibi_rig.wear(Rig.Slot.HAT_L, 101)
		check(bibi_rig.outfit_row()==[102,0,0,0,0] and _outfit_sig(bibi_rig)==["outfit_102_Body"],
			"Bibi 跨角色旧编号 101 应被拒绝（行 %s 画面 %s）"%[str(bibi_rig.outfit_row()),str(_outfit_sig(bibi_rig))])

		# 快照恢复：整装（旧实现未同步行会丢套装）、混搭、空衣装、节点丢失重建、坏快照
		nb_rig.wear_outfit_id("")
		check(yb_rig.wear_outfit_id("outfit_020_yesbi"),"Yesbi 整装 020 应可穿")
		check(yb_rig.outfit_row()==[20,0,20,20,0],"Yesbi 020 整装行应同步为 [20,0,20,20,0]（实测 %s）"%str(yb_rig.outfit_row()))
		var yb_snap:Dictionary=yb_rig.snapshot()
		check(yb_rig.wear_outfit_id("outfit_021_yesbi") and yb_rig.outfit_row()==[21,0,21,21,0],"Yesbi 切 021 失败")
		yb_rig.wear_outfit_id("")
		check(yb_rig.outfit_row()==[0,0,0,0,0] and yb_rig._glb_outfit_nodes.is_empty(),"Yesbi 清空失败")
		yb_rig.restore(yb_snap)
		check(yb_rig.outfit_row()==[20,0,20,20,0] and yb_rig._glb_outfit_id=="outfit_020_yesbi" \
			and _outfit_sig(yb_rig)==["outfit_020_yesbi_Body","outfit_020_yesbi_Bottom","outfit_020_yesbi_Neck"],
			"Yesbi 快照恢复丢套装（行 %s 画面 %s id %s）"%[str(yb_rig.outfit_row()),str(_outfit_sig(yb_rig)),yb_rig._glb_outfit_id])
		var yb_nodes:Array=yb_rig._glb_outfit_nodes.duplicate()
		yb_rig.restore(yb_snap)
		check(yb_rig._glb_outfit_nodes==yb_nodes,"重复 restore 不应重建同套节点")
		nb_rig.wear_outfit_id("")
		nb_rig.wear(Rig.Slot.COAT, 20)
		nb_rig.wear(Rig.Slot.HAT_L, 21)
		nb_rig.wear(Rig.Slot.SCARF, 213)
		var mix_row:Array=nb_rig.outfit_row()
		var mix_sig:Array=_outfit_sig(nb_rig)
		var mix_id:String=nb_rig._glb_outfit_id
		var mix_snap:Dictionary=nb_rig.snapshot()
		check(nb_rig.wear_outfit_id("outfit_101") and nb_rig.outfit_row()==[101,101,0,101,0],
			"Nobi 整套 101 行应为 [101,101,0,101,0]（实测 %s）"%str(nb_rig.outfit_row()))
		nb_rig.restore(mix_snap)
		check(nb_rig.outfit_row()==mix_row and _outfit_sig(nb_rig)==mix_sig and nb_rig._glb_outfit_id==mix_id,
			"混搭快照恢复不一致（行 %s 画面 %s id %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig)),nb_rig._glb_outfit_id])
		nb_rig.wear_outfit_id("")
		var empty_snap:Dictionary=nb_rig.snapshot()
		check(nb_rig.wear_outfit_id("outfit_020_nobi") and not nb_rig._glb_outfit_nodes.is_empty(),"空快照后穿 020 失败")
		nb_rig.restore(empty_snap)
		check(nb_rig.outfit_row()==[0,0,0,0,0] and nb_rig._glb_outfit_nodes.is_empty() and nb_rig._glb_outfit_id=="","空衣装快照应清空后来穿上的整套")
		check(nb_rig.wear_outfit_id("outfit_020_nobi"),"重建测试穿 020 失败")
		var lost_snap:Dictionary=nb_rig.snapshot()
		for n in nb_rig._glb_outfit_nodes.duplicate():
			n.hide()
			if n.get_parent()!=null:
				n.get_parent().remove_child(n)
			n.queue_free()
		nb_rig._glb_slot_nodes=[[], [], [], [], []]
		nb_rig._refresh_glb_state()
		check(nb_rig.outfit_row()==[20,20,0,20,20],"清画面节点后衣装行仍为 [20,20,0,20,20]（实测 %s）"%str(nb_rig.outfit_row()))
		nb_rig.restore(lost_snap)
		check(nb_rig.outfit_row()==[20,20,0,20,20] and _outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_020_nobi_Bottom","outfit_020_nobi_Headgear"],
			"行相同但节点缺失时 restore 应按行重建（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		var bad_row:Array=nb_rig.outfit_row()
		var bad_sig:Array=_outfit_sig(nb_rig)
		nb_rig.restore({})
		var wrong_ver:Dictionary=lost_snap.duplicate(); wrong_ver["version"]=999
		nb_rig.restore(wrong_ver)
		var wrong_hero:Dictionary=lost_snap.duplicate(); wrong_hero["hero"]="Bobo"
		nb_rig.restore(wrong_hero)
		var wrong_backend:Dictionary=lost_snap.duplicate(); wrong_backend["backend"]=Rig.Backend.LEGACY_CODE
		nb_rig.restore(wrong_backend)
		check(nb_rig.outfit_row()==bad_row and _outfit_sig(nb_rig)==bad_sig,
			"坏/不匹配快照不得改动衣装（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])

		# 混搭后整套入口仍应整体替换全部槽位
		nb_rig.wear_outfit_id("")
		nb_rig.wear(Rig.Slot.COAT, 20)
		nb_rig.wear(Rig.Slot.HAT_L, 21)
		nb_rig.wear(Rig.Slot.SCARF, 213)
		check(nb_rig.wear_outfit_id("outfit_020_nobi"),"混搭后整套 020 应成功")
		check(nb_rig.outfit_row()==[20,20,0,20,20] and _outfit_sig(nb_rig)==["outfit_020_nobi_Body","outfit_020_nobi_Bottom","outfit_020_nobi_Headgear"],
			"整套入口应替换混搭的全部槽位（行 %s 画面 %s）"%[str(nb_rig.outfit_row()),str(_outfit_sig(nb_rig))])
		check(nb_rig._glb_outfit_id=="outfit_020_nobi","整套替换后 _glb_outfit_id 应为 020_nobi（实测 %s）"%nb_rig._glb_outfit_id)
	await process_frame

	# ---- 已导入/未导入 GLB 加载优先级与释放 ----
	section("load_glb imported/raw priority")
	var imported_ok:=ResourceLoader.exists(GLB_PATH,"PackedScene")
	var imported:=Rig.load_glb(GLB_PATH)
	check(imported_ok and imported!=null,"已导入骨架应存在并可由 ResourceLoader 加载")
	check(imported!=null and imported.scene_file_path==GLB_PATH,
		"已导入骨架应优先走 ResourceLoader（scene_file_path=%s）"%("" if imported==null else imported.scene_file_path))
	if imported!=null:
		imported.free()
		check(not is_instance_valid(imported),"已导入骨架实例应能释放")
	var raw_path:="user://rig_raw_unimported_%d.glb"%OS.get_process_id()
	var raw_src:=FileAccess.get_file_as_bytes(GLB_PATH)
	var raw_write:=FileAccess.open(raw_path,FileAccess.WRITE)
	if raw_write!=null:
		raw_write.store_buffer(raw_src)
		raw_write.close()
	check(not raw_src.is_empty() and FileAccess.file_exists(raw_path),"未导入 GLB 测试副本写入失败")
	check(not ResourceLoader.exists(raw_path,"PackedScene"),"user:// 未导入 GLB 不应被 ResourceLoader 命中")
	var raw_root:=Rig.load_glb(raw_path)
	check(raw_root!=null and raw_root.scene_file_path=="" and not raw_root.find_children("*","Skeleton3D",true,false).is_empty(),
		"未导入 GLB 应走 GLTFDocument.generate_scene 原始字节分支")
	if raw_root!=null:
		raw_root.free()
		check(not is_instance_valid(raw_root),"未导入 GLB 加载实例应能释放")
	var raw_spawn:=Rig.spawn("Bibi",Rig.Backend.SKELETON_GLB,raw_path) if FileAccess.file_exists(raw_path) else null
	check(raw_spawn!=null and raw_spawn.backend()==Rig.Backend.SKELETON_GLB,"未导入 GLB 应能经 spawn 包装为骨架后端")
	if raw_spawn!=null:
		raw_spawn.free()
		check(not is_instance_valid(raw_spawn),"未导入 GLB 包装骨架应能释放")
	if FileAccess.file_exists(raw_path):
		var raw_err:=DirAccess.remove_absolute(ProjectSettings.globalize_path(raw_path))
		check(raw_err==OK and not FileAccess.file_exists(raw_path),"未导入 GLB 测试副本应清理（err=%d）"%raw_err)

	# ---- spawn/降级路径 ----
	section("spawn & safe degrade")
	check(Rig.spawn("Nobody",Rig.Backend.LEGACY_CODE)==null,"未知角色 spawn 应失败")
	var empty:=Rig.spawn("Bibi",Rig.Backend.SKELETON_GLB,"")
	check(empty!=null and empty.backend()==Rig.Backend.LEGACY_CODE,"空 glb_path 应强制旧后端")
	var missing:=Rig.spawn("Bobo",Rig.Backend.SKELETON_GLB,"user://absent_%d.glb"%OS.get_process_id())
	check(missing!=null and missing.backend()==Rig.Backend.LEGACY_CODE,"缺 .glb 应回退旧后端")
	var via_spawn:=Rig.spawn("Bibi",Rig.Backend.SKELETON_GLB,GLB_PATH)
	check(via_spawn!=null and via_spawn.backend()==Rig.Backend.SKELETON_GLB,"spawn 应能按路径包装骨架")
	var no_rig:=Node3D.new()
	check(Rig.wrap_glb(no_rig,"Bibi")==null,"无 Skeleton3D 的场景应拒绝包装")
	check(via_spawn!=null and via_spawn.ratio()==1.0 and via_spawn.hero_id()=="Bibi","spawn 身份透传错误")
	for probe in [empty,missing,via_spawn,no_rig]:
		if is_instance_valid(probe):probe.free()

	for child in root.get_children(): # 释放场景，避免退出时 RID 泄漏刷屏
		root.remove_child(child)
		child.free()
	await process_frame
	print("RigAdapter %d checks, %d errors"%[checks,failed])
	quit(1 if failed else 0)
