extends "res://tests/family_touch_driver.gd"
## 隔离槽，从家庭游戏与近身触点开始。走位、进出、推垫使用原生活循环。
func wait_for(t,phase:String)->bool:
	for i in 260:
		await process_frame
		if t.phase==phase:
			await settle(4)
			return true
	return check(false,"等待 "+phase,t.phase)

func sequence()->void:
	game.user_save="user://tent_touch.cfg"
	game.autosave.bind(game.user_save,true)
	game.tale.begin_daily()
	game.checkpoint=[]
	ui.motion_off="--low" in OS.get_cmdline_user_args()
	sim.teams=[[0,1,2,3,4]]
	var den:bool="--den" in OS.get_cmdline_user_args()
	if den:
		for a in sim.people:a.look=2
		if "--dark" in OS.get_cmdline_user_args():
			sim.minutes=21.*60.
			game.dusk=-1.
	game.reset_camera()
	game.set_process(true)
	await settle(5)
	ui.show_page("家庭游戏")
	await settle(12)
	if not await tap_exact("帐篷") or not await tap_exact("去客厅"):return
	var t=sim.days.games.tent
	for i in 400:
		await process_frame
		if t.can_open(sim) and ui.games_menu.shortcut.visible:break
	await settle(8)
	if not check(t.can_open(sim) and not t.preview and not t.built() and ui.page=="","到达未吸附"):return
	if not await click_control(ui.games_menu.shortcut,"近身搭帐篷"):return
	await settle(12)
	if not await tap_exact("搭帐篷 · 预览"):return
	check(t.preview and game.tent_view._zoom==0.,"预览不推镜")
	await shot("preview")
	if not await tap_exact("取消预览") or not await tap_exact("搭帐篷 · 预览") or not await tap_exact("确认搭起"):return
	if den:
		if not await tap_exact("独自看绘本") or not await wait_for(t,"rest"):return
		check(t.seated==1 and t.guests==[0],"单人入座")
		await shot("solo")
		if not await tap_exact("邀请附近空闲伙伴加入"):return
		for i in 800:
			await process_frame
			if t.phase=="in" and t.elapsed>.37:break
		check(t.phase=="in","同伴正在进场")
		await shot("enter")
		if not await wait_circle(t,"rest"):return
		check(t.seated==5,"全员围读")
		await shot("circle")
		if not await tap_prefix("翻一页") or not await wait_circle(t,"rest"):return
		if not await tap_exact("一起小睡"):return
		await shot("asleep")
		if not await tap_exact("醒来看绘本") or not await tap_exact("Bobo"):return
		for i in 120:
			await process_frame
			if t.phase=="out" and t.elapsed>.38:break
		await shot("leaving")
		if not await wait_circle(t,"rest"):return
		check(t.seated==4 and 1 not in t.guests,"一只先离开")
		await shot("four")
		if not await tap_exact("邀请附近空闲伙伴加入") or not await wait_circle(t,"rest"):return
		check(t.seated==5,"离开后主动再加入")
		if not await tap_exact("钻出来") or not await wait_circle(t,""):return
		check(not t.active() and t.near(sim) and game.art.models.all(func(m):return m.visible),"退出恢复")
		await shot("returned")
	if not await tap_exact("Bobo") or not await tap_exact("钻进去看绘本") or not await wait_for(t,"rest"):return
	await shot("reading")
	if not await tap_prefix("翻一页") or not await wait_for(t,"rest"):return
	if not await tap_exact("小睡一会") or not await tap_exact("钻出来") or not await wait_for(t,""):return
	if not await tap_prefix("留在帘外 · 递软垫") or not await wait_for(t,"rest"):return
	if not await tap_exact("把软垫推进去"):return
	for i in 40:
		if t.elapsed>=.42:break
		await process_frame
	check(t.phase=="push" and t.elapsed<.58,"推垫中段",t.elapsed)
	await shot("handoff")
	if not await wait_for(t,"rest") or not await tap_exact("隔布陪睡"):return
	await shot("watch")
	if not await tap_exact("离开帘边") or not await wait_for(t,""):return
	if not await tap_exact("拆掉帐篷"):return
	check(not t.built() and t.near(sim) and not game.tent_view.root.visible and game.tent_view._zoom==0.,"拆除退镜")
	check(find_exact("搭帐篷 · 预览")!=null,"帘外拆除后仍可操作")
	await shot("removed")
	check(taps>=15 and t.page==0 and not t.cushion,"完整触屏进出")
func wait_circle(t,phase:String)->bool:
	var start:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-start<20000:
		await process_frame
		if t.phase==phase:
			await settle(6)
			return true
	return check(false,"等候依次进出 "+phase,[t.phase,t.guests,t.seated])

func run()->void:
	AudioServer.set_bus_mute(0,true)
	if await start_home():await sequence()
	await end_home()
	print("TOUCH ",checks," failures=",failed," taps=",taps," swipes=",swipes)
	quit(int(failed>0))
