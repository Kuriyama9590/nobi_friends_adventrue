extends "res://tests/tent_flow.gd"
## 按 Blender 实装三角面量床垫高度、角色边缘和帘内净空，不从模型脚点推算。
var mats:Array=[]
var canopy:Array=[]
var seated_samples:=0

func collect()->void:
	var v=g.tent_view
	for m:MeshInstance3D in v.shelter.find_children("*","MeshInstance3D",true,false):
		var fabric:=String(m.name)
		var mat:=fabric in ["WinterQuilt","FoldedDuvet"]
		if not mat and not fabric.begins_with("CanopySlope"):continue
		var tri:=TriangleMesh.new()
		var local:Transform3D=v.root.global_transform.affine_inverse()*m.global_transform
		check(tri.create_from_faces(local*m.mesh.get_faces()),"读取布面 "+fabric)
		if mat:mats.append(tri)
		else:canopy.append(tri)
	check(mats.size()==2 and canopy.size()==2,"两层铺面与双斜顶")

func top(p:Vector3,cloths:Array)->float:
	var y:=-INF
	for tri:TriangleMesh in cloths:
		var hit:Dictionary=tri.intersect_segment(Vector3(p.x,3.,p.z),Vector3(p.x,-.4,p.z))
		if not hit.is_empty():y=maxf(y,hit.position.y)
	return y

func vertices(model:Node3D)->PackedVector3Array:
	var pts:=PackedVector3Array()
	for m:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not m.is_visible_in_tree():continue
		var local:Transform3D=g.tent_view.root.global_transform.affine_inverse()*m.global_transform
		for surface in m.mesh.get_surface_count():
			pts.append_array(local*m.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	return pts

func extent(points:PackedVector3Array,axis:Vector3)->float:
	var high:=-INF
	for p in points:high=maxf(high,axis.dot(p))
	return high

func audit(tag:String)->void:
	var verts:={}
	var lights:=vertices(g.tent_view.stars)
	var bottom:=-extent(lights,Vector3.DOWN)
	var lamp_left:=-extent(lights,Vector3.LEFT)
	var lamp_right:=extent(lights,Vector3.RIGHT)
	var attachment:=[INF,INF]
	for p in lights:
		if absf(p.x)<.72:continue
		var k:=int(p.x>0.)
		attachment[k]=minf(attachment[k],top(p,canopy)-p.y)
	print("STARS ",tag," bottom=",bottom," length=",lamp_right-lamp_left," roof gap=",attachment)
	check(lamp_right-lamp_left>1.54 and lamp_left> -1. and lamp_right<1.,"整串在前帘内")
	for gap in attachment:check(absf(gap)<.02,"灯串端点接到顶布")
	if g.tent_view.book.visible:
		check(bottom-extent(vertices(g.tent_view.book),Vector3.UP)>1.,"绘本与灯串分离")
	for id in t.guests:
		var model:Node3D=g.art.models[id]
		var pts:=vertices(model)
		verts[id]=pts
		var low:=-extent(pts,Vector3.DOWN)
		var high:=extent(pts,Vector3.UP)
		print("STAR GAP ",id," ",bottom-high)
		check(bottom-high>.06,"灯串高于耳尖与鹿角 "+str(id))
		var ground:=INF
		var ceiling:=INF
		var side:=INF
		var back:=INF
		var front:=INF
		var rect:=Rect2(g.camera.unproject_position(model.global_position),Vector2.ZERO)
		var edge:float=g.ui.panel.get_global_transform_with_canvas().origin.x
		var visible:=Rect2(0.,0.,edge,root.get_visible_rect().size.y)
		for p in pts:
			rect=rect.expand(g.camera.unproject_position(g.tent_view.root.to_global(p)))
			if p.y<low+.09:ground=minf(ground,p.y-top(p,mats))
			if p.y>high-.36:ceiling=minf(ceiling,top(p,canopy)-p.y)
			side=minf(side,1.684-absf(p.x))
			back=minf(back,p.z+.944)
			front=minf(front,1.146-p.z)
		print("CONTACT ",tag," id=",id," y=",low,"..",high," foot=",ground," roof=",ceiling," side=",side," back=",back," front=",front," rect=",rect," viewport=",visible)
		check(visible.encloses(rect) and pts.size()>0 and model.visible,"全身入镜 "+str(id))
		check(side>0. and back>0. and front>0. and ceiling>.015,"在毯下 "+str(id))
		check(absf(ground)<.017,"贴合软垫 "+str(id))
		seated_samples+=1
	for i in verts:
		for j in verts:
			if j<=i:continue
			var dir:Vector3=(g.art.models[i].position-g.art.models[j].position).normalized()
			var gap:float=-extent(verts[i],-dir)-extent(verts[j],dir)
			print("SEPARATION ",tag," ",i,"-",j," gap=",gap)
			check(gap>0.,"角色间有分隔面 "+str([i,j]))

func run()->void:
	setup()
	if not walk():
		finish()
		return
	for a in s.people:a.look=2
	g.ui.games_menu.shortcut.pressed.emit()
	g._process(.06)
	for key in ["preview-1","build-1","group-1"]:
		if not tap(key):
			finish()
			return
	wait_phase("rest")
	for i in 8:g._process(.06)
	collect()
	audit("reading")
	tap("sleep-1")
	for i in 6:g._process(.08)
	audit("nap")
	check(seated_samples==10,"全员两态")
	finish()
