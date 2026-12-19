extends RefCounted
## 山镇近景的草叶与野花。五种网格都以根点为原点、Y 向上、单位米，由 terrain._sow 以 MultiMesh 实例摆放。
## 顶点色沿用 Kit 的 sRGB：叶片、茎和萼片严格 g>r，花瓣与花心 r>=g，与 petal.gdshaderinc 的分类一致。
## 草簇不超过 32 个三角，花不超过 88 个。草根埋在地下约 3.5 厘米，花茎约 4 厘米，坡地上不露根。
const Kit=preload("res://mill_3d/kit.gd")
const UP:=Vector3.UP
const SHADE:=Color("3e6a38")
const LEAF:=Color("5a8a3e")
const FRESH:=Color("78a446")
const TENDER:=Color("a2c45a")
const STEM:=Color("66923f")
const CREAM:=Color("f8e9c4")
const MILK:=Color("fff5da")
const GOLD:=Color("f5ae2e")
const SUN:=Color("ffcf47")
const AMBER:=Color("e8852a")
const CORAL:=Color("ee7f7a")
const BLUSH:=Color("ffaf9f")
const TUFT:=[ # 方位角、根距、膝高、梢高、外展、半宽、叶色、扭角
	[12.,.03,.25,.32,.21,.024,FRESH,.25],
	[149.,.08,.23,.225,.19,.021,LEAF,-.9],
	[283.,.02,.12,.15,.13,.027,SHADE,.6],
	[55.,.06,.27,.335,.16,.019,TENDER,1.1],
	[196.,.09,.105,.14,.15,.028,LEAF,-.4],
	[331.,.05,.22,.285,.2,.022,FRESH,.85],
	[111.,.04,.145,.19,.16,.025,SHADE,-1.15],
	[244.,.03,.3,.335,.13,.018,TENDER,.1],
	[26.,.1,.11,.135,.11,.027,LEAF,-.65],
	[312.,.07,.3,.285,.22,.021,FRESH,.5],
]
const CLOVER:=[ # 叶柄顶、首片叶的方位角、大小
	[Vector3(.012,.058,.006),20.,1.],
	[Vector3(-.12,.046,.085),200.,.88],
]
const SPROUTS:=[ # 短草的方位角、根距、梢高、外展、半宽、叶色
	[70.,.04,.17,.07,.017,FRESH],
	[165.,.1,.13,.09,.019,LEAF],
	[230.,.03,.185,.05,.015,TENDER],
	[300.,.12,.14,.08,.018,SHADE],
	[20.,.07,.155,.06,.016,FRESH],
	[125.,.02,.125,.05,.018,LEAF],
]


## kind 0 弯草簇，1 三叶草和短草，2 雏菊，3 杯形花，4 花穗。其余编号按弯草簇处理。
static func make(parent:Node3D,kind:int) -> Mesh:
	var k=Kit.new()
	match kind:
		1:_clover(k)
		2:_daisy(k)
		3:_cup(k)
		4:_spike(k)
		_:_tuft(k)
	# 沿用原 _tuft 的做法：借 Kit.bake 成网，样品节点随即释放，不留进场景。
	var sample:MeshInstance3D=k.bake(parent)
	var mesh:=sample.mesh
	sample.free()
	return mesh


# 高低错落的弯草：十片草叶沿黄金角错开方位，梢高从 0.135 到 0.335，有两片在膝上再拱出去。
static func _tuft(k) -> void:
	for row:Array in TUFT:
		var out:=_dir(row[0])
		var far:=float(row[1]+row[4])
		var foot:Vector3=out*row[1]-UP*.035
		var knee:Vector3=out*lerpf(float(row[1]),far,.38)+UP*row[2]
		var tip:Vector3=out*far+UP*row[3]
		var side:Vector3=out.cross(UP).rotated(UP,row[7])*row[5]
		_blade(k,foot,knee,tip,side,row[6])


# 低矮的三叶草和短草：两株三叶草各由一片三角叶柄托起三片圆叶，六片短草在旁边补高。
static func _clover(k) -> void:
	for row:Array in CLOVER:
		var top:Vector3=row[0]
		var foot:=Vector3(top.x*.35,-.02,top.z*.35)
		var across:Vector3=(top-foot).cross(UP).normalized()*.007
		_face(k,foot-across,foot+across,top,across,STEM)
		for i in 3:
			var out:=_dir(row[1]+120.*i)
			_round_leaf(k,top,out*cos(.25)+UP*sin(.25),out.cross(UP),.054*row[2],.037*row[2],LEAF.lightened(.07*(i%2)))
	for row:Array in SPROUTS:
		var out:=_dir(row[0])
		var along:Vector3=out*row[3]+UP*(row[2]+.03)
		_kite(k,out*row[1]-UP*.03,along.normalized(),out.cross(UP),along.length(),row[4],Color(row[5]).darkened(.06),Color(row[5]).lightened(.06))


# 雏菊：五片基生叶，两根斜茎。乳白花瓣从根到尖略提亮，金心是六面的小穹顶，底下有绿萼压住接缝。
static func _daisy(k) -> void:
	_rosette(k,5,.14,.034,.47,0.)
	var tall:=_stalk(k,.462,_dir(29.),.075,.009)
	_cauline(k,tall,.46,206.,.062,.015)
	_daisy_head(k,tall,_dir(29.),0.,1.2)
	var low:=_stalk(k,.318,_dir(208.),.085,.009)
	_daisy_head(k,low,_dir(208.),22.,1.08)


static func _daisy_head(k,heart:Vector3,out:Vector3,spin:float,size:float) -> void:
	var f:=_frame(out,.39)
	var lift:Vector3=f.z*.004
	for i in 8:
		var radial:=_ring(f,spin+TAU*i/8.)
		var tangent:=f.z.cross(radial)
		var root:=heart+radial*.011*size+lift
		var waist:=heart+radial*.031*size+f.z*.006
		var tip:=heart+radial*.067*size+f.z*.009
		_shade(k,root,waist+tangent*.017*size,tip,f.z,CREAM,MILK,MILK)
		_shade(k,root,tip,waist-tangent*.017*size,f.z,CREAM,MILK,MILK)
	var apex:=heart+f.z*.014*size
	for i in 6:
		var a:=_ring(f,spin+TAU*i/6.)
		var b:=_ring(f,spin+TAU*(i+1)/6.)
		_face(k,heart+a*.0145*size+lift,heart+b*.0145*size+lift,apex,a+b+f.z*.25,GOLD.darkened(.1*(i%2)))
	_calyx(k,heart,f,.013*size,.002)


# 暖黄色杯形花：四片圆叶，两根斜茎。六片花瓣共用腰点立成杯，杯底深、杯沿浅，杯心是一圈琥珀色。
static func _cup(k) -> void:
	for i in 4:
		var out:=_dir(40.+90.*i)
		_round_leaf(k,-UP*.012,out*cos(.36)+UP*sin(.36),out.cross(UP),.09,.052,[LEAF,FRESH][i%2])
	var tall:=_stalk(k,.428,_dir(130.),.07)
	_cauline(k,tall,.5,340.,.058,.014)
	_cup_head(k,tall,_dir(130.),0.,1.35)
	var low:=_stalk(k,.318,_dir(-30.),.085)
	_cauline(k,low,.52,150.,.05,.012)
	_cup_head(k,low,_dir(-30.),15.,1.2)


static func _cup_head(k,heart:Vector3,out:Vector3,spin:float,size:float) -> void:
	var f:=_frame(out,.44)
	var deep:=SUN.darkened(.17)
	var pale:=SUN.lightened(.1)
	var root:PackedVector3Array=[]
	var waist:PackedVector3Array=[]
	var rim:PackedVector3Array=[]
	# 腰点落在相邻两片花瓣的半步角上，花瓣从杯底经两侧腰点连续立到杯沿。
	for i in 6:
		root.append(heart+_ring(f,spin+TAU*i/6.)*.012*size+f.z*.005)
		waist.append(heart+_ring(f,spin+TAU*(i+.5)/6.)*.027*size+f.z*.024*size)
		rim.append(heart+_ring(f,spin+TAU*i/6.)*.037*size+f.z*.036*size)
	for i in 6:
		_shade(k,root[i],waist[i-1],rim[i],f.z,deep,SUN,pale)
		_shade(k,root[i],rim[i],waist[i],f.z,deep,pale,SUN)
	var apex:=heart+f.z*.021*size
	for i in 6:
		var a:=_ring(f,spin+TAU*(i+.5)/6.)
		var b:=_ring(f,spin+TAU*(i+1.5)/6.)
		_face(k,heart+a*.016*size+f.z*.012,heart+b*.016*size+f.z*.012,apex,a+b+f.z*.3,AMBER.darkened(.12*(i%2)))
	_calyx(k,heart,f,.013*size,.004)


# 粉珊瑚花穗：五片基生叶，两根斜茎顶着一大一小两串穗。小花根部扎进穗轴，上下两唇展开后上扬，沿黄金角螺旋互叠。
static func _spike(k) -> void:
	_rosette(k,5,.115,.031,.36,10.)
	var tall:=_stalk(k,.29,_dir(24.),.07)
	_spike_head(k,tall,.235,17,.4)
	var low:=_stalk(k,.228,_dir(204.),.08)
	_spike_head(k,low,.125,8,1.9)


static func _spike_head(k,foot:Vector3,length:float,count:int,spin:float) -> void:
	var axis:Vector3=(foot+UP*.04).normalized()
	var tip:Vector3=foot+axis*length
	var x:=axis.cross(UP).normalized()
	var y:=x.cross(axis)
	var last:Vector3=foot+axis*(length-.022)
	# 穗轴是两片交叉的窄带，和穗一样是珊瑚色，只在花间缝隙里露出一点。
	for across:Vector3 in [x,y]:
		var w:Vector3=across*.013
		_quad(k,foot-w,foot+w,last+w*.4,last-w*.4,axis.cross(across),CORAL.darkened(.18))
	# 顶芽
	for i in 3:
		var u:=x.rotated(axis,TAU*i/3.+.5)
		var v:=x.rotated(axis,TAU*(i+1)/3.+.5)
		_face(k,last+u*.008,last+v*.008,tip+axis*.012,u+v,STEM.darkened(.04*(i%2)))
	# 小花：根在穗轴里，上唇斜向上扬，下唇平伸略短，唇口敞开。上下唇一深一浅，越靠上越小越粉。
	for j in count:
		var t:=float(j+.5)/count
		var radial:Vector3=x*cos(spin+j*2.4)+y*sin(spin+j*2.4)
		var side:=radial.cross(axis)
		var base:Vector3=foot.lerp(last,t)+radial*.003
		var span:=lerpf(.04,.02,t)
		var wide:=span*.66
		var tone:=CORAL.lerp(BLUSH,t*.7)
		var lift:Vector3=base+(radial*cos(lerpf(.85,1.05,t))+axis*sin(lerpf(.85,1.05,t)))*span
		var jaw:Vector3=base+(radial*cos(lerpf(.02,.25,t))-axis*sin(lerpf(.02,.25,t)))*span*.85
		_face(k,base,lift+side*wide,lift-side*wide,axis,tone.lightened(.18))
		_face(k,base,jaw-side*wide*.8,jaw+side*wide*.8,axis,tone.darkened(.1))


# 基部叶丛：count 片梭形叶从根点向外摊开并抬起 tilt 弧度，俯视镜头能看到叶面。
static func _rosette(k,count:int,length:float,width:float,tilt:float,spin:float) -> void:
	for i in count:
		var out:=_dir(spin+360.*i/count)
		var along:Vector3=out*cos(tilt)+UP*sin(tilt)
		_kite(k,-UP*.012,along,out.cross(UP),length*(.84+.16*(i%3)),width,[LEAF,SHADE,FRESH][i%3],[LEAF,FRESH,TENDER][i%3])


# 茎生叶：在花茎的 t 高处朝 az 方向斜出一片梭形叶，叶根落在茎轴上。
static func _cauline(k,top:Vector3,t:float,az:float,length:float,width:float) -> void:
	var out:=_dir(az)
	_kite(k,top*t-UP*.04*(1.-t),out*cos(.6)+UP*sin(.6),out.cross(UP),length,width,LEAF,FRESH)


# 斜茎：从埋在地下的根点伸到高 height、外移 reach 处，返回茎顶。radius 按花头大小配。
static func _stalk(k,height:float,out:Vector3,reach:float,radius:=.0065) -> Vector3:
	var top:=out*reach+UP*height
	_stem(k,-UP*.04,top,radius)
	return top


# 三棱茎只有侧面六个三角。根埋在地下，顶端没入花萼，两端不加端盖。
static func _stem(k,foot:Vector3,top:Vector3,radius:float) -> void:
	var axis:Vector3=(top-foot).normalized()
	var x:=axis.cross(UP).normalized()
	for i in 3:
		var u:=x.rotated(axis,TAU*i/3.)
		var v:=x.rotated(axis,TAU*(i+1)/3.)
		_quad(k,foot+u*radius,foot+v*radius,top+v*radius*.8,top+u*radius*.8,u+v,STEM.darkened(.05*(i%2)))


# 花萼：一圈五片绿萼从花瓣根部贴着花底收向茎顶，压住茎和花的接缝。rise 是萼沿沿花心法线抬起的高度。
static func _calyx(k,heart:Vector3,f:Basis,radius:float,rise:float) -> void:
	for i in 5:
		var a:=_ring(f,TAU*(i+.15)/5.)
		var b:=_ring(f,TAU*(i+1.15)/5.)
		_face(k,heart+a*radius+f.z*rise,heart+b*radius+f.z*rise,heart-f.z*.02,a+b-f.z,STEM.darkened(.04))


# 花头坐标系：z 是花心法线，从竖直向外倾 tilt 弧度；x 水平，y 在倾斜面内。
static func _frame(out:Vector3,tilt:float) -> Basis:
	var z:Vector3=UP*cos(tilt)+out*sin(tilt)
	var x:=out.cross(UP).normalized()
	return Basis(x,z.cross(x),z)


static func _ring(f:Basis,angle:float) -> Vector3:
	return f.x*cos(angle)+f.y*sin(angle)


static func _dir(deg:float) -> Vector3:
	return Vector3(cos(deg_to_rad(deg)),0.,sin(deg_to_rad(deg)))


# 一片弯草三个三角：根到膝的四边带折出中脊，膝到梢收成尖并提亮。
static func _blade(k,foot:Vector3,knee:Vector3,tip:Vector3,side:Vector3,hue:Color) -> void:
	_face(k,foot-side,foot+side,knee+side*.62,side.cross(knee-foot),hue.darkened(.05))
	_face(k,foot-side,knee+side*.62,knee-side*.62,side.cross(knee-foot),hue)
	_face(k,knee-side*.62,knee+side*.62,tip,side.cross(tip-knee),hue.lightened(.11))


# 梭形叶两个三角：根到一半处放宽，再收成尖。两半一深一浅，中脊像折过。
static func _kite(k,base:Vector3,dir:Vector3,side:Vector3,length:float,width:float,a:Color,b:Color) -> void:
	var mid:=base+dir*length*.52
	var tip:=base+dir*length
	_face(k,base,mid+side*width,tip,side.cross(dir),a)
	_face(k,base,tip,mid-side*width,side.cross(dir),b)


# 圆叶三个三角：叶柄处展开，两侧腰点和两片叶尖连成平圆的轮廓，中间一片提亮当叶斑。
static func _round_leaf(k,base:Vector3,dir:Vector3,side:Vector3,length:float,width:float,hue:Color) -> void:
	var face:=side.cross(dir)
	_face(k,base,base+dir*length*.5+side*width*.85,base+dir*length+side*width*.4,face,hue)
	_face(k,base,base+dir*length+side*width*.4,base+dir*length-side*width*.4,face,hue.lightened(.14))
	_face(k,base,base+dir*length-side*width*.4,base+dir*length*.5-side*width*.85,face,hue)


# 朝 out 的三角。Godot 以顺时针为正面，正面法线为 (c-a)×(b-a)，相反时交换 b、c。
static func _face(k,a:Vector3,b:Vector3,c:Vector3,out:Vector3,color:Color) -> void:
	if (c-a).cross(b-a).dot(out)<0.:k.tri(a,c,b,color)
	else:k.tri(a,b,c,color)


static func _quad(k,a:Vector3,b:Vector3,c:Vector3,d:Vector3,out:Vector3,color:Color) -> void:
	_face(k,a,b,c,out,color)
	_face(k,a,c,d,out,color)


# 三个顶点各带颜色，花瓣从根到尖渐变。绕序同 _face。
static func _shade(k,a:Vector3,b:Vector3,c:Vector3,out:Vector3,ca:Color,cb:Color,cc:Color) -> void:
	var start:int=k._vertices.size()
	if (c-a).cross(b-a).dot(out)<0.:
		k.tri(a,c,b,ca)
		k._inks[start+1]=cc
		k._inks[start+2]=cb
	else:
		k.tri(a,b,c,ca)
		k._inks[start+1]=cb
		k._inks[start+2]=cc
