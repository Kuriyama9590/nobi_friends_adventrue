extends Control
## 机台接管输入、镜头和显示模型，不改编队或待办。退场时交还给 life。
const Sim=preload("res://snow_street/life_state.gd")
const Art=preload("res://snow_street/life_art.gd")
const INK=Color("163344")
const PAPER=Color("fff0d2")
const GOLD=Color("ffd381")
const RED=Color("bd3541")
const ICE=Color("71e2db")
const UIStyle=preload("res://snow_street/snow_ui_style.gd")
const DailyIcons=preload("res://snow_street/daily_icons.gd")
## 进阶挑战的个人纪录都存在现有 sim.arcade 字典里，随生活存档一起读写：
## claw_score / claw_hits 为抓娃娃「三星连抓」最高总分与单局最多命中；
## hockey_time 为气垫球「雪夜快攻」最快获胜（十分之一秒），hockey_diff 为最大分差。
## tickets / lamp / dark / stub / delay 等旧键保持原义。
const CHEER={
	0:{
		"start":["快按呀，爪子都要晃走啦！","看准一点哦，我帮你盯着呢！"],
		"hit":["抓着啦！快抱出来给我看看！","哇，真夹起来啦！你比我还厉害！"],
		"miss":["哎呀歪啦！它刚才肯定偷偷躲了一下！","夹子怎么滑溜溜的，坏夹子！"],
		"goal":["进啦进啦！球飞得好快呀！","好球！对面都没抓着它！"],
		"concede":["哎呀漏过去了！快追回来！","不算不算，这颗球跑太歪啦！"],
		"win":["赢啦！奖券分我摸一下嘛！","我就说能赢吧！太棒啦！"],
		"lose":["哼，就差一点点嘛！再来一次！","不服气！再跟它比一局嘛！"]},
	1:{
		"start":["别着急，等爪子停稳再按。","我在旁边看着，慢慢来。"],
		"hit":["抓住了，耳朵都没压扁。","稳稳抱出来啦。"],
		"miss":["差一点点，它滚到边上去啦。","这只太圆了，换只耳朵长的试试？"],
		"goal":["进啦，这一下推得真准。","球乖乖钻进去了呢。"],
		"concede":["球弹得好快，我都看花眼了。","没事呀，咱们还有好几球呢。"],
		"win":["赢啦。爪子累不累？","好厉害，奖券掉出来好多呢。"],
		"lose":["就差这一球，歇一下再玩？","刚才那球太调皮了，咱们再来一局。"]},
	2:{
		"start":["影子落到它头顶上啦。","别慌，我帮你看着后面。"],
		"hit":["抓到了，刚刚好夹住中间。","嗯，掉进洞里啦。"],
		"miss":["刚才晃了一下，等它不动再松手吧。","差半步，它蹭着爪子滚下去啦。"],
		"goal":["进去啦，擦着边溜进去的。","嗯，这一下对面没接住。"],
		"concede":["刚才弹得太快了，往中间站一点吧。","没关系，慢慢追上来就好。"],
		"win":["赢了呢。奖券掉出来了，我帮你接。","我就猜这局你能赢。"],
		"lose":["可惜了最后一球，还要再试一次吗？","刚才那球拐得真巧，再玩一局吧。"]},
	3:{
		"start":["快开始呀！抓歪了我可要拍下来哦！","摆好姿势，我要准备按快门啦！"],
		"hit":["哇，真夹起来啦！先别动，拍一张！","嘿，爪子今天居然没松手！"],
		"miss":["哈哈哈，它翻个身又躺回去睡觉啦！","哎呀，爪子刚刚明明摸到它耳朵了！"],
		"goal":["进啦！对面拍子都挥空啦！","哇，飞太快了，我都没拍清！"],
		"concede":["哎哟溜过去啦！快拦住它！","这球是不是长脚了，怎么到处乱拐呀！"],
		"win":["赢啦赢啦！快举起奖券笑一个！","哇，洞口哗啦啦吐出好多奖券！"],
		"lose":["差一点点嘛！再来一局，我继续给你拍！","不算不算，刚才肯定是我挡着光啦！"]},
	4:{
		"start":["我踮着脚帮你看呢，对准啦！","加油！这回把奖券都拿走！"],
		"hit":["抓到啦！快掉进洞口里来！","好耶！我就说这只最听话！"],
		"miss":["哎呀滑掉了！下回夹它圆肚子！","没事没事，再往旁边挪一小步！"],
		"goal":["进啦！这一下拍得真响！","好耶！离赢又近一步啦！"],
		"concede":["快挡住，别让它从墙边钻过去！","不怕，咱们马上再打一个回去！"],
		"win":["赢啦！奖券够换小夜灯了吗？","太好了！快去下面把奖券抱出来！"],
		"lose":["就差一点点嘛，我搬凳子陪你再玩！","再来一局嘛，这回肯定能赢！"]}
}
var app
var sim:Sim
var active:=false
var station:=""
var phase:=""
var mode:=0
var easy:=false
var partner:=0
var cast:=[]
var t:=0.
var elapsed:=0.
var latency:=0.
var offset:=0
var track:=AudioStreamPlayer.new()
var clicks:=[]
var song
var previous_hud:=true
var sticks:=[]
var lifted:=[0.,0.]
var reports:=["",""]
var grade:=""
var reward:=0
var paused:=false
var pad:=0.
var rival:=0.
var puck:=Vector2.ZERO
var speed:=Vector2.ZERO
var points:=Vector2i.ZERO
var directions:={}
var axis:=0
var locked:=0.
var buttons:={}
var scenic_tag_icon:Control
var scenic_back_icon:Control
var scenic_press_key:=0
var scenic_touch_id:=-2
var scenic_press_inside:=true
var shutter_flash:=0.
var photo_pending:=false
var photo_was_snapping:=false
var photo_count_before:=0
var scenic_receipt:=""
var scenic_receipt_time:=0.
var play_buttons:={}
var claw_touch:=-1
var souvenir:=Node3D.new()
var lantern:MeshInstance3D
var halo:MeshInstance3D
const LAMP=Vector3(11.62,1.565,7.977)
var grab:=0.
var caught:=false
var end_claw:=0.
var mechanism:Dictionary={}
# 机台以面向玩家的局部 +Z 为正，机头和奖品各用一个独立烘焙层。
const TOYS:=["雪兔","蜂蜜熊","小企鹅","橘子猫","薄荷蛙","小海豹","草莓兔","焦糖熊","蓝莓企鹅","奶牛猫","荷叶蛙","桃子海豹","云朵兔"]
var machine_id:=2

# 烘焙球台的坐标由 tools/snow_arcade.js 中的 hockey07 / mallet07 决定。
const Gear=preload("res://snow_street/hockey_gear.gd")
const HK_CENTER:=Gear.CENTER
const HK_PLAT_Y:=Gear.TOP
var hockey_opp:=1
var hockey_stage:=Gear.new()
var hockey_hit:=[0.,0.]
var hockey_cheer:=[0.,0.]
var hockey_concede:=[0.,0.]
var hockey_move:=[0.,0.]
var hockey_touch_hold:={}
var hockey_mouse_hold:=0
signal round_finished(place:String,won:int,prize:int)
var coin_gain:=0
var coin_blocked:=false

func coin_text()->String:
	if coin_blocked:return "   ·   钱包已满，萝卜币未入账"
	return "   ·   萝卜币 +%d 枚"%coin_gain if coin_gain>0 else ""

static func cabinet(i:int)->Vector3:
	if i>=10:return Vector3(-44.29+(i-10)*1.795,0,-52.9)
	return Vector3(-62.58 if i<5 else -57.74,0,-66.09+(i%5)*1.922)

static func facing(i:int)->Vector3:
	return Vector3.FORWARD if i>=10 else (Vector3.RIGHT if i<5 else Vector3.LEFT)

static func machine_at(point:Vector2)->int:
	var best:=INF
	var index:=-1
	for i in TOYS.size():
		var offset:=Vector3(point.x,0.,point.y)-cabinet(i)
		var depth:=offset.dot(facing(i))
		if depth<.85 or depth>2.68 or absf(offset.dot(Vector3.UP.cross(facing(i))))>1.05:continue
		var distance:=offset.length_squared()
		if distance<best:
			best=distance
			index=i
	return index

func select_machine(i:int)->void:
	machine_id=i
	for label in ["Slide","Grab","Prize"]:
		mechanism[label]=app.district.get_node("Hall/"+label+str(i))

var played:=0
var intro:=AudioStreamPlayer.new()
const Drum=preload("res://snow_street/drum_song.gd")
const Songs=preload("res://snow_street/drum_repertoire.gd")
var picker:=preload("res://snow_street/drum_picker.gd").new()
var worker:=Thread.new()
var request_id:=0
var building:=-1
var waiting:=false
var challenge:=false
var claw_hits:=0
var claw_score:=0
var claw_results:Array=[]
var last_record:=false
var finish_cheer:=""
var cheer_text:=""
var cheer_time:=0.
var cheer_ix:=0

# 创建一次新曲约需一秒。街口预听和机台使用同一个工作线程，保证合成缓存只由一方写入。
static func synthesize(style:int,simple:bool,piece:int=Songs.SNOW):
	var tune:=Drum.new()
	tune.start(style,simple,piece)
	tune.strike(true)
	tune.strike(false)
	return tune

func _exit_tree()->void:
	for player in clicks+[track,intro]:player.stop()
	if worker.is_started():worker.wait_to_finish()

func prepare_music()->void:
	# 调鼓中失焦也要等玩家继续，不能在后台接上新曲。
	if paused and phase=="loading":return
	if worker.is_started():
		if worker.is_alive():return
		var tune=worker.wait_to_finish()
		if building==0:intro.stream=tune.track
		elif active and phase=="loading" and building==request_id:play_track(tune)
	if waiting:
		waiting=false
		building=request_id
		var piece:=picker.selected
		if OS.has_feature("web") or worker.start(synthesize.bind(mode,easy,piece))!=OK:play_track(synthesize(mode,easy,piece))

func play_track(tune)->void:
	buttons.clear()
	song=tune
	for player:AudioStreamPlayer in clicks:
		player.max_polyphony=4 if song.song_id==Songs.SNOW else 1
	track.stream=song.track
	latency=AudioServer.get_output_latency()
	track.stream_paused=false
	track.play()
	phase="play"
	queue_redraw()


const Library=preload("res://snow_street/winter_library.gd")
const HomeProps=preload("res://snow_street/library/home_props.res")

func setup(game)->void:
	app=game
	sim=app.sim
	for label in ["Puck","LeftPad","RightPad"]:
		mechanism[label]=app.district.get_node("Hall/"+label)
	select_machine(2)
	size=Vector2(1280,800)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	picker.mount(self)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	scenic_tag_icon=_make_scenic_icon("照片","ScenicTagIcon")
	scenic_back_icon=_make_scenic_icon("返回","ScenicBackIcon")
	hide()
	add_child(track)
	add_child(intro)
	intro.volume_db=-26.
	track.volume_db=-5.
	for i in 2:
		var player:=AudioStreamPlayer.new()
		add_child(player)
		player.max_polyphony=4
		clicks.append(player)
	for i in 4:
		var stick:=Node3D.new()
		app.art.add_child(stick)
		stick.hide()
		var grip:=Library.swatch(app.art.mats,"b62e3c" if i<2 else "368e91")
		Library.mount(stick,HomeProps,"双鼓小槌",app.art.mats,{"Handle":grip})
		sticks.append(stick)
	app.art.add_child(souvenir)
	souvenir.position=LAMP
	souvenir.rotation.y=-PI*.5
	souvenir.scale=Vector3.ONE*.91
	var glass:=ShaderMaterial.new()
	glass.shader=Shader.new()
	glass.shader.code="""shader_type spatial;
render_mode unshaded;
uniform bool lit = true;
void fragment(){
	float n = max(dot(NORMAL, VIEW),0.0);
	float rim = smoothstep(.05, .85, n);
	float glow = .5+.5*dot(NORMAL,normalize(vec3(-.38,.65,.55)));
	vec3 honey = mix(vec3(.61,.127,.023),vec3(1.,.77,.268),.66*rim+.34*glow);
	vec3 amber = mix(vec3(.09,.026,.019),vec3(.51,.297,.128),glow*rim);
	float glint = pow(max(dot(NORMAL,normalize(vec3(-.46,.55,.69))),0.),60.);
	ALBEDO = (lit ? honey : amber)+.59*glint;
}"""
	Library.mount(souvenir,HomeProps,"雪花纪念灯",app.art.mats,{"Lantern":glass})
	lantern=souvenir.get_node("Lantern")
	halo=souvenir.get_node("Halo")
	souvenir.hide()
	app.art.add_child(hockey_stage)
	hockey_stage.build()
	get_viewport().size_changed.connect(frame_hockey)

func near_lamp()->bool:
	return souvenir.visible and sim.actor().p.x<12. and sim.actor().p.y>8.33 and sim.actor().p.distance_to(Vector2(LAMP.x,LAMP.z))<1.64

func switch_lamp()->void:
	sim.arcade.dark=sim.arcade.get("dark")!=true
	sim.say("关好小夜灯了" if sim.arcade.dark else "雪花小夜灯亮了")

func nearby()->void:
	prepare_music()
	souvenir.visible=sim.actor().zone==1 and sim.arcade.get("lamp")==true
	if souvenir.visible:
		halo.visible=sim.arcade.get("dark")!=true
		lantern.material_override.set_shader_parameter("lit",halo.visible)
		halo.scale=Vector3(1.77,1.77,.246)*(1.+.056*sin(sim.time*2.5))
	var r:float=sim.actor().p.distance_to(Vector2(-49,-51))
	if sim.actor().zone!=0 or r>10. or sim.pace==0:
		if intro.playing:intro.stop()
		return
	if not intro.stream:
		if not worker.is_started():
			building=0
			if OS.has_feature("web") or worker.start(synthesize.bind(1,false))!=OK:intro.stream=synthesize(1,false).track
		return
	if not intro.playing:intro.play()
	intro.volume_db=linear_to_db(.28*clampf(1.-r/10.,.001,1.))

func enter(place:String)->void:
	if active or sim.actor().stair>=0:return
	sim.days.bonds.bear_party(sim,[])
	if place=="抓娃娃":
		var index:=machine_at(sim.actor().p)
		if index<0 or sim.actor().zone!=4:return
		select_machine(index)
	intro.stop()
	previous_hud=app.ui.visible
	app.ui.hide()
	app.held.clear()
	app.pointing=false
	app.navigating=false
	station=place
	phase="choose"
	active=true
	buttons.clear()
	t=0.
	elapsed=0.
	cast=[sim.selected]
	for i in 5:
		if i==sim.selected or sim.people[i].zone!=sim.actor().zone or sim.people[i].stair>=0.:continue
		if sim.actor().zone==0 and sim.people[i].p.distance_to(sim.actor().p)>6.:continue
		cast.append(i)
	partner=1 if cast.size()>1 else 0
	mode=1 if partner and station!="练习鼓" else 0
	easy=station=="练习鼓"
	picker.enter(self)
	offset=clampi(balance("delay"),-200,200)
	grade=""
	reward=0
	paused=false
	challenge=false
	last_record=false
	finish_cheer=""
	cheer_text=""
	cheer_time=0.
	cheer_ix=0
	claw_hits=0
	claw_score=0
	claw_results=[]
	hockey_hit=[0.,0.]
	hockey_cheer=[0.,0.]
	hockey_concede=[0.,0.]
	hockey_move=[0.,0.]
	hockey_touch_hold.clear()
	hockey_mouse_hold=0
	_reset_scenic_feedback()
	if station=="气垫球":
		hockey_opp=pick_hockey_opponent()
		partner=pick_hockey_partner_index()
		mode=1 if partner and station!="练习鼓" else 0
		if partner>=1 and partner<cast.size():hockey_opp=int(cast[partner])
		pad=0.
		rival=0.
		puck=Vector2.ZERO
		speed=Vector2(-225,89)
	else:
		hockey_opp=1
	if hockey_stage:hockey_stage.visible=station=="气垫球"
	show()
	app.camera.h_offset=0.
	app.district.get_node("MusicLid").visible=sim.actor().zone==5
	app.district.get_node("HallLid").visible=sim.actor().zone==4 and station!="气垫球"
	app.district.get_node("UpperFront").visible=station=="观景窗"
	for node in app.art.dots+app.art.bags+app.art.icons+app.art.brooms+[app.art.ring]:node.hide()
	match station:
		"静雪花园":
			_frame_garden()
		"街角歇脚处":
			aim(Vector3(-25.76,1.42,-42.79),Vector3(-24.76,.9,-35))
		"抓娃娃":
			var center:=cabinet(machine_id)
			aim(center+facing(machine_id)*2.68+Vector3.UP*1.65,center+Vector3.UP*1.25)
		"气垫球":
			frame_hockey()
			app.surface.set_shader_parameter("contact_points",PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO]))
			sync_hockey_mechanism()
		"兑换台":
			aim(Vector3(-60,1.86,-65.65),Vector3(-60,1.42,-71))
		"合影亭":
			aim(Vector3(-60,1.54,-60.2),Vector3(-60,.28,-55.8))
		"观景窗":
			_frame_upper_window()
		_:
			aim(Vector3(-49,8.16,-58.64),Vector3(-49,5.68,-66.25))
	pose()
	queue_redraw()

func _make_scenic_icon(symbol:String,node_name:String)->Control:
	var icon:=DailyIcons.new()
	icon.attach(self,symbol,40,0)
	icon.name=node_name
	icon.anchor_left=0.
	icon.anchor_right=0.
	icon.anchor_top=0.
	icon.anchor_bottom=0.
	icon.size=Vector2(40,40)
	icon.pivot_offset=Vector2(20,20)
	icon.hide()
	return icon

func _is_scenic()->bool:
	return station in ["观景窗","合影亭","静雪花园"]

func _reset_scenic_press()->void:
	scenic_press_key=0
	scenic_touch_id=-2
	scenic_press_inside=true

func _reset_scenic_feedback()->void:
	_reset_scenic_press()
	shutter_flash=0.
	photo_pending=false
	photo_was_snapping=false
	scenic_receipt=""
	scenic_receipt_time=0.
	_hide_scenic_icons()

func _hide_scenic_icons()->void:
	if scenic_tag_icon:scenic_tag_icon.hide()
	if scenic_back_icon:scenic_back_icon.hide()

func _frame_upper_window()->void:
	# 越过沙发看向街口。窄屏补水平视野，保留两侧灯台和抱鼓熊。
	var screen:Vector2=app.get_viewport().get_visible_rect().size
	app.camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	app.camera.fov=maxf(48.,rad_to_deg(2.*atan(.86*screen.y/screen.x)))
	var narrow:=smoothstep(48.,66.,app.camera.fov)
	var eye:=Vector3(-47.92,8.13,-53.81)+Vector3(.05,0.,.55)*narrow
	aim(eye,eye+Vector3(0.,-.24-.018*narrow,1.))

func _garden_spot(slot:int)->Vector3:
	var lateral:float=(slot-(cast.size()-1)*.5)*1.12
	# 矮个伙伴不用占满一整格，收回两侧空隙，让边上的同伴离树枝再远一点。
	for j in cast.size()-1:
		var gap:float=(2.-Art.RATIO[cast[j]]-Art.RATIO[cast[j+1]])*.45
		lateral+=gap*(.5 if slot<=j else -.5)
	var x:=45.66+.936*lateral
	# 花园石板上沿 .032，两侧铺地 .014，雪面 .018。
	var z:=-35.57-.35*lateral-.022*lateral*lateral
	var ground:=.032 if absf(x-46.5)<1.15 else (.014 if z< -35. else .018)
	return Vector3(x,ground,z)

func _frame_garden()->void:
	# 从树的内侧斜看灯拱，站位沿机位横轴展开。拍照只移动表现模型。
	var screen:Vector2=app.get_viewport().get_visible_rect().size
	app.camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	app.camera.fov=maxf(46.,rad_to_deg(2.*atan((.12*cast.size()+.045)*screen.y/screen.x)))
	aim(Vector3(43.66,1.44,-41.06),Vector3(45.74,1.58,-35.62))
	app.surface.set_shader_parameter("garden_portrait",true)
	app.art.fill_light(app.art.illumination.lerp(Vector3(.973,.875,.792),app.dusk*.81))

func aim(p:Vector3,to:Vector3)->void:
	app.camera.position=p
	app.camera.look_at(to)

func leave()->void:
	if station=="静雪花园":
		app.surface.set_shader_parameter("garden_portrait",false)
	sim.days.bonds.bear_party(sim,[])
	track.stop()
	track.stream=null
	for player in clicks:
		player.stop()
		player.stream=null
	app.surface.set_shader_parameter("beat",0.)
	app.surface.set_shader_parameter("seconds",app.clock)
	active=false
	buttons.clear()
	play_buttons.clear()
	claw_touch=-1
	waiting=false
	challenge=false
	last_record=false
	finish_cheer=""
	cheer_text=""
	cheer_time=0.
	cheer_ix=0
	claw_hits=0
	claw_score=0
	claw_results=[]
	paused=false
	hockey_hit=[0.,0.]
	hockey_cheer=[0.,0.]
	hockey_concede=[0.,0.]
	hockey_move=[0.,0.]
	app.contact.fingers.clear()
	app.contact.multiple=false
	app.contact.touch_id=-1
	hockey_touch_hold.clear()
	hockey_mouse_hold=0
	_reset_scenic_feedback()
	if hockey_stage:hockey_stage.hide()
	for device in mechanism.values():device.position=Vector3.ZERO
	directions.clear()
	for stick in sticks:stick.hide()
	hide()
	app.ui.visible=previous_hud
	app.changing=0.
	app._update_view()
	app.ui.render()

func balance(key:String)->int:
	var n=sim.arcade.get(key,0)
	return clampi(int(n),-200 if key=="delay" else 0,99999999) if (n is int or n is float) and is_finite(n) else 0

func claw_streak()->int:
	var n:=0
	for i in range(claw_results.size()-1,-1,-1):
		if not claw_results[i]:break
		n+=1
	return n

func claw_settle()->void:
	var hit:=caught
	claw_results.append(hit)
	if hit:
		claw_hits+=1
		claw_score+=claw_streak()
	if claw_results.size()>=3:
		finish(claw_hits,"抓到"+TOYS[machine_id]+"了！" if claw_hits>0 else "差一点就抓到了")
		return
	say_cheer("hit" if hit else "miss")
	axis=0
	grab=0.
	locked=0.
	end_claw=0.
	caught=false
	t=0.

func finish(won:int,description:String)->void:
	if not active or paused or phase!="play":return
	phase="end"
	buttons.clear()
	claw_touch=-1
	coin_gain=0
	coin_blocked=false
	if station=="气垫球":
		clear_hockey_holds()
		frame_hockey()
	if is_music():aim(Vector3(-49,8.16,-58.64),Vector3(-49,5.68,-66.25))
	track.stop()
	reward=won
	sim.arcade.tickets=balance("tickets")+won
	if station=="抓娃娃" and won>0:
		# 奖券按难度计算，玩偶按实际抓中的次数收进本机图鉴。
		var slot:="plush_%d"%machine_id
		sim.arcade[slot]=balance(slot)+(claw_hits if challenge else 1)
	grade=description
	last_record=false
	finish_cheer=""
	cheer_text=""
	cheer_time=0.
	var remembered:=false
	var piece:=Songs.SNOW
	var played_mode:=mode
	var played_easy:=easy
	if is_music():
		if song is Drum:
			piece=song.song_id
			played_mode=song._mode
			played_easy=song._easy
		if piece!=Songs.SNOW:
			grade="《%s》　%s"%[Songs.title(piece),description]
		sim.arcade.record=maxi(song.score,balance("record"))
		if played_mode in [1,2] and partner>0 and partner<cast.size():
			var who:int=cast[0]
			var mate:int=cast[partner]
			# 在写首张票根之前读取旧证据。结算页预览、独奏和中退都不是完曲。
			var first_ticket:bool=song.ended and won>0 and not sim.arcade.has("stub")
			remembered=song.ended and sim.days.duet.remember(sim,who,mate,station,played_mode,song._variant,played_easy,piece,first_ticket)
			if remembered:
				var detail:="一起敲完了《%s》"%Songs.title(piece)
				if piece!=Songs.SNOW:detail+="（%s）"%Songs.difficulty(played_easy)
				sim.days.diary.record(sim,"合奏",[who,mate],detail)
			if first_ticket:
				sim.arcade.stub="%02d/%02d  %s × %s"%[sim.month,sim.date,Sim.HEROES[who],Sim.HEROES[mate]]
	elif station=="抓娃娃" and challenge:
		if claw_hits>0:
			last_record=not sim.arcade.has("claw_score") or claw_score>balance("claw_score")
			sim.arcade.claw_score=maxi(claw_score,balance("claw_score"))
			sim.arcade.claw_hits=maxi(claw_hits,balance("claw_hits"))
		grade=claw_summary(last_record)
	elif station=="气垫球" and challenge:
		var tenths:=int(round(elapsed*10.))
		var margin:=points.x-points.y
		if points.x>=hockey_target():
			var first:=not sim.arcade.has("hockey_time")
			last_record=first or tenths<balance("hockey_time") or margin>balance("hockey_diff")
			if first or tenths<balance("hockey_time"):sim.arcade.hockey_time=tenths
			if not sim.arcade.has("hockey_diff") or margin>balance("hockey_diff"):sim.arcade.hockey_diff=margin
		grade=hockey_summary(last_record)
	if challenge and station in ["抓娃娃","气垫球"]:
		var victory:bool=claw_hits>0 if station=="抓娃娃" else points.x>points.y
		finish_cheer=cheer("win" if victory else "lose")
	# 只在真实一局从 play 转进 end 时结算。重画、重开和离场都不补发。
	var prize:=machine_id if station=="抓娃娃" and won>0 else -1
	if prize==sim.days.purse.HONEY_BEAR:sim.days.bonds.bear_won(sim,prize)
	if sim.days.purse.unlocked:
		var other:=-1
		if station=="气垫球" and hockey_opp_present():other=hockey_right_hero()
		elif is_music() and played_mode>0 and partner>0 and partner<cast.size():other=cast[partner]
		if station=="气垫球" and other>=0 and maxi(points.x,points.y)>=hockey_target():
			sim.days.diary.record(sim,"气垫球",[cast[0],other],"一起打完了气垫球，比分 %d 比 %d。"%[points.x,points.y])
		var was_ready:bool=sim.days.purse.ready
		var promised:bool=remembered and sim.days.purse.quest==2 and not was_ready
		coin_gain=sim.days.purse.game_finished(station,won,sim.selected,other,prize)
		coin_blocked=sim.days.purse.error==sim.days.Purse.FULL_NOTICE
		if promised and sim.days.purse.ready:
			var stage:="在双鼓舞台"
			if piece!=Songs.SNOW:stage+="合奏《%s》"%Songs.title(piece)
			sim.days.diary.record(sim,"合奏",[cast[0],other],stage+"拿到奖券，完成了「把最后一拍留给我」的约定")
		if coin_gain or was_ready!=sim.days.purse.ready:sim.days.wave+=1
	round_finished.emit(station,won,prize)
	queue_redraw()

func is_music()->bool:return station in ["练习鼓","双鼓舞台","选曲台"]

func challenge_ready()->bool:
	return station in ["抓娃娃","气垫球"]

func cheer(kind:String)->String:
	var speakers:Array=[]
	for member in cast:
		if member!=sim.selected:speakers.append(member)
	if speakers.is_empty():return ""
	var who:int=speakers[cheer_ix%speakers.size()]
	var lines:Dictionary=CHEER.get(who%5,{})
	var key:Array=lines.get(kind,[])
	if key.is_empty():return ""
	var turn:=int(cheer_ix/speakers.size())
	var line:String=key[(who+turn)%key.size()]
	cheer_ix+=1
	return "%s：%s"%[Sim.HEROES[who],line]

func say_cheer(kind:String)->void:
	cheer_text=cheer(kind)
	cheer_time=2.8 if cheer_text!="" else 0.

func stamp(tenths:int)->String:
	var s:=maxi(0,tenths)
	return "%d:%02d.%d"%[floori(s/600.),floori(s%600/10.),s%10]

func hockey_target()->int:return 5 if challenge else 3

func claw_summary(record:bool)->String:
	if not challenge:return ""
	var line:=""
	if record:line="   ·   新个人纪录！"
	elif sim.arcade.has("claw_score"):line="   ·   个人最佳 %d 分"%balance("claw_score")
	return "三星连抓   %d / 3 星   ·   %d 分%s"%[claw_hits,claw_score,line]

func hockey_summary(record:bool)->String:
	var score:="比分   %d  /  %d"%[points.x,points.y]
	if not challenge:return score
	var time:=stamp(int(round(elapsed*10.)))
	var line:=""
	if record:line="   ·   新个人纪录！"
	elif sim.arcade.has("hockey_time"):line="   ·   最佳 %s"%stamp(balance("hockey_time"))
	return "雪夜快攻   %s   ·   用时 %s%s"%[score,time,line]

func claw_marks()->String:
	var text:=""
	for i in 3:
		if i<claw_results.size():text+="★" if claw_results[i] else "○"
		else:text+="·"
	return text

func claw_status()->String:
	return "三星连抓  %s   连中 %d 次   得分 %d   奖券 +%d"%[claw_marks(),claw_streak(),claw_score,claw_hits]

func hockey_status()->String:
	var record:="还没有个人纪录"
	if sim.arcade.has("hockey_time"):
		record="最快 %s · 最大分差 %d"%[stamp(balance("hockey_time")),balance("hockey_diff")]
	return "雪夜快攻   先得 %d 分 · 每球加速   ·   %s"%[hockey_target(),record]

func cheer_bar(y:float)->void:
	if cheer_text=="":return
	box(300,y,680,46,Color("102637db"),12.)
	ink(640,y+23,cheer_text,19,GOLD,true)

func challenge_info()->String:
	if station=="抓娃娃":
		if app.ui.phone:return "三次机会，先定左右再定前后。连抓加分，漏抓断连，每星一张奖券。"
		return "三星连抓　限 3 爪，空格先定左右再定前后；命中乘当前连数，漏抓断连，每星 1 张奖券。"
	if station=="气垫球":
		return "雪夜快攻　先得 5 分获胜，每进一球球速加快；结算最快获胜与最大分差，胜 5 张券，负最多 2 张。"
	return ""

func best_line()->String:
	if is_music():
		return "演奏纪录   个人最高 %d 分      ·      共 %d 张奖券"%[balance("record"),balance("tickets")]
	if station=="抓娃娃":
		if sim.arcade.has("claw_hits"):
			return "个人纪录　三星连抓最高 %d 分 · 单局最多 %d 星     奖券共 %d 张"%[balance("claw_score"),balance("claw_hits"),balance("tickets")]
		return "个人纪录　还没有三星连抓成绩      ·      奖券共 %d 张"%balance("tickets")
	if station=="气垫球":
		if sim.arcade.has("hockey_time"):
			return "个人纪录　雪夜快攻最快 %s · 最大分差 %d     奖券共 %d 张"%[stamp(balance("hockey_time")),balance("hockey_diff"),balance("tickets")]
		return "个人纪录　还没有雪夜快攻成绩      ·      奖券共 %d 张"%balance("tickets")
	return ""

func start()->void:
	if station in ["合影亭","观景窗","静雪花园"]:
		_take_scenic_photo()
		return
	if station=="街角歇脚处":
		if sim.bag.buy(sim.selected,"热可可"):
			grade="热可可装进了 "+Sim.HEROES[sim.selected]+" 的背包    ·    剩 %d 枚萝卜币"%sim.bag.money
			sim.note("在街角买了一杯热可可")
		else:grade=sim.bag.error
		return
	if station=="兑换台":
		if sim.arcade.get("lamp")==true:grade="已经放在家里了"
		elif balance("tickets")<6:grade="还差 %d 张奖券"%(6-balance("tickets"))
		else:
			sim.arcade.tickets=balance("tickets")-6
			sim.arcade.lamp=true
			grade="小夜灯放进客厅啦"
		return
	# 同一帧的第二个触点不能把旧页的「开始」当作锁定或暂停。
	buttons.clear()
	play_buttons.clear()
	claw_touch=-1
	reward=0
	coin_gain=0
	coin_blocked=false
	phase="play"
	if is_music():aim(Vector3(-49,8.34,-58.4),Vector3(-49,6.19,-66.25))
	for device in mechanism.values():device.position=Vector3.ZERO
	grade=""
	t=0.
	axis=0
	locked=0.
	grab=0.
	end_claw=0.
	caught=false
	paused=false
	points=Vector2i.ZERO
	pad=0.
	rival=0.
	puck=Vector2.ZERO
	speed=Vector2(-225,89)
	lifted=[0.,0.]
	reports=["",""]
	played=0
	claw_hits=0
	claw_score=0
	claw_results=[]
	hockey_hit=[0.,0.]
	hockey_cheer=[0.,0.]
	hockey_concede=[0.,0.]
	hockey_move=[0.,0.]
	if station=="气垫球":clear_hockey_holds()
	last_record=false
	finish_cheer=""
	cheer_text=""
	cheer_time=0.
	cheer_ix=0
	elapsed=0.
	if is_music():
		track.stop()
		for player in clicks:player.stop()
		phase="loading"
		request_id+=1
		waiting=true
		prepare_music()
	elif challenge and station in ["抓娃娃","气垫球"]:
		say_cheer("start")
	if station=="气垫球":
		frame_hockey()
		sync_hockey_mechanism()
		pose_hockey()
	queue_redraw()

func beat_time()->float:
	if not track.playing:return t
	return maxf(0.,track.get_playback_position()+AudioServer.get_time_since_last_mix()-latency-offset*.001)

func strike(lane:int,rim:bool,auto:=false)->void:
	if not auto and lane==1 and mode!=2:return
	reports[lane]="应和" if auto else song.hit(maxf(t,beat_time()),lane,rim)
	lifted[lane]=1.
	clicks[lane].stream=song.strike(rim)
	# 新曲的伴奏峰值为 .82，播放器 -5 dB。两只鼓各限一声，实时鼓响另留余量。
	if song.song_id==Songs.SNOW:clicks[lane].volume_db=-6. if auto else -2.
	else:clicks[lane].volume_db=-12. if auto else -9.
	clicks[lane].play()

func update_game(delta:float)->void:
	if not active:return
	prepare_music()
	if shutter_flash>0.:
		shutter_flash=maxf(0.,shutter_flash-delta)
	if scenic_receipt_time>0.:
		scenic_receipt_time=maxf(0.,scenic_receipt_time-delta)
		if scenic_receipt_time==0.:scenic_receipt=""
	if photo_pending:
		if app.snapping:photo_was_snapping=true
		elif photo_was_snapping:
			photo_pending=false
			var saved:bool=sim.days.photos.size()>photo_count_before
			scenic_receipt=app.ui.notice_text
			if scenic_receipt=="" and not saved:scenic_receipt="相片保存失败"
			scenic_receipt_time=2.4 if saved else 3.
	if paused:return
	elapsed+=delta
	if station=="气垫球":
		for k in 2:
			hockey_hit[k]=maxf(0.,float(hockey_hit[k])-delta*4.5)
			hockey_cheer[k]=maxf(0.,float(hockey_cheer[k])-delta)
			hockey_concede[k]=maxf(0.,float(hockey_concede[k])-delta)
	if phase=="play":
		if is_music():
			t=maxf(t,beat_time()) if track.playing else t+delta
			song.advance(t)
			while played<song.notes.size() and song.notes[played].t<=t:
				var note:Dictionary=song.notes[played]
				if note.cpu and t-note.t<.15:strike(note.lane,note.rim,true)
				played+=1
			if song.ended:finish(song.tickets,"%d 分     最长连击 %d"%[song.score,song.best])
		else:
			t+=delta
			if station=="气垫球":
				var from:=Vector2(pad,rival)
				var left:=minf(delta,.12)
				var duration:=maxf(left,.00001)
				while left>0 and phase=="play":
					var dt:=minf(.006,left)
					hockey(dt)
					left-=dt
				# 以这一帧实际模拟的秒数换算速度，屏幕刷新率不会改变迈步幅度。
				var pace:=(Vector2(pad,rival)-from).abs()/duration
				hockey_move[0]=minf(1.,pace.x/326.)
				hockey_move[1]=minf(1.,pace.y/153.)
	if cheer_time>0.:
		cheer_time=maxf(0.,cheer_time-delta)
		if cheer_time==0.:cheer_text=""
	if station=="抓娃娃" and phase=="play":
		var x:=claw() if axis==0 else locked
		var z:=claw() if axis==1 else end_claw
		var drop:=0.
		if axis==2:
			grab+=delta
			drop=sin(minf(1.,grab/.84)*PI)
			if caught and grab>.42:mechanism.Prize.position.y=.263*(1.-drop)
			if grab>.96:
				if challenge:
					mechanism.Prize.position.y=0.
					claw_settle()
				else:finish(3 if absf(locked)+absf(end_claw)<.46 else 1 if caught else 0,"抓到"+TOYS[machine_id]+"了！" if caught else "差一点就抓到了")
		var front:=facing(machine_id)
		# 夹住时沿玩偶两侧收拢，滑座留在轨道上，缆绳随夹爪伸缩。
		var reach:=1.-.84*smoothstep(0.,.42,grab) if caught else 1.
		mechanism.Slide.position=(front*(z*.196)+Vector3.UP.cross(front)*(.427*x))*reach
		mechanism.Grab.position=mechanism.Slide.position-Vector3.UP*(.26*drop)
	elif station=="气垫球":
		sync_hockey_mechanism()
	for i in 2:lifted[i]=maxf(0.,lifted[i]-delta*4.8)
	app.surface.set_shader_parameter("beat",maxf(lifted[0],lifted[1]))
	if is_music():app.surface.set_shader_parameter("seconds",t if phase=="play" else elapsed)
	pose()
	queue_redraw()

func hockey(dt:float)->void:
	var kb_change:=int(directions.has(KEY_S) or directions.has(KEY_DOWN))-int(directions.has(KEY_W) or directions.has(KEY_UP))
	var change:=clampi(kb_change+hockey_touch_dir(),-1,1)
	pad=clampf(pad+change*326.*dt,-124,124)
	rival=move_toward(rival,clampf(puck.y*.84,-117.,117.),dt*153.)
	puck+=speed*dt
	if absf(puck.y)>146.:
		puck.y=signf(puck.y)*146.
		speed.y*=-1.
	var sign_x:=signf(puck.x)
	if absf(puck.x)>318. and speed.x*sign_x>0:
		var diff:=puck.y-(pad if sign_x<0 else rival)
		if absf(diff)<45.:
			speed.x=-sign_x*minf(511.,absf(speed.x)*1.12)
			speed.y=diff*6.2
			hockey_hit[0 if sign_x<0. else 1]=1.
		elif absf(puck.x)>365.:
			var scored:=sign_x>0
			if scored:points.x+=1
			else:points.y+=1
			puck=Vector2.ZERO
			hockey_hit=[0.,0.]
			hockey_cheer[0 if scored else 1]=1.6
			hockey_concede[1 if scored else 0]=1.2
			var ball_speed:=232.
			if challenge:ball_speed=minf(361.,232.+29.*maxi(0,points.x+points.y-1))
			speed=Vector2(-sign_x*ball_speed,109.)
			if challenge:say_cheer("goal" if scored else "concede")
			if maxi(points.x,points.y)>=hockey_target():
				var won:=0
				if challenge:won=5 if points.x>=hockey_target() else mini(points.x,2)
				else:won=3 if scored else mini(points.x,1)
				finish(won,"比分   %d  /  %d"%[points.x,points.y])

func frame_hockey()->void:
	if not active or station!="气垫球":return
	app.camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	var view:=get_viewport_rect().size
	app.camera.size=maxf(3.79,6.53*view.y/view.x)
	if phase=="play":
		aim(HK_CENTER+Vector3(0.,4.77,3.53),HK_CENTER+Vector3.UP*1.12)
	else:
		aim(HK_CENTER+Vector3(0.,3.31,4.37),HK_CENTER+Vector3.UP*.775)

func pick_hockey_opponent()->int:
	var me:int=sim.selected
	var my_zone:int=int(sim.actor().zone)
	var my_p:Vector2=sim.actor().p
	var best:int=-1
	var best_d:float=INF
	for j in sim.team(me):
		var ji:int=int(j)
		if ji==me or int(sim.people[ji].zone)!=my_zone or float(sim.people[ji].stair)>=0.:continue
		var jp:Vector2=sim.people[ji].p
		var d:float=jp.distance_to(my_p)
		if d<best_d:
			best_d=d
			best=ji
	if best>=0:return best
	for j in 5:
		if j==me or int(sim.people[j].zone)!=my_zone or float(sim.people[j].stair)>=0.:continue
		var jp:Vector2=sim.people[j].p
		var d:float=jp.distance_to(my_p)
		if d<best_d:
			best_d=d
			best=j
	if best>=0:return best
	# 单人时临时出场：只借用模型与名字，不修改 sim.people 或 sim.teams。
	for j in sim.team(me):
		if int(j)!=me:return int(j)
	return posmod(me+1,5)

# cast 已筛出同层、在地面上的伙伴；默认 partner 优先取第一个同队成员，无同队则取第一位在场伙伴。
func pick_hockey_partner_index()->int:
	if cast.size()<=1:return 0
	for k in range(1,cast.size()):
		if int(cast[k]) in sim.team(sim.selected):return k
	return 1

# 多人同层时右端对手由 cast[partner] 给出；单人时由临时出场位 hockey_opp 给出（不碰 sim）。
func hockey_right_hero()->int:
	if cast.size()>1 and partner>=1 and partner<int(cast.size()):
		return int(cast[partner])
	if hockey_opp==sim.selected:hockey_opp=posmod(sim.selected+1,5)
	return hockey_opp

func hockey_next_opponent(dir:int=1)->void:
	if cast.size()>1:
		partner=1+posmod(partner-1+dir,cast.size()-1)
		hockey_opp=int(cast[partner])
		mode=1 if partner and station!="练习鼓" else 0
	else:
		var step:int=1 if dir>=0 else -1
		var n:int=posmod(hockey_opp+step,5)
		var guard:=0
		while n==sim.selected and guard<5:
			n=posmod(n+step,5)
			guard+=1
		hockey_opp=n
		partner=0
		mode=0
	queue_redraw()

func cycle_hockey_opponent(dir:int=1)->void:
	hockey_next_opponent(dir)

func hockey_opp_present()->bool:
	var rh:int=hockey_right_hero()
	return rh>=0 and rh<5 and int(sim.people[rh].zone)==int(sim.actor().zone) and float(sim.people[rh].stair)<0.

func hockey_opp_note()->String:
	var rh:int=hockey_right_hero()
	if hockey_opp_present():
		return Sim.HEROES[rh]+" 抢先拿到了红拍。要跟谁比一局？"
	return "练习伙伴  ·  "+Sim.HEROES[rh]+" 的机台分身"

func clear_hockey_holds()->void:
	directions.clear()
	hockey_touch_hold.clear()
	hockey_mouse_hold=0

func hockey_touch_dir()->int:
	var up:bool=hockey_mouse_hold==KEY_W or hockey_mouse_hold==KEY_UP
	var dn:bool=hockey_mouse_hold==KEY_S or hockey_mouse_hold==KEY_DOWN
	for k in hockey_touch_hold.values():
		if k==KEY_W or k==KEY_UP:up=true
		elif k==KEY_S or k==KEY_DOWN:dn=true
	return int(dn)-int(up)

func hockey_hold_key_at(at:Vector2)->int:
	for rect in buttons:
		if rect.has_point(at) and buttons[rect] in [KEY_W,KEY_S,KEY_UP,KEY_DOWN]:return int(buttons[rect])
	return 0

func sync_hockey_mechanism()->void:
	mechanism.LeftPad.position=Vector3(-.338,0,pad*.00545+.23)
	mechanism.RightPad.position=Vector3(.338,0,rival*.00545-.23)
	mechanism.Puck.position=Vector3(-.34+puck.x*.00514,.01,puck.y*.00545-.29)

func pose_hockey()->void:
	for stick in sticks:stick.hide()
	hockey_stage.visible=active and station=="气垫球"
	app.art.ring.hide()
	var opponent:=hockey_right_hero()
	for i in 5:
		app.art.bags[i].hide()
		app.art.brooms[i].hide()
		app.art.icons[i].hide()
		app.art.drops[i].hide()
		app.art.models[i].visible=i==sim.selected or i==opponent
		app.art.shadows[i].visible=app.art.models[i].visible
	for side in 2:
		var hero:int=sim.selected if side==0 else opponent
		var m:Node3D=app.art.models[hero]
		var ratio:float=Art.RATIO[hero]
		var to_center:=1. if side==0 else -1.
		var dz:float=(pad if side==0 else rival)*.00545
		var won:bool=points.x>points.y if side==0 else points.y>points.x
		var cheering:bool=hockey_cheer[side]>0. or (phase=="end" and won)
		var conceding:bool=not cheering and (hockey_concede[side]>0. or (phase=="end" and not won))
		var swing:float=sin(hockey_hit[side]*PI)
		var bob:=sin(elapsed*3.2+side)*.8
		var angle:=to_center*PI*.5
		var pos:=Vector3(HK_CENTER.x-to_center*(2.194+.204*ratio),HK_PLAT_Y,HK_CENTER.z+dz-.091*ratio)
		# 两侧都用靠镜头的爪握拍，另一只保持平衡。挥拍时身体和手向前送，脚跟留在踏板上。
		var ball:=HK_CENTER+Vector3(puck.x*.00514,0.,puck.y*.00545)
		var yaw:=clampf(wrapf(atan2(ball.x-pos.x,ball.z-pos.z)-angle,-PI,PI),-.62,.62)
		var look:float=yaw*.36-to_center*(.26 if phase=="play" else .49)
		var pitch:float=(.012 if phase=="play" else -.09)+.062*swing+.009*bob+(-.115 if cheering else (.125 if conceding else 0.))
		var motion:={}
		var lean:=4.+swing*5.
		if hero!=4:
			motion.body=Transform3D(Basis(Vector3.RIGHT,.055+.048*swing),Vector3(0.,bob,lean))
			motion.head=Transform3D(Basis(Vector3.UP,look)*Basis(Vector3.RIGHT,pitch),Vector3(0.,bob*1.5,lean))
		else:
			motion.head=Transform3D(Basis(Vector3.UP,look*.5)*Basis(Vector3.RIGHT,pitch*.69),Vector3(0.,bob,lean*.4))
		var palm:String="left_hand" if side==0 else "right_hand"
		var free:String="right_hand" if side==0 else "left_hand"
		motion[palm]=Transform3D(Basis.IDENTITY,Vector3(to_center*(31. if hero==4 else 34.),(-5. if hero==4 else 6.)+5.*swing,(112. if hero==4 else 42.)+swing*8.))
		var wave:=sin(elapsed*9.+side)
		motion[free]=Transform3D(Basis.IDENTITY,Vector3(-3.*to_center,28.+wave*7. if cheering else (1. if conceding else 10.+bob),21. if cheering else -9.))
		var moving:float=hockey_move[side] if phase=="play" else 0.
		if moving>.01:
			var stride:=sin(elapsed*15.+side*PI)*moving
			motion.left_foot=Transform3D(Basis.IDENTITY,Vector3(stride*3.,maxf(0.,stride)*6.,0.))
			motion.right_foot=Transform3D(Basis.IDENTITY,Vector3(-stride*3.,maxf(0.,-stride)*6.,0.))
		app.art.wear(hero,int(sim.people[hero].look))
		m.transform=Transform3D(Basis(Vector3.UP,angle+yaw*.07).scaled(Vector3.ONE*Art.Cast.HOME_UNIT*ratio),pos)
		m.animate(motion,"laugh" if cheering else ("worry" if conceding else ("grin" if swing>.35 else "smile")),elapsed,false)
		var top:=HK_CENTER+Vector3(-to_center*1.648,1.111,dz)
		hockey_stage.place(side,m.parts[palm].global_position,top,pos,ratio)
		app.art.shadows[hero].position=pos+Vector3.UP*.009

func hockey_ticket()->void:
	box(130,559,1020,201,Color("1324348c"),14.)
	box(130,552,1020,201,INK,14.)
	for x in [131,1149]:
		for j in 10:draw_circle(Vector2(x,563+j*19),4.5,GOLD)
	box(210,32,860,84,INK,12)
	machine_button(1176,56,160,"离开" if app.ui.phone else "Esc  离开",KEY_ESCAPE)
	var me_name:String=Sim.HEROES[sim.selected]
	var opp_name:String=Sim.HEROES[hockey_right_hero()]
	if phase=="end":
		ink(640,58,best_line(),22 if app.ui.phone else 19,ICE,true)
		ink(640,94,finish_cheer if finish_cheer!="" else "%s（你）  对  %s（人机）"%[me_name,opp_name],22,GOLD if finish_cheer!="" else PAPER,true)
		ink(640,592,grade,24 if challenge else 30,GOLD,true)
		ink(640,638,"本局 +%d 张奖券      ·      共 %d 张奖券"%[reward,balance("tickets")]+coin_text(),24,PAPER)
		machine_button(295,712,210,"再来一次" if app.ui.phone else "空格 再来一次",KEY_SPACE,true)
		machine_button(535,712,190,"换对手" if app.ui.phone else "Tab 换对手",KEY_TAB)
		machine_button(760,712,160,"拍照" if app.ui.phone else "P 拍照",KEY_P)
		machine_button(990,712,180,"离开",KEY_ESCAPE)
		return
	ink(640,58,best_line(),22 if app.ui.phone else 19,ICE,true)
	ink(640,94,"%s（左端·你）    对    %s（右端·人机）"%[me_name,opp_name],22,GOLD,true)
	ink(640,588,"气垫球   ·   "+("进阶 · 雪夜快攻" if challenge else "经典对打"),27,GOLD,true)
	var keys:="按住 ▲ 或 ▼" if app.ui.phone else "按 W / S 或 ↑ / ↓"
	var rule:="先得 5 分获胜，每球加速，胜方得 5 张奖券" if challenge else "先得 3 分获胜"
	ink(640,624,keys+" 移动左端蓝拍，"+rule,22 if app.ui.phone else 20,PAPER)
	ink(640,656,hockey_opp_note(),21 if app.ui.phone else 18,ICE)
	machine_button(265,712,150,"经典" if app.ui.phone else "1  经典",KEY_1,not challenge)
	machine_button(445,712,150,"进阶" if app.ui.phone else "2  进阶",KEY_2,challenge)
	machine_button(665,712,210,"换对手" if app.ui.phone else "Tab 换对手",KEY_TAB)
	machine_button(965,712,270,("开始挑战" if challenge else "开始") if app.ui.phone else ("空格 开始挑战" if challenge else "空格 开始"),KEY_SPACE,true)

func hockey_play_hud()->void:
	box(343,23,594,78,Color("081d2ac0"),16)
	box(343,18,594,78,INK,16)
	ink(640,55,"·",33,PAPER,true)
	for side in 2:
		var sign_x:=-1. if side==0 else 1.
		var x:=640.+sign_x*50.
		var hero:int=sim.selected if side==0 else hockey_right_hero()
		var col:=Color("78e6fa") if side==0 else Color("ff9b86")
		var beat:=0. if app.ui.motion_off else maxf(.0,(float(hockey_cheer[side])-.94)/.66)
		draw_texture_rect_region(app.ui.Paper.FACE,Rect2(640.+sign_x*252.-32.,24.,64.,64.),Rect2(hero*192,0,192,192))
		ink(640.+sign_x*150.,54,Sim.HEROES[hero],25,col,true)
		for j in hockey_target():
			var won:bool=j<points[side]
			draw_circle(Vector2(640.+sign_x*(120.+j*15.),81.),4.3,GOLD if won else Color(col,.32),true,-1,true)
		ink(x,56.-6.*sin(beat*PI),str(points[side]),34+int(9.*sin(beat*PI)),GOLD,true)
		if beat>0.:
			for j in 8:
				var v:=Vector2.UP.rotated(j*TAU/8.)
				var tip:=Vector2(x,56.)+v*(56.-28.*beat)
				draw_line(tip-v*10.,tip,Color(GOLD,beat),3.,true)
	if challenge:
		box(277,108,726,49,INK,10)
		ink(640,132,hockey_status(),22 if app.ui.phone else 19,GOLD,true)
	machine_button(1176,58,152,"离开" if app.ui.phone else "Esc  离开",KEY_ESCAPE)
	var tdir:int=hockey_touch_dir()
	var up_on:bool=directions.has(KEY_W) or directions.has(KEY_UP) or tdir<0
	var dn_on:bool=directions.has(KEY_S) or directions.has(KEY_DOWN) or tdir>0
	machine_button(112,680,157,"▲ 上移",KEY_W,up_on and not paused)
	machine_button(290,680,157,"▼ 下移",KEY_S,dn_on and not paused)
	machine_button(990,680,157,"继续" if paused else "暂停",KEY_SPACE,paused)
	machine_button(1168,680,157,"重赛",KEY_R,false)
	box(134,734,1012,55,Color("0f233bc7"),10.)
	var usage:="守住左端蓝拍，按住 ▲ 或 ▼ 移动，沿两键滑动可以换向" if app.ui.phone else "左端蓝拍   ·   W / S 或 ↑ / ↓ 移动    ·    空格暂停    ·    R 重赛    ·    Esc 离开"
	ink(640,762,usage,23 if app.ui.phone else 19,PAPER,true)

func claw()->float:return sin(t*(2.2 if axis==0 else 2.84))

const PAUSE_KEYS:={
	Rect2(355,471,180,68):KEY_SPACE,
	Rect2(550,471,180,68):KEY_R,
	Rect2(745,471,180,68):KEY_ESCAPE,
}

func toggle_pause()->void:
	if not active or phase not in ["play","loading"]:return
	paused=not paused
	_reset_scenic_press()
	track.stream_paused=paused
	clear_hockey_holds()
	claw_touch=-1
	# 输入先于下一帧绘制。即时切换整套热区，防止旧按键穿透暂停页。
	if paused:
		play_buttons=buttons
		buttons=PAUSE_KEYS.duplicate()
	else:
		buttons=play_buttons
		play_buttons={}
	queue_redraw()

func _take_scenic_photo()->void:
	if app.snapping:return
	shutter_flash=.34
	photo_count_before=sim.days.photos.size()
	photo_pending=true
	photo_was_snapping=false
	app.take_photo()
	if app.snapping:
		photo_was_snapping=true
	else:
		photo_pending=false
		if app.ui.notice_text=="请在图形试玩中拍照" or app.ui.notice_text.begins_with("相片保存失败"):
			scenic_receipt=app.ui.notice_text
			scenic_receipt_time=2.6

func _scenic_button_rect(key:int)->Rect2:
	for rect in buttons:
		if int(buttons[rect])==key:
			var r:Rect2=rect
			return r
	return Rect2()

func _scenic_pointer(e:InputEvent)->bool:
	var inv:=get_global_transform_with_canvas().affine_inverse()
	var at:Vector2=Vector2.ZERO
	if e is InputEventScreenDrag:
		if scenic_press_key!=0 and scenic_touch_id==e.index:
			at=inv*e.position
			scenic_press_inside=_scenic_button_rect(scenic_press_key).has_point(at)
			queue_redraw()
		return true
	if e is InputEventMouseMotion:
		if scenic_press_key!=0 and scenic_touch_id==-1:
			at=inv*e.position
			scenic_press_inside=_scenic_button_rect(scenic_press_key).has_point(at)
			queue_redraw()
		return true
	if e is InputEventScreenTouch and (not e.pressed or e.canceled):
		if scenic_touch_id==e.index:
			at=inv*e.position
			var touch_ev:=e as InputEventScreenTouch
			var leave_now:bool=scenic_press_key==KEY_ESCAPE and not touch_ev.canceled and scenic_press_inside and _scenic_button_rect(KEY_ESCAPE).has_point(at)
			_reset_scenic_press()
			queue_redraw()
			if leave_now:leave()
		return true
	if e is InputEventMouseButton and not e.pressed:
		if e.button_index==MOUSE_BUTTON_LEFT and scenic_touch_id==-1:
			at=inv*e.position
			var mouse_leave_now:bool=scenic_press_key==KEY_ESCAPE and scenic_press_inside and _scenic_button_rect(KEY_ESCAPE).has_point(at)
			_reset_scenic_press()
			queue_redraw()
			if mouse_leave_now:leave()
		return true
	if (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT):
		if scenic_touch_id!=-2 or app.snapping:return true
		at=inv*e.position
		var key:=0
		for rect in buttons:
			var r:Rect2=rect
			if r.has_point(at):
				key=int(buttons[rect])
				break
		if key==KEY_ESCAPE or key==KEY_SPACE:
			scenic_touch_id=e.index if e is InputEventScreenTouch else -1
			scenic_press_key=key
			scenic_press_inside=true
			if key==KEY_SPACE:start()
			queue_redraw()
		return true
	return false

func command(e:InputEvent)->void:
	if not active:return
	if e.device==InputEvent.DEVICE_ID_EMULATION:return
	if _is_scenic() and _scenic_pointer(e):return
	if app.snapping:return
	if e is InputEventScreenTouch and (not e.pressed or e.canceled):
		hockey_touch_hold.erase(e.index)
		if e.index==claw_touch:claw_touch=-1
		return
	if station=="气垫球":
		if e is InputEventScreenDrag:
			if hockey_touch_hold.has(e.index):
				hockey_touch_hold[e.index]=hockey_hold_key_at(get_global_transform_with_canvas().affine_inverse()*e.position)
			return
		if e is InputEventMouseButton and not e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			hockey_mouse_hold=0
			return
		if e is InputEventMouseMotion and hockey_mouse_hold!=0:
			hockey_mouse_hold=hockey_hold_key_at(get_global_transform_with_canvas().affine_inverse()*e.position)
			return
	var key:=0
	if (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT):
		var at:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
		for rect in buttons:
			if rect.has_point(at):
				key=buttons[rect]
				break
		if station=="气垫球" and phase=="play" and not paused and key in [KEY_W,KEY_S,KEY_UP,KEY_DOWN]:
			if e is InputEventScreenTouch:hockey_touch_hold[e.index]=key
			else:hockey_mouse_hold=key
			return
	elif e is InputEventKey:
		if e.echo:return
		key=e.keycode
		if not e.pressed:
			directions.erase(key)
			return
		directions[key]=true
	else:return
	if picker.command(self,key):return
	if key==KEY_ESCAPE:leave();return
	if paused:
		if key==KEY_SPACE:toggle_pause()
		elif key==KEY_R and phase=="play":start()
		return
	if phase=="loading":return
	if key==KEY_P and phase!="play":
		if _is_scenic():_take_scenic_photo()
		else:app.take_photo()
		return
	if phase!="play":
		if station=="气垫球":
			if key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:start()
			elif key==KEY_R and phase=="end":start()
			elif key==KEY_1:challenge=false
			elif key==KEY_2:challenge=true
			elif key==KEY_TAB:hockey_next_opponent(1)
			elif key==KEY_Q or key==KEY_RIGHT:hockey_next_opponent(1)
			elif key==KEY_LEFT:hockey_next_opponent(-1)
			queue_redraw()
			return
		if key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:start()
		elif challenge_ready() and key==KEY_1:challenge=false
		elif challenge_ready() and key==KEY_2:challenge=true
		elif key in [KEY_1,KEY_2,KEY_3] and (key==KEY_1 or partner):mode=key-KEY_1
		elif key==KEY_TAB and partner:partner=1+partner%(cast.size()-1)
		elif key==KEY_E:easy=not easy
		elif key in [KEY_LEFT,KEY_RIGHT]:
			offset=clampi(offset+(10 if key==KEY_RIGHT else -10),-200,200)
			sim.arcade.delay=offset
		return
	if key==(KEY_P if station=="抓娃娃" else KEY_SPACE):toggle_pause();return
	if station=="气垫球" and key==KEY_R:start();return
	if is_music():
		if key in [KEY_D,KEY_F,KEY_J,KEY_K]:strike(int(key in [KEY_J,KEY_K]),key in [KEY_F,KEY_K])
	elif station=="抓娃娃" and key in [KEY_SPACE,KEY_ENTER]:
		if e is InputEventScreenTouch:
			if claw_touch>=0:return
			claw_touch=e.index
		if axis==0:
			locked=claw()
			axis=1
			t=0.
		elif axis==1:
			end_claw=claw()
			axis=2
			caught=absf(locked)+absf(end_claw)<.8

func pose()->void:
	if station=="观景窗" and app.art.windows.pedestrians:
		app.art.windows.pedestrians.advance(elapsed)
	if station=="气垫球":
		pose_hockey()
		return
	var players:=[sim.selected]
	var garden:=station=="静雪花园"
	var feet:=PackedVector4Array()
	if garden:feet.resize(5)
	if mode and partner:players.append(cast[partner])
	var j:=0
	for i in sticks.size():sticks[i].visible=is_music() and i<players.size()*2
	for i in cast:
		var m:Node3D=app.art.models[i]
		var shadow:Node3D=app.art.shadows[i]
		var lane:=players.find(i)
		var pos:Vector3=sim.at(i)
		var angle:=0.
		var motion:={}
		var swing:=sin(elapsed*5.236+i*.68)
		var jump:=0.
		var cel:="smile"
		if is_music() and lane>=0:
			var pulse:float=lifted[lane]
			pos=Vector3(-51.48+4.96*lane,5.076,-65.86)
			angle=PI
			cel="laugh" if pulse>.1 else "smile"
			for hand in 2:
				var sign_x:=hand*2.-1.
				var up:=1.-pulse
				motion["right_hand" if hand else "left_hand"]=Transform3D(Basis.IDENTITY,Vector3(0,15.+up*27.,39.))
				var stick:Node3D=sticks[lane*2+hand]
				stick.position=pos+Vector3(-sign_x*.328,.492+up*.12,-.213)*Art.RATIO[i]
				stick.rotation.x=-.57-.53*pulse
			motion.head=Transform3D(Basis(Vector3.RIGHT,pulse*.16-.08),Vector3.UP*3.*swing)
		elif is_music() or station in ["合影亭","静雪花园","街角歇脚处"]:
			if is_music():pos=Vector3(-49+(j-(cast.size()-players.size()-1)*.5)*1.13,5.076,-65.3+(j%2)*.46)
			else:
				if station=="静雪花园":
					pos=_garden_spot(j)
					angle=PI+.365
				else:
					var home:=Vector3(-24.52,.062,-36.8) if station=="街角歇脚处" else Vector3(-60,.075,-55.92)
					pos=home+Vector3((j-(cast.size()-1)*.5)*1.045,0,-.23*(j%2))
					angle=PI
			j+=1
			jump=.094*absf(swing)
			if garden:
				# 波浪起跳之间回到石面。关动效或刚进机位时站稳。
				var bounce:float=elapsed*5.236-i*.68
				jump=0. if app.ui.motion_off or bounce<=0. else .094*maxf(0.,sin(bounce))
				feet[i]=Vector4(pos.x,jump,pos.z,Art.RATIO[i])
			motion.head=Transform3D(Basis(Vector3.BACK,.088*swing),Vector3.ZERO)
			motion.right_hand=Transform3D(Basis.IDENTITY,Vector3(8.,24.+13.*swing,27.))
			cel="beam"
		else:
			m.hide()
			shadow.hide()
			continue
		m.show()
		# 花园只用石面上的脚影，避免抬起的软影片和地面阴影重叠。
		shadow.visible=not garden
		shadow.position=pos+Vector3.UP*.012
		m.position=pos+Vector3.UP*jump
		m.rotation.y=angle
		m.animate(motion,cel,elapsed,false)
	if garden:app.surface.set_shader_parameter("contact_points",feet)

func box(x:float,y:float,w:float,h:float,c:Color,r:=8.)->void:
	var style:=StyleBoxFlat.new()
	style.set_corner_radius_all(int(r))
	style.bg_color=c
	draw_style_box(style,Rect2(x,y,w,h))

func ink(x:float,y:float,value:String,pt:=20,col:=PAPER,heavy:=false)->void:
	var font:Font=app.ui.bold if heavy else app.ui.regular
	var width:=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	draw_string(font,Vector2(roundf(x-width*.5),roundf(y+pt*.34)),value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,col)

func tag(x:float,y:float,w:float,label:String,key:int,on:=false)->void:
	var area:=Rect2(x-w*.5,y-20,w,40)
	buttons[area]=key
	var over:=area.has_point(get_local_mouse_position())
	box(area.position.x,y-20,w,40,GOLD if over else RED if on else PAPER,6.)
	ink(x,y,label,17,PAPER if on and not over else INK,true)

func snow_star(x:float,y:float,r:float,c:Color)->void:
	var pos:=Vector2(x,y)
	for i in 6:
		var arm:=Vector2.UP.rotated(i*PI/3.)*r
		draw_line(pos,pos+arm,c,2.5,true)
		for q in [-1,1]:draw_line(pos+arm*.55,pos+arm*.55+arm.rotated(q*.78)*.36,c,2.,true)

func plush_total()->int:
	var total:=0
	for i in TOYS.size():
		if balance("plush_%d"%i)>0:total+=1
	return total

func exchange_ticket()->void:
	box(179,588,922,186,Color("fff6e6"),16.)
	machine_button(1176,63,153,"离开" if app.ui.phone else "Esc  离开",KEY_ESCAPE)
	ink(640,627,"奖品柜    ·    玩偶收集 %d / %d"%[plush_total(),TOYS.size()],26,INK,true)
	box(210,665,860,2,Color("e6d9c7"),0)
	ink(467,720,grade if grade!="" else "雪花小夜灯   6 张奖券     /     持有 %d 张"%balance("tickets"),22,Color("615448"))
	machine_button(903,719,284,"兑换" if app.ui.phone else "空格   兑换",KEY_SPACE,true)

func machine_button(x:float,y:float,w:float,label:String,key:int,on:=false)->void:
	var area:=Rect2(x-w*.5,y-34.,w,68.)
	buttons[area]=key
	box(area.position.x,area.position.y,w,68.,Color("a74339") if on else Color("efe5cf"),9.)
	ink(x,y,label,24,Color.WHITE if on else INK,true)

func machine_ticket()->void:
	var title:String=TOYS[machine_id]
	var again:=phase=="end"
	var hint:="再玩一次" if again else "开始挑战" if challenge else "开始"
	box(180,582,920,194,Color("fff6e6"),15)
	box(210,678,860,2,Color("e6d9c7"),0)
	machine_button(1176,63,153,"离开" if app.ui.phone else "Esc  离开",KEY_ESCAPE)
	if again:
		ink(640,615,grade,29,INK,true)
		ink(640,653,"本局 +%d 张奖券    ·    %s × %d    ·    已收集 %d / %d 款"%[reward,title,balance("plush_%d"%machine_id),plush_total(),TOYS.size()]+(coin_text() if coin_gain>0 or coin_blocked else "    手帐 › 房间布置" if reward>0 else ""),22,Color("844536"))
		machine_button(343,727,212,"拍照",KEY_P)
		machine_button(569,727,212,"回到大厅",KEY_ESCAPE)
	else:
		var owned:=balance("plush_%d"%machine_id)
		ink(640,616,title+"   ·   %02d 号机"%[machine_id+1]+("    已收集 ×%d"%owned if owned>0 else ""),29,INK,true)
		ink(640,654,challenge_info() if challenge else "先定左右，再定前后。两次都瞄准金色区域。",21,Color("615448"))
		machine_button(343,727,212,"经典",KEY_1,not challenge)
		machine_button(569,727,212,"三星连抓",KEY_2,challenge)
		if challenge:ink(640,65,best_line(),21,PAPER,true)
	machine_button(893,727,326,hint if app.ui.phone else "空格   "+hint,KEY_SPACE,true)

# 手机版复用键位分发。先从按钮上读懂怎么敲，再拿两个拇指玩。
func touch_ticket()->void:
	machine_button(1176,61,154,"离开",KEY_ESCAPE)
	if is_music() and phase!="end":
		box(114,542,1052,235,INK,20.)
		machine_button(245,597,180,"独奏",KEY_1,mode==0)
		if partner:
			machine_button(459,597,204,"同伴轮奏",KEY_2,mode==1)
			machine_button(681,597,198,"同屏双人",KEY_3,mode==2)
			machine_button(973,597,332,"换搭档   ·   "+Sim.HEROES[cast[partner]],KEY_TAB)
		else:ink(735,597,"带上伙伴来，就能一起敲啦。",23,GOLD)
		ink(640,655,"雪花落进圆圈时，点鼓心。" if easy else "等音符落进圆圈。雪花点鼓心，蓝环点鼓边。",22,PAPER)
		machine_button(292,720,272,"只敲鼓心" if easy else "鼓心和鼓边",KEY_E,easy)
		machine_button(508,720,82,"−",KEY_LEFT)
		ink(663,720,"校准  %+d ms"%offset,22,GOLD)
		machine_button(818,720,82,"+",KEY_RIGHT)
		machine_button(1014,720,236,"开始演奏",KEY_SPACE,true)
		return
	box(153,551,974,220,INK,20.)
	if phase=="end":
		ink(640,587,grade,27,GOLD,true)
		ink(640,625,"本局 +%d 张    ·    共 %d 张奖券"%[reward,balance("tickets")]+coin_text(),22)
		if finish_cheer!="":ink(640,655,finish_cheer,20,ICE)
		machine_button(374,718,226,"再来一次",KEY_SPACE,true)
		machine_button(640,718,226,"拍照",KEY_P)
		machine_button(906,718,226,"回到机台",KEY_ESCAPE)
		return
	var cocoa:=station=="街角歇脚处"
	ink(640,598,station,29,GOLD,true)
	var desc:="热可可 5 枚萝卜币  ·  现有 %d 枚"%sim.bag.money if cocoa else "和伙伴一起拍一张，放进冬日手帐吧。"
	ink(640,647,grade if grade!="" else desc,23)
	if cocoa:
		machine_button(488,717,258,"买热可可",KEY_SPACE,true)
		machine_button(792,717,258,"合影",KEY_P)
	else:machine_button(640,717,288,"拍照",KEY_SPACE,true)

func _scenic_safe_rect()->Rect2:
	var vs:Vector2=get_viewport().get_visible_rect().size
	var touch=app.ui.touch
	var side:float=maxf(18.,float(touch.pad)) if app.ui.phone else 20.
	var top:float=maxf(12.,float(touch.safe_top)) if app.ui.phone else 18.
	var bottom:float=maxf(12.,float(touch.safe_bottom)) if app.ui.phone else 20.
	var inv:=get_global_transform_with_canvas().affine_inverse()
	var a:Vector2=inv*Vector2(side,top)
	var b:Vector2=inv*Vector2(vs.x-side,vs.y-bottom)
	return Rect2(a,b-a).abs()

func _place_scenic_icon(icon:Control,center:Vector2,side:float,tint:=Color.WHITE)->void:
	var target:=Vector2(side,side)
	var at:=Vector2(roundf(center.x-side*.5),roundf(center.y-side*.5))
	if icon.position!=at:icon.position=at
	if icon.size!=target:
		icon.size=target
		icon.pivot_offset=target*.5
		icon.queue_redraw()
	if icon.modulate!=tint:icon.modulate=tint
	if not icon.visible:icon.show()

func _viewfinder_corners(r:Rect2)->void:
	var length:=24.
	var corners:=[[Vector2(1,1),r.position],[Vector2(-1,1),Vector2(r.end.x,r.position.y)],[Vector2(1,-1),Vector2(r.position.x,r.end.y)],[Vector2(-1,-1),r.end]]
	for pair in corners:
		var dir:Vector2=pair[0]
		var p:Vector2=pair[1]
		for stroke in [[4.,Color(.09,.23,.19,.13)],[2.,Color(1.,.96,.87,.42)]]:
			var col:Color=stroke[1]
			var w:float=stroke[0]
			draw_line(p,p+Vector2(dir.x*length,0),col,w,true)
			draw_line(p,p+Vector2(0,dir.y*length),col,w,true)

func _scenic_desc()->String:
	if station=="观景窗":return "只拍窗外风景"
	var partner_in_frame:bool=(app.photo_subjects()&~(1<<sim.selected))!=0
	if station=="合影亭":
		return "和一起来的伙伴合影" if partner_in_frame else "单人留念 · 也可带伙伴同拍"
	return "在雪花拱门前和伙伴合影" if partner_in_frame else "在雪花拱门前单人留念"

func scenic_ticket()->void:
	var sr:=_scenic_safe_rect()
	var phone:bool=app.ui.phone
	var vs:Vector2=get_viewport().get_visible_rect().size
	var narrow:bool=vs.x/maxf(1.,vs.y)<1.72
	var leave_w:float=(164. if phone else 178.) if narrow else (176. if phone else 194.)
	var leave_h:=74.
	var leave_rect:=Rect2(Vector2(sr.end.x-leave_w-10.,sr.position.y+12.),Vector2(leave_w,leave_h))
	var tag_w:=minf(296.,maxf(250.,sr.size.x-leave_w-76.)) if narrow else minf(368.,maxf(270.,sr.size.x-leave_w-76.))
	var tag_rect:=Rect2(Vector2(sr.position.x+12.,sr.position.y+12.),Vector2(tag_w,80.))
	var shutter_w:float=((208. if phone else 236.) if narrow else (312. if phone else 328.))
	var shutter_h:=88.
	var shutter_rect:=Rect2(Vector2(sr.end.x-shutter_w-10.,sr.end.y-shutter_h-12.),Vector2(shutter_w,shutter_h))
	buttons[leave_rect]=KEY_ESCAPE
	buttons[shutter_rect]=KEY_SPACE
	_viewfinder_corners(sr)

	# 左上轻量布签：小图标、标题和与成片一致的说明。
	draw_style_box(UIStyle.style("tag"),tag_rect)
	var icon_center:=Vector2(tag_rect.position.x+42.,tag_rect.get_center().y)
	draw_circle(icon_center,25.5,UIStyle.CREAM,true,-1.,true)
	draw_circle(icon_center,25.5,Color(UIStyle.GOLD,.75),false,1.4,true)
	_place_scenic_icon(scenic_tag_icon,icon_center,38.)
	var text_x:=tag_rect.position.x+79.
	var text_w:=tag_rect.end.x-18.-text_x
	UIStyle.text(self,UIStyle.Marker,station,Rect2(text_x,tag_rect.position.y+8.,text_w,35.),26.,UIStyle.PAPER,HORIZONTAL_ALIGNMENT_LEFT,20)
	draw_line(Vector2(text_x,tag_rect.position.y+45.),Vector2(tag_rect.end.x-20.,tag_rect.position.y+45.),Color(UIStyle.GOLD,.34),1.,true)
	UIStyle.text(self,UIStyle.RoundFace,_scenic_desc(),Rect2(text_x,tag_rect.position.y+47.,text_w,26.),16.,Color("f6e8ca"),HORIZONTAL_ALIGNMENT_LEFT,13)

	# 右上离开：按住预览，滑出取消，松手确认。键盘 Esc 仍即按即退。
	var leave_cancel:bool=scenic_press_key==KEY_ESCAPE and not scenic_press_inside
	var leave_down:bool=scenic_press_key==KEY_ESCAPE and scenic_press_inside
	var leave_over:bool=scenic_press_key==0 and leave_rect.has_point(get_local_mouse_position())
	var leave_style:="cancel" if leave_cancel else ("press" if leave_down else ("paper_hover" if leave_over else "paper"))
	draw_style_box(UIStyle.style(leave_style),leave_rect)
	var shift:=Vector2(0.,2.) if leave_down and not leave_cancel else Vector2.ZERO
	_place_scenic_icon(scenic_back_icon,Vector2(leave_rect.position.x+31.,leave_rect.get_center().y)+shift,32.,Color(.68,.66,.62) if leave_cancel else Color.WHITE)
	var leave_label:="取消退出" if leave_cancel else ("离开" if phone else "Esc   离开")
	UIStyle.text(self,UIStyle.Marker,leave_label,Rect2(leave_rect.position.x+52.+shift.x,leave_rect.position.y+shift.y,leave_rect.size.x-64.,leave_h),24. if (phone or leave_cancel) else 21.,UIStyle.MUTED_INK if leave_cancel else UIStyle.PINE_DEEP,HORIZONTAL_ALIGNMENT_LEFT,17)

	# 右下快门：奶油胶囊配松绿环与浆果快门芯，按下即拍并保留短暂按压反馈。
	var shutter_down:bool=(scenic_press_key==KEY_SPACE and scenic_press_inside) or shutter_flash>0.
	var shutter_over:bool=scenic_press_key==0 and shutter_flash<=0. and shutter_rect.has_point(get_local_mouse_position())
	var shutter_style:="shutter_press" if shutter_down else ("shutter_hover" if shutter_over else "shutter")
	draw_style_box(UIStyle.style(shutter_style),shutter_rect)
	var s_shift:=Vector2(0.,2.) if shutter_down else Vector2.ZERO
	var disc:=Vector2(shutter_rect.position.x+45.,shutter_rect.get_center().y)+s_shift
	draw_arc(disc,29.,0.,TAU,48.,Color(UIStyle.GOLD_DEEP,.75),1.5,true)
	draw_circle(disc,26.5,UIStyle.PINE,true,-1.,true)
	draw_circle(disc,23.5,UIStyle.PAPER,true,-1.,true)
	draw_circle(disc,18.5 if shutter_down else 20.,UIStyle.BERRY_PRESS if shutter_down else UIStyle.BERRY,true,-1.,true)
	draw_circle(disc+Vector2(-5.5,-6.),2.2,Color(1.,.92,.86,.52),true,-1.,true)
	var shutter_label:="拍照" if phone else "空格   拍照"
	UIStyle.text(self,UIStyle.Marker,shutter_label,Rect2(shutter_rect.position.x+87.+s_shift.x,shutter_rect.position.y+s_shift.y,shutter_rect.size.x-105.,shutter_h),29. if phone else 25.,UIStyle.PINE_DEEP,HORIZONTAL_ALIGNMENT_LEFT,19)

	if scenic_receipt_time>0. and scenic_receipt!="":
		var fail:bool="失败" in scenic_receipt or "请先" in scenic_receipt
		var rw:=clampf(UIStyle.RoundFace.get_string_size(scenic_receipt,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+68.,236.,minf(540.,sr.size.x*.52))
		var rr:=Rect2(Vector2(sr.position.x+14.,sr.end.y-58.),Vector2(rw,46.))
		draw_style_box(UIStyle.style("receipt"),rr)
		var dot:=Vector2(rr.position.x+24.,rr.get_center().y)
		draw_circle(dot,10.,UIStyle.BERRY if fail else UIStyle.GOLD,true,-1.,true)
		if fail:
			draw_line(dot+Vector2(-3.,-3.),dot+Vector2(3.,3.),UIStyle.PAPER,2.,true)
			draw_line(dot+Vector2(3.,-3.),dot+Vector2(-3.,3.),UIStyle.PAPER,2.,true)
		else:
			draw_polyline(PackedVector2Array([dot+Vector2(-4.,0),dot+Vector2(-1.,3.5),dot+Vector2(4.5,-3.5)]),UIStyle.PINE_DEEP,2.,true)
		UIStyle.text(self,UIStyle.RoundFace,scenic_receipt,Rect2(rr.position.x+43.,rr.position.y,rw-55.,rr.size.y),16.,UIStyle.PAPER,HORIZONTAL_ALIGNMENT_LEFT,12)

func ticket()->void:
	if station=="气垫球":
		hockey_ticket()
		return
	if station=="兑换台":
		exchange_ticket()
		return
	if station=="抓娃娃":
		machine_ticket()
		return
	if app.ui.phone:
		touch_ticket()
		return
	box(130,559,1020,201,Color("1324348c"),14.)
	box(130,552,1020,201,INK,14.)
	for x in [131,1149]:
		for j in 10:draw_circle(Vector2(x,563+j*19),4.5,GOLD)
	for x in [181,1099]:
		snow_star(x,608,21.,GOLD)
		snow_star(x,688,12.,PAPER)
	draw_dashed_line(Vector2(206,658),Vector2(1074,658),Color("ffdaa566"),1.5,7.)
	tag(1178,47,152,"Esc   离开",KEY_ESCAPE)
	if phase=="end":
		ink(640,590,grade,29,GOLD,true)
		ink(640,630,"本局  +%d 张      ·      共 %d 张奖券"%[reward,balance("tickets")]+coin_text(),19)
		if finish_cheer!="":ink(640,667,finish_cheer,17,ICE,true)
		tag(437,702,184,"空格   再来一次",KEY_SPACE,true)
		tag(640,702,177,"P   拍照",KEY_P)
		tag(846,702,186,"Esc   回到机台",KEY_ESCAPE)
		return
	if is_music():
		tag(294,594,126,"1   独奏",KEY_1,mode==0)
		if partner:
			tag(453,594,166,"2   同伴轮奏",KEY_2,mode==1)
			tag(644,594,178,"3   同屏双人",KEY_3,mode==2)
			tag(857,594,206,"Tab   "+Sim.HEROES[cast[partner]],KEY_TAB)
		else:ink(658,594,"带上伙伴来这里，就能轮流领奏了",18,GOLD)
		ink(640,636,"雪花落到圆圈时敲击     ·     D  鼓心      F  鼓边"+("       /       J  鼓心      K  鼓边" if mode==2 else ""),18)
		tag(319,702,185,"E   "+("只敲鼓心" if easy else "鼓心与鼓边"),KEY_E,easy)
		ink(607,702,"←  校准  %+d ms  →"%offset,18,GOLD)
		tag(918,702,216,"空格   开始演奏",KEY_SPACE,true)
	elif challenge_ready():
		ink(640,590,station+"   ·   "+("进阶挑战" if challenge else "经典模式"),28,GOLD,true)
		ink(640,631,challenge_info() if challenge else "你守左边。按 W / S 移动球拍，先得三分获胜。",17)
		ink(640,668,best_line(),17,ICE)
		tag(319,712,162,"1   经典",KEY_1,not challenge)
		tag(489,712,162,"2   进阶",KEY_2,challenge)
		tag(876,712,262,"空格   "+("开始挑战" if challenge else "开始"),KEY_SPACE,true)
	else:
		var text:Dictionary={"街角歇脚处":"热可可 5 枚萝卜币  ·  现有 %d 枚  /  P 合影"%sim.bag.money,"静雪花园":"在雪花拱门前，和身边的伙伴一起拍张照吧。","抓娃娃":"先定左右，再定前后。让两个夹子都停在金色区域。","合影亭":"把今天一起来玩的伙伴拍进冬日手帐。","观景窗":"从二楼长窗回望整条商店街。","气垫球":"你守左边。按 W / S 移动球拍，先得三分获胜。","兑换台":"雪花小夜灯    /    6 张奖券     ·     现有 %d 张"%balance("tickets")}
		ink(640,590,station,28,GOLD,true)
		ink(640,633,grade if grade!="" else text[station],19)
		var verb:="购买热可可" if station=="街角歇脚处" else "拍照" if station in ["合影亭","观景窗","静雪花园"] else "兑换" if station=="兑换台" else "开始"
		tag(640,704,257,"空格   "+verb,KEY_SPACE,true)

func lanes()->void:
	if song.song_id!=Songs.SNOW:
		var cue:="准备"
		if t>=24.:cue="轮流接拍" if song.song_id==Songs.RIVER else "留心错拍"
		elif t>=14.4:cue="听回应" if mode!=2 else "二号鼓领奏"
		elif t>=4.8:cue="一号鼓领奏"
		if t>=36.6:cue="一起收尾"
		box(426,51,428,60,INK,10.)
		ink(640,81,"《%s》　·　%s"%[Songs.title(song.song_id),cue],22,GOLD,true)
	box(398,643,484,79,Color("112d3aed"),11)
	ink(502,678,"%06d"%song.score,30,GOLD,true)
	ink(765,678,"%d  连击"%song.combo,25,PAPER,true)
	draw_line(Vector2(425,709),Vector2(855,709),Color("425465"),4.)
	draw_line(Vector2(425,709),Vector2(425+430*minf(t/song.duration,1.),709),GOLD,4.)
	for lane in (1 if mode==0 else 2):
		var x:=149. if lane==0 else 1131.
		box(x-87,49,174,694,Color("102637dc"),26)
		ink(x,84,Sim.HEROES[cast[0 if lane==0 else partner]],22,PAPER,true)
		draw_line(Vector2(x,125),Vector2(x,592),Color("fdd69452"),2.)
		var pulse:float=lifted[lane]
		draw_circle(Vector2(x,589),39.+pulse*23.,Color(GOLD,pulse*.54),true,-1,true)
		draw_circle(Vector2(x,589),34.,GOLD,false,3.,true)
		ink(x,652,reports[lane],19,GOLD,true)
		if mode==1 and lane:ink(x,695,"伙伴领奏",17,ICE)
		else:
			for j in (1 if easy else 2):
				var key:int=[KEY_D,KEY_F,KEY_J,KEY_K][lane*2+j]
				if app.ui.phone:
					var center:=x+(0. if easy else j*106.-53.)
					machine_button(center,708,164 if easy else 94,"鼓心" if j==0 else "鼓边",key,j==0)
				else:tag(x+(0 if easy else j*72-36),697,62,OS.get_keycode_string(key),key,j==0)
	for note in song.notes:
		if (mode==0 and note.cpu) or note.state!=0 or note.t-t>1.78 or note.t-t<-.16:continue
		var p:=Vector2(1131 if note.lane else 149,589-(note.t-t)*260.)
		draw_circle(p,19,PAPER,true,-1,true)
		draw_circle(p,17,INK if note.rim else RED,true,-1,true)
		if note.rim:draw_circle(p,11,ICE,false,4,true)
		else:snow_star(p.x,p.y,12.,PAPER)
	if mode==0 and t>=14.4 and t<24.:
		box(436,648,408,54,INK)
		ink(640,673,"听回声   ·   "+str(ceili((24.-t)/.6))+" 拍后加入",19,GOLD,true)
	elif t<4.8:
		box(411,648,458,55,INK)
		if app.ui.phone:ink(640,674,"雪花点鼓心    ·    蓝环点鼓边" if not easy else "雪花到圈时，点鼓心",22,GOLD,true)
		else:ink(640,674,"雪花  D     ·     蓝环  F" if not easy else "雪花到圈时，按 D",21,GOLD,true)
	if app.ui.phone:
		machine_button(340,81,140,"暂停",KEY_SPACE)
		machine_button(940,81,140,"离开",KEY_ESCAPE)
	else:ink(640,770,"空格  暂停      /      Esc  离开",16,PAPER)

func _draw()->void:
	buttons.clear()
	_hide_scenic_icons()
	if not active:return
	if picker.draw(self):return
	if phase=="loading":
		box(425,668,430,68,INK)
		ink(640,702,"调鼓中"+" ·".repeat(1+int(elapsed*5.)%3),22,GOLD,true)
		if app.ui.phone:machine_button(1176,61,154,"离开",KEY_ESCAPE)
	elif phase!="play":
		if _is_scenic():scenic_ticket()
		else:ticket()
	elif is_music():lanes()
	elif station=="抓娃娃":
		if challenge:
			box(290,47,700,60,INK)
			ink(640,77,claw_status(),18,GOLD,true)
		box(290,558,700,183,INK)
		buttons[Rect2(290,558,700,183)]=KEY_SPACE
		machine_button(104,63,153,"暂停" if app.ui.phone else "P  暂停",KEY_P)
		machine_button(1176,63,153,"离开",KEY_ESCAPE)
		var hint:String="点这里  " if app.ui.phone else "空格  "
		ink(640,592,hint+"锁定左右" if axis==0 else hint+"锁定前后" if axis==1 else ("抓起来了！" if caught and grab>.42 else "落爪中…"),21,PAPER,true)
		if challenge:ink(640,620,"下次抓中 +%d 分 · 已得 %d 星" %[claw_streak()+1,claw_hits],17,ICE)
		for i in 2:
			var y:=654.+i*44
			box(387,y-7,506,14,Color("365466"))
			box(585,y-7,110,14,GOLD)
			if i<=axis:draw_circle(Vector2(640+((locked if i==0 else end_claw) if i<axis else claw())*245,y),14.,RED,true,-1,true)
	elif station=="气垫球":
		hockey_play_hud()
	if phase=="play" and challenge and station in ["抓娃娃","气垫球"]:
		cheer_bar(116. if station=="抓娃娃" else 178.)
	if paused:
		_hide_scenic_icons()
		draw_rect(Rect2(0,0,1280,800),Color("091a32aa"))
		buttons.clear()
		box(320,290,640,340,INK,16)
		ink(640,352,"已暂停",30,GOLD,true)
		if station=="气垫球":
			ink(640,400,"%s  %d : %d  %s"%[Sim.HEROES[sim.selected],points.x,points.y,Sim.HEROES[hockey_right_hero()]],20,PAPER,true)
		else:ink(640,400,station,22,PAPER,true)
		var labels:={KEY_SPACE:"继续",KEY_R:"重赛" if station=="气垫球" else "重新开始",KEY_ESCAPE:"离开"}
		for rect in PAUSE_KEYS:
			var key:int=PAUSE_KEYS[rect]
			if phase=="loading" and key==KEY_R:continue
			var label:String=labels[key]
			if not app.ui.phone:label={KEY_SPACE:"空格 ",KEY_R:"R ",KEY_ESCAPE:"Esc "}[key]+label
			machine_button(rect.get_center().x,rect.get_center().y,rect.size.x,label,key,key==KEY_SPACE)
		if phase=="play":ink(640,590,"重来或离开都不会结算这一局",22 if app.ui.phone else 18,PAPER)
