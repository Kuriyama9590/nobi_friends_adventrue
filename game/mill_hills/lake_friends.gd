extends RefCounted
## 湖面动物：鸭妈妈带两只鸭宝宝在西北近岸绕游，五条小锦鲤贴着东岸游。
## 局部坐标沿 +X 向前，原点在水面。Codex 负责调用、远近调频、暂停和巡览，
## 这里只按传入的散步时钟摆姿势，不改地形、碰撞和公共零件。

const Kit = preload("res://mill_3d/kit.gd")
const UP := Vector3.UP
const WATER := 150
# 固定活动区：图纸东、南坐标上的椭圆，依次为中心、半轴。两区整片落在水域掩码内，
# 离三处睡莲中心至少两米，湖心不设活动区。范围贴近岸线，站在岸边就能触发让开。
const DUCK_RANGE := [Vector2(118.6,57.8),Vector2(3.2,2.3)]
const KOI_RANGE := [Vector2(143.2,63.8),Vector2(2.576,2.852)]
const DUCK_HOME := Vector2(117.9,57.3)
const DUCK_LOOP := Vector2(1.5,1.1)
const LILIES := [Vector2(116,62),Vector2(140,58),Vector2(134,70)]
const KEEP_OUT := 2.0
const SHORE := 0.9
# 五人任一脚底到活动区边界的距离小于此值时让开，依次为鸭、鲤。贴岸可站的位置都在范围内，
# 东岸长椅和 J 巡览的鱼站不惊动鲤群，鸭站只让中心略往外挪，不惊起。
const TRIGGER := [3.8,3.06]
const QUIET := Vector2(129.5,63.5)
# 毛绒配色：暖白鸭妈妈、黄绒鸭宝宝、杏色扁嘴，锦鲤用奶白、柿橙、蜜黄和珊瑚红的色块。
const CREAM := Color("fff2dc")
const CREAM_DARK := Color("f5e0bf")
const DOWN := Color("ffd66a")
const DOWN_DARK := Color("f7c557")
const BILL := Color("f6a94b")
const BILL_LOW := Color("e8903a")
const INK := Color("3b2b2c")
const BLUSH := Color("f6b0a2")
const MOUTH := Color("c8605a")
const GLEAM := Color("ffffff")
const KOI := [[Color("fff5e6"),Color("ef6f43")],[Color("f58a48"),Color("fff0d6")],[Color("f7c45c"),Color("fde9ad")],[Color("ee6b52"),Color("fff0d6")],[Color("fff5e6"),Color("f5a39a")]]
# 惊起后消退的秒数量级：鸭戒备几秒后照常探水，鲤窜游一下就放缓。
const SETTLE := [3.2,1.3]
# 鲤的常驻中心和绕游半径都写在活动区的单位圆里。五条同向绕行，相邻两圈之间留出 KOI_GAP，
# 受惊时各圈缩拢并彼此让开，中心间距始终不小于两圈半径之和加这段空隙。
const KOI_ORBITS := [.212,.222,.212,.222,.212]
const KOI_GAP := .20
const RING := Color(.8,.9,.84)
const RING_LIFE := 2.6
const RING_FADE := .15
const RIPPLE_SHADER := """shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, unshaded, cull_disabled;
// 贴水涟漪：单位圆盘按实例缩放，径向正弦让内外缘发虚。淡出写进实例矩阵的纵轴长度，
// 圆盘是平的，纵轴缩放不改形状；实例颜色只带泡沫色，不依赖它的透明度。
uniform float night : hint_range(0.,1.) = 0.;
varying float veil;
void vertex() {
	veil=clamp(length(MODEL_MATRIX[1].xyz),0.,1.);
}
void fragment() {
	ALBEDO=mix(COLOR.rgb,COLOR.rgb*vec3(.46,.58,.8),night);
	ALPHA=veil*COLOR.a*sin(UV.x*3.14159);
}
"""

var root:=Node3D.new()
var ducks:Array[Node3D]=[]
var fish:Array[Node3D]=[]
var town
var plush:=ShaderMaterial.new()
var ripple:=ShaderMaterial.new()
# 可验状态：贴地后的活动区、两群当前的中心、受惊、夜休、探水、窜游和离水拦截次数。
var zones:=PackedVector2Array()
var anchors:=PackedVector2Array()
var alert:=Vector2.ZERO
var rest:=0.
var dabble:=0.
var dart:=0.
var blocked:=0
var _heads:Array[Node3D]=[]
var _eyes:Array[Node3D]=[]
var _tails:Array[Node3D]=[]
var _pivot:Array[Vector3]=[]
var _bill:Array[Vector3]=[]
var _size:=PackedFloat32Array()
var _at:=PackedVector2Array()
var _yaw:=PackedFloat32Array()
# 相位与摆尾各八个槽位：0 是鸭群，1、2 留空，3 到 7 是五条鲤，和 _size、_at 同序。
var _step:=PackedFloat32Array()
var _swing:=PackedFloat32Array()
var _dip:=PackedFloat32Array()
var _dipped:=PackedByteArray()
var _homes:=PackedVector2Array()
var _loops:=PackedVector2Array()
var _pace:=PackedFloat32Array()
var _shy:=PackedFloat32Array([0.,0.])
var _startle:=PackedFloat32Array([0.,0.])
var _rest:=0.
var _was:Array[bool]=[false,false]
var _closest:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
var _duck_home:=DUCK_HOME
var _duck_loop:=DUCK_LOOP
var _duck_span:=DUCK_LOOP
var _ring_next:=PackedFloat32Array()
var _ring_born:=PackedFloat32Array()
var _ring_kept:=PackedFloat32Array()
var _ring_veil:=PackedFloat32Array()
var _ring_spot:=PackedVector2Array()
var _ripples:MultiMesh
var _began:=false

func build(scene) -> void:
	town=scene
	plush.shader=preload("res://mill_hills/fleece.gdshader")
	root.name="LakeFriends"
	town.add_child(root)
	_fit()
	for i in 3:_duck(i==0)
	for i in 5:_koi(i)
	_build_ripples()
	pose(0.,0.,PackedVector3Array(),0.)

# 开工先核对掩码：活动区的边缘和内部必须整片是水（150），边界外 0.9 米仍是水，
# 并离睡莲中心两米。图纸若改动，按比例收缩到合格为止。
func _fit() -> void:
	zones.resize(4)
	for g in 2:
		var plan:Array=DUCK_RANGE if g==0 else KOI_RANGE
		var c:Vector2=plan[0]
		var r:Vector2=plan[1]
		for attempt in 16:
			if _zone_clear(c,r):break
			r*=.92
		zones[2*g]=c
		zones[2*g+1]=r
	# 中心和绕游半径改记在活动区的单位圆里，图纸收缩后比例不变；跨度仍用米。
	_duck_home=(DUCK_HOME-DUCK_RANGE[0])/DUCK_RANGE[1]
	_duck_loop=DUCK_LOOP/DUCK_RANGE[1]
	_duck_span=DUCK_LOOP*Vector2(zones[1].x/DUCK_RANGE[1].x,zones[1].y/DUCK_RANGE[1].y)
	for i in 5:
		# 五条鲤各占一小圈，同向绕行，相邻两圈不相交，整体仍在鲤区内。
		_homes.append(Vector2.RIGHT.rotated(deg_to_rad(24.+72.*i))*.6)
		_loops.append(Vector2.ONE*KOI_ORBITS[i])
		_pace.append([.41,.36,.33,.44,.38][i])

func _zone_clear(c:Vector2,r:Vector2) -> bool:
	for i in 48:
		if not _afloat(c+r*Vector2.RIGHT.rotated(TAU*i/48.),SHORE):return false
	for j in 7:
		for i in 7:
			var u:=Vector2(i/3.-1.,j/3.-1.)
			if u.length()<=1. and not _afloat(c+r*u,0.):return false
	return true

# 绝不穿岸：身体中心和周围一圈都必须是水，并避开睡莲。不满足就不挪过去。
func _afloat(p:Vector2,radius:float) -> bool:
	if p.x<1. or p.y<1. or p.x>=town.width-1 or p.y>=town.depth-1:return false
	if town._surface[town._surface_index(p)]!=WATER:return false
	for a in 8:
		if town._surface[town._surface_index(p+Vector2.RIGHT.rotated(a*TAU/8.)*radius)]!=WATER:return false
	for lily:Vector2 in LILIES:
		if p.distance_to(lily)<KEEP_OUT:return false
	return true

# 鸭妈妈和鸭宝宝共用一副骨架：单张绒壳做船身，圆头、短扁嘴、豆豆眼带两点高光、淡腮红和一撮呆毛。
func _duck(mother:bool) -> void:
	var id:=ducks.size()
	var s:=1. if mother else .58
	var coat:=Color(CREAM if mother else DOWN,.25)
	var shade:=Color(CREAM_DARK if mother else DOWN_DARK,.25)
	var k=Kit.new()
	_shell(k,Vector3(0,.04,0)*s,Vector3(.28,.175,.195)*s,coat,.74,1.04,18,10)
	_puff(k,Vector3(-.265,.155,0)*s,Vector3(.09,.075,.075)*s,coat,12,Basis(Vector3.BACK,-.62))
	for side:float in [-1.,1.]:
		_puff(k,Vector3(-.02,.105,side*.145)*s,Vector3(.185,.1,.068)*s,shade,12,Basis(Vector3.RIGHT,-.5*side))
	ducks.append(_part(root,k,"Duck" if mother else "Duckling%d"%id,64.))
	k=Kit.new()
	# 头的网格以脖根为原点，节点再摆到脖根上；眼睛层另以两眼的高度和前后为原点，眨眼时原地压扁。
	var pivot:=Vector3(.1,.19,0)*s
	var center:=Vector3(-.01,.025,0)*s
	var radii:Vector3=Vector3(.16,.155,.15)*s*(1.12 if not mother else 1.)
	_shell(k,center,radii,coat.lightened(.02),.97,1.02,18,10)
	var nose:=center+radii*Vector3(.94,-.33,0).normalized()
	var forward:=Vector3(1,0,0)
	var spoon:=Basis.looking_at(forward,UP)*Basis(Vector3.RIGHT,-.16)
	_puff(k,nose+forward*.028*s-UP*.004*s,Vector3(.056,.027,.076)*s,BILL,14,spoon)
	_puff(k,nose+forward*.022*s-UP*.024*s,Vector3(.044,.015,.058)*s,BILL_LOW,12,spoon)
	for side:float in [-1.,1.]:
		var cheek:=Vector3(.4,-.42,side*.81).normalized()
		_puff(k,center+radii*cheek-_seat(center,radii,cheek).z*.002*s,Vector3(.044,.03,.007)*s,BLUSH,10,_seat(center,radii,cheek))
	_puff(k,center+radii*Vector3(-.1,.99,0).normalized()+UP*.016*s,Vector3(.04,.034,.038)*s,coat.lightened(.06),10)
	_heads.append(_part(ducks[id],k,"Head",64.))
	_pivot.append(pivot)
	_bill.append(nose+forward*.104*s)
	_heads[id].position=pivot
	k=Kit.new()
	var origin:=Vector3(center.x,0.,0.)
	for side:float in [-1.,1.]:
		var q:=Vector3(.6,.22,side*.77).normalized()
		var seat:=_seat(center,radii,q)
		var at:=center+radii*q-seat.z*.008*s
		origin.y=at.y
		_puff(k,at-origin,Vector3(.046,.054,.02)*s,INK,12,seat)
		_puff(k,at-origin+seat.y*.02*s+seat.z*.017*s+Vector3.BACK*side*.012*s,Vector3.ONE*.0155*s,GLEAM,8)
		_puff(k,at-origin-seat.y*.017*s+seat.z*.015*s-Vector3.BACK*side*.013*s,Vector3.ONE*.007*s,GLEAM,8)
	_eyes.append(_part(_heads[id],k,"Eyes",64.))
	_eyes[id].position=origin
	_size.append(.34*s)
	_at.append(zones[0]+_duck_home*zones[1])
	_yaw.append(0.)

# 小锦鲤贴着水面：圆头收成短尾的绒壳，背上一块色斑，两片短鳍，尾鳍分两瓣绕根摆动。
func _koi(i:int) -> void:
	var s:float=[.93,1.05,.97,1.09,.95][i]
	var body:=Color(KOI[i][0],.25)
	var patch:=Color(KOI[i][1],.25)
	var fin:=Color(KOI[i][1].lerp(KOI[i][0],.4).lightened(.06),.25)
	var k=Kit.new()
	var c:=Vector3(.02,.03,0)*s
	var r:=Vector3(.15,.082,.105)*s
	_shell(k,c,r,body,.58,1.,18,10)
	var top:=c+r*Vector3(.08,.995,0).normalized()
	_puff(k,top-UP*.03*s,Vector3(.082,.036,.064)*s,patch,14)
	for side:float in [-1.,1.]:
		_puff(k,Vector3(.07,.016,side*.098)*s,Vector3(.052,.013,.034)*s,fin,10,Basis(UP,side*.7))
		var q:=Vector3(.56,.68,side*.47).normalized()
		var seat:=_seat(c,r,q)
		var at:=c+r*q-seat.z*.007*s
		_puff(k,at,Vector3(.031,.035,.015)*s,INK,12,seat)
		_puff(k,at+seat.y*.012*s+seat.z*.012*s+Vector3.BACK*side*.009*s,Vector3.ONE*.011*s,GLEAM,8)
		_puff(k,at-seat.y*.01*s+seat.z*.011*s-Vector3.BACK*side*.008*s,Vector3.ONE*.005*s,GLEAM,8)
		var pink:=Vector3(.5,.12,side*.86).normalized()
		_puff(k,c+r*pink-_seat(c,r,pink).z*.002*s,Vector3(.032,.023,.006)*s,BLUSH,10,_seat(c,r,pink))
	_puff(k,Vector3(.168,.034,0)*s,Vector3(.011,.009,.021)*s,MOUTH,8)
	var hull:=_part(root,k,"Koi%d"%(i+1),52.)
	fish.append(hull)
	k=Kit.new()
	for side:float in [-1.,1.]:
		_puff(k,Vector3(-.075,0,side*.03)*s,Vector3(.088,.015,.05)*s,fin,10,Basis(UP,side*.42))
	var tail:=_part(hull,k,"Tail",52.)
	tail.position=Vector3(-.122,.034,0)*s
	_tails.append(tail)
	_size.append(.19*s)
	_at.append(zones[2]+_homes[i]*zones[3])
	_yaw.append(0.)

# 全部涟漪合成一个多实例圆盘，颜色透明度随扩散衰减。
func _build_ripples() -> void:
	var shader:=Shader.new()
	shader.code=RIPPLE_SHADER
	ripple.shader=shader
	const SEG:=40
	const BANDS:=4
	var verts:=PackedVector3Array()
	var norms:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var idx:=PackedInt32Array()
	for j in BANDS+1:
		for i in SEG:
			var a:=TAU*i/SEG
			verts.append(Vector3(cos(a),0.,sin(a))*lerpf(.78,1.,float(j)/BANDS))
			norms.append(UP)
			uvs.append(Vector2(float(j)/BANDS,float(i)/SEG))
	for j in BANDS:
		for i in SEG:
			var n:=(i+1)%SEG
			var a:=j*SEG+i
			var b:=j*SEG+n
			var c:=(j+1)*SEG+n
			var d:=(j+1)*SEG+i
			idx.append_array([a,d,c,a,c,b])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=norms
	arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_ripples=MultiMesh.new()
	_ripples.transform_format=MultiMesh.TRANSFORM_3D
	_ripples.use_colors=true
	_ripples.mesh=mesh
	_ripples.instance_count=11
	_ripples.custom_aabb=AABB(Vector3(110.,5.5,51.),Vector3(40.,2.,20.))
	var obj:=MultiMeshInstance3D.new()
	obj.name="Ripples"
	obj.multimesh=_ripples
	obj.material_override=ripple
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.visibility_range_end=52.
	root.add_child(obj)

func _part(parent:Node3D,k,tag:String,reach:float) -> MeshInstance3D:
	var obj:MeshInstance3D=k.bake(parent)
	obj.name=tag
	obj.material_override=plush
	obj.visibility_range_end=reach
	obj.visibility_range_end_margin=4.
	return obj

# 椭球面上朝向 q 的一点：返回以该点外法线为 z、切平面里“上”为 y 的正交基。
func _seat(c:Vector3,r:Vector3,q:Vector3) -> Basis:
	var n:=(q/r).normalized()
	var up:=(UP if absf(n.y)<.93 else Vector3.FORWARD).slide(n).normalized()
	return Basis(up.cross(n),up,n)

# 绒球：沿用 Kit 的椭球和 sRGB 顶点色，法线改为椭球的真实朝向，腹部略压暗。
func _puff(k,c:Vector3,r:Vector3,ink:Color,n:=12,rot:=Basis.IDENTITY) -> void:
	var first:int=k._vertices.size()
	k.ball(Vector3.ZERO,r,ink,n)
	for i in range(first,k._vertices.size()):
		var q:Vector3=k._vertices[i]
		var normal:Vector3=rot*((q/(r*r)).normalized())
		k._vertices[i]=c+rot*q
		k._normals[i]=normal
		k._inks[i]=ink.darkened(.07*(1.-normal.y))

# 单张连续绒壳：沿 +X 的椭球，横截面从尾端 back 收放到头端 front，头圆尾窄。
# 法线由曲面数值求出，替代 Kit.ball 的逐面法线，近看是柔和的绒面而不是一片片小面。
func _shell(k,c:Vector3,r:Vector3,ink:Color,back:float,front:float,seg:int,rings:int) -> void:
	var grid:Array[PackedVector3Array]=[]
	var faces:Array[PackedVector3Array]=[]
	for j in rings+1:
		var v:=-1.+2.*j/rings
		var ring:=PackedVector3Array()
		var face:=PackedVector3Array()
		for i in seg:
			var u:=TAU*i/seg
			ring.append(_shell_point(c,r,back,front,u,v))
			face.append(Vector3(signf(v),0,0) if j==0 or j==rings else _shell_normal(c,r,back,front,u,v))
		grid.append(ring)
		faces.append(face)
	for j in rings:
		for i in seg:
			var n:=(i+1)%seg
			var first:int=k._vertices.size()
			var norms:PackedVector3Array
			if j==0:
				k.tri(grid[0][i],grid[1][i],grid[1][n],ink)
				norms=PackedVector3Array([faces[0][i],faces[1][i],faces[1][n]])
			elif j==rings-1:
				k.tri(grid[j][i],grid[j+1][i],grid[j][n],ink)
				norms=PackedVector3Array([faces[j][i],faces[j+1][i],faces[j][n]])
			else:
				k.quad(grid[j][i],grid[j+1][i],grid[j+1][n],grid[j][n],ink)
				norms=PackedVector3Array([faces[j][i],faces[j+1][i],faces[j+1][n],faces[j][n]])
			for q in range(first,k._vertices.size()):
				k._normals[q]=norms[q-first]
				k._inks[q]=ink.darkened(.085*(1.-norms[q-first].y))

func _shell_point(c:Vector3,r:Vector3,back:float,front:float,u:float,v:float) -> Vector3:
	var w:=lerpf(back,front,(v+1.)*.5)
	var round:=sqrt(maxf(0.,1.-v*v))
	return c+Vector3(r.x*v,r.y*round*cos(u)*w,r.z*round*sin(u)*w)

func _shell_normal(c:Vector3,r:Vector3,back:float,front:float,u:float,v:float) -> Vector3:
	var e:=.01
	var lo:=maxf(v-e,-.9995)
	var hi:=minf(v+e,.9995)
	var along:=_shell_point(c,r,back,front,u,hi)-_shell_point(c,r,back,front,u,lo)
	var around:=_shell_point(c,r,back,front,u+e,v)-_shell_point(c,r,back,front,u-e,v)
	var n:=around.cross(along)
	if n.dot(_shell_point(c,r,back,front,u,v)-c)<0.:n=-n
	# 两条差分只有几毫米，叉积的平方远小于 1。
	return n.normalized() if n.length_squared()>1e-20 else Vector3(signf(v),0,0)

# 任一脚底到活动区边界的近似距离换算成 0..1，越近越接近 1，同时记下最近的一只脚。
func _nearness(g:int,feet:PackedVector3Array) -> float:
	var c:Vector2=zones[2*g]
	var r:Vector2=zones[2*g+1]
	var best:=1e9
	for foot in feet:
		var d:float=((Vector2(foot.x,foot.z)-c)/r).length()
		if d<best:
			best=d
			_closest[g]=Vector2(foot.x,foot.z)
	if best>1e8:_closest[g]=c
	return 1.-smoothstep(TRIGGER[g]*.42,TRIGGER[g],(best-1.)*(r.x+r.y)*.5)

# 平时绕 home 游，受惊时中心朝背离最近脚底的方向挪，整圈仍收在活动区内。
# home、loop 和返回值都记在活动区的单位圆坐标里。
func _anchor(g:int,home:Vector2,loop:Vector2,amount:float) -> Vector2:
	if amount<=0.:return home
	var away:Vector2=home-(_closest[g]-zones[2*g])/zones[2*g+1]
	if away.length()<=.01:return home
	return (home+away.normalized()*1.15*amount).limit_length(1.-maxf(loop.x,loop.y))

# 贴水放置：圆盘顺地形坡度放平，略抬离水面，避免和地形闪烁。淡出写进纵轴长度，供着色器读取。
func _raft(p:Vector2,scale:float,fade:float) -> Transform3D:
	var d:=.3
	var n:=Vector3(town.ground_y(p-Vector2(d,0))-town.ground_y(p+Vector2(d,0)),2.*d,town.ground_y(p-Vector2(0,d))-town.ground_y(p+Vector2(0,d))).normalized()
	var right:=Vector3.RIGHT.slide(n).normalized()
	return Transform3D(Basis(right*scale,n*clampf(fade,0.,1.),right.cross(n)*scale),town.xyz(p,.022)+UP*.022)

func _begin(time:float,night:float,feet:PackedVector3Array) -> void:
	_began=true
	_rest=smoothstep(.42,.86,night)
	rest=_rest
	for g in 2:
		_shy[g]=_nearness(g,feet)
		_was[g]=_shy[g]>.5
	_step.resize(8)
	_swing.resize(8)
	for i in 8:
		_step[i]=time*(.3 if i<3 else _pace[i-3])+i*1.3
		_swing[i]=i*.9
	_dip.resize(3)
	_dipped.resize(3)
	_ring_next.resize(11)
	_ring_born.resize(11)
	_ring_kept.resize(11)
	_ring_veil.resize(11)
	_ring_spot.resize(11)
	for j in 11:
		_ring_next[j]=time+[0.,1.3,.6,1.9,1.,2.3,0.,.35,.7,1.05,1.4][j]
		_ring_born[j]=-1e9
		_ring_kept[j]=0.
		_ring_spot[j]=Vector2.ZERO

# time 是暂停时停住的散步时钟，night 0 白天 1 夜晚，feet 是五人脚底，dt 是本次间隔。
# 相位、受惊和夜休都按 dt 累积，暂停时不调用或传 dt=0 都保持原样。
func pose(time:float,night:float,feet:PackedVector3Array,dt:float) -> void:
	if _began and dt<=0.:return
	if not _began:_begin(time,night,feet)
	dt=clampf(dt,0.,.5)
	ripple.set_shader_parameter("night",night)
	var settle:=smoothstep(.42,.86,night)
	# 靠岸时中心持续外移；惊起只在刚靠近的一刻发生，随后按各自的节奏消退。
	for g in 2:
		var want:=_nearness(g,feet)
		if dt>0.:_shy[g]+=(want-_shy[g])*(1.-exp(-dt/(.45 if want>_shy[g] else 2.8)))
		if want>.5 and not _was[g]:_startle[g]=1.
		_was[g]=want>.5
		if dt>0.:_startle[g]*=exp(-dt/SETTLE[g])
	if dt>0.:_rest+=(settle-_rest)*(1.-exp(-dt*1.1))
	rest=_rest
	alert=Vector2(_shy[0],_shy[1])
	dart=_startle[1]*_shy[1]
	var awake:=1.-_rest
	# 鸭群：一列跟着绕游。惊起的几秒里加快、抬头、不探水，中心留在离岸更远处。
	# 夜里沿路径停下并略微收拢，前后次序不变，谁也不穿过谁。
	var wary:=_startle[0]
	# 在椭圆内给绕游叠加的横摇和纵摇留出余量。
	var envelope:=_duck_loop+Vector2.ONE*(Vector2(.12,.1)/zones[1]).length()
	var drift:Vector2=zones[0]+_anchor(0,_duck_home,envelope,_shy[0])*zones[1]
	if dt>0.:_step[0]+=dt*.3*(1.+1.25*wary)*awake
	for i in 3:
		var phi:float=_step[0]-[0.,.94,1.9][i]*(1.-.2*_rest)
		var roam:=drift+Vector2(cos(phi)*_duck_span.x+sin(phi*3.+i)*.12,sin(phi)*_duck_span.y+cos(phi*2.+i*2.)*.1)
		var tangent:=Vector2(-sin(phi)*_duck_span.x,cos(phi)*_duck_span.y).normalized()
		var yaw:=atan2(-tangent.y,tangent.x)
		if _afloat(roam,_size[i]):_at[i]=roam
		else:blocked+=1
		var beat:float=time*TAU*[1.9,3.,3.][i]*(1.+.35*wary)+i*1.9
		# 探水：每轮游上一阵，低头把嘴尖送到水面，惊起或夜休时不做。
		var w:float=fposmod(time+[3.9,1.1,5.2][i],[12.5,8.3,9.7][i])/[2.1,1.3,1.5][i]
		var dip:=0.
		if w<1.:dip=smoothstep(0.,.24,w)*(1.-smoothstep(.74,1.,w))
		dip*=(1.-wary)*awake
		_dip[i]=dip
		var bob:=.012*sin(beat)*awake*(1.+.5*wary)
		var pitch:float=.025*sin(beat+1.1)*awake-.13*dip+(.03*wary+.06*_rest)*awake
		ducks[i].transform=Transform3D(Basis.from_euler(Vector3(.04*sin(beat*.5)*awake,yaw,pitch)),town.xyz(_at[i])+UP*bob)
		_yaw[i]=yaw
		var head:=_heads[i]
		var nod:float=-.08+.07*sin(beat+.5)*awake-1.15*dip+.14*wary*awake
		var glance:float=sin(time*.53+i*2.1)*.14*(1.-wary)*awake
		var tuck:float=[1.,1.,-1.][i]
		head.rotation=Vector3(0.,lerpf(glance,2.5*tuck,_rest),lerpf(nod,-.5,_rest))
		head.position=_pivot[i]-UP*.05*_rest
		# 眨眼，夜里合眼，惊起时睁圆。
		var u:float=fposmod(time+[0.,1.1,2.3][i],[3.6,2.9,3.2][i])
		var shut:=smoothstep(0.,.03,u)*(1.-smoothstep(.11,.14,u))
		var wide:float=1.+.12*wary*awake
		_eyes[i].scale=Vector3(wide,.1+.9*(1.-shut)*awake,wide)
		if dip>.6 and _dipped[i]==0:
			_dipped[i]=1
			var j:=2*i+(i+1)%2
			var beak:Vector3=ducks[i].transform*(head.transform*_bill[i])
			_ring_born[j]=time
			_ring_spot[j]=Vector2(beak.x,beak.z)
			_ring_kept[j]=1.6
			_ring_next[j]=time+RING_LIFE
		elif dip<.3:_dipped[i]=0
	dabble=_dip[0]
	# 鲤群：同向绕小圈，摆尾频率跟着游速。受惊时各圈缩拢，中心朝湖心方向挪并彼此让开，
	# 任何时刻相邻两圈都不相交，鱼不扎堆，夜里慢慢漂流时也不互相穿过。
	var shrink:=1.-.4*_shy[1]
	var reach:=PackedFloat32Array()
	var span:=PackedVector2Array()
	var seats:Array[Vector2]=[]
	for i in 5:
		span.append(_loops[i]*shrink)
		reach.append(1.-_loops[i].x*shrink)
		seats.append(_anchor(1,_homes[i],span[i],_shy[1]))
	for round in 10:
		for i in 5:
			for j in range(i+1,5):
				var apart:=seats[j]-seats[i]
				var gap:=apart.length()
				var least:float=span[i].x+span[j].x+KOI_GAP
				if gap<least:
					var nudge:Vector2=(apart/gap if gap>.001 else Vector2.RIGHT.rotated(i*2.4+j*1.7))*(least-gap)*.5
					seats[i]-=nudge
					seats[j]+=nudge
		for i in 5:seats[i]=seats[i].limit_length(reach[i])
	var speed:=(1.+2.4*dart)*(1.-.86*_rest)
	var middle:=Vector2.ZERO
	for i in 5:
		var n:=3+i
		var anchor:Vector2=zones[2]+seats[i]*zones[3]
		middle+=anchor
		if dt>0.:
			_step[n]+=dt*_pace[i]*speed
			_swing[n]+=dt*TAU*(2.1+1.9*clampf(speed-1.,0.,2.4))
		var loop:Vector2=zones[3]*span[i]
		var phi:float=_step[n]
		var p:=anchor+Vector2(cos(phi)*loop.x,sin(phi)*loop.y)
		var tangent:=Vector2(-sin(phi)*loop.x,cos(phi)*loop.y)
		var yaw:float=atan2(-tangent.y,tangent.x)+.09*sin(_swing[n]-.9)*(1.-.7*_rest)
		if _afloat(p,_size[n]):_at[n]=p
		else:blocked+=1
		fish[i].transform=Transform3D(Basis(UP,yaw),town.xyz(_at[n])-UP*.018*minf(dart,1.))
		_yaw[n]=yaw
		_tails[i].rotation.y=.55*sin(_swing[n])*(.35+.65*(1.-_rest))
	anchors=PackedVector2Array([drift,middle/5.])
	# 涟漪：鸭每 1.3 秒在身后落一圈，鲤的圈跟着鱼走，夜休后不再生新的。
	# 普通水纹最高 .15，探水嘴尖那一圈最高 .24。淡出写进实例矩阵的纵轴长度。
	var live:=awake*(.7+.3*minf(wary+dart*2.,1.))
	for i in 3:
		for s in 2:
			var j:=2*i+s
			if time<_ring_next[j]:continue
			if live>.05:
				_ring_born[j]=time
				_ring_spot[j]=_at[i]
				_ring_kept[j]=live
				_ring_next[j]=time+RING_LIFE
			else:_ring_next[j]=time+.5
	for i in 5:
		var j:=6+i
		_ring_spot[j]=_at[3+i]
		if time>=_ring_next[j]:
			_ring_born[j]=time
			_ring_kept[j]=awake*(.6+.4*minf(dart*1.6,1.))
			_ring_next[j]=time+1.7
	for j in 11:
		var life:=RING_LIFE if j<6 else 1.7
		var u:=clampf((time-_ring_born[j])/life,0.,1.)
		var spread:=1.-(1.-u)*(1.-u)
		var radius:=(lerpf(.24,1.12,spread) if j<6 else lerpf(.13,.5,spread))*(1. if u<1. else 0.)
		_ring_veil[j]=_ring_kept[j]*(1.-u)*(1.-u)*RING_FADE if u<1. else 0.
		_ripples.set_instance_transform(j,_raft(_ring_spot[j],maxf(radius,.001),_ring_veil[j]))
		_ripples.set_instance_color(j,RING)

# 第 j 圈涟漪此刻的透明度峰值，供隔离画面核对明暗。
func ring_alpha(j:int) -> float:
	return _ring_veil[j] if j>=0 and j<_ring_veil.size() else 0.
