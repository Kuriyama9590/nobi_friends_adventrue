extends Node3D

## 一米一个单位，X 向东，Z 向南。所有镜头共用这一间屋。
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
	night = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("142839")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffe4db")
	env.ambient_light_energy = .59
	night.environment = env
	add_child(night)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-56,-30,0)
	key.light_energy = .82
	key.light_color = Color("ffe1bf")
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 21.
	key.shadow_blur = 2.
	add_child(key)
	lamp(Vector3(4,1.8,1.3),"94cdff",1.35,3.4)
	lamp(Vector3(1,1.65,2),"ffb263",1.15,3.3)
	lamp(Vector3(7.05,1.5,4.5),"ffba68",1.15,2.6)
	_shell()
	_window()
	_sofa()
	_pine()
	_sides()
	_snacks()

func _shell() -> void:
	box(Vector3(4,-.21,3),Vector3(8.28,.34,6.26),"593647",.08)
	for j in 20:
		var x := 0.
		while x < 7.999:
			var w := minf(8.-x,(.8+.67*(j%3)) if x==0 else 2.35)
			box(Vector3(x+w/2,-.036,.15+j*.3),Vector3(w-.005,.072,.298),
				["cc8653","d99860","cd895b","e0a36a"][rng.randi_range(0,3)],.009)
			x += w
	box(Vector3(4,1.24,-.065),Vector3(8.24,2.54,.13),"97b5a2")
	for j in 33:
		box(Vector3(j*.25,.42,.012),Vector3(.242,.84,.075),"467170",.025)
	for y in [.08,.85,2.49]:
		box(Vector3(4,y,0),Vector3(8.27,.105,.19),WOOD,.03)
	for x in [0.,8.]:
		box(Vector3(x,.36,3),Vector3(.12,.72,6),"4f7268")
		box(Vector3(x,.73,3),Vector3(.17,.095,6.08),RIM,.034)
		box(Vector3(x,1.24,1.22),Vector3(.14,2.48,2.54),"63897b")
		box(Vector3(x,2.49,1.22),Vector3(.17,.11,2.62),RIM,.025)
		box(Vector3(x,1.24,2.45),Vector3(.18,2.51,.19),WOOD,.03)
	for x in [1.7,6.3]:
		box(Vector3(x,.055,6),Vector3(3.4,.14,.13),WOOD,.022)
	box(Vector3(4,.02,6),Vector3(1.2,.04,.21),GOLD)
	var carpet := PlaneMesh.new()
	carpet.size = Vector2(3.8,2.5)
	item(carpet,Vector3(4,.014,3.85),"ba4140")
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
			box(Vector3(x,1.68,.33+.04*(i%2)),Vector3(.16,1.57,.12),["b83542","932d40"][i%2],.059).rotation.z = -side*.095
		box(Vector3(4+side*1.88,1.33,.38),Vector3(.54,.085,.14),GOLD,.034)
	for i in 35:
		var pos := Vector3(.2+i*.223,2.37-.27*abs(sin(i*PI/11.33)),.47)
		ball(pos,Vector3(.29,.115,.106),"244e47")
		ball(pos+Vector3(0,-.05,.065),Vector3.ONE*.074,"+ffe294" if i%3 else "+ff825c")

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

func _sides() -> void:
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
	fir_light.light_energy = (1.75+.29*sin(t*2.)) if lit else 0.
	for i in bulbs.size():
		bulbs[i].visible = lit
		if i<bulbs.size()-1:
			bulbs[i].scale = Vector3.ONE*(.088+.018*sin(i+2.5*t))
