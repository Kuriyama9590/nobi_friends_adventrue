extends SceneTree
const Biscuit=preload("res://snow_street/eve_biscuit.gd")
const Market=preload("res://snow_street/tale_market.gd")
const Cast=preload("res://nobi_study/friend_models.gd")
const DIR:="res://builds/verify/eve-biscuit/"
var models:=[Cast.make(0),Cast.make(1)]
var act:=Biscuit.new()
var failed:=0
var lens:={"eye":Vector3(0.,.42,2.66),"center":Vector3.ZERO}

## GLM 独立跑器用 --shot-dir 指定新目录；缺省仍写共享目录。
func out_dir()->String:
	var args:=OS.get_cmdline_user_args()
	for i in args.size():
		if args[i]=="--shot-dir" and i+1<args.size():
			return args[i+1]+"/"
	return DIR

func _initialize():
	call_deferred("check")

func expect(ok:bool,msg:String)->void:
	if not ok:
		failed+=1
		printerr("FAIL ",msg)

func check():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir()))
	var preview:="--preview" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=1.29
	camera.position=Vector3(0,.91,3.)
	camera.look_at(Vector3(0,.49,.08))
	RenderingServer.set_default_clear_color(Color("926762"))
	root.add_child(act)
	for i in 2:
		root.add_child(models[i])
		models[i].scale=Vector3.ONE*Biscuit.S
	var sheet:=Image.create(1600,1250,false,Image.FORMAT_RGB8)
	var k:=0
	for f in [["offer",.1],["offer",.5],["follow",.2,-1.],["follow",.6,1.],
		["nibble",.41],["nibble",.64],["flip",.5],["choose",.2],
		["big",.21],["big",.33],["big",.65],["big",.85],
		["push",.25],["push",.36],["push",.69],["push",.85],
		["chew",.2],["chew",.36],["chew",.53],["rest",1.]]:
		act.slide=f[2] if f.size()==3 else 0.
		act.again=k==1
		act.returned=k>=12
		act.paint(models,Vector3.ZERO,f[0],f[1],k*.72)
		var p:=act.anchors()
		expect(p.size()==3 and p.biscuit.is_finite(),"锚点")
		var d:=[]
		for i in 2:
			var h:Node3D=models[i].parts.head
			d.append(((h.to_global(Vector3(0,-30,74))-p.biscuit)/Biscuit.S).round())
			d.append(((models[i].parts["right_hand" if i==0 else "left_hand"].global_position-p.biscuit)/Biscuit.S).round())
		print(f," 嘴、掌相对饼干 ",d)
		if preview:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img:=root.get_texture().get_image()
			expect(img.save_png(out_dir()+str(k)+".png")==OK,"截图")
			img.convert(Image.FORMAT_RGB8)
			img.resize(400,250,Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img,Rect2i(0,0,400,250),Vector2i(k%4*400,k/4*250))
		k+=1
	if preview:expect(sheet.save_png(out_dir()+"sheet.png")==OK,"合图")
	act.release(models)
	expect(act.anchors().is_empty() and not act.biscuit.visible,"中断")
	verify_motion()
	print("FAILURES ",failed)
	quit(1 if failed else 0)

func verify_motion():
	var center:=Vector3(3,.1,-7)
	var prev_area:=INF
	for i in 4:
		var poly:=Biscuit._rim(i)
		var area:=0.
		for j in poly.size():area+=poly[j-1].cross(poly[j])*.5
		expect(area>0. and area<prev_area,"轮廓面积")
		prev_area=area
		print("饼干轮廓面积 ",i," ",area)
	var max_neck_error:=0.
	var worst_contact:=0.
	var contact_frame:=""
	var rims:Array[PackedVector2Array]=[]
	for k in 4:rims.append(Biscuit._rim(k))
	var kissed:={}
	for branch in ["big","push"]:
		act.returned=branch=="push"
		for drag in [-1.,0.,1.]:
			act.slide=drag
			act.again=drag!=0.
			var before:={}
			var clock:=0.
			var min_gap:=INF
			var min_where:=""
			for phase in ["offer","follow","nibble","flip","choose",branch,"chew","rest"]:
				for j in 61:
					act.paint(models,center,phase,j/60.,clock)
					var p:=act.anchors()
					if j==0 and not before.is_empty():
						for key in p:expect(before[key].distance_to(p[key])<.001,"衔接 "+phase+" "+key)
					if j==60:before=p
					else:clock+=.04
					for i in 2:
						expect(models[i].scale.is_equal_approx(Vector3.ONE*Biscuit.S),"角色比例")
						var head:Node3D=models[i].parts.head
						var neck:=head.position-head.basis.orthonormalized().y*49.
						max_neck_error=maxf(max_neck_error,Vector2(neck.x,neck.z).length())
					if act.biscuit.visible:
						var outline:=rims[act.shapes.find(act.biscuit.mesh)]
						var support:=support_gap(outline)
						if support>worst_contact:
							worst_contact=support
							contact_frame="%s/%s slide=%s %d/60"%[branch,phase,drag,j]
					if phase=="rest":expect(not act.biscuit.visible,"吃完")
					var gap:float=Market._lips(lens,models[0]).distance_to(Market._lips(lens,models[1]))
					if gap<min_gap:
						min_gap=gap
						min_where=phase+" j="+str(j)
					for i in 2:
						if models[i].ink.cel=="kiss":
							var k2:String=branch+" "+phase+" slide "+str(drag)
							if not kissed.has(k2):
								kissed[k2]=true
								expect(false,"kiss 表情 "+k2+" j="+str(j)+" 角色"+str(i))
			print(branch," slide ",drag," 双嘴最小间距 mm ",min_gap*1000.," ",min_where)
			expect(min_gap>=.2,"双嘴间距 "+branch+" slide "+str(drag))
	print("颈点相对衣领中线最大横向偏差 ",max_neck_error)
	# 手掌本体半径 13，外沿约 2，给脸线和采样误差再留 1.5 个原画单位。
	print("饼干距最近掌心或嘴的最大距离 ",worst_contact," 原画单位 ",contact_frame)
	expect(worst_contact<=16.5,"饼干腾空 "+contact_frame)
	expect(max_neck_error<.2,"头部始终绕衣领中央转动")
	# 落点复核：big 0.76 前一小块给 Bobo；push 后的 chew 0.22 前最后由 Nobi 咬。
	for landing in [["big",.7585,.6,false,1],["chew",.2185,.05,true,0]]:
		var ph:String=landing[0]
		var who:="Bobo" if landing[4]==1 else "Nobi"
		act.returned=landing[3]
		act.slide=0.
		act.again=false
		var last_u:=-1.
		var u:float=landing[1]
		while u>=landing[2]:
			act.paint(models,center,ph,u,2.)
			if act.biscuit.visible:
				last_u=u
				break
			u-=.005
		expect(last_u>0.,ph+" 落点未见可见饼干")
		if last_u>0.:
			var eater:int=landing[4]
			var other:=1-eater
			var oname:="Nobi" if other==0 else "Bobo"
			var dm:=mouth_gap(models,eater)
			var dmo:=mouth_gap(models,other)
			var dh:=hand_gap(models,other)
			print(ph," 落点 u=",last_u," ",who," 嘴距 mm ",dm*1000.," ",oname," 嘴距 mm ",dmo*1000.," ",oname," 手距 mm ",dh*1000.)
			expect(dm<.045,ph+" 落点到 "+who+" 嘴边")
			expect(dmo>.05,ph+" "+oname+" 嘴没凑近饼干")
			expect(dh>.08,ph+" "+oname+" 手没碰饼干")
		var hide_u:float=.761 if ph=="big" else .2215
		act.paint(models,center,ph,hide_u,2.)
		expect(not act.biscuit.visible,"吃完 "+ph)
	for event in [["nibble",.42,0,1],["push",.28,1,2],["big",.22,1,3]]:
		act.paint(models,center,event[0],event[1],2.)
		expect(act.biscuit.mesh==act.shapes[event[2]],"咬前")
		var i:=0 if event[0]=="big" else 1
		var mouth:Vector3=Market._lips(lens,models[i],0.,-30.)
		var d:=INF
		for v in act.biscuit.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			d=minf(d,act.biscuit.to_global(v).distance_to(mouth))
		print(event[0]," 嘴部参考点到饼干顶点距离 mm ",1000.*d)
		expect(d<.045,"咬合 "+event[0])
		act.paint(models,center,event[0],event[1]+.02,2.)
		expect(act.biscuit.mesh==act.shapes[event[3]],"咬后")
		act.release(models)
		expect(not act.crumbs[0].visible and not act.biscuit.visible,"中断复位")

func mouth_gap(models:Array,i:int)->float:
	var mouth:Vector3=Market._lips(lens,models[i])
	var d:=INF
	for v in act.biscuit.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		d=minf(d,act.biscuit.to_global(v).distance_to(mouth))
	return d

func hand_gap(models:Array,i:int)->float:
	var d:=INF
	for side in ["left_hand","right_hand"]:
		var hand:Vector3=models[i].parts[side].global_position
		for v in act.biscuit.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			d=minf(d,act.biscuit.to_global(v).distance_to(hand))
	return d

# 用月牙或星星真实切边算距离，按矩形包围盒会把已咬掉的部分也算成实体。
func support_gap(rim:PackedVector2Array)->float:
	var best:=INF
	for i in 2:
		var m:Node3D=models[i]
		for point in [m.parts.left_hand.global_position,m.parts.right_hand.global_position,Market._lips(lens,m)]:
			var local:=act.biscuit.to_local(point)
			var xy:=Vector2(local.x,local.y)
			var distance:=0. if Geometry2D.is_point_in_polygon(xy,rim) else INF
			for j in rim.size():
				distance=minf(distance,xy.distance_to(Geometry2D.get_closest_point_to_segment(xy,rim[j-1],rim[j])))
			best=minf(best,Vector2(distance,maxf(0.,absf(local.z)-4.)).length())
	return best
