extends RefCounted
## Banban 的四张随手拍和玩家在树下拍的那一张。纸面只读取本次存档里自己的合影。
const CARDS=preload("res://snow_street/memory_cards.res")
const FACE=preload("res://snow_street/badges.res")
const Props=preload("res://snow_street/christmas_gifts.gd")
const Pose=preload("res://snow_street/tale_presents.gd")
const Stitch=preload("res://snow_street/album_finish.gd")
const WHERE:=["餐桌边的矮柜","圣诞树旁边"]
const TIPS:=["我当时还在挑胡萝卜。","你把这两张挨在一起看看。","我拉它那一下，它倒把快门按着了。","锅里那朵花没拍上，好在我和勺子都在。","还差一只？这回 Banban 也在里头啦。"]
const POINT:=[Vector2(4.92,8.29),Vector2(8.7,4.27)]
const CASE:=[Vector3(3.33,1.66,8.867),Vector3(8.85,.45,3.03)]
var g
var cabinet:Node3D
var book:Node3D
var remembered:=""
var texture:Texture2D
var index:=4
var mode:=-1
var hovering:=false

func setup(game)->void:
	g=game

func photo_id()->String:
	var key:Variant=g.sim.done.get("tale_print","")
	if key is String and key.length()<=18 and key.is_valid_int() and key.unicode_at(0)>=48 and FileAccess.file_exists(g.photo_path(key)):return key
	return ""

func portrait()->Texture2D:
	var id:=photo_id()
	if id==remembered and texture!=null:return texture
	remembered=id
	if not id.is_empty():
		var pic:=Image.new()
		if pic.load(g.photo_path(id))==OK and not pic.is_empty():
			var span:=pic.get_size()
			# 宽屏和老屏的打印比例不同，留纸边，别把两端的耳朵裁掉。
			var s:=minf(768./span.x,432./span.y)
			pic.resize(maxi(1,roundi(span.x*s)),maxi(1,roundi(span.y*s)),Image.INTERPOLATE_LANCZOS)
			pic.convert(Image.FORMAT_RGB8)
			var mat:=Image.create(768,432,false,Image.FORMAT_RGB8)
			mat.fill(Color("fff1d3"))
			mat.blit_rect(pic,Rect2i(Vector2i.ZERO,pic.get_size()),(mat.get_size()-pic.get_size())/2)
			mat.generate_mipmaps()
			texture=ImageTexture.create_from_image(mat)
			return texture
	# 没有相纸就用 Bibi 画的五个朋友。仍能把小相册摆好，不用重演拍照。
	var sketch:=Image.create(768,432,false,Image.FORMAT_RGBA8)
	sketch.fill(Color("f8e2ac"))
	var faces:=FACE.get_image()
	if faces.is_compressed():faces.decompress()
	faces.convert(Image.FORMAT_RGBA8)
	for k in 5:
		var who:int=[0,1,2,3,4][k]
		var pos:Vector2i=[Vector2i(68,27),Vector2i(284,17),Vector2i(507,29),Vector2i(178,209),Vector2i(405,209)][k]
		sketch.blend_rect(faces,Rect2i(who*192,0,192,192),pos)
	sketch.generate_mipmaps()
	texture=ImageTexture.create_from_image(sketch)
	return texture

static func card(i:int)->AtlasTexture:
	var frame:=AtlasTexture.new()
	frame.atlas=CARDS
	frame.region=Rect2(512*(i%2),288*(i/2),512,288)
	frame.filter_clip=true
	return frame

static func stamp(node:Node3D,dim:Vector2,tex:Texture2D)->MeshInstance3D:
	var n:=node.get_node_or_null("Print") as MeshInstance3D
	var mat:StandardMaterial3D
	if not n:
		n=MeshInstance3D.new()
		n.name="Print"
		node.add_child(n)
		var q:=QuadMesh.new()
		q.size=dim
		n.mesh=q
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mat=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		n.material_override=mat
	else:mat=n.material_override
	if tex is AtlasTexture:
		mat.albedo_texture=tex.atlas
		mat.uv1_offset=Vector3(tex.region.position.x/1024.,tex.region.position.y/576.,0.)
		mat.uv1_scale=Vector3(.5,.5,1.)
	else:
		mat.albedo_texture=tex
		mat.uv1_offset=Vector3.ZERO
		mat.uv1_scale=Vector3.ONE
	n.show()
	return n

# 四张随手拍按递交的次序装进折页。餐桌和树边摆的也是同一册。
# Nobi 和 Bobo 的两半胡萝卜相邻。Bibi 靠右边，Yesbi 挨着中间的合影。
func bind_leaves(album:Node3D,holder:Node3D)->void:
	if album.has_meta("sides"):return
	Stitch.sew(Pose,g.art,album)
	var prints:=[]
	prints.resize(4)
	for side in [-1.,1.]:
		var left:bool=side<0.
		var wing:=Node3D.new()
		wing.name="WingL" if left else "WingR"
		holder.add_child(wing)
		wing.position=Vector3(side*.294,0.,-.158)
		wing.rotation.y=PI if left else 0.
		Pose._wing_panel(g.art,wing)
		Stitch.leaf(Pose,g.art,wing,left)
		var edge:=Node3D.new()
		wing.add_child(edge)
		edge.position=Vector3(.08,0.,side*.0035)
		edge.rotation.y=PI if left else 0.
		var inner:=Node3D.new()
		album.add_child(inner)
		inner.rotation.y=side*deg_to_rad(52.)
		inner.position=Vector3(.178*side,.012,0.)+inner.basis*Vector3(.094*side,0.,.014)
		var first:=0 if left else 2
		prints[first]=stamp(edge,Vector2(.126,.075),card(first))
		prints[first+1]=stamp(inner,Vector2(.126,.075),card(first+1))
	album.set_meta("sides",prints)

func fill(album:Node3D,inserted:=true,count:=4)->void:
	if not album.has_meta("sides"):bind_leaves(album,album)
	var prints:Array=album.get_meta("sides")
	for i in prints.size():prints[i].visible=i<count
	var surface:Node3D=album.get_node("PrintSurface")
	var exposed:=surface.get_node_or_null("Print")
	if inserted:
		# 缓存可共用，纸面各自装订。读档时书架和手里的两本可能先后换照片。
		var print_texture:=portrait()
		if not is_instance_valid(exposed) or not exposed.visible or exposed.material_override.albedo_texture!=print_texture:
			stamp(surface,Vector2(.32,.18),print_texture)
	elif is_instance_valid(exposed):exposed.hide()

func installed()->bool:
	var place:Variant=g.sim.done.get("tale_album",-1)
	return place is int and place in [0,1]

func build()->void:
	var a=g.art
	cabinet=Node3D.new()
	cabinet.name="ChristmasAlbum"
	g.add_child(cabinet)
	book=Node3D.new()
	cabinet.add_child(book)
	Props.add_prop(a,book,"album")
	book.scale=Vector3.ONE*1.075
	var stand:=Node3D.new()
	stand.name="TreeStand"
	cabinet.add_child(stand)
	a.mesh_at(stand,BoxMesh.new(),Vector3(0,.448,0),Vector3(1.02,.07,.53),"9a5739")
	a.mesh_at(stand,BoxMesh.new(),Vector3(0,.489,0),Vector3(.86,.014,.5),"ba3936")
	for dir in [-1.,1.]:
		a.mesh_at(stand,BoxMesh.new(),Vector3(.34*dir,.498,0),Vector3(.018,.008,.496),"ffdf91")
		for z in [-.18,.18]:
			# 树旁的左前脚落在地毯第二层包边，另外三只脚踩在木地板上。
			var hem:=.0425 if dir<0. and z>0. else 0.
			a.mesh_at(stand,BoxMesh.new(),Vector3(.39*dir,.211+.5*hem,z),Vector3(.075,.422-hem,.078),"633723")

func update()->void:
	var live:bool=installed() and g.sim.actor().zone==1 and not g.eve.active
	if not live:
		if cabinet:cabinet.hide()
		return
	if not cabinet:build()
	cabinet.show()
	var to:int=g.sim.done.tale_album
	if mode!=to:
		mode=to
		cabinet.position=CASE[mode]
		cabinet.rotation.y=PI-.186 if mode==0 else -.31
		cabinet.get_node("TreeStand").visible=mode==1
		book.position=Vector3(0,.144+(0. if mode==0 else .497),.053)
	fill(book)
	var a:Dictionary=g.sim.actor()
	hovering=not g.tale.guiding() and a.busy=="" and a.tasks.is_empty() and a.p.distance_to(POINT[mode])<.76

func nearby()->bool:
	return cabinet!=null and cabinet.visible and hovering and not g.snapping and g.sim.story<=0. and not g.sim.days.night.playing()

func move()->void:
	if not installed():return
	g.sim.done.tale_album=1-int(g.sim.done.tale_album)
	g.sim.days.wave+=1
	g.tale.sound("page")
	update()
	g.ui.section("小相册")

func visit()->void:
	if not installed():return
	g.ui.show_page("")
	if g.art.table_zone>=0:g.art.leave_table()
	g.sim.order(1,POINT[g.sim.done.tale_album],"去看看小相册")

func open()->void:
	if not installed():return
	index=4
	g.ui.open_mail("小相册")

func flip(by:int)->void:
	index=posmod(index+by,5)
	g.tale.sound("page")
	g.ui.section("小相册")

func page(ui)->void:
	if not installed():return
	var col=ui.content
	var bar=ui.bar(col)
	ui.button(bar,"上一张",flip.bind(-1))
	ui.label(bar,"   %d  /  5   "%(index+1),20,"225348")
	ui.button(bar,"下一张",flip.bind(1))
	var frame:=TextureRect.new()
	col.add_child(frame)
	frame.custom_minimum_size.y=300 if not ui.phone else 262
	frame.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.texture=portrait() if index==4 else card(index)
	ui.header("相纸找不到了，幸好 Bibi 把我们五个都画了进去。" if index==4 and photo_id()=="" else TIPS[index])
	var loc:int=g.sim.done.tale_album
	bar=ui.bar(col)
	ui.button(bar,"去"+WHERE[loc],visit,true,16)
	ui.button(bar,"挪到"+WHERE[1-loc],move,false,16)
	ui.button(col,"回到手帐",ui.section.bind(g.after.first()))
