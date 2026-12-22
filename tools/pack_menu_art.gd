extends SceneTree
## 从原图生成菜单贴图。--check 只验证图集和已保存资源的一致性。
func _initialize() -> void:
	var verify := "--check" in OS.get_cmdline_user_args()
	for i in 5:
		var source := ProjectSettings.globalize_path("res://../docs/圣诞小屋/菜单图集/%d.png" % i)
		var im := Image.load_from_file(source)
		if im == null or im.is_empty() or im.get_width() != im.get_height():
			push_error("请检查菜单原图 " + source)
			quit(1)
			return
		var target := "res://snow_street/menu%d.res" % i
		if im.generate_mipmaps() != OK:
			push_error("无法生成缩略层 " + source)
			quit(1)
			return
		if verify:
			var tex := load(target) as Texture2D
			if not tex or tex.get_image().get_data() != im.get_data():
				push_error("图集与原图不一致 " + target)
				quit(1)
				return
		elif ResourceSaver.save(ImageTexture.create_from_image(im), target, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("无法写入 " + target)
			quit(1)
			return
		print(target, " ", im.get_size())
	quit()
