extends SceneTree
## Banban 的四张随手拍。使用游戏自己的场景、衣服和道具，拍摄不载入玩家存档。
## 在不可见桌面以 1600×900 启动，输出 4 格定格照片。检查后由开发者更新资源。
const Props=preload("res://snow_street/tale_snacks.gd")
const OUT="res://builds/verify/evening23/contact/"
var g
var st
var sim
var film:=Image.create(1024,576,false,Image.FORMAT_RGB8)
var count:=0
var bad:=0
func _initialize()->void:
	if DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" or not "evening23" in OS.get_user_data_dir() or "--isolated" not in OS.get_cmdline_user_args():quit(2);return
	work.call_deferred()

func room(key:String)->void:
	g.tale.reset()
	g.tale.st.key=key
	g.tale.st.line=0
	g.tale.go_to(true)
	g._update_view()
	g.ui.hide()
	st.clear()
	st.t=3.65
	st.age=.33
	st.low=true
	st.hot=""
	st.line=0
	st.speaker=-1
	st.marked.clear()
	st.is_beat=false
	for n in g.art.models+g.art.shadows+g.art.bags+g.art.icons+g.art.dots:n.hide()
	g.art.ring.hide()

func tile(pic:Image)->void:
	pic.convert(Image.FORMAT_RGB8)
	pic.resize(512,288,Image.INTERPOLATE_LANCZOS)
	film.blit_rect(pic,Rect2i(0,0,512,288),Vector2i(512*(count%2),288*(count/2)))
	count+=1

func shoot(name:String,roll:=.0)->void:
	g.camera.position=st.eye
	g.camera.look_at(st.center)
	g.camera.rotate_object_local(Vector3.BACK,roll)
	g.camera.h_offset=0.
	g.camera.v_offset=0.
	g.camera.fov=st.zoom
	for j in 4:await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.save_png(OUT+name+".png")!=OK:bad+=1
	var w:=img.get_width()
	var h:=img.get_height()
	if name=="pair":
		tile(img.get_region(Rect2i(0,h/4,w/2,h/2)))
		tile(img.get_region(Rect2i(w/2,h/4,w/2,h/2)))
	else:tile(img)

func work()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.tale.begin()
	st=g.tale.stage
	sim=g.sim
	# 购物、取牛奶、煮汤都在拆节日衣袋之前。让定格与这次开局的日常毛衣相符。
	for a in sim.people:a.look=12
	g.tick(0.)
	room("market")
	st.place(6.17,2.81,2.04,1.28,.59)
	st.zoom=68.
	st.actor(0,-.54,0.,.7,"carrot","beam")
	st.actor(1,.54,0.,-.5,"bag","smile")
	var c:Node3D=st.props.cached.carrot0_0
	c.position+=Vector3(.441,.015,.036)
	c.scale*=2.48
	c.rotation=Vector3(-.04,.14,2.63)
	await shoot("pair")
	room("milk")
	st.place(8.96,2.8,1.32,.8,.7)
	st.zoom=42.
	st.actor(2,.02,0.,.05,"","wink",1)
	# 相机让 Banban 抱在怀里，尾巴从取景框右下角扫进来。
	st.actor(3,.818,.353,1.63,"","wow",0,.144)
	var cat:Node3D=g.art.models[3]
	var tail:Node3D=cat.parts.tail
	var tip:Node3D=tail.duplicate()
	g.add_child(tip)
	tip.global_transform=tail.global_transform.translated(Vector3(-.077,0.,.132))
	cat.hide()
	g.art.shadows[3].hide()
	await shoot("tilt",-.28)
	tip.queue_free()
	room("pot")
	st.place(14.,4.66,1.77,1.569,1.614)
	st.zoom=22.
	st.actor(4,.147,-.43,-.09,"","grin",1,1.338)
	g.art.supper.stir(g.art.models[4],.72,st.t)
	await shoot("ladle",.063)
	if count!=4:bad+=1
	film.save_png(OUT+"sheet.png")
	var texture:=ImageTexture.create_from_image(film)
	if ResourceSaver.save(texture,OUT+"memory_cards.res",ResourceSaver.FLAG_COMPRESS)!=OK:bad+=1
	print("MEMORIES ",count," errors ",bad)
	g.queue_free()
	await process_frame
	quit(bad)
