extends SceneTree
## 从立体样角的表情画布导出离线分镜用的笔触，不重建角色模型。
const Studio = preload("res://nobi_study/friends.gd")
const Rabbit = preload("res://nobi_study/nobi.gd")
const Carrot = preload("res://nobi_study/yesbi.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var images := []
	var indices := []
	for hero in Studio.HEROES:
		var actor = Carrot.new() if hero=="Yesbi" else Rabbit.new()
		actor.hero = hero
		root.add_child(actor)
		var row := {}
		var faces := ["pout","beam","wow","sleep","laugh","squeeze","inhale","chew","shy","wink"]
		if hero=="Banban":
			faces.append_array(["blink","puzzled"])
		for face in faces:
			actor.animate({},face,0.0,false)
			for frame in 2: await RenderingServer.frame_post_draw
			var image:Image = actor.canvas.get_texture().get_image()
			if not image or not image.get_used_rect().has_area():
				quit(1)
				return
			image.resize(384,384,Image.INTERPOLATE_LANCZOS)
			var png := Marshalls.raw_to_base64(image.save_png_to_buffer())
			if not images.has(png): images.append(png)
			row[face] = images.find(png)
		indices.append(row)
		actor.queue_free()
	var out := FileAccess.open("res://../docs/圣诞小屋/动作表情.js",FileAccess.WRITE)
	if not out:
		quit(1)
		return
	out.store_line("// 由 tools/export_christmas_faces.gd 从立体样角导出。")
	out.store_line("const storyFaces="+JSON.stringify({"png":images,"index":indices}))
	print("expression textures ",images.size()," bytes ",out.get_position())
	out.close()
	quit()
