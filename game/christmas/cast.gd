extends Node3D

## 沿用磨坊镇的立体舞台与分层骨架。帽子跟随头骨，脚下圆影留在地面。
const Group = preload("res://mill_3d/friends.gd")
const Actor = preload("res://actor/actor.gd")
const RATIO = [1.,1.,1.,.75,.58]
var actors: Array[Actor] = []
var sprites: Array[Sprite3D] = []
var hats: Array[Node2D] = []
var shades: Array[MeshInstance3D] = []
var reflection: Sprite3D

func _ready() -> void:
	var template := Group.new()
	var shadow := template._shadow_mesh()
	template.free()
	for i in 5:
		var viewport := SubViewport.new()
		viewport.size = Group.CANVAS
		viewport.disable_3d = true
		viewport.transparent_bg = true
		viewport.msaa_2d = Viewport.MSAA_2X
		add_child(viewport)
		var friend: Actor = Group.Friend.instantiate()
		friend.set_hero(Actor.HEROES[i])
		friend.position = Group.FOOT
		viewport.add_child(friend)
		actors.append(friend)
		var hat := Node2D.new()
		hat.z_index = 15
		friend.crown.add_child(hat)
		hat.draw.connect(_santa.bind(hat,i))
		hats.append(hat)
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
	hat.draw_colored_polygon(edge,Color("dd3943"))
	hat.draw_polyline(edge,ink,5,true)
	for j in 2:
		var tint := ink if j==0 else fur
		hat.draw_line(Vector2(-55,-5),Vector2(51,0),tint,29-9*j,true)
		for p in [Vector2(-55,-5),Vector2(51,0),Vector2(66,-36)]:
			hat.draw_circle(p,14.5-4.5*j,tint,true,-1,true)

func pose(i: int, pos: Vector3, angle: float, clip: String, phase: float, look: Vector2, clothes: int) -> void:
	var actor := actors[i]
	actor.sample(clip,phase,false,bool(clothes&2),false,look)
	hats[i].visible = bool(clothes&1)
	actor.prop.visible = false
	sprites[i].position = pos
	sprites[i].rotation.x = -angle
	shades[i].position = pos+Vector3.UP*.005
	shades[i].visible = pos.y<.1
