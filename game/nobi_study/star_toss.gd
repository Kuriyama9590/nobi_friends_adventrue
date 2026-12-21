extends Node3D
## 小金星在两人手心之间往返。整条轨迹由片段时间求得，拖到任何一帧都可复现。
const Play = preload("res://nobi_study/play_moves.gd")
var sparkles:Array[MeshInstance3D] = []

func _ready() -> void:
	var star := MeshInstance3D.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := []
	for j in 10:
		var a := PI*0.5+TAU*j/10.0
		points.append(Vector3(cos(a),sin(a),0)*(1.0 if j%2==0 else 0.52))
	for j in 10:
		var a:Vector3 = points[j]
		var b:Vector3 = points[(j+1)%10]
		var raised_a := a*0.83+Vector3.BACK*0.18
		var raised_b := b*0.83+Vector3.BACK*0.18
		_face(surface,Vector3.BACK*0.40,raised_a,raised_b,"ffe779" if j%2==0 else "ffbf36")
		_face(surface,a,b,raised_a,"fff3a3")
		_face(surface,b,raised_b,raised_a,"ffd65a")
		_face(surface,Vector3.FORWARD*0.36,b,a,"e98b21" if j%2==0 else "ffc63e")
	star.mesh = surface.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	star.material_override = mat
	add_child(star)
	var bead := SphereMesh.new()
	bead.height = 2.0
	bead.radius = 1.0
	var gleam := StandardMaterial3D.new()
	gleam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gleam.albedo_color = Color("fff3a9")
	for j in 8:
		var ray := MeshInstance3D.new()
		ray.mesh = bead
		ray.material_override = gleam
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ray)
		sparkles.append(ray)

func _face(surface:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,tint:String) -> void:
	surface.set_color(Color(tint))
	for p in [a,b,c]: surface.add_vertex(p)

static func hands(actor:Node3D) -> Vector3:
	var center:Vector3 = (actor.parts.left_hand.global_position+actor.parts.right_hand.global_position)*0.5
	return center+actor.global_basis*Vector3(0.0,2.0,13.0)

func place(a:Node3D,b:Node3D,t:float,orbit:Basis,unit:float) -> void:
	var out:Vector2 = Play.FLIGHTS[0]
	var back:Vector2 = Play.FLIGHTS[1]
	var u := clampf((t-out.x)/(out.y-out.x),0.0,1.0)
	var v := clampf((t-back.x)/(back.y-back.x),0.0,1.0)
	var mix := u-v
	var arc := 4.0*mix*(1.0-mix)
	# 先向镜头一侧离手，再升高越过两人的脸颊。
	global_position = hands(a).lerp(hands(b),mix)+orbit*Vector3(0,169.0*arc,102.0*sin(PI*arc*0.5))*unit
	var turn := TAU*(u+v)+0.11*sin(TAU*t/Play.PASS)
	basis = orbit*Basis(Vector3.BACK,turn)*Basis(Vector3.UP,0.6*sin(PI*mix))
	scale = Vector3.ONE*unit*16.5
	var flash := Play.pulse(t,out.y,0.3)+Play.pulse(t,back.y,0.3)
	for j in sparkles.size():
		var ray := sparkles[j]
		var angle := TAU*j/sparkles.size()+0.35*turn
		var power := clampf(arc*0.7+flash,0.0,1.0)
		ray.visible = power>0.01
		if not ray.visible: continue
		ray.position = Vector3(cos(angle),sin(angle),0.18)*(1.12+0.42*power)
		ray.rotation.z = angle
		ray.scale = Vector3(0.20 if j%2==0 else 0.11,0.052,0.052)*power
