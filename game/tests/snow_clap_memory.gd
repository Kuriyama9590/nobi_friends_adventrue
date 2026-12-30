extends SceneTree
const Life=preload("res://snow_street/life.tscn")
const Focus=preload("res://snow_street/daily_focus.gd")
var game
var sim
var checks:=0
var failed:=0
func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").simplify_path().replace("\\","/").trim_suffix("/")+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in OS.get_cmdline_user_args() or not OS.get_user_data_dir().replace("\\","/").begins_with(base):
		quit(2)
		return
	run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
func step(n:int)->void:
	for frame in n:sim.update(.12,Vector2.ZERO,true)
func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim=game.sim
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.teams=[[0],[1],[2],[3],[4]]
	sim.minutes=727.5
	sim.year=2026
	sim.month=12
	sim.date=31
	sim.select(0)
	for i in 5:
		sim.clear(i)
		var actor:Dictionary=sim.people[i]
		actor.zone=1
		actor.p=Vector2(5.25+.82*i,4.62)
		actor.auto=i in [2,4]
		actor.look=12
		actor.next_idle=sim.time+400.
	sim.days.habits.schedule(sim,2)
	var h=sim.days.habits
	check("Yesbi" in Focus.read(game.ui).focus.line,"大卡给旁观者显示真实受邀者")
	game.ui.show_page("生活")
	check(Focus.read(game.ui).mate==4,"今天卡的搭档同源")
	game.ui.show_page("")
	sim.select(4)
	check("想约你一起玩" in Focus.read(game.ui).focus.line,"受邀者本人仍显示你")
	var rows:Array=sim.days.calendar.day_info(sim,20261231).appointments
	check(rows.size()==1 and "想约" in rows[0] and "约好" not in rows[0],"待回应不写成已经约好")
	check(h.respond(sim,"later") and Focus.read(game.ui).lead<0,"稍后不让大卡继续催问")
	h.respond(sim,"decline")
	check(sim.days.calendar.day_info(sim,20261231).appointments.is_empty(),"拒绝收起预告")
	for i in 5:sim.people[i].auto=false
	sim.select(0)
	game.ui.high_five(1)
	step(5)
	sim.clear(1)
	step(30)
	check(sim.days.diary.pages.is_empty(),"一方取消，无击掌回忆")
	game.ui.high_five(1)
	step(19)
	check(sim.days.diary.pages.is_empty() and sim.people[1].tasks.is_empty() and not sim.people[0].tasks.is_empty(),"第一只完成时仍不写")
	sim.clear(0)
	step(10)
	check(sim.days.diary.pages.is_empty(),"第二只最后一刻取消，不入册")
	game.ui.high_five(1)
	step(19)
	check(sim.save_at("user://clap.cfg") and sim.read_at("user://clap.cfg"),"第一只完成后存读")
	var invalid:=ConfigFile.new()
	if invalid.load("user://clap.cfg")==OK:
		var actors:Array=invalid.get_value("life","people")
		actors[0].tasks[0].met=2
		invalid.set_value("life","people",actors)
		check(not sim.read_config(invalid) and sim.people[0].tasks[0].met==1,"受损搭档不能顶替已完成的那一只")
	sim.select(3)
	step(15)
	check(sim.days.bonds.events.size()==1 and sim.days.bonds.events[0].who==[0,1] and sim.days.bonds.events[0].kind=="击掌","换领队后仍只记两位实际击掌者")
	sim.people[0].auto=true
	sim.people[1].auto=true
	sim.minutes=1439.99
	step(12)
	check(sim.days.bonds.invite.get("event",-1)==1,"次日可接着击掌回想")
	game.queue_free()
	await process_frame
	await process_frame
	print("CLAP_MEMORY checks=",checks," failures=",failed)
	quit(int(failed>0))
