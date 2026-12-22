extends Node3D

## 一米一个单位，X 向东，Z 向南。所有镜头共用这一间屋。
const Hearth = preload("res://nobi_study/studio_room/hearth.gd")
const Factory = preload("res://nobi_study/studio_room/interior.gd")
var house: Hearth
var data: Dictionary
var fixtures := []
var decor := Factory.new()
const Weave = preload("res://nobi_study/studio_room/weave.gd")
var floor_colors := [["b57b57","ce905e","c68356","d89c68"],["744838","865642","835443","946749"],["ddb994","d8b38f","efcba5","d1a685"],["8e807a","b4a193","997f74","ad9382"]]
var wall_colors := [["97b5a2","467170","63897b"],["e8b2a6","984b55","b4686c"],["99baca","385471","59718c"],["f6d296","a56838","c58b46"]]
var photo: Texture2D
var garland: Node3D
var charms: Node3D
var focus := -1
var contact: PlaneMesh
var faded := {}
var translucent := {}

func sightlines(points: Array, enabled: bool) -> void:
	if not enabled and faded.is_empty(): return
	for j in fixtures.size():
		var obj: Dictionary = data.items[j]
		if obj.kind in Hearth.SOFT: continue
		var cover := false
		if enabled:
			var box := house.footprint(obj)
			var height: float = Hearth.CATALOG[obj.kind][3]
			for k in points.size():
				var delta: Vector2 = points[k]-obj.at
				if absf(delta.x)>box.size.x*.5+.196 or delta.y>=0.: continue
				var face := .54 if k<3 else (.41 if k==3 else .31)
				if -delta.y<box.size.y*.5+maxf(0.,height*1.15-face):
					cover = true
					break
		var node: Node3D = fixtures[j]
		if cover==faded.has(node): continue
		if cover:
			var original := {}
			for child in node.get_children():
				if not child is MeshInstance3D or not child.material_override: continue
				var material: StandardMaterial3D = child.material_override
				original[child] = material
				if not translucent.has(material):
					var ghost := material.duplicate() as StandardMaterial3D
					ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					ghost.albedo_color.a = .16
					ghost.cull_mode = BaseMaterial3D.CULL_BACK
					translucent[material] = ghost
				child.material_override = translucent[material]
			faded[node] = original
		else:
			for child in faded[node]: child.material_override = faded[node][child]
			faded.erase(node)

func _shadow(node: Node3D, kind: int) -> void:
	if kind in Hearth.SOFT: return
	if not contact:
		var template := preload("res://mill_3d/friends.gd").new()
		contact = template._shadow_mesh()
		template.free()
		contact.material.albedo_color = Color(1.,1.,1.,.58)
	var obj := MeshInstance3D.new()
	var dims: Array = Hearth.CATALOG[kind]
	obj.mesh = contact
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(obj)
	obj.position = Vector3(.03,.024,.045)
	obj.scale = Vector3(dims[1]+.33,1.,1.36*dims[2]+.43)


func _pack(first: int, center: Vector3) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	holder.position = center
	for i in range(get_child_count()-2,first-1,-1):
		var child := get_child(i) as Node3D
		child.reparent(holder,false)
		child.position -= center
	return holder

func _make(o: Dictionary) -> Node3D:
	var first := get_child_count()
	var at := Vector3.ZERO
	if o.kind<5:
		var p: Vector2 = Hearth.BASE[o.kind]
		at = Vector3(p.x,0,p.y)
	match o.kind:
		0: _sofa()
		1: _pine()
		2: _mirror()
		3: _counter()
		4: _rug(o.tone)
		_: decor.build(o)
	var node := _pack(first,at)
	if o.kind<4 and o.tone:
		var t: Array = Factory.PAIRS[o.tone]
		var shades := ["16585b","2b7672","408e80","62ae95","479881","b92e3d","9f4d36","b6d5bd","285d63","dfa45c","d82c33","f88b50","288282"]
		for n in node.get_children():
			if n is MeshInstance3D:
				var index := shades.find(n.material_override.albedo_color.to_html(false))
				if index>=0: n.material_override = paint(t[int(index in [2,3,7,9,11])])
	_shadow(node,o.kind)
	if o.kind==3 and photo: set_photo(photo)
	return node

func place(i: int) -> void:
	var obj: Dictionary = data.items[i]
	var node: Node3D = fixtures[i]
	node.position = Vector3(obj.at.x,0,obj.at.y)
	node.rotation.y = -obj.turn*PI/2

func refresh(i: int) -> void:
	if i<fixtures.size():
		var old: Node3D = fixtures[i]
		faded.erase(old)
		remove_child(old)
		old.queue_free()
		if i==1: bulbs.clear()
		fixtures[i] = _make(data.items[i])
	else:
		fixtures.append(_make(data.items[i]))
	place(i)

func spotlight(i: int) -> void:
	if focus==i: return
	focus = i
	for j in fixtures.size():
		var obj: Dictionary = data.items[j]
		place(j)
		fixtures[j].visible = i==-1 or j==i or obj.kind in Hearth.SOFT or (i>=0 and obj.at.y<data.items[i].at.y-2.32)
		if j==i: fixtures[j].rotation.y=0

var paints := {}
var meshes := {}
var flakes: Array[MeshInstance3D] = []
var bulbs: Array[MeshInstance3D] = []
var fir_light: OmniLight3D
var night: WorldEnvironment
var fridge: MeshInstance3D
var sweet: Node3D
var berry: Node3D
var rng := RandomNumberGenerator.new()
const WOOD = "87513a"
const RIM = "cc8751"
const GOLD = "ffcf70"
const RED = "b92e3d"
const WHITE = "fff0cf"

func paint(color: String) -> StandardMaterial3D:
	if not paints.has(color):
		var p := StandardMaterial3D.new()
		p.albedo_color = Color(color.trim_prefix("+"))
		p.roughness = .79
		if color.begins_with("+"):
			p.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paints[color] = p
	return paints[color]

func item(mesh: Mesh, at: Vector3, color: String, parent: Node3D = self) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = mesh
	obj.material_override = paint(color)
	parent.add_child(obj)
	obj.position = at
	if color.begins_with("+"):
		obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return obj

## 将细分盒面投到圆角上，保留中央平面和原有贴图坐标。
func box(at: Vector3, size: Vector3, color: String, radius := .0, parent: Node3D = self) -> MeshInstance3D:
	var key := str(size,":",radius)
	if not meshes.has(key):
		var cube := BoxMesh.new()
		cube.size = size
		if radius > 0:
			cube.subdivide_depth = 5
			cube.subdivide_width = 5
			cube.subdivide_height = 5
			var data := cube.get_mesh_arrays()
			var pts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			var core := size*.5 - Vector3.ONE*radius
			for j in pts.size():
				var v := pts[j]
				# 靠近边缘的两圈顶点分给倒角。
				for a in 3:
					if is_equal_approx(absf(v[a]),size[a]/3.):
						v[a] = signf(v[a])*(core[a]+radius*.48)
					elif is_equal_approx(absf(v[a]),size[a]/6.):
						v[a] = signf(v[a])*core[a]
				var base := v.clamp(-core,core)
				normals[j] = (v-base).normalized()
				pts[j] = base + normals[j]*radius
			data[Mesh.ARRAY_VERTEX] = pts
			data[Mesh.ARRAY_NORMAL] = normals
			var rounded := ArrayMesh.new()
			rounded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
			meshes[key] = rounded
		else:
			meshes[key] = cube
	return item(meshes[key],at,color,parent)

func ball(at: Vector3, size: Vector3, color: String, parent: Node3D = self) -> MeshInstance3D:
	if not meshes.has("ball"):
		var s := SphereMesh.new()
		s.radial_segments = 16
		s.rings = 8
		meshes.ball = s
	var b := item(meshes.ball,at,color,parent)
	b.scale = size
	return b

func roundel(at: Vector3, r: float, h: float, color: String, top := 1.0) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.radial_segments = 28
	m.top_radius = r*top
	m.bottom_radius = r
	m.height = h
	return item(m,at,color)

func star(at: Vector3, r: float, color: String, parent: Node3D = self) -> MeshInstance3D:
	var points := PackedVector2Array()
	for i in 10:
		points.append(Vector2.UP.rotated(i*PI/5.)*r*(1. if i%2==0 else .52))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		var a := points[i]
		var b := points[(i+1)%10]
		for side in [-1.,1.]:
			for point in [Vector3(0,0,r*.32*side),Vector3(a.x,-a.y,0),Vector3(b.x,-b.y,0)]:
				st.add_vertex(point)
	st.generate_normals()
	var p := item(st.commit(),at,color,parent)
	var mat := paint(color).duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	p.material_override = mat
	return p

func lamp(at: Vector3, color: String, power: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color(color)
	light.light_energy = power
	light.omni_range = reach
	light.omni_attenuation = .8
	add_child(light)
	return light

func _ready() -> void:
	rng.seed = 251224
	decor.r = self
	var span := house.bounds(data)
	var mid := span.x/2.
	night = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("142839")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffe4db")
	env.ambient_light_energy = .57
	night.environment = env
	add_child(night)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-56,-30,0)
	key.light_energy = .71
	key.light_color = Color("ffe1bf")
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 21.
	key.shadow_blur = 2.
	add_child(key)
	lamp(Vector3(mid,1.8,1.3),"94cdff",1.35,3.4)
	lamp(Vector3(1,1.65,2),"ffb263",1.15,3.3)
	lamp(Vector3(span.x-.95,1.5,span.y-1.5),"ffba68",1.15,2.6)
	_shell()
	var first := get_child_count()
	_window()
	_pack(first,Vector3.ZERO).position.x = mid-4.
	_mantel(span.x)
	hang_biscuits()
	hang_charms()
	for i in data.items.size(): refresh(i)
	_snacks()

func hang_biscuits() -> void:
	if garland:
		remove_child(garland)
		garland.queue_free()
		garland = null
	var first := get_child_count()
	var mid := house.bounds(data).x*.5
	var total := 0
	for i in 5:
		if not house.stamps.has("order"+str(i)): continue
		total += 1
		var code: int = Hearth.ORDERS[i]
		var x := mid+(i-2)*.6
		var y := 1.29+.035*absf(i-2)
		var cookie := biscuit(floori(code/3.),code%3,true)
		cookie.position = Vector3(x,y,.42)
		cookie.scale = Vector3.ONE*.82
		box(Vector3(x,(1.52+y)*.5,.41),Vector3(.022,1.52-y,.02),RED)
	if not total: return
	box(Vector3(mid,1.52,.41),Vector3(3.1,.019,.02),GOLD)
	for side in [-1,1]:
		var p := Vector3(mid+1.48*side,1.52,.445)
		for s in [-1,1]:
			ball(p+Vector3(.093*s,0,0),Vector3(.177,.114,.09),RED).rotation.z = .32*s
		ball(p,Vector3.ONE*.096,"+ffdf78" if total==5 else GOLD)
	garland = _pack(first,Vector3.ZERO)

func hang_charms() -> void:
	if charms:
		remove_child(charms)
		charms.queue_free()
	var first := get_child_count()
	for i in 5:
		if house.stars(i)<4: continue
		var x := house.bounds(data).x/2.+(i-2)*.61
		var y := 1.74+.15*(i%2)
		box(Vector3(x,(2.3+y)/2.,.54),Vector3(.016,2.3-y,.016),GOLD)
		ball(Vector3(x,y+.11,.54),Vector3.ONE*.091,["+ffbc62","+f98572","+ffa2b3","+a6c5fa","+aee488"][i])
		star(Vector3(x,y,.55),.164,"+fff286")
	charms = _pack(first,Vector3.ZERO)

func _mantel(w: float) -> void:
	# 两侧留给不同房间的挂件，窗帘和挂件也可以由玩家改配。
	var x := w-1.02
	match data.trim:
		0:
			_wreath()
			for s in [-1,1]:
				var px: float = x+s*.198
				var y: float = 1.586+s*.066
				box(Vector3(px,y+.27,.166),Vector3(.023,.398,.022),GOLD)
				roundel(Vector3(px,y,.187),.166,.238,GOLD,.5)
				ball(Vector3(px,y-.135,.186),Vector3.ONE*.092,RED)
			for s in [-1,1]:
				ball(Vector3(x+s*.104,1.99,.173),Vector3(.266,.147,.113),RED).rotation.z=s*.351
		1:
			for px in [1.,x]:
				box(Vector3(px,1.397,.164),Vector3(1.37,.07,.29),WOOD,.023)
				for j in 4:
					var pos := Vector3(px-.455+.302*j,1.55,.159)
					roundel(pos,.114,.243,[RED,"47766c",WHITE,"438593"][j],.9)
					roundel(pos+Vector3.UP*.136,.118,.058,GOLD)
					box(pos+Vector3(0,0,.106),Vector3(.127,.093,.027),WHITE)
					star(pos+Vector3(0,0,.123),.041,RED)
		2:
			for px in [1.,x]:
				box(Vector3(px,1.608,.092),Vector3(1.227,.93,.083),WOOD,.033)
				box(Vector3(px,1.608,.146),Vector3(1.106,.806,.033),WHITE)
				box(Vector3(px,1.608,.171),Vector3(1.006,.704,.022),"+396485")
				ball(Vector3(px+.259,1.775,.194),Vector3(.18,.18,.015),"+ffdd92")
				for j in 3:
					var p := Vector3(px-.29+j*.258,1.437,.198+.026*j)
					box(p,Vector3(.277,.279,.023),["368371","6ba48a","408f87"][j]).rotation.z=.786
					star(p+Vector3(0,.137,.022),.042,"+ffdf83")
		3:
			for px in [1.,x]:
				for j in 3:
					var p := Vector3(px-.381+.381*j,1.42+.15*(j%2),.198)
					for side in [-1,1]:
						box(p+Vector3(.075*side,.295,0),Vector3(.018,.63,.019),WOOD).rotation.z=.243*side
						ball(p+Vector3(.062*side,.127,0),Vector3(.188,.132,.122),"41886b").rotation.z=.533*side
					roundel(p,.098,.163,["c36351","ea9c57","4d8993"][j],1.374)
					ball(p+Vector3(0,.186,.034),Vector3(.148,.135,.139),WHITE)
					ball(p+Vector3(0,.188,.096),Vector3.ONE*.072,GOLD)

func _shell() -> void:
	var span := house.bounds(data)
	var colors: Array = wall_colors[data.wall]
	var w := span.x
	var d := span.y
	box(Vector3(w/2,-.21,d/2),Vector3(w+.28,.34,d+.26),"593647",.08)
	for j in ceili(d/.3):
		var x := 0.
		var deep := minf(.3,d-j*.3)
		while x < w-.001:
			var length := minf(w-x,(.8+.67*(j%3)) if x==0 else 2.35)
			box(Vector3(x+length/2,-.036,deep/2+j*.3),Vector3(length-.005,.072,deep-.002),
				floor_colors[data.floor][rng.randi_range(0,3)],.009)
			x += length
	box(Vector3(w/2,1.24,-.065),Vector3(w+.24,2.54,.13),colors[0])
	for j in int(w*4)+1:
		box(Vector3(j*.25,.42,.012),Vector3(.242,.84,.075),colors[1],.025)
	for y in [.08,.85,2.49]:
		box(Vector3(w/2,y,0),Vector3(w+.27,.105,.19),WOOD,.03)
	for x in [0.,w]:
		box(Vector3(x,.36,d/2),Vector3(.12,.72,d),colors[1])
		box(Vector3(x,.73,d/2),Vector3(.17,.095,d+.08),RIM,.034)
		box(Vector3(x,1.24,1.22),Vector3(.14,2.48,2.54),colors[2])
		box(Vector3(x,2.49,1.22),Vector3(.17,.11,2.62),RIM,.025)
		box(Vector3(x,1.24,2.45),Vector3(.18,2.51,.19),WOOD,.03)
	var side := (w-1.2)/2
	for x in [side*.5,w-side*.5]:
		box(Vector3(x,.055,d),Vector3(side,.14,.13),WOOD,.022)
	box(Vector3(w/2,.02,d),Vector3(1.2,.04,.21),GOLD)
	for i in int(w*4.5):
		var pos := Vector3(.15+i*.223,2.37-.27*abs(sin(i*PI/11.33)),.47)
		ball(pos,Vector3(.29,.115,.106),"244e47")
		ball(pos+Vector3(0,-.05,.065),Vector3.ONE*.074,"+ffe294" if i%3 else "+ff825c")

func _rug(tone: int) -> void:
	var carpet := PlaneMesh.new()
	carpet.size = Vector2(3.8,2.5)
	var surface := item(carpet,Vector3(4,.014,3.85),WHITE)
	var fiber := StandardMaterial3D.new()
	fiber.albedo_texture = Weave.rug(tone)
	fiber.roughness = 1.
	surface.material_override = fiber
	for i in 38:
		for z in [2.57,5.13]:
			box(Vector3(2.15+i*.1,.012,z),Vector3(.062,.016,.083),WHITE)

func _window() -> void:
	box(Vector3(4,1.65,.06),Vector3(4,1.57,.13),WOOD,.045)
	box(Vector3(4,1.67,.133),Vector3(3.79,1.37,.03),"+24436a")
	ball(Vector3(4.94,2.05,.156),Vector3(.36,.36,.015),"+ffedc2")
	for j in 20:
		var h := rng.randf_range(.22,.68)
		var x := 2.22+j*.187
		box(Vector3(x,1+h/2,.166),Vector3(.19,h,.02),["+43618a","+334e76","+213353"][j%3])
		for i in int(h*8):
			if rng.randf()>.36:
				box(Vector3(x+.029,1.05+.113*i,.18),Vector3(.044,.058,.01),"+ffdb88")
	for j in 62:
		var s := rng.randf_range(.013,.037)
		flakes.append(ball(Vector3(rng.randf_range(2.15,5.84),rng.randf_range(1.,2.32),.201),Vector3.ONE*s,"+d6f3ff"))
	for x in [2.14,3.12,4.,4.88,5.86]:
		box(Vector3(x,1.65,.245),Vector3(.055,1.49,.105),WHITE,.015)
	for y in [.98,1.87,2.36]:
		box(Vector3(4,y,.242),Vector3(3.91,.067,.1),WHITE,.016)
	box(Vector3(4,.93,.19),Vector3(4.1,.093,.46),RIM,.023)
	for side in [-1,1]:
		for i in 4:
			var x: float = 4+side*(1.68+.11*i)
			box(Vector3(x,1.68,.33+.04*(i%2)),Vector3(.16,1.57,.12),[["b83542","932d40"],["428977","286b65"],["739cbe","57779b"],["ca8151","ab5237"]][data.wall][i%2],.059).rotation.z = -side*.095
		box(Vector3(4+side*1.88,1.33,.38),Vector3(.54,.085,.14),GOLD,.034)

func _sofa() -> void:
	for x in [.77,3.02]:
		for z in [.68,1.35]:
			roundel(Vector3(x,.103,z),.093,.2,WOOD)
	box(Vector3(1.9,.235,1),Vector3(2.79,.24,.99),"16585b",.105)
	box(Vector3(1.9,.606,.68),Vector3(2.75,.72,.34),"2b7672",.153)
	for x in [.66,3.14]:
		box(Vector3(x,.47,1.04),Vector3(.32,.5,.92),"408e80",.14)
	for x in [1.36,2.44]:
		box(Vector3(x,.39,1.1),Vector3(1.07,.2,.78),"62ae95",.093)
		box(Vector3(x,.72,.82),Vector3(1.07,.53,.22),"479881",.105).rotation.x = -.14
	for k in 2:
		var p := Vector3(1.04+k*1.72,.689,1.08)
		box(p,Vector3(.46,.46,.22),[RED,"e3943e"][k],.1).rotation.z = [-.24,.21][k]
		star(p+Vector3(0,0,.121),.13,"+ffe7ac")

func _wreath() -> void:
	for i in 22:
		var a := TAU*i/22.
		var p := Vector3(1.+sin(a)*.39,1.66+cos(a)*.39,.14)
		ball(p,Vector3(.227,.23,.16),"22554a" if i%2 else "367255")
		if i%3 == 0: ball(p+Vector3(0,0,.081),Vector3.ONE*.086,RED)
	for s in [-1,1]:
		box(Vector3(1.+s*.121,1.278,.269),Vector3(.243,.161,.12),RED,.045).rotation.z=s*.26
	star(Vector3(1,1.64,.12),.177,GOLD)

func _pine() -> void:
	var base := Vector3(6.8,0,1.02)
	roundel(base+Vector3.UP*.21,.23,.42,WOOD)
	for i in 5:
		var r := .697-.102*i
		var y := .35+.37*i
		roundel(base+Vector3.UP*(y+.3),r,.63,["164f43","1b6750","23775c","308462","45956b"][i],.19)
		for j in 14:
			var a := j*TAU/14+i*.27
			var rad := Vector3(sin(a),0,cos(a))
			ball(base+rad*r*.76+Vector3.UP*(y+.035),Vector3(r*.48,.158,r*.48),"236348" if i%2==0 else "28775a")
			var p := base+rad*(r*.91)+Vector3.UP*(y+.09+sin(3*a)*.05)
			if j%2:
				ball(p,Vector3.ONE*.121,[RED,GOLD,"f88b50","d82c33"][(i+j)%4])
			else:
				bulbs.append(ball(p+rad*.023,Vector3.ONE*.08,"+fff6a9"))
	bulbs.append(star(base+Vector3.UP*2.35,.252,"+ffe68a"))
	fir_light = lamp(base+Vector3(.02,1.3,.57),"ffae48",1.7,2.65)
	for i in 3:
		var p := Vector3(6.37+i*.432,.186,1.55-.12*(i%2))
		box(p,Vector3(.406,.372,.35),[RED,"288282","f9cd7e"][i],.025)
		for s in [-1.,1.]:
			ball(p+Vector3(.061*s,.213,0),Vector3(.163,.095,.083),GOLD).rotation.z=s*.46
		box(p,Vector3(.065,.384,.363),GOLD)
		box(p,Vector3(.412,.383,.054),GOLD)

func _mirror() -> void:
	# 更衣镜斜向屋内，后侧衣架上悬着备用围巾。
	box(Vector3(.35,.072,4.35),Vector3(.68,.144,1.79),WOOD,.048)
	for z in [3.62,4.34]:
		roundel(Vector3(.3,.85,z),.038,1.57,RIM)
	box(Vector3(.3,1.65,3.99),Vector3(.09,.09,.95),WOOD,.039)
	for i in 3:
		var z := 3.76+.233*i
		box(Vector3(.36,1.07,z),Vector3(.22,1.18-i*.11,.19),["285d63",RED,"dfa45c"][i],.08)
		box(Vector3(.383,1.59,z),Vector3(.236,.154,.195),WHITE,.065)
	var mirror := Vector3(.36,.872,4.80)
	var n := Vector3(.743,0,.669)
	for i in 3:
		box(mirror+n*.053*i,Vector3(.82-.077*i,1.47-i*.092,.117),[WOOD,GOLD,"9fd3d8"][i],.052).rotation.y = .838
	star(mirror+n*.183+Vector3(0,.458,0),.089,"+fffced").rotation.y=.838

func _counter() -> void:
	box(Vector3(7.6,.398,4.175),Vector3(.74,.79,2.13),"9f4d36",.046)
	box(Vector3(7.6,.836,4.175),Vector3(.8,.108,2.15),"f5bf80",.046)
	box(Vector3(7.56,.423,5.21),Vector3(.68,.691,.1),"b6d5bd",.046)
	box(Vector3(7.34,.593,5.29),Vector3(.044,.2,.052),GOLD,.015)
	box(Vector3(7.626,.468,5.283),Vector3(.406,.32,.018),WHITE)
	fridge = box(Vector3(7.626,.489,5.297),Vector3(.367,.229,.012),"37737a")
	ball(Vector3(7.61,.625,5.32),Vector3(.07,.07,.035),RED)
	for z in [3.51,4.2]:
		roundel(Vector3(7.54,.91,z),.27,.037,WHITE)
		for j in 3:
			var at := Vector3(7.54+cos(j*2.1)*.125,.986,z+sin(j*2.1)*.111)
			if z<4:
				ball(at,Vector3(.17,.176,.169),"df3032")
				ball(at+Vector3.UP*.083,Vector3(.105,.058,.113),"4e8b43")
			else:
				star(at,.122,"d68230").rotation.x = -PI/2
	for i in 2:
		var pos := Vector3(7.451+i*.29,1.016,4.77)
		roundel(pos,.116,.25,[RED,"337964"][i])
		roundel(pos+Vector3.UP*.13,.099,.014,"693b2a")
		for j in 4: ball(pos+Vector3(rng.randf_range(-.058,.058),.157,rng.randf_range(-.057,.057)),Vector3.ONE*.067,WHITE)

func _snacks() -> void:
	sweet = Node3D.new()
	add_child(sweet)
	star(Vector3.ZERO,.125,"+ffb34c",sweet)
	ball(Vector3(0,0,.04),Vector3.ONE*.031,"763b24",sweet)
	berry = Node3D.new()
	add_child(berry)
	ball(Vector3.ZERO,Vector3(.166,.19,.16),"+f63841",berry)
	for i in 3:
		ball(Vector3((i-1)*.045,.084,0),Vector3(.061,.062,.066),"55b465",berry)
		ball(Vector3((i-1)*.032,-.014+.034*(i%2),.078),Vector3.ONE*.016,"+fff68d",berry)
	sweet.hide()
	berry.hide()

func set_photo(texture: Texture2D) -> void:
	photo = texture
	if not is_instance_valid(fridge): return
	var p := StandardMaterial3D.new()
	p.albedo_texture = texture
	p.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fridge.material_override = p

func tick(t: float, delta: float, lit: bool) -> void:
	for i in flakes.size():
		var f := flakes[i]
		f.position.y -= delta*(.14+.058*(i%5))
		f.position.x += delta*.052*sin(t*1.6+i)
		if f.position.y < 1.:
			f.position.y = 2.32
	if not is_instance_valid(fir_light): return
	fir_light.light_energy = (1.75+.29*sin(t*2.)) if lit else 0.
	for i in bulbs.size():
		bulbs[i].visible = lit
		if i<bulbs.size()-1:
			bulbs[i].scale = Vector3.ONE*(.088+.018*sin(i+2.5*t))

## 出炉点心。三种面团与三份配料各有一层，成功的金黄火候会多一圈糖霜。
func biscuit(flavor: int, topping: int, golden: bool) -> Node3D:
	var first := get_child_count()
	var dough: String = ["e6a654","87472f","de6b7b"][flavor]
	roundel(Vector3.ZERO,.184,.064,"ac6337").rotation.x = PI/2
	roundel(Vector3(0,0,.031),.177,.032,dough).rotation.x = PI/2
	for i in 16:
		var a := TAU*i/16.
		ball(Vector3(.153*cos(a),.153*sin(a),.047),Vector3.ONE*.031,WHITE if golden else "b97543")
	for j in 5:
		var a := TAU*j/5.+.5
		var p := Vector3(.09*cos(a),.09*sin(a),.059)
		match topping:
			0: ball(p,Vector3(.038,.088,.047),"fff2c8").rotation.z=a
			1: ball(p,Vector3(.069,.076,.062),"c83244")
			2: box(p,Vector3(.052,.051,.033),"603229",.011).rotation.z=a
	if golden:
		star(Vector3(0,0,.076),.055,"+ffdb65")
	else:
		ball(Vector3(0,0,.063),Vector3.ONE*.059,WHITE)
	return _pack(first,Vector3.ZERO)
