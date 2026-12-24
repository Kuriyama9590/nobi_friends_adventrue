extends RefCounted
## 圣诞主宅室内深化（纯模型，只往已有节点上合批）。
## 坐标：Lounge / Upper / Wall* 节点在 rooms 下均为零位姿，传入本地米制坐标即房间坐标。
## 配色沿用暖木（雪松/橡木/深胡桃）与冬青绿，点缀奶油、莓红和黄铜；五小只各有专属记号与小物。


static func build(b) -> void:
	var I: Basis = Basis.IDENTITY
	# 暖木、深胡桃与冬青绿、奶油、织物与金属色票（六位 RRGGBB，不带 #）。
	var wood_dark: String = "w593137"
	var wood_cedar: String = "wa35c39"
	var wood_oak: String = "wb87346"
	var wood_honey: String = "wd49a68"
	var pine_paint: String = "p245f54"
	var pine_deep: String = "p1c5c50"
	var teal_paint: String = "p2e6f68"
	var cream_paint: String = "pf0e2c4"
	var cream_fabric: String = "ff4e8ca"
	var milk_glaze: String = "gf8ecd4"
	var brass: String = "md9a24c"
	var copper: String = "mc77646"
	var iron: String = "m52444c"
	var holly: String = "f237a56"
	var berry: String = "fc33b44"
	var glow_warm: String = "+ffd477"
	# 五小只个人记号色：Nobi 莓粉、Bobo 天青、Bibi 雾紫、Banban 蜜金、Yesbi 叶绿。
	var five_col: Array = ["fe58b9c", "f6ea8c8", "fa98fd0", "fe0b248", "f72a474"]
	var five_deep: Array = ["c94b68", "3d78a8", "7553a8", "b67d27", "3b7d54"]

	# 局部坐标映射：给定墙面外法线，在墙面上建立右手系（局部 +Z 朝室内，+Y 向上）。
	# 之后的细木工与挂画都先在局部平面内设计，再统一映射到节点本地坐标，四个朝向共用同一套几何。
	var wall_basis := func(nx: float, nz: float) -> Basis:
		return Basis(Vector3.UP, atan2(nx, nz))

	# 带厚度与嵌线的挂框：背板、卡纸、四条独立框梃、挂绳与铜钉，画芯在框内微微退进。
	# kind：0 爱心(Nobi)、1 锚绳(Bobo)、2 书与书签(Bibi)、3 相机(Banban)、4 胡萝卜(Yesbi)、5 雪花、6 冬青。
	var art_frame := func(origin: Vector3, wb: Basis, w: float, h: float, frame_col: String, paper_col: String, kind: int, accent: String) -> void:
		var place := func(lx: float, ly: float, lz: float, sx: float, sy: float, sz: float, col: String, lrot: Basis = I) -> void:
			b.box(origin + wb * Vector3(lx, ly, lz), Vector3(sx, sy, sz), col, wb * lrot)
		var lrod := func(ax: float, ay: float, az: float, bx: float, by: float, bz: float, r: float, col: String) -> void:
			b.rod(origin + wb * Vector3(ax, ay, az), origin + wb * Vector3(bx, by, bz), r, col)
		# 背板与卡纸（外表面层层错开，避免共面闪烁）。
		place.call(0., 0., .006, w - .02, h - .02, .012, wood_dark)
		place.call(0., 0., .014, w - .11, h - .11, .008, paper_col)
		# 四条框梃：上下通长、左右嵌在上下之间，正面比卡纸凸出 1.4cm。
		var fw: float = .046
		place.call(0., h * .5 - fw * .5, .021, w, fw, .024, frame_col)
		place.call(0., -h * .5 + fw * .5, .021, w, fw, .024, frame_col)
		place.call(-w * .5 + fw * .5, 0., .021, fw, h - fw * 2., .024, frame_col)
		place.call(w * .5 - fw * .5, 0., .021, fw, h - fw * 2., .024, frame_col)
		# 框内侧一圈细铜色/浅色压线，强化框口厚度。
		place.call(0., h * .5 - fw - .007, .025, w - fw * 2., .012, .006, "wd9ab58")
		place.call(0., -h * .5 + fw + .007, .025, w - fw * 2., .012, .006, "wd9ab58")
		# 画芯小图案（克制的大色块和线条，不堆碎点）。
		var mz: float = .021
		match kind:
			0:
				place.call(0., -.022, mz, .122, .122, .007, accent, Basis(Vector3.BACK, PI * .25))
				place.call(-.042, .032, mz + .006, .088, .088, .007, accent, Basis(Vector3.BACK, PI * .25))
				place.call(.042, .032, mz + .006, .088, .088, .007, accent, Basis(Vector3.BACK, PI * .25))
			1:
				lrod.call(0., -.1, mz, 0., .11, mz, .009, accent)
				lrod.call(-.065, .065, mz, .065, .065, mz, .009, accent)
				lrod.call(-.095, -.04, mz, 0., -.105, mz, .009, accent)
				lrod.call(0., -.105, mz, .095, -.04, mz, .009, accent)
				lrod.call(-.095, -.04, mz, -.088, -.005, mz, .008, accent)
				lrod.call(.095, -.04, mz, .088, -.005, mz, .008, accent)
			2:
				place.call(-.01, 0., mz, .17, .22, .01, accent, Basis(Vector3.BACK, -.06))
				place.call(-.01, 0., mz + .007, .15, .2, .006, "fff4dc", Basis(Vector3.BACK, -.06))
				place.call(-.088, 0., mz + .01, .018, .222, .012, accent, Basis(Vector3.BACK, -.06))
				place.call(.045, -.055, mz + .012, .016, .13, .006, "d9535f", Basis(Vector3.BACK, -.06))
			3:
				place.call(0., -.01, mz, .22, .13, .014, accent)
				place.call(-.04, .068, mz, .09, .035, .012, "8c929c")
				place.call(0., -.01, mz + .012, .085, .085, .02, "3a3b4c", Basis(Vector3.RIGHT, PI * .5))
				b.cyl(origin + wb * Vector3(0., -.01, mz + .022), Vector3(.052, .012, .052), "b8d4de", wb * Basis(Vector3.RIGHT, PI * .5))
				lrod.call(-.105, .045, mz, -.06, .13, mz, .007, "8b5b39")
				lrod.call(-.06, .13, mz, .06, .13, mz, .007, "8b5b39")
				lrod.call(.06, .13, mz, .105, .045, mz, .007, "8b5b39")
			4:
				place.call(.012, -.025, mz, .056, .16, .008, "e88935", Basis(Vector3.BACK, -.28))
				place.call(.028, .06, mz, .07, .055, .008, "d9772b", Basis(Vector3.BACK, -.28))
				for la in [-.45, 0., .45]:
					place.call(.052 + sin(la) * .03, .118, mz, .022, .07, .007, holly, Basis(Vector3.BACK, la))
			5:
				for a in [0., PI / 3., PI * 2. / 3.]:
					var dx: float = cos(a) * .105
					var dy: float = sin(a) * .105
					lrod.call(-dx, -dy, mz, dx, dy, mz, .0065, accent)
				for k in 6:
					var a2: float = k * TAU / 6.
					lrod.call(cos(a2) * .065, sin(a2) * .065, mz, cos(a2 + .45) * .098, sin(a2 + .45) * .098, mz, .005, accent)
			6:
				lrod.call(-.04, -.11, mz, .04, .09, mz, .006, wood_dark)
				place.call(-.05, -.03, mz, .11, .048, .007, holly, Basis(Vector3.BACK, .45))
				place.call(.055, .015, mz, .11, .048, .007, holly, Basis(Vector3.BACK, .45))
				place.call(-.03, .05, mz, .095, .044, .007, pine_deep, Basis(Vector3.BACK, .85))
				b.cyl(origin + wb * Vector3(.02, -.005, mz + .012), Vector3(.032, .02, .032), berry, wb * Basis(Vector3.RIGHT, PI * .5))
				b.cyl(origin + wb * Vector3(.052, -.028, mz + .012), Vector3(.03, .02, .03), berry, wb * Basis(Vector3.RIGHT, PI * .5))
		# 画框挂绳（两根斜拉铜线到墙钉）与带帽铜钉。
		var wy: float = h * .5 + .11
		lrod.call(-w * .32, h * .5 - .01, .016, 0., wy, .012, .0035, "b48b46")
		lrod.call(w * .32, h * .5 - .01, .016, 0., wy, .012, .0035, "b48b46")
		b.cyl(origin + wb * Vector3(0., wy, .01), Vector3(.026, .02, .026), brass, wb * Basis(Vector3.RIGHT, PI * .5))

	# 平行于 Z 轴墙面的护墙板裙：色板底衬 + 踢脚线 + 腰线圆唇 + 分格立梃 + 内框上下细压条。
	# 分格按约 0.65m 一格取整，凸出墙面 1.6~3.3cm，干净不臃肿。
	var wainscot_z := func(x_face: float, dir_x: float, u0: float, u1: float, floor_y: float, rail_y: float, back_col: String, trim_col: String) -> void:
		var l: float = u1 - u0
		var uc: float = (u0 + u1) * .5
		var pb0: float = floor_y + .15
		var pt1: float = rail_y - .036
		b.box(Vector3(x_face + dir_x * .007, (pb0 + pt1) * .5, uc), Vector3(.018, pt1 - pb0, l), back_col)
		b.box(Vector3(x_face + dir_x * .014, floor_y + .075, uc), Vector3(.032, .15, l + .02), trim_col)
		b.rod(Vector3(x_face + dir_x * .028, floor_y + .153, u0), Vector3(x_face + dir_x * .028, floor_y + .153, u1), .01, wood_honey)
		b.box(Vector3(x_face + dir_x * .016, rail_y, uc), Vector3(.036, .072, l + .02), trim_col)
		b.rod(Vector3(x_face + dir_x * .03, rail_y + .042, u0), Vector3(x_face + dir_x * .03, rail_y + .042, u1), .012, wood_honey)
		var bays: int = clampi(roundi(l / .65), 1, 9)
		for i in range(bays + 1):
			var u: float = u0 + l * i / bays
			b.box(Vector3(x_face + dir_x * .015, (pb0 + pt1) * .5, u), Vector3(.032, pt1 - pb0, .056), trim_col)
		for i in bays:
			var bu: float = u0 + l * (i + .5) / bays
			var bw: float = l / bays - .11
			if bw > .12:
				b.box(Vector3(x_face + dir_x * .012, pb0 + .055, bu), Vector3(.012, .016, bw), trim_col)
				b.box(Vector3(x_face + dir_x * .012, pt1 - .055, bu), Vector3(.012, .016, bw), trim_col)

	# 5~8 段杆件圆环：用于挂环、铜锅边圈、表圈、挂钩弧线。
	var rod_ring := func(center: Vector3, u_ax: Vector3, v_ax: Vector3, r: float, radius: float, col: String, segs: int = 8) -> void:
		for i in segs:
			var a: float = TAU * i / segs
			var c: float = TAU * (i + 1) / segs
			b.rod(center + (u_ax * cos(a) + v_ax * sin(a)) * r, center + (u_ax * cos(c) + v_ax * sin(c)) * r, radius, col)

	# ---------------------------------------------------------------------------
	# 一、一楼室内隔墙 x=12 的细木工（Lounge 层，素灰墙补上护墙板、门框线与转角立柱）。
	# 门洞 z 1.92~5.04 与 z 8.24~11.4 完全留空，只做包边门套；壁炉凸出体 x≤11.82 也不碰。
	# ---------------------------------------------------------------------------
	b.use("Lounge")
	# 各段端点与门套贴脸板外缘（z 1.79/5.17、8.11/11.53）和南角护角留出 1cm 以上净缝。
	wainscot_z.call(11.925, -1., .26, 1.75, .452, 1.391, pine_paint, wood_cedar)
	wainscot_z.call(11.925, -1., 11.57, 13.71, .452, 1.391, pine_paint, wood_cedar)
	wainscot_z.call(11.925, -1., 5.21, 5.69, .452, 1.391, pine_paint, wood_cedar)
	wainscot_z.call(12.075, 1., 5.21, 8.06, .452, 1.391, teal_paint, wood_cedar)

	# 隔墙与南外墙交接处的上部转角护角（腰线以上 y=1.455~3.745，避开墙裙、腰线与北端花环/圣诞树）。
	for xf in [11.925, 12.075]:
		var sx: float = -1. if xf < 12. else 1.
		b.box(Vector3(xf + sx * .014, 2.6, 13.832), Vector3(.032, 2.29, .184), wood_cedar)
		b.box(Vector3(xf + sx * .036, 2.6, 13.805), Vector3(.02, 2.29, .05), wood_honey)
		b.box(Vector3(xf + sx * .018, 3.745, 13.83), Vector3(.046, .06, .2), wood_dark)

	# 两个宽门洞的木包边门套：门扇线、贴脸板、门脚墩、楣下花块与木销钉。
	for opening in [[1.92, 5.04], [8.24, 11.4]]:
		var z0: float = opening[0]
		var z1: float = opening[1]
		for edge in [[z0, -1.], [z1, 1.]]:
			var ze: float = edge[0]
			var sw: float = edge[1]
			# 门洞侧衬板贯通墙厚，贴住原墙洞边缘，门洞净宽仍有三米。
			b.box(Vector3(12., 1.85, ze - sw * .035), Vector3(.176, 2.8, .07), wood_oak)
			for face in [[11.925, -1.], [12.075, 1.]]:
				var fx: float = face[0]
				var fn: float = face[1]
				var cz: float = ze + sw * .065
				b.box(Vector3(fx + fn * .015, 1.8775, cz), Vector3(.032, 2.535, .13), wood_cedar)
				b.box(Vector3(fx + fn * .033, 1.88, cz + sw * .025), Vector3(.014, 2.4, .022), wood_honey)
				b.box(Vector3(fx + fn * .021, .53, cz), Vector3(.046, .16, .155), wood_dark)
				b.box(Vector3(fx + fn * .022, 3.2, cz), Vector3(.048, .11, .165), wood_dark)
				b.cyl(Vector3(fx + fn * .048, 3.2, cz), Vector3(.036, .016, .036), brass, Basis(Vector3.FORWARD, -PI * .5))
		# 门楣下沿一条细压线与两端托木。
		for fn in [-1., 1.]:
			b.box(Vector3(12. + fn * .091, 3.27, (z0 + z1) * .5), Vector3(.022, .035, z1 - z0 + .24), wood_honey)

	# ---------------------------------------------------------------------------
	# 二、厨房墙面生活器具与橱柜细木工（Lounge 层）。
	#  backsplash 砖面 z=0.208，吊柜底 y=2.44，台面 y=1.577；果酱罐顶 y=1.912。
	# ---------------------------------------------------------------------------
	b.use("Lounge")
	# 东侧果酱罐上方加一根橡木挂杆与黄铜挂管， bracket 用墙座+斜撑。
	var rail_y_k: float = 2.315
	b.box(Vector3(18.22, rail_y_k, .232), Vector3(1.46, .048, .036), wood_oak)
	b.rod(Vector3(17.47, rail_y_k - .018, .285), Vector3(18.97, rail_y_k - .018, .285), .011, brass)
	for bx in [17.52, 18.92]:
		b.box(Vector3(bx, rail_y_k - .01, .22), Vector3(.05, .13, .026), wood_dark)
		b.rod(Vector3(bx, rail_y_k - .055, .228), Vector3(bx, rail_y_k - .018, .285), .01, brass)
		b.box(Vector3(bx, rail_y_k + .052, .222), Vector3(.032, .018, .03), brass)

	# 1) 挂环长柄汤勺（钩在 x=17.62，杯口朝前 +Z，底缘高于果酱罐顶 1.912）。
	var ladle_x: float = 17.62
	rod_ring.call(Vector3(ladle_x, 2.285, .285), Vector3.RIGHT, Vector3.UP, .022, .0045, brass, 6)
	b.rod(Vector3(ladle_x, 2.268, .285), Vector3(ladle_x, 2.11, .3), .0075, wood_dark)
	b.cyl(Vector3(ladle_x, 2.045, .312), Vector3(.112, .042, .112), "mccb0c8", Basis(Vector3.RIGHT, PI * .5))
	b.cyl(Vector3(ladle_x, 2.045, .335), Vector3(.088, .008, .088), "8e5a44", Basis(Vector3.RIGHT, PI * .5))

	# 2) 木柄锅铲（x=17.84，铲面带三道压槽，不堆碎点）。
	var turn_x: float = 17.84
	b.rod(Vector3(turn_x, 2.31, .285), Vector3(turn_x, 2.21, .295), .007, brass)
	b.rod(Vector3(turn_x, 2.22, .298), Vector3(turn_x, 2.1, .3), .013, wood_dark)
	b.box(Vector3(turn_x, 2.02, .302), Vector3(.092, .13, .012), "mccb8c8")
	for sx in [-.024, 0., .024]:
		b.box(Vector3(turn_x + sx, 2.02, .31), Vector3(.009, .09, .006), iron)

	# 3) 小号铜煎锅（x=18.08，锅身圆筒朝前，八段杆件做卷边锅沿）。
	var pan_x: float = 18.08
	b.rod(Vector3(pan_x, 2.31, .285), Vector3(pan_x, 2.22, .295), .008, iron)
	b.rod(Vector3(pan_x, 2.225, .298), Vector3(pan_x, 2.14, .31), .014, iron)
	b.cyl(Vector3(pan_x, 2.035, .33), Vector3(.225, .042, .225), copper, Basis(Vector3.RIGHT, PI * .5))
	b.cyl(Vector3(pan_x, 2.035, .353), Vector3(.188, .008, .188), "9b563b", Basis(Vector3.RIGHT, PI * .5))
	rod_ring.call(Vector3(pan_x, 2.035, .356), Vector3.RIGHT, Vector3.UP, .11, .007, "e2a26b", 9)

	# 4) 打蛋器（x=18.31）：木柄 + 两组交错五段弧杆做蛋笼。
	var whisk_x: float = 18.31
	b.rod(Vector3(whisk_x, 2.31, .285), Vector3(whisk_x, 2.24, .295), .0065, brass)
	b.cyl(Vector3(whisk_x, 2.195, .298), Vector3(.03, .11, .03), wood_oak)
	for turn in [0., PI * .5]:
		var ux: Vector3 = Vector3(cos(turn), 0., sin(turn))
		for side in [-1., 1.]:
			var prev: Vector3 = Vector3(whisk_x, 2.14, .3)
			for j in range(1, 6):
				var t: float = float(j) / 5. * PI
				var p: Vector3 = Vector3(whisk_x, 2.14 - (1. - cos(t)) * .065, .3) + ux * (sin(t) * .042 * side)
				b.rod(prev, p, .0035, "md0b0c4")
				prev = p

	# 5) 右侧挂一组木质砧板（带手孔与黄铜挂环，x=18.55，板面贴墙薄厚、底部高于果酱罐）。
	var cb_x: float = 18.56
	b.cyl(Vector3(cb_x, 2.27, .245), Vector3(.026, .07, .026), brass, Basis(Vector3.RIGHT, PI * .5))
	b.box(Vector3(cb_x, 2.115, .246), Vector3(.19, .26, .024), wood_oak)
	b.box(Vector3(cb_x, 2.28, .246), Vector3(.075, .08, .024), wood_oak)
	rod_ring.call(Vector3(cb_x, 2.278, .262), Vector3.RIGHT, Vector3.UP, .022, .004, brass, 6)
	b.box(Vector3(cb_x, 2.0, .246), Vector3(.194, .018, .026), wood_dark)
	# 砧板斜靠着一条小香草束（冬青绿麻绳捆干香草梗与叶，挂在 x=18.86 的圆木钩上）。
	var herb_x: float = 18.85
	b.cyl(Vector3(herb_x, 2.28, .255), Vector3(.022, .09, .022), wood_cedar, Basis(Vector3.RIGHT, PI * .5))
	b.rod(Vector3(herb_x, 2.275, .28), Vector3(herb_x, 2.2, .295), .005, "ec8b64")
	for k in 5:
		var off: float = (k - 2) * .018
		b.rod(Vector3(herb_x + off * .3, 2.2, .295), Vector3(herb_x + off, 2.03 - absf(off) * .4, .30 + (k % 2) * .012), .004, "5d7c43")
		b.box(Vector3(herb_x + off, 2.09 - (k % 2) * .025, .302), Vector3(.026, .065, .012), "4f7b4e", Basis(Vector3.BACK, off * 6.))
	b.box(Vector3(herb_x, 2.195, .296), Vector3(.05, .022, .03), "d6b57c")

	# 水槽与旧挂杆之间的墙面（x 14.86~15.50）：磁吸木刀条与三把厨刀。
	b.box(Vector3(15.18, 2.245, .228), Vector3(.64, .046, .028), wood_cedar)
	b.rod(Vector3(14.88, 2.268, .232), Vector3(15.48, 2.268, .232), .004, brass)
	for k in 3:
		var kx: float = 14.99 + k * .19
		b.box(Vector3(kx, 2.275, .252), Vector3(.03, .075, .026), wood_dark)
		b.box(Vector3(kx, 2.235, .252), Vector3(.034, .012, .028), brass)
		b.box(Vector3(kx - .008, 2.14, .25), Vector3(.052, .17 - k * .015, .008), "mbcc2c8")
		b.box(Vector3(kx + .019, 2.14, .25), Vector3(.007, .17 - k * .015, .009), "e4eaee")

	# 吊柜顶连续皇冠线脚（柜体顶 3.39，门板顶约 3.18，线脚落在 3.38~3.43 不压门缝）。
	b.box(Vector3(15.65, 3.405, .77), Vector3(6.86, .042, .082), wood_cedar)
	b.rod(Vector3(12.23, 3.38, .812), Vector3(19.07, 3.38, .812), .011, wood_honey)
	b.box(Vector3(15.65, 3.428, .766), Vector3(6.88, .012, .09), wood_dark)
	# 地柜踢脚与台面圆唇、左右山板框线。
	b.box(Vector3(15.66, .505, 1.178), Vector3(6.8, .092, .03), wood_dark)
	b.rod(Vector3(12.26, 1.553, 1.3), Vector3(19.05, 1.553, 1.3), .019, wood_honey)
	for end_x in [12.186, 19.134]:
		var outward: float = -1. if end_x < 15. else 1.
		# 山板外侧凹框线脚采用对接榫：上下横梃通长，左右竖梃嵌在横梃之间，无交叠共面。
		var px: float = end_x + outward * .008
		b.box(Vector3(px, 1.32, .72), Vector3(.022, .024, .76), wood_honey)
		b.box(Vector3(px, .64, .72), Vector3(.022, .024, .76), wood_honey)
		b.box(Vector3(px, .98, .35), Vector3(.022, .656, .024), wood_honey)
		b.box(Vector3(px, .98, 1.09), Vector3(.022, .656, .024), wood_honey)

	# 厨房岛台西侧山板拼框（岛身西面 x=13.23，线脚凸出至 x=13.206，避开台面挑檐 y=1.438 与南侧抽屉 z≥5.726）。
	for yy in [1.32, .6]:
		b.box(Vector3(13.218, yy, 5.16), Vector3(.024, .024, 1.06), wood_honey)
	for zz in [4.64, 5.16, 5.68]:
		b.box(Vector3(13.218, .96, zz), Vector3(.024, .696, .024), wood_honey)

	# 冰箱正面（朝 -X，实测圆角体前面 x=18.592，z 2.124~3.516，y 0.45~2.91）细节补充。
	# 只补浅表面接缝、低踢脚百叶、把手底座与便签磁贴下方的小涂鸦；不另做柜体，凸出均小于原把手/磁贴。
	b.use("Lounge")
	var fridge_seam: String = "3b526b"
	# 1) 双门横向门缝：放在两柄净距内（上柄底 1.699 / 下柄顶 1.301）并低于最下便签底 1.492，两端阶梯收口让开圆角侧边。
	b.box(Vector3(18.591, 1.452, 2.82), Vector3(.012, .018, 1.26), fridge_seam)
	b.box(Vector3(18.592, 1.452, 2.172), Vector3(.01, .01, .036), fridge_seam)
	b.box(Vector3(18.592, 1.452, 3.468), Vector3(.01, .01, .036), fridge_seam)

	# 2) 低处踢脚板与一排七道稀疏百叶：离底边 y=0.45 留 2cm，四边均避开圆角包边。
	b.box(Vector3(18.592, 0.555, 2.82), Vector3(.012, .15, 1.22), "p5b8a99")
	b.box(Vector3(18.59, 0.632, 2.82), Vector3(.012, .014, 1.24), "p9ad9e4")
	b.box(Vector3(18.59, 0.478, 2.82), Vector3(.012, .014, 1.24), "p9ad9e4")
	for i in 7:
		var vz: float = 2.27 + i * (1.1 / 6.0)
		b.box(Vector3(18.588, 0.555, vz), Vector3(.012, .02, .11), fridge_seam)

	# 3) 把手底座：上下柄各两枚钢色安装底垫（z 中心 3.2，底垫宽于柄身露肩，正面退在把手后方不共面）。
	for by in [0.72, 1.32, 1.68, 2.28]:
		b.box(Vector3(18.59, by, 3.2), Vector3(.016, .046, .132), "m9eb0c0")

	# 4) 三张便签的小速写（纸面 x=18.526，笔道凸出约 4mm，全部落在上方圆磁贴底边以下的纸面空白处）。
	var note_stroke := func(y0: float, z0: float, y1: float, z1: float, width: float, col: String) -> void:
		var dy: float = y1 - y0
		var dz: float = z1 - z0
		var slen: float = sqrt(dy * dy + dz * dz)
		b.box(Vector3(18.5242, (y0 + y1) * .5, (z0 + z1) * .5), Vector3(.005, slen, width), col, Basis(Vector3.RIGHT, atan2(dz, dy)))
	# 金便签（磁贴底 y=2.2325）：小胡萝卜两笔。
	note_stroke.call(2.085, 2.505, 2.158, 2.548, .02, "e0802e")
	note_stroke.call(2.168, 2.556, 2.198, 2.585, .011, "2f6e50")
	# 米白便签（磁贴底 y=1.9515）：两行手写横道两笔。
	note_stroke.call(1.915, 2.455, 1.915, 2.605, .012, "5d4a40")
	note_stroke.call(1.855, 2.455, 1.855, 2.575, .012, "5d4a40")
	# 杏色便签（磁贴底 y=1.6705）：小心形折线两笔。
	note_stroke.call(1.648, 2.495, 1.59, 2.523, .011, "b84756")
	note_stroke.call(1.648, 2.565, 1.59, 2.537, .011, "b84756")

	# ---------------------------------------------------------------------------
	# 三、南墙 Wall1S：通透窗台线脚、窗边画廊层板、门旁信件袋与帆布购物袋。
	# 挂在 Wall1S 节点上，镜头越过南墙剖面时随墙一起隐去。
	# ---------------------------------------------------------------------------
	b.use("Wall1S")
	# 两扇南窗的内窗台板：顶面 1.502 低于框梃底 1.508，背面嵌到墙皮 13.923，不碰玻璃也不挡视线。
	for win in [[3.11, 4.24], [9.04, 4.24]]:
		var wx: float = win[0]
		var ww: float = win[1]
		b.box(Vector3(wx, 1.477, 13.845), Vector3(ww, .05, .16), wood_cedar)
		b.rod(Vector3(wx - ww * .5, 1.456, 13.766), Vector3(wx + ww * .5, 1.456, 13.766), .011, wood_honey)
		# 窗台两端与窗侧框相接的小方托。
		for s in [-1., 1.]:
			b.box(Vector3(wx + s * (ww * .5 - .07), 1.456, 13.855), Vector3(.07, .032, .12), wood_dark)

	# 两窗之间的窄墙垛（视觉中心 x=6.28，避开左侧自动售货机背面 z=13.27）：
	# 一条画廊小层板 + 两个斜靠小画框，下面再挂一幅冬青花环植物画。
	b.box(Vector3(6.26, 2.72, 13.855), Vector3(.94, .036, .13), wood_cedar)
	b.box(Vector3(6.26, 2.745, 13.794), Vector3(.96, .032, .018), wood_dark)
	b.rod(Vector3(5.8, 2.738, 13.789), Vector3(6.72, 2.738, 13.789), .009, wood_honey)
	for bx in [5.92, 6.6]:
		b.box(Vector3(bx, 2.655, 13.895), Vector3(.04, .11, .052), wood_dark)
		b.rod(Vector3(bx, 2.605, 13.91), Vector3(bx, 2.705, 13.815), .011, wood_oak)
	# 斜靠小画框（绕 X 微向后仰，底部落在层板顶面 2.738 上，内层偏移统一乘 lean）。
	var lean: Basis = Basis(Vector3.RIGHT, .1)
	var frame_a := Vector3(6.0, 2.874, 13.85)
	b.box(frame_a, Vector3(.24, .27, .026), wood_dark, lean)
	b.box(frame_a + lean * Vector3(0, 0, .015), Vector3(.18, .21, .01), cream_fabric, lean)
	b.box(frame_a + lean * Vector3(0, -.02, .022), Vector3(.048, .11, .006), "e88935", lean)
	b.box(frame_a + lean * Vector3(0, .055, .022), Vector3(.055, .035, .006), holly, lean)
	var frame_b := Vector3(6.52, 2.86, 13.85)
	b.box(frame_b, Vector3(.23, .24, .026), wood_oak, lean)
	b.box(frame_b + lean * Vector3(0, 0, .015), Vector3(.17, .18, .01), "dcebe4", lean)
	b.box(frame_b + lean * Vector3(0, 0, .022), Vector3(.085, .012, .006), pine_paint, lean)
	b.box(frame_b + lean * Vector3(0, .028, .022), Vector3(.06, .012, .006), pine_paint, lean)
	# 下方带挂绳的冬青挂画（局部 +Z 朝 -Z 世界，即朝屋内）。
	art_frame.call(Vector3(6.28, 2.06, 13.923), Basis(Vector3.UP, PI), .62, .72, wood_cedar, "fbf0d8", 6, pine_deep)

	# 前门左侧窄垛 x 11.18~11.86：墙上信件/明信片木插袋（Yesbi 邮差气息），不放地上。
	var mail_o := Vector3(11.53, 2.12, 13.923)
	var mail_b: Basis = Basis(Vector3.UP, PI)
	b.box(mail_o + mail_b * Vector3(0, 0, .016), Vector3(.44, .54, .03), wood_cedar)
	b.box(mail_o + mail_b * Vector3(0, .265, .022), Vector3(.48, .045, .042), wood_dark)
	b.box(mail_o + mail_b * Vector3(0, -.11, .055), Vector3(.40, .23, .07), pine_paint)
	b.box(mail_o + mail_b * Vector3(0, -.225, .062), Vector3(.43, .032, .085), wood_dark)
	b.box(mail_o + mail_b * Vector3(0, -.012, .092), Vector3(.40, .026, .012), brass)
	for i in 3:
		var card_x: float = (i - 1) * .115
		var tilt: Basis = Basis(Vector3.BACK, (i - 1) * .09)
		b.box(mail_o + mail_b * (Vector3(card_x, .08 + (i % 2) * .03, .048) ), Vector3(.105, .25, .01), "fff3d8" if i != 1 else "f7dfd2", mail_b * tilt)
		b.box(mail_o + mail_b * (Vector3(card_x + .03, .15 + (i % 2) * .03, .056)), Vector3(.024, .028, .004), five_col[i] if i < 3 else five_col[0], mail_b * tilt)
	b.rod(mail_o + mail_b * Vector3(-.13, .28, .014), mail_o + mail_b * Vector3(0, .43, .01), .0035, brass)
	b.rod(mail_o + mail_b * Vector3(.13, .28, .014), mail_o + mail_b * Vector3(0, .43, .01), .0035, brass)
	b.cyl(mail_o + mail_b * Vector3(0, .43, .012), Vector3(.024, .02, .024), brass, mail_b * Basis(Vector3.RIGHT, PI * .5))

	# 前门右侧墙垛 x 12.1~12.82（南墙内面）：木挂钩挂一只帆布购物袋，包边、提手袢与胡萝卜绣片齐全。
	var tote_o := Vector3(12.46, 2.46, 13.923)
	var tote_b: Basis = Basis(Vector3.UP, PI)
	b.box(tote_o + tote_b * Vector3(0, .05, .012), Vector3(.16, .2, .022), wood_cedar)
	b.cyl(tote_o + tote_b * Vector3(0, .02, .055), Vector3(.03, .095, .03), wood_oak, tote_b * Basis(Vector3.RIGHT, PI * .5))
	b.cyl(tote_o + tote_b * Vector3(0, .02, .104), Vector3(.04, .016, .04), wood_honey, tote_b * Basis(Vector3.RIGHT, PI * .5))
	# 提手挂环与两根提手带
	b.rod(tote_o + tote_b * Vector3(0, .02, .1), tote_o + tote_b * Vector3(-.085, -.09, .105), .011, "cbb58c")
	b.rod(tote_o + tote_b * Vector3(0, .02, .1), tote_o + tote_b * Vector3(.085, -.09, .105), .011, "cbb58c")
	b.box(tote_o + tote_b * Vector3(-.085, -.13, .098), Vector3(.028, .1, .012), "cbb58c")
	b.box(tote_o + tote_b * Vector3(.085, -.13, .098), Vector3(.028, .1, .012), "cbb58c")
	# 袋身与四周包边滚条（外表面比袋身凸出 3mm，形成布工滚边）。
	b.soft(tote_o + tote_b * Vector3(0, -.26, .066), Vector3(.35, .33, .095), cream_fabric)
	var piping_col: String = "2b6b5e"
	b.rod(tote_o + tote_b * Vector3(-.168, -.415, .116), tote_o + tote_b * Vector3(.168, -.415, .116), .008, piping_col)
	for sx in [-1., 1.]:
		b.rod(tote_o + tote_b * Vector3(sx * .17, -.42, .114), tote_o + tote_b * Vector3(sx * .17, -.1, .114), .007, piping_col)
	b.box(tote_o + tote_b * Vector3(0, -.16, .114), Vector3(.33, .018, .006), piping_col)
	# 袋面小胡萝卜绣片（三根杆/块，不做密集针脚点）。
	b.box(tote_o + tote_b * Vector3(.005, -.28, .118), Vector3(.042, .095, .006), "e88935", tote_b * Basis(Vector3.BACK, -.24))
	b.box(tote_o + tote_b * Vector3(-.012, -.222, .119), Vector3(.016, .04, .006), holly, tote_b * Basis(Vector3.BACK, .3))
	b.box(tote_o + tote_b * Vector3(.012, -.222, .119), Vector3(.016, .04, .006), holly, tote_b * Basis(Vector3.BACK, -.3))

	# ---------------------------------------------------------------------------
	# 四、西墙 Wall1W：南窗侧冬日挂衣板、窄墙垛壁灯与通透窗台线脚（挂 Wall1W）。
	# 西墙南段 z 12.45~13.86 在 BLOCKS 禁走区内，可以放心挂厚一点的织物。
	# ---------------------------------------------------------------------------
	b.use("Wall1W")
	# 窗台线脚（三扇西窗；x 最大 0.225，远不到沙发背 x=0.38）。
	for wz in [2.66, 7.0, 11.34]:
		b.box(Vector3(.151, 1.494, wz), Vector3(.144, .03, 2.08), wood_cedar)
		b.rod(Vector3(.222, 1.484, wz - 1.03), Vector3(.222, 1.484, wz + 1.03), .009, wood_honey)

	# 南段挂板（橡木背板 + 圆木挂钩 4 只 + 上层层板与两个相框/小盒）。
	var wr_x: float = .08
	b.box(Vector3(wr_x + .016, 2.12, 13.16), Vector3(.032, .16, 1.28), wood_cedar)
	b.box(Vector3(wr_x + .032, 2.12, 13.16), Vector3(.012, .05, 1.22), wood_dark)
	b.box(Vector3(wr_x + .016, 2.205, 13.16), Vector3(.04, .024, 1.32), wood_honey)
	for i in 4:
		var pz: float = 12.76 + i * .27
		b.cyl(Vector3(wr_x + .065, 2.12, pz), Vector3(.028, .085, .028), wood_oak, Basis(Vector3.FORWARD, PI * .5))
		b.cyl(Vector3(wr_x + .11, 2.12, pz), Vector3(.038, .018, .038), wood_honey, Basis(Vector3.FORWARD, PI * .5))

	# 挂钩 1（z=12.76）：Nobi 风格莓粉针织围巾，环挂在钩上，两端带奶油条纹和流苏。
	b.rod(Vector3(wr_x + .1, 2.12, 12.76), Vector3(wr_x + .105, 2.0, 12.71), .026, five_col[0])
	b.rod(Vector3(wr_x + .1, 2.12, 12.76), Vector3(wr_x + .105, 2.0, 12.81), .026, five_col[0])
	b.rod(Vector3(wr_x + .105, 2.0, 12.71), Vector3(wr_x + .11, 1.56, 12.72), .03, five_col[0])
	b.rod(Vector3(wr_x + .105, 2.0, 12.81), Vector3(wr_x + .112, 1.62, 12.84), .03, five_col[0])
	for yy in [1.66, 1.71]:
		b.box(Vector3(wr_x + .136, yy, 12.72), Vector3(.012, .02, .058), cream_fabric)
		b.box(Vector3(wr_x + .138, yy + .045, 12.84), Vector3(.012, .02, .058), cream_fabric)
	for k in 5:
		b.rod(Vector3(wr_x + .11, 1.55, 12.695 + k * .013), Vector3(wr_x + .11, 1.49, 12.695 + k * .013), .0045, cream_fabric)
		b.rod(Vector3(wr_x + .112, 1.61, 12.815 + k * .013), Vector3(wr_x + .112, 1.55, 12.815 + k * .013), .0045, cream_fabric)

	# 挂钩 3（z=13.3）：一双姜黄连指手套并排挂在皮袢上（软包 + 拇指 + 罗纹袖口 + 挂绳弧）。
	rod_ring.call(Vector3(wr_x + .095, 2.04, 13.3), Vector3.UP, Vector3.BACK, .042, .0045, "b48352", 6)
	for side in [-1., 1.]:
		var mz: float = 13.3 + side * .055
		b.soft(Vector3(wr_x + .088, 1.86, mz), Vector3(.07, .16, .085), "f0b95c")
		b.soft(Vector3(wr_x + .088, 1.875, mz + side * .05), Vector3(.055, .075, .038), "f0b95c", Basis(Vector3.RIGHT, side * .35))
		b.cyl(Vector3(wr_x + .088, 1.955, mz), Vector3(.074, .042, .088), "d99838", Basis(Vector3.FORWARD, -PI * .5))
		b.box(Vector3(wr_x + .124, 1.94, mz), Vector3(.008, .01, .082), cream_fabric)
		b.rod(Vector3(wr_x + .095, 2.0, 13.3 + side * .01), Vector3(wr_x + .088, 1.972, mz), .004, "8c6138")

	# 挂板上方一条浅搁板（y=2.72，外挑至 x=0.28）与两个立放的小木相框。
	b.box(Vector3(.19, 2.72, 13.16), Vector3(.22, .032, 1.2), wood_cedar)
	b.box(Vector3(.295, 2.74, 13.16), Vector3(.018, .038, 1.22), wood_dark)
	for s in [-1., 1.]:
		b.rod(Vector3(.1, 2.61, 13.16 + s * .45), Vector3(.26, 2.706, 13.16 + s * .45), .012, wood_oak)
	# 层板上的两个相框（面朝 +X 房间方向）。
	art_frame.call(Vector3(.275, 2.96, 12.95), Basis(Vector3.UP, PI * .5), .34, .42, wood_dark, "f8ecd4", 0, five_deep[0])
	art_frame.call(Vector3(.275, 2.94, 13.42), Basis(Vector3.UP, PI * .5), .3, .38, wood_oak, "f4ecda", 4, "e88935")

	# 西墙窗二与窗三之间窄垛（z=9.72，两侧窗框/层板均避开）：暖木背板小壁灯。
	b.box(Vector3(.096, 2.36, 9.72), Vector3(.032, .36, .13), wood_dark)
	b.box(Vector3(.112, 2.36, 9.72), Vector3(.014, .3, .08), brass)
	b.rod(Vector3(.112, 2.3, 9.72), Vector3(.19, 2.3, 9.72), .011, brass)
	b.cyl(Vector3(.19, 2.315, 9.72), Vector3(.095, .024, .095), brass)
	b.cyl(Vector3(.19, 2.4, 9.72), Vector3(.055, .15, .055), milk_glaze)
	b.cone(Vector3(.19, 2.505, 9.72), Vector3(.034, .06, .034), glow_warm)

	# 西北角护角细木条（西墙内角，腰线之上、顶线脚之下，与北墙护角在 x=0.138 处平接）。
	b.box(Vector3(.12, 2.6, .13), Vector3(.036, 2.29, .22), wood_cedar)
	b.box(Vector3(.124, 3.745, .13), Vector3(.044, .06, .23), wood_dark)

	# ---------------------------------------------------------------------------
	# 五、东墙 Wall1E 厨房过道侧窗间墙垛与北墙 Wall1N 东北角调料搁板。
	# ---------------------------------------------------------------------------
	b.use("Wall1E")
	# 原 z=4.36、5.2 两画让位给迁入的厨房窗，改挂到窗二与窗三之间的南段实墙（z 8.45 / 8.98，高于窗下墙裙、
	# 低于窗楣，远离窗二玻璃 z≤8.0、窗三窗楣与梯段 z≥9.564，不碰高柜与冰箱）。
	art_frame.call(Vector3(19.9225, 2.32, 8.45), Basis(Vector3.UP, -PI * .5), .46, .78, wood_cedar, "f7ecd2", 5, pine_deep)
	art_frame.call(Vector3(19.9225, 2.32, 8.98), Basis(Vector3.UP, -PI * .5), .46, .78, wood_cedar, "f3e4c8", 3, five_col[4])

	b.use("Wall1N")
	# 东北角北墙 x 19.16~19.76（吊柜止于 19.064，冰箱在 z>2.12，右侧留出转角护角）：两块小搁板放调料铁罐。
	for sy in [2.12, 2.56]:
		b.box(Vector3(19.46, sy, .175), Vector3(.6, .03, .18), wood_cedar)
		b.box(Vector3(19.46, sy + .02, .088), Vector3(.6, .018, .016), wood_dark)
		for bx in [19.2, 19.72]:
			b.rod(Vector3(bx, sy - .12, .095), Vector3(bx, sy - .015, .235), .011, wood_oak)
			b.box(Vector3(bx, sy - .065, .088), Vector3(.034, .12, .016), wood_dark)
	var tin_col: Array = ["g2e7c63", "gd98a2f", "gc95b64", "ge4b443", "g6d8e72"]
	for i in 5:
		var tx: float = (19.21 + (i % 3) * .17) if i < 3 else (19.26 + (i - 3) * .18)
		var ty: float = 2.135 if i < 3 else 2.575
		var tz: float = .19
		b.cyl(Vector3(tx, ty + .068, tz), Vector3(.095, .13, .095), tin_col[i])
		b.cyl(Vector3(tx, ty + .14, tz), Vector3(.1, .018, .1), brass)
		b.box(Vector3(tx, ty + .065, tz + .049), Vector3(.055, .052, .006), "fff2d6")

	# 北墙东北角护角（与东墙护角平接），凸出至 z=0.13 高于护墙板腰线。
	b.box(Vector3(19.8295, 2.6, .105), Vector3(.097, 2.29, .05), wood_cedar)
	b.box(Vector3(19.827, 3.745, .112), Vector3(.08, .06, .06), wood_dark)
	# 北墙西北角护角（x 0.146~0.34，与西墙护角及帽线平接）。
	b.box(Vector3(.243, 2.6, .12), Vector3(.194, 2.29, .036), wood_cedar)
	b.box(Vector3(.248, 3.745, .124), Vector3(.18, .06, .044), wood_dark)

	b.use("Wall1E")
	# 东墙东北角护角，立在墙皮 x=19.922 上，凸出至 x=19.888。
	b.box(Vector3(19.905, 2.6, .14), Vector3(.034, 2.29, .13), wood_cedar)
	b.box(Vector3(19.9, 3.745, .14), Vector3(.044, .06, .14), wood_dark)

	# ---------------------------------------------------------------------------
	# 六、楼上大通铺靠墙生活痕迹与卧室隔墙细木工（Upper 层；不新增床、不碰大通铺与占位）。
	# 床尾东侧隔墙 x=10 的西面（墙皮 x=9.93）：z 1.40~5.04 干净可用；
	# z≥5.14 有试衣角挂衣杆和开衫、z 5.70 起有镜子，全部避开。
	# ---------------------------------------------------------------------------
	b.use("Upper")
	# 床头板与顶板止于 x≤9.893、z≤1.762，故护墙板与挂杆从 z=1.82 起，避开整段床头与陈列位。
	wainscot_z.call(9.93, -1., 1.82, 5.04, 4.096, 4.99, pine_paint, wood_cedar)

	# 大通铺靠墙五钩挂杆（五个小钩子对应五只小家伙，高低错落地挂睡前小物）。
	var pr_y: float = 5.66
	b.box(Vector3(9.904, pr_y, 3.04), Vector3(.046, .11, 2.32), wood_cedar)
	b.box(Vector3(9.882, pr_y + .052, 3.04), Vector3(.04, .02, 2.36), wood_honey)
	b.box(Vector3(9.878, pr_y - .052, 3.04), Vector3(.026, .016, 2.32), wood_dark)
	var peg_z: Array = [2.06, 2.55, 3.04, 3.53, 4.02]
	for pz in peg_z:
		b.cyl(Vector3(9.845, pr_y, pz), Vector3(.026, .085, .026), wood_oak, Basis(Vector3.FORWARD, PI * .5))
		b.cyl(Vector3(9.802, pr_y, pz), Vector3(.036, .016, .036), wood_honey, Basis(Vector3.FORWARD, PI * .5))
	# 托架把挂杆牢牢锁在墙上。
	for bz in [1.96, 3.04, 4.12]:
		b.box(Vector3(9.916, pr_y - .09, bz), Vector3(.024, .09, .035), wood_dark)
		b.rod(Vector3(9.912, pr_y - .13, bz), Vector3(9.875, pr_y - .05, bz), .009, wood_oak)

	# 钩 1（z=2.06）：Nobi 莓粉睡帽，奶油翻折绒边 + 锥形帽身 + 软绒球，挂绳环套在木钩上。
	rod_ring.call(Vector3(9.815, 5.67, 2.06), Vector3.UP, Vector3.FORWARD, .026, .004, "d7b57c", 6)
	b.soft(Vector3(9.815, 5.5, 2.06), Vector3(.1, .065, .21), cream_fabric)
	b.cone(Vector3(9.81, 5.36, 2.075), Vector3(.085, .23, .175), five_col[0], Basis(Vector3.BACK, -.18) * Basis(Vector3.FORWARD, -.06))
	b.ball(Vector3(9.8, 5.245, 2.105), Vector3(.048, .048, .048), cream_fabric)

	# 钩 3（z=3.04）：Bibi 睡前放书签的小束口袋，翻盖压边 + 束口绳圈。
	rod_ring.call(Vector3(9.815, 5.67, 3.04), Vector3.UP, Vector3.FORWARD, .024, .004, "c9a66b", 6)
	b.rod(Vector3(9.815, 5.65, 3.04), Vector3(9.82, 5.54, 3.04), .005, "8d6c44")
	b.soft(Vector3(9.822, 5.38, 3.04), Vector3(.085, .28, .23), five_col[2])
	b.box(Vector3(9.78, 5.48, 3.04), Vector3(.02, .09, .232), five_deep[2])
	b.rod(Vector3(9.772, 5.52, 2.935), Vector3(9.772, 5.52, 3.145), .006, cream_fabric)
	b.box(Vector3(9.772, 5.335, 3.04), Vector3(.012, .09, .07), "f8ead0")

	# 钩 5（z=4.02）：Bobo 的条纹长围巾双折挂在钩上，两条不同长度垂尾 + 罗纹收口与流苏。
	b.rod(Vector3(9.83, 5.66, 3.96), Vector3(9.83, 5.66, 4.08), .022, five_col[1])
	b.rod(Vector3(9.83, 5.66, 3.96), Vector3(9.83, 5.45, 3.965), .024, five_col[1])
	b.rod(Vector3(9.83, 5.66, 4.08), Vector3(9.83, 5.36, 4.08), .024, five_col[1])
	b.box(Vector3(9.805, 5.46, 3.965), Vector3(.016, .028, .05), cream_fabric)
	b.box(Vector3(9.805, 5.42, 4.08), Vector3(.016, .028, .05), cream_fabric)
	for k in 4:
		b.rod(Vector3(9.83, 5.44, 3.938 + k * .017), Vector3(9.83, 5.39, 3.938 + k * .017), .004, cream_fabric)
		b.rod(Vector3(9.83, 5.35, 4.053 + k * .017), Vector3(9.83, 5.30, 4.053 + k * .017), .004, cream_fabric)

	# 五小只身高尺（z 4.52，从护墙板腰线圆唇之上 y=5.08 起，到 y=6.52）：木尺、右侧刻度线与左侧五条专属颜色标记。
	b.box(Vector3(9.918, 5.8, 4.52), Vector3(.024, 1.44, .13), wood_honey)
	b.box(Vector3(9.912, 6.535, 4.52), Vector3(.034, .045, .17), wood_dark)
	b.box(Vector3(9.912, 5.07, 4.52), Vector3(.034, .045, .17), wood_dark)
	b.cyl(Vector3(9.902, 6.575, 4.52), Vector3(.018, .03, .018), brass, Basis(Vector3.FORWARD, -PI * .5))
	for k in 12:
		var ty: float = 5.16 + k * .112
		var long_tick: bool = k % 2 == 0
		b.box(Vector3(9.898, ty, 4.554), Vector3(.018, .009, .05 if long_tick else .032), wood_dark)
	# 按五个小家伙高矮差异标出高度，颜色对应各自标记色，高低错落不重叠。
	var mark_h: Array = [6.26, 6.19, 6.33, 5.92, 5.48]
	for i in 5:
		b.box(Vector3(9.898, mark_h[i], 4.478), Vector3(.018, .022, .052), five_col[i])

	# 挂杆上方两盏小木托烛式壁灯，避开挂杆顶饰与身高尺：z=2.45 和 z=3.5，y=6.22。
	for sz in [2.45, 3.5]:
		b.box(Vector3(9.916, 6.22, sz), Vector3(.028, .25, .11), wood_dark)
		b.box(Vector3(9.898, 6.22, sz), Vector3(.012, .2, .06), brass)
		b.rod(Vector3(9.9, 6.17, sz), Vector3(9.79, 6.17, sz), .011, brass)
		b.cyl(Vector3(9.79, 6.19, sz), Vector3(.095, .026, .095), brass)
		b.cyl(Vector3(9.79, 6.275, sz), Vector3(.052, .15, .052), milk_glaze)
		b.cone(Vector3(9.79, 6.375, sz), Vector3(.032, .06, .032), glow_warm)

	# ---------------------------------------------------------------------------
	# 七、游戏室两面隔墙细木工与个人展陈（Upper 层）。
	# 东墙游戏区 P10E（x=10.07 墙皮，禁走带至 x=10.42）放游戏卡带层板与小挂钟；
	# 西墙 P16W（x=15.93 墙皮，禁走带 x≥15.56）放五小只相框展廊层板。
	# ---------------------------------------------------------------------------
	b.use("Upper")
	wainscot_z.call(10.07, 1., 1.16, 7.84, 4.096, 4.99, teal_paint, wood_cedar)
	wainscot_z.call(15.93, -1., 1.16, 7.84, 4.096, 4.99, pine_paint, wood_cedar)

	# P10E 两层卡带/游戏盒搁板（层板 y=5.44 与 y=5.98，外挑至 x≤10.29，远小于禁走边 10.42）。
	var case_cols: Array = ["p2d7d78", "pc94d3c", "pd69b3e", "p6e938c", "pf0dfbc", "p86586b"]
	for shelf_y in [5.44, 5.98]:
		b.box(Vector3(10.175, shelf_y, 3.38), Vector3(.21, .032, 2.36), wood_cedar)
		b.box(Vector3(10.278, shelf_y + .022, 3.38), Vector3(.016, .042, 2.38), wood_dark)
		for bz in [2.3, 3.38, 4.46]:
			b.box(Vector3(10.084, shelf_y - .075, bz), Vector3(.026, .13, .04), wood_dark)
			b.rod(Vector3(10.086, shelf_y - .14, bz), Vector3(10.25, shelf_y - .016, bz), .012, wood_oak)
		for i in 7:
			var cz: float = 2.56 + i * .255
			var ch: float = .25 + (i % 3) * .022
			b.box(Vector3(10.175, shelf_y + .016 + ch * .5, cz), Vector3(.16, ch, .07), case_cols[(i + int(shelf_y * 10.)) % 6])
			b.box(Vector3(10.175, shelf_y + .016 + ch * .72, cz + .037), Vector3(.12, .04, .006), "fff1d2")
			b.box(Vector3(10.175, shelf_y + .03, cz), Vector3(.162, .018, .074), wood_dark)

	# 层板上方圆挂钟（表盘朝 +X，木壳 + 奶油表盘 + 八段铜圈 + 两根指针 + 四个刻度块）。
	var ck := Vector3(10.115, 6.62, 3.38)
	b.cyl(ck, Vector3(.42, .05, .42), wood_dark, Basis(Vector3.FORWARD, -PI * .5))
	b.cyl(ck + Vector3(.028, 0, 0), Vector3(.35, .018, .35), milk_glaze, Basis(Vector3.FORWARD, -PI * .5))
	rod_ring.call(ck + Vector3(.04, 0, 0), Vector3.UP, Vector3.FORWARD, .188, .009, brass, 9)
	for a in [0., PI * .5, PI, PI * 1.5]:
		b.box(ck + Vector3(.042, sin(a) * .14, cos(a) * .14), Vector3(.01, .025, .025), wood_dark)
	b.rod(ck + Vector3(.048, 0, 0), ck + Vector3(.048, .085, .035), .008, wood_dark)
	b.rod(ck + Vector3(.052, 0, 0), ck + Vector3(.052, -.03, .115), .006, iron)
	b.cyl(ck + Vector3(.052, 0, 0), Vector3(.022, .014, .022), brass, Basis(Vector3.FORWARD, -PI * .5))
	b.box(Vector3(10.082, 6.92, 3.38), Vector3(.024, .08, .07), wood_oak)

	# P16W 五小只相框展廊层板（层板 y=5.86，外挑至 x≥15.70，在禁走带内）。
	b.box(Vector3(15.815, 5.86, 4.4), Vector3(.23, .036, 3.7), wood_cedar)
	b.box(Vector3(15.704, 5.882, 4.4), Vector3(.018, .044, 3.72), wood_dark)
	b.rod(Vector3(15.697, 5.872, 2.56), Vector3(15.697, 5.872, 6.24), .009, wood_honey)
	for bz in [2.7, 3.85, 4.95, 6.1]:
		b.box(Vector3(15.916, 5.775, bz), Vector3(.028, .15, .045), wood_dark)
		b.rod(Vector3(15.912, 5.7, bz), Vector3(15.73, 5.845, bz), .013, wood_oak)
	# 五个相框依次排开，每个框里是对应小家伙的专属图案；底边坐在层板顶 5.878 上。
	var pf_cols: Array = [wood_cedar, wood_oak, wood_dark, wood_cedar, wood_oak]
	var p_paper: Array = ["fdeee9", "e7f2fa", "f0ebfa", "fdf1d9", "eaf4e6"]
	for i in 5:
		var fz: float = 2.85 + i * .77
		var tilt_b: Basis = Basis(Vector3.UP, -PI * .5) * Basis(Vector3.BACK, .0) * Basis(Vector3.RIGHT, -.08)
		# 局部 +Z 朝 -X（房间），绕局部 X 负倾让画框顶部靠向 +X 的墙面。
		art_frame.call(Vector3(15.82, 6.092, fz), tilt_b, .42, .43, pf_cols[i], p_paper[i], i, five_deep[i])

	# P16W 下方不再加腰部高度挂架：禁走边外 0.25m 内角色身体可达，留干净墙面与护墙板。

	# ---------------------------------------------------------------------------
	# 八、楼上西墙 Wall2W 卧室窗间素墙垛与通透窗台线脚（挂 Wall2W）。
	# 两垛净宽约 0.85m（z 4.05~4.9 与 z 7.05~7.95），凸出控制在 x≤2.16 不碰窗框。
	# ---------------------------------------------------------------------------
	b.use("Wall2W")
	art_frame.call(Vector3(2.078, 5.92, 4.47), Basis(Vector3.UP, PI * .5), .56, .8, wood_cedar, "f8eed8", 4, "e88935")
	art_frame.call(Vector3(2.078, 5.92, 7.52), Basis(Vector3.UP, PI * .5), .56, .8, wood_cedar, "f5ecdc", 5, pine_deep)
	# 三扇西窗的内窗台薄板（窗横框底 y=5.1255，竖框底 y=5.1165，墙裙顶 5.053，板顶取 5.11）。
	for wz in [2.9, 6.0, 9.1]:
		b.box(Vector3(2.145, 5.092, wz), Vector3(.132, .034, 1.98), wood_cedar)
		b.rod(Vector3(2.208, 5.082, wz - .98), Vector3(2.208, 5.082, wz + .98), .009, wood_honey)

	# 游戏室北墙两块窄垛壁灯（Wall2N，x=10.28 与 x=15.71，位于窗帘与隔墙之间）。
	b.use("Wall2N")
	for sx in [10.28, 15.71]:
		b.box(Vector3(sx, 6.12, 1.096), Vector3(.14, .38, .03), wood_dark)
		b.box(Vector3(sx, 6.12, 1.114), Vector3(.09, .32, .014), brass)
		b.rod(Vector3(sx, 6.05, 1.114), Vector3(sx, 6.05, 1.2), .011, brass)
		b.cyl(Vector3(sx, 6.065, 1.2), Vector3(.095, .024, .095), brass)
		b.cyl(Vector3(sx, 6.15, 1.2), Vector3(.055, .15, .055), milk_glaze)
		b.cone(Vector3(sx, 6.255, 1.2), Vector3(.034, .06, .034), glow_warm)

	# ---------------------------------------------------------------------------
	# 九、浴室空白侧墙挂件（汤池西隔墙东面 x=16.07 挂 Upper；东墙 x=20 内侧挂 Wall2E）。
	# 避开洗护瓶层板 z≤2.91、花洒立管与横臂 z=4.47、缸沿 x≥16.38 以及原有挂毛巾架。
	# ---------------------------------------------------------------------------
	b.use("Upper")
	# 釉面瓷砖踢脚压边两段（干净防潮的浴室收口，替代木质护墙板）。
	for seg in [[2.96, 4.12], [4.92, 7.6]]:
		var zc: float = (seg[0] + seg[1]) * .5
		var ln: float = seg[1] - seg[0]
		b.box(Vector3(16.082, 4.182, zc), Vector3(.024, .19, ln), "g5d8d84")
		b.rod(Vector3(16.096, 4.282, seg[0]), Vector3(16.096, 4.282, seg[1]), .01, milk_glaze)

	# 1) 毛巾木挂板与四只挂钩（z 3.06~4.12，y=5.96），挂毛巾、浴刷、长柄水瓢、搓澡巾。
	b.box(Vector3(16.09, 5.96, 3.59), Vector3(.036, .13, 1.06), wood_cedar)
	b.box(Vector3(16.108, 6.022, 3.59), Vector3(.022, .022, 1.09), wood_honey)
	for bz in [3.12, 4.06]:
		b.box(Vector3(16.078, 5.89, bz), Vector3(.02, .06, .035), wood_dark)
	for pz in [3.2, 3.45, 3.7, 3.95]:
		b.cyl(Vector3(16.14, 5.96, pz), Vector3(.022, .08, .022), wood_oak, Basis(Vector3.FORWARD, -PI * .5))
		b.cyl(Vector3(16.182, 5.96, pz), Vector3(.032, .014, .032), wood_honey, Basis(Vector3.FORWARD, -PI * .5))

	# 钩 1：大浴巾对折挂在圆环上（两层面料 + 顶折 + 冬青条纹织带 + 底边缝份线）。
	rod_ring.call(Vector3(16.18, 5.97, 3.2), Vector3.UP, Vector3.FORWARD, .03, .0045, brass, 6)
	b.soft(Vector3(16.185, 5.7, 3.2), Vector3(.045, .48, .26), cream_fabric)
	b.soft(Vector3(16.215, 5.73, 3.2), Vector3(.032, .42, .245), "faf0dc")
	b.box(Vector3(16.234, 5.63, 3.2), Vector3(.006, .032, .245), teal_paint)
	b.box(Vector3(16.234, 5.58, 3.2), Vector3(.006, .018, .245), berry)
	b.rod(Vector3(16.236, 5.525, 3.085), Vector3(16.236, 5.525, 3.315), .004, "d9c49c")

	# 钩 2：榉木浴刷（弯柄 + 椭圆刷头软包 + 刷毛层 + 铜箍，尾部皮绳挂环）。
	rod_ring.call(Vector3(16.178, 5.965, 3.45), Vector3.UP, Vector3.FORWARD, .018, .0035, "8d6b43", 5)
	b.rod(Vector3(16.175, 5.95, 3.45), Vector3(16.185, 5.78, 3.45), .014, wood_oak)
	b.cyl(Vector3(16.182, 5.8, 3.45), Vector3(.038, .026, .038), brass)
	b.soft(Vector3(16.19, 5.66, 3.45), Vector3(.06, .18, .105), wood_oak)
	b.soft(Vector3(16.222, 5.66, 3.45), Vector3(.026, .15, .085), "f3e3c2")

	# 钩 3：泡澡木水瓢（长柄圆杆 + 圆柱瓢杯 + 挂孔铜圈）。
	b.rod(Vector3(16.18, 5.96, 3.7), Vector3(16.19, 5.84, 3.7), .012, wood_cedar)
	b.rod(Vector3(16.19, 5.85, 3.7), Vector3(16.192, 5.6, 3.7), .016, wood_cedar)
	b.cyl(Vector3(16.195, 5.5, 3.7), Vector3(.11, .075, .11), wood_honey)
	b.cyl(Vector3(16.195, 5.539, 3.7), Vector3(.088, .006, .088), "7b5232")
	rod_ring.call(Vector3(16.192, 5.538, 3.7), Vector3.UP, Vector3.FORWARD, .05, .004, wood_dark, 8)

	# 钩 4：松绿针织搓澡巾（筒状软包 + 三道编织横纹 + 挂带）。
	b.rod(Vector3(16.18, 5.96, 3.95), Vector3(16.185, 5.88, 3.95), .006, cream_fabric)
	b.soft(Vector3(16.19, 5.72, 3.95), Vector3(.075, .28, .13), "5aa28c")
	for sy in [5.63, 5.72, 5.81]:
		b.box(Vector3(16.23, sy, 3.95), Vector3(.008, .016, .128), "8ccab4")

	# 2) 木框温湿度圆表放在挂板下方 z=3.6、y=5.13。
	# 上方毛巾垂到 5.46，水瓢底 5.46，浴刷底 5.57 —— 圆表顶 5.27 与垂物保持净距。
	var th := Vector3(16.112, 5.13, 3.6)
	b.cyl(th, Vector3(.28, .05, .28), wood_dark, Basis(Vector3.FORWARD, -PI * .5))
	b.cyl(th + Vector3(.028, 0, 0), Vector3(.225, .016, .225), milk_glaze, Basis(Vector3.FORWARD, -PI * .5))
	rod_ring.call(th + Vector3(.038, 0, 0), Vector3.UP, Vector3.FORWARD, .126, .007, brass, 9)
	b.rod(th + Vector3(.044, 0, 0), th + Vector3(.044, .06, .05), .006, iron)
	b.rod(th + Vector3(.046, -.02, -.05), th + Vector3(.046, .02, .06), .004, berry)
	b.cyl(th + Vector3(.048, 0, 0), Vector3(.018, .012, .018), brass, Basis(Vector3.FORWARD, -PI * .5))
	# 圆表下方一小块皂木小托架（z 3.45~3.75，托一块釉面香皂与木皂碟，x≤16.19 不碰浴缸）。
	b.box(Vector3(16.135, 4.92, 3.6), Vector3(.13, .024, .32), wood_honey)
	b.rod(Vector3(16.082, 4.84, 3.48), Vector3(16.18, 4.91, 3.48), .009, wood_cedar)
	b.rod(Vector3(16.082, 4.84, 3.72), Vector3(16.18, 4.91, 3.72), .009, wood_cedar)
	for rz in [3.48, 3.54, 3.6, 3.66, 3.72]:
		b.box(Vector3(16.15, 4.936, rz), Vector3(.09, .008, .012), wood_dark)
	b.soft(Vector3(16.155, 4.96, 3.6), Vector3(.07, .042, .12), "f5b8b0")
	b.box(Vector3(16.193, 4.962, 3.6), Vector3(.004, .018, .07), "fbe3d8")

	# 3) 淋浴南侧第二段空白侧墙（z 5.0~6.1，y=6.1）：双杆叠挂小方巾架（圆杆架 + 两条对折方巾）。
	b.box(Vector3(16.085, 6.1, 5.04), Vector3(.03, .1, .07), wood_dark)
	b.box(Vector3(16.085, 6.1, 6.04), Vector3(.03, .1, .07), wood_dark)
	b.rod(Vector3(16.155, 6.1, 5.04), Vector3(16.155, 6.1, 6.04), .012, brass)
	for zt in [5.28, 5.8]:
		var tc: String = cream_fabric if zt < 5.5 else "c6e4dc"
		b.soft(Vector3(16.172, 6.04, zt), Vector3(.035, .22, .3), tc)
		b.soft(Vector3(16.135, 6.06, zt), Vector3(.028, .18, .29), tc)
		b.cyl(Vector3(16.155, 6.11, zt), Vector3(.044, .29, .044), tc, Basis(Vector3.RIGHT, PI * .5))
		b.box(Vector3(16.192, 5.965, zt), Vector3(.006, .018, .295), pine_paint if zt > 5.5 else berry)
		b.box(Vector3(16.152, 5.99, zt), Vector3(.005, .016, .285), pine_paint if zt > 5.5 else berry)

	# ---------------------------------------------------------------------------
	# 十、浴室东墙 Wall2E 毛巾柜上方高墙（x=19.922 内墙皮，z 4.54~6.44，禁走带 x>18.9）。
	# 搁板放在 y=6.22（下方原有挂毛巾顶 5.80，留足空隙；搁板下不再挂物以免碰毛巾）。
	# ---------------------------------------------------------------------------
	b.use("Wall2E")
	b.box(Vector3(19.79, 6.22, 5.5), Vector3(.26, .032, 1.44), wood_cedar)
	b.box(Vector3(19.665, 6.24, 5.5), Vector3(.018, .04, 1.46), wood_dark)
	for bz in [4.92, 6.08]:
		b.box(Vector3(19.91, 6.12, bz), Vector3(.024, .18, .05), wood_dark)
		b.rod(Vector3(19.905, 6.03, bz), Vector3(19.69, 6.205, bz), .013, wood_oak)
	# 搁板上叠放的三块折边浴巾（层层错色 + 侧边织带）与一只带盖陶瓷罐。
	var stack_y: Array = [6.275, 6.37, 6.465]
	var stack_c: Array = ["f5ead2", "65aba6", "f5ead2"]
	for i in 3:
		b.soft(Vector3(19.79, stack_y[i], 5.12), Vector3(.21, .088, .5), stack_c[i])
		b.box(Vector3(19.79, stack_y[i], 4.875), Vector3(.212, .02, .01), wood_dark if i == 1 else pine_paint)
	b.cyl(Vector3(19.79, 6.32, 5.86), Vector3(.15, .16, .15), milk_glaze)
	b.cyl(Vector3(19.79, 6.41, 5.86), Vector3(.162, .025, .162), pine_paint)
	b.cyl(Vector3(19.79, 6.435, 5.86), Vector3(.05, .03, .05), brass)
	# 搁板上方墙面一枚小巧冬青木挂牌，收在窗框内侧范围内（窗间垛 z 4.54~6.44，牌宽 0.5 居中于 5.5）。
	art_frame.call(Vector3(19.922, 6.78, 5.5), Basis(Vector3.UP, -PI * .5), .5, .3, wood_cedar, "f7ecd6", 6, pine_deep)
