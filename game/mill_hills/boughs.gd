extends RefCounted
## 按树根所在的分区合批。阔叶的侧枝分高低，松树沿主干错开。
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
	var up:=Vector3.UP
	var pal:=_palette(kind)
	var seed:=i*131+kind*17
	var spin:=TAU*_rnd(seed)
	var lean:=_dir(spin)*h
	var trunk:=clampf(h*.046,.116,.215)
	var foot:=o+up*.24
	var fork:=o+up*h*(.344+.09*_rnd(seed+1))+lean*.033
	var heart:=o+up*h*.717-lean*.028
	var leader:=o+up*h*(1.01+.05*_rnd(seed+2))+lean*.095
	# 根颈收细，主干在分杈上方往反方向回弯。
	k.cylinder(o-up*.38,foot,trunk*1.46,BARK,8,trunk)
	k.cylinder(foot-up*.025,fork,trunk,BARK,8,trunk*.78)
	k.cylinder(fork-up*.04,heart,trunk*.76,BARK_LIMB,6,trunk*.44)
	k.cylinder(heart,leader,trunk*.45,BARK_LIMB,5,trunk*.19)
	# 花树横展，深绿树冠较高，金叶和嫩绿树冠稍宽。
	var shape:=Vector3(1.,1.09,.96)
	if kind==3:shape=Vector3(1.13,.81,1.08)
	elif kind!=1:shape=Vector3(1.05,.95,1.)
	for m in 3:
		var s:=seed+20*m
		var angle:=spin+TAU*m/3.+.48*(_rnd(s+3)-.5)
		var axis:=_dir(angle)
		var start:=fork.lerp(heart,.19*m)
		var joint:=start+h*(axis*(.133+.045*_rnd(s+4))+up*(.115+.059*_rnd(s+5)))
		var outer:=_dir(angle+.17+.23*_rnd(s+6))
		var tip:=o+h*(outer*(.255+.056*_rnd(s+7))+up*(.714+.064*m+.04*_rnd(s+8)))
		var inner:=_dir(angle-.78)
		var high:=o+h*(inner*(.155+.075*_rnd(s+9))+up*(.862+.083*_rnd(s+10)))
		k.cylinder(start,joint,trunk*.57,BARK_LIMB,5,trunk*.4)
		k.cylinder(joint,tip,trunk*.41,BARK_TWIG,5,trunk*.19)
		k.cylinder(joint.lerp(start,.3),high,trunk*.34,BARK_TWIG,4,trunk*.155)
		var radius:=shape*h*(.175+.042*_rnd(s+11))
		_cluster(k,tip+up*h*.035,radius,pal,s+10000,outer,4)
		_cluster(k,high,radius*1.046,pal,s+13000,inner,4)
	_cluster(k,leader,shape*h*.225,pal,seed+17000,_dir(spin),5)


# 每枝由脊顶、扇形垂梢和阴面合成。相邻枝沿主干螺旋生长，最低一圈露出木质分枝。
const SPRAY:=[
	Vector3(-.14,.04,0.),Vector3(.19,.01,-.49),Vector3(.76,-.18,-.57),
	Vector3(.65,-.055,-.17),Vector3(1.,-.23,0.),Vector3(.69,-.04,.19),
	Vector3(.78,-.13,.48),Vector3(.24,.04,.51)]

static func _pine(k, o: Vector3, h: float, i: int) -> void:
	var pal:=_palette(0)
	for j in pal.size():pal[j].a=.25
	var up:=Vector3.UP
	var spin:=TAU*_rnd(i+110)
	var tilt:=_dir(spin)*h*(.021+.035*_rnd(i+111))
	var stem:=o+up*h*1.28+tilt
	var radius:=clampf(h*.034,.14,.205)
	k.cylinder(o-up*.38,stem,radius,BARK,7,.035)
	var count:=18+i%3
	for j in count:
		var s:=i*617+j*13
		var t:=(j+_rnd(s)*.48)/count
		var axis:=_dir(spin+j*2.4+.3*_rnd(s+1))
		var side:=axis.cross(up)
		var span:=h*(.405-.303*t)*(.78+.32*_rnd(s+2))
		var base:=o.lerp(stem,.37+.565*t)
		var peak:=base+up*span*(.60+.22*_rnd(s+3))-axis*span*.07
		if j<6:
			k.cylinder(base-up*h*.048,base+(axis*.64-up*.098)*span,radius*.31,BARK_LIMB,3,.025)
		var rim:=PackedVector3Array()
		for v:Vector3 in SPRAY:
			rim.append(base+span*(axis*v.x+up*(v.y+.11*(_rnd(s+rim.size()+4)-.5))+side*v.z))
		var tint:=pal[1].lerp(pal[2],.45+t*.38+.17*_rnd(s+12))
		var fresh:=tint.lerp(pal[3],.18+.21*_rnd(s+9))
		var shade:=pal[0].lerp(pal[1],.51+t*.45)
		var keel:=base+span*(axis*.38-up*.156)
		for m in rim.size():
			var a:=rim[m-1]
			var b:=rim[m]
			var out:=(a+b)*.5-base+up*span*.45
			var light:=clampf(_toward(peak,a,b,out).dot(SUN),0.,1.)
			var first:int=k._vertices.size()
			_face(k,peak,a,b,out,shade.lerp(tint,.47+.53*light))
			# 梢端逐渐变浅，向内过渡到枝条投下的阴影。
			for v in range(first,k._vertices.size()):
				var reach:float=(k._vertices[v]-base).dot(axis)/span
				k._inks[v]=k._inks[v].lerp(fresh,smoothstep(.28,1.,reach)*.8)
			_face(k,keel,b,a,Vector3.DOWN,shade)
		for m in [4,2 if j%2==0 else 6]:
			var toward:=(rim[m]-base).normalized()
			var shoot:=(toward+up*.71).normalized()
			_leaf(k,rim[m]-toward*span*.08,shoot,shoot.cross(up).normalized(),span*.195,span*.079,fresh)
	# 顶芽收成一束，埋住中干末端。
	var tip:=stem+up*h*(.052+.052*_rnd(i+121))+tilt*.36
	for m in 10:
		var a:=spin+TAU*m/10.
		var b:=spin+TAU*(m+1)/10.
		var p:=stem+h*(_dir(a)*(.083-.035*(m%2))-up*(.159-.064*(m%2)))
		var q:=stem+h*(_dir(b)*(.048+.035*(m%2))-up*(.095+.064*(m%2)))
		_shade(k,tip,p,q,pal,_dir((a+b)*.5))
		k._inks[k._inks.size()-3]=pal[2].lerp(pal[3],.33)


## 主簇加向阳副簇，再沿外侧贴 leaves 枚零散小叶。
static func _cluster(k, c: Vector3, r: Vector3, pal: Array[Color], seed: int, out: Vector3, leaves: int) -> void:
	var buds:=_clump(k, c, r, pal, seed, 6)
	var bulge: Vector3 = c + Vector3(SUN.x * r.x * 0.5, SUN.y * r.y * 0.45, SUN.z * r.z * 0.5)
	var warm: Array[Color] = [pal[1], pal[2], pal[2], pal[3]]
	var warm_buds:=_clump(k, bulge, r * 0.76, warm, seed + 500, 4)
	var side_lobe:=out.rotated(Vector3.UP,1.28+_rnd(seed))*.74
	_clump(k,c+r*(side_lobe+Vector3.UP*.13),r*.595,pal,seed+750,4)
	# 从树冠肩部的实际顶点长出成对嫩叶，避免大块菱形叶尖悬在枝外。
	var bloom:=pal[1].r>pal[1].g and pal[1].b>pal[1].g
	for n in leaves+(3 if bloom else 1):
		var base:=buds[(seed+5*n)%buds.size()]
		var d:=(base-c).normalized()
		if n%2==0:
			base=warm_buds[(seed+5*n)%warm_buds.size()]
			d=(base-bulge).normalized()
		var across:=d.cross(Vector3.UP).normalized()
		var length:=minf(.27,r.y*(.22+.17*_rnd(seed+70+n)))
		var color:=pal[2].lerp(pal[3],.24+.35*_rnd(seed+90+n))
		if bloom:
			# 各簇散落小朵花，五瓣共用花心，与树冠一同受风。
			var vertical:=across.cross(d)
			var center:=base+d*.012
			color=pal[3].lerp(Color(1.,.925,.85,LEAF_ALPHA),.36)
			for petal in 5:
				var a:=petal*TAU/5.+seed*.37
				var axis:=across*cos(a)+vertical*sin(a)
				var toward:=(axis+d*.45).normalized()
				_leaf(k,center,toward,d.cross(axis),length*.56,length*.155,color)
		else:
			for sign_x:float in [-1.,1.]:
				var axis:=(d+across*sign_x*.75+Vector3.UP*.21).normalized()
				_leaf(k,base,axis,axis.cross(Vector3.UP).normalized(),length,length*.28,color)


## 主簇底部再收一圈，向阳和侧面副簇只保留肩部。
static func _clump(k, c: Vector3, r: Vector3, pal: Array[Color], seed: int, ring: int) -> PackedVector3Array:
	var top: Vector3 = c + Vector3(r.x * 0.12 * (_rnd(seed + 1) - 0.5), r.y * (1.02 + 0.2 * _rnd(seed + 2)), r.z * 0.12 * (_rnd(seed + 3) - 0.5))
	var bot: Vector3 = c + Vector3(r.x * 0.15 * (_rnd(seed + 4) - 0.5), -r.y * (0.8 + 0.25 * _rnd(seed + 5)), r.z * 0.15 * (_rnd(seed + 6) - 0.5))
	var spin: float = TAU * _rnd(seed + 7)
	var start:int=k._vertices.size()
	var upper:=PackedVector3Array()
	var high:=PackedVector3Array()
	var low:=PackedVector3Array()
	var skirt:=PackedVector3Array()
	for m in ring:
		var ang:=spin+TAU*m/ring+.32*(_rnd(seed+10+m)-.5)
		var rr:=.86+.23*_rnd(seed+40+m)
		var dy:=.34*(_rnd(seed+70+m)-.5)
		upper.append(c+r*(_dir(ang+.18)*rr*.63+Vector3.UP*(.817+dy*.57)))
		high.append(c+r*(_dir(ang)*rr+Vector3.UP*(.35+dy)))
		low.append(c+r*(_dir(ang+.33)*(1.86-rr)+Vector3.UP*(-.38+dy)))
		if ring==6:skirt.append(c+r*(_dir(ang+.14)*.64+Vector3.UP*(-.75+dy*.55)))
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
		if skirt.is_empty():
			_face(k,bot,y,x,bot-c,pal[1])
		else:
			_face(k,x,y,skirt[m],x-c,pal[1])
			_face(k,x,skirt[m],skirt[m-1],x-c,pal[1])
			_face(k,bot,skirt[m],skirt[m-1],bot-c,pal[1])
	# 共位置顶点用一致的椭球法线，在每簇内部连续过渡，枝叶相接处留一点折面。
	for idx in range(start,k._vertices.size()):
		var n:Vector3=((k._vertices[idx]-c)/r).normalized()
		k._normals[idx]=n.lerp(k._normals[idx],.095).normalized()
		var light:=n.dot(SUN)
		k._inks[idx]=pal[1].lerp(pal[2] if light>0. else pal[0],absf(light)*.74)
	return high+low+upper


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


## 整数散列到 [0,1]，同一下标恒定，便于合批与复现。
static func _rnd(n: int) -> float:
	var x: int = (n * 2654435761 + 1013904223) & 0x3FFFFFFF
	x = ((x ^ (x >> 15)) * 2246822519) & 0x3FFFFFFF
	x = ((x ^ (x >> 13)) * 3266489917) & 0x3FFFFFFF
	x = (x ^ (x >> 16)) & 0x3FFFFFFF
	return float(x) / 1073741823.0
