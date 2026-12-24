extends RefCounted
## 头部、肩、腕和两脚都是原场景节点。保留街区路径和移动速度，按物种调整关节间的相位差。
const CONTACT=preload("res://snow_street/neighbor_contact.gdshader")
# 一圈步频倍率、前后半步、抬高、肩摆、左右重心、尾巴幅度。长度按体型换算。
const WALK:=[
	[1.18,.194,.076,.313,.022,.105], [1.03,.222,.093,.287,.031,.174],
	[1.07,.227,.091,.35,.028,.287], [1.32,.204,.075,.242,.069,.094],
	[1.12,.216,.086,.341,.029,.32], [1.02,.232,.11,.315,.031,.21]]

static func contact(body:Node3D,k:float)->void:
	var shadow:=body.get_node("Shade")
	for old in shadow.get_children():old.hide()
	var material:=ShaderMaterial.new()
	material.shader=CONTACT
	material.render_priority=4 # 在全屏调色后叠接触阴影，保留深度测试。
	var plane:=PlaneMesh.new()
	plane.size=Vector2(2.,1.55)*k
	var film:=MeshInstance3D.new()
	film.name="Contact"
	film.mesh=plane
	film.material_override=material
	film.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	film.position.y=.045
	shadow.add_child(film)

static func pivot(bone:Node3D,p:Vector3,rot:Basis,shift:Vector3)->void:
	bone.transform=Transform3D(rot,p-rot*p+shift)

static func apply(body:Node3D,phase:float,pace:float,clock:float,look:float,calm:bool)->void:
	var kind:int=body.get_meta(&"winter_kind")
	var k:float=body.get_meta(&"winter_unit")
	var profile:Array=WALK[kind-6]
	var t:float=phase*profile[0]
	var sway:=0. if calm else 1.
	var push:=sin(t)*pace
	var beat:=cos(t)
	var rock:float=profile[4]*beat*pace*sway
	var rise:float=(profile[2]*.285*push*push+.0048*sin(2.62*clock+kind))*sway
	var float_at:=Vector3(rock,rise,0.)*k
	var yaw:float=look+(.056*sin(1.51*clock+kind)+.024*push)*sway
	var head:Node3D=body.get_node("Head")
	var ratio:=Vector3(.956,1.,.956) if kind==9 else Vector3.ONE
	var rest:=Vector3.UP*.032
	var tilt:=Basis.from_euler(Vector3(.013*push*sway,yaw,-.49*rock))
	pivot(head,rest+Vector3(0,1.095,.014)*k,tilt.scaled_local(ratio),float_at)
	var twist:=Basis.from_euler(Vector3(.0,-.085*push*sway,-.47*rock))
	pivot(body.get_node("Torso"),rest+Vector3.UP*.4*k,twist,float_at)
	var tail:Node3D=body.get_node("Tail")
	var lag:float=profile[5]*(.66*sin(t-.82)*pace+.34*sin(clock*2.8+kind))*sway
	var fan:=Basis.from_euler(Vector3(.079*push*sway,lag,.37*rock))
	pivot(tail,rest+Vector3(0.,.323,-.286)*k,fan,float_at)
	var depth:=Vector2.ZERO
	var lifts:=Vector2.ZERO
	for side:int in [-1,1]:
		var hand:Node3D=body.get_node("PawL" if side<0 else "PawR")
		var foot:Node3D=body.get_node("Left" if side<0 else "Right")
		var advance:=push*side
		# 一只脚弯腿时另一只保持在地面。腾空的脚尖先向下，落地前轻轻抬起。
		var lift:=maxf(0.,beat*side)*pace
		var span:float=profile[1]*advance*(.849+.151*advance*advance)
		var height:float=profile[2]*lift
		var step:=Vector3(-.012*side,height,span)*k
		var pitch:float=-.206*advance*lift*sway
		# 滚动的是脚掌，膝盖仍藏在外套里。让上端的位移随高度收回到髋部。
		var ankle:=Basis(Vector3.RIGHT,pitch)
		ankle.y.z-=span*2.87
		ankle.y.x-=.068*side
		pivot(foot,rest+Vector3(side*.37,.038,.097)*k,ankle,step)
		var wing:float=(.062+.212*lift)*side if kind==9 else .037*side*lift
		var wave:float=profile[3]*sin(t-.37)*pace*side
		var shoulder:=rest+Vector3(.456*side,.462,.067)*k
		var shoulder_turn:=Basis.from_euler(Vector3(wave,.114*side*advance,wing)*sway)
		var shift:=Vector3(.0,.025*lift,-.069*advance)*k*sway
		pivot(hand,shoulder,shoulder_turn,float_at+shift)
		depth[0 if side<0 else 1]=span
		lifts[0 if side<0 else 1]=lift
	var contact_plane:MeshInstance3D=body.get_node("Shade/Contact")
	var material:ShaderMaterial=contact_plane.material_override
	material.set_shader_parameter("steps",depth)
	material.set_shader_parameter("lift",lifts)
