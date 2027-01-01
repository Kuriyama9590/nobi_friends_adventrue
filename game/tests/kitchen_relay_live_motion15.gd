extends "res://tests/kitchen_relay_motion15.gd"
## --fixed-fps 30，在真实生活帧上把相同长度的无输入、洒出、失焦重试与确认对齐。
func run()->void:
	AudioServer.set_bus_mute(0,true)
	if await prepare() and await _start_relay() and await tap_exact("换我接碗"):
		ui.motion_off="--low" in OS.get_cmdline_user_args()
		game.set_process(true)
		await settle(5)
		await play()
	if is_instance_valid(game):game.free()
	await settle(2)
	print("LIVE_RELAY ",checks," failures=",failed)
	quit(int(failed>0))

func play()->void:
	var view=game.art.left_meals._relay
	if not check(game.is_processing() and board._current() and sim.pace==1. and is_instance_valid(view.props) and view.props.is_visible_in_tree(),"正常生活近景"):return
	var stock:Dictionary=sim.bag.dump()
	var idle:=PackedFloat64Array([0.])
	var start:float=sim.minutes
	for i in 300:
		await process_frame
		idle.append(sim.minutes-start)
	check(absf(idle[300]-10.)<.001,"基线十秒正常倍速",idle[300])
	await shot("open")
	# 截图在帧尾返回，控制组与操作组都从 process_frame 信号起算。
	await process_frame
	var first:=Engine.get_process_frames()
	start=sim.minutes
	await _press(board.DEST)
	await _advance(.18)
	var at:float=board.elapsed
	var pause:float=sim.minutes
	sim.pace=0.
	await settle(9)
	check(board.elapsed==at and sim.minutes==pause,"暂停不偷跑")
	sim.pace=1.
	board.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(board.step==Relay.Step.READY and not board._confirm.visible,"失焦可重新准备")
	await _press(board.DEST)
	await _advance(2.2)
	if not check(board.step==Relay.Step.SPILLED,"迟接"):return
	await shot("spilled")
	if not await tap_exact("一起擦干，帮我托稳"):return
	check(board.wipe>0. and view.cloth.visible,"辅助先擦")
	await shot("wipe")
	await _advance(1.1)
	if not check(board.step==Relay.Step.HELD and board.assisted,"辅助托稳"):return
	board.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	board._confirm.pressed.emit()
	check(board.step==Relay.Step.READY and not board.assisted,"后台回准备")
	_clean(stock,"重试与旧确认")
	await _press(board.DEST)
	await _advance(.62)
	if not check(board.step==Relay.Step.PASSING,"原点重接"):return
	inspect(view,11)
	await shot("transfer")
	await _press(board.DEST)
	await settle(4)
	if not check(board.step==Relay.Step.HELD,"接稳"):return
	await shot("held")
	if not await tap_prefix("确认出锅"):return
	check(km.screen=="出锅" and sim.days.kitchen.entries.size()==1 and sim.days.kitchen.left(0)==1,"只出一锅")
	check(sim.bag.kitchen_stock(0,"胡萝卜")==2 and sim.bag.kitchen_stock(0,"牛奶")==1,"扣料一次")
	var frames:=Engine.get_process_frames()-first-9
	if not check(frames>0 and frames<idle.size(),"空操作覆盖本段",frames):return
	print("LIVE frames=",frames," idle=",idle[frames]," played=",sim.minutes-start," paused=9")
	check(absf(sim.minutes-start-idle[frames])<.0001,"同帧时钟不跳")
	ui.show_page("")
	await settle(5)
	check(not view.props.is_visible_in_tree(),"归还")
	await shot("return")
