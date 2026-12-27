extends RefCounted
## 重看也用同一张通铺和原角色模型，避免移动正在外头散步的队伍。
const Cast=preload("res://nobi_study/friend_models.gd")
const Bed=preload("res://snow_street/bed_frame.gd")
const Gift=preload("res://snow_street/sleigh_box.gd")
const SILL=preload("res://snow_street/sleigh_dawn.gd").SILL
# 深夜窗边 / RightMitten 局部坐标。袖根必须在普通和减动镜头的上边缘之外。
const SLEEVE_ROOT:=Vector3(.98,1.94,-1.51)
var stage:Node3D
var cast:Array[Node3D]=[]
var present:Gift
var mitten:Node3D
var shade:Node3D

var powder:Node3D

var pane:Node3D

func build(root:Node3D,game,mats:Dictionary)->void:
	stage=Gift.at(root,"Upstairs")
	Bed.build(stage)
	var linen:=game.art.rooms.get_node("Sleeping").duplicate(0) as Node3D
	stage.add_child(linen)
	linen.show()
	for i in 5:
		var m:=Cast.make(i)
		stage.add_child(m)
		m.scale=Vector3.ONE*Cast.HOME_UNIT*Cast.RATIO[i]
		m.animate({},"sleep",0.,false)
		if m.surface:m.surface.set_shader_parameter("environment_tint",Vector3(.934,.846,.88))
		cast.append(m)
	Gift.attach(stage,"深夜窗边",mats)
	pane=stage.get_node("Pane")
	powder=stage.get_node("Hoofprint")
	shade=stage.get_node("ParcelShadow")
	mitten=stage.get_node("RightMitten")
	present=Gift.new()
	stage.add_child(present)
	present.build(true,mats)
	present.show_box(0.,0.,0.)
	present.rotation.y=-.24
	present.scale=Vector3.ONE*.84

func pose(t:float,soft:bool)->void:
	var opening:=smoothstep(21.55,22.74,t)*(1.-smoothstep(27.,28.46,t))
	pane.position.y=5.29+1.13*opening
	powder.visible=t>19.16
	for i in 5:
		var k:float=Cast.RATIO[i]
		var m=cast[i]
		var breath:=0. if soft else sin(t*1.94+i*.977)
		var twitch:=sin((t-20.82)*11.)*smoothstep(20.82,20.98,t)*(1.-smoothstep(21.09,21.53,t)) if i==2 and not soft else 0.
		m.position=Vector3(3.+i*1.5,4.66+.17*k+.014*breath,1.948+.762*k)
		m.rotation=Vector3(-1.41,.04*sin(i*2.7),twitch*.073)
		if i==2:
			m.animate({},"sleep",t,false)
			var hinge:Vector3=m.Shapes.EAR_HINGE
			var rot:=Basis(Vector3.RIGHT,-.193*twitch)*Basis(Vector3.BACK,.097*twitch)
			for mat in [m.surface,m.outline]:
				mat.set_shader_parameter("ear_motion",Transform3D(rot,hinge-rot*hinge))
	present.visible=t>=22.35
	mitten.visible=t>=22.35 and t<26.98
	shade.visible=present.visible
	if not present.visible:return
	var set_down:=smoothstep(22.791,24.602,t)
	var tuck:=smoothstep(23.69,24.58,t)
	var wave:=0. if soft else sin((t-24.59)*13.)*exp(-maxf(.0,t-24.59)*4.)*smoothstep(24.59,24.71,t)
	var lift:=smoothstep(24.961,26.9,t)
	present.position=SILL+Vector3(.149*(1.-set_down),.333*(1.-set_down),-.58*(1.-set_down))
	present.rotation.z=.089*(1.-tuck)*sin(t*4.1)
	present.bow.rotation.z=.172*wave
	mitten.position=present.to_global(Vector3(.013,.537,-.013))+Vector3(.316*lift,.286*lift+.062*sin(PI*lift),-.875*lift)
	mitten.rotation.z=present.rotation.z+.144*lift
	shade.scale=Vector3.ONE*maxf(.001,tuck)
	shade.rotation.y=present.rotation.y
