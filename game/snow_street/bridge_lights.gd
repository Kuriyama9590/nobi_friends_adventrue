extends Node3D
## 花栗鼠的雪灯。按委托结算亮起，同一段栏杆只挂一次。
const RAIL:=21.385
var silk:=StandardMaterial3D.new()
var loops:=[]
var lit:=false

func setup(kit):
	silk.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	silk.albedo_color=Color("dd763c")
	for j in 3:
		var chain:=Node3D.new()
		add_child(chain)
		chain.position=Vector3(80.5+j*3,1.37,RAIL)
		for k in 8:
			var x:=k*.375
			var a:=Vector3(x,-.195*sin(x*PI/3.),0)
			var b:=Vector3(x+.375,-.195*sin((x+.375)*PI/3.),0)
			kit.branch(chain,a,b,.014,"275246")
		for k in 3:
			var x:=.54+k*.96
			var lamp:=Node3D.new()
			chain.add_child(lamp)
			loops.append(lamp)
			lamp.position=Vector3(x,-.195*sin(x*PI/3.),0)
			kit.branch(lamp,Vector3.ZERO,Vector3.DOWN*.157,.013,"785021")
			var bulb:MeshInstance3D=kit.part(lamp,kit.sphere,Vector3.DOWN*.31,Vector3(.343,.397,.343),"ffba46")
			bulb.material_override=silk
			for h in [.135,.485]:
				kit.disk(lamp,Vector3.DOWN*h,.104,.063,"214e49")
				kit.hoop(lamp,Vector3.DOWN*h,.105,.008,"ffcd81")
			for h in [-.112,0.,.112]:
				kit.hoop(lamp,Vector3.DOWN*(.31+h),.173 if h==0. else .142,.006,"bd4d31")
			for side in [-1,1]:
				var center:=Vector3(0,-.31,side*.176)
				for arm in 6:
					var a:=arm*TAU/6.
					var b:=center+Vector3(cos(a),sin(a),0)*.078
					kit.branch(lamp,center,b,.008,"ffefbf")
					kit.bead(lamp,b,.024,"fff8cc")
			kit.disk(lamp,Vector3.DOWN*.594,.031,.155,"c63136",.58)
			kit.bead(lamp,Vector3.DOWN*.537,.068,"f3c14a")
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
