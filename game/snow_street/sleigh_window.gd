extends RefCounted
## 重看也用同一张通铺和原角色模型，避免移动正在外头散步的队伍。
const Cast=preload("res://nobi_study/friend_models.gd")
const Shop=preload("res://snow_street/fitting_room.gd")
const Bed=preload("res://snow_street/bed_frame.gd")
const Gift=preload("res://snow_street/sleigh_box.gd")
const SILL=preload("res://snow_street/sleigh_dawn.gd").SILL
const SLEEVE_ROOT:=Vector3(.98,1.94,-1.51)
var stage:Node3D
var cast:Array[Node3D]=[]
var present:Gift
var mitten:Node3D
var shade:Node3D

var powder:Node3D

var pane:Node3D

func build(root:Node3D,game,mats:Dictionary)->void:
	stage=Gift.at(root,"Upstairs")
	Bed.build(stage)
	var linen:=game.art.rooms.get_node("Sleeping").duplicate(0) as Node3D
	stage.add_child(linen)
	linen.show()
	for i in 5:
		var m:=Cast.make(i)
		stage.add_child(m)
		m.scale=Vector3.ONE*Cast.HOME_UNIT*Cast.RATIO[i]
		m.animate({},"sleep",0.,false)
		if m.surface:m.surface.set_shader_parameter("environment_tint",Vector3(.934,.846,.88))
		cast.append(m)
	var cache:={}
	var b=Shop.Builder.new(cache)
	# 小屋二楼。落在玻璃外侧的雪不会飘到被子上。
	b.box(Vector3(6.,4.012,3.54),Vector3(12.,.15,8.),"a2725b")
	for j in 31:
		b.box(Vector3(6.,4.097,(j+.5)*.23),Vector3(12.,.027,.224),"c69778" if j%4 else "d4a077")
	b.box(Vector3(6.,4.76,1.),Vector3(11.5,1.06,.164),"8c5140")
	b.box(Vector3(6.,7.76,1.),Vector3(11.5,.73,.164),"d9986a")
	for side:float in [-1.,1.]:
		b.box(Vector3(6.+side*3.854,6.27,1.),Vector3(3.75,2.51,.166),"eeb389")
		b.box(Vector3(6.+side*4.52,5.9,3.519),Vector3(.143,3.66,5.15),"da9c7c")
		for j in 7:
			b.box(Vector3(6.+side*(2.37+j*.31),6.32,1.094),Vector3(.019,2.442,.02),"d79574")
		for col in 6:
			var x:=6.+side*(1.936+col*.129)
			var off:=.076*cos(col*PI)
			b.ball(Vector3(x,6.501,1.29+off),Vector3(.298,2.946,.256),"195262" if col%2 else "227080")
			b.ball(Vector3(x,5.638,1.224+off),Vector3(.299,.833,.217),"176072" if col%2 else "277888")
		b.ball(Vector3(6.+side*2.234,5.941,1.281),Vector3(.958,.142,.473),"d1a24a")
		b.box(Vector3(6.+side*1.996,6.322,1.085),Vector3(.107,2.344,.2),"6f4138")
		Shop._holly(b,Vector3(6.+side*2.09,5.934,1.537),1.19,Basis(Vector3.BACK,-.35*side))
	for x:float in [4.99,7.01]:
		b.box(Vector3(x,6.329,1.011),Vector3(.081,2.37,.137),"733f35")
	for y:float in [5.251,6.502,7.433]:
		b.box(Vector3(6.,y,1.),Vector3(4.097,.077,.124),"7a4237")
		b.box(Vector3(6.,y+.032,1.052),Vector3(4.101,.014,.022),"efa958")
	for i in 36:
		var x:=3.27+.156*i
		var y:=7.194-.294*absf(sin(i*PI/12.))
		if i>0:b.rod(Vector3(x-.156,7.194-.294*absf(sin((i-1)*PI/12.)),1.401),Vector3(x,y,1.401),.012,"463b3b")
		if i%2==1:
			b.ball(Vector3(x,y-.024,1.401),Vector3(.041,.069,.041),"fff5aa","glow",true)
			b.halo(Vector3(x,y-.032,1.442),Vector3.BACK,.207,.202,"ffb14a",.43)
	# 与早晨同一只红盒、松枝和窗沿。落雪上的蹄印只在踩过之后出现。
	b.box(SILL+Vector3(0,-.04,-.02),Vector3(1.69,.073,.534),"895037")
	b.box(SILL+Vector3(0,-.016,-.02),Vector3(1.72,.032,.55),"d69b63")
	for i in 5:Shop._holly(b,SILL+Vector3(-.72+.079*i,.026,-.032+i*.023),.71,Basis(Vector3.RIGHT,-.87)*Basis(Vector3.BACK,.56))
	# 薄雪沿着窗框外缘堆起，中间有一处刚好搁得下礼盒的空处。
	for j in 28:
		var x:=5.148+.066*j
		b.ball(Vector3(x,5.237,.942+.066*sin(j)),Vector3(.195,.071+.036*sin(2.231*j),.317),"d5e2fb","solid",true)
	var lamp:=Vector3(4.586,5.242,1.372)
	b.cyl(lamp+Vector3.UP*.036,Vector3(.28,.077,.28),"934826")
	b.cyl(lamp+Vector3.UP*.205,Vector3(.051,.317,.051),"d0843b")
	b.cyl(lamp+Vector3.UP*.391,Vector3(.381,.253,.381),"ffa85a",.67,Basis.IDENTITY,"glow")
	b.torus(lamp+Vector3.UP*.264,.391,.022,"ffe584")
	b.torus(lamp+Vector3.UP*.511,.266,.016,"fbba69")
	b.halo(lamp+Vector3(0,.357,.194),Vector3.BACK,.771,.738,"ffac51",.76)
	b.finish(stage,mats,[])
	pane=Gift.at(stage,"Pane",Vector3(7.008,5.29,1.03))
	b=Shop.Builder.new(cache)
	for x:float in [-1.994,-.023]:
		b.box(Vector3(x,.562,.0),Vector3(.047,1.132,.049),"84453b")
	for y:float in [.021,1.113]:
		b.box(Vector3(-1.018,y,0.),Vector3(1.98,.044,.052),"985642")
	b.box(Vector3(-1.011,.579,0.),Vector3(1.901,1.051,.011),"c6e1ff",Basis.IDENTITY,"glass")
	b.finish(pane,mats,[])
	powder=Gift.at(stage,"Hoofprint",SILL)
	b=Shop.Builder.new(cache)
	for j in 5:b.ball(Vector3(.425+j*.067,.012,-.04+sin(j*.28)*.092),Vector3(.145,.041,.144),"ebefff","solid",true)
	for j in 2:b.ball(Vector3(.517+j*.055,.033,-.006),Vector3(.046,.006,.087),"8d97b1","solid",false,Basis(Vector3.UP,-.27+j*.405))
	b.finish(powder,mats,[])
	present=Gift.new()
	stage.add_child(present)
	present.build(true,mats)
	present.show_box(0.,0.,0.)
	present.rotation.y=-.24
	present.scale=Vector3.ONE*.84
	shade=Gift.at(stage,"ParcelShadow",SILL+Vector3.UP*.002)
	b=Shop.Builder.new(cache)
	b.ball(Vector3.ZERO,Vector3(.596,.006,.323),"855338")
	b.finish(shade,mats,[])
	mitten=Gift.at(stage,"RightMitten")
	create_mitten(mitten,cache,mats,true)

func create_mitten(m:Node3D,cache:Dictionary,mats:Dictionary,at_window:=false)->void:
	var b=Shop.Builder.new(cache)
	# 和雪橇上的同一只松绿手套。指尖钩住蝴蝶结顶上的环。
	var cuff:=Vector3(.14,.164,-.153)
	if at_window:
		# 窗外从高处伸手，整段袖子延出画顶。烟囱俯拍仍从侧面屈肘。
		b.rod(cuff,SLEEVE_ROOT,.284,"c92a35")
	else:
		b.rod(Vector3(.505,.492,-.624),cuff,.274,"c92a35")
		b.rod(Vector3(.451,.461,-.539),Vector3(.807,.64,-1.646),.298,"d92f3c")
	var turn:=Basis(Quaternion(Vector3.UP,Vector3(.4,.38,-.546).normalized()))
	var wrist:=Vector3(.128,.141,-.132)
	b.ball(wrist,Vector3(.317,.17,.317),"ffedce","solid",false,turn)
	for j in 11:
		var a:=TAU*j/11.
		b.ball(wrist+turn*Vector3(.11*cos(a),0.,.11*sin(a)),Vector3.ONE*.103,"ffeccc","solid",true)
	b.ball(Vector3(.017,.086,-.064),Vector3(.298,.218,.209),"136151","solid",false,Basis(Vector3.BACK,.418))
	b.ball(Vector3(-.039,.061,.029),Vector3(.162,.096,.112),"268670","solid",false,Basis(Vector3.BACK,.229))
	b.torus(Vector3(.081,.109,-.082),.233,.019,"e5a14a",turn)
	Gift.star(b,Vector3(.041,.126,.038),.044,"ffc74f")
	b.finish(m,mats,[])

func pose(t:float,soft:bool)->void:
	var opening:=smoothstep(21.55,22.74,t)*(1.-smoothstep(27.,28.46,t))
	pane.position.y=5.29+1.13*opening
	powder.visible=t>19.16
	for i in 5:
		var k:float=Cast.RATIO[i]
		var m=cast[i]
		var breath:=0. if soft else sin(t*1.94+i*.977)
		var twitch:=sin((t-20.82)*11.)*smoothstep(20.82,20.98,t)*(1.-smoothstep(21.09,21.53,t)) if i==2 and not soft else 0.
		m.position=Vector3(3.+i*1.5,4.66+.17*k+.014*breath,1.948+.762*k)
		m.rotation=Vector3(-1.41,.04*sin(i*2.7),twitch*.073)
		if i==2:
			m.animate({},"sleep",t,false)
			var hinge:Vector3=m.Shapes.EAR_HINGE
			var rot:=Basis(Vector3.RIGHT,-.193*twitch)*Basis(Vector3.BACK,.097*twitch)
			for mat in [m.surface,m.outline]:
				mat.set_shader_parameter("ear_motion",Transform3D(rot,hinge-rot*hinge))
	present.visible=t>=22.35
	mitten.visible=t>=22.35 and t<26.98
	shade.visible=present.visible
	if not present.visible:return
	var set_down:=smoothstep(22.791,24.602,t)
	var tuck:=smoothstep(23.69,24.58,t)
	var wave:=0. if soft else sin((t-24.59)*13.)*exp(-maxf(.0,t-24.59)*4.)*smoothstep(24.59,24.71,t)
	var lift:=smoothstep(24.961,26.9,t)
	present.position=SILL+Vector3(.149*(1.-set_down),.333*(1.-set_down),-.58*(1.-set_down))
	present.rotation.z=.089*(1.-tuck)*sin(t*4.1)
	present.bow.rotation.z=.172*wave
	mitten.position=present.to_global(Vector3(.013,.537,-.013))+Vector3(.316*lift,.286*lift+.062*sin(PI*lift),-.875*lift)
	mitten.rotation.z=present.rotation.z+.144*lift
	shade.scale=Vector3.ONE*maxf(.001,tuck)
	shade.rotation.y=present.rotation.y
