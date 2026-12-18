extends Node3D
## 池心原点与水面齐平，五只铜嘴和水柱共用同一朝向。
const Kit=preload("res://mill_3d/kit.gd")
const BRASS:=Color("dd9f4c")
const COPPER:=Color("347772")
const STONE:=Color("c3ad8e")
const TRIM:=Color("f6dfb7")
const UP:=Vector3.UP
var jets:=preload("res://mill_hills/fountain_flow.gd").new()
var water:=ShaderMaterial.new()

func build() -> void:
	var k=Kit.new()
	k.cylinder(-UP*1.16,-UP*.035,3.87,STONE,40)
	k.cylinder(-UP*.46,-UP*.36,3.89,TRIM,40)
	k.cylinder(-UP*.26,-UP*.113,3.88,COPPER,40)
	# 略带倒角的压顶石，接缝收到铜包边以内。
	for i in 40:
		var a:=Vector3.FORWARD.rotated(UP,TAU*(i+.016)/40.)
		var b:=Vector3.FORWARD.rotated(UP,TAU*(i+.984)/40.)
		var stone:=TRIM.darkened(.041*((i*7)%4))
		k.quad(a*3.89-UP*.11,b*3.89-UP*.11,b*3.89+UP*.15,a*3.89+UP*.15,STONE)
		k.quad(a*3.89+UP*.15,b*3.89+UP*.15,b*3.83+UP*.22,a*3.83+UP*.22,stone)
		k.quad(a*3.83+UP*.22,b*3.83+UP*.22,b*3.5+UP*.22,a*3.5+UP*.22,stone)
		k.quad(a*3.5+UP*.22,b*3.5+UP*.22,b*3.5-UP*.08,a*3.5-UP*.08,STONE)
		if i%4==0:
			var at:=a*3.897-UP*.185
			k.cylinder(at-a*.062,at+a*.033,.102,BRASS,8)
	k.cylinder(-UP*.04,UP*.24,.93,STONE,20,.74)
	k.cylinder(UP*.24,UP*.315,.8,TRIM,20)
	k.cylinder(UP*.315,UP*.91,.54,COPPER,10,.34)
	k.cylinder(UP*.91,UP*1.05,.39,BRASS,10,.55)
	k.cylinder(UP*1.05,UP*1.39,.46,TRIM,10,.38)
	k.cylinder(UP*1.39,UP*1.52,.55,COPPER,10,.44)
	k.ball(UP*1.59,Vector3(.23,.32,.23),BRASS,12)
	for j in 5:
		var v:=Vector3.FORWARD.rotated(UP,TAU*j/5)
		var nozzle:=v*.46+UP*1.2
		k.cylinder(nozzle-v*.11,nozzle,.173,COPPER,10,.138)
		k.cylinder(nozzle-v*.013,nozzle+v*.04,.146,BRASS,10)
		k.cylinder(nozzle+v*.04,nozzle+v*.044,.089,Color("2b4a48"),10)
	k.bake(self).name="Coping"
	var pool:=Kit.new()
	for i in 48:
		pool.tri(Vector3.ZERO,Vector3.FORWARD.rotated(UP,i*TAU/48.)*3.54,Vector3.FORWARD.rotated(UP,(i+1)*TAU/48.)*3.54,Color.WHITE)
	water.shader=preload("res://mill_hills/basin.gdshader")
	pool.bake(self).material_override=water
	add_child(jets)
	jets.build()
