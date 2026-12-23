extends Node3D
## 共用餐具，根节点放在双手中央。杯、碗、甜点碟各有独立轮廓。
const DRINKS=["牛奶","草莓牛奶","热可可","热柚子茶","鹿角奶茶","珍珠奶茶","草莓奶昔","松风煎茶","松风热茶","橘子汽水","青岚龙井","桂花乌龙","陈皮白茶","石磨豆浆","半刻美式","焦糖拿铁","手冲雪顶"]
const SOUPS=["胡萝卜浓汤","灯下砂锅","热汤面","雪灯关东煮","关东煮","酱油拉面","大排档炒饭"]
var cups:=[]
var since:=-1.
var drinking:=false

func set_table(art,item:String,ids:Array,now:float)->void:
	clear()
	since=now
	drinking=item in DRINKS
	var key:String={"鹿角奶茶":"Tea","珍珠奶茶":"Tea","草莓奶昔":"Berry","灯下砂锅":"Pot","栗子糕":"Cake","草莓夹心蛋糕":"Strawberry"}.get(item,"")
	var source:Node3D=art.rooms.get_node("Tableware/"+key) if key!="" else null
	var shell:=CylinderMesh.new()
	shell.radial_segments=20
	shell.top_radius=.5
	shell.bottom_radius=.38 if drinking else .3
	shell.height=1.
	var rim:=TorusMesh.new()
	rim.inner_radius=.451
	rim.outer_radius=.5
	rim.rings=20
	rim.ring_segments=6
	var berry:=item.contains("草莓")
	var colour:="ee7875" if berry else ("ffdfa6" if item.contains("奶") else "935333")
	for i in 5:
		var prop:=Node3D.new()
		add_child(prop)
		cups.append(prop)
		prop.visible=i in ids
		if not prop.visible:continue
		if source:
			var model:Node3D=source.duplicate()
			var k:=.48 if drinking else .32
			model.scale=Vector3.ONE*k
			model.position.y=-.111 if drinking else -.065
			# 复制的是烘焙批次，随手移动时切到当前商店材质。
			for batch in model.find_children("*","MultiMeshInstance3D",true,false):
				batch.material_override=art.get_parent().surface
			prop.add_child(model)
			continue
		var width:=.207 if drinking else .284
		var h:=.208 if drinking else (.126 if item in SOUPS else .044)
		var ceramic:String=["b8463e","458493","306153","e59833","f47d43"][i]
		art.mesh_at(prop,shell,Vector3.ZERO,Vector3(width,h,width),ceramic)
		art.mesh_at(prop,rim,Vector3.UP*h*.5,Vector3.ONE*width,"ffe4b4")
		if drinking or item in SOUPS:
			art.mesh_at(prop,art.unit,Vector3.UP*h*.47,Vector3(width*.91,.025,width*.91),colour if drinking else "df8236")
			for j in 3:
				art.mesh_at(prop,art.unit,Vector3(.042*cos(j*2.),h*.53,.044*sin(j*2.)),Vector3(.053,.035,.043),"fff4dd" if drinking else "78a94c")
			if drinking:
				art.mesh_at(prop,rim,Vector3(.099,0,0),Vector3.ONE*.11,ceramic).rotation.x=PI/2.
		else:
			var tint:="d84637" if item in ["苹果","草莓","红枣干","糖葫芦","苹果糖"] else ("fff2d4" if item in ["饭团","草莓大福","月兔团子","三色团子","嫩豆腐"] else "e59e51")
			art.mesh_at(prop,art.unit,Vector3.UP*.076,Vector3(.185,.14,.168),tint)
			art.mesh_at(prop,art.unit,Vector3(.023,.148,0),Vector3(.075,.035,.042),"83b651" if tint=="d84637" else "ed6550")

func clear()->void:
	for tray in cups:tray.queue_free()
	cups.clear()
	since=-1.

func pose(i:int,base:Vector3,yaw:float,ratio:float,lift:float)->void:
	var tray:Node3D=cups[i]
	tray.position=base+Vector3(0,.34+.20*lift,.47-.045*lift).rotated(Vector3.UP,yaw)*ratio
	tray.rotation=Vector3(.34*lift if drinking else .08*lift,yaw,0)
	tray.scale=Vector3.ONE*ratio
