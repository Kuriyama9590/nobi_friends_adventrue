extends SceneTree
## 只通过隔离桌面运行。近看摊车，再从入口、背街、上空复查日夜。
const OUT:="res://builds/verify/north-window/north-"
func _initialize()->void:run.call_deferred()

func run()->void:
	var app=load("res://snow_street/street.tscn").instantiate()
	app.camera_file=OUT+"unused.cfg"
	root.add_child(app)
	app.choose("北巷")
	app.paused=true
	app.hud.hide()
	app.clock=7.36
	app.tick(0.)
	var shots={
		"plaza":[-49,2.48,-37.1,12.77,180,1,63],
		"bear":app.CLOSE["北巷"]["抱鼓熊"],"lamp":[-39.4,2.4,-37.1,7.26,169,4,56],
		"west":app.SHOTS["北巷"],"row":app.CLOSE["北巷"]["夜市"],
		"hearth":app.CLOSE["北巷"]["围炉"],"sugar":[30,2,-46.7,8,20,4,56],
		"stand":[-16.65,1.43,-46.97,2.76,6,7,58],
		"noodle":[8.2,1.46,-51.07,2.77,-7,7,59],
		"bridge":app.CLOSE["北巷"]["桥下"],"metro":app.CLOSE["北巷"]["电车"],
		"road":[37.5,1.8,-57.77,0,68,0,69],
		"paper":[-21,2.9,-19,7.65,86,4,53],"garden":[41,2.4,-17.5,6.5,-84,4,59],
		"roof":[8,1.6,-47,58,-31,42,52],"sky":[-5,1.87,-41.6,0,-62,-16,60],
		"east":[48,2.5,-46.9,8.97,-21,3,61],"alley":[15,1.7,-44,0,0,-8,65],
		"city":[7,7,-59,95,10,32,50],"home":app.SHOTS["家门口"],
		"rear":[25,1.74,-56.3,0,-94,0,65],"tracks":[52,15.72,-53.42,0,69,16,61],
		"exit":[-49,1.68,-48.7,0,150,-2,63],"lane":[-15.4,2.59,-40.21,0,-59,5,61]
	}
	for night in [true,false]:
		app.set_night(night)
		var sheet:=Image.create(1280,1200,false,Image.FORMAT_RGB8)
		var i:=0
		for key in shots:
			app.aim(shots[key])
			for frame in 3:await process_frame
			await RenderingServer.frame_post_draw
			var picture:Image=root.get_texture().get_image()
			var prefix:=OUT+("night-" if night else "day-")
			if picture.save_png(prefix+key+".png")!=OK:quit(1);return
			picture.resize(320,200,Image.INTERPOLATE_LANCZOS)
			picture.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(picture,Rect2i(0,0,320,200),Vector2i(i%4*320,floori(i/4.)*200))
			i+=1
		if sheet.save_png(OUT+("night" if night else "day")+".png")!=OK:quit(1);return
	print("North views saved ",shots.size()*2)
	quit()
