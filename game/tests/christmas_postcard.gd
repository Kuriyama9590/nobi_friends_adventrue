extends SceneTree

## 圣诞小屋「明信片导出」的无窗口自测，覆盖 res://christmas/postcard.gd。
## 只写 user:// 下带进程号的临时目录，结束即删；不触碰真实的系统图片库和安卓相册。
## 安卓 MediaStore 分支需要真机，由主会话在集成后做隔离验证；本脚本只验证它在
## 桌面构建上按约定明确报失败，不虚报成功。

const PostcardPath := "res://christmas/postcard.gd"
const SelfPath := "res://tests/christmas_postcard.gd"
const ALBUM_FOLDER := "五小只的圣诞小屋"
const NAME_PREFIX := "圣诞小屋"

var checks := 0
var failed := 0
var temp_paths: Array[String] = []
var serial := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _initialize() -> void:
	if not ResourceLoader.exists(PostcardPath):
		check(false, "缺少 %s，等待主会话接入" % PostcardPath)
		_finish()
		return
	var Postcard = load(PostcardPath)
	if Postcard == null or not Postcard.can_instantiate():
		check(false, "%s 无法加载或不可实例化" % PostcardPath)
		_finish()
		return
	_check_shape(Postcard)
	_check_empty_and_null(Postcard)
	_check_export_roundtrip(Postcard)
	_check_never_overwrite(Postcard)
	_check_unwritable_target(Postcard)
	_check_android_branch_honest(Postcard)
	_check_relative_path(Postcard)
	_check_uid_deliverables()
	_finish()


func _check_shape(ScriptCls) -> void:
	var card = ScriptCls.new()
	check(card is RefCounted, "postcard.gd 应 extends RefCounted")
	check(card.has_method("export_picture"), "export_picture 方法存在")
	check(card.get("pictures_dir_override") != null, "测试注入口 pictures_dir_override 存在")


func _check_empty_and_null(ScriptCls) -> void:
	var card = ScriptCls.new()
	card.pictures_dir_override = _temp_dir("guard")
	var blank := Image.new()
	check(card.export_picture(blank).begins_with("保存失败"), "空白图片明确报失败")
	check(card.export_picture(null).begins_with("保存失败"), "空引用明确报失败")


func _check_export_roundtrip(ScriptCls) -> void:
	var card = ScriptCls.new()
	var base := _temp_dir("export")
	card.pictures_dir_override = base
	var message: String = card.export_picture(_test_image(4, 3, Color(0.8, 0.2, 0.4)))
	check(message.begins_with("已保存"), "成功以「已保存」开头：%s" % message)
	check(message.contains(ALBUM_FOLDER), "定位信息带相册文件夹名：%s" % message)
	var folder := base.path_join(ALBUM_FOLDER)
	var entries := _list_files(folder)
	check(entries.size() == 1, "临时相册里恰好一张 PNG，实际 %d 项：%s" % [entries.size(), entries])
	if entries.is_empty():
		return
	check(not entries[0].contains(".tmp"), "没有遗留临时文件：%s" % entries[0])
	check(message.contains(entries[0]), "定位信息指向真实文件名：%s" % message)
	var saved := folder.path_join(entries[0])
	var back := Image.new()
	check(back.load_png_from_buffer(FileAccess.get_file_as_bytes(saved)) == OK, "PNG 能读回")
	check(back.get_width() == 4 and back.get_height() == 3, "读回尺寸与原图一致")
	check(back.get_pixel(2, 1).is_equal_approx(Color(0.8, 0.2, 0.4)), "读回颜色与原图一致")


func _check_never_overwrite(ScriptCls) -> void:
	var card = ScriptCls.new()
	var base := _temp_dir("no-overwrite")
	card.pictures_dir_override = base
	var folder := base.path_join(ALBUM_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	## 标记文件用模块的命名格式（前缀 + 当前时间戳），制造最狠的同名冲突。
	var marker := folder.path_join("%s_%s.png" % [NAME_PREFIX, _stamp_now()])
	var marker_bytes := PackedByteArray([2, 0, 2, 6, 12, 19])
	var writer := FileAccess.open(marker, FileAccess.WRITE)
	if writer == null:
		check(false, "标记文件建不出来，跳过不覆盖检查：%s" % marker)
		return
	writer.store_buffer(marker_bytes)
	writer.close()
	var first: String = card.export_picture(_test_image(2, 2, Color(0, 0, 0)))
	var second: String = card.export_picture(_test_image(3, 3, Color(1, 1, 1)))
	check(first.begins_with("已保存") and second.begins_with("已保存"),
		"撞上已有同名文件时仍能另存成功：%s / %s" % [first, second])
	check(first != second, "两次导出定位信息不同（各自有独立文件）")
	var entries := _list_files(folder)
	check(entries.size() == 3, "标记文件加两张新图共 3 个文件，实际 %d：%s" % [entries.size(), entries])
	check(FileAccess.get_file_as_bytes(marker) == marker_bytes, "同名已有文件一个字节都没改")
	for entry in entries:
		check(not entry.contains(".tmp"), "没有遗留临时文件：%s" % entry)
		if entry == marker.get_file():
			continue
		var back := Image.new()
		check(back.load_png_from_buffer(FileAccess.get_file_as_bytes(folder.path_join(entry))) == OK,
			"新图 %s 是有效 PNG" % entry)


func _check_unwritable_target(ScriptCls) -> void:
	var card = ScriptCls.new()
	var base := _temp_dir("blocked")
	var blocker := base.path_join("占位.txt")
	var writer := FileAccess.open(blocker, FileAccess.WRITE)
	if writer == null:
		check(false, "占位文件建不出来，跳过不可写检查：%s" % blocker)
		return
	writer.store_string("挡路")
	writer.close()
	card.pictures_dir_override = blocker.path_join("子目录")
	var message: String = card.export_picture(_test_image(2, 2, Color.BLACK))
	check(message.begins_with("保存失败"), "目标不可写时明确报失败：%s" % message)
	check(_list_files(base).size() == 1, "失败路径不在临时目录留下杂物")


func _check_android_branch_honest(ScriptCls) -> void:
	var card = ScriptCls.new()
	var message: String = card._export_android(_test_image(2, 2, Color.BLACK))
	check(message.begins_with("保存失败"), "桌面构建上安卓分支明确报失败：%s" % message)


func _check_relative_path(ScriptCls) -> void:
	var card = ScriptCls.new()
	check(card._android_relative_path() == "Pictures/" + ALBUM_FOLDER,
		"安卓子目录落在 Pictures 下：Pictures/%s" % ALBUM_FOLDER)


func _check_uid_deliverables() -> void:
	for script_path in [PostcardPath, SelfPath]:
		var uid_path: String = script_path + ".uid"
		if not FileAccess.file_exists(uid_path):
			print("note: %s 还没有 uid 文件；可写入：%s"
				% [uid_path, ResourceUID.id_to_text(ResourceUID.create_id())])
			continue
		var text := FileAccess.get_file_as_string(uid_path).strip_edges()
		check(ResourceUID.text_to_id(text) != ResourceUID.INVALID_ID,
			"uid 无法解析：%s（内容 %s）" % [uid_path, text])


func _finish() -> void:
	_cleanup()
	print("Christmas postcard: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func _test_image(width: int, height: int, color: Color) -> Image:
	var pic := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	pic.fill(color)
	return pic


## 与 postcard.gd 的时间戳格式保持一致，用来制造同名冲突。
func _stamp_now() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d_%02d%02d%02d" % [d.year, d.month, d.day, d.hour, d.minute, d.second]


func _temp_dir(tag: String) -> String:
	serial += 1
	var path := "user://postcard_test_%d_%d_%s" % [OS.get_process_id(), serial, tag]
	temp_paths.append(path)
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path)
	return abs_path


func _list_files(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			out.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	return out


func _cleanup() -> void:
	for path in temp_paths:
		_remove_tree(ProjectSettings.globalize_path(path))
	temp_paths.clear()


func _remove_tree(abs_path: String) -> void:
	if DirAccess.dir_exists_absolute(abs_path):
		var dir := DirAccess.open(abs_path)
		if dir == null:
			check(false, "清理临时目录打不开：%s" % abs_path)
			return
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			var child := abs_path.path_join(entry)
			if dir.current_is_dir():
				_remove_tree(child)
			else:
				DirAccess.remove_absolute(child)
			entry = dir.get_next()
		dir.list_dir_end()
		var err := DirAccess.remove_absolute(abs_path)
		if err != OK:
			check(false, "清理临时目录失败：%s（错误 %d）" % [abs_path, err])
	elif FileAccess.file_exists(abs_path):
		var err := DirAccess.remove_absolute(abs_path)
		if err != OK:
			check(false, "清理临时文件失败：%s（错误 %d）" % [abs_path, err])
