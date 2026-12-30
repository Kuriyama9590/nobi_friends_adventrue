extends SceneTree
## 第一幕只走生活舞台的真实时钟、触摸和相机。按原件 UV2 还原蒙皮，不依赖渲染读回。
var app
var eve
var checks:=0
var failures:=0
var worst:=0.
var vertices:=PackedVector3Array()
var uv2:=PackedVector2Array()

func _initialize()->void:
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").simplify_path().to_lower()+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not user.begins_with(base) or "--isolated" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if ok:return
	failures+=1
	if failures<=12:printerr("FAIL ",label," ",eve.story.phase," ",eve.story.elapsed)

func touch(at:Vector2,down:bool,canceled:=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=1
	e.position=at
	e.pressed=down
	e.canceled=canceled
	root.push_input(e,true)

func skin(i:int,p:Vector3)->Vector3:
	var rows:PackedVector4Array=eve.scene.skin
	var v:=Vector4(p.x,p.y,p.z,1.)
	return eve.scene.to_global(Vector3(rows[i*3].dot(v),rows[i*3+1].dot(v),rows[i*3+2].dot(v)))

func knot(i:int)->Vector3:
	return skin(i,eve.scene.bindings[i].affine_inverse().origin)

func hand()->MeshInstance3D:
	return app.art.models[1].parts.left_hand.get_child(0)

func contact(giving:=false)->void:
	# 和 snow_eve_contacts 一样，至少一个原网格顶点须落在豆豆手的局部椭球内。
	for id in 2:
		var actor=app.art.models[id]
		var paw:MeshInstance3D=actor.parts.right_hand.get_child(0) if id==0 else hand()
		var tr:=paw.global_transform.affine_inverse()
		var box:=paw.mesh.get_aabb()
		var body:MeshInstance3D=actor.parts.body.get_child(0)
		var rel:=tr*body.global_transform
		var attached:=false
		for p in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if ((rel*p-box.get_center())/(box.size*.5)).length_squared()<=1.:
				attached=true
				break
		check(attached,actor.hero+" 手与身体断开")
		if giving and id==1:continue
		var best:=INF
		for j in vertices.size():
			var i:=roundi(uv2[j].x)
			if (id==1 and i<93) or (id==0 and i>=69):continue
			var v:=tr*skin(i,vertices[j])
			best=minf(best,((v-box.get_center())/(box.size*.5)).length())
		worst=maxf(worst,best)
		check(best<=1.,actor.hero+" 掌与围巾断开 距离/半径="+str(best))

func fringe()->PackedVector3Array:
	var result:=PackedVector3Array()
	for f in eve.scene.fringe:result.append(f.global_position)
	return result

func tip()->Vector3:
	return eve.scene.fringe[3].global_position

func projection()->Vector2:
	var pos:Vector2=app.camera.unproject_position(tip())
	check(root.get_visible_rect().has_point(pos) and pos.distance_to(eve.hot.get("tassel",Vector2.INF))<.01,"穗与热点投影")
	check(eve.controls.pick(eve,pos)=="tassel" and eve.controls.pick(eve,eve.hud.star_at("tassel"))=="tassel","穗和金星均可点")
	return pos

func wait_and_choose(target:String,still:bool)->void:
	var paw:=hand().global_transform
	var start:float=eve.story.clock
	var fixed:=fringe()
	var cloth:PackedVector4Array=eve.scene.skin
	var lo:=INF
	var hi:=-INF
	var low_ring:=INF
	var high_ring:=-INF
	var prev:=tip()
	for i in 138:
		eve.step(.05)
		if eve.story.phase!="wait":
			check(false,"单幕不可超时自选")
			return
		check(hand().global_transform.is_equal_approx(paw),"待选手臂静止")
		check(tip().distance_to(prev)<.005,"穗逐帧连续")
		prev=tip()
		var pos:=projection()
		var ring:=knot(102)
		check(ring.y<paw.origin.y-.025 and pos.x<app.camera.unproject_position(paw.origin).x-30.,"掌上方留白，穗向两人之间垂落")
		contact()
		if still:check(fixed==fringe() and cloth==eve.scene.skin,"减动禁用全部待选摆动")
		if i>=80:
			lo=minf(lo,pos.x)
			hi=maxf(hi,pos.x)
			low_ring=minf(low_ring,ring.y)
			high_ring=maxf(high_ring,ring.y)
	check(eve.story.clock-start>6.8 and eve.story.u()==1. and eve.story.result=="","等满后时钟继续，选择保留")
	print("WAIT ",target," reduced=",still," x_px=",lo,"..",hi," ring_dy=",high_ring-low_ring)
	if not still:
		check(hi-lo>12. and hi-lo<26. and high_ring-low_ring>.01 and high_ring-low_ring<.02,"等满后外圈与穗仍小幅摆动")
	var now:float=eve.story.clock
	fixed=fringe()
	cloth=eve.scene.skin
	eve.freeze(true)
	for i in 10:eve.step(.1)
	eve.freeze(false)
	check(now==eve.story.clock and fixed==fringe() and cloth==eve.scene.skin,"暂停和恢复不变位")
	var at:=projection()
	touch(at,true)
	check(eve.story.holding,"按住实际穗热点")
	for i in 13:
		eve.step(.1)
		check(at==projection() and fixed==fringe() and cloth==eve.scene.skin,"按住不漂")
	touch(at,false,true)
	eve.step(.05)
	check(not eve.story.holding and eve.story.result=="" and tip().distance_to(fixed[3])<.005,"取消无追帧")
	at=eve.hot[target]
	touch(at,true)
	for i in 5:eve.step(.1)
	cloth=eve.scene.skin
	fixed=fringe()
	touch(at,false)
	check(eve.story.phase==("unwrap" if target=="tassel" else "wrist"),"松手只进指定分支")
	check(fixed==fringe() and cloth==eve.scene.skin,"选择前后外圈和穗无跳切")

func play(target:String,still:=false)->void:
	var auto_mode:=target==""
	app.ui.motion_off=still
	if not eve.start("all" if auto_mode else "scarf"):
		check(false,"未进第一幕")
		return
	var mesh:Array=eve.scene.cloth.mesh.surface_get_arrays(0)
	vertices=mesh[Mesh.ARRAY_VERTEX]
	uv2=mesh[Mesh.ARRAY_TEX_UV2]
	check(not vertices.is_empty() and eve.scene.bindings.size()==148 and fringe().size()==7,"原件绑定与流苏")
	for i in 60:
		contact(true)
		var before:=tip()
		eve.step(.05)
		if eve.story.phase=="wait":
			check(tip().distance_to(before)<.001,"递出转待选连续")
			break
	check(eve.story.phase=="wait","到达待选")
	if auto_mode:
		for i in 90:
			var before:=tip()
			eve.step(.05)
			if eve.story.phase!="wait":
				check(tip().distance_to(before)<.001,"连播自动绕腕无跳切")
				break
		check(eve.story.phase=="wrist" and eve.story.result=="wrist","连播超时走原绕腕")
	else:
		wait_and_choose(target,still)
	var shared:=target=="tassel"
	for i in 170:
		if not eve.active or eve.story.scene!="scarf":break
		contact()
		var phase:String=eve.story.phase
		if phase=="rest":
			var span:=knot(93).distance_to(knot(110))
			check(span>.55 if shared else span<.20,"共围脖和绕腕收尾分开")
			check(tip().x<hand().global_position.x-.45 if shared else absf(tip().x-hand().global_position.x)<.10,"两种穗落点")
			break
		var before:=tip()
		eve.step(1./30.)
		if eve.story.phase!=phase:check(tip().distance_to(before)<.002,"切段穗连续 "+phase)
	check(eve.story.phase=="rest" and eve.story.result==("shared" if shared else "wrist"),"进入正确收尾")
	eve.leave()

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	eve=app.eve
	eve.audio=false
	await process_frame
	play("tassel")
	play("bobo")
	play("tassel",true)
	play("")
	app.queue_free()
	await process_frame
	print("SNOW_SCARF_MOTION checks=",checks," failures=",failures," max_contact=",worst)
	quit(int(failures>0))
