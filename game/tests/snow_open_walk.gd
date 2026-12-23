extends SceneTree
## 开放街区实走回归（独立 QA 复核，纯逻辑 headless，无前台无声音）。
##
## 覆盖（对照派单）：
## 1. 两处连续实走：街面 (-24.5,-37) → 热饮机前 → 后场 z-28 → 返回；
##    (46.5,-37) → 静雪小公园 z-25 → 返回。逐帧校验 allows/clear/同区无瞬移，
##    并按"被挡处必须有 at_edge/at_display/at_seat 实体"判定空气墙。
## 2. 独立对照模型：11 台贩卖机坐标取自烘焙 scene.json（验证缓存，-Geometry 可重产）箱簇指纹，
##    与 walk.gd MACHINES 交叉核对；逐台从公共路锚点实走到机前激活区，
##    machine_at 返回本机索引，F 接线（life.gd/life_menu.gd）与货道（shop_catalog.gd）静态核对，
##    并逐台走一次 bag.buy 真实扣款购买。
## 3. 街面电车 Tram 一整圈：公式从 stage.gd 运行时自动读取；隧道判定按复测要求改为
##    「分段拱顶+两侧内壁连续覆盖」——从 scene.json 实测轨道 x 各点 z=-4 上方顶与
##    两侧 z≈-5.52/-2.48 内壁的连续覆盖，车底以实测为准（约 y2.60），车身不得穿墙
##    （扫过区盒相交扫描），并核对换圈两端整列包络（生成端/卸载端）整列入洞；
##    另实测 walk.allows 可走的 x49..53 z-9..0 步行巷内不得残留山脚/轨道结构。
## 4. 北口高架 TramNorth 一整圈（8 节）：验证可视段连续、s 包裹只发生在隐藏段、
##    编组间距不重叠；并实走到 高架电车 / 桥北看台 两个 POI，采样高架步道边缘。
## 5. 随行：路线与机器实走全程带一名随行，逐帧合法、终点聚拢。
##
## 执行（PowerShell，仓库根目录；后台静音无窗，APPDATA 隔离到 OUT_DIR=game/builds/verify/open-walk）：
##   [Console]::OutputEncoding=[System.Text.Encoding]::UTF8
##   New-Item -ItemType Directory -Force 'game/builds/verify/open-walk' | Out-Null   # 空目录先创建再 Resolve-Path
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/open-walk').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy --path game --script res://tests/snow_open_walk.gd
## 退出码：0=本轮所测全部通过；1=存在失败（基线失败也会给出明细行，便于对照修复进度）。
## scene.json 是验证缓存（生成对照，非正式工程素材），由主会话执行
##   powershell -File tools/build_snow_street.ps1 -Geometry
## 重新生成（只重产 street-bake/scene.json，不重写 district.scn 等正式场景）；
## 缺失或解析失败时 load_bake 处如实失败退出 1，属必需输入，不降级未测。

const Sim=preload("res://snow_street/life_state.gd")
const Walk=preload("res://snow_street/walk.gd")

## 测试产出/隔离目录（APPDATA 落点；空目录由头注命令先创建）。
const OUT_DIR:="res://builds/verify/open-walk"
## scene.json 验证缓存（生成对照，非正式工程素材）：由主会话跑 tools/build_snow_street.ps1 -Geometry
## 重产（只写 street-bake/scene.json，不重写正式场景）。路径从同一验证根拼接，不另写素材字面量。
var BAKE_JSON:=OUT_DIR.get_base_dir().path_join("street-bake/scene.json")

## 独立对照模型：坐标/朝向/公共路锚点全部来自烘焙 scene.json 的箱簇指纹与场景矩形，
## 不拷贝 walk.gd 的任何常量。朝向=机前玩家所在侧（UP=北/-z，LEFT=西/-x）。
const BAKE_MACHINES:=[
	["歇脚热饮机","Rest",Vector2(-27.072,-33.886),Vector2.UP,Vector2(-24.5,-37)],
	["便利店机","Shop",Vector2(-56.193,33.884),Vector2.UP,Vector2(-51,33.2)],
	["后巷1","Market",Vector2(-62.476,-33.24),Vector2.LEFT,Vector2(-64,-33.24)],
	["后巷2","Market",Vector2(-62.476,-15.76),Vector2.LEFT,Vector2(-64,-15.76)],
	["后巷3","Market",Vector2(-62.476,4.76),Vector2.LEFT,Vector2(-64,4.76)],
	["北口对B红","North",Vector2(-18.1,-55.9),Vector2.RIGHT,Vector2(-15.9,-56.4)],
	["北口对B青","North",Vector2(-18.1,-57.196),Vector2.RIGHT,Vector2(-15.9,-56.4)],
	["北口对C红","North",Vector2(54.28,-55.84),Vector2.LEFT,Vector2(52.5,-55.9)],
	["北口对C青","North",Vector2(54.28,-54.544),Vector2.LEFT,Vector2(52.5,-55.2)],
	["北口对A红","North",Vector2(50.61,-69.14),Vector2.DOWN,Vector2(50.8,-67.5)],
	["北口对A青","North",Vector2(51.906,-69.14),Vector2.DOWN,Vector2(51.2,-67.5)],
]
## 电车模型包络不再硬编码：运行时从 scene.json Tram 层实测（组原点见 pack_snow_street.gd）。
## 两处小院的空气墙历史线（修复前的 walkway 止线）。
const OLD_WALL_Z:=-35.94
## 派单契约：电车车底高度（实测允许 ±0.05）。
const TRAM_BOTTOM_CONTRACT:=2.60
## 步行巷清洁区：walk.allows 可走的 x49..53 z-9..0 不应有山脚/轨道。
const LANE_RECT:=Rect2(49.0,-9.0,4.0,9.0)

var checks:=0
var errors:=0
var sim:Sim
var walk:Walk
var bake:Dictionary={}
var tram_tail:=.0
var tram_nose:=.0
var tram_y0:=.0
var tram_y1:=.0
var tram_z0:=.0
var tram_z1:=.0

func fail(label:String)->void:
	errors+=1
	if errors<=400:print("FAIL ",label)

func expect(cond:bool,label:String)->bool:
	checks+=1
	if not cond:fail(label)
	return cond

func note(label:String)->void:
	print("NOTE ",label)

## 逐逻辑帧推进并逐帧校验五只：逐段 clear、同区无瞬移、位置合法、楼梯限时。
## 到达判定：领队距目标 ≤tol 且队列清空。返回是否按时到达。
func run_frames(phase:String,goal:Vector2,tol:=.6,max_frames:=2600)->bool:
	var prev:=[]
	for k in 5:prev.append([sim.people[k].p,sim.people[k].zone])
	var stair_t:=[0.,0.,0.,0.,0.]
	var stalled:=0
	var arrived:=false
	for n in max_frames:
		sim.update(.08,Vector2.ZERO,true)
		var active:=false
		for k in 5:
			var a:Dictionary=sim.people[k]
			var b:Array=prev[k]
			checks+=1
			if not sim.nav.allows(a.zone,a.p):
				fail("%s 五只%d 越界落点 区%d %s"%[phase,k,a.zone,str(a.p)])
			elif a.zone==b[1]:
				checks+=1
				if not sim.nav.clear(a.zone,b[0],a.p):
					fail("%s 五只%d 逐段越界 区%d %s→%s"%[phase,k,a.zone,str(b[0]),str(a.p)])
				checks+=1
				var jump:float=b[0].distance_to(a.p)
				if jump>1.2:
					fail("%s 五只%d 同区瞬移 %.2f米 %s→%s"%[phase,k,jump,str(b[0]),str(a.p)])
			if a.stair>=0.:
				stair_t[k]+=.08
				active=true
				checks+=1
				if stair_t[k]>6.0:
					fail("%s 五只%d 楼梯单程超过6秒"%[phase,k])
					stair_t[k]=0.
			else:
				stair_t[k]=0.
			if a.zone!=b[1] or a.p.distance_to(b[0])>.0004:active=true
			if not a.tasks.is_empty() and (a.remaining>0. or a.busy!=""):active=true
			prev[k]=[a.p,a.zone]
		if not arrived and sim.actor().zone==0 and sim.people[sim.selected].p.distance_to(goal)<=tol and sim.people[sim.selected].tasks.is_empty():
			arrived=true
		if arrived and not active:break
		if active:stalled=0
		else:
			stalled+=1
			if stalled>400:
				fail("%s 停滞 400 帧 领队 %s"%[phase,str(sim.people[sim.selected].p)])
				break
	if not arrived:
		fail("%s 未在 %d 帧内到达 %s 领队 %s"%[phase,max_frames,str(goal),str(sim.people[sim.selected].p)])
	return arrived

## 随行校验：同队成员都在合法位置且聚拢在领队身边。
func expect_followers(phase:String,near:=3.0)->void:
	var lead:int=sim.selected
	for m in sim.team(lead):
		if m==lead:continue
		var f:Dictionary=sim.people[m]
		checks+=1
		if not sim.nav.allows(f.zone,f.p):
			fail("%s 随行%d 落点非法 区%d %s"%[phase,m,f.zone,str(f.p)])
		elif f.p.distance_to(sim.people[lead].p)>near:
			fail("%s 随行%d 距领队 %.2f米 %s"%[phase,m,f.p.distance_to(sim.people[lead].p),str(f.p)])

## 空气墙判据：采样点被挡（allows=false）时必须有 at_edge/at_display/at_seat 实体解释。
func expect_no_airwall(phase:String,p:Vector2)->void:
	checks+=1
	if walk.allows(p):return
	if walk.at_edge(p) or walk.at_display(p) or walk.at_seat(p):return
	fail("%s 空气墙 %s 无实体解释"%[phase,str(p)])

## 在机前扫描激活点：优先最近距离，需 walkable 且 machine_at 命中本机。
func find_front(ix:int)->Vector2:
	var spec:Array=BAKE_MACHINES[ix]
	var front:Vector2=spec[3]
	var perp:=Vector2(-front.y,front.x)
	for dist in [0.8,1.0,1.2,1.5,1.8,2.1]:
		var lat:=-1.05
		while lat<=1.051:
			var p:Vector2=spec[2]+front*dist+perp*lat
			if walk.allows(p) and walk.machine_at(p)==ix:
				return p
			lat+=0.15
	return Vector2.INF

func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	print("== 开放街区实走回归 godot=",Engine.get_version_info()["string"]," ==")
	print("BASELINE walk.gd md5=",FileAccess.get_md5("res://snow_street/walk.gd"),
		" stage.gd md5=",FileAccess.get_md5("res://snow_street/stage.gd"),
		" district.scn md5=",FileAccess.get_md5("res://snow_street/district.scn"),
		" scene.json mtime=",Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(BAKE_JSON)),
		" district.scn mtime=",Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time("res://snow_street/district.scn")))
	# —— 阶段 0：district.scn 元数据与步行层探针 ——
	var district:Node=load("res://snow_street/district.scn").instantiate()
	expect(district.has_meta("paths"),"district.scn 缺少 paths 元数据")
	var paths:Array=district.get_meta("paths") if district.has_meta("paths") else []
	expect(not paths.is_empty(),"paths 元数据非空")
	print("RECT_COUNT ",paths.size())
	district.free()
	walk=Walk.new(paths)
	walk_machine_contract()
	# ——— 空气墙历史线复查（修复前 -35.94 止线应已开放；院内被挡处须有实物）———
	for probe in [[Vector2(-24.5,OLD_WALL_Z),"歇脚院旧墙线"],[Vector2(46.5,OLD_WALL_Z),"静雪院旧墙线"],
			[Vector2(-26.5,-35.2),"歇脚机前"],[Vector2(-24.5,-28.0),"歇脚后场 z-28"],
			[Vector2(46.5,-25.0),"静雪小公园 z-25"],[Vector2(-24.5,-27.6),"歇脚院北缘内"],
			[Vector2(46.5,-24.8),"静雪院北缘内"]]:
		expect(walk.allows(probe[0]),"开放点可走 %s %s"%[probe[1],str(probe[0])])
	# 院内网格采样：被挡必须有实体
	for x in [-27.3,-26.4,-25.5,-24.5,-23.5,-22.5,-21.8]:
		for z in [-35.6,-34.0,-32.0,-30.0,-28.0]:
			expect_no_airwall("歇脚院",Vector2(x,z))
	for x in [42.2,43.2,44.4,45.6,46.9,48.4,49.9,50.9]:
		for z in [-35.6,-34.0,-32.5,-30.5,-28.5,-26.5,-25.0]:
			expect_no_airwall("静雪院",Vector2(x,z))
	# 北口三组机台可站立区同样适用
	for p in [Vector2(-16.6,-56.4),Vector2(-16.9,-55.9),Vector2(-16.9,-57.196),
			Vector2(52.9,-55.9),Vector2(52.9,-54.9),Vector2(50.7,-67.4),Vector2(51.6,-67.4)]:
		expect_no_airwall("北口机台区",p)
	# ——— 纯逻辑 sim ———
	sim=Sim.new(paths)
	expect(sim.people.size()==5,"五只齐备")
	sim.choose_preset(1)
	expect(sim.valid_groups(sim.teams),"分队编组合法")
	sim.select(0)
	# —— 阶段 1：街面 (-24.5,-37) → 热饮机前 → 后场 z-28 → 返回 ——
	walk_team(Vector2(-24.5,-37),"路线A·街面起点")
	var front_a:=find_front(0)
	expect(front_a.is_finite(),"歇脚机前存在可站立激活点")
	if front_a.is_finite():
		walk_team(front_a,"路线A·热饮机前")
		expect(walk.machine_at(sim.people[0].p)==0,"热饮机前 machine_at 命中 0 实得 %d"%walk.machine_at(sim.people[0].p))
		walk_team(Vector2(-24.5,-28.0),"路线A·后场 z-28")
		expect(sim.people[0].p.y>=-28.7 and sim.people[0].p.y<=-27.3,"后场落点 z %.2f 应在 -28 一带"%sim.people[0].p.y)
		walk_team(Vector2(-24.5,-37.0),"路线A·返回街面")
		expect_followers("路线A·随行")
	# —— 阶段 2：(46.5,-37) → 静雪小公园 z-25 → 返回 ——
	walk_team(Vector2(46.5,-37.0),"路线B·静雪起点")
	walk_team(Vector2(46.5,-25.0),"路线B·小公园 z-25")
	expect(sim.people[0].p.y<=-24.3,"公园落点 z %.2f 应达 -25"%sim.people[0].p.y)
	# 公园西块（树丛/岩石/灯柱）边缘：块内不可走、块外可走
	expect(not walk.allows(Vector2(43.0,-27.0)),"公园西块内应被实体阻挡 (43,-27)")
	expect(walk.allows(Vector2(46.0,-27.0)),"公园中带应可走 (46,-27)")
	expect(not walk.allows(Vector2(41.6,-30.0)),"公园西围栏外不可走 (41.6,-30)")
	expect(not walk.allows(Vector2(51.4,-25.0)),"公园东围栏外不可走 (51.4,-25)")
	walk_team(Vector2(46.5,-37.0),"路线B·返回街面")
	expect_followers("路线B·随行")
	# —— 阶段 3：11 台机器逐台实走到机前并购买 ——
	machine_tour()
	# —— 阶段 4：北口高架——实走两个 POI 并采样高架步道边缘 ——
	north_elevated_walk()
	# —— 阶段 5：街面电车 Tram 一整圈 ——
	street_tram_loop()
	# —— 阶段 6：北口高架电车 TramNorth 一整圈 ——
	north_tram_loop()
	print("SUMMARY checks=",checks," errors=",errors)
	quit(1 if errors>0 else 0)

## 带队实走到目标（order 失败会给出提示语，未入队即失败）。
func walk_team(goal:Vector2,phase:String)->void:
	sim.cancel()
	sim.order(0,goal,phase)
	if sim.people[sim.selected].tasks.is_empty():
		if sim.people[sim.selected].p.distance_to(goal)>.6:
			expect(false,"%s 未入队：%s"%[phase,sim.message])
			return
	run_frames(phase,goal)
	expect_followers(phase)

## 逐台机器：坐标对照 → 锚点可走 → 实走到机前 → machine_at 命中 → 真实购买。
func machine_tour()->void:
	var money0:int=sim.bag.money
	for ix in BAKE_MACHINES.size():
		var spec:Array=BAKE_MACHINES[ix]
		var name:String=spec[0]
		var bake_pos:Vector2=spec[2]
		# 坐标对照：被测实现 MACHINES 必须与独立烘焙模型一致（允许 11 台以上，但不允许缺这 11 台）
		var found:=-1
		for j in Walk.MACHINES.size():
			if Walk.MACHINES[j].distance_to(bake_pos)<.02:
				found=j
				break
		expect(found>=0,"机器%s 对照 walk.gd MACHINES 缺失或偏移 %.2f,%.2f"%[name,bake_pos.x,bake_pos.y])
		if found>=0:
			checks+=1
			if Walk.FRONTS[found]!=spec[3]:
				fail("机器%s FRONTS 朝向 烘焙=%s 实现=%s"%[name,spec[3],Walk.FRONTS[found]])
		# 锚点可走并实走到锚点
		expect(walk.allows(spec[4]),"机器%s 公共路锚点可走 %s"%[name,str(spec[4])])
		walk_team(spec[4],"机器%s·锚点"%name)
		# 实走到机前激活点
		var front:=find_front(ix)
		expect(front.is_finite(),"机器%s 存在可站立激活点（从 %s 侧）"%[name,spec[3]])
		if not front.is_finite():continue
		walk_team(front,"机器%s·机前"%name)
		var got:int=walk.machine_at(sim.people[sim.selected].p)
		expect(got==ix or (found>=0 and got==found),"机器%s 机前 machine_at 应命中本机 实得 %d @%s"%[name,got,str(sim.people[sim.selected].p)])
		# 真实购买：扣款并入包
		var money1:int=sim.bag.money
		var ok:bool=sim.bag.buy(sim.selected,"橘子汽水","自动贩卖机")
		expect(ok,"机器%s 购买橘子汽水 失败：%s"%[name,sim.bag.error])
		if ok:
			checks+=1
			if sim.bag.money!=money1-5:
				fail("机器%s 扣款异常 %d→%d"%[name,money1,sim.bag.money])
			var got_items:Dictionary=sim.bag.items(sim.selected)
			expect(got_items.get("橘子汽水",0)>=1,"机器%s 随身包应有橘子汽水 %s"%[name,str(got_items)])
		# 机前负例：不在激活区时 machine_at 不命中
		var away:Vector2=spec[2]+spec[3]*3.4
		if walk.allows(away):
			expect(walk.machine_at(away)<0,"机器%s 距机身 3.4 米不应命中 @%s"%[name,str(away)])
		expect_followers("机器%s·随行"%name)
	# 货道负例与全部购买汇总
	var bad:bool=sim.bag.buy(sim.selected,"雪碧","自动贩卖机")
	expect(not bad,"贩卖机不出售未上架商品")
	expect(sim.bag.error.contains("不出售"),"未上架商品提示语 实得「%s」"%sim.bag.error)
	expect(sim.bag.money==money0-5*BAKE_MACHINES.size(),
		"逐台购买合计扣款 %d→%d 期望 %d"%[money0,sim.bag.money,money0-5*BAKE_MACHINES.size()])
	note("MACHINE_MONEY %d→%d"%[money0,sim.bag.money])

## F 接线与货道的静态核对（运行时证据之外的接线检查）。
func walk_machine_contract()->void:
	expect(Walk.MACHINES.size()==BAKE_MACHINES.size(),
		"walk.gd MACHINES 台数 %d 应与烘焙模型 %d 一致"%[Walk.MACHINES.size(),BAKE_MACHINES.size()])
	expect(Walk.FRONTS.size()==Walk.MACHINES.size(),"FRONTS 与 MACHINES 等长")
	# machine_at 几何：正面 0.68~2.32 米内命中，背面不命中
	var m0:Vector2=BAKE_MACHINES[0][2]
	expect(walk.machine_at(m0+BAKE_MACHINES[0][3]*1.0)==0,"machine_at 正面 1 米命中")
	expect(walk.machine_at(m0-BAKE_MACHINES[0][3]*1.0)<0,"machine_at 背面 1 米不命中")
	expect(walk.machine_at(m0+BAKE_MACHINES[0][3]*3.0)<0,"machine_at 正面 3 米不命中")
	var life_text:=_read_text("res://snow_street/life.gd")
	expect(life_text.contains("machine_at(a.p)>=0"),"life.gd interact 已接 machine_at")
	expect(life_text.contains("自动贩卖机"),"life.gd F 打开「自动贩卖机」采买页")
	var menu_text:=_read_text("res://snow_street/life_menu.gd")
	expect(menu_text.contains("F 选饮料"),"life_menu.gd 有「F 选饮料」提示")
	var catalog_text:=_read_text("res://snow_street/shop_catalog.gd")
	expect(catalog_text.contains("橘子汽水"),"shop_catalog 贩卖机货道含橘子汽水")

func _read_text(path:String)->String:
	var f:=FileAccess.open(path,FileAccess.READ)
	return f.get_as_text() if f else ""

## 北口高架：实走 高架电车 / 桥北看台，采样高架步道与北口路边缘。
func north_elevated_walk()->void:
	walk_team(Vector2(-12.0,-41.0),"北口·后巷路")
	sim.visit("高架电车")
	run_frames("北口·高架电车",Vector2(38.5,-56.0))
	expect_followers("北口·高架电车随行")
	# 高架下步道 [36.7,-67.96,40.3,-56] 东西边缘外不可走
	expect(not walk.allows(Vector2(36.3,-62.0)),"高架步道西缘外不可走 (36.3,-62)")
	expect(not walk.allows(Vector2(40.7,-62.0)),"高架步道东缘外不可走 (40.7,-62)")
	expect(walk.allows(Vector2(38.5,-62.0)),"高架步道中线可走 (38.5,-62)")
	sim.visit("桥北看台")
	run_frames("北口·桥北看台",Vector2(38.5,-67.63),.8)
	expect_followers("北口·桥北看台随行")
	# 北口路面带 -58.54/-65.46 边界：带外更北处不可走（桥北平台除外）
	expect(not walk.allows(Vector2(38.5,-69.6)),"桥北平台以北不可走 (38.5,-69.6)")
	expect(walk.allows(Vector2(38.5,-66.0)),"北口平台带内可走 (38.5,-66)")
	# 从看台原路返回街面（连续往返）
	walk_team(Vector2(38.5,-56.0),"北口·返回高架电车")
	walk_team(Vector2(-12.0,-41.0),"北口·返回后巷路")

## 街面电车 Tram 一整圈：公式从 stage.gd 自动读取；隧道按复测要求改为「分段拱顶+两侧内壁
## 连续覆盖」实测（scene.json），换圈两端整列包络整段入洞，车身不得穿墙，步行巷清洁。
func street_tram_loop()->void:
	var text:=_read_text("res://snow_street/stage.gd")
	var regex:=RegEx.new()
	regex.compile("tram\\.position\\.x=([0-9.]+)\\+fposmod\\(clock\\*([0-9.]+)\\+([0-9.]+),([0-9.]+)\\)")
	var rx:=regex.search(text)
	expect(rx!=null,"stage.gd 电车公式可解析（若改公式请同步本回归）")
	if rx==null:return
	var base:float=float(rx.get_string(1))
	var speed:float=float(rx.get_string(2))
	var phase:float=float(rx.get_string(3))
	var span:float=float(rx.get_string(4))
	note("TRAM_FORMULA base=%s speed=%s phase=%s span=%s"%[rx.get_string(1),rx.get_string(2),rx.get_string(3),rx.get_string(4)])
	var dt:=1.0/60.0
	var frames:=int(ceil(span/speed/dt))+2
	var prev_x:=-1e9
	var wrap_at:=0.0
	var wraps:=0
	for n in frames:
		var x:float=base+fposmod(float(n)*dt*speed+phase,span)
		if prev_x>-1e8:
			var jump:float=absf(x-prev_x)
			checks+=1
			if jump>speed*dt*1.5:
				wraps+=1
				wrap_at=prev_x
				if jump<span*0.5:
					fail("电车可见段回退 %.2f 米 %f→%f 疑似可视瞬现"%[jump,prev_x,x])
			elif jump>speed*dt*1.05:
				fail("电车速度异常 %.3f 米/帧"%jump)
		prev_x=x
	expect(wraps==1,"电车一整圈恰好一次包裹 实得 %d"%wraps)
	if not load_bake():return
	measure_tram()
	# —— 隧道结构：沿 x 逐点实测 拱顶/山体在上 + 北壁 + 南壁 的连续覆盖 ——
	var boxes:=collect_track_boxes(base,span)
	var intervals:=tunnel_intervals(base,span,boxes)
	var parts:=PackedStringArray()
	for it in intervals:
		parts.append("[%.2f, %.2f]"%[it.x,it.y])
	note("TUNNEL_INTERVALS "+" ".join(parts))
	# 换圈两端整列包络（生成端 x=base，卸载端 x=wrap_at），须整段落在同一覆盖段内
	var spawn_lo:float=base+tram_tail-0.1
	var spawn_hi:float=base+tram_nose+0.1
	var despawn_lo:float=wrap_at+tram_tail-0.1
	var despawn_hi:float=wrap_at+tram_nose+0.1
	note("TRAM_WRAP despawn_x=%.2f spawn_x=%.2f 生成端包络[%.2f,%.2f] 卸载端包络[%.2f,%.2f]"%[wrap_at,base,spawn_lo,spawn_hi,despawn_lo,despawn_hi])
	expect(span_in_intervals(spawn_lo,spawn_hi,intervals),
		"生成端整列包络 [%.2f,%.2f] 应整段处于拱顶+双侧内壁覆盖段（整列进洞）"%[spawn_lo,spawn_hi])
	expect(span_in_intervals(despawn_lo,despawn_hi,intervals),
		"卸载端整列包络 [%.2f,%.2f] 应整段处于拱顶+双侧内壁覆盖段（整列进洞）"%[despawn_lo,despawn_hi])
	# —— 车身不得穿墙：按派单契约车底 y2.60 为净空面（道床/轨件 y顶≤2.60 不算侵入），
	# 扫过区 x 覆盖整圈包络（前后各留 0.15 运动余量），y/z 用车身带并要求严格相交 ——
	var swept_lo_x:float=base+tram_tail-0.15
	var swept_hi_x:float=base+span+tram_nose+0.15
	var clips:=0
	for b in boxes:
		if b.end.x<=swept_lo_x or b.position.x>=swept_hi_x:continue
		if b.end.y<=TRAM_BOTTOM_CONTRACT or b.position.y>=tram_y1:continue
		if b.end.z<=tram_z0 or b.position.z>=tram_z1:continue
		clips+=1
		fail("车身穿墙 盒 x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f] 侵入车身带"%[b.position.x,b.end.x,b.position.y,b.end.y,b.position.z,b.end.z])
	expect(clips==0,"电车扫过区零穿墙 实得 %d"%clips)
	# —— 步行巷 x49..53 z-9..0 清洁：不应有落到行走高度（y<2.2）的山脚/轨道；
	# 只计入向巷内侵入 ≥0.15 米的盒（边界灯柱、悬挑顶棚不算）——
	var lane_hits:=0
	for b in boxes:
		if b.end.y<=0.35 or b.position.y>=2.2:continue
		if b.position.x>=LANE_RECT.end.x-0.15 or b.end.x<=LANE_RECT.position.x+0.15:continue
		if b.position.z>=LANE_RECT.end.y-0.15 or b.end.z<=LANE_RECT.position.y+0.15:continue
		lane_hits+=1
		fail("步行巷残留 山脚/轨道 盒 x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f]"%[b.position.x,b.end.x,b.position.y,b.end.y,b.position.z,b.end.z])
	expect(lane_hits==0,"步行巷 x49..53 z-9..0 应无山脚/轨道结构 实得 %d"%lane_hits)
	for x in [49.8,50.8,51.8,52.7]:
		for z in [-8.5,-6.5,-4.5,-2.5,-0.7]:
			expect(walk.allows(Vector2(x,z)),"步行巷可走 (%.1f,%.1f)"%[x,z])

## 读取 scene.json（独立对照数据源，验证缓存；与 district.scn 是否同炉由 BASELINE 的 mtime 人工核对）。
func load_bake()->bool:
	# 必需输入：缺失或解析失败都如实失败（退出 1），不降级未测、不冒充通过。
	if not FileAccess.file_exists(BAKE_JSON):
		fail("scene.json 验证缓存不存在，请由主会话跑 tools/build_snow_street.ps1 -Geometry 重新生成（不重写正式场景）")
		return false
	bake=JSON.parse_string(FileAccess.get_file_as_string(BAKE_JSON))
	if bake==null or not bake.has("layers"):
		fail("scene.json 解析失败")
		return false
	return true

## 从 Tram 层实测车身包络（含 ry/rx 旋转展开）；组原点取 pack_snow_street.gd 的 (72,0,-4)。
func measure_tram()->void:
	var pack_path:=ProjectSettings.globalize_path("res://").path_join("../tools/pack_snow_street.gd")
	var pack_text:=""
	var pf:=FileAccess.open(pack_path,FileAccess.READ)
	if pf:pack_text=pf.get_as_text()
	expect(pack_text.contains("Vector3(72,0,-4)"),"pack_snow_street.gd Tram 组原点应为 (72,0,-4)（改原点请同步本回归）")
	var origin_x:=72.0
	var tram:Array=bake.get("layers",{}).get("Tram",[])
	expect(not tram.is_empty(),"scene.json 有 Tram 层")
	var x0:=1e9
	var x1:=-1e9
	var yy0:=1e9
	var yy1:=-1e9
	var zz0:=1e9
	var zz1:=-1e9
	for row in tram:
		var b:=box_aabb(row)
		x0=minf(x0,b.position.x)
		x1=maxf(x1,b.end.x)
		yy0=minf(yy0,b.position.y)
		yy1=maxf(yy1,b.end.y)
		zz0=minf(zz0,b.position.z)
		zz1=maxf(zz1,b.end.z)
	tram_tail=x0-origin_x
	tram_nose=x1-origin_x
	tram_y0=yy0
	tram_y1=yy1
	tram_z0=zz0
	tram_z1=zz1
	print("TRAM_ENV 尾%.2f 鼻%.2f 车底%.2f 车顶%.2f z[%.2f,%.2f]"%[tram_tail,tram_nose,tram_y0,tram_y1,tram_z0,tram_z1])
	expect(absf(tram_y0-TRAM_BOTTOM_CONTRACT)<0.05,
		"车底 y %.2f 与派单契约 %.2f 一致"%[tram_y0,TRAM_BOTTOM_CONTRACT])

## 烘焙盒 → 含 ry/rx 旋转展开的包围盒。
func box_aabb(row:Array)->AABB:
	var pos:=Vector3(float(row[1]),float(row[2]),float(row[3]))
	var basis:=Basis(Vector3.UP,float(row[11]))*Basis(Vector3.RIGHT,float(row[12]))
	var half:=Vector3(float(row[4]),float(row[5]),float(row[6]))*.5
	var aabb:=AABB(pos,Vector3.ZERO)
	for cx in [-1.0,1.0]:
		for cy in [-1.0,1.0]:
			for cz in [-1.0,1.0]:
				aabb=aabb.expand(pos+basis*(half*Vector3(cx,cy,cz)))
	return aabb

## 收集轨道与步行巷一带的结构盒（排除电车自身与动态角色/车辆层）。
func collect_track_boxes(base:float,span:float)->Array:
	var out:=[]
	var x_min:float=base-15.0
	var x_max:float=base+span+7.0
	var layers:Dictionary=bake.get("layers",{})
	for label in layers:
		var L:=str(label)
		if L=="Tram" or L.begins_with("Friend") or L.begins_with("Car"):continue
		for row in layers[label]:
			var b:=box_aabb(row)
			if b.end.x<x_min or b.position.x>x_max:continue
			if b.end.z<-11.0 or b.position.z>3.0:continue
			out.append(b)
	bake={}
	print("TRACK_BOXES ",out.size())
	return out

## 覆盖判定：x 采样点上同时有 上方顶（y底≥车顶+0.15、z 覆盖轨道中线带 [-4.4,-3.6]）、
## 北壁（z∈[-6,-5] 且不侵车身 z 带）、南壁（z∈[-3,-2] 且不侵车身 z 带），壁面需贴车身高度。
## 相邻覆盖点间隙 ≤0.3 米视为连续，合并为覆盖段返回。
func tunnel_intervals(base:float,span:float,boxes:Array)->PackedVector2Array:
	var step:=0.25
	var x_start:float=base-13.0
	var x_end:float=base+span+5.0
	var n:=int(ceil((x_end-x_start)/step))
	var covered:=PackedByteArray()
	covered.resize(n+1)
	for i in n+1:
		var px:float=x_start+step*i
		var roof:=false
		var north:=false
		var south:=false
		for b in boxes:
			if b.position.x>px or b.end.x<px:continue
			if not roof and b.position.y>=tram_y1+0.15 and b.position.z<=-3.6 and b.end.z>=-4.4:
				roof=true
			if not north and b.end.z<=tram_z0+0.001 and b.end.z>=-6.0 and b.position.z<=-5.0 \
					and b.position.y<=tram_y1 and b.end.y>=tram_y0:
				north=true
			if not south and b.position.z>=tram_z1-0.001 and b.position.z<=-2.0 and b.end.z>=-3.0 \
					and b.position.y<=tram_y1 and b.end.y>=tram_y0:
				south=true
			if roof and north and south:break
		covered[i]=1 if (roof and north and south) else 0
	var intervals:=PackedVector2Array()
	var start:=-1.0
	var last_x:=-1e9
	for i in covered.size():
		var px:float=x_start+step*i
		if covered[i]==1:
			if start<0:start=px
			last_x=px
		elif start>=0:
			if px-last_x>0.3:
				if last_x-start>=0.15:intervals.append(Vector2(start,last_x))
				start=-1.0
	if start>=0 and last_x-start>=0.15:intervals.append(Vector2(start,last_x))
	return intervals

## [lo,hi] 是否整段落在同一覆盖段内。
func span_in_intervals(lo:float,hi:float,intervals:PackedVector2Array)->bool:
	for it in intervals:
		if it.x<=lo and it.y>=hi:return true
	return false
## 北口高架电车一整圈：8 节编组，s 包裹必须发生在隐藏段，可视段连续。
func north_tram_loop()->void:
	var text:=_read_text("res://snow_street/stage.gd")
	var ok:=true
	for token in ["clock*8.6+","286.)-133.","11.96","60.-2.13*sign_x","s> -89. and s<106.","8.832"]:
		checks+=1
		if not text.contains(token):
			fail("stage.gd 高架公式缺结构片段「%s」（若改公式请同步本回归）"%token)
			ok=false
	if not ok:return
	var dt:=1.0/30.0
	var total:=286.0/8.6
	var frames:=int(ceil(total/dt))
	var prev_pos:=[]
	var prev_s:=[]
	for i in 8:
		prev_pos.append(Vector3.INF)
		prev_s.append(1e9)
	var teleports:=0
	for n in frames+1:
		var clock:float=float(n)*dt
		for i in 8:
			var sign_x:float=1.0 if i<4 else -1.0
			var radius:float=60.0-2.13*sign_x
			var head:float=fposmod(clock*8.6+(103.0 if i<4 else 47.0),286.0)-133.0
			var s:float=(head-11.96*float(i%4))*sign_x
			var a:float=minf(s/radius,0.0)
			var pos:Vector3=Vector3(21.0+radius*sin(a)+maxf(0.0,s),8.832,-122.0+radius*cos(a))
			var vis:bool=s>-89.0 and s<106.0
			if n>0:
				if vis and prev_pos[i]!=Vector3.INF:
					var d:float=Vector2(pos.x,pos.z).distance_to(Vector2(prev_pos[i].x,prev_pos[i].z))
					checks+=1
					if d>15.0*dt:
						teleports+=1
						if teleports<=10:
							fail("高架第%d节 可视段瞬移 %.2f 米 %s→%s"%[i,d,str(prev_pos[i]),str(pos)])
				if absf(s-prev_s[i])>100.0:
					checks+=1
					if vis:
						fail("高架第%d节 s 包裹发生在可视段 s=%.1f"%[i,s])
				# 同向编组间距（仅告警，不判失败）
				if vis and i>0 and ((i-1)<4)==(i<4) and prev_pos[i-1]!=Vector3.INF:
					var gap:float=Vector2(pos.x,pos.z).distance_to(Vector2(prev_pos[i-1].x,prev_pos[i-1].z))
					if n==frames and gap<10.0:
						note("TRAMNORTH_GAP 第%d-%d节 间距 %.2f 米（期望约 11.96）"%[i-1,i,gap])
			prev_pos[i]=pos
			prev_s[i]=s
	expect(teleports==0,"高架可视段零瞬移 实得 %d"%teleports)
	note("TRAMNORTH_FRAMES %d cars=8 loop=%.2fs"%[frames,total])
