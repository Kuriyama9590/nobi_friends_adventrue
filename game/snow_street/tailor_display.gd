extends RefCounted
## 裁缝铺的木作和布置。各面分别并入对应墙批次，俯看时跟着墙一起让开。
const WALNUT:="613830"
const EDGE:="8a543e"
const MAPLE:="cc8756"
const PINE:="275750"
const CLOTH:="26675d"
const IVORY:="ffe5b5"
const BRASS:="e2aa55"
const WINE:="a03839"
const BERRY:="cd4d44"
const CREAM:="f3d6ad"
const SWATCH:=["9a4444","e4a558","edd9ad","7d9c78","357771","546d92","c2716a"]
const UP:=Vector3.UP

# 四壁装饰都以墙面为原点，+Z 指向室内。
class Mount:
	var b
	var p:Vector3
	var r:Basis
	func _init(builder,origin:Vector3,yaw:float)->void:
		b=builder
		p=origin
		r=Basis(Vector3.UP,yaw)
	func at(x:float,y:float,z:float)->Vector3:return p+r*Vector3(x,y,z)
	func box(x:float,y:float,z:float,w:float,h:float,d:float,c:String,roll:=0.)->void:
		b.box(at(x,y,z),Vector3(w,h,d),c,r*Basis(Vector3.BACK,roll))
	func knot(x:float,y:float,z:float,d:float,c:String,glow:=false)->void:
		b.ball(at(x,y,z),Vector3.ONE*d,c,"glow" if glow else "solid",true)
	func petal(x:float,y:float,z:float,w:float,h:float,c:String,a:float)->void:
		b.ball(at(x,y,z),Vector3(w,h,minf(w,h)*.58),c,"solid",true,r*Basis(Vector3.BACK,a))
	func wire(x:float,y:float,z:float,u:float,v:float,q:float,d:float,c:String)->void:
		b.rod(at(x,y,z),at(u,v,q),d,c)
	func disc(x:float,y:float,z:float,d:float,h:float,c:String)->void:
		b.cyl(at(x,y,z),Vector3(d,h,d),c,1.,r*Basis(Vector3.RIGHT,PI*.5),"solid",20)

static func _garland(m:Mount,x:float,y:float,w:float,dip:float,depth:float)->void:
	var n:=ceili(w/.085)
	var prev:=m.at(x,y,depth)
	for i in range(1,n+1):
		var u:=float(i)/n
		var cx:=x+w*u
		var cy:=y-dip*sin(u*PI)
		var c:=m.at(cx,cy,depth)
		m.b.rod(prev,c,.033,PINE)
		var side:=1. if i%2==0 else -1.
		m.petal(cx-.028,cy+.024*side,depth+.013,.155,.073,["34745b","29604d","477956"][i%3],.39*side)
		m.petal(cx-.024,cy-.022*side,depth+.03,.129,.061,["5e885d","3f7455"][i%2],-.53*side)
		if i%4==1:
			m.knot(cx,cy-.029,depth+.065,.049,"ffe7a0",true)
			m.b.halo(m.at(cx,cy-.029,depth+.092),m.r.z,.17,.17,"ffd471",.48)
		elif i%4==3:
			m.knot(cx-.058,cy-.015,depth+.06,.047,"c23739")
			m.knot(cx-.017,cy+.005,depth+.058,.036,"e65643")
		prev=c

static func _ribbon(m:Mount,x:float,y:float,z:float,k:float,c:=WINE)->void:
	for s:float in [-1.,1.]:
		m.petal(x+.053*k*s,y+.011*k,z,.108*k,.074*k,c,.3*s)
		m.box(x+.035*k*s,y-.064*k,z,.041*k,.105*k,.015*k,c,.29*s)
		m.petal(x+.048*k*s,y+.004*k,z+.015*k,.061*k,.018*k,"853031",.38*s)
	m.knot(x,y,z+.018*k,.047*k,BRASS)

static func _star(m:Mount,x:float,y:float,z:float,k:float)->void:
	for i in 5:
		var a:=TAU*i/5.
		m.petal(x+.042*k*sin(a),y+.042*k*cos(a),z,.077*k,.123*k,"ffca62",-a)
	m.knot(x,y,z+.024*k,.043*k,"fff3b7",true)

static func _trim(m:Mount,w:float)->void:
	m.box(0,3.29,.075,w,.13,.15,WALNUT)
	m.box(0,3.212,.061,w,.033,.12,BRASS)
	for s:float in [-1.,1.]:
		m.box(s*(w*.5-.069),1.68,.049,.139,3.24,.085,EDGE)
		m.box(s*(w*.5-.069),1.68,.092,.084,3.24,.02,MAPLE)
		m.box(s*(w*.5-.069),3.07,.092,.173,.23,.18,WALNUT)

static func _valance(m:Mount,cx:float,w:float)->void:
	# 折褶、拱形花边、压线分别沿面料曲线生成。窗格中段保持通透。
	var width:=w+.2
	var x0:=cx-width*.5
	var scallops:=5 if w>2. else 3
	m.wire(x0-.075,2.55,.096,x0+width+.075,2.55,.096,.031,BRASS)
	for sx:float in [-1.,1.]:
		m.knot(cx+sx*(width*.5+.077),2.55,.096,.078,BRASS)
	var n:=scallops*12
	var prev:Array[Vector3]=[]
	for i in range(n+1):
		var u:=float(i)/n
		var x:=x0+u*width
		var z:=.139+.029*cos(u*TAU*scallops*2.)
		var y:=2.322-.096*sin(fmod(u*scallops,1.)*PI)
		var a:=[m.at(x,2.562,z),m.at(x,2.45,z),m.at(x,y+.048,z),m.at(x,y+.028,z),m.at(x,y,z+.003)]
		if i>0:
			var normal:Vector3=(a[0]-prev[0]).cross(UP).normalized()
			for j in 4:
				var color:String=["863237","b03d3c" if i%3 else "a43539",IVORY,"ce6250"][j]
				m.b.quad(prev[j],a[j],a[j+1],prev[j+1],normal,color)
		prev.assign(a)
		if i%12==6:
			m.petal(x,2.376,z+.012,.035,.066,IVORY,0.)
			m.petal(x,2.376,z+.015,.035,.066,IVORY,PI*.5)
			m.knot(x,y-.028,z,.047,BRASS)
	for side:float in [-1.,1.]:
		var edge:=cx+side*(w*.5-.015)
		var span:=.17 if w>2. else .093
		# 棉帘从窗杆向中段收起，再散开到木窗台上。
		var last:Array[Vector3]=[]
		for k in 15:
			var q:=float(k)/14.
			var u:=1.-.62*exp(-pow((q-.59)/.24,2.))
			var from:=edge+side*.048
			var line:Array[Vector3]=[]
			for j in 13:
				var t:=j/12.
				var height:=lerpf(2.48,.704,q)+.025*cos(t*TAU*3.)*q
				line.append(m.at(from-side*(span+.095)*t*u+.029*side*sin(q*PI),height,.108+.027*cos(t*TAU*3.)*u))
				if k and j:
					var norm:Vector3=(line[j]-line[j-1]).cross(UP).normalized()*-side
					m.b.quad(last[j-1],last[j],line[j],line[j-1],norm,["942e32","a73938","b94940","a63431"][j%4] if j<12 else "d99256")
			last=line
		m.box(edge,1.427,.151,.139,.064,.037,BRASS)
		m.knot(edge,1.424,.18,.045,"ffd28e")
	m.box(cx,.619,.085,w+.14,.048,.193,MAPLE)
	m.box(cx,.563,.061,w+.09,.074,.12,EDGE)
	m.box(cx,.578,.123,w+.06,.015,.008,BRASS)
	for i in range(1,4 if w>2. else 2):
		var x:=cx-w*.5+w*i/(4 if w>2. else 2)
		m.box(x,1.50,.013,.026,1.76,.044,WALNUT)
		m.box(x,1.50,.037,.009,1.76,.005,MAPLE)

static func _pot(m:Mount,x:float,y:float,z:float,scale:float)->void:
	var c:=m.at(x,y,z)
	m.b.cyl(c+UP*.069*scale,Vector3(.156,.138,.156)*scale,"b35d3e",.76)
	m.b.cyl(c+UP*.13*scale,Vector3(.183,.038,.183)*scale,"d9875c")
	m.b.cyl(c+UP*.151*scale,Vector3(.146,.006,.146)*scale,"684234")
	for i in 11:
		var a:=TAU*float(i)/11.
		var h:float=(.233+.049*sin(i*9.2))*scale
		var v:=m.r*Basis(UP,a)
		m.b.ball(c+UP*h+v.z*.047*scale,Vector3(.069,.219,.049)*scale,["21534a","396957","73945a"][i%3],"solid",true,v*Basis(Vector3.RIGHT,.3+.42*absf(sin(i*2.8))))
	for i in 4:
		m.knot(x+.034*sin(1.7*i)*scale,y+(.352+.016*cos(i))*scale,z+.02*scale,.042*scale,"cc403a")

static func front(b)->void:
	var m:=Mount.new(b,Vector3(3.3,0,4.68),PI)
	_trim(m,6.6)
	_valance(m,1.67,2.30)
	_valance(m,-2.33,1.14)
	for span in [[1.67,2.27],[-2.33,1.11]]:
		var count:=roundi(span[1]/.13)
		for k in count:
			m.box(span[0]+(k-(count-1)*.5)*.13,.346,.016,.12,.392,.028,PINE if k%2 else CLOTH)
		m.box(span[0],.19,.045,span[1],.049,.086,WALNUT)
	# 门头的松枝和黄铜铃。两个窗台各保留一段空处给自然光。
	_garland(m,-3.03,2.93,1.56,.22,.094)
	_garland(m,-1.47,2.93,1.71,.28,.116)
	_garland(m,.24,2.93,2.79,.27,.105)
	for x in [-1.47,.24]:
		_ribbon(m,x,2.923,.178,1.47)
		m.wire(x,2.89,.153,x,2.66,.153,.012,BRASS)
		_star(m,x,2.63,.167,.78)
	m.box(-.62,2.361,.044,1.81,.102,.105,EDGE)
	m.box(-.62,2.405,.072,1.86,.039,.15,BRASS)
	_ribbon(m,-.62,2.476,.097,1.1)
	b.cyl(m.at(-.62,2.363,.128),Vector3(.126,.108,.126),"da9449",.48)
	m.knot(-.62,2.306,.131,.039,WALNUT)
	_pot(m,2.44,.644,.094,1.)
	_pot(m,2.155,.644,.091,.68)
	_pot(m,-2.542,.644,.088,.89)
	for i in 3:
		var c:=m.at(-2.06-.114*i,.646,.101)
		b.cyl(c+UP*.048,Vector3(.089,.095,.089),["f4dda9","d99e60","b65142"][i])
		b.cyl(c+UP*.098,Vector3(.103,.018,.103),PINE)
	# 挂有包裹领取号码的小铜钩和门旁挂带。
	for i in 3:
		var x:float=.275+i*.082
		m.knot(x,1.59,.055,.037,BRASS)
		m.wire(x,1.59,.064,x+.012,1.47+i*.031,.064,.011,WALNUT)
		m.box(x+.012,1.395+i*.031,.076,.072,.136,.012,[CREAM,BRASS,BERRY][i],.13)

static func _shelf(m:Mount,x:float,y:float,z:float,w:float,d:float)->void:
	m.box(x,y,z+d*.5,w,.052,d,EDGE)
	m.box(x,y+.027,z+d*.5,w+.014,.023,d+.01,MAPLE)
	m.box(x,y-.003,z+d,w,.021,.015,BRASS)
	for side:float in [-1.,1.]:
		var ax:=x+side*w*.39
		m.wire(ax,y-.18,z+.017,ax,y-.032,z+d*.91,.022,WALNUT)
		m.box(ax,y-.105,z+.017,.04,.211,.026,WALNUT)
		m.knot(ax,y-.17,z+.038,.022,BRASS)

static func _spool(m:Mount,x:float,y:float,z:float,c:String,height:=.164)->void:
	var pos:=m.at(x,y,z)
	m.b.cyl(pos+UP*height*.52,Vector3(.103,height-.014,.103),c)
	for dy:float in [.012,height]:
		m.b.cyl(pos+UP*dy,Vector3(.128,.019,.128),"dfaa6c")
	for j in 3:
		m.b.cyl(pos+UP*(height*(.24+.211*j)),Vector3(.106,.004,.106),Color(c).lightened(.17).to_html(false))

static func _parcel(m:Mount,x:float,y:float,z:float,w:float,h:float,c:String,ribbon:String)->void:
	m.box(x,y+h*.47,z,w,h*.94,.172,c)
	m.box(x,y+h*.88,z,w+.018,.044,.183,Color(c).lightened(.14).to_html(false))
	m.box(x,y+h*.48,z+.096,.046,h+.013,.008,ribbon)
	m.box(x,y+h*.48,z+.096,w+.019,.021,.008,ribbon)
	m.box(x,y+h+.003,z,.046,.013,.192,ribbon)
	_ribbon(m,x,y+h+.024,z,.74,ribbon)
	m.box(x+.062,y+h*.54,z+.107,.069,.09,.006,IVORY,.29)

static func _panels(m:Mount)->void:
	_trim(m,4.67)
	for i in 17:
		var x:float=(i-8)*.265
		m.box(x,.593,.033,.251,.843,.017,"8c5038")
		m.box(x,.593,.043,.204,.774,.014,"ae6947")
		m.box(x,.593,.051,.174,.728,.008,"a15d3e")
	m.box(0,1.064,.045,4.6,.075,.085,EDGE)
	m.box(0,1.116,.047,4.63,.032,.108,MAPLE)
	m.box(0,1.078,.091,4.61,.015,.009,BRASS)

static func _swatch(m:Mount,x:float,y:float,z:float,w:float,h:float,c:String,pattern:int)->void:
	m.box(x,y,z,w,h,.022,c)
	var bright:=Color(c).lightened(.32).to_html(false)
	var ink:=Color(c).darkened(.29).to_html(false)
	for i in range(1,5):
		if pattern%3==0:
			m.box(x-w*.5+i*w/5.,y,z+.012,.013,h,.003,bright)
		elif pattern%3==1:
			m.box(x,y-h*.5+i*h/5.,z+.012,w,.016,.004,ink)
			m.box(x-w*.5+i*w/5.,y,z+.015,.009,h,.002,bright)
		else:
			for j in 3:
				m.box(x+(j-1)*w*.31,y-h*.5+i*h/5.,z+.014,.028,.028,.007,bright,PI*.25)
	m.box(x,y+h*.49,z+.019,w+.007,.026,.025,IVORY)
	m.knot(x,y+h*.49,z+.046,.03,BRASS)

static func west(b)->void:
	var m:=Mount.new(b,Vector3(0,0,2.34),PI*.5)
	_panels(m)
	# 工作台后，左边是真线轴，右边是分色的布卡和裁剪图。
	_shelf(m,-.36,2.49,.008,2.13,.217)
	for i in 10:
		_spool(m,-1.25+.151*i,2.527,.105,SWATCH[(i+1)%7],.156+.04*(i%3))
	_pot(m,.444,2.53,.114,1.1)
	m.box(-.364,1.978,.041,1.99,.793,.066,WALNUT)
	m.box(-.364,1.978,.076,1.93,.735,.019,"b37b50")
	for s:float in [-1.,1.]:
		m.box(-.364+s*.953,1.978,.091,.02,.758,.015,BRASS)
	for i in 5:
		var h:=.398+.048*(i%3)
		_swatch(m,-1.156+i*.196,2.23-h*.5,.107,.17,h,SWATCH[i],i)
	m.box(.194,1.979,.108,.571,.615,.022,"f6e8c8",-.078)
	# 一件圆领短斗篷，板上是它的纸样，红粉笔画过一遍下摆。
	for s:float in [-1.,1.]:
		m.wire(.19+s*.072,2.19,.128,.19+s*.209,2.056,.128,.016,WALNUT)
		m.wire(.19+s*.209,2.056,.128,.19+s*.235,1.857,.128,.016,WALNUT)
		m.wire(.19+s*.235,1.857,.128,.19,1.791,.128,.016,WALNUT)
		m.wire(.19+s*.21,1.889,.131,.19,1.826,.131,.012,WINE)
		m.wire(.19+s*.072,2.19,.128,.19,2.126,.128,.016,WALNUT)
		m.knot(.19+s*.164,2.24,.129,.038,BRASS)
	for j in 4:m.knot(.19,2.099-.062*j,.136,.022,WINE)
	for x:float in [.764,.931,1.098]:
		m.knot(x,2.117,.078,.054,BRASS)
		m.box(x,1.79,.078,.07,.62,.02,["e2ba6e","f1d799","dcac55"][floori(x*10)%3],.0)
		for j in 13:m.box(x-.015,2.031-j*.041,.091,.023 if j%3 else .048,.006,.005,WALNUT)
	_garland(m,-2.12,3.145,4.23,.28,.07)

static func _coat(m:Mount,x:float,y:float,id:int)->void:
	var c:String=[BERRY,CLOTH,"dc9e49"][id]
	var second:String=[IVORY,"f7d598",PINE][id]
	var bottom:=y-.831
	m.b.torus(m.at(x,y-.054,.084),.1,.012,BRASS,m.r*Basis(Vector3.RIGHT,PI*.5))
	for s:float in [-1.,1.]:
		m.wire(x,y-.095,.084,x+s*.274,y-.227,.084,.025,MAPLE)
		m.petal(x+s*.224,y-.398,.09,.171,.406,c,s*.43)
		m.box(x+s*.291,y-.553,.093,.159,.073,.102,second,s*.43)
	# 短裙摆从肩部放开，一圈细滚边。
	m.b.cyl(m.at(x,y-.524,.093),Vector3(.533,.578,.137),c,.68,m.r,"solid",20)
	m.b.cyl(m.at(x,bottom+.017,.093),Vector3(.548,.048,.143),second,.965,m.r,"solid",20)
	m.box(x,y-.534,.161,.029,.562,.013,second)
	for s:float in [-1.,1.]:
		m.petal(x+s*.086,y-.265,.156,.21,.087,second,-s*.305)
		m.box(x+s*.124,y-.63,.159,.111,.112,.023,Color(c).darkened(.08).to_html(false))
		m.box(x+s*.124,y-.579,.174,.119,.023,.014,second)
	for j in 4:m.knot(x,y-.384-.089*j,.182,.037,BRASS)
	if id==0:_ribbon(m,x,y-.304,.17,.82,PINE)
	if id==1:_star(m,x+.128,y-.454,.168,.39)

static func east(b)->void:
	var m:=Mount.new(b,Vector3(6.6,0,2.34),-PI*.5)
	_panels(m)
	_shelf(m,.05,2.31,.02,3.32,.212)
	m.wire(-1.385,2.192,.101,1.46,2.192,.101,.024,BRASS)
	for i in 3:
		_coat(m,-.896+.78*i,2.193,i)
		_parcel(m,-1.241+.453*i,2.352,.117,.359,.214+.042*(i%2),[PINE,WINE,"c68448"][i],[BRASS,IVORY,WINE][i])
		for j in 3:
			var x:=.219+.48*i
			var y:=2.387+j*.078
			m.box(x,y,.122,.433-j*.02,.066,.174,SWATCH[(j+i*2+1)%7])
			m.box(x,y,.212,.338,.012,.004,SWATCH[(j+i*2+1)%7] if j%2 else CREAM)
			m.box(x+.094,y,.216,.045,.069,.006,IVORY)
	for i in 2:
		var x:=1.144+.22*i
		m.box(x,1.871,.1,.148,.564,.035,[WINE,"286357"][i])
		for j in 5:
			m.box(x,1.648+j*.084,.121,.149,.024,.007,CREAM)
			m.box(x-.065+.031*j,1.566,.096,.019,.082,.023,IVORY)
	# 提货架上留出一段空白，隔开松枝与货物。
	_garland(m,-2.12,3.145,4.23,.223,.081)

static func back(b)->void:
	var m:=Mount.new(b,Vector3(3.3,0.,0.),0.)
	_trim(m,6.6)
	# 围巾和帽子的成品盒放在衣架上方，挂钩仍然好取。
	_shelf(m,-1.76,2.238,.0,2.548,.386)
	for i in 5:
		var x:float=-2.737+.49*i
		var h:=.192+.03*(i%3)
		_parcel(m,x,2.277,.256,.416,h,[WINE,PINE,"af7549","74618c","5c8a73"][i],BRASS if i%2 else IVORY)
	_garland(m,-3.07,3.076,3.05,.28,.111)
	_garland(m,-.02,3.076,3.07,.251,.096)
	_ribbon(m,0.,3.057,.163,1.44)

static func rug(b)->void:
	# 保留中央试衣区，四角各一个金线八芒星。各圈在原地毯平面上方不到四毫米。
	var center:=Vector3(3.45,.0741,2.65)
	for x:float in [-1.,1.]:
		for z:float in [-1.,1.]:
			var c:=center+Vector3(x*1.61,0.,z*.792)
			for i in 8:
				var a:=PI*i/4.
				var r:=Basis(UP,a)
				b.box(c+r.z*.095,Vector3(.031,.0018,.148),"d1a55f",r)
			b.box(c+UP*.0012,Vector3(.081,.001,.081),BERRY,Basis(UP,PI*.25))
			b.box(c+UP*.002,Vector3(.045,.001,.045),IVORY,Basis(UP,PI*.25))
	for i in 2:
		var dx:=1.99 if i else .0
		var dz:=.0 if i else 1.19
		var rot:=Basis(UP,PI*.5*i)
		for s:float in [-1.,1.]:
			for j in (19 if i else 33):
				var t:=float(j-(9 if i else 16))*.117
				var c:=center+Vector3(dx*s,0.,dz*s)+rot.x*t
				b.box(c,Vector3(.056,.002,.017),CREAM,rot)
			for j in 3:
				var c:=center+Vector3((1.698 if i else .0)*s,.0003,(.898 if not i else .0)*s)+rot.x*(j-1)*.14
				b.box(c,Vector3(.072,.001,.072),WINE if j==1 else "d6af6a",rot*Basis(UP,PI*.25))
