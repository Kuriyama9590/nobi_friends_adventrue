extends SceneTree
## 双伙伴气垫球独立复核（GLM）。经 life.tscn 实际按 F 入场，覆盖：
## 两侧实际模型站位、不同伙伴、键盘与触屏、AI 跟随、球拍移动、
## 得失分、雪夜快攻、重赛退出、分队恢复、持拍握杆、镜头屏内与边界。
## 拍柄不取 LeftPad/RightPad 节点原点（烘焙层的父节点只是偏移量），
## 按 tools/snow_arcade.js 的 mallet07 原语重建：拍柄旋钮在
## frame(-52,-69.21) + (±1.31, 1.053, ±.23)，叠加 sync_hockey_mechanism
## 的层偏移 (±.338, 0, ±.23+pad*.00545) 得世界坐标；无头下不读 MultiMesh。
## 运行（仓库根目录，APPDATA 与日志隔离到本机验证目录）：
##   godot --headless --audio-driver Dummy --path game --script res://tests/snow_hockey_pair.gd

var app
var sim
var cabinet
var checks:=0
var failures:=0
const Sim=preload("res://snow_street/life_state.gd")
const SPOT:=Vector2(-52,-67.05)
## mallet07 烘焙在 Hall 层内的拍柄旋钮中心（左右），运行时叠加机件层偏移。
const KNOB_BAKE:=[Vector3(-53.31,1.053,-69.44),Vector3(-50.69,1.053,-68.98)]

func _initialize()->void:run.call_deferred()

func expect(ok:bool,name:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",name)

func note(text:String)->void:print("NOTE ",text)

func press(code:int)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	app._input(event)
	if not cabinet.active and code==KEY_F:app._unhandled_input(event)
	event.pressed=false
	app._input(event)

func hold(code:int)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	app._input(event)

func release(code:int)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=false
	app._input(event)

func frames(n:int)->void:
	for i in n:await process_frame

func step(total:float)->void:
	# 机台每帧最多推进 0.12 秒对局，长动作要拆成多帧。
	var left:=total
	while left>0.:
		var dt:=minf(left,.12)
		app._process(dt)
		left-=dt

func centered()->bool:
	return absf(cabinet.puck.x)<40. and absf(cabinet.puck.y)<40.

## 拍柄旋钮（mallet07 象牙柄中点）的世界坐标：烘焙坐标 + 机件层偏移。
func knob(side:int)->Vector3:
	var layer:Node3D=cabinet.mechanism.LeftPad if side==0 else cabinet.mechanism.RightPad
	return layer.global_position+KNOB_BAKE[side]

## Joint 应落在拍顶（旋钮上端 1.111）。
func knob_top(side:int)->Vector3:
	return knob(side)+Vector3.UP*.058

func grip(side:int,part:String)->Node3D:
	return cabinet.hockey_stage.get_node("Grip%d/%s"%[side,part])

func palm(side:int)->Vector3:
	var hero:int=sim.selected if side==0 else cabinet.hockey_right_hero()
	var part:String="left_hand" if side==0 else "right_hand"
	return app.art.models[hero].parts[part].global_position

func frustum_ok(points:Array,label:String)->void:
	for p in points:
		expect(app.camera.is_position_in_frustum(p),"%s 屏内 %s"%[label,p])

func button(key:int)->Rect2:
	for rect in cabinet.buttons:
		if cabinet.buttons[rect]==key:return rect
	return Rect2()

func tap(key:int,label:String)->void:
	var rect:=button(key)
	expect(rect.size.x>0,"触屏面板出现 "+label)
	if rect.size.x<=0:return
	var event:=InputEventScreenTouch.new()
	event.position=cabinet.get_global_transform_with_canvas()*rect.get_center()
	event.pressed=true
	app._input(event)

var touch_index:=7

func touch_down(key:int,label:String)->void:
	var rect:=button(key)
	expect(rect.size.x>0,"触屏按住 "+label)
	if rect.size.x<=0:return
	var event:=InputEventScreenTouch.new()
	event.index=touch_index
	event.position=cabinet.get_global_transform_with_canvas()*rect.get_center()
	event.pressed=true
	app._input(event)

func touch_up()->void:
	var event:=InputEventScreenTouch.new()
	event.index=touch_index
	event.pressed=false
	app._input(event)

func seat(members:Array)->void:
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		if i in members:
			a.zone=4
			a.p=sim.position_for(4,SPOT,members.find(i))
		else:
			a.zone=0
			a.p=Vector2(10+i,23)
	app._update_view()
	expect(app.near_name=="气垫球","球台前出现气垫球交互")

func goal(opponent:=false)->void:
	expect(cabinet.phase=="play" and cabinet.station=="气垫球","等待气垫球对局进行中")
	cabinet.puck=Vector2(-364. if opponent else 364.,124.)
	cabinet.speed=Vector2(-300. if opponent else 300.,0.)
	app._process(.02)

func snapshot_people()->Array:
	var snap:=[]
	for i in 5:snap.append([sim.people[i].zone,sim.people[i].p])
	return snap

func restored(snap:Array,label:String)->void:
	for i in 5:
		expect(sim.people[i].zone==snap[i][0] and sim.people[i].p==snap[i][1],"%s 位置恢复 %d"%[label,i])

## 持拍链路：Joint 在拍顶、Handle 在手心、Shaft 连接两者。
func expect_grip(side:int,label:String)->void:
	var joint:Vector3=grip(side,"Joint").position
	var handle:Node3D=grip(side,"Handle")
	var shaft:Node3D=grip(side,"Shaft")
	expect(cabinet.hockey_stage.visible,"%s 舞台可见"%label)
	expect((joint-knob_top(side)).length()<=.035,"%s Joint 在拍顶"%label)
	expect((handle.position-palm(side)).length()<=.02,"%s Handle 在手心"%label)
	var mid:=(joint+handle.position)*.5
	expect((shaft.position-mid).length()<=.02,"%s Shaft 居中"%label)
	expect(absf(shaft.basis.get_scale().y-(handle.position-joint).length())<=.02,"%s Shaft 长度贴合"%label)
	expect(grip(side,"Ring")!=null and grip(side,"Cap")!=null,"%s Ring/Cap 就位"%label)

## 屏内判定：整台四角、两位身体、两个实际拍柄都要在镜头视野里。
func expect_table_in_view(label:String)->void:
	var corners:=[
		Vector3(-54.,.9,-70.21),Vector3(-50.,.9,-70.21),
		Vector3(-54.,.9,-68.21),Vector3(-50.,.9,-68.21)]
	var points:=corners.duplicate()
	for side in 2:
		points.append(knob(side))
		var hero:int=sim.selected if side==0 else cabinet.hockey_right_hero()
		points.append(app.art.models[hero].position+Vector3.UP*(.8*app.art.RATIO[hero]))
	frustum_ok(points,label)

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	cabinet=app.arcade
	sim.select(0)
	sim.time=0.
	await frames(1)

	# ---------- 甲、单人经典守旧：键盘球拍、AI 跟随、击球得失分、临时对手 ----------
	seat([0])
	press(KEY_F)
	expect(cabinet.active and cabinet.phase=="choose" and cabinet.cast==[0],"单人进入气垫球选人面板")
	expect(cabinet.partner==0 and cabinet.mode==0,"单人不设同伴位")
	expect(not cabinet.challenge and cabinet.hockey_target()==3,"默认经典三分赛")
	expect(cabinet.hockey_right_hero()==1,"单人临时对手是队友 Bobo")
	expect(cabinet.hockey_opp_note().contains("Bobo"),"机台注明练习伙伴身份")
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.points==Vector2i.ZERO,"空格开局")
	app._process(.02)
	expect(app.art.models[0].visible and app.art.models[1].visible,"单人局双方出场，对手为机台分身")
	cabinet.puck=Vector2.ZERO
	cabinet.speed=Vector2.ZERO
	app._process(.01)
	hold(KEY_S)
	step(.4)
	release(KEY_S)
	expect(is_equal_approx(cabinet.pad,124.),"按 S 蓝拍 0.4 秒推到底")
	expect(is_equal_approx(cabinet.rival,0.),"按键不直接推动对方球拍")
	expect(absf(knob(0).z-(-69.21+124.*.00545))<=.01,"拍柄随 pad 到位")
	hold(KEY_W)
	step(.8)
	release(KEY_W)
	expect(is_equal_approx(cabinet.pad,-124.),"按 W 蓝拍拉回另一端")
	hold(KEY_DOWN)
	step(.15)
	release(KEY_DOWN)
	expect(cabinet.pad>-124. and cabinet.pad<0.,"按 ↓ 从底部往回移动")
	expect(absf((cabinet.mechanism.LeftPad.position.z-.23)/.00545-cabinet.pad)<.5,"左拍层随 pad 偏移")
	press(KEY_SPACE)
	expect(cabinet.paused,"空格暂停")
	var held_pad:float=cabinet.pad
	step(.3)
	expect(is_equal_approx(cabinet.pad,held_pad) and cabinet.puck==Vector2.ZERO,"暂停时球和拍都停住")
	press(KEY_SPACE)
	expect(not cabinet.paused,"空格继续对局")
	cabinet.pad=0.
	# AI 跟随：对方拍以有限速度追 puck.y*.84，且不越过 ±117。
	cabinet.puck=Vector2(0,-140)
	cabinet.speed=Vector2.ZERO
	step(.5)
	expect(cabinet.rival<-70.,"对方球拍向球漂移")
	expect(cabinet.rival>=-117.01,"对方球拍不越过挡墙")
	step(.6)
	expect(is_equal_approx(cabinet.rival,-117.),"对方球拍停在 -117 跟随上限")
	cabinet.puck.y=100.
	step(.5)
	expect(cabinet.rival>-42.,"对方球拍回头跟球")
	# 击球：拍对准来球时把球挡回而不失分。
	hold(KEY_S)
	step(.307)
	release(KEY_S)
	cabinet.puck=Vector2(-330,100)
	cabinet.speed=Vector2(-280,0)
	step(.12)
	expect(cabinet.points==Vector2i.ZERO,"蓝拍挡回不失分")
	expect(cabinet.speed.x>300.,"蓝拍把球反弹加速")
	cabinet.puck=Vector2(0,-100)
	cabinet.speed=Vector2.ZERO
	step(.8)
	expect(is_equal_approx(cabinet.rival,-84.),"对方拍停到跟随位")
	cabinet.puck=Vector2(330,-84)
	cabinet.speed=Vector2(280,0)
	step(.12)
	expect(cabinet.points==Vector2i.ZERO,"对方拍挡回不失分")
	expect(cabinet.speed.x<-300.,"对方拍把球反弹")
	# 得失分与发球方向。
	cabinet.pad=0.
	goal()
	expect(cabinet.points==Vector2i(1,0) and centered(),"右端进球记我方并从中圈重开")
	expect(is_equal_approx(cabinet.speed.x,-232.) and is_equal_approx(cabinet.speed.y,109.),"重开球发向我方半场")
	goal(true)
	expect(cabinet.points==Vector2i(1,1),"左端失球记对方")
	expect(is_equal_approx(cabinet.speed.x,232.),"失球后发向对方半场")
	goal()
	goal()
	expect(cabinet.phase=="end" and cabinet.points==Vector2i(3,1) and cabinet.reward==3,"先得三分获胜奖励 3 张")
	expect(sim.arcade.tickets==3,"奖券入账")
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.points==Vector2i.ZERO and cabinet.pad==0. and cabinet.rival==0.
		and cabinet.puck==Vector2.ZERO and cabinet.speed==Vector2(-225,89),"再来一次完整复位")
	cabinet.points=Vector2i(0,2)
	goal(true)
	expect(cabinet.phase=="end" and cabinet.points==Vector2i(0,3) and cabinet.reward==0,"0 比 3 落败没有奖券")
	expect(sim.arcade.tickets==3,"落败奖券不变")
	var teams_a:=[]
	for t in sim.teams:teams_a.append(t.duplicate())
	var people_a:=snapshot_people()
	press(KEY_ESCAPE)
	expect(not cabinet.active,"Esc 离开机台")
	expect(app.ui.visible,"界面恢复显示")
	expect(not cabinet.hockey_stage.visible,"球台站台收起")
	expect(cabinet.mechanism.LeftPad.position==Vector3.ZERO and cabinet.mechanism.Puck.position==Vector3.ZERO,"机件归零")
	expect(sim.teams.size()==teams_a.size(),"单人局不动编队")
	restored(people_a,"单人局")
	press(KEY_F)
	expect(cabinet.active and cabinet.cast==[0],"退出后可以马上再来")
	press(KEY_ESCAPE)
	expect(not cabinet.active,"再次退出")

	# ---------- 乙、双伙伴两侧站位、屏内镜头与持拍握杆 ----------
	seat([0,1,2,3,4])
	press(KEY_F)
	expect(cabinet.cast==[0,1,2,3,4] and cabinet.partner==1,"全员到场默认第一位同伴上场")
	expect(cabinet.mode==1,"双伙伴对局模式亮起")
	await frames(2)
	expect(app.art.models[0].visible and app.art.shadows[0].visible,"选人面板我方角色带影子出场")
	expect(app.art.models[1].visible and app.art.shadows[1].visible,"选人面板对方伙伴带影子出场")
	for i in [2,3,4]:
		expect(not app.art.models[i].visible,"非上场伙伴留在场外 %d"%i)
	press(KEY_SPACE)
	step(.06)
	expect(cabinet.phase=="play","双伙伴局开局")
	expect(app.art.models[0].visible and app.art.models[1].visible,"对局中双方都站在球台两端")
	for i in [2,3,4]:
		expect(not app.art.models[i].visible,"围观伙伴不占球台 %d"%i)
	var left_at:Vector3=app.art.models[0].position
	var right_at:Vector3=app.art.models[cabinet.hockey_right_hero()].position
	expect(right_at.x-left_at.x>=1.2,"两位分处两端左右拉开")
	expect(left_at.x<-52. and right_at.x>-52.,"我方在左半场、对方在右半场")
	for side in 2:
		var hero:int=sim.selected if side==0 else cabinet.hockey_right_hero()
		var at:Vector3=app.art.models[hero].position
		expect(at.distance_to(knob(side))<=1.,"我方角色守在自己的拍旁 %d"%side)
		expect(absf(at.y-.929)<=.03,"%s 站稳在站台面"%["左","右"][side])
	var yaw:=absf(wrapf(app.art.models[0].rotation.y-app.art.models[cabinet.hockey_right_hero()].rotation.y,-PI,PI))
	expect(absf(yaw-PI)<.9,"双方面对面站位")
	expect_table_in_view("对局镜头")
	var frozen:=snapshot_people()
	var time0:float=sim.time
	step(.5)
	expect(is_equal_approx(sim.time,time0),"对局期间生活时钟暂停")
	restored(frozen,"对局不移动任何人")
	for side in 2:
		expect_grip(side,"%s侧"%["左","右"][side])
	cabinet.points=Vector2i(2,0)
	goal()
	expect(cabinet.phase=="end","快进到终局")
	expect(app.art.models[0].visible and app.art.models[1].visible,"终局双方仍在球台两端")
	expect_grip(0,"终局左")
	press(KEY_ESCAPE)
	expect(not cabinet.active and not cabinet.hockey_stage.visible,"终局退出双人局")

	# ---------- 丙、不同伙伴：Tab / Q / 左右方向换人与换玩家 ----------
	seat([0,1,2,3,4])
	press(KEY_F)
	expect(cabinet.partner==1,"重进默认第一位同伴")
	press(KEY_TAB)
	expect(cabinet.hockey_right_hero()==2,"Tab 换下一位同伴")
	press(KEY_TAB)
	expect(cabinet.hockey_right_hero()==3,"Tab 继续换人")
	press(KEY_Q)
	expect(cabinet.hockey_right_hero()==4,"Q 也能换人")
	press(KEY_LEFT)
	expect(cabinet.hockey_right_hero()==3,"左方向换回上一位")
	press(KEY_TAB)
	press(KEY_TAB)
	expect(cabinet.hockey_right_hero()==1,"Tab 循环回第一位")
	press(KEY_TAB)
	press(KEY_SPACE)
	step(.06)
	expect(app.art.models[2].visible and not app.art.models[1].visible,"换人后 Bibi 上场、Bobo 退场")
	expect(app.art.models[cabinet.hockey_right_hero()].visible,"对面始终站着当前选中的伙伴")
	expect_grip(1,"换人后右")
	press(KEY_ESCAPE)
	sim.select(2)
	seat([0,1,2,3,4])
	press(KEY_F)
	expect(cabinet.cast==[2,0,1,3,4] and cabinet.hockey_right_hero()==0,"Bibi 当玩家时对面是 Nobi")
	press(KEY_TAB)
	expect(cabinet.hockey_right_hero()==1,"Bibi 当玩家也能换 Bobo 上场")
	press(KEY_SPACE)
	step(.06)
	expect(app.art.models[2].visible,"玩家 Bibi 出场")
	expect(app.art.models[1].visible and not app.art.models[0].visible,"对面 Bobo 出场、Nobi 退场")
	expect_grip(0,"Bibi 左")
	expect_grip(1,"Bobo 右")
	press(KEY_ESCAPE)
	sim.select(0)
	seat([0,1])
	press(KEY_F)
	expect(cabinet.cast==[0,1] and cabinet.hockey_right_hero()==1,"只有两人时对面是 Bobo")
	press(KEY_TAB)
	expect(cabinet.hockey_right_hero()==1,"两人时 Tab 不换人")
	press(KEY_2)
	expect(cabinet.challenge,"两人也能选雪夜快攻")
	press(KEY_SPACE)
	expect(cabinet.cheer_text.begins_with("Bobo："),"开局鼓励来自对面的 Bobo")

	# ---------- 丁、双人雪夜快攻：计分、提速、纪录与结算鼓励 ----------
	expect(cabinet.hockey_target()==5,"快攻先得五分")
	goal()
	expect(cabinet.points==Vector2i(1,0) and is_equal_approx(absf(cabinet.speed.x),232.),"首球后球速 232")
	expect(cabinet.cheer_text.begins_with("Bobo："),"进球后 Bobo 鼓励")
	goal()
	goal(true)
	expect(cabinet.points==Vector2i(2,1) and is_equal_approx(absf(cabinet.speed.x),290.),"三球后球速 290")
	expect(cabinet.cheer_text.begins_with("Bobo："),"失球后 Bobo 打气")
	goal()
	expect(cabinet.phase=="play" and cabinet.points==Vector2i(3,1) and is_equal_approx(absf(cabinet.speed.x),319.),"四球后球速 319")
	goal()
	expect(cabinet.phase=="play" and cabinet.points==Vector2i(4,1) and is_equal_approx(absf(cabinet.speed.x),348.),"五球后球速 348 未封顶")
	cabinet.elapsed=2.5
	goal()
	expect(cabinet.phase=="end" and cabinet.points==Vector2i(5,1) and cabinet.reward==5,"快攻五分获胜奖 5 张")
	expect(sim.arcade.hockey_time==25 and sim.arcade.hockey_diff==4,"首胜写入最快与分差纪录")
	expect(cabinet.last_record and cabinet.grade.contains("0:02.5"),"结算显示用时与新纪录")
	expect(cabinet.finish_cheer.begins_with("Bobo："),"获胜祝贺来自 Bobo")
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.points==Vector2i.ZERO,"重赛复位")
	cabinet.points=Vector2i(4,4)
	cabinet.elapsed=.9
	goal()
	expect(cabinet.phase=="end" and cabinet.reward==5 and sim.arcade.hockey_time==9,"更快获胜刷新时间纪录")
	expect(sim.arcade.hockey_diff==4,"分差纪录保持较大值")
	await frames(2)
	tap(KEY_SPACE,"触屏再来一次")
	expect(cabinet.phase=="play" and cabinet.points==Vector2i.ZERO,"触屏重开一局")
	cabinet.points=Vector2i(4,4)
	goal(true)
	expect(cabinet.phase=="end" and cabinet.reward==2,"4 比 5 落败拿 2 张安慰券")
	expect(sim.arcade.hockey_time==9 and sim.arcade.hockey_diff==4,"落败不覆盖纪录")
	expect(not cabinet.last_record,"落败不标新纪录")
	await frames(2)
	tap(KEY_TAB,"触屏换对手")
	await frames(2)
	tap(KEY_ESCAPE,"触屏离开")
	expect(not cabinet.active,"结算面板触屏退回")
	press(KEY_F)
	press(KEY_2)
	press(KEY_SPACE)
	cabinet.points=Vector2i(2,3)
	goal(true)
	expect(cabinet.phase=="play" and cabinet.points==Vector2i(2,4) and is_equal_approx(absf(cabinet.speed.x),361.),"快攻球速封顶 361 不再加快")
	press(KEY_ESCAPE)

	# ---------- 戊、双人局键盘仍只控制蓝拍 ----------
	seat([0,1])
	press(KEY_F)
	press(KEY_SPACE)
	app._process(.02)
	hold(KEY_S)
	step(.4)
	release(KEY_S)
	expect(is_equal_approx(cabinet.pad,124.),"双人局按 S 蓝拍照常到底")
	expect(absf((cabinet.mechanism.RightPad.position.z+.23)/.00545-cabinet.rival)<.5,"右拍层仍由 AI 驱动")
	hold(KEY_UP)
	step(.2)
	release(KEY_UP)
	expect(cabinet.pad>0. and cabinet.pad<124.,"方向键同样控制蓝拍")
	press(KEY_ESCAPE)

	# ---------- 己、分队恢复：退出后编队与站位还原 ----------
	seat([0,1,4])
	sim.detach(4)
	sim.detach(2)
	sim.detach(3)
	var teams_d:=[]
	for t in sim.teams:teams_d.append(t.duplicate())
	var people_d:=snapshot_people()
	press(KEY_F)
	expect(cabinet.cast==[0,1,4] and cabinet.hockey_right_hero()==1,"分队后仍由同层伙伴上场")
	press(KEY_SPACE)
	app._process(.05)
	goal()
	expect(cabinet.phase=="play","分队局正常进行")
	press(KEY_ESCAPE)
	expect(not cabinet.active,"分队局退出")
	expect(sim.teams.size()==teams_d.size(),"分队数量不变")
	for t in teams_d.size():
		expect(sim.teams[t]==teams_d[t],"编队恢复 %d"%t)
	restored(people_d,"分队局")
	for i in [0,1,4]:
		expect(app.art.models[i].visible,"场内成员模型回队 %d"%i)
		expect(app.art.models[i].position.distance_to(sim.at(i))<.06,"模型回到实际站位 %d"%i)
		expect(app.art.shadows[i].position.distance_to(sim.at(i)+Vector3.UP*.016)<.06,"影子回到脚下 %d"%i)
	for i in [2,3]:
		expect(not app.art.models[i].visible,"街上成员不显示在游乐厅 %d"%i)
	expect(app.ui.visible,"界面再次恢复")
	press(KEY_F)
	expect(cabinet.active and cabinet.cast==[0,1,4],"退出后可再战同一批伙伴")
	press(KEY_ESCAPE)

	# ---------- 庚、触屏：入口、对局内按住移动、暂停与重赛 ----------
	seat([0,1])
	press(KEY_F)
	await frames(2)
	tap(KEY_2,"触屏选进阶")
	expect(cabinet.challenge,"触屏切到雪夜快攻")
	await frames(2)
	tap(KEY_1,"触屏选经典")
	expect(not cabinet.challenge,"触屏切回经典")
	await frames(2)
	tap(KEY_SPACE,"触屏开始")
	expect(cabinet.phase=="play","触屏开局双人局")
	await frames(2)
	press(KEY_ESCAPE)
	expect(not cabinet.active,"Esc 结束双人局")
	press(KEY_F)
	press(KEY_SPACE)
	await frames(2)
	var pad0:float=cabinet.pad
	touch_down(KEY_S,"触屏 ▼ 下移")
	step(.24)
	expect(cabinet.pad>pad0+50.,"按住 ▼ 触屏推动蓝拍下移")
	touch_up()
	step(.06)
	var pad_hold:float=cabinet.pad
	step(.12)
	expect(is_equal_approx(cabinet.pad,pad_hold),"松手后球拍停住")
	touch_down(KEY_W,"触屏 ▲ 上移")
	step(.24)
	expect(cabinet.pad<pad_hold-50.,"按住 ▲ 触屏推动蓝拍上移")
	# 键盘与触屏同时按反向时合力归零。
	hold(KEY_S)
	step(.15)
	var pad_c:float=cabinet.pad
	step(.12)
	expect(is_equal_approx(cabinet.pad,pad_c),"反向输入互相抵消")
	release(KEY_S)
	touch_up()
	touch_down(KEY_SPACE,"触屏暂停")
	expect(cabinet.paused,"触屏暂停生效")
	touch_up()
	var pad_p:float=cabinet.pad
	step(.2)
	expect(is_equal_approx(cabinet.pad,pad_p),"暂停时触屏与球拍都停住")
	touch_down(KEY_SPACE,"触屏继续")
	expect(not cabinet.paused,"触屏继续对局")
	touch_up()
	touch_down(KEY_R,"触屏重赛")
	expect(cabinet.phase=="play" and cabinet.points==Vector2i.ZERO,"触屏重赛复位")
	touch_up()
	press(KEY_ESCAPE)
	expect(not cabinet.active,"触屏流程后退出")

	# ---------- 辛、边界：拍程极限、挡墙、循环回绕与站稳 ----------
	seat([0,1])
	press(KEY_F)
	press(KEY_SPACE)
	step(.02)
	hold(KEY_S)
	step(.5)
	release(KEY_S)
	expect(is_equal_approx(cabinet.pad,124.),"球拍推到 +124 上界")
	expect(absf(knob(0).z-(-68.5343))<=.02,"拍柄停在上界线上")
	expect(absf(knob(0).z+69.21)<=.72,"拍柄不出台面")
	expect(absf(app.art.models[0].position.z+69.21)<=1.05,"我方站稳不出站台")
	hold(KEY_W)
	step(.9)
	release(KEY_W)
	expect(is_equal_approx(cabinet.pad,-124.),"球拍拉到 -124 下界")
	expect(absf(knob(0).z+69.8857)<=.02,"拍柄停在下界线上")
	expect(absf(knob(0).z+69.21)<=.72,"下界拍柄仍出台面内")
	cabinet.rival=117.
	step(.02)
	expect(absf(knob(1).z+69.21)<=.72,"对方拍界内跟随")
	# 挡墙反弹：球到 y=146 反向。
	cabinet.puck=Vector2(0,145.9)
	cabinet.speed=Vector2(0,300)
	step(.012)
	expect(cabinet.speed.y<0. and cabinet.puck.y<=146.,"球撞挡墙反弹")
	# 得分后双方站稳不漂移。
	var xs:=[app.art.models[0].position.x,app.art.models[cabinet.hockey_right_hero()].position.x]
	cabinet.pad=0.
	goal()
	expect(absf(app.art.models[0].position.x-xs[0])<=.01 and absf(app.art.models[cabinet.hockey_right_hero()].position.x-xs[1])<=.01,"得分后两端不滑步")
	expect(absf(app.art.models[0].position.y-.929)<=.02 and absf(app.art.models[cabinet.hockey_right_hero()].position.y-.929)<=.02,"得分后仍站稳站台")
	press(KEY_ESCAPE)
	seat([0,1,2,3,4])
	press(KEY_F)
	press(KEY_TAB)
	press(KEY_TAB)
	press(KEY_TAB)
	expect(cabinet.hockey_right_hero()==4,"Tab 走到最后一位")
	press(KEY_TAB)
	expect(cabinet.hockey_right_hero()==1,"Tab 从末位回绕")
	press(KEY_LEFT)
	expect(cabinet.hockey_right_hero()==4,"左方向从首位回绕")
	press(KEY_ESCAPE)

	# ---------- 壬、五人双侧自选：每个英雄当玩家都有对手与持拍 ----------
	for p in 5:
		sim.select(p)
		seat([0,1,2,3,4])
		press(KEY_F)
		var right:int=cabinet.hockey_right_hero()
		expect(cabinet.cast[0]==p and right==cabinet.cast[cabinet.partner],"自选 %s 上场"%Sim.HEROES[p])
		press(KEY_SPACE)
		step(.06)
		expect(app.art.models[p].visible and app.art.models[p].position.x<-52.,"%s 守左端"%Sim.HEROES[p])
		expect(app.art.models[right].visible and app.art.models[right].position.x>-52.,"%s 站右端"%Sim.HEROES[right])
		expect_grip(0,"%s 左持拍"%Sim.HEROES[p])
		expect_grip(1,"%s 右持拍"%Sim.HEROES[right])
		expect_table_in_view("%s 局镜头"%Sim.HEROES[p])
		press(KEY_ESCAPE)
		expect(not cabinet.active,"%s 局退出"%Sim.HEROES[p])
	sim.select(0)

	print("Hockey pair ",checks," checks, ",failures," failures")
	app.queue_free()
	await process_frame
	await create_timer(.21).timeout
	quit(1 if failures else 0)
