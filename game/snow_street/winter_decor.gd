extends Node3D
## 运行时家居单独挂在生活场景。已有桌几和坐垫继续由 Rooms 管理。
const GOLD="f3bd62"
const RED="ba3743"
const PINE="227361"
const MILK="fff4d4"
var globe:=Node3D.new()
var garland:=Node3D.new()
var tea:=Node3D.new()
var mugs:=Node3D.new()
var vapors:=Node3D.new()
var flakes:Array=[]
var stars:Array=[]
var steam:Array=[]
var materials:={}
var sphere:=SphereMesh.new()
var cups:Array=[]
var keepsakes:Array=[]
const Visits=preload("res://snow_street/winter_visits.gd")

func part(parent:Node3D,m:Mesh,p:Vector3,d:Vector3,c:String)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=m
	n.position=p
	n.scale=d
	if not materials.has(c):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(c)
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		if c.length()==8:
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		materials[c]=mat
	n.material_override=materials[c]
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

func bead(parent:Node3D,p:Vector3,d:float,c:String):
	return part(parent,sphere,p,Vector3.ONE*d,c)

func disk(parent:Node3D,p:Vector3,r:float,h:float,c:String,taper:=1.):
	var m:=CylinderMesh.new()
	m.top_radius=.5*taper
	m.bottom_radius=.5
	m.radial_segments=28
	m.height=1.
	return part(parent,m,p,Vector3(r*2.,h,r*2.),c)

func hoop(parent:Node3D,p:Vector3,r:float,w:float,c:String):
	var m:=TorusMesh.new()
	m.inner_radius=r-w
	m.outer_radius=r+w
	m.rings=24
	m.ring_segments=8
	return part(parent,m,p,Vector3.ONE,c)

func branch(parent:Node3D,a:Vector3,b:Vector3,r:float,c:String):
	var s:MeshInstance3D=disk(parent,(a+b)*.5,r,a.distance_to(b),c)
	s.basis=Basis(Quaternion(Vector3.UP,(b-a).normalized())).scaled_local(s.scale)

func make_globe():
	add_child(globe)
	globe.position=Vector3(4.904,1.087,7.302)
	for layer in [[.029,.365,.058,"733526"],[.068,.34,.024,GOLD],[.122,.309,.102,RED],[.171,.326,.026,GOLD],[.195,.298,.034,MILK]]:
		disk(globe,Vector3.UP*layer[0],layer[1],layer[2],layer[3])
	var center:=Vector3.UP*.455
	var shell:=bead(globe,center,.753,"bffbff40") as MeshInstance3D
	var glass:=ShaderMaterial.new()
	glass.shader=preload("res://snow_street/globe.gdshader")
	shell.material_override=glass
	hoop(globe,center,.377,.006,"ccffff93").rotation.x=PI*.5
	for j in 13:
		var t:=j*TAU/13.
		bead(globe,Vector3(.306*sin(t),.12,.306*cos(t)),.036,GOLD)
	for k in 3:
		disk(globe,Vector3(-.122,.337+k*.104,-.045),.168-k*.031,.239,PINE if k%2==0 else "449577",0.)
		disk(globe,Vector3(-.122,.385+k*.104,-.045),.114-k*.018,.155,"f5f9fa",0.)
	bead(globe,Vector3(-.122,.683,-.045),.067,"ffda66")
	bead(globe,Vector3(.091,.316,.107),.248,"def0f3")
	bead(globe,Vector3(.091,.465,.107),.182,"fffdf5")
	hoop(globe,Vector3(.091,.397,.107),.085,.017,RED)
	for x in [-.033,.033]:bead(globe,Vector3(.091+x,.478,.188),.021,"352420")
	bead(globe,Vector3(.091,.455,.2),.028,"ef8324")
	disk(globe,Vector3(.088,.58,.104),.096,.131,RED,0.)
	bead(globe,Vector3(.088,.646,.104),.043,MILK)
	for j in 44:flakes.append(bead(globe,center,.013+j%3*.004,"fffcf1"))
	part(globe,sphere,Vector3(.203,.65,.229),Vector3(.055,.122,.017),"ffffffce").rotation.z=.5

func make_stars():
	add_child(garland)
	var prev:=Vector3(3.,3.48,1.18)
	for j in 33:
		var v:=Vector3(3.+j*.18,3.48-.68*absf(sin(j*PI/16.)),1.18)
		if j:branch(garland,prev,v,.015,"674430")
		prev=v
		if j%3==1:
			var p:=v-Vector3.UP*(.18+.14*(j%2))
			branch(garland,v,p,.008,GOLD)
			var star:=Node3D.new()
			garland.add_child(star)
			star.position=p
			stars.append(star)
			for k in 5:
				var m:MeshInstance3D=disk(star,Vector3.UP.rotated(Vector3.BACK,k*TAU/5.)*.087,.089,.193,"ffce5e",0.)
				m.rotation.z=k*TAU/5.
			bead(star,Vector3(0,0,.026),.161,"fff4ba")
		elif j%3==2:bead(garland,v,.075,RED)

func make_table():
	for node in [tea,mugs,vapors]:
		add_child(node)
		node.position=Vector3(7.72,1.064,6.46)
	part(tea,sphere,Vector3(0,.14,0),Vector3(.376,.31,.34),PINE)
	hoop(tea,Vector3(0,.154,0),.185,.009,GOLD)
	hoop(tea,Vector3(.182,.14,0),.094,.021,RED).rotation.x=PI*.5
	branch(tea,Vector3(-.124,.145,0),Vector3(-.298,.282,0),.04,PINE)
	disk(tea,Vector3.UP*.286,.12,.045,RED,.79)
	bead(tea,Vector3.UP*.333,.063,GOLD)
	for i in 5:
		var t:=i*TAU/5.
		var cup:=Node3D.new()
		mugs.add_child(cup)
		cups.append(cup)
		cup.position=Vector3(sin(t)*.429,-.143,cos(t)*.429)
		cup.rotation.y=t
		var color:String=[RED,PINE,"406ca8","b06477","d07a31"][i]
		disk(cup,Vector3.UP*.077,.068,.146,color,1.34)
		hoop(cup,Vector3.UP*.148,.092,.008,MILK)
		hoop(cup,Vector3(.096,.086,0),.041,.012,color).rotation.x=PI*.5
		disk(cup,Vector3.UP*.14,.084,.009,"744126")
		for j in 3:bead(cup,Vector3(-.034+j*.031,.149,.026*cos(j*3.)),.036,MILK)
		for j in 3:steam.append(bead(vapors,Vector3.ZERO,.03,"fff8e694"))

func make_keepsakes()->void:
	# 五个挂点在原客厅北墙内侧，不占走道。每位伙伴两款，第二款带花边。
	for id in Visits.CARDS.size():
		var token:=Node3D.new()
		add_child(token)
		keepsakes.append(token)
		var dye:String=Visits.COLORS[id%5]
		branch(token,Vector3.UP*.53,Vector3.UP*.2,.012,GOLD)
		bead(token,Vector3.UP*.52,.081,GOLD)
		part(token,sphere,Vector3.ZERO,Vector3(.53,.53,.105),GOLD)
		part(token,sphere,Vector3(0,0,.039),Vector3(.47,.47,.086),dye)
		if id>=5:
			for j in 14:
				var a:=j*TAU/14.
				bead(token,Vector3(cos(a)*.236,sin(a)*.236,.062),.046,MILK)
		match id%5:
			0:
				disk(token,Vector3(0,.012,.104),.128,.19,MILK,.43)
				bead(token,Vector3(0,-.109,.11),.069,GOLD)
			1:
				for j in 5:
					var a:=j*TAU/5.
					var ray:=part(token,sphere,Vector3(.062*sin(a),.062*cos(a),.092),Vector3(.108,.219,.054),MILK)
					ray.rotation.z=-a
			2:
				for j in 5:
					bead(token,Vector3(.104*sin(j*TAU/5.),.104*cos(j*TAU/5.),.091),.124,MILK)
				bead(token,Vector3(0,0,.125),.104,RED)
			3:
				bead(token,Vector3(0,-.023,.104),.252,"ff922d")
				part(token,sphere,Vector3(.05,.112,.14),Vector3(.142,.064,.04),PINE).rotation.z=.4
			4:
				for j in [-1.,1.]:
					part(token,sphere,Vector3(j*.129,0,.1),Vector3(.135,.118,.06),MILK)
				bead(token,Vector3(0,0,.118),.212,RED)
				branch(token,Vector3(-.044,-.05,.216),Vector3(.044,.05,.216),.018,MILK)

func _ready()->void:
	sphere.radial_segments=20
	sphere.rings=12
	make_globe()
	make_stars()
	make_table()
	make_keepsakes()

func paint(sim,zone:int)->void:
	visible=zone==1
	if not visible:return
	var d=sim.days
	var t:float=sim.time
	var n=d.night
	for j in keepsakes.size():
		var spot:int=n.slots.find(j)
		var token:Node3D=keepsakes[j]
		token.visible=spot>=0
		if spot>=0:
			token.position=Vector3(3.32+spot*1.24,2.24,1.52)
			token.rotation.z=.045*sin(t*1.83+spot*.8)
	tea.rotation.y=[0.,PI*.5,PI][n.settings.tea]
	var style:int=n.settings.lamps
	garland.position.y=[0.,-.22,.19][style]
	garland.rotation.z=-.038 if style==2 else 0.
	var active:String=d.using if t<d.until else ""
	globe.visible="globe" in d.placed
	garland.visible="lamps" in d.placed
	tea.visible="tea" in d.placed
	var serving:String=d.shared if sim.story>0. else d.warm(sim)
	mugs.visible=serving=="热可可" or active=="tea"
	var served:bool=serving=="胡萝卜浓汤"
	vapors.visible=served or mugs.visible or tea.visible
	if globe.visible:
		globe.rotation.y=.6*sin(t*5.) if active=="globe" else 0.
		for j in flakes.size():
			var u:=fposmod(t*(.86 if active=="globe" else [.16,.39,.68][n.settings.globe])+j*.217,1.)
			var r:=sqrt(u*(1.-u))*(.45+.17*sin(j*13.))
			flakes[j].position=Vector3(sin(j*2.4+t)*r,.751-u*.504,cos(j*2.4+t)*r)
	if garland.visible:
		for j in stars.size():
			var twinkle:=sin(4.*t-j*.94)
			stars[j].rotation.z=.16*twinkle
			stars[j].scale=Vector3.ONE*(1.+(.46 if active=="lamps" else .088)*twinkle)
	if vapors.visible:
		for j in steam.size():
			var h:=fposmod(.61*t+.32*j,1.)
			var v:Vector3=cups[j%5].position if served or mugs.visible else Vector3(-.298,.15,0.)
			steam[j].position=v+Vector3(.028*sin(t*2.+j),.17+.21*h,.016*cos(t+j))
			steam[j].scale=Vector3.ONE*(.033*sin(PI*h))
