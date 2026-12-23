extends RefCounted
## 飞越雪镇。以积雪最高点为屋顶局部原点，+Z 面向街道。
const Shop = preload("res://snow_street/fitting_room.gd")
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const SKY := ["b6cee9","91accf","6e86b3","526895"]
const ICE := ["829bca","647eb2","4f6395","414f7b"]
const DARK := ["353558","313556","292e55","252b4d"]
const PAINT := ["875062","676589","576e89","97625d","546583","686393"]
const LIGHT := ["ffd27b","ffad60","ffe4a1","ffbe63"]
const BULB := ["ff8570","ffdb80","81ead9","ffbf73","ffaaba"]

static func town(parent:Node3D,mats:Dictionary)->void:
	var v := Village.new()
	v.rng.seed = 241224
	v.ground()
	for row in 4:
		v.street(row)
	v.b.finish(parent,mats,[])

class Village:
	var b := Shop.Builder.new({})
	var rng := RandomNumberGenerator.new()
	var origin := Vector3.ZERO
	var basis := Basis.IDENTITY
	var layer := 0

	func p(x:float,y:float,z:float)->Vector3:
		return origin+basis*Vector3(x,y,z)

	func box(x:float,y:float,z:float,w:float,h:float,d:float,c:String,roll:=0.)->void:
		b.box(p(x,y,z),Vector3(w,h,d),c,basis*Basis(Z,roll))

	func quad(a:Vector3,q:Vector3,r:Vector3,s:Vector3,out:Vector3,c:String,lit:=false)->void:
		var n:=(q-a).cross(s-a).normalized()
		if n.dot(basis*out)<0.: n=-n
		b.quad(a,q,r,s,n,c,"glow" if lit else "solid")

	func tri(a:Vector3,q:Vector3,r:Vector3,out:Vector3,c:String,lit:=false)->void:
		var n:=(q-a).cross(r-a).normalized()
		if n.dot(basis*out)<0.: n=-n
		b.tri_auto(a,q,r,n,n,n,Color(c),"glow" if lit else "solid")

	func panel(x:float,y:float,z:float,w:float,h:float,c:String,lit:=false)->void:
		quad(p(x-w*.5,y,z),p(x+w*.5,y,z),p(x+w*.5,y+h,z),p(x-w*.5,y+h,z),Z,c,lit)

	func ground()->void:
		# 雪坡从最近一排延伸到远处，底端藏进远山。
		var last := PackedVector3Array()
		for row in 10:
			var points := PackedVector3Array()
			for j in 22:
				var h := -8.05 + .45*sin(row*1.6+j*.66) + rng.randf_range(-.25,.25)
				if row>5: h+=(row-5)*.71
				points.append(p(-52.5+j*5.,h,6.-row*5.))
				if row>0 and j>0:
					quad(last[j-1],last[j],points[j],points[j-1],UP,"424e79" if row%2==0 else "454f7d")
			last=points
		for row in 2:
			var z := -38.-row*8.
			var a := p(-72.,-4.,z)
			for j in 36:
				var q:=p(-68.+4*j,-4.5+row*.98+1.34*sin(j*.7+row*1.53)+rng.randf_range(-.66,.66),z)
				quad(a,q,Vector3(q.x,-12.,z),Vector3(a.x,-12.,z),Z,"333e66" if row==0 else "293559")
				a=q

	func street(row:int)->void:
		layer=row
		var x:float = -38.-row*2.-rng.randf_range(0.,2.)
		var index := 0
		while x<38.+row*2.:
			var w:=rng.randf_range(1.43,2.42)
			var gap:=rng.randf_range(.74,2.31)
			var depth:=rng.randf_range(1.37,1.85)
			var z:float=[-2.55,-9.14,-16.95,-24.][row]+rng.randf_range(-.59,.49)
			var y:float=[-2.45,-2.79,-3.06,-3.53][row]-rng.randf_range(0.,1.49)
			if row==0 and index%5==2: y=-2.45
			var rise:=w*rng.randf_range(.71,1.09)
			origin=Vector3(x+w,y,z)
			basis=Basis(UP,rng.randf_range(-.24,.24))
			house(w,depth,rise,index)
			if gap>1.06 or index%3==0:
				origin=Vector3(x+2*w+gap*.5,rng.randf_range(-3.79,-1.73)-row*.485,z+rng.randf_range(.33,1.65))
				basis=Basis(UP,rng.randf()*PI)
				pine(minf(gap*.54+.20,1.21),rng.randf_range(2.75,4.23))
			if row<2 and index%3==1:
				origin=Vector3(x+rng.randf_range(.3,w),y-rng.randf_range(.59,1.43),z-depth-1.25)
				basis=Basis(UP,rng.randf()*PI)
				pine(.82,2.94)
			index+=1
			x+=2.*w+gap

	func house(w:float,d:float,rise:float,index:int)->void:
		var wall:String=PAINT[rng.randi_range(0,PAINT.size()-1)] if layer<2 else DARK[layer]
		var timber:String=DARK[layer]
		var e:=-rise-.21
		var z:=d-.22
		var side:=w-.225
		var base:=-10.-origin.y
		var joint:=e+rise*.225/w+.058
		box(0.,(joint+base)*.5,0.,side*2.,joint-base,z*2.,wall)
		for s:float in [-1.,1.]:
			tri(p(-side,joint,s*z),p(side,joint,s*z),p(0.,-.152,s*z),Z*s,wall)
			roof(s,w,d,rise)
		if rng.randf()<.78:
			chimney(w*(.38 if index%2 else -.41),rng.randf_range(-.64,.25)*d,rise)
		# 山墙横梁、遮雨板、窗下的雪。
		var f:=z+.012
		panel(0.,e-.07,f,2.*side,.143,timber)
		var round_window:bool = index%3==1 and layer<2
		if round_window:
			rose(.315*minf(rise,1.51),e+rise*.345,f+.03)
		else:
			window(0.,e+.076,f+.018,minf(.89,w*.47),rise*.48)
		var count:=3 if side>1.7 else 2
		for j in count:
			var u:=side*((float(j)+.5)/count*2.-1.)
			window(u,e-1.393,f+.014,.624,.90)
		if layer>=2: return
		for s:float in [-1.,1.]:
			panel((side-.056)*s,base,f,.106,e-base,timber)
			var xx:float=(side+.012)*s
			for j in 2:
				var zz:=z*(j-.5)
				quad(p(xx,e-1.39,zz-.284),p(xx,e-1.39,zz+.284),p(xx,e-.49,zz+.284),p(xx,e-.49,zz-.284),X*s,LIGHT[index%4],true)
				box(xx,e-.945,zz,.056,.964,.059,timber)
			if layer==0:
				var a:=atan2(rise,w)
				box(w*.5*s,-.5*rise-.216,d-.033,Vector2(w,rise).length(),.158,.101,timber,-s*a)
		if layer==0 and index%3!=0:
			festoon(w,d,rise,index)

	func roof(s:float,w:float,d:float,rise:float)->void:
		var n:=6 if layer==0 else (3 if layer==1 else 1)
		var a:=p(0,0,-d)
		var q:=p(s*w,-rise,-d)
		var end:=q
		var bottom:=q-UP*.206
		for j in range(1,n+1):
			var depth:=-d+2.*d*j/n
			var ridge:=p(0.,-.037*pow(sin(PI*j/n),2.),depth)
			var lip:=p(s*(w+rng.randf_range(0.,.06)),-rise+rng.randf_range(-.04,.044),depth)
			var toe:=lip-UP*rng.randf_range(.165,.266)
			quad(a,q,lip,ridge,UP,SKY[layer])
			quad(q,bottom,toe,lip,X*s,ICE[layer])
			quad(bottom,toe,ridge-UP*.206,a-UP*.206,-UP,DARK[layer])
			a=ridge
			q=lip
			bottom=toe
		quad(a,q,bottom,a-UP*.206,Z,ICE[layer])
		quad(p(0.,0.,-d),end,end-UP*.206,p(0.,-.206,-d),-Z,ICE[layer])
		if layer==0:
			# 屋檐上落下长短不一的冰凌。
			for i in 4:
				var t:=rng.randf_range(.32,.97)
				var center:=p(0.,-.15,d+.006).lerp(q-UP*.141,t)
				tri(center-X*.032,center+X*.032,center-UP*rng.randf_range(.14,.36),Z,"a4c5e1")

	func chimney(x:float,z:float,rise:float)->void:
		var top:=rng.randf_range(.27,.696)
		var low:=-rise*.735
		box(x,(low+top)*.5,z,.454,top-low,.476,"744055" if layer<2 else DARK[layer])
		box(x,top-.081,z,.573,.18,.579,DARK[layer])
		box(x,top+.044,z,.613,.115,.62,SKY[layer])
		if layer<2:
			box(x,top+.121,z,.272,.058,.287,DARK[layer])
			for i in 4:
				panel(x+(.083 if i%2 else -.089),top-.316-i*.158,z+.239,.174,.082,"a45b57")

	func window(x:float,y:float,z:float,w:float,h:float)->void:
		var frame:String=DARK[layer]
		var light:String=LIGHT[rng.randi_range(0,3)]
		var on:=rng.randf()>.145
		panel(x,y-.058,z,w+.126,h+.127,frame)
		panel(x,y,z+.012,w,h,light if on else ICE[layer],on)
		if layer>=2: return
		panel(x,y,z+.019,.049,h,frame)
		panel(x,y+h*.544,z+.019,w,.05,frame)
		if layer==0:
			box(x,y-.068,z+.046,w+.202,.082,.205,SKY[layer])
			panel(x,y+h+.056,z+.018,w+.19,.067,ICE[layer])

	func rose(rad:float,y:float,z:float)->void:
		var center:=p(0.,y,z)
		for j in 12:
			var a:=TAU*j/12.
			var q:=a+TAU/12.
			var u:=basis*Vector3(cos(a),sin(a),0)
			var v:=basis*Vector3(cos(q),sin(q),0)
			quad(center+u*rad,center+v*rad,center+v*(rad+.072),center+u*(rad+.072),Z,DARK[layer])
			tri(center,center+u*rad,center+v*rad,Z,"ffca68",true)
		for j in 4:
			box(0.,y,z+.018,rad*2.,.036,.031,DARK[layer],PI*j/4.)
		panel(0.,y-.071,z+.042,.142,.142,"ffeaa4",true)


	func festoon(w:float,d:float,rise:float,index:int)->void:
		var prev:=p(-w,-rise-.22,d+.046)
		for j in range(1,17):
			var t:=float(j)/16.
			var lamp:=p(w*(2.*t-1.),-rise-.22-.284*absf(sin(TAU*t)),d+.046)
			var mid:=(prev+lamp)*.5
			quad(prev-UP*.017,lamp-UP*.017,lamp+UP*.017,prev+UP*.017,Z,"213351")
			var q:=mid-UP*.061
			var u:=basis.x*.052
			var c:String=BULB[(j+index)%BULB.size()]
			quad(q-u,q-UP*.069,q+u,q+UP*.064,Z,c,true)
			prev=lamp

	func pine(w:float,h:float)->void:
		var levels:=4 if layer<2 else 3
		var n:=12 if layer==0 else 8
		var green:=["24415a","283d58","273553","263251"]
		box(0.,(-10.-origin.y-h)*.5,0.,.24,10.+origin.y-h+.49,.24,DARK[layer])
		for j in levels:
			var fraction:=float(j)/(levels-1)
			var r:=w*(1.-.58*fraction)
			var base:=-h*(1.-.667*fraction)
			var height:=h*(.44-.107*fraction)
			var top:=p(0.,base+height,0.)
			var branch:=PackedVector3Array()
			var snow:=PackedVector3Array()
			var curl:=PackedVector3Array()
			for i in n:
				var a:=(i+j*.52)*TAU/n
				var wave:=i%2==0
				var offset:=Vector3(cos(a),0.,sin(a))*r*(1. if wave else .86)
				var pt:=p(offset.x,base+(.0 if wave else .113),offset.z)
				branch.append(pt)
				snow.append(pt.lerp(top,.212)+basis*offset*.156)
				curl.append(pt.lerp(top,.148)+basis*offset*.108)
			for i in n:
				var out:=basis.inverse()*(branch[i]-origin)
				out.y=.33
				tri(top,snow[i],snow[i-1],out,SKY[layer])
				quad(snow[i-1],snow[i],curl[i],curl[i-1],out,ICE[layer])
				quad(curl[i-1],curl[i],branch[i],branch[i-1],out,green[layer])
				if layer<2:
					tri(p(0.,base+.16,0.),branch[i],branch[i-1],-UP,DARK[layer])
				if layer==0 and i%2==0:
					var t:=branch[i]+UP*.046
					quad(t-X*.049,t-UP*.06,t+X*.049,t+UP*.06,Z,BULB[(i+j)%BULB.size()],true)
