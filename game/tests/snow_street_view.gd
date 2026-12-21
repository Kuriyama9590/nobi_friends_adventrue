extends SceneTree
## 只能在不可见隔离桌面运行。
const OUT:="res://builds/verify/north-window/native-"
var app
var thumbnails:=Image.create(1280,1600,false,Image.FORMAT_RGBA8)
var index:=0
func _initialize()->void:run.call_deferred()
func photo(label:String)->void:
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image.save_png(OUT+label+".png")!=OK:
		quit(1)
		return
	image.resize(320,200,Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGBA8)
	thumbnails.blit_rect(image,Rect2i(0,0,320,200),Vector2i(index%4*320,floori(index/4.)*200))
	index+=1
	print(label," ",app.camera.position," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
func photo_overhead()->void:
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OUT+"overhead.png")!=OK:quit(1)

func run()->void:
	app=load("res://snow_street/street.tscn").instantiate()
	app.camera_file="res://builds/verify/north-window/photo-default.cfg"
	root.add_child(app)
	app.paused=true
	app.refresh()
	await photo("start")
	app.toggle_overhead()
	await photo_overhead()
	app.toggle_overhead()
	app.hud.hide()
	for name in app.SHOTS:
		app.choose(name)
		await photo(name)
	for label in app.CLOSE["街角小店"]:
		app.choose("街角小店")
		app.aim(app.CLOSE["街角小店"][label])
		await photo(label)
	app.choose("小庭园")
	app.set_night(true)
	app.aim(app.CLOSE["小庭园"]["听雪亭"])
	await photo("night")
	app.set_night(false)
	# 从正上方同时核对停车线、过街条纹和两端的等候区。
	app.choose("斑马线")
	app.change_phase(3.)
	for x in app.Cycle.CROSSINGS:
		app.aim([x,.05,26.8,8.8,0.,89.,48.])
		for j in 3:await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(OUT+"crossing-%d.png"%int(x))!=OK:
			quit(1)
			return
	app.choose("斑马线")
	app.rabbit_light()
	for t in [3.,11.]:
		app.change_phase(t)
		await photo("signal"+str(int(t)))
	app.choose("家门口")
	app.walk_at(Vector2(10,22.94),180.)
	app.raise_to(.8)
	app.height_panel.show()
	app.change_phase(3.)
	app.hud.show()
	await photo("short")
	app.hud.hide()
	app.choose("后院")
	app.aim(app.CLOSE["后院"]["温泉花坛"])
	await photo("pool")
	app.choose("桥与隧道")
	app.aim(app.CLOSE["桥与隧道"]["松雪隧道"])
	await photo("tunnel")
	app.watch_traffic(false)
	await photo("driving")
	app.watch_traffic(true)
	await photo("bridge")
	if thumbnails.save_png(OUT+"views.png")!=OK:
		quit(1)
		return
	# 单独检查步行视高，避免俯瞰、店面镜头掩盖路上的遮挡。
	index=0
	thumbnails.fill(Color.BLACK)
	app.height_m=1.56
	for i in 12:
		var k:=floori(i*.5)
		app.walk_at(Vector2(-49,-31.5+7*k+(10 if k>=3 else 0)),90. if i%2==0 else -90.)
		await photo("摊位"+app.STALLS[i])
	for stop in [
		["门前",10,23,0],["北邻A",-3,-41,180],["北邻B",23,-41,180],["桥面",76,23,-90],
		["拱廊",-49,20,0],["广场",-49,-9,90],["便利店前",-51,31,180],["雪场",-37,50,180],
		["北口步行",-49,-37.5,0],["广场正门",-49,-43.3,0],["西窗",-57,-45.2,0],["东窗",-41,-45.2,0],
		["歇脚处前",-24.5,-40,180],["花园前",46.5,-40,180],["工房前",-54,48.5,180],["照相馆前",-34,31,180],
		["洗衣房前",48,48.5,180],["奶茶店前",47,31,180],["园门",6,48.25,180],["亭前",6,56.5,180]
	]:
		app.walk_at(Vector2(stop[1],stop[2]),stop[3])
		await photo(stop[0])
	if thumbnails.save_png(OUT+"walk.png")!=OK:
		quit(1)
		return
	print("Street views saved")
	quit()
