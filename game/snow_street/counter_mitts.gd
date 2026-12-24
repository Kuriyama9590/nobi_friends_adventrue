extends RefCounted
## 柜台店员双手：袖口沿肩—肘—腕放样，掌心固定在 (±.14,.315,.61) 捧住袋子。

static func present(b,species:int,coat:String,shade:String,sleeve:String,cuff:String)->void:
	for side in [-1.0,1.0]:
		var s:=float(side)
		var tag:="L" if s<0.0 else "R"
		var k:="mitts_%d_%s_"%[species,tag]
		var fur:="j"+coat
		var accent:="j"+shade
		var cloth:="f"+sleeve
		var trim:="f"+cuff
		# 袖身从小 z 到大 z 绕过手肘，腕部收进滚边袖口。
		_tube(b,k+"sleeve",[
			Vector3(s*.234,.314,.071),Vector3(s*.258,.313,.15),Vector3(s*.278,.311,.22),
			Vector3(s*.29,.31,.275),Vector3(s*.265,.309,.345),Vector3(s*.205,.31,.43),Vector3(s*.158,.31,.492)],
			[Vector2(.068,.064),Vector2(.064,.061),Vector2(.06,.058),Vector2(.058,.056),
			Vector2(.054,.052),Vector2(.05,.048),Vector2(.046,.044)],cloth)
		var wave:=.1 if species==7 else 0.0
		_tube(b,k+"cuff",[Vector3(s*.16,.31,.48),Vector3(s*.158,.31,.492),Vector3(s*.155,.31,.505),Vector3(s*.152,.31,.517)],
			[Vector2(.05,.048),Vector2(.055,.053),Vector2(.055,.053),Vector2(.049,.047)],trim,wave)
		b.oval(Vector3(s*.202,.322,.495),Vector3(.014,.018,.012),accent,Basis.IDENTITY)
		# 腕与掌根连续过渡，掌心位置不因物种改变。
		_tube(b,k+"palm",[Vector3(s*.153,.31,.51),Vector3(s*.146,.312,.548),Vector3(s*.14,.315,.585),
			Vector3(s*.14,.315,.618),Vector3(s*.14,.313,.646)],
			[Vector2(.039,.035),Vector2(.052,.039),Vector2(.074,.044),Vector2(.078,.042),Vector2(.062,.034)],fur)
		match species:
			6: # 刺猬：厚实短掌、四根钝爪与浅色爪尖
				for i in 4:
					var off:float=[-.05,-.017,.017,.048][i]
					var tip:=Vector3(s*(.132+off*.82),.301,.684-absf(off)*.12)
					_digit(b,k+"digit%d"%i,Vector3(s*(.14+off),.312,.636),tip,.0145,fur)
					b.oval(tip+Vector3(-s*.003,0,.006),Vector3(.013,.012,.022),accent,Basis(Vector3.UP,-s*.22))
			7: # 绵羊：毛茸腕口下分成两瓣的前蹄
				_tube(b,k+"fetlock",[Vector3(s*.14,.314,.57),Vector3(s*.14,.314,.592),Vector3(s*.14,.313,.612)],
					[Vector2(.06,.044),Vector2(.064,.047),Vector2(.054,.04)],fur,.12)
				for i in [-1.0,1.0]:
					var x:=s*.14+float(i)*.02
					_tube(b,k+"hoof%s"%("A" if i<0 else "B"),[Vector3(x,.311,.6),Vector3(x,.307,.635),Vector3(x-s*.003,.302,.672)],
						[Vector2(.023,.029),Vector2(.021,.027),Vector2(.014,.019)],accent)
			8: # 浣熊：细长五指、深色指尖与掌垫
				b.oval(Vector3(s*.14,.349,.612),Vector3(.062,.012,.052),accent,Basis.IDENTITY)
				var xs:=[-.062,-.031,0.0,.03,.06]
				var zs:=[.674,.696,.704,.694,.67]
				for i in 5:
					var base:=Vector3(s*(.14+xs[i]),.313,.634)
					var tip:=Vector3(s*(.14+xs[i]*.78-.01),.296,zs[i])
					_digit(b,k+"finger%d"%i,base,tip,.0115,fur)
					b.oval(tip,Vector3(.018,.018,.028),accent,Basis(Vector3.UP,-s*.2))
			9: # 企鹅：袖口外伸出扁平短翅，前端三枚羽尖
				_tube(b,k+"wing",[Vector3(s*.152,.31,.51),Vector3(s*.144,.312,.555),Vector3(s*.14,.314,.61),
					Vector3(s*.134,.312,.652),Vector3(s*.128,.309,.682)],
					[Vector2(.045,.03),Vector2(.072,.026),Vector2(.082,.023),Vector2(.06,.018),Vector2(.022,.01)],fur)
				b.oval(Vector3(s*.105,.327,.6),Vector3(.018,.012,.11),accent,Basis(Vector3.UP,s*.12))
				for i in 3:
					b.oval(Vector3(s*(.108+i*.02),.308,.679-absf(i-1)*.006),Vector3(.022,.016,.04),fur,Basis(Vector3.UP,s*(-.28+i*.24)))
			10: # 水獭：宽扁蹼掌、四指间带蹼与小爪尖
				for i in 3:
					var x:float=s*(.14+[-.028,0.0,.028][i])
					b.oval(Vector3(x,.309,.657),Vector3(.036,.014,.05),fur,Basis(Vector3.UP,-s*.1))
				for i in 4:
					var off:float=[-.052,-.018,.018,.05][i]
					var tip:=Vector3(s*(.14+off*.9-.012),.302,.692-absf(off)*.1)
					_digit(b,k+"toe%d"%i,Vector3(s*(.14+off),.312,.635),tip,.0125,fur)
					b.oval(tip+Vector3(-s*.002,0,.006),Vector3(.01,.01,.02),accent,Basis(Vector3.UP,-s*.2))
			11: # 小鹿：收窄腕掌、尖长偶蹄与后侧悬蹄
				_tube(b,k+"pasturn",[Vector3(s*.14,.313,.572),Vector3(s*.14,.312,.596),Vector3(s*.14,.31,.616)],
					[Vector2(.044,.036),Vector2(.049,.039),Vector2(.043,.034)],fur,.06)
				for i in [-1.0,1.0]:
					var x:=s*.14+float(i)*.018
					_tube(b,k+"hoof%s"%("A" if i<0 else "B"),[Vector3(x,.31,.602),Vector3(x,.305,.638),Vector3(x-s*.004,.3,.686)],
						[Vector2(.021,.029),Vector2(.017,.025),Vector2(.006,.012)],accent)
					b.oval(Vector3(x+s*.018,.291,.592),Vector3(.012,.016,.02),accent,Basis.IDENTITY)

static func _digit(b,key:String,base:Vector3,tip:Vector3,w:float,paint:String)->void:
	_tube(b,key,[base,base.lerp(tip,.35),base.lerp(tip,.72),tip],
		[Vector2(w,w*1.05),Vector2(w*.94,w),Vector2(w*.78,w*.84),Vector2(w*.42,w*.46)],paint)

static func _tube(b,key:String,cs:Array,rs:Array,paint:String,wave:=0.0)->void:
	var pts:=PackedVector3Array()
	for i in cs.size():
		var c:Vector3=cs[i]
		var r:Vector2=rs[i]
		for j in 16:
			var a:=TAU*j/16.0
			var m:=1.0+wave*sin(a*6.0)
			pts.append(Vector3(c.x+r.x*m*sin(a),c.y+r.y*m*cos(a),c.z))
	b.part(b.loft(key,pts,16),Vector3.ZERO,paint)
