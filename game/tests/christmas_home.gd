extends SceneTree

const Home = preload("res://christmas/home.gd")
const Hearth = preload("res://christmas/hearth.gd")
const OUT = "res://builds/verify/"
var stage := Home.new()
var checks := 0
var failures := 0
var render := false
var base := "user://eve-home-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func spawn() -> void:
	stage.save_path = base+".cfg"
	stage.photo_path = base+".png"
	root.add_child(stage)
	stage.set_process(false)
	tick(.82)

func tick(seconds := .88) -> void:
	for i in ceili(seconds*30.): stage._process(1./30.)

func snap(file: String) -> void:
	stage._process(0.)
	if not render: return
	for i in 3: await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	expect(image.save_png(OUT+file+".png")==OK,file)
	for bar in [stage.row,stage.strip,stage.rail,stage.tabs,stage.editor.modes,stage.editor.actions,stage.editor.palette]:
		if not bar.is_visible_in_tree(): continue
		for child in bar.get_children():
			expect(Rect2(0,0,1281,801).encloses(child.get_global_rect()),file+" 超出屏幕 "+child.text)

func run() -> void:
	render = DisplayServer.get_name()!="headless"
	spawn()
	var ed := stage.editor
	var house := stage.house
	expect(house.valid(house.area(),0),"默认客厅占地")
	stage.memory.wear(1,true,true)
	stage.memory.share(1,1)
	stage.memory.wear(1,false,false)
	expect(stage.memory.knows(1) and not "还在" in stage.memory.greeting(1),"脱下衣饰保留记忆")
	stage.decorate()
	expect(stage.mode=="decorate","布置入口")
	ed.pick(0)
	ed.move(Vector2(4,4))
	expect(not ed.settle(),"阻止与合影毯重叠")
	ed.restore()
	ed.finish("floor")
	ed.finish("wall")
	ed.cancel()
	expect(house.area().floor==0 and house.area().wall==0,"放弃装潢")
	stage.decorate()
	ed.resize_next()
	ed.resize_next()
	expect(house.bounds(ed.draft)==Vector2(12,9),"扩大客厅")
	ed.finish("floor")
	ed.finish("wall")
	ed.undo(false)
	expect(ed.draft.wall==0,"撤销")
	ed.undo(true)
	expect(ed.draft.wall==1,"重做")
	ed.pick(4)
	var rugs := []
	for i in 4:
		var textile := stage.room.Weave.rug(i)
		expect(textile!=null and textile.get_size()==Vector2(608,400) and textile==stage.room.Weave.rug(i),"缓存纹样")
		if render and textile:
			var cloth := textile.get_image()
			var signature := hash(cloth.get_data())
			expect(not rugs.has(signature),"四款纹样各不相同")
			rugs.append(signature)
			cloth.save_png(OUT+"eve-rug%d.png"%i)
	ed.repaint()
	ed.settle()
	for fixture in [[5,4.23,.7],[6,8.1,1.],[7,1.8,4.],[8,1.5,2.25],[9,10.9,3.],[10,9.5,3.],[11,5.48,.6],[12,3.55,3.],[13,7.95,2.41],[14,6.65,.78],[15,10.,4.8],[16,9.25,6.64],[17,9.25,7.91],[18,3.,7.5],[19,1.91,6.52],[20,7.96,8.44],[21,1.96,7.68]]:
		ed.add_piece(fixture[0])
		ed.move(Vector2(fixture[1],fixture[2]))
		expect(ed.settle(),"摆放 %d %s" % [fixture[0],ed.invalid])
		if ed.index>=0: ed.restore()
	ed.add_piece(28)
	ed.move(Vector2(4.55,7.6))
	ed.rotate_piece()
	ed.repaint()
	await snap("eve-edit")
	expect(ed.settle(),"木马落地")
	ed.pick(ed.draft.items.size()-1)
	ed.remove_piece()
	ed.undo(false)
	expect(ed.draft.items[-1].kind==28 and ed.draft.items[-1].turn==1,"恢复旋转")
	await snap("eve-catalog")
	ed.save()
	expect(stage.mode=="free","保存家园 "+ed.hint)
	if stage.mode!="free" or stage.room.fixtures.size()<22:
		quit(1)
		return
	tick()
	await snap("eve-large")
	for i in 5:
		stage.select_friend(i)
		stage.start(2)
		stage.set_id = [1,2,4,6,3][i]
		stage.outfit_set()
		for color in i%4: stage.change_tint()
		if i==2:
			stage.select_slot(3)
			stage.try_style(2)
		tick()
		await snap("eve-model%d"%i)
		stage.confirm()
		stage.leave()
		tick()
		expect(house.wear[i]!=Hearth.EMPTY,"保存搭配")
		var look: Array = house.wear[i].duplicate()
		stage.start(2)
		stage.undress()
		stage.leave()
		tick()
		expect(house.wear[i]==look,"取消搭配")
	stage.start(4)
	stage.toggle(2)
	tick()
	await snap("eve-friends")
	stage.leave()
	tick()
	if render:
		for k in 3:
			stage.start(4)
			stage.toggle(k)
			stage.frame_style(k+1)
			tick()
			stage.confirm()
			tick(1.2)
			for frame in 5: await RenderingServer.frame_post_draw
			tick()
			expect(stage.picture!=null and stage.mode=="free","带框快门")
			if stage.picture: stage.picture.get_image().save_png(OUT+"eve-photo%d.png"%k)
		stage.show_album()
		expect(stage.keepsake.pages.size()==3,"三张合影")
		stage.flip_photo(-1)
		expect(stage.keepsake.index==2,"相册循环")
		await snap("eve-album")
		stage.leave()
	stage.select_friend(0)
	for i in range(5,22):
		stage.visit(i)
		var fun := stage.fun
		tick(.52)
		expect(stage.mode=="visit" and fun.kind==i,"点家具 %d"%i)
		match i:
			9:
				for a in 3:
					for b in 3:
						fun.mix(a)
						fun.bake(b)
						tick(.53)
						if a+b==0: await snap("eve-oven")
						fun.serve()
						if a==2 and b==1:
							tick(.2)
							await snap("eve-macaron")
						fun.feed()
						fun.reset()
				expect(house.stamps.get("golden")==9,"九款金黄饼干")
				fun.recipe_book()
				await snap("eve-recipes")
			14:
				for j in 3:
					fun.new_phrase()
					tick(4.42)
					expect(fun.step==2,"听曲")
					fun.key((fun.phrase[0]+1)%4)
					expect(fun.last_note==0,"弹错重来")
					for n in fun.phrase: fun.key(n)
					expect(fun.step==4 and fun.round_no==j+1,"接旋律")
				await snap("eve-piano")
			_:
				fun.activate()
				tick(.22)
				if i in [5,7,19]: await snap("eve-use%d"%i)
				expect(house.stamps.has("use"+str(i)),"互动记录")
		stage.leave()
		tick(.08)
		expect(stage.mode=="free","离开互动")
	stage.social(1)
	stage.fun.together(3)
	stage.fun.guess(1)
	tick()
	await snap("eve-play")
	stage.leave()
	stage.play_cards()
	var puzzle := stage.cards
	var first: int = puzzle.deck.find("合影")
	puzzle.press(first)
	puzzle.press(first)
	expect(puzzle.turned.size()==1,"同一张不能配对")
	puzzle.press(puzzle.deck.find("赴约"))
	expect(puzzle.turned.size()==2 and puzzle.found.is_empty(),"翻错保留一轮")
	await snap("eve-pairs")
	for icon in puzzle.SYMBOLS:
		puzzle.press(puzzle.deck.find(icon))
		puzzle.press(puzzle.deck.rfind(icon))
	expect(puzzle.found.size()==12 and house.stamps.best==7,"配对奖励")
	stage.leave()
	stage.panel("journal")
	await snap("eve-journal")
	stage.read_page(5)
	await snap("eve-stats")
	stage.leave()
	stage.panel("rooms")
	stage.change_room(1)
	expect(stage.mode=="decorate","新建厨房")
	ed.cancel()
	expect(not house.rooms.has(1),"取消新建")
	stage.panel("rooms")
	stage.change_room(1)
	for fixture in [[9,1.,1.],[10,2.45,1.],[31,3.8,1.],[32,5.,1.],[24,5.95,1.],[16,4.,3.],[17,4.,4.26],[23,6.97,4.5],[30,1.5,4.]]:
		ed.add_piece(fixture[0])
		ed.move(Vector2(fixture[1],fixture[2]))
		expect(ed.settle(),"厨房摆放 %d %s" % [fixture[0],ed.invalid])
	ed.save()
	tick()
	await snap("eve-kitchen")
	expect(stage.house.current==1 and stage.mode=="free","厨房入住")
	for i in 5:
		stage.select_friend((i+1)%5)
		stage.visit(0)
		var fun := stage.fun
		fun.show_orders()
		tick()
		if i==2: await snap("eve-orders")
		expect(stage.journal.visible and fun.step==6,"点单簿")
		fun.order_for(i)
		var recipe: int = house.ORDERS[i]
		fun.mix(floori(recipe/3.))
		fun.bake(recipe%3)
		tick(.53)
		fun.serve()
		fun.feed()
		tick(.55)
		expect(house.stamps.has("order"+str(i)),"完成指定饼干")
		stage.leave()
	expect(stage.fun.orders_done()==5 and is_instance_valid(stage.room.garland),"五份订单与挂饰")
	stage.room_photo()
	stage.room_pose(3)
	tick()
	expect(not stage.cast.sprites[0].visible and stage.mode=="portrait","只拍房间")
	if render:
		for i in 4:
			if i: stage.room_photo()
			stage.frame_style(i)
			stage.room_pose(3-i)
			stage.snap_room()
			tick(1.3)
			for frame in 4: await RenderingServer.frame_post_draw
			tick()
			expect(stage.mode=="free" and house.current==1,"房间照片返回")
		stage.show_album()
		expect(stage.keepsake.pages.size()==6,"七次快门保留六张")
		stage.flip_photo(3)
		await snap("eve-decorated")
		stage.leave()
	else: stage.leave()
	stage.panel("rooms")
	stage.change_room(2)
	ed.resize_to(3)
	for j in range(22,35):
		ed.add_piece(j)
		ed.move(Vector2(1.5+(j-22)%5*2.7,1.5+floori((j-22)/5.)*2.7))
		expect(ed.settle(),"其余家具 "+str(j))
	ed.save()
	tick()
	expect(stage.mode=="free","卧室入住 "+ed.hint)
	if stage.mode=="free":
		for i in stage.room.fixtures.size():
			stage.visit(i)
			stage.fun.activate()
			tick(.26)
			stage.leave()
			expect(stage.mode=="free","其他家具互动")
	else: ed.cancel()
	stage.start(2)
	expect(stage.house.current==0,"回客厅换装")
	stage.leave()
	tick()
	stage.persist()
	await snap("eve-lived")
	for person in 5:
		for task in 4:
			if house.stars(person)==4: break
			stage.panel("journal")
			stage.read_page(person)
			stage.wish()
			if stage.mode=="social": stage.fun.together(1)
			else: stage.confirm()
			stage.leave()
			tick(.71)
		expect(house.stars(person)==4,"完成愿望")
	expect(house.complete_count()==5 and stage.room.charms.get_child_count()==15,"窗边星星")
	await snap("eve-stars")
	stage.toggle_follow()
	tick()
	expect(stage.camera.size<7. and stage.camera.rotation.x>-.68,"跟随近景")
	await snap("eve-follow")
	stage.start(2)
	stage.select_slot(1)
	stage.try_style(4)
	stage.tint_part()
	stage.select_slot(0)
	stage.try_style(3)
	stage.tint_part()
	stage.tint_part()
	var chosen := stage.accents.duplicate()
	stage.favorite()
	stage.unify_parts()
	stage.undress()
	expect(house.favorites[0][2]==chosen,"收藏单件颜色独立")
	stage.show_closet()
	await snap("eve-closet")
	stage.recall(0)
	expect(stage.accents==chosen and stage.trial[0]==3,"衣橱试穿")
	stage.confirm()
	stage.leave()
	tick()
	stage.select_friend(3)
	stage.start(2)
	stage.recall(0)
	stage.unify_parts()
	stage.leave()
	tick()
	expect(house.accents[3]==Hearth.SAME and house.accents[4]==chosen,"换人取消")
	stage.hunt.begin()
	tick()
	var hunt := stage.hunt
	expect(hunt.targets.size()==5 and stage.mode=="hunt","布置后寻星")
	hunt.find(Vector2.ZERO)
	expect(hunt.mistakes==1 and hunt.cursor==0,"寻星猜错")
	hunt.hint()
	tick()
	await snap("eve-hunt")
	for k in hunt.targets:
		for obj in house.area().items:
			if obj.kind!=k: continue
			var screen := stage.camera.unproject_position(Vector3(obj.at.x,.05,obj.at.y))
			hunt.find(screen)
			tick(.24)
			break
	expect(hunt.cursor==5 and house.stamps.has("hunt") and not house.stamps.has("perfect_hunt"),"提示后完成寻星")
	await snap("eve-found")
	hunt.take_photo()
	tick()
	expect(stage.keepsake.kind==4 and stage.station==4,"专属相框")
	await snap("eve-constellation")
	stage.leave()
	tick()
	stage.toggle_follow()
	tick()
	var saved := house.rooms.duplicate(true)
	var wardrobe := house.wear.duplicate(true)
	var dyes := house.dyes.duplicate()
	var notes := house.stamps.duplicate(true)
	stage.queue_free()
	await process_frame
	stage = Home.new()
	spawn()
	expect(stage.house.rooms==saved,"重开房间")
	expect(stage.house.favorites.size()==1 and stage.house.accents[4]==chosen and stage.house.favorites[0][2]==chosen,"重新打开衣橱")
	expect(stage.house.wear==wardrobe and stage.house.dyes==dyes,"重开衣柜配色")
	for key in notes:
		if stage.house.stamps.get(key)!=notes[key]: print("不同 ",key," ",typeof(key)," ",notes[key]," ",stage.house.stamps.get(key))
	expect(stage.house.stamps==notes,"重开手帐")
	stage.queue_free()
	await process_frame
	for ext in [".cfg",".png",".cfg.tmp","-1.png","-2.png","-3.png","-4.png","-5.png"]:
		if FileAccess.file_exists(base+ext): DirAccess.remove_absolute(base+ext)
	# Dummy 音频线程在节点释放后还需一轮混音来归还最后的采样。
	await create_timer(.15).timeout
	print("Christmas home: %d checks, %d failed" % [checks,failures])
	quit(1 if failures else 0)
