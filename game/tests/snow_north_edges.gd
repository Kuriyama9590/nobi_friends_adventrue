extends SceneTree
## 按真实墙线从外向内试跑。每条射线先在步行带寻找起点，禁止挪到别的街面充数。
## 与全队从家门出发、独立成员走访、隔离分面截图分开统计。
const SHOPS=[
	[Vector2(-25,-50),8.,7.,Vector2.DOWN],
	[Vector2(-1,-50.5),8.,8.,Vector2.DOWN],
	[Vector2(21.5,-49.5),7.,6.,Vector2.DOWN],
	[Vector2(47,-50),10.,7.,Vector2.DOWN],
	[Vector2(-24.75,-19),7.,7.5,Vector2.RIGHT],
	[Vector2(45,-17.5),7.,8.,Vector2.LEFT],
]
const FACES={"正面":Vector2.DOWN,"背面":Vector2.UP,"左侧":Vector2.LEFT,"右侧":Vector2.RIGHT,
	"左前":Vector2(-1,1),"右前":Vector2(1,1),"左后":Vector2(-1,-1),"右后":Vector2(1,-1)}
var app
var errors:=0
var tested:=0
var blocked:=0
var opened:=0
var dt:=.04

func _initialize()->void:run.call_deferred()
func expect(ok:bool,msg:String)->void:
	if not ok:
		errors+=1
		push_error(msg)

func key(code:int,on:bool)->void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.pressed=on
	if on:app._unhandled_input(ev)
	else:app._input(ev)

func steer(v:Vector2,on:bool)->String:
	var letters:=""
	var down:={KEY_D:v.x>0,KEY_A:v.x<0,KEY_S:v.y>0,KEY_W:v.y<0}
	for k in down:
		if down[k]:
			key(k,on)
			letters+=OS.get_keycode_string(k)
	return letters

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.reset_camera()
	app.sim.choose_preset(0)
	app.sim.select(0)
	app.sim.pace=1.
	for i in SHOPS.size():
		for face in FACES:probe(i,face)
	expect(opened==6 and tested+blocked==48,"缺项")
	print("North edges 1x tried ",tested," restricted ",blocked," windows ",opened," errors ",errors)
	quit(int(errors>0))

func probe(i:int,face:String)->void:
	var name:String=app.north.SHOPS[i]
	var label:=name+" "+face
	var b:Array=SHOPS[i]
	var center:Vector2=b[0]
	var front:Vector2=b[3]
	var right:=Vector2(front.y,-front.x)
	var local:Vector2=FACES[face]
	var wall:Vector2=center+right*(local.x*b[1]*.5)+front*(local.y*b[2]*.5)
	var outward:Vector2=(right*local.x+front*local.y).normalized()
	var nav=app.sim.nav
	var start:=Vector2.INF
	# 只试墙面中线和角平分线。墙边三米内必须有路，沿线至少留一米起跑。
	for n in range(4,31):
		var end:=wall+outward*(.1*n)
		if not nav.allows(0,end):continue
		for j in range(25,9,-1):
			var p:=end+outward*(.1*j)
			if nav.clear(0,end,p):
				start=p
				break
		if start.is_finite():break
	if not start.is_finite():
		blocked+=1
		print("LIMIT ",label," wall=",wall," outward=",outward)
		expect(face!="正面",label+" 无入口")
		return
	var a:Dictionary=app.sim.actor()
	app.sim.cancel()
	a.p=start
	a.zone=0
	app._process(dt)
	key(KEY_SHIFT,true)
	var keys:=steer(-outward,true)
	var duration:=0.
	for j in 30:
		var old:Vector2=a.p
		app._process(dt)
		var offset:Vector2=a.p-center
		expect(absf(offset.dot(right))>b[1]*.5 or absf(offset.dot(front))>b[2]*.5,label+" 穿入墙体")
		expect(nav.clear(0,old,a.p) and old.distance_to(a.p)<.216,label+" 跨障碍")
		duration+=dt
		# 在首次碰到步行边界时松键，避免顺墙滑到另一扇窗口。
		if (old-a.p).dot(outward)<5.35*dt-.001:break
	steer(-outward,false)
	key(KEY_SHIFT,false)
	var stop:Vector2=a.p
	app._process(dt)
	expect(stop.distance_to(start)>.85 and stop.distance_to(wall)<3.1 and stop==a.p,label+" 未在墙边停步 "+str(stop))
	if face=="正面":
		expect(app.near_name==name,label+" 错选 "+app.near_name)
		for enter in [true,false]:
			key(KEY_F,true)
			key(KEY_F,false)
			app._process(dt)
			expect(app.north.active==(name if enter else "") and a.p==stop,label+" F 进出")
		opened+=1
	else:expect(app.near_name!=name,label+" 背墙或墙角误触")
	steer(outward,true)
	for j in 6:app._process(dt)
	steer(outward,false)
	app._process(dt)
	expect((a.p-stop).dot(outward)>.42 and not a.moving,label+" 转身失败")
	print("EDGE ",label," Shift+",keys," %.2fs "%duration,start," -> ",stop," turn 0.24s ",a.p)
	tested+=1
