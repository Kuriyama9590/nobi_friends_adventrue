extends Node3D
## 点心台。沿用样角原画单位，+Z 为镜头方向。每一拍都可直接采样或中断。
const S:=preload("res://nobi_study/friend_models.gd").HOME_UNIT
# 固定饼面边点（均在对应 _rim 轮廓上），把目标咬点直接送到嘴边，避免换顶点造成跳动。
const BITE_TIP:=Vector3(31.,0.,4.)
const BITE_BIG_N:=Vector3(-4.944,-15.217,4.)
const BITE_BIG_B:=Vector3(1.3565,26.6936,-4.)
const BITE_PUSH_B:=Vector3(11.1726,27.9137,4.)
const BITE_CHEW_N:=Vector3(22.,-3.,4.)
# Bobo 的五官会随侧脸向相机转，取点跟着实际镜头，避免饼干停在嘴角外。
var view:=Basis.looking_at(Vector3(0.,-.42,-2.66))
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
	var take:=smoothstep(.04,.34,u) if nibble else 0. if offer or phase=="follow" else 1.
	var tease:=_pulse(u,.22,.44,.63,.98) if again and offer else 0.
	var drag:=clampf(slide,-1.,1.)*lift*(1.-take)
	var turn:=smoothstep(.06,.93,u) if flip else 0. if offer or phase=="follow" or nibble else 1.
	var little:=_pulse(u,.177,.38,.47,.84) if nibble else 0.
	var first:=_pulse(u,.02,.20,.25,.46) if big else 0.
	var second:=_pulse(u,.06,.25,.32,.5) if push else 0.
	var wide:=_pulse(u,.54,.68,.78,1.) if push else 0.
	var moon:=smoothstep(.30,.64,u) if big else 0. if not after or back else 1.
	var bounce:=smoothstep(.01,.26,u) if push else 1. if after and back else 0.
	var pull:=smoothstep(.67,.82,u) if push else 1. if after and back else 0.
	# 推回分支的最后一口只给 Nobi；大口分支最后小块在 u=.76 给 Bobo，不共用咬合力矩。
	var last:=_pulse(u,0.,.19,.25,.49) if chew and back else 0.
	var relax:=smoothstep(.22,.88,u) if chew else 1. if rest else 0.
	var gaze:=smoothstep(.80,.96,u) if big else 1.-smoothstep(.30,.85,u) if chew and not back else 0.
	var beat:=sin(clock*2.1)
	var roll:=PI/5.*(turn+bounce)+PI*.2*wide-.1*drag+.31*last
	var frame:=Basis(Vector3.BACK,roll*(1.-moon))*Basis(Vector3.RIGHT,PI*turn-.09)*Basis(Vector3.UP,moon*PI)
	# 月牙从 Nobi 掌心横过来，Bobo 从另一端接住再举到嘴边。
	if big:
		var angle:=lerpf(roll,PI*.5,smoothstep(.23,.394,u))
		angle=lerpf(angle,PI,smoothstep(.616,.733,u))
		var pitch:=.645*smoothstep(.614,.737,u)
		frame=Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,angle)*Basis(Vector3.RIGHT,PI-.09)
	# 入口时把靠近 Bobo 的角稍稍转向嘴边，另一侧仍留在手里。
	if nibble or push:
		frame=Basis(Vector3.UP,-.65*(little if nibble else second))*frame
	var state:=0
	if (nibble and u>=.43) or flip or turn==1.:state=1
	if (push and u>=.29) or (after and back):state=2
	if (big and u>=.23) or (after and not back):state=3

	# 先定头部姿态与嘴位，再把该谁吃的那一口送到谁嘴边；双脸不做贴嘴靠近。
	var spring:=sin(TAU*clock/3.2-.4)*.006
	var sy_h:=1.+spring
	var sz_h:=.84*(1.-spring*.45)
	var skulls:Array[Vector3]=[]
	var heads:Array[Basis]=[]
	var mouths:Array[Vector3]=[]
	var bodys:Array[Vector3]=[]
	var nods:Array[float]=[]
	for i in 2:
		var n:=i==0
		var sign_x:=-1. if n else 1.
		var bite:=first+last if n else little+second
		var nod:=sin(clock*15.)*smoothstep(0.,.11,u)*(1.-relax) if chew else 0.
		var yaw:=.60+.28*bite+.13*gaze-.11*relax
		var tilt:=.026+.012*beat
		var pitch:=.058+.046*bite+.019*nod
		if not n:
			tilt+=.078*drag+.05*tease
			yaw+=.12*drag-.19*wide-.3*tease
			pitch-=.034*drag
		if n:tilt+=.07*pull*(1.-relax)*(1.-last)
		# 先摆脚和身体。低头、歪头都围绕衣领上的颈点，不能把头和身体分别挪向两边。
		var step:=1.-relax
		var shy:float=(pull*(1.-relax) if n else wide)+tease
		var shift:=2.*shy-2.6*bite
		var body:=Vector3(sign_x*(86.5-3.*step+shift),0.,-1.5+3.*bite)
		var head:=Basis(Vector3.BACK,-sign_x*tilt)*Basis(Vector3.UP,-sign_x*yaw)*Basis(Vector3.RIGHT,pitch)
		var neck:=Vector3(.0,60.+beat*.54-1.6*bite+1.3*nod,.0)
		var skull:=body+neck+head*Vector3(0.,49.,0.)
		skulls.append(skull)
		heads.append(head)
		bodys.append(body)
		nods.append(nod)
		var forward:=view.transposed()*head.z
		var angle:=0. if n else -forward.x*(.38-.63*(1.-smoothstep(.0,.76,forward.z)))
		var lips:=Vector3(94.*sin(angle)*(1.-spring*.5),-29.*sy_h,(73.*cos(angle)+(0. if n else 4.53))*sz_h)
		mouths.append(skull+head*lips)

	var snack:=Vector3(-55.+20.*lift+11.*drag-12.*tease,44.+17.*lift+beat,52.-5.*lift)
	snack=snack.lerp(Vector3(4.,58.+beat,27.),take)
	if nibble:
		snack=snack.lerp(mouths[1]-frame*BITE_TIP,little)
		snack+=Vector3(4.,-4.,-7.)*_pulse(u,.194,.25,.269,.348)
	snack=snack.lerp(Vector3(-14,65+beat,39),turn)
	snack.y+=3.*sin(turn*PI)
	snack.z-=11.*sin(turn*PI)
	if big:
		# Nobi 咬掉大半 → 意外看看一点剩余 → 手带饼干让给 Bobo → Bobo 在 u=.76 自己吃掉 → Nobi 空手比一点 → 相视笑。
		var p1:Vector3=mouths[0]-frame*BITE_BIG_N
		var p2:=Vector3(-15.,47.+beat,34.)
		var p3:=Vector3(.0,43.+beat,21.)
		var p4:Vector3=mouths[1]-frame*BITE_BIG_B
		var p5:=Vector3(4.,58.+beat,34.)
		var sn:=snack.lerp(p1,smoothstep(.02,.16,u))
		sn=sn.lerp(p2,smoothstep(.232,.414,u))
		sn=sn.lerp(p3,smoothstep(.432,.556,u))
		sn=sn.lerp(p4,smoothstep(.607,.74,u))
		sn+=Vector3(13.,-7.,-2.)*_pulse(u,.651,.678,.686,.718)
		snack=sn.lerp(p5,smoothstep(.77,.90,u))
	elif push:
		# Bobo 先咬一口，随后张嘴拉大时 Nobi 把饼干往自己一侧收回，两嘴不一起凑向饼干。
		var pb:Vector3=mouths[1]-frame*BITE_PUSH_B
		var base_after:=Vector3(-24.,60.+beat,42.)
		var p_startle:=base_after+Vector3(-6.,-6.,-11.)
		var sn:=snack.lerp(pb,_pulse(u,.05,.20,.33,.48))
		sn.z-=18.*(_pulse(u,.035,.111,.147,.193)+_pulse(u,.333,.377,.411,.48))
		sn=sn.lerp(p_startle,smoothstep(.48,.66,u))
		snack=sn.lerp(base_after,smoothstep(.78,.96,u))
	elif after:
		if back:
			# push 后饼干留在 Nobi 手里，直到 chew u=.22 由 Nobi 单独咬掉。
			var base_after:=Vector3(-24.,60.+beat,42.)
			var pnb:Vector3=mouths[0]-frame*BITE_CHEW_N
			snack=base_after.lerp(pnb,_pulse(u,.03,.17,.24,.38))
		else:
			snack=Vector3(4.,58.+beat,34.)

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
		var reach:=take if not n else 1.
		var skull:=skulls[i]
		var body:=bodys[i]
		var facing:=Basis(Vector3.UP,-sign_x*.51)
		var nod:=nods[i]
		var pose:={"head":Transform3D(facing.inverse()*heads[i],facing.inverse()*(skull-body)-Vector3.UP*109.)}
		for q in [-1.,1.]:
			var inside:bool=q!=sign_x
			var grip:=snack+Vector3(sign_x*19.,-15.+11.*sin(turn*PI),3.)
			if not inside:
				grip=Vector3(body.x+sign_x*23.,39.,54.)
				if n:grip=grip.lerp(snack+Vector3(-21,-14,10),1.-take)
			elif n:grip.x+=37.*(1.-take)
			if inside:grip.x+=8.*moon
			if inside and big:
				var tip:=Vector3(1.36,sign_x*26.69,-4.)
				var hold:=snack+frame*tip+Vector3(sign_x*8.,-3.,1.)
				if not n:
					hold=hold.lerp(snack+frame*Vector3(14.,-15.,-4.)+Vector3(4.,-2.,.0),smoothstep(.617,.725,u))
				grip=grip.lerp(hold,_pulse(u,.233 if n else .37,.41 if n else .50,.760,.927))
			if inside and n and (big or (after and not back)):
				# 让给 Bobo 后 Nobi 的手收回成空手，再用空手比“只剩这么一点”。
				var n_rel:=smoothstep(.563,.675,u) if big else 1.-smoothstep(.15,.65,u) if chew else 0.
				var gest:=_pulse(u,.76,.83,.92,.99) if big else 0.
				grip=grip.lerp(Vector3(body.x+25.,48.,44.),n_rel)+Vector3(14.*gest,15.*gest,8.*gest)
			if inside and not n and (push or (after and back)):
				# Bobo 张嘴收手时不跟着伸到 Nobi 嘴边，推回后也让 Nobi 单独吃最后一口。
				var wb:=smoothstep(.55,.74,u) if push else 1.
				grip=grip.lerp(Vector3(body.x-24.,40.,48.),wb)
			var hand:=Vector3(q*57,34,24).lerp(facing.inverse()*(grip-body),reach*(1.-relax))
			var dx:=minf(5.,absf(hand.z-10.)*.28)
			pose["left_hand" if q<0 else "right_hand"]=Transform3D(Basis.IDENTITY,hand-Vector3(q*(61.+dx),42.,10.))
		# 只用吃、嚼、笑和惊讶表情，不做贴嘴、嘟嘴或害羞贴近的表情。
		var cel:="smile"
		if n:
			if offer or phase=="follow":
				cel="puzzled" if tease>.4 else "smile"
			elif nibble:
				cel="puzzled" if u>.51 else "smile"
			elif flip:
				cel="puzzled" if u<.46 else "smile"
			elif big:
				if u<.23:cel="bite" if first>.3 else "smile"
				elif u<.33:cel="chew"
				elif u<.43:cel="wow"
				elif u<.50:cel="puzzled"
				elif u>=.88:cel="grin"
			elif push:
				cel="wow" if u>=.64 else "smile"
			elif chew:
				if back:
					if u<.22:cel="bite" if u>.06 else "smile"
					elif u<.80:cel="chew" if nod>0. else "munch"
					else:cel="smile"
				else:
					if u<.45:cel="grin"
					elif u<.68:cel="chew"
					else:cel="smile"
			elif rest:
				cel="beam"
		else:
			if tease>.25 and (offer or phase=="follow"):
				cel="yawn"
			elif nibble:
				if little>.42:cel="bite" if crunch<0 else "munch"
				elif u>.49:cel="chew"
			elif big:
				if u<.33:cel="smile"
				elif u<.45:cel="puzzled"
				elif u<.62:cel="smile"
				elif u<.76:cel="bite"
				elif u<.82:cel="chew"
				elif u<.88:cel="munch"
				else:cel="grin"
			elif push:
				if wide>.42:cel="yawn"
				elif second>.42:cel="bite" if crunch<0 else "munch"
				elif u>.31 and u<.49:cel="chew"
			elif chew:
				if back:
					cel="grin" if u>.86 else "smile"
				else:
					if u<.45:cel="grin"
					elif u<.62:cel="chew"
					else:cel="grin"
			elif rest:
				cel="grin"
		m.global_position=center+body*S
		m.global_rotation=Vector3(0,-sign_x*.51,0)
		m.animate(pose,cel,clock,false)
		points["nobi" if n else "bobo"]=center+skull*S
