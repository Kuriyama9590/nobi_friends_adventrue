extends RefCounted

## 圣诞小屋「明信片导出」：把合影 PNG 交给系统图片库，Windows 与安卓双端。
## - Windows：写进 OS.get_system_dir(OS.SYSTEM_DIR_PICTURES) 下自建的
##   「五小只的圣诞小屋」文件夹；先写临时文件再改名，任何一步失败都清理干净。
## - 安卓 10+：经 JavaClassWrapper 原生桥走 MediaStore，把 PNG 存进
##   Pictures/五小只的圣诞小屋 子目录；走媒体库接口，不需要任何存储权限。
##   安卓 9 及以下直接明确报失败，不做旧版直写。
## 任何情况下都不覆盖已有文件：Windows 每次先查重再定名，且改名在目标已存在时
## 会失败而不是覆盖；安卓 10+ 的 MediaStore 遇到同名条目也会自动改名，不覆盖。
## 返回简短中文结果：成功以「已保存」开头并带定位信息，失败以「保存失败」开头
## 并写明原因，绝不虚报成功。
## pictures_dir_override 只给测试注入：非空时 Windows 分支用它替代系统图片目录，
## 真实图片库不参与测试；安卓分支不读它。安卓真机验证由主会话在集成后进行。

const ALBUM_FOLDER := "五小只的圣诞小屋"
const NAME_PREFIX := "圣诞小屋"
const MIME_PNG := "image/png"
const ANDROID_Q := 29  ## 安卓 10 对应的 SDK 版本

## 仅测试注入的图片库根目录；为空表示按平台取真实目录。
var pictures_dir_override := ""


func export_picture(image: Image) -> String:
	if image == null or image.is_empty():
		return "保存失败：图片为空，没有写入任何文件。"
	var pic := image
	if pic.is_compressed():
		pic = image.duplicate() as Image
		if pic.decompress() != OK:
			return "保存失败：图片是压缩格式且解不开，没有写入任何文件。"
	if OS.has_feature("android"):
		return _export_android(pic)
	return _export_windows(pic)


## Windows（桌面）分支：系统图片目录下的自建文件夹。
func _export_windows(pic: Image) -> String:
	var base := pictures_dir_override
	if base.is_empty():
		base = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if base.is_empty():
		return "保存失败：找不到系统图片目录，没有写入任何文件。"
	var folder := ProjectSettings.globalize_path(base).path_join(ALBUM_FOLDER)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return "保存失败：建不了图片文件夹「%s」，没有写入任何文件。" % folder
	var dir := DirAccess.open(folder)
	if dir == null:
		return "保存失败：打不开图片文件夹「%s」，没有写入任何文件。" % folder
	var candidate := _unused_name(dir)
	var tmp_path := folder.path_join(candidate + ".tmp.png")
	if pic.save_png(tmp_path) != OK:
		return "保存失败：PNG 临时文件写不进「%s」，没有改动正式文件。" % folder
	var final_path := folder.path_join(candidate + ".png")
	if DirAccess.rename_absolute(tmp_path, final_path) != OK:
		DirAccess.remove_absolute(tmp_path)
		return "保存失败：临时文件改名失败，已清理，没有写入正式文件。"
	if not FileAccess.file_exists(final_path):
		return "保存失败：改名后找不到 %s。" % final_path
	return "已保存到系统图片库的「%s」文件夹：%s" % [ALBUM_FOLDER, final_path]


## 秒级时间戳查重定名，重名自动加序号，连自己的临时文件也不撞。
func _unused_name(dir: DirAccess) -> String:
	var d := Time.get_datetime_dict_from_system()
	var stamp := "%04d%02d%02d_%02d%02d%02d" % [
		d.year, d.month, d.day, d.hour, d.minute, d.second]
	var candidate := "%s_%s" % [NAME_PREFIX, stamp]
	var serial := 2
	while dir.file_exists(candidate + ".png") or dir.file_exists(candidate + ".tmp.png"):
		candidate = "%s_%s_%d" % [NAME_PREFIX, stamp, serial]
		serial += 1
	return candidate


## 安卓 10+ 分支：经 JavaClassWrapper 原生桥写 MediaStore。桌面构建没有这个类，
## 只能在运行期按名字找桥，避免脚本在 Windows 上解析失败。
func _export_android(pic: Image) -> String:
	var png := pic.save_png_to_buffer()
	if png.is_empty():
		return "保存失败：PNG 编码失败，没有写入相册。"
	var wrapper: Object = _java_bridge()
	if wrapper == null:
		return "保存失败：当前构建没有开放 JavaClassWrapper 原生桥，没有写入相册。"
	var sdk := _android_sdk(wrapper)
	if sdk > 0 and sdk < ANDROID_Q:
		return "保存失败：安卓 %d 不在支持范围（需要安卓 10 以上），没有写入相册。" % sdk
	var activity: Object = _android_activity(wrapper)
	if activity == null:
		return "保存失败：拿不到安卓 Activity 上下文，没有写入相册。"
	var resolver: Object = activity.getContentResolver()
	if resolver == null:
		return "保存失败：拿不到 ContentResolver，没有写入相册。"
	var columns: Object = wrapper.wrap("android.provider.MediaStore$MediaColumns")
	var media: Object = wrapper.wrap("android.provider.MediaStore$Images$Media")
	var values_cls: Object = wrapper.wrap("android.content.ContentValues")
	if columns == null or media == null or values_cls == null:
		return "保存失败：桥接不了 MediaStore 系统类，没有写入相册。"
	var relative_column = columns.RELATIVE_PATH
	if relative_column == null:
		return "保存失败：这台设备的相册接口没有 RELATIVE_PATH，没有写入相册。"
	var name := _unique_display_name()
	var values: Object = values_cls.ContentValues()
	values.put(columns.DISPLAY_NAME, name)
	values.put(columns.MIME_TYPE, MIME_PNG)
	values.put(relative_column, _android_relative_path())
	var uri: Object = resolver.insert(media.getContentUri("external_primary"), values)
	if uri == null:
		return "保存失败：相册拒绝写入（MediaStore 返回空地址），没有保存。"
	var stream: Object = resolver.openOutputStream(uri)
	if stream == null:
		_delete_entry(resolver, uri)
		return "保存失败：打不开相册输出流，已回退，相册里没有这个文件。"
	stream.write(png)
	stream.flush()
	stream.close()
	# Android 会按需给重名文件加后缀。只提示相册，不拼出假定的路径。
	var fd: Object = resolver.openFileDescriptor(uri, "r")
	if fd == null:
		return "未能核验，打开系统相册查看「%s」。" % ALBUM_FOLDER
	var written: int = fd.getStatSize()
	fd.close()
	if written<0: return "未能核验，打开系统相册查看「%s」。" % ALBUM_FOLDER
	if written!=png.size():
		_delete_entry(resolver, uri)
		return "保存失败，照片没有写完整，请检查设备空间。"
	return "已保存到系统相册的「%s」文件夹。" % ALBUM_FOLDER


## 写入失败时清掉半成品条目，不让相册留下零字节记录。
func _delete_entry(resolver: Object, uri: Object) -> void:
	resolver.delete(uri, "", PackedStringArray())


## 桥在安卓上注册成引擎单例；桌面没有，按名字找不到时如实报失败。
func _java_bridge() -> Object:
	if not Engine.has_singleton("JavaClassWrapper"):
		return null
	return Engine.get_singleton("JavaClassWrapper")


func _android_sdk(wrapper: Object) -> int:
	var version: Object = wrapper.wrap("android.os.Build$VERSION")
	if version == null:
		return 0
	return int(version.SDK_INT)


## 使用引擎的 AndroidRuntime 插件，避免依赖设备私有接口。
func _android_activity(_wrapper: Object) -> Object:
	if not Engine.has_singleton("AndroidRuntime"): return null
	return Engine.get_singleton("AndroidRuntime").getActivity()


## 秒级时间戳命名；安卓 10+ 的 MediaStore 遇到同名条目也不会覆盖。
func _unique_display_name() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%s_%04d%02d%02d_%02d%02d%02d" % [
		NAME_PREFIX, d.year, d.month, d.day, d.hour, d.minute, d.second]


## 安卓相册子目录（MediaStore RELATIVE_PATH）：Pictures 开头，不以斜杠结尾。
func _android_relative_path() -> String:
	return "Pictures/" + ALBUM_FOLDER
