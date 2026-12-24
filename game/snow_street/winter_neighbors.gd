extends RefCounted
## 街坊换班时沿用同一套花色。只拷贝实例缓冲，所有猫、熊等共用原有网格和表情图。
const Walk=preload("res://snow_street/walker_hats.gd")
const Trade=preload("res://snow_street/vendor_hats.gd")
const Counter=preload("res://snow_street/counter_mitts.gd")
const Knits=preload("res://snow_street/neighbor_knits.gd")
const Hoof=preload("res://snow_street/orchard_paws.gd")
const Paddle=preload("res://snow_street/riverside_paws.gd")
const Orchard=preload("res://snow_street/orchard_folk.gd")
const River=preload("res://snow_street/riverside_folk.gd")
# 0..28 是沿原有路线出行的居民，29..39 摊主，40..62 对应各店。栗香记始终是同一位小熊。
# 街口、长街、桥面、北街各留出新旧面孔。参照旧骨架保留交互位置、脚底和营业时间。
# 常来信的六位必须取同一物种。6 和 11 号路人已经换成别的街坊，不能再用回信次序推算。
const REGULARS:={"栗色小熊":0,"赤狐":7,"三花猫":8,"大熊猫":9,"垂耳犬":10,"花栗鼠":17}
const TYPES:={
	2:6,3:9,6:10,11:7,12:8,16:11,
	19:6,21:8,22:9,23:11,24:10,27:7,
	30:10,31:6,36:11,37:7,39:9,
	40:11,42:7,46:9,48:10,49:8,56:6,57:11,59:8,61:10}
const WINTER:=[
	["8a52396d3e2f","a6674666372f","704e48603e38","bb7840854630","916545614032"],
	["efc693ac7045","deb08b965f42","fbdaa5c27b4c","ddad7a9a5c3e","bf9784785540"],
	["9685784f4140","70777d403e44","ae82704e403e","a48c71513f39","888e9043414b"],
	["34486a23334d","49587527324d","2e3949302a36","455b6d2a374f","365269242f43"],
	["a56941834b34","c6916459382c","9f6649693e2b","80503b553122","b08264634433"],
	["c78a53824f38","ba71456e4436","dc9b5d9b5a39","ac7456764535","d2a67a8d573c"]]
const ASH:=[ # 原毛色、爪、衣服、围巾
	["c68762","81523d","9e4439","406e61"],["f2964c","653d34","336f6d","4f8079"],
	["fff5e7","544344","ae454a","ab4350"],["fff9ef","3f3941","52809a","c6544b"],
	["f6d397","82432d","687e51","365d81"],["d49659","8f4a2d","a64632","af4733"]]
# 同一族的不同底毛、耳尖与脚掌。三花猫、熊猫、松鼠等的面部花纹另沿曲面上色。
const FUR:=[
	["c6876281523d","f4e2c4b68158","a969476f4339","ddaa6c814633","b988797a5245","ac896b603d3b","f1cb968f553d","91604b683f31","e6b18d9a6550","d0ab8b815447"],
	["f2964c653d34","d86a4264322c","eedac8a37064","d39767633a2e","f6bf66554038","b66544633730","d2b994896052","ffb67c70413b","e47939784a3c","e9a781774733"],
	["fff5e7544344","ede5d49c6859","f6ce865e4941","f7ede482737b","ffefdab66d48","ebd7bc724741","f2d19484543c","f6f4e99c8166","f7e6cd666370","fff6df744641"],
	["fff9ef3f3941","f3dfc4543836","fff2dd454355","f9ecdd6d473b","fff7e0524242","e5dfd848474c","fffaf8604c40","f7debe794739","f8f3da3b3336","f6e7d44e4656"],
	["f6d39782432d","fff3db856557","e8ab74774a44","d6a97962382e","f4e5cc595360","cea27e805241","ffe6baaa6543","ddb988885e4a","f5d6c2785043","e7c7975c4540"],
	["d496598f4a2d","cb895b7b4634","c5a68e705349","eab36f934531","dc9c77a5573a","b57e5c663937","e6b996805642","d2ad80834a27","bf765c854039","deb283955831"]]
# 不是按物种循环。绒衣与领巾根据当日配饰互相呼应。
const COATS:=[
	"a04439457251","427369edba80","b85a50dcb26a","56849bbc5144","4766809cccd7","99573ace422e",
	"407164d6a344","825570ed9687","647e9ab8464a","4559726c9ec1","af6846ebd68a","a74248edbb90",
	"6c8251be6e3d","ac5469759f98","743944eab665","835051d86757","597650daac47","98533741725f",
	"42745ed24633","9046394a796d","b85362f4ca9b","60768ed18847","d4964d798b49","558096ad4641",
	"535679cc9446","d089536a7450","b8483d457261","417877d75e44","354c72e9aa53"]
const CART:=[
	"8c392fe6bb67","274c6ad57d37","854052ffc797","517758dec587","9a4d37e3c375","38616fefefcc",
	"824133cc9266","3b5b45efd386","a83e39f6ebcd","a2643a538c8a","465578be4d4c"]
const DINING:=[
	"973638f9eacd","335562e7dfbd","7c492cc78436","b76344417e77","507f55ebca8d","935672f3bc81",
	"386778e29950","475684c5564a","cd5f3ad6a658","61816aebd39a"]
const SHOPS:=[
	"477864dcaa79","2e5b4df6d376","b95369eecbb2","747450f2d886","ac653be8c697","784839caa171",
	"2d5167e0e8dd","8e4234f3d799","425979d9d3b0","716155e2b867","457533db9043","ae5036efc46e",
	"963d32f5bb62","","b44151f6dba2","537557d9ad66","355978edb568","317571d3e2d5",
	"337158fcf4da","a5493b6f959f","394756a36a56","407994f6ddd1","79513fc6905a"]
var counts:=[0,0,0,0,0,0,0,0,0,0,0,0]

func install(g,b)->void:
	for key in g.folk:
		var hat:int=4 if key==22 else (5 if key==23 else (28 if key==18 else key))
		_street(g,b,g.folk[key],hat)
	for i in g.strollers.size():_street(g,b,g.strollers[i],18+i)
	for i in CART.size():
		var clerk:Node3D=g.keepers[12+i]
		var head:Node3D=clerk.get_node("Head")
		var data:=_outfit(clerk,29+i,CART[i])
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
	for zone in range(6,29):
		if zone==19:continue
		var clerk:Node3D=g.art.stores.get_node("Room%d/Clerk"%zone)
		var data:=_outfit(clerk,40+zone-6,SHOPS[zone-6])
		_crown(g,b,clerk,data,zone)
		# 窗口店员在换装之前就已经复制到街景中。晚班新实例会从室内直接继承。
		if g.art.shift.on_street.has(zone):
			var back:Node3D=g.art.shift.on_street[zone]
			_outfit(back,40+zone-6,SHOPS[zone-6],data.which)
			_crown(g,b,back,data,zone)
	for i in g.dining.size():
		_outfit(g.dining[i],63+i,DINING[i])

func _street(g,b,body:Node3D,index:int)->void:
	var data:=_outfit(body,index,COATS[index])
	preload("res://snow_street/neighbor_walk.gd").contact(body,data.pose.basis.x.x)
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

# 头部网格自身的尺寸、偏移和朝向来自烘焙数据。相同物种也有大小不同的个体。
func _outfit(root:Node3D,uid:int,dye:String,which:=-1)->Dictionary:
	var parts:=root.find_children("Batch*","MultiMeshInstance3D",true,false)
	var anchor:=Transform3D.IDENTITY
	var kind:=-1
	for item:MultiMeshInstance3D in parts:
		var buf:=item.multimesh.get_buffer()
		for n in item.multimesh.instance_count:
			var i:=16*n
			var tag:=roundi(buf[i+15])
			if tag<64 or tag>=70:continue
			kind=tag-64
			var size:=Vector3(buf[i],buf[i+4],buf[i+8]).length()
			anchor=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),Vector3(buf[i+3],buf[i+7],buf[i+11]))
			break
		if kind>=0:break
	assert(kind>=0)
	var species:int=TYPES.get(uid,kind)
	# 不继承旧模型的体型。固定身量跟着角色走，摊主和窗内外店员共用自己的比例。
	var k0:=anchor.basis.x.x
	if species>=6 and uid<40:
		var meter:float=[.536,.551,.568,.464,.557,.561][species-6]
		if uid>=18 and uid<29:meter*=1.033 if species in [6,11] else (.989 if species==9 else .96)
		root.scale=Vector3.ONE*meter*(.865 if uid>=29 else 1.)/k0
		var head:Node3D=root.get_node("Head")
		head.scale=Vector3(.956,1.,.956) if species==9 else Vector3.ONE
		root.set_meta(&"winter_kind",species)
		root.set_meta(&"winter_unit",k0)
	var little:=species==9 and uid>=40
	if which<0:
		which=counts[species]
		counts[species]+=1
	var skin:String=WINTER[species-6][which%5] if species>=6 else FUR[kind][which%FUR[kind].size()]
	if uid==52:skin=FUR[0][0] # 炉边的小熊跟店里是同一个
	var coat:=skin.left(6)
	var ear:=skin.right(6)
	var foot:="e1923b" if species==9 else ear
	var pairs:={ASH[kind][0]:coat,ASH[kind][1]:foot,ASH[kind][2]:dye.left(6),ASH[kind][3]:dye.right(6)}
	for wool in ["ca6150","577c96","ce8e37","c46b7b"]:pairs[wool]=dye.right(6)
	if kind==2:
		var spot:String=["ee9d50","b87950","774537","ae8a72","b45e39","d38645","e9ac51"][uid%7]
		for ink in ["ee9d50","e4a355","e49c51"]:pairs[ink]=foot if species>=6 else spot
	for item:MultiMeshInstance3D in parts:
		var old:=item.multimesh
		var buf:=old.get_buffer()
		var changed:=false
		if item.get_parent().name==&"Shade":
			for row in old.instance_count:buf[row*16+15]=0.
			changed=true
		# 原模型把购物袋与左爪合在了同一批次。只保留爪，摊主手上不再提一袋菜。
		if species>=6:
			var bone:=item.get_parent().name
			if bone in [&"Left",&"Right",&"PawL",&"PawR",&"Torso",&"Sleeves"]:
				item.hide()
				continue
			# 仅保留脸部椭球。新手脚跟原来的关节，摊主的围裙和店员的柜台动作继续沿用。
			var base:PackedFloat32Array=[]
			var k:=anchor.basis.x.x
			for j in old.instance_count:
				var start:=j*16
				var tag:=roundi(buf[start+15])
				var y:=(buf[start+7]-anchor.origin.y)/k
				var z:=buf[start+11]/k
				if uid>=40 and (tag<64 or tag>=70):continue
				if tag in [23,24,25]:continue
				if tag==21 and (y>-.18 or (z<-.36 and absf(y+.83)<.07)):continue
				if little and tag>=64 and tag<70:
					for n in [0,1,2,4,5,6,8,9,10]:buf[start+n]*=.875
					buf[start+7]-=.048*k
					changed=true
				base.append_array(buf.slice(start,start+16))
			if base.is_empty():
				item.hide()
				continue
			if base.size()!=buf.size():
				buf=base
				changed=true
		if item.get_parent().name==&"PawL" and uid<=39 and uid not in [8,14]:
			var keep:=PackedFloat32Array()
			for j in buf.size()/16:
				if absf(buf[j*16+3]/anchor.basis.x.x+.593)<.008:keep.append_array(buf.slice(j*16,j*16+16))
			if keep.is_empty():
				item.hide()
				continue
			if keep.size()!=buf.size():
				buf=keep
				changed=true
		for j in buf.size()/16:
			var i:=j*16+12
			var c:=Color(buf[i],buf[i+1],buf[i+2])
			var key:=c.to_html(false)
			var tag:=roundi(buf[i+3])
			if tag>=64 and tag<70 and species>=6:
				buf[i+3]=64+species+uid/256.
				changed=true
			if species>=6 and item.get_parent().name in [&"Left",&"Right"]:
				c=Color(foot)
				buf[i]=c.r
				buf[i+1]=c.g
				buf[i+2]=c.b
				changed=true
			elif pairs.has(key):
				c=Color(pairs[key])
				buf[i]=c.r
				buf[i+1]=c.g
				buf[i+2]=c.b
				changed=true
			if species<6 and tag>=64 and tag<70:
				buf[i+3]=tag+uid/256.
				changed=true
		if changed:
			var mesh:=old.duplicate() as MultiMesh
			if mesh.instance_count!=buf.size()/16:mesh.instance_count=buf.size()/16
			mesh.buffer=buf
			item.multimesh=mesh
	if little:
		anchor.basis=anchor.basis.scaled(Vector3.ONE*.875)
		anchor.origin.y-=.048*k0
	return {"uid":uid,"dye":dye,"pose":anchor,"which":which,"kind":species,"color":coat,"shade":ear}

func _wild(b,body:Node3D,data:Dictionary,moving:bool)->void:
	var species:int=data.kind
	b.family=species
	var detail=Orchard if species<9 else River
	var frame:Transform3D=data.pose
	b.frame=frame
	detail.head(b,species,data.which%5,data.color,data.shade)
	if not body.has_node("Tail"):
		var joint:=Node3D.new()
		joint.name="Tail"
		body.add_child(joint)
	b.parent=body.get_node("Tail")
	# 洗衣店前的踏步很窄，尾巴压低、收起的旋转也跟新尾根一起走。
	if data.uid==61:body.set_meta("laundry_tail","Tail")
	b.frame=Transform3D(frame.basis,Vector3.UP*(.032 if moving else .002))
	detail.tail(b,species,data.which%5,data.color,data.shade)
	var limb=Hoof if species in [7,11] else (Paddle if species in [9,10] else Knits)
	var dye:String=data.dye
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
