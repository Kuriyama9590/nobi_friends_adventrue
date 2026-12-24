extends SceneTree
## 圣诞小屋上下楼专项独立无头回归（独立测试 GLM-5.3 Flash；只写本脚本与 stairGLM/ 自测输出，不改产品代码）。
## 派单验收点：以真实 life.tscn 和导航实走 2F↔1F 两方向，不跳过步行；核五只均有楼梯过程、上下与落地、
## 主控与跟随时踏板网格（折返梯所在的一楼 Lounge）可见、脚面对踏板中心高度偏差、目的层（1F 壁炉 / 2F 卧室、游戏室）可用。
## 楼梯几何判定不抄产品常量：直接采样 rooms.scn 里 Lounge/Upper 的实测三角面，取踏板中心处的表面高度做基准。
##
## 复跑（仓库根目录 PowerShell，纯后台无头静音；APPDATA 指向本单隔离目录，不读写玩家进度、不联网）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/evening23/deer24/stairGLM/appdata' | Out-Null
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/evening23/deer24/stairGLM/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_home_stairs.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/deer24/stairGLM').Path 'run.log')
## 退出码：0=全部通过；1=存在失败。唯一落盘：stairGLM/report.txt 与引擎日志 run.log。

const Sim=preload("res://snow_street/life_state.gd")
const Routes=preload("res://snow_street/tale_routes.gd")
const OUT_DIR:="res://builds/verify/evening23/deer24/stairGLM"
const REPORT:=OUT_DIR+"/report.txt"
const CAP:=6000
const STALL:=300
## 一户建折返梯原稿几何（docs/圣诞小屋/一户建.js livingRoom 155-162）：踏板中心 z=9.785+i*.285，
## 盒深 .286、级距 .285，鼻沿顶面与踏面同高、向低处挑出 .19；两段分别在 x=17 与 x=19。
## 中心判定不用最近一帧（60fps 相邻采样 z 差约 .09 米，相位误差会随帧率漂移，接缝宽容还可能
## 取到相邻木条）：取包围几何中心的前后连续实走样本（同只同侧相邻帧、z 真实穿越）按 z 线性插值，
## 禁止无样本外推；TREAD 行同时保留最近帧 z 距离与插值中心误差供复核。判定以实测 baked 网格为准。
const TREAD0:=9.785
const TREAD_D:=.285
const TREAD_N:=9
const CENTER_TOL:=.06
const SINK_TOL:=.12
const FLOAT_TOL:=.25
const PLATFORM_Z:=12.19

var checks:=0
var errors:=0
var lines:=PackedStringArray()
var game:Node
var sim
var art
var lounge:Node3D
var upper:Node3D
var frames:=0
var _tris:=[]
var _cells:={}
var _flat_err:=0.
var _vis_bad:=0
var _upper_bad:=0
var _stair_bad:=0
var _monotone_bad:=0
var _gaps:=0
var _first_vis:=""
var _first_upper:=""

func _initialize()->void:
	_run.call_deferred()

func expect(cond:bool,label:String)->bool:
	checks+=1
	if not cond:
		errors+=1
		if errors<=400:
			var msg:String="FAIL "+label
			print(msg)
			lines.append(msg)
	return cond

func section(t:String)->void:
	var msg:String="== "+t+" =="
	print(msg)
	lines.append(msg)

func note(t:String)->void:
	print(t)
	lines.append(t)

func _run()->void:
	Engine.max_fps=60
	expect(DisplayServer.get_name()=="headless","必须无头运行")
	expect(AudioServer.get_driver_name()=="Dummy","必须 Dummy 音频")
	var appdata:=OS.get_environment("APPDATA")
	expect(appdata.contains("stairGLM"),"APPDATA 指向本单隔离目录（实际 %s）"%appdata)
	var made:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	expect(made==OK,"产物目录就绪 "+OUT_DIR)
	section("加载真实 life.tscn")
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	for n in 6:await process_frame
	sim=game.sim
	art=game.art
	if not expect(sim!=null and art!=null,"life 场景就绪（sim/art 可用）"):
		_finish()
		return
	lounge=art.rooms.get_node_or_null("Lounge")
	upper=art.rooms.get_node_or_null("Upper")
	expect(lounge!=null,"rooms 有 Lounge（折返梯踏板所在网格）")
	expect(upper!=null,"rooms 有 Upper（二楼地面网格）")
	if lounge==null or upper==null:
		_finish()
		return
	section("实测网格采样")
	_collect(art.rooms)
	expect(_tris.size()>500,"Lounge/Upper 三角面采样充足（%d 面）"%_tris.size())
	var mnx:=Vector2(INF,INF)
	var mxx:=Vector2(-INF,-INF)
	var mny:=INF
	var mxy:=-INF
	for t in _tris:
		for p in [t[0],t[1],t[2]]:
			mnx=Vector2(minf(mnx.x,p.x),minf(mnx.y,p.y))
			mxx=Vector2(maxf(mxx.x,p.x),maxf(mxx.y,p.y))
			mny=minf(mny,t[3])
			mxy=maxf(mxy,t[3])
	note("MESH 采样面=%d XZ范围=%s..%s y=%.2f..%.2f"%[_tris.size(),str(mnx),str(mxx),mny,mxy])
	_reference()
	section("圣诞早晨 2F 起点（卧室床尾一排 = 早上 quilt 点位）")
	sim.month=12
	sim.date=25
	sim.minutes=8.*60.+6.
	var quilt:Array=Routes.POS["quilt"]
	expect(quilt[0]==2,"早上点位在二楼")
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=2
		a.p=Vector2(quilt[2][i][0],quilt[2][i][1])
		a.face=PI
		if expect(sim.nav.allows(2,a.p),"2F 起点第%d只可走 %s"%[i,str(a.p)]):
			expect(not sim.nav.solve(2,a.p,Sim.Plan.door(2,2)).is_empty(),"2F 起点第%d只可走到楼梯口"%i)
		expect(absf(sim.at(i).y-4.10)<.001,"2F 起点第%d只贴地 %.3f"%[i,sim.at(i).y])
	await process_frame
	await process_frame
	expect(art.rooms.visible,"进屋后 rooms 可见")
	expect(lounge.visible,"二楼时踏板网格 Lounge 可见（症状：被隐藏会悬空）")
	expect(upper.visible,"二楼时地面 Upper 可见")
	await _follow_leg()
	section("下楼实走：2F 卧室 → 1F 壁炉（主控 Nobi，五人同行）")
	var hearth:Array=Routes.POS["hearth"]
	expect(hearth[0]==1,"壁炉点位在一楼")
	sim.select(0)
	sim.order(1,Vector2(hearth[2][0][0],hearth[2][0][1]),"围炉看火",false,"围炉","",0.)
	var goals:=[]
	for i in 5:
		expect(sim.people[i].tasks.size()==1,"下楼第%d只领到同行任务"%i)
		goals.append(sim.people[i].tasks[0]["goal"] if sim.people[i].tasks.size() else Vector2.INF)
	var down:=await _walk("下楼")
	_analyze_walk("下楼",down,2)
	_tread_table("下楼",down)
	_arrival("下楼·壁炉",goals,1)
	section("上楼实走：1F 壁炉 → 2F 卧室（主控换成 Banban，五人同行）")
	sim.select(3)
	expect(sim.selected==3,"主控切换为第3只")
	sim.visit("卧室")
	var goals_up:=[]
	for i in 5:
		expect(sim.people[i].tasks.size()==1,"上楼第%d只领到同行任务"%i)
		goals_up.append(sim.people[i].tasks[0]["goal"] if sim.people[i].tasks.size() else Vector2.INF)
	var up:=await _walk("上楼")
	_analyze_walk("上楼",up,1)
	_tread_table("上楼",up)
	_arrival("上楼·卧室",goals_up,2)
	section("目的层可用：2F 再走一段到游戏室（整层生活动线）")
	sim.visit("游戏室")
	var goals_room:=[]
	for i in 5:goals_room.append(sim.people[i].tasks[0]["goal"] if sim.people[i].tasks.size() else Vector2.INF)
	await _walk("2F·游戏室",false)
	_arrival("2F·游戏室",goals_room,2)
	_floor_gaps()
	section("覆盖说明与未测项")
	for t in [
		"无头环境不渲染像素：踏板/地面「可见」以 Lounge、Upper 的 visible 标志与可见性计数为准，像素级遮挡未测（隔离桌面实景不在本单）。",
		"模型脚底蒙皮与踏板的最终观感未测；已核模型逐帧跟随 sim.at（漂移见 MODEL 行）与 sim 高度对实测踏板面的偏差。",
		"输入跟随（follow）只在 2F 平地验证；楼梯过程按产品机制全部走任务驱动 advance（主控持方向键时不触发楼梯），故楼梯段无单独的 follow 分支。",
		"电玩城折返梯（STAIRS_ARCADE）不在本单范围。",
		"rooms.scn 实例摆放 headless 下 get_instance_transform 不回读（恒为单位），实测改从 MultiMesh CPU 缓冲 get_buffer() 按每实例基与原点重建立方体面，覆盖全部 rooms 网格与实例（含家具层，踏板中心取样窗口已限制在脚点邻域）。",
		"FLOOR 抽查取与产品地面最接近的覆盖面，避免点位上方家具顶面干扰；楼梯段支撑面取脚点下方 0.25 米窗内最高面。",
		"踏板中心用包围中心的前后连续实走样本按 z 线性插值（真实穿越、禁止外推），不受帧率与采样相位影响；每级最近帧 z 距离随 TREAD 行输出供复核。",
	]:
		note("· "+t)
	_finish()

## —— 网格采样：收集 rooms 下全部三角面（世界坐标），Mesh 与 MultiMesh 实例都收，按 1 米格子建索引 ——
## headless 的 RenderingServer 不回读实例数据（get_instance_transform 恒为单位），但 MultiMesh 的 CPU 缓冲
## 仍可读：每实例 12 个变换浮点（基三列各带自身原点分量）+ 4 个自定义浮点（着色器颜色），据此生成立方体面。
func _collect(node:Node)->void:
	if node is MultiMeshInstance3D:
		var mm:MultiMesh=node.multimesh
		if mm and mm.mesh and mm.instance_count>0:
			var buf:=mm.get_buffer()
			var stride:=buf.size()/mm.instance_count
			if stride>=12:
				var xf0:Transform3D=node.global_transform
				for inst in mm.instance_count:
					var base:=inst*stride
					var O:=Vector3(buf[base+3],buf[base+7],buf[base+11])
					# 缓冲按 3×4 逐行写入，基向量是列。
					var A:=Vector3(buf[base],buf[base+4],buf[base+8])*.5
					var B:=Vector3(buf[base+1],buf[base+5],buf[base+9])*.5
					var C:=Vector3(buf[base+2],buf[base+6],buf[base+10])*.5
					var corners:=[]
					for m in 8:
						corners.append(O+(A if m&1 else -A)+(B if m&2 else -B)+(C if m&4 else -C))
					for quad in [[0,4,6,2],[1,3,7,5],[0,1,5,4],[2,6,7,3],[0,2,3,1],[4,5,7,6]]:
						_add(xf0*corners[quad[0]],xf0*corners[quad[1]],xf0*corners[quad[2]])
						_add(xf0*corners[quad[0]],xf0*corners[quad[2]],xf0*corners[quad[3]])
	if node is MeshInstance3D and node.mesh:
		var xf:Transform3D=node.global_transform
		for s in node.mesh.get_surface_count():
			var pack:Array=node.mesh.surface_get_arrays(s)
			if pack.size()<=Mesh.ARRAY_VERTEX:continue
			var verts:PackedVector3Array=pack[Mesh.ARRAY_VERTEX]
			if verts.is_empty():continue
			var idx:Variant=pack[Mesh.ARRAY_INDEX]
			if idx==null:
				var vi:=0
				while vi+2<verts.size():
					_add(xf*verts[vi],xf*verts[vi+1],xf*verts[vi+2])
					vi+=3
			else:
				var ids:PackedInt32Array=idx
				for t in range(0,ids.size()-2,3):
					_add(xf*verts[ids[t]],xf*verts[ids[t+1]],xf*verts[ids[t+2]])
	for child in node.get_children():
		_collect(child)

func _add(a:Vector3,b:Vector3,c:Vector3)->void:
	var top:=maxf(a.y,maxf(b.y,c.y))
	var pa:=Vector2(a.x,a.z)
	var pb:=Vector2(b.x,b.z)
	var pc:=Vector2(c.x,c.z)
	var mnx:=minf(pa.x,minf(pb.x,pc.x))
	var mxx:=maxf(pa.x,maxf(pb.x,pc.x))
	var mnz:=minf(pa.y,minf(pb.y,pc.y))
	var mxz:=maxf(pa.y,maxf(pb.y,pc.y))
	# 竖直侧面投到 XZ 是线段。把它当三角形会把线段延长线也算进来，
	# 例如 x=18.03 正对最末一级的侧面，z=12.70 其实已在平台上。
	if absf(_crossv(pb-pa,pc-pa))<1e-9:return
	var tri:=[pa,pb,pc,top]
	_tris.append(tri)
	for cx in range(int(floor(mnx)),int(floor(mxx))+1):
		for cz in range(int(floor(mnz)),int(floor(mxz))+1):
			var k:=Vector2i(cx,cz)
			if not _cells.has(k):_cells[k]=[]
			_cells[k].append(tri)

func _crossv(v:Vector2,w:Vector2)->float:
	return v.x*w.y-v.y*w.x

func _inside(t:Array,p:Vector2)->bool:
	var s1:=_crossv(t[1]-t[0],p-t[0])
	var s2:=_crossv(t[2]-t[1],p-t[1])
	var s3:=_crossv(t[0]-t[2],p-t[2])
	if (s1<0. or s2<0. or s3<0.) and (s1>0. or s2>0. or s3>0.):
		for seg in [[t[0],t[1]],[t[1],t[2]],[t[2],t[0]]]:
			var ab:Vector2=seg[1]-seg[0]
			var u:float=clampf((p-seg[0]).dot(ab)/maxf(ab.length_squared(),1e-9),0.,1.)
			if p.distance_to(seg[0]+ab*u)<=.03:return true
		return false
	return true

## 柱面 (x,z) 上不超过 ymax 的最高表面（无覆盖返回 NAN）
func _surf(x:float,z:float,ymax:float)->float:
	var best:=NAN
	var cx:=int(floor(x))
	var cz:=int(floor(z))
	for dx in [-1,0,1]:
		for dz in [-1,0,1]:
			var k:=Vector2i(cx+dx,cz+dz)
			if not _cells.has(k):continue
			for t in _cells[k]:
				if t[3]>ymax:continue
				if not _inside(t,Vector2(x,z)):continue
				if is_nan(best) or t[3]>best:best=t[3]
	return best

## —— 基准：踏板中心、平台、门口与主要站位处的实测表面 ——
var refs:= {}
func _reference()->void:
	for flight in [[0,17.],[1,19.]]:
		for i in TREAD_N:
			# 9.785+i*.285 为每级中心；首级中心 9.785、末级中心 12.065，均不与平台(z≥12.19)重叠
			var zc:=TREAD0+i*TREAD_D
			var top:float=_surf(flight[1],zc,4.35)
			refs["k%d-%d"%[flight[0],i]]=[zc,top]
	var plat:float=_surf(18.,13.09,2.8)
	refs["plat"]=[13.09,plat]
	for edge in [17.97,18.03]:
		expect(is_equal_approx(_surf(edge,12.7,2.5),plat),"平台折返处 x=%.2f 不命中远处踏板侧面的延长线"%edge)
	refs["door2"]=[8.85,_surf(18.8,8.85,4.35)]
	refs["door1"]=[8.85,_surf(17.,8.85,1.2)]
	# 最下层踏步鼻沿：中心 9.785-.19=9.595，顶面应与首级踏面同高
	refs["nose0"]=[9.595,_surf(17.,9.595,1.0)]
	for kv in refs:
		var v:Array=refs[kv]
		note("REF %s z=%.3f 表面=%s"%[kv,v[0],("NAN" if is_nan(v[1]) else "%.3f"%v[1])])
		if is_nan(v[1]):_gaps+=1
	expect(_gaps==0,"基准采样无空洞（空洞 %d）"%_gaps)

## —— 真实按键跟随段：主控持 S 向楼梯口方向走，队友以 follow 跟随 ——
func _follow_leg()->void:
	section("跟随段（主控真实输入 S，2F 平地，队友 follow）")
	var start:=[]
	for i in 5:start.append(sim.people[i].p)
	game._unhandled_input(_key(KEY_S,true))
	for n in 40:
		await process_frame
		frames+=1
		_vis_checks()
		for i in 5:
			var a:Dictionary=sim.people[i]
			if a.stair<0.:_flat_err=maxf(_flat_err,absf(sim.at(i).y-sim.nav.ground(a.zone,a.p)))
	game._unhandled_input(_key(KEY_S,false))
	game._input(_key(KEY_S,false))
	await process_frame
	if not expect(game.held.is_empty(),"松键后输入表清空（残留 %s）"%str(game.held.keys())):
		game.held.clear()
		note("· 松键未被产品侧处理，测试已兜底清空输入表")
	var moved_lead:float=sim.people[0].p.distance_to(start[0])
	if not expect(moved_lead>.8,"主控输入步行生效（%.2f 米）"%moved_lead):
		note("· 跟随段输入未生效，该段覆盖降级为未测（不影响后续任务驱动实走）")
		return
	var follow_moved:=0
	for i in range(1,5):
		if sim.people[i].p.distance_to(start[i])>.2:follow_moved+=1
	expect(follow_moved>=3,"跟随队友随行（%d/4 位移明显）"%follow_moved)
	expect(_flat_err<.001,"跟随段全队贴地（最大脚高误差 %.4f）"%_flat_err)
	expect(_vis_bad==0 and _upper_bad==0,"跟随段踏板与二楼面可见无违规")

func _key(code:Key,down:bool)->InputEventKey:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.physical_keycode=code
	ev.pressed=down
	return ev

## —— 逐帧检查：可见性不变量 + 楼梯采样 + 平地贴地 + 模型跟随 ——
var _model_off:=0.
func _model_drift()->float:
	var worst:=0.
	for i in 5:
		var a:Dictionary=sim.people[i]
		var m:Node3D=art.models[i]
		var off:float=(m.global_position.y-sim.at(i).y)
		if i==0 and _model_off==0.:_model_off=off
		worst=maxf(worst,absf(off-_model_off))
	return worst

func _vis_checks()->void:
	var any_stair:=false
	var any_high:=false
	var any_2f:=false
	for i in 5:
		var a:Dictionary=sim.people[i]
		if a.stair>=0. and a.zone in [1,2]:
			any_stair=true
			if sim.at(i).y>=1.58:any_high=true
		elif a.stair<0. and a.zone==2:
			any_2f=true
	var indoor:bool=sim.actor().zone in [1,2]
	if indoor or any_stair:
		if not art.rooms.visible or not lounge.visible:
			_vis_bad+=1
			if _first_vis=="":_first_vis="帧%d"%frames
	if any_high or any_2f:
		if not upper.visible:
			_upper_bad+=1
			if _first_upper=="":_first_upper="帧%d"%frames

func _walk_checks(runs:Array)->void:
	for i in 5:
		var a:Dictionary=sim.people[i]
		var pos:Vector3=sim.at(i)
		if a.stair>=0.:
			if runs[i]==null:
				runs[i]={"min":a.stair,"max":a.stair,"last":a.stair,"zone0":a.zone,"zone1":-1,
					"samples":[[frames,a.stair,pos]],"done":false,"sink":0.,"float":0.}
			else:
				var r:Dictionary=runs[i]
				if a.stair<r["last"]-.0001:
					_monotone_bad+=1
				r["last"]=a.stair
				r["min"]=minf(r["min"],a.stair)
				r["max"]=maxf(r["max"],a.stair)
				r["samples"].append([frames,a.stair,pos])
			var spt:float=_surf(pos.x,pos.z,pos.y+.25)
			if is_nan(spt):_gaps+=1
			else:
				var dev:float=pos.y-spt
				var r2:Dictionary=runs[i]
				r2["sink"]=minf(r2["sink"],dev)
				r2["float"]=maxf(r2["float"],dev)
				if dev<-SINK_TOL or dev>FLOAT_TOL:
					_stair_bad+=1
					if _stair_bad<=6:
						note("STAIR_BAD 帧%d 第%d只 stair=%.2f x=%.3f z=%.3f y=%.3f 踏面=%.3f 偏差=%+.3f"%[frames,i,a.stair,pos.x,pos.z,pos.y,spt,dev])
		elif runs[i]!=null and not runs[i]["done"]:
			var r3:Dictionary=runs[i]
			r3["done"]=true
			r3["zone1"]=a.zone
			r3["land"]=a.p
			r3["land_y"]=pos.y
			r3["last_pos"]=(r3["samples"].back()[2] if r3["samples"].size() else pos)
		else:
			_flat_err=maxf(_flat_err,absf(pos.y-sim.nav.ground(a.zone,a.p)))

func _sig()->String:
	var parts:=PackedStringArray()
	for a in sim.people:
		parts.append("%d|%.2f|%.3f|%s|%.2f"%[a.zone,a.p.x,a.p.y,a.busy,a.remaining])
	return " ".join(parts)

func _all_settled()->bool:
	for a in sim.people:
		if not a.tasks.is_empty() or a.busy!="" or a.stair>=0. or a.remaining>0. or a.waiting:return false
	return true

func _walk(tag:String,need_stair:=true)->Array:
	var runs:=[null,null,null,null,null]
	var stalled:=0
	var settled:=0
	var last_sig:=""
	var n:=0
	while n<CAP:
		await process_frame
		n+=1
		frames+=1
		_vis_checks()
		_walk_checks(runs)
		var sig:=_sig()
		if sig==last_sig:stalled+=1
		else:stalled=0
		last_sig=sig
		if stalled>STALL:
			expect(false,"%s 停滞超过 %d 帧（消息：%s）"%[tag,STALL,sim.message])
			break
		if _all_settled():settled+=1
		else:settled=0
		if settled>=12:break
	expect(n<CAP,"%s 在帧数上限内完成（跑了 %d 帧）"%[tag,n])
	var on_stair:=0
	for r in runs:
		if r!=null:on_stair+=1
	if need_stair:expect(on_stair==5,"%s 五只都有楼梯过程（%d/5）"%[tag,on_stair])
	var worst:=_worst_dev(runs)
	note("WALK %s 帧数=%d 上梯=%d/5 最差踏面偏差=%.3f 贴地误差=%.4f 消息=%s"%[tag,n,on_stair,worst,_flat_err,sim.message])
	return runs

func _worst_dev(runs:Array)->float:
	var worst:=0.
	for r in runs:
		if r==null:continue
		worst=maxf(worst,absf(r["sink"]))
		worst=maxf(worst,absf(r["float"]))
	return worst

## —— 单段走完后的判定：换层、门口落地、贴地、行程覆盖 ——
func _analyze_walk(tag:String,runs:Array,from_zone:int)->void:
	expect(_monotone_bad==0,"%s 楼梯计步单调（违例 %d）"%[tag,_monotone_bad])
	expect(_stair_bad==0,"%s 途中无下陷/悬空越限（违例 %d，陷限 %.2f 浮限 %.2f）"%[tag,_stair_bad,SINK_TOL,FLOAT_TOL])
	expect(_gaps==0,"%s 楼梯段支撑面采样无空洞（空洞 %d）"%[tag,_gaps])
	for i in 5:
		var r:Dictionary=runs[i] if runs[i]!=null else {}
		if not expect(not r.is_empty() and r["done"],"%s 第%d只有完整楼梯过程"%[tag,i]):continue
		expect(r["zone0"]==from_zone and r["zone1"]!=from_zone,"%s 第%d只换层 %d→%d"%[tag,i,r["zone0"],r["zone1"]])
		var door:Vector2=Sim.Plan.door(2,r["zone1"])
		expect(r["land"].distance_to(door)<=.02,"%s 第%d只落在门口 %s（实际 %s）"%[tag,i,str(door),str(r["land"])])
		expect(absf(r["land_y"]-sim.nav.ground(r["zone1"],r["land"]))<.001,"%s 第%d只落地贴地"%[tag,i])
		var pop:float=absf(r["last_pos"].y-r["land_y"])
		expect(pop<=.05,"%s 第%d只落地无跳动（%.3f）"%[tag,i,pop])
		expect(r["max"]>=2.9 and r["min"]<=.2,"%s 第%d只楼梯行程覆盖 %.2f→%.2f"%[tag,i,r["min"],r["max"]])
		expect(r["samples"].size()>=30,"%s 第%d只楼梯帧数充足（%d）"%[tag,i,r["samples"].size()])
		expect(r["sink"]>=-SINK_TOL and r["float"]<=FLOAT_TOL,"%s 第%d只途中贴面（陷 %.3f 浮 %.3f）"%[tag,i,r["sink"],r["float"]])
		note("RUN %s 第%d只 楼梯帧=%d 计步 %.2f→%.2f 换层 %d→%d 落地=%s 贴地差=%.3f 陷=%.3f 浮=%.3f"%[
			tag,i,r["samples"].size(),r["min"],r["max"],r["zone0"],r["zone1"],str(r["land"]),
			absf(r["land_y"]-sim.nav.ground(r["zone1"],r["land"])),r["sink"],r["float"]])
	expect(_vis_bad==0,"%s 期间踏板网格 Lounge 全程可见（违例 %d，首次 %s）"%[tag,_vis_bad,_first_vis])
	expect(_upper_bad==0,"%s 期间需要的二楼面 Upper 全程可见（违例 %d，首次 %s）"%[tag,_upper_bad,_first_upper])
	_zone_report(tag,runs[0])
	var drift:=_model_drift()
	note("MODEL %s 模型跟随 sim.at 漂移=%.4f"%[tag,drift])
	expect(drift<=.04,"%s 角色模型逐帧跟随脚点（漂移 %.4f）"%[tag,drift])

## —— 第一只的重点区域复查（报告用；逐帧越限另有 STAIR_BAD，含 x/z/y 与踏面）——
## 最下层踏步鼻沿（k0 首级挑出的 .19 檐）、二层入口（k1 顶级与门口之间）、平台末级（k0/k1 第 8 级）。
func _zone_report(tag:String,run:Dictionary)->void:
	if run==null or not run["done"]:return
	var zones:=[
		["最下层鼻沿(k0)",17.,9.54,9.66],
		["二层入口(k1)",19.,9.54,9.95],
		["平台末级(k0)",17.,12.00,12.19],
		["平台末级(k1)",19.,12.00,12.19],
	]
	for zr in zones:
		var best:=[INF,0.,Vector3.ZERO,0.]
		var count:=0
		for smp in run["samples"]:
			var pos:Vector3=smp[2]
			if absf(pos.x-zr[1])>.6:continue
			if pos.z<zr[2] or pos.z>zr[3]:continue
			var spt:float=_surf(pos.x,pos.z,pos.y+.25)
			if is_nan(spt):continue
			count+=1
			var dev:float=pos.y-spt
			if dev<best[0]:best=[dev,pos.z,pos,spt]
		if count:
			note("ZONE %s %s 帧=%d 最差样本 x=%.3f z=%.3f y=%.3f 踏面=%.3f 偏差=%+.3f"%[tag,zr[0],count,best[2].x,best[1],best[2].y,best[3],best[0]])
		else:
			note("ZONE %s %s 无样本"%[tag,zr[0]])

## —— 踏板中心高度偏差：包围几何中心的前后连续实走样本按 z 线性插值 ——
## 只接受同只同段同侧的相邻帧样本对、且 z 真实穿越中心（前后异号），禁止无样本外推；
## 同时保留每级最近帧的 z 距离（采样分辨率证据）。判定保留 ±CENTER_TOL 严格公差。
func _tread_table(tag:String,runs:Array)->void:
	var pool:={}
	for i in 5:
		if runs[i]==null:continue
		var smp:Array=runs[i]["samples"]
		for s in smp.size():
			var p:Vector3=smp[s][2]
			var k:=-1
			if absf(p.x-17.)<.6:k=0
			elif absf(p.x-19.)<.6:k=1
			if k<0:continue
			for t in TREAD_N:
				var key:="k%d-%d"%[k,t]
				if not pool.has(key):pool[key]={"dev":[],"near":INF,"pairs":0}
				pool[key]["near"]=minf(pool[key]["near"],absf(p.z-refs[key][0]))
		for s in smp.size()-1:
			var pa:Vector3=smp[s][2]
			var pb:Vector3=smp[s+1][2]
			var ka:=-1
			if absf(pa.x-17.)<.6:ka=0
			elif absf(pa.x-19.)<.6:ka=1
			var kb:=-1
			if absf(pb.x-17.)<.6:kb=0
			elif absf(pb.x-19.)<.6:kb=1
			if ka<0 or kb!=ka:continue
			if pa.z==pb.z:continue
			for t in TREAD_N:
				var zc:float=TREAD0+t*TREAD_D
				if (pa.z-zc)*(pb.z-zc)>0.:continue
				var u:float=(zc-pa.z)/(pb.z-pa.z)
				var yi:float=pa.y+(pb.y-pa.y)*u
				var key2:="k%d-%d"%[ka,t]
				pool[key2]["dev"].append(yi-refs[key2][1])
				pool[key2]["pairs"]+=1
	var worst:=0.
	var worst_key:=""
	var missing:=0
	var bad:=0
	for t in range(0,TREAD_N):
		for k in 2:
			var key:="k%d-%d"%[k,t]
			var ref:Array=refs[key]
			if not pool.has(key) or pool[key]["pairs"]==0:
				missing+=1
				note("TREAD %s k%d 第%d级 无穿越插值样本（禁止外推，未判）"%[tag,k,t])
				continue
			var devs:Array=pool[key]["dev"]
			var dmin:=INF
			var dmax:=-INF
			var sum:=0.
			for d in devs:
				dmin=minf(dmin,d)
				dmax=maxf(dmax,d)
				sum+=d
			if absf(dmin)>absf(worst):
				worst=dmin
				worst_key=key
			if absf(dmax)>absf(worst):
				worst=dmax
				worst_key=key
			if maxf(absf(dmin),absf(dmax))>CENTER_TOL:bad+=1
			note("TREAD %s k%d 第%d级 z=%.3f 面=%.3f 中心误差均值=%+.3f 区间[%+.3f,%+.3f] 插值=%d 最近帧dz=%.3f"%[
				tag,k,t,ref[0],ref[1],sum/devs.size(),dmin,dmax,devs.size(),pool[key]["near"]])
	expect(bad==0,"%s 踏板中心贴面（插值超差 %d 级，最大 %+.3f @%s，公差 ±%.2f）"%[tag,bad,worst,worst_key,CENTER_TOL])
	expect(missing<=4,"%s 踏板中心穿越插值覆盖（缺 %d 级）"%[tag,missing])

## —— 到场与目的层可用 ——
func _arrival(tag:String,goals:Array,zone:int)->void:
	for i in 5:
		var a:Dictionary=sim.people[i]
		expect(a.zone==zone,"%s 第%d只在目的层（区%d）"%[tag,i,a.zone])
		if goals[i] is Vector2 and (goals[i] as Vector2).is_finite():
			expect(a.p.distance_to(goals[i])<=.05,"%s 第%d只到达预点（%.3f 米）"%[tag,i,a.p.distance_to(goals[i])])
		expect(sim.nav.allows(zone,a.p),"%s 第%d只落点可走"%[tag,i])
		expect(absf(sim.at(i).y-sim.nav.ground(zone,a.p))<.001,"%s 第%d只贴地"%[tag,i])

func _floor_gaps()->void:
	section("地面基准抽查：产品地面高度 vs 实测网格表面")
	for spot in [[2,Vector2(6,4.98),"2F 卧室"],[2,Vector2(13,6.1),"2F 游戏室"],[2,Vector2(18.8,8.85),"2F 楼梯口"],
			[1,Vector2(9.46,5.32),"1F 壁炉"],[1,Vector2(17,8.85),"1F 楼梯口"]]:
		var g:float=sim.nav.ground(spot[0],spot[1])
		var top:float=_surf_near(spot[1].x,spot[1].y,g)
		var gap:float=g-top if not is_nan(top) else NAN
		note("FLOOR %s 产品地面=%.3f 实测表面=%s 差=%s"%[spot[2],g,"NAN" if is_nan(top) else "%.3f"%top,"NAN" if is_nan(gap) else "%+.3f"%gap])
		expect(not is_nan(gap) and absf(gap)<=.12,"%s 站位地面与实测表面贴合（差 %s）"%[spot[2],"NAN" if is_nan(gap) else "%+.3f"%gap])

## 覆盖面里与 target 最接近的一层（站位抽查用，避开点位上方家具顶面）
func _surf_near(x:float,z:float,target:float,tol:=.25)->float:
	var best:=NAN
	var bd:=INF
	var cx:=int(floor(x))
	var cz:=int(floor(z))
	for dx in [-1,0,1]:
		for dz in [-1,0,1]:
			var k:=Vector2i(cx+dx,cz+dz)
			if not _cells.has(k):continue
			for t in _cells[k]:
				if t[3]>target+tol:continue
				if not _inside(t,Vector2(x,z)):continue
				var d:float=absf(t[3]-target)
				if d<bd:
					bd=d
					best=t[3]
	return best

func _finish()->void:
	lines.append("SUMMARY checks=%d errors=%d"%[checks,errors])
	var f:=FileAccess.open(ProjectSettings.globalize_path(REPORT),FileAccess.WRITE)
	if f:
		for l in lines:f.store_line(l+"\n")
		f.close()
		print("REPORT ",ProjectSettings.globalize_path(REPORT))
	print("SUMMARY checks=",checks," errors=",errors)
	if game:
		root.remove_child(game)
		game.free()
	quit(1 if errors>0 else 0)
