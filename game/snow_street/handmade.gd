extends RefCounted
## 礼物朝 +Z。包装主体和可解开的缎带分别合批。
const G = preload("res://snow_street/christmas_gifts.gd")
const MILK := "fff3d9"
const PINK := "f6b0b6"
const BROWN := "663d32"
const GREEN := "20725a"
const HONEY := "eba34f"
const BLUE := "599dd2"

static func add_prop(art,root: Node3D,kind: String) -> void:
	var b := G.Batch.new()
	var sphere := SphereMesh.new()
	sphere.radial_segments = 10 if kind=="bundle" else 12
	sphere.rings = 4 if kind=="bundle" else 6
	var sph := sphere.get_mesh_arrays()
	match kind:
		"handle_red","handle_blue": _handle(b,sph,kind=="handle_red")
		"mitt": _mitt(b,sph)
		"bear_clip": _bear(b,sph)
		"bundle":
			_wrap(b,sph)
			var ribbon := Node3D.new()
			ribbon.name = "Ribbon"
			root.add_child(ribbon)
			var knot := G.Batch.new()
			_ribbon(knot,sph)
			knot.flush(art,ribbon)
		_: return
	b.flush(art,root)

static func _patch(b,color: String,p: Vector3,size: Vector3,radius: float) -> void:
	G._extrude_poly(b,color,G._rr_poly(size.x,size.y,radius,4,Vector2(p.x,p.y)),p.z-size.z*.5,p.z+size.z*.5)

static func _seam(b,a: Vector3,c: Vector3,color: String,n: int,width: float) -> void:
	var d := (c-a)/n
	var rot := Basis(Quaternion(Vector3.RIGHT,d.normalized()))
	for j in n:
		G._block_basis(b,a+d*(j+.5),Vector3(d.length()*.66,width,width),color,rot)

static func _handle(b,sph,red: bool) -> void:
	var main := "c94357" if red else "326394"
	var light := "f68888" if red else "84cbeb"
	_patch(b,main,Vector3.ZERO,Vector3(.296,.127,.084),.031)
	_patch(b,light,Vector3(0,.012,.039),Vector3(.29,.101,.01),.029)
	for s in [-1,1]:
		# 两条纸绳从棉布左右两端穿出。
		for z in [-.021,.021]:
			G._rod(b,"c49563",Vector3(.137*s,.01,z),Vector3(.163*s,-.01,z),.014)
			G._rod(b,"c49563",Vector3(.163*s,-.008,z),Vector3(.163*s,-.064,z),.014)
		_patch(b,light,Vector3(.128*s,0,0),Vector3(.025,.133,.095),.011)
		_patch(b,main,Vector3(.084*s,.021,.046),Vector3(.033,.084,.006),.016)
		G._ball(b,sph,Vector3(.084*s,-.006,.048),Vector3(.019,.019,.006),HONEY)
		_seam(b,Vector3(-.111,.052*s,.044 if s>0 else .042),Vector3(.111,.052*s,.044 if s>0 else .042),MILK,16,.003)
	var star := G._star_poly(.045,.48)
	for j in star.size():
		star[j] = star[j].rotated(.18)*(.93 if j==2 else 1.0)+Vector2(0,.003)
	for j in star.size():
		var a := star[j]
		var c := star[(j+1)%star.size()]
		G._rod(b,MILK,Vector3(a.x,a.y,.045),Vector3(c.x,c.y,.045),.005)

static func _mitt(b,sph) -> void:
	# 椭圆截面沿袋底、外层、翻折绒边连接至内衬。袋口保持中空。
	var rings := [[0,-.12,0],[.096,-.115,.064],[.129,-.089,.085],[.136,-.036,.09],[.13,.018,.084],[.14,.03,.094],[.14,.05,.094],[.126,.061,.082],[.106,.05,.062],[.105,.012,.061],[.095,-.079,.056],[0,-.085,0]]
	var colors := [PINK,PINK,PINK,MILK,"e1be96",MILK,MILK,MILK,"e1be96","bb8270","bb8270"]
	var edge := PackedVector3Array()
	for j in rings.size():
		var row := PackedVector3Array()
		var r: Array = rings[j]
		for i in 33:
			var a := TAU*i/32
			row.append(Vector3(cos(a)*r[0],r[1],sin(a)*r[2]))
			if i and j:
				var rise := row[i].y-edge[i].y
				# 竖直轮廓向上时，外壁法线向外。
				var slope := (edge[i]*Vector3(1,0,1)).length()-(row[i]*Vector3(1,0,1)).length()
				var n := Vector3(rise*cos(a-PI/32),slope,rise*sin(a-PI/32)).normalized()
				b.tri(colors[j-1],edge[i-1],edge[i],row[i],n,n,n)
				b.tri(colors[j-1],edge[i-1],row[i],row[i-1],n,n,n)
		edge=row
	for s in [-1,1]:
		var rot := Vector3(0,0,-s*.23)
		G._ball(b,sph,Vector3(.071*s,.075,-.061),Vector3(.047,.095,.033),MILK,rot)
		G._ball(b,sph,Vector3(.072*s,.078,-.047),Vector3(.026,.063,.009),PINK,rot)
		for i in 4:
			var t := .26+i*.21
			G._rod(b,MILK,Vector3(.135*s*sin(t),-.045,.09*cos(t)),Vector3(.135*s*sin(t+.11),-.045,.09*cos(t+.11)),.004)
	# 奶油色贴布上的胡萝卜针脚。
	G._ball(b,sph,Vector3(0,-.046,.085),Vector3(.111,.106,.017),MILK)
	for i in 7:
		var p := Vector3(-.011+.003*i,-.079+.008*i,.094)
		G._rod(b,"ef822f",p-Vector3.RIGHT*(.004+i*.003),p+Vector3.RIGHT*(.004+i*.003),.009)
	for s in [-1,0,1]:
		G._rod(b,GREEN,Vector3(.008,-.027,.094),Vector3(.012+.014*s,-.009,.094),.007)

static func _bear(b,sph) -> void:
	_patch(b,BROWN,Vector3(0,-.003,-.014),Vector3(.041,.215,.006),.019)
	_patch(b,HONEY,Vector3(0,.053,-.008),Vector3(.034,.037,.009),.009)
	_patch(b,HONEY,Vector3(0,-.041,.001),Vector3(.078,.157,.011),.039)
	G._ball(b,sph,Vector3(0,-.045,.007),Vector3(.055,.087,.009),MILK)
	for s in [-1,1]:
		G._ball(b,sph,Vector3(.047*s,.112,.003),Vector3(.046,.046,.018),HONEY)
		G._ball(b,sph,Vector3(.047*s,.112,.012),Vector3(.027,.026,.004),PINK)
		G._ball(b,sph,Vector3(.037*s,-.015,.003),Vector3(.027,.057,.015),HONEY,Vector3(0,0,.32*s))
		var shoe := Vector3(.026*s,-.107,.008)
		_patch(b,BROWN,shoe,Vector3(.047,.056,.01),.021)
		_patch(b,BLUE if s==-1 else MILK,shoe+Vector3(0,.002,.006),Vector3(.045,.052,.005),.021)
		G._ball(b,sph,shoe+Vector3(0,.012,.009),Vector3(.026,.014,.002),BROWN)
	G._ball(b,sph,Vector3(0,.059,.002),Vector3(.14,.111,.022),HONEY)
	for s in [-1,1]:
		G._ball(b,sph,Vector3(s*.026,.067,.013),Vector3(.011,.014,.006),BROWN)
		G._ball(b,sph,Vector3(s*.042,.047,.012),Vector3(.017,.01,.004),PINK)
	G._ball(b,sph,Vector3(0,.042,.013),Vector3(.055,.037,.007),MILK)
	G._ball(b,sph,Vector3(0,.05,.017),Vector3(.014,.01,.003),BROWN)
	for s in [-1,1]:
		G._rod(b,BROWN,Vector3(0,.045,.017),Vector3(.008*s,.038,.017),.003)

static func _wrap(b,sph) -> void:
	_patch(b,"dfab66",Vector3(0,0,-.007),Vector3(.374,.247,.177),.045)
	for side in [-1,1]:
		_patch(b,"ffda94",Vector3(0,0,side*.077-.007),Vector3(.372,.249,.032),.048)
		for i in 11:
			G._ball(b,sph,Vector3((i-5)*.03,.11*side,-.012),Vector3(.052,.04,.168),"ffda94")
		_seam(b,Vector3(-.146,.106*side,.087),Vector3(.146,.106*side,.087),MILK,18,.004)
		for i in 7:
			G._ball(b,sph,Vector3(.166*side,(i-3)*.028,-.009),Vector3(.048,.053,.177),"ffda94")
			G._rod(b,"dfab66",Vector3(.168*side,(i-3)*.028,.086),Vector3(.149*side,(i-3)*.027,.086),.004)

static func _ribbon(b,sph) -> void:
	for side in [-1,1]:
		var z: float = .096*side-.007
		G._block(b,Vector3(0,0,z),Vector3(.023,.262,.005),GREEN)
		G._block(b,Vector3(0,0,z+.001*side),Vector3(.384,.023,.005),GREEN)
		G._block(b,Vector3(.19*side,0,-.007),Vector3(.005,.023,.19),GREEN)
		G._block(b,Vector3(0,.129*side,-.007),Vector3(.023,.005,.192),GREEN)
		var outer := G._disc_poly(.052,.031,16)
		var inner := G._disc_poly(.039,.018,16)
		for j in outer.size():
			outer[j]=outer[j].rotated(side*.39)+Vector2(.05*side,.017)
			inner[j]=inner[j].rotated(side*.39)+Vector2(.05*side,.017)
		G._extrude_ring(b,"409b76",outer,inner,.092,.102)
		G._block(b,Vector3(.033*side,-.037,.096),Vector3(.022,.095,.006),GREEN,Vector3(0,0,side*.68))
	G._ball(b,sph,Vector3(0,0,.1),Vector3(.046,.04,.025),GREEN)
