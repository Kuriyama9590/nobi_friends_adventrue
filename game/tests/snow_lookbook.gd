extends SceneTree
## 实体衣橱审看。只在隔离桌面和专用用户目录生成，无可写目录参数。
const Cast=preload("res://nobi_study/friend_models.gd")
const Wardrobe=preload("res://nobi_study/wardrobe.gd")
const Pattern=Wardrobe.Designs
const Gestures=preload("res://nobi_study/gestures.gd")
const DIR:="res://builds/衣橱实拍-圣诞版/样衣/"
const ORBIT:=[0.,PI*.25,PI*.5,PI*.75,PI,-PI*.75,-PI*.5,-PI*.25]
var gear:=Wardrobe.new()
var showpiece:=Node3D.new()
var cam:=Camera3D.new()
var flags:=OS.get_cmdline_user_args()
var sent:=0
var missing:=[]
var page_count:=0

func _initialize()->void:
	var user:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" or not "--isolated" in flags or not "/builds/verify/" in user:
		quit(2)
		return
	launch.call_deferred()

func launch()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))!=OK or root.size.x!=root.size.y:
		quit(2)
		return
	root.add_child(showpiece)
	root.msaa_2d=Viewport.MSAA_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color("f5ead7")
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	cam.current=true
	var queue:Array=Pattern.FAMILY.keys()+Pattern.ROWS.keys()
	if "--ids" in flags:
		queue.clear()
		for value in flags[flags.find("--ids")+1].split(","):
			if not value.is_valid_int() or Pattern.models(int(value)).is_empty():
				push_error("未知衣款 "+value)
				quit(2)
				return
			queue.append(int(value))
	for id:int in queue:
		if id!=20 and not Pattern.module(id):
			missing.append(id)
			continue
		if id==353:
			await look(id,[0,1])
		else:
			for who:int in Pattern.models(id):
				await look(id,[who])
	print("Lookbook %d looks, %d images, missing %s"%[page_count,sent,str(missing)])
	quit(0 if missing.is_empty() else 1)

func dressed(actor,who:int,id:int)->Array:
	for part in range(1,6):gear.change(actor,part,id)
	var pieces:=[]
	for i in range(1,6):
		var joint:Node3D=actor.root_joint if who==4 else actor.parts.head if i in [2,5] else actor.parts.body
		var item:=joint.get_node_or_null(Wardrobe.PLACE[i])
		if item and not item.find_children("*","MeshInstance3D",true,false).is_empty():pieces.append(i)
	# 这些造型只在相册摆姿。保留定稿原身，换场后脚、爪子会重新显示。
	if who!=4:
		for side in ["left","right"]:
			actor.parts[side+"_foot"].visible=id not in [103,311,341,342,343,351,352,353]
			actor.parts[side+"_hand"].visible=id not in [331,342,351,352,353]
		if id in [103,311,331,341,342,343,351,352,353]:actor.parts.tail.hide()
	return pieces

func sample(m,who:int,action:String)->void:
	var pose:Dictionary={}
	var emotion:="smile"
	var t:=.3
	if action=="sit" and who!=4:
		var shape:=Basis.from_scale(Vector3(1.04,.9,1.06))
		var drop:=Vector3(0,-30.,4.)
		pose.body=Transform3D(shape,drop)
		pose.tail=Transform3D(Basis.IDENTITY,drop)
		pose.head=Transform3D(Basis(Vector3.RIGHT,.026),drop-Vector3.UP*7.)
		for sign_x in [-1.,1.]:
			var side:="left" if sign_x<0 else "right"
			pose[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.42),Vector3(0.,6.,56.))
			pose[side+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(sign_x*6.,-24.,24.))
		emotion="shy"
	elif action=="sit":
		# Yesbi 的 head 就是整根胡萝卜，叶簇和双手随它后仰。
		# 延用团聚餐桌的豆脚前伸，脚根留在收窄的下腹两侧。
		pose.head=Transform3D(Basis(Vector3.RIGHT,-.17),Vector3(0,-9.,-7.))
		for sign_x in [-1.,1.]:
			var side:="left" if sign_x<0 else "right"
			pose[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.72),Vector3(-sign_x*5.,2.,31.))
			pose[side+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(-sign_x*10.,-7.,36.))
		emotion="beam"
	elif action in Gestures.IDS:
		t=.68 if action=="wave" else .54 if action=="walk" else .84
		pose=Gestures.sample(action,t,who==4)
		emotion="wink" if action=="wave" else "beam" if action=="bow" else "smile"
	m.animate(pose,emotion,t,action=="walk")

func frame_box(view:Basis,vertices:Dictionary)->AABB:
	# 在正交相机的轴上量衣片。旋转后的头部包围盒有大片空角，
	# 仅当粗框可能扩大画幅时查实际顶点，避免斜侧面迫使整套缩小。
	var total:=AABB()
	for node:MeshInstance3D in showpiece.find_children("*","MeshInstance3D",true,false):
		if not node.mesh or not node.is_visible_in_tree():continue
		var xf:=Transform3D(view,Vector3.ZERO)*node.global_transform
		var bounds:AABB=xf*node.get_aabb()
		if total.encloses(bounds):continue
		if not vertices.has(node.mesh):
			var points:=PackedVector3Array()
			for surface in node.mesh.get_surface_count():
				points.append_array(node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
			vertices[node.mesh]=points
		var projected:PackedVector3Array=xf*vertices[node.mesh]
		if projected.is_empty():continue
		if total==AABB():total=AABB(projected[0],Vector3.ZERO)
		for p:Vector3 in projected:total=total.expand(p)
	return total

func pose_frame(people:Array,cast:Array,states:Array,frame:int)->void:
	showpiece.rotation.y=ORBIT[frame] if frame<8 else [-.57,.13,.58,.31][frame-8]
	if frame==0 or frame>=8:
		for i in people.size():sample(people[i],cast[i],states[frame])

func fit_series(people:Array,cast:Array,states:Array)->Array[Vector3]:
	var offset:=Vector3(0.,.318,5.6)
	var axes:=Basis.looking_at(-offset)
	var vertices:={}
	var boxes:Array[AABB]=[]
	var orbit:=AABB()
	for frame in states.size():
		pose_frame(people,cast,states,frame)
		var box:=frame_box(axes.transposed(),vertices)
		boxes.append(box)
		if frame<8:orbit=box if frame==0 else orbit.merge(box)
	# 八方向围绕同一轴转。动作只平移焦点，全套共用倍率，预留描边和耳尖摆幅。
	var positions:Array[Vector3]=[]
	var span:=0.
	for frame in states.size():
		var box:=orbit if frame<8 else boxes[frame]
		span=maxf(span,maxf(box.size.x,box.size.y))
		positions.append(axes*box.get_center()+offset)
	cam.size=span*1.18
	cam.basis=axes
	return positions

func look(id:int,cast:Array)->void:
	var code:="%03d_%s"%[id,"Duo" if cast.size()>1 else Cast.HEROES[cast[0]]]
	var people:=[]
	var inventory:=[]
	for who:int in cast:
		var actor=Cast.make(who)
		people.append(actor)
		showpiece.add_child(actor)
		actor.scale=Vector3.ONE*Cast.HOME_UNIT
		inventory.append(dressed(actor,who,id))
	if inventory.any(func(p):return p.is_empty()):
		missing.append(code)
		for m in people:m.free()
		return
	if cast.size()==2:
		people[0].position=Vector3(-.536,.133,-.034)
		people[1].position=Vector3(.536,0.,.034)
	var images:=[]
	var states:Array=["","","","","","","",""]
	if id not in Pattern.STUDIO:states.append_array(["walk","wave","bow","sit"])
	var positions:=fit_series(people,cast,states)
	for frame in states.size():
		pose_frame(people,cast,states,frame)
		cam.position=positions[frame]
		if frame==0 or frame>=8:await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var picture:=root.get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		var url:=code+"_%02d.webp"%frame
		if picture.save_webp(DIR+url,true,.969)!=OK:
			missing.append(url)
			break
		images.append(url)
		sent+=1
	var name:String=Pattern.title(id,cast[0])
	var class_name_zh:String={20:"冬装",21:"圣诞装",22:"开场毛衫"}.get(id,"")
	if class_name_zh.is_empty():class_name_zh=Pattern.ROWS[id][2]
	var record:={"key":code,"id":id,"who":cast,"names":cast.map(func(k):return Cast.HEROES[k]),"title":name,"category":class_name_zh,"slots":inventory,"images":images,"studio":id in Pattern.STUDIO}
	var file:=FileAccess.open(DIR+code+".json",FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(record,"  "))
		file.close()
	else:missing.append(code)
	print("Rendered ",code," ",inventory," ",cam.size," ",images.size())
	page_count+=1
	for node in showpiece.get_children():node.free()
