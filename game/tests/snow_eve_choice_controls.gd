extends SceneTree
## 平安夜五段输入层自测：按钮、热点、键盘、拖动、主动松手、取消、暂停与演出动作分流。
## 运行：godot --headless --audio-driver Dummy --path game --script res://tests/snow_eve_choice_controls.gd
const Story=preload("res://snow_street/eve_story.gd")
const Controls=preload("res://snow_street/eve_controls.gd")

const OPTIONS:={
	"scarf/wait":{"tassel":"shared","bobo":"wrist"},
	"star/choose":{"nobi":"big","bobo":"push"},
	"book/listen":{"leaf":"peek","bibi":"turn"},
	"photo/pick":{"gap":"center","yesbi":"catch","banban":"sit"},
	"midnight/ready":{"bobo":"hug","nobi":"run","cheek":"cheek"}
}
const HEIGHT:=720.0

class FakeViewport extends RefCounted:
	func get_visible_rect()->Rect2:
		return Rect2(0.,0.,1280.,720.)

class FakeCamera extends RefCounted:
	var size:=3.0

class FakeContact extends RefCounted:
	var last_screen:=-1

class FakeGame extends RefCounted:
	var camera:=FakeCamera.new()
	var contact:=FakeContact.new()

class FakeHud extends RefCounted:
	var areas:Dictionary={}

class FakeStage extends RefCounted:
	var story=Story.new()
	var hud:=FakeHud.new()
	var game:=FakeGame.new()
	var viewport:=FakeViewport.new()
	var hot:Dictionary={}
	var paused:=false
	var capturing:=false
	var hud_hidden:=false
	var redraws:=0
	var leaves:=0
	var freezes:Array=[]
	var captures:=0
	var saves:=0
	func get_viewport():
		return viewport
	func redraw()->void:
		redraws+=1
	func leave()->void:
		leaves+=1
	func freeze(value:bool)->void:
		paused=value
		freezes.append(value)
	func capture(_manual:bool)->void:
		captures+=1
	func save_progress()->void:
		saves+=1

var checks:=0
var failures:=0

func _initialize()->void:
	call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if ok:return
	failures+=1
	printerr("FAIL ",label)

func drive(story:Story,target:String)->bool:
	for i in 2000:
		if story.finished or story.phase==target:break
		story.step(.05)
	return story.phase==target and not story.finished

func setup(scene:String,phase:String,spots:Array=[],buttons:Array=[])->FakeStage:
	var st:=FakeStage.new()
	st.story.begin(scene)
	check(drive(st.story,phase),"Reach "+scene+"/"+phase)
	for i in spots.size():
		st.hot[spots[i]]=Vector2(180.+i*250.,280.)
	for i in buttons.size():
		st.hud.areas[buttons[i]]=Rect2(80.+i*310.,560.,240.,52.)
	return st

func key(ctl,st:FakeStage,code:Key,mods:Dictionary={})->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	e.ctrl_pressed=bool(mods.get("ctrl",false))
	e.echo=bool(mods.get("echo",false))
	ctl.command(st,e)

func mouse(ctl,st:FakeStage,pos:Vector2,down:bool)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=pos
	e.pressed=down
	ctl.command(st,e)

func motion(ctl,st:FakeStage,pos:Vector2,held:=true)->void:
	var e:=InputEventMouseMotion.new()
	e.position=pos
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	ctl.command(st,e)

func touch(ctl,st:FakeStage,index:int,pos:Vector2,down:bool,canceled:=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.position=pos
	e.pressed=down
	e.canceled=canceled
	ctl.command(st,e)

func touch_drag(ctl,st:FakeStage,index:int,pos:Vector2)->void:
	var e:=InputEventScreenDrag.new()
	e.index=index
	e.position=pos
	ctl.command(st,e)

func click(ctl,st:FakeStage,pos:Vector2)->void:
	mouse(ctl,st,pos,true)
	mouse(ctl,st,pos,false)

func test_buttons_hotspots_keys()->void:
	for key:String in OPTIONS:
		var p:=key.split("/")
		for target:String in OPTIONS[key]:
			var expected:String=OPTIONS[key][target]
			var st:=setup(p[0],p[1],OPTIONS[key].keys(),OPTIONS[key].keys().slice(0,2))
			var ctl=Controls.new()
			if st.hud.areas.has(target):
				var at:Vector2=st.hud.areas[target].get_center()
				mouse(ctl,st,at,true)
				check(st.story.phase==p[1] and st.story.result=="" and st.story.holding,"Button press only arms "+key+" "+target)
				mouse(ctl,st,at,false)
			else:
				var at:Vector2=st.hot[target]
				check(ctl.pick(st,at)==target,"Third option hotspot picks "+target)
				mouse(ctl,st,at,true)
				check(st.story.phase==p[1] and st.story.result=="" and st.story.holding,"Hotspot press only arms "+key+" "+target)
				mouse(ctl,st,at,false)
			check(st.story.phase!=p[1] and st.story.result==expected,"Release commits "+key+" "+target+" -> "+expected+" got "+st.story.result)
			check(not st.story.holding,"Release clears holding "+key+" "+target)
	# 键盘 1/F/Enter、2 和新增的第 3 项；选中立即提交，不依赖松手。
	var cases:=[["scarf","wait",KEY_1,"shared"],["scarf","wait",KEY_2,"wrist"],
		["star","choose",KEY_F,"big"],["star","choose",KEY_2,"push"],
		["book","listen",KEY_ENTER,"peek"],["book","listen",KEY_2,"turn"],
		["photo","pick",KEY_1,"center"],["photo","pick",KEY_2,"catch"],["photo","pick",KEY_3,"sit"],
		["midnight","ready",KEY_KP_ENTER,"hug"],["midnight","ready",KEY_2,"run"],["midnight","ready",KEY_KP_3,"cheek"]]
	for row in cases:
		var st:=setup(row[0],row[1],OPTIONS[row[0]+"/"+row[1]].keys(),OPTIONS[row[0]+"/"+row[1]].keys().slice(0,2))
		var ctl=Controls.new()
		key(ctl,st,row[2])
		check(st.story.result==row[3],"Key %s selects %s got %s"%[str(row[2]),row[3],st.story.result])
	# HUD 按钮优先于重叠的热点区域。
	var overlap:=setup("scarf","wait",["bobo"],["bobo"])
	overlap.hot.bobo=overlap.hud.areas.bobo.get_center()
	var c2=Controls.new()
	click(c2,overlap,overlap.hud.areas.bobo.get_center())
	check(overlap.story.result=="wrist","HUD button wins overlapping hotspot")

func test_drags_and_release()->void:
	# 点心台：拖动和松手只决定最终分支，按下期间绝不提前提交。
	for side in [-1.,1.]:
		var st:=setup("star","choose",["nobi","bobo","biscuit"],["nobi","bobo"])
		var ctl=Controls.new()
		var start:Vector2=st.hot.biscuit
		mouse(ctl,st,start,true)
		var end:=start+Vector2(side*HEIGHT*.24,0.)
		motion(ctl,st,end,true)
		check(signf(st.story.slide)==side and absf(st.story.slide)>.5,"Biscuit drag tracks %s"%side)
		check(st.story.phase=="choose" and st.story.result=="","Biscuit drag waits for release")
		mouse(ctl,st,end,false)
		check(st.story.result==("big" if side<0. else "push"),"Biscuit release direction %s"%side)
	# 零点：往后拉蓄力，松手才起跑；拉 Bobo 不会误触拥抱。
	var night:=setup("midnight","ready",["nobi","bobo","cheek"],["bobo","nobi"])
	var c3=Controls.new()
	var np:Vector2=night.hot.nobi
	mouse(c3,night,np,true)
	motion(c3,night,np+Vector2(HEIGHT*.42,0.),true)
	check(night.story.pull>.95 and night.story.phase=="ready" and night.story.result=="","Pull waits for release")
	mouse(c3,night,np+Vector2(HEIGHT*.42,0.),false)
	check(night.story.result=="run" and night.story.pull>.95,"Release commits charged run")
	# 触屏同样在松手时提交，取消双指后绝不提交。
	var touch_night:=setup("midnight","ready",["nobi","bobo","cheek"],["bobo","nobi"])
	var ct=Controls.new()
	var tp:Vector2=touch_night.hot.nobi
	touch(ct,touch_night,4,tp,true)
	check(touch_night.game.contact.last_screen>=0,"Touch records contact time")
	touch_drag(ct,touch_night,4,tp+Vector2(HEIGHT*.34,0.))
	check(touch_night.story.pull>.95 and touch_night.story.result=="","Touch pull waits for release")
	touch(ct,touch_night,4,tp+Vector2(HEIGHT*.34,0.),false)
	check(touch_night.story.result=="run","Touch release commits run")
	var edge:=setup("midnight","ready",["nobi","bobo","cheek"],["bobo","nobi"])
	var start:=Vector2(1120.,339.)
	edge.hot.nobi=start
	touch(ct,edge,6,start,true)
	touch_drag(ct,edge,6,start+Vector2(4.,2.))
	check(edge.story.pull<.05 and edge.story.result=="","边缘轻抖不会蓄满")
	var release:=Vector2(1240.,339.)
	touch_drag(ct,edge,6,release)
	check(edge.story.pull>.95 and edge.story.result=="","离右边缘仍有 40 像素已能蓄满")
	touch(ct,edge,6,release,false)
	check(edge.story.result=="run","边缘助跑仍在松手后触发")
	var bob:=setup("midnight","ready",["nobi","bobo","cheek"],["bobo","nobi"])
	var cb=Controls.new()
	mouse(cb,bob,bob.hot.bobo,true)
	motion(cb,bob,bob.hot.bobo+Vector2(90.,0.),true)
	mouse(cb,bob,bob.hot.bobo+Vector2(90.,0.),false)
	check(bob.story.phase=="ready" and bob.story.result=="","Dragging Bobo does not commit hug")
	# 点心台前面的拖动是演出动作，不是分支。
	var follow:=setup("star","follow",["bobo","biscuit"])
	var cf=Controls.new()
	mouse(cf,follow,follow.hot.biscuit,true)
	motion(cf,follow,follow.hot.biscuit-Vector2(70.,0.),true)
	check(follow.story.slide<0. and follow.story.result=="","Follow drag is preview only")
	mouse(cf,follow,follow.hot.biscuit-Vector2(70.,0.),false)
	check(follow.story.phase=="nibble" and follow.story.result=="","Follow release advances performance, not branch")

func test_performance_ear()->void:
	var st:=setup("book","read",["ear","leaf"],["ear"])
	var ctl=Controls.new()
	var at:Vector2=st.hot.ear
	mouse(ctl,st,at,true)
	check(st.story.phase=="lift" and st.story.result=="","Ear press starts lift only")
	ctl.step(st,.25)
	st.story.step(1.3)
	check(st.story.phase=="hold" and st.story.holding,"Long press carries into hold")
	mouse(ctl,st,at,false)
	check(st.story.phase=="cover" and st.story.result=="","Ear active release drops ear, not final branch")
	check(drive(st.story,"listen") and st.story.waiting_for_choice(),"Book still waits for real branch after ear performance")
	key(ctl,st,KEY_2)
	check(st.story.result=="turn","Book branch selected after listen")

func test_button_ownership()->void:
	# 五幕全部分支按钮都允许键内斜移，即使同名热点与按钮重叠也不能变成角色拖动。
	for branch:String in OPTIONS:
		var p:=branch.split("/")
		for id:String in OPTIONS[branch]:
			var st:=setup(p[0],p[1],[id],OPTIONS[branch].keys())
			var ctl=Controls.new()
			var at:Vector2=st.hud.areas[id].get_center()
			st.hot[id]=at
			var end:=at+Vector2(65.,18.)
			touch(ctl,st,0,at,true)
			touch_drag(ctl,st,0,end)
			check(st.story.holding and st.story.result=="" and is_zero_approx(st.story.pull),"按钮不拖同名角色 "+branch+"/"+id)
			touch(ctl,st,0,end,false)
			touch(ctl,st,0,end,false)
			check(st.story.result==OPTIONS[branch][id] and st.redraws==1,"只提交按下的按钮一次 "+branch+"/"+id)
	var ctl=Controls.new()
	var st:=setup("midnight","ready",["nobi"],["nobi","bobo","cheek"])
	var rect:Rect2=st.hud.areas.nobi
	var edge:=rect.get_center()+Vector2(rect.size.x*.5-1.,0.)
	# 允许触摸边界微抖，鼠标仍按精确矩形；没有中间 drag 也必须检查最终落点。
	mouse(ctl,st,edge,true)
	mouse(ctl,st,edge+Vector2(3.,0.),false)
	check(st.story.result=="" and not st.story.holding,"鼠标滑出原键取消")
	touch(ctl,st,0,edge,true)
	touch(ctl,st,0,edge+Vector2(32.,0.),false)
	check(st.story.result=="" and not st.story.holding,"没有 drag 也能识别滑出")
	touch(ctl,st,0,edge,true)
	touch(ctl,st,0,edge+Vector2(3.,0.),false)
	check(st.story.result=="run" and is_equal_approx(st.story.pull,.72),"键边轻抖使用默认助跑")
	var star:=setup("star","choose",["biscuit","nobi"],["nobi","bobo"])
	var at:Vector2=star.hot.biscuit
	touch(ctl,star,0,at,true)
	touch_drag(ctl,star,0,at+Vector2(100.,0.))
	touch(ctl,star,1,star.hud.areas.bobo.get_center(),true)
	touch(ctl,star,1,at,false)
	touch(ctl,star,0,at,false)
	check(star.story.result=="" and is_zero_approx(star.story.slide),"第二指取消饼干预览并归位")
	mouse(ctl,star,star.hot.nobi,true)
	mouse(ctl,star,star.hot.nobi+Vector2(65.,18.),false)
	check(star.story.result=="push","拖动 Nobi 热点仍可推回饼干")
	# 无先行触摸的模拟鼠标也不可独自提交，真实鼠标随后立即可用。
	var book:=setup("book","listen",[],["leaf","bibi"])
	var leaf:Vector2=book.hud.areas.leaf.get_center()
	var fresh=Controls.new()
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.device=InputEvent.DEVICE_ID_EMULATION
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=leaf
		e.pressed=down
		fresh.command(book,e)
	check(book.story.result=="" and fresh.pointer==fresh.IDLE,"忽略独立到达的模拟鼠标")
	mouse(fresh,book,leaf,true)
	key(fresh,book,KEY_H)
	key(fresh,book,KEY_H)
	mouse(fresh,book,leaf,false)
	check(book.story.result=="" and not book.story.holding,"隐藏再显示不保留旧按下")
	click(fresh,book,leaf)
	check(book.story.result=="peek","恢复后首个鼠标点击有效")

func test_cancel_pause_and_hud()->void:
	# 多指取消
	var multi:=setup("midnight","ready",["nobi","bobo","cheek"],["bobo","nobi"])
	var cm=Controls.new()
	var p:Vector2=multi.hot.nobi
	touch(cm,multi,1,p,true)
	touch_drag(cm,multi,1,p+Vector2(HEIGHT*.36,0.))
	check(multi.story.pull>.95,"First finger charges pull")
	touch(cm,multi,2,Vector2(40.,40.),true)
	check(cm.pointer==cm.IDLE and not multi.story.holding and is_zero_approx(multi.story.pull),"Second finger cancels gesture")
	touch(cm,multi,1,p+Vector2(HEIGHT*.36,0.),false)
	touch(cm,multi,2,Vector2(40.,40.),false)
	check(multi.story.phase=="ready" and multi.story.result=="","Multi-touch release never commits")
	# 失焦/暂停重置按住与拉力
	var paused:=setup("midnight","ready",["nobi","bobo","cheek"],["bobo","nobi"])
	var cp=Controls.new()
	mouse(cp,paused,paused.hot.nobi,true)
	motion(cp,paused,paused.hot.nobi+Vector2(HEIGHT*.38,0.),true)
	cm=cp
	cm.pause(paused,true)
	check(paused.paused and cm.pointer==cm.IDLE and not paused.story.holding and is_zero_approx(paused.story.pull),"Pause cancels active pull")
	check(paused.story.phase=="ready" and paused.story.result=="","Pause never substitutes a choice")
	mouse(cm,paused,paused.hot.nobi,false)
	check(paused.story.phase=="ready" and paused.story.result=="","Release after pause ignored")
	cm.pause(paused,false)
	mouse(cm,paused,paused.hot.bobo,true)
	mouse(cm,paused,paused.hot.bobo,false)
	check(paused.story.result=="hug","Resume accepts later active choice")
	# 鼠标丢失左键掩码也等同取消。
	var lost:=setup("midnight","ready",["nobi"],[])
	var cl=Controls.new()
	mouse(cl,lost,lost.hot.nobi,true)
	motion(cl,lost,lost.hot.nobi+Vector2(HEIGHT*.3,0.),true)
	motion(cl,lost,lost.hot.nobi+Vector2(HEIGHT*.3,0.),false)
	check(cl.pointer==cl.IDLE and is_zero_approx(lost.story.pull) and lost.story.result=="","Lost mouse button cancels drag")
	# 暂停、隐藏、留影、保存、返回与 Esc 保持原入口。
	var ui:=setup("book","listen",["leaf","bibi"],["leaf","bibi"])
	var cu=Controls.new()
	var redraws: int=ui.redraws
	key(cu,ui,KEY_H)
	check(ui.hud_hidden and ui.redraws==redraws+1,"H hides HUD")
	click(cu,ui,ui.hud.areas.leaf.get_center())
	check(ui.story.phase=="listen" and ui.story.result=="","Hidden HUD button cannot be clicked")
	key(cu,ui,KEY_H)
	check(not ui.hud_hidden,"H restores HUD")
	key(cu,ui,KEY_P)
	check(ui.captures==1 and ui.story.phase=="listen","P requests capture without choosing")
	key(cu,ui,KEY_S,{"ctrl":true})
	check(ui.saves==1,"Ctrl+S saves without choosing")
	key(cu,ui,KEY_3,{"echo":true})
	check(ui.story.result=="","Key echo ignored")
	ui.hud.areas["pause"]=Rect2(980.,20.,100.,44.)
	click(cu,ui,ui.hud.areas.pause.get_center())
	check(ui.freezes==[true] and ui.story.result=="","Pause button toggles pause without choosing")
	ui.hud.areas["return"]=Rect2(850.,20.,100.,44.)
	click(cu,ui,ui.hud.areas["return"].get_center())
	check(ui.leaves==1 and ui.story.result=="","Return button leaves without choosing")
	key(cu,ui,KEY_ESCAPE)
	check(ui.leaves==2,"Esc leaves")

func run()->void:
	test_buttons_hotspots_keys()
	test_drags_and_release()
	test_performance_ear()
	test_button_ownership()
	test_cancel_pause_and_hud()
	print("SNOW_EVE_CHOICE_CONTROLS checks=",checks," failures=",failures)
	quit(1 if failures>0 else 0)
