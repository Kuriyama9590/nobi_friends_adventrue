extends RefCounted
## 软质外形用连续法线。每个零件只烘一次，运动时只更新关节。
const UP:=Vector3.UP

static func puff(k,c:Vector3,r:Vector3,ink:Color,n:=12,turn:=Basis.IDENTITY) -> void:
	var start:int=k._vertices.size()
	k.ball(c,r,ink,n)
	for i in range(start,k._vertices.size()):
		var d:Vector3=k._vertices[i]-c
		var normal:Vector3=turn*(d/(r*r)).normalized()
		k._vertices[i]=c+turn*d
		k._normals[i]=normal
		k._inks[i]=ink.darkened(.056*(1.-normal.y))

# 沿椭球表面缝一道细弧线，端点收圆。
static func seam(k,points:PackedVector3Array,r:float,ink:Color) -> void:
	for i in points.size():
		if i>0:k.cylinder(points[i-1],points[i],r,ink,6)
		puff(k,points[i],Vector3.ONE*r,ink,6)
