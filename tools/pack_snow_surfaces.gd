extends SceneTree
## 由 tools/snow_surfaces.py 写入可重建的临时原始数据。显式生成每层 mip，不需要导入器。
const ROOT:="res://builds/verify/winter-surfaces/"
const ASSET:="res://snow_street/winter_surfaces.res"
const SIDE:=512

func _init()->void:
	if AudioServer.get_driver_name()!="Dummy":
		quit(1)
		return
	var images:Array[Image]=[]
	for i in range(1,16):
		var bytes:=FileAccess.get_file_as_bytes(ROOT+"%02d.rgba"%i)
		if bytes.size()!=SIDE*SIDE*4:
			push_error("先运行 tools/snow_surfaces.py ，缺少第 %d 层"%i)
			quit(2)
			return
		var image:=Image.create_from_data(SIDE,SIDE,false,Image.FORMAT_RGBA8,bytes)
		if image.generate_mipmaps()!=OK:
			quit(3)
			return
		images.append(image)
	var tex:=Texture2DArray.new()
	var code:=tex.create_from_images(images)
	if code==OK:code=ResourceSaver.save(tex,ASSET,ResourceSaver.FLAG_COMPRESS)
	if code==OK:
		var check:=ResourceLoader.load(ASSET,"",ResourceLoader.CACHE_MODE_IGNORE) as Texture2DArray
		if not check or check.get_layers()!=images.size() or not check.has_mipmaps():code=ERR_INVALID_DATA
		else:
			for i in images.size():
				if images[i].get_data()!=check.get_layer_data(i).get_data():code=ERR_FILE_CORRUPT
	print("Winter surfaces: %d layers, status %d"%[images.size(),code])
	quit(code)
