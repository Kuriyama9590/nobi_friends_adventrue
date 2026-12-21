extends "res://tests/snow_mouse.gd"
## 与山镇街头相同的起始镜头、右拖、缩放，以及正交下的输入和返回。
func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	app.checkpoint=[]
	app.reset_camera()
	app.allow_ground=true
	var a:Dictionary=app.sim.actor()
	a.p=Vector2(-49,-45)
	app._update_view()
	var cam:Camera3D=app.camera
	var aim:Vector3=app.sim.at(0)+Vector3.UP*1.35
	ok(cam.projection==Camera3D.PROJECTION_PERSPECTIVE and absf(tan(deg_to_rad(cam.fov)*.5)-.59)<.001,"街头视场")
	ok(cam.position.distance_to(aim+Vector3(0,sin(.2),cos(.2))*6.2)<.002,"街头机臂")
	var start:=cam.position
	a.p.x+=.5
	app._update_view(.025)
	ok(absf(cam.position.x-start.x-.5*(1.-exp(-.025*16.)))<.002,"柔和跟随")
	var p:=Vector2(550,320)
	click(p,true,MOUSE_BUTTON_RIGHT)
	move_mouse(p,Vector2(25,60),MOUSE_BUTTON_MASK_RIGHT)
	click(p,false,MOUSE_BUTTON_RIGHT)
	ok(absf(app.yaw+.175)<.001 and absf(app.height_m-(1.35+sin(.5)*6.2))<.001,"街头右拖")
	click(p,true,MOUSE_BUTTON_WHEEL_UP)
	ok(absf(app.distance-5.42*cos(.5))<.001,"沿机臂拉近")
	var zoom:float=app.distance
	key(KEY_C)
	app._update_view()
	ok(cam.projection==Camera3D.PROJECTION_ORTHOGONAL and cam.size==16.,"C 斜俯")
	click(p,true,MOUSE_BUTTON_WHEEL_UP)
	click(p,true,MOUSE_BUTTON_RIGHT)
	move_mouse(p,Vector2(0,50),MOUSE_BUTTON_MASK_RIGHT)
	click(p,false,MOUSE_BUTTON_RIGHT)
	app._update_view()
	ok(absf(cam.size-14.6)<.001 and absf(app.map_pitch-deg_to_rad(39.)-.25)<.001,"正交独立俯角和缩放")
	var goal:=Vector3(-47,0,-44)
	p=cam.unproject_position(goal)
	click(p,true)
	click(p,false)
	ok(a.tasks.size()==1 and a.tasks[0].goal.distance_to(Vector2(goal.x,goal.z))<.02,"正交点地")
	app.sim.cancel()
	key(KEY_V)
	app._update_view()
	ok(app.bird and cam.projection==Camera3D.PROJECTION_PERSPECTIVE,"V 俯看")
	key(KEY_V)
	app._update_view()
	ok(not app.bird and cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"V 返回")
	key(KEY_C)
	app._update_view()
	ok(cam.projection==Camera3D.PROJECTION_PERSPECTIVE and app.distance==zoom,"C 恢复手调街头")
	key(KEY_R)
	a.p=Vector2(-49,12)
	for i in 5:app.sim.people[i].p=a.p+Vector2(0,i*1.13)
	app._update_view()
	ok(cam.position.y<3.5 and cam.position.z-a.p.y>8.,"拱廊低于彩灯，留出队尾")
	key(KEY_C)
	app._update_view()
	ok(cam.position.y<3.65 and cam.size<9.,"斜俯视在棚内")
	for i in 5:
		var head:Vector3=app.sim.at(i)+Vector3.UP*.72
		ok(not cam.is_position_behind(head) and root.get_visible_rect().has_point(cam.unproject_position(head)),"全员在画面内 "+str(i))
	key(KEY_R)
	a.p=Vector2(-49,12)
	for i in 5:app.sim.people[i].p=a.p+app.sim.OFFSET[i]
	app.held[KEY_W]=true
	app._update_view()
	for j in 192:
		if j==96:app.toggle_view()
		if j>=128 and j<172:app.yaw+=.015
		app._process(1./24.)
		if j>=86:
			var head:Vector3=app.sim.at(4)+Vector3.UP*.72
			ok((cam.global_transform.affine_inverse()*head).z<-.22 and root.get_visible_rect().has_point(cam.unproject_position(head)),"商店街行走时队尾留在画面内 "+str(j))
	app.held.clear()
	for z in [1,2,4,5]:
		a.zone=z
		a.p=Vector2(10,6) if z<=2 else Vector2(-49,-56)
		app._update_view()
		ok(cam.projection==Camera3D.PROJECTION_ORTHOGONAL and not app.outdoors.visible,"室内分层 "+str(z))
	key(KEY_HOME)
	app._update_view()
	ok(not app.oblique and not app.bird and cam.projection==Camera3D.PROJECTION_PERSPECTIVE,"复位")
	print("Hills camera ",count," checks, ",bad," failures")
	quit(bad)
