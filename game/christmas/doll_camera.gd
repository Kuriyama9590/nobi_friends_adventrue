extends RefCounted

## 家园的斜侧正交镜头。只算一帧的取景：给出正交宽度、机位朝向与注视点，不存状态，也不碰场景和地图。
## 机位在东南、望向西北，画面里是整面后墙、西墙的内立面和敞开的南沿。坐标沿用 room.gd：
## 一米一个单位，X 向东、Z 向南，室内西北角为原点。span 是室内净空 (宽, 深) 米，aspect 是视口宽高比。
##
##	DollCamera.frame(camera, span, aspect)                          全景
##	DollCamera.frame(camera, span, aspect, feet, weight)            weight 0→1 平滑推近，1→0 原路返回
##	DollCamera.frame_in(camera, span, aspect, area, feet, weight)   另给留白区，area 用 1280×800 设计单位
##
## feet 是地面上的世界 xz（米），任一分量为负或不是有限数时一律取全景。推近只平移和缩放，朝向始终是
## YAW、PITCH：注视点随 weight 线性移动，宽度按对数插值，两端原样落在全景和近景上，缓动交给调用方
## （如 smoothstep）。每次调用重设投影、宽高比、size 和全局变换，结果只取决于参数，与相机之前的状态无关；
## 不要再用 h_offset、v_offset 挪画面。
##
## 留白区：界面是居中的 1280×800 设计画布，横屏多出来的部分只放背景。SAFE 避开顶部伙伴栏、底部一排、
## 右侧竖栏和左上标题，房间盒（地台底到墙顶，含墙厚）恰好装进去，限制的一边贴边。近景在留白区里
## 竖向装下 CLOSE 米，脚底落在 AIM；离前檐不到约 2.6 米时按 FRONT 把画面上提，脚下留的屋外不多于 1.2 米。
##
## 推荐值与依据（数字出自 tests/doll_camera.gd，8×6 米客厅、1280×800）：
## - YAW 24°、PITCH 34°。俯角比原全景的 40° 低 6°，等于原跟随近景的 34°，推近时卡片倾角不用变。
## - 全景约 84 像素/米：伙伴约 67 像素高，西墙高段内立面约 87 像素宽，后墙约 173 像素高。
##   地台厚度计入取景，房间比只算地面时小约 4%；要更大可改 PITCH，地台前沿会压进底部留白。
## - 默认站位、门口和合影毯中心都不被墙或家具挡脸；可站位置的脚和头顶都在留白区内。
## - 近景 3.3 米：伙伴约 153 像素高，脚底周围 0.6 米的地面入镜。
##
## 已知取舍：远离相机的东墙高段（z<2.5 米）会挡住东北角墙根，约 0.9 平方米的站位整只被挡，
## 许愿树东侧下部约一成网格在墙后。俯角再低会加重这一条，偏航再大会扩大盲区；默认站位都不在其中。
## 接入时留意：
## - 角色卡片只绕 X 倾斜，需再设 rotation.y = YAW 才正对相机，否则脸宽只剩 cos 24° ≈ 0.91，
##   点选时的圆心也会横向偏约 7 像素（近景约 17 像素）。cast.pose 里向前挪的方向应改为 back()：
##   沿它前挪后，贴后墙、贴西墙站立的伙伴头顶离墙面还有约 2 厘米和 7 厘米，不会进墙。
## - pick() 只把家具占地向上延伸；斜侧后高处会偏向左上，需要沿镜头平面斜向延伸。sightlines() 同理。
## - 主光方向固定在世界坐标，西墙内立面背对主光，截图时留意这一面偏暗。

const YAW := .4189                    # 24°
const PITCH := .5934                  # 34°
const WALL := 2.55                    # 后墙含压顶的高度（米）
const BASE := .38                     # 地台厚度（米），房间盒从地台底算到墙顶
const RIM := .14                      # 地台与墙厚伸出室内净空的部分（米）
const HEAD := .8                      # 最高的伙伴站立高度（米）
const CLOSE := 3.3                    # 近景在留白区里竖向装下的高度（米）
const AIM := Vector2(.46, .68)        # 近景里脚底落在留白区的位置
const FRONT := 1.2                    # 近景下沿最多越出前檐的地面（米），与原跟随近景相同
const DIST := 16.                     # 机位离注视点的距离，只影响远近裁剪和挂在相机下的背景板
const DESIGN := Vector2(1280, 800)    # 界面设计画布
const SAFE := Rect2(12, 80, 1116, 632) # 设计画布里避开按钮的区域


static func frame(camera: Camera3D, span: Vector2, aspect: float, focus := Vector2(-1, -1), weight := 0.0) -> void:
	frame_in(camera, span, aspect, SAFE, focus, weight)


static func frame_in(camera: Camera3D, span: Vector2, aspect: float, area: Rect2, focus := Vector2(-1, -1), weight := 0.0) -> void:
	if camera == null:
		return
	var ratio := aspect if aspect > 0. and is_finite(aspect) else DESIGN.x / DESIGN.y
	var room := Vector2(span.x if span.x > 0. and is_finite(span.x) else 8., span.y if span.y > 0. and is_finite(span.y) else 6.)
	var canvas := _canvas(ratio)
	var safe := Rect2((canvas.position + area.position) / canvas.size, area.size / canvas.size)
	var axes := _axes()
	var wide := _wide(room, ratio, safe, axes)
	var blend := clampf(weight, 0., 1.)
	if is_nan(blend):
		blend = 0.
	var width: float = wide.width
	var center: Vector3 = wide.at
	if blend > 0. and focus.x >= 0. and focus.y >= 0. and focus.is_finite():
		var near := _near(room, ratio, safe, focus, axes)
		if blend < 1.:
			width = wide.width * pow(near.width / wide.width, blend)
			center = wide.at.lerp(near.at, blend)
		else:
			width = near.width
			center = near.at
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = width
	camera.global_transform = Transform3D(axes, center + axes.z * DIST)


## 机位方向：从房间指向相机的单位向量。卡片向相机前挪时用它。
static func back() -> Vector3:
	return _axes().z


## 设计画布在当前视口里的位置和视口大小，单位是画布单位。canvas_items 配 expand 时，高度不低于 800，
## 宽度不低于 1280，多出来的一边按宽高比伸展；keep 模式下恒为 1280×800。
static func _canvas(aspect: float) -> Rect2:
	var w := maxf(DESIGN.x, DESIGN.y * aspect)
	var h := maxf(DESIGN.y, DESIGN.x / aspect)
	return Rect2((Vector2(w, h) - DESIGN) * .5, Vector2(w, h))


static func _axes() -> Basis:
	var s := sin(YAW)
	var c := cos(YAW)
	var up := sin(PITCH)
	var flat := cos(PITCH)
	return Basis(Vector3(c, 0., -s), Vector3(-s * up, flat, -c * up), Vector3(s * flat, up, c * flat))


## 让世界目标点落在视口的 spot（比例坐标）上时，相机中心相对目标点的偏移。
static func _shift(spot: Vector2, view: Vector2, axes: Basis) -> Vector3:
	var offset := (spot - Vector2(.5, .5)) * view
	return axes.y * offset.y - axes.x * offset.x


static func _wide(room: Vector2, ratio: float, safe: Rect2, axes: Basis) -> Dictionary:
	var box := AABB(Vector3(-RIM, -BASE, -RIM), Vector3(room.x + RIM * 2., WALL + BASE, room.y + RIM * 2.))
	var low := Vector2(INF, INF)
	var high := -low
	for i in 8:
		var d := box.get_endpoint(i) - box.get_center()
		var flat := Vector2(d.dot(axes.x), d.dot(axes.y))
		low = low.min(flat)
		high = high.max(flat)
	var extent := high - low
	var width := maxf(extent.x / safe.size.x, ratio * extent.y / safe.size.y)
	return {"width": width, "at": box.get_center() + _shift(safe.get_center(), Vector2(width, width / ratio), axes)}


static func _near(room: Vector2, ratio: float, safe: Rect2, feet: Vector2, axes: Basis) -> Dictionary:
	var width := CLOSE * ratio / safe.size.y
	var center := Vector3(feet.x, 0., feet.y) + _shift(safe.position + AIM * safe.size, Vector2(width, width / ratio), axes)
	# 留白区下沿落在地面上最多比前檐多出 FRONT，站在门口时脚下不至于大半是屋外。
	var reach := center.z - center.y * axes.z.z / axes.z.y + CLOSE * .5 / axes.z.y * cos(YAW)
	var over := reach - room.y - FRONT
	if over > 0.:
		center.z -= over
	return {"width": width, "at": center}
