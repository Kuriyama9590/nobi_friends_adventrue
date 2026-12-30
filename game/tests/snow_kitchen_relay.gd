extends "res://tests/snow_kitchen_touch.gd"
## 从生活场景的灶台进入，同一锅会经历接迟、失焦、换人和出锅。
const Relay=preload("res://snow_street/kitchen_relay.gd")
const Book=preload("res://snow_street/kitchen_book.gd")
const SAVE:="user://relay_snapshot.cfg"
const CLIP_FPS:=20
const CLIP_KEYS:=[4,9,16,17] # 同一勺的 .15、.40、.75 秒和接稳
var clipping:=false
var clips:=0
var captures:=0
var board:Relay

func _paired()->bool:
	board=ui.content.find_child("KitchenRelay",true,false) as Relay
	if not check(is_instance_valid(board),"第三步出现接力板"):return false
	if not check(await scroll_to(board,"接力板"),"画板进入可触区域"):return false
	return check(board.step==Relay.Step.READY,"从准备开始")

func _at(p:Vector2)->Vector2:
	return board.get_global_transform_with_canvas()*(board.size*.5+(p-board.WORK_SIZE*.5)*board._zoom())

func _press(p:Vector2,shift:=Vector2.ZERO)->void:
	var start:=_at(p)
	if not check(visible_rect(board).has_point(start),"触点在画板内",start):return
	send_pointer(start,true,4)
	await settle(1)
	_release_bowl(start,shift)
	await settle(1)

func _release_bowl(start:Vector2,shift:Vector2)->void:
	if shift!=Vector2.ZERO:
		var drag:=InputEventScreenDrag.new()
		drag.index=4
		drag.relative=shift
		drag.position=start+shift
		root.push_input(drag,true)
	send_pointer(start+shift,false,4)
	taps+=1

func _advance(to:float)->void:
	for i in 800:
		if not is_instance_valid(board) or board.step!=Relay.Step.PASSING or board.elapsed>=to:return
		await process_frame
	check(false,"交接计时能推进至 "+str(to))

func _frame(index:int)->void:
	if not rendered:return
	# 只取不含文字和按钮的真实画板，保留与全景截图的对应关系。
	await RenderingServer.frame_post_draw
	var crop:=_board_image(canvas_rect(board))
	if crop!=null:_save_key(crop,index)

func _board_image(rect:Rect2)->Image:
	var image:=root.get_texture().get_image()
	var scale:=Vector2(image.get_size())/root.get_visible_rect().size
	var region:=Rect2i(rect.position*scale,rect.size*scale)
	if not check(region.has_area() and Rect2i(Vector2i.ZERO,image.get_size()).encloses(region),"画板样片边缘完整",region):return null
	return image.get_region(region)

func _save_key(crop:Image,index:int)->void:
	if check(crop.save_png(output.path_join("pass-%d.png"%index))==OK,"保存关字案板 %d"%index):captures+=1

# 000 按住碗，001 松手开始递勺。016 再按、017 松手；不接则 043 洒出。
# 只接管画板的时钟。正式 _refresh 会重开自动处理，每次都要在等绘制前关回去。
func _clip(stock:Dictionary,catch_it:bool)->bool:
	var key:="pass" if catch_it else "spill"
	var result_at:=17 if catch_it else 43
	var length:=result_at+13
	var result:=Relay.Step.HELD if catch_it else Relay.Step.SPILLED
	var saved:=0
	# 出锅按钮会挤出滚动条，空白边距随之改变。跟随正式画布的原点，绝不缩放或补边。
	var extent:=_at(board.WORK_SIZE)-_at(Vector2.ZERO)
	var point:=_at(board.DEST)
	var pixels:=Vector2i.ZERO
	var previous:=PackedByteArray()
	if not check(visible_rect(board).has_point(point) and board.step==Relay.Step.READY,"从可点的碗开始"):return false
	for i in length:
		if i>=2 and i<=result_at:
			board._process(1./CLIP_FPS)
		if i==0 or (catch_it and i==16):
			send_pointer(point,true,4)
		elif i==1:
			_release_bowl(point,Vector2(12,0) if catch_it else Vector2.ZERO)
		elif catch_it and i==17:
			_release_bowl(point,Vector2.ZERO)
		board.set_process(false)
		if rendered:await RenderingServer.frame_post_draw
		else:await process_frame
		var expected:=Relay.Step.READY if i==0 else (Relay.Step.PASSING if i<result_at else result)
		var clock:=clampi(i-1,0,result_at-1)/float(CLIP_FPS)
		if not check(board.step==expected and is_equal_approx(board.elapsed,clock)
				and board._current() and not board.assisted and not board.scoop and board._chef==0 and board._mate==1,
				"同一对搭档按步交接，不自动接稳",[key,i,board.step,board.elapsed]):return false
		var down:=i==0 or (catch_it and i==16)
		if not check(board._pointer==(4 if down else Relay.NONE) and (not down or board._armed)
				and board._confirm.visible==(expected==Relay.Step.HELD)
				and (find_exact("接住这一勺")!=null)==(expected==Relay.Step.PASSING and clock>=Relay.ARRIVE),
				"保留单指与接碗、确认时机",[key,i]):return false
		var area:=Rect2(_at(Vector2.ZERO),extent)
		if not check(AudioServer.is_bus_mute(0) and area.end.is_equal_approx(_at(board.WORK_SIZE))
				and visible_rect(board).grow(.001).encloses(area)
				and sim.bag.dump()==stock and sim.days.kitchen.entries.is_empty(),
				"静音、全板同框，确认前不扣料不出锅",[key,i,area,visible_rect(board)]):return false
		if rendered:
			var crop:=_board_image(area)
			if crop==null:return false
			if i==0:pixels=crop.get_size()
			var data:=crop.get_data()
			if (i>0 and i<=16) or i==result_at:
				if not check(data!=previous,"舀、递与结果切换时实拍不能停帧",[key,i]):return false
			previous=data
			var path:=output.path_join("%s-clip-%03d.png"%[key,i])
			if not check(crop.get_size()==pixels and crop.save_png(path)==OK,"保存等尺寸关字连拍",path):return false
			saved+=1
			if catch_it and i in CLIP_KEYS:_save_key(crop,CLIP_KEYS.find(i)+1)
	if not check(saved==(length if rendered else 0),"连拍数量 "+key,saved):return false
	clips+=1
	print("RELAY_CLIP ",key," fps=",CLIP_FPS," samples=",length," frames=",saved," result=",result_at," pixels=",pixels)
	return true

func _clean(stock:Dictionary,label:String)->void:
	check(sim.bag.dump()==stock and sim.days.kitchen.entries.is_empty(),label+"不扣料、不出锅")

func _start_relay()->bool:
	# 通用触屏夹具用一个空书签压低推荐。存档专项要从合法、未读的书架开始。
	sim.days.furniture.reading.bookmarks.clear()
	sim.people[1].p=sim.people[0].p+Vector2(.64,.2)
	sim.people[2].p=sim.people[0].p+Vector2(.1,.72)
	sim.done.erase("breakfast_goal")
	if not check(sim.bag.receive_parcel({"胡萝卜":4}),"补四根胡萝卜"):return false
	ui.rebuild()
	await settle(5)
	if not check(sim.save_at(SAVE) and sim.read_at(SAVE),"接力前基线可整档重读"):return false
	ui.rebuild()
	await settle(4)
	if not await tap_prefix("看看做法    ·    胡萝卜浓汤"):return false
	if not check(find_prefix("直接做好")!=null,"手势以外保留快捷入口"):return false
	if not await tap_exact("一起动手"):return false
	if not await tap_exact("切好配菜"):return false
	if not await tap_exact("沿锅边搅拌"):return false
	var original:=find_prefix("舀一勺尝味")
	if not check(original!=null,"保留单人舀汤"):return false
	if not await tap_exact("和伙伴接力"):return false
	if not await tap_exact("和 "+sim.HEROES[1]+" 接力"):return false
	return await _paired()

func _misses(stock:Dictionary)->bool:
	var right:=board.DEST
	if not await tap_exact("换我接碗"):return false
	if not check(not board.scoop,"对调分工，主厨接碗"):return false
	await _press(board.SOURCE)
	check(board.step==Relay.Step.READY,"按错误一端不接手")
	var p:=_at(right)
	send_pointer(p,true,1)
	send_pointer(p,true,2)
	send_pointer(p,false,2)
	check(board.step==Relay.Step.READY,"第二指不能接管第一指")
	send_pointer(p+Vector2(200,0),false,1)
	check(board.step==Relay.Step.READY,"滑出抬手不接管")
	await _press(right)
	if not check(board.step==Relay.Step.PASSING,"点碗示意，搭档开始舀"):return false
	await _press(right)
	check(board.step==Relay.Step.PASSING,"提前点不算接稳")
	board.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(board.step==Relay.Step.READY,"失焦退回准备")
	_clean(stock,"失焦")
	await _press(right)
	ui.show_page("")
	await settle(4)
	_clean(stock,"收起一半")
	ui.show_page("家庭厨房")
	await settle(5)
	if not await _paired():return false
	check(board.scoop,"重进不自动接上一勺")
	if not await tap_exact("换我接碗"):return false
	if clipping:
		if not await _clip(stock,false):return false
	else:
		await _press(right)
		await _advance(Relay.LAST+.1)
	if not check(board.step==Relay.Step.SPILLED and find_prefix("确认出锅")==null,"接迟溅出，不能出锅"):return false
	_clean(stock,"接迟")
	await shot("spilled")
	if not await tap_prefix("一起擦干，再来一次"):return false
	if not check(board.step==Relay.Step.READY,"一起擦干可重试"):return false
	if not await tap_exact("帮我托稳"):return false
	await _advance(1.1)
	check(board.step==Relay.Step.HELD and board.assisted,"辅助能托稳")
	_clean(stock,"托稳仍待确认")
	var pending:=find_prefix("确认出锅")
	if not check(pending!=null,"托稳后先看到出锅按钮"):return false
	board.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	pending.pressed.emit()
	check(board.step==Relay.Step.READY and not board.assisted and not pending.visible,"切后台重置托稳与确认")
	_clean(stock,"后台重放")
	if not await tap_exact("帮我托稳"):return false
	await _advance(1.1)
	# 换人后调用旧画板的确认，不能跨人出锅。
	var stale:=find_prefix("确认出锅")
	if not check(stale!=null,"托稳后单列出锅确认"):return false
	sim.selected=2
	stale.pressed.emit()
	_clean(stock,"换人")
	sim.selected=0
	sim.people[1].busy="睡觉"
	stale.pressed.emit()
	_clean(stock,"搭档不在")
	sim.people[1].busy=""
	await settle(4)
	if not await tap_exact("和伙伴接力"):return false
	return await _paired()

func _success(stock:Dictionary)->bool:
	if not await tap_exact("换我接碗"):return false
	if not await scroll_to(board,"再接一次"):return false
	await shot("before-pass")
	if clipping:
		if not await _clip(stock,true):return false
	else:
		await _press(board.DEST,Vector2(12,0))
		if not check(board.step==Relay.Step.PASSING,"轻微抖动仍正常开始"):return false
		await _advance(.12)
		await _frame(1)
		await _advance(.39)
		await _frame(2)
		await _advance(.73)
		await _frame(3)
		await _press(board.DEST)
	if not check(board.step==Relay.Step.HELD and not board.assisted,"单指接稳"):return false
	if not clipping:await _frame(4)
	await _press(board.DEST)
	_clean(stock,"接稳后再点画板")
	await shot("received")
	if not await tap_prefix("确认出锅"):return false
	if not check(km.screen=="出锅" and sim.days.kitchen.entries.size()==1,"只出一锅"):return false
	var item:Dictionary=sim.days.kitchen.entries[0]
	check(sim.bag.kitchen_stock(0,"胡萝卜")==2 and sim.bag.kitchen_stock(0,"牛奶")==1,"只扣两根胡萝卜和一份奶")
	check(item.chef==0 and item.helper==1 and item.relay=={"ladle":1,"helped":false},"按实际分工留一份记录")
	var lines:Array=sim.days.diary.pages[Diary.day(sim)].lines
	var found:=lines.filter(func(line):return line.kind=="厨房" and line.detail.contains("接力"))
	check(found.size()==1 and found[0].who==[0,1],"日记只记一起下厨的两只")
	await shot("one-soup")
	if not await tap_exact("便当与留饭"):return false
	check(km.screen=="装盒" and km.selected==0 and sim.days.kitchen.left(0)==1,"接力出的同一锅可装盒，预览不扣份")
	await swipe(-270.)
	await swipe(270.)
	return true

func _records()->void:
	var data:Dictionary=sim.days.kitchen.save()
	var older:=data.duplicate(true)
	older.entries[0].erase("relay")
	var book:=Book.new()
	check(book.restore(older) and not book.entries[0].has("relay"),"旧档不补合作历史")
	for fake in [null,{},{"ladle":4,"helped":true},{"ladle":true,"helped":false},{"ladle":1,"helped":4},{"ladle":1,"helped":false,"extra":2}]:
		var bad:=data.duplicate(true)
		bad.entries[0].relay=fake
		check(not Book.new().restore(bad),"拒绝损坏的接力记录",fake)
	check(sim.save_at(SAVE) and sim.read_at(SAVE) and sim.days.kitchen.save()==data,"成品与参与者可随整档重读")
	var before:Dictionary=sim.bag.dump()
	check(sim.days.kitchen.cook(sim,R.recipe("胡萝卜浓汤"),-1,{"ladle":0,"helped":false})==-1 and before==sim.bag.dump(),"没有搭档不许伪造接力")
	var quick:int=sim.days.kitchen.cook(sim,R.recipe("胡萝卜浓汤"))
	check(quick==1 and not sim.days.kitchen.entries[quick].has("relay"),"直接做饭不误记接力")

func run()->void:
	clipping="--relay-clip" in OS.get_cmdline_user_args()
	if clipping:AudioServer.set_bus_mute(0,true)
	if await prepare() and await _start_relay():
		var stock:Dictionary=sim.bag.dump()
		if await _misses(stock) and await _success(stock):_records()
	if is_instance_valid(game):game.free()
	await settle(3)
	if clipping:check(clips==2,"接稳与接迟分别完整走一遍",clips)
	check(taps>=15 and swipes>0 and (not rendered or captures==4),"包含真实点按、滚动和要求的取帧",[taps,swipes,captures])
	print("KITCHEN_RELAY ",checks," checks, ",failed," failures, ",taps," taps, ",swipes," swipes, ",captures," frames")
	quit(int(failed>0))
