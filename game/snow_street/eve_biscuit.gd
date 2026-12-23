extends Node3D
## 点心台。沿用样角原画单位，+Z 为镜头方向。每一拍都可直接采样或中断。
const S:=preload("res://nobi_study/friend_models.gd").HOME_UNIT
var slide:=0.
var again:=false
var returned:=false
var biscuit:MeshInstance3D
var shapes:Array[ArrayMesh]=[]
var points:={}
var crumbs:Array[MeshInstance3D]=[]

# 烤边、糖霜和两面都用同一条真实切口。缺口跟着翻面，不依赖机位。
static func _rim(state:int)->PackedVector2Array:
	var poly:=PackedVector2Array()
	if state==3:
		# 大口以后，保留弧面上第一颗小牙印。
		for i in 41:
			var a:=lerpf(-1.42,1.42,i/40.)
			var p:=Vector2(-3.+29.*cos(a),27.*sin(a))
			p.x-=4.*maxf(0.,1.-absf(p.y)*.18)
			poly.append(p)
		for i in range(1,32):
			var t:=PI*i/32.
			poly.append(Vector2(1.36+9.*sin(t),26.69*cos(t)))
		return poly
	for i in 5:
		var angle:=TAU*i/5.
		if (i==0 and state>=1) or (i==1 and state==2):
			for p in [Vector2(24,-5),Vector2(22,-3),Vector2(22.5,0),Vector2(21,2),Vector2(24,5)]:
				poly.append(p.rotated(angle))
		else:
			for p in [Vector2(30,-2),Vector2(31,0),Vector2(30,2)]:
				poly.append(p.rotated(angle))
		poly.append(Vector2(16,0).rotated(angle+PI/5.))
	return poly

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,col:Color)->void:
	st.set_color(col)
	for v in [a,b,c]:st.add_vertex(v)

static func _disk(st:SurfaceTool,p:PackedVector2Array,z:float,color:Color)->void:
	var idx:=Geometry2D.triangulate_polygon(p)
	for i in range(0,idx.size(),3):
		for j in 3:
			var a:=p[idx[i+j]]
			st.set_color(color)
			st.add_vertex(Vector3(a.x,a.y,z))

static func _bake(state:int)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim:=_rim(state)
	for i in rim.size():
		var a:=Vector3(rim[i].x,rim[i].y,-4.)
		var b:=Vector3(rim[i-1].x,rim[i-1].y,-4.)
		var h:=Vector3.BACK*8.
		var col:=Color("a7512a").lerp(Color("e99c4c"),clampf(.5+(a.x-b.x)*.04,0.,1.))
		_tri(st,a,b,b+h,col)
		_tri(st,b+h,a+h,a,col)
	for side in [-1.,1.]:
		_disk(st,rim,4.*side,Color("ac5225"))
		for inset in Geometry2D.offset_polygon(rim,-1.55):
			_disk(st,inset,4.15*side,Color("ffbf54"))
		for inset in Geometry2D.offset_polygon(rim,-3.6):
			_disk(st,inset,4.3*side,Color("fff3cb"))
		for inset in Geometry2D.offset_polygon(rim,-5.25):
			_disk(st,inset,4.45*side,Color("f4a63b"))
		if state==3:continue
		for i in 6:
			var dot:=PackedVector2Array()
			var pos:=Vector2.ZERO if i==5 else Vector2(10,0).rotated(TAU*i/5.)
			for k in 12:dot.append(pos+Vector2(3.8 if i==5 else 1.7,0).rotated(TAU*k/12.))
			_disk(st,dot,4.65*side,Color("e65142") if i==5 else Color("fff7df"))
	return st.commit()

func _setup()->void:
	biscuit=MeshInstance3D.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	for i in 4:shapes.append(_bake(i))
	biscuit.material_override=mat
	add_child(biscuit)
	for i in 4:
		var piece:=MeshInstance3D.new()
		piece.mesh=BoxMesh.new()
		var crumb_mat:=StandardMaterial3D.new()
		crumb_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		crumb_mat.albedo_color=Color("ffc362") if i%2==0 else Color("cd7634")
		piece.material_override=crumb_mat
		add_child(piece)
		crumbs.append(piece)

static func _pulse(u:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,u)*(1.-smoothstep(c,d,u))

func anchors()->Dictionary:
	return points.duplicate()

func release(_models:Array)->void:
	points.clear()
	if biscuit:biscuit.hide()
	for c in crumbs:c.hide()

func paint(models:Array,center:Vector3,phase:String,u:float,clock:float)->void:
	if shapes.is_empty():_setup()
	u=clampf(u,0.,1.)
	var offer:=phase=="offer"
	var nibble:=phase=="nibble"
	var flip:=phase=="flip"
	var push:=phase=="push"
	var big:=phase=="big"
	var chew:=phase=="chew"
	var rest:=phase=="rest"
	var after:=chew or rest
	var back:=push or (after and returned)
	var lift:=smoothstep(0.,.92,u) if offer else 1.
	var take:=smoothstep(.04,.41,u) if nibble else 0. if offer or phase=="follow" else 1.
	var tease:=_pulse(u,.22,.44,.63,.98) if again and offer else 0.
	var drag:=clampf(slide,-1.,1.)*lift*(1.-take)
	var turn:=smoothstep(.06,.93,u) if flip else 0. if offer or phase=="follow" or nibble else 1.
	var little:=_pulse(u,.08,.38,.47,.84) if nibble else 0.
	var first:=_pulse(u,.02,.20,.25,.46) if big else 0.
	var moon:=smoothstep(.30,.64,u) if big else 0. if not after or back else 1.
	var bounce:=smoothstep(.01,.26,u) if push else 1. if after and back else 0.
	var second:=_pulse(u,.06,.25,.32,.5) if push else 0.
	var wide:=_pulse(u,.54,.68,.78,1.) if push else 0.
	var pull:=smoothstep(.67,.82,u) if push else 1. if after and back else 0.
	var meeting:=smoothstep(.56,.79,u) if big else 1.-smoothstep(.01,.36,u) if chew and not back else 0.
	var last:=_pulse(u,0.,.19,.25,.49) if chew and back else 0.
	var relax:=smoothstep(.22,.88,u) if chew else 1. if rest else 0.
	var beat:=sin(clock*2.1)
	var snack:=Vector3(-56.+34.*lift+12.*drag-17.*tease,44.+20.*lift+beat,55.-12.*lift)
	snack=snack.lerp(Vector3(9,68+beat,35),take)
	snack=snack.lerp(Vector3(-14,65+beat,39),turn)
	snack.y+=7.*sin(turn*PI)
	snack+=Vector3(-1,3,-4)*first+Vector3(19,0,9)*moon+Vector3(3,7,-10)*meeting
	snack+=Vector3(23,3,-4)*bounce+Vector3(-30,-6,7)*pull+Vector3(21,8,-7)*last
	var roll:=PI/5.*(turn+bounce)+PI*.2*wide-.1*drag+.31*last
	var frame:=Basis(Vector3.BACK,roll*(1.-moon))*Basis(Vector3.RIGHT,PI*turn-.09)*Basis(Vector3.UP,moon*PI)
	var state:=0
	if (nibble and u>=.43) or flip or turn==1.:state=1
	if (push and u>=.29) or (after and back):state=2
	if (big and u>=.23) or (after and not back):state=3
	biscuit.mesh=shapes[state]
	biscuit.visible=not (rest or (big and u>=.76) or (chew and (not back or u>=.22)))
	biscuit.global_transform=Transform3D(frame.scaled(Vector3.ONE*S),center+snack*S)
	points.biscuit=biscuit.global_position
	var crunch:=-1.
	var edge:=Vector3.RIGHT*27.
	if nibble:crunch=(u-.43)*2.
	if push:crunch=(u-.29)*3.6
	if big:
		crunch=(u-.23)*3.6
		edge.x=-17.
		if u>=.76:
			crunch=(u-.76)*3.6
			edge.x=0.
	if chew and back:
		crunch=(u-.22)*2.4
		edge.x=0.
	for j in crumbs.size():
		var c:=crumbs[j]
		c.visible=crunch>=0. and crunch<.33
		if c.visible:
			c.global_position=biscuit.global_position+(edge+Vector3((j-1.5)*39.*crunch,36.*j*crunch-740.*crunch*crunch,9.+27.*crunch))*S
			c.rotation=Vector3(j,crunch*10.,j+crunch*8.)
			c.scale=Vector3.ONE*S*(3.1-.25*j)*(1.-smoothstep(.18,.33,crunch))
	for i in 2:
		var m=models[i]
		var n:=i==0
		var sign_x:=-1. if n else 1.
		var bite:=first+last if n else little+second+last
		var nod:=sin(clock*15.)*smoothstep(0.,.11,u)*(1.-relax) if chew else 0.
		var reach:=take if not n else 1.
		var yaw:=.84+.17*bite+.445*meeting-.14*relax
		var tilt:=.045+.04*beat
		var pitch:=.16-.12*meeting+.025*nod
		if not n:
			tilt+=.19*drag+.08*tease
			yaw+=.12*drag-.19*wide-.3*tease
			pitch-=.14*drag-.09*moon*(1.-meeting)*(1.-relax)
		if n:tilt+=.16*pull*(1.-relax)*(1.-last)
		var skull:=Vector3(sign_x*(91.-8.*bite-11.*last-29.*meeting+4.*relax),111.+beat-3.*bite+2.*nod,-12.+18.*bite)
		skull.x+=sign_x*(7.*tease if n else -6.*wide)
		skull.z+=21.*meeting
		if not n:skull.y-=6.*drag-4.*absf(drag)
		var body:=Vector3(sign_x*(64.+8.*relax+7.*(1.-reach)),0,7.+8.*(1.-take) if n else 7.)
		var facing:=Basis(Vector3.UP,-sign_x*.42)
		var head:=Basis(Vector3.BACK,-sign_x*tilt*(1.-meeting))*Basis(Vector3.UP,-sign_x*yaw)*Basis(Vector3.RIGHT,pitch)
		var pose:={"head":Transform3D(facing.inverse()*head,facing.inverse()*(skull-body)-Vector3.UP*109.)}
		for q in [-1.,1.]:
			var inside:bool=q!=sign_x
			var grip:=snack+Vector3(sign_x*19.,-15.+11.*sin(turn*PI),3.)
			if not inside:
				grip=Vector3(body.x+sign_x*23.,39.,54.)
				if n:grip=grip.lerp(snack+Vector3(-21,-14,10),1.-take)
			elif n:grip.x+=37.*(1.-take)
			if inside:grip.x+=8.*moon*(1.-meeting)
			var hand:=Vector3(q*57,34,24).lerp(facing.inverse()*(grip-body),reach*(1.-relax))
			var dx:=minf(5.,absf(hand.z-10.)*.28)
			pose["left_hand" if q<0 else "right_hand"]=Transform3D(Basis.IDENTITY,hand-Vector3(q*(61.+dx),42.,10.))
		var cel:="smile"
		if n:
			if (nibble and u>.51) or (flip and u<.46) or tease>.4:cel="puzzled"
			if first>.3:cel="bite" if u<.23 else "chew"
			if big and u>.28:cel="chew" if u<.49 else "smile"
			if push and u>.68:cel="wow"
			if chew and back and u<.22:cel="bite" if last>.4 else "wow"
		else:
			if tease>.25 or wide>.42:cel="yawn"
			elif bite>.42:cel="bite" if crunch<0 else "munch"
			elif (nibble and u>.49) or (push and u>.31 and u<.49):cel="chew"
			elif big and u>.25 and u<.58:cel="puzzled"
			elif big and u>=.58 and u<.76:cel="grin"
		if meeting>.96:cel="kiss" if big and u<.88 else "shy"
		if chew and ((not back and u>.11) or u>.22):cel="chew" if nod>0. or u>.79 else "munch"
		if rest:cel="beam" if n else "grin"
		m.global_position=center+body*S
		m.global_rotation=Vector3(0,-sign_x*.42,0)
		m.animate(pose,cel,clock,false)
		points["nobi" if n else "bobo"]=center+skull*S
