extends RefCounted
## 给 Yesbi 回一小段。示范与回答分开计，关掉后不留下计时器，不在回放或读档时补发奖励。
const Drum=preload("res://snow_street/drum_audio.gd")
const NAMES:=["锅沿","锅盖","小碗"]
const COLORS:=["176258","ac502f","24546a"]
const HIT:=[Vector3(-.25,.312,.14),Vector3(.447,.16,.116),Vector3(.84,.24,.07)]
const SIZE:=Vector2(1280.,800.)
var g
var active:=false
var layer:CanvasLayer
var root:Control
var dishes:Node3D
var panel:PanelContainer
var tip:Label
var _subtitle:=preload("res://snow_street/subtitle_flow.gd").new()
var marks:Label
var again:Button
var pads:Array[Button]=[]
var sounds:Array[AudioStreamPlayer]=[]
var pattern:Array[int]=[]
var rng:=RandomNumberGenerator.new()
var phase:=""
var turn:=0
var count:=0
var left:=0.
var last:=-1
var flash:=0.
var elapsed:=0.
var gain:=0
var was_visible:=true
var staff:Node3D
var glow:Node3D

func setup(app)->void:
	g=app
	rng.randomize()

func enter()->void:
	if active or not g.sim.days.purse.unlocked or g.sim.actor().zone!=1:return
	active=true
	was_visible=g.ui.visible
	g.held.clear()
	g.clear_gesture()
	g.interrupt_moment()
	g.pointing=false
	g.navigating=false
	g.ui.hide()
	g.tale.stage.clear()
	ui()
	props()
	elapsed=0.
	begin()
	frame(0.)

func leave()->void:
	if not active:return
	active=false
	sounds.clear()
	pads.clear()
	layer.hide()
	layer.queue_free()
	dishes.hide()
	dishes.queue_free()
	g.tale.stage.clear()
	g.art.supper.reset()
	g.art.supper.broth.show()
	g.art.supper.steam.show()
	g.held.clear()
	g.clear_gesture()
	g.ui.visible=was_visible
	g.camera.fov=48.
	g.tracked=Vector3.INF
	g._update_view()
	g.ui.render()

func begin()->void:
	turn=0
	gain=0
	last=-1
	flash=0.
	again.text="再听一遍   R"
	new_phrase()

func new_phrase()->void:
	pattern.clear()
	for i in 3+turn:
		var hit:=rng.randi_range(0,2)
		if i==1 or i>1 and hit==pattern[i-2]:hit=(pattern[i-1]+rng.randi_range(1,2))%3
		pattern.append(hit)
	replay(true)

func replay(introduce:=false)->void:
	if not active:return
	if phase=="done":
		phase=""
		begin()
		return
	phase="listen"
	count=0
	if introduce:
		left=2.78 if turn==0 else 2.04
		tip.text="Yesbi　等一下，锅盖也借我用用。听，这样就有三种声音啦。" if turn==0 else "Yesbi　这回我多敲一下，你可要听好啦。"
	else:
		left=.72
		tip.text="Yesbi　再听一遍哦。"
	refresh()

func keypress(e:InputEventKey)->void:
	if not e.pressed or e.echo:return
	match e.keycode:
		KEY_1,KEY_2,KEY_3:answer(e.keycode-KEY_1)
		KEY_R,KEY_SPACE:replay()
		KEY_ESCAPE:leave()

func answer(i:int)->void:
	if not active or phase!="answer" or i<0 or i>=3:return
	play(i)
	if pattern[count]!=i:
		phase="retry"
		tip.text="Yesbi　刚才这一下听着像小碗吧？我再敲一遍。" if i==2 else "Yesbi　等一下，我把刚才那段再敲慢一点。"
		left=2.32
		count=0
	elif count+1==pattern.size():
		count+=1
		if turn==2:
			phase="done"
			gain=g.sim.days.purse.kitchen_round()
			g.stats.play("厨房木勺")
			g.sim.days.wave+=1
			tip.text="Bobo　我就说怎么越敲越长。那我这碗还用不用拿着呀？"
			again.text="再来一局   R"
			left=3.3
			g.tale.sound("page")
		else:
			phase="next"
			tip.text="Nobi　刚才小碗那声我也听出来了！" if 2 in pattern else "Nobi　咦，这回我也会了！"
			left=1.96
	else:count+=1
	refresh()

func play(i:int)->void:
	last=i
	flash=.39
	if g.eve.audio:sounds[i].play()

func refresh()->void:
	var msg:="第 %d 段   /   3    "%(turn+1)
	if phase=="done":msg="学会啦    ·    萝卜币 +%d    ·    现在有 %d 枚"%[gain,g.sim.days.purse.coins]
	else:
		msg+=("轮到你了   " if phase=="answer" else "听一听   " if phase in ["listen","slow"] else "   ")
		msg+="●  ".repeat(count)+"○  ".repeat(pattern.size()-count)
	marks.text=msg

func frame(dt:float)->void:
	if not active:return
	_subtitle.tick(dt)
	elapsed+=dt
	left-=dt
	flash=maxf(0.,flash-dt)
	if left<=0.:
		match phase:
			"listen","slow":
				if count==pattern.size():
					count=0
					phase="answer"
					tip.text="照着刚才的顺序，点下面三样餐具。想再听，按「再听一遍」。"
				else:
					play(pattern[count])
					tip.text="Yesbi　"+NAMES[pattern[count]]+"！"
					count+=1
					left=.91 if phase=="slow" else .62
				refresh()
			"next":
				turn+=1
				new_phrase()
			"retry":
				phase="slow"
				count=0
				refresh()
			"done":
				tip.text="Nobi　拿着呗。冰箱里是不是还有昨天剩的星星饼干？"
				left=INF
	# 餐具名称和答题提示是节奏信号，必须与敲击同时出现。
	var chat:bool=phase in ["next","retry","done"] or (phase=="listen" and count==0)
	_subtitle.show_line(tip,tip.text,tip.text.get_slice("　",0) if chat else "",g.ui.motion_off or not chat,clampf(left*.66,.15,1.65))
	var view:Vector2=g.get_viewport().get_visible_rect().size
	var ratio:=minf(view.x/SIZE.x,view.y/SIZE.y)
	root.scale=Vector2.ONE*ratio
	root.position=(view-SIZE*ratio)*.5
	for i in 3:
		var lit:=i==last and flash>0.
		pads[i].text=("♪   " if lit else "")+str(i+1)+"    "+NAMES[i]
		pads[i].modulate=Color("ffdfa1") if lit else Color.WHITE
		pads[i].position.y=664. if lit and not g.ui.motion_off else 678.
		pads[i].disabled=phase!="answer"
	pose(dt)

func key(parent:Control,at:Vector2,size:Vector2,s:String,cb:Callable)->Button:
	var b:Button=g.ui.button(parent,s,cb,true,26 if g.ui.phone else 22)
	b.position=at
	b.size=size
	return b

func ui()->void:
	layer=CanvasLayer.new()
	g.add_child(layer)
	layer.layer=18
	root=Control.new()
	layer.add_child(root)
	root.size=SIZE
	panel=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",g.ui.style("fff1d9fa",22))
	root.add_child(panel)
	panel.position=Vector2(206,25)
	panel.size=Vector2(868,107)
	var box:=VBoxContainer.new()
	panel.add_child(box)
	marks=g.ui.label(box,"",25,"245444")
	marks.add_theme_font_override("font",g.ui.bold)
	marks.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tip=g.ui.label(box,"",25 if g.ui.phone else 22,"81432e")
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	key(root,Vector2(1085,33),Vector2(178,78),"放下勺子",leave)
	again=key(root,Vector2(18,33),Vector2(178,78),"再听一遍   R",replay)
	for i in 3:
		var b:=key(root,Vector2(221.+285.*i,678.),Vector2(265,86),NAMES[i],answer.bind(i))
		var style:StyleBoxFlat=g.ui.style(COLORS[i],24)
		b.add_theme_stylebox_override("normal",style)
		b.add_theme_stylebox_override("disabled",style)
		b.add_theme_color_override("font_disabled_color",Color("ffe9c1"))
		pads.append(b)
		var player:=AudioStreamPlayer.new()
		layer.add_child(player)
		player.stream=Drum.strike(i!=0)
		player.pitch_scale=[.94,1.28,1.86][i]
		player.volume_db=-7.
		sounds.append(player)

func props()->void:
	var pot=g.art.supper
	var k=pot.kit
	dishes=Node3D.new()
	g.add_child(dishes)
	dishes.position=pot.POT
	# 锅盖倒扣在茶巾上，小碗里还留着一点汤。
	k.part(dishes,BoxMesh.new(),Vector3(.61,.012,.036),Vector3(.82,.026,.51),"ac3c35")
	for x in [.28,.91]:k.part(dishes,BoxMesh.new(),Vector3(x,.027,.036),Vector3(.016,.004,.5),"fff0b8")
	var lid:=make_lid(pot,dishes)
	lid.position=Vector3(.447,.034,.116)
	lid.scale=Vector3.ONE*.62
	var bowl:Node3D=pot.bowls[2].duplicate()
	dishes.add_child(bowl)
	bowl.position=Vector3(.846,.128,.056)
	bowl.rotation=Vector3.ZERO
	bowl.scale=Vector3.ONE*1.32
	bowl.show()
	bowl.get_node("Steam").hide()
	for side in [-1.,1.]:
		var seat:Node3D=pot.booster.duplicate()
		dishes.add_child(seat)
		seat.position=Vector3(.28+1.07*side,-.816,-.98)
		seat.scale=Vector3.ONE
		seat.show()
	staff=pot.ladle.duplicate()
	dishes.add_child(staff)
	staff.show()
	glow=Node3D.new()
	dishes.add_child(glow)
	for i in 3:
		k.bead(glow,Vector3(.076*(i-1),.022+sin(PI*.5*i)*.045,0.),.052,"fff4a1")
	g.art.ring.hide()
	for group in [g.art.icons,g.art.bags,g.art.dots]:
		for n in group:n.hide()
	for i in [2,3]:
		g.art.models[i].hide()
		g.art.shadows[i].hide()

static func make_lid(pot,parent:Node3D)->Node3D:
	var cap:=Node3D.new()
	parent.add_child(cap)
	var k=pot.kit
	pot.glazed(cap,[Vector2(0,.112),Vector2(.1,.109),Vector2(.24,.068),Vector2(.318,.024),Vector2(.319,.006),Vector2(.294,0.)],"2a8575")
	k.hoop(cap,Vector3.UP*.016,.317,.013,"f6d997")
	k.disk(cap,Vector3.UP*.117,.059,.031,"fac375")
	k.part(cap,k.sphere,Vector3.UP*.158,Vector3(.157,.087,.142),"763b23")
	return cap

func pose(dt:float)->void:
	var st=g.tale.stage
	var pot=g.art.supper
	st.t=g.sim.time+elapsed
	st.age=elapsed
	st.marked.clear()
	st.targets.clear()
	st.low=g.ui.motion_off
	st.speaker=4 if phase!="done" else 1
	st.place(14.28,4.61,3.28,2.54,1.69,-.06)
	st.actor(4,-.11,-.37,.1,"","beam" if phase in ["done","next"] else "smile",0,1.48)
	st.actor(0,-1.07,-.62,.48,"","laugh" if phase=="done" else "beam",1,.89)
	st.actor(1,1.08,-.68,-.55,"","smile",-1,.89)
	pot.stir(g.art.models[4],.48,st.t)
	pot.ladle.hide()
	pot.steam.hide()
	var m:Node3D=g.art.models[4]
	var to:Vector3=HIT[maxi(last,0)]
	var pulse:=flash/.39
	var height:float=.18*(1.-sin(PI*.5*pulse))
	if st.low:height=.06
	var start:Vector3=m.parts.left_hand.global_position
	var end:Vector3=pot.POT+to+Vector3.UP*height
	var dir:=end-start
	var rot:=Basis(Quaternion(Vector3.BACK,dir.normalized()))
	staff.global_transform=Transform3D(rot.scaled_local(Vector3(1.,1.,dir.length()/.54)),start)
	glow.visible=flash>0.
	glow.position=to+Vector3.UP*(.13+.09*(1.-pulse))
	st.camera("spoon",dt)
