extends SceneTree
## 在隔离 APPDATA 下无头验证抓娃娃「三星连抓」、气垫球「雪夜快攻」、经典模式与存档兼容。
var app
var sim
var cabinet
var checks:=0
var failures:=0

func _initialize()->void:run.call_deferred()

func expect(ok:bool,name:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",name)

func press(code:int)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	app._input(event)
	if not cabinet.active and code==KEY_F:app._unhandled_input(event)
	event.pressed=false
	app._input(event)

func seat(place:String,all_here:=false)->void:
	var spot:Array=sim.Plan.PLACES[place]
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=spot[0] if all_here or i==sim.selected else 0
		a.p=sim.position_for(a.zone,Vector2(spot[1],spot[2]),i) if all_here or i==sim.selected else Vector2(10+i,23)
	app._update_view()
	expect(app.near_name==place,place+" 交互名称")

func claw(center:bool)->void:
	expect(cabinet.phase=="play" and cabinet.axis==0,"等待下一爪")
	cabinet.t=0. if center else PI/4.4
	press(KEY_SPACE)
	expect(cabinet.axis==1,"锁定左右")
	cabinet.t=0. if center else PI/5.68
	press(KEY_SPACE)
	expect(cabinet.axis==2,"锁定前后")
	app._process(1.)

func goal(opponent:=false)->void:
	cabinet.puck=Vector2(-364. if opponent else 364.,124.)
	cabinet.speed=Vector2(-300. if opponent else 300.,0.)
	app._process(.02)

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	cabinet=app.arcade
	sim.select(0)
	sim.time=0.
	expect(not cabinet.challenge_ready(),"未进机台时不可切换挑战")

	# 单人抓娃娃：数字键切换模式，无需同伴或等待，三爪连抓按 1+2+3 计分。
	seat("抓娃娃")
	press(KEY_F)
	expect(cabinet.active and cabinet.phase=="choose","进入抓娃娃机台")
	expect(cabinet.challenge_ready() and cabinet.cast.size()==1,"单人也能进阶抓娃娃")
	expect(not cabinet.challenge,"默认保持经典模式")
	press(KEY_2)
	expect(cabinet.challenge,"按 2 选择三星连抓")
	press(KEY_1)
	expect(not cabinet.challenge,"按 1 回到经典")
	press(KEY_2)
	expect(cabinet.challenge,"再次选择三星连抓")
	expect(cabinet.challenge_info().contains("三星连抓"),"三星连抓机台说明")
	expect(cabinet.best_line().contains("还没有"),"新档显示尚无纪录")
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.challenge,"单人直接开始进阶")
	expect(cabinet.cheer_text=="","单人时不强行显示同伴鼓励")
	claw(true)
	expect(cabinet.phase=="play" and cabinet.claw_hits==1 and cabinet.claw_score==1,"第一爪命中 1 分")
	expect(cabinet.claw_results==[true],"记录第一爪结果")
	claw(true)
	expect(cabinet.phase=="play" and cabinet.claw_hits==2 and cabinet.claw_score==3,"第二爪连击 2 分")
	claw(true)
	expect(cabinet.phase=="end" and cabinet.claw_hits==3 and cabinet.claw_score==6,"三爪连抓共 6 分")
	expect(cabinet.reward==3 and sim.arcade.tickets==3,"三星奖励 3 张奖券")
	expect(sim.arcade.claw_score==6 and sim.arcade.claw_hits==3,"写入个人纪录")
	expect(cabinet.last_record and cabinet.grade.contains("新个人纪录"),"结算提示新纪录")
	expect(cabinet.finish_cheer=="" and not sim.arcade.has("hockey_time"),"单人无鼓励且不串气垫球纪录")
	expect(cabinet.best_line().contains("6 分") and cabinet.best_line().contains("3 星"),"机台显示个人纪录")

	# 连抓中断与纪录不回退：命中、漏抓、命中 = 1+0+1 分。
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.challenge and cabinet.claw_hits==0 and cabinet.claw_score==0,"再来一次重置本局")
	claw(true)
	claw(false)
	expect(cabinet.phase=="play" and cabinet.claw_hits==1 and cabinet.claw_score==1,"漏抓断连不提前结算")
	expect(cabinet.claw_results==[true,false] and cabinet.claw_streak()==0,"漏抓后连数为零")
	claw(true)
	expect(cabinet.phase=="end" and cabinet.claw_hits==2 and cabinet.claw_score==2,"断连后再命中只得 1 分")
	expect(cabinet.reward==2 and sim.arcade.tickets==5,"两星奖励 2 张奖券")
	expect(sim.arcade.claw_score==6 and sim.arcade.claw_hits==3 and not cabinet.last_record,"低分不覆盖纪录")
	expect(not cabinet.grade.contains("新个人纪录") and cabinet.grade.contains("个人最佳 6 分"),"结算显示旧最佳")

	# 漏抓开局再连中两爪：0+1+2 分，最高分与命中数分别取历史最大值。
	press(KEY_SPACE)
	claw(false)
	claw(true)
	expect(cabinet.phase=="play" and cabinet.claw_hits==1 and cabinet.claw_score==1,"漏抓后仍可继续")
	claw(true)
	expect(cabinet.phase=="end" and cabinet.claw_hits==2 and cabinet.claw_score==3,"两连总计 3 分")
	expect(sim.arcade.tickets==7 and sim.arcade.claw_score==6 and sim.arcade.claw_hits==3,"两星奖励 2 张且纪录不变")

	# 经典模式保留原单爪奖励与说明，且不写入挑战纪录。
	press(KEY_1)
	expect(not cabinet.challenge,"结算后可按 1 切回经典")
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and not cabinet.challenge,"经典模式开局")
	cabinet.t=0.
	press(KEY_SPACE)
	cabinet.t=0.
	press(KEY_SPACE)
	app._process(1.)
	expect(cabinet.phase=="end" and cabinet.reward==3 and sim.arcade.tickets==10,"经典三星保持 3 张奖券")
	expect(cabinet.grade=="抓到小企鹅了！" and sim.arcade.claw_score==6 and sim.arcade.claw_hits==3,"经典模式不写挑战纪录")
	expect(cabinet.finish_cheer=="" and cabinet.last_record==false,"经典模式不打挑战纪录标记")
	press(KEY_ESCAPE)
	expect(not cabinet.active and not cabinet.challenge,"离场清理挑战状态")

	# 单人气垫球：先得 5 分，每球提速，胜 5 张券，纪录为最快获胜与最大分差。
	seat("气垫球")
	press(KEY_F)
	expect(cabinet.active and cabinet.phase=="choose" and cabinet.cast.size()==1,"单人进入气垫球")
	expect(cabinet.challenge_ready() and not cabinet.challenge,"单人也能进阶气垫球")
	press(KEY_2)
	expect(cabinet.challenge and cabinet.challenge_info().contains("雪夜快攻"),"选择雪夜快攻并显示说明")
	expect(cabinet.best_line().contains("还没有"),"尚未有雪夜快攻纪录")
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.challenge and cabinet.hockey_target()==5,"单人直接开始五分局")
	expect(cabinet.cheer_text=="","单人雪夜快攻不硬塞鼓励")
	goal()
	expect(cabinet.phase=="play" and cabinet.points==Vector2i(1,0),"第一球得分")
	expect(is_equal_approx(absf(cabinet.speed.x),232.),"一球后基础球速")
	goal()
	expect(cabinet.phase=="play" and cabinet.points==Vector2i(2,0),"第二球得分")
	expect(is_equal_approx(absf(cabinet.speed.x),261.),"每球加速 29")
	goal()
	expect(cabinet.phase=="play" and cabinet.points==Vector2i(3,0),"第三球未提前结束")
	expect(is_equal_approx(absf(cabinet.speed.x),290.),"三球后继续提速")
	goal()
	expect(cabinet.phase=="play" and cabinet.points==Vector2i(4,0),"第四球仍继续")
	expect(is_equal_approx(absf(cabinet.speed.x),319.),"四球后继续提速")
	goal()
	expect(cabinet.phase=="end" and cabinet.points==Vector2i(5,0),"第五球结束")
	expect(cabinet.reward==5 and sim.arcade.tickets==15,"五分局获胜奖励 5 张券")
	expect(sim.arcade.hockey_time==1 and sim.arcade.hockey_diff==5,"写入最快时间和最大分差")
	expect(cabinet.last_record and cabinet.grade.contains("新个人纪录") and cabinet.grade.contains("0:00.1"),"雪夜快攻结算与用时")
	expect(cabinet.finish_cheer=="" and sim.arcade.claw_score==6,"不串抓娃娃纪录")
	expect(cabinet.best_line().contains("0:00.1") and cabinet.best_line().contains("5"),"机台显示雪夜快攻纪录")

	# 更快获胜刷新时间，分差纪录保持独立。
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.challenge and cabinet.points==Vector2i.ZERO,"雪夜快攻再来一次")
	cabinet.points=Vector2i(4,4)
	goal()
	expect(cabinet.phase=="end" and cabinet.reward==5 and sim.arcade.tickets==20,"险胜同得 5 张券")
	expect(sim.arcade.hockey_time==0 and sim.arcade.hockey_diff==5 and cabinet.last_record,"更快用时刷新纪录")
	expect(cabinet.grade.contains("0:00.0"),"最快时间显示到十分之一秒")

	# 落败不写纪录，按己方得分最多 2 张券。
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.challenge,"落败测试开局")
	cabinet.points=Vector2i(4,4)
	goal(true)
	expect(cabinet.phase=="end" and cabinet.points==Vector2i(4,5) and cabinet.reward==2,"4 比 5 落败得 2 张券")
	expect(sim.arcade.tickets==22 and sim.arcade.hockey_time==0 and sim.arcade.hockey_diff==5,"落败不覆盖纪录")
	expect(not cabinet.last_record and not cabinet.grade.contains("新个人纪录"),"落败结算不标新纪录")
	press(KEY_ESCAPE)

	# 有同伴时给出适度鼓励，且鼓励者不是玩家自己；较慢获胜不刷新纪录。
	seat("气垫球",true)
	expect(sim.selected==0 and cabinet.active==false,"重新入座带同伴")
	press(KEY_F)
	expect(cabinet.cast.size()>1,"同伴入座")
	press(KEY_2)
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.challenge,"同伴场雪夜快攻开局")
	expect(cabinet.cheer_text.contains("：") and not cabinet.cheer_text.begins_with("Nobi："),"开局鼓励来自同伴")
	cabinet.points=Vector2i(4,0)
	cabinet.elapsed=3.
	goal()
	expect(cabinet.phase=="end" and cabinet.reward==5 and sim.arcade.tickets==27,"同伴场获胜再得 5 张券")
	expect(sim.arcade.hockey_time==0 and sim.arcade.hockey_diff==5 and not cabinet.last_record,"较慢获胜不刷新最快纪录")
	expect(cabinet.finish_cheer.contains("：") and not cabinet.finish_cheer.begins_with("Nobi："),"结算有同伴鼓励")
	press(KEY_ESCAPE)

	# 经典气垫球仍是三分赛，保留 3 张奖券且不动挑战纪录。
	seat("气垫球")
	press(KEY_F)
	expect(cabinet.active and not cabinet.challenge and cabinet.hockey_target()==3,"重新进入默认经典三分赛")
	press(KEY_SPACE)
	expect(cabinet.phase=="play" and cabinet.hockey_target()==3,"经典气垫球开局")
	goal()
	goal()
	expect(cabinet.phase=="play" and cabinet.points==Vector2i(2,0),"经典两分未结束")
	goal()
	expect(cabinet.phase=="end" and cabinet.points==Vector2i(3,0) and cabinet.reward==3,"经典三分获胜")
	expect(sim.arcade.tickets==30 and sim.arcade.hockey_time==0 and sim.arcade.hockey_diff==5,"经典不覆盖挑战纪录")
	expect(cabinet.grade=="比分   3  /  0" and not cabinet.last_record,"经典结算保持原文案")
	press(KEY_ESCAPE)

	# 鼓台不受挑战入口影响。
	seat("双鼓舞台")
	press(KEY_F)
	expect(cabinet.active and not cabinet.challenge_ready(),"鼓台不出现挑战切换")
	press(KEY_2)
	expect(not cabinet.challenge,"鼓台按键不误触挑战")
	press(KEY_ESCAPE)

	# 新纪录随生活存档保存。
	var plush_count:int=cabinet.balance("plush_2")
	expect(plush_count>=4 and cabinet.plush_total()==1,"连抓和经典都记入同一款，奖券数不等于玩偶数")
	var cfg:="user://test_arcade_challenge.cfg"
	expect(sim.save_at(cfg),"保存含挑战纪录的生活档")
	sim.arcade.clear()
	expect(sim.read_at(cfg),"读回生活档")
	expect(cabinet.balance("plush_2")==plush_count,"读回已抓到的玩偶数")
	expect(sim.arcade.get("tickets")==30 and sim.arcade.get("claw_score")==6 and sim.arcade.get("claw_hits")==3,"读回奖券和抓娃娃纪录")
	expect(sim.arcade.get("hockey_time")==0 and sim.arcade.get("hockey_diff")==5,"读回气垫球纪录")
	expect(sim.arcade.get("hockey_time") is int and sim.arcade.get("hockey_diff") is int,"纪录保持整数类型")

	# 机台长文案在最窄字号下不越出票面框。
	seat("抓娃娃")
	press(KEY_F)
	press(KEY_2)
	var regular:Font=app.ui.regular
	expect(regular.get_string_size(cabinet.best_line(),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x<=1000.,"抓娃娃纪录说明不超宽")
	expect(regular.get_string_size(cabinet.challenge_info(),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x<=1000.,"抓娃娃规则说明不超宽")
	press(KEY_ESCAPE)
	seat("气垫球")
	press(KEY_F)
	press(KEY_2)
	expect(regular.get_string_size(cabinet.best_line(),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x<=1000.,"气垫球纪录说明不超宽")
	expect(regular.get_string_size(cabinet.challenge_info(),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x<=1000.,"气垫球规则说明不超宽")
	press(KEY_ESCAPE)

	print("Arcade challenge ",checks," checks, ",failures," failures")
	app.queue_free()
	await process_frame
	await create_timer(.21).timeout
	quit(1 if failures else 0)
