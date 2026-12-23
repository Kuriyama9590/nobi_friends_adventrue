extends Node3D
## 五幕都在原客厅内拍摄。原点为地毯上的演员中心，布景在 -Z 侧。
## 一批实体、一批透明灯晕。UV.x 是灯的种类，UV.y 是报时后的点灯延迟。
const LIGHTS:="""
uniform float clock = 0.;
uniform float chime = -1.;
uniform bool reduced = false;
float lit(vec2 tag, vec3 source_pos) {
	float pulse = reduced ? 0. : 0.035*sin(clock*2.7+source_pos.x*12.)+0.024*cos(clock*4.1+source_pos.y*9.);
	if (tag.x>2.5) return 1.+pulse;
	if (tag.x>1.5) return (1.+pulse)*(reduced ? step(0.,chime) : smoothstep(tag.y,tag.y+.24,chime));
	return 1.;
}
"""
const SOLID:="""
shader_type spatial;
render_mode unshaded,cull_disabled;
varying vec3 pos;
varying vec3 norm;
void vertex(){ pos=VERTEX; norm=NORMAL; }
void fragment(){
	vec3 n=normalize(norm);
	float key=max(0.,dot(n,normalize(vec3(-.45,.82,.48))));
	vec3 c=COLOR.rgb;
	float light=lit(UV,pos);
	if(UV.x<.5){
		float edge=pow(1.-abs(n.z),3.)*.06;
		c*=vec3(.63,.59,.64)+vec3(.5,.47,.37)*key+edge;
		c*=mix(.63,1.,smoothstep(.0,.16,pos.y));
		if(chime>=0.) c+=vec3(.07,.036,.009)*smoothstep(.0,1.2,chime)*max(0.,n.y);
	} else c=mix(vec3(.49,.325,.13),c,light);
	ALBEDO=pow(max(c,vec3(.0)),vec3(2.2));
}
"""
const HAZE:="""
shader_type spatial;
render_mode unshaded,cull_disabled,blend_add,depth_draw_never;
varying vec3 pos;
void vertex(){ pos=VERTEX; }
void fragment(){
	float r=length(UV2);
	float fade=pow(max(0.,1.-r),3.);
	ALBEDO=pow(COLOR.rgb,vec3(2.2));
	ALPHA=fade*COLOR.a*lit(UV,pos);
}
"""
var body:=SurfaceTool.new()
var mist:=SurfaceTool.new()
var paints:Array[ShaderMaterial]=[]
var unit:={}
var next_vertex:=0

func setup(key:String,center:Vector3)->void:
	global_position=center
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	mist.begin(Mesh.PRIMITIVE_TRIANGLES)
	match key:
		"scarf","book":_lounge(key=="book")
		"star":_sweets()
		"photo":_portrait()
		"midnight":_midnight()
	_finish(body,SOLID)
	_finish(mist,HAZE)
	unit.clear()

func _finish(batch:SurfaceTool,source:String)->void:
	var shader:=Shader.new()
	shader.code=source.replace("void vertex()",LIGHTS+"void vertex()")
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	if batch==mist:mat.render_priority=5
	paints.append(mat)
	var node:=MeshInstance3D.new()
	node.mesh=batch.commit()
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	batch.clear()

func paint(clock:float,chime:float,reduced:bool)->void:
	for mat in paints:
		mat.set_shader_parameter("clock",clock)
		mat.set_shader_parameter("chime",chime)
		mat.set_shader_parameter("reduced",reduced)

func _halo(p:Vector3,r:float,alpha:float,tag:=Vector2(1,0),tint:="ffac4e")->void:
	var c:=Color(tint)
	c.a=alpha
	mist.set_color(c)
	mist.set_uv(tag)
	for v in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)]:
		mist.set_uv2(v)
		mist.add_vertex(p+Vector3(v.x,v.y,0)*r)

# 基本形都以直径为单位，缓存相同的低模拓扑以便合批。
func _part(mesh:PrimitiveMesh,p:Vector3,size:Vector3,c:String,rot:Basis,tag:Vector2)->void:
	if not unit.has(mesh):
		unit[mesh]=mesh.get_mesh_arrays()
	var arrays:Array=unit[mesh]
	var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	body.set_color(Color(c))
	body.set_uv(tag)
	for index in verts.size():
		body.set_normal((rot*(normals[index]/size)).normalized())
		body.add_vertex(p+rot*(size*verts[index]))
	for index in arrays[Mesh.ARRAY_INDEX]:body.add_index(next_vertex+index)
	next_vertex+=verts.size()

var sphere:=SphereMesh.new()
var box:=BoxMesh.new()
var tubes:={}
func _round(p:Vector3,size:Vector3,c:String,rot:=Basis.IDENTITY,tag:=Vector2.ZERO)->void:
	if not unit.has(sphere):
		sphere.radial_segments=10
		sphere.rings=5
		sphere.radius=.5
		sphere.height=1.
	_part(sphere,p,size,c,rot,tag)

func _block(p:Vector3,size:Vector3,c:String,rot:=Basis.IDENTITY)->void:
	_part(box,p,size,c,rot,Vector2.ZERO)

func _tube(p:Vector3,d:float,h:float,c:String,ratio:=1.,rot:=Basis.IDENTITY,tag:=Vector2.ZERO)->void:
	if not tubes.has(ratio):
		var tube:=CylinderMesh.new()
		tube.radial_segments=20
		tube.height=1.
		tube.top_radius=.5*ratio
		tube.bottom_radius=.5
		tubes[ratio]=tube
	_part(tubes[ratio],p,Vector3(d,h,d),c,rot,tag)

func _line(a:Vector3,b:Vector3,d:float,c:String)->void:
	_tube((a+b)*.5,d,a.distance_to(b),c,1.,Basis(Quaternion(Vector3.UP,(b-a).normalized())))

func _bulb(p:Vector3,d:float,c:String,delay:=-1.)->void:
	var tag:=Vector2(1 if delay<0. else 2,delay)
	_round(p,Vector3.ONE*d,c,Basis.IDENTITY,tag)
	_halo(p+Vector3.BACK*d*.6,d*3.5,.59,tag,c)

func _puff(p:Vector3,size:Vector3,c:String,rot:=Basis.IDENTITY)->void:
	# 方形织垫以超椭球放样，微鼓的正面和圆弧边用同一张曲面。
	body.set_color(Color(c))
	body.set_uv(Vector2.ZERO)
	var first:=next_vertex
	for j in 13:
		var a:=PI*(j/12.-.5)

		for i in 25:
			var b:=TAU*i/24.
			var pt:=Vector3(cos(a)*sin(b),sin(a),cos(a)*cos(b))
			for k in 3:pt[k]=signf(pt[k])*pow(absf(pt[k]),.48)
			var n:=pt*pt*pt
			body.set_normal((rot*(n/size)).normalized())
			body.add_vertex(p+rot*(pt*size*.5))
			next_vertex+=1
			if j*i==0:continue
			var k:=first+j*25+i
			for index in [k-26,k-1,k,k,k-25,k-26]:body.add_index(index)

func _pillow(p:Vector3,c:String,angle:float)->void:
	var rot:=Basis(Vector3.BACK,angle)*Basis(Vector3.RIGHT,-.16)
	_puff(p,Vector3(.43,.43,.19),c,rot)
	for i in 40:
		var a:=TAU*i/40.
		var v:=Vector3(sin(a),cos(a),0.)
		var center:=Vector3(signf(v.x)*sqrt(absf(v.x)),signf(v.y)*sqrt(absf(v.y)),0.)
		var axis:=Basis(Vector3.BACK,atan2(-center.x,center.y))
		_round(p+rot*(center*.181+Vector3.BACK*.085),Vector3(.015,.006,.011),"f7cf8f",rot*axis)
	_round(p+rot*Vector3.BACK*.095,Vector3(.068,.068,.029),"814432",rot)
	_round(p+rot*Vector3.BACK*.109,Vector3(.045,.045,.019),"dc9957",rot)

func _lounge(reading:bool)->void:
	var x:=.02 if reading else .14
	_puff(Vector3(x,.196,-.94),Vector3(2.82,.36,.73),"174b4d")
	for i in [-1,0,1]:
		var px:float=x+i*.827
		_puff(Vector3(px,.529,-1.134),Vector3(.829,.698,.271),"226560",Basis(Vector3.RIGHT,-.11))
		_puff(Vector3(px,.337,-.853),Vector3(.831,.19,.554),"337772")
		_puff(Vector3(px,.292,-.591),Vector3(.797,.015,.027),"67978a")
		for k in [-1.,1.]:
			_round(Vector3(px+.19*k,.647,-1.),Vector3(.034,.035,.014),"194c49")
	for side in [-1.,1.]:
		_puff(Vector3(x+side*1.285,.379,-.914),Vector3(.246,.574,.793),"235c5b")
	_pillow(Vector3(x-.916,.624,-.861),"a7303b" if reading else "ce743e",.18)
	_pillow(Vector3(x+.918,.62,-.843),"d68c3d" if reading else "a3343c",-.19)
	var s:=1. if reading else -1.
	var base:=Vector3(1.147*s+(.079 if reading else .042),0.,-.361)
	_tube(base+Vector3.UP*.073,.24,.085,"462735",.64)
	_tube(base+Vector3.UP*.498,.031,.823,"ba763d")
	for h in [.15,.807,.881]:
		_round(base+Vector3.UP*h,Vector3(.084,.075,.084),"d9964b")
	var shade:=base+Vector3.UP*.979
	_tube(shade,.428,.286,"ffd598",.595,Basis.IDENTITY,Vector2(1,0))
	for i in 25:
		var t:=TAU*i/25.
		var v:=Vector3(sin(t),0.,cos(t))
		_line(shade+v*.214-Vector3.UP*.14,shade+v*.128+Vector3.UP*.14,.006,"ebb16a")
	_tube(shade-Vector3.UP*.139,.437,.019,"c77937")
	_tube(shade+Vector3.UP*.144,.263,.016,"c77937")
	_bulb(shade-Vector3.UP*.135,.126,"ffe5a4")
	_halo(shade+Vector3.BACK*.235,.64,.55)

func _candle(p:Vector3,h:float,d:float,c:String)->void:
	_tube(p+Vector3.UP*.02,d*1.55,.037,"ae612e",.84)
	_tube(p+Vector3.UP*.045,d*1.22,.018,"ffbb53")
	_tube(p+Vector3.UP*(.049+h*.5),d,h,c)
	var wick:=p+Vector3.UP*(h+.05)
	_tube(wick,d*.967,.012,"ffce78",1.,Basis.IDENTITY,Vector2(1,0))
	_tube(wick+Vector3.UP*.018,.012,.033,"542622")
	var flame:=wick+Vector3.UP*.063
	_round(flame,Vector3(.045,.093,.047),"ffdb63",Basis(Vector3.BACK,-.13),Vector2(3,0))
	_round(flame+Vector3(0,-.009,.014),Vector3(.025,.056,.026),"fffadc",Basis.IDENTITY,Vector2(3,0))
	_halo(flame+Vector3.BACK*.045,.39,.84,Vector2(3,0))

func _sprig(p:Vector3,a:float,r:float)->void:
	for i in 3:
		var rot:=Basis(Vector3.BACK,a+(i-1)*.67)
		_round(p+rot*Vector3.UP*r*.41,Vector3(.48,1.,.41)*r,["185048","28664c","347855"][i],rot)
	for i in 3:
		var t:=i*TAU/3.
		_round(p+Vector3(.147*sin(t),.147*cos(t),.24)*r,Vector3.ONE*r*.32,"ce3c31" if i!=1 else "ab2530")

func _sweets()->void:
	var table:=Vector3(0,.405,-.993)
	_block(table-Vector3.UP*.19,Vector3(3.,.439,.433),"6e3531")
	_block(table,Vector3(3.08,.08,.527),"b66a3f")
	_block(table+Vector3(0,-.039,.253),Vector3(3.05,.021,.018),"e69d56")
	_block(table+Vector3(0,-.12,.23),Vector3(3.02,.093,.044),"1e534c")
	for s in [-1.,1.]:
		var p:=table+Vector3(s*1.182,.048,.0)
		_candle(p,.417 if s<0 else .33,.112,"ffd99f")
		_candle(p+Vector3(-.124*s,0,.093),.214,.096,"a33839")
		_sprig(p+Vector3(-.035*s,.048,.167),-.92*s,.148)
		_sprig(p+Vector3(-.24*s,.039,.181),1.36*s,.126)
		_tube(p-Vector3(.386*s,-.014,.012),.327,.037,"ede2be",1.1)
		for i in 3:
			_tube(p+Vector3(-.38*s+.016*sin(4.*i),.045+.039*i,0),.19,.04,"c87637")
			_tube(p+Vector3(-.38*s+.016*sin(4.*i),.061+.039*i,0),.184,.013,"fbd897")
	for i in range(-11,12):
		var x:=i*.13
		_bulb(table+Vector3(x,-.119,.26),.029,"ffce77")

func _parcel(p:Vector3,w:float,h:float,c:String,ribbon:String)->void:
	var mid:=p+Vector3.UP*h*.5
	_block(mid,Vector3(w,h,w*.88),c)
	_block(mid+Vector3.UP*h*.4,Vector3(w+.022,h*.235,w*.88+.022),c)
	_block(mid,Vector3(w*.18,h+.023,w*.88+.029),ribbon)
	_block(mid,Vector3(w+.026,h+.025,w*.14),ribbon)
	for s in [-1.,1.]:
		_round(p+Vector3(.112*s*w,h+.04,0),Vector3(.307*w,.062,.103),ribbon,Basis(Vector3.BACK,.42*s))

func _portrait()->void:
	# 灯串两端垂下，中间给最高的帽子留空。
	for i in range(-30,31):
		var x:=i*.095
		var y:=1.617-.36*smoothstep(.86,1.67,absf(x))+.139*cos(x*4.)
		var p:=Vector3(x,y,-1.274)
		_round(p,Vector3(.264,.157,.213),"11463e")
		_round(p+Vector3(0.,-.019,.073),Vector3(.099,.209,.13),"246448" if i%2 else "2f7951",Basis(Vector3.BACK,.47 if i%2 else -.47))
		if i%2==0:
			_bulb(p+Vector3(0,-.108,.109),.062,"ffdf8a" if i%4 else "fff1c2")
		if absi(i)%6==3:_sprig(p+Vector3(0.,-.046,.142),.98,.116)
	for s in [-1.,1.]:
		_parcel(Vector3(1.79*s,.01,-1.02),.487,.408,"982735","e7a244")
		_parcel(Vector3(1.6*s,.01,-.701),.335,.253,"19706a","e9ba60")
		_parcel(Vector3(2.073*s,.01,-.732),.385,.3,"dda45f","943439")
		for i in 7:
			var p:=Vector3(s*1.723,1.222-.131*i,-1.28)
			_round(p,Vector3(.248,.281,.27),"1a5547")
			_sprig(p+Vector3(-.05*s,0,.12),.78*s,.153)
			if i%2==1:_bulb(p+Vector3(.05*s,.021,.171),.058,"ffedaa")

func _star(p:Vector3,r:float,tag:Vector2)->void:
	body.set_uv(tag)
	body.set_normal(Vector3.BACK)
	for i in 10:
		body.set_color(Color("ffdb64" if i%2 else "fff0a1"))
		for k in 3:body.add_index(next_vertex+k)
		next_vertex+=3
		body.add_vertex(p+Vector3.BACK*.043)
		for j in [i,i+1]:
			var a:float=j*PI/5.
			body.add_vertex(p+Vector3(sin(a),cos(a),0)*r*(.49 if j%2 else 1.))
	_halo(p+Vector3.BACK*.05,.43,.74,tag)

func _midnight()->void:
	var base:=Vector3(1.365,.0,-1.62)
	_tube(base+Vector3.UP*.115,.364,.23,"763f2f",1.24)
	for i in 5:
		var y:=.166+.155*i
		var r:=.684-.11*i
		var h:=.461-.041*i
		_tube(base+Vector3.UP*(y+h*.5),r*1.94,h,["103e38","11463e","19543e","205c43","276746"][i],.035)
		var count:=19-3*i
		for j in count:
			var a:=TAU*(j+.31*i)/count
			var rot:=Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,-.79)
			var v:=Vector3(sin(a),0,cos(a))
			_round(base+v*r*.742+Vector3.UP*(y+.104),Vector3(.255,.43-.048*i,.119),["1c6148","154f41","236749"][j%3],rot)
		for j in range(-count,count+1):
			var a:=PI*(j+.5*(i%2))/count
			if absf(a)>1.78:continue
			var y1:=y+.062+.034*sin(4.*a+.2*i)
			var v:=Vector3(sin(a),0,cos(a))
			var p:=base+Vector3.UP*y1+v*(r+.008)
			if j%4==1 or j%4==-3:
				_round(p,Vector3.ONE*.101,"ce342e" if i%2==0 else "f5b34c")
				_round(p+Vector3(-.014,.018,.043),Vector3.ONE*.017,"ffeaad")
				_tube(p+Vector3.UP*.052,.035,.023,"ca8848")
			elif j%2==0:_bulb(p,.054,"ffe695" if j%4==0 else "fff2cf",y1*.89)
	_star(base+Vector3.UP*1.079,.118,Vector2(2,1.29))
	_parcel(base+Vector3(-.383,.014,.564),.34,.246,"9f2a38","fab94c")
	_parcel(base+Vector3(.476,.014,.52),.351,.3,"b64439","efb253")
	_parcel(base+Vector3(.167,.014,.649),.334,.194,"25706c","f4b95b")
	# 窗边矮柜上的黄铜座钟，分针与时针叠在十二点。
	var p:=Vector3(-1.124,.448,-1.064)
	_block(p-Vector3.UP*.22,Vector3(.923,.47,.516),"713e35")
	_block(p,Vector3(.99,.07,.563),"a65e38")
	_block(p+Vector3(0,-.045,.262),Vector3(.948,.02,.022),"e0a05a")
	_puff(p+Vector3.UP*.091,Vector3(.544,.128,.265),"743929")
	for y in [-.154,-.337]:
		_block(p+Vector3(0.,y,.266),Vector3(.83,.146,.035),"954d32")
		_round(p+Vector3(0.,y,.292),Vector3(.057,.057,.049),"d78b38")
	var face:=p+Vector3.UP*.336
	var rot:=Basis(Vector3.RIGHT,PI*.5)
	_tube(face,.508,.201,"7c3d29",1.,rot)
	_tube(face+Vector3.BACK*.105,.475,.046,"e5a153",1.,rot)
	_tube(face+Vector3.BACK*.134,.416,.019,"ffdda1",1.,rot)
	for i in 12:
		var t:=TAU*i/12.
		_round(face+Vector3(.168*sin(t),.168*cos(t),.148),Vector3(.019,.035,.012),"69352d",Basis(Vector3.BACK,-t))
	_block(face+Vector3(.0,.069,.153),Vector3(.019,.169,.021),"613337")
	_round(face+Vector3.BACK*.168,Vector3.ONE*.043,"c97532")
	for s in [-1.,1.]:
		_candle(p+Vector3(.36*s,.036,.024),.214,.101,"efbb7c")
		_sprig(p+Vector3(.26*s,.077,.179),-.92*s,.145)
