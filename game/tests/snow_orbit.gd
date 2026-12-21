extends SceneTree
## 所有地点按同一角速度转一整圈。头部距离、跳变与批次可见性独立于渲染截图。
func _initialize()->void:run.call_deferred()

func run()->void:
	var app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.checkpoint=[]
	app.reset_camera()
	var count:=0
	var failed:=0
	var stats:={}
	var worst:=0.
	var closest:=INF
	for key in app.sim.Plan.PLACES:
		var info:Array=app.sim.Plan.PLACES[key]
		var zone:int=info[0]
		var a:Dictionary=app.sim.actor()
		a.zone=zone
		a.p=Vector2(info[1],info[2])
		app.yaw=0.
		app._update_view()
		var prev:Vector3=app.camera.position
		for i in 144:
			app.yaw=i*TAU/144.
			app._update_view(.025)
			var pos:Vector3=app.camera.position
			var distance:=pos.distance_to(app.focus())
			var stride:=prev.distance_to(pos)
			if not pos.is_finite() or distance<1.30 or stride>.98:
				printerr("FAIL ",key," step ",i," distance ",distance," movement ",stride)
				failed+=1
			closest=minf(closest,distance)
			worst=maxf(worst,stride)
			prev=pos
			count+=1
		if not stats.has(zone):
			var batches:=0
			var instances:=0
			for part in app.find_children("*","MultiMeshInstance3D",true,false):
				if part.is_visible_in_tree():
					batches+=1
					instances+=part.multimesh.instance_count
			stats[zone]=[batches,instances]
	print("Visible MultiMesh batches and instances ",stats)
	print("Orbit ",count," positions, nearest ",closest,", largest step ",worst,", failures ",failed)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
