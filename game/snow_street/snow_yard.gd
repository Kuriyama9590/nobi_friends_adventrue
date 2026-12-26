extends RefCounted
## 《围巾借你一晚》。只在提交时记下造型和心愿，退出或切后台不写未完成的作品。
const Wishes=preload("res://snow_street/snow_wishes.gd")
const Ribbon=preload("res://snow_street/snow_ribbon.gd")
const Stage=preload("res://snow_street/yard_stage.gd")
const SCARVES:=["莓果红","松针绿","晴空蓝","葡萄紫"]
const FACES:=["眯眼笑","圆眼睛","眨个眼"]
const HATS:=["绒线帽","小鹿角","小橘子","小黄桶"]
const JOB:="去后院堆雪人"
const LANDING:=[Vector2(7.15,-5.56),Vector2(5.92,-5.66),Vector2(10.06,-5.80),Vector2(11.24,-5.58),Vector2(8.58,-4.58)]
enum Step { INVITE, BODY, HEAD, STACK, LIFT, DRESS, FINISH }
var g
var rules:=Wishes.new()
var stage:=Stage.new()
var layer:CanvasLayer
var paper:Ribbon
var active:=false
var walking:=false
var story:=false
var remake:=false
var phase:=Step.INVITE
var voice:=[]
var outfit:=[0,0,0]
var good:=0
var meter:=0.
var age:=0.
var result:=""
var target:={}
var last_flash:=""

func setup(game)->void:
	g=game

func _controls()->void:
	if layer:return
	layer=CanvasLayer.new()
	layer.name="SnowDay"
	layer.layer=g.ui.layer+2
	g.add_child(layer)
	paper=Ribbon.new()
	layer.add_child(paper)
	paper.setup(g.ui)
	paper.primary.pressed.connect(advance)
	paper.secondary.pressed.connect(alternate)
	paper.leave.pressed.connect(close)
	paper.scarf.pressed.connect(change.bind(0))
	paper.face.pressed.connect(change.bind(1))
	paper.hat.pressed.connect(change.bind(2))

func nearby()->bool:
	var a:Dictionary=g.sim.actor()
	return a.zone==3 and a.p.distance_to(Vector2(Stage.CENTER.x,Stage.CENTER.z))<2.5 and a.busy=="" and not g.sim.meeting and g.sim.story<=0. and not g.tale.guiding() and not g.sim.days.night.playing()

func label()->String:
	return "堆个雪人" if Wishes.current(g.sim).is_empty() else "陪雪人玩"

# 散场后由手帐发起。仍用正常的门、楼梯和队列，不把外出的伙伴直接搬到院子里。
func visit()->void:
	var s=g.sim
	if active or g.tale.guiding() or g.snapping:return
	if s.meeting or s.story>0. or s.days.night.active>=0 or g.tale.busy():
		g.ui.notice("等大家把手上的事忙完，再一起去后院吧。")
		return
	if g.art.table_zone>=0:g.art.leave_table()
	g.ui.show_page("")
	g.ui.expanded=false
	g.ui.sync_tray()
	if s.pace==0.:s.pace=1.
	if nearby() and s.people.all(func(a):return a.zone==3):
		begin(false)
		return
	for i in 5:
		s.queue(i,3,LANDING[i],JOB)
	walking=true
	s.say("在后院的长椅旁碰头吧，我去把围巾拿来。")

func travel()->void:
	if not walking:return
	if g.tale.guiding() or g.sim.people.any(func(a):return not a.tasks.is_empty() and a.tasks[0].label!=JOB):
		walking=false
		return
	if g.tale.busy() or g.ui.page!="" or g.sim.pace==0. or g.snapping:return
	walking=false
	if g.sim.people.all(func(a):return a.zone==3) and nearby():begin(false)

func begin(in_story:bool)->void:
	if active or g.snapping or g.sim.actor().zone!=3:return
	if in_story and (g.tale.action!="bath" or not g.tale.guiding()):return
	if g.tale.busy():
		g.ui.notice("等大家都到齐吧。")
		return
	walking=false
	story=in_story
	active=true
	remake=false
	g.interrupt_moment()
	g.clear_gesture()
	g.held.clear()
	g.navigating=false
	g.chatter.silence()
	g.ui.hide()
	g.tale.stage.clear()
	_controls()
	layer.show()
	var old:=Wishes.current(g.sim)
	outfit=[0,0,0] if old.is_empty() else old.duplicate()
	target=Wishes.wish(g.sim) if g.sim.days.purse.unlocked and not story else {}
	good=0
	result=""
	last_flash=""
	stage.start(g)
	_phase(Step.INVITE)
	frame(0.)

func _phase(to:Step)->void:
	phase=to
	age=0.
	meter=0.
	_render()

func _wish()->String:
	if target.is_empty() or remake:return ""
	var items:=PackedStringArray()
	if target.scarf>=0:items.append(SCARVES[target.scarf]+"围巾")
	if target.face>=0:items.append(FACES[target.face])
	if target.hat>=0:items.append(HATS[target.hat])
	return g.sim.HEROES[target.who]+" 想看"+"和".join(items)+"   ·   重新堆好可得 3 枚"

func _render()->void:
	var d:={"leave":"先回去","color":Color(Stage.Friend.SCARF_COLS[outfit[0]]),"good":good}
	var line:=""
	var who:=-1
	var soft:bool=g.ui.motion_off
	match phase:
		Step.INVITE:
			d.title="围巾借你一晚" if story else "后院下雪啦"
			var again:=not Wishes.current(g.sim).is_empty()
			who=4
			line="院子里的雪还厚着呢！咱们堆个大雪人，凑成六个好不好？"
			if again:line="要给它换身衣服，还是咱们从头再堆一个？"
			d.primary="重新堆一个" if again else "一起滚雪球"
			if again:d.secondary="只换装扮"
			d.wish=_wish()
		Step.BODY,Step.HEAD:
			var first:=phase==Step.BODY
			d.title="先滚一个大雪球" if first else "再滚一个小雪球"
			who=1 if first else 3
			line="Nobi，差不多啦，再滚两圈就比你还高了。" if first else "轻一点呀，这个是脑袋！"
			d.wish="指针进金色那一段时按下去，两颗都中能多得一枚。" if not target.is_empty() else "指针到金色那一段时按下去。没赶上也能堆好。"
			d.primary="接住大雪球" if first else "接住小雪球"
			if not soft:d.meter=meter
			else:d.wish="慢慢推，等你准备好了再按就行。"
		Step.STACK:
			d.title="一、二、三！"
			who=2
			line="Nobi，你扶住下面，我把这颗推上去！"
			d.primary="把脑袋放上去"
		Step.LIFT:
			d.title="嘿，接住啦！"
		Step.DRESS:
			d.title="给新朋友挑一身"
			who=0 if story else 2
			line="鼻子我带了。就咬了一小口，缺的那头藏进去吧。" if story else "试试这条围巾吧，我来帮它把结系好。"
			d.primary="就这样啦"
			d.scarf=SCARVES[outfit[0]]
			d.face=FACES[outfit[1]]
			d.hat=HATS[outfit[2]]
			d.wish=_wish()
			if d.wish=="":d.wish="选围巾、表情和帽子，喜欢哪一套就留下来。"
		Step.FINISH:
			d.title="我们有六个啦"
			who=4 if story else 2
			line="你要是看见圣诞老人，明早悄悄告诉我，好不好？" if story else "靠近一点，帽子上的雪还没掉呢。"
			d.primary="一起去泡温泉" if story else "回院子里"
			d.secondary="拍张合影"
			d.leave=""
			d.wish=last_flash if last_flash!="" else result
	voice=[who,line] if who>=0 else []
	if who>=0:d.hint=g.sim.HEROES[who]+"　"+line
	paper.paint(d)

func _start(only_dress:bool)->void:
	remake=only_dress
	rules.begin(g.sim,story and not remake,remake)
	_phase(Step.DRESS if remake else Step.BODY)

func change(slot:int)->void:
	if not active or phase!=Step.DRESS or slot<0 or slot>2:return
	var sizes:=[4,3,Wishes.hats(g.sim)]
	outfit[slot]=(outfit[slot]+1)%sizes[slot]
	stage.snowman.dress(outfit[0],outfit[1],outfit[2])
	_render()

func advance()->void:
	if not active or g.snapping:return
	match phase:
		Step.INVITE:_start(false)
		Step.BODY,Step.HEAD:
			var score:=clampf(1.-absf(meter-Ribbon.METER_CENTER)*.25/Ribbon.METER_HALF,0.,1.)
			if g.ui.motion_off:score=1.
			if not rules.roll(score):
				close()
				g.ui.notice("雪球没滚起来，回去看看吧。")
				return
			if score>=.75:good+=1
			if g.eve.audio:g.tale.sleigh.bells.play("chink")
			_phase(Step.HEAD if phase==Step.BODY else Step.STACK)
		Step.STACK:
			if not rules.stack():return
			_phase(Step.DRESS if g.ui.motion_off else Step.LIFT)
		Step.DRESS:
			var reply:=rules.commit(g.sim,outfit[0],outfit[1],outfit[2])
			if not reply.ok:
				close()
				g.ui.notice("没能记下这次的样子，原来的雪人还在。")
				return
			result="围巾戴好啦，明天早上再来看你。" if story else "围巾和帽子都留在这里了。"
			if not target.is_empty() and not remake:
				if reply.matched:
					result="心愿达成，收下 %d 枚萝卜币。"%reply.coins
					if reply.unlocked>=0:result+="  下次能戴"+HATS[reply.unlocked]+"了！"
				else:result="先留下这个样子吧，下次再来试试朋友的心愿。"
			g.autosave.flush(g)
			_phase(Step.FINISH)
		Step.FINISH:
			var forward:=story
			close()
			if forward and g.tale.action=="bath":g.tale.choose()

func alternate()->void:
	if not active or g.snapping:return
	if phase==Step.INVITE and not Wishes.current(g.sim).is_empty():
		_start(true)
	elif phase==Step.FINISH:
		layer.hide()
		var n:int=g.sim.days.photos.size()
		var latest:Variant=g.sim.days.photos[0] if n else null
		await g.take_photo()
		if not active:return
		layer.show()
		var captured:bool=g.sim.days.photos.size()>n or (n>0 and g.sim.days.photos[0]!=latest)
		if captured:g.autosave.flush(g)
		last_flash="合影收进手帐啦。" if captured else "没拍好，再试一张吧。"
		_render()

func keypress(e:InputEventKey)->void:
	if not e.pressed or e.echo:return
	match e.keycode:
		KEY_SPACE,KEY_1,KEY_ENTER,KEY_KP_ENTER,KEY_F:advance()
		KEY_2,KEY_P:alternate()
		KEY_ESCAPE:close()
		KEY_Q,KEY_LEFT:change(0)
		KEY_W,KEY_UP:change(1)
		KEY_E,KEY_RIGHT:change(2)

func close()->void:
	if not active or g.snapping:return
	rules.cancel()
	active=false
	voice=[]
	layer.hide()
	g.chatter.silence()
	g.ui.show()
	g.clear_gesture()
	g.held.clear()
	g.camera.v_offset=0.
	g.tracked=Vector3.INF
	g.last_zone=-1
	stage.display(g,true)
	if story and g.tale.action=="bath" and Wishes.memory(g.sim)>=0:g.tale.read()
	g._update_view()
	g.ui.render()

func frame(dt:float)->void:
	if not active:return
	age+=dt
	var body:=1.
	var head:=1.
	var stack:=0.
	var dressed:=false
	match phase:
		Step.INVITE:
			dressed=not Wishes.current(g.sim).is_empty()
			stack=1. if dressed else 0.
			if not dressed:
				body=.16
				head=-1.
		Step.BODY,Step.HEAD:
			meter=Ribbon.METER_CENTER if g.ui.motion_off else pingpong(age*.78,1.)
			var growth:=1. if g.ui.motion_off else smoothstep(0.,1.07,age)
			if phase==Step.BODY:
				body=.16+.84*growth
				head=-1.
			else:head=growth
			if not g.ui.motion_off:paper.update_meter(meter)
		Step.LIFT:
			stack=minf(1.,age/.95)
			if stack>=1.:
				_phase(Step.DRESS)
				dressed=true
		Step.DRESS,Step.FINISH:
			stack=1.
			dressed=true
	stage.frame(g,dt,body,head,stack,outfit if dressed else [],phase==Step.FINISH)
