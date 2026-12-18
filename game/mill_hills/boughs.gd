extends RefCounted
## 按树根所在的分区合批。阔叶分叉后每枝各托一簇，松树分五层垂下。
## 树叶用顶点色第四通道标记，树干不随风摆动。
const LEAF_ALPHA: float = 0.5
## 烘焙明暗分组用的示意光向，近似单位向量，可按场景主光调整。
const SUN: Vector3 = Vector3(0.45, 0.72, 0.53)
const BARK: Color = Color(0.42, 0.29, 0.2)
const BARK_LIMB: Color = Color(0.46, 0.32, 0.22)
const BARK_TWIG: Color = Color(0.5, 0.36, 0.25)
## 依次为暗部（背光偏冷）、基色、亮部（向阳偏暖）、枝尖嫩色，均为 sRGB。
const PINE: Array[String] = ["1f4a3c", "336957", "4f8466", "8fae62"]
const GREEN_A: Array[String] = ["2a5142", "427657", "5f9268", "b5c687"]
const GREEN_B: Array[String] = ["36582f", "558443", "78a052", "c9cd82"]
const BLOSSOM: Array[String] = ["8f4a5a", "c4707e", "e0a09f", "f0dcc3"]
const AUTUMN: Array[String] = ["86482a", "c0702f", "dda34b", "ead28f"]


# 山边远景用同样的枝层节奏，省去近处枝梢的叶片。
static func far_pine(k,p:Vector3,h:float,tone:Color,phase:float) -> void:
	for row in 3:
		var base:=p+Vector3.UP*h*(.264*row+.03)
		var radius:=h*(.424-.085*row)
		var top:=base+Vector3.UP*h*.714+_dir(phase)*h*.052
		var ring:=PackedVector3Array()
		for i in 12:
			var a:=phase+row*.83+i*TAU/12.
			ring.append(base+(_dir(a)*(1.-.34*(i%2)+.07*sin(a*3.))+Vector3.UP*(.29*(i%2)-.15))*radius)
		for i in 12:
			k.tri(top,ring[i-1],ring[i],tone.lightened(.044*row+.018*(i%3)))

static func crown(k,p:Vector3,size:Vector3,kind:int,index:int,dir:Vector3) -> void:
	_cluster(k,p,size,_palette(kind),index*413,dir,13)

static func grow(k, p: Vector3, h: float, kind: int, i: int) -> void:
	# kind 0/5 常绿松，1/2 绿，3 暖粉，4 秋橙
	if kind == 0 or kind == 5:
		_pine(k, p, h, i)
	else:
		_broadleaf(k, p, h, kind, i)


static func _broadleaf(k, o: Vector3, h: float, kind: int, i: int) -> void:
	var up: Vector3 = Vector3.UP
	var pal: Array[Color] = _palette(kind)
	var seed: int = i * 131 + kind * 17
	var base_ang: float = float(i) * 1.7 + float(kind) * 0.9
	var fork: Vector3 = o + up * (h * 0.46)
	var inner: Vector3 = fork - up * (h * 0.04)
	var top_dir: Vector3 = _dir(base_ang + 2.1)
	# 树干到分叉，中干直上顶簇
	k.cylinder(o - up * 0.38, fork, 0.17, BARK, 7, 0.12)
	k.cylinder(inner, o + top_dir * (h * 0.04) + up * (h * 1.02), 0.095, BARK_LIMB, 5, 0.045)
	for m: int in 3:
		var ld: int = seed + 1000 + m * 10
		var am: float = base_ang + TAU * float(m) / 3.0 + (_rnd(ld + 1) - 0.5) * 0.3
		var limb_h: float = h * (0.7 + 0.05 * float((m + i) % 3) + 0.04 * _rnd(ld + 2))
		var em: Vector3 = o + _dir(am) * (h * 0.18) + up * limb_h
		k.cylinder(inner, em, 0.085, BARK_LIMB, 5, 0.055)
		var hand: float = 1.0 if m % 2 == 0 else -1.0
		for s: int in 2:
			# s=0 外侧低枝，s=1 内侧高枝，左右随主枝交替
			var td: int = seed + 2000 + m * 100 + s * 10
			var turn: float = hand * (1.0 if s == 0 else -1.0)
			var ang: float = am + turn * (0.5 + 0.3 * _rnd(td + 1))
			var radial: float = h * (0.253 - 0.06 * float(s) + 0.044 * _rnd(td + 2))
			var height: float = h * (0.74 + 0.12 * float(s) + 0.05 * _rnd(td + 3))
			var twig_top: Vector3 = o + _dir(ang) * radial + up * height
			k.cylinder(em.lerp(fork, 0.12), twig_top, 0.05, BARK_TWIG, 4, 0.026)
			var r: Vector3 = Vector3(h * 0.197, h * 0.177, h * 0.193)
			_cluster(k, twig_top + up * (h * 0.04), r, pal, seed + 10000 + (m * 2 + s) * 1000, _dir(ang), 4)
	var top_r: Vector3 = Vector3(h * 0.229, h * 0.207, h * 0.229)
	_cluster(k, o + top_dir * (h * 0.05) + up * (h * 1.053), top_r, pal, seed + 17000, top_dir, 5)


static func _pine(k, o: Vector3, h: float, i: int) -> void:
	var up: Vector3 = Vector3.UP
	var pal: Array[Color] = _palette(0)
	k.cylinder(o - up * 0.38, o + up * (h * 0.98), 0.17, BARK, 7, 0.05)
	var counts: Array[int] = [7, 7, 6, 6, 5]
	for j: int in 5:
		var n: int = counts[j]
		var fj: float = float(j)
		var yb: float = h * (0.44 + 0.16 * fj)
		var radius: float = h * (0.36 - 0.058 * fj)*(1.+.07*cos(i*2.7+fj))
		var rise: float = h * (0.42 - 0.027 * fj)
		# 下层偏暗偏冷，上层偏亮偏暖
		var lift: float = fj * 0.12
		var layer: Array[Color] = [pal[0].lerp(pal[1], lift), pal[1].lerp(pal[2], lift), pal[2].lerp(pal[3], lift * 0.6), pal[3]]
		var under: Color = layer[0].darkened(0.12)
		var apex: Vector3 = o + up * (yb + rise)
		var low: Vector3 = o + up * (yb + radius * 0.18)
		var mid: PackedVector3Array = PackedVector3Array()
		var rim: PackedVector3Array = PackedVector3Array()
		var count: int = n * 2
		for m: int in count:
			var d: Vector3 = _dir(float(i) * 0.7 + fj * 0.9 + PI * float(m) / float(n))*(.88+.21*_rnd(i*121+j*16+m))
			var mid_r: float = radius * (0.56 if m % 2 == 0 else 0.46)
			mid.append(o + d * mid_r + up * (yb + rise * 0.4))
			if m % 2 == 0:
				rim.append(o + d * radius + up * (yb - radius * (.12+.19*_rnd(i*39+m))))
			else:
				rim.append(o + d * (radius * 0.68) + up * (yb + radius * 0.14))
		for m: int in count:
			var m1: int = (m + 1) % count
			_shade(k, apex, mid[m], mid[m1], layer, _radial(o, (mid[m] + mid[m1]) * 0.5))
			_shade(k, mid[m], mid[m1], rim[m1], layer, _radial(o, (mid[m] + rim[m1]) * 0.5))
			_shade(k, mid[m], rim[m1], rim[m], layer, _radial(o, (mid[m] + rim[m]) * 0.5))
			_face(k, low, rim[m1], rim[m], Vector3.DOWN, under)
		# 上四层各挂一枚嫩色新梢
		for tip in n:
			var t:=tip*2
			var shoot: Vector3 = (_radial(o, rim[t]).normalized() * 0.9 - up * 0.35).normalized()
			_leaf(k, rim[t], shoot, shoot.cross(up).normalized(), radius * .24, radius * .09, layer[2])


## 主簇加向阳副簇，再沿外侧贴 leaves 枚零散小叶。
static func _cluster(k, c: Vector3, r: Vector3, pal: Array[Color], seed: int, out: Vector3, leaves: int) -> void:
	_clump(k, c, r, pal, seed, 7)
	var bulge: Vector3 = c + Vector3(SUN.x * r.x * 0.5, SUN.y * r.y * 0.45, SUN.z * r.z * 0.5)
	var warm: Array[Color] = [pal[1], pal[2], pal[2], pal[3]]
	_clump(k, bulge, r * 0.76, warm, seed + 500, 5)
	var side_lobe:=out.rotated(Vector3.UP,1.28+_rnd(seed))*.74
	_clump(k,c+r*(side_lobe+Vector3.UP*.13),r*.595,pal,seed+750,5)
	for n: int in leaves+5:
		var ang: float = TAU * _rnd(seed + 30 + n)
		var el: float = 1.85 * _rnd(seed + 50 + n) - 0.64
		var d: Vector3 = Vector3(cos(ang) * cos(el), sin(el), sin(ang) * cos(el))
		d = (d + out * 0.7).normalized()
		var base: Vector3 = c + Vector3(d.x * r.x, d.y * r.y, d.z * r.z) * .944
		var side: Vector3 = d.cross(Vector3.UP)
		if side.length_squared() < 0.01:
			side = d.cross(Vector3.RIGHT)
		var length: float = minf(.52,r.y * (0.37 + 0.32 * _rnd(seed + 70 + n)))
		var color:Color=pal[2].lerp(pal[3],.22+.62*_rnd(seed+90+n))
		side=side.normalized()
		_leaf(k,base,d,side,length,length*.35,color)
		if n%2==0:
			_leaf(k,base+d*length*.27,(d+side*1.6).normalized(),d,length*.74,length*.25,pal[2])


## 两圈错开的叶冠分出肩部，避免轮廓变成尖锥。
static func _clump(k, c: Vector3, r: Vector3, pal: Array[Color], seed: int, ring: int) -> void:
	var top: Vector3 = c + Vector3(r.x * 0.12 * (_rnd(seed + 1) - 0.5), r.y * (1.02 + 0.2 * _rnd(seed + 2)), r.z * 0.12 * (_rnd(seed + 3) - 0.5))
	var bot: Vector3 = c + Vector3(r.x * 0.15 * (_rnd(seed + 4) - 0.5), -r.y * (0.8 + 0.25 * _rnd(seed + 5)), r.z * 0.15 * (_rnd(seed + 6) - 0.5))
	var spin: float = TAU * _rnd(seed + 7)
	var start:int=k._vertices.size()
	var upper:=PackedVector3Array()
	var high:=PackedVector3Array()
	var low:=PackedVector3Array()
	for m in ring:
		var ang:=spin+TAU*m/ring+.32*(_rnd(seed+10+m)-.5)
		var rr:=.86+.23*_rnd(seed+40+m)
		var dy:=.34*(_rnd(seed+70+m)-.5)
		upper.append(c+r*(_dir(ang+.18)*rr*.63+Vector3.UP*(.817+dy*.57)))
		high.append(c+r*(_dir(ang)*rr+Vector3.UP*(.35+dy)))
		low.append(c+r*(_dir(ang+.33)*(1.86-rr)+Vector3.UP*(-.38+dy)))
	for m in ring:
		var a:=high[m-1]
		var b:=high[m]
		var x:=low[m-1]
		var y:=low[m]
		var cap:=upper[m-1]
		var next:=upper[m]
		_face(k,top,cap,next,top-c,pal[1])
		_face(k,cap,next,a,(a+next)*.5-c,pal[1])
		_face(k,next,b,a,(a+next)*.5-c,pal[1])
		_face(k,a,b,x,(b+x)*.5-c,pal[1])
		_face(k,b,y,x,(b+x)*.5-c,pal[1])
		_face(k,bot,y,x,bot-c,pal[1])
	# 共位置顶点用一致的椭球法线，在每簇内部连续过渡，枝叶相接处留一点折面。
	for idx in range(start,k._vertices.size()):
		var n:Vector3=((k._vertices[idx]-c)/r).normalized()
		k._normals[idx]=n.lerp(k._normals[idx],.095).normalized()
		var light:=n.dot(SUN)
		k._inks[idx]=pal[1].lerp(pal[2] if light>0. else pal[0],absf(light)*.74)


## 叶片由着色器双面绘制。
static func _leaf(k, base: Vector3, dir: Vector3, side: Vector3, length: float, width: float, color: Color) -> void:
	var tip: Vector3 = base + dir * length
	var mid: Vector3 = base + dir * (length * 0.48)
	var s1: Vector3 = mid + side * width
	var s2: Vector3 = mid - side * width
	var nrm: Vector3 = dir.cross(side).normalized()
	_face(k, base, s1, tip, nrm, color)
	_face(k, base, tip, s2, nrm, color)


## 按法线与光向的关系取暗、基、亮三色。
static func _shade(k, a: Vector3, b: Vector3, c: Vector3, pal: Array[Color], out: Vector3) -> void:
	var d: float = _toward(a, b, c, out).dot(SUN)
	var color: Color = pal[1]
	if d > 0.3:
		color = pal[2].lerp(pal[1],.32)
	elif d < -0.1:
		color = pal[0].lerp(pal[1],.54)
	_face(k, a, b, c, out, color)


## 朝向 out 的单位法线。
static func _toward(a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> Vector3:
	var nrm: Vector3 = (c - a).cross(b - a)
	if nrm.dot(out) < 0.0:
		nrm = -nrm
	return nrm.normalized()


## Godot 以顺时针为正面，正面法线为 (c-a)×(b-a)；与 out 相反时交换 b、c。
static func _face(k, a: Vector3, b: Vector3, c: Vector3, out: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot(out) < 0.0:
		k.tri(a, c, b, color)
	else:
		k.tri(a, b, c, color)


static func _palette(kind: int) -> Array[Color]:
	var row: Array[String] = GREEN_A
	match kind:
		0, 5:
			row = PINE
		2:
			row = GREEN_B
		3:
			row = BLOSSOM
		4:
			row = AUTUMN
	var pal: Array[Color] = []
	for hex: String in row:
		var color: Color = Color(hex)
		color.a = LEAF_ALPHA
		pal.append(color)
	return pal


static func _dir(ang: float) -> Vector3:
	return Vector3(cos(ang), 0.0, sin(ang))


## at 相对 o 的水平径向。
static func _radial(o: Vector3, at: Vector3) -> Vector3:
	return Vector3(at.x - o.x, 0.0, at.z - o.z)


## 整数散列到 [0,1]，同一下标恒定，便于合批与复现。
static func _rnd(n: int) -> float:
	var x: int = (n * 2654435761 + 1013904223) & 0x3FFFFFFF
	x = ((x ^ (x >> 15)) * 2246822519) & 0x3FFFFFFF
	x = ((x ^ (x >> 13)) * 3266489917) & 0x3FFFFFFF
	x = (x ^ (x >> 16)) & 0x3FFFFFFF
	return float(x) / 1073741823.0
