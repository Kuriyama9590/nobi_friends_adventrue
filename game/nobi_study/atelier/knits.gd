extends RefCounted
## 开场薄毛衫。所有细节都在上衣槽，清空它即可恢复原身。
const W = preload("res://nobi_study/winter_clothes.gd")
# 衣片、领边、浅色纱线
const YARN = {
	"Nobi":["f6b6a9","e89b93","ffdfc8"],
	"Bobo":["94adc5","7895b2","c9dce7"],
	"Bibi":["f6d79a","deb878","ffefcd"],
	"Banban":["c7b8da","ad9ac6","e3d9f3"],
	"Yesbi":["aac789","90ae74","d8e7b8"],
}

static func dress(w, actor: Node3D, slot: int, joint: Node3D, id: int) -> void:
	w.cloth = null
	if id != 22 or slot != 1 or not YARN.has(actor.hero):
		return
	var root = Node3D.new()
	root.name = w.PLACE[slot]
	joint.add_child(root)
	w.cloth = root
	var d = W.Dresser.new(w,actor,root)
	var fruit = d.hero=="Yesbi"
	var cat = d.hero=="Banban"
	var yarn = YARN[d.hero]
	var s = W.ShellSurf.new()
	s.field = d.field_of(joint,"root" if fruit else "body")
	# 主片比冬日棉衣薄，在下摆上方留出一小道松量。
	var low = -79. if fruit else -21.
	var high = -36. if fruit else 14.
	s.table = [[low,3.1],[low+4.,3.4],[low+7.,4.6],[low+13.,4.3],[high-7.,3.4],[high,2.4]]
	var hole = {"x":22. if cat else 0.,"y":-10.,"rx":12. if cat else 14.,"ry":8.5 if cat else 11.7}
	var holes = [] if fruit else [hole]
	var rows = []
	for k in 17:
		rows.append({"y":lerpf(low+1.,high-1.,k/16.)})
	var shape = func(y,a):
		# 侧缝向上收出浅开衩。圆领前片略低于后片。
		var notch = maxf(0.,1.-absf(cos(a)) * 8.)
		var rise = notch * (4. if d.hero in ["Banban","Bobo"] else 1.6)
		var dip = maxf(0.,cos(a)) * (1. if fruit else 3.)
		return y + rise*(1.-smoothstep(low,low+9.,y)) - dip*smoothstep(high-12.,high,y)
	d.emit(W._loft_shell(s,rows,96,holes,shape),yarn[0],.62,5)
	_rib(d,s,holes,shape,low,1.,yarn[1])
	_rib(d,s,holes,shape,high,-1.,yarn[1])
	if not fruit:
		d.emit(W._tail_rim(s,hole.x,hole.y,hole.rx,hole.ry,1.55,36),yarn[1])
	match d.hero:
		"Nobi","Yesbi":
			var a = -.54 if fruit else .51
			var y = -58. if fruit else -5.
			d.emit(W._patch(s,a,y,15.,12.,3.,1.55,1.85),yarn[0],.38)
			var p = W.PatchMap.new(s,a,y,1.94)
			d.emit(W._stitch_loop(p,15.,12.,1.5,1.5,1.2,.37),yarn[2])
			d.emit(W._box_patch(p,Vector2(0,5),Vector2.RIGHT,6.9,.95,.66),yarn[1])
		"Bibi":
			_button(d,s)
		"Bobo","Banban":
			for side in [-1,1]:
				_seam(d,s,side,yarn[2])
	d.finish()

static func _rib(d,s,holes,shape,y,dir,shade) -> void:
	# 圆角折回衣内。细棱沿周向与针织纹同频。
	var rows = []
	for p in [[0.,-3.8],[0.,.2],[.7,1.],[3.5,1.],[4.4,.4],[4.4,-1.]]:
		rows.append({"y":y+dir*p[0],"lift":p[1]})
	if dir<0:
		rows.reverse()
	var sample = func(row,a):
		var h = shape.call(row.y,a)
		return s.pt(h,a,row.lift+.22*cos(46.*a))
	d.emit(W._loft_fn(rows,184,sample,holes),shade,.28,5)

static func _button(d,s) -> void:
	var p = s.pt(2.,0.,1.2)
	d.emit(W._patch(s,0,3.2,7.,11.,2.,.7,1.1),YARN.Bibi[1])
	d.emit(W._ellipsoid(Vector3(3.25,3.25,1.5),0.,9,18,10),"aa6942",.34,0,W.CREAM,null,
		W._place(Vector3.ZERO,p))
	for sign_x in [-1,1]:
		d.emit(W._ellipsoid(Vector3(.48,.55,.3),0.,8,8,6),"633525",0.,0,W.CREAM,null,
			W._place(Vector3.ZERO,p+Vector3(sign_x*1.05,0,1.4)))

static func _seam(d,s,side,shade) -> void:
	# 肩缝沿弧面从领口斜向袖窿。雾紫款以同色细针收口。
	for i in 7:
		var a = side*(.54+i*.077)
		var y = 6.2-i*2.35
		var p = W.PatchMap.new(s,a,y,.44)
		var thread = shade if d.hero=="Bobo" else YARN.Banban[1]
		d.emit(W._box_patch(p,Vector2.ZERO,Vector2(side,-.59),1.4,.34,.52),thread)
