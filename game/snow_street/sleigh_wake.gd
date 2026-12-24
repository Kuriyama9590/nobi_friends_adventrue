extends MeshInstance3D
## 两条滑轨各自留下一道逐渐散开的余辉。顶点按过去的飞行位置排布，跟着场景深度遮挡。
const Flight=preload("res://snow_street/sleigh_flight.gd")
const STEPS:=54
const HISTORY:=2.94
var strip:=ImmediateMesh.new()
var gold:=ShaderMaterial.new()

func _init()->void:
	name="RunnerTrails"
	mesh=strip
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gold.shader=preload("res://snow_street/sleigh_wake.gdshader")
	gold.render_priority=-1

static func showing(t:float)->bool:
	return (t>=7.14 and t<10.48) or (t>=Flight.DROP and t<19.7) or (t>=Flight.ROOFTOP and t<Flight.HOME)

static func intensity(t:float)->float:
	return 1.-smoothstep(Flight.RUNNERS-.37,Flight.RUNNERS+.04,t)+smoothstep(Flight.LIFT,Flight.LIFT+.52,t)

static func path(t:float,age:float,side:float,still:bool)->Vector3:
	var p:=Flight.wake_point(t-age,side,still)
	var spread:=age/HISTORY
	# 星屑脱离滑轨后才向外、向下散开。
	p.y+=side*.114*sin(age*2.84-t*1.03)*sin(PI*spread)-.49*spread*spread
	p.z+=side*.36*spread
	return p

func pose(t:float,camera:Camera3D,still:bool)->void:
	visible=showing(t)
	if not visible:return
	strip.clear_surfaces()
	gold.set_shader_parameter("clock_s",t)
	for side:float in [-1.,1.]:
		strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,gold)
		var prev:=path(t,0.,side,still)
		for i in STEPS+1:
			var f:=float(i)/STEPS
			var age:=f*HISTORY
			var p:=path(t,age,side,still)
			var velocity:=path(t,age+.031,side,still)-prev
			var h:=velocity.cross(camera.global_position-p).normalized()
			if h.length_squared()<.1:h=Vector3.UP
			var up:=h*(.236+.493*f)
			var strength:=intensity(t-age)*(1.-smoothstep(Flight.RUNNERS,Flight.RUNNERS+.76,t) if t<Flight.LIFT else 1.)
			strip.surface_set_color(Color(1.,1.,1. if side>0. else 0.,strength))
			strip.surface_set_uv(Vector2(f,1.))
			strip.surface_add_vertex(p+up)
			strip.surface_set_uv(Vector2(f,-1.))
			strip.surface_add_vertex(p-up)
			prev=p
		strip.surface_end()
