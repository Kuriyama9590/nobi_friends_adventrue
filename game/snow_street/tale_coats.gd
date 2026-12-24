extends RefCounted
## coats 六句「多出来的那顶帽子」客厅调度。只摆角色、软衣袋与多出来的圣诞帽；
## 不碰 sim.people.look、art.clothes 或衣橱换装，不接管输入与进度。手爪一律走模型 IK 或原姿态。
const M=preload("res://snow_street/tale_market.gd")
const P=preload("res://snow_street/tale_presents.gd")
const Cast=preload("res://nobi_study/friend_models.gd")

const TOP_REST_Y:=0.157
const MOUTH_X:=-0.07
const BAG_EARLY_OFF:=Vector3(-0.22,0.,0.44)
const BAG_LATE_OFF:=Vector3(0.96,0.,0.09)
const BAG_EARLY_YAW:=-0.28
const BAG_LATE_YAW:=-0.12


# 软抽绳衣袋：所有软体、褶皱、袋口圈、提手和抽绳都放在 Squash 子节点里，压扁只缩放该子节点。
static func _ensure_bag(s,bag:Node3D)->void:
	if bag.get_child_count()>0:return
	s.props.kit=s.art
	var sq:=Node3D.new()
	sq.name="Squash"
	bag.add_child(sq)
	# 袋身层次与圆鼓下袋，避免白盘感
	s.props.bead(sq,Vector3(0.,.09,0.),Vector3(.56,.18,.34),"cbb895")
	s.props.bead(sq,Vector3(0.,.105,0.),Vector3(.54,.19,.32),"e7d6b8")
	s.props.bead(sq,Vector3(0.,.175,.025),Vector3(.44,.16,.28),"f1e5cd")
	for side in [-1.,1.]:
		s.props.bead(sq,Vector3(side*.155,.172,-.005),Vector3(.22,.15,.29),"e2d1b3" if side>0 else "f5ebd6")
	# 两侧小提手圈（略高于脚面）
	for side in [-1.,1.]:
		var ht:=TorusMesh.new()
		ht.inner_radius=.032
		ht.outer_radius=.048
		ht.rings=16
		ht.ring_segments=8
		var handle:MeshInstance3D=s.art.mesh_at(sq,ht,Vector3(side*.255,.2,0.),Vector3(.85,1.,.72),"f7ecd4")
		handle.rotation=Vector3(0.,0.,PI*.5)
	# 袋口抽褶、内口与小绒圈（位置全部在 Squash 内随压扁走）
	for k in 12:
		var a:=TAU*float(k)/12.
		var px:float=MOUTH_X+cos(a)*.145
		var pz:float=sin(a)*.11
		s.props.bead(sq,Vector3(px,.222,pz),Vector3(.044,.082,.042),"f7eedb" if k%2==0 else "d9c6a5")
	s.props.bead(sq,Vector3(MOUTH_X,.244,0.),Vector3(.19,.022,.155),"5a4148")
	var tm:=TorusMesh.new()
	tm.inner_radius=.095
	tm.outer_radius=.128
	tm.rings=24
	tm.ring_segments=10
	s.art.mesh_at(sq,tm,Vector3(MOUTH_X,.252,0.),Vector3(1.15,.62,.95),"fff2d8")
	# 袋口前侧红色抽绳蝴蝶结与垂带
	s.props.bead(sq,Vector3(MOUTH_X+.045,.245,.118),Vector3(.045,.035,.038),"c93b43")
	for side in [-1.,1.]:
		s.props.bead(sq,Vector3(MOUTH_X+.045+side*.034,.256,.122),Vector3(.068,.034,.036),"d8484f",side*.46)
		var tail:MeshInstance3D=s.props.block(sq,Vector3(MOUTH_X+.045+side*.026,.19,.142),Vector3(.02,.08,.012),"c93b43")
		tail.rotation=Vector3(-.12,0.,side*-.22)
	s.props.bead(sq,Vector3(MOUTH_X+.1,.158,.146),Vector3(.028,.03,.026),"f0bd4e")
	# 朝镜头正面的小松枝布贴
	s.props.block(sq,Vector3(.1,.082,.162),Vector3(.14,.07,.016),"337a63")
	s.props.bead(sq,Vector3(.1,.09,.172),Vector3(.02,.022,.012),"fff1d2")
	s.props.bead(sq,Vector3(.068,.074,.172),Vector3(.016,.018,.012),"d9484f")
	s.props.bead(sq,Vector3(.132,.074,.172),Vector3(.016,.018,.012),"d9484f")
	# 前四句袋内还露着衣服叠角，第 4 句起收掉
	var peek:=Node3D.new()
	peek.name="MouthCloth"
	sq.add_child(peek)
	var c0:MeshInstance3D=s.props.block(peek,Vector3(MOUTH_X-.035,.27,-.025),Vector3(.13,.045,.11),"c93b43")
	c0.rotation=Vector3(.18,-.12,.14)
	var c1:MeshInstance3D=s.props.block(peek,Vector3(MOUTH_X+.03,.282,.018),Vector3(.12,.04,.10),"2c7a62")
	c1.rotation=Vector3(-.14,.16,-.1)


# 试戴和手持共用同一顶圣诞帽的版型。试戴跟着右耳，选好衣服就交还衣橱接管。
static func _ensure_hat(s,hat:Node3D,on_ear:=false)->void:
	if hat.get_child_count()>0:return
	var w=s.art.wardrobe
	var old_cloth:Node3D=w.cloth
	var old_hero:String=w.hero
	var old_fruit:bool=w.fruit
	var old_girl:bool=w.girl
	var piece:=Node3D.new()
	piece.name="HatPiece"
	w.hero="Nobi"
	w.fruit=false
	w.girl=true
	w.cloth=piece
	w._hat(1,1)
	w.cloth=old_cloth
	w.hero=old_hero
	w.fruit=old_fruit
	w.girl=old_girl
	if not on_ear:
		piece.position=Vector3(-.03,0.,0.)
		piece.rotation=Vector3.ZERO
		piece.scale=Vector3.ONE*Cast.HOME_UNIT*Cast.RATIO[0]
	hat.add_child(piece)


# 五套折好的衣服从局部 y=0 往上叠，方便整叠由 Bibi 双手托在臂弯里。
static func _ensure_stack(s,stack:Node3D)->void:
	if stack.get_child_count()>0:return
	s.props.kit=s.art
	var colors:=["b84a52","466e8c","3b8a70","c98b4b"]
	for i in 4:
		var y:float=.017+i*.035
		s.props.block(stack,Vector3(0.,y,0.),Vector3(.32,.032,.24),colors[i])
		s.props.block(stack,Vector3(0.,y+.01,.1),Vector3(.32,.01,.024),"f7e8cc")
	var top:=Node3D.new()
	top.name="TopFold"
	top.position=Vector3(0.,TOP_REST_Y,0.)
	stack.add_child(top)
	s.props.block(top,Vector3.ZERO,Vector3(.32,.034,.24),"d63e48")
	s.props.block(top,Vector3(0.,.012,.1),Vector3(.32,.012,.026),"fff0d2")
	s.props.bead(top,Vector3(.1,.02,0.),Vector3(.038,.016,.038),"f2c14e")


static func _hat_basis(yaw:float,pitch:float,roll:float)->Basis:
	return Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,roll)


# 与 M._player 相同地叠加 reply_motion，但允许给指定手一个初始姿势（IK 会保留其手掌朝向）。
# lean 为模型绕自身前后轴的小幅侧身倾，先于所有 P._ik1 写入，让 IK 在侧身后坐标系里求值。
static func _actor(s,i:int,x:float,z:float,yaw:float,face:String,nod:float,tilt:float,turn:float,pose:Dictionary={},lean:float=0.)->Node3D:
	var hint:Vector2=s.reply_motion(i)
	var m:Node3D=P._actor_at(s,i,s.base.x+x,s.base.z+z,s.base.y,yaw,face,pose,nod+hint.x,tilt+hint.y,turn)
	if lean!=0.:
		m.rotation.z=lean
	return m


static func paint(s)->void:
	if s==null or s.art==null or s.props==null:return
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	s.place(6.5,4.25,3.8,1.8,.5)
	var line:int=clampi(int(s.line),0,5)
	var choosing:bool=line==4 and s.hot=="clothes"
	var gy:float=s.base.y

	# 衣袋：0–3 句在 Bobo 身前地毯上；第 4 句起压扁靠在 Nobi 右侧，且不压任何角色的脚。
	var bag:Node3D=s.props.item(s.art,"coats_bag","tale_coats_bag")
	_ensure_bag(s,bag)
	var sq:Node3D=bag.get_node("Squash")
	var bag_pos:Vector3=s.base+BAG_EARLY_OFF
	var bag_yaw:float=BAG_EARLY_YAW
	if line<4:
		sq.scale=Vector3(1.,.92,1.)
		sq.get_node("MouthCloth").visible=true
	elif choosing:
		sq.scale=Vector3(1.04,.78,1.02)
		sq.get_node("MouthCloth").visible=false
	else:
		var flat_f:float=M._step(s,0.,.55)
		sq.scale=Vector3(lerpf(1.04,1.08,flat_f),lerpf(.78,.68,flat_f),lerpf(1.02,1.05,flat_f))
		sq.get_node("MouthCloth").visible=false
	if line>=4:
		bag_pos=s.base+BAG_LATE_OFF
		bag_yaw=BAG_LATE_YAW
	P._put(bag,bag_pos,Basis(Vector3.UP,bag_yaw),1.)

	var stack:Node3D
	if line>=4:
		stack=s.props.item(s.art,"coats_stack","tale_coats_stack")
		_ensure_stack(s,stack)

	var hat:Node3D=s.props.item(s.art,"coats_hat","tale_coats_hat")
	_ensure_hat(s,hat)

	var m0:Node3D
	var m1:Node3D
	var m2:Node3D
	var m3:Node3D
	var m4:Node3D
	var eye:Vector3
	var look:Vector3
	var lens:float=40.
	var tag:String=""

	match line:
		0:
			# 错落弧线 + 侧身相对，不再一排立正
			m2=_actor(s,2,-1.42,-.22,.44,"smile",.01,.02,.08,{},.02)
			m1=_actor(s,1,-.38,.12,.34,"wow",lerpf(.035,-.015,M._step(s,0.,.8)),.03,.12,{},-.04)
			m0=_actor(s,0,.56,.18,-.34,"smile",.01,-.02,-.12,{},.03)
			m3=_actor(s,3,1.36,-.06,-.4,"smile",.01,0.,-.08)
			m4=_actor(s,4,2.14,.3,-.48,"beam",0.,0.,-.06)
			eye=Vector3(6.88,gy+1.8,8.4)
			look=Vector3(6.8,gy+.46,4.32)
			tag="coats_hat_group"
		1,2:
			# 中间两句切 Bobo / Nobi 双人近景；两人位置与前后句连续，只由镜头收近
			m1=_actor(s,1,-.38,.12,.3,"beam" if line==1 else "smile",.02 if line==1 else -.01,.03,.12,{},-.045)
			m0=_actor(s,0,.56,.18,-.3,"smile" if line==1 else "beam",.01,.03 if line==1 else .04,-.14 if line==1 else -.1,{},.045)
			eye=Vector3(6.52,gy+1.48,7.15)
			look=Vector3(6.56,gy+.436,4.5)
			lens=38.
			tag="coats_two_hat"
		3:
			# Nobi 指自己耳侧 + 微微歪头去看，另一只手保持原姿态
			m2=_actor(s,2,-1.42,-.22,.44,"beam",.01,.02,.1,{},.02)
			m1=_actor(s,1,-.38,.12,.34,"grin",.02,.02,.12,{},-.035)
			m0=_actor(s,0,.56,.18,-.34,"smile",-.01,.11,-.12,{"left_hand":Transform3D(Basis(Vector3.BACK,-.45),Vector3.ZERO)},.035)
			m3=_actor(s,3,1.36,-.06,-.4,"smile",.01,.02,-.08)
			m4=_actor(s,4,2.14,.3,-.48,"beam",0.,.01,-.05)
			eye=Vector3(6.88,gy+1.8,8.4)
			look=Vector3(6.8,gy+.46,4.32)
			tag="coats_ear_group"
		4:
			eye=Vector3(6.88,gy+1.82,8.45)
			look=Vector3(6.8,gy+.46,4.32)
			if choosing:
				m2=_actor(s,2,-1.5,-.11,.32,"beam",0.,.03,.1)
				m1=_actor(s,1,-.52,.35,.14,"smile",.01,0.,-.08)
				m0=_actor(s,0,.36,.09,-.04,"smile",-.01,-.02,-.1,{},-.075)
				m3=_actor(s,3,1.47,.09,-.3,"smile",.01,.02,-.06,{},.03)
				m4=_actor(s,4,2.12,.37,-.38,"beam",0.,.02,-.1)
				tag="coats_clothes_group"
			else:
				# Banban 是这句说话人：指着压扁的软袋问 Nobi，两人交换目光
				m2=_actor(s,2,-1.5,-.11,.34,"smile",.01,.01,.1)
				m1=_actor(s,1,-.52,.35,.16,"smile",.01,0.,.08)
				m0=_actor(s,0,.36,.09,-.04,"beam",.03,-.03,.12,{},-.075)
				m3=_actor(s,3,1.47,.09,-.3,"smile",.02,.04,-.12,{},.04)
				m4=_actor(s,4,2.12,.37,-.38,"beam",0.,.02,-.08)
				tag="coats_clothes_group"
		_:
			# 末句 Nobi 看角：仍轻靠袋口，右爪搭袋边、左爪自然贴身，不做悬空远爪
			eye=Vector3(6.88,gy+1.82,8.45)
			look=Vector3(6.8,gy+.46,4.32)
			m2=_actor(s,2,-1.5,-.11,.32,"grin",.01,.02,.12)
			m1=_actor(s,1,-.52,.35,.16,"smile",.01,.02,.1)
			m0=_actor(s,0,.36,.09,-.06,"wow",-.05,-.04,.16,{},-.07)
			m3=_actor(s,3,1.47,.09,-.28,"beam",.02,.1,-.12,{},.05)
			m4=_actor(s,4,2.12,.37,-.4,"beam",0.,.01,-.12)
			tag="coats_horns_group"

	var head:Node3D=m0.parts.head
	if (line<4 or choosing) and not head.has_node("HatRight") and not head.has_node("Hat"):
		var worn:Node3D=s.props.item(s.art,"coats_hat","tale_coats_worn")
		_ensure_hat(s,worn,true)
		worn.global_transform=head.global_transform

	if line<4:
		# Bobo 一只手举红帽在两人中间胸前：只用模型 IK 驱动右爪，帽跟实际爪位走；另一爪保持原姿态。
		var lt:Vector3=Vector3(39.,43.,40.)
		if line==0:
			lt=Vector3(39.,lerpf(40.,42.,M._step(s,0.,.75)),40.)
		elif line==2:
			lt=Vector3(40.,40.,40.)
		P._ik1(s,1,1,m1.to_global(lt))
		var paw_b:Vector3=P._paw(m1,1)
		var hb:=_hat_basis(m1.rotation.y*.4,-.15,.05)
		var hat_c:Vector3=paw_b+hb*Vector3(.18,-.01,.03)
		P._put(hat,hat_c,hb,1.)
		if line==3:
			P._ik1(s,0,-1,m0.to_global(Vector3(-62.,56.,22.)))
	else:
		# 衣袋已在 Nobi 与 Banban 之间贴地摆定：Nobi 右爪轻搭袋左边、Banban 左爪指/搭袋右边，全部经 IK。
		P._ik1(s,0,1,sq.to_global(Vector3(-.24,.25,.05)))
		P._ik1(s,3,-1,sq.to_global(Vector3(.24,.25,-.02)))
		if not choosing and line==4:
			m3.parts.left_hand.rotation.z-=.32

		# 换好后两顶帽子已经戴在耳朵上，衣服也穿在大家身上了。
		if not choosing and s.sim.people[0].look==11:
			hat.hide()
			stack.hide()
			s.aim_at(eye,look,lens)
			s.line_color=tag
			return
		# Bobo 双手在胸前捧住多出来的帽子，帽子放在两爪实际中点。
		P._ik1(s,1,-1,m1.to_global(Vector3(-28.,46.,38.)))
		P._ik1(s,1,1,m1.to_global(Vector3(28.,46.,38.)))
		var hb_b:=_hat_basis(.04,-.18,0.)
		var hat_b:Vector3=(P._paw(m1,-1)+P._paw(m1,1))*.5+Vector3(0.,.015,0.)
		P._put(hat,hat_b,hb_b,1.)

		# Bibi 双爪托住五套叠衣：选择时轻轻托起展示，选完落回臂弯，整叠随爪位走。
		var fold_y:float=lerpf(44.,49.,M._step(s,0.,.6)) if choosing else lerpf(49.,45.,M._step(s,0.,.55))
		P._ik1(s,2,-1,m2.to_global(Vector3(-34.,fold_y,36.)))
		P._ik1(s,2,1,m2.to_global(Vector3(34.,fold_y,36.)))
		var pmid:Vector3=(P._paw(m2,-1)+P._paw(m2,1))*.5
		P._put(stack,pmid+Vector3(0.,-.06,0.),Basis(Vector3.UP,m2.rotation.y),1.)

	s.aim_at(eye,look,lens)
	s.line_color=tag
