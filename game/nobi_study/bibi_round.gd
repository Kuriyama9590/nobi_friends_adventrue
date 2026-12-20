extends RefCounted
## 18 版在 17 版的一体头耳上重新塑形。沿用原来的关节、毛色和摆动权重。

static func shape(p:Vector3,ear:float,soft:=false) -> Vector3:
	var x:=p.x
	var y:=p.y
	var upper:=smoothstep(12.,87.,y)
	# 白耳顶向中间移，收紧耳窝。杏色耳冠比白耳低，外轮廓从顶部向外逐渐放宽。
	var seam:=exp(-pow((x-7.)/11.,2.))
	p.x+=upper*8.7*smoothstep(-90.,-39.,x)*(1.-smoothstep(12.,61.,x))
	p.x-=upper*3.6*exp(-pow((x-50.)/17.,2.))
	p.y+=upper*(-2.4+4.3*seam-5.2*smoothstep(1.,23.,x)+2.3*exp(-pow((x-28.)/14.,2.)))
	var rim:=smoothstep(38.,93.,x)
	p.x-=rim*(3.*smoothstep(16.,32.,y)+10.8*smoothstep(37.,63.,y))
	p.x+=rim*(2.3*exp(-pow((y-30.)/12.,2.))-1.2*exp(-pow((y-15.)/8.,2.)))
	# 收一点太阳穴，把脸颊的体积放在接近下颌的位置，下巴中央仍贴着肩。
	var side:=smoothstep(42.,92.,absf(x))
	var cheek:=exp(-pow((y+34.)/17.,2.))
	if soft:
		# 烘焙前下颌与 Nobi 共用 CHEEKS 截面。保留这段圆弧，只在正面两角略收宽。
		p.x-=signf(x)*side*1.7*smoothstep(7.,47.,-y)*(1.-ear)
	else:
		p.x+=signf(x)*side*(2.1*cheek-2.5*exp(-pow(y/13.,2.)))*(1.-ear)
		p.y-=3.3*side*cheek*(1.-ear)
	p.z+=signf(p.z)*side*cheek*1.8*(1.-ear)
	# 沿原来的卷曲方向拉长耳瓣。内侧略往前让，给耳尖回摆留空。
	var tip:=ear*(1.-smoothstep(0.,57.,y))
	p.y-=17.*tip
	p.x-=tip*(2.6+2.8*smoothstep(38.,75.,x))
	p.z+=tip*(3.+5.*(1.-smoothstep(35.,72.,x)))
	p.z+=1.9*ear*exp(-pow((y-30.)/10.,2.))*(1.-smoothstep(55.,80.,p.z))
	if not soft:return p
	# 把两耳间的凹点移向中线。在耳根上方补出弧顶，下端的耳尖不动。
	var top:=smoothstep(24.,75.,p.y)
	var bridge:=exp(-pow((p.x-16.)/32.,2.))
	p.x-=top*8.*bridge
	p.y+=top*10.5*exp(-pow((p.x-44.)/31.,2.))*smoothstep(0.,26.,p.x)
	p.z+=top*5.*signf(p.z)*smoothstep(0.,22.,absf(p.z))*exp(-pow((p.x-45.)/34.,2.))
	# 前侧耳瓣收窄后，补回耳根后方的弧面，避免转到背面时轮廓在耳瓣与后脑间突跳。
	var crown:=pow(smoothstep(18.,57.,p.y),1.8)*(1.-smoothstep(58.,92.,p.y))
	var rear:=(1.-smoothstep(-2.,22.,p.z))*(1.-.6*smoothstep(8.,54.,-p.z))
	p.x+=11.9*crown*rear*smoothstep(26.,66.,p.x)
	# 斜前方能看到耳瓣翻过耳根的接缝，只抬高两片弧面之间的浅凹。
	if p.y>66. and p.x>0.:
		var fold:=Vector2((p.x-50.)/14.,(p.z+10.4)/7.6)
		p.y+=1.66*exp(-fold.length_squared())*smoothstep(66.,80.,p.y)
	return p

static func build(source:ArrayMesh,soft:=false) -> ArrayMesh:
	var data:=source.surface_get_arrays(0)
	var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var weights:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var index:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	var moved:=PackedVector3Array()
	moved.resize(verts.size())
	for i in verts.size():
		moved[i]=shape(verts[i],weights[i].x,soft)
	# 将新旧面法线的差异传给顶点，保留烘焙时耳弯上的柔和法线。
	var before:=PackedVector3Array()
	var after:=PackedVector3Array()
	before.resize(verts.size())
	after.resize(verts.size())
	for k in range(0,index.size(),3):
		var a:=index[k]
		var b:=index[k+1]
		var c:=index[k+2]
		var n:=(verts[c]-verts[a]).cross(verts[b]-verts[a])
		var m:=(moved[c]-moved[a]).cross(moved[b]-moved[a])
		for j in range(k,k+3):
			before[index[j]]+=n
			after[index[j]]+=m
	for i in verts.size():
		normals[i]=Quaternion(before[i].normalized(),after[i].normalized())*normals[i]
	data[Mesh.ARRAY_VERTEX]=moved
	data[Mesh.ARRAY_NORMAL]=normals
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh

## 在近镜头的一侧拥抱时，垂耳沿太阳穴略往外让，露出笑眼。
static func turn_ear(actor:Node3D,t:float) -> void:
	var close:=smoothstep(.36,1.12,t)-smoothstep(3.63,4.53,t)
	var hinge:=Vector3(58.,46.,52.)
	var fold:=Basis(Vector3.BACK,.20*close).scaled_local(Vector3(1.,1.-.30*close,1.))
	var move:=Transform3D(fold,hinge-fold*hinge+Vector3(0.,3.,-5.)*close)
	actor.ear_motion=move*actor.ear_motion
	for mat in [actor.surface,actor.outline]:
		mat.set_shader_parameter("ear_motion",actor.ear_motion)
