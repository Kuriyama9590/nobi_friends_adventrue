extends SceneTree
## 无头验证实际场景。通行面不含木廊高度，从 CPU 缓冲逐件还原外接框，连暖盖抬起也要让开。
const Life=preload("res://snow_street/life.tscn")
const Garden=preload("res://snow_street/patch_garden.gd")
const Radii=preload("res://snow_street/party_spacing.gd").RADIUS
var checks:=0
var failed:=0
var samples:=0
var rack_edge:=-INF
var deck_edge:=INF
var pot_edge:=INF
var road_edge:=INF
var hits:=[0,0,0,0,0,0]
var boxes:Array[AABB]=[]
var boards:=0

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1

func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	root.push_input(e,true)

func run_edge(game,z:float,pace:float)->void:
	var sim=game.sim
	var actor:Dictionary=sim.people[2]
	actor.zone=3
	actor.p=Vector2(4.1,z)
	sim.pace=pace
	game.yaw=0.
	var gap:=INF
	var valid:=true
	var stop:=Vector2.ZERO
	for k in 24:
		if k==0:
			key(KEY_SHIFT,true)
			key(KEY_A,true)
		if k==14:
			key(KEY_A,false)
			key(KEY_SHIFT,false)
			stop=actor.p
		if k==17:key(KEY_D,true)
		game._process(.06/pace)
		var p:Vector2=actor.p
		valid=valid and actor.zone==3 and sim.nav.allows(3,p)
		for box in boxes:
			var q:=p.clamp(Vector2(box.position.x,box.position.z),Vector2(box.end.x,box.end.z))
			gap=minf(gap,p.distance_to(q)-Radii[2])
	key(KEY_D,false)
	print("BIBI pace=",pace," stop=",stop," gap=",gap)
	check(valid and stop.x<3.6 and absf(stop.y-z)<.001 and actor.p.x>stop.x+.3,"Shift+A 触边、D 折返")
	check(gap>.05,"实跑留出 Bibi 全身半径与 5 厘米余量")

func boundary(sim)->void:
	# 扫过通行区西缘，尤其是北两箱之间的折角，检查可读入的旧站位。
	var least:=INF
	for k in range(-825,-49):
		var z:=k*.01
		var x:=2.9
		while x<=3.55 and not sim.nav.allows(3,Vector2(x,z)):x+=.01
		var p:=Vector2(x,z)
		for box in boxes:
			var q:=p.clamp(Vector2(box.position.x,box.position.z),Vector2(box.end.x,box.end.z))
			least=minf(least,p.distance_to(q)-Radii.max())
	print("EDGE min=",least)
	check(least>.08,"逐厘米检查可行走区域与最大角色半径")

func inspect_box(a:AABB,label:String)->void:
	if a.position.x>3.5 or a.end.x<.3 or a.position.z>-.2 or a.end.z< -9.1 or a.end.y<.055 or a.position.y>1.95:return
	samples+=1
	if "Woodrack" in label:rack_edge=maxf(rack_edge,a.end.z)
	if a.size.z>1.8 and a.size.x<.28 and absf(a.end.y-.45)<.02:
		deck_edge=minf(deck_edge,a.position.z)
		boards+=1
	if a.position.x>.25 and a.end.x<3. and a.position.z> -2.4 and a.position.y>.41 and a.end.y<1.7:pot_edge=minf(pot_edge,a.position.z)
	if a.size.x>1.7 and a.size.z>.5 and a.end.y<=.1 and a.position.x>2.8:road_edge=minf(road_edge,a.position.x)
	for i in boxes.size():
		if boxes[i].grow(.075).intersects(a):
			hits[i]+=1
			if hits[i]<6:print("OVERLAP ",i+1," ",label," ",a.position," to ",a.end)

func scan(part:MultiMeshInstance3D,own:bool)->void:
	var mm:=part.multimesh
	if mm==null or not mm.mesh:return
	var data:=mm.buffer
	var stride:=12+(4 if mm.use_colors else 0)+(4 if mm.use_custom_data else 0)
	var bound:=mm.mesh.get_aabb()
	# town.gdshader 的圆角块用 ±2 编码角点，顶点着色时恢复为 ±0.5 的实际尺寸。
	if bound.size.x>3.9 and bound.size.is_equal_approx(Vector3.ONE*4.):
		bound=AABB(-Vector3.ONE*.5,Vector3.ONE)
	for k in range(0,data.size(),stride):
		var p:=Vector3(data[k+3],data[k+7],data[k+11])
		var basis:=Basis(Vector3(data[k],data[k+4],data[k+8]),Vector3(data[k+1],data[k+5],data[k+9]),Vector3(data[k+2],data[k+6],data[k+10]))
		var box:=part.global_transform*Transform3D(basis,p)*bound
		if own:
			var closest:=0
			for i in 4:
				if absf(p.z-Garden.BOX_Z[i])<absf(p.z-Garden.BOX_Z[closest]):closest=i
			boxes[closest]=boxes[closest].merge(box)
		else:inspect_box(box,str(part.get_path()))

func run()->void:
	var game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	var patch:Node3D=game.garden_art.root
	for i in 4:
		var lid:MeshInstance3D=game.garden_art.lids[i]
		var bounds:=lid.mesh.get_aabb().merge(lid.get_node("Glass").mesh.get_aabb())
		var swept:=lid.global_transform*bounds
		for step in 20:
			var tilt:=Basis(Vector3.BACK,.39*(step+1)/20.).scaled_local(lid.scale)
			swept=swept.merge(patch.global_transform*Transform3D(tilt,lid.position)*bounds)
		boxes.append(swept)
	for part:MultiMeshInstance3D in patch.find_children("*","MultiMeshInstance3D",true,false):scan(part,true)
	for i in Garden.PERENNIALS.size():
		var plant:MeshInstance3D=game.garden_art.perennials[i]
		var extent:=plant.global_transform*plant.mesh.get_aabb()
		for stage in range(Garden.EMPTY,Garden.READY+1):
			for wet in [false,true]:
				var mesh:Mesh=game.garden_art.parts.perennial(i+Garden.BOXES,stage,wet)
				extent=extent.merge(plant.global_transform*mesh.get_aabb())
		boxes.append(extent)
		print(Garden.NAMES[i]," ",extent.position," to ",extent.end)
	for branch in ["House","Garden","Ground","Evening","Neighbors"]:
		var node:Node3D=game.district.get_node(branch)
		for part:MultiMeshInstance3D in node.find_children("*","MultiMeshInstance3D",true,false):
			if not patch.is_ancestor_of(part) and part.visible:scan(part,false)
		for item:MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
			if not patch.is_ancestor_of(item) and item.mesh and item.visible:
				inspect_box(item.global_transform*item.mesh.get_aabb(),str(item.get_path()))
	print("PACK deck=",deck_edge," boards=",boards," flowerpot=",pot_edge," rack=",rack_edge," path=",road_edge)
	check(boards>=10 and is_finite(deck_edge) and deck_edge-boxes[0].end.z>.28,"木廊净距")
	check(is_finite(pot_edge) and pot_edge-boxes[0].end.z>.4,"花盆净距")
	check(is_finite(rack_edge) and boxes[3].position.z-rack_edge>.5,"北柴架净距")
	for i in 4:
		print("BOX ",i+1," ",boxes[i].position," to ",boxes[i].end)
		check(boxes[i].position.y<.06 and boxes[i].end.y>1.3,"含箱底与揭盖扫过空间")
		check(is_finite(road_edge) and road_edge-boxes[i].end.x>.1,"与石板路有净距")
		check(hits[i]==0,"第 %d 号箱与旧摆件无交叠"%[i+1])
		if i>0:check(boxes[i-1].position.z-boxes[i].end.z>.15,"相邻两箱有净距")
	for i in [Garden.TREE,Garden.TEA]:
		var b:=boxes[i]
		check(hits[i]==0 and b.position.x>=.4 and b.position.z-rack_edge>.5,"与柴架和旧摆件净距 "+Garden.site(i))
		check(b.end.y>(1.4 if i==Garden.TREE else .5) and b.position.y<.06,"树冠、花朵和底座 "+Garden.site(i))
		for j in i:check(not b.grow(.08).intersects(boxes[j]),"各阶段不碰 "+Garden.site(j))
	boundary(game.sim)
	game.sim.days.tale.key="end"
	game.sim.date=25
	game.sim.minutes=780.
	game.tale.complete()
	game.sim.teams=[[0],[1],[2],[3],[4]]
	game.sim.selected=2
	for i in 5:game.sim.clear(i)
	for pace in [1.,2.]:
		for z in Garden.BOX_Z+[-4.35,-5.71,-7.07,-7.29]:run_edge(game,z,pace)
	print("snow_patch_garden_clearance checks=",checks," failures=",failed," samples=",samples," hits=",hits)
	game.queue_free()
	await process_frame
	await create_timer(.23).timeout
	quit(1 if failed else 0)
