extends RefCounted
## 只在动作中使用握点、座位和关节。两套演出角色沿用原有的毛色、UV 与落脚点。
const Gift = preload("res://snow_street/sleigh_box.gd")
const Assets = preload("res://art/asset_loader.gd")
const REINDEER_GLB := "res://art/creatures/reindeer_rig.glb"
const SIDES := [-1., 1.]

static func _joint(root:Node3D, label:String, pivot:Vector3)->Node3D:
	var part := Node3D.new()
	part.name = label
	part.position = pivot
	root.add_child(part)
	return part

const SEAT:=Vector3(.054,.657,0.)
const NECK:=Vector3(.10,1.22,0.)
const FACE_TURN:=.75

static func shoulder(s:float)->Vector3:
	return Vector3(.032,1.033,s*.284)

static func elbow(s:float)->Vector3:
	return Vector3(.24,.873,.418 if s>0. else -.337)

static func mitten(s:float)->Vector3:
	return Vector3(.61,1.02,.49) if s>0. else Vector3(.64,1.035,-.27)

static func driver(root:Node3D,mats:Dictionary)->void:
	Gift.attach(root,"雪橇与驾车人",mats)

static func deer(root:Node3D,mats:Dictionary,compare_glb:=false)->void:
	# 22 骨样件仅供显式对照。它的 gallop 独立播放，下面的同名空锚点无法驱动蒙皮落蹄。
	var glb_deer:Node3D=Assets.instantiate(REINDEER_GLB) if compare_glb else null
	if glb_deer!=null:
		glb_deer.name="ReindeerGLB"
		# glTF 驯鹿正面朝 +Z，雪橇坐标系鹿首朝 +X，绕 Y 轴旋转 +90° 对齐
		glb_deer.rotation.y=PI*.5
		var shift_s:float=1.0 if root.name=="Deer0" else 0.96
		glb_deer.scale=Vector3.ONE*shift_s
		root.add_child(glb_deer)
		var ap:=glb_deer.find_child("AnimationPlayer",true,false) as AnimationPlayer
		if ap!=null:
			if ap.has_animation("gallop"):
				ap.get_animation("gallop").loop_mode=Animation.LOOP_LINEAR
				ap.play("gallop")
			elif ap.get_animation_list().size()>0:
				ap.play(ap.get_animation_list()[0])
		var rz_abs:=.19
		_joint(root,"TackL",Vector3(.16,.875,rz_abs))
		_joint(root,"TackR",Vector3(.16,.875,-rz_abs))
		_joint(root,"Bell",Vector3(.48,1.02,0.))
		var head_pivot:=Vector3(.50,1.24,0.)
		var head:=_joint(root,"Head",head_pivot)
		_joint(head,"Nose",Vector3(.967,1.315,0.)-head_pivot)
		for s:float in SIDES:
			_joint(head,"EarL" if s>0. else "EarR",Vector3(.533,1.465,s*.076)-head_pivot)
		for j in 4:
			var fore:=j<2
			var side:=1. if j%2==0 else -1.
			var lpos:=Vector3(.32 if fore else -.33,.86,(.112 if fore else .119)*side)
			var joint_c:=Vector3(.35,.48,lpos.z) if fore else Vector3(-.385,.47,lpos.z)
			var sole_c:=Vector3(.35,0.,lpos.z) if fore else Vector3(-.345,0.,lpos.z)
			var leg:=_joint(root,"L%d"%j,lpos)
			var shin:=_joint(leg,"Shin",joint_c-lpos)
			_joint(shin,"Hoof",sole_c-joint_c)
			_joint(shin,"Sole",sole_c-joint_c)
		return
	Gift.attach(root,"前侧拉车伙伴" if root.name=="Deer0" else "后侧拉车伙伴",mats)
