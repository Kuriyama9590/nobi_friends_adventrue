extends "res://tests/snow_stair_views.gd"
## 楼梯双向步进和出浴回转。用相同机位的背景色差分定位真正露底的像素。
const Bath=preload("res://snow_street/bath_motion.gd")
var low:=false
var live:=false
var holes:=0
var dt:=.05
func actor_view(lead:int)->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.tale.begin_daily()
	app.music.enabled=false
	app.chatter.enabled=false
	app.ui.hide()
	sim=app.sim
	rooms=app.art.rooms
	for a in sim.people:a.auto=false
	if lead==2:sim.teams=[[2,0,1,3,4]]
	sim.select(lead)
	app.yaw=0.
	await process_frame

func tick()->void:
	if live:
		app._play_frame(dt)
	else:
		sim.update(dt,Vector2.ZERO,true)
		app._update_view(dt)

func idle()->bool:
	return sim.people.all(func(p):return p.tasks.is_empty() and p.busy=="" and p.stair<0.)

func capture(tag:String,compare:=false)->void:
	var c:Camera3D=app.camera
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img.save_png(folder.path_join(tag+".png"))==OK,tag)
	var count:=0
	if compare:
		var saved:Color=app.scenery.background_color
		app.scenery.background_color=Color.MAGENTA
		await RenderingServer.frame_post_draw
		var mask:=root.get_texture().get_image()
		app.scenery.background_color=saved
		for y in range(0,mask.get_height(),2):
			for x in range(0,mask.get_width(),2):
				var dot:=mask.get_pixel(x,y)
				if dot.r>.8 and dot.b>.8 and dot.g<.3 and img.get_pixel(x,y).r<.4:count+=1
		if count>0:
			holes+=1
			mask.save_png(folder.path_join(tag+"-exposed.png"))
		check(count==0,"背景露底 "+tag+" samples="+str(count))
	var pos:Vector3=sim.at(sim.selected)+Vector3.UP*.54*app.art.RATIO[sim.selected]
	var screen:=c.get_viewport().get_visible_rect()
	if sim.actor().stair>=0.:
		check(c.position.x>=16.26 and c.position.x<=19.6 and c.position.z<13.72 and c.position.y<7.47,"梯井内 "+tag)
	if tag.begins_with("bath") or tag.begins_with("exit"):
		check(c.position.z>=1.2 and c.position.x<=19.6 and (c.position.x>=16.25 or c.position.y>=7.4),"浴室墙面净空 "+tag)
	check(screen.has_point(c.unproject_position(pos)) and not c.is_position_behind(pos),"领队在画内 "+tag)
	print("VIEW ",tag," eye=",c.position," dir=",-c.global_basis.z," fov=",c.fov," pitch=",rad_to_deg(c.rotation.x)," p=",pos," yaw=",app.yaw," holes=",count)
	frames+=1

func travel(where:String,tag:String)->void:
	if not check_visit(where):return
	var marks:=[.06,.45,.85,1.25,1.55,1.9,2.25,2.6,2.9]
	var next:=0
	var floor_at:=0
	var seen:={}
	for j in 2700:
		tick()
		var a:Dictionary=sim.actor()
		for i in 5:
			if sim.people[i].stair>=0.:seen[i]=true
		if next<marks.size() and a.stair>=marks[next]:
			await capture(tag+"%02d"%next,true)
			next+=1
		elif tag=="up" and a.zone==2 and a.stair<0. and floor_at<4 and a.p.y<=[8.9,8.1,7.1,5.8][floor_at]:
			await capture("landing"+str(floor_at),true)
			floor_at+=1
		if idle():break
	check(seen.size()==5 and next==marks.size() and idle(),"五只 "+tag)
	print("TRAVEL ",tag," ",seen," ",sim.people.map(func(a):return [a.zone,a.p]))

func check_visit(where:String)->bool:
	var ok:bool=sim.visit(where)
	check(ok,where)
	return ok

func sweep(prefix:String)->void:
	for yaw in [0.,.75,-.75,2.4]:
		app.yaw=yaw
		for n in 25:tick()
		await capture(prefix+"%+03d"%int(yaw*100),true)
	if "--sweep" in OS.get_cmdline_user_args():
		for k in 96:
			app.yaw=2.4+TAU*(k+1)/96.
			tick()
			if k%2==1:await capture(prefix+"turn%02d"%k,true)
	app.yaw=0.
	for n in 30:tick()

func run()->void:
	low="--low" in OS.get_cmdline_user_args()
	live="--live" in OS.get_cmdline_user_args()
	dt=.08 if low else (1./60. if live else .05)
	print("ROUTE live=",live," dt=",dt)
	await actor_view(4)
	await travel("浴室","up")
	await sweep("bath")
	app.free()
	await actor_view(2)
	if check_visit("浴室"):
		for i in 2700:
			tick()
			if idle() and sim.actor().zone==2:break
	var group:=[2,0,1,3,4]
	for rank in 5:
		var who:int=group[rank]
		sim.select(who)
		check(sim.queue(who,2,Bath.landing(sim,group,rank),"泡澡 · 浴室","泡澡","浴室",14.),"排队")
		sim.people[who].tasks.back().seat=rank
	sim.select(2)
	var queue:=false
	for i in 4800:
		tick()
		if not queue and sim.people.filter(func(a):return a.bath_wait).size()>=2:
			queue=true
			await capture("queue",true)
		if queue and idle():break
	check(queue and idle(),"洗浴结束")
	await capture("after",true)
	await sweep("exit")
	await travel("楼梯","down")
	await capture("lower",true)
	print("STAIR_LENS frames=",frames," checks=",checks," holes=",holes," failures=",failed)
	app.free()
	quit(int(failed>0))
