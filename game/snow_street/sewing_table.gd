extends RefCounted
## 裁缝面向 -X，左手送布，右手摇轮。所有部件并入原工作台。
const INK := "123937"
const JADE := "21605a"
const GOLD := "eab65c"
const MILK := "fff0ca"
const STEEL := "c6d5d9"
const RED := "b6324b"
const AXLE := Basis(Vector3.RIGHT, PI/2)

static func arrange(b) -> void:
	_machine(b)
	_cape(b)
	_lamp(b)
	_tools(b)

static func _spool(b, foot: Vector3, color: String) -> void:
	b.cyl(foot + Vector3.UP*.054,Vector3(.072,.088,.072),color)
	for h in [.006,.102]:
		b.cyl(foot + Vector3.UP*h,Vector3(.088,.012,.088),"d49057")
	for h in [.03,.065,.074]:
		b.cyl(foot + Vector3.UP*h,Vector3(.074,.003,.074),Color(color).lightened(.24).to_html(false))
	b.cyl(foot + Vector3.UP*.109,Vector3(.019,.003,.019),"5c3829")

static func _line(b, path: Array, width: float, color: String) -> void:
	for i in range(1,path.size()):
		b.rod(path[i-1],path[i],width,color)

static func _machine(b) -> void:
	for layer in [[.918,.036,.365,.82,"703c30"],[.941,.01,.356,.81,GOLD],[.96,.028,.35,.80,INK]]:
		b.box(Vector3(.42,layer[0],2.645),Vector3(layer[2],layer[1],layer[3]),layer[4])
	for x in [.26,.58]:
		b.box(Vector3(x,.975,2.645),Vector3(.005,.002,.768),GOLD)
	b.box(Vector3(.42,.976,2.88),Vector3(.208,.004,.123),STEEL)
	# 铸铁立柱、喇叭形底脚、沿弧形下缘收窄的机臂。
	for layer in [[1.003,.058,.235,.242,.84,INK],[1.038,.012,.201,.206,1.0,GOLD],[1.145,.205,.196,.203,.77,JADE]]:
		b.cyl(Vector3(.42,layer[0],2.4),Vector3(layer[2],layer[1],layer[3]),layer[5],layer[4])
	var last := PackedVector3Array()
	for ring in [[2.298,1.30,.05,.05],[2.33,1.28,.075,.089],[2.4,1.266,.082,.112],[2.47,1.265,.078,.113],[2.502,1.291,.074,.086],[2.55,1.308,.07,.069],[2.68,1.318,.065,.059],[2.82,1.32,.071,.066],[2.9,1.317,.08,.072],[2.95,1.314,.05,.05]]:
		var edge := PackedVector3Array()
		for i in 17:
			var angle := TAU*i/16
			edge.append(Vector3(.42+cos(angle)*ring[2],ring[1]+sin(angle)*ring[3],ring[0]))
			if i and not last.is_empty():
				var a := angle-PI/16
				b.quad(last[i-1],last[i],edge[i],edge[i-1],Vector3(cos(a),sin(a),0),JADE if i<11 or i>15 else INK)
		last=edge
	for layer in [[1.179,.02,.116,GOLD],[1.254,.132,.125,JADE],[1.329,.018,.18,GOLD]]:
		b.cyl(Vector3(.42,layer[0],2.88),Vector3(layer[2],layer[1],layer[2]),layer[3],1.35 if layer[0]==1.254 else 1.0)
	b.ball(Vector3(.42,1.334,2.88),Vector3(.18,.127,.18),JADE)
	for y in [1.296,1.343]:
		b.rod(Vector3(.491,y,2.484),Vector3(.49,y,2.852),.005,GOLD)
	for z in [2.56,2.668,2.776]:
		var p := Vector3(.493,1.32,z)
		for k in 5:
			b.ball(p+Vector3(0,sin(k*TAU/5),cos(k*TAU/5))*.012,Vector3.ONE*.013,GOLD,"solid",true)
		b.ball(p,Vector3.ONE*.014,MILK,"solid",true)
	var hub := Vector3(.42,1.294,2.245)
	b.rod(hub+Vector3.FORWARD*.056,hub+Vector3.BACK*.14,.064,GOLD)
	b.torus(hub,.302,.036,INK,AXLE)
	b.torus(hub+Vector3.FORWARD*.013,.289,.01,GOLD,AXLE)
	for k in 6:
		b.rod(hub,hub+Vector3(cos(k*PI/3),sin(k*PI/3),0)*.136,.018,JADE)
	b.rod(hub+Vector3(.105,0,0),hub+Vector3(.105,0,-.079),.029,"904a30")
	# 皮带绕内侧带轮，穿过底板两道狭缝。
	b.torus(hub+Vector3.BACK*.032,.19,.023,"845137",AXLE)
	for side in [-1,1]:
		b.box(Vector3(.42+.046*side,.975,2.277),Vector3(.029,.004,.04),"081d20")
		b.rod(Vector3(.42+.046*side,.975,2.277),Vector3(.42+.089*side,1.294,2.277),.013,"55342b")
	_spool(b,Vector3(.42,1.378,2.499),GOLD)
	b.rod(Vector3(.42,1.365,2.499),Vector3(.42,1.507,2.499),.012,STEEL)
	b.rod(Vector3(.42,1.169,2.88),Vector3(.42,1.034,2.88),.018,STEEL)
	b.rod(Vector3(.42,1.04,2.88),Vector3(.42,.978,2.88),.005,STEEL)
	b.rod(Vector3(.39,1.17,2.86),Vector3(.39,.99,2.86),.012,STEEL)
	for z in [2.862,2.897]:
		b.box(Vector3(.423,.991,z),Vector3(.081,.01,.012),STEEL)
	b.box(Vector3(.39,.991,2.88),Vector3(.014,.01,.04),STEEL)
	b.rod(Vector3(.46,1.24,2.88),Vector3(.525,1.24,2.88),.048,GOLD)
	b.rod(Vector3(.42,1.355,2.852),Vector3(.459,1.438,2.852),.009,STEEL)
	_line(b,[Vector3(.45,1.439,2.499),Vector3(.459,1.438,2.852),Vector3(.522,1.244,2.875),Vector3(.428,1.032,2.88),Vector3(.42,.985,2.88)],.0035,MILK)

# 上半幅铺平过针，离开底板后沿桌边折下。沿同一曲面生成刺绣与包边。
static func _point(t: float, u: float) -> Vector3:
	var x := minf(.29+t*.534,.7815)
	var fall := smoothstep(.565,.875,t)
	var y := .985-.075*fall-maxf(0,t-.92)*1.78
	y += sin(15*u+t)*.009*smoothstep(.32,.66,t)
	return Vector3(x,y,2.88+u*(.092+.215*t)+.032*sin(PI*t)*u*u)

static func _cape(b) -> void:
	for i in 25:
		var t := i*.04
		var n := Vector3.RIGHT if i>=23 else Vector3.UP
		for j in 20:
			var u := j*.1-1
			var a := _point(t,u)
			var c := _point(t+.04,u)
			b.quad(a,c,_point(t+.04,u+.1),_point(t,u+.1),n,RED if j%7!=2 else "ac2944")
			if j==0 or j==19:
				b.rod(a,c,.007,"eb9264")
			if j==10 and i<7:
				b.rod(a,c,.004,GOLD)
	for j in 24:
		var u := j/12.0-1
		b.ball(_point(1,u+.042)-Vector3.RIGHT*.009,Vector3(.022,.068,.047),MILK,"solid",true)
		b.rod(_point(.968,u),_point(.968,u+.083),.005,GOLD)
		if j%3==1:
			b.ball(_point(.953,u),Vector3(.006,.017,.012),MILK,"solid",true)
	b.box(Vector3(.68,.952,2.756),Vector3(.1,.017,.113),"90263f",Basis(Vector3.BACK,-.45))
	b.rod(Vector3(.634,.982,2.698),Vector3(.634,.982,2.814),.012,MILK)
	b.ball(Vector3(.658,.981,2.755),Vector3.ONE*.021,GOLD,"solid",true)

static func _lamp(b) -> void:
	var base := Vector3(.196,.9,3.53)
	b.cyl(base+Vector3.UP*.018,Vector3(.234,.036,.234),INK,.83)
	b.cyl(base+Vector3.UP*.041,Vector3(.196,.011,.196),GOLD,.94)
	b.ball(base+Vector3.UP*.044,Vector3(.18,.073,.18),JADE)
	var elbow := Vector3(.168,1.329,3.602)
	_line(b,[base+Vector3.UP*.062,elbow,Vector3(.222,1.49,3.52),Vector3(.31,1.561,3.412),Vector3(.36,1.561,3.34),Vector3(.36,1.528,3.34)],.027,"b5783d")
	b.ball(elbow,Vector3.ONE*.069,GOLD)
	b.ball(Vector3(.36,1.483,3.34),Vector3(.281,.158,.281),JADE)
	b.cyl(Vector3(.36,1.463,3.34),Vector3(.322,.083,.322),JADE,.78)
	b.torus(Vector3(.36,1.421,3.34),.331,.015,GOLD)
	b.ball(Vector3(.36,1.425,3.34),Vector3(.307,.095,.307),"ffe6a1","glow")

static func _tools(b) -> void:
	# 分格木盘、备用线、果子针插。
	b.box(Vector3(.195,.912,1.888),Vector3(.215,.024,.436),"794531")
	for j in 3:
		for k in 2:
			_spool(b,Vector3(.145+.101*k,.924,1.732+.108*j),["c23e52","efac59","6eb6a8","5c719b","ffe2ae","823a58"][j*2+k])
	for x in [.093,.297]:
		b.box(Vector3(x,.937,1.888),Vector3(.01,.043,.436),"b87545")
	var pin := Vector3(.58,.963,1.817)
	b.ball(pin,Vector3(.2,.136,.2),RED)
	for j in 5:
		var d := Vector3(cos(TAU*j/5),0,sin(TAU*j/5))
		b.ball(pin+Vector3.UP*.064+d*.023,Vector3(.058,.017,.041),JADE,"solid",true)
		var tip := pin+d*.083+Vector3.UP*(.113+.018*(j%2))
		b.rod(pin+d*.046,tip,.004,STEEL)
		b.ball(tip,Vector3.ONE*.023,[MILK,GOLD,RED,"83beb2",MILK][j],"solid",true)
	# 剪刀、软尺。
	for s in [-1,1]:
		b.torus(Vector3(.6+s*.039,.91,3.64),.079,.012,GOLD)
		b.rod(Vector3(.6+s*.035,.911,3.61),Vector3(.6,.911,3.532),.016,GOLD)
		b.cyl(Vector3(.6-s*.02,.912,3.431),Vector3(.024,.21,.01),STEEL,.06,Basis(Vector3.UP,s*.2)*Basis(Vector3.RIGHT,-PI/2))
	b.cyl(Vector3(.6,.92,3.532),Vector3(.026,.013,.026),GOLD)
	b.box(Vector3(.52,.904,2.044),Vector3(.372,.008,.054),"eebe63")
	for k in 18:
		b.box(Vector3(.35+k*.02,.909,2.032),Vector3(.004,.002,.027 if k%5==0 else .015),"66342c")
