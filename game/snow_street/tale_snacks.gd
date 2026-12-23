extends Node3D
## 两天里拿在爪子上的东西。复用同一只道具，动作结束时收起。
const Gifts=preload("res://snow_street/christmas_gifts.gd")
var kit
var cached:={}
var box:=BoxMesh.new()

func clear()->void:
	for node in cached.values():node.hide()

func bead(root:Node3D,p:Vector3,d:Vector3,c:String,rot:=0.)->MeshInstance3D:
	var n:MeshInstance3D=kit.mesh_at(root,kit.unit,p,d,c)
	n.rotation.z=rot
	return n

func block(root:Node3D,p:Vector3,d:Vector3,c:String,rot:=0.)->MeshInstance3D:
	var n:MeshInstance3D=kit.mesh_at(root,box,p,d,c)
	n.rotation.z=rot
	return n

func item(art,key:String,handle:String)->Node3D:
	kit=art
	if not cached.has(handle):cached[handle]=make(key)
	var prop:Node3D=cached[handle]
	prop.show()
	prop.global_transform=Transform3D.IDENTITY
	return prop

func make(key:String)->Node3D:
	var root:=Node3D.new()
	add_child(root)
	match key:
		"toast_pov":
			Gifts.add_prop(kit,root,"toast")
			# 第一人称把吐司托在画面里。两侧的小爪在边缘，保留真的星形孔。
			for side:float in [-1.,1.]:
				var p:=Vector3(side*.164,-.061,.007)
				bead(root,p,Vector3(.089,.115,.088),"533e44",-.25*side)
				bead(root,p+Vector3(0.,.001,.007),Vector3(.081,.106,.086),"ceccd1",-.25*side)
		"toast","toast_star","parcel","album","stocking","soup":
			Gifts.add_prop(kit,root,key)
		"bag":
			block(root,Vector3(0,-.048,0),Vector3(.386,.311,.173),"bd8146")
			block(root,Vector3(0,.068,.003),Vector3(.398,.085,.178),"e8b474")
			block(root,Vector3(0,-.043,.09),Vector3(.174,.142,.006),"fff3c8")
			bead(root,Vector3(0,-.063,.099),Vector3(.054,.087,.011),"dc742f",-.45)
			bead(root,Vector3(.015,-.019,.1),Vector3(.062,.035,.012),"4b8a47")
			for s in [-1.,1.]:
				var hoop:=TorusMesh.new()
				hoop.inner_radius=.072
				hoop.outer_radius=.084
				kit.mesh_at(root,hoop,Vector3(0,.116,.07*s),Vector3.ONE,"875126").rotation.x=PI*.5
		"milk":
			block(root,Vector3(0,-.024,0),Vector3(.175,.31,.175),"fff5d3")
			block(root,Vector3(.0,-.076,.0),Vector3(.18,.18,.18),"539cb6")
			for s in [-1.,1.]:
				var cap:=block(root,Vector3(0,.16,.046*s),Vector3(.176,.012,.109),"428295")
				cap.rotation.x=s*.65
			block(root,Vector3(0,.209,0),Vector3(.176,.035,.012),"fff1d3")
			bead(root,Vector3(0,-.054,.092),Vector3(.08,.112,.006),"fffada")
		"note","photo":
			var sheet:=Node3D.new()
			root.add_child(sheet)
			block(sheet,Vector3.ZERO,Vector3(.427,.268,.012),"ad6338")
			block(sheet,Vector3(0,.004,.008),Vector3(.413,.255,.008),"fff2c8")
			if key=="note":
				for j in 3:
					block(sheet,Vector3(.048,.064-.046*j,.014),Vector3(.195-.035*j,.011,.003),"546850",-.034*j)
				bead(sheet,Vector3(-.108,.012,.014),Vector3(.051,.135,.007),"df6e30",-.41)
				bead(sheet,Vector3(-.094,.08,.014),Vector3(.057,.049,.006),"679444")
				block(sheet,Vector3(.162,.01,.02),Vector3(.023,.252,.021),"db9a2b",-.26)
				block(sheet,Vector3(.13,.128,.02),Vector3(.024,.034,.022),"ea896f",-.26)
			else:block(sheet,Vector3(0,.016,.015),Vector3(.369,.198,.004),"bd8771")
			sheet.rotation=Vector3(-.27,.046,-.07)
		"octopus":
			block(root,Vector3.ZERO,Vector3(.37,.036,.243),"eab778")
			block(root,Vector3(0,.019,0),Vector3(.369,.013,.232),"ffecc4")
			for s in [-1.,1.]:
				block(root,Vector3(.185*s,.021,0),Vector3(.014,.068,.243),"ffe4ba",-.24*s)
				block(root,Vector3(0,.021,.122*s),Vector3(.379,.059,.012),"eecc9d").rotation.x=.23*s
			for j in 2:
				for k in 3:
					var ctr:=Vector3(.11*(k-1),.072,.055*(j-.5)*2)
					bead(root,ctr,Vector3(.11,.10,.11),"db8734")
					bead(root,ctr+Vector3.UP*.033,Vector3(.105,.058,.103),"a44724")
					for s in [-1.,0.,1.]:
						bead(root,ctr+Vector3(.022*s,.059-.004*absf(s),0),Vector3(.01,.009,.082),"fff0bd",-.18).rotation.y=-.38
					bead(root,ctr+Vector3(.01,.065,.016),Vector3(.022,.009,.016),"7e983e")
					bead(root,ctr+Vector3(-.017,.062,-.009),Vector3(.012,.009,.011),"617c31")
		"sweet","paper":
			if key=="sweet":
				bead(root,Vector3(0,.105,0),Vector3(.17,.35,.165),"9b3d42",-.26)
				bead(root,Vector3(.026,.207,0),Vector3(.153,.031,.158),"ef9f33",-.23).rotation.x=.37
				bead(root,Vector3(.026,.217,.009),Vector3(.142,.035,.145),"ffdb67",-.26).rotation.x=.37
				for i in 7:
					bead(root,Vector3(-.026+.013*i,.199+.013*cos(i),.068),Vector3(.047,.036,.028),"ffc353")
			for s in [-1.,1.]:
				block(root,Vector3(0,.005,.102*s),Vector3(.19,.165,.014),"eec488",-.16).rotation.x=.16*s
				block(root,Vector3(.087*s,.012,.0),Vector3(.023,.166,.205),"d9a26b",-.16-.16*s)
			block(root,Vector3(0,-.029,.113),Vector3(.195,.024,.012),"c46849",-.16)
			if key=="paper":root.scale.y=.54
		"fish":
			bead(root,Vector3(.044,.081,.0),Vector3(.31,.2,.106),"b76228")
			bead(root,Vector3(.044,.088,.009),Vector3(.297,.18,.108),"f1ab4b")
			for side in [-1.,1.]:
				bead(root,Vector3(-.121,.078+.036*side,0),Vector3(.138,.066,.06),"de8537",-.54*side)
				bead(root,Vector3(.117,.109,.051*side),Vector3(.025,.026,.016),"703a25")
				for a in 3:
					for j in 2:
						bead(root,Vector3(-.047+a*.042+.012*(j%2),.06+.051*j,.057*side),Vector3(.036,.033,.012),"d08235")
						bead(root,Vector3(-.042+a*.042+.012*(j%2),.061+.051*j,.062*side),Vector3(.031,.03,.009),"f5bb64")
			block(root,Vector3(.0,.004,0),Vector3(.25,.055,.139),"f5cc8d")
		"candy":
			block(root,Vector3(0,.052,0),Vector3(.019,.31,.019),"de9a51")
			bead(root,Vector3(0,.211,0),Vector3(.215,.208,.213),"a31624")
			bead(root,Vector3(.004,.23,.007),Vector3(.201,.172,.205),"e23735")
			bead(root,Vector3(-.043,.266,.088),Vector3(.037,.053,.015),"ffcf97",-.54)
			bead(root,Vector3(-.01,.277,.094),Vector3(.016,.015,.013),"fff1c4")
			bead(root,Vector3(.029,.233,.103),Vector3(.067,.029,.012),"f07552",.43)
			bead(root,Vector3(.0,.307,0),Vector3(.056,.021,.048),"af242b")
		"stick":
			var wood:=CylinderMesh.new()
			wood.radial_segments=18
			kit.mesh_at(root,wood,Vector3.UP*.217,Vector3(.044,.304,.044),"e6a965")
			kit.mesh_at(root,wood,Vector3.UP*.047,Vector3(.048,.098,.048),"ba343b")
			bead(root,Vector3.UP*.523,Vector3(.113,.125,.114),"fff0c9")
		"camera","book","carrot":
			var id:String={"camera":"Camera","book":"Storybook","carrot":"Carrot"}[key]
			var n:Node3D=kit.rooms.get_node("Tableware/"+id).duplicate()
			root.add_child(n)
			for batch in n.find_children("*","MultiMeshInstance3D",true,false):
				batch.material_override=kit.get_parent().surface
			n.scale=Vector3.ONE*(.56 if key!="carrot" else .42)
			n.position=Vector3(.0,-.045 if key=="camera" else -.065,.054)
			if key=="book":n.rotation.x=-.4
			if key=="carrot":n.rotation.z=-1.1
	return root

func hold(art,i:int,key:String,tilt:=0.,side:=0)->Node3D:
	kit=art
	var id:=key+str(i)+"_"+str(side)
	if not cached.has(id):cached[id]=make(key)
	var n:Node3D=cached[id]
	var m:Node3D=art.models[i]
	var l:Vector3=m.parts.left_hand.global_position
	var r:Vector3=m.parts.right_hand.global_position
	var facing:=m.global_basis.orthonormalized()
	var center:=l if side<0 else r if side>0 else (l+r)*.5
	var push:=Vector3(0,.004,.012 if key=="stick" else .05)
	if key in ["candy","toast","toast_star","stocking","album","photo","parcel"]:push.z=.1
	if key in ["soup","bag","milk"]:push.z=.13
	var f:float=art.RATIO[i]
	n.global_transform=Transform3D(facing*Basis(Vector3.RIGHT,tilt),center+facing*push*f)
	n.scale=Vector3.ONE*f
	if key=="paper":n.scale.y*=.72
	n.show()
	return n

static func grasp(i:int,kind:String)->Dictionary:
	var pose:={}
	for q in [-1.,1.]:
		var forward:=91. if i==4 else 41.
		var push:=40. if kind in ["octopus","camera","book","fish"] else 49.
		if kind=="candy":push=55.
		if kind in ["toast","toast_star","parcel","album","stocking","soup","bag","milk","photo"]:
			push=42. if kind in ["parcel","album","soup","bag","photo"] else 58.
		var h:float=-14. if i==4 else 1.
		if kind=="stick":
			push=8.
			h=22. if q>0 else 12.
		var offset:=Vector3(-q*push,h,forward)
		if i==4:offset.x*=1.51
		pose["left_hand" if q<0 else "right_hand"]=Transform3D(Basis(Vector3.BACK,q*.27),offset)
	return pose
