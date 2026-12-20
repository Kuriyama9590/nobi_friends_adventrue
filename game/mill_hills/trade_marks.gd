extends RefCounted
## 从街道两端可辨认的双面实物剪影。住宅、公建不共用商店的吊架。
const SIGNS:={
	"05":"面包","11":"饼","12":"凿","L01":"蛋糕","L02":"熊","L03":"相机","L04":"音符",
	"L06":"瓶","L10":"骰子","N01":"石","N02":"布","N03":"麦","N05":"锯","N06":"花",
	"N07":"碗","N08":"茶","N12":"钥匙","N13":"锤","N14":"瓶","N15":"钟","N16":"书",
	"N19":"纸","N21":"线","N22":"鱼","N26":"衣","N31":"罐","N33":"帽","N34":"剪",
	"N36":"陶","N40":"蜂"
}
const Y:=Vector3.UP
const BEAM:=Color("603a2b")
const INK:=Color("24485a")
const GOLD:=Color("ffc256")
const PAPER:=Color("fff1cc")
const BERRY:=Color("da4c42")
const MINT:=Color("6bb498")

static func shop(k,id:String,front:Vector3,r:Basis) -> void:
	if not SIGNS.has(id):return
	var p:=front+r*Vector3(-1.15 if id=="L01" else 1.15,3.434,0)
	k.box(p+r.z*.793,Vector3(.106,.095,1.666),INK,r)
	k.box(p-Y*.172+r.z*.084,Vector3(.161,.644,.153),BEAM,r)
	k.beam(p-Y*.395+r.z*.112,p+r.z*.605,.067,.062,INK)
	k.ball(p+r.z*1.65,Vector3.ONE*.093,GOLD,10)
	var c:=p-Y*.692+r.z*.978
	for s:float in [-1.,1.]:
		var hook:=c+r.z*(.246*s)
		k.cylinder(hook+Y*.39,hook+Y*.696,.026,BEAM,8)
	k.cylinder(c-r.x*.064,c+r.x*.064,.551,BEAM,24)
	for s:float in [-1.,1.]:
		var face:=Basis(-s*r.z,Y,s*r.x)
		k.cylinder(c+face.z*.064,c+face.z*.086,.502,GOLD,24)
		k.cylinder(c+face.z*.086,c+face.z*.097,.465,INK,24)
		carve(k,c+face.z*.116,face,SIGNS[id])

static func carve(k,p:Vector3,b:Basis,kind:String) -> void:
	var x:=b.x
	var z:=b.z
	match kind:
		"凿","锯":
			var h:=b*Basis(Vector3.BACK,-.73)
			if kind=="凿":
				k.box(p-h.y*.142,Vector3(.111,.371,.076),GOLD,h)
				k.box(p+h.y*.135,Vector3(.069,.207,.051),PAPER,h)
				k.tri(p+h.y*.16,p+h.y*.327-h.x*.105,p+h.y*.327+h.x*.105,PAPER)
			else:
				k.box(p+h.y*.074,Vector3(.184,.521,.06),PAPER,h)
				k.box(p-h.y*.256,Vector3(.246,.137,.081),GOLD,h)
				for i in 6:
					var edge:=p+h.y*(i*.081-.16)+h.x*.087
					k.tri(edge,edge+h.y*.077,edge+h.x*.073,PAPER)
		"石":
			for i in 3:
				var q:=p+x*(i-1)*.15+Y*(.124 if i==1 else -.122)
				k.box(q,Vector3(.269,.207,.083),PAPER,b)
				k.box(q+Y*.074+z*.044,Vector3(.25,.04,.022),MINT,b)
		"锤":
			var h:=b*Basis(Vector3.BACK,-.61)
			k.box(p-h.y*.081,Vector3(.094,.622,.071),GOLD,h)
			k.box(p+h.y*.212,Vector3(.514,.19,.09),PAPER,h)
		"面包","饼":
			k.cylinder(p,p+z*.052,.31,GOLD,18)
			if kind=="面包":k.box(p-Y*.152,Vector3(.483,.264,.109),GOLD,b)
			for j in 3:
				var a:=p+x*(j-1)*.128+z*.068
				k.beam(a-Y*.042-x*.049,a+Y*.13+x*.049,.041,.043,BEAM)
		"麦":
			k.beam(p-Y*.32,p+Y*.28,.036,.037,GOLD)
			for s:float in [-1.,1.]:
				for j in 3:
					var a:=p+Y*(j*.149-.16)
					k.beam(a,a+x*s*.157+Y*.132,.084,.08,GOLD)
		"熊":
			for s:float in [-1.,1.]:
				var ear:=p+x*s*.201+Y*.179
				k.cylinder(ear,ear+z*.041,.129,GOLD,12)
			k.cylinder(p-Y*.041,p-Y*.041+z*.066,.272,GOLD,18)
			k.cylinder(p-Y*.141+z*.068,p-Y*.141+z*.091,.115,PAPER,12)
			for j in 3:
				var at:=p+x*(j-1)*.129-Y*(.115 if j==1 else -.012)
				k.cylinder(at+z*.067,at+z*.106,.034,BEAM,8)
		"蛋糕","帽":
			k.box(p-Y*.13,Vector3(.601,.135,.095),BERRY,b)
			k.box(p+Y*.039,Vector3(.431,.237,.08),PAPER,b)
			if kind=="蛋糕":k.ball(p+Y*.225,Vector3.ONE*.093,BERRY)
		"鱼":
			k.cylinder(p-x*.061,p-x*.061+z*.045,.226,MINT,14)
			k.tri(p+x*.074,p+x*.315+Y*.169,p+x*.315-Y*.169,GOLD)
			var eye:=p-x*.152+Y*.053
			k.cylinder(eye+z*.052,eye+z*.076,.046,INK,9)
		"花":
			for j in 6:
				var petal:=p+x.rotated(z,j*TAU/6)*.203
				k.cylinder(petal,petal+z*.03,.126,PAPER,10)
			k.cylinder(p,p+z*.046,.13,BERRY,12)
		"布","衣":
			if kind=="衣":
				k.box(p-Y*.037,Vector3(.347,.464,.051),PAPER,b)
				for s:float in [-1.,1.]:
					k.box(p+x*s*.222+Y*.104,Vector3(.164,.167,.066),PAPER,b*Basis(Vector3.BACK,-s*.55))
				k.cylinder(p+Y*.216+z*.034,p+Y*.216+z*.058,.093,INK,14)
			else:
				k.box(p+Y*.251,Vector3(.58,.045,.05),GOLD,b)
				for i in 3:
					k.box(p+x*(i-1)*.151-Y*(i%2)*.05,Vector3(.14,.498,.064),[BERRY,MINT,PAPER][i],b)
		"线":
			k.box(p,Vector3(.304,.432,.058),BERRY,b)
			for s:float in [-1.,1.]:k.box(p+Y*s*.248,Vector3(.446,.073,.078),GOLD,b)
			for j in 4:k.beam(p-x*.152+Y*(j-2)*.094+z*.042,p+x*.152+Y*(j-1)*.094+z*.042,.026,.027,PAPER)
		"剪":
			for s:float in [-1.,1.]:
				var q:=p+x*.128*s-Y*.197
				k.cylinder(q,q+z*.054,.113,GOLD,14)
				k.cylinder(q+z*.056,q+z*.071,.055,INK,14)
				k.beam(p+x*s*.094-Y*.145,p-x*s*.183+Y*.291,.073,.055,PAPER)
			k.cylinder(p+z*.029,p+z*.068,.06,BERRY,10)
		"纸":
			k.box(p,Vector3(.375,.493,.045),PAPER,b)
			for s:float in [-1.,1.]:
				var q:=p+Y*s*.239
				k.cylinder(q-x*.232,q+x*.232,.043,GOLD,8)
			for j in 3:k.box(p+z*.031+Y*(j-1)*.112,Vector3(.246,.027,.022),INK,b)
		"书":
			for s:float in [-1.,1.]:
				k.box(p+x*s*.165,Vector3(.29,.418,.046),PAPER,b)
				for j in 3:k.box(p+x*s*.161+Y*(j-1)*.102+z*.032,Vector3(.177,.031,.026),BEAM,b)
		"陶":
			k.cylinder(p-Y*.273,p-Y*.021,.146,BERRY,14,.293)
			k.cylinder(p-Y*.021,p+Y*.197,.293,BERRY,14,.125)
			k.cylinder(p+Y*.197,p+Y*.259,.166,GOLD,14)
			k.cylinder(p-Y*.067,p-Y*.021,.299,PAPER,14)
		"蜂":
			for s:float in [-1.,1.]:
				var wing:=p+Y*.141+x*.113*s
				k.cylinder(wing,wing+z*.044,.129,PAPER,14)
			k.cylinder(p-Y*.079+z*.051,p-Y*.079+z*.087,.221,GOLD,16)
			for j in 2:k.box(p+Y*(j*.144-.146)+z*.104,Vector3(.389,.064,.032),BEAM,b)
		"瓶","罐":
			k.box(p+Y*.15,Vector3(.156,.219,.063),PAPER,b)
			k.box(p+Y*.263,Vector3(.231,.073,.071),GOLD,b)
			k.cylinder(p-Y*.084,p-Y*.084+z*.064,.229,MINT if kind=="瓶" else BERRY,16)
			k.box(p-Y*.069+z*.082,Vector3(.37,.085,.036),PAPER,b)
		"音符","钥匙":
			var a:=p-x*.108-Y*.169
			k.cylinder(a,a+z*.058,.144,GOLD,14)
			k.beam(a+x*.086,a+x*.086+Y*.48,.08,.073,GOLD)
			k.box(p+Y*.27+x*.076,Vector3(.256,.088,.074),GOLD,b)
			if kind=="钥匙":k.cylinder(a+z*.059,a+z*.068,.068,INK,10)
		"相机","钟":
			if kind=="相机":k.box(p,Vector3(.632,.386,.071),MINT,b)
			k.cylinder(p+z*.037,p+z*.059,.198 if kind=="相机" else .304,PAPER,18)
			if kind=="相机":k.cylinder(p+z*.06,p+z*.078,.139,INK,14)
			else:
				k.beam(p+z*.08,p+Y*.21+z*.08,.046,.045,BEAM)
				k.beam(p+z*.08,p+x*.166+z*.08,.046,.045,BEAM)
		"骰子":
			k.box(p,Vector3(.514,.514,.055),PAPER,b)
			for i in 3:
				var pip:=p+(x+Y)*.146*(i-1)
				k.cylinder(pip+z*.032,pip+z*.061,.054,BERRY)
		"茶":
			k.box(p-Y*.087,Vector3(.458,.298,.094),MINT,b)
			k.cylinder(p+x*.222-Y*.066,p+x*.222-Y*.066+z*.063,.108,GOLD,14)
			k.cylinder(p+x*.222-Y*.066+z*.064,p+x*.222-Y*.066+z*.081,.056,INK,14)
			for i in 2:
				var leaf:=p+Y*.089
				k.tri(leaf,leaf+x*(i-.5)*.371+Y*.18,leaf+x*(i-.5)*.06+Y*.161,PAPER)
		"碗":
			k.cylinder(p-Y*.178,p+Y*.034,.144,PAPER,12,.324)
			for j in 3:
				var a:=p+x*(j-1)*.129+Y*.107
				k.beam(a,a+Y*.178+x*.046,.041,.045,GOLD)
