extends RefCounted
## 可从街上和卧室走近的两处试衣位置。试穿用独立样角，不借用队伍的衣服、位置或任务。
const Room=preload("res://snow_street/fitting_room.gd")
const Cast=preload("res://nobi_study/friend_models.gd")
const Wardrobe=preload("res://nobi_study/wardrobe.gd")
const Winter=preload("res://snow_street/winter_days.gd")
const NAMES=Wardrobe.Designs.FAMILY[20]
const TIPS:=["草莓别在胸前，裙摆留一圈奶油边。","两颗牛角扣，扣上面这颗就够了。","小熊口袋能装下一块星星饼干。","试着转过身，尾巴从小洞里钻出来了。","围巾系松一点，叶子还能伸个懒腰。"]
const Shops=preload("res://snow_street/shop_plan.gd")
const SHOP:=Shops.TAILOR_STREET
const INSIDE:=Shops.TAILOR
const MIRROR:=Shops.TAILOR_MIRROR
const RACK:=Shops.TAILOR_RACK
const SHELL:=Vector3(-64.1,0.,42.92)
const HOME:=Vector2(8.45,6.2)
const PLACE:=[Shops.TAILOR_NAME,"卧室试衣间","试衣镜"]
var g
var sim
var rooms:={}
var stage:Node3D
var doll:Node3D
var layer:CanvasLayer
var page:PanelContainer
var body:VBoxContainer
var turn:HBoxContainer
var active:=false
var shop:=false
var who:=0
var look:=0
var saved_visible:=true
var message:=""
var confirming:=false
var angle:=0.
var turn_to:=0.
var life:=0.
var drag:=-3
var last_size:=Vector2.ZERO
var before:={}
var gear:=Wardrobe.new()
var reflection:=preload("res://snow_street/dressing_mirror.gd").new()
var room:Node3D
var door:Node3D
var leaf:Node3D
var front_geometry:Array[GeometryInstance3D]=[]
var worklight:=ShaderMaterial.new()
var sun_level:=-1.
var pools:=PackedVector4Array()
var heading:=0.
var asked:=-1
var next_look:=10

func setup(app)->void:
	g=app
	sim=g.sim


	rooms=Room.install(g.district,g.art.rooms)
	rooms.bedroom.hide()

	rooms.street.position=SHELL
	rooms.street.rotation.y=PI*.5
	# 铺装地面到街边雪地有一小步落差。石基继续伸进雪面以下。
	g.art.mesh_at(rooms.street,BoxMesh.new(),Vector3(0.,-.072,0.),Vector3(6.54,.216,4.56),"7e6653")
	door=rooms.street.get_node_or_null("Door")
	if door:heading=door.rotation.y
	room=Room.shop_interior(app)
	var front:Node3D=room.get_node("Front")
	leaf=door.duplicate()
	front.add_child(leaf)
	leaf.position=Vector3(3.175,.06,4.68)
	# 玻璃后面是由同一间铺子向东拍的白天和夜晚。门洞在门打开时也能透过去。
	var pair:=ShaderMaterial.new()
	pair.shader=preload("res://snow_street/window.gdshader")
	pair.set_shader_parameter("atlas",preload("res://snow_street/tailor_view.res"))
	pair.set_shader_parameter("storefront",true)
	pair.set_shader_parameter("anchor",Vector3(3.3,1.54,4.81))
	pair.set_shader_parameter("outward",Vector3.BACK)
	g.art.windows.panes.append(pair)
	for spec in [Rect2(.48,.63,2.3,1.8),Rect2(3.17,.06,1.5,2.25),Rect2(5.06,.63,1.14,1.8)]:
		var window:=MeshInstance3D.new()
		var glass:=QuadMesh.new()
		var entrance:bool=spec.position.y<.1
		glass.size=Vector2(19.,15.) if entrance else spec.size+Vector2(.035,.035)
		window.mesh=glass
		if entrance:
			var porch:=pair.duplicate() as ShaderMaterial
			porch.set_shader_parameter("entrance",true)
			window.material_override=porch
			g.art.windows.panes.append(porch)
		else:window.material_override=pair
		window.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		window.position=Vector3(spec.get_center().x,spec.get_center().y,6.32 if entrance else 4.766)
		front.add_child(window)
	for node in front.find_children("*","GeometryInstance3D",true,false):
		front_geometry.append(node)
	worklight.shader=preload("res://snow_street/tailor_shading.gdshader")
	worklight.set_shader_parameter("winter_surfaces",preload("res://snow_street/winter_surfaces.res"))
	pools.resize(5)
	for mesh in room.find_children("Batch_solid","MeshInstance3D",true,false):
		mesh.material_override=worklight
		if mesh.get_parent().name not in [&"Roof",&"Front"]:
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	room.hide()
	reflection.setup(g,room,rooms.bedroom)

func sync(dt:=0.)->void:
	if rooms.is_empty():return
	var z:int=sim.actor().zone
	if is_instance_valid(rooms.street):
		rooms.street.visible=z==0 and not g.eve.active
		room.visible=z==INSIDE and not g.eve.active
		if room.visible:
			lighting()
			var near_door:bool=sim.actor().p.distance_to(Shops.TAILOR_DOOR)<.64
			# 双向合页，出门时向街上推。旋转轴放在外沿，避免门梃切进门框。
			var opening:float=-1.50 if near_door else 0.
			leaf.rotation.y=opening if g.ui.motion_off else move_toward(leaf.rotation.y,opening,dt*4.8)
			var hinge:=Vector3(0.,0.,.056)
			leaf.position=Vector3(3.175,.06,4.68)+hinge-leaf.basis*hinge
			cutaway(g.camera.position)
		elif leaf.rotation.y!=0.:
			leaf.rotation.y=0.
			leaf.position=Vector3(3.175,.06,4.68)
		if rooms.street.visible and door:
			var crossing:bool=sim.people.any(func(a):
				if a.zone!=0:return false
				var gap:float=a.p.distance_to(Shops.TAILOR_THRESHOLD)
				return (gap<.32 and a==sim.actor()) or (gap<1.82 and not a.tasks.is_empty() and a.tasks[0].z==INSIDE)
			)
			var to:float=heading+(1.32 if crossing else 0.)
			door.rotation.y=to if g.ui.motion_off else move_toward(door.rotation.y,to,dt*4.8)
	rooms.bedroom.visible=z==2 and not g.eve.active
	if room.visible or rooms.bedroom.visible:reflection.sync(g.camera,room.visible)
	else:reflection.stop()

func lighting()->void:
	var night:float=clampf(g.dusk,0.,1.)
	if not is_equal_approx(sun_level,night):
		sun_level=night
		worklight.set_shader_parameter("after_dark",sun_level)
	for i in 5:
		var m:Node3D=g.art.models[i]
		var p:Vector3=m.global_position
		var radius:float=g.art.RATIO[i]*.535
		var weight:=1. if m.visible and sim.people[i].zone==INSIDE else 0.
		if active and shop and is_instance_valid(doll):
			p=stage.position
			radius=.81
			weight=1. if i==0 else 0.
		pools[i]=Vector4(p.x,p.z,radius,weight)
	worklight.set_shader_parameter("pool",pools)

# 从背面环看时贴墙的陈设随墙让开。柜脚和帘杆比墙向室内伸出近一米。
func cutaway(eye:Vector3)->void:
	# 主镜头退到外头时让前墙让开，镜中仍然能看见门和窗。
	var wall:int=1 if eye.z<4.41 else reflection.REFLECTION_ONLY
	if front_geometry[0].layers!=wall:
		for node in front_geometry:node.layers=wall
	room.get_node("Back").visible=eye.z>.42
	for key in ["ClothesRack","Mirrors","FittingCurtain"]:
		room.get_node(key).visible=eye.z>1.04
	room.get_node("West").visible=eye.x>.42
	room.get_node("WorkTable").visible=eye.x>.92
	room.get_node("East").visible=eye.x<6.18
	room.get_node("Roof").visible=eye.y<2.24

func nearby()->int:
	if rooms.is_empty() or active or g.tale.guiding() or g.eve.active or g.arcade.active or g.workshop.active:return -1
	if sim.story>0. or sim.meeting or sim.days.night.playing() or g.north.active!="" or g.snapping:return -1
	var a:Dictionary=sim.actor()
	if a.stair>=0. or not a.tasks.is_empty() or a.busy!="":return -1
	if a.zone==0 and absf(a.p.y-SHOP.y)<1.23 and a.p.x>=-61.46 and a.p.x<=-58.85:return 0
	if a.zone==2 and absf(a.p.y-HOME.y)<.94 and a.p.x>=7.45 and a.p.x<9.04:return 1
	if a.zone==INSIDE:return 2
	return -1

func visit(which:int)->void:
	if which not in [0,1] or active:return
	var where:=Shops.TAILOR_LANDING if which==0 else HOME
	var z:=INSIDE if which==0 else 2
	var append:bool=g.ui.page=="出发" and g.ui.append
	if not sim.nav.allows(z,where):return
	if not append and g.art.table_zone>=0:g.art.leave_table()
	if (nearby()==1 and which==1 or nearby()==2 and which==0) and not append:
		g.ui.show_page("")
		use()
		return
	sim.order(z,where,"逛裁缝铺" if which==0 else PLACE[which],append)
	if not append:g.ui.show_page("")
	sim.say("去南街，从咔嗒玩具屋旁边的长椅中间穿过去。" if which==0 else "上二楼，卧室墙边有面穿衣镜。")

func use()->void:
	var spot:=nearby()
	if spot==0:
		visit(0)
		return
	if spot==1:
		enter()
		return
	if spot!=2:return
	var p:Vector2=sim.actor().p
	if p.distance_to(RACK)<1.07 or p.distance_to(MIRROR)<1.07:
		next_look=7 if p.distance_to(RACK)<1.07 else 10
		enter()
	else:
		asked=sim.selected
		next_look=10
		sim.order(INSIDE,MIRROR,"照照试衣镜",false,"","",0.,true)

func arrived()->void:
	if asked<0 or active:return
	if sim.selected!=asked or sim.actor().zone!=INSIDE:
		asked=-1
		return
	var a:Dictionary=sim.actor()
	if not a.tasks.is_empty():
		if a.tasks[0].label!="照照试衣镜":asked=-1
		return
	if g.ui.page!="" or g.confirming_save():return
	asked=-1
	if a.p.distance_to(MIRROR)<.28:enter()

func hint(spot:int,touch:=false)->String:
	if spot==0:return "进裁缝铺" if touch else "口袋裁缝铺     ·     F 进店"
	if spot==1:return "试衣间" if touch else "卧室试衣间     ·     F 试衣"
	var p:Vector2=sim.actor().p
	var what:="翻翻衣架" if p.distance_to(RACK)<1.07 else "试穿冬装" if p.distance_to(MIRROR)<1.07 else "去照镜子"
	return what if touch else "口袋裁缝铺     ·     F "+what+"     ·     Enter 出店"

func title(index:int)->String:
	return Wardrobe.Designs.title(index+10,who) if index>=10 else g.art.OUTFITS[index]

func owned(index:int)->bool:
	return sim.days.has_look(index,who)

func show_item(id:int,explicit:=true)->void:
	if not active or id<0 or id>12:return
	if (id<7 or id==11) and not owned(id):return
	if not shop and not owned(id):return
	message=""
	confirming=false
	look=id
	if shop and explicit:g.stats.wear(id,who)
	var parts:Array=g.art.outfit(who,look)
	for part in 5:gear.change(doll,part+1,parts[part])
	turn_to=0.
	refresh()

func show_friend(n:int)->void:
	if not active or n not in range(5):return
	if is_instance_valid(doll):
		doll.hide()
		doll.queue_free()
	who=n
	doll=Cast.make(who)
	stage.add_child(doll)
	doll.scale=Vector3.ONE*Cast.HOME_UNIT*(1.76 if who<3 else 1.64 if who==3 else 1.49)
	angle=.08
	var chosen:=next_look if shop else int(sim.people[who].look)
	if not shop and owned(10) and chosen!=11:chosen=10
	show_item(chosen,false)
	pose(0.)

func enter()->bool:
	var spot:=nearby()
	if spot not in [1,2] or g.ui.page!="" or g.confirming_save() or g.album_viewing():return false
	if spot==2 and sim.actor().p.distance_to(RACK)>=1.07 and sim.actor().p.distance_to(MIRROR)>=1.07:return false
	active=true
	shop=spot==2
	saved_visible=g.ui.visible
	g.held.clear()
	g.interrupt_moment()
	g.clear_gesture()
	g.pointing=false
	g.navigating=false
	g.ui.hide()
	g.snow.hide()
	g.glints.hide()
	before={"out":g.outdoors.visible,"mode":g.scenery.background_mode,"color":g.scenery.background_color,"confined":g.confined}
	g.confined=true
	g.outdoors.hide()
	g.scenery.background_mode=Environment.BG_COLOR
	g.scenery.background_color=Color("6d4038")
	g.ambience.set_shader_parameter("floor_id",1)
	stage=Node3D.new()
	g.add_child(stage)
	if shop:
		stage.position=Vector3(3.13,.047,2.14)
		cutaway(stage.position+Vector3(.78,1.42,4.8))
		room.get_node("Roof").hide()
	else:
		stage.position=Vector3(8.41,4.071,6.755)
		stage.rotation.y=-PI*.5
		stage.scale=Vector3.ONE*.69
	for group in [g.art.models,g.art.shadows,g.art.bags,g.art.icons,g.art.dots]:
		for member in group:member.hide()
	g.art.ring.hide()
	for j in 3:
		var mesh:=SphereMesh.new()
		mesh.radial_segments=28
		mesh.rings=5
		g.art.mesh_at(stage,mesh,Vector3(0,.048+j*.002,0),Vector3(1.36-j*.21,.004,.86-j*.12),"441d2733")
	layer=CanvasLayer.new()
	g.add_child(layer)
	layer.layer=18
	var root:=Control.new()
	root.name="Dressing"
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.gui_input.connect(rotate_model)
	root.mouse_filter=Control.MOUSE_FILTER_STOP
	page=PanelContainer.new()
	page.add_theme_stylebox_override("panel",g.ui.style("fff4dfee",22))
	root.add_child(page)
	body=VBoxContainer.new()
	page.add_child(body)
	body.add_theme_constant_override("separation",11)
	turn=HBoxContainer.new()
	root.add_child(turn)
	button(turn,"向左转",turn_by.bind(-1),false,19)
	button(turn,"回正",face_front,false,19)
	button(turn,"向右转",turn_by.bind(1),false,19)
	life=0.
	drag=-3
	show_friend(sim.selected)
	layout()
	return true

func leave()->void:
	if not active:return
	active=false
	layer.hide()
	layer.queue_free()
	stage.hide()
	stage.queue_free()
	doll=null
	g.confined=before.confined
	g.scenery.background_mode=before.mode
	g.scenery.background_color=before.color
	g.outdoors.visible=before.out
	g.clear_gesture()
	g.held.clear()
	g.pointing=false
	g.navigating=false
	g.last_zone=-1
	g.ui.visible=saved_visible
	g._update_view()
	g.ui.render()

func set_look()->void:
	if not active:return
	if not owned(look):
		if not shop:return
		var purse=sim.days.purse
		if look==10:
			if not purse.unlocked:
				message="过完圣诞，在朋友的邀约里攒萝卜币，就能带回家啦。"
				refresh()
				return
			if purse.coins<purse.PRICE:
				message="还差 %d 枚。去帮街坊跑趟腿，每封回信有 3 枚。"%(purse.PRICE-purse.coins)
				refresh()
				return
		if not confirming:
			confirming=true
			message="买下以后，这件就能带回家穿了。"
			refresh()
			return
		confirming=false
		if look==10:
			if not purse.buy(who):
				message=purse.error
				refresh()
				return
			sim.days.wave+=1
		else:
			var key:String=Winter.CLOTHES[look-7]
			if not sim.days.buy(sim,key,who):
				message=sim.message
				refresh()
				return
		g.stats.wear(look,who,true)
	if owned(look):
		sim.people[who].look=look
		message="换好啦。"+Cast.HEROES[who]+" 就穿这件出去。"
		angle=-.26 if not g.ui.motion_off else .0
		turn_to=.0
	refresh()

func face_front()->void:
	turn_to=0.

func turn_by(sign_x:int)->void:
	turn_to+=sign_x*PI*.5

func rotate_model(e:InputEvent)->void:
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		drag=-1 if e.pressed else -3
	elif e is InputEventScreenTouch:
		drag=e.index if e.pressed and not e.canceled else -3
	elif (e is InputEventMouseMotion and drag==-1) or (e is InputEventScreenDrag and drag==e.index):
		turn_to+=e.relative.x*.012
		angle=turn_to

func keypress(e:InputEventKey)->void:
	if not e.pressed or e.echo:return
	match e.keycode:
		KEY_ESCAPE:
			if confirming:
				confirming=false
				message=""
				refresh()
			else:leave()
		KEY_A,KEY_LEFT:turn_by(-1)
		KEY_D,KEY_RIGHT:turn_by(1)
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:show_friend(e.keycode-KEY_1)
		KEY_F,KEY_ENTER,KEY_KP_ENTER:set_look()
		KEY_S:
			if e.ctrl_pressed:
				leave()
				g.save_game()

func pose(dt:float)->void:
	if not active:return
	life+=dt
	if last_size!=g.get_viewport().get_visible_rect().size:layout()
	angle=turn_to if g.ui.motion_off else lerpf(angle,turn_to,1.-exp(-dt*11.))
	var view_angle:=0. if shop else -.67
	doll.rotation.y=angle+view_angle
	doll.position.y=.049
	doll.animate({},"smile" if message=="" else "beam",life,false)
	var cam:Camera3D=g.camera
	cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	cam.fov=36.
	cam.h_offset=.0
	cam.v_offset=.0
	var tilt:=Basis(Vector3.UP,view_angle)
	cam.position=stage.to_global(tilt*Vector3(.78,1.43,4.94 if shop else 5.06))
	cam.look_at(stage.to_global(tilt*Vector3(.79,1.12,0.)))
	if shop:lighting()
	reflection.sync(cam,shop)

func button(parent:Control,text:String,fn:Callable,on:=false,pt:=17)->Button:
	var b:Button=g.ui.button(parent,text,fn,on,pt)
	b.custom_minimum_size.y=49 if g.ui.phone else 42
	b.add_theme_font_size_override("font_size",pt+(1 if g.ui.phone else 0))
	for visual in ["normal","hover","pressed"]:
		var box:=b.get_theme_stylebox(visual).duplicate() as StyleBoxFlat
		box.set_corner_radius_all(12)
		box.content_margin_left=9.
		box.content_margin_right=9.
		b.add_theme_stylebox_override(visual,box)
	return b

func layout()->void:
	last_size=g.get_viewport().get_visible_rect().size
	var w:=442. if g.ui.phone else 418.
	page.size=Vector2(w,0.)
	var h:=maxf(520.,body.get_combined_minimum_size().y+28.)
	var ratio:=minf(1.,minf((last_size.y-52.)/h,(last_size.x*.422)/w))
	page.scale=Vector2.ONE*ratio
	page.position=Vector2(last_size.x-(w+36.)*ratio,maxf(16.,(last_size.y-h*ratio)*.5))
	turn.custom_minimum_size=Vector2(306,54)
	turn.size=turn.custom_minimum_size
	turn.scale=Vector2.ONE*ratio
	turn.position=Vector2((page.position.x-turn.size.x*ratio)*.5,last_size.y-88.*ratio)

func refresh()->void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var top:HBoxContainer=g.ui.bar(body)
	var head:Label=g.ui.label(top,PLACE[0 if shop else 1],28,"205448")
	head.add_theme_font_override("font",g.ui.bold)
	head.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var exit:Button=button(top,"接着逛店" if shop else "回到卧室",leave,false,16)
	exit.size_flags_horizontal=Control.SIZE_SHRINK_END
	var line:HBoxContainer=g.ui.bar(body)
	for i in 5:
		button(line,Cast.HEROES[i],show_friend.bind(i),who==i,16)
	var sub:Label=g.ui.label(body,Cast.HEROES[who]+"   /   "+title(look),23,"9d4041")
	sub.add_theme_font_override("font",g.ui.bold)
	var status:Label=g.ui.label(body,"零钱  ¥%d       萝卜币  %d"%[sim.bag.money,sim.days.purse.coins] if shop else "衣架上都是已经带回家的衣服",17,"486956")
	status.clip_text=true
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",6)
	body.add_child(grid)
	for j in [10,9,8,7,11,12,1,2,3,4,5,6,0]:
		if (j<7 or j==11) and not owned(j):continue
		if not shop and not owned(j):continue
		var desc:=title(j)
		if j==10:desc+="  ·  新" if not owned(j) else ""
		elif not owned(j):desc+="  ¥"+str(Winter.Ledger.PRICES[Winter.CLOTHES[j-7]])
		if sim.people[who].look==j:desc="✓ "+desc
		var item:=button(grid,desc,show_item.bind(j),look==j,16)
		item.custom_minimum_size.x=174 if not g.ui.phone else 182
		item.tooltip_text="只试穿，确定买下后才会付钱。" if not owned(j) else "衣橱里已有这一件。"
	var detail:String=TIPS[who] if look==10 else "平安夜一起拆开的那五套，大家穿去照张相吧。" if look==11 else "按住身子左右拖一拖，看看背后合不合身。"
	var label:Label=g.ui.label(body,detail if message=="" else message,17,"396456" if message=="" else "943e34")
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.y=52
	var checkout:HBoxContainer=g.ui.bar(body)
	var text:="穿上这一件" if sim.people[who].look!=look else "已经穿好啦"
	if not owned(look):
		var price:String="%d 枚萝卜币"%sim.days.purse.PRICE if look==10 else "¥ "+str(Winter.Ledger.PRICES[Winter.CLOTHES[look-7]])
		text=("确认买下    " if confirming else "买下这件    ")+price
		if look==10 and not sim.days.purse.unlocked:text="圣诞午饭后开放购买"
	if confirming:button(checkout,"再看看",show_item.bind(look,false),false,17)
	var c:=button(checkout,text,set_look,true,19)
	c.custom_minimum_size.y=55
	c.disabled=owned(look) and sim.people[who].look==look
	layout()
