extends SceneTree
## 生活入口三组开放视角实拍，供主会话在隔离桌面复核（本脚本不自行渲染）。
## 分组1 沿街 23 家正门近景：正侧略斜，看清门前后有无叠模、大排档开口。
## 分组2 静雪花园（x46.5 z−35）、公园与歇脚点、住宅院角、普通与北口兔灯、雪灯桥南北远望（含日夜）、
##       河上近郊电车 Tram 出入洞（前车 x=66+fposmod(clock*3.6+6,56)，两洞口 x71/x105 z−4，非 TramNorth）；全部正常可玩高度。
## 分组3 奶茶 28、大排档 19、花铺 6 营业（12 点）进店：按 G 围桌入座等坐稳、按 F 开各店采买（覆盖 UI）、
##       奶茶店工作台特写（中心 9.5,1,1.6）；保留 UI 按钮。
## 进店走真实 Enter 流程（同 snow_shops.gd），G/F 走真实按键；机位沿用 street.gd 与街坊镜头.js 已验收机位，新机位集中在常量里便于微调。
## 出图：隔离桌面运行  godot --path game --audio-driver Dummy -- --photos
## 语法自测：--headless --audio-driver Dummy --check-only --script res://tests/snow_open_views.gd

const Shops=preload("res://snow_street/shop_plan.gd")
const OUT="res://builds/verify/open-views/"
const W:=320
const H:=200
## 各店营业时间在 shop_catalog.gd（小椿花舍 9-20 等），life_state.open 走 Catalog.hours。
const MIN_DAY:=720.    # 白天 12:00
const MIN_EVE:=1110.   # 傍晚 18:30（分组1/2）
const MIN_NIGHT:=1170. # 夜晚 19:30（life.gd 以 minutes>=1140 切夜）
## 河上近郊电车 Tram：前车 x=66+fposmod(clock*3.6+6,56)，西洞口 x71、东洞口 x105，均在 z−4。
const CLOCK_TRAM_OUT:=1.0 # 前车 x≈76，刚出西洞口
const CLOCK_TRAM_RIVER:=5.0  # 前车 x≈90，正过河上电车桥
const CLOCK_TRAM_IN:=10.0   # 前车 x≈108，将进东洞口
const CLOCK_GREEN:=4.7       # 行人相位 p∈[1,8)：两处兔灯均绿灯，主路车流红灯停靠
## 分组2 沿用已验收机位：[对焦点 xyz，半径，水平角，俯仰角，视场]（street.gd SHOTS/CLOSE 与街坊镜头.js 小兔行人灯）。
const G2_STATIC:=[
	["view-park-trail",[6,1.46,36,0,180,-1,54],"公园·小庭园树荫步道（已验收机位）"],
	["view-park-pavilion",[6,2.48,59.2,7.16,177,3,55],"公园·听雪亭（已验收机位）"],
	["view-rest-corner",[-24.5,1.4,-33,7.65,170,10,54],"歇脚点·街角歇脚处（已验收机位）"],
	["view-yard-corner",[14,1.84,14,7,1,6,53],"住宅院角·看院门（已验收机位）"],
	["view-lantern-plaza",[-49,2.41,-10.1,0,0,-2,74],"灯笼广场灯笼（已验收机位，兼作普通兔灯备查）"],
	["view-rabbit-main",[-46.75,2.438,28.872,2.44,188,-5,45],"普通兔灯·主路 X−49 斑马线行人灯（街坊镜头.js 机位）"]]
## 沿街 23 家的文件名（zones 6..28，顺序与 shop_plan.NAMES 前 23 项一致）。
const SHOP_ID:=["huashe","chahang","yuetu","zahuo","maixui","coffee","seagull","fuman","shimoyuan","songzi","tianye","hongguo","lixiang","paidang","tangyan","songfeng","qianyu","liuli","store","rail","photo","laundry","naicha"]

var app
var failed:=0
var checks:=0
var photos:=false
var sheet:Image
var notes:=[]

func _initialize()->void:run.call_deferred()

func ok(value:bool,label:String)->void:
	checks+=1
	if not value:
		print("FAIL ",label)
		failed+=1

func arrive(zone:int,label:String)->void:
	for k in 1800:
		app.sim.update(.05,Vector2.ZERO,true)
		if app.sim.people.all(func(a):return a.tasks.is_empty()):break
	for a in app.sim.people:
		ok(a.zone==zone and a.tasks.is_empty() and app.sim.nav.allows(zone,a.p),label+" "+str(a.zone)+" "+str(a.p))
	app._update_view()
	ok(app.art.stores.visible==(zone>=6) and app.district.visible==(zone==0),label+" 隔离")
	if zone>=6:ok(app.art.current_room.name=="Room%d"%zone,label+" 楼层")

func press(keycode:int)->void:
	var event:=InputEventKey.new()
	event.keycode=keycode
	event.pressed=true
	app._unhandled_input(event)
	event.pressed=false
	app._unhandled_input(event)

func enter()->void:press(KEY_ENTER)

func place(p:Vector2)->void:
	for j in 5:
		app.sim.clear(j)
		app.sim.people[j].zone=0
		app.sim.people[j].p=app.sim.position_for(0,p,j)
		ok(app.sim.nav.allows(0,app.sim.people[j].p),"落点 "+str(p))
	app._update_view()

func snap(id:String,index:int)->void:
	if not photos:return
	for f in 2:await process_frame
	await RenderingServer.frame_post_draw
	var pic:Image=root.get_texture().get_image()
	ok(pic.save_png(OUT+id+".png")==OK,"截图 "+id)
	pic.resize(W,H,Image.INTERPOLATE_LANCZOS)
	pic.convert(Image.FORMAT_RGB8)
	sheet.blit_rect(pic,Rect2i(0,0,W,H),Vector2i(index%4*W,floori(index/4.)*H))
	print("VIEW ",id)

func look(id:String,index:int,eye:Vector3,target:Vector3,fov:=55.,street:=false,note:="")->void:
	# 街面机位按防穿帮数据回收臂长；店内机位相机进店后由 art.paint 按眼位控制切墙，避免墙面挡镜头。
	if street:
		var arm:=eye-target
		var room:float=app.boom.available(app.boom.grids["street"],target,arm)
		if room<arm.length():eye=target+arm.normalized()*maxf(room,1.15)
	app.camera.position=eye
	app.camera.look_at(target)
	app.camera.fov=fov
	if not street:app.art.paint(eye,app.sim.actor().zone)
	await snap(id,index)
	if note!="":notes.append(id+".png    "+note)

## 沿用街景查看器 pose 语义：半径为 0 时机位即对焦点，直接按水平角/俯仰角转镜，不做 look_at。
func pose_look(id:String,index:int,p:Array,note:="")->void:
	var focus:=Vector3(p[0],p[1],p[2])
	if p[3]<=0.:
		app.camera.position=focus
		app.camera.rotation_degrees=Vector3(-p[5],p[4],0.)
	else:
		var yaw:float=deg_to_rad(p[4])
		var pitch:float=deg_to_rad(p[5])
		app.camera.position=focus+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*p[3]
		app.camera.look_at(focus)
	app.camera.fov=p[6]
	await snap(id,index)
	if note!="":notes.append(id+".png    "+note)

## 沿街门面朝向：拱廊两排门朝 x=−49 走廊，北口四店门朝南进市场，纸铺朝东、花房朝西（north_focus 同侧），南岸四店门朝北。
func door_view(z:int)->Array:
	var p:=Shops.street(z)
	var out:Vector2
	if z<18:out=(Vector2(-1.,0.) if z%2 else Vector2(1.,0.))
	elif z<22:out=Vector2(0.,1.)
	elif z==22:out=Vector2(1.,0.)
	elif z==23:out=Vector2(-1.,0.)
	else:out=Vector2(0.,-1.)
	var reach:=3.0 if z==Shops.DINER else 2.4
	var side:=Vector2(out.y,-out.x)*.75
	return [Vector3(p.x+out.x*reach+side.x,1.88,p.y+out.y*reach+side.y),Vector3(p.x,1.2,p.y),56.]

func group1()->void:
	print("== 分组1 沿街 23 家正门 ==")
	sheet=Image.create(4*W,6*H,false,Image.FORMAT_RGB8)
	place(Vector2(14,20))
	var index:=0
	for z in range(6,29):
		var p:=Shops.street(z)
		var shop:String=Shops.NAMES[z-6]
		ok(Shops.nearby(p)==z and app.sim.nav.allows(0,p),"第%d家 %s 门位 %s"%[z,shop,p])
		var v:Array=door_view(z)
		var extra:="与大排档开口" if z==Shops.DINER else ""
		await look("door-%02d-%s"%[z,SHOP_ID[z-6]],index,v[0],v[1],v[2],true,
			"分组1 第%d家 %s 正门近景（正侧略斜），看门前门后叠模%s"%[z,shop,extra])
		index+=1
	if photos:sheet.save_png(OUT+"sheet-g1.png")

func group2()->void:
	print("== 分组2 外景地标 ==")
	sheet=Image.create(4*W,4*H,false,Image.FORMAT_RGB8)
	place(Vector2(-49,12))
	var index:=0
	for item in G2_STATIC:
		await pose_look(item[0],index,item[1],item[2])
		index+=1
	await look("view-garden",index,Vector3(46.5,1.95,-27.8),Vector3(46.5,1.5,-35.0),55.,true,
		"静雪花园（主会话指定 x46.5 z−35）");index+=1
	await look("view-rabbit-north",index,Vector3(42.6,2.05,-60.45),Vector3(43,2.3,-58.44),52.,true,
		"北口兔灯·北横街 X38.5 斑马线行人灯（北口南岸）");index+=1
	app.sim.minutes=MIN_DAY
	app._update_view()
	await look("view-bridge-north-day",index,Vector3(83.5,4.85,25.4),Vector3(82.75,1.6,-40),59.,true,
		"雪灯桥向北远望·白天（桥上望电车机位，电车桥在远处河上）");index+=1
	await look("view-bridge-south-day",index,Vector3(83.5,4.85,27.65),Vector3(82.75,1.6,86),59.,true,
		"雪灯桥向南远望·白天");index+=1
	app.sim.minutes=MIN_NIGHT
	app._update_view()
	await look("view-bridge-north-night",index,Vector3(83.5,4.85,25.4),Vector3(82.75,1.6,-40),59.,true,
		"雪灯桥向北远望·夜晚");index+=1
	await look("view-bridge-south-night",index,Vector3(83.5,4.85,27.65),Vector3(82.75,1.6,86),59.,true,
		"雪灯桥向南远望·夜晚");index+=1
	app.sim.minutes=MIN_DAY
	app._update_view()
	for tram in [["view-tram-out-west",CLOCK_TRAM_OUT,Vector3(83.5,4.85,25.4),Vector3(71,3.2,-4),52.,
		"近郊电车出洞·西洞口 x71（雪灯桥上向北偏西看电车桥）"],
		["view-tram-river",CLOCK_TRAM_RIVER,Vector3(83.5,4.85,25.4),Vector3(85,1.2,-4),52.,
		"近郊电车过河（雪灯桥上向北看河上电车桥）"],
		["view-tram-in-east",CLOCK_TRAM_IN,Vector3(83.5,4.85,25.4),Vector3(105,1.2,-4),52.,
		"近郊电车入洞·东洞口 x105（雪灯桥上向北偏东看电车桥）"]]:
		app.clock=tram[1]
		app.tick(0.)
		await look(tram[0],index,tram[2],tram[3],tram[4],true,tram[5])
		index+=1
	if photos:sheet.save_png(OUT+"sheet-g2.png")

## G 入座：真实按键 → 循环模拟到队伍无任务 → 复位镜头 → 再模拟 0.5 秒等入座插值（0.42 s）走稳。
func sit_steady(label:String)->void:
	press(KEY_G)
	for k in 1800:
		app.sim.update(.05,Vector2.ZERO,true)
		if app.sim.people.all(func(a):return a.tasks.is_empty()):break
	for a in app.sim.people:ok(a.tasks.is_empty(),label+" 入座到位")
	app._update_view()
	for k in 10:app.sim.update(.05,Vector2.ZERO,true)
	app._update_view()
	app.ui.render()

## F 采买：真实 interact → 各店采买页 → 渲染覆盖 UI（motion_off 让菜单即时出现）。
func buy_page(label:String)->void:
	app.interact()
	ok(app.ui.page=="采买",label+" 采买面板")
	app._update_view()
	app.ui.render()

func group3()->void:
	print("== 分组3 店内 G 入座与 F 采买 ==")
	sheet=Image.create(4*W,2*H,false,Image.FORMAT_RGB8)
	app.ui.motion_off=true
	app.ui.show()
	app.ui.render()
	app.sim.minutes=MIN_DAY
	var index:=0
	# 鹿角奶茶 28：内景与 F 提示行 → G 入座 → F 采买 → 工作台特写 → 出门。
	place(Shops.street(28))
	ok(app.sim.open(Shops.NAMES[28-6]),"奶茶店营业时段")
	enter();arrive(28,"奶茶店进门")
	await look("g3-milktea-inside",index,Vector3(4.2,2.82,6.35),Vector3(8.6,1.15,2.6),55.,false,
		"分组3 鹿角奶茶店内与 F 提示行（F 点单 · G 入座 / 起身，保留 UI 按钮）");index+=1
	sit_steady("奶茶店")
	await look("g3-milktea-sit",index,Vector3(7.1,3.65,6.97),Vector3(9.5,1.03,3.94),56.,false,
		"分组3 鹿角奶茶 G 围桌入座（窗边桌坐稳，F/G 提示行入镜）");index+=1
	buy_page("奶茶店")
	await snap("g3-milktea-buy",index)
	notes.append("g3-milktea-buy.png    分组3 奶茶店 F 点单采买页（覆盖 UI）");index+=1
	app.ui.show_page("")
	app.ui.render()
	await look("g3-milktea-counter",index,Vector3(8.48,2.25,3.85),Vector3(9.5,1.23,1.6),50.,false,
		"分组3 奶茶店工作台特写（中心 9.5,1,1.6）");index+=1
	enter();arrive(0,"奶茶店出门")
	# 灯下大排档 19。
	place(Shops.street(19))
	ok(app.sim.open(Shops.NAMES[19-6]),"大排档营业时段")
	enter();arrive(19,"大排档进门")
	sit_steady("大排档")
	await look("g3-diner-sit",index,Vector3(7.18,3.6,6.97),Vector3(9.5,1.03,3.94),58.,false,
		"分组3 灯下大排档 G 围桌入座");index+=1
	buy_page("大排档")
	await snap("g3-diner-buy",index)
	notes.append("g3-diner-buy.png    分组3 大排档 F 点单采买页（覆盖 UI）");index+=1
	app.ui.show_page("")
	app.ui.render()
	enter();arrive(0,"大排档出门")
	# 小椿花舍 6。
	place(Shops.street(6))
	ok(app.sim.open(Shops.NAMES[6-6]),"花铺营业时段")
	enter();arrive(6,"花铺进门")
	sit_steady("花铺")
	await look("g3-flower-sit",index,Vector3(7.1,3.65,6.97),Vector3(9.5,1.03,3.94),56.,false,
		"分组3 小椿花舍 G 围桌入座（营业 12 点）");index+=1
	buy_page("花铺")
	await snap("g3-flower-buy",index)
	notes.append("g3-flower-buy.png    分组3 花铺 F 采买页（覆盖 UI）");index+=1
	app.ui.show_page("")
	app.ui.render()
	enter();arrive(0,"花铺出门")
	if photos:sheet.save_png(OUT+"sheet-g3.png")

func run()->void:
	photos="--photos" in OS.get_cmdline_user_args()
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	app.sim.minutes=MIN_EVE
	app.clock=CLOCK_GREEN
	app.tick(0.)
	await group1()
	await group2()
	await group3()
	if photos:
		notes.push_front("open-views 实拍清单 · 原图与拼图小样均在 "+OUT)
		notes.push_front("运行：隔离桌面 godot --path game --audio-driver Dummy -- --photos（本脚本不自行渲染）")
		notes.push_front("拼图列 4、每格 320×200；sheet-g1/g2/g3.png 按下列顺序自左向右、自上而下排列")
		var file:=FileAccess.open(OUT+"manifest.txt",FileAccess.WRITE)
		if file:
			for line in notes:file.store_line(line)
			file.close()
		else:ok(false,"manifest 写入")
		print("Manifest ",OUT+"manifest.txt")
	print("Open views ",checks," checks, ",failed," failures")
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
