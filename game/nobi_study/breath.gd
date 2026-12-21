extends Node3D
## 冷空气中的白气。按时间采样，暂停、拖动时间条和换角色时不留粒子。
var puffs:Array[MeshInstance3D] = []

func _ready() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color("fffcf0")
	for j in 5:
		var puff := MeshInstance3D.new()
		puff.mesh = mesh
		puff.material_override = mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(puff)
		puffs.append(puff)

func breathe(actor:Node3D,t:float,sneeze:bool) -> void:
	var fruit:bool = actor.hero=="Yesbi"
	var face:Node3D = actor.root_joint if fruit else actor.parts.head
	global_transform = actor.global_transform
	var mouth:Vector3 = face.position+face.basis*Vector3(0,-28.0,61.0 if fruit else 84.0)
	var start := 1.71 if sneeze else 2.62
	var speed := 0.55 if sneeze else 0.95
	for j in puffs.size():
		var p := puffs[j]
		var u := (t-start-j*(0.025 if sneeze else 0.07))/speed
		p.visible = u>0 and u<1
		if not p.visible: continue
		var spread := float(j-2)
		var drift := Vector3(spread*18.0,-32.0+spread*spread*5.0,82.0) if sneeze else Vector3(32.0+spread*9.0,48.0+spread*6.0,40.0)
		p.position = mouth+drift*u
		p.scale = Vector3.ONE*(3.0+u*(22.0-absf(spread)*3.0))
		p.transparency = 1.0-0.43*sin(PI*u)*(1.0-u)
