extends RefCounted
## 《围巾借你一晚》。只在提交时记下造型和心愿，退出或切后台不写未完成的作品。
const Wishes=preload("res://snow_street/snow_wishes.gd")
const Ribbon=preload("res://snow_street/snow_ribbon.gd")
const Stage=preload("res://snow_street/yard_stage.gd")
const Front=preload("res://snow_street/front_yard.gd")
const Routes=preload("res://snow_street/tale_routes.gd")
const SCARVES:=Wishes.SCARVES
const FACES:=["眯眼笑","圆眼睛","眨个眼"]
const HATS:=["绒线帽","小鹿角","小橘子","小黄桶"]
const JOB:="去前院堆雪人"
const LANDING:=Front.LANDING
enum Step { INVITE, BODY, HEAD, STACK, LIFT, LEFT_BRANCH, RIGHT_BRANCH, EYES, NOSE, STONES, SCARF, DRESS, FINISH }
enum Gesture { NONE, PUSH, ROLL, STACK, PLACE, BUTTON }
const PLACING:={
	Step.LEFT_BRANCH:Step.RIGHT_BRANCH,Step.RIGHT_BRANCH:Step.EYES,Step.EYES:Step.NOSE,
	Step.NOSE:Step.STONES,Step.STONES:Step.SCARF,Step.SCARF:Step.DRESS
}
const TRY_DELAY:=.12
const NO_POINTER:=-3
const MOUSE:=-2
const HOLD_DELAY:=.22
const TAP_SIZE:=[.12,.14]
const PUSH_RATE:=[.31,.37]
const DRAG_SPAN:=[.53,.42]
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
var _shown_lines:={}
var _visit_id:=0
var outfit:=[0,1,-1]
var good:=0
var meter:=0.
var age:=0.
var result:=""
var target:={}
var last_flash:=""
var _sizes:Array[float]=[0.,0.]
var _gesture:=Gesture.NONE
var _pointer:=NO_POINTER
var _key:=0
var _touches:Dictionary={}
var _mouse_after:=0
var _button:Button
var _hold:=0.
var _down:=Vector2.ZERO
var _last:=Vector2.ZERO
var _dragged:=false
var _lift:=0.
var _lift_from:=0.
var _drop:=Vector2.ZERO
var _base:=Vector2.ZERO
var _reach:=0.
var _mark:=Vector2.INF
var _radius:=0.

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
	paper.extra.pressed.connect(back)
	paper.input_lost.connect(cancel_input)
	g.get_window().focus_exited.connect(cancel_input)
	g.get_window().mouse_exited.connect(_mouse_left)
	paper.leave.pressed.connect(close)
	paper.scarf.pressed.connect(change.bind(0))
	paper.face.pressed.connect(change.bind(1))
	paper.hat.pressed.connect(change.bind(2))

func nearby()->bool:
	var a:Dictionary=g.sim.actor()
	return a.zone==0 and Front.allows(a.p) and a.p.distance_to(Front.CENTER)<2.5 and a.busy=="" and not g.sim.meeting and g.sim.story<=0. and not g.tale.guiding() and not g.sim.days.night.playing()

func label()->String:
	return "堆个雪人" if Wishes.current(g.sim).is_empty() else "陪雪人玩"

# 散场后由手帐发起。仍用正常的门、楼梯和队列，不把外出的伙伴直接搬到院子里。
func visit()->void:
	var s=g.sim
	if active or walking or g.tale.guiding() or g.snapping:return
	var arrived:=Routes.arrived(s,"front_yard")
	if not arrived and not s.room_for_tasks(range(5)):
		g.ui.notice(s.message)
		return
	if s.meeting or s.story>0. or s.days.night.active>=0 or g.tale.busy():
		g.ui.notice("等大家把手上的事忙完，再一起去前院吧。")
		return
	g.mobile_budget.note("yard.visit zone=%d"%s.actor().zone)
	if g.art.table_zone>=0:g.art.leave_table()
	g.ui.show_page("")
	g.ui.expanded=false
	g.ui.sync_tray()
	if arrived:
		begin(false)
		return
	# 只在需要全员赶路时启动时钟。人已到齐，照常保留玩家的暂停状态。
	if s.pace==0.:s.pace=1.
	s.manual=false
	s.history.clear()
	for i in 5:
		s.queue(i,0,LANDING[i],JOB)
	walking=true
	s.say("在前院的雪堆旁碰头吧，我去把围巾拿来。")

func loaded()->void:
	if active:interrupt()
	stage.display(g,true)
	walking=false
	if g.tale.guiding():return
	# 旧档在赶路时只存了普通任务。只改原雪人邀约，保留其他待办和当前落点。
	for i in 5:
		var a:Dictionary=g.sim.people[i]
		for job in a.tasks:
			if job.label=="去后院堆雪人" and job.z==3 and job.kind=="":
				job.label=JOB
				job.z=0
				job.goal=LANDING[i]
			if _invitation(job,i):walking=true

func _invitation(job:Dictionary,i:int)->bool:
	return job.label==JOB and job.kind=="" and job.z==0 and job.goal==LANDING[i]

# 某一队改道或撤单后，只撤回这次邀约。保留新去处和排在后面的委托。
func _cancel_walk()->void:
	walking=false
	for i in 5:
		var a:Dictionary=g.sim.people[i]
		if a.tasks.is_empty():continue
		var rest:Array=a.tasks.filter(func(job):return not _invitation(job,i))
		if rest.size()==a.tasks.size():continue
		if _invitation(a.tasks[0],i):g.sim.clear(i)
		a.tasks=rest
	if not g.tale.guiding():g.ui.notice("这次先不集合了。想堆雪人时，再约大家去前院吧。")

func travel()->void:
	if not walking:return
	var s=g.sim
	if g.tale.guiding() or s.meeting or s.story>0. or s.days.night.active>=0:
		_cancel_walk()
		return
	for i in 5:
		var a:Dictionary=s.people[i]
		if a.tasks.is_empty() and a.zone==0 and a.p.distance_to(LANDING[i])<=.17:
			# 分队相隔很远时，先到的伙伴留在雪堆旁等，不自行接走日常。
			if a.auto:a.next_idle=maxf(a.next_idle,s.time+1.)
		elif a.tasks.size()!=1 or not _invitation(a.tasks[0],i):
			_cancel_walk()
			return
	if g.tale.busy() or g.ui.page!="" or g.ui.expanded or s.pace==0. or g.snapping:return
	walking=false
	if Routes.arrived(s,"front_yard"):begin(false)

func begin(in_story:bool)->void:
	if active or g.snapping or g.sim.actor().zone!=0:return
	if in_story and (g.tale.action!="bath" or not g.tale.guiding()):return
	if g.tale.busy() or not Routes.arrived(g.sim,"front_yard"):
		g.ui.notice("等大家都到齐吧。")
		return
	walking=false
	story=in_story
	_visit_id+=1
	g.mobile_budget.note("yard.arrived story=%d"%int(story))
	_shown_lines.clear()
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
	g.mobile_budget.note("yard.controls")
	layer.show()
	var old:=Wishes.current(g.sim)
	outfit=[0,1,-1] if old.is_empty() else old.duplicate()
	target={} if story else Wishes.available_wish(g.sim)
	good=0
	result=""
	last_flash=""
	cancel_input()
	_sizes.fill(0.)
	g.mobile_budget.note("yard.stage.begin")
	stage.start(g)
	_phase(Step.INVITE)
	frame(0.)
	g.mobile_budget.note("yard.stage.ready")

func _phase(to:Step)->void:
	_release()
	phase=to
	age=0.
	meter=_sizes[0 if to==Step.BODY else 1] if to in [Step.BODY,Step.HEAD] else 0.
	_mark=Vector2.INF
	paper.guide()
	_render()

func _wish()->String:
	if remake:return "只换装扮，心愿和日记都不变。"
	if target.is_empty():return ""
	var items:=PackedStringArray()
	if target.scarf>=0:items.append(SCARVES[target.scarf]+"围巾")
	if target.face>=0:items.append(FACES[target.face])
	if target.hat>=0:items.append(HATS[target.hat])
	var want:String=g.sim.HEROES[target.who]+" 想看"+"和".join(items)
	if phase==Step.INVITE:return want+" · 堆成这样得 %d 枚"%Wishes.BASE_REWARD
	var coins:=rules.reward_for(target,outfit)
	if coins==0:return want+" · 这身还没配上"
	if not Wishes.Purse.can_credit(g.sim.days.purse.coins,coins):
		return "钱包放不下 %d 枚，还没保存。可换装再试。"%coins
	return want+" · 配上啦！可得 %d 枚"%coins

func _render()->void:
	var d:={"leave":"先回去","color":Color(Stage.Friend.SCARF_COLS[outfit[0]]),"good":good}
	var line:=""
	var who:=-1
	var phone:bool=g.ui.phone
	if phase not in [Step.INVITE,Step.FINISH] and not remake:
		d.extra="上一步" if phone else "Z  上一步"
	match phase:
		Step.INVITE:
			d.title="围巾借你一晚" if story else "前院下雪啦"
			var again:=not Wishes.current(g.sim).is_empty()
			who=4
			line="咱们的脚印刚好有五排。要不要给第六个朋友留个位置？" if story else "前院的雪还厚着呢！咱们堆个大雪人，凑成六个好不好？"
			if again:line="要给它换身衣服，还是咱们从头再堆一个？"
			d.primary="重新堆一个" if again else "一起滚雪球"
			if again:d.secondary="只换装扮"
			d.wish=_wish()
		Step.BODY,Step.HEAD:
			var first:=phase==Step.BODY
			d.title="先滚一个大雪球" if first else "再滚一个小雪球"
			if not first and good>0:d.title="大球正好！再滚个小的"
			who=1 if first else 3
			line="拖着雪团滚，或者按住推。松手就停。" if first else "轻一点呀，这个是脑袋！"
			d.wish="过绿线可拍实，金色区松手得好球。"
			if not target.is_empty():d.wish="绿线可拍实，金色松手。两颗好球多 1 枚。"
			if meter>=Ribbon.GOLD_AT:d.wish="刚刚好！松手或点「拍实」。"
			elif meter>=Ribbon.PACK_AT:d.wish="够大了。再推一点就到金色区。"
			d.primary="按住推" if phone else "空格  推一把"
			d.secondary="拍实" if phone else "2  拍实"
			d.meter=meter
		Step.STACK:
			d.title="两颗好球！" if good==2 else "一、二、三！"
			if good==1:d.title="有一颗好球！"
			who=2
			line="Nobi，你扶住下面，我把这颗推上去！"
			d.wish="把小雪球拖到大雪球上。"
			d.primary="放上去" if phone else "空格  放上去"
		Step.LIFT:
			d.title="嘿，接住啦！"
		Step.LEFT_BRANCH,Step.RIGHT_BRANCH:
			var left:=phase==Step.LEFT_BRANCH
			d.title="给它两只树枝手" if left else "左手插好了"
			who=4 if left else 1
			line="这根有个小叉，像不像在招手？" if left else "这边我扶着，你来插另一根吧。"
			d.primary="插左树枝" if left else "插右树枝"
		Step.EYES:
			d.title="两只手都齐啦"
			who=2
			line="两颗圆石子当眼睛，再摆个笑脸。"
			d.primary="嵌石子"
		Step.NOSE:
			d.title="它在看我们呢"
			who=0
			line="鼻子我带了。就咬了一小口，缺的那头藏进去吧。"
			d.primary="插胡萝卜"
		Step.STONES:
			d.title="鼻子也有啦"
			who=3
			line="还有几颗小石子，给它当扣子吧！"
			d.primary="按上石扣"
		Step.SCARF:
			d.title="最后围一条围巾"
			who=2
			line="结打在旁边，别挡住它的扣子。"
			d.primary="系上围巾"
		Step.DRESS:
			d.title="给新朋友挑一身"
			who=3
			line="试试别的表情吧。不戴帽子也好看！"
			d.primary="就这样啦"
			d.scarf=("" if phone else "Q  ")+SCARVES[outfit[0]]
			d.face=("" if phone else "W  ")+FACES[outfit[1]]
			d.hat=("" if phone else "E  ")+("不戴帽子" if outfit[2]<0 else HATS[outfit[2]])
			d.wish=_wish()
			if d.wish=="":d.wish="挑好再留下，先回去会保留原作。"
		Step.FINISH:
			d.title="换好装扮啦" if remake else "我们有六个啦"
			who=4 if story else 2
			if story:line="你要是看见圣诞老人，明早悄悄告诉我，好不好？"
			elif remake:line="手工台的印章也换装啦。要拍张新合影吗？"
			else:line="日记里记下这身打扮啦。要再拍张合影吗？"
			d.primary="一起去泡温泉" if story else "回院子里"
			d.secondary="拍张合影"
			d.leave=""
			d.wish=last_flash if last_flash!="" else result
	if PLACING.has(phase):
		d.wish="按住金圈试一试，移开就收回。" if phone else "按住金圈试摆，松开放好。也能按空格。"
	voice=[who,line] if who>=0 else []
	if who>=0:d.hint=g.sim.HEROES[who]+"　"+line
	paper.paint(d)
	# 「上一步」和试换装扮都留在本轮。离开再进即使只听了邀请，也算新的一次。
	if who>=0 and not g.snapping and paper.is_visible_in_tree() and _shown_lines.get(phase)!=voice:
		g.sim.remember_line("围巾借你一晚" if story else "前院下雪啦",g.sim.HEROES[who],line,_shown_lines.is_empty())
		_shown_lines[phase]=voice

func _start(only_dress:bool)->void:
	remake=only_dress
	rules.begin(g.sim,story and not remake,remake)
	outfit=Wishes.current(g.sim).duplicate() if remake else [0,1,-1]
	_sizes.fill(0.)
	good=0
	_phase(Step.DRESS if remake else Step.BODY)

func change(slot:int)->void:
	if not active or g.snapping or phase!=Step.DRESS or slot<0 or slot>2:return
	if slot==2:
		outfit[2]=(outfit[2]+2)%(Wishes.hats(g.sim)+1)-1
	else:
		outfit[slot]=(outfit[slot]+1)%(SCARVES.size() if slot==0 else FACES.size())
	_render()

func _ball()->int:
	return 0 if phase==Step.BODY else 1

func _grow(amount:float)->void:
	if phase not in [Step.BODY,Step.HEAD] or amount<=0. or meter>=1.:return
	var old:=meter
	if old==0.:g.mobile_budget.note("yard.push ball=%d"%_ball())
	meter=minf(1.,meter+amount)
	_sizes[_ball()]=meter
	if (old<Ribbon.PACK_AT and meter>=Ribbon.PACK_AT) or (old<Ribbon.GOLD_AT and meter>=Ribbon.GOLD_AT):
		_render()
	else:paper.update_meter(meter)

func _pack()->void:
	if phase not in [Step.BODY,Step.HEAD] or meter<Ribbon.PACK_AT:return
	if not rules.roll(1. if meter>=Ribbon.GOLD_AT else .5):
		close()
		g.ui.notice("没能记下这颗雪球，原来的雪人还在。")
		return
	good=rules.good_count()
	if g.eve.audio:g.tale.sleigh.bells.play("chink")
	_phase(Step.HEAD if phase==Step.BODY else Step.STACK)

func _stack(start_at:float)->void:
	if phase!=Step.STACK or not rules.stack():return
	_lift_from=start_at
	_phase(Step.LEFT_BRANCH if g.ui.motion_off else Step.LIFT)

func back()->void:
	if not active or g.snapping or remake:return
	match phase:
		Step.BODY:
			rules.cancel()
			var old:=Wishes.current(g.sim)
			outfit=[0,1,-1] if old.is_empty() else old.duplicate()
			_phase(Step.INVITE)
		Step.HEAD,Step.STACK:
			if not rules.undo_step():return
			good=rules.good_count()
			if phase==Step.HEAD:_sizes[1]=0.
			_phase(Step.BODY if phase==Step.HEAD else Step.HEAD)
		Step.LIFT,Step.LEFT_BRANCH:
			if rules.undo_step():_phase(Step.STACK)
		Step.RIGHT_BRANCH:_phase(Step.LEFT_BRANCH)
		Step.EYES:_phase(Step.RIGHT_BRANCH)
		Step.NOSE:_phase(Step.EYES)
		Step.STONES:_phase(Step.NOSE)
		Step.SCARF:_phase(Step.STONES)
		Step.DRESS:_phase(Step.SCARF)

func advance()->void:
	if not active or g.snapping:return
	if PLACING.has(phase):
		_phase(PLACING[phase])
		return
	match phase:
		Step.INVITE:_start(false)
		Step.BODY,Step.HEAD:
			_grow(TAP_SIZE[_ball()])
			if meter>=Ribbon.GOLD_AT:_pack()
		Step.STACK:_stack(0.)
		Step.DRESS:
			var bare:bool=outfit[2]==-1
			var reply:=rules.commit(g.sim,outfit[0],outfit[1],0 if bare else outfit[2],bare)
			if not reply.ok:
				if rules.wallet_full:
					_render()
					return
				close()
				g.ui.notice("没能记下这次的样子，原来的雪人还在。")
				return
			result="围巾戴好啦，明天早上再来看你。" if story else "就留这个样子，下次再来看你。"
			if remake:result="只换了装扮，心愿和日记都没变。"
			elif reply.coins>0:
				result="心愿达成，收下 %d 枚萝卜币。"%reply.coins
				if reply.unlocked>=0:result+="下次能戴"+HATS[reply.unlocked]+"了！"
			elif not target.is_empty():
				result="先留下这个样子吧，心愿留到下次。"
			if not remake:
				g.sim.days.diary.record(g.sim,"玩雪",[0,1,2,3,4],_diary_line())
			g.autosave.flush(g)
			_phase(Step.FINISH)
		Step.FINISH:
			var forward:=story
			close()
			if forward and g.tale.action=="bath":g.tale.choose()

func _diary_line()->String:
	return Wishes.diary_line(outfit)

func alternate()->void:
	if not active or g.snapping:return
	if phase in [Step.BODY,Step.HEAD]:
		_pack()
	elif phase==Step.INVITE and not Wishes.current(g.sim).is_empty():
		_start(true)
	elif phase==Step.FINISH:
		# 连点拍照也先落到合影机位，避免记录叠球中的动作。
		frame(0.)
		layer.hide()
		var n:int=g.sim.days.photos.size()
		var latest:Variant=g.sim.days.photos[0] if n else null
		var session:=_visit_id
		var notice_before:Array=[g.ui.notice_until,g.ui.notice_text]
		await g.take_photo()
		if not active or session!=_visit_id:return
		layer.show()
		var captured:bool=g.sim.days.photos.size()>n or (n>0 and not g.sim.days.photos.is_empty() and g.sim.days.photos[0]!=latest)
		if captured:g.autosave.flush(g)
		last_flash="合影收进手帐啦。" if captured else "没拍好，再试一张吧。"
		if not captured and [g.ui.notice_until,g.ui.notice_text]!=notice_before:last_flash=g.ui.notice_text
		_render()

func _release()->void:
	_gesture=Gesture.NONE
	_pointer=NO_POINTER
	_key=0
	_button=null
	_hold=0.
	_lift=0.
	_dragged=false
	if paper:paper.held(null)

func cancel_input()->void:
	_touches.clear()
	_release()

func _mouse_left()->void:
	if _pointer==MOUSE:_release()

func _push()->void:
	_gesture=Gesture.PUSH
	_hold=0.
	paper.held(paper.primary)
	_grow(TAP_SIZE[_ball()])

func keypress(e:InputEventKey)->void:
	if not active or e.echo or g.snapping:return
	if not e.pressed:
		if _key!=0 and _key==e.keycode:
			_release()
			if meter>=Ribbon.GOLD_AT:_pack()
		return
	if e.keycode==KEY_ESCAPE:
		close()
		return
	if _pointer!=NO_POINTER or _key!=0 or not _touches.is_empty():return
	match e.keycode:
		KEY_SPACE,KEY_1,KEY_ENTER,KEY_KP_ENTER,KEY_F:
			if phase in [Step.BODY,Step.HEAD]:
				_key=e.keycode
				_push()
			else:advance()
		KEY_2:alternate()
		KEY_P:
			if phase==Step.FINISH:alternate()
		KEY_BACKSPACE,KEY_Z:back()
		KEY_Q,KEY_LEFT:change(0)
		KEY_W,KEY_UP:change(1)
		KEY_E,KEY_RIGHT:change(2)

# 由生活层一次性接走鼠标和触点。按下时锁定目标，松开时先释放，再让该步响应一次。
func command(e:InputEvent)->void:
	if not active or g.snapping or e.device==InputEvent.DEVICE_ID_EMULATION:return
	if e is InputEventKey:
		keypress(e)
	elif e is InputEventScreenTouch:
		_mouse_after=Time.get_ticks_msec()+350
		if e.canceled or not e.pressed:
			_touches.erase(e.index)
			if e.index==_pointer:
				if e.canceled:_release()
				else:_up(e.position)
		elif not _touches.has(e.index):
			_touches[e.index]=true
			if _touches.size()==1:_down_at(e.index,e.position)
	elif e is InputEventScreenDrag:
		if e.index==_pointer:_move(e.position)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			if _touches.is_empty() and Time.get_ticks_msec()>=_mouse_after:_down_at(MOUSE,e.position)
		elif _pointer==MOUSE:
			if e.canceled:_release()
			else:_up(e.position)
	elif e is InputEventMouseMotion and _pointer==MOUSE:
		if e.button_mask&MOUSE_BUTTON_MASK_LEFT:_move(e.position)
		else:_release()

func _down_at(id:int,at:Vector2)->void:
	if _pointer!=NO_POINTER or _key!=0:return
	_pointer=id
	_down=at
	_last=at
	_button=paper.button_at(at)
	if _button:
		paper.held(_button)
		if _button==paper.primary and phase in [Step.BODY,Step.HEAD]:_push()
		else:_gesture=Gesture.BUTTON
		return
	if not _mark.is_finite() or at.distance_to(_mark)>maxf(36.,_radius+12.):return
	match phase:
		Step.BODY,Step.HEAD:_gesture=Gesture.ROLL
		Step.STACK:_gesture=Gesture.STACK
		Step.LEFT_BRANCH,Step.RIGHT_BRANCH,Step.EYES,Step.NOSE,Step.STONES,Step.SCARF:_gesture=Gesture.PLACE

func _move(at:Vector2)->void:
	if _gesture==Gesture.PLACE:
		_last=at
		return
	if _gesture==Gesture.BUTTON or _gesture==Gesture.PUSH:
		_last=at
		var inside:=paper.button_at(at)==_button
		paper.held(_button if inside else null)
		if _gesture==Gesture.PUSH and not inside:_release()
		return
	if not _dragged and at.distance_to(_down)<6.:return
	_dragged=true
	if _gesture==Gesture.ROLL:
		var travel:float=maxf(160.,g.get_viewport().get_visible_rect().size.y*DRAG_SPAN[_ball()])
		_grow(_last.distance_to(at)/travel)
	elif _gesture==Gesture.STACK:
		var path:=_drop-_down
		_lift=.76*clampf((at-_down).dot(path)/maxf(1.,path.length_squared()),0.,1.)
	_last=at

func _up(at:Vector2)->void:
	if _gesture in [Gesture.ROLL,Gesture.STACK]:_move(at)
	var action:=_gesture
	var hit:=_button
	var moved:=_dragged
	var lifted:=_lift
	_release()
	match action:
		Gesture.BUTTON:
			if hit and paper.button_at(at)==hit:hit.pressed.emit()
		Gesture.PUSH,Gesture.ROLL:
			if action==Gesture.PUSH and paper.button_at(at)!=hit:return
			if action==Gesture.ROLL and not moved:_grow(TAP_SIZE[_ball()])
			if meter>=Ribbon.GOLD_AT:_pack()
		Gesture.STACK:
			var nearest:=Geometry2D.get_closest_point_to_segment(at,_base,_drop)
			if moved and at.distance_to(nearest)<=_reach:_stack(lifted)
		Gesture.PLACE:
			if at.distance_to(_mark)<=maxf(36.,_radius+12.):advance()

func interrupt()->void:
	if not active:return
	g.mobile_budget.note("yard.leave")
	cancel_input()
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
	g.tale.stage.release_visitors()

func close()->void:
	if not active or g.snapping:return
	interrupt()
	if story and g.tale.action=="bath" and Wishes.memory(g.sim)>=0:g.tale.read()
	g._update_view()
	g.ui.render()

# 在原来的圆圈或动作键上试摆。试看的只是同一份零件的可见性，游戏还停在当前一步。
func _try_piece(dt:float)->bool:
	if not PLACING.has(phase):return false
	if _gesture==Gesture.PLACE:
		if _last.distance_to(_mark)>maxf(36.,_radius+12.):return false
	elif _gesture==Gesture.BUTTON and _button==paper.primary:
		if paper.button_at(_last)!=_button:return false
	else:return false
	_hold+=dt
	return _hold>=TRY_DELAY

func _wear(step:int)->Array:
	match step:
		Step.RIGHT_BRANCH:return [-1,-1,-1,1,false,false]
		Step.EYES:return [-1,-1,-1,3,false,false]
		Step.NOSE:return [-1,outfit[1],-1,3,false,false]
		Step.STONES:return [-1,outfit[1],-1,3,true,false]
		Step.SCARF:return [-1,outfit[1],-1,3,true,true]
		Step.DRESS,Step.FINISH:return outfit
	return []

func _anchor(parent:Node3D,path:NodePath,offset:Vector3)->Vector3:
	var part:=parent.get_node_or_null(path) as Node3D
	if part and part.global_position.distance_squared_to(parent.global_position)>.001:
		return part.global_position
	return parent.global_position+stage.snowman.global_basis*offset

func _project_ball(pivot:Node3D,size:float)->void:
	var cam:Camera3D=g.camera
	_mark=cam.unproject_position(pivot.global_position)
	var edge:=cam.unproject_position(pivot.global_position+cam.global_basis.x*size)
	_radius=maxf(21.,edge.distance_to(_mark)+5.)

func _guides(body:float,head:float)->void:
	var snow:=stage.snowman
	var cam:Camera3D=g.camera
	var scale_x:=snow.global_basis.x.length()
	var point:=Vector3.ZERO
	match phase:
		Step.BODY:
			_project_ball(snow.belly,.69*scale_x*(.31+.69*body))
		Step.HEAD,Step.STACK:
			_project_ball(snow.head,.56*scale_x*(.32+.68*head))
			if phase==Step.STACK:
				_base=cam.unproject_position(snow.belly.global_position)
				_drop=cam.unproject_position(snow.to_global(snow.head_rest.origin))
				_reach=maxf(42.,_radius*1.25)
				paper.guide(_mark,_radius,_drop)
				return
		Step.LEFT_BRANCH:
			point=_anchor(snow.belly,^"TwigLeft",Vector3(-.65,.14,.08))
		Step.RIGHT_BRANCH:
			point=_anchor(snow.belly,^"TwigRight",Vector3(.65,.14,.08))
		Step.EYES:
			point=snow.head.global_position+snow.global_basis*Vector3(0.,.12,.48)
		Step.NOSE:
			point=_anchor(snow.head,^"Carrot",Vector3(0.,0.,.54))
		Step.STONES:
			point=snow.belly.global_position+snow.global_basis*Vector3(0.,0.,.62)
		Step.SCARF:
			point=snow.belly.global_position+snow.global_basis*Vector3(0.,.45,.49)
		_:return
	if phase not in [Step.BODY,Step.HEAD]:
		_mark=cam.unproject_position(point)
		_radius=26. if g.ui.phone else 19.
	paper.guide(_mark,_radius)

func frame(dt:float)->void:
	if not active:return
	age+=dt
	if _gesture==Gesture.PUSH:
		var before:=maxf(0.,_hold-HOLD_DELAY)
		_hold+=dt
		_grow((maxf(0.,_hold-HOLD_DELAY)-before)*PUSH_RATE[_ball()])
	var body:=1.
	var head:=1.
	var stack:=0.
	if phase==Step.LIFT:
		stack=minf(1.,_lift_from+age/.95)
		if stack>=1.:_phase(Step.LEFT_BRANCH)
	var trying:=_try_piece(dt)
	var wear:=_wear(PLACING[phase] if trying else phase)
	match phase:
		Step.INVITE:
			wear=Wishes.current(g.sim)
			if wear.is_empty():
				body=0.
				head=-1.
			else:stack=1.
		Step.BODY,Step.HEAD:
			# 两个枢轴都从最小雪团起步。只用玩家实际推过的量驱动位移和滚转。
			var growth:=meter*(1.8-.8*meter)
			if phase==Step.BODY:
				body=growth
				head=-1.
			else:head=growth
		Step.STACK:stack=0. if g.ui.motion_off else _lift
		Step.LEFT_BRANCH,Step.RIGHT_BRANCH,Step.EYES,Step.NOSE,Step.STONES,Step.SCARF,Step.DRESS,Step.FINISH:
			stack=1.
	stage.frame(g,dt,body,head,stack,wear,phase==Step.FINISH)
	# 插入时挂点会随零件滑动，试摆期间锁住最初的触点，避免手没动目标却跑了。
	if trying:paper.guide()
	else:_guides(body,head)
