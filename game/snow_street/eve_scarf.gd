extends Node3D
## 一条连续的针织带。路径从 Nobi 后颈经掌心到流苏，午夜再摊到腿上。
const Eve=preload("res://snow_street/eve_dressing.gd")
const Cuddle=preload("res://nobi_study/rabbit_cuddle.gd")
var pull:=0.
var shared:=false
var reduced:=false
var held:=false
var _last_clock:=0.
var _wait_time:=0.
var points:={}
var opened:=false
var cloth:MeshInstance3D
var wool:=ShaderMaterial.new()
var fringe:Array[MeshInstance3D]=[]
var bindings:Array[Transform3D]=[]
var skin:=PackedVector4Array()
var thread_light:=PackedVector4Array()

func _ready()->void:
	wool.shader=Shader.new()
	wool.shader.code="""
shader_type spatial;
render_mode unshaded,cull_disabled;
// 每个顶点使用 Blender 内的一处围巾结点，沿用原网格与 UV。
uniform vec4 skin_rows[444];
uniform vec4 stitch[148];
void vertex(){
	int i=clamp(int(UV2.x+.5),0,147);
	vec4 rest=vec4(VERTEX,1.);
	int k=i*3;
	VERTEX=vec3(dot(skin_rows[k],rest),dot(skin_rows[k+1],rest),dot(skin_rows[k+2],rest));
	vec4 dye=stitch[i];
	COLOR.rgb=vec3(.79+UV.y*dye.y+UV2.y*dye.z);
	UV.x=dye.x;
}
void fragment(){
	float stripe=abs(fract(UV.x*3.4)-.5);
	vec3 c=mix(vec3(1.,.93,.71),vec3(.67,.048,.078),1.-smoothstep(.039,.047,stripe));
	c=mix(c,vec3(1.,.72,.38),1.-smoothstep(.008,.016,abs(stripe-.089)));
	float rows=.97+.03*cos(UV.x*387.+sin(UV.y*43.));
	ALBEDO=c*rows*COLOR.r;
}"""
	var label:="铺开的长围巾" if opened else "两人长围巾"
	var model:=Eve.Library.colored(Eve.Props,label,{},{"Knit":wool})
	# Knot 是原件的局部支点。只保留逆绑定矩阵，不要把结点逐帧挂到角色上。
	cloth=model.get_child(0)
	model.remove_child(cloth)
	for knot:Node3D in model.get_children():
		bindings.append(knot.transform.affine_inverse())
	model.free()
	skin.resize(148*3)
	thread_light.resize(148)
	# 包含搭在肩上、递给同伴和摊到膝头的完整范围。
	cloth.custom_aabb=AABB(Vector3(-2.,-.6,-1.2),Vector3(4.,2.4,2.8))
	add_child(cloth)
	var colors:={}
	for i in 7:
		var dye:=Eve.Library.swatch(colors,"fff1bf" if i%2 else "e54448")
		var thread:=Eve.part("围巾流苏",colors,{"Yarn":dye})
		add_child(thread)
		fringe.append(thread)

func anchors()->Dictionary:
	return points

static func contact(m:Node3D,side:float,mid:float)->void:
	var head:Transform3D=m.parts.head.global_transform
	var n:=Vector3.RIGHT*side/m.global_basis.x.length()
	var axis:=head.basis.transposed()*n
	var plane:=Vector4(axis.x,axis.y,axis.z,(head.origin.x-mid)*n.x+.3)
	for mat in [m.surface,m.outline]:mat.set_shader_parameter("cheek_plane",plane)

func release(models:Array)->void:
	for i in 2:
		for mat in [models[i].surface,models[i].outline]:mat.set_shader_parameter("cheek_plane",Vector4.ZERO)
	points.clear()
	hide()

func knit(path:PackedVector3Array,width:float,clock:float)->void:
	var length:=0.
	var edge:=Vector3.UP
	var tangent:=Vector3.RIGHT
	for i in path.size():
		if i:length+=path[i].distance_to(path[i-1])
		var delta:=path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)]
		if delta.length_squared()>.000001:tangent=delta.normalized()
		# 环绕时保持竖向，垂落到手腕时让布沿弯曲方向自然翻面。
		var guide:=Vector3.UP-tangent*tangent.y
		if guide.dot(edge)<0.:guide=-guide
		var along:=edge-tangent*tangent.dot(edge)
		if along.length_squared()<.00001:along=Vector3.RIGHT-tangent*tangent.x
		edge=along.lerp(guide,.46).normalized()
		var normal:=tangent.cross(edge)
		var pose:=Transform3D(Basis(edge*width,normal,tangent),path[i])*bindings[i]
		var rows:=pose.basis.transposed()
		skin[i*3]=Vector4(rows.x.x,rows.x.y,rows.x.z,pose.origin.x)
		skin[i*3+1]=Vector4(rows.y.x,rows.y.y,rows.y.z,pose.origin.y)
		skin[i*3+2]=Vector4(rows.z.x,rows.z.y,rows.z.z,pose.origin.z)
		thread_light[i]=Vector4(length,.18*edge.y+.10*edge.z,.18*normal.y+.10*normal.z,0.)
	wool.set_shader_parameter("skin_rows",skin)
	wool.set_shader_parameter("stitch",thread_light)
	for i in fringe.size():
		var f:=float(i-3)/6.
		var tip:=fringe[i]
		var start:=path[-1]+edge*f*width*.87
		var end:=start+tangent*.059+Vector3(.015*sin(clock*5.+i*.3),-.036,.007)+edge*f*.034
		tip.position=(end+start)*.5
		tip.quaternion=Quaternion(Vector3.UP,(end-start).normalized())
		tip.scale=Vector3(.016,end.distance_to(start)*.56,.016)
	points.tassel=to_global(fringe[3].position)

func _sway(phase:String,u:float,clock:float)->float:
	# 单幕等满后 u 不再变化，环境时钟仍走。扣住时不累计，取消也不追帧。
	var dt:=maxf(0.,clock-_last_clock)
	_last_clock=clock
	if phase=="give" or reduced:_wait_time=0.
	if phase=="wait" and not held and not reduced:_wait_time+=dt
	var weight:=1. if phase=="wait" else 0.
	if phase in ["unwrap","wrist"]:weight=1.-smoothstep(0.,.16,u)
	return weight*smoothstep(0.,.34,_wait_time)*sin(_wait_time*TAU/2.6)

func paint(models:Array,center:Vector3,phase:String,u:float,clock:float)->void:
	show()
	global_position=center
	var passed:=phase=="tuck" or (phase=="rest" and shared)
	var send:=smoothstep(.12,.86,u) if phase=="give" else 1.
	var undo:=smoothstep(.17,.78,u) if phase=="unwrap" else float(passed)
	var close:=smoothstep(.49,.99,u) if phase=="unwrap" else float(passed)
	var tuck:=smoothstep(.13,.84,u) if phase=="tuck" else float(phase=="rest" and shared)
	var wave:=sin(TAU*2.*u)*sin(PI*u) if phase=="wrist" else 0.
	var sway:=_sway(phase,u,clock)
	# 递到掌下，选绕腕才抬到腕心。拆圈时由原来的解围巾动作接手。
	var loose:=send*(1.-undo)
	if phase=="wrist":loose=1.-smoothstep(.03,.54,u)
	if phase=="rest":loose=0.
	var dip:=sin(PI*smoothstep(0.,.55,u)) if phase=="unwrap" else 0.
	var reach:=sin(PI*tuck)
	var pair:=Cuddle.sample(false,1.8+clock*.10)
	for i in 2:
		var m:Node3D=models[i]
		var s:=1. if i==0 else -1.
		var frame:Dictionary=pair[i]
		var yaw:=s*lerpf(.38,.10,close)
		var pos:=Vector3(-s*lerpf(.57,.465,close)-.018*tuck*i,0,0)
		m.global_position=center+pos
		m.global_rotation=Vector3(0,yaw,0)
		var pose:Dictionary=frame.pose
		var nod:=dip if i==0 else reach
		pose.head=Transform3D(Basis(Vector3.RIGHT,.18*nod+.04*(1.-close))*Basis(Vector3.BACK,s*(.07*close+.03*sin(clock*2.))),Vector3(0,-4.-4.*nod,2.*nod))
		pose.body=Transform3D(Basis.IDENTITY,Vector3(0,-4.,0))
		for key in ["left_foot","right_foot"]:pose[key]=Transform3D(Basis(Vector3.RIGHT,-.64),Vector3(0,4,30))
		var lift:=sin(PI*undo) if i==0 else wave
		var hand:=Vector3(s*(-15.+9.*send-14.*close-9.*lift),2.+6.*send+11.*lift+5.*reach,22.+6.*lift+12.*close+7.*reach)
		pose["right_hand" if i==0 else "left_hand"]=Transform3D(Basis.IDENTITY,hand)
		var cel:="beam" if close>.75 or absf(wave)>.44 else ("shy" if nod>.48 else "smile")
		m.animate(pose,cel,clock,false)
		contact(m,s,center.x-.009*tuck)
	var n:Vector3=models[0].global_position-center
	var b:Vector3=models[1].global_position-center
	var paw:Vector3=models[1].parts.left_hand.global_position-center
	var offer:Vector3=models[0].parts.right_hand.global_position-center
	var path:=PackedVector3Array()
	for i in 69:
		var f:=float(i)/68.
		var a:=(f-1.)*TAU*(1.91-.93*undo)
		path.append(n+Vector3(.337*sin(a),.272-.09*f*(1.-undo)-.041*cos(a),.291*cos(a)))
	var wrist:=offer.lerp(paw,send)
	var loop:=wrist.lerp(b+Vector3(0,.249,0),undo)
	loop+=Vector3(0,-.038,-.032)*loose
	var radius:=Vector3(.081,0,.088).lerp(Vector3(.337,0,.288),undo)
	var first:=path[-1]
	var goal:=loop+Vector3(0,-.036*undo,radius.z)
	for i in range(1,26):
		var f:=float(i)/25.
		path.append(first.lerp(goal,f)+Vector3(0,sin(PI*f)*(-.079+.175*sin(PI*undo)),.045*sin(PI*f)))
	for i in range(1,35):
		var a:=TAU*i/34.*send
		path.append(loop+Vector3(radius.x*sin(a),-.036*undo*cos(a)+.008*sway*sin(a),radius.z*cos(a)))
	var last:=path[-1]
	var tail:=Vector3(-.052-.032*wave,-.127+.047*undo,.035)
	var tip:=last+tail.rotated(Vector3.BACK,-.32*loose+.15*sway)
	tip=tip.lerp(n+Vector3(.173,.22,.33),tuck)
	for i in range(1,21):
		var f:=float(i)/20.
		path.append(last.lerp(tip,f)+Vector3(0,-.055*sin(PI*f)*tuck,.03*sin(PI*f)))
	# 穗随末端的切线一起摆，第一幕不再另叠一层按绝对时间抖动的流苏。
	knit(path,.106,0.)
