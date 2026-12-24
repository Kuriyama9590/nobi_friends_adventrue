extends SceneTree
## 独立回归：雪夜夜市四摊 game/snow_street/tale_market.gd（纯无头测量，不截图、不渲染）。
## 覆盖：octopus / sweet / fish / candy 四摊的选择前后状态、跨段清理、少动效（motion_off）
## 与正常动效取样，以及道具接触判据：
##   fair_tray    小丸子被叼走后真正少一颗；Bobo 扶盘、Nobi 托丸有爪。
##   fair_yam     有薯（Full）到空袋（Empty）；空纸包递出前后有爪接、不悬空。
##   fair_taiyaki 提示前两半合上、完成后分开且状态可读；鱼尾（Nobi 左爪）、鱼头（Banban 右爪）相接。
##   fair_toffee  提示前整糖、咬后缺口；木签根部一直贴爪；相机不悬空。
##   fair_sugar  咬后糖渍贴在 Nobi 嘴角，回家后手帕擦掉。
## 判据：视觉实际接触 = 爪心到道具持点/包围盒距离 ≤ 爪半径（爪球取短轴 13 像素保守值）
## + %.0f 毛边容差；比例取五小只实际 RATIO（0/1/2=1.0，3=0.75，4=0.58，含 HOME_UNIT）。
## 运行（PowerShell，隔离 APPDATA、禁真实玩家目录）：
##   $env:APPDATA="<仓库>\game\builds\verify\snow_night_bites\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path game --script res://tests/snow_night_bites.gd -- --isolated
## 只写 game/tests/ 本脚本与 game/builds/verify/snow_night_bites/ 下的日志。

const CART_X:=[-19.35,-16.65,-9.2,-6.55,5.,8.2,11.4,26.5,29.2,31.9,34.6]
const STALL:={"octopus":1,"sweet":2,"fish":3,"candy":9}
const FUR:=0.006 # 毛边与描边容差（米）

var g
var d
var sim
var folder:=""
var rows:Array=[]
var fails:Array=[]
var notes:Array=[]
var checks:=0
var paints:=0
var pay_fallbacks:=0
var cam_drift:=INF

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var vroot:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not user.begins_with(vroot) or not "--isolated" in flags:
		printerr("只允许隔离 APPDATA 子目录 + Dummy 无头运行")
		quit(2)
		return
	folder=ProjectSettings.globalize_path("res://builds/verify/snow_night_bites/")
	DirAccess.make_dir_recursive_absolute(folder)
	go.call_deferred()

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	d=g.tale
	sim=g.sim
	d.begin()
	g.tick(0.)
	await process_frame
	notes.append("env godot=%s user=%s"%[Engine.get_version_info()["string"],OS.get_user_data_dir()])
	sim.bag.money=maxi(int(sim.bag.money),64) # 备零钱供真实购买，记录在案
	run()
	write_report()

# ---------- 基础设施 ----------

func judge(id:String,cond:bool,why:String,data:="")->void:
	checks+=1
	var tail_part:="" if String(data).is_empty() else " | "+str(data)
	rows.append("%s %s %s%s"%["PASS" if cond else "FAIL",id,why,tail_part])
	if not cond:fails.append(rows[rows.size()-1])

func note(tag:String,txt:String)->void:
	rows.append("INFO %s %s"%[tag,txt])

func paw(i:int,side:int)->Vector3:
	var m:Node3D=g.art.models[i]
	return m.parts[("left_hand" if side<0 else "right_hand")].global_position

func pr(i:int)->float:
	# 爪球视觉半径：短轴 13 像素（保守，实际 13.0~13.2）× 爪关节全局缩放（含 HOME_UNIT×RATIO）
	var m:Node3D=g.art.models[i]
	return 13.0*m.parts.left_hand.global_basis.get_scale().x

func prop(h:String)->Node3D:
	return d.stage.props.cached.get(h) as Node3D

func merged_aabb(n:Node3D)->AABB:
	var res:=AABB()
	var has:=false
	var all:=n.find_children("*","MeshInstance3D",true,false)
	all.append_array(n.find_children("*","MultiMeshInstance3D",true,false))
	all.append(n)
	for x in all:
		var box:=AABB()
		if x is MeshInstance3D:box=(x as MeshInstance3D).get_aabb()
		elif x is MultiMeshInstance3D and (x as MultiMeshInstance3D).multimesh!=null:
			box=(x as MultiMeshInstance3D).multimesh.get_aabb()
		else:continue
		var wb:=(x as Node3D).global_transform*box
		res=wb if not has else res.merge(wb)
		has=true
	return res

func mesh_gap(piece:Node3D,p:Vector3)->float:
	# 无头下 MultiMeshInstance3D 的 get_aabb/实例变换不可靠：改读 mm.buffer，
	# 每实例前 12 个 float 为 3x4 行主序（行=基轴，第 4 列=平移），stride=buffer.size()/instance_count。
	# 爪变换到单个 mesh 的局部空间，测到该 mesh AABB 的最近表面距离，取所有 mesh 最小值。
	var best:=INF
	var all:=piece.find_children("*","MeshInstance3D",true,false)
	all.append_array(piece.find_children("*","MultiMeshInstance3D",true,false))
	for x in all:
		if x is MeshInstance3D:
			var mi:=x as MeshInstance3D
			if mi.mesh==null:continue
			var local:=mi.global_transform.affine_inverse()*p
			best=minf(best,box_gap(mi.get_aabb(),local))
		elif x is MultiMeshInstance3D:
			var mm:=x as MultiMeshInstance3D
			if mm.multimesh==null or mm.multimesh.mesh==null:continue
			var m:=mm.multimesh
			var cnt:=int(m.instance_count)
			var buf:=m.buffer
			if cnt<=0 or buf.size()<cnt*12:continue
			var stride:=int(buf.size()/cnt)
			var aabb:=m.mesh.get_aabb()
			for i in cnt:
				var o:=i*stride
				var r0:=Vector3(buf[o],buf[o+1],buf[o+2])
				var r1:=Vector3(buf[o+4],buf[o+5],buf[o+6])
				var r2:=Vector3(buf[o+8],buf[o+9],buf[o+10])
				var org:=Vector3(buf[o+3],buf[o+7],buf[o+11])
				var basis:=Basis(Vector3(r0.x,r1.x,r2.x),Vector3(r0.y,r1.y,r2.y),Vector3(r0.z,r1.z,r2.z))
				var local:=(mm.global_transform*Transform3D(basis,org)).affine_inverse()*p
				best=minf(best,box_gap(aabb,local))
	return best

func box_gap(box:AABB,p:Vector3)->float:
	# Godot 4.8 的 AABB 没有 distance_to，自己算点到盒距离（盒内为 0）
	return p.distance_to(p.clamp(box.position,box.position+box.size))

func mm(v:float)->String:
	return "%.1fmm"%[v*1000.]

func paint(line:int,age:float,low:bool)->void:
	d.st.line=line
	d.read()
	d.age=age
	g.ui.motion_off=low
	cam_drift=INF
	var cam:=prop("fair_camera")
	var prev:=Vector3.INF
	for i in 5:
		g._update_view()
		if i>=2:
			var now_cam:=prop("fair_camera")
			if now_cam!=null and now_cam.visible:
				if prev!=Vector3.INF:cam_drift=now_cam.global_position.distance_to(prev)
				prev=now_cam.global_position
	paints+=1

func choose_real(stall_idx:int)->void:
	# 真实支付路径：站到摊位前再 choose；失败才回落 mark+read 并计数。
	var a:Dictionary=sim.actor()
	a["p"]=Vector2(CART_X[stall_idx],-45.0)
	d.choose()
	if d.action!="":
		pay_fallbacks+=1
		notes.append("pay fallback %s:%d bag_err=%s"%[d.st.key,d.st.line,sim.bag.error])
		d.mark()
		d.read()

func expect_visible(tag:String,show:Array,hide:Array)->void:
	for h in show:
		var n:=prop(h)
		judge(tag+" vis "+h,n!=null and n.visible,"应可见",str(n))
	for h in hide:
		var n:=prop(h)
		judge(tag+" off "+h,n==null or not n.visible,"应收起",str(n))

func reset_to(key:String,line:int)->void:
	d.reset()
	sim.done.erase("tale_cue")
	sim.meeting=false
	sim.story=0.
	sim.time=19.1
	sim.tree_on=true
	sim.dirt=false
	g.ui.motion_off=false
	g.art.leave_table()
	g.last_zone=-1
	g.dusk=-1.
	g.flurries=-1.
	d.st.key=key
	d.st.line=line
	d.st.away=false
	d.go_to(true)

func run()->void:
	paint_night()
	paint_octopus()
	paint_sweet()
	paint_sweet_visitors()
	paint_fish()
	paint_candy()
	paint_frame()

func paint_sweet_visitors()->void:
	# 逐帧检查 sweet:2：渲染前，就算 strollers/folk 在镜头正中也不会挡视线；换场恢复。
	# 实机机制：_update_view 每帧把 strollers 回钉原位并重显，folk 不动；防挡靠入场帧 5.65m 收起。
	reset_to("sweet",2)
	if g.strollers.is_empty() or g.folk.is_empty():
		notes.append("strollers/folk 为空，跳过 visitor 检查")
		return
	var f0:Node3D=g.folk.values()[0] as Node3D
	var f0p:Vector3=f0.global_position
	# sweet:2 机位眼-目标中点（place(-9.2,-44.93,2.31,1.08,.591,-.068)），距 base<5.65，必入镜头正中
	var mid:Vector3=d.stage.base+Vector3(-.034,.84,1.155)
	f0.global_position=mid
	paint(2,.9,false)
	judge("sweet vis hide folk",not f0.visible,"folk 入镜被收起（渲染前入场帧）",str(f0.visible))
	judge("sweet vis recorded",d.stage.visitor_nodes.size()>=1,"隐藏名单已登记",str(d.stage.visitor_nodes.size()))
	paint(2,1.3,false)
	judge("sweet vis folk stays",not f0.visible,"后续帧 folk 不被重显、持续不挡",str(f0.visible))
	# strollers：游戏每帧回钉原位并重显，传送无意义；按“原位在视锥内即挡视线”审计
	var hits:=[] as Array[String]
	for v in g.strollers:
		if v is Node3D and (v as Node3D).visible and g.camera.is_position_in_frustum((v as Node3D).global_position):
			hits.append("stroller@"+str((v as Node3D).global_position))
	for v in g.folk.values():
		if v is Node3D and (v as Node3D).visible and g.camera.is_position_in_frustum((v as Node3D).global_position):
			hits.append("folk@"+str((v as Node3D).global_position))
	judge("sweet vis frustum clear",hits.is_empty(),"sweet:2 视锥内无可见路人挡视线"," ".join(hits))
	note("sweet vis strollers",str(g.strollers.size())+" 个原位，镜头带 5.65m 内 "+str(blockers_near())+" 个")
	# 换场恢复：移远后切换段位，路人应重新可见、名单清空
	f0.global_position=Vector3(-20.,0.,-20.)
	reset_to("night",0)
	paint(0,.1,false)
	judge("sweet vis restore folk",f0.visible,"换场后 folk 恢复显示",str(f0.visible))
	judge("sweet vis list clear",d.stage.visitor_nodes.is_empty(),"恢复名单已清空",str(d.stage.visitor_nodes.size()))
	f0.global_position=f0p

func blockers_near()->int:
	var c:=0
	for v in g.strollers:
		if v is Node3D and (v as Node3D).global_position.distance_to(d.stage.base)<5.65:c+=1
	for v in g.folk.values():
		if v is Node3D and (v as Node3D).global_position.distance_to(d.stage.base)<5.65:c+=1
	return c

# ---------- 各摊采样 ----------

func paint_night()->void:
	reset_to("night",0)
	paint(0,.76,false)
	expect_visible("night",[],["fair_tray","fair_yam","fair_taiyaki","fair_toffee","fair_pick","fair_sugar","fair_camera"])

func paint_frame()->void:
	reset_to("frame",0)
	paint(0,.5,false)
	expect_visible("frame",["fair_sugar","berry_cloth"],["fair_tray","fair_yam","fair_taiyaki","fair_toffee","fair_pick","fair_camera"])
	paint(0,.76,false)
	var cloth:=prop("berry_cloth")
	var spot:=prop("fair_sugar")
	if cloth and spot:
		var tip:=cloth.to_global(Vector3(0.,.094,-.02))
		var dist:=tip.distance_to(spot.global_position)
		judge("frame wipe",dist<.006,"手帕折角贴到糖渍",mm(dist))
	paint(0,1.69,false)
	expect_visible("frame clean",["berry_cloth"],["fair_sugar","fair_toffee","fair_camera"])
	paint(0,.1,true)
	expect_visible("frame calm",["berry_cloth"],["fair_sugar"])
	paint(2,1.43,false)
	expect_visible("frame camera",["fair_camera"],["fair_sugar","berry_cloth","fair_toffee"])

func paint_octopus()->void:
	reset_to("octopus",0)
	# —— 选择前：一整盒六丸，签子还没拿 ——
	paint(0,.76,false)
	expect_visible("octo before",["fair_tray","steam"],["fair_pick","fair_yam","fair_taiyaki","fair_toffee","fair_camera","fair_sugar"])
	var tray:=prop("fair_tray")
	var b3:Node3D=tray.get_node("Ball3")
	var ctr:Vector3=d.stage.base+Vector3(.066,.248,.239)
	judge("octo tray pos",tray!=null and tray.global_position.distance_to(ctr)<.003,"托盘在桌心",str(tray.global_position)+" vs "+str(ctr))
	var wrong:=0
	var vis_list:=[] as Array[String]
	for k in 6:
		var b:Node3D=tray.get_node("Ball%d"%k)
		vis_list.append("%d:%s"%[k,str(b.visible)])
		if not b.visible:wrong+=1
	judge("octo balls full",wrong==0,"提示前六丸都在"," ".join(vis_list))
	# 提示前还未买下，Nobi 没拿签，不要求摸丸；只验盒与托盘状态（选后第 1 行再验持签）
	var bt:=box_gap(merged_aabb(tray),paw(1,1))
	judge("octo bobo tray",bt<=pr(1)+FUR,"Bobo 扶盘贴爪",mm(bt)+" 半径"+mm(pr(1)))
	# —— 选择后第 0 行：状态未变，签子仍未拿 ——
	choose_real(STALL["octopus"])
	paint(0,.2,false)
	expect_visible("octo after0",["fair_tray","steam"],["fair_pick"])
	# —— 第 1 行：叼起中段，竹签尾贴爪 ——
	paint(1,.5,false)
	expect_visible("octo take",["fair_tray","fair_pick","steam"],["fair_yam","fair_taiyaki","fair_toffee","fair_camera","fair_sugar"])
	var b3w2:Vector3=b3.to_global(Vector3(-.11,.072,.055))
	var orig:Vector3=tray.to_global(Vector3(-.11,.072,.055))
	var mouth:Vector3=g.art.models[0].parts.head.to_global(Vector3(0.,-22.,81.5))
	var moving:=b3w2.distance_to(orig)>.005 and b3w2.distance_to(mouth)<orig.distance_to(mouth)
	judge("octo ball travels",b3.visible and moving,"丸离盘向嘴（离盘 %s）"%mm(b3w2.distance_to(orig)),mm(b3w2.distance_to(mouth))+" 到嘴")
	var pick:=prop("fair_pick")
	var tip:Vector3=pick.to_global(Vector3(0.,-.081,0.))
	var pg:=paw(0,1).distance_to(tip)
	judge("octo pick paw",pg<=pr(0)+FUR,"竹签尾贴爪",mm(pg)+" 半径"+mm(pr(0)))
	var tip_top:Vector3=pick.to_global(Vector3(0.,.081,0.))
	var berr:=tip_top.distance_to(b3w2)
	judge("octo pick ball",berr<=.004,"竹签上端插着丸",mm(berr))
	# —— 咬完：真正少一颗 ——
	paint(1,1.3,false)
	expect_visible("octo bitten",["fair_tray","steam"],["fair_pick"])
	var ok_balls:=0
	vis_list=[]
	for k in 6:
		var b2:Node3D=tray.get_node("Ball%d"%k)
		vis_list.append("%d:%s"%[k,str(b2.visible)])
		if (k==3 and not b2.visible) or (k!=3 and b2.visible):ok_balls+=1
	judge("octo one gone",ok_balls==6,"恰好少一颗（Ball3 隐藏，其余在场）"," ".join(vis_list))
	# —— 少动效：同句直接复现 ——
	paint(1,.5,true)
	judge("octo low bitten",not b3.visible,"少动效直接呈现咬后（少一颗）",str(b3.visible))
	paint(0,.76,true)
	var n6:=0
	for k in 6:
		if tray.get_node("Ball%d"%k).visible:n6+=1
	judge("octo low full",n6==6,"少动效第 0 行仍整盒","%d/6"%n6)

func paint_sweet()->void:
	reset_to("sweet",0)
	paint(0,.76,false)
	# 当前版：第 0 行提示前是 Yesbi 凑近挑薯（sweetpick），相机在第 1 行才出现。
	expect_visible("sweet in",["fair_yam","steam"],["fair_tray","fair_pick","fair_taiyaki","fair_toffee","fair_sugar","fair_camera"])
	var bag:=prop("fair_yam")
	var full:Node3D=bag.get_node("Full")
	var empty:Node3D=bag.get_node("Empty")
	# —— snack 提示前：整薯双爪托 ——
	judge("sweet whole",full.visible and not empty.visible,"提示前整薯在袋",str(full.visible)+"/"+str(empty.visible))
	var boxf:=merged_aabb(full)
	var gl:=box_gap(boxf,paw(0,-1))
	var gr:=box_gap(boxf,paw(0,1))
	judge("sweet held",gl<=pr(0)+FUR and gr<=pr(0)+FUR,"双爪贴袋",mm(gl)+" / "+mm(gr)+" 半径"+mm(pr(0)))
	# —— 选择后第 2 行：举到嘴边仍整薯、双爪跟随，Bobo 戴手套站在对面 ——
	choose_real(STALL["sweet"])
	paint(2,.9,false)
	judge("sweet lift whole",full.visible and not empty.visible,"咬口当句仍整薯",str(full.visible))
	boxf=merged_aabb(full)
	gl=box_gap(boxf,paw(0,-1))
	gr=box_gap(boxf,paw(0,1))
	judge("sweet lift held",gl<=pr(0)+FUR and gr<=pr(0)+FUR,"举薯时双爪仍贴",mm(gl)+" / "+mm(gr))
	var mitten:Node3D=null
	for h in d.stage.props.cached.keys():
		if String(h).begins_with("fair_sleeve"):mitten=d.stage.props.cached[h] as Node3D
	judge("sweet mitten shown",mitten!=null and mitten.visible,"第 2 行手套道具在场",str(mitten))
	if mitten!=null:
		var mg:=box_gap(merged_aabb(mitten),paw(1,-1))
		judge("sweet mitten paw",mg<=pr(1)+.012+FUR,"手套套在 Bobo 左爪",mm(mg)+" 半径"+mm(pr(1)))
	# —— 第 3 行 paper 提示前：空袋在桌，Nobi 一爪扶，Banban 未接 ——
	paint(3,.76,false)
	judge("sweet empty shown",empty.visible and not full.visible,"第 3 行起空纸包",str(empty.visible)+"/"+str(full.visible))
	var boxe:=merged_aabb(empty)
	var table:Vector3=d.stage.base+Vector3(.092,.254,.235)
	judge("sweet empty table",bag.global_position.distance_to(table)<.003,"未递时在桌",str(bag.global_position)+" vs "+str(table))
	var gn:=box_gap(boxe,paw(0,-1))
	judge("sweet nobi holds",gn<=pr(0)+FUR,"Nobi 扶空袋",mm(gn))
	var gb:=box_gap(boxe,paw(3,1))
	judge("sweet banban wait",gb>pr(3),"Banban 还没接（间距超爪径）",mm(gb)+" 半径"+mm(pr(3)))
	# —— paper 选择后：空袋递到 Banban，两爪接住，Nobi 松手 ——
	d.choose()
	paint(3,.9,false)
	expect_visible("sweet paper",["fair_yam"],["steam","fair_camera","fair_pick","fair_tray","fair_taiyaki","fair_toffee","fair_sugar"])
	boxe=merged_aabb(empty)
	gn=box_gap(boxe,paw(0,-1))
	judge("sweet nobi release",gn>pr(0)+FUR,"递出后 Nobi 松爪",mm(gn))
	gb=box_gap(boxe,paw(3,1))
	judge("sweet banban holds",gb<=pr(3)+FUR,"Banban 右爪接袋",mm(gb)+" 半径"+mm(pr(3)))
	var gb2:=box_gap(boxe,paw(3,-1))
	judge("sweet banban both",gb2<=pr(3)+FUR+.004,"Banban 左爪也搭上（含临界容差）",mm(gb2)+" 半径"+mm(pr(3)))
	# 第 4 行稳定态
	paint(4,.5,false)
	judge("sweet line4 empty",empty.visible and not full.visible,"第 4 行仍空纸包",str(empty.visible))
	boxe=merged_aabb(empty)
	gb=box_gap(boxe,paw(3,1))
	judge("sweet line4 held",gb<=pr(3)+FUR,"Banban 仍扶着",mm(gb))
	# 少动效：第 3 行开局即已递出
	paint(3,.1,true)
	boxe=merged_aabb(empty)
	gb=box_gap(boxe,paw(3,1))
	judge("sweet low handed",gb<=pr(3)+FUR,"少动效直接呈现递出态",mm(gb))
	# 相机（第 1 行拍摄）：双爪贴机、不悬空、收敛；第 2 行应收起
	paint(1,.8,false)
	var cam:=prop("fair_camera")
	judge("sweet cam shown",cam!=null and cam.visible,"拍摄行相机在场",str(cam))
	if cam!=null and cam.visible:
		var cgl:=mesh_gap(cam,paw(3,-1))
		var cgr:=mesh_gap(cam,paw(3,1))
		judge("sweet cam paws",cgl<=pr(3)+FUR and cgr<=pr(3)+FUR,"相机两端有爪不悬空（逐实例网格）",mm(cgl)+" / "+mm(cgr)+" 半径"+mm(pr(3)))
		var raised:=stp(false,.51,1.32,.8)
		var m3:Node3D=g.art.models[3]
		var el:=paw(3,-1).distance_to(m3.to_global(Vector3(-29.,44.+16.*raised,46.)))
		var er:=paw(3,1).distance_to(m3.to_global(Vector3(29.,44.+16.*raised,46.)))
		note("sweet cam ik",mm(el)+" / "+mm(er)+"（爪到机角目标距）")
	judge("sweet cam steady",cam_drift<.002,"机位收敛",mm(cam_drift))
	paint(2,.9,false)
	judge("sweet l2 cam off",cam==null or not cam.visible,"非拍摄行相机收起",str(cam))

func paint_fish()->void:
	reset_to("fish",2)
	paint(2,.76,false)
	expect_visible("fish in",["fair_taiyaki","steam"],["fair_tray","fair_yam","fair_toffee","fair_pick","fair_sugar","fair_camera"])
	var fish:=prop("fair_taiyaki")
	var tail:Node3D=fish.get_node("Tail")
	var headf:Node3D=fish.get_node("Head")
	# —— snack 提示前：两半合上（origin 重合，仅烘焙常置的俯仰角） ——
	var sep:=headf.global_position.distance_to(tail.global_position)
	judge("fish closed",sep<.004,"提示前两半合上",mm(sep))
	judge("fish closed rot",absf(tail.rotation.x-(-.084))<.02 and absf(tail.rotation.y)<.02 and absf(headf.rotation.x-.04)<.02 and absf(headf.rotation.y)<.02,"合拢时无张角（仅固定俯仰）",str(tail.rotation)+" "+str(headf.rotation))
	var gt:Vector3=tail.to_global(Vector3(-.147,-.04,-.031))
	var gh:Vector3=headf.to_global(Vector3(.153,-.056,-.037))
	var pg:=paw(0,-1).distance_to(gt)
	var ph:=paw(3,1).distance_to(gh)
	judge("fish paws closed",pg<=pr(0)+FUR and ph<=pr(3)+FUR,"合拢时两持有爪相接",mm(pg)+" / "+mm(ph)+" 半径"+mm(pr(0))+"/"+mm(pr(3)))
	# —— 选择后：掰开，位置与张角都到定案开度 ——
	choose_real(STALL["fish"])
	paint(2,.9,false)
	sep=headf.global_position.distance_to(tail.global_position)
	var want:float=Vector3(.19,-.1114,.055).length()
	judge("fish open",absf(sep-want)<.01,"两半分开到位",mm(sep)+" 期望"+mm(want))
	judge("fish open rot",absf(tail.rotation.y-(-.49))<.02 and absf(headf.rotation.y-.48)<.02,"掰开有张角",str(tail.rotation.y)+" "+str(headf.rotation.y))
	gt=tail.to_global(Vector3(-.147+.029,-.04,-.031))
	gh=headf.to_global(Vector3(.153-.023,-.056,-.037))
	pg=paw(0,-1).distance_to(gt)
	ph=paw(3,1).distance_to(gh)
	judge("fish paws open",pg<=pr(0)+FUR and ph<=pr(3)+FUR,"分开后两爪仍各持一半",mm(pg)+" / "+mm(ph))
	# 第 3 行：Banban 咬鱼头，掰开保持
	paint(3,1.3,false)
	sep=headf.global_position.distance_to(tail.global_position)
	judge("fish nibble split",absf(sep-want)<.01,"咬食时保持掰开",mm(sep))
	gh=headf.to_global(Vector3(.153-.023,-.056,-.037))
	judge("fish nibble paw",paw(3,1).distance_to(gh)<=pr(3)+FUR,"咬食爪仍在鱼头",mm(paw(3,1).distance_to(gh)))
	# 第 4 行：闻一下，两半短暂合回（split≈.04）
	paint(4,1.0,false)
	sep=headf.global_position.distance_to(tail.global_position)
	judge("fish sniff reclose",sep<.02,"闻味时两半几乎合回",mm(sep)+"（合拢 .0，掰开 "+mm(want)+"）")
	gt=tail.to_global(Vector3(-.147+.029*.04,-.04,-.031))
	judge("fish sniff paw",paw(0,-1).distance_to(gt)<=pr(0)+FUR,"尾爪跟随合回",mm(paw(0,-1).distance_to(gt)))
	# 第 5 行：只剩鱼尾，鱼头收起、头爪松开
	paint(5,.76,false)
	judge("fish head eaten",not headf.visible and tail.visible,"吃完只剩尾",str(headf.visible)+"/"+str(tail.visible))
	gt=tail.to_global(Vector3(-.147+.029,-.04,-.031))
	judge("fish tail paw end",paw(0,-1).distance_to(gt)<=pr(0)+FUR,"尾爪仍在",mm(paw(0,-1).distance_to(gt)))
	ph=paw(3,1).distance_to(headf.to_global(Vector3(.153-.023,-.056,-.037)))
	judge("fish head paw freed",ph>pr(3),"头爪已松",mm(ph)+" 半径"+mm(pr(3)))
	# 少动效：第 3 行开局即分开
	paint(3,.1,true)
	sep=headf.global_position.distance_to(tail.global_position)
	judge("fish low open",absf(sep-want)<.01,"少动效直接呈现掰开",mm(sep))

func lips(m:Node3D,corner:=0.,y:=-24.) -> Vector3:
	# 诺比固定在头模正中，Bobo 的糖渍跟随带眼斑的投影。
	var head:Node3D=m.parts.head
	if m.hero=="Nobi":
		return head.to_global(Vector3(corner,y,73.*sqrt(1.-(corner/94.)**2)))
	var view:=Basis.looking_at(d.stage.center-d.stage.eye)
	var forward:=view.transposed()*head.global_basis.z.normalized()
	var turn:=forward.x*(.38-.63*(1.-smoothstep(0.,.76,forward.z)))
	var a:=(corner/94.)-turn
	var zz:=73.*cos(a)+(4.53 if m.hero=="Bobo" else 0.)
	return head.to_global(Vector3(94.*sin(a),y,zz))

func stp(low:bool,a:float,b:float,age:float)->float:
	return 1. if low else smoothstep(a,b,age)

func bt(low:bool,a:float,b:float,c:float,dd:float,age:float)->float:
	return stp(low,a,b,age)*(1.-stp(low,c,dd,age))

func head_c(i:int)->Vector3:
	var m:Node3D=g.art.models[i]
	return m.parts.head.global_position if i!=4 else (m.get("root_joint") as Node3D).global_position

func paint_candy()->void:
	reset_to("candy",0)
	paint(0,.4,false)
	expect_visible("candy in",["fair_toffee","fair_camera"],["fair_tray","fair_yam","fair_taiyaki","fair_pick","fair_sugar","steam"])
	var stick:=prop("fair_toffee")
	var whole:Node3D=stick.get_node("Whole")
	var bitten:Node3D=stick.get_node("Bitten")
	# —— snack 提示前：整糖在手侧，木签根贴爪 ——
	judge("candy whole",whole.visible and not bitten.visible,"提示前整糖",str(whole.visible)+"/"+str(bitten.visible))
	var root_gap:=stick.global_position.distance_to(paw(0,-1))
	judge("candy stick root",root_gap<=pr(0)+FUR,"木签根部贴爪",mm(root_gap)+" 半径"+mm(pr(0)))
	var apple:Vector3=stick.to_global(Vector3(0.,.192,0.))
	var ap:=apple.distance_to(paw(0,-1))
	judge("candy apple span",absf(ap-.214)<.006,"苹果在签端定距",mm(ap)+" 期望 .214")
	var cam:=prop("fair_camera")
	var cgl:=mesh_gap(cam,paw(3,-1))
	var cgr:=mesh_gap(cam,paw(3,1))
	judge("candy cam paws",cgl<=pr(3)+FUR and cgr<=pr(3)+FUR,"拍摄相机两端有爪（逐实例网格）",mm(cgl)+" / "+mm(cgr)+" 半径"+mm(pr(3)))
	judge("candy cam steady",cam_drift<.002,"机位收敛",mm(cam_drift))
	# —— 选择后：举到嘴前，未到咬点仍整糖、签根仍贴爪 ——
	choose_real(STALL["candy"])
	paint(0,.4,false)
	root_gap=stick.global_position.distance_to(paw(0,-1))
	judge("candy raised root",root_gap<=pr(0)+FUR,"举糖时签根仍贴爪",mm(root_gap))
	judge("candy raised whole",whole.visible and not bitten.visible,"咬点前仍整糖",str(whole.visible))
	var t_v:=bt(false,.06,.59,.78,1.4,.4)
	apple=stick.to_global(Vector3(0.,.192,0.))
	ap=apple.distance_to(paw(0,-1))
	judge("candy raised span",absf(ap-(.214-.023*t_v))<.006,"举糖苹果随签转（t=%.2f）"%t_v,mm(ap)+" 期望"+mm(.214-.023*t_v))
	# 咬后：缺口态
	paint(0,.8,false)
	judge("candy bitten mesh",bitten.visible and not whole.visible,"咬后缺口呈现",str(bitten.visible)+"/"+str(whole.visible))
	root_gap=stick.global_position.distance_to(paw(0,-1))
	judge("candy bitten root",root_gap<=pr(0)+FUR,"咬后签根仍贴爪",mm(root_gap))
	apple=stick.to_global(Vector3(0.,.192,0.))
	var mouth:Vector3=lips(g.art.models[0])
	note("candy apple mouth",mm(apple.distance_to(mouth))+"（咬口-嘴角距，仅记录）")
	if OS.get_environment("SNB_DEBUG")!="":
		print("DBG4 keep_at=",stick.global_position)
	# 放下（第 0 行末）
	paint(0,1.5,false)
	root_gap=stick.global_position.distance_to(paw(0,-1))
	judge("candy dropped root",root_gap<=pr(0)+FUR,"放下后签根仍贴爪",mm(root_gap))
	# 第 1 行：Banban 凑近看，相机在场不悬空
	paint(1,.8,false)
	expect_visible("candy l1",["fair_toffee","fair_camera","fair_sugar"],["steam"])
	root_gap=stick.global_position.distance_to(paw(0,-1))
	judge("candy l1 root",root_gap<=pr(0)+FUR,"第 1 行签根贴爪",mm(root_gap))
	cgl=mesh_gap(cam,paw(3,-1))
	cgr=mesh_gap(cam,paw(3,1))
	judge("candy l1 cam",cgl<=pr(3)+FUR and cgr<=pr(3)+FUR,"第 1 行相机不悬空（逐实例网格）",mm(cgl)+" / "+mm(cgr))
	# Bobo 指自己的嘴边。Nobi 擦错方向，糖渍始终留在另一侧，到家后才擦掉。
	var nobi:Node3D=g.art.models[0]
	var bobo:Node3D=g.art.models[1]
	var closest:=INF
	var worst:=0.
	var hint_gap:=INF
	var misplaced:=INF
	var clean:=INF
	for n in [3,4,5]:
		for tick in 31:
			paint(n,tick*.1,false)
			var dot:=prop("fair_sugar")
			if dot==null or not dot.visible:
				judge("candy stays",false,"糖点持续可见",str([n,tick]))
				return
			var relative:Vector3=nobi.parts.head.to_local(dot.global_position)
			worst=maxf(worst,relative.distance_to(Vector3(-21.,-24.,73.65)))
			closest=minf(closest,lips(nobi).distance_to(lips(bobo)))
			if n in [3,5]:hint_gap=minf(hint_gap,paw(1,1).distance_to(lips(bobo,26.,-27.)))
			else:
				misplaced=minf(misplaced,paw(0,1).distance_to(lips(nobi,28.,-27.)))
				clean=minf(clean,paw(0,1).distance_to(dot.global_position))
	judge("candy separate",closest>=.4,"两只保持距离",mm(closest))
	judge("candy stain",worst<.5,"糖渍跟诺比自己的头转",str(worst))
	judge("candy hint",hint_gap<.072,"Bobo 用爪子指自己的嘴角",mm(hint_gap))
	judge("candy wrong cheek",misplaced<.072 and clean>.145,"Nobi 擦到没糖的一边",mm(misplaced)+" / "+mm(clean))
	paint(4,.8,false)
	expect_visible("candy l4",["fair_toffee","fair_sugar"],["fair_camera"])
	var sugar:=prop("fair_sugar")
	judge("candy sugar beads",sugar!=null and sugar.get_child_count()==3,"糖渍三粒",str(sugar.get_child_count() if sugar!=null else -1))
	root_gap=stick.global_position.distance_to(paw(0,-1))
	judge("candy l paw root",root_gap<=pr(0)+FUR,"用另一侧爪子擦时木签仍贴住原爪",mm(root_gap))
	# 读档复现基准：取第 4 行稳定态（须在少动效采样之前）
	var keep:=stick.global_position
	if OS.get_environment("SNB_DEBUG")!="":
		print("DBG4 stick=",stick.global_position," pawL=",paw(0,-1)," pawR=",paw(0,1)," sugar=",sugar.global_position," head1=",g.art.models[1].parts.head.global_position)
		print("DBG4 action=",d.action," hot=",d.stage.hot," base=",d.stage.base," m0=",g.art.models[0].position," m1=",g.art.models[1].position)
		print("DBG4 keep=",keep)
	# 少动效：第 0 行开局即咬后，签根仍贴爪（第 0 行仍是左爪持签）
	paint(0,.1,true)
	judge("candy low bitten",bitten.visible and not whole.visible,"少动效直接呈现咬后缺口",str(bitten.visible))
	root_gap=stick.global_position.distance_to(paw(0,-1))
	judge("candy low root",root_gap<=pr(0)+FUR,"少动效签根仍贴爪（左爪）",mm(root_gap))
	# 读档复现：不重放选择，直接落到第 4 行同状态（基准已在第 4 行采过）
	reset_to("candy",4)
	paint(4,.8,false)
	var again:=prop("fair_toffee")
	judge("candy save repro",again.global_position.distance_to(keep)<.006,"读档直达同帧状态",mm(again.global_position.distance_to(keep)))
	if OS.get_environment("SNB_DEBUG")!="":
		print("DBG4 repro stick=",again.global_position," m0=",g.art.models[0].position," base=",d.stage.base," action=",d.action)

func write_report()->void:
	var head:="## 雪夜夜市四摊 独立回归（snow_night_bites）\n\n"
	head+="- 被测：`game/snow_street/tale_market.gd`（入口 `game/snow_street/life.tscn`）\n"
	head+="- 方式：无头测量，不截图；判据=爪心到持点/包围盒距离 ≤ 爪半径（保守短轴 13 像素）+ %.0fmm 毛边容差\n"%[FUR*1000]
	head+="- 支付：真实 choose 走摊位购买，回落 %d 次；检查 %d 项，paint %d 次\n"%[pay_fallbacks,checks,paints]
	var body:String="\n".join(rows)
	var tail:=""
	if fails.is_empty():
		tail="\n\n结论：全部通过。\n"
	else:
		tail="\n\n## 失败 %d 项\n\n"%fails.size()+"\n".join(fails)+"\n"
	var f:=FileAccess.open(folder+"report.md",FileAccess.WRITE)
	if f!=null:
		f.store_string(head+"\n```\n"+body+"\n```\n"+tail)
	else:
		push_error("无法写 report.md")
	var m:=FileAccess.open(folder+"measures.log",FileAccess.WRITE)
	if m!=null:m.store_string(body+"\n"+tail)
	print("checks=%d fails=%d paints=%d"%[checks,fails.size(),paints])
	for x in fails:print(x)
	for x in notes:print("NOTE "+x)
	g.queue_free()
	await process_frame
	await create_timer(.16).timeout
	quit(1 if fails.size()>0 else 0)
