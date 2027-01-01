extends SceneTree
## 第二批 07–09：街角热饮炉、木凳、两筐补货水果篮的局部避让专测。
## 只读正式 life.tscn 的真实网格与角色模型，不修改场景、位置或存档。
## 运行：Godot 4.8 --headless --audio-driver Dummy，APPDATA/LOCALAPPDATA/TEMP
## 必须落在本任务隔离目录（路径含 09-corner-walk），报告写 CORNER_OUT。

const Sim=preload("res://snow_street/life_state.gd")
const Walk=preload("res://snow_street/walk.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const Life=preload("res://snow_street/life.tscn")
const TARGETS=["HotDrinkStove","HotDrinkStool","RestockBasketA","RestockBasketB","WarmPavilion"]
const MIN_GAP:=.70
const BANDS:=[.33,.554]
const MAX_LOCAL_GAP:=.84
const DT:=1.0/60.0

var checks:=0
var failures:=0
var paths:Array=[]
var walk
var sim
var hulls:Dictionary={}
var bounds:Dictionary={}
var radii:Array=[]
var report:Dictionary={"targets":{},"audits":{}}

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not OS.get_user_data_dir().to_lower().replace("\\","/").contains("09-corner-walk"):
		printerr("拒绝运行：必须 headless + Dummy，且 user:// 位于 09-corner-walk 隔离目录")
		quit(2)
		return
	run.call_deferred()

func expect(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL "+label)
	return ok

func add_points(node:Node,seen:Dictionary,out:Array)->void:
	if node is MeshInstance3D:
		var mi:=node as MeshInstance3D
		if mi.mesh!=null and mi.is_visible_in_tree():
			_collect_mesh(mi.mesh,mi.global_transform,seen,out)
	elif node is MultiMeshInstance3D:
		var mmi:=node as MultiMeshInstance3D
		if mmi.multimesh!=null and mmi.multimesh.mesh!=null and mmi.is_visible_in_tree():
			var mm:=mmi.multimesh
			var stride:=12+(4 if mm.use_colors else 0)+(4 if mm.use_custom_data else 0)
			var buf:=mm.buffer
			for i in mini(mm.instance_count,buf.size()/stride):
				var o:=i*stride
				var local:=Transform3D(Vector3(buf[o],buf[o+1],buf[o+2]),
					Vector3(buf[o+4],buf[o+5],buf[o+6]),Vector3(buf[o+8],buf[o+9],buf[o+10]),
					Vector3(buf[o+3],buf[o+7],buf[o+11]))
				_collect_mesh(mm.mesh,mmi.global_transform*local,seen,out)
	for child in node.get_children():
		if child is Node3D:add_points(child,seen,out)

func _collect_mesh(mesh:Mesh,xf:Transform3D,seen:Dictionary,out:Array)->void:
	var faces:=mesh.get_faces()
	for i in range(0,faces.size(),3):
		for j in 3:
			var w:=xf*faces[i+j]
			var key:=Vector2i(roundi(w.x*10000),roundi(w.z*10000))
			if not seen.has(key):
				seen[key]=true
				out.append(Vector2(w.x,w.z))

func cross(a:Vector2,b:Vector2,c:Vector2)->float:
	return (b-a).cross(c-a)

func convex_hull(points:Array)->PackedVector2Array:
	points.sort_custom(func(a,b):return a.x<b.x or (a.x==b.x and a.y<b.y))
	var lower:Array=[]
	for p in points:
		while lower.size()>=2 and cross(lower[lower.size()-2],lower.back(),p)<=1e-8:lower.pop_back()
		lower.append(p)
	var upper:Array=[]
	for k in range(points.size()-1,-1,-1):
		var p:Vector2=points[k]
		while upper.size()>=2 and cross(upper[upper.size()-2],upper.back(),p)<=1e-8:upper.pop_back()
		upper.append(p)
	lower.pop_back()
	upper.pop_back()
	var result:=PackedVector2Array()
	result.append_array(PackedVector2Array(lower))
	result.append_array(PackedVector2Array(upper))
	return result

func hull_distance(p:Vector2,poly:PackedVector2Array)->float:
	var inside:=true
	var best:=INF
	for i in poly.size():
		var a:=poly[i]
		var b:=poly[(i+1)%poly.size()]
		var edge:=b-a
		var delta:=p-a
		if edge.cross(delta)<-1e-9:inside=false
		var t:=clampf(delta.dot(edge)/maxf(edge.length_squared(),1e-12),0.,1.)
		best=minf(best,p.distance_to(a+edge*t))
	return 0. if inside else best

func gather_geometry(game)->void:
	var art:=game.district.get_node_or_null("GardenCornerArt") as Node3D
	expect(art!=null,"真实场景含 GardenCornerArt")
	if art==null:return
	for name in TARGETS:
		var node:=art.get_node_or_null(name) as Node3D
		if not expect(node!=null,name+" 实装"):
			continue
		var seen:Dictionary={}
		var points:Array=[]
		add_points(node,seen,points)
		var poly:=convex_hull(points)
		hulls[name]=poly
		var mn:=Vector2(INF,INF)
		var mx:=Vector2(-INF,-INF)
		for q in poly:
			mn=mn.min(q)
			mx=mx.max(q)
		bounds[name]=[mn,mx]
		expect(poly.size()>=3,name+" 有有效二维凸包")

func measure_radii(game)->void:
	expect(game.art!=null and game.art.models.size()==5,"五只真实角色模型在场")
	if game.art==null:return
	for i in 5:
		var m:Node3D=game.art.models[i]
		var inv:=m.global_transform.affine_inverse()
		var maxr:=0.
		for part in m.find_children("*","MeshInstance3D",true,false):
			var mi:=part as MeshInstance3D
			if mi.mesh==null:continue
			var box:=mi.mesh.get_aabb()
			var rel:=inv*mi.global_transform
			for k in 8:
				var c:=Vector3(box.end.x if k&1 else box.position.x,
					box.end.y if k&2 else box.position.y,box.end.z if k&4 else box.position.z)
				var v:=rel*c
				maxr=maxf(maxr,sqrt(v.x*v.x+v.z*v.z))
		radii.append(maxr*m.scale.x)
	var widest:=0.
	for r in radii:widest=maxf(widest,r)
	expect(radii.size()==5 and widest>.65 and widest<.70,"实测五只最宽身位(耳帽) %.3f 在合理上限内"%widest)
	expect(Walk.CORNER_MARGIN>=widest,"局部避让 %.3f 覆盖最宽真实身位 %.3f"%[Walk.CORNER_MARGIN,widest])

func scan_footprints()->void:
	var widest:=0.
	for r in radii:widest=maxf(widest,r)
	for name in hulls:
		var poly:PackedVector2Array=hulls[name]
		var mn:Vector2=bounds[name][0]
		var mx:Vector2=bounds[name][1]
		var counts:=[0,0]
		var by_body:=0
		var near_any:=0
		var nearest:=INF
		var nearest_p:=Vector2.INF
		var allowed:=0
		var cx:=mn.x-1.
		while cx<=mx.x+1.0001:
			var cz:=mn.y-1.
			while cz<=mx.y+1.0001:
				var p:=Vector2(cx,cz)
				if walk.allows(p):
					allowed+=1
					var d:=hull_distance(p,poly)
					if d<nearest:
						nearest=d
						nearest_p=p
					for k in BANDS.size():
						if d<=BANDS[k]+1e-5:counts[k]+=1
					if d<=widest+1e-5:
						by_body+=1
						near_any+=1
					if d<MIN_GAP-.003:near_any+=1
				cz+=.05
			cx+=.05
		var entry={
			"hull_vertices":poly.size(),"allowed_scan_points":allowed,
			"count_le_033":counts[0],"count_le_0554":counts[1],
			"count_le_widest_body":by_body,"violations":near_any,
			"nearest_allowed_gap":nearest,"nearest_allowed_point":[nearest_p.x,nearest_p.y],
			"center_allows":walk.allows(Vector2(mn.x+mx.x,mn.y+mx.y)*.5),
		}
		report["targets"][name]=entry
		expect(counts[0]==0,name+" 两档近身点数 <=.33: %d，<=.554: %d"%[counts[0],counts[1]])
		expect(counts[1]==0,name+" 0.554 档允许点必须清零")
		expect(by_body==0 and near_any==0,name+" 真实最宽身位 %.3f 内允许点 %d / 违规 %d"%[widest,by_body,near_any])
		expect(nearest>MIN_GAP-.003,name+" 最近允许点真净距 %.3f 不小于 %.3f"%[nearest,MIN_GAP])
		if name!="WarmPavilion":
			expect(nearest<=MAX_LOCAL_GAP,name+" 局部避让，最近允许点 %.3f <= %.2f"%[nearest,MAX_LOCAL_GAP])
			expect(not entry["center_allows"],name+" 中心不可站")
	var pav:=Vector2(52.8,-21.4)
	expect(not walk.at_garden_corner(pav),"暖亭不加入新局部阻挡")
	expect(not walk.allows(pav),"暖亭仍沿用原规则不可站")

func cold_path_probe()->void:
	var far:=Vector2(10,10)
	var local:=Vector2(-34.69,-32.45)
	for k in 1000:
		walk.at_garden_corner(far)
		walk.at_garden_corner(local)
	var n:=60000
	var t0:=Time.get_ticks_usec()
	var far_hits:=0
	for k in n:
		if walk.at_garden_corner(far):far_hits+=1
	var far_us:=Time.get_ticks_usec()-t0
	t0=Time.get_ticks_usec()
	var local_hits:=0
	for k in n:
		if walk.at_garden_corner(local):local_hits+=1
	var local_us:=Time.get_ticks_usec()-t0
	report["cold_path"]={"iterations":n,"far_us":far_us,"local_us":local_us,
		"far_ns_per_call":snappedf(float(far_us)*1000./n,.1),
		"local_ns_per_call":snappedf(float(local_us)*1000./n,.1)}
	expect(far_hits==0 and local_hits==n,"冷路径返回值稳定")
	expect(far_us<local_us,"远处早退 %dus 快于局部形状判定 %dus"%[far_us,local_us])

func new_team(pts:Array,hero:=0,solo:=false)->void:
	sim=Sim.new(paths)
	sim.teams=[[0],[1],[2],[3],[4]] if solo else [[0,1,2,3,4]]
	if not solo:sim.lead(hero)
	sim.history.clear()
	sim.manual=false
	sim.story=0.
	sim.meeting=false
	sim.pace=1.
	sim.time=0.
	sim.tracks_occupant=-1
	for i in 5:
		var a:Dictionary=sim.people[i]
		sim.clear(i)
		a.zone=0
		a.p=pts[i]
		a.face=0.
		a.stair=-1.
		a.auto=false
		a.moving=false
		a.waiting=false
		a.next_idle=1.0e9

func audit(res:Dictionary)->void:
	res["frames"]+=1
	for i in 5:
		var p:Vector2=sim.people[i].p
		res["samples"]+=1
		if sim.people[i].zone!=0 or not walk.allows(p):res["illegal"]+=1
		if not p.is_finite():
			res["illegal"]+=1
			continue
		for name in hulls:
			if name=="WarmPavilion":continue
			var d:=hull_distance(p,hulls[name])
			if d<res["min_gap"]:
				res["min_gap"]=d
				res["min_at"]=str(p)
			if d<MIN_GAP-.006:res["penetrations"]+=1

func frames(res:Dictionary,dir:Vector2,count:int,speed:=2.75)->void:
	var move:=dir.normalized()*speed if dir.length_squared()>.000001 else Vector2.ZERO
	for k in count:
		var prev:Array=[]
		for i in 5:prev.append(sim.people[i].p)
		sim.update(DT,move,true)
		for i in 5:
			if sim.people[i].p.distance_to(prev[i])>DT*(speed+.65)+.025:
				res["teleports"]+=1
		audit(res)

func blank_audit()->Dictionary:
	return {"frames":0,"samples":0,"illegal":0,"penetrations":0,"teleports":0,"min_gap":INF,"min_at":""}

func finish_audit(key:String,res:Dictionary)->void:
	report["audits"][key]=res
	expect(res["illegal"]==0,key+" 非法落脚 %d"%res["illegal"])
	expect(res["penetrations"]==0,key+" 身位穿入 %d 最近 %.3f@%s"%[res["penetrations"],res["min_gap"],res["min_at"]])
	expect(res["teleports"]==0,key+" 非连续位移 %d"%res["teleports"])

func manual_team()->void:
	var summaries:Array=[]
	for hero in 5:
		var start:=Vector2(-31.9,-37.15)
		var pts:Array=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
		var order:Array=[hero]
		for i in 5:
			if i!=hero:order.append(i)
		for rank in 5:pts[order[rank]]=start+Sim.LINE[rank]
		new_team(pts,hero)
		for p in pts:expect(walk.allows(p),"往返起点合法 "+str(p))
		var res:=blank_audit()
		var p0:Vector2=sim.people[hero].p
		frames(res,Vector2(0,1),115)
		var north:Vector2=sim.people[hero].p
		frames(res,Vector2(-1,0),50)
		var pushed:Vector2=sim.people[hero].p
		frames(res,Vector2(1,0),40)
		frames(res,Vector2(0,-1),115)
		frames(res,Vector2.ZERO,45)
		var end:Vector2=sim.people[hero].p
		var row={"hero":Sim.HEROES[hero],"start":[p0.x,p0.y],"north":[north.x,north.y],
			"at_basket":[pushed.x,pushed.y],"end":[end.x,end.y],"return_error":end.distance_to(p0)}
		summaries.append(row)
		expect(north.y>p0.y+4.5,"%s 北行实走 %.2fm"%[Sim.HEROES[hero],north.y-p0.y])
		expect(end.distance_to(p0)<.25,"%s 往返停转回位误差 %.3f"%[Sim.HEROES[hero],end.distance_to(p0)])
		finish_audit("roundtrip_%d"%hero,res)
	report["manual_roundtrips"]=summaries

func solo_start(p:Vector2)->void:
	var pts:Array=[]
	for i in 5:pts.append(Vector2(-31.9,-37.35-.12*i))
	pts[0]=p
	new_team(pts,0,true)
	expect(walk.allows(p),"单测起点合法 "+str(p))

func contact_and_detour()->void:
	# 巷道西墙。
	var res:=blank_audit()
	solo_start(Vector2(-35.35,-35.05))
	frames(res,Vector2(-1,0),55)
	var wall_p:Vector2=sim.people[0].p
	expect(wall_p.x>=-36.001 and wall_p.x<-35.35,"贴西墙推进停在边界 %s"%str(wall_p))
	finish_audit("push_alley_wall",res)
	report["push_alley_wall"]={"end":[wall_p.x,wall_p.y]}

	# 热饮炉：先向西侧压入，再沿圆角绕到北侧。
	res=blank_audit()
	solo_start(Vector2(-30.25,-35.18))
	frames(res,Vector2(1,0),60)
	var stove_p:Vector2=sim.people[0].p
	expect(stove_p.x<=-30.075 and stove_p.x>-30.12,"热饮炉西侧接触点 %s"%str(stove_p))
	frames(res,Vector2(0,1),52)
	frames(res,Vector2(1,0),22)
	var around_stove:Vector2=sim.people[0].p
	expect(around_stove.y>-34.15 and around_stove.x>-29.35,
		"贴炉绕行到北侧 %s"%str(around_stove))
	finish_audit("push_detour_stove",res)
	report["push_detour_stove"]={"contact":[stove_p.x,stove_p.y],"around":[around_stove.x,around_stove.y]}

	# 果篮 B：东侧顶住圆形边界，再向西北贴弧绕到北侧。
	res=blank_audit()
	solo_start(Vector2(-33.1,-31.9))
	frames(res,Vector2(-1,0),60)
	var basket_p:Vector2=sim.people[0].p
	expect(basket_p.x>-33.82 and basket_p.x<-33.70,"果篮 B 东侧接触点 %s"%str(basket_p))
	frames(res,Vector2(-.35,1),105)
	var around_basket:Vector2=sim.people[0].p
	expect(around_basket.y>-30.9 and around_basket.x<-34.15,
		"贴果篮绕到北侧 %s"%str(around_basket))
	finish_audit("push_detour_basket",res)
	report["push_detour_basket"]={"contact":[basket_p.x,basket_p.y],"around":[around_basket.x,around_basket.y]}

func auto_team_and_machine()->void:
	var start:=Vector2(-29.60,-36.80)
	var goal:=Vector2(-31.50,-28.80)
	var pts:Array=[start,Vector2(-30.80,-36.80),Vector2(-32.00,-36.80),
		Vector2(-33.20,-36.80),Vector2(-34.40,-36.80)]
	new_team(pts)
	for p in pts:expect(walk.allows(p),"自动队起点合法 "+str(p))
	var direct:=start.distance_to(goal)
	expect(not walk.clear(start,goal),"自动队起终点直线会撞新炉区，必须绕行")
	var route:PackedVector2Array=sim.nav.solve(0,start,goal)
	expect(route.size()>=2,"寻路返回绕行折线 %d 段"%route.size())
	var route_len:=0.
	var cur:=start
	var route_ok:=true
	for q in route:
		route_ok=route_ok and walk.clear(cur,q)
		route_len+=cur.distance_to(q)
		cur=q
	expect(route_ok and route_len>direct+.08,"绕行路线合法且确为绕行 %.3f>%.3f"%[route_len,direct])
	expect(sim.order(0,goal,"街角绕行"),"领队自动寻路订单入队 "+sim.message)
	var goals:Array=[]
	for i in 5:goals.append(sim.people[i].tasks[0].goal)
	var res:=blank_audit()
	var n:=0
	while n<1200 and sim.people.any(func(a):return not a.tasks.is_empty()):
		frames(res,Vector2.ZERO,1,3.35)
		n+=1
	frames(res,Vector2.ZERO,55,3.35)
	var arrived:=true
	for i in 5:arrived=arrived and sim.people[i].tasks.is_empty() and sim.people[i].p.distance_to(goals[i])<.12
	expect(arrived,"五人自动寻路全部到达 %s"%str(sim.people.map(func(a):return a.p)))
	finish_audit("auto_team_detour",res)
	report["auto_team_detour"]={"direct":direct,"route_length":route_len,"waypoints":route.size(),
		"frames":n,"goal":[goal.x,goal.y]}

	# 原歇脚热饮机：公共锚点、正面激活点和从街角实走到机前。
	var anchor:=Vector2(-24.5,-37.)
	expect(walk.allows(anchor),"原机台公共锚点仍可走")
	expect(Walk.MACHINES[0]==Vector2(-27.072,-33.886) and Walk.FRONTS[0]==Vector2.UP,
		"原机台坐标朝向未改")
	var front:=Vector2.INF
	var perp:=Vector2(-Walk.FRONTS[0].y,Walk.FRONTS[0].x)
	for dist in [.8,1.,1.2,1.5,1.8,2.1]:
		var lat:=-1.05
		while lat<=1.051:
			var p:Vector2=Walk.MACHINES[0]+Walk.FRONTS[0]*dist+perp*lat
			if walk.allows(p) and walk.machine_at(p)==0:front=p
			lat+=.15
		if front.is_finite():break
	expect(front.is_finite(),"原机台正面存在可站激活点")
	report["machine"]={"anchor":[anchor.x,anchor.y],"front":[front.x,front.y],
		"front_allows":walk.allows(front),"machine_at":walk.machine_at(front)}
	if front.is_finite():
		var pts2:Array=[Vector2(-31.9,-37.5),Vector2(-31.9,-37.62),Vector2(-31.9,-37.74),
			Vector2(-31.9,-37.86),Vector2(-31.9,-37.98)]
		new_team(pts2,0,true)
		expect(sim.order(0,front,"机前",false,"","",0.,true),"机前实走订单入队")
		res=blank_audit()
		n=0
		while n<1200 and not sim.people[0].tasks.is_empty():
			frames(res,Vector2.ZERO,1,3.35)
			n+=1
		expect(sim.people[0].p.distance_to(front)<.08 and walk.machine_at(sim.people[0].p)==0,
			"绕炉后到机前命中 %s"%str(sim.people[0].p))
		finish_audit("machine_approach",res)
		report["machine"]["frames"]=n

func shop_entrances()->void:
	var millet:=Shops.NAMES.find("麦穗巷")+Shops.FIRST
	expect(millet==10,"麦穗巷商户号稳定 %d"%millet)
	var street:=Shops.street(millet)
	var door:=Vector2.INF
	var x:=street.x-1.3
	while x<=street.x+1.3001 and not door.is_finite():
		var z:=street.y-1.3
		while z<=street.y+1.3001:
			var q:=Vector2(x,z)
			if walk.allows(q) and walk.on_threshold(q) and Shops.nearby(q)==millet:
				door=q
				break
			z+=.05
		x+=.05
	expect(door.is_finite(),"麦穗巷阈值门存在可站入口")
	expect(Shops.action(0,door).contains("麦穗巷"),"麦穗巷入口交互名正确 "+Shops.action(0,door))
	var route:PackedVector2Array=sim.nav.solve(0,Vector2(-31.9,-37.4),door)
	var route_ok:=not route.is_empty()
	var cur:=Vector2(-31.9,-37.4)
	for q in route:
		route_ok=route_ok and walk.clear(cur,q)
		cur=q
	expect(route_ok and cur.distance_to(door)<1e-5,"从街角可绕行到麦穗巷阈值门")
	var found_shops:Array=[]
	var missing:Array=[]
	for zone in range(Shops.FIRST,Shops.UPSTAIRS):
		if zone==Shops.DINER:continue
		var c:=Shops.street(zone)
		var hit:=false
		var xx:=c.x-1.25
		while xx<=c.x+1.2501 and not hit:
			var zz:=c.y-1.25
			while zz<=c.y+1.2501:
				var q:=Vector2(xx,zz)
				if walk.allows(q) and walk.on_threshold(q) and Shops.nearby(q)==zone:
					hit=true
					break
				zz+=.05
			xx+=.05
		if hit:found_shops.append(zone)
		else:missing.append(zone)
	expect(missing.is_empty(),"其余商店阈值入口未受新规则影响 缺失%s"%str(missing))
	report["shops"]={"millet_door":[door.x,door.y],"millet_action":Shops.action(0,door),
		"millet_route_waypoints":route.size(),"found_thresholds":found_shops.size(),"missing":missing}

func restore_probe()->void:
	var center_stool:=Vector2(-28.62,-35.34)
	var center_b:=Vector2(-34.69,-31.90)
	var old_legal:=Vector2(-29.9,-35.18)
	var old_stool_side:=Vector2(-29.05,-35.20)
	var center_a:=Vector2(-34.69,-32.45)
	var safe:=Vector2(-31.9,-35.18)
	var far_bad:=Vector2(-28.62,-30.)
	expect(walk.allows(old_legal,false) and not walk.allows(old_legal),"炉西旧合法点成为新阻挡")
	expect(walk.allows(old_stool_side,false) and not walk.allows(old_stool_side),"凳西旧合法点成为新阻挡")
	expect(walk.allows(center_a,false) and not walk.allows(center_a),"筐 A 旧合法中心成为新阻挡")
	expect(not walk.allows(center_stool,false) and not walk.allows(center_stool,true),"凳中心旧规则本就非法")
	expect(not walk.allows(center_b,false) and not walk.allows(center_b,true),"筐 B 中心旧规则本就非法")
	var r_stove:Vector2=walk.restore_point(old_legal)
	var r_stool:Vector2=walk.restore_point(old_stool_side)
	var r_a:Vector2=walk.restore_point(center_a)
	expect(walk.allows(r_stove) and r_stove.x<-30.0 and r_stove.distance_to(old_legal)<.30,
		"炉西旧点迁回最近西侧 %s"%str(r_stove))
	expect(walk.allows(r_stool) and r_stool.x<-29.0 and r_stool.distance_to(old_stool_side)<=1.02,
		"凳西旧点迁回主路最近外沿 %s"%str(r_stool))
	expect(walk.allows(r_a) and r_a.x>-33.90 and r_a.distance_to(center_a)<1.1,
		"筐 A 旧中心迁回可达东侧 %s"%str(r_a))
	expect(walk.restore_point(center_stool)==center_stool,"旧非法凳中心原样返回，不借新障碍救回")
	expect(walk.restore_point(center_b)==center_b,"旧非法筐 B 中心原样返回，不借新障碍救回")
	expect(walk.restore_point(far_bad)==far_bad and not walk.allows(far_bad),"旧非法远点不动")
	expect(walk.restore_point(safe)==safe and walk.allows(safe),"仍合法的附近站位原样不动")
	report["restore_point"]={"stove_west":[r_stove.x,r_stove.y],"stool_west":[r_stool.x,r_stool.y],
		"basket_a":[r_a.x,r_a.y],"stool_invalid_unchanged":walk.restore_point(center_stool)==center_stool,
		"basket_b_invalid_unchanged":walk.restore_point(center_b)==center_b}

	# 经实际存档入口验证：可救旧站位会迁移；旧规则非法的坏点仍拒载。
	var valid_pts:Array=[]
	for i in 5:valid_pts.append(Vector2(-31.9,-37.35-.12*i))
	new_team(valid_pts,0,true)
	sim.people[0].p=old_legal
	var good_path:="user://corner_old_legal.cfg"
	expect(sim.save_at(good_path),"隔离旧合法点存档写入")
	var loaded:=Sim.new(paths)
	expect(loaded.read_at(good_path),"隔离旧合法点存档读回")
	expect(loaded.nav.allows(0,loaded.people[0].p) and loaded.people[0].p.distance_to(old_legal)<.30,
		"实际读档把旧合法炉西点迁回 %s"%str(loaded.people[0].p))
	new_team(valid_pts,0,true)
	sim.people[0].p=center_stool
	var bad_path:="user://corner_old_invalid.cfg"
	expect(sim.save_at(bad_path),"隔离旧非法点存档写入")
	var rejected:=Sim.new(paths)
	expect(not rejected.read_at(bad_path),"旧非法凳中心存档仍拒载，不迁到新可站区")

func run()->void:
	var game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.music.enabled=false
	game.chatter.enabled=false
	game.eve.audio=false
	game.user_save="user://corner_probe_slot.cfg"
	game.autosave.bind(game.user_save,true)
	game.tale.begin_daily()
	game.checkpoint=[]
	game.sim.teams=[[0,1,2,3,4]]
	game.reset_camera()
	game._process(.06)
	game.district.show()
	for k in 5:await process_frame
	var district:Node=load("res://snow_street/district.scn").instantiate()
	paths=district.get_meta("paths")
	district.free()
	walk=Walk.new(paths)
	gather_geometry(game)
	measure_radii(game)
	game.queue_free()
	await process_frame
	if not hulls.is_empty():
		scan_footprints()
		cold_path_probe()
		manual_team()
		contact_and_detour()
		auto_team_and_machine()
		shop_entrances()
		restore_probe()
	report["checks"]=checks
	report["failures"]=failures
	report["user_data_dir"]=OS.get_user_data_dir()
	report["display_server"]=DisplayServer.get_name()
	report["audio_driver"]=AudioServer.get_driver_name()
	report["radii"]=radii
	report["corner_margin"]=Walk.CORNER_MARGIN
	report["bands"]=BANDS
	var out:=OS.get_environment("CORNER_OUT")
	if out.is_empty():out=ProjectSettings.globalize_path("user://")
	DirAccess.make_dir_recursive_absolute(out)
	var f:=FileAccess.open(out.path_join("snow_corner_walk.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	f.close()
	print("CORNER_RESULT checks=%d failures=%d report=%s" % [checks,failures,out.path_join("snow_corner_walk.json")])
	quit(1 if failures>0 else 0)
