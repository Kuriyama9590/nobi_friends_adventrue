extends "res://snow_street/winter_neighbors.gd"
## 0.5 的衣帽对照源。仅供旧资产比对和历史版本工具，不随生活游戏分发。
const Walk=preload("res://snow_street/walker_hats.gd")
const Trade=preload("res://snow_street/vendor_hats.gd")
const Counter=preload("res://snow_street/counter_mitts.gd")
const Knits=preload("res://snow_street/neighbor_knits.gd")
const Hoof=preload("res://snow_street/orchard_paws.gd")
const Paddle=preload("res://snow_street/riverside_paws.gd")
const Orchard=preload("res://snow_street/orchard_folk.gd")
const River=preload("res://snow_street/riverside_folk.gd")

func _wear(g,b,body:Node3D,data:Dictionary)->void:
	_prepare_joints(body,data)
	body.set_meta(&"winter_pattern",data)
	var uid:int=data.uid
	if uid<29:_resident(g,b,body,data,uid)
	elif uid<40:_vendor(g,b,body,data,uid-29)
	else:_crown(g,b,body,data,uid-40+6)

func _vendor(g,b,clerk:Node3D,data:Dictionary,i:int)->void:
	var head:Node3D=clerk.get_node("Head")
	b.begin(head,g.surface)
	if data.kind>=6:_wild(b,clerk,data,true)
	b.parent=head
	b.frame=data.pose
	if data.kind in [6,7,11]:_pin(b,data.kind,i)
	else:Trade.cart(b,i)
	# 围裙绑在躯干，器具跟左爪，不受转头影响。
	b.parent=clerk.get_node("Torso")
	b.frame=Transform3D(data.pose.basis,Vector3.UP*.032)
	if data.kind<6:_bib(b,i)
	b.parent=clerk.get_node("PawL")
	_tool(b,i)
	b.finish()

func _resident(g,b,body:Node3D,data:Dictionary,index:int)->void:
	b.begin(body.get_node("Head"),g.surface)
	b.frame=data.pose
	if data.kind>=6:
		_wild(b,body,data,true)
		b.parent=body.get_node("Head")
		b.frame=data.pose
		if index in [19,23,24,27]:_pin(b,data.kind,index)
	elif index==28:_postman(b)
	else:Walk.build(b,index)
	if index in [1,4,7,10,13,16,20,22,25,27]:
		b.parent=body.get_node("PawL")
		b.frame=Transform3D(data.pose.basis,Vector3.UP*.032)
		_parcel(b,index)
	b.finish()

func _crown(g,b,body:Node3D,data:Dictionary,zone:int)->void:
	b.begin(body,g.surface)
	if data.kind>=6:_wild(b,body,data,false)
	b.parent=body
	b.frame=data.pose
	if data.kind in [6,7,11]:_pin(b,data.kind,zone)
	else:
		if data.kind>=6:
			Knits.headband(b,zone,data.dye)
			var offset:=Vector3(0.,-.135,-.014) if zone==25 else Vector3(0.,.0,.018)
			b.frame=b.frame.translated_local(offset)
		Trade.shop(b,zone)
	b.finish()

func _wild(b,body:Node3D,data:Dictionary,moving:bool)->void:
	var species:int=data.kind
	b.family=species
	var detail=Orchard if species<9 else River
	var frame:Transform3D=data.pose
	var dye:String=data.dye
	b.frame=frame
	detail.head(b,species,data.which%5,data.color,data.shade)
	b.parent=body.get_node("Tail")
	b.frame=Transform3D(frame.basis,Vector3.UP*(.032 if moving else .002))
	detail.tail(b,species,data.which%5,data.color,data.shade)
	var limb=Hoof if species in [7,11] else (Paddle if species in [9,10] else Knits)
	for side:int in [-1,1]:
		b.parent=body.get_node("Left" if side<0 else "Right")
		limb.foot(b,species,side,data.color,data.shade)
		if moving:
			b.parent=body.get_node("PawL" if side<0 else "PawR")
			limb.arm(b,species,side,data.color,data.shade,dye.left(6),dye.right(6))
	b.parent=body.get_node("Torso") if moving else body
	if data.uid<29:
		Knits.dress(b,species,dye,data.uid)
	else:
		Knits.uniform_coat(b,dye,data.uid)
	if not moving:
		# 掌心使用交易原有的绝对握点，衣袖在同一关节上转动，橱窗和室内一致。
		b.parent=body.get_node("Sleeves")
		b.frame=Transform3D.IDENTITY
		Counter.present(b,species,data.color,data.shade,dye.left(6),dye.right(6))

func _pin(b,species:int,i:int)->void:
	# 蓬松的羊毛、角和刺不用硬帽圈压扁。胸针系在耳下，留出面颊。
	var x:=.53 if i%2 else -.53
	var y:=.277 if species!=7 else .212
	var p:=Vector3(x,y,.545)
	var col:String=["f805453","fc14a35","f467667","f598ba1","fc88b35"][i%5]
	for side in [-1,1]:
		b.oval(p+Vector3(side*.079,.024,.023),Vector3(.157,.115,.104),col,Basis(Vector3.FORWARD,side*.36))
	b.oval(p+Vector3(0.,.01,.083),Vector3(.081,.076,.066),"me8bf63")

func _bib(b,i:int)->void:
	var hem:String="f"+CART[i].left(6)
	var bias:String="f"+CART[i].right(6)
	b.soft(Vector3(0.,.35,.397),Vector3(.72,.38,.067),hem)
	b.soft(Vector3(-.12,.321,.435),Vector3(.281,.142,.038),bias)
	b.soft(Vector3(-.12,.376,.455),Vector3(.292,.032,.029),"ffde9c8")
	for s in [-1,1]:
		b.rod(Vector3(s*.27,.5,.41),Vector3(s*.39,.62,.312),.038,bias)
		b.ball(Vector3(s*.269,.485,.458),Vector3(.053,.054,.028),"me1ac52")

func _postman(b)->void:
	b.cyl(Vector3(0.,.594,.061),Vector3(1.25,.173,1.14),"f263858")
	b.ball(Vector3(0.,.707,.051),Vector3(1.298,.24,1.183),"f3a5477")
	b.ball(Vector3(0.,.516,.51),Vector3(1.232,.087,.618),"p28324a",Basis(Vector3.RIGHT,.068))
	b.soft(Vector3(0.,.648,.645),Vector3(.223,.136,.021),"me9bb67")
	for s in [-1,1]:
		b.rod(Vector3(s*.102,.703,.662),Vector3(0.,.627,.668),.011,"964527")

# 同行的人有的捧花，有的提点心盒，有的带着热饮。
func _parcel(b,i:int)->void:
	var p:=Vector3(-.614,.396,.196)
	var col:String="f"+COATS[i].right(6)
	match i:
		1,13,20,25:
			var bound:=p+Vector3(-.134,-.052,.027)
			b.cone(bound+Vector3(-.013,.02,0.),Vector3(.206,.335,.168),"eed6b3",Basis(Vector3.FORWARD,-2.72))
			b.rod(bound+Vector3(-.05,.092,.0),bound+Vector3(.028,-.056,.0),.053,col)
			for j in 4:
				var a:=j*2.4
				var flower:=bound+Vector3(-.115+.078*cos(a),.209-.071*cos(a),.095*sin(a))
				b.rod(bound,flower,.014,"3d734b")
				b.ball(flower,Vector3(.111,.116,.101),"bb3437" if (i+j)%2 else "fff1cd")
				b.ball(flower+Vector3(0.,.019,.047),Vector3.ONE*.041,"f9be5d")
		10,16,27:
			p+=Vector3(-.064,-.225,.031)
			b.soft(p,Vector3(.361,.211,.254),col)
			b.soft(p+Vector3.UP*.103,Vector3(.378,.05,.273),"ff7eacf")
			b.soft(p+Vector3.FORWARD*-.138,Vector3(.044,.242,.015),"fff1d2")
			for s in [-1,1]:
				b.rod(p+Vector3(.081*s,.11,0.),p+Vector3(0.,.239,0.),.014,"f623f34")
		_:
			p+=Vector3(-.098,-.157,-.034)
			b.cyl(p,Vector3(.28,.332,.29),"gfff4df")
			b.cyl(p+Vector3.UP*.165,Vector3(.3,.044,.306),col)
			b.cyl(p,Vector3(.284,.155,.298),col)
			b.ball(p+Vector3(0.,.0,.15),Vector3(.082,.078,.021),"ffdd9e")

func _tool(b,i:int)->void:
	var grip:=Vector3(-.648,.397,.178)
	var end:=grip+Vector3(-.15,.224,.131)
	var tip:=end-grip
	if i in [0,3,6]:
		for s in [-1,1]:
			var p:Vector3=end+Vector3(.039,.018,.017)*s
			b.rod(grip,p,.019,"mb6b3a3")
			b.soft(p,Vector3(.041,.068,.076),"ma8a4a1")
	elif i in [2,4,5,10]:
		b.rod(grip-tip*.24,end,.023,"w985d38")
		b.rod(grip+tip*.67,end,.021,"md6cfaa")
		if i==2:
			b.soft(end,Vector3(.194,.109,.039),"wdda965",Basis(Vector3.FORWARD,.48))
		else:
			b.ball(end,Vector3(.186,.088,.144),"m798385")
			b.ball(end+Vector3(0.,.026,.0),Vector3(.155,.042,.125),"mc3d3d3")
	else:
		b.rod(grip-tip*.46,end+tip*.121,.009,"wdbac6a")
		if i==9:
			b.ball(end,Vector3(.196,.203,.184),"gaa2a1a")
			b.ball(end+Vector3(-.043,.041,.072),Vector3(.041,.051,.022),"gffeaba")
		elif i==8:
			b.ball(end,Vector3(.181,.133,.159),"fff1df")
			b.cone(end+Vector3(0.,.076,0.),Vector3(.11,.111,.11),"ga92732")
		else:
			for j in 3:
				b.ball(end-tip*(j*.33),Vector3.ONE*.1,["eb9e93","fff0ce","93af67"][j] if i==7 else "ga66239")
