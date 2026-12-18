extends "res://mill_3d/kit.gd"

## 风化零件。只覆盖 box，签名与基类一致，梁木经 beam 同样受益。
## 中大件把直角盒换成真实小倒角：六个主面留在原平面并向内缩进，十二条斜边和八个角只削不补，外包围不变。
## 斜边按固定主光方向迎光略亮、背光略深，顶点色 alpha 和 UV 仍由基类 quad/tri 写入。每件 44 个三角，直角盒 12 个。
## 带 alpha 的光窗和薄于 THIN 或最长边不足 56 厘米的细小构件原样交给 super.box。
## 绕序按基类 n=(d-a).cross(b-a) 核对，法线背离盒心才保留，镜像或斜切的基底也不会翻面。
const BEVEL := .015
const THIN := .099
const LIGHT := Vector3(-.36,.8,.48)
const LIT := .12
const SHADE := .16


# 窗格四边独立定位，用于框内阴影和帘褶。其余长边 UV 仍按米计。
func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color) -> void:
	var start:=_uv.size()
	super.quad(a,b,c,d,color)
	if _uv.size()==start:return
	var glass:=color.a>.073 and color.a<.35 and absf(b.y-a.y)>.23 and d.distance_to(a)>.2
	var tile:=is_equal_approx(color.a,.75)
	if not glass and not tile:return
	_uv[start]=Vector2(0,0)
	_uv[start+1]=Vector2(0,1)
	_uv[start+2]=Vector2(1,1)
	_uv[start+3]=Vector2(1,0)

# 圆窗整片共用一幅帘影，避免每个扇形三角从头重复。
func cylinder(a:Vector3,b:Vector3,radius:float,color:Color,segments:=12,top_radius:=-1.0) -> void:
	var start:=_uv.size()
	super.cylinder(a,b,radius,color,segments,top_radius)
	if color.a<.073 or color.a>.35 or radius<=0.:return
	var across:=Vector3.UP.cross(b-a).normalized()
	for i in range(start,_uv.size()):
		var delta:=_vertices[i]-a
		_uv[i]=Vector2(.5,.5)+Vector2(delta.dot(across),delta.y)/(2.*radius)

func box(center: Vector3,size: Vector3,color: Color,basis:=Basis.IDENTITY) -> void:
	var h := size*.5
	var thin := minf(h.x,minf(h.y,h.z))
	if color.a<.999 or thin*2.0<THIN or maxf(size.x,maxf(size.y,size.z))<.56:
		super.box(center,size,color,basis)
		return
	var b := minf(BEVEL,thin*.4)
	var axis := PackedVector3Array([basis.x,basis.y,basis.z])
	var face := PackedVector3Array()
	var inner := PackedVector3Array()
	for k: int in 3:
		inner.append(axis[k]*(h[k]-b))
		face.append(center-axis[k]*h[k])
		face.append(center+axis[k]*h[k])
	for k: int in 3:
		var u := (k+1)%3
		var v := (k+2)%3
		for i: int in 2:
			var c := face[k*2+i]
			_quad(c-inner[u]-inner[v],c-inner[u]+inner[v],c+inner[u]+inner[v],c+inner[u]-inner[v],center,color,0.0)
	for k: int in 3:
		var j := (k+1)%3
		var m := (k+2)%3
		for ik: int in 2:
			for ij: int in 2:
				var ck := face[k*2+ik]
				var cj := face[j*2+ij]
				var dk := inner[k]*float(ik*2-1)
				var dj := inner[j]*float(ij*2-1)
				_quad(ck+dj-inner[m],ck+dj+inner[m],cj+dk+inner[m],cj+dk-inner[m],center,color)
	for i: int in 8:
		var d0 := inner[0]*float((i&1)*2-1)
		var d1 := inner[1]*float(((i>>1)&1)*2-1)
		var d2 := inner[2]*float(((i>>2)&1)*2-1)
		_tri(face[i&1]+d1+d2,face[2+((i>>1)&1)]+d0+d2,face[4+((i>>2)&1)]+d0+d1,center,color)


## 法线背离盒心才按原顺序写入，否则倒序。主面 tone 为 0，保持原色。
func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,mid: Vector3,ink: Color,tone: float = 1.0) -> void:
	var n := (d-a).cross(b-a)
	if n.dot(a+b+c+d-mid*4.0)<0.0:
		quad(a,d,c,b,_tone(ink,-n,tone))
	else:
		quad(a,b,c,d,_tone(ink,n,tone))


func _tri(a: Vector3,b: Vector3,c: Vector3,mid: Vector3,ink: Color) -> void:
	var n := (c-a).cross(b-a)
	if n.dot(a+b+c-mid*3.0)<0.0:
		tri(a,c,b,_tone(ink,-n,1.0))
	else:
		tri(a,b,c,_tone(ink,n,1.0))


func _tone(ink: Color,n: Vector3,k: float) -> Color:
	if k<=0.0:
		return ink
	var t := n.normalized().dot(LIGHT)
	return ink.lightened(t*LIT*k) if t>0.0 else ink.darkened(-t*SHADE*k)
