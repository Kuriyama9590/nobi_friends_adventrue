extends SceneTree
## 隔离桌面实拍。在每个可进的店里拍同一机位的白天、入夜、打烊留客三张，另查住宅和电玩节。
const Shops=preload("res://snow_street/shop_plan.gd")
var game
var folder:=""
var photos:=0
var bad:=0
var rows:=PackedStringArray()
var sim

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	if "--isolated" not in flags or DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" or not "verify" in OS.get_user_data_dir().replace("\\","/"):
		printerr("只在隔离桌面使用独立存档。")
		quit(2)
		return
	var batch:="rooms"
	if "--batch" in flags:batch=flags[flags.find("--batch")+1]
	if not batch.is_valid_identifier():quit(2);return
	folder="res://builds/verify/indoor-light/"+batch+"/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	run.call_deferred()

func run()->void:
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.tick(0.)
	sim=game.sim
	sim.select(0)
	sim.date=25
	sim.time=8.1
	sim.tree_on=true
	game.ui.hide()
	for i in 5:
		sim.clear(i)
		sim.people[i].look=12
	await process_frame
	rows.append("id\tname\thour\tzone\tmean\tdark\twhite\twork_lights")
	for z in range(Shops.FIRST,Shops.UPSTAIRS):
		if not Shops.interior(z):continue
		var q:=Shops.checkout(z)+Vector2(0,1.34)
		if not sim.nav.allows(z,q):q=Shops.checkout(z)
		await group("shop%02d"%z,Shops.cashier(z),z,q,-.35 if q.x>6. else .35)
	await group("tailor","口袋裁缝铺·窗和工作台",30,Shops.TAILOR_LANDING,2.91)
	await group("mirror","口袋裁缝铺·衣架和镜子",30,Shops.TAILOR_LANDING,0.)
	await group("lounge","客厅",1,Vector2(5.5,4.81),.13)
	await group("table","餐桌",1,Vector2(8.89,4.737),-.74)
	await group("stove","厨房",1,Vector2(14.,3.81),-.12)
	await group("desk","客厅书架",1,Vector2(4.83,9.21),.21)
	await group("bed","卧室",2,Vector2(6.,4.98),0.)
	await group("games","二楼游戏室",2,Vector2(13.,6.4),-.2)
	await group("bath","楼上浴室",2,Vector2(17.71,4.69),0.)
	await group("spa","温泉休息处",3,Vector2(11.36,-5.71),-.47)
	await group("arcade","电玩城一楼",4,Vector2(-49.7,-57.2),.28)
	await group("arcadeprize","兑换台",4,Vector2(-43.,-60.),.38)
	await group("beats","双鼓舞台",5,Vector2(-49.,-64.6),0.)
	await group("windows","电玩节观景窗",5,Vector2(-48.,-53.4),PI)
	var report:=FileAccess.open(folder+"readings.tsv",FileAccess.WRITE)
	report.store_string("\n".join(rows)+"\n")
	report.close()
	print("INDOOR_LIGHT ",photos," photos, ",bad," errors")
	game.queue_free()
	await process_frame
	quit(int(bad>0))

func group(id:String,label:String,z:int,p:Vector2,angle:float)->void:
	if not sim.nav.allows(z,p):
		var best:=INF
		var start:=p
		for k in 28:
			for j in 24:
				var q:=start+Vector2.UP.rotated(TAU*j/24.)*.17*(k+1.)
				if start.distance_to(q)<best and sim.nav.allows(z,q):
					p=q
					best=start.distance_to(q)
			if best<INF:break
	if not sim.nav.allows(z,p):
		push_error("没有落点 "+label)
		bad+=1
		return
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=z
		a.p=sim.position_for(z,p,i)
		a.face=angle-.17+.096*i
		a.stair=-1.
		a.moving=false
	game.last_zone=-1
	game.tracked=Vector3.INF
	game._update_view()
	game.yaw=angle
	for hour in [13,20,23]:
		sim.minutes=hour*60.
		game.dusk=-1.
		game.flurries=-1.
		game._update_view()
		for wait in 3:await RenderingServer.frame_post_draw
		var pic:Image=root.get_texture().get_image()
		if pic.save_png(folder+"%s-%d.png"%[id,hour])!=OK:bad+=1
		var cut:=pic.get_region(Rect2i(pic.get_width()/8,pic.get_height()/7,pic.get_width()*3/4,pic.get_height()*5/7))
		cut.resize(112,64,Image.INTERPOLATE_BILINEAR)
		var mean:=0.
		var dark:=0.
		var white:=0.
		const WEIGHT:=1./(112.*64.)
		for r in 64:
			for c in 112:
				var l:=cut.get_pixel(c,r).get_luminance()
				mean+=WEIGHT*l
				if l<.18:dark+=WEIGHT
				if l>.965:white+=WEIGHT
		rows.append("%s\t%s\t%d\t%d\t%.4f\t%.4f\t%.4f\t%.3f"%[id,label,hour,z,mean,dark,white,game.shop_lighting.lamps if Shops.interior(z) else 1.])
		photos+=1
	print(label," ",p," ",photos)
