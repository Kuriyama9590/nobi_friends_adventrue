extends SceneTree
## 仅通过 tools/build_snow_street.ps1 -Arcade 在隔离桌面运行。
const OUT:="res://builds/verify/north-window/arcade-"
var app
var sheet:=Image.create(1280,1600,false,Image.FORMAT_RGBA8)
var count:=0
func _initialize()->void:run.call_deferred()

func photo(label:String)->void:
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OUT+label+".png")==OK)
	var thumb:=root.get_texture().get_image()
	thumb.resize(320,200,Image.INTERPOLATE_LANCZOS)
	thumb.convert(Image.FORMAT_RGBA8)
	if count<32:sheet.blit_rect(thumb,Rect2i(0,0,320,200),Vector2i(count%4*320,floori(count/4.)*200))
	count+=1
	print(label," ",app.camera.position)

func shot(label:String,p:Vector3,aim:Vector3)->void:
	app.camera.position=p
	app.camera.look_at(aim)
	await photo(label)

func run()->void:
	app=load("res://snow_street/street.tscn").instantiate()
	app.camera_file=OUT+"unused.cfg"
	root.add_child(app)
	app.set_process(false)
	app.hud.hide()
	app.snow.hide()
	app.camera.fov=68
	await shot("street",Vector3(-49,1.6,-35),Vector3(-49,4.3,-51))
	app.choose("街角小店")
	await photo("街侧")
	count-=1
	app.camera.fov=68
	app.set_night(true)
	await shot("north",Vector3(-54,4.9,-36.3),Vector3(-49,4,-51))
	app.set_night(false)
	for key in ["Roof","MusicLid","HallLid","Music","LowerFront","UpperFront","Shell"]:app.district.get_node(key).hide()
	app.district.get_node("Stairs").show()
	app.camera.fov=56
	await shot("hall",Vector3(-49,17,-43),Vector3(-49,0,-62))
	app.district.get_node("Music").show()
	await shot("music",Vector3(-49,22,-43),Vector3(-49,5,-62))
	app.queue_free()
	await process_frame
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	for name in ["街角歇脚处","静雪花园","电玩城广场","电玩城","抓娃娃","气垫球","兑换台","合影亭","上楼","双鼓舞台","观景窗","练习鼓","二楼电梯"]:
		var loc:Array=app.sim.Plan.PLACES[name]
		for i in 5:
			var a:Dictionary=app.sim.people[i]
			a.zone=loc[0]
			a.p=app.sim.position_for(a.zone,Vector2(loc[1],loc[2]),i)
			a.face=0.
		app._update_view()
		app.ui.render()
		await photo(name)
		if name in ["街角歇脚处","静雪花园","抓娃娃","合影亭","气垫球","双鼓舞台","观景窗","兑换台"]:
			app.interact()
			assert(app.arcade.active)
			await photo(name+"互动")
			if name in ["双鼓舞台","抓娃娃","气垫球"]:
				app.arcade.start()
				while app.arcade.phase=="loading":
					await process_frame
					app.arcade.prepare_music()
				app.arcade.track.stop()
				if name=="双鼓舞台":
					for note in app.arcade.song.notes:
						if note.t>=25.87:break
						if not note.cpu:app.arcade.song.hit(note.t,0,note.rim)
					app.arcade.t=25.87
				app.arcade.update_game(.02)
				await photo(name+"开局")
				if name=="双鼓舞台":
					app.arcade.t=app.arcade.song.duration
					app.arcade.update_game(.02)
					await photo("票根")
				elif name=="抓娃娃":
					app.arcade.axis=2
					app.arcade.caught=true
					app.arcade.update_game(.8)
					await photo("抓中")
			if name=="静雪花园":
				app.arcade.hide()
				await photo("冬日合影")
			app.arcade.leave()
		if name=="电玩城":
			app.ui.show()
			app.ui.show_page("出发")
			await create_timer(.38).timeout
			await photo("出发")
			app.ui.show_page("")
			app.ui.hide()
	assert(sheet.save_png(OUT+"sheet.png")==OK)
	app.sim.arcade.lamp=true
	for i in 5:
		app.sim.people[i].zone=1
		app.sim.people[i].p=Vector2(3.62+i,4.1)
	app._update_view()
	await shot("雪花小夜灯",Vector3(9.36,2.05,8.54),Vector3(11.62,1.78,7.977))
	print("Arcade views saved")
	quit()
