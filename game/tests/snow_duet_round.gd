extends SceneTree
## A1 基线。用真实邀约、机台、整首谱面和完曲回调，只把播放时钟换成确定的谱面时间。
const Life=preload("res://snow_street/life.tscn")
var game
var sim
var machine
var wallet
var checks:=0
var failures:=0
var rounds:=0

func balance_is(gain:int)->bool:
	var expected:int=sim.bag.INITIAL_MONEY+gain
	return sim.bag.money==expected and wallet.coins==expected

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures+=1

func press(key:int)->void:
	var e:=InputEventKey.new()
	e.pressed=true
	e.keycode=key
	machine.command(e)
	e.pressed=false
	machine.command(e)

func open(place:String,who:int,mate:int,style:int)->void:
	sim.select(who)
	machine.enter(place)
	if place=="练习鼓":check(machine.mode==0 and machine.easy,"练习鼓默认独奏")
	for i in 5:
		if machine.cast[machine.partner]==mate:break
		press(KEY_TAB)
	press(KEY_1+style)
	check(machine.mode==style and machine.cast[0]==who and machine.cast[machine.partner]==mate,place+" 选人选模式")

func entries(detail:String)->int:
	var count:=0
	for page in sim.days.diary.pages.values():
		for entry in page.lines:
			if entry.kind=="合奏" and detail in entry.detail:count+=1
	return count

func play_song(win:bool,abandon:=false)->void:
	var id:String="%s %d / %d 模式%d "%[machine.station,machine.cast[0],machine.cast[machine.partner],machine.mode]
	var old:int=rounds
	var before:Dictionary=sim.days.duet.save()
	var book:Dictionary=sim.days.diary.save()
	press(KEY_SPACE)
	var start:=Time.get_ticks_msec()
	while machine.phase=="loading" and Time.get_ticks_msec()-start<20000:
		await process_frame
		machine.prepare_music()
	check(machine.phase=="play" and machine.track.playing,id+"实际开曲")
	if machine.phase!="play":
		machine.leave()
		return
	machine.track.stop()
	if abandon:
		machine.update_game(12.)
		press(KEY_ESCAPE)
		check(not machine.active and not machine.song.ended and rounds==old,id+"中退不结算")
		check(sim.days.duet.save()==before and sim.days.diary.save()==book,id+"中退无合奏记录")
		return
	if win:
		for n in machine.song.notes:
			if n.cpu:continue
			machine.t=n.t
			press((KEY_K if n.rim else KEY_J) if n.lane else (KEY_F if n.rim else KEY_D))
	machine.t=machine.song.duration
	machine.update_game(.01)
	check(machine.phase=="end" and machine.song.ended and machine.reward==(8 if win else 0),id+"完曲奖券")
	var paid:Dictionary=sim.arcade.duplicate(true)
	var coins:int=wallet.coins
	var remembered:Dictionary=sim.days.duet.save()
	var recorded:Dictionary=sim.days.diary.save()
	if machine.mode==0:
		check(remembered==before and recorded==book,id+"独奏无合奏记录")
	else:
		var key:="3:4" if 3 in [machine.cast[0],machine.cast[machine.partner]] else "2:4"
		var entry:Dictionary=sim.days.duet.pairs[key].last
		check(entry.mode==machine.mode and entry.station==machine.station and entry.who==machine.cast[0] and entry.mate==machine.cast[machine.partner] and entry.variant==machine.song._variant and entry.easy==machine.easy and entry.date==sim.days.duet.date_of(sim),id+"记实际角色、机台、模式、谱面及日期")
	machine.finish(8,"重复回调")
	machine.update_game(.02)
	check(rounds==old+1 and sim.arcade==paid and wallet.coins==coins,id+"只结算一次")
	check(sim.days.duet.save()==remembered and sim.days.diary.save()==recorded,id+"重入不重复写记忆、日记")
	press(KEY_ESCAPE)

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim=game.sim
	machine=game.arcade
	wallet=sim.days.purse
	machine.round_finished.connect(func(_place,_won,_prize):rounds+=1)
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=727.
	game.tale.complete()
	game.after.take(2)
	for i in 4000:
		sim.update(.08,Vector2.ZERO,true)
		game.after.step()
		if machine.active:break
	check(machine.active and machine.station=="双鼓舞台" and machine.mode==1 and machine.cast[0]==3 and machine.cast[machine.partner]==4 and wallet.quest==2,"午后接单实走到齐，指名两只")
	if not machine.active:
		quit(1)
		return
	await play_song(false,true)
	check(sim.arcade.get("tickets",0)==0 and not sim.arcade.has("stub") and balance_is(0) and not wallet.ready,"中退无权益")
	open("双鼓舞台",3,4,1)
	await play_song(false)
	check(sim.arcade.tickets==0 and not sim.arcade.has("stub") and balance_is(0) and not wallet.ready,"零券不交差")
	check(sim.days.duet.pairs["3:4"].count==1 and entries("一起敲完")==1 and entries("约定")==0,"零券完曲也记一次合奏")
	open("双鼓舞台",4,3,0)
	await play_song(true)
	check(sim.arcade.tickets==8 and not sim.arcade.has("stub") and balance_is(4) and not wallet.ready,"独奏发币无票根")
	open("练习鼓",4,3,2)
	await play_song(true)
	var stub:String="%02d/%02d  Yesbi × Banban"%[sim.month,sim.date]
	check(sim.arcade.get("stub")==stub and balance_is(8) and not wallet.ready,"练习鼓合奏首张票根，不交舞台邀约")
	open("选曲台",3,4,1)
	await play_song(true)
	check(sim.arcade.get("stub")==stub and balance_is(12) and not wallet.ready,"选曲台共用入口，不交舞台邀约")
	open("双鼓舞台",4,3,2)
	await play_song(true)
	check(wallet.ready and balance_is(16) and sim.arcade.tickets==32 and sim.arcade.get("stub")==stub,"互换左右双人拿券，原票根保留")
	check(entries("约定")==1 and entries("一起敲完")==2,"达成约定时记一笔，同日同序完曲合并")
	game.after.collect(2)
	check(balance_is(24) and wallet.cleared==4 and wallet.claim()==0,"首奖只领一次")
	open("双鼓舞台",3,4,1)
	await play_song(true)
	check(balance_is(28) and sim.arcade.tickets==40 and sim.arcade.get("stub")==stub,"再次同伴轮奏仍得四枚")
	check(sim.days.duet.pairs["3:4"].count==5 and entries("约定")==1,"首张票根不重复导入，领币与重赛不重记约定")
	sim.people[2].zone=5
	open("双鼓舞台",4,2,1)
	await play_song(false)
	check(sim.days.duet.pairs["3:4"].count==5 and sim.days.duet.pairs["2:4"].count==1 and entries("一起敲完")==3,"换搭档另记")
	print("snow_duet_round checks=",checks," failures=",failures," rounds=",rounds)
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
