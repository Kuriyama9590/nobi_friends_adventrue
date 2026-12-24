extends RefCounted
## 松绿手工相册的针脚、布包边与折页护角纯视觉小件。
## 由主会话传入 tale_presents 脚本 p 调用：sew 只加中央页留白边，leaf 加在外翻页照片外侧。
## 不 preload 其他脚本；全部构件经 p._box / p._ball / p._star 复用 art.mats 材质缓存。

# 调色与 christmas_gifts.gd 一致，直接命中 art.mats 缓存材质
const C_PINE := "1d6a52"
const C_RED := "cc3040"
const C_GOLD := "f2ba3d"
const C_THREAD := "fff0cf"

# 中央页纸面与相纸外框标高（对齐 christmas_gifts.gd _make_album）
# 打印区为 |x|<.160、|y|<.090，以下新增件全部严格避开
const PAGE_Z := 0.010
const FRAME_Z := 0.014


# 以 base_z 为有符号基准面标高、nz 为朝向（+1 朝 +Z，-1 朝 -Z），lift 保证离开纸面不 z-fighting
static func _box_z(p, art, parent: Node3D, x: float, y: float, base_z: float, nz: float, w: float, h: float, t: float, lift: float, hex: String, rot_z: float = 0.0) -> void:
	var z := base_z + nz * (lift + t * 0.5)
	p._box(art, parent, Vector3(x, y, z), Vector3(w, h, t), hex, Vector3(0.0, 0.0, rot_z))


# 手跑针：逐针给定长短、针距与微小倾角，返回最后一针末端 x 便于打结定位
static func _running(p, art, parent: Node3D, x0: float, y: float, base_z: float, nz: float, lens: Array, gaps: Array, tilts: Array, t: float, lift: float, wobble: float) -> float:
	var x := x0
	var end_x := x0
	for k in lens.size():
		var l: float = lens[k]
		var g: float = gaps[k] if k < gaps.size() else 0.005
		var tilt: float = tilts[k % tilts.size()]
		var yy := y + wobble * sin(float(k) * 1.7)
		_box_z(p, art, parent, x + l * 0.5, yy, base_z, nz, l, 0.0016, t, lift, C_THREAD, tilt)
		end_x = x + l
		x = end_x + g
	return end_x


# 白卡外角的红布 L 形护角：两臂在 y = cy ± 臂内缘处相接，互不叠面，且不伸入打印区
static func _page_corner(p, art, parent: Node3D, sx: float, sy: float) -> void:
	_box_z(p, art, parent, sx * 0.158, sy * 0.0952, FRAME_Z, 1.0, 0.020, 0.0056, 0.0018, 0.0005, C_RED)
	_box_z(p, art, parent, sx * 0.165, sy * 0.0872, FRAME_Z, 1.0, 0.006, 0.0104, 0.0018, 0.0005, C_RED)


static func sew(p, art, book: Node3D) -> void:
	if p == null or art == null or not is_instance_valid(book):
		return
	if book.get_node_or_null("AlbumSewFinish") != null:
		return
	var root := Node3D.new()
	root.name = "AlbumSewFinish"
	book.add_child(root)

	# 1. 松绿布包边：上下织带让开左侧红棉线装（x≈-.1735）与左下结球，右条夹在上下条之间不叠面
	# 条中心 z = .010 + .0004 + .0012 = .0116，顶面 .0128
	_box_z(p, art, root, 0.006, 0.1135, PAGE_Z, 1.0, 0.332, 0.019, 0.0024, 0.0004, C_PINE)
	_box_z(p, art, root, 0.006, -0.1135, PAGE_Z, 1.0, 0.332, 0.019, 0.0024, 0.0004, C_PINE)
	_box_z(p, art, root, 0.1741, 0.0, PAGE_Z, 1.0, 0.0078, 0.208, 0.0024, 0.0004, C_PINE)
	var strip_z := PAGE_Z + 0.0004 + 0.0024

	# 2. 上缘细跑针：针脚略有不齐但整体匀称，衬托下缘那段明显手工感的不齐线脚
	var top_lens := []
	var top_gaps := []
	for k in 12:
		top_lens.append(0.0070 + 0.0014 * sin(float(k) * 2.3))
		top_gaps.append(0.0128 + 0.0018 * sin(float(k) * 1.9))
	_running(p, art, root, -0.146, 0.1135, strip_z, 1.0, top_lens, top_gaps, [0.03, -0.025, 0.04, -0.02], 0.0011, 0.00025, 0.0004)

	# 3. 下缘主打手缝段：13 针长短悬殊、针距忽紧忽松、角度微歪，两端留小线结，绕过贴布星星继续缝
	var low_lens := [0.0086, 0.0050, 0.0114, 0.0062, 0.0044, 0.0098, 0.0073, 0.0126, 0.0055, 0.0096, 0.0048, 0.0079, 0.0104]
	var low_gaps := [0.0046, 0.0074, 0.0038, 0.0086, 0.0052, 0.0044, 0.0078, 0.0035, 0.0069, 0.0042, 0.0081, 0.0055]
	var low_tilts := [-0.06, 0.09, -0.11, 0.05, -0.13, 0.07, -0.04, 0.12, -0.07, 0.04, -0.10, 0.06, -0.05]
	var low_end := _running(p, art, root, -0.146, -0.1135, strip_z, 1.0, low_lens, low_gaps, low_tilts, 0.0012, 0.0003, 0.0009)
	p._ball(art, root, Vector3(-0.1485, -0.1132, strip_z + 0.0010), Vector3(0.0042, 0.0036, 0.0028), C_THREAD)
	p._ball(art, root, Vector3(low_end + 0.0025, -0.1136, strip_z + 0.0010), Vector3(0.0038, 0.0034, 0.0026), C_THREAD)

	# 线脚中途的小毛毡贴花：一颗微歪金星与两颗小红果，再补三针收尾
	p._star(art, root, Vector3(0.056, -0.1135, strip_z + 0.0014), 0.015, 0.002, C_GOLD, 0.16)
	p._ball(art, root, Vector3(0.0665, -0.1102, strip_z + 0.0015), Vector3(0.0044, 0.0044, 0.0030), C_RED)
	p._ball(art, root, Vector3(0.0682, -0.1158, strip_z + 0.0014), Vector3(0.0038, 0.0038, 0.0028), C_RED)
	_running(p, art, root, 0.078, -0.1135, strip_z, 1.0, [0.0074, 0.0098, 0.0056], [0.0048, 0.0064], [0.05, -0.06, 0.03], 0.0011, 0.00025, 0.0006)

	# 4. 相纸白卡四角红布折页护角（覆盖原四角小色签上方，离 .32×.18 打印区至少 2mm）
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			_page_corner(p, art, root, sx, sy)


static func leaf(p, art, page: Node3D, left: bool) -> void:
	if p == null or art == null or not is_instance_valid(page):
		return
	if page.get_node_or_null("AlbumLeafFinish") != null:
		return
	var root := Node3D.new()
	root.name = "AlbumLeafFinish"
	page.add_child(root)

	# _wing_panel 页片厚 .004（z∈[-.002,.002]），中心 x=.08；左页看图面为 -Z，右页为 +Z
	var nz := -1.0 if left else 1.0
	var page_z := nz * 0.002

	# 上下两条松绿布包边：x 收在 [.010,.142] / [.010,.134]，避开外缘书签带与红标签
	# 条顶面（朝向 nz）在 page_z + nz*(.0004+.0022) = nz*.0046
	_box_z(p, art, root, 0.076, 0.108, page_z, nz, 0.132, 0.016, 0.0022, 0.0004, C_PINE)
	_box_z(p, art, root, 0.072, -0.108, page_z, nz, 0.124, 0.016, 0.0022, 0.0004, C_PINE)
	var strip_z := page_z + nz * 0.0026

	# 照片区居中 .126×.075：x∈[.017,.143]，y∈[-.0375,.0375]。上下包边距其边缘均 >60mm，绝不遮挡
	# 上包边小跑针
	_running(p, art, root, 0.026, 0.108, strip_z, nz, [0.0068, 0.0074, 0.0062, 0.0078, 0.0065, 0.0071, 0.0059, 0.0076], [0.0072, 0.0064, 0.0081, 0.0069, 0.0076, 0.0062, 0.0084], [0.03, -0.04, 0.02, -0.03], 0.0010, 0.00025, 0.0003)
	# 下包边一小段手缝不齐针脚 + 两端小线结，末端接一颗小星
	var leaf_end := _running(p, art, root, 0.024, -0.108, strip_z, nz, [0.0078, 0.0049, 0.0096, 0.0057, 0.0038, 0.0088, 0.0064], [0.0052, 0.0074, 0.0041, 0.0063, 0.0039, 0.0058], [-0.08, 0.11, -0.05, 0.13, -0.09, 0.07, -0.04], 0.0010, 0.00025, 0.0007)
	p._ball(art, root, Vector3(0.0218, -0.1078, strip_z + nz * 0.0010), Vector3(0.0036, 0.0032, 0.0026), C_THREAD)
	p._ball(art, root, Vector3(leaf_end + 0.0022, -0.1082, strip_z + nz * 0.0010), Vector3(0.0034, 0.0030, 0.0024), C_THREAD)
	p._star(art, root, Vector3(0.118, -0.108, strip_z + nz * 0.0014), 0.014, 0.002, C_GOLD, -0.18 if left else 0.18)
	p._ball(art, root, Vector3(0.1285, -0.1062, strip_z + nz * 0.0014), Vector3(0.0040, 0.0040, 0.0028), C_RED)

	# 照片对角两处折叠护角：全部落在照片矩形外 1.5mm，两臂仅在接缝线相接
	# 左上（照片角 .017, +.0375）
	_box_z(p, art, root, 0.0175, 0.0411, page_z, nz, 0.015, 0.0042, 0.0016, 0.0004, C_RED)
	_box_z(p, art, root, 0.0134, 0.0477, page_z, nz, 0.0042, 0.009, 0.0016, 0.0004, C_RED)
	# 右下（照片角 .143, -.0375），外伸至 x≤.1487，避开 x≥.157 的红标签
	_box_z(p, art, root, 0.1425, -0.0411, page_z, nz, 0.015, 0.0042, 0.0016, 0.0004, C_RED)
	_box_z(p, art, root, 0.1466, -0.0477, page_z, nz, 0.0042, 0.009, 0.0016, 0.0004, C_RED)
