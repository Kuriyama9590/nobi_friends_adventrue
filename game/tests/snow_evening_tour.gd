extends SceneTree
## 固定时间步，实际场景取帧。只通过隔离桌面运行。
const OUT="res://builds/verify/north-window/tour08/"
const FPS=24
const SEGMENT=96
func _initialize()->void:run.call_deferred()

func run()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var app=load("res://snow_street/street.tscn").instantiate()
	app.camera_file=OUT+"empty.cfg"
	root.add_child(app)
	app.set_process(false)
	app.hud.hide()
	app.clock=8.
	var shots=[
		[Vector3(-49,2.94,-35.97),Vector3(-50.1,2.57,-38.75),Vector3(-49,4.42,-51),74.],
		[Vector3(-64.9,3.09,-38.2),Vector3(-61.35,2.21,-39.25),Vector3(-50.33,4.37,-52),71.],
		[Vector3(1.68,4.8,29.83),Vector3(5.72,4.37,30.6),Vector3(11.27,3.32,15.7),57.],
		[Vector3(10.1,2.748,23.28),Vector3(14.85,2.415,23.47),Vector3(34,1.824,26.23),62.],
		[Vector3(-49,1.747,20.1),Vector3(-49,1.53,13.7),Vector3(-49,2.4,0),71.],
		[Vector3(6,1.35,35.5),Vector3(6,1.506,41.13),Vector3(6,1.729,51.4),55.],
		[Vector3(5.15,2.15,52.25),Vector3(6.32,1.8,53.67),Vector3(6,2.04,59.34),61.]
	]
	for j in shots.size():
		app.set_night(j!=0)
		var shot:Array=shots[j]
		app.camera.fov=shot[3]
		for i in SEGMENT:
			var t:=float(i)/(SEGMENT-1)
			app.tick(1./FPS)
			app.camera.position=shot[0].lerp(shot[1],.63*t+.37*smoothstep(0.,1.,t))
			app.camera.look_at(shot[2])
			app.snowfall(app.camera.position)
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_jpg(OUT+"%04d.jpg"%(j*SEGMENT+i),.966)!=OK:quit(1);return
		print("segment ",j+1)
	print("Evening tour saved ",shots.size()*SEGMENT)
	quit()
