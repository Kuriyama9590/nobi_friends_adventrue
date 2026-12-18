extends RefCounted
## 所有屋面都以原墙顶中心为原点。横屋脊沿局部 X，前山墙沿局部 Z。
const WOOD := Color("74412c")
const HONEY := Color("dc9b4c")
const PLASTER := Color("ffebc1")
const GLASS := Color(.55,.78,.8,.42)
var k
var town
var origin:Vector3
var axes:Basis
var paint:Color

func at(x:float,y:float,z:float) -> Vector3:
	return origin+axes*Vector3(x,y,z)

func beam(a:Vector3,b:Vector3,r:float,c:Color) -> void:
	k.beam(a,b,r,r,c)

func build(world,kit,center:Vector3,basis:Basis,width:float,depth:float,peak:float,tint:Color,form:String,cap:String) -> void:
	town=world
	k=kit
	origin=center
	paint=tint
	axes=basis
	if form=="纵":
		axes=basis*Basis(Vector3.UP,PI*.5)
		var temp:=width
		width=depth
		depth=temp
	var w:=width*.5
	var d:=depth*.5
	match form:
		"双":
			for s:float in [-1.,1.]:
				town._roof(k,at(s*w*.5,0,0),depth,w,peak,tint,axes*Basis(Vector3.UP,PI*.5))
			beam(at(0,.03,-d),at(0,.03,d),.16,WOOD)
		"四坡","折","玻璃":
			_slopes(w,d,peak,form)
		_:
			town._roof(k,origin,width,depth,peak,tint,axes)
			if form in ["左翼","右翼"]:
				var x:=w*(.41 if form=="右翼" else -.41)
				var span:=minf(w*.96,4.2)
				town._roof(k,at(x,.02,d*.5),d+.18,span,peak*.89,tint,axes*Basis(Vector3.UP,PI*.5))
				var p:=at(x,peak*.37,d+.12)
				k.cylinder(p,p+axes.z*.1,.431,WOOD,16)
				k.cylinder(p+axes.z*.11,p+axes.z*.13,.342,GLASS,16)
				for v:Vector3 in [axes.x,axes.y]:
					beam(p-v*.34+axes.z*.15,p+v*.34+axes.z*.15,.055,PLASTER)
	# 装饰跟随主脊；双山墙的屋脊在两翼中央。
	var anchor:=at(-w*.5,peak,0) if form=="双" else at(0,peak,0)
	var along:=axes.z if form=="双" else axes.x
	if form=="纵" or form=="双":
		var count:=2 if form=="双" else 1
		for j in count:
			var ridge:=anchor+axes.x*w*j
			for sign_z:float in [-1.,1.]:
				var tip:=ridge+along*sign_z*(d if form=="双" else w)
				var end:=tip-Vector3.UP*peak
				beam(end,tip,.143,WOOD)
				var extent:=w*.5 if form=="双" else d
				var sideways:=axes.x if form=="双" else axes.z
				for s:float in [-1.,1.]:
					beam(end+sideways*s*extent*.64,end+Vector3.UP*peak*.75,.112,WOOD)
				k.cylinder(end+Vector3.UP*peak*.425,end+Vector3.UP*peak*.425+along*sign_z*.11,.38,WOOD,16)
				k.cylinder(end+Vector3.UP*peak*.425+along*sign_z*.12,end+Vector3.UP*peak*.425+along*sign_z*.16,.295,GLASS,16)
	if cap=="风帆":
		axes=basis
		_sails(at(0,peak*.87,w+.38))
	elif cap in ["气楼","钟亭","采光"]:
		_lantern(anchor,cap,axes*Basis(Vector3.UP,PI*.5) if form=="双" else axes)
	elif cap in ["小旗","风标"]:
		var top:=anchor+Vector3.UP*1.34
		beam(anchor-Vector3.UP*.16,top,.093,WOOD)
		k.ball(top,Vector3.ONE*.132,HONEY,8)
		var vane:=(basis.x+basis.z*.28).normalized()
		if cap=="小旗":
			k.tri(top-Vector3.UP*.11,top+vane*1.29-Vector3.UP*.41,top-Vector3.UP*.71,Color("c74533"))
		else:
			beam(top-vane*.99-Vector3.UP*.3,top+vane*.99-Vector3.UP*.3,.078,WOOD)
			for s:float in [-1.,1.]:
				k.tri(top+vane*s*1.1-Vector3.UP*.3,top+vane*s*.62,top+vane*s*.62-Vector3.UP*.61,HONEY)
	elif cap in ["烟道","双烟","炉管"]:
		var offset:=0. if form=="四坡" else .41
		for j in (2 if cap=="双烟" else 1):
			var foot:=anchor+along*(offset*minf(w,d)+j*.61)-Vector3.UP*.72
			var h:=1.95-j*.42
			var top:=foot+Vector3.UP*h
			k.box(foot+Vector3.UP*h*.5,Vector3(.56,h,.56),Color("a95d44"),axes)
			for y in [.37,.0]:k.box(top-Vector3.UP*y,Vector3(.69,.125,.69),PLASTER,axes)
			k.cylinder(top,top+Vector3.UP*.25,.203,WOOD,10,.254)
			k.cylinder(top+Vector3.UP*.25,top+Vector3.UP*.27,.18,Color("3c2b24"),10)
	elif cap=="天窗":
		for s:float in [-1.,1.]:
			var grade:=peak/d
			if form=="折":grade*=.36/.73
			var slope:=axes*Basis(Vector3.RIGHT,s*atan(grade))
			var offset:=d*(.37 if form=="折" else .46)
			var x:=w*.411*s if form=="左翼" else -s*w*.393
			var pos:=at(x,peak-grade*offset+.059,offset*s)
			k.box(pos,Vector3(1.86,.117,1.51),WOOD,slope)
			k.box(pos+slope.y*.078,Vector3(1.71,.055,1.36),GLASS,slope)
			for i in [-1.,1.]:k.box(pos+slope.y*.11+slope.x*i*.3,Vector3(.064,.08,1.42),PLASTER,slope)
			k.box(pos+slope.y*.11,Vector3(1.8,.07,.07),PLASTER,slope)
	town=null
	k=null

func _slopes(w:float,d:float,rise:float,form:String) -> void:
	var hip:=form=="四坡"
	var panes:=form=="玻璃"
	var ridge:=w*.49 if hip else w
	for s:float in [-1.,1.]:
		var a:=at(-ridge,rise,0)
		var b:=at(ridge,rise,0)
		var c:=at(w,0,d*s)
		var e:=at(-w,0,d*s)
		var bend:=at(-w,rise*.64,d*s*.73)
		var other:=at(w,rise*.64,d*s*.73)
		if hip:
			_panel(a,b,e,c,8,false)
			k.tri(at(w*s,0,-d),at(w*s,0,d),at(ridge*s,rise,0),paint.darkened(.09))
			for j in range(1,8):
				var t:=j/8.
				beam(at(w*s,0,-d).lerp(at(ridge*s,rise,0),t),at(w*s,0,d).lerp(at(ridge*s,rise,0),t),.052,paint.darkened(.25))
		else:
			_panel(a,b,bend,other,4,panes)
			_panel(bend,other,e,c,4,panes)
			var end:=at(w*s,0,0)
			for side:float in [-1.,1.]:
				var joint:=at(w*s,rise*.64,d*side*.73)
				var corner:=at(w*s,0,d*side)
				var apex:=at(w*s,rise,0)
				k.quad(end,corner,joint,apex,GLASS if panes else PLASTER)
				beam(corner,joint,.16,WOOD)
				beam(joint,apex,.16,WOOD)
				beam(joint,end,.1,WOOD)
			beam(end,at(w*s,rise,0),.12,WOOD)
		beam(e,c,.173,WOOD)
	beam(at(-ridge,rise,0),at(ridge,rise,0),.25,WOOD)

# 瓦尾搭在下一排上，收口面压暗，斜看也能看见瓦的厚度。
static func tile(kit,a:Vector3,b:Vector3,c:Vector3,d:Vector3,tone:Color) -> void:
	var lift:=Vector3.UP*.047
	kit.quad(a,c+lift,d+lift,b,Color(tone,.75))
	kit.quad(c+lift,c,d,d+lift,Color(tone.darkened(.32),.775))

func _panel(a:Vector3,b:Vector3,c:Vector3,d:Vector3,rows:int,panes:bool) -> void:
	var n:=ceili(a.distance_to(b)/(1.19 if panes else .79))
	for j in rows:
		var t:=float(j)/rows
		var u:=float(j+1)/rows
		var p:=a.lerp(c,t)
		var q:=b.lerp(d,t)
		var r:=a.lerp(c,u)
		var s:=b.lerp(d,u)
		for i in n:
			var f:=float(i)/n
			var g:=float(i+1)/n
			var tint:=GLASS if panes else paint.darkened(.085*u+.059*sin(8.7*i+5.3*j))
			if panes:k.quad(p.lerp(q,f),p.lerp(q,g),r.lerp(s,g),r.lerp(s,f),tint)
			else:tile(k,p.lerp(q,f),p.lerp(q,g),r.lerp(s,f),r.lerp(s,g),tint)
		if panes:beam(r,s,.054,WOOD)
	for j in n+1:
		if not panes and j!=0 and j!=n:continue
		beam(a.lerp(b,float(j)/n),c.lerp(d,float(j)/n),.108,WOOD)

func _lantern(p:Vector3,cap:String,frame:Basis) -> void:
	var span:=1.02 if cap=="钟亭" else 1.67
	var h:=1.33 if cap=="钟亭" else .84
	var top:=p+Vector3.UP*h
	k.box(p+Vector3.UP*.02,Vector3(span*2.,.62,1.33),WOOD,frame)
	for x in [-1.,1.]:
		for z in [-1.,1.]:
			var leg:Vector3=frame.x*span*x+frame.z*.616*z
			beam(p+leg,top+leg,.147,WOOD)
	if cap=="钟亭":
		k.cylinder(top,top-Vector3.UP*.81,.215,HONEY,12,.46)
		k.ball(top-Vector3.UP*.9,Vector3.ONE*.135,WOOD,8)
	else:
		k.box(p+Vector3.UP*.57,Vector3(span*2.,.597,1.23),GLASS if cap=="采光" else WOOD,frame)
		for i in 3:k.box(p+Vector3.UP*(.31+i*.19),Vector3(span*2.,.062,1.32),PLASTER,frame)
	town._roof(k,top,span*2.+.37,1.72,.61,paint,frame)

func _sails(p:Vector3) -> void:
	k.cylinder(p-axes.z*.61,p+axes.z*.17,.24,HONEY)
	for i in 4:
		var blade:=axes*Basis(Vector3.BACK,.56+i*PI*.5)
		k.box(p+blade.y*1.152,Vector3(.122,2.304,.13),WOOD,blade)
		for j in 6:k.box(p+blade.y*(.67+j*.291)+blade.x*.28,Vector3(.581,.248,.081),PLASTER,blade)
