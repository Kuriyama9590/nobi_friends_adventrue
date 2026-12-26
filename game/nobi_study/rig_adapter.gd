class_name RigAdapter
extends Node3D
## 五小只演出统一接口（docs/圣诞小屋/骨骼演出接口契约.md §4）。
## 业务脚本只 import 本文件并只调本类签名；底层 LegacyDriver 包装现有 Cast.make()
## 实例（零视觉差异回退），SkeletonDriver 加载 Skeleton3D .glb。
## Yesbi 果实特例（手挂 root、无尾、叶丛）在适配器内吸收，业务不再写 if hero=="Yesbi"。
## 单位：pose 与偏移用像素单位（211 = 身高）；世界坐标换算经本节点 scale 完成。
## 本单交付 §4.1 签名与双后端骨架；§2 全量动作烘焙、表情贴图集与骨架衣装绑定
## 属后续美术/资源单（契约 §5 未测项），未覆盖处一律「警告一次 + 安全降级」，不中断演出。

signal face_changed(face: int)          # Face 枚举（契约 §3.2）
signal action_finished(action: StringName)
signal snapshot_taken(state: Dictionary)

enum Backend { LEGACY_CODE, SKELETON_GLB }
enum Anchor { HEAD, EAR_L, EAR_R, PAW_L, PAW_R, MOUTH, BACK, WAIST, TAIL,
              FOOT_L, FOOT_R }          # FOOT_* 为补充挂点（契约 §3.1）
enum Slot { COAT = 1, HAT_L = 2, SCARF = 3, BOTTOM = 4, HAT_R = 5 }
enum Face { AUTO = -1, SMILE = 0, BEAM, WOW, LAUGH, SLEEP, WINK, SHY, POUT,
            TEAR, LOVE, HUFFY, GRIN, TAUNT, NEUTRAL, PUZZLED, STUNNED,
            SPARKLE, GLARE, UNIMPRESSED, SMUG, WORRY, SOB, PANIC, FLINCH,
            RELIEVED, BLINK, YAWN, KISS, SAVOR, WHISTLE,
            JOY, CHEW, BITE, MUNCH, INHALE, SQUEEZE }
enum _Mode { PROGRAM, ACTION }

const Cast=preload("res://nobi_study/friend_models.gd")
const Gestures=preload("res://nobi_study/gestures.gd")
const WardrobeScript=preload("res://nobi_study/wardrobe.gd")
const OutfitSpec=preload("res://art/outfit_spec.gd")
const AssetLoader=preload("res://art/asset_loader.gd")

const HEROES: Array[String] = ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
const DEFAULT_GLBS := {
	"Nobi": "res://art/characters/nobi/nobi_rig.glb",
	"Bobo": "res://art/characters/bobo/bobo_rig.glb",
	"Bibi": "res://art/characters/bibi/bibi_rig.glb",
	"Banban": "res://art/characters/banban/banban_rig.glb",
	"Yesbi": "res://art/characters/yesbi/yesbi_rig.glb",
}
const RATIO: Array[float] = [1.0, 1.0, 1.0, 0.75, 0.58]
const HOME_UNIT := 1.06 / 211.0          # 米/像素单位（生活层）
const STUDIO_UNIT := 0.8 / 211.0         # 米/像素单位（展台）

## pose 字典键（StringName）。值 = 相对静止位的 Transform3D，origin 像素单位。
## 缺省通道 = 静止位 + 后端自带的待机微动（呼吸/甩耳），与旧 animate 语义一致。
const CH_HEAD := &"Head"
const CH_BACK := &"Back"
const CH_WAIST := &"Waist"
const CH_TAIL := &"Tail"
const CH_PAW_L := &"PawL"
const CH_PAW_R := &"PawR"
const CH_FOOT_L := &"FootL"
const CH_FOOT_R := &"FootR"

const OWN_PATH := "res://nobi_study/rig_adapter.gd"
const VERSION := 1                        # 快照格式版本
const DESIGN_HEIGHT := 211.0              # 契约 §3：身高 211 像素单位
const EAR_HINGE := Vector3(42.0, 51.0, 38.0)   # Bibi 垂耳铰点（头局部，shapes.gd）
const MOUTH_LOCAL := Vector3(0.0, -28.0, 84.0) # 嘴心（head 局部，breath.gd）
const MOUTH_FRUIT := Vector3(0.0, -28.0, 61.0) # Yesbi 嘴心（root 局部）
## 旧关节名映射（契约 §4.2 LegacyDriver）。
const CH_TO_LEGACY := {
	CH_HEAD: "head", CH_BACK: "body", CH_TAIL: "tail",
	CH_PAW_L: "left_hand", CH_PAW_R: "right_hand",
	CH_FOOT_L: "left_foot", CH_FOOT_R: "right_foot",
}
const ANCHOR_NAMES: Array[String] = ["Head", "EarL", "EarR", "PawL", "PawR",
	"Mouth", "Back", "Waist", "Tail", "FootL", "FootR"]
## 骨架通道候选骨名（按序取第一个存在的；契约骨名优先，兼容现网 bibi_rig.glb 的 Attach_*/分节耳骨）。
const BONE_CANDIDATES := {
	Anchor.HEAD: ["Head"], Anchor.EAR_L: ["EarL", "EarL_01"],
	Anchor.EAR_R: ["EarR", "EarR_01"],
	Anchor.PAW_L: ["PawL", "HandL"], Anchor.PAW_R: ["PawR", "HandR"],
	Anchor.MOUTH: ["Mouth", "Attach_Face"],
	Anchor.BACK: ["Back", "Attach_Back", "Spine"],
	Anchor.WAIST: ["Waist", "Spine", "Pelvis"],
	Anchor.TAIL: ["Tail", "Tail_01"],
	Anchor.FOOT_L: ["FootL"], Anchor.FOOT_R: ["FootR"],
}
## §2 基础动作时长（秒）；其余契约时长一并登记供 action_length 查询。
const ACTION_LENGTHS := {
	&"idle": 3.2, &"walk": 0.8, &"wave": 2.4, &"hop": 1.65,
	&"bow": 2.7, &"dance": 1.2, &"clap": 2.8, &"doze": 3.6,
	&"pair_cuddle": 4.85, &"pair_hug": 4.85, &"pair_lift": 5.0, &"pair_stack": 5.0,
	&"sleep_bed": 2.1, &"bath_tub": 14.0, &"bath_bush": 14.0,
	&"ear_twitch": 0.71, &"hockey_swing": 1.0,
}
## Face ↔ 旧 cel 互转表（契约 §3.2：前 30 项沿用 Gestures.FACES 次序，追加项来自 ink/conversation）。
const CEL_OF_FACE: Array[String] = ["smile", "beam", "wow", "laugh", "sleep", "wink",
	"shy", "pout", "tear", "love", "huffy", "grin", "taunt", "neutral", "puzzled",
	"stunned", "sparkle", "glare", "unimpressed", "smug", "worry", "sob", "panic",
	"flinch", "relieved", "blink", "yawn", "kiss", "savor", "whistle",
	"joy", "chew", "bite", "munch", "inhale", "squeeze"]
## BUSY/OPEN 集合（conversation.gd 现值，契约 §3.2）。
const BUSY_CELS: Array[String] = ["chew", "kiss", "bite", "munch", "sleep", "yawn", "savor", "whistle", "inhale"]
const OPEN_CELS: Array[String] = ["smile", "grin", "beam", "laugh", "joy", "wow", "puzzled"]
## 骨架后端缺失动作的最近似回退（契约 §4.2：库内动作优先，缺则近似映射，再缺走程序帧）。
const GLB_FALLBACK := {&"bow": &"nod", &"doze": &"sleep", &"hop": &"cheer",
	&"dance": &"cheer", &"clap": &"cheer", &"sleep_bed": &"sleep"}
## pose 通道 → 挂点（骨架后端写骨用）。
const _CHANNEL_MAP := {
	CH_HEAD: Anchor.HEAD, CH_BACK: Anchor.BACK, CH_WAIST: Anchor.WAIST,
	CH_TAIL: Anchor.TAIL, CH_PAW_L: Anchor.PAW_L, CH_PAW_R: Anchor.PAW_R,
	CH_FOOT_L: Anchor.FOOT_L, CH_FOOT_R: Anchor.FOOT_R,
}
## ray_hit_part 的部件近似半径（像素单位；头/身为契约 §4.2 椭球的一半）。
const PART_RADII := {
	Anchor.HEAD: Vector3(55.5, 54.5, 51.5), Anchor.BACK: Vector3(40.5, 30.0, 34.0),
	Anchor.PAW_L: Vector3(13.2, 13.0, 13.2), Anchor.PAW_R: Vector3(13.2, 13.0, 13.2),
	Anchor.FOOT_L: Vector3(16.0, 10.0, 15.0), Anchor.FOOT_R: Vector3(16.0, 10.0, 15.0),
	Anchor.TAIL: Vector3(14.0, 12.0, 12.0), Anchor.EAR_L: Vector3(20.0, 26.0, 20.0),
	Anchor.EAR_R: Vector3(20.0, 26.0, 20.0), Anchor.MOUTH: Vector3.ONE * 8.0,
	Anchor.WAIST: Vector3(40.5, 30.0, 34.0),
}

var _backend: Backend = Backend.LEGACY_CODE
var _hero := "Nobi"
var _index := 0
var _actor: Node3D                        # LegacyDriver：Cast.make() 产物
var _fruit := false
var _skeleton: Skeleton3D                 # SkeletonDriver
var _anim: AnimationPlayer
var _glb_root: Node3D
var _px_to_bone := 1.0                    # 骨骼空间米/像素（由 .glb 实测身高换算）
var _bone_idx: Dictionary                 # Anchor -> 骨骼序号（-1 = 场景节点/合成降级）
var _node_rest: Dictionary                # Anchor -> 场景节点挂点的静止局部变换
var _anchors: Dictionary                  # Anchor -> Node3D
var _anchors_ready := false
var _mode: _Mode = _Mode.PROGRAM
var _action: StringName = &""
var _clock := 0.0
var _speed := 1.0
var _loop_override := -1
var _face: Face = Face.AUTO
var _last_pose := {}                      # CH 键 -> Transform3D（最后提交的通道）
var _last_t := 0.0
var _last_walking := false
var _ear_motion := Transform3D.IDENTITY
var _ear_weight := 1.0
var _ear_motion_set := false
var _ear_touch := 0.0
var _cheek := Vector4.ZERO
var _tint := Vector3.ONE
var _tail := Vector2.ZERO                 # (yaw, roll)
var _tail_override := false
var _leaf := {}                           # 叶丛序号 -> 弯曲量
var _speak := {"opening": Vector2.ZERO, "gaze": Vector2.ZERO, "lid": Face.AUTO, "saying": false}
var _outfit := [0, 0, 0, 0, 0]
var _wardrobe: RefCounted = null
var _fur_mats: Array[Material] = []
var _warned := {}

# ---- 创建 ----------------------------------------------------------------
## 包装既有实例（旧模型回退路径）。actor 须是 Cast.make(i) 产物；内部记录 backend。
static func wrap(actor: Node3D) -> RigAdapter:
	if actor == null or not ("hero" in actor and "parts" in actor):
		push_error("【RigAdapter】wrap 需要 Cast.make() 产物，收到 %s" % [actor])
		return null
	var adapter: RigAdapter = load(OWN_PATH).new()
	adapter.name = "Rig_%s" % str(actor.get("hero"))
	adapter._setup_legacy(actor)
	return adapter

## 包装已实例化的 Skeleton3D .glb 场景根（如 res://art/characters/bibi/bibi_rig.glb）。
## 场景须含 Skeleton3D；缺失时按安全降级返回 null 并报错。
static func wrap_glb(glb_root: Node3D, hero_name: String) -> RigAdapter:
	if glb_root == null:
		push_error("【RigAdapter】wrap_glb 收到空场景（hero=%s）" % hero_name)
		return null
	var skeleton: Skeleton3D = null
	for node in glb_root.find_children("*", "Skeleton3D", true, false):
		skeleton = node
		break
	if skeleton == null:
		push_error("【RigAdapter】%s 的场景里没有 Skeleton3D，无法按骨架后端包装" % hero_name)
		return null
	var index := HEROES.find(hero_name)
	if index < 0:
		push_warning("【RigAdapter】角色名 %s 不在 HEROES 内，按 Nobi 的身高比处理" % hero_name)
		index = 0
	var adapter: RigAdapter = load(OWN_PATH).new()
	adapter.name = "Rig_glb_%s" % hero_name
	adapter._setup_glb(glb_root, skeleton, hero_name, index)
	return adapter

## 创建新角色。hero 取 HEROES 之一；glb_path 为空时强制 LEGACY_CODE（契约 §4.1）。
## 指定的 .glb 不存在或解析失败时警告并回退 LEGACY_CODE，保证演出不中断。
static func spawn(hero: String, backend: Backend, glb_path: String = "") -> RigAdapter:
	var index := HEROES.find(hero)
	if index < 0:
		push_error("【RigAdapter】未知角色 %s" % hero)
		return null
	if backend == Backend.LEGACY_CODE or glb_path.is_empty():
		return load(OWN_PATH).wrap(Cast.make(index))
	var root := load_glb(glb_path)
	if root == null:
		push_warning("【RigAdapter】%s 加载失败，角色 %s 回退旧模型后端" % [glb_path, hero])
		return load(OWN_PATH).wrap(Cast.make(index))
	var adapter := wrap_glb(root, hero)
	if adapter != null:
		return adapter
	root.free()
	return load(OWN_PATH).wrap(Cast.make(index))

## 按默认 0.5.0 标准骨架路径创建角色，缺失时自动回退旧模型。
static func spawn_default_glb(hero: String) -> RigAdapter:
	return spawn(hero, Backend.SKELETON_GLB, str(DEFAULT_GLBS.get(hero, "")))

## 身高比工具（业务原来读 Cast.RATIO 的替代）。
static func ratio_of(hero_index: int) -> float:
	if hero_index < 0 or hero_index >= RATIO.size():
		push_warning("【RigAdapter】未知角色序号 %d，按 Nobi 处理" % hero_index)
		return RATIO[0]
	return RATIO[hero_index]

## 挂点名/枚举互转（字符串只出现在适配器边界）。
static func anchor_of(name: Variant) -> int:
	if name is int:
		return name if name >= 0 and name < ANCHOR_NAMES.size() else -1
	var key := String(name)
	var index := ANCHOR_NAMES.find(key)
	if index < 0:
		for i in ANCHOR_NAMES.size():
			if ANCHOR_NAMES[i].to_lower() == key.to_lower():
				index = i
				break
	return index

## Face → 旧 cel 字符串（AUTO 得空串）。
static func face_cel(face: int) -> String:
	return "" if face < 0 or face >= CEL_OF_FACE.size() else CEL_OF_FACE[face]

## 旧 cel 字符串 → Face（未收录返回 AUTO）。
static func cel_face(cel: String) -> int:
	return CEL_OF_FACE.find(cel)

## 运行时加载 .glb：优先走导入缓存；工程未导入时按字节解析（无头环境可用）。
static func load_glb(path: String) -> Node3D:
	# 导出包只有 .import 和重映射场景，原始 GLB 文件可以不存在。
	if ResourceLoader.exists(path, "PackedScene"):
		var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
		if packed != null:
			return packed.instantiate()
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var bytes := FileAccess.get_file_as_bytes(path)
	if doc.append_from_buffer(bytes, path.get_base_dir(), state) != OK:
		return null
	return doc.generate_scene(state) as Node3D

# ---- 身份 ----------------------------------------------------------------
func hero_id() -> String:
	return _hero

func hero_index() -> int:
	return _index

func ratio() -> float:
	return RATIO[_index]

func backend() -> Backend:
	return _backend

func is_fruit() -> bool:
	return _fruit

# ---- 每帧驱动 -------------------------------------------------------------
## 与旧 animate 等价；pose 键用 CH_*；face 用 Face 枚举（AUTO 时由当前动作的
## 自动表情规则决定，契约 §2.8）。t 为该角色的动画时钟（旧约定：t + i*错拍）。
func drive(pose: Dictionary, face: Face, t: float, walking: bool) -> void:
	_mode = _Mode.PROGRAM
	_last_pose = pose.duplicate()
	_last_t = t
	_last_walking = walking
	if face >= 0:
		_face = face
	_submit(pose, _effective_cel(face), t, walking)

## 播放 §2 动作库动作。loop_override: -1=用库定义 / 0=不循环 / 1=循环。
## blend 秒；speed 缩放（soft 少动效用 speed+seek，静止帧 speed=0）。
## Legacy 后端按 §4.2 复用现网采样节奏逐帧产出 pose 再走 animate，保证回退零差异。
func play(action: StringName, loop_override := -1, speed := 1.0, blend := 0.15) -> void:
	_action = action
	_loop_override = loop_override
	_speed = speed
	_clock = 0.0
	_mode = _Mode.ACTION
	if _backend == Backend.SKELETON_GLB and _anim != null:
		_play_skeleton(action, blend)
	else:
		_apply_action_frame()

func stop(blend := 0.15) -> void:
	_mode = _Mode.PROGRAM
	_action = &""
	if _backend == Backend.SKELETON_GLB and _anim != null:
		_anim.stop()   # 4.x AnimationPlayer 无淡出，blend 仅为签名兼容（骨架回退立即停）
		_reset_bones()
	# 旧后端保持最后一帧，等待业务的下一次 drive/play。

func seek(seconds: float) -> void:
	_clock = seconds
	if _mode != _Mode.ACTION:
		return
	if _backend == Backend.SKELETON_GLB and _anim != null and _anim.has_animation(_anim_name(_action)):
		_anim.seek(seconds, true)
		return
	_apply_action_frame()

func is_playing(action: StringName = &"") -> bool:
	if _mode != _Mode.ACTION:
		return false
	if action != &"" and action != _action:
		return false
	if _backend == Backend.SKELETON_GLB and _anim != null:
		return _anim.is_playing()
	return true

func current_action() -> StringName:
	return _action

func action_length(action: StringName) -> float:
	if _backend == Backend.SKELETON_GLB and _anim != null:
		var full := _resolve_anim(action)
		if full != &"":
			return _anim.get_animation(full).length
	return ACTION_LENGTHS.get(action, 0.0)

## 参数帧动作（companion_* 的 27 种，契约 §2.5）。现网采样函数依赖场景上下文，
## 本单先登记参数并按待机降级，待动作烘焙单接入正式帧表。
func play_parametric(kind: StringName, params: Dictionary) -> void:
	_warn_once("parametric", "参数帧动作 %s 尚未接入程序帧表，先按待机降级（契约 §2.5 待烘焙）" % kind)
	set_meta("parametric_kind", String(kind))
	set_meta("parametric_params", params.duplicate())
	play(&"idle")

# ---- 手部 IK（契约 §4.2：复用 tale_presents 的防回退线搜索，误差单调不增） ----
## side: -1 左 / 1 右。target 世界坐标。shift 限幅 110 像素单位，与旧算法一致。
func reach(target: Vector3, side := -1, iters := 8) -> void:
	var key: StringName = CH_PAW_L if side < 0 else CH_PAW_R
	var paw := _paw_node(side)
	if paw == null:
		return
	var base := _last_pose.duplicate()
	var basis0: Basis = base.get(key, Transform3D.IDENTITY).basis
	var shift: Vector3 = base.get(key, Transform3D.IDENTITY).origin.limit_length(110.0)
	var pose := base.duplicate()
	pose[key] = Transform3D(basis0, shift)
	_submit_frame(pose)
	var err := paw.global_position.distance_to(target)
	var step := 0.7
	for k in maxi(iters, 16):
		var delta: Vector3 = (to_local(target) - to_local(paw.global_position)) * step
		var try_shift := (shift + delta).limit_length(110.0)
		var try_pose := pose.duplicate()
		try_pose[key] = Transform3D(basis0, try_shift)
		_submit_frame(try_pose)
		var err_try := paw.global_position.distance_to(target)
		if err_try < err - 0.0002:
			shift = try_shift
			pose = try_pose
			err = err_try
			step = minf(0.95, step * 1.35)
		else:
			step *= 0.5
			if step < 0.004:
				break
	_submit_frame(pose)

## 双手同时解算（旧 tale_presents._ik2 的误差和单调不增主循环）。
func reach_both(left_world: Vector3, right_world: Vector3, iters := 4) -> void:
	var paw_l := _paw_node(-1)
	var paw_r := _paw_node(1)
	if paw_l == null or paw_r == null:
		return
	var base := _last_pose.duplicate()
	var basis_l: Basis = base.get(CH_PAW_L, Transform3D.IDENTITY).basis
	var basis_r: Basis = base.get(CH_PAW_R, Transform3D.IDENTITY).basis
	var shift_l: Vector3 = base.get(CH_PAW_L, Transform3D.IDENTITY).origin.limit_length(110.0)
	var shift_r: Vector3 = base.get(CH_PAW_R, Transform3D.IDENTITY).origin.limit_length(110.0)
	var pose := base.duplicate()
	pose[CH_PAW_L] = Transform3D(basis_l, shift_l)
	pose[CH_PAW_R] = Transform3D(basis_r, shift_r)
	_submit_frame(pose)
	var err := paw_l.global_position.distance_to(left_world) + paw_r.global_position.distance_to(right_world)
	var step := 0.75
	for k in maxi(iters * 2, 10):
		var dl: Vector3 = (to_local(left_world) - to_local(paw_l.global_position)) * step
		var dr: Vector3 = (to_local(right_world) - to_local(paw_r.global_position)) * step
		var try_l := (shift_l + dl).limit_length(110.0)
		var try_r := (shift_r + dr).limit_length(110.0)
		var try_pose := pose.duplicate()
		try_pose[CH_PAW_L] = Transform3D(basis_l, try_l)
		try_pose[CH_PAW_R] = Transform3D(basis_r, try_r)
		_submit_frame(try_pose)
		var err_try := paw_l.global_position.distance_to(left_world) + paw_r.global_position.distance_to(right_world)
		if err_try < err - 0.0005:
			shift_l = try_l
			shift_r = try_r
			pose = try_pose
			err = err_try
			step = minf(0.9, step * 1.3)
		else:
			step *= 0.5
			if step < 0.02:
				break
	_submit_frame(pose)

## 相对偏移抬爪（conversation.paw / yard_stage 推球）：在当前姿态上叠加，offset 像素单位，
## 语义 = 旧 Talk.paw 的 (−side*fold, lift, reach)。
func reach_offset(side: int, offset: Vector3) -> void:
	var key: StringName = CH_PAW_L if side < 0 else CH_PAW_R
	var pose := _last_pose.duplicate()
	var current: Transform3D = pose.get(key, Transform3D.IDENTITY)
	pose[key] = Transform3D(current.basis, current.origin + offset)
	_submit_frame(pose)

# ---- 表情与说话 -----------------------------------------------------------
## AUTO 交还给动作的自动表情规则（契约 §2.8）。
func set_face(face: Face) -> void:
	_face = face
	_show_cel(_effective_cel(face))
	face_changed.emit(face)

func current_face() -> Face:
	return _face

## 契约 §3.3 说话通道。每帧或状态变化时调用；开口量化与旧 SpeakingInk 一致。
func speak(opening: Vector2, gaze: Vector2, lid: Face, saying: bool) -> void:
	_speak = {"opening": opening, "gaze": gaze, "lid": lid, "saying": saying}
	match _backend:
		Backend.LEGACY_CODE:
			var ink: Variant = _actor.get("ink") if _actor != null else null
			if ink != null and ink.has_method("perform"):
				# SpeakingInk 内部量化；lid 字符串在适配器边界转换。
				ink.perform(opening, gaze, face_cel(lid), saying)
			else:
				_speak_plain_ink(opening, lid, saying)
		Backend.SKELETON_GLB:
			# 表情贴图集待美术侧定稿（契约 §5.3），先按量化规则记账，不中断演出。
			_warn_once("speak_glb", "骨架后端说话通道先记账（表情贴图集方案待美术确认）")

# ---- 挂点与查询 -----------------------------------------------------------
## 返回挂点节点（旧后端：parts 关节或合成定位 Node3D，含 ear_motion 合成偏移；
## 新后端：BoneAttachment3D）。返回值只许挂子节点，不许改其变换。
func anchor(which: Anchor) -> Node3D:
	_ensure_anchors()
	return _anchors.get(which)

## 挂点全局变换（替代 parts.head.global_transform / to_global 等全部读取）。
func anchor_global(which: Anchor) -> Transform3D:
	var node := anchor(which)
	return node.global_transform if node != null else global_transform

## 双手世界坐标中点（旧 (l+r)*.5 采样）。
func paws_center_world() -> Vector3:
	return (anchor_global(Anchor.PAW_L).origin + anchor_global(Anchor.PAW_R).origin) * 0.5

## 把道具挂到指定挂点。socket 接受 Anchor 枚举或挂点名字符串。返回所用挂点节点。
func attach_prop(socket: Variant, prop: Node3D) -> Node3D:
	var which := anchor_of(socket)
	if which < 0:
		push_warning("【RigAdapter】未知挂点 %s，道具未挂载" % [socket])
		return null
	var node := anchor(which)
	if node == null:
		push_warning("【RigAdapter】挂点 %s 不可用（模型未就绪），道具未挂载" % ANCHOR_NAMES[which])
		return null
	node.add_child(prop)
	return node

# ---- 衣装 ----------------------------------------------------------------
## 真实状态源：_outfit 行与当前挂在 _skeleton 下的服装网格一一对应。
## 整套（wear_outfit_id）与逐槽（wear）入口只经 _apply_glb_outfit 提交，
## 加载或校验失败时先返回 false，不改动任何字段。
var _glb_outfit_nodes: Array[Node3D] = []              # 当前全部可见服装网格（各槽并集）
var _glb_outfit_id := ""                               # 当前代表套装 id；空=未穿
var _glb_slot_nodes: Array = [[], [], [], [], []]      # 槽位 1..5 → 当前挂载的 MeshInstance3D
var _glb_slot_src: Array[String] = ["", "", "", "", ""] # 槽位 → 提供该衣片的 outfit_id
var _glb_last_outfit_id := ""                          # 最近一次成功穿戴的 outfit_id
var _glb_full_outfit_id := ""                          # 最近一次以整套方式穿上的 outfit_id（重复调用幂等）

func _slot_ids_of(spec: Dictionary) -> Dictionary:
	var raw: Variant = spec.get("raw", {})
	if raw is Dictionary:
		var ids: Variant = (raw as Dictionary).get("slot_ids", {})
		if ids is Dictionary:
			return ids
	return {}

func _outfit_allowed(spec: Dictionary) -> bool:
	if spec.is_empty():
		return false
	var heroes: Array = spec.get("heroes", [])
	if _hero in heroes:
		return true
	return bool(spec.get("rabbit_shared", false)) and _hero in ["Nobi", "Bobo", "Bibi"]

func _legacy_key(id: int) -> String:
	return "%d:%s" % [id, _hero] if (id == 20 or id == 21) else str(id)

## 服装 GLB 网格后缀 → 槽位（0 基）。Body/Bottom/Neck(Bag)/Headgear(FaceWear/Headphone)。
## 双耳共用的头饰是单个网格，按目录 slot_ids 同时落 2、5 槽，不能拆成左右单片。
func _outfit_mesh_slots(outfit_id: String, mesh_name: String, slot_ids: Dictionary) -> Array:
	var stem := mesh_name
	if stem.begins_with(outfit_id + "_"):
		stem = stem.substr(outfit_id.length() + 1)
	elif stem.contains("_"):
		stem = stem.get_slice("_", stem.get_slice_count("_") - 1)
	match stem:
		"Body":
			return [0] if slot_ids.has("1") else []
		"Bottom":
			return [3] if slot_ids.has("4") else []
		"Neck", "Bag":
			if slot_ids.has("3"):
				return [2]
			# 个别整套（109、021_nobi）目录未列 3 槽却带领饰网格：随衣身槽一并管理。
			for key in ["1", "2", "4", "5"]:
				if slot_ids.has(key):
					return [int(key) - 1]
			return []
		"Headgear", "FaceWear", "Headphone":
			var head_slots: Array = []
			if slot_ids.has("2"):
				head_slots.append(1)
			if slot_ids.has("5"):
				head_slots.append(4)
			return head_slots
	return []

## 清理指定槽位当前衣片；多槽共用网格会从所有槽位一并摘除。同帧立即隐藏，避免重拍见旧衣。
func _clear_glb_slots(slots: Array) -> void:
	var doomed := {}
	for s: int in slots:
		for n: Node3D in _glb_slot_nodes[s]:
			doomed[n] = true
	if doomed.is_empty():
		return
	for n: Node3D in doomed:
		if is_instance_valid(n):
			# queue_free 到帧末才执行。试衣镜在同一帧重拍时不能看到上一套。
			n.hide()
			# 若继续挂在 Skeleton3D 下，同帧补穿同名网格会被 Godot 自动改名；
			# 先立即摘出层级，既保证不可见，也保住新网格的稳定节点名。
			var parent := n.get_parent()
			if parent != null:
				parent.remove_child(n)
			n.queue_free()
	for s in 5:
		var kept: Array = []
		for n: Node3D in _glb_slot_nodes[s]:
			if not doomed.has(n) and is_instance_valid(n):
				kept.append(n)
		if kept.size() != _glb_slot_nodes[s].size():
			_glb_slot_nodes[s] = kept
			if kept.is_empty():
				_glb_slot_src[s] = ""
				_outfit[s] = 0

func _refresh_glb_state() -> void:
	_glb_outfit_nodes.clear()
	var seen := {}
	for s in 5:
		for n: Node3D in _glb_slot_nodes[s]:
			if is_instance_valid(n) and not seen.has(n):
				seen[n] = true
				_glb_outfit_nodes.append(n)
	if _glb_outfit_nodes.is_empty():
		_glb_outfit_id = ""
		_glb_last_outfit_id = ""
		_glb_full_outfit_id = ""
		return
	var active := {}
	for s in 5:
		if not _glb_slot_nodes[s].is_empty() and _glb_slot_src[s] != "":
			active[_glb_slot_src[s]] = true
	if _glb_last_outfit_id != "" and active.has(_glb_last_outfit_id):
		_glb_outfit_id = _glb_last_outfit_id
		return
	_glb_outfit_id = ""
	for s in 5:
		if not _glb_slot_nodes[s].is_empty():
			_glb_outfit_id = _glb_slot_src[s]
			break
	_glb_last_outfit_id = _glb_outfit_id

func _clear_glb_outfit() -> void:
	_clear_glb_slots([0, 1, 2, 3, 4])
	for s in 5:
		_glb_slot_nodes[s] = []
		_glb_slot_src[s] = ""
		_outfit[s] = 0
	_glb_full_outfit_id = ""
	_glb_last_outfit_id = ""
	_refresh_glb_state()

## 加载并提交一套/一件服装。only_slots 为空 = 整套替换；否则只替换指定槽位（0 基）。
## 任何校验或加载失败都在改动状态前返回 false。
func _apply_glb_outfit(outfit_id: String, spec: Dictionary, only_slots: Array) -> bool:
	if _backend != Backend.SKELETON_GLB or _skeleton == null:
		return false
	var slot_ids := _slot_ids_of(spec)
	var gpath := str(spec.get("glb_path", ""))
	if gpath.is_empty():
		gpath = "res://art/outfits/meshes/%s.glb" % outfit_id
	var inst := AssetLoader.instantiate(gpath)
	if inst == null:
		return false
	var selected: Array = []
	var covered := {}
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		if not (m is MeshInstance3D):
			continue
		var mi := m as MeshInstance3D
		var slots := _outfit_mesh_slots(outfit_id, str(mi.name), slot_ids)
		if slots.is_empty():
			continue
		if not only_slots.is_empty():
			var hit := false
			for s: int in slots:
				if s in only_slots:
					hit = true
					break
			if not hit:
				continue
		selected.append({"node": mi, "slots": slots})
		for s: int in slots:
			covered[s] = true
	if selected.is_empty():
		inst.free()
		return false
	if not only_slots.is_empty():
		var got := false
		for s: int in only_slots:
			if covered.has(s):
				got = true
				break
		if not got:
			inst.free()
			return false
	# 加载与筛选全部通过，下面才提交真实状态。
	var affected: Array = []
	if only_slots.is_empty():
		affected = [0, 1, 2, 3, 4]
	else:
		for k in covered.keys():
			affected.append(int(k))
	_clear_glb_slots(affected)
	if only_slots.is_empty():
		for s in 5:
			_glb_slot_nodes[s] = []
			_glb_slot_src[s] = ""
			_outfit[s] = 0
	else:
		for s: int in affected:
			_glb_slot_src[s] = ""
			_outfit[s] = 0
	for entry in selected:
		var mi: MeshInstance3D = entry.node
		if mi.get_parent() != null:
			mi.get_parent().remove_child(mi)
		mi.owner = null
		_skeleton.add_child(mi)
		mi.skeleton = NodePath("..")
		for s: int in entry.slots:
			_glb_slot_nodes[s].append(mi)
			_glb_slot_src[s] = outfit_id
			_outfit[s] = int(slot_ids.get(str(s + 1), 0))
	inst.free()
	_glb_full_outfit_id = outfit_id if only_slots.is_empty() else ""
	_glb_last_outfit_id = outfit_id
	_refresh_glb_state()
	return true

## 骨架后端按标准 outfit_id（如 "outfit_021_nobi" / "outfit_102"）挂载 0.5.0 骨骼服装 .glb，
## 共享角色主 Skeleton3D 实时跟随全部动作。空字符串表示脱下整套；失败不改动当前衣装。
func wear_outfit_id(outfit_id: String) -> bool:
	if _backend != Backend.SKELETON_GLB or _skeleton == null:
		return false
	if outfit_id.is_empty():
		_clear_glb_outfit()
		return true
	if outfit_id == _glb_full_outfit_id and not _glb_outfit_nodes.is_empty():
		return true
	var spec := OutfitSpec.get_by_id(outfit_id)
	if spec.is_empty() or not _outfit_allowed(spec):
		return false
	return _apply_glb_outfit(outfit_id, spec, [])

## id 空间沿用 wardrobe（0=脱）；骨架后端按目录旧编号经 OutfitSpec 绑定真实骨骼服装 .glb。
## 逐槽混搭只替换该槽（及无法拆分的共用头饰槽），其余槽位保持不变。
## 未收录旧编号、角色不适配、原设计无此槽或加载失败均保持原状态不变。
func wear(slot: Slot, id: int) -> void:
	if slot < 1 or slot > 5:
		push_warning("【RigAdapter】未知衣装槽位 %d" % slot)
		return
	if _backend == Backend.LEGACY_CODE:
		_outfit[slot - 1] = id
		_wardrobe_of().change(_actor, slot, id)
		return
	var s := int(slot) - 1
	if id == 0:
		_clear_glb_slots([s])
		_outfit[s] = 0
		_glb_slot_src[s] = ""
		_glb_full_outfit_id = ""
		_refresh_glb_state()
		return
	if id < 0:
		_warn_once("wear_bad_id_%d" % id, "骨架后端拒绝负旧编号 %d，衣装保持不变" % id)
		return
	var key := _legacy_key(id)
	var spec := OutfitSpec.get_by_legacy(key)
	if spec.is_empty():
		_warn_once("wear_no_spec_%d" % id, "旧编号 %s 无对应 0.5.0 服装 GLB，衣装保持不变" % key)
		return
	if not _outfit_allowed(spec):
		_warn_once("wear_hero_%s_%d" % [_hero, id], "衣装 %s 不适配角色 %s，衣装保持不变" % [str(spec.get("id", "")), _hero])
		return
	var oid := str(spec.get("id", ""))
	var slot_ids := _slot_ids_of(spec)
	if not slot_ids.has(str(slot)):
		_warn_once("wear_slot_%s_%d" % [oid, int(slot)], "衣装 %s 原设计不含槽位 %d，已拒绝" % [oid, int(slot)])
		return
	if _glb_slot_src[s] == oid and int(_outfit[s]) == id and not _glb_slot_nodes[s].is_empty():
		return
	if not _apply_glb_outfit(oid, spec, [s]):
		_warn_once("wear_load_%s" % oid, "衣装 %s 加载或取片失败，衣装保持不变" % oid)

func outfit_row() -> Array:
	return _outfit.duplicate()

## 帽球、围巾垂尾次级摆动沿用 wardrobe.follow 的 action 语义（契约 §3.4）。
func follow(t: float, action: StringName) -> void:
	if _backend == Backend.LEGACY_CODE:
		_wardrobe_of().follow(_actor, t, String(action))

# ---- 特效通道（契约 §1.3）--------------------------------------------------
## 仅 Bibi 生效；旧后端直写 ear_motion shader 参数（现网行为），骨架后端弯 EarL/EarR 骨。
func set_ear_motion(xf: Transform3D, weight := 1.0) -> void:
	if _hero != "Bibi":
		_warn_once("ear_non_bibi", "set_ear_motion 仅 Bibi 生效")
		return
	_ear_motion = xf
	_ear_weight = clampf(weight, 0.0, 1.0)
	_ear_motion_set = true
	if _backend == Backend.LEGACY_CODE:
		var wxf := _weighted_ear()
		_actor.ear_motion = wxf
		_write_fur_param("ear_motion", wxf)
	_sync_anchors()

func set_ear_touch(w: float) -> void:
	_ear_touch = w
	if _backend == Backend.LEGACY_CODE:
		_write_fur_param("ear_touch", w)

func set_cheek_plane(plane: Vector4) -> void:
	_cheek = plane
	if _backend == Backend.LEGACY_CODE:
		_write_fur_param("cheek_plane", plane)

func set_tint(rgb: Vector3) -> void:
	_tint = rgb
	if _backend == Backend.LEGACY_CODE:
		for mat in _fur_materials():
			if mat is ShaderMaterial:
				mat.set_shader_parameter("environment_tint", rgb)
	else:
		_warn_once("tint_glb", "骨架后端 environment_tint 先记账（材质拓扑待美术确认）")

func set_flick(v: float) -> void:
	if _backend == Backend.LEGACY_CODE:
		_write_fur_param("flick", v)

func set_breath(v: float) -> void:
	if _backend == Backend.LEGACY_CODE:
		_write_fur_param("breath", v)

## Banban 猫尾摆动（覆盖旧 cat_tail 自带的节拍摆）。
func set_tail_sway(yaw: float, roll: float) -> void:
	_tail = Vector2(yaw, roll)
	_tail_override = true
	if _backend == Backend.LEGACY_CODE:
		_apply_tail_override()

## Yesbi 叶丛弯曲（叠加在现网 blades 摆动之上）。
func set_leaf_bend(index: int, bend: float) -> void:
	_leaf[index] = bend
	if _backend == Backend.LEGACY_CODE:
		_apply_leaf_bends()

# ---- 镜头与遮挡 ------------------------------------------------------------
## 骨架锚点全局基含 fit 内部缩放：取锚点朝向，把世界点换算成「像素空间中的部件局部」。
func _anchor_local_px(which: int, eye: Vector3) -> Vector3:
	var xf := anchor_global(which)
	var inv := global_transform.affine_inverse()
	var unit: float = maxf(xf.basis.get_scale().x, 0.000001)
	var rot: Basis = xf.basis.scaled(Vector3.ONE / unit)
	return rot.inverse() * (inv * eye - inv * xf.origin)

## 旧 life_art.camera_inside：头/身椭球（Yesbi 果实椭球）命中测试。
func occludes(eye: Vector3) -> bool:
	if _backend == Backend.LEGACY_CODE:
		if _actor == null:
			return false
		if _actor.global_position.distance_squared_to(eye) > 2.0:
			return false
		if _fruit:
			var carrot: Vector3 = _actor.root_joint.to_local(eye)
			return (carrot / Vector3(83.0, 105.0, 78.0)).length_squared() < 1.0
		var head: Vector3 = _actor.parts.head.to_local(eye)
		if ((head - Vector3.UP * 14.0) / Vector3(111.0, 109.0, 103.0)).length_squared() < 1.0:
			return true
		var body: Vector3 = _actor.parts.body.to_local(eye)
		return (body / Vector3(81.0, 60.0, 68.0)).length_squared() < 1.0
	# 骨架后端：锚点全局基含 fit 内部缩放，先统一换到适配器像素空间再测椭球
	# （契约 §4.2，误差容忍 ±10%）。
	if _fruit:
		return (_anchor_local_px(Anchor.HEAD, eye) / Vector3(83.0, 105.0, 78.0)).length_squared() < 1.0
	var head_local: Vector3 = _anchor_local_px(Anchor.HEAD, eye)
	if ((head_local - Vector3.UP * 14.0) / Vector3(111.0, 109.0, 103.0)).length_squared() < 1.0:
		return true
	return (_anchor_local_px(Anchor.BACK, eye) / Vector3(81.0, 60.0, 68.0)).length_squared() < 1.0

## 旧 companion_touch：指定部件的射线命中（ray 原点+方向），返回进入距离；<=0.0 = 未命中。
## dir 按单位向量解释，返回值单位=米。
func ray_hit_part(from: Vector3, dir: Vector3, part: Anchor) -> float:
	var node := anchor(part)
	if node == null:
		return -1.0
	var radii: Vector3 = PART_RADII.get(part, Vector3.ONE * 20.0)
	if _fruit and part in [Anchor.HEAD, Anchor.BACK, Anchor.WAIST]:
		radii = Vector3(41.5, 52.5, 39.0)
	var local := node.global_transform.affine_inverse()
	var unit := 1.0
	if _backend == Backend.SKELETON_GLB:
		# 骨架锚点局部单位是骨骼米，先折算回像素再进椭球方程。
		unit = 1.0 / maxf(_px_to_bone, 0.000001)
	var q: Vector3 = ((local * from) * unit) / radii
	var w: Vector3 = ((local.basis * dir) * unit).normalized()
	var a := w.dot(w)
	if a <= 0.000001:
		return -1.0
	var b := 2.0 * q.dot(w)
	var c := q.dot(q) - 1.0
	var disc := b * b - 4.0 * a * c
	if disc < 0.0:
		return -1.0
	var t := (-b - sqrt(disc)) / (2.0 * a)
	if t < 0.0:
		t = (-b + sqrt(disc)) / (2.0 * a)
	if t < 0.0:
		return -1.0
	var px_scale: float = (global_transform.basis * Vector3(1.0, 0.0, 0.0)).length()
	return t * maxf(px_scale, 0.000001)

# ---- 演出冻结（旧 eve_picture 手工快照的正式化） -----------------------------
func snapshot() -> Dictionary:
	var state := {
		"version": VERSION, "backend": _backend, "hero": _hero,
		"visible": visible, "face": _face, "cel": _current_cel(),
		"mode": _mode, "action": _action, "clock": _clock,
		"speed": _speed, "loop": _loop_override,
		"pose": _last_pose.duplicate(), "walking": _last_walking,
		"ear_motion": _ear_motion, "ear_weight": _ear_weight, "ear_motion_set": _ear_motion_set,
		"ear_touch": _ear_touch, "cheek": _cheek, "tint": _tint,
		"tail": _tail, "tail_override": _tail_override, "leaf": _leaf.duplicate(),
		"speak": _speak.duplicate(), "outfit": _outfit.duplicate(),
	}
	snapshot_taken.emit(state)
	return state

func _parse_outfit_row(value: Variant) -> Array:
	var row := [0, 0, 0, 0, 0]
	if value is Array:
		var src: Array = value
		for s in mini(5, src.size()):
			var v: Variant = src[s]
			if v is int or v is float:
				row[s] = int(v)
	return row

## 骨架后端：当前可见衣片是否与衣装行一致（逐槽有片、共享头饰双槽都有片）。
func _glb_row_matches(target: Array) -> bool:
	for s in 5:
		var id := int(target[s])
		if id <= 0:
			if not _glb_slot_nodes[s].is_empty() or int(_outfit[s]) != 0:
				return false
		elif _glb_slot_nodes[s].is_empty() or int(_outfit[s]) != id:
			return false
	return true

## 按保存的衣装行重建骨架服装：只走同一逐槽 wear 入口，缺件/不适用编号的槽保持为空。
func _rebuild_outfit_row(target: Array) -> void:
	_clear_glb_outfit()
	for s in 5:
		var id := int(target[s])
		if id > 0 and int(_outfit[s]) != id:
			wear(s + 1, id)
	for s in 5:
		if int(target[s]) <= 0 and not _glb_slot_nodes[s].is_empty():
			_clear_glb_slots([s])
			_outfit[s] = 0
			_glb_slot_src[s] = ""
	for s in 5:
		if _glb_slot_nodes[s].is_empty():
			_outfit[s] = 0
			_glb_slot_src[s] = ""
	_glb_full_outfit_id = ""
	_refresh_glb_state()

func restore(state: Dictionary) -> void:
	if state.is_empty():
		return
	if int(state.get("version", -1)) != VERSION or str(state.get("hero", "")) != _hero \
			or int(state.get("backend", -1)) != _backend:
		_warn_once("restore_mismatch", "快照与当前角色不匹配，已忽略 restore")
		return
	visible = bool(state.get("visible", true))
	_ear_motion = state.get("ear_motion", Transform3D.IDENTITY)
	_ear_weight = float(state.get("ear_weight", 1.0))
	_ear_motion_set = bool(state.get("ear_motion_set", false))
	_ear_touch = float(state.get("ear_touch", 0.0))
	_cheek = state.get("cheek", Vector4.ZERO)
	_tint = state.get("tint", Vector3.ONE)
	_tail = state.get("tail", Vector2.ZERO)
	_tail_override = bool(state.get("tail_override", false))
	_leaf = Dictionary(state.get("leaf", {})).duplicate()
	_speak = Dictionary(state.get("speak", _speak)).duplicate()
	var saved_outfit := _parse_outfit_row(state.get("outfit", _outfit))
	if _backend == Backend.LEGACY_CODE:
		for slot in 5:
			if saved_outfit[slot] != _outfit[slot]:
				wear(slot + 1, saved_outfit[slot])
	else:
		# 先按同一逐槽入口补齐差异槽位；若行相同但节点缺失（例如上次失败/被清空），按行重建。
		for s in 5:
			if int(saved_outfit[s]) != int(_outfit[s]):
				wear(s + 1, int(saved_outfit[s]))
		if not _glb_row_matches(saved_outfit):
			_rebuild_outfit_row(saved_outfit)
	var face: Face = state.get("face", Face.AUTO)
	var pose: Dictionary = state.get("pose", {})
	_mode = _Mode.PROGRAM
	drive(pose, face, float(state.get("clock", 0.0)), bool(state.get("walking", false)))
	_replay_effects()
	var action: StringName = state.get("action", &"")
	if _mode_from_raw(int(state.get("mode", 0))) == _Mode.ACTION and action != &"":
		play(action, int(state.get("loop", -1)), float(state.get("speed", 1.0)))
		seek(float(state.get("clock", 0.0)))

# ---- 内部：安装 ------------------------------------------------------------
func _setup_legacy(actor: Node3D) -> void:
	_backend = Backend.LEGACY_CODE
	_actor = actor
	_hero = str(actor.get("hero"))
	_index = maxi(HEROES.find(_hero), 0)
	_fruit = _hero == "Yesbi"
	if actor.get_parent() != null:
		actor.get_parent().remove_child(actor)
	actor.name = _hero
	add_child(actor)

func _setup_glb(glb_root: Node3D, skeleton: Skeleton3D, hero_name: String, index: int) -> void:
	_backend = Backend.SKELETON_GLB
	_glb_root = glb_root
	_skeleton = skeleton
	_hero = hero_name
	_index = index
	_fruit = hero_name == "Yesbi"
	for node in glb_root.find_children("*", "AnimationPlayer", true, false):
		_anim = node
		break
	# 实测网格身高，换算像素↔骨骼米；glb_root 变换逆置到骨架同向（契约 §4.2：
	# 导入缩放使身高 211 像素单位，骨架空间 +Y 上、原点为脚底基准）。
	var height_sk := _measure_height(skeleton)
	if height_sk > 0.001:
		var up := _relative_to_root(skeleton, glb_root)
		var chain_scale: float = maxf(up.basis.get_scale().x, 0.000001)
		var fit := DESIGN_HEIGHT / (height_sk * chain_scale)
		var align := Basis(up.basis.get_rotation_quaternion().inverse())
		glb_root.basis = align * fit
		glb_root.position = -(align * (up.origin * fit))
		_px_to_bone = height_sk / DESIGN_HEIGHT
	else:
		_warn_once("measure", "骨架网格测高失败，按 1:1 装载（挂点全局位可能与旧模型不一致）")
		_px_to_bone = HOME_UNIT
	if glb_root.get_parent() != null:
		glb_root.get_parent().remove_child(glb_root)
	add_child(glb_root)
	if _anim != null:
		_anim.animation_finished.connect(_on_anim_finished)
	_build_skeleton_anchors()
	_anchors_ready = true

func _ready() -> void:
	# 子节点（旧模型/.glb）就绪后才能建立挂点；骨架后端已在安装时建立。
	if _backend == Backend.LEGACY_CODE:
		_build_legacy_anchors()
		_anchors_ready = true

func _notification(what: int) -> void:
	# 旧模型若从未入树就销毁，其 _ready() 不会把字段里预建的节点挂到 actor；
	# 这些无父节点不会随子节点树释放，需在适配器真正销毁前回收。
	if what == NOTIFICATION_PREDELETE and _backend == Backend.LEGACY_CODE and is_instance_valid(_actor):
		for prop in ["canvas", "ink", "root_joint", "greens"]:
			var owned: Variant = _actor.get(prop)
			if owned is Node and is_instance_valid(owned):
				var node := owned as Node
				if node.get_parent() == null:
					node.free()

# ---- 内部：挂点 ------------------------------------------------------------
func _ensure_anchors() -> void:
	if _anchors_ready:
		return
	if _backend == Backend.LEGACY_CODE and _actor != null and _actor.is_node_ready():
		_build_legacy_anchors()
		_anchors_ready = true

func _build_legacy_anchors() -> void:
	_anchors.clear()
	var parts: Dictionary = _actor.get("parts") if _actor.get("parts") != null else {}
	var head: Node3D = _actor.get("root_joint") if _fruit else parts.get("head")
	var back: Node3D = _actor.get("root_joint") if _fruit else parts.get("body")
	_anchors[Anchor.HEAD] = head
	_anchors[Anchor.BACK] = back
	_anchors[Anchor.WAIST] = back          # 旧模型无腰关节，映射回 Back（契约 §3.1）
	_anchors[Anchor.PAW_L] = parts.get("left_hand")
	_anchors[Anchor.PAW_R] = parts.get("right_hand")
	_anchors[Anchor.FOOT_L] = parts.get("left_foot")
	_anchors[Anchor.FOOT_R] = parts.get("right_foot")
	_anchors[Anchor.TAIL] = _synth_anchor(back if _fruit else parts.get("tail"), "AnchorTail",
		Vector3(0, 29, -38.5) if _fruit else Vector3.ZERO)
	_anchors[Anchor.MOUTH] = _synth_anchor(head, "AnchorMouth", MOUTH_FRUIT if _fruit else MOUTH_LOCAL)
	_anchors[Anchor.EAR_L] = _synth_anchor(head, "AnchorEarL", Vector3(-EAR_HINGE.x, EAR_HINGE.y, EAR_HINGE.z))
	_anchors[Anchor.EAR_R] = _synth_anchor(head, "AnchorEarR", EAR_HINGE)
	_sync_anchors()

func _synth_anchor(parent: Node3D, anchor_name: String, local: Vector3) -> Node3D:
	if parent == null:
		return null
	var existing := parent.get_node_or_null(NodePath(anchor_name)) as Node3D
	if existing != null:
		return existing
	var node := Node3D.new()
	node.name = anchor_name
	parent.add_child(node)
	node.position = local
	return node

func _build_skeleton_anchors() -> void:
	_anchors.clear()
	_bone_idx.clear()
	_node_rest.clear()
	for which: int in BONE_CANDIDATES:
		var bone := ""
		var named_node: Node3D = null
		for candidate: String in BONE_CANDIDATES[which]:
			if bone == "" and _skeleton.find_bone(candidate) >= 0:
				bone = candidate
			if named_node == null:
				named_node = _skeleton.find_child(candidate, true, false) as Node3D
		if bone != "":
			var idx := _skeleton.find_bone(bone)
			_bone_idx[which] = idx
			var attach := BoneAttachment3D.new()
			attach.name = "Anchor%s_glb" % ANCHOR_NAMES[which]
			_skeleton.add_child(attach)
			attach.bone_name = bone
			attach.bone_idx = idx
			_anchors[which] = attach
			continue
		if named_node is BoneAttachment3D:
			# 导入器已把该节点绑到骨骼上：沿用并记下骨序号，通道按骨写。
			var found := named_node as BoneAttachment3D
			_warn_once("anchor_%d" % which, "挂点 %s 无同名骨，沿用 BoneAttachment %s" % [ANCHOR_NAMES[which], found.name])
			_anchors[which] = found
			_bone_idx[which] = found.bone_idx
			continue
		if named_node != null:
			# glTF 的 Attach_* 挂点是骨骼下的场景节点而非关节；直接沿用，随骨运动。
			_warn_once("anchor_%d" % which, "挂点 %s 无同名骨，沿用场景节点 %s" % [ANCHOR_NAMES[which], named_node.name])
			_anchors[which] = named_node
			_node_rest[which] = named_node.transform
			_bone_idx[which] = -1
			continue
		_warn_once("bone_%d" % which, "骨架缺挂点骨 %s，用骨架原点合成降级" % ANCHOR_NAMES[which])
		_anchors[which] = _synth_anchor(_skeleton, "Anchor%s_glb" % ANCHOR_NAMES[which], Vector3.ZERO)
		_bone_idx[which] = -1

func _sync_anchors() -> void:
	# EarL/EarR 合成节点带 ear_motion 合成偏移（契约 §3.1：铰点 + 旋转合成）。
	for side: Array in [[Anchor.EAR_L, -1.0], [Anchor.EAR_R, 1.0]]:
		var node: Node3D = _anchors.get(side[0])
		if node == null:
			continue
		var hinge := Vector3(side[1] * EAR_HINGE.x, EAR_HINGE.y, EAR_HINGE.z)
		var xf := _weighted_ear() if _ear_motion_set else Transform3D.IDENTITY
		node.transform = Transform3D(xf.basis, xf * hinge)

func _weighted_ear() -> Transform3D:
	var rot := Basis(_ear_motion.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, 1.0 - _ear_weight))
	return Transform3D(rot, _ear_motion.origin * _ear_weight)

# ---- 内部：LegacyDriver ----------------------------------------------------
func _apply_legacy(pose: Dictionary, cel: String, t: float, walking: bool) -> void:
	var old := {}
	for key: StringName in pose:
		if CH_TO_LEGACY.has(key):
			old[CH_TO_LEGACY[key]] = pose[key]
		elif key == CH_WAIST:
			_warn_once("waist_legacy", "旧模型无腰关节，忽略 Waist 通道（契约 §4.2）")
		else:
			_warn_once("channel_%s" % key, "未知 pose 通道 %s，已忽略" % key)
	_actor.animate(old, cel, t, walking)
	if _ear_motion_set and _hero == "Bibi":
		# set_ear_motion 是演出通道，覆盖 animate 自带的待机摆耳（最后写入者生效，同现网）。
		var wxf := _weighted_ear()
		_actor.ear_motion = wxf
		_write_fur_param("ear_motion", wxf)
	if _tail_override and _actor.get("cat_tail") != null:
		_apply_tail_override()
	if not _leaf.is_empty():
		_apply_leaf_bends()
	_sync_anchors()

func _apply_tail_override() -> void:
	var tail: Node3D = _actor.cat_tail
	tail.rotation.y = _tail.x
	tail.rotation.z = _tail.y

func _apply_leaf_bends() -> void:
	var blades: Array = _actor.get("blades") if _actor.get("blades") != null else []
	for index: int in _leaf:
		if index < 0 or index >= blades.size():
			continue
		var blade: Node3D = blades[index]
		blade.transform = Transform3D(Basis(Vector3.BACK, _leaf[index]) * blade.basis, blade.position)

func _write_fur_param(param: String, value: Variant) -> void:
	for mat: Variant in [_actor.get("surface"), _actor.get("outline")]:
		if mat != null:
			mat.set_shader_parameter(param, value)

func _fur_materials() -> Array[Material]:
	if not _fur_mats.is_empty() or _actor == null:
		return _fur_mats
	for node in _actor.find_children("*", "MeshInstance3D", true, false):
		var mat: Material = node.material_override
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
			_fur_mats.append(mat)
	return _fur_mats

func _speak_plain_ink(opening: Vector2, lid: Face, saying: bool) -> void:
	# 旧 Ink 无法分层画嘴/眼，按整体表情降级：张口说话→wow，眼睑→整脸，闭口还原当前表情。
	_warn_once("speak_plain_ink", "旧墨迹后端按整体表情降级说话与眼睑通道")
	if saying and opening.x > 0.0:
		_show_cel("wow")
	elif lid >= 0:
		_show_cel(face_cel(lid))
	else:
		_show_cel(_effective_cel(_face))

func _show_cel(cel: String) -> void:
	if _backend != Backend.LEGACY_CODE or _actor == null:
		return
	var ink: Variant = _actor.get("ink")
	if ink == null or ink.cel == cel:
		return
	ink.set_cel(cel)
	_actor.canvas.render_target_update_mode = SubViewport.UPDATE_ONCE

# ---- 内部：SkeletonDriver --------------------------------------------------
func _play_skeleton(action: StringName, blend: float) -> void:
	var full := _resolve_anim(action)
	if full == &"":
		var mapped: StringName = GLB_FALLBACK.get(action, &"")
		if mapped != &"" and _resolve_anim(mapped) != &"":
			full = _resolve_anim(mapped)
			_warn_once("anim_%s" % action, "骨架库缺动作 %s，按 %s 近似播放" % [action, mapped])
	if full == &"":
		# 程序帧降级：复用旧采样表写骨，保证演出不中断。
		_warn_once("anim_%s" % action, "骨架库与回退表都缺动作 %s，按程序帧降级" % action)
		_apply_action_frame()
		return
	var anim := _anim.get_animation(full)
	if _loop_override == 1:
		anim.loop_mode = Animation.LOOP_LINEAR
	elif _loop_override == 0:
		anim.loop_mode = Animation.LOOP_NONE
	_anim.play(full, blend, _speed)
	_reset_bones()

func _resolve_anim(action: StringName) -> StringName:
	if _anim == null:
		return &""
	for full_v in _anim.get_animation_list():
		var full := String(full_v)
		if full.get_slice("/", full.get_slice_count("/") - 1) == String(action):
			return StringName(full)
	return &""

func _anim_name(action: StringName) -> StringName:
	var full := _resolve_anim(action)
	return full if full != &"" else action

func _apply_skeleton(pose: Dictionary, t: float, walking: bool) -> void:
	if _skeleton == null:
		return
	var applied := {}
	for key: StringName in pose:
		var which: int = _CHANNEL_MAP.get(key, -1)
		if which < 0:
			_warn_once("channel_%s" % key, "未知 pose 通道 %s，已忽略" % key)
			continue
		_write_bone(which, pose[key])
		applied[which] = true
	for which: int in _CHANNEL_MAP.values():
		if not applied.has(which):
			_write_bone(which, null)
	_apply_skeleton_micro(t, walking)

func _write_bone(which: int, xf: Variant) -> void:
	var idx: int = _bone_idx.get(which, -1)
	if idx < 0:
		_write_node_anchor(which, xf)
		return
	var rest := _skeleton.get_bone_rest(idx)
	if xf == null:
		_skeleton.set_bone_pose_position(idx, rest.origin)
		_skeleton.set_bone_pose_rotation(idx, rest.basis.get_rotation_quaternion())
		_skeleton.set_bone_pose_scale(idx, rest.basis.get_scale())
		return
	var delta: Transform3D = xf
	# set_bone_pose_position 是父骨局部空间：把像素位移先从骨架空间换算过去，
	# 用父骨的全局静止基（与播放顺序无关，保证 seek/回放确定性）。
	var offset := delta.origin * _px_to_bone
	var parent := _skeleton.get_bone_parent(idx)
	if parent >= 0:
		offset = _skeleton.get_bone_global_rest(parent).basis.inverse() * offset
	_skeleton.set_bone_pose_position(idx, rest.origin + offset)
	_skeleton.set_bone_pose_rotation(idx, rest.basis.get_rotation_quaternion() * delta.basis.get_rotation_quaternion())
	_skeleton.set_bone_pose_scale(idx, rest.basis.get_scale() * delta.basis.get_scale())

## 场景节点挂点（glTF Attach_* 普通节点）按「相对静止位」写局部变换，语义与骨通道一致。
func _write_node_anchor(which: int, xf: Variant) -> void:
	if not _node_rest.has(which):
		return
	var node: Node3D = _anchors.get(which)
	if node == null:
		return
	var rest: Transform3D = _node_rest[which]
	if xf == null:
		node.transform = rest
		return
	var delta: Transform3D = xf
	var basis := Basis(rest.basis.get_rotation_quaternion() * delta.basis.get_rotation_quaternion())
	basis = basis.scaled(rest.basis.get_scale() * delta.basis.get_scale())
	node.transform = Transform3D(basis, rest.origin + delta.origin * _px_to_bone)

func _apply_skeleton_micro(t: float, walking: bool) -> void:
	# 待机/走路呼吸微动，与 nobi.gd 的 head scale 呼吸同参数（契约 §4.1 注）。
	var idx: int = _bone_idx.get(Anchor.HEAD, -1)
	if idx < 0:
		return
	var beat := TAU * t / (0.4 if walking else 3.2)
	var spring := sin(beat - 0.4) * (0.016 if walking else 0.006)
	var current := _skeleton.get_bone_pose_scale(idx)
	_skeleton.set_bone_pose_scale(idx, current * Vector3(1.0 - spring * 0.5, 1.0 + spring, 1.0 - spring * 0.45))
	# Bibi 耳：把 ear_motion 的旋转分量写到耳根弯骨（骨架版垂耳，幅度近似）。
	if _hero == "Bibi" and _ear_motion_set:
		var q := _weighted_ear().basis.get_rotation_quaternion()
		for which: int in [Anchor.EAR_L, Anchor.EAR_R]:
			var ear_idx: int = _bone_idx.get(which, -1)
			if ear_idx < 0:
				continue
			var rest := _skeleton.get_bone_rest(ear_idx)
			_skeleton.set_bone_pose_rotation(ear_idx, rest.basis.get_rotation_quaternion() * q)

func _reset_bones() -> void:
	if _skeleton == null:
		return
	for which: int in _bone_idx:
		_write_bone(which, null)
	_apply_skeleton_micro(_last_t, _last_walking)

func _on_anim_finished(anim: StringName) -> void:
	var text := String(anim)
	action_finished.emit(StringName(text.get_slice("/", text.get_slice_count("/") - 1)))

## 骨架空间网格高度（米）。用于像素↔骨骼换算与 glb_root 等比缩放。
func _measure_height(skeleton: Skeleton3D) -> float:
	for node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var aabb := mesh.get_aabb()
		if aabb.size.y <= 0.001:
			continue
		# 沿节点链把网格局部 AABB 还原到骨架空间。
		var chain := Transform3D.IDENTITY
		var walker: Node = mesh
		while walker != null and walker != skeleton:
			chain = (walker as Node3D).transform * chain
			walker = walker.get_parent()
		return (chain * aabb).size.y
	return 0.0

func _relative_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var chain := Transform3D.IDENTITY
	var walker: Node = node
	while walker != null and walker != root:
		chain = (walker as Node3D).transform * chain
		walker = walker.get_parent()
	return chain

# ---- 内部：动作帧表（契约 §4.2：§2.2 基础动作复用现网采样） -------------------
## 提交一帧并记录通道，供 reach/_last_pose 使用；不改变动作模式。
func _submit_frame(pose: Dictionary) -> void:
	_last_pose = pose.duplicate()
	_last_t = _clock
	_last_walking = _action == &"walk"
	_submit(pose, _effective_cel(Face.AUTO), _clock, _last_walking)

func _apply_action_frame() -> void:
	var length: float = ACTION_LENGTHS.get(_action, 0.0)
	if length > 0.0 and _clock >= length and not _looping():
		_clock = length
		_submit_frame(_sample_action(_action, _clock))
		_finish_action()
		return
	_submit_frame(_sample_action(_action, _clock))

func _submit(pose: Dictionary, cel: String, t: float, walking: bool) -> void:
	match _backend:
		Backend.LEGACY_CODE:
			_apply_legacy(pose, cel, t, walking)
		Backend.SKELETON_GLB:
			_apply_skeleton(pose, t, walking)

func _looping() -> bool:
	return _loop_override != 0

func _finish_action() -> void:
	_mode = _Mode.PROGRAM
	var done := _action
	_action = &""
	action_finished.emit(done)

func _process(delta: float) -> void:
	# Legacy 后端的动作时钟；骨架动画由 AnimationPlayer 自走，不在程序帧推进。
	if _mode != _Mode.ACTION or _backend != Backend.LEGACY_CODE:
		return
	_clock += delta * _speed
	_apply_action_frame()

## §2.2 基础动作程序帧表：walk/wave 逐行复用 studio.gd，其余复用 gestures.sample。
## 未收录动作按待机降级并警告一次（§2.3–§2.6 待动作烘焙单接入）。
func _sample_action(action: StringName, t: float) -> Dictionary:
	var pose := {}
	match String(action):
		"walk":
			# studio.pose_actor walk 分支：对侧手脚一起向前，半周期换脚。
			var step := TAU * t / 0.8
			for side in [-1.0, 1.0]:
				var foot: StringName = CH_FOOT_L if side < 0.0 else CH_FOOT_R
				var swing: float = side * sin(step)
				var lift: float = maxf(0.0, side * cos(step))
				pose[foot] = Transform3D(Basis(Vector3.RIGHT, -swing * 0.22 * lift), Vector3(0, 7.0 * lift, swing * 15.0))
				var paw: StringName = CH_PAW_L if side < 0.0 else CH_PAW_R
				pose[paw] = Transform3D(Basis.IDENTITY, Vector3(0, absf(swing) * 2.0, -swing * 14.0))
			var bob := Vector3(1.25 * sin(step), 2.8 * pow(cos(step), 2.0), 0)
			for part: StringName in [CH_BACK, CH_TAIL, CH_HEAD]:
				pose[part] = Transform3D(Basis(Vector3.BACK, 0.02 * sin(step)), bob)
		"wave":
			# studio.pose_actor wave 分支：抬手 .18–.57 / 落手 1.72–2.14。
			var lift := smoothstep(0.18, 0.57, fmod(t, 2.4)) * (1.0 - smoothstep(1.72, 2.14, fmod(t, 2.4)))
			pose[CH_PAW_R] = Transform3D(Basis.IDENTITY, Vector3(5.0 * sin(14.0 * t), 32.0 + 3.0 * cos(14.0 * t), 45.0) * lift)
			pose[CH_HEAD] = Transform3D(Basis(Vector3.BACK, 0.058 * lift), Vector3.UP * lift * 2.0)
		"idle", "hop", "bow", "dance", "clap", "doze":
			var sampled: Dictionary = Gestures.sample(String(action), t, _fruit)
			for old_key: String in sampled:
				for ch: StringName in CH_TO_LEGACY:
					if CH_TO_LEGACY[ch] == old_key:
						pose[ch] = sampled[old_key]
		_:
			_warn_once("action_%s" % action, "动作 %s 尚无程序帧表，按待机采样降级" % action)
			return _sample_action(&"idle", t)
	return pose

# ---- 内部：表情/衣装/快照杂项 ------------------------------------------------
func _effective_cel(face: int) -> String:
	if face >= 0:
		return face_cel(face)
	var act := "idle"
	if _mode == _Mode.ACTION and _known_action(_action):
		act = String(_action)
	return Gestures.face(act, _clock, 0)

func _known_action(action: StringName) -> bool:
	return ACTION_LENGTHS.has(action) or String(action).begins_with("pair_")

func _current_cel() -> String:
	if _backend == Backend.LEGACY_CODE and _actor != null and _actor.get("ink") != null:
		return str(_actor.ink.cel)
	return face_cel(_face)

func _paw_node(side: int) -> Node3D:
	return anchor(Anchor.PAW_L if side < 0 else Anchor.PAW_R)

func _wardrobe_of() -> RefCounted:
	if _wardrobe == null:
		_wardrobe = WardrobeScript.new()
	return _wardrobe

## 快照恢复后按状态重放特效通道（材质可能已被衣装重建）。
func _replay_effects() -> void:
	if _ear_motion_set:
		set_ear_motion(_ear_motion, _ear_weight)
	set_ear_touch(_ear_touch)
	set_cheek_plane(_cheek)
	set_tint(_tint)
	if _tail_override:
		set_tail_sway(_tail.x, _tail.y)
	for index: int in _leaf:
		set_leaf_bend(index, _leaf[index])

func _warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning("【RigAdapter】" + message)

func _mode_from_raw(raw: int) -> _Mode:
	return _Mode.ACTION if raw == int(_Mode.ACTION) else _Mode.PROGRAM
