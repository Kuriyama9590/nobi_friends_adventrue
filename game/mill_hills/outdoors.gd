extends RefCounted
## 五版《合图》沿用四版《制图》的 gardens、park、places。按原图的东、南坐标贴地。
const Weights=preload("res://mill_hills/plant_weights.gd")
const Boughs=preload("res://mill_hills/boughs.gd")
const Frontage=preload("res://mill_hills/frontage.gd")
const Kit=preload("res://mill_3d/kit.gd")
const OAK:=Color("825035")
const GOLD:=Color("ecad4d")
const MILK:=Color("fff1c9")
const RED:=Color("c24839")
const TEAL:=Color("377370")
const UP:=Vector3.UP
var town
var rng:=RandomNumberGenerator.new()
var k=Kit.new()

func build(scene) -> void:
	town=scene
	rng.seed=811
	_lakeside()
	_streets()
	_details()
	_river()
	_meadow()
	_crops()
	# 岸线独立用种，避免麦株密度变动时整岸重排。
	rng.seed=81117
	_shoreline()

# 沿既有水边布置成簇的菖蒲和浅滩卵石。桥面、步道和轮斗下方留白。
func _shoreline() -> void:
	for poly:PackedVector2Array in town.layout.water:
		for i in poly.size():
			var a:=poly[i-1]
			var b:=poly[i]
			var n:=ceili(a.distance_to(b)/1.3)
			for j in n:
				var p:=a.lerp(b,(j+rng.randf_range(.12,.87))/n)
				if p.x<2. or p.y<2. or p.x>town.width-2. or p.y>town.depth-2.:continue
				if p.distance_to(Vector2(59.11,55.))<4.:continue
				var across:=a.direction_to(b).orthogonal()*.37
				if town._surface[town._surface_index(p+across)]!=150:across=-across
				if town._surface[town._surface_index(p+across)]!=150:continue
				if town._surface[town._surface_index(p-across)] not in [0,100]:continue
				var reed:=rng.randf()<.53
				for s in rng.randi_range(3,8):
					var q:=p+across.rotated(PI*.5)*rng.randf_range(-1.49,1.49)+across*rng.randf_range(-.3,.7)
					var root:Vector3=town.xyz(q,-.042)
					if reed and s>1:
						var first:int=k._vertices.size()
						var h:=rng.randf_range(.41,.89)
						for leaf in 5:
							var v:=Vector3.RIGHT.rotated(UP,s+leaf*2.4)
							var mid:=root+UP*h*.56+v*.07
							var w:=v.cross(UP)*.046
							var green:=Color("63894c").lightened(.062*leaf)
							k.quad(root-w,root+w,mid+w,mid-w,green)
							k.tri(mid-w,mid+w,root+v*.31+UP*h,green.lightened(.1))
						if s%3==0:
							var tip:=root+UP*h*1.13
							k.beam(root,tip,.021,.021,Color("718341"))
							k.cylinder(tip,tip+UP*.19,.036,Color("995833"),6)
						Weights.bend(k,first,root.y,h,.127)
					else:
						var size:=rng.randf_range(.072,.192)
						k.ball(root,Vector3(1.54,.96,1.1)*size,Color("827b67").lightened(rng.randf()*.38),7)
	_finish("Shoreline")

func _finish(label:String) -> void:
	var batch:MeshInstance3D=k.bake(town)
	batch.name=label
	if label in ["FlowerBorders","Square","HillsideSpring","RoseWalk","KitchenGardens","Shoreline"]:
		batch.material_override=town.plant_material
		batch.extra_cull_margin=.15
	if label in ["AppleTree","OldWillow"]:
		batch.material_override=town.canopy
		town._piece(batch)
	k=Kit.new()

func _at(x:float,z:float,h:=0.) -> Vector3:
	return town.xyz(Vector2(x,z),h)

func _solid(p:Vector3,w:float,d:float,rot:=Basis.IDENTITY) -> void:
	var pts:=PackedVector2Array()
	for v in [Vector3(-w,0,-d),Vector3(w,0,-d),Vector3(w,0,d),Vector3(-w,0,d)]:
		var q:Vector3=p+rot*v*.5
		pts.append(Vector2(q.x,q.z))
	town._barrier(pts)

func _post(p:Vector3,h:float,r:=.095) -> void:
	k.cylinder(p-UP*.25,p+UP*h,r,OAK,8)
	k.cylinder(p+UP*h,p+UP*(h+.075),r*1.14,GOLD,8)

func _bloom(p:Vector3,hue:Color,r:float) -> void:
	for j in 5:
		var v:=Vector3.RIGHT.rotated(UP,j*TAU/5.)*r
		var edge:=v.cross(UP)*.43
		var end:=p+v+UP*.045
		k.quad(p,p+v*.52+edge,end+edge*.45,end-edge*.52,hue)
	k.cylinder(p,p+UP*.07,r*.34,GOLD,6)

func _bed(x:float,z:float,w:float,d:float) -> void:
	var tones:=[Color("ff8a71"),Color("ffb3bc"),MILK,Color("cd83ba"),Color("ffdc67"),RED]
	var palette:=rng.randi_range(0,5)
	var count:=ceili(w*d*10.)
	for i in count:
		var t:=sqrt((i+.5)/count)
		var pt:=Vector2(x+cos(2.4*i)*w*t,z+sin(2.4*i)*d*t)
		if town._surface[town._surface_index(pt)]>=25 or not town.walkable(pt):continue
		var p:Vector3=town.xyz(pt,.16+rng.randf_range(-.06,.1))
		var green:=Color("427649").lightened(rng.randf()*.207)
		var bud:=p+UP*(.236+.08*sin(2.4*i))
		var start:int=k._vertices.size()
		k.beam(p-UP*.24,bud,.024,.024,green)
		for n in 5:
			var dir:=Vector3.RIGHT.rotated(UP,2.4*n+i)
			Frontage.leaf(k,p-UP*.106,p+dir*.346+UP*(.124+.092*cos(n+i)),UP,green.lightened(n*.034))
		_bloom(bud,tones[(palette+i%3)%6],rng.randf_range(.116,.203))
		Weights.bend(k,start,p.y-.106,bud.y-p.y+.106,.066)

func _bench(x:float,z:float,angle:float) -> void:
	var p:=_at(x,z)
	var r:=Basis(UP,-deg_to_rad(angle))
	_solid(p,3.3,.93,r)
	for s:float in [-1.,1.]:
		var end:=p+r.x*1.37*s
		for a in [-1.,1.]:
			k.box(end+r.z*a*.38+UP*.25,Vector3(.13,.97,.15),TEAL,r)
		k.box(end+UP*.76,Vector3(.18,.09,1.),OAK,r)
		for j in 3:
			var stud:=end+UP*(.67+.185*j)-r.z*.415
			k.cylinder(stud,stud+r.z*.024,.029,GOLD,7)
		k.beam(end-r.z*.45+UP*.447,end-r.z*.45+UP*1.112,.12,.09,TEAL)
		k.beam(end+r.z*.39+UP*.377,end-r.z*.29+UP*.669,.06,.063,TEAL)
	for j in 5:
		k.box(p+r.z*(j*.2-.4)+UP*.47,Vector3(3.4,.1,.17),Color("c3874b").darkened(.032*(j%3)),r)
	for j in 3:
		k.box(p-r.z*.47+UP*(.67+j*.185),Vector3(3.35,.154,.11),Color("a96539"),r)

func _lakeside() -> void:
	for b in [[107,43,5,1.9],[132,40,6.1,1.8],[144,43,4,1.5],[101.8,54,2,2.25],[120,49.8,3,.85],[138,50.6,4,1.15],[149,69,1.55,2.6],[121,78,3,1.5],[135,77,3,1.7],[115,86,3,1.4],[150,80,2,1.1],[106,32,1.95,1.35],[134,24,1.7,.95],[89,21,2,.94],[107,25,1.4,2],[130,21,1.3,3],[143,18,1.3,3],[168.6,76.6,1.52,2.15],[171.9,76.6,1.52,2.15]]:
		_bed(b[0],b[1],b[2],b[3])
	_finish("FlowerBorders")
	for c:Vector2 in [Vector2(116,62),Vector2(140,58),Vector2(134,70)]:
		for i in 12:
			var pt:=c+Vector2(cos(i*2.4)*1.8,sin(i*2.4)*1.2)*sqrt(i/11.)
			var p:Vector3=town.xyz(pt,.058)
			k.cylinder(p-UP*.075,p,.365,Color("55904f"),9)
			if i%3==1:_bloom(p,Color("ffc1cd"),.25)
	_finish("WaterLilies")
	for b in [[121.8,43.1,-12],[140,43,6],[151,64,85],[116,73,18]]:
		_bench(b[0],b[1],b[2])
	for z in [49.2,52.]:
		for x in [101.7,106.1]:
			var p:=_at(x,z)
			_post(p,2.7,.125)
			_solid(p,.25,.25)
		k.beam(_at(101.5,z,2.62),_at(106.3,z,2.62),.17,.21,OAK)
	for j in 6:
		var x:=102.+j*.77
		k.beam(_at(x,48.95,2.79),_at(x,52.36,2.79),.15,.15,OAK)
		for i in 7:
			var p:=_at(x,49.16+i*.51,2.85)
			for n in 8:
				var dir:=Vector3.RIGHT.rotated(UP,2.4*n+i)
				Frontage.leaf(k,p,p+dir*.591+UP*(.128+.101*sin(n+j)),UP,Color("558446").lightened(.032*(n%4)))
			if (j+i)%3!=0:
				var first:int=k._vertices.size()
				var drop:=rng.randf_range(.45,.89)
				var end:=p-UP*drop
				k.beam(p,end,.018,.018,Color("466846"))
				for n in 11:
					var tip:=p.lerp(end,n*.092)+Vector3.RIGHT.rotated(UP,n*2.4)*(.146-.012*n)
					k.ball(tip,Vector3(.094,.137,.089)*(1.-n*.043),Color("9156a6").lightened(.025*n),6)
				Weights.bend(k,first,p.y,-drop,.107)
	_finish("RoseWalk")

func _streets() -> void:
	for x in [120,136]:
		for z in [109,117]:_bench(x,z,180. if z==109 else 0.)
	for b in [[116,106],[139,106],[117,121],[140,121]]:_bed(b[0],b[1],1.9,.85)
	var mail:=_at(122,110)
	_post(mail,1.)
	_solid(mail,.83,.55)
	k.box(mail+UP*1.18,Vector3(.89,.76,.56),RED)
	k.box(mail+UP*1.6,Vector3(1.02,.12,.67),OAK)
	k.box(mail+Vector3(0,1.33,.29),Vector3(.57,.089,.04),OAK)
	k.box(mail+Vector3(0,1.05,.29),Vector3(.32,.17,.04),MILK)
	_finish("Square")
	# 跑道随坡逐段贴地，留出校门前的小径。
	for lane in 3:
		var previous:=Vector3.ZERO
		for i in 97:
			var a:=i*TAU/96.
			var r:=2.12-lane*.44
			var p:=_at(83.6+cos(a)*(5.4+r),82.+sin(a)*r,.045)
			if i>0:k.beam(previous,p,.08,.08,MILK)
			previous=p
	k.beam(_at(84,80,.055),_at(84,84,.055),.11,.11,MILK)
	_finish("SchoolTrack")
	for i in 3:
		var p:=_at(21.7+i*1.53,121)
		_post(p,1.23,.39)
		_solid(p,.82,.82)
		for j in 4:k.cylinder(p+UP*(.69+j*.09),p+UP*(.75+j*.09),.42,Color("d09e58"),10)
	for x in [32,34.7]:
		var p:=_at(x,122)
		_solid(p,1.76,.88)
		for s:float in [-1.,1.]:k.beam(p+Vector3(s*.73,-.1,0),p+UP*1.9,.12,.13,OAK)
		for j in 5:
			var center:=p+UP*1.54+Vector3.BACK*j*.036
			k.cylinder(center-Vector3.BACK*.13,center+Vector3.BACK*.08,1.-j*.19,RED if j%2==0 else MILK,24)
	_finish("TrainingRange")
	for p:Vector3 in [_at(223,24),_at(228,146),_at(244,55)]:
		var wide:=p.x==244.
		var w:=2.8 if wide else 1.12
		for s:float in [-1.,1.]:
			var foot:=p+Vector3.RIGHT*s*w
			_post(foot,2.81,.14)
			_solid(foot,.3,.3)
		k.box(p+UP*2.72,Vector3(2*w+.48,.23,.28),RED)
		for i in (3 if wide else 1):
			var top:=p+Vector3(2*i-2 if wide else 0,2.6,0)
			k.beam(top,top-UP*.46,.05,.05,OAK)
			k.cylinder(top-UP*1.17,top-UP*.41,.43,GOLD,10,.19)
			k.cylinder(top-UP*1.22,top-UP*1.13,.47,OAK,10)
			k.ball(top-UP*1.28,Vector3.ONE*.135,GOLD)
	_bench(239,147,0.)
	var sign:=_at(234,147)
	_solid(sign,3.51,.3)
	for s:float in [-1.,1.]:_post(sign+Vector3.RIGHT*1.49*s,2.)
	k.box(sign+UP*1.53,Vector3(3.5,1.15,.18),OAK)
	k.box(sign+UP*2.21,Vector3(3.81,.15,.57),TEAL)
	for j in 5:k.box(sign+Vector3(j*.6-1.2,1.5+.09*sin(j),.11),Vector3(.48,.68,.04),MILK)
	_finish("MarketBells")
	var prev:=_at(256,99.35,3.95)
	for j in 7:
		var p:=_at(256+j*2,99.35,3.95-sin(j*PI/6)*.63)
		if j==0 or j==6:_post(p-UP*3.95,4.)
		else:
			k.beam(prev,p,.044,.044,OAK)
			k.tri(prev,p,(prev+p)*.5-UP*1.12,RED if j%2==0 else GOLD)
		prev=p
	_finish("PlayhouseFlags")

func _details() -> void:
	# 顺街图沿用的街角小物与冰市摊前物件。
	var post:=_at(5,81)
	_post(post,2.06)
	_solid(post,.27,.27)
	for i in 2:
		var sign:=post+UP*(1.36+i*.42)
		var dir:=Vector3.RIGHT*(1.-2.*i)
		k.box(sign,Vector3(1.55,.31,.13),TEAL if i==0 else OAK)
		k.tri(sign+dir*.77+UP*.27,sign+dir*1.06,sign+dir*.77-UP*.27,GOLD)
	var bottle:=_at(175.8,144,.13)
	k.cylinder(bottle-UP*.12,bottle+UP*.25,.13,TEAL,8)
	k.cylinder(bottle+UP*.25,bottle+UP*.37,.13,TEAL,8,.068)
	k.cylinder(bottle+UP*.36,bottle+UP*.49,.07,GOLD,8)
	k.cylinder(bottle,bottle+UP*.156,.135,MILK,8)
	var lost:=_at(230,151)
	_solid(lost,1.43,1.12)
	k.box(lost+UP*.28,Vector3(1.43,.6,1.12),OAK)
	for i in 4:k.box(lost+UP*(i*.157+.1),Vector3(1.49,.055,1.16),GOLD)
	k.ball(lost+UP*.64,Vector3(.41,.21,.38),RED)
	k.box(lost+Vector3(.35,.67,0),Vector3(.23,.38,.53),TEAL,Basis(Vector3.BACK,-.35))
	_finish("StreetObjects")

func _river() -> void:
	# 旧船在船板末端，首尾收窄，船头朝东。甲板沿用图上高度，船舱暂作外景。
	var hull:=_at(176,136.75,.09)
	for i in 16:
		var t:=float(i)/16.
		var u:=float(i+1)/16.
		var a:=hull+Vector3.RIGHT*8.*t
		var b:=hull+Vector3.RIGHT*8.*u
		var wa:=1.34+.41*sin(t*PI)-1.31*pow(t,5.)
		var wb:=1.34+.41*sin(u*PI)-1.31*pow(u,5.)
		k.box((a+b)*.5,Vector3(.49,.11,wa+wb),Color("be854a"))
		for s:float in [-1.,1.]:
			var v:=a+Vector3.BACK*s*wa
			var w:=b+Vector3.BACK*s*wb
			k.quad(v-UP*1.45,w-UP*1.45,w+UP*.38,v+UP*.38,OAK)
			k.beam(v+UP*.38,w+UP*.38,.12,.12,GOLD)
			k.beam(v+UP*.18,w+UP*.18,.11,.11,TEAL)
	var cabin:=hull+Vector3.RIGHT*3.26
	k.box(cabin+UP*.98,Vector3(3.8,1.83,2.36),MILK)
	_solid(cabin,3.8,2.36)
	for s:float in [-1.,1.]:
		for j in 3:
			var p:=cabin+Vector3(j*1.1-1,1.14,1.2*s)
			k.cylinder(p,p+Vector3.BACK*s*.076,.36,OAK,12)
			k.cylinder(p,p+Vector3.BACK*s*.09,.27,TEAL,12)
		k.box(cabin+Vector3(0,2.,s*.67),Vector3(4.27,.16,1.49),RED,Basis(Vector3.RIGHT,.29*s))
	k.box(cabin+Vector3(-1.93,.89,0),Vector3(.12,1.69,.93),TEAL)
	_post(cabin+Vector3.RIGHT*2.71,3.86,.082)
	k.tri(cabin+Vector3(2.71,3.76,0),cabin+Vector3(3.9,3.44,0),cabin+Vector3(2.71,3.12,0),RED)
	_finish("OldBoat")
	for deck in [Vector2(174,109),Vector2(91,151)]:
		for j in 12:
			var p:=_at(deck.x+2.,deck.y+(j+.5)/3.,.08)
			k.box(p,Vector3(4.,.18,.321),Color("aa6f43").lightened(.043*(j%3)))
		for j in 2:
			_post(_at(deck.x+3.8,deck.y+.2+j*3.6),.94,.14)
	for x in [91.,95.]:
		_post(_at(x,153.),2.4,.2)
	k.beam(_at(91,153,2.36),_at(95,153,2.36),.22,.28,TEAL)
	for j in 6:k.box(_at(93,153,j*.19),Vector3(3.8,.173,.2),OAK)
	_solid(_at(93,153),4.,.35)
	_finish("SluiceAndPier")
	var spring:=_at(21,16)
	for j in 20:
		var d:=Vector2.RIGHT.rotated(j*TAU/20)
		var v:=spring+Vector3(3*d.x,.09,2*d.y)
		var a:=spring+Vector3(3*cos((j+1)*TAU/20),.09,2*sin((j+1)*TAU/20))
		k.tri(spring+UP*.09,v,a,Color("52baba"))
		k.ball(_at(v.x,v.z,.08),Vector3(.54,.27,.49),Color("918c74").lightened(.07*(j%4)),6)
	for i in 7:k.ball(spring+UP*(.18+.08*i),Vector3.ONE*(.23-.02*i),Color("b2efdb"),7)
	_bed(24,9,1,.7)
	_finish("HillsideSpring")
	for site:Vector2 in [Vector2(146.5,178.5),Vector2(230,183)]:
		var p:Vector3=town.xyz(site)
		var willow:=site.x<200.
		town.old_roots.append(p)
		_solid(p,.68,.68)
		k.cylinder(p-UP*.36,p+UP*3.7,.48,OAK,9,.24)
		for i in 9:
			var dir:=Vector3.RIGHT.rotated(UP,TAU*i/9.)
			var tip:=p+dir*(2.24 if willow else 1.32)+UP*(3.38+.54*cos(2.4*i))
			k.beam(p+UP*1.57,tip,.23,.23,OAK)
			Boughs.crown(k,tip,Vector3(1.46,1.32,1.43),1 if willow else 2,110+i,dir)
			if willow:
				for j in 8:
					var radial:=dir.rotated(UP,j*.171-.61)
					var start:=tip+radial*1.07
					var last:=start
					var drop:=1.72+.57*sin(i*4.79+j*1.3)+.29*cos(j*4.18)
					for n in 9:
						var t:float=(n+1)/9.
						var stem:=start+radial*(.48*sin(t*1.62))+Vector3.RIGHT*(.19*t)-UP*drop*t
						var hue:=Color(Color("659442").lerp(Color("b3cb65"),t*.8),.5)
						var side:=radial.cross(UP)
						k.quad(last-side*.024,last+side*.024,stem+side*.017,stem-side*.017,hue)
						for hand:float in [-1.,1.]:
							var edge:=last+side*.135*hand+radial*.082
							k.tri(last,edge-UP*.17,stem+side*.105*hand-UP*.18,hue.lightened(.08*hand+.08))
						last=stem
			else:
				for j in 4:
					var axis:=dir.rotated(UP,j*.46-.79)
					var fruit:=tip+axis*(1.17+.13*sin(i*2.3+j))-UP*(.59+.38*cos(j*2.+i))
					k.cylinder(fruit,fruit+UP*.28-axis*.11,.017,OAK,5,.011)
					k.ball(fruit,Vector3(.157,.168,.154),RED.lightened(.054*(j%3)),9)
					Frontage.leaf(k,fruit+UP*.188,fruit+UP*.29+axis.cross(UP)*.298,axis,Color(Color("9fbd51"),.5))
		Boughs.crown(k,p+UP*4.42,Vector3(1.83,1.34,1.65),2,309,Vector3.RIGHT)
		_finish("OldWillow" if willow else "AppleTree")

func _meadow() -> void:
	var edge:=[Vector2(23,195),Vector2(10,195),Vector2(9,208),Vector2(42,208),Vector2(43,195),Vector2(27,195)]
	for i in range(1,edge.size()):
		var a:Vector2=edge[i-1]
		var b:Vector2=edge[i]
		var count:=ceili(a.distance_to(b)/3.)
		var v:Vector3=town.xyz(a)
		_post(v,1.3,.14)
		_solid((v+town.xyz(b))*.5,a.distance_to(b),.22,Basis(UP,-a.direction_to(b).angle()))
		for j in count:
			var q:Vector3=town.xyz(a.lerp(b,(j+1.)/count))
			_post(q,1.3,.14)
			for h in [.43,1.03]:k.beam(v+UP*h,q+UP*h,.12,.14,Color("ae703e"))
			v=q
	town.flock.build(town)
	for pt in [Vector2(14,199),Vector2(18,202),Vector2(24,198),Vector2(32,202),Vector2(37,199),Vector2(40,202)]:
		var p:Vector3=town.xyz(pt)
		var r:=Basis(UP,rng.randf_range(-1.2,1.2))
		_solid(p,1.68,1.05,r)
		town.flock.add_sheep(town,p,r)
	town.flock.pose(0.)
	_finish("Sheepfold")
	var stump:=_at(39,194)
	k.cylinder(stump-UP*.17,stump+UP*.58,.83,OAK,11,.74)
	k.cylinder(stump+UP*.58,stump+UP*.6,.67,GOLD,11)
	_solid(stump,1.38,1.38)
	var basket:=_at(50,194)
	k.box(basket+UP*.35,Vector3(1.19,.72,.91),Color("bc7739"))
	for i in 6:k.box(basket+UP*(i*.117+.08),Vector3(1.23,.046,.96),GOLD)
	for j in 5:
		var apple:=basket+Vector3(sin(j*2.4)*.35,.83,cos(j*2.4)*.28)
		k.ball(apple,Vector3(.21,.22,.21),RED.lightened(.04*j))
		k.beam(apple+UP*.17,apple+UP*.311,.028,.028,OAK)
		Frontage.leaf(k,apple+UP*.254,apple+Vector3(.236,.303,.052),UP,Color("72a245"))
	_solid(basket,1.16,.91)
	_finish("Picnic")

func _crops() -> void:
	for field in [[76,24.7,12,5],[80,30.4,8,2],[110,10,16,5],[146,9,13,6],[25,9,8,5],[252,30,12,4],[94,76,6,4],[34,37,4,9],[4,47,4,16],[232,160,10,6],[23,166,7,4],[152,182,3,4]]:
		for i in int(field[2]):
			for j in int(field[3]):
				var pt:=Vector2(field[0]+i+.5,field[1]+j+.5)
				if town._surface[town._surface_index(pt)]!=0 or not town.walkable(pt):continue
				var p:Vector3=town.xyz(pt)
				k.box(p,Vector3(.992,.22,.72),Color("99704a"))
				for side:float in [-1.,1.]:
					var base:=p+Vector3(side*.24,.109,.042*sin(i+j))
					var green:=Color("558b42").lightened(.03*(i%3))
					for n in 7:
						var v:=Vector3.RIGHT.rotated(UP,n*2.42+i+j)
						Frontage.leaf(k,base,base+v*(.264-.018*n)+UP*(.178+.029*n),UP,green.lightened(.052*n))
					if j%3==0:k.ball(base+UP*.259,Vector3(.126,.14,.14),GOLD,7)
	_finish("KitchenGardens")
	var fields:=[[[0,99],[11,104],[9,115],[2,116]],[[1,131],[15,131],[20,144],[1,148]],[[2,163],[19,161],[27,174],[20,188],[1,183]],[[5,189],[22,191],[23,205],[3,205]],[[91,182],[108,178],[113,191],[99,201],[86,198]]]
	_furrows(fields)
	preload("res://mill_hills/wheat.gd").build(town,fields,town.wheat_material)

# 用低分辨率田界给麦根下方铺土，原有草地遮罩、路径和碰撞保持独立。
func _furrows(fields:Array) -> void:
	const SCALE:=2
	var mask:=Image.create(town.width*SCALE,town.depth*SCALE,false,Image.FORMAT_R8)
	for points in fields:
		var poly:PackedVector2Array=town.polygon(points)
		var rect:=Rect2(poly[0],Vector2.ZERO)
		for pt in poly:rect=rect.expand(pt)
		for z in range(int(rect.position.y*SCALE),int(rect.end.y*SCALE)):
			for x in range(int(rect.position.x*SCALE),int(rect.end.x*SCALE)):
				var at:=Vector2(x+.5,z+.5)/SCALE
				if at.x>=9. and at.y>=195.:continue
				if town._surface[town._surface_index(at)]!=0:continue
				if Geometry2D.is_point_in_polygon(at,poly) and town.walkable(at):
					mask.set_pixel(x,z,Color.WHITE)
	mask.generate_mipmaps()
	town.landscape.set_shader_parameter("cropland",ImageTexture.create_from_image(mask))
