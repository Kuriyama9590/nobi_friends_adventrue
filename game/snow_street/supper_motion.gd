extends Node3D
## 只读任务与角色骨架。物品消耗、分餐和洗碗由生活账本独立结算。
const Motion=preload("res://snow_street/bath_motion.gd")
const Library=preload("res://snow_street/winter_library.gd")
const Tableware=preload("res://snow_street/library/tableware.res")
const Cast=preload("res://nobi_study/friend_models.gd")
const POT=Vector3(14,1.692,4.93)
const VARIABLE:=["Ceramic","Drink","Snack","Garnish"]
var cooker:Node3D
var booster:Node3D
var ladle:Node3D
var steam:Node3D
var broth:Node3D
var cups:=[]
var bowls:=[]
var washing:=[]
var sink_rest:Transform3D
var liquid_rest:Transform3D
var spoon_tip:=Vector3.ZERO
var _ink:Dictionary
var _shared:Dictionary={}

# 和冬日家饰共用色板。釉面的明暗已随 Blender 原件保存在顶点颜色里。
func _paint(hex:String)->StandardMaterial3D:
	if not _ink.has(hex):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(hex)
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		if hex.length()==8:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_ink[hex]=mat
	return _ink[hex]

func piece(label:String,colors:Dictionary={})->Node3D:
	if colors.is_empty():return Library.make(Tableware,label,_shared)
	var inks:=_shared.duplicate()
	for role:String in colors:inks[role]=_paint(colors[role])
	return Library.make(Tableware,label,inks)

func setup(decor):
	_ink=decor.materials
	var glaze:=StandardMaterial3D.new()
	glaze.cull_mode=BaseMaterial3D.CULL_DISABLED
	glaze.vertex_color_use_as_albedo=true
	glaze.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared["Glaze"]=glaze
	var models:Dictionary=Tableware.get_meta("models")
	for group:Array in models.values():
		for node:Dictionary in group:
			for part:Array in node.parts:
				var role:String=part[1]
				if role not in VARIABLE and not _shared.has(role):_shared[role]=_paint(role)
	for hero:String in Cast.HEROES:
		var cup:=piece(hero+" 的杯子")
		var bowl:=piece(hero+" 的汤碗")
		add_child(cup)
		add_child(bowl)
		cups.append(cup)
		bowls.append(bowl)
	booster=piece("木踏凳")
	add_child(booster)
	booster.position=Vector3(14.18,1.433,4.19)
	cooker=piece("松绿汤锅")
	add_child(cooker)
	cooker.position=POT
	broth=cooker.get_node("Broth")
	steam=cooker.get_node("Steam")
	ladle=piece("长柄汤勺")
	cooker.add_child(ladle)

func puff(mist:Node3D,t:float,width:float):
	for j in 15:
		var v:=fposmod(t*.98+j*.193,1.)
		var b:Node3D=mist.get_child(j)
		b.position=Vector3((j%3-1)*width+.035*v*sin(6.*v+t*3.+j%3),v*.304,.022*cos(t*3.+j))
		b.scale=Vector3(.045,.095,.041)*(.02+sin(v*PI))

# 水池用独立实例。只拿第一只示范，其余碗和同桌喝汤用的 bowls 保持原样。
func restore_sink_bowl(item:Node3D)->void:
	item.transform=sink_rest
	var liquid:Node3D=item.get_node("Liquid")
	liquid.transform=liquid_rest
	liquid.show()

func sink(count:int)->void:
	for i in clampi(count,0,5):
		if i>=washing.size():
			var bowl:=piece(Cast.HEROES[i]+" 的汤碗")
			bowl.name="Wash%d"%i
			add_child(bowl)
			washing.append(bowl)
			bowl.position=Vector3([14.13,13.75,14.51,14.89,15.27][i],1.76,1.07)
			if i==0:
				sink_rest=bowl.transform
				liquid_rest=bowl.get_node("Liquid").transform
			for detail in ["Steam","Part05","Part06","Part07"]:bowl.get_node(detail).hide()
		washing[i].show()

func rinse(m:Node3D,u:float)->void:
	if washing.is_empty() or not washing[0].visible:return
	var item:Node3D=washing[0]
	# 先在池里斜倒残汤，左手扶住高边，右手沿内壁打圈。最后侧翻沥水再放回。
	# 用水槽作基准，矮个的手也能到碗沿，不把碗跟着两手抬到嘴边。
	var reach:=Motion.band(u,.16,.25,.77,.87)
	var lift:=Motion.band(u,.21,.29,.73,.83)
	var empty:=smoothstep(.19,.36,u)
	var scrub:=Motion.band(u,.34,.42,.58,.66)
	var drain:=Motion.band(u,.60,.68,.73,.82)
	var sweep:=TAU*8.*(u-.42)
	var small:=clampf((1.-m.scale.x/Cast.HOME_UNIT)/.42,0.,1.)
	# 面朝龙头，碗留在水池里。橙色只在低沿剩一小块，擦拭和倒扣时均露出白内壁。
	m.position+=Vector3(-.05-.042*small,0.,.042-.045*small)*reach
	m.rotation.y-=.33*reach
	var over_sink:=Vector3(14.12+.02*small,1.87-.012*small,1.10+.025*small)
	over_sink+=Vector3(.022*sin(sweep),-.055,.035)*scrub
	over_sink+=Vector3(.095,.018,-.055)*drain
	item.position=sink_rest.origin.lerp(over_sink,lift)
	item.rotation.z=lift*(1.23-.84*scrub+.71*drain)
	var liquid:Node3D=item.get_node("Liquid")
	liquid.visible=u<.36
	if liquid.visible:
		# 原网格的原点在碗心。绕低侧碗沿收小残汤，保留厚度和原高度。
		var fraction:=maxf(.01,1.-empty)
		liquid.transform=Transform3D(liquid_rest.basis.scaled_local(Vector3(fraction,1.,fraction)),liquid_rest.origin+Vector3.LEFT*.14*empty)
	var hold:=item.to_global(Vector3(.15,.005,.079))
	var wipe:=item.to_global(Vector3(.072*scrub*cos(sweep),.074-.031*scrub,.174-.144*scrub+.063*scrub*sin(sweep)))
	var left:Node3D=m.parts.left_hand
	var right:Node3D=m.parts.right_hand
	left.global_position=left.global_position.lerp(hold,reach)
	right.global_position=right.global_position.lerp(wipe,reach)

func reset():
	if not washing.is_empty() and washing[0].visible:restore_sink_bowl(washing[0])
	for item in washing:item.hide()
	cooker.hide()
	booster.hide()
	for i in 5:
		cups[i].hide()
		bowls[i].hide()

static func phase(a:Dictionary)->float:
	return clampf(1.-a.remaining/maxf(.01,a.tasks.front().duration),0.,1.)

static func pour_pose(pose:Dictionary,u:float,fruit:bool):
	var strength:=Motion.band(u,0.,.16,.91,1.)
	var drink:=Motion.band(u,.24,.36,.43,.54)+Motion.band(u,.6,.7,.77,.87)
	var blow:=Motion.band(u,.13,.19,.215,.28)
	pose.head=Transform3D(Basis(Vector3.RIGHT,.109*blow-.089*drink),Vector3(0,drink*3.,-2.*drink))
	for sign_x in [-1,1]:
		var hand:="left_hand" if sign_x<0 else "right_hand"
		var move:=Vector3(-sign_x*44.,-8.+8.*drink,123.) if fruit else Vector3(-sign_x*34.,3.+13.*drink,40.)
		pose[hand]=Transform3D(Basis.IDENTITY,move*strength)
	return drink

func sip(m:Node3D,i:int,u:float,drink:float,dish:String,t:float):
	var bowl:=dish=="胡萝卜浓汤"
	var n:Node3D=bowls[i] if bowl else cups[i]
	var f:=Motion.band(u,.01,.159,.91,1.)
	if f<.01:return
	n.show()
	var grip:Vector3=(m.parts.left_hand.global_position+m.parts.right_hand.global_position)*.5
	var size:=m.scale.x*211./1.06
	var basis_world:=m.global_basis.orthonormalized()
	n.global_position=grip+basis_world*Vector3(0,-.089+.014*drink if i==4 else -.068+.062*drink,.117 if bowl else .114)*size
	n.global_basis=basis_world*Basis(Vector3.RIGHT,-.41*drink).scaled_local(Vector3.ONE*size*f)
	var mist:=n.get_node("Steam")
	mist.visible=dish!="草莓牛奶"
	n.get_node("Liquid").visible=mist.visible
	if not bowl:n.get_node("Milk").visible=not mist.visible
	puff(mist,t,.048)

func stir(m:Node3D,u:float,t:float):
	var f:=Motion.band(u,0.,.14,.87,1.)
	if f<.01:return
	cooker.show()
	booster.show()
	booster.scale=Vector3(1.,1.+.254*(1.-m.scale.x*211./1.06)/.47,1.)
	cooker.scale=Vector3.ONE
	ladle.visible=u>.17 and u<.865
	broth.rotation.y=-u*10.
	puff(steam,t,.133)
	var lift:=Motion.band(u,.59,.73,.8,.912)
	var turn:=u*20.
	var grip:Vector3=m.parts.left_hand.global_position
	# 根据当前握点反求勺柄倾角。Yesbi 的手挂在头身共同关节，不能套用兔子的高度。
	var dy:=clampf(1.944+.019*sin(turn)+.185*lift-grip.y,-.5,.5)
	var dir:=Vector3(-.09+.193*cos(turn)*(1.-lift),0,1.).normalized()
	var a:=dir*sqrt(.54*.54-dy*dy)+Vector3.UP*dy
	a=a.normalized()
	ladle.global_transform=Transform3D(Basis(Quaternion(Vector3.BACK,a)),grip)
	spoon_tip=ladle.to_global(Vector3(0,.014,.54))
