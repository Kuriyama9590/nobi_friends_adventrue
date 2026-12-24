extends RefCounted
## 25 号「咔嗒玩具屋」街面门头：招牌两翼的小火车铁道（圆雕木铁件、铜轴轮辐与奶白蒸汽团）。
## 挂在 district/Store2 下，局部坐标经 place(-54,52.5,PI) 后 (u,y,v) 映射世界 (-54-u, y, 52.5-v)。
## 保留原招牌、彩旗、灯笼、橱窗与门口净空；全部经 winter_joinery 合批，不建碰撞、灯光或文字。

const T_RED:="pc4413c"
const T_GREEN:="p2f7a56"
const T_CREAM:="pf3d9a0"
const T_BLUE:="p3d6ea8"
const T_YELLOW:="pe6b63c"
const T_WOOD:="wa66f40"
const T_WOOD_D:="w6b412d"
const T_BRASS:="mc99a58"
const T_IRON:="m3a3f44"
const T_STEAM:="gfaf5ea"
const T_GLASS:="gffe2a8"

static func build(j)->void:
	j.use("Store2")
	j.place(-54.0,52.5,PI)

	var rot_v:=Basis(Vector3(1,0,0),PI*.5)
	var rot_u:=Basis(Vector3(0,0,1),PI*.5)
	var rail_top:float=3.44
	var rails_v:=[.365,.515]

	# 高架木台：台板底 3.35 顶 3.40，枕木顶 3.422，双轨顶 3.44。全部收在 v∈[.24,.64]、y≥3.30。
	var viaduct:=func(u0:float,u1:float)->void:
		var len_u:float=u1-u0
		var mid:float=(u0+u1)*.5
		j.box(Vector3(mid,3.375,.44),Vector3(len_u,.05,.38),T_WOOD)
		for vf in [.252,.628]:
			j.box(Vector3(mid,3.37,vf),Vector3(len_u,.055,.02),T_WOOD_D)
		# 台前童趣拼色块饰钉（红绿奶黄交替，贴台板前立面 v=.25 外侧，不超 v=.27）。
		for k in range(8):
			var us:float=u0+.32+(len_u-.64)*float(k)/7.0
			j.box(Vector3(us,3.372,.254),Vector3(.11,.034,.012),[T_RED,T_CREAM,T_GREEN][k%3])
		for cb in [u0+.48,mid,u1-.48]:
			j.box(Vector3(cb,3.328,.44),Vector3(.12,.05,.38),T_WOOD_D)
		for i in range(22):
			var su:float=u0+(i+.5)*(len_u/22.0)
			j.box(Vector3(su,3.411,.44),Vector3(.075,.022,.32),T_WOOD)
		for rv in rails_v:
			j.box(Vector3(mid,3.431,rv),Vector3(len_u,.018,.026),T_IRON)

	# 立面木托架：位置避开铜皮条 u=±2.603/±4.504/±6.404，且全部高于雨棚雪面。
	var wall_corbel:=func(uc:float)->void:
		j.box(Vector3(uc,3.33,.2675),Vector3(.09,.04,.385),T_WOOD_D)
		j.box(Vector3(uc,3.34,.10),Vector3(.12,.08,.05),T_WOOD)
		j.rod(Vector3(uc,3.32,.115),Vector3(uc,3.335,.42),.018,T_WOOD_D)
		for by in [3.32,3.36]:
			j.cyl(Vector3(uc,by,.132),Vector3(.03,.018,.03),T_BRASS,rot_v)

	var buffer_stop:=func(ue:float)->void:
		for pv in [.33,.55]:
			j.box(Vector3(ue,3.495,pv),Vector3(.05,.25,.05),T_WOOD_D)
		j.box(Vector3(ue,3.57,.44),Vector3(.06,.09,.32),T_RED)
		for tilt in [-.4,.4]:
			j.box(Vector3(ue,3.57,.608),Vector3(.045,.03,.012),T_CREAM,Basis(Vector3(0,0,1),tilt))

	# 小车轮组：铁外圈+红轮心+铜轴帽，外侧三根轮辐条，轮轴贯两轮。轮底精确落在 rail_top。
	var small_axle:=func(uc:float,rad:float)->void:
		var yc:float=rail_top+rad
		for vc in rails_v:
			j.cyl(Vector3(uc,yc,vc),Vector3(rad*2.,.04,rad*2.),T_IRON,rot_v)
			j.cyl(Vector3(uc,yc,vc),Vector3(rad*1.48,.044,rad*1.48),T_RED,rot_v)
			j.cyl(Vector3(uc,yc,vc),Vector3(.05,.056,.05),T_BRASS,rot_v)
			var vface:float=vc+(.022 if vc>.44 else -.022)
			for a in [0.0,PI/3.0,2.0*PI/3.0]:
				j.box(Vector3(uc,yc,vface),Vector3(rad*1.42,.016,.012),T_WOOD_D,Basis(Vector3(0,0,1),a))
		j.rod(Vector3(uc,yc,.365),Vector3(uc,yc,.515),.012,T_IRON)

	# 机车大动轮组：外铁圈+红轮心+铜轴帽+四根圆辐条+贯穿轮轴，外侧铜连杆由主段另接。
	var big_axle:=func(uc:float)->void:
		var rad:float=.12
		var yc:float=rail_top+rad
		for vc in rails_v:
			j.cyl(Vector3(uc,yc,vc),Vector3(.24,.042,.24),T_IRON,rot_v)
			j.cyl(Vector3(uc,yc,vc),Vector3(.18,.046,.18),T_RED,rot_v)
			j.cyl(Vector3(uc,yc,vc),Vector3(.055,.056,.055),T_BRASS,rot_v)
			var vsp:float=vc+(.024 if vc>.44 else -.024)
			for k in range(4):
				var a:float=k*PI*.5+PI*.25
				j.rod(Vector3(uc,yc,vsp),Vector3(uc+cos(a)*rad*.76,yc+sin(a)*rad*.76,vsp),.01,T_CREAM)
		j.rod(Vector3(uc,yc,.365),Vector3(uc,yc,.515),.014,T_IRON)

	viaduct.call(-6.08,-2.52)
	viaduct.call(2.52,6.08)
	for uc in [-5.52,-3.55,3.55,5.52]:
		wall_corbel.call(uc)
	buffer_stop.call(-5.98)
	buffer_stop.call(5.98)

	# ---------- 左翼：红锅炉绿驾驶室小火车 + 煤水木柴车，蒸汽往 -u 外侧上方飘 ----------
	for ua in [-4.24,-3.76,-3.28]:
		big_axle.call(ua)
	# 两侧铜连杆与曲柄销（贴轮外辐面之外）。
	for vs in [.552,.328]:
		j.rod(Vector3(-4.24,3.56,vs),Vector3(-3.28,3.56,vs),.012,T_BRASS)
		for ua in [-4.24,-3.76,-3.28]:
			j.cyl(Vector3(ua,3.56,vs),Vector3(.036,.03,.036),T_BRASS,rot_v)
	j.box(Vector3(-3.75,3.5,.44),Vector3(1.44,.08,.1),T_IRON)
	for ru in [-4.0,-3.52]:
		j.box(Vector3(ru,3.625,.44),Vector3(.14,.17,.1),T_IRON)
	j.box(Vector3(-3.75,3.72,.44),Vector3(1.48,.04,.34),T_IRON)
	# 锅炉（轴沿 u）、两道铜箍、前烟箱门与暖玻璃车灯。
	j.cyl(Vector3(-3.44,3.86,.44),Vector3(.24,.82,.24),T_RED,rot_u)
	for bu in [-3.62,-3.26]:
		j.cyl(Vector3(bu,3.86,.44),Vector3(.248,.03,.248),T_BRASS,rot_u)
	j.cyl(Vector3(-3.025,3.86,.44),Vector3(.2,.028,.2),T_IRON,rot_u)
	j.cyl(Vector3(-3.008,3.86,.44),Vector3(.055,.016,.055),T_GLASS,rot_u)
	# 高烟囱带铜帽（帽顶 ≤4.03）。
	j.cyl(Vector3(-3.18,3.968,.44),Vector3(.11,.032,.11),T_BRASS)
	j.cyl(Vector3(-3.18,3.988,.44),Vector3(.075,.06,.075),T_IRON)
	j.cyl(Vector3(-3.18,4.012,.44),Vector3(.105,.022,.105),T_BRASS)
	# 绿驾驶室、奶黄顶与双侧奶黄框暖玻璃。
	j.box(Vector3(-4.17,3.755,.44),Vector3(.62,.03,.36),T_WOOD_D)
	j.box(Vector3(-4.17,3.875,.44),Vector3(.56,.21,.34),T_GREEN)
	j.box(Vector3(-4.17,3.9975,.44),Vector3(.62,.035,.38),T_CREAM)
	for vf in [.264,.616]:
		j.box(Vector3(-4.17,3.89,vf),Vector3(.28,.14,.016),T_CREAM)
		j.box(Vector3(-4.17,3.89,vf+(.002 if vf>.44 else -.002)),Vector3(.21,.095,.02),T_GLASS)
	# 奶黄排障缓冲板、双铜缓冲器与红色防撞纹。
	j.box(Vector3(-3.01,3.73,.44),Vector3(.04,.08,.36),T_CREAM)
	for bv in [.35,.53]:
		j.cyl(Vector3(-2.98,3.73,bv),Vector3(.045,.05,.045),T_BRASS,rot_u)
	for sv in [.33,.44,.55]:
		j.box(Vector3(-2.988,3.73,sv),Vector3(.012,.06,.024),T_RED)
	# 侧面突出的黄铜发条钥匙（圆耳双环）。
	j.rod(Vector3(-4.17,3.84,.6),Vector3(-4.17,3.84,.63),.01,T_BRASS)
	for ku in [-.022,.022]:
		j.oval(Vector3(-4.17+ku,3.84,.628),Vector3(.042,.058,.016),T_BRASS)

	# 车钩连接小煤木车。
	j.rod(Vector3(-4.72,3.58,.44),Vector3(-4.45,3.58,.44),.018,T_IRON)
	for ua in [-5.4,-4.9]:
		small_axle.call(ua,.1)
	j.box(Vector3(-5.15,3.62,.44),Vector3(.86,.1,.1),T_IRON)
	j.box(Vector3(-5.15,3.68,.44),Vector3(.94,.03,.34),T_WOOD_D)
	for sv in [.2825,.5975]:
		j.box(Vector3(-5.15,3.755,sv),Vector3(.94,.12,.025),T_RED)
	for eu in [-5.6075,-4.6925]:
		j.box(Vector3(eu,3.755,.44),Vector3(.025,.12,.29),T_RED)
	for cv in [.37,.51]:
		for cu in [-5.3,-4.98]:
			j.soft(Vector3(cu,3.76,cv),Vector3(.14,.13,.12),T_WOOD_D,Basis(Vector3(0,0,1),cu*.3))
	for sv in [.267,.613]:
		j.box(Vector3(-5.15,3.79,sv),Vector3(.88,.016,.01),T_BRASS)

	# 奶白蒸汽团 3 簇（glaze 非自亮，v≥.40 避上檐雪底与檐瓦，顶 ≤4.24，远离招牌 u=-2.45）。
	var puffs:=[
		[Vector3(-3.24,4.065,.50),Vector3(.16,.12,.13)],
		[Vector3(-3.30,4.085,.53),Vector3(.12,.1,.11)],
		[Vector3(-3.18,4.08,.47),Vector3(.11,.1,.1)],
		[Vector3(-3.46,4.12,.50),Vector3(.2,.14,.15)],
		[Vector3(-3.54,4.145,.535),Vector3(.14,.11,.12)],
		[Vector3(-3.38,4.135,.465),Vector3(.13,.11,.11)],
		[Vector3(-3.70,4.165,.50),Vector3(.16,.11,.13)],
		[Vector3(-3.78,4.175,.53),Vector3(.11,.09,.11)],
	]
	for pf in puffs:
		j.oval(pf[0],pf[1],T_STEAM)

	# ---------- 右翼：绿漆奶黄框客车 + 红敞斗积木车 ----------
	# 客车三轴轮组与绿漆铁木底盘。
	for ua in [2.94,3.52,4.10]:
		small_axle.call(ua,.105)
	j.box(Vector3(3.52,3.59,.44),Vector3(1.48,.08,.1),T_IRON)
	for ru in [3.23,3.81]:
		j.box(Vector3(ru,3.625,.44),Vector3(.1,.15,.1),T_IRON)
	j.box(Vector3(3.52,3.69,.44),Vector3(1.56,.04,.34),T_WOOD_D)
	j.box(Vector3(3.52,3.83,.44),Vector3(1.50,.24,.34),T_GREEN)
	j.soft(Vector3(3.52,3.9725,.44),Vector3(1.62,.045,.38),T_RED)
	j.box(Vector3(3.52,4.002,.44),Vector3(1.54,.02,.22),T_CREAM)
	for k in range(4):
		var wu:float=3.52+(k-1.5)*.34
		for side in [-1.0,1.0]:
			var vf:float=.27 if side<0.0 else .61
			j.box(Vector3(wu,3.85,vf+side*.004),Vector3(.24,.15,.016),T_CREAM)
			j.box(Vector3(wu,3.85,vf+side*.012),Vector3(.19,.11,.02),T_GLASS)
			j.box(Vector3(wu,3.85,vf+side*.019),Vector3(.016,.11,.012),T_CREAM)
	for cu in [2.785,4.255]:
		for cv in [.269,.611]:
			j.box(Vector3(cu,3.84,cv),Vector3(.03,.23,.014),T_BRASS)
	for eu in [2.72,4.32]:
		j.box(Vector3(eu,3.73,.44),Vector3(.04,.06,.36),T_RED)
	for rv in [3.15,3.52,3.89]:
		j.box(Vector3(rv,4.018,.44),Vector3(.07,.018,.07),T_BRASS)

	# 客车与积木敞车间铜车钩。
	j.rod(Vector3(4.28,3.62,.44),Vector3(4.68,3.62,.44),.018,T_BRASS)
	for ua in [4.88,5.36]:
		small_axle.call(ua,.1)
	j.box(Vector3(5.12,3.62,.44),Vector3(.88,.1,.1),T_IRON)
	j.box(Vector3(5.12,3.69,.44),Vector3(.96,.04,.34),T_WOOD_D)
	for sv in [.2825,.5975]:
		j.box(Vector3(5.12,3.76,sv),Vector3(.96,.12,.025),T_RED)
	for eu in [4.6525,5.5875]:
		j.box(Vector3(eu,3.76,.44),Vector3(.025,.12,.29),T_RED)
	# 敞斗内装彩积木、三角锥顶与小圆木（底贴车底 ft=3.71，不碰四壁）。
	j.box(Vector3(4.8,3.77,.4),Vector3(.12,.12,.12),T_BLUE,Basis(Vector3(0,0,1),0.0))
	j.box(Vector3(4.99,3.755,.5),Vector3(.11,.09,.12),T_YELLOW)
	j.box(Vector3(5.18,3.775,.4),Vector3(.12,.13,.12),T_GREEN)
	j.box(Vector3(5.36,3.755,.5),Vector3(.11,.09,.12),T_RED)
	j.cone(Vector3(4.8,3.86,.4),Vector3(.11,.06,.11),T_RED)
	j.cone(Vector3(5.18,3.865,.4),Vector3(.11,.05,.11),T_YELLOW)
	for lv in [.34,.5]:
		j.cyl(Vector3(5.485,3.735,lv),Vector3(.05,.06,.05),T_WOOD,rot_v)

	j.use("")
