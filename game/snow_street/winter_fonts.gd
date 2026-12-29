extends RefCounted
## Web 没有可枚举的本机中文字体。直接使用随包圆体，缺字再查手帐标题字体。
const ROUND := preload("res://snow_street/diary/ChillRoundF.res")
const MARKER := preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")
static var _web_faces := {}

static func face(heavy := false, extended := false) -> Font:
	if OS.has_feature("web"):
		if not _web_faces.has(heavy):
			var packaged := FontVariation.new()
			packaged.base_font = ROUND
			packaged.variation_embolden = .5 if heavy else 0.
			packaged.fallbacks = [MARKER]
			_web_faces[heavy] = packaged
		return _web_faces[heavy] as Font
	var native := SystemFont.new()
	var names := PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"])
	if extended:names.append_array(PackedStringArray(["SimHei", "sans-serif"]))
	native.font_names = names
	native.fallbacks = [ROUND, MARKER]
	if heavy:native.font_weight = 700
	return native
