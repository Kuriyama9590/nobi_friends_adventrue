extends "res://mill_3d/friends.gd"

## 只投影原队伍的脚步，不在三维里另算一条跟随轨迹。
const Citizen=preload("res://mill_3d/town/landscape_neighbor.gd")
const Clothes=preload("res://old_boat/trail_outfit.gd")
const Plan=preload("res://mill_3d/town/plan.gd")
var _scarf: Array[Node2D]=[]
var guests: Dictionary={}
var soles:=PackedVector3Array()
var _last_steps:=PackedFloat32Array()
var _stool:=Vector3(97.45,.83,67)
var _lamp:Node3D
var host:Sprite3D
var _host_art:Citizen


func setup(people:Node2D) -> void:
	build(true)
	_last_steps.resize(5)
	for i in 5:
		var scarf:=Clothes.Kerchief.new()
		_actors[i].neck.add_child(scarf)
		scarf.setup(i,Vector2.ZERO)
		_scarf.append(scarf)
	for citizen in people.get_children():
		_guest(citizen)
	var resident:=Citizen.new()
	resident.name="Visitor"
	resident.scale=Vector2.ONE*.86
	_guest(resident)
	host=guests["Visitor"][0]
	_host_art=guests["Visitor"][1]
	guests.erase("Visitor")
	resident.free()
	var k=preload("res://mill_3d/kit.gd").new()
	k.cylinder(Vector3.ZERO,Vector3.DOWN*.28,.12,Color("ffdf78"))
	for h in [0.,-.28]: k.cylinder(Vector3.UP*h,Vector3.UP*(h-.04),.134,Color("8d4d32"))
	_lamp=k.bake(self)


func _guest(source:Citizen) -> void:
	var card:=Sprite3D.new()
	card.name=source.name
	add_child(card)
	var board:=SubViewport.new()
	board.size=Vector2i(160,224)
	board.disable_3d=true
	board.transparent_bg=true
	board.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	card.add_child(board)
	var actor:=Citizen.new()
	actor.index=source.index
	actor.modulate=source.modulate
	actor.scale=Vector2.ONE*2.
	actor.position=Vector2(80,203)
	board.add_child(actor)
	card.texture=board.get_texture()
	card.offset.y=91
	card.pixel_size=.0096*source.scale.y
	card.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	card.alpha_cut=SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	guests[source.name]=[card,actor]


static func world(p:Vector2) -> Vector3:
	return Vector3(p.x/Plan.M,.033,p.y/Plan.M)


static func _turn(axis:Vector2,yaw:float) -> Vector2:
	var sector:=roundf(axis.rotated(yaw).angle()/(PI*.25))
	return Vector2.from_angle(sector*PI*.25).round()


func sync(town,dt:float,yaw:float,pitch:float,light:Vector3) -> void:
	face_view(yaw,pitch,light)
	var party=town.party
	var peeps:Dictionary=town.land.neighbors()
	host.hide()
	if town.active and (town.location=="04" or town.location.begins_with("H")):
		var clerk: bool=town.location=="04"
		var present: bool=clerk or (not town.flags.get("away",false) and (town.active.stage>0 or town.active.done))
		var detail:=smoothstep(.14,.91,town.focus_move.phase)
		var fraction:=smoothstep(.16,.65,town.active.age)*smoothstep(.27,.72,detail)
		if present and fraction>.69 and town.focus_move.phase>.5:
			host.show()
			var style:=7 if clerk else int(town.location.substr(1))-1
			if _host_art.index!=style:
				_host_art.index=style
				_host_art._body.queue_redraw()
			_host_art.pose(town.elapsed,false,Vector2.DOWN)
			host.position=town.village.get_node(town.location+"/门轴").global_position+Vector3(0,.33,.54)
			host.rotation=Vector3(-pitch,yaw,0.)
			host.modulate.a=smoothstep(.69,.95,fraction)
	for id in guests:
		var card:Sprite3D=guests[id][0]
		card.visible=peeps.has(id)
		if not card.visible: continue
		var citizen:Citizen=peeps[id].actor
		var actor:Citizen=guests[id][1]
		var p:=world(citizen.position)
		var dir:=p-card.position
		card.position=p
		card.rotation=Vector3(-pitch,yaw,0.)
		card.modulate=Color.WHITE.lerp(Color("9cabc9"),town.clock.darkness*.65)
		var walking:bool=peeps[id].get("walking",false)
		var axis:=Vector2(dir.x,dir.z).normalized() if walking else Vector2(signf(citizen.scale.x),1)
		actor.pose(town.elapsed,walking,axis.rotated(yaw))
	soles.clear()
	for i in 5:
		var foot:=_feet[i]
		var src:Actor=party.actors[i]
		var actor:=_actors[i]
		var raw:=world(src.position)
		if Rect2(95,65.16,4.5,3.7).has_point(Vector2(raw.x,raw.z)): raw.y=.085
		foot.position=raw
		var face:=_turn(src.facing,yaw)
		var stride:bool=not is_equal_approx(party.steps[i],_last_steps[i])
		_last_steps[i]=party.steps[i]
		if stride:
			actor.sample("run" if town._keys.has(KEY_SHIFT) else "walk",party.steps[i],false,false,false,face)
		else:
			actor.sample("idle",fposmod(party.elapsed*.49+i*.13,1.),false,false,false,face)
		if i==0 and town.location=="21" and town.active:
			_fish(town,actor,foot)
		if town.location=="Y4" and town.active and town.active.done and town.focus_move.phase>.4:
			foot.position=foot.position.lerp(Vector3(155.12+i*.75,.54,103.9),smoothstep(.4,.98,town.focus_move.phase))
			actor.sample("idle",i*.13,false,false,false,Vector2.DOWN)
		_scarf[i].visible=town.outfit.worn
		if town.outfit.worn: _scarf[i].advance(actor,src.position,dt,town.elapsed,false)
		_coats[i].set_shader_parameter("head",actor.head.global_position)
		_coats[i].set_shader_parameter("belly",actor.body.global_position)
		soles.append(foot.position)
	leader=soles[0]
	_lamp.visible=party.light_at.is_finite()
	if _lamp.visible: _lamp.position=leader+Vector3(0,.61,.48)+Vector3.RIGHT*.35


func _fish(town,actor:Actor,foot:Node3D) -> void:
	var seat=town.fishing
	if seat.time<=0.: return
	if seat.time<seat.walk:
		actor.sample("walk",fposmod(seat.time*2.48,1.),false,false,false,town.party.leader.facing)
		return
	var jump:=clampf((seat.time-seat.walk)/seat.JUMP,0,1)
	var air:=clampf((jump-.22)/.57,0.,1.)
	foot.position=world(seat.approach).lerp(_stool,air)+Vector3.UP*(1.44*air*(1.-air))
	if jump<1:
		actor.sample("jump",jump,false,false,false,town.party.leader.facing)
		return
	actor.sample("idle",fposmod(seat.time*.55,1.),false,false,false,Vector2(1,1))
	var original:Actor=town.party.leader
	actor.body.transform=original.body.transform
	actor.head.transform=original.head.transform
	for part in ["LeftHand","RightHand","Tail","LeftFoot","RightFoot"]:
		actor.body.get_node(part).transform=original.body.get_node(part).transform
	var mode:String=town.active.scene.mode
	if mode in ["bite","fish","weed"]:
		actor.head.get_node("Face").set_cel("wow" if mode=="bite" else "beam" if mode=="fish" else "doubt")
