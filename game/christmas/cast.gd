extends Node3D

## 沿用磨坊镇的立体舞台与分层骨架。帽子跟随头骨，脚下圆影留在地面。
const Group = preload("res://mill_3d/friends.gd")
const Actor = preload("res://actor/actor.gd")
const RATIO = [1.,1.,1.,.75,.58]
const Tailor = preload("res://christmas/tailor.gd")
var clothes_layers := []
var actors: Array[Actor] = []
var sprites: Array[Sprite3D] = []
var colors := [0,0,0,0,0]
var hats: Array[Node2D] = []
var shades: Array[MeshInstance3D] = []
var reflection: Sprite3D

func _ready() -> void:
	var template := Group.new()
	var shadow := template._shadow_mesh()
	template.free()
	for i in 5:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(392,384)
		viewport.disable_3d = true
		viewport.transparent_bg = true
		viewport.msaa_2d = Viewport.MSAA_DISABLED if OS.has_feature("mobile") else Viewport.MSAA_2X
		add_child(viewport)
		var friend: Actor = Group.Friend.instantiate()
		friend.set_hero(Actor.HEROES[i])
		friend.position = Vector2(viewport.size.x/2.,Group.FOOT.y)
		viewport.add_child(friend)
		actors.append(friend)
		var hat := Node2D.new()
		hat.z_index = 15
		friend.crown.add_child(hat)
		hat.draw.connect(_santa.bind(hat,i))
		hats.append(hat)
		var layers := []
		for k in 4:
			var layer := Tailor.new()
			layer.slot = k
			layer.z_index = [15,7,5 if i==4 else 2,16][k]
			layer.hide()
			[friend.crown,friend.neck,friend.body,friend.head][k].add_child(layer)
			if k==0:
				layer.position = Vector2(-21,-7) if i==4 else Vector2(0,-5)
				layer.scale = Vector2.ONE*(.68 if i==4 else .9)
			if k==2 and i==4:
				layer.scale = Vector2(.78,.66)
				layer.position.y = 11
			if k==3:
				layer.position = Vector2(54,-33) if i==4 else Vector2(61,-46)
			layers.append(layer)
		clothes_layers.append(layers)
		var card := Sprite3D.new()
		card.texture = viewport.get_texture()
		card.offset.y = Group.FOOT.y-Group.CANVAS.y*.5
		card.pixel_size = .8/211.*RATIO[i]
		card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(card)
		sprites.append(card)
		var shade := MeshInstance3D.new()
		shade.mesh = shadow
		shade.scale = Vector3.ONE*(.61*RATIO[i])
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shade)
		shades.append(shade)
	reflection = Sprite3D.new()
	reflection.pixel_size = .0028
	reflection.position = Vector3(.54,.92,4.958)
	reflection.rotation.y = .838
	reflection.flip_h = true
	reflection.modulate = Color(.79,.93,.99,.83)
	reflection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(reflection)
	reflection.hide()

func _santa(hat: Node2D, i: int) -> void:
	var ink := Color("623735")
	var fur := Color("fff7df")
	hat.position = Vector2(9,-3) if i!=4 else Vector2(-24,-4)
	hat.scale = Vector2.ONE*(.72 if i==4 else .88)
	var edge := PackedVector2Array([Vector2(-57,-7),Vector2(-37,-52),Vector2(-10,-76),
		Vector2(20,-71),Vector2(66,-36),Vector2(25,-40),Vector2(52,0),Vector2(-57,-7)])
	hat.draw_colored_polygon(edge,Color(Tailor.SWATCH[colors[i]][0]))
	hat.draw_polyline(edge,ink,5,true)
	for j in 2:
		var tint := ink if j==0 else fur
		hat.draw_line(Vector2(-55,-5),Vector2(51,0),tint,29-9*j,true)
		for p in [Vector2(-55,-5),Vector2(51,0),Vector2(66,-36)]:
			hat.draw_circle(p,14.5-4.5*j,tint,true,-1,true)

func pose(i: int, pos: Vector3, angle: float, clip: String, phase: float, look: Vector2, clothes: Array, dye:=0, accents: Array = [-1,-1,-1,-1]) -> void:
	var actor := actors[i]
	var cap: int = dye if accents[0]<0 else accents[0]
	var scarf: int = dye if accents[1]<0 else accents[1]
	actor.sample(clip,phase,false,clothes[1]==1 and scarf==0,false,look)
	if colors[i]!=cap:
		colors[i] = cap
		hats[i].queue_redraw()
	hats[i].visible = clothes[0]==1
	for slot in 4:
		var layer: Tailor = clothes_layers[i][slot]
		layer.fit(0 if (slot==0 or (slot==1 and scarf==0)) and clothes[slot]==1 else clothes[slot],look.y<0,dye if accents[slot]<0 else accents[slot])
		if slot==2: layer.scale.x = (.78 if i==4 else 1.)*(.85 if look.x else 1.)
	actor.prop.visible = false
	# 正交相机方向上前移，抵消向后倾的卡片上缘，地面投影和脚底保持不变。
	sprites[i].position = pos+Vector3(0,sin(angle),cos(angle))*clampf((angle-.38)*1.15,0.,.38)
	sprites[i].rotation.x = -angle
	shades[i].position = pos+Vector3.UP*.005
	shades[i].visible = pos.y<.1
