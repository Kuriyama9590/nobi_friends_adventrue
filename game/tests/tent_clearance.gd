extends "res://tests/tent_final.gd"
## 对帘口实测，使用原装扮网格顶点，椅座内缘 ±.555，灯串取实际界限。
var peak:=0.
var widest:=0.
var samples:=0
func scan()->void:
	var v=g.tent_view
	var m:Node3D=g.art.models[t.inside]
	var quilt:=den()
	var width:=0.
	var high:=0.
	var margin:=INF
	var light:=_box(v.stars)
	var chair:=INF
	var headroom:=INF
	for mesh:MeshInstance3D in m.find_children("*","MeshInstance3D",true,false):
		if not mesh.is_visible_in_tree():continue
		var trans:Transform3D=v.root.global_transform.affine_inverse()*mesh.global_transform
		for j in mesh.mesh.get_surface_count():
			var vertices:PackedVector3Array=trans*mesh.mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]
			for p in vertices:
				width=maxf(width,absf(p.x))
				high=maxf(high,p.y)
				if quilt:
					if p.z>1.271:continue
					chair=minf(chair,.9487-absf(p.x))
					if p.y>1.:
						headroom=minf(headroom,1.97-.62*absf(p.x)-p.y)
						if p.z>=light.position.z and p.z<=light.end.z and p.x>=light.position.x and p.x<=light.end.x:
							margin=minf(margin,light.position.y-p.y)
					continue
				if p.z>1.054:continue
				if p.y<=.51:chair=minf(chair,.555-absf(p.x))
				# v4 前檐深入至 1.0531，按复开实测半宽 .28 的最低净高核算。
				if p.y>1.:
					headroom=minf(headroom,1.3032-.62*maxf(0.,absf(p.x)-.28)-p.y)
					if absf(p.x)<.26 and absf(p.z-.75)<.04:margin=minf(margin,light.position.y-p.y)
	samples+=1
	peak=maxf(peak,high)
	widest=maxf(widest,width)
	check(chair>0. and headroom>0. and margin>0. and width<.67,"椅帘净空 "+str([t.inside,t.phase,t.elapsed,chair,headroom,margin,width]))
func run()->void:
	setup()
	if not walk():
		finish()
		return
	g.ui.games_menu.shortcut.pressed.emit()
	g._process(.06)
	tap("preview-1")
	tap("build-1")
	for i in 5:
		s.people[i].look=2
	for i in 5:
		var mate:=1 if i==0 else i
		if not tap("partner"+str(mate)) or not tap("book-1" if i==0 else "outside-1"):break
		if not wait_phase("enter"):break
		peak=0.
		widest=0.
		for j in 12:
			g._process(.08)
			scan()
		check(t.phase=="rest","低帧入座")
		inspect("rest"+str(i))
		await proof("wide"+str(i))
		tap("sleep-1")
		scan()
		tap("leave-1")
		while t.active() and samples<160:
			scan()
			g._process(.08)
		print("PASSAGE ",i," peak=",peak," halfspan=",widest," n=",samples)
		check(not t.active() and t.near(s),"退出仍能操作")
	check(samples>=110,"五位双向经过帘子")
	finish()
