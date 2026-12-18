extends RefCounted
## 以墙面挂点为原点。三层货物共用 fixtures.gd 的层板，正 Z 朝街道。
## 外廓由 hills_finish.gd 在斜向架上复测。

const Y0:float = -0.38
const Y1:float = -0.03
const Y2:float = 0.32
const ZC:float = 0.17

const WOOD:Color = Color8(0x8A, 0x5A, 0x2B)
const DARKWOOD:Color = Color8(0x5B, 0x38, 0x1A)
const CREAM:Color = Color8(0xF0, 0xE6, 0xCC)
const PAPER:Color = Color8(0xEE, 0xE4, 0xC8)
const PAPER_DARK:Color = Color8(0xC9, 0xB9, 0x92)
const STEEL:Color = Color8(0xA3, 0xAA, 0xB0)
const ZINC:Color = Color8(0xB4, 0xBB, 0xBF)
const IRON:Color = Color8(0x4C, 0x51, 0x57)
const ENAMEL:Color = Color8(0xE6, 0xE2, 0xD4)
const CLAY:Color = Color8(0xB9, 0x6C, 0x43)
const CLAY_DARK:Color = Color8(0x8B, 0x4C, 0x2D)
const HONEY:Color = Color8(0xD8, 0x8A, 0x1C)
const AMBER:Color = Color8(0xC4, 0x78, 0x28)
const GLASS_GREEN:Color = Color8(0x4E, 0x8C, 0x58)
const GLASS_BLUE:Color = Color8(0x4C, 0x7C, 0xA0)
const CORK:Color = Color8(0xB7, 0x8A, 0x5A)
const CHINA:Color = Color8(0xF3, 0xEF, 0xE6)
const BURLAP:Color = Color8(0xC8, 0xB0, 0x84)
const BURLAP_DARK:Color = Color8(0xA5, 0x8B, 0x60)
const TWINE:Color = Color8(0x9B, 0x7B, 0x4E)
const STRAW:Color = Color8(0xE2, 0xC2, 0x6C)
const STRAW_DARK:Color = Color8(0xB6, 0x93, 0x3E)
const WICKER:Color = Color8(0xC3, 0x97, 0x59)
const WICKER_DARK:Color = Color8(0x97, 0x6E, 0x3B)
const APPLE:Color = Color8(0xC8, 0x3A, 0x2D)
const ORANGE:Color = Color8(0xE8, 0x8C, 0x1E)
const LEMON:Color = Color8(0xEE, 0xD2, 0x4A)
const LEAF:Color = Color8(0x6C, 0x98, 0x3C)
const WAX:Color = Color8(0x8E, 0x2B, 0x2B)


## 把架内局部坐标换到世界坐标后再调用画具。
class Pen:
	var k:Variant
	var base:Vector3
	var rot:Basis

	func _init(kit:Variant, b:Vector3, r:Basis) -> void:
		k = kit
		base = b
		rot = r

	func at(v:Vector3) -> Vector3:
		return base + rot * v

	func box(c:Vector3, s:Vector3, col:Color, spin:float = 0.0) -> void:
		k.box(at(c), s, col, rot * Basis(Vector3.UP, spin))

	func cyl(a:Vector3, b:Vector3, r:float, col:Color, n:int = 6, rt:float = -1.0) -> void:
		k.cylinder(at(a), at(b), r, col, n, r if rt < 0.0 else rt)

	func beam(a:Vector3, b:Vector3, wd:float, dp:float, col:Color) -> void:
		k.beam(at(a), at(b), wd, dp, col)

	func ball(c:Vector3, radii:Vector3, col:Color, n:int = 5) -> void:
		k.ball(at(c), radii, col, n)

	## 标签与印花使用建筑的双面材质。
	func plate(a:Vector3, b:Vector3, c:Vector3, d:Vector3, col:Color) -> void:
		k.quad(at(a), at(b), at(c), at(d), col)


static func place(k:Variant, base:Vector3, rot:Basis, kind:String, paint:Color) -> void:
	var a:Color = paint
	a.a = 1.0
	var p:Pen = Pen.new(k, base, rot)
	match kind:
		"药瓶":
			_potions(p, a)
		"奶桶":
			_churns(p, a)
		"陶罐":
			_pots(p, a)
		"茶壶":
			_teapots(p, a)
		"蜜罐":
			_honey(p, a)
		"喷壶":
			_cans(p, a)
		"线轴":
			_spools(p, a)
		"卷轴":
			_scrolls(p, a)
		"粮袋":
			_sacks(p, a)
		"麦束":
			_wheat(p, a)
		"果筐":
			_baskets(p, a)
		_:
			push_error("未定义的货架 "+kind)


# 药瓶：细颈瓶、方口药罐、小管托盘
static func _bottle(p:Pen, o:Vector3, r:float, h:float, glass:Color, lab:Color) -> void:
	p.cyl(o, o + Vector3(0.0, h * 0.6, 0.0), r, glass, 6, r * 0.84)
	p.cyl(o + Vector3(0.0, h * 0.6, 0.0), o + Vector3(0.0, h * 0.96, 0.0), r * 0.84, glass, 5, r * 0.28)
	p.cyl(o + Vector3(0.0, h * 0.96, 0.0), o + Vector3(0.0, h + 0.022, 0.0), r * 0.28, CORK, 4, r * 0.25)
	var z:float = r + 0.004
	p.plate(o + Vector3(-r * 0.52, h * 0.16, z), o + Vector3(r * 0.52, h * 0.16, z), o + Vector3(r * 0.52, h * 0.46, z), o + Vector3(-r * 0.52, h * 0.46, z), lab)


static func _jar(p:Pen, o:Vector3, wd:float, h:float, lab:Color) -> void:
	p.box(o + Vector3(0.0, h * 0.5, 0.0), Vector3(wd, h, wd), CREAM)
	p.box(o + Vector3(0.0, h + 0.014, 0.0), Vector3(wd * 1.1, 0.028, wd * 1.1), DARKWOOD)
	var z:float = wd * 0.5 + 0.003
	p.plate(o + Vector3(-wd * 0.34, h * 0.2, z), o + Vector3(wd * 0.34, h * 0.2, z), o + Vector3(wd * 0.34, h * 0.66, z), o + Vector3(-wd * 0.34, h * 0.66, z), lab)


static func _tray(p:Pen, o:Vector3, wd:float, dp:float, count:int) -> void:
	p.box(o + Vector3(0.0, 0.015, 0.0), Vector3(wd, 0.03, dp), WOOD)
	for i:int in range(count):
		var x:float = o.x - wd * 0.5 + wd * (float(i) + 0.5) / float(count)
		var v:Vector3 = Vector3(x, o.y + 0.03, o.z)
		p.cyl(v, v + Vector3(0.0, 0.08, 0.0), 0.014, AMBER if i % 2 == 0 else GLASS_GREEN, 4, 0.014)


static func _potions(p:Pen, paint:Color) -> void:
	# 底层：大口药罐、一排高瓶、一支小管托盘
	_jar(p, Vector3(-0.6, Y0, ZC), 0.14, 0.2, paint)
	_bottle(p, Vector3(-0.36, Y0, ZC), 0.06, 0.27, AMBER, CREAM)
	_bottle(p, Vector3(-0.16, Y0, ZC), 0.054, 0.235, GLASS_GREEN, CREAM)
	_bottle(p, Vector3(0.04, Y0, ZC), 0.056, 0.255, GLASS_BLUE, CREAM)
	_tray(p, Vector3(0.38, Y0, ZC), 0.3, 0.12, 5)
	# 中层
	_bottle(p, Vector3(-0.66, Y1, ZC), 0.056, 0.26, GLASS_BLUE, CREAM)
	_bottle(p, Vector3(-0.47, Y1, ZC), 0.06, 0.28, AMBER, CREAM)
	_bottle(p, Vector3(-0.29, Y1, ZC), 0.05, 0.22, GLASS_GREEN, CREAM)
	_jar(p, Vector3(-0.02, Y1, ZC), 0.14, 0.19, paint)
	_bottle(p, Vector3(0.26, Y1, ZC), 0.062, 0.29, GLASS_BLUE, CREAM)
	_tray(p, Vector3(0.6, Y1, ZC), 0.24, 0.12, 4)
	# 顶层：净空高，放高瓶
	_jar(p, Vector3(-0.7, Y2, ZC), 0.13, 0.17, paint)
	_bottle(p, Vector3(-0.48, Y2, ZC), 0.06, 0.3, AMBER, CREAM)
	_bottle(p, Vector3(-0.27, Y2, ZC), 0.062, 0.33, GLASS_GREEN, CREAM)
	_bottle(p, Vector3(-0.05, Y2, ZC), 0.058, 0.31, GLASS_BLUE, CREAM)
	_tray(p, Vector3(0.35, Y2, ZC), 0.3, 0.12, 4)
	_bottle(p, Vector3(0.65, Y2, ZC), 0.06, 0.3, AMBER, CREAM)


# 奶桶：收肩带盖奶桶、奶锅
static func _churn(p:Pen, o:Vector3, r:float, h:float, body:Color, trim:Color, knob:bool) -> void:
	p.cyl(o, o + Vector3(0.0, h * 0.64, 0.0), r, body, 6, r * 0.86)
	p.cyl(o + Vector3(0.0, h * 0.64, 0.0), o + Vector3(0.0, h * 0.84, 0.0), r * 0.86, body, 5, r * 0.42)
	p.cyl(o + Vector3(0.0, h * 0.84, 0.0), o + Vector3(0.0, h, 0.0), r * 0.5, trim, 6, r * 0.38)
	if knob:
		p.ball(o + Vector3(0.0, h + r * 0.1, 0.0), Vector3(r * 0.16, r * 0.16, r * 0.16), trim, 4)
		p.cyl(o + Vector3(0.0, h * 0.5, 0.0), o + Vector3(0.0, h * 0.6, 0.0), r * 0.905, trim, 6, r * 0.878)


static func _pail(p:Pen, o:Vector3, r:float, h:float, body:Color, trim:Color) -> void:
	p.cyl(o, o + Vector3(0.0, h, 0.0), r * 0.84, body, 6, r)
	p.cyl(o + Vector3(0.0, h - 0.016, 0.0), o + Vector3(0.0, h, 0.0), r * 1.05, trim, 6, r * 1.05)
	p.beam(o + Vector3(-r * 0.95, h, 0.0), o + Vector3(0.0, h + r * 0.85, 0.0), 0.016, 0.016, IRON)
	p.beam(o + Vector3(0.0, h + r * 0.85, 0.0), o + Vector3(r * 0.95, h, 0.0), 0.016, 0.016, IRON)


static func _churns(p:Pen, paint:Color) -> void:
	var dp:Color = paint.darkened(0.25)
	# 底层：带盖奶桶、素桶与两只奶锅
	_churn(p, Vector3(-0.55, Y0, ZC), 0.1, 0.27, STEEL, paint, true)
	_churn(p, Vector3(-0.27, Y0, ZC), 0.1, 0.26, ENAMEL, dp, false)
	_pail(p, Vector3(0.08, Y0, ZC), 0.105, 0.18, ZINC, paint)
	_pail(p, Vector3(0.5, Y0, ZC), 0.08, 0.14, STEEL, dp)
	# 中层
	_churn(p, Vector3(-0.5, Y1, ZC), 0.088, 0.24, ENAMEL, paint, true)
	_pail(p, Vector3(-0.15, Y1, ZC), 0.09, 0.17, ZINC, dp)
	_churn(p, Vector3(0.3, Y1, ZC), 0.09, 0.235, STEEL, paint, false)
	# 顶层：净空高，放高桶
	_churn(p, Vector3(-0.5, Y2, ZC), 0.09, 0.28, ZINC, paint, true)
	_churn(p, Vector3(-0.17, Y2, ZC), 0.09, 0.26, ENAMEL, dp, false)
	_pail(p, Vector3(0.25, Y2, ZC), 0.088, 0.16, STEEL, paint)


# 陶罐：大肚罐、彩带纹、木盖
static func _pot(p:Pen, o:Vector3, r:float, h:float, clay:Color, band:Color, striped:bool, lid:bool) -> void:
	var ry:float = h * 0.42
	p.ball(o + Vector3(0.0, ry, 0.0), Vector3(r, ry, r), clay, 5)
	p.cyl(o + Vector3(0.0, h * 0.74, 0.0), o + Vector3(0.0, h, 0.0), r * 0.52, clay, 5, r * 0.6)
	if striped:
		var dy:float = (h * 0.3 - ry) / ry
		p.cyl(o + Vector3(0.0, h * 0.3, 0.0), o + Vector3(0.0, ry, 0.0), r * sqrt(maxf(0.0, 1.0 - dy * dy)) * 1.03, band, 6, r * 1.03)
	if lid:
		p.cyl(o + Vector3(0.0, h, 0.0), o + Vector3(0.0, h + 0.026, 0.0), r * 0.62, DARKWOOD, 6, r * 0.22)
		p.ball(o + Vector3(0.0, h + 0.036, 0.0), Vector3(r * 0.11, r * 0.11, r * 0.11), DARKWOOD, 4)


static func _pots(p:Pen, paint:Color) -> void:
	# 底层：大肚罐与带盖罐
	_pot(p, Vector3(-0.62, Y0, ZC), 0.13, 0.25, CLAY, paint, true, false)
	_pot(p, Vector3(-0.28, Y0, ZC), 0.105, 0.22, CLAY_DARK, paint, false, true)
	_pot(p, Vector3(0.06, Y0, ZC), 0.115, 0.23, CLAY, paint, false, false)
	_pot(p, Vector3(0.42, Y0, ZC), 0.1, 0.2, CLAY, paint, true, false)
	_pot(p, Vector3(.69,Y0,ZC),.089,.237,CLAY_DARK,CREAM,true,false)
	_pot(p, Vector3(.547,Y1,ZC),.136,.258,paint,CREAM,true,true)
	_pot(p, Vector3(.553,Y2,ZC),.137,.266,CHINA,paint,true,true)
	# 中层
	_pot(p, Vector3(-0.6, Y1, ZC), 0.1, 0.21, CLAY_DARK, paint, false, false)
	_pot(p, Vector3(-0.28, Y1, ZC), 0.09, 0.18, CLAY, paint, false, true)
	_pot(p, Vector3(0.08, Y1, ZC), 0.1, 0.2, CLAY, paint, true, false)
	# 顶层
	_pot(p, Vector3(-0.6, Y2, ZC), 0.1, 0.22, CLAY, paint, true, false)
	_pot(p, Vector3(-0.27, Y2, ZC), 0.095, 0.19, CLAY_DARK, paint, false, true)
	_pot(p, Vector3(0.1, Y2, ZC), 0.1, 0.21, CLAY, paint, false, false)


# 茶壶：圆壶、壶嘴、三段提把、杯
static func _teapot(p:Pen, o:Vector3, r:float, china:Color, trim:Color, dir:float, n:int, band:bool) -> void:
	var cy:float = r * 0.78
	p.ball(o + Vector3(0.0, cy, 0.0), Vector3(r, cy, r), china, n)
	p.cyl(o + Vector3(0.0, r * 1.3, 0.0), o + Vector3(0.0, r * 1.66, 0.0), r * 0.56, trim, 6, r * 0.14)
	p.cyl(o + Vector3(dir * r * 0.7, r * 0.62, 0.0), o + Vector3(dir * r * 1.5, r * 1.15, 0.0), r * 0.17, china, 4, r * 0.11)
	var hx:float = -dir * r * 1.3
	p.beam(o + Vector3(-dir * r * 0.82, r * 1.3, 0.0), o + Vector3(hx, r * 1.12, 0.0), r * 0.15, r * 0.15, trim)
	p.beam(o + Vector3(hx, r * 1.12, 0.0), o + Vector3(hx, r * 0.45, 0.0), r * 0.15, r * 0.15, trim)
	p.beam(o + Vector3(hx, r * 0.45, 0.0), o + Vector3(-dir * r * 0.82, r * 0.28, 0.0), r * 0.15, r * 0.15, trim)
	if band:
		p.cyl(o + Vector3(0.0, r * 0.6, 0.0), o + Vector3(0.0, cy, 0.0), r * 0.985, trim, 6, r * 1.01)


static func _cup(p:Pen, o:Vector3, r:float, china:Color, trim:Color) -> void:
	p.cyl(o, o + Vector3(0.0, r * 1.1, 0.0), r * 0.78, china, 5, r)
	p.beam(o + Vector3(r * 0.85, r * 0.85, 0.0), o + Vector3(r * 1.5, r * 0.45, 0.0), r * 0.22, r * 0.22, trim)


static func _teapots(p:Pen, paint:Color) -> void:
	# 底层：大壶、两只杯、反向小壶
	_teapot(p, Vector3(-0.52, Y0, ZC), 0.145, CHINA, paint, 1.0, 6, true)
	_cup(p, Vector3(-0.2, Y0, ZC), 0.068, CHINA, paint)
	_cup(p, Vector3(-0.02, Y0, ZC), 0.068, CHINA, paint)
	_teapot(p, Vector3(0.486, Y0, ZC), 0.135, CLAY_DARK, CREAM, -1.0, 5, false)
	# 中层：一排杯配中壶
	_teapot(p, Vector3(-0.5, Y1, ZC), 0.133, CHINA, paint.darkened(0.2), 1.0, 5, false)
	_cup(p, Vector3(-0.14, Y1, ZC), 0.068, CHINA, paint)
	_cup(p, Vector3(0.05, Y1, ZC), 0.068, CHINA, paint)
	_cup(p, Vector3(0.249, Y1, ZC), 0.068, CHINA, paint)
	_teapot(p, Vector3(.608,Y1,ZC),.12,paint,CREAM,-1.,6,true)
	# 顶层
	_teapot(p, Vector3(-0.5, Y2, ZC), 0.142, CHINA, paint, -1.0, 6, true)
	_cup(p, Vector3(-0.15, Y2, ZC), 0.068, CHINA, paint)
	_cup(p, Vector3(0.03, Y2, ZC), 0.068, CHINA, paint)
	_teapot(p, Vector3(0.506, Y2, ZC), 0.135, CLAY, CREAM, 1.0, 5, false)


# 蜜罐：六棱蜜罐、布盖扎绳、木盖
static func _hjar(p:Pen, o:Vector3, r:float, h:float, cloth:Color, wood_lid:bool) -> void:
	p.cyl(o, o + Vector3(0.0, h, 0.0), r, HONEY, 6, r)
	if wood_lid:
		p.cyl(o + Vector3(0.0, h - 0.004, 0.0), o + Vector3(0.0, h + 0.024, 0.0), r * 1.06, WOOD, 6, r * 0.9)
	else:
		p.cyl(o + Vector3(0.0, h - 0.014, 0.0), o + Vector3(0.0, h + 0.038, 0.0), r * 1.06, cloth, 6, r * 0.42)
		p.cyl(o + Vector3(0.0, h - 0.006, 0.0), o + Vector3(0.0, h + 0.012, 0.0), r * 1.09, TWINE, 6, r * 1.09)
	var z:float = r + 0.004
	p.plate(o + Vector3(-r * 0.5, h * 0.22, z), o + Vector3(r * 0.5, h * 0.22, z), o + Vector3(r * 0.5, h * 0.62, z), o + Vector3(-r * 0.5, h * 0.62, z), CREAM)


static func _honey(p:Pen, paint:Color) -> void:
	var cloth:Color = paint.lightened(0.35)
	# 底层：布盖蜜罐成排，末尾一只木盖罐
	_hjar(p, Vector3(-0.6, Y0, ZC), 0.095, 0.17, cloth, false)
	_hjar(p, Vector3(-0.34, Y0, ZC), 0.095, 0.17, paint, false)
	_hjar(p, Vector3(-0.08, Y0, ZC), 0.095, 0.17, cloth, false)
	_hjar(p, Vector3(0.28, Y0, ZC), 0.1, 0.15, paint, true)
	# 中层：木盖罐一排，布盖罐收尾
	_hjar(p, Vector3(-0.6, Y1, ZC), 0.08, 0.14, paint, true)
	_hjar(p, Vector3(-0.4, Y1, ZC), 0.08, 0.14, paint, true)
	_hjar(p, Vector3(-0.2, Y1, ZC), 0.08, 0.14, paint, true)
	_hjar(p, Vector3(0.12, Y1, ZC), 0.085, 0.15, cloth, false)
	# 顶层
	_hjar(p, Vector3(-0.55, Y2, ZC), 0.085, 0.15, paint, true)
	_hjar(p, Vector3(-0.25, Y2, ZC), 0.09, 0.16, cloth, false)
	_hjar(p, Vector3(0.08, Y2, ZC), 0.09, 0.16, paint, false)


# 喷壶：长嘴莲蓬头、双弓提把、手压喷瓶
static func _can(p:Pen, o:Vector3, r:float, h:float, metal:Color, trim:Color, dir:float, n:int) -> void:
	p.cyl(o, o + Vector3(0.0, h, 0.0), r, metal, n, r * 0.9)
	p.cyl(o + Vector3(0.0, h - 0.004, 0.0), o + Vector3(0.0, h + 0.05, 0.0), r * 0.38, metal, 6, r * 0.36)
	var s0:Vector3 = o + Vector3(dir * r * 0.5, h * 0.3, 0.0)
	var s1:Vector3 = o + Vector3(dir * (r + 0.13), h * 0.95, 0.0)
	p.cyl(s0, s1, r * 0.13, metal, 4, r * 0.1)
	p.cyl(s1, o + Vector3(dir * (r + 0.19), h * 1.04, 0.0), r * 0.11, trim, 6, r * 0.17)
	var bx:float = -dir * r
	p.beam(o + Vector3(bx * 0.75, h * 0.92, 0.0), o + Vector3(bx * 1.3, h * 0.6, 0.0), 0.018, 0.018, trim)
	p.beam(o + Vector3(bx * 1.3, h * 0.6, 0.0), o + Vector3(bx * 0.8, h * 0.22, 0.0), 0.018, 0.018, trim)
	p.beam(o + Vector3(dir * r * 0.45, h + 0.045, 0.0), o + Vector3(0.0, h + r * 0.9, 0.0), 0.016, 0.016, trim)
	p.beam(o + Vector3(0.0, h + r * 0.9, 0.0), o + Vector3(bx * 0.55, h + 0.045, 0.0), 0.016, 0.016, trim)


static func _sprayer(p:Pen, o:Vector3, h:float, body:Color, trim:Color) -> void:
	var r:float = h * 0.3
	p.cyl(o, o + Vector3(0.0, h, 0.0), r, body, 6, r * 0.92)
	p.box(o + Vector3(0.0, h + 0.03, 0.0), Vector3(r * 1.1, 0.06, r * 1.5), trim)
	p.cyl(o + Vector3(0.0, h + 0.03, r * 0.75), o + Vector3(0.0, h + 0.03, r * 1.7), r * 0.22, IRON, 4, r * 0.22)
	p.beam(o + Vector3(0.0, h, r * 0.7), o + Vector3(0.0, h - 0.07, r * 1.3), 0.02, 0.014, trim)


static func _cans(p:Pen, paint:Color) -> void:
	# 底层：大喷壶嘴朝右，旁边一只喷瓶
	_can(p, Vector3(-0.45, Y0, ZC), 0.1, 0.2, ZINC, paint, 1.0, 8)
	_sprayer(p, Vector3(0.3, Y0, ZC), 0.17, GLASS_BLUE, paint)
	# 中层：喷瓶一排，喷壶嘴朝左
	_can(p, Vector3(0.35, Y1, ZC), 0.088, 0.18, paint.darkened(0.3), ZINC, -1.0, 6)
	_sprayer(p, Vector3(-0.55, Y1, ZC), 0.16, GLASS_GREEN, IRON)
	_sprayer(p, Vector3(-0.3, Y1, ZC), 0.15, AMBER, paint)
	# 顶层
	_can(p, Vector3(-0.3, Y2, ZC), 0.095, 0.2, ZINC, paint, 1.0, 6)
	_sprayer(p, Vector3(0.45, Y2, ZC), 0.18, AMBER, paint)


# 线轴：双缘木轴、宝塔线轴、毛线球、布匹
static func _spool(p:Pen, o:Vector3, r:float, h:float, thread:Color, axis:Vector3, n:int) -> void:
	var t:float = h * 0.14
	p.cyl(o, o + axis * t, r, WOOD, n, r)
	p.cyl(o + axis * t, o + axis * (h - t), r * 0.78, thread, n, r * 0.78)
	p.cyl(o + axis * (h - t), o + axis * h, r, WOOD, n, r)


static func _spool_lying(p:Pen, xc:float, y:float, z:float, r:float, h:float, thread:Color) -> void:
	_spool(p, Vector3(xc - h * 0.5, y + r, z), r, h, thread, Vector3(1.0, 0.0, 0.0), 5)


static func _cone(p:Pen, o:Vector3, r:float, h:float, thread:Color) -> void:
	p.cyl(o, o + Vector3(0.0, h, 0.0), r, thread, 6, r * 0.28)


static func _spools(p:Pen, paint:Color) -> void:
	var t1:Color = paint
	var t2:Color = paint.lightened(0.45)
	var t3:Color = Color("cb5b3d")
	var t4:Color = CREAM
	var up:Vector3 = Vector3.UP
	# 底层：宝塔线轴一排，立轴两只，平轴两只
	_cone(p, Vector3(-0.72, Y0, ZC), 0.074, 0.262, t1)
	_cone(p, Vector3(-0.56, Y0, ZC), 0.074, 0.262, t2)
	_cone(p, Vector3(-0.4, Y0, ZC), 0.074, 0.262, t3)
	_spool(p, Vector3(-0.15, Y0, ZC), 0.066, 0.218, t1, up, 6)
	_spool(p, Vector3(0.0, Y0, ZC), 0.066, 0.218, t4, up, 6)
	_spool_lying(p, 0.27, Y0, ZC, 0.068, 0.17, t2)
	_spool_lying(p, 0.52, Y0, ZC, 0.068, 0.17, t3)
	# 中层：立式线轴一排，平放一只
	_spool(p, Vector3(-0.55, Y1, ZC), 0.066, 0.218, t3, up, 6)
	_spool(p, Vector3(-0.4, Y1, ZC), 0.066, 0.218, t1, up, 6)
	_spool(p, Vector3(-0.25, Y1, ZC), 0.066, 0.218, t2, up, 6)
	_spool_lying(p, 0.05, Y1, ZC, 0.068, 0.17, t4)
	# 顶层：毛线球、平放线轴与一叠布匹
	p.ball(Vector3(-0.72, Y2 + 0.07, ZC), Vector3(0.07, 0.07, 0.07), t1, 5)
	_spool_lying(p, -0.45, Y2, ZC, 0.068, 0.17, t2)
	_spool(p, Vector3(-0.17, Y2, ZC), 0.066, 0.218, t3, up, 6)
	p.box(Vector3(0.3, Y2 + 0.025, ZC), Vector3(0.26, 0.05, 0.18), t1)
	p.box(Vector3(0.3, Y2 + 0.075, ZC), Vector3(0.24, 0.05, 0.17), t4)
	p.box(Vector3(0.3, Y2 + 0.125, ZC), Vector3(0.22, 0.05, 0.16), t2)


# 卷轴：纸卷、扎带、封蜡、木桶插立轴
static func _scroll(p:Pen, o:Vector3, axis:Vector3, length:float, r:float, paper:Color, tie:Color, seal:bool) -> void:
	p.cyl(o, o + axis * length, r, paper, 6, r)
	var m:Vector3 = o + axis * (length * 0.5)
	p.cyl(m - axis * 0.012, m + axis * 0.012, r * 1.08, tie, 6, r * 1.08)
	if seal:
		p.ball(m + Vector3(0.0, 0.0, r * 0.92), Vector3(r * 0.32, r * 0.32, r * 0.32), WAX, 4)


static func _scrolls(p:Pen, paint:Color) -> void:
	var ax:Vector3 = Vector3(1.0, 0.0, 0.0)
	var up:Vector3 = Vector3.UP
	var dp:Color = paint.darkened(0.25)
	var r:float = 0.04
	# 底层：两卷平放、一卷压顶，木桶里插两卷立轴，旁边一卷封蜡立轴
	_scroll(p, Vector3(-0.7, Y0 + r, ZC), ax, 0.24, r, PAPER, paint, false)
	_scroll(p, Vector3(-0.42, Y0 + r, ZC), ax, 0.24, r, PAPER_DARK, dp, false)
	_scroll(p, Vector3(-0.56, Y0 + r * 2.72, ZC), ax, 0.24, r, PAPER, paint, true)
	p.cyl(Vector3(0.04, Y0, ZC), Vector3(0.04, Y0 + 0.17, ZC), 0.075, WOOD, 6, 0.085)
	_scroll(p, Vector3(0.01, Y0 + 0.02, ZC - 0.03), up, 0.27, 0.032, PAPER, paint, false)
	_scroll(p, Vector3(0.08, Y0 + 0.02, ZC + 0.03), up, 0.29, 0.032, PAPER_DARK, dp, true)
	_scroll(p, Vector3(0.5, Y0, ZC), up, 0.28, r, PAPER, paint, true)
	# 中层：两卷平放，两卷立轴
	_scroll(p, Vector3(-0.72, Y1 + r, ZC), ax, 0.24, r, PAPER, paint, false)
	_scroll(p, Vector3(-0.44, Y1 + r, ZC), ax, 0.24, r, PAPER_DARK, dp, true)
	_scroll(p, Vector3(-0.02, Y1, ZC), up, 0.27, r, PAPER, paint, true)
	_scroll(p, Vector3(0.22, Y1, ZC), up, 0.25, r, PAPER_DARK, dp, false)
	# 顶层
	_scroll(p, Vector3(-0.7, Y2 + r, ZC), ax, 0.26, r, PAPER, paint, true)
	_scroll(p, Vector3(-0.38, Y2 + r, ZC), ax, 0.26, r, PAPER_DARK, dp, true)
	_scroll(p, Vector3(0.05, Y2, ZC), up, 0.3, r, PAPER, paint, false)
	_scroll(p, Vector3(0.4, Y2 + r, ZC), ax, 0.24, r, PAPER, paint, true)


# 粮袋：立袋扎口、躺袋、模板印字
static func _sack(p:Pen, o:Vector3, r:float, h:float, rope:Color, stencil:Color) -> void:
	var ry:float = h * 0.44
	p.ball(o + Vector3(0.0, ry, 0.0), Vector3(r, ry, r), BURLAP, 5)
	p.cyl(o + Vector3(0.0, h * 0.78, 0.0), o + Vector3(0.0, h * 0.98, 0.0), r * 0.36, BURLAP_DARK, 4, r * 0.5)
	p.cyl(o + Vector3(0.0, h * 0.84, 0.0), o + Vector3(0.0, h * 0.9, 0.0), r * 0.5, rope, 4, r * 0.5)
	p.ball(o + Vector3(0.0, h * 1.03, 0.0), Vector3(r * 0.2, r * 0.2, r * 0.2), BURLAP_DARK, 4)
	var z:float = r + 0.004
	p.plate(o + Vector3(-r * 0.45, h * 0.3, z), o + Vector3(r * 0.45, h * 0.3, z), o + Vector3(r * 0.45, h * 0.58, z), o + Vector3(-r * 0.45, h * 0.58, z), stencil)


static func _sack_lying(p:Pen, o:Vector3, r:float, length:float, rope:Color, stencil:Color) -> void:
	var d:float = length * 0.27
	p.ball(o + Vector3(-d, r, 0.0), Vector3(r, r, r), BURLAP, 5)
	p.ball(o + Vector3(d, r, 0.0), Vector3(r, r, r), BURLAP, 5)
	p.cyl(o + Vector3(-length * 0.5 - 0.03, r, 0.0), o + Vector3(-length * 0.36, r, 0.0), r * 0.3, BURLAP_DARK, 4, r * 0.62)
	p.cyl(o + Vector3(-length * 0.42, r, 0.0), o + Vector3(-length * 0.37, r, 0.0), r * 0.66, rope, 4, r * 0.66)
	var z:float = r + 0.004
	p.plate(o + Vector3(-r * 0.6, r * 0.6, z), o + Vector3(r * 0.6, r * 0.6, z), o + Vector3(r * 0.6, r * 1.25, z), o + Vector3(-r * 0.6, r * 1.25, z), stencil)


static func _sacks(p:Pen, paint:Color) -> void:
	# 底层：两只躺袋与一只立袋
	_sack_lying(p, Vector3(-0.5, Y0, ZC), 0.1, 0.42, TWINE, paint)
	_sack_lying(p, Vector3(0.22, Y0, ZC), 0.1, 0.42, TWINE, paint)
	_sack(p, Vector3(0.66, Y0, 0.12), 0.085, 0.28, TWINE, paint)
	# 中层
	_sack(p, Vector3(-0.6, Y1, ZC), 0.1, 0.28, TWINE, paint)
	_sack(p, Vector3(-0.3, Y1, ZC), 0.095, 0.27, TWINE, paint)
	_sack_lying(p, Vector3(0.3, Y1, ZC), 0.09, 0.38, TWINE, paint)
	# 顶层
	_sack(p, Vector3(-0.6, Y2, ZC), 0.1, 0.3, TWINE, paint)
	_sack(p, Vector3(-0.28, Y2, ZC), 0.1, 0.3, TWINE, paint)
	_sack_lying(p, Vector3(0.32, Y2, ZC), 0.085, 0.34, TWINE, paint)


# 麦束：下张开上收拢、扎绳、四穗外撇
static func _sheaf(p:Pen, o:Vector3, r:float, h:float, tie:Color) -> void:
	p.cyl(o, o + Vector3(0.0, h * 0.46, 0.0), r, STRAW_DARK, 5, r * 0.42)
	p.cyl(o + Vector3(0.0, h * 0.46, 0.0), o + Vector3(0.0, h * 0.7, 0.0), r * 0.42, STRAW, 5, r * 0.6)
	p.cyl(o + Vector3(0.0, h * 0.43, 0.0), o + Vector3(0.0, h * 0.5, 0.0), r * 0.5, tie, 5, r * 0.5)
	for i:int in range(4):
		var a:float = TAU * float(i) / 4.0 + 0.4
		var dx:float = cos(a)
		var dz:float = sin(a)
		var bx:Vector3 = o + Vector3(dx * r * 0.45, h * 0.68, dz * r * 0.45)
		p.cyl(bx, bx + Vector3(dx * r * 0.35, h * 0.3, dz * r * 0.35), r * 0.13, STRAW, 4, r * 0.08)


static func _sheaf_lying(p:Pen, o:Vector3, r:float, length:float, tie:Color) -> void:
	# o 为麦束中段贴地处，沿 x 躺放，麦穗朝 +x
	var y:float = r * 0.75
	p.cyl(o + Vector3(-length * 0.5, y, 0.0), o + Vector3.UP*y, r * 0.75, STRAW_DARK, 5, r * 0.45)
	p.cyl(o + Vector3.UP*y, o + Vector3(length * 0.26, y, 0.0), r * 0.45, STRAW, 5, r * 0.62)
	p.cyl(o + Vector3(-0.012, y, 0.0), o + Vector3(0.012, y, 0.0), r * 0.52, tie, 5, r * 0.52)
	for i:int in range(3):
		var dz:float = (float(i) - 1.0) * r * 0.5
		var dy:float = r * 0.15 * absf(float(i) - 1.0)
		var bx:Vector3 = o + Vector3(length * 0.25, y + dy, dz)
		p.cyl(bx, bx + Vector3(length * 0.24, dy, dz * 0.4), r * 0.14, STRAW, 4, r * 0.09)


static func _wheat(p:Pen, paint:Color) -> void:
	# 底层：两束立麦夹一束躺麦
	_sheaf(p, Vector3(-0.62, Y0, ZC), 0.1, 0.3, TWINE)
	_sheaf(p, Vector3(-0.33, Y0, ZC), 0.1, 0.29, paint)
	_sheaf_lying(p, Vector3(0.3, Y0, ZC), 0.09, 0.44, TWINE)
	# 中层
	_sheaf(p, Vector3(-0.5, Y1, ZC), 0.095, 0.28, paint)
	_sheaf_lying(p, Vector3(0.28, Y1, ZC), 0.085, 0.4, TWINE)
	# 顶层
	_sheaf(p, Vector3(-0.55, Y2, ZC), 0.1, 0.33, TWINE)
	_sheaf_lying(p, Vector3(0.3, Y2, ZC), 0.085, 0.4, paint)


# 果筐：斜壁筐、编织纹带、拱把、果实
static func _basket(p:Pen, o:Vector3, r:float, h:float, f1:Color, f2:Color) -> void:
	p.cyl(o, o + Vector3(0.0, h, 0.0), r * 0.78, WICKER, 6, r)
	p.cyl(o + Vector3(0.0, h * 0.5, 0.0), o + Vector3(0.0, h * 0.68, 0.0), (r * 0.78 + r * 0.11) * 1.03, WICKER_DARK, 6, (r * 0.78 + r * 0.22 * 0.68) * 1.03)
	p.beam(o + Vector3(-r * 0.92, h, 0.0), o + Vector3(0.0, h + r * 0.95, 0.0), 0.016, 0.016, WICKER_DARK)
	p.beam(o + Vector3(0.0, h + r * 0.95, 0.0), o + Vector3(r * 0.92, h, 0.0), 0.016, 0.016, WICKER_DARK)
	var fr:float = r * 0.34
	for i:int in range(4):
		var a:float = TAU * float(i) / 4.0 + 0.785
		p.ball(o + Vector3(cos(a) * r * 0.52, h + fr * 0.55, sin(a) * r * 0.52), Vector3(fr, fr, fr), f1 if i % 2 == 0 else f2, 4)
	p.ball(o + Vector3(0.0, h + fr * 0.95, 0.0), Vector3(fr, fr, fr), f1, 4)


static func _fruit(p:Pen, c:Vector3, r:float, col:Color) -> void:
	p.ball(c + Vector3(0.0, r, 0.0), Vector3(r, r, r), col, 6)


static func _baskets(p:Pen, paint:Color) -> void:
	var alt:Color = paint.lightened(0.2)
	# 底层：两只果筐，散果滚在旁边
	_basket(p, Vector3(-0.55, Y0, ZC), 0.14, 0.13, APPLE, alt)
	_basket(p, Vector3(0.05, Y0, ZC), 0.14, 0.13, ORANGE, LEAF)
	_fruit(p, Vector3(0.46, Y0, ZC - 0.05), 0.04, APPLE)
	_fruit(p, Vector3(0.56, Y0, ZC + 0.04), 0.04, ORANGE)
	_fruit(p, Vector3(0.68, Y0, ZC - 0.02), 0.04, APPLE)
	_basket(p, Vector3(.61,Y1,ZC),.139,.116,APPLE,ORANGE)
	_basket(p, Vector3(.648,Y2,ZC),.132,.142,LEAF,LEMON)
	# 中层
	_basket(p, Vector3(-0.45, Y1, ZC), 0.13, 0.12, LEMON, alt)
	_fruit(p, Vector3(0.05, Y1, ZC - 0.04), 0.038, LEMON)
	_fruit(p, Vector3(0.15, Y1, ZC + 0.04), 0.038, APPLE)
	_fruit(p, Vector3(0.27, Y1, ZC - 0.02), 0.038, ORANGE)
	# 顶层
	_basket(p, Vector3(-0.4, Y2, ZC), 0.13, 0.12, APPLE, alt)
	_fruit(p, Vector3(0.1, Y2, ZC - 0.03), 0.04, ORANGE)
	_fruit(p, Vector3(0.22, Y2, ZC + 0.04), 0.04, LEMON)
	_fruit(p, Vector3(0.34, Y2, ZC - 0.02), 0.04, APPLE)
