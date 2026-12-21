extends SceneTree
## 仅通过隔离桌面 -Detail 运行。用实际试玩实例与样角实例比对两侧。
const OUT:="res://builds/verify/north-window/ten-"
var app
var sim
var before:=false
var skull=preload("res://nobi_study/bibi_turn.res")
func _initialize():run.call_deferred()

func snap(key:String):
	for i in 3:await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OUT+("interim-" if before else "")+key+".png")!=OK:push_error(key)

func view(key:String,from:Vector3,to:Vector3,fov:float):
	app.camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	app.camera.position=from
	app.camera.fov=fov
	app.camera.look_at(to)
	await snap(key)

func check_bibi():
	var hero=app.art.models[2]
	if hero.hero!="Bibi" or hero.parts.head.get_child(0).mesh!=skull:push_error("头模不一致")
	print("Bibi ",hero.parts.head.get_child(0).mesh.resource_path," ",hero.parts.head.scale," ",hero.scale)

func studio_cleanup(actor,slot:int):
	app.art.wardrobe.change(actor,slot,0)

func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	sim=app.sim
	before=not app.get_node("Rooms").has_node("Together")
	sim.minutes=1080.
	for i in 5:sim.people[i].zone=2;sim.people[i].p=Vector2(6,5)
	app._update_view()
	app.art.hide()
	await view("beds",Vector3(6,8.3,7.06),Vector3(6,4.4,2.58),47.)
	await view("cloth",Vector3(4.4,5.85,4.56),Vector3(5.25,4.55,2.97),46.)
	sim.done.folded=true
	app._update_view()
	await view("fold",Vector3(5.1,5.9,5.4),Vector3(5.94,4.72,2.61),42.)
	sim.done.folded=false
	sim.done.shared_bed=true
	app._update_view()
	await view("big",Vector3(6,8.3,7.06),Vector3(6,4.4,2.58),47.)
	sim.done.folded=true
	app._update_view()
	await view("bundle",Vector3(6,8.3,7.06),Vector3(6,4.4,2.58),47.)
	app.art.show()
	if not before:
		sim.sleep_together()
		for i in 150:
			app._process(.055)
			if sim.actor().busy=="睡觉":break
		if not sim.people.all(func(a):return a.busy=="睡觉"):push_error("未入睡")
		check_bibi()
		await snap("sleep")
		await view("close",Vector3(6.1,7.35,3.75),Vector3(5.95,4.62,2.47),49.)
		await view("side",Vector3(3.2,6.45,4.88),Vector3(5.89,4.76,2.5),50.)
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=3
		sim.people[i].p=Vector2(13.75,-4.9)
	app._update_view()
	app.art.hide()
	await view("pool",Vector3(15.,5.67,-.04),Vector3(17.5,.48,-5.02),47.)
	await view("stone",Vector3(18.07,1.43,-5.5),Vector3(19.53,.69,-6.63),50.)
	app.art.show()
	for i in 5:sim.people[i].busy="泡澡 · 温泉"
	app._update_view()
	check_bibi()
	await snap("bath")
	await view("bibi-bath",Vector3(17.15,2.86,-2.62),app.art.models[2].position+Vector3.UP*.52,35.)
	var aim:Vector3=app.art.models[2].position+Vector3.UP*.56
	await view("front",aim+Vector3(-.95,2.6,.9),aim,28.)
	await view("back",aim+Vector3(.9,2.6,-1.16),aim,28.)
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=0
		sim.people[i].p=Vector2(10,22.75)+app.Sim.LINE[i]
		sim.people[i].face=PI*.5
	sim.selected=2
	app._update_view()
	check_bibi()
	await view("street",Vector3(10,1.65,29.46),Vector3(10,.56,22.75),29.)
	var hero=app.art.models[2]
	var studio=load("res://nobi_study/friends.tscn").instantiate()
	root.add_child(studio)
	studio.set_process(false)
	studio.hud.hide()
	studio.bg.hide()
	studio.select_hero(2)
	var ref=studio.models[2]
	if ref.parts.head.get_child(0).mesh!=skull:push_error("样角头模不一致")
	var pose=hero.parts.head.scale
	var ref_pose=ref.parts.head.scale
	print("Preview vs life head scale ",ref_pose," / ",pose)
	ref.reparent(app)
	root.remove_child(studio)
	studio.free()
	app.camera.make_current()
	app.camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	app.camera.size=1.82
	app.camera.position=Vector3(0,15.62,5)
	app.camera.look_at(Vector3(0,15.62,0))
	app.scenery.background_mode=Environment.BG_COLOR
	app.scenery.background_color=Color("fbebdc")
	app.district.hide()
	app.snow.hide()
	app.outdoors.hide()
	app.glints.hide()
	var second=app.art.models[0]
	app.art.wear(0,0)
	app.art.wear(2,0)
	check_bibi()
	var actors=[ref,hero,second]
	for j in 5:studio_cleanup(ref,j+1)
	for i in 3:
		var m=actors[i]
		m.position=Vector3((i-1)*.96,15,0)
		m.scale=Vector3.ONE*(1.06/211.)
		m.animate({},"smile",.86,false)
		m.show()
	for j in [90,-90,0,180,65]:
		for m in actors:m.rotation.y=deg_to_rad(j)
		await snap("compare"+str(j))
	for j in 5:app.art.wardrobe.change(ref,j+1,app.art.outfit(2,3)[j])
	app.art.wear(2,3)
	for j in [90,-90,72,110]:
		for m in actors:m.rotation.y=deg_to_rad(j)
		await snap("cap"+str(j))
	if FileAccess.file_exists(OUT+"before-compare90.png"):
		await contact(["compare90","compare-90"],"profile")
		await contact(["cap90","cap-90"],"winter")
	app.queue_free()
	await process_frame
	print("Detail views saved")
	quit()

# 本地留有改前实拍时，按相同窗口裁切对照。旧模型无需进项目。
func contact(keys:Array,title:String):
	var panel:=ColorRect.new()
	panel.size=Vector2(1280,800)
	panel.color=Color("fcf3e6")
	root.add_child(panel)
	for col in 3:
		var label:=Label.new()
		label.text=["Bibi    调整前","Bibi    本次试玩","Nobi    参考"][col]
		label.position=Vector2(16+col*416,8)
		label.size=Vector2(416,52)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color",Color("236357" if col==1 else "544237"))
		label.add_theme_font_size_override("font_size",26)
		panel.add_child(label)
		for row in 2:
			var img:=Image.load_from_file(OUT+("before-" if col==0 else "")+keys[row]+".png")
			var tex:=TextureRect.new()
			tex.texture=ImageTexture.create_from_image(img.get_region(Rect2i((439 if row==0 else 397) if col<2 else 865,181 if title=="profile" else 142,408,414)))
			tex.position=Vector2(47+416*col,64+row*368)
			tex.scale=Vector2.ONE*.866
			panel.add_child(tex)
	await snap(title)
	panel.free()
