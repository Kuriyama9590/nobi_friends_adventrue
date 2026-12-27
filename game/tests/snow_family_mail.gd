extends SceneTree
## 实际玄关、菜单、账本、跨年与存读。只在独立的测试资料目录运行。
const Life=preload("res://snow_street/life.tscn")
const Mail=preload("res://snow_street/family_mail.gd")
const F:="user://mailbox.cfg"
var game
var sim
var ui
var errors:=0
var checks:=0

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func test(ok:bool,text:String)->bool:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL ",text)
	return ok

func press(name:String)->bool:
	for b in ui.content.find_children("*","Button",true,false):
		if b.visible and not b.disabled and name in b.text and not b.is_queued_for_deletion():
			b.pressed.emit()
			return true
	return false

func walk(spot:String)->void:
	sim.visit(spot)
	for j in 2200:
		sim.update(.07,Vector2.ZERO,true)
		if sim.actor().tasks.is_empty():break
	var p:Array=sim.Plan.PLACES[spot]
	test(sim.actor().zone==p[0] and sim.actor().p.distance_to(Vector2(p[1],p[2]))<.1,"实走 "+spot)

func validate()->void:
	var mail=sim.days.mail
	var good:Dictionary=mail.save()
	test(mail.restore(good),"存档往返")
	for change in [{"date":20290229},{"type":"cash"},{"sender":127},{"opened":1},{"owner":-1},{"reply":false},{"favourite":123},{"id":-1},{"field":"new"}]:
		var bad:=good.duplicate(true)
		bad.letters[0].merge(change,true)
		test(not mail.restore(bad) and mail.save()==good,"损坏时原子回退 "+str(change))
	var again:=good.duplicate(true)
	again.letters.push_back(again.letters.front())
	test(not mail.restore(again) and mail.save()==good,"不接收重复包裹编号")
	var old:Dictionary=sim.days.save()
	old.erase("mail")
	var clean=sim.Days.new()
	test(clean.restore(old) and clean.mail.letters.is_empty(),"旧档无伪造信件")
	var bag:Dictionary=sim.bag.dump()
	test(not sim.bag.receive_parcel({"胡萝卜":1,"金砖":1}) and sim.bag.dump()==bag,"清单原子验货")
	test(not sim.bag.receive_parcel({"胡萝卜":9223372036854775807}) and sim.bag.dump()==bag,"溢出不收")
	var funds:int=sim.bag.money
	sim.bag.money=0
	test(not mail.order(sim,0) and mail.save()==good,"钱不足不下单")
	sim.bag.money=funds

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.music.finish()
	ui=game.ui
	sim=game.sim
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.teams=[[0,1,2,3,4]]
	sim.selected=0
	sim.date=31
	sim.month=12
	sim.year=2026
	sim.minutes=700.
	for i in 5:
		sim.clear(i)
		sim.people[i].auto=false
	var mail=sim.days.mail
	var initial:Dictionary=sim.bag.dump()
	ui.show_page("生活")
	test(press("小家的日常") and press("家门信箱") and ui.page=="家门信箱","生活到家门信箱")
	test(press("订货") and press("一锅暖汤"),"目录可预览")
	test(sim.bag.dump()==initial,"预览不扣款")
	test(press("确认订购") and mail.letters.size()==1,"确认下单")
	test(sim.bag.money==initial.money-Mail.price(0) and sim.bag.items(6)==initial.boxes[6],"只扣一次，不立即入货")
	ui.show_page("")
	walk("家门信箱")
	test(Mail.near(sim),"玄关可互动")
	if not test(not mail.letters.is_empty(),"存在订单"):
		game.free()
		quit(1)
		return
	var order:int=mail.letters[0].id
	test(not mail.open(sim,order) and mail.unread(sim)==0,"同日不能提前领取")
	walk("听雪亭")
	var job:Dictionary=sim.days.ledger.offers()[0]
	test(sim.days.finish(sim,0,job.token),"完成阿栗委托")
	test(not sim.days.finish(sim,0,job.token),"同一委托不重发")
	sim.days.diary.record(sim,"合奏",[0,1],"一起敲响了最后一下。")
	sim.days.diary.record(sim,"合奏",[0,1],"一起敲响了最后一下。")
	test(mail.letters.size()==3 and mail.letters[0].sender==1,"亲历者的信与委托来信各一封")
	test(sim.save_at(F) and sim.read_at(F),"送达前重启")
	mail=sim.days.mail
	sim.minutes=1439.99
	sim.update(.1,Vector2.ZERO,true)
	test(sim.year==2027 and mail.unread(sim)==3,"跨年三件到家")
	test(not mail.open(sim,order),"外出时不能虚领")
	walk("家门信箱")
	game._update_view()
	ui.render()
	game.interact()
	test(ui.page=="家门信箱","玄关互动")
	test(press("一锅暖汤") and press("拆开包裹"),"拆包领货")
	test(sim.bag.quantity(6,"胡萝卜")==4 and sim.bag.quantity(6,"牛奶")==2 and mail.unread(sim)==2,"完整收货一次")
	test(press("放回信袋") and press("阿栗") and press("拆信"),"读到阿栗来信")
	test(press("放进纪念夹") and press("回信请") and sim.days.guest=="栗色小熊","保存并回邀")
	test(press("放回信袋") and press("Bobo") and press("拆信") and press("写回信"),"伙伴纸条与回信")
	test(mail.unread(sim)==0 and sim.bag.quantity(6,"草莓")==1,"伙伴小礼物")
	test(press("纪念夹") and press("阿栗"),"纪念夹回看")
	ui.show_page("")
	var bag:Dictionary=sim.bag.dump()
	var archive:Dictionary=mail.save()
	test(sim.save_at(F) and sim.read_at(F),"拆包后重启")
	mail=sim.days.mail
	test(mail.save()==archive and sim.bag.dump()==bag and sim.days.guest=="栗色小熊","收件与回邀完整")
	for row in mail.letters:
		test(not mail.open(sim,row.id) and not mail.respond(sim,row.id,0),"不能重复领取或回信")
	test(mail.save()==archive and sim.bag.dump()==bag,"重开不复制成品")
	validate()
	sim.bag.money=5000
	for i in Mail.PARCELS.size():test(mail.order(sim,i),"目录第 %d 项"%i)
	test(not mail.order(sim,0),"待拆包裹有上限")
	sim.month=2
	test(mail.unread(sim)==6,"隔一月不追发、不丢件")
	for row in mail.letters.duplicate():
		if not row.opened:test(mail.open(sim,row.id),"拆开 "+str(row.sender))
	for n in 28:
		test(mail.order(sim,0),"连续订货")
		sim.date+=1
		if sim.date>28:
			sim.date=1
			sim.month+=1
		test(mail.open(sim,mail.letters.front().id),"连续拆包")
	test(mail.letters.size()==Mail.HISTORY+2 and mail.restore(mail.save()),"保留来信，旧订单限量")
	test(sim.save_at(F) and sim.read_at(F),"长期收件后磁盘存读")
	print("FAMILY_MAIL touch=",ui.phone," checks=",checks," errors=",errors)
	game.queue_free()
	await process_frame
	quit(1 if errors else 0)
