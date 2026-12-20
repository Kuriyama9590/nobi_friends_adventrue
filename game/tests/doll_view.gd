extends SceneTree
## 固定同一时刻、同一间现有客厅，仅改变观察角度。无需写入玩家存档。
const Home = preload("res://christmas/home.gd")
const Lens = preload("res://christmas/doll_camera.gd")
const OUT = "res://builds/verify/"
var home := Home.new()

func _initialize() -> void:
	run.call_deferred()

func capture(label: String) -> void:
	home.backdrop.update_size()
	for sprite in home.cast.sprites:
		sprite.basis = home.camera.basis
	for frame in 4: await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OUT+"doll-"+label+".png")!=OK:
		push_error(label)

func run() -> void:
	if DisplayServer.get_name()=="headless":
		home.free()
		quit()
		return
	var test_path := "user://doll-%s-%s"%[OS.get_process_id(),Time.get_ticks_usec()]
	home.save_path = test_path+".cfg"
	home.photo_path = test_path+".png"
	root.add_child(home)
	home.set_process(false)
	home.audio.sound_enabled(false)
	home.first_evening()
	home.move_in(2)
	home.editor.save()
	for i in 24: home._process(1./30.)
	root.msaa_2d = Viewport.MSAA_DISABLED
	home.hud.hide()
	home.camera_overlay.hide()
	await capture("original")
	var aspect := root.get_visible_rect().size.aspect()
	Lens.frame(home.camera,home.span,aspect)
	await capture("wide")
	var start := home.camera.global_transform
	var wide := home.camera.size
	Lens.frame(home.camera,home.span,aspect,home.points[1],1.)
	await capture("close")
	var close := home.camera.size
	Lens.frame(home.camera,home.span,aspect,home.points[1],0.)
	await capture("return")
	if FileAccess.file_exists(home.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(home.save_path))
	if home.camera.global_transform!=start or home.camera.size!=wide or close>=wide:
		push_error("取景返回与全景不符")
		quit(1)
		return
	print("DOLL preview ",home.span," ",home.camera.rotation_degrees)
	quit()
