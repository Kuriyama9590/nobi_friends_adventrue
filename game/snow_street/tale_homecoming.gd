extends RefCounted
## 糖渍跟着上一摊的苹果糖进门。等 Bobo 擦净了才转到窗边的相机。
const M=preload("res://snow_street/tale_market.gd")
const P=preload("res://snow_street/tale_presents.gd")
const E=preload("res://snow_street/tale_errands.gd")
const Book=preload("res://snow_street/bear_book.gd")
const Hanky=preload("res://snow_street/cranberry_hanky.gd")
const Scarf=preload("res://snow_street/eve_scarf.gd")

static func _wipe(s)->void:
	s.place(6.54,4.39,2.57,1.018,.585,.012)
	s.zoom=33.7
	s.line_color="berry"
	var first:bool=s.line==0
	var wipe:=M._step(s,.35,1.63) if first else 1.
	var nuzzle:=M._step(s,.19,1.35) if not first else .0
	var press:=M._step(s,.041,.629) if first else 1.-M._step(s,1.84,2.69)
	var pat:=M._beat(s,.38,.735,.921,1.713) if first else M._beat(s,.29,.918,1.15,2.03)
	var girl:=M._player(s,0,.453-.013*nuzzle-.013*press,-.064,-.898+.076*nuzzle,
		"shy" if first else "beam",.087-.013*pat,.035+.022*nuzzle,-.111-.027*nuzzle)
	var friend:=M._player(s,1,-.479+.048*press,.017,.178+.057*press,
		"beam" if first else "smile",.097+.019*pat,-.058-.014*pat,.602+.05*press)
	var corner:=lerpf(-21.,-27.,wipe) if first else lerpf(-27.,-36.,nuzzle)
	var stain:=M._lips(s,girl,corner,-24.)+Vector3(.0,.0,.003)
	if wipe<.693:M.sugar(s,girl,stain)
	var angle:=-.871-.127*pat+.097*nuzzle+.27*(1.-press)
	var cloth:Node3D=s.props.item(s.art,"berry","berry_cloth")
	if not cloth.get_child_count():Hanky.build(cloth)
	var b:=Basis(Vector3.UP,-.252)*Basis(Vector3.BACK,angle)
	var pin:=Vector3(-.034,-.064,-.03)
	var tip:=Vector3(.0,.094,-.02)-pin
	var left:=friend.to_global(Vector3(47.,43.,42.))
	var fold:=stain+Vector3(.003,.014*pat,.006)-b*tip*1.54
	P._ik1(s,1,1,left.lerp(fold+Vector3(.0,.0,.037),press))
	var paw:=P._paw(friend,1)
	var hold:=paw+Vector3(.025,.029,.038)
	var goal:=stain-hold
	var place:=smoothstep(.32,.934,press)
	var scale_n:=lerpf(1.46,clampf(goal.length()/tip.length(),1.24,1.68),place)
	var rot:=Quaternion((b*tip).normalized(),goal.normalized())
	b=Basis(Quaternion.IDENTITY.slerp(rot,place))*b
	P._put(cloth,hold-b*pin*scale_n,b,scale_n)
	P._ik1(s,0,-1,girl.to_global(Vector3(-55.,35.,39.)))
	s.targets.append(stain)

static func _photographer(s)->void:
	s.place(6.52,4.1,2.626,1.32,.621,-.146)
	s.line_color="count"
	var count:bool=s.line==3 or s.current=="photo"
	var lift:=.78-.65*M._step(s,.39,1.141) if not count else .13
	var answer:=M._step(s,.082,.81) if count else .0
	var cat:=M._player(s,3,-.644,.058,.604,"wow" if not count else "grin",.227*lift,.032,.337*answer)
	M._snap(s,cat,lift)
	var bibi:=M._player(s,2,.559,-.062,-.747,"wink" if count else "smile",.042,-.036,.037)
	M._player(s,4,-.168,.341,.17-.724*answer,"wow" if not count else "grin",-.116,.08)
	P._ik1(s,2,-1,bibi.to_global(Vector3(-60.,43.+37.*answer,21.+32.*answer)))
	s.targets.append(s.props.cached.fair_camera.position)

static func _bookmark(s)->void:
	s.place(4.39,4.4,2.24,1.684,.524,.137)
	s.line_color="between"
	var put:=M._step(s,.366,1.511) if s.line==0 else 1.
	var look:=M._step(s,.356,1.12) if s.line==1 else .0
	var bi:=M._player(s,2,-.282,.0,.346,"smile" if look<.5 else "beam",.085-.16*look,-.024,.229*look)
	var small:=M._player(s,4,.328,.188,-.737,"wow" if s.line==0 else "wink",-.051-.034*look,.054)
	var at:Vector3=s.base+Vector3(-.108,.19,.379)
	var lift:=M._beat(s,.013,.613,1.239,2.119) if s.line==0 else .0
	var book:=E.volume(s,Book.NIGHT,Book.NIGHT,lift*.381)
	P._put(book,at,Basis(Vector3.UP,PI-.288)*Basis(Vector3.RIGHT,.19),1.17)
	var sheet:=E.sheet(s,true)
	var rel:=Vector3(.136,.044,-.236).lerp(Vector3(.109,.055,-.083),put)
	var page:=book.to_global(rel)
	P._put(sheet,page,book.global_basis.orthonormalized()*Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,-1.411-.16*put)*Basis(Vector3.UP,.114),.353)
	P._ik2(s,2,book.to_global(Vector3(.18,.041+.1*lift,-.024)),sheet.to_global(Vector3(.197,-.137,.021)))
	P._ik1(s,4,-1,book.to_global(Vector3(-.186,.027,.094)))
	s.targets.append(page)

static func _waiting(s)->void:
	s.place(5.38,4.17,2.68,1.245,.658,.05)
	s.line_color="ribbon"
	var close:=M._step(s,.038,1.919) if s.line==2 else 1.
	var share:=M._step(s,.104,1.329) if s.line==3 else 1. if s.current=="midnight" else .0
	var rest:=M._beat(s,.44,1.02,1.19,1.72) if s.line==3 else .0
	var n:=M._player(s,0,-.24-.236*close,.06,.584,
		"wow" if close<.76 else "shy",-.038,.018,.186*(1.-share))
	var b:=M._player(s,1,1.37-.914*close,-.875+.961*close,-.82+.224*close,
		"beam" if rest>.37 else "smile",.024,.025,-.023)
	var steps:=sin(close*TAU*2.) if not s.low else .0
	b.position.y+=.028*steps*steps
	var take:=b.to_global(Vector3(-52.,52.,48.))
	P._ik2(s,1,take,b.to_global(Vector3(47.,44.,36.)))
	var end:=P._paw(b,-1)
	P._ik1(s,0,1,n.to_global(Vector3(55.,35.,29.)).lerp(end,share))
	var paw:=P._paw(n,1)
	var left:=end.lerp(paw,share)
	var loose:=P._paw(b,1)
	var lap:=b.position+Vector3(.042,.164+.04*share,.302)
	var sway:=steps*.054+(.0 if s.low else sin(s.t*2.3)*.014)
	var middle:Vector3=(left+end)*.5-Vector3.UP*.044*share
	var wrapper:Node3D=s.props.item(s.art,"red","red_knit")
	if not wrapper.get_child_count():wrapper.add_child(Scarf.new())
	var path:=PackedVector3Array()
	for point in [left+Vector3(-.061+sway,-.143,.091),left+Vector3(-.022,-.081,.059),left+Vector3(.0,.0,.035),middle+Vector3(.0,.0,.076),end+Vector3(.0,-.027,.089),lap.lerp(end,.35)+Vector3(.0,-.037,.012),lap,lap.lerp(loose,.71)+Vector3(.0,-.019,.037),loose+Vector3(.0,.0,.033),loose+Vector3(.047+sway,-.15,.052)]:
		path.append(point)
	wrapper.get_child(0).knit(path,.124,.0 if s.low else s.t)
	s.targets.append(left)

static func paint(s)->void:
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	if s.current in ["frame","photo"]:
		if s.current=="frame" and s.line<=1:_wipe(s)
		else:_photographer(s)
	elif s.current=="clock" and s.line<=1:_bookmark(s)
	else:_waiting(s)
