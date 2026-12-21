extends SceneTree
func _initialize():run.call_deferred()
func run():
	var menu=load("res://play_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene=menu
	if menu.buttons.size()!=13:quit(1);return
	var titles:={}
	for b in menu.buttons:
		if not load(b.get_meta("scene")) is PackedScene or titles.has(b.text):
			quit(2)
			return
		titles[b.text]=b
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png("res://builds/verify/north-window/ten-menu.png")!=OK:quit(3);return
	titles["雪灯电玩城"].pressed.emit()
	await scene_changed
	if current_scene.sim.actor().tasks.is_empty() or has_meta("arcade_fast") or current_scene.sim.actor().p.x> -46.:
		quit(4)
		return
	print("Play menu 13 / arcade direct / ",current_scene.scene_file_path)
	quit()
