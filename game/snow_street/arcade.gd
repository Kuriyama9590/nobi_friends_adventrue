extends Control
## 机台接管输入、镜头和显示模型，不改编队或待办。退场时交还给 life。
const Sim=preload("res://snow_street/life_state.gd")
const Art=preload("res://snow_street/life_art.gd")
const INK=Color("163344")
const PAPER=Color("fff0d2")
const GOLD=Color("ffd381")
const RED=Color("bd3541")
const ICE=Color("71e2db")
## 进阶挑战的个人纪录都存在现有 sim.arcade 字典里，随生活存档一起读写：
## claw_score / claw_hits 为抓娃娃「三星连抓」最高总分与单局最多命中；
## hockey_time 为气垫球「雪夜快攻」最快获胜（十分之一秒），hockey_diff 为最大分差。
## tickets / lamp / dark / stub / delay 等旧键保持原义。
const CHEER={
	0:{
		"start":["加油，我在这儿陪着你！","别紧张，慢慢来就好。"],
		"hit":["好准！","太漂亮了！"],
		"miss":["没关系，下一爪再来。","差一点点，稳住。"],
		"goal":["进啦！保持这个节奏。","好球！我替你开心。"],
		"concede":["别急，守住下一球。","没关系，追回来就好。"],
		"win":["太棒了，我就知道你能行！","赢啦！要不要再来一局？"],
		"lose":["差一点，再来一次吧。","我陪你再来！"]},
	1:{
		"start":["稳住呼吸，看准了再动。","我在这儿，放心玩吧。"],
		"hit":["漂亮，时机刚刚好。","这一下真稳。"],
		"miss":["不急，下一爪找回来。","只差一点，别灰心。"],
		"goal":["好球，角度很漂亮。","进了，节奏不错。"],
		"concede":["守好下一球，别慌。","没关系，我们慢慢追。"],
		"win":["打得真好，恭喜你。","漂亮收尾，要不要再来？"],
		"lose":["这局有点可惜，再来一次吧。","状态不错，下一局会更好。"]},
	2:{
		"start":["哇，要开始啦！加油加油！","我准备好给你鼓掌了！"],
		"hit":["哇！好厉害！","抓到啦，太棒了！"],
		"miss":["哎呀，就差一点点！","没关系没关系，再来！"],
		"goal":["耶！球进啦！","太帅了，再来一球！"],
		"concede":["别怕别怕，下一球守住！","加油，把比分追回来！"],
		"win":["赢啦赢啦！太厉害了！","我就知道你会赢！"],
		"lose":["没关系，下次一定行！","再来一局，我继续给你加油！"]},
	3:{
		"start":["稳住，节奏在手心里。","别急，一爪一爪来。"],
		"hit":["稳！","好手感，继续保持。"],
		"miss":["沉住气，下一爪调整好。","没事，重新找节奏。"],
		"goal":["漂亮，压住节奏。","好球，看准了再出手。"],
		"concede":["别乱，慢慢找机会。","守住，比分还能追。"],
		"win":["稳扎稳打，赢得漂亮。","好样的，再来一局？"],
		"lose":["差一点，下局稳住。","别泄气，我们再来。"]},
	4:{
		"start":["我帮你数着，别紧张。","准备好了吗？开始吧！"],
		"hit":["命中！我记下了。","好准，一分到手。"],
		"miss":["这一下没中，下一爪加油。","我记着呢，别急。"],
		"goal":["进球！比分我帮你记着。","好球，又得一分！"],
		"concede":["没事，下一球守回来。","别慌，我陪你数着。"],
		"win":["赢啦！成绩我记在手帐里了。","太棒了，要再来一局吗？"],
		"lose":["这局记下了，下次再来。","只差一点，我陪你练。"]}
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
static func synthesize(style:int,simple:bool):
	var tune:=Drum.new()
	tune.start(style,simple)
	tune.strike(true)
	tune.strike(false)
	return tune

func _exit_tree()->void:
	for player in clicks+[track,intro]:player.stop()
	if worker.is_started():worker.wait_to_finish()

func prepare_music()->void:
	if worker.is_started():
		if worker.is_alive():return
		var tune=worker.wait_to_finish()
		if building==0:intro.stream=tune.track
		elif active and phase=="loading" and building==request_id:play_track(tune)
	if waiting:
		waiting=false
		building=request_id
		if worker.start(synthesize.bind(mode,easy))!=OK:play_track(synthesize(mode,easy))

func play_track(tune)->void:
	song=tune
	track.stream=song.track
	latency=AudioServer.get_output_latency()
	track.stream_paused=false
	track.play()
	phase="play"
	queue_redraw()


func setup(game)->void:
	app=game
	sim=app.sim
	for label in ["Puck","LeftPad","RightPad"]:
		mechanism[label]=app.district.get_node("Hall/"+label)
	select_machine(2)
	size=Vector2(1280,800)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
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
		var wood:=CylinderMesh.new()
		wood.radial_segments=12
		app.art.mesh_at(stick,wood,Vector3.UP*.386,Vector3(.054,.435,.054),"edb97a")
		app.art.mesh_at(stick,app.art.unit,Vector3.UP*.809,Vector3(.132,.141,.13),"fff0c2")
		app.art.mesh_at(stick,wood,Vector3.UP*.139,Vector3(.064,.109,.064),"b62e3c" if i<2 else "368e91")
		sticks.append(stick)
	app.art.add_child(souvenir)
	souvenir.position=LAMP
	souvenir.rotation.y=-PI*.5
	souvenir.scale=Vector3.ONE*.91
	app.art.mesh_at(souvenir,BoxMesh.new(),Vector3(0,-.035,-.03),Vector3(.56,.083,.636),"7b402e")
	for q in [-1.,1.]:
		app.art.mesh_at(souvenir,BoxMesh.new(),Vector3(.181*q,-.225,-.14),Vector3(.077,.165,.53),"b37646").rotation.x=-.51
	app.art.mesh_at(souvenir,CylinderMesh.new(),Vector3(0,.06,0),Vector3(.39,.056,.39),"923f31")
	lantern=app.art.mesh_at(souvenir,app.art.unit,Vector3(0,.32,0),Vector3(.482,.512,.49),"ffc667")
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
	lantern.material_override=glass
	halo=app.art.mesh_at(souvenir,app.art.unit,Vector3(0,.33,-.163),Vector3(1.96,1.96,.27),"ffcc641b")
	for h in [.142,.52]:
		app.art.mesh_at(souvenir,CylinderMesh.new(),Vector3.UP*h,Vector3(.337,.018,.338),"ba7b38")
	app.art.mesh_at(souvenir,app.art.unit,Vector3.UP*.602,Vector3(.124,.127,.125),"cf933a")
	for i in 6:
		var arm:=Node3D.new()
		souvenir.add_child(arm)
		arm.position=Vector3(0,.32,0)
		arm.rotation.z=i*PI/3.
		app.art.mesh_at(arm,BoxMesh.new(),Vector3(0,.078,.214),Vector3(.017,.16,.071),"fff8da")
		for q in [-1.,1.]:
			app.art.mesh_at(arm,BoxMesh.new(),Vector3(.022*q,.106,.217),Vector3(.014,.07,.05),"fff8da").rotation.z=-.719*q
		app.art.mesh_at(arm,app.art.unit,Vector3(0,.161,.185),Vector3.ONE*.035,"fff8da")
	app.art.mesh_at(souvenir,app.art.unit,Vector3(0,.32,.25),Vector3.ONE*.052,"fff8da")
	souvenir.hide()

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
			if worker.start(synthesize.bind(1,false))!=OK:intro.stream=synthesize(1,false).track
		return
	if not intro.playing:intro.play()
	intro.volume_db=linear_to_db(.28*clampf(1.-r/10.,.001,1.))

func enter(place:String)->void:
	if active or sim.actor().stair>=0:return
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
	show()
	app.camera.h_offset=0.
	app.district.get_node("MusicLid").visible=sim.actor().zone==5
	app.district.get_node("HallLid").visible=sim.actor().zone==4 and station!="气垫球"
	app.district.get_node("UpperFront").visible=station=="观景窗"
	for node in app.art.dots+app.art.bags+app.art.icons+app.art.brooms+[app.art.ring]:node.hide()
	match station:
		"静雪花园":
			aim(Vector3(46.5,1.46,-43.26),Vector3(46.5,1.24,-36.76))
		"街角歇脚处":
			aim(Vector3(-25.76,1.42,-42.79),Vector3(-24.76,.9,-35))
		"抓娃娃":
			var center:=cabinet(machine_id)
			aim(center+facing(machine_id)*2.68+Vector3.UP*1.65,center+Vector3.UP*1.25)
		"气垫球":
			aim(Vector3(-52,4.96,-69.19),Vector3(-52,.8,-69.21))
		"兑换台":
			aim(Vector3(-60,1.86,-65.65),Vector3(-60,1.42,-71))
		"合影亭":
			aim(Vector3(-60,1.54,-60.2),Vector3(-60,.28,-55.8))
		"观景窗":
			aim(Vector3(-48,7.59,-54.22),Vector3(-48,4.26,-39))
		_:
			aim(Vector3(-49,8.16,-58.64),Vector3(-49,5.68,-66.25))
	pose()
	queue_redraw()

func aim(p:Vector3,to:Vector3)->void:
	app.camera.position=p
	app.camera.look_at(to)

func leave()->void:
	track.stop()
	track.stream=null
	for player in clicks:
		player.stop()
		player.stream=null
	app.surface.set_shader_parameter("beat",0.)
	app.surface.set_shader_parameter("seconds",app.clock)
	active=false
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
	if phase!="play":return
	phase="end"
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
	if is_music():
		sim.arcade.record=maxi(song.score,balance("record"))
		if won>0 and mode>0 and not sim.arcade.has("stub"):
			sim.arcade.stub="%02d/%02d  %s × %s"%[sim.month,sim.date,Sim.HEROES[sim.selected],Sim.HEROES[cast[partner]]]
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
	return "三星连抓  %s   连数 ×%d   得分 %d   奖券 +%d"%[claw_marks(),claw_streak()+1,claw_score,claw_hits]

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
		app.take_photo()
		return
	if station=="街角歇脚处":
		if sim.bag.buy(sim.selected,"热可可"):
			grade="热可可装进了 "+Sim.HEROES[sim.selected]+" 的背包    ·    余额 ¥ %d"%sim.bag.money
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
	phase="play"
	if is_music():aim(Vector3(-49,8.34,-58.4),Vector3(-49,6.19,-66.25))
	for device in mechanism.values():device.position=Vector3.ZERO
	grade=""
	t=0.
	axis=0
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
	last_record=false
	finish_cheer=""
	cheer_text=""
	cheer_time=0.
	cheer_ix=0
	elapsed=0.
	if is_music():
		phase="loading"
		request_id+=1
		waiting=true
		prepare_music()
	elif challenge and station in ["抓娃娃","气垫球"]:
		say_cheer("start")
	queue_redraw()

func beat_time()->float:
	if not track.playing:return t
	return maxf(0.,track.get_playback_position()+AudioServer.get_time_since_last_mix()-latency-offset*.001)

func strike(lane:int,rim:bool,auto:=false)->void:
	if not auto and lane==1 and mode!=2:return
	reports[lane]="应和" if auto else song.hit(maxf(t,beat_time()),lane,rim)
	lifted[lane]=1.
	clicks[lane].stream=song.strike(rim)
	clicks[lane].volume_db=-6. if auto else -2.
	clicks[lane].play()

func update_game(delta:float)->void:
	prepare_music()
	if paused:return
	elapsed+=delta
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
				var left:=minf(delta,.12)
				while left>0 and phase=="play":
					var dt:=minf(.006,left)
					hockey(dt)
					left-=dt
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
	elif station=="气垫球" and phase=="play":
		mechanism.LeftPad.position=Vector3(-.338,0,pad*.00545+.23)
		mechanism.RightPad.position=Vector3(.338,0,rival*.00545-.23)
		mechanism.Puck.position=Vector3(-.34+puck.x*.00514,.01,puck.y*.00545-.29)
	for i in 2:lifted[i]=maxf(0.,lifted[i]-delta*4.8)
	app.surface.set_shader_parameter("beat",maxf(lifted[0],lifted[1]))
	if is_music():app.surface.set_shader_parameter("seconds",t if phase=="play" else elapsed)
	pose()
	queue_redraw()

func hockey(dt:float)->void:
	var change:=int(directions.has(KEY_S) or directions.has(KEY_DOWN))-int(directions.has(KEY_W) or directions.has(KEY_UP))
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
		elif absf(puck.x)>365.:
			var scored:=sign_x>0
			if scored:points.x+=1
			else:points.y+=1
			puck=Vector2.ZERO
			var ball_speed:=232.
			if challenge:ball_speed=minf(361.,232.+29.*maxi(0,points.x+points.y-1))
			speed=Vector2(-sign_x*ball_speed,109.)
			if challenge:say_cheer("goal" if scored else "concede")
			if maxi(points.x,points.y)>=hockey_target():
				var won:=0
				if challenge:won=5 if points.x>=hockey_target() else mini(points.x,2)
				else:won=3 if scored else mini(points.x,1)
				finish(won,"比分   %d  /  %d"%[points.x,points.y])

func claw()->float:return sin(t*(2.2 if axis==0 else 2.84))

func toggle_pause()->void:
	if phase!="play":return
	paused=not paused
	track.stream_paused=paused
	directions.clear()
	queue_redraw()

func command(e:InputEvent)->void:
	if app.snapping:return
	var key:=0
	if (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT):
		if e.device==InputEvent.DEVICE_ID_EMULATION:return
		var at:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
		for rect in buttons:
			if rect.has_point(at):
				key=buttons[rect]
				break
	elif e is InputEventKey:
		if e.echo:return
		key=e.keycode
		if not e.pressed:
			directions.erase(key)
			return
		directions[key]=true
	else:return
	if key==KEY_ESCAPE:leave();return
	if phase=="loading":return
	if key==KEY_P and phase!="play":app.take_photo();return
	if phase!="play":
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
	if key==KEY_SPACE and (station!="抓娃娃" or paused):toggle_pause();return
	if paused:return
	if is_music():
		if key in [KEY_D,KEY_F,KEY_J,KEY_K]:strike(int(key in [KEY_J,KEY_K]),key in [KEY_F,KEY_K])
	elif station=="抓娃娃" and key in [KEY_SPACE,KEY_ENTER]:
		if axis==0:
			locked=claw()
			axis=1
			t=0.
		elif axis==1:
			end_claw=claw()
			axis=2
			caught=absf(locked)+absf(end_claw)<.8

func pose()->void:
	var players:=[sim.selected]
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
				var home:=Vector3(46.5,.062,-36.92) if station=="静雪花园" else Vector3(-24.52,.062,-36.8) if station=="街角歇脚处" else Vector3(-60,.075,-55.92)
				pos=home+Vector3((j-(cast.size()-1)*.5)*1.045,0,-.23*(j%2))
				angle=PI
			j+=1
			jump=.094*absf(swing)
			motion.head=Transform3D(Basis(Vector3.BACK,.088*swing),Vector3.ZERO)
			motion.right_hand=Transform3D(Basis.IDENTITY,Vector3(8.,24.+13.*swing,27.))
			cel="beam"
		else:
			m.hide()
			shadow.hide()
			continue
		m.show()
		shadow.show()
		shadow.position=pos+Vector3.UP*.012
		m.position=pos+Vector3.UP*jump
		m.rotation.y=angle
		m.animate(motion,cel,elapsed,false)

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
		ink(640,653,"本局 +%d 张奖券    ·    %s × %d    ·    已收集 %d / %d 款"%[reward,title,balance("plush_%d"%machine_id),plush_total(),TOYS.size()]+("    手帐 › 房间布置" if reward>0 else ""),22,Color("844536"))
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

func ticket()->void:
	if station=="兑换台":
		exchange_ticket()
		return
	if station=="抓娃娃":
		machine_ticket()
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
		ink(640,630,"本局  +%d 张      ·      共 %d 张奖券"%[reward,balance("tickets")],19)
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
		var text:Dictionary={"街角歇脚处":"热可可    ¥ 5     ·     余钱 ¥ %d       /       P 合影"%sim.bag.money,"静雪花园":"在雪花拱门前，和身边的伙伴一起拍张照吧。","抓娃娃":"先定左右，再定前后。让两个夹子都停在金色区域。","合影亭":"把今天一起来玩的伙伴拍进冬日手帐。","观景窗":"从二楼长窗回望整条商店街。","气垫球":"你守左边。按 W / S 移动球拍，先得三分获胜。","兑换台":"雪花小夜灯    /    6 张奖券     ·     现有 %d 张"%balance("tickets")}
		ink(640,590,station,28,GOLD,true)
		ink(640,633,grade if grade!="" else text[station],19)
		var verb:="购买热可可" if station=="街角歇脚处" else "拍照" if station in ["合影亭","观景窗","静雪花园"] else "兑换" if station=="兑换台" else "开始"
		tag(640,704,257,"空格   "+verb,KEY_SPACE,true)

func lanes()->void:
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
				tag(x+(0 if easy else j*72-36),697,62,OS.get_keycode_string(key),key,j==0)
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
		ink(640,674,"雪花  D     ·     蓝环  F" if not easy else "雪花到圈时，按 D",21,GOLD,true)
	ink(640,770,"空格  暂停      /      Esc  离开",16,PAPER)

func _draw()->void:
	buttons.clear()
	if not active:return
	if phase=="loading":
		box(425,668,430,68,INK)
		ink(640,702,"调鼓中"+" ·".repeat(1+int(elapsed*5.)%3),22,GOLD,true)
	elif phase!="play":ticket()
	elif is_music():lanes()
	elif station=="抓娃娃":
		if challenge:
			box(290,47,700,60,INK)
			ink(640,77,claw_status(),18,GOLD,true)
		box(290,558,700,183,INK)
		buttons[Rect2(290,558,700,183)]=KEY_SPACE
		machine_button(1176,63,153,"离开",KEY_ESCAPE)
		var hint:String="点这里  " if app.ui.phone else "空格  "
		ink(640,592,hint+"锁定左右" if axis==0 else hint+"锁定前后" if axis==1 else ("抓起来了！" if caught and grab>.42 else "落爪中…"),21,PAPER,true)
		if challenge:ink(640,620,"当前连数 ×%d · 已得 %d 星" %[claw_streak()+1,claw_hits],17,ICE)
		for i in 2:
			var y:=654.+i*44
			box(387,y-7,506,14,Color("365466"))
			box(585,y-7,110,14,GOLD)
			if i<=axis:draw_circle(Vector2(640+((locked if i==0 else end_claw) if i<axis else claw())*245,y),14.,RED,true,-1,true)
	else:
		if challenge:
			box(300,115,680,54,INK)
			ink(640,142,hockey_status(),17,GOLD,true)
		box(460,47,360,60,INK)
		ink(640,745,"W / S  或  ↑ / ↓    移动蓝色球拍       ·       空格暂停",17,PAPER,true)
		ink(640,78,"你    %d     /     %d    电脑"%[points.x,points.y],25,GOLD,true)
	if phase=="play" and challenge and station in ["抓娃娃","气垫球"]:
		cheer_bar(116. if station=="抓娃娃" else 178.)
	if paused:
		draw_rect(Rect2(0,0,1280,800),Color("091a32aa"))
		ink(640,394,"空格    继续这一局",30,PAPER,true)
