extends RefCounted
## 五版外景里的藤架、菜畦和睡莲。只向 outdoors.gd 传入的 Kit 追加顶点；
## 落点、木架、土畦、碰撞和随机序列仍由 outdoors.gd 决定，这里的变化量全部由编号推出。
## 叶与花的 UV.x 记负的摆幅米数，根部为 0，共用 plants.gdshader 的轻风；
## 藤条、叶球、根肩、果实和浮叶不带摆幅，保持固定。
const UP:=Vector3.UP
const Weights=preload("res://mill_hills/plant_weights.gd")
const BARK:=Color("75663f")
const LEAF:=Color("558446")
const STEM:=Color("5f7d46")
const VIOLET:=Color("8d5cae")
const PALE:=Color("dcc3ee")
const BUD:=Color("e4e6c8")
const WRAP:=Color("5d8d45")
const HEAD:=Color("b5cf85")
const ORANGE:=Color("e2782c")
const FROND:=Color("4f8a3c")
const VINE:=Color("3f7a3c")
const PETIOLE:=Color("7a9a4a")
const PAD:=Color("4f8b47")
const RIM:=Color("6ea552")
const EDGE:=Color("4a743d")
const CUT:=Color("7a6448")
const CREAM:=Color("fff1ec")
const BLUSH:=Color("f7b9c8")
const PINK:=Color("f39bb4")
const DEEP:=Color("e97f9f")
const POLLEN:=Color("f5c542")


# 0..1 的稳定伪随机，只由两个整数决定，同一根藤、同一株菜每次生成都一样。
static func _roll(a:int,b:int) -> float:
	var s:=sin(a*12.9898+b*78.233)*43758.5453
	return s-floorf(s)


# 朝 out 的三角。Godot 以顺时针为正面，正面法线为 (c-a)×(b-a)，相反时交换 b、c。
static func _face(k,a:Vector3,b:Vector3,c:Vector3,out:Vector3,ink:Color) -> void:
	if (c-a).cross(b-a).dot(out)<0.:k.tri(a,c,b,ink)
	else:k.tri(a,b,c,ink)


static func _quad(k,a:Vector3,b:Vector3,c:Vector3,d:Vector3,out:Vector3,ink:Color) -> void:
	_face(k,a,b,c,out,ink)
	_face(k,a,c,d,out,ink)


# a、b 之间的窄带，half 是半宽向量，带面朝 out。
static func _ribbon(k,a:Vector3,b:Vector3,half:Vector3,out:Vector3,ink:Color) -> void:
	_quad(k,a-half,a+half,b+half,b-half,out,ink)


# 两片交叉的窄带当茎，从侧面和正面都看得到。
static func _stem(k,a:Vector3,b:Vector3,width:float,ink:Color) -> void:
	var axis:Vector3=(b-a).normalized()
	var one:=axis.cross(UP if absf(axis.y)<.98 else Vector3.RIGHT).normalized()
	var two:=one.cross(axis).normalized()
	_ribbon(k,a,b,one*width,two,ink)
	_ribbon(k,a,b,two*width,one,ink.darkened(.1))


# 梭形叶或花瓣两个三角：根到腰放宽，再收成尖。两半一深一浅，中缝像折过。
# side 是与 dir 垂直的半宽方向，sag 让梢端离开叶面。
static func _kite(k,root:Vector3,dir:Vector3,side:Vector3,length:float,width:float,sag:Vector3,deep:Color,pale:Color) -> void:
	var front:=side.cross(dir).normalized()
	var waist:=root+dir*length*.5
	var tip:=root+dir*length+sag
	_face(k,root,waist+side*width,tip,front,deep)
	_face(k,root,tip,waist-side*width,front,pale)


# 羽状叶：叶轴两侧各排 pairs 对小叶，顶生一片，叶面大致朝上，小叶梢端略垂。
static func _pinnate(k,root:Vector3,dir:Vector3,length:float,pairs:int,tone:Color,reach:float) -> void:
	var first:int=k._vertices.size()
	var along:=dir.normalized()
	var side:=along.cross(UP).normalized()
	var front:=side.cross(along).normalized()
	var tip:=root+along*length
	_ribbon(k,root,tip,side*.007,front,tone.darkened(.32))
	for n in pairs+1:
		var joint:=root+along*(length*(1. if n==pairs else .24+.25*n))
		var span:=length*(.44-.08*n)
		if n==pairs:
			_kite(k,joint,along,side,span,span*.46,-front*span*.12,tone.lightened(.08),tone.lightened(.2))
			continue
		# 侧生小叶近乎横出，宽接近长，整片羽叶的轮廓比叶轴宽。半宽方向与小叶垂直，左右两片不交叉。
		for hand:float in [-1.,1.]:
			var out:=(along*.3+side*hand*.954).normalized()
			var light:=.05+.05*(n%2)
			_kite(k,joint,out,out.cross(front).normalized(),span,span*.46,-front*span*.2,tone.lightened(light),tone.lightened(light+.09))
	Weights.leaf(k,first,root,tip,reach)


# 柱脚的攀藤：细藤贴着柱面绕两周多，根部落土；沿藤伸出五片羽状叶，越高的叶摆幅越大。
static func climber(k,foot:Vector3,height:float,radius:float,post:int) -> void:
	var spin:=_roll(post,11)*TAU
	var turn:=4.6*PI
	var previous:=Vector3.ZERO
	for i in 19:
		var t:=i/18.
		var a:=spin+t*turn
		var p:=foot+Vector3(cos(a),0.,sin(a))*radius+UP*(t*(height-.14))
		if i>0:
			var out:=Vector3(cos(a-turn/36.),0.,sin(a-turn/36.))
			_ribbon(k,previous,p,(p-previous).cross(out).normalized()*.012,out,BARK.lightened(.04*(i%2)))
		previous=p
	for n in 5:
		var t:=.2+.17*n
		var out:=Vector3(cos(spin+t*turn),0.,sin(spin+t*turn))
		var root:=foot+out*radius+UP*(t*(height-.14))
		var dir:=out.rotated(UP,.9-_roll(post,n)*1.8)+UP*(.5+.3*_roll(post,n+7))
		_pinnate(k,root,dir,.3+.1*_roll(post,n+3),2,LEAF.lightened(.04*n),.04+.03*t)


# 檩条顶面的藤：左右小幅扭动的细带，把各节叶串成一列。
static func runner(k,a:Vector3,b:Vector3,row:int) -> void:
	var along:=b-a
	var side:=Vector3(along.z,0.,-along.x).normalized()
	var previous:=a+UP*.082
	for i in 7:
		var p:=a.lerp(b,(i+1)/7.)+side*.045*sin((i+1)*1.9+row*2.4)+UP*.082
		_ribbon(k,previous,p,side*.011,UP,BARK.lightened(.04*(i%2)))
		previous=p


# 棚顶一节的叶簇：五片羽状叶沿圆周错开，相邻檩条再转半格；长短、仰角随节变化，根部留在檩条上。
static func frond(k,node:Vector3,row:int,col:int) -> void:
	var cell:=row*7+col
	for n in 5:
		var az:float=n*TAU/5.+(_roll(cell,n*3)-.5)*.7+(.63 if row%2==1 else 0.)
		var rise:=.12+.34*_roll(cell,n*3+1)
		var length:=.46+.14*_roll(cell,n*3+2)
		_pinnate(k,node+UP*.02,Vector3(cos(az),0.,sin(az))+UP*rise,length,3,LEAF.lightened(.03*(col%3)),length*.17)


# 垂花：挂在棚顶的花串，上宽下窄，越靠下越淡，末端一枚淡色花芽。
# 每层三朵宽瓣依次错开，花瓣下垂并盖住下一层，连成一串而不是一条虚线。挂点固定，梢端摆幅最大。
static func raceme(k,top:Vector3,drop:float,row:int,col:int) -> void:
	var first:int=k._vertices.size()
	var cell:=row*7+col
	var tiers:=7+int(drop*4.5)
	var twist:=_roll(cell,21)*TAU
	var bottom:=top-UP*drop
	_stem(k,top,bottom,.007,STEM)
	for n in tiers:
		var t:float=(n+.5)/tiers
		var joint:=top.lerp(bottom,t)
		var tone:=VIOLET.lerp(PALE,t*.9)
		for b in 3:
			var a:=twist+n*2.4+TAU*b/3.+(_roll(cell,n*3+b)-.5)*.5
			var out:=Vector3(cos(a),0.,sin(a))
			var span:=(drop*.13*pow(1.-t,.75)+.04)*(.85+.3*_roll(cell,b*7+n))
			_kite(k,joint+out*.004,(out-UP*.5).normalized(),out.cross(UP),span,span*.78,-UP*span*.32,tone.darkened(.06),tone.lightened(.1))
	_kite(k,top.lerp(bottom,.95),-UP,Vector3(cos(twist),0.,sin(twist)),.06,.03,Vector3.ZERO,BUD.darkened(.1),BUD)
	Weights.bend(k,first,top.y,-drop,.107)


# kind 0 卷心菜，1 胡萝卜，2 南瓜。fruit 为真时南瓜结果。
static func crop(k,base:Vector3,kind:int,col:int,row:int,side:float,fruit:bool) -> void:
	var seed:=col*13+row*5+int(side)
	match kind:
		1:_carrot(k,base,seed)
		2:_pumpkin(k,base,seed,fruit)
		_:_cabbage(k,base,seed)


# 卷心菜：五片外叶贴着叶球向上包，叶缘和尖端向外翘起，中间一颗圆鼓的淡绿叶球。
# 外叶两半一深一浅，像沿中脉折过。
static func _cabbage(k,base:Vector3,seed:int) -> void:
	var first:int=k._vertices.size()
	var spin:=_roll(seed,1)*TAU
	for n in 5:
		var out:=Vector3.RIGHT.rotated(UP,spin+n*TAU/5.)
		var across:=out.cross(UP)
		var lift:=.012*_roll(seed,n)
		var root:=base+out*.07
		var mid:=base+out*.1+UP*(.1+lift)
		var tip:=base+out*.19+UP*(.2+lift)
		var left:=base+out*.13+across*.1+UP*(.125+lift)
		var right:=base+out*.13-across*.1+UP*(.125+lift)
		var deep:=WRAP.lightened(.03*(n%3))
		_face(k,root,mid,left,UP,deep.darkened(.05))
		_face(k,left,mid,tip,UP,deep.darkened(.05))
		_face(k,root,tip,mid,UP,deep.lightened(.08))
		_face(k,root,mid,right,UP,deep.lightened(.08))
	var ring:=PackedVector3Array()
	var belly:=PackedVector3Array()
	var crown:=PackedVector3Array()
	for i in 6:
		var d:=Vector3(cos(spin+i*TAU/6.),0.,sin(spin+i*TAU/6.))
		ring.append(base+d*.064+UP*.028)
		belly.append(base+d*.1+UP*.09)
		crown.append(base+d*.068+UP*.15)
	var apex:=base+UP*.172
	for i in 6:
		var j:=(i+1)%6
		var pale:=HEAD.lightened(.05*(i%2))
		_quad(k,ring[i],belly[i],belly[j],ring[j],ring[i]-base+UP*.03,pale.darkened(.05))
		_quad(k,belly[i],crown[i],crown[j],belly[j],belly[i]-base+UP*.06,pale.darkened(.02))
		_face(k,crown[i],apex,crown[j],UP,pale)
	Weights.bend(k,first,base.y,.2,.035)


# 胡萝卜：土面露出半径 .08、高 .06 的橙色圆帽状根肩，四根细梗从帽顶撑起羽状细叶。
static func _carrot(k,base:Vector3,seed:int) -> void:
	var spin:=_roll(seed,2)*TAU
	var rim:=PackedVector3Array()
	var shoulder:=PackedVector3Array()
	for i in 8:
		var d:=Vector3(cos(spin+i*TAU/8.),0.,sin(spin+i*TAU/8.))
		rim.append(base+d*.08-UP*.006)
		shoulder.append(base+d*.052+UP*.044)
	var cap:=base+UP*.06
	for i in 8:
		var j:=(i+1)%8
		var ink:=ORANGE.lightened(.04*(i%2))
		_quad(k,rim[i],shoulder[i],shoulder[j],rim[j],rim[i]-base+UP*.02,ink)
		_face(k,shoulder[i],cap,shoulder[j],UP,ink.lightened(.05))
	# 根肩固定，只有帽顶生出的叶随风。
	var first:int=k._vertices.size()
	for n in 4:
		var out:=Vector3.RIGHT.rotated(UP,spin*.7+n*TAU/4.)
		var root:=base+UP*.05
		var top:=root+out*(.15+.05*_roll(seed,n))+UP*(.2+.07*_roll(seed,n+9))
		var axis:Vector3=(top-root).normalized()
		var across:=axis.cross(UP).normalized()
		var front:=across.cross(axis).normalized()
		_ribbon(k,root,top,across*.004,front,FROND.darkened(.1))
		for pair in 4:
			var last:=pair==3
			var t:=.46+.15*pair
			var joint:=root.lerp(top,t)
			var span:=.062-.009*pair
			var reach:=joint+axis*(span*.75)+UP*span*.3
			if last:
				_face(k,joint-axis*.012,reach,joint+across*.009,front,FROND.lightened(.16))
				continue
			for hand:float in [-1.,1.]:
				_face(k,joint,root.lerp(top,t+.12),reach+across*hand*span,front,FROND.lightened(.05+.04*(pair%2)))
	Weights.bend(k,first,base.y+.05,.3,.055)


# 南瓜：三片带柄的大圆叶撑开，结果时叶下多一只带棱的橙瓜。瓜贴着畦面，不随风摆。
static func _pumpkin(k,base:Vector3,seed:int,fruit:bool) -> void:
	var first:int=k._vertices.size()
	var spin:=_roll(seed,3)*TAU
	for n in 3:
		var out:=Vector3.RIGHT.rotated(UP,spin+n*TAU/3.)
		var top:=base+out*.17+UP*(.2+.05*_roll(seed,n))
		_ribbon(k,base+out*.012,top,(top-base).cross(out).normalized()*.007,out,PETIOLE)
		_leaf(k,top,out,out.cross(UP),.15+.03*_roll(seed,n+5),n)
	Weights.bend(k,first,base.y,.26,.065)
	if fruit:_gourd(k,base,seed)


# 圆叶六个三角：远端下垂，近端上翘，叶面像浅勺，相间的扇面略分深浅。
static func _leaf(k,heart:Vector3,out:Vector3,across:Vector3,radius:float,n:int) -> void:
	var edge:=PackedVector3Array()
	for i in 6:
		var d:=out*cos(i*TAU/6.)+across*sin(i*TAU/6.)
		edge.append(heart+d*radius-UP*d.dot(out)*radius*.36+UP*.012)
	var mid:=heart+UP*.02
	for i in 6:
		_face(k,mid,edge[i],edge[(i+1)%6],UP,VINE.lightened(.035*(i%2)+.02*(n%2)))


# 带棱的扁瓜：八瓣相间收窄，底面埋进畦土一厘米，顶上留一截瓜柄。
static func _gourd(k,base:Vector3,seed:int) -> void:
	var a:=_roll(seed,4)*TAU
	var center:=base+Vector3(cos(a),0.,sin(a))*.12+UP*.074
	var top:=PackedVector3Array()
	var belly:=PackedVector3Array()
	for i in 8:
		var rib:=1.-.09*(i%2)
		var d:=Vector3(cos(i*TAU/8.),0.,sin(i*TAU/8.))*rib
		top.append(center+Vector3(d.x*.058,.075,d.z*.058))
		belly.append(center+Vector3(d.x*.118,0.,d.z*.118))
	var pole:=center+UP*.086
	var under:=center-UP*.084
	for i in 8:
		var j:=(i+1)%8
		var ink:=ORANGE.lightened(.03*(i%2))
		_face(k,pole,top[i],top[j],UP,ink)
		_quad(k,top[i],belly[i],belly[j],top[j],belly[i]-center+UP*.02,ink)
		_face(k,belly[i],under,belly[j],-UP,ink.darkened(.08))
	_stem(k,pole-UP*.01,pole+UP*.045,.011,PETIOLE.darkened(.15))


# 一株睡莲：叶面比锚点低两厘米，侧缘只露出不到四厘米。浮叶的缺口朝向和大小随编号变化，
# bloom 为真时叶心开一朵花。
static func lily(k,at:Vector3,seed:int,bloom:bool) -> void:
	var top:=at-UP*.02
	_pad(k,top,.3+.07*_roll(seed,5),seed)
	if bloom:_waterlily(k,top+UP*.012,seed)


# 浮叶：缺一片楔形，内环平贴水面，外环略抬，缺口两侧的叶缘翘起，裙边垂到水面以下两厘米。
static func _pad(k,at:Vector3,radius:float,seed:int) -> void:
	var notch:=deg_to_rad(44.+_roll(seed,6)*20.)
	var step:=(TAU-notch)/8.
	var start:=_roll(seed,7)*TAU+notch*.5
	var inner:=PackedVector3Array()
	var outer:=PackedVector3Array()
	for i in 9:
		var d:=Vector3(cos(start+step*i),0.,sin(start+step*i))
		inner.append(at+d*radius*.52)
		outer.append(at+d*radius+UP*(.034 if i==0 or i==8 else .014))
	for i in 8:
		var d:Vector3=(outer[i]-at).slide(UP).normalized()
		_face(k,at,inner[i],inner[i+1],UP,PAD.darkened(.03*(i%2)))
		_quad(k,inner[i],outer[i],outer[i+1],inner[i+1],UP,PAD.lerp(RIM,.3+.2*(i%2)))
		_quad(k,outer[i],outer[i]-UP*.06,outer[i+1]-UP*.06,outer[i+1],d,EDGE)
	for i in [0,8]:
		var d:Vector3=(outer[i]-at).slide(UP).normalized()
		_quad(k,at,outer[i],outer[i]-UP*.06,at-UP*.06,d.cross(UP)*(-1. if i==0 else 1.),CUT)


# 花：三层花瓣由外到内抱拢，外层近白，内层粉，中间露出金色的花心。
static func _waterlily(k,heart:Vector3,seed:int) -> void:
	var first:int=k._vertices.size()
	var spin:=_roll(seed,8)*TAU
	_petals(k,heart,spin,8,.2,.058,.36,BLUSH,CREAM,UP*.012)
	_petals(k,heart,spin+.39,6,.165,.05,.8,PINK,BLUSH,Vector3.ZERO)
	_petals(k,heart,spin+.2,4,.12,.042,1.18,DEEP,PINK,Vector3.ZERO)
	for i in 6:
		var a:=spin+i*TAU/6.
		_face(k,heart+UP*.05,heart+Vector3(cos(a),0.,sin(a))*.04+UP*.016,heart+Vector3(cos(a+TAU/6.),0.,sin(a+TAU/6.))*.04+UP*.016,UP,POLLEN.lightened(.06*(i%2)))
	Weights.bend(k,first,heart.y,.14,.04)


# 一圈花瓣：tilt 是离水平面的仰角，sag 让外层花瓣的梢端上翘。
static func _petals(k,heart:Vector3,spin:float,count:int,length:float,width:float,tilt:float,deep:Color,pale:Color,sag:Vector3) -> void:
	for i in count:
		var out:=Vector3.RIGHT.rotated(UP,spin+i*TAU/count)
		var dir:=(out*cos(tilt)+UP*sin(tilt)).normalized()
		_kite(k,heart+out*.014,dir,out.cross(UP),length,width,sag,deep,pale.lightened(.04*(i%2)))
