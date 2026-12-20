extends RefCounted

## 家具工坊。每件都以占地中心为原点，开关只影响这一件。
const IVORY = "fff0cf"
const DARK = "55363a"
const OAK = "965341"
const EDGE = "d5925c"
const BRASS = "ffd078"
const LEAF = "358167"
const RED = "c03246"
const PAIRS = [["227371","6ab797"],["b3334c","f3837a"],["365081","80b0cc"],["cb702e","ffbe54"]]
var base: String
var trim: String
var r: Node3D
var on: bool

func b(x,y,z,w,h,d,color,rad=.02) -> MeshInstance3D:
	return r.box(Vector3(x,y,z),Vector3(w,h,d),color,minf(rad,minf(w,minf(d,h))*.45))

func orb(x,y,z,w,h,d,color) -> MeshInstance3D:
	return r.ball(Vector3(x,y,z),Vector3(w,h,d),color)

func jar(x,y,z,radius,h,color,top=1.) -> MeshInstance3D:
	return r.roundel(Vector3(x,y,z),radius,h,color,top)

func star(x,y,z,radius,color) -> MeshInstance3D:
	return r.star(Vector3(x,y,z),radius,color)

func feet(w,d,h) -> void:
	for s in [-1,1]:
		for t in [-1,1]:
			jar(s*w,h*.5,t*d,.054,h,OAK,1.27)
			jar(s*w,.04,t*d,.057,.065,BRASS)

func ribbon(x,y,z,w,h,d) -> void:
	b(x,y,z,w,h,d,base,.045)
	b(x,y,z,w+.009,h+.012,.095,BRASS)
	b(x,y,z,.085,h+.015,d+.015,BRASS)
	for s in [-1,1]:
		orb(x+s*.088,y+h*.5+.056,z,.22,.125,.13,trim).rotation.z = s*.35
	orb(x,y+h*.5+.045,z,.11,.11,.11,BRASS)

func bloom(x,y,z,scale) -> void:
	b(x,y+.17*scale,z,.023,.36*scale,.021,LEAF)
	for s in [-1,1]: orb(x+.066*s*scale,y+.13*scale,z,.19*scale,.077*scale,.1*scale,LEAF).rotation.z = s*.55
	for j in 6:
		var a := j*PI/3.
		orb(x+.077*scale*cos(a),y+(.352+.077*sin(a))*scale,z,.129*scale,.133*scale,.113*scale,trim if j%2 else IVORY)
	orb(x,y+.35*scale,z+.057,.124*scale,.124*scale,.11*scale,BRASS)

func mug(x,y,z,color) -> void:
	jar(x,y+.094,z,.092,.184,color,1.15)
	jar(x,y+.186,z,.088,.008,DARK)
	for j in 3: orb(x-.047+j*.04,y+.201,z,.049,.043,.051,IVORY)
	orb(x+.11,y+.096,z,.094,.109,.034,color)

func build(obj: Dictionary) -> void:
	base = PAIRS[obj.tone][0]
	trim = PAIRS[obj.tone][1]
	on = obj.on
	match obj.kind:
		5:
			b(0,.09,0,1.69,.18,.75,OAK,.045)
			b(0,.62,-.226,1.47,1.,.14,DARK)
			for s in [-1,1]:
				for j in 5: b(s*.641,.262+j*.19,0,.28,.179,.57,base if j%2 else trim,.036)
				b(s*.645,1.295,0,.22,.21,.22,IVORY)
				orb(s*.645,1.43,0,.1,.147,.1,"+ffbc56")
			b(0,1.,0,1.12,.19,.55,base)
			b(0,1.142,0,1.7,.124,.71,EDGE,.046)
			for j in 5: star((j-2)*.193,1.,.291,.061,BRASS)
			for s in [-1.,1.]: jar(0,.264,s*.1,.094,.92,OAK).rotation.z = PI*.5
			if on:
				for j in 5:
					var h := .35+.21*sin(j*2)
					orb((j-2)*.155,.37+h*.25,.03,.246,h+.18,.26,"+f45b28")
					orb((j-2)*.155,.37+h*.16,.159,.17,h*.64+.12,.144,"+ffda48")
				r.lamp(Vector3(0,.61,.31),"ff9139",1.7,2.9)
		6:
			feet(.35,.249,.23)
			b(0,.395,0,.96,.42,.656,base,.056)
			b(0,.619,0,1.02,.092,.73,EDGE)
			for j in 9: b((j-4)*.085,.386,.343,.047,.269,.024,DARK)
			jar(-.094,.688,0,.286,.036,"272733")
			jar(-.094,.713,0,.12,.021,trim)
			jar(-.094,.734,0,.026,.04,BRASS)
			jar(.346,.79,-.2,.064,.27,BRASS)
			b(.233,.916,-.098,.37,.039,.034,BRASS).rotation.y=.694
			if on:
				for s in [-1.,1.]:
					orb(s*.264,.942+.116*s,.1,.137,.092,.094,BRASS)
					b(s*.264+.049,1.018+.116*s,.1,.028,.19,.032,BRASS)
		7:
			feet(.63,.9,.28)
			b(0,.282,0,1.63,.204,2.125,OAK,.082)
			b(0,.633,-.975,1.63,.854,.178,base,.086)
			for j in 5: orb((j-2)*.29,.94,-.875,.052,.052,.037,BRASS)
			b(0,.431,.04,1.54,.204,1.93,IVORY,.085)
			for s in [-1,1]: b(s*.363,.607,-.598,.666,.214,.426,IVORY,.098).rotation.y=s*.15
			b(0,.559,.326,1.58,.174,1.43,base,.08)
			b(0,.63,-.223,1.6,.113,.249,trim,.055)
			for j in 5: star((j-2)*.287,.651,.71,.093,IVORY).rotation.x=-PI/2
		8:
			b(0,.821,-.192,1.466,1.623,.087,base)
			for s in [-1,1]: b(.702*s,.836,0,.096,1.64,.47,OAK)
			for j in 4: b(0,.117+.507*j,0,1.49,.097,.5,EDGE)
			for row in 3:
				for i in 9:
					var h := .23+.119*(.5+.5*sin(i*2.7+row*3))
					var x := -.573+i*.144
					var y := .17+.507*row
					b(x,y+h/2,.015,.119,h,.321,[base,trim,IVORY,RED,LEAF,BRASS][(i+row*2)%6])
					b(x,y+.064,.178,.097,.027,.012,BRASS)
		9:
			feet(.387,.258,.158)
			b(0,.526,0,1.061,.751,.736,base,.08)
			b(0,.452,.37,.889,.45,.047,BRASS)
			b(0,.45,.399,.802,.369,.026,"+ff9146" if on else DARK)
			for j in 3:
				jar(.312*(j-1),.798,.37,.076,.086,IVORY).rotation.x=PI/2
				star(.242*(j-1),.45,.421,.097,BRASS)
			b(0,.943,0,1.11,.12,.82,IVORY,.042)
			for s in [-1,1]:
				jar(s*.267,1.02,0,.217,.022,DARK)
				jar(s*.267,1.036,0,.162,.017,trim if on else EDGE)
		10:
			for s in [-1,1]:
				for t in [-1,1]:
					jar(s*.43,.149,.28*t,.147,.074,DARK).rotation.x=PI/2
					b(s*.43,.509,.25*t,.052,.73,.052,BRASS)
			for h in [.3,.79]: b(0,h,0,1.161,.094,.704,base,.04)
			for j in 4: jar((j-1.5)*.25,.485,0,.095,.278,[IVORY,RED,trim,IVORY][j])
			mug(-.29,.834,.143,trim)
			mug(.035,.834,.145,IVORY)
			jar(.31,1.001,-.104,.149,.34,EDGE)
			jar(.31,1.182,-.104,.156,.054,BRASS)
			orb(.31,1.22,-.104,.09,.097,.09,BRASS)
		11,33:
			if obj.kind==33:
				feet(.30,.18,.428)
				b(0,.43,0,.84,.074,.56,OAK)
			var y := .462 if obj.kind==33 else 0.
			jar(0,y+.17,0,.17,.34,base,1.41)
			jar(0,y+.34,0,.254,.067,trim)
			for j in 3: bloom((j-1)*.132,y+.341,.088*(j%2),(.81+j*.18 if on else .65)*(.54 if y>0 else 1.))
		12:
			jar(0,.054,0,.252,.104,base)
			jar(0,.587,0,.036,1.03,BRASS)
			orb(0,1.,0,.34,.35,.34,"+fff5be" if on else IVORY)
			jar(0,1.111,0,.305,.322,trim,.43)
			jar(0,.968,0,.306,.056,BRASS)
			if on: r.lamp(Vector3(0,.928,0),"ffca80",1.57,2.643)
		13,34:
			ribbon(0,.285,0,.647 if obj.kind==13 else 1.,.57,.625)
			if on: star(0,.783,0,.174,"+ffe999")
		14:
			feet(.632,.269,.647)
			b(0,.741,-.179,1.546,1.023,.38,base,.057)
			b(0,.562,0,1.578,.185,.794,OAK)
			b(0,1.23,-.173,1.593,.099,.436,EDGE)
			for j in 14:
				b((j-6.5)*.104,.694,.183,.099,.08,.39,IVORY)
				if j%7 not in [2,6]: b((j-6.)*.104,.745,.096,.063,.079,.207,DARK)
			star(0,1.,.036,.139,BRASS)
		15,21:
			var snow: bool = obj.kind==15
			var fur := IVORY if snow else EDGE
			orb(0,.327,0,.66,.641,.61,fur)
			var y := .74 if snow else .616
			orb(0,y,0,.547,.505,.529,fur)
			for s in [-1,1]:
				orb(s*.108,y+.032,.245,.051,.068,.053,DARK)
				if not snow:
					orb(s*.214,y+.17,.009,.209,.217,.137,OAK)
					orb(s*.213,.133,.186,.231,.249,.253,OAK)
			orb(0,y-.023,.271,.103,.087,.132,"e77726" if snow else DARK)
			jar(0,y-.202,0,.282,.097,trim)
			if snow:
				jar(0,.98,0,.266,.06,base)
				jar(0,1.073,0,.192,.17,base)
		16,22:
			var high: bool = obj.kind==16
			var w := 1.845 if high else 1.34
			var d := 1.031 if high else .79
			var h := .684 if high else .313
			feet(w*.4,d*.37,h)
			b(0,h,0,w,.122,d,EDGE,.057)
			b(0,h+.068,0,w*.366,.018,d,base)
			for s in [-1.,1.]:
				if high:
					jar(s*.563,h+.086,0,.231,.037,IVORY)
					star(s*.563,h+.126,0,.138,BRASS).rotation.x=-PI/2
				else: b(s*.33,h+.141,0,.39,.139,.39,trim).rotation.y=s*.21
		17,18:
			if obj.kind==17:
				feet(.268,.262,.346)
				b(0,.63,-.317,.763,.702,.147,base,.061)
			var y := .439 if obj.kind==17 else .119
			b(0,y,.031,.761,.222,.712,trim,.102)
			star(0,y+.117,.057,.172,IVORY).rotation.x=-PI/2
		19:
			b(0,.262,0,1.22,.521,.555,base,.04)
			b(0,.81,0,1.181,.598,.484,"43889b")
			for h in [.54,1.132]: b(0,h,0,1.255,.076,.561,EDGE)
			for j in 4:
				var y := .693+.193*(j%2)
				var x := -.411+.26*j+(.08 if on else 0.)
				orb(x,y,.24,.194,.111,.04,BRASS if j%2 else trim)
				orb(x-.091,y,.24,.068,.106,.046,RED)
				orb(x+.042,y+.012,.264,.023,.023,.017,DARK)
				orb(x+.106,y+.106,.25,.034,.04,.023,IVORY)
		20:
			for j in 3:
				var x := (j-1)*.481
				b(x,.203,0,.459,.179,.34,trim if j%2 else base)
				for s in [-1,1]:
					for t in [-1,1]: jar(x+s*.116,.102,t*.193,.098,.074,DARK).rotation.x=PI/2
				if j==2:
					jar(x+.099,.362,0,.081,.213,BRASS,1.24)
					b(x-.118,.403,0,.209,.217,.322,RED)
				else: orb(x,.325,0,.251,.277,.277,BRASS)
		23:
			b(0,.332,0,.726,.647,.617,base,.04)
			for j in 2:
				b(0,.188+.29*j,.31,.632,.235,.036,trim)
				orb(0,.188+.29*j,.344,.077,.077,.063,BRASS)
			b(0,.7,0,.746,.084,.639,EDGE)
			b(0,.78,0,.383,.077,.333,IVORY).rotation.y=.35
		24,31:
			jar(0,.217,0,.278,.431,base)
			jar(0,.427,0,.285,.07,BRASS)
			if obj.kind==24:
				for j in 7: orb(.163*sin(j),.459,.163*cos(j),.172,.179,.169,[trim,IVORY,RED][j%3])
				orb(0,.552,0,.194,.199,.19,trim)
			else:
				orb(0,.693,0,.538,.456,.513,trim)
				jar(0,.928,0,.2,.05,BRASS)
				jar(.25,.717,0,.079,.283,trim,.71).rotation.z=-.972
		25:
			jar(0,.202,0,.179,.394,base,1.37)
			for j in 3: jar(0,.57+.262*j,0,.371-j*.062,.473,LEAF if j%2 else "205c50",.1)
			star(0,1.274,0,.101,BRASS)
		26,27:
			var w := 1.59 if obj.kind==26 else 2.39
			b(0,.009,0,w,.018,.99,base)
			for s in [-1,1]:
				b(0,.02,.412*s,w-.074,.003,.034,trim)
				b((w*.5-.106)*s,.02,0,.046,.004,.836,IVORY)
			for i in 5: star((i-2)*w*.15,.022,0,.094 if i%2 else .148,IVORY).rotation.x=-PI/2
		28:
			for s in [-1,1]:
				b(0,.092,s*.204,1.14,.127,.084,OAK,.038)
				for t in [-1,1]: b(.287*t,.298,s*.183,.093,.43,.092,EDGE)
			orb(0,.497,0,1.0,.424,.45,EDGE)
			b(0,.669,0,.461,.113,.411,base,.044)
			b(.356,.717,0,.199,.495,.197,EDGE).rotation.z=.226
			orb(.382,.913,0,.399,.221,.263,EDGE)
			for s in [-1,1]: orb(.36,.94,s*.117,.05,.05,.05,DARK)
		29:
			b(0,.829,0,.661,1.647,.527,base,.057)
			b(0,.642,.269,.395,.926,.017,DARK)
			b(0,.714,.295,.043,.702,.033,BRASS)
			orb(0,.385,.291,.237,.234,.073,BRASS)
			orb(0,1.554,0,.672,.635,.54,base)
			jar(0,1.482,.254,.286,.073,IVORY).rotation.x=PI/2
			b(0,1.55,.305,.024,.163,.02,DARK)
			b(.046,1.437,.317,.158,.021,.02,DARK).rotation.z=-.596
		30:
			for s in [-1,1]: b(.287*s,.636,0,.062,1.286,.071,OAK).rotation.z=.154*s
			b(0,.927,0,.926,.839,.095,EDGE)
			b(0,.927,.054,.834,.754,.034,IVORY)
			orb(.236,1.14,.079,.147,.146,.026,BRASS)
			for j in 3: b((j-1)*.181,.865,.084,.33,.319,.016,base if j%2 else trim).rotation.z=PI/4
			b(0,.514,.092,.918,.069,.244,OAK)
		32:
			jar(0,.142,0,.273,.279,EDGE,1.2)
			for j in 5:
				var x := sin(j*1.4)*.196
				var z := cos(j*1.4)*.184
				jar(x,.343,z,.041,.253,"fa882b",2.29)
				orb(x,.479,z,.091,.181,.085,LEAF).rotation.z=j*.4
