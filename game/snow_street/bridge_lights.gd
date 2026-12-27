extends Node3D
## 花栗鼠的雪灯。按委托结算亮起，同一段栏杆只挂一次。
const RAIL:=21.385
var silk:=StandardMaterial3D.new()
var loops:=[]
var lit:=false

const Library=preload("res://snow_street/winter_library.gd")
const Parts=preload("res://snow_street/library/street_parts.res")

func setup():
	silk.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	silk.albedo_color=Color("dd763c")
	var inks:={}
	for j in 3:
		var chain:=Library.colored(Parts,"桥头雪灯垂绳",inks)
		chain.name="Cable%d"%j
		add_child(chain)
		chain.position=Vector3(80.5+j*3,1.37,RAIL)
		for k in 3:
			var anchor:Node3D=chain.get_node("Socket%d"%k)
			anchor.add_child(Library.colored(Parts,"桥头雪灯",inks,{"Silk":silk}))
			loops.append(anchor)
	hide()

func paint(sim,zone:int):
	if zone!=0:
		hide()
		return
	var progress:=1. if sim.done.get("bridge_lights",false) else 0.
	if progress==0.:
		for a in sim.people:
			if "桥头挂雪灯" in a.busy and a.tasks.size():
				progress=smoothstep(.31,.82,1.-a.remaining/maxf(.01,a.tasks[0].duration))
	visible=progress>0.
	if not visible:return
	for j in 3:get_child(j).visible=progress>float(j)/3.
	var night:bool=sim.minutes>=1140. or sim.minutes<360.
	if lit!=night:
		lit=night
		silk.albedo_color=Color(1.87,.83,.34) if lit else Color("dd763c")
	for j in loops.size():
		loops[j].visible=progress>float(j)/9.
		loops[j].rotation.z=.053*sin(sim.time*2.34+j*.94)+.023*sin(sim.time*3.13+j)
