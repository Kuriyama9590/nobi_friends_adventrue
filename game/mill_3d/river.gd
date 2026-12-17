extends Node3D

## 水面独立于河床。透过近岸浅水可见碎石和水草，轮下留出叶片经过的深槽。
const Kit = preload("res://mill_3d/kit.gd")
const QUARTZ := [Color("9ba992"),Color("779992"),Color("b1b78d"),Color("7c9793"),Color("628881")]
var _rng := RandomNumberGenerator.new()


func build() -> void:
	_rng.seed = 38731
	var bottom := Kit.new()
	bottom.box(Vector3(9.,-1.18,0.),Vector3(3.54,.16,76.),Color("447b7c"))
	for side: float in [-1.,1.]:
		_shoal(bottom,side)
	bottom.bake(self).name = "水下石滩"
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.54,76.)
	var water := MeshInstance3D.new()
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://mill_3d/river.gdshader")
	finish.render_priority = -2
	water.name = "南流水渠"
	water.mesh = plane
	water.material_override = finish
	water.position = Vector3(9.,-.32,0.)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _shoal(k: Kit,side: float) -> void:
	var bank := Vector3(9.+side*1.75,-.37,0.)
	var shore := Vector3.BACK*(side*38.)
	# 西岸坡更陡，最近岸的叶尖离斜坡仍有两寸间隙。
	var width := .56 if side<0. else .91
	var deep := Vector3(-side*width,-.73,0.)
	k.box(bank+Vector3(side*.055,-.335,0.),Vector3(.11,.80,76.),Color("667a66"))
	k.quad(bank-shore,bank+shore,bank+deep+shore,bank+deep-shore,Color("769989"))
	for i in 275:
		var z := _rng.randf_range(-20.,20.)
		var dist := _rng.randf_range(.075,width)
		# 轴心投影下方的近岸石头不能突过槽底进入斗板。
		if side<0. and absf(z-2.)<1.55: continue
		var root := bank+deep*(dist/width)+Vector3.BACK*z
		var r := _rng.randf_range(.045,.202)
		k.ball(root,Vector3(r,.64*r,r*_rng.randf_range(.73,1.47)),QUARTZ[i%QUARTZ.size()],6)
		if dist>.44 or i%7!=0: continue
		# 长叶从石缝里伸向下游，浅滩偶尔露出叶梢。
		for j in 7:
			var lean := Vector3(_rng.randf_range(-.14,.14),_rng.randf_range(.17,.42),
				_rng.randf_range(.13,.47))
			var fold := root+lean*Vector3(.53,.7,.26)
			var blade := Vector3(.025,0.,.012)
			var hue := Color("458366").lerp(Color("b2c86b"),_rng.randf())
			k.quad(root-blade,fold-blade,fold+blade,root+blade,hue.darkened(.15))
			k.tri(fold-blade,root+lean,fold+blade,hue)
