extends SceneTree
## 直接读取 Bibi 一体头网格：U>=0.5 为耳瓣，其余为头部；Z 乘 HEAD_DEPTH 还原头部纵深。
## 报告全头（不含耳瓣）纵深、耳瓣相对头部最大前伸及占纵深比例、耳瓣下段(y<=25)最大 X 宽。
const Rabbit=preload("res://nobi_study/nobi.gd")
const HEAD_RES:="res://nobi_study/bibi_head.res"

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var mesh:Mesh=load(HEAD_RES) as Mesh if ResourceLoader.exists(HEAD_RES) else null
	var data:Array=mesh.surface_get_arrays(0) if mesh!=null and mesh.get_surface_count()>0 else []
	var verts:Variant=data[Mesh.ARRAY_VERTEX] if not data.is_empty() else null
	var uvs:Variant=data[Mesh.ARRAY_TEX_UV] if not data.is_empty() else null
	if not (verts is PackedVector3Array) or (verts as PackedVector3Array).is_empty() or not (uvs is PackedVector2Array):
		push_error("头部资源缺失或顶点/UV 数据缺失：%s"%HEAD_RES)
		quit(1)
		return
	var v:PackedVector3Array=verts
	var w:PackedVector2Array=uvs
	if v.size()!=w.size():
		push_error("顶点与 UV 数量不一致：%d vs %d"%[v.size(),w.size()])
		quit(1)
		return
	var head_zlo:=INF
	var head_zhi:=-INF
	var ear_zhi:=-INF
	var low_xlo:=INF
	var low_xhi:=-INF
	var head_n:=0
	var ear_n:=0
	var low_n:=0
	var finite:=true
	for i in v.size():
		var p:=v[i]
		var uv:=w[i]
		if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z) and is_finite(uv.x) and is_finite(uv.y)):
			finite=false
			continue
		var z:=p.z*Rabbit.HEAD_DEPTH
		if uv.x>=.5:
			ear_n+=1
			ear_zhi=maxf(ear_zhi,z)
			if p.y<=25.:
				low_n+=1
				low_xlo=minf(low_xlo,p.x)
				low_xhi=maxf(low_xhi,p.x)
		else:
			head_n+=1
			head_zlo=minf(head_zlo,z)
			head_zhi=maxf(head_zhi,z)
	if not finite: push_error("头部顶点或 UV 含非有限值")
	if head_n==0 or ear_n==0: push_error("缺少头部或耳瓣顶点：head=%d ear=%d"%[head_n,ear_n])
	if low_n==0: push_error("耳区缺少 y<=25 的顶点")
	if not finite or head_n==0 or ear_n==0 or low_n==0:
		quit(1)
		return
	var depth:=head_zhi-head_zlo
	var protrude:=ear_zhi-head_zhi
	var low_width:=low_xhi-low_xlo
	if not (is_finite(depth) and depth>0. and is_finite(protrude) and is_finite(low_width) and low_width>0.):
		push_error("测量结果非有限或无效：depth=%s protrude=%s low_width=%s"%[depth,protrude,low_width])
		quit(1)
		return
	print("Bibi 头部纵深（不含耳瓣，Z*%.2f）=%.2f（z %.2f..%.2f，%d 顶点）"%[Rabbit.HEAD_DEPTH,depth,head_zlo,head_zhi,head_n])
	print("Bibi 耳瓣最大前伸=%.2f（耳瓣最前 %.2f − 头部最前 %.2f），占纵深 %.1f%%（%d 顶点）"%[protrude,ear_zhi,head_zhi,protrude/depth*100.,ear_n])
	print("Bibi 耳瓣下段(y<=25)最大 X 宽=%.2f（%d 顶点）"%[low_width,low_n])
	quit(0)
