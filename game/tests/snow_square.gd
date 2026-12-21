extends SceneTree
## 08 · 同一套广场规则用于漫步和生活。始终使用独立临时存档。
var checks:=0
var errors:=0

func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func _initialize()->void:run.call_deferred()

func run()->void:
	var app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	var sim=app.sim
	var slot:="user://qa_winter_08_square.cfg"
	for i in 5:
		sim.clear(i)
		var actor:Dictionary=sim.people[i]
		actor.zone=0
		actor.p=Vector2(-49+(3.93+i*.381)*(1 if i%2 else -1),-45.36)
	app._process(.016)
	var glow:PackedFloat32Array=app.surface.get_shader_parameter("tile_glow")
	for i in 46:
		expect(glow[i]==(1. if i in [0,24,2,26,4] else 0.),"踩亮第 %d 格"%i)
	for actor in sim.people:actor.p.y=-44.
	app._process(.08)
	expect(app.lit_tiles[0]>0. and app.lit_tiles[0]<1.,"离开后渐暗")
	for i in 13:app._process(.08)
	expect(not app.glowing and app.lit_tiles.count(0.)==46,"回到初始状态")
	for q in [-1.,1.]:
		var x:float=-49.+10.65*q
		var p:=Vector2(x,-49.6)
		var start:=Vector2(x,-45.36)
		var walk=sim.nav.street
		expect(not walk.allows(p) and walk.allows(start),"长椅与琴键边界")
		expect(walk.advance(start,Vector2(0,-6)).y>=-48.49,"快走不穿椅子")
		expect(walk.nearest(p).distance_to(p)<1.6,"旧站位就近落地")
		sim.clear(0)
		sim.people[0].p=p
		sim.queue(0,0,p,"散步")
		expect(sim.save_at(slot) and sim.read_at(slot),"读取更新前的长椅位置")
		expect(walk.allows(sim.people[0].p) and walk.allows(sim.people[0].tasks[0].goal),"行程与目标同时避让")
	app.queue_free()
	await process_frame
	await create_timer(.25).timeout
	print("Square ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
