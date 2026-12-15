extends "res://tests/old_boat_story.gd"

## 鼠标和键盘标记目的地后队伍必须原地等待。后续步行由测试模拟方向输入。
const TOUR := "res://builds/河岸扩建/"


func _shot(name: String,clean := false) -> void:
	var shown := game.ui.visible
	if clean:
		game.ui.hide()
		game.party.focus = false
		game.party.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image != null and image.save_png(TOUR+name+".png") == OK,"导出 "+name)
	game.ui.visible = shown
	game.party.focus = true


func _to(id: String,via := "") -> void:
	var m := game.ui.chart
	_tap(KEY_TAB)
	_check(m.visible and not game.ui.controls.visible,"Tab 打开地图")
	if not m._buttons.has(id) or not m._buttons[id].visible:
		_check(false,"地图缺少 "+id)
		m.close()
		return
	var before := game.party.leader.position
	_click(m._center(id))
	_tick(15)
	_check(not m.visible and game.destination == id and game.ui.bearing.visible,"标记 "+id)
	_check(game.party.leader.position == before,"标记后原地等玩家 "+id)
	_go(id,via,true)
	_tick(21)
	_check(game.destination.is_empty() and not game.ui.bearing.visible,"抵达收起指引 "+id)
	_check(game._nearby() == id,"抵达后出现正确互动 "+id)
	if Story.Map.LANDMARKS.has(id): _check(game.footprints.has(id),"足迹 "+id)
	_check(game.step == Story.Step.MEET and not game.party.aboard,"地图不代玩家接受委托或登船")


func _ship_map() -> void:
	var m := game.ui.chart
	var place := "舱内" if game.party.indoor else "甲板"
	var foot := game.party.leader.position
	_check(game.party.aboard and not game.ui.minimap.is_visible_in_tree(),place+"隐藏小地图")
	_tap(KEY_TAB)
	_check(m.visible and m._pin.position.is_equal_approx(m.project(Story.SPOTS.enter)),
		place+"打开河岸图时仍指向登船点")
	_click(m._center("camp"))
	_click(Vector2(365,300))
	_tap(KEY_RIGHT)
	_tap(KEY_E)
	_check(m.visible and game.destination.is_empty() and not game.marker.is_finite()
		and game.party.leader.position == foot,place+"地图仅供查看，鼠标键盘都不能落标")
	_tap(KEY_TAB)
	_check(not m.visible and not game.ui.minimap.is_visible_in_tree(),place+"合图后小地图保持隐藏")


func _controls() -> void:
	var m := game.ui.chart
	var mini := game.ui.minimap
	_check(mini.is_visible_in_tree() and not mini.folded,"岸上默认展开小地图")
	_click(mini.toggle.get_global_rect().get_center())
	_tick(1)
	_check(mini.folded and mini.toggle.is_visible_in_tree() and not m.visible,"折叠小地图后保留展开按钮")
	await _shot("15-收起小地图")
	_click(mini.toggle.get_global_rect().get_center())
	_tick(1)
	_check(not mini.folded and not m.visible and game.destination.is_empty(),"恢复小地图不误标地点")
	_click(mini.get_global_rect().get_center())
	_check(m.visible and not mini.is_visible_in_tree(),"点击小地图打开河岸图")
	_tap(KEY_TAB)
	_check(not m.visible and mini.is_visible_in_tree(),"按 Tab 合图后恢复小地图")
	_click(game.ui.compass.position+game.ui.compass.size/2)
	_check(m.visible and m._buttons.size() == 16,"罗盘打开河岸图")
	_check(m._pin.position.is_equal_approx(m.project(game.party.leader.position)),"队伍位置正确")
	for id in m._buttons:
		for other in m._buttons:
			if id == other: continue
			_check(not m._buttons[id].get_rect().has_point(m._center(other)),"地图点位彼此分开")
	await _shot("02-地图")
	var before := game.party.leader.position
	var clock := game.clock
	_paused("查看河岸图")
	_walk(KEY_RIGHT,10)
	_tap(KEY_B)
	_tap(KEY_C)
	_check(game.clock == clock and game.party.leader.position == before,"看地图期间停步")
	_check(not game.ui.folio.visible and not m._cursor.is_empty(),"方向键选点，书页不抢输入")
	_tap(KEY_E)
	_tick(45)
	_check(not m.visible and not game.destination.is_empty() and game.party.leader.position == before,"键盘标点不会移动")
	await _shot("10-方位指引")
	_tap(KEY_TAB)
	var marked := game.marker
	_click(Vector2(64,65),MOUSE_BUTTON_RIGHT)
	_check(not m.visible and game.marker == marked,"合上地图保留标记")
	_walk(KEY_A,5)
	_check(game.party.leader.position.x < before.x and game.marker == marked,"选别的方向仍能保留标记")
	_tap(KEY_ESCAPE)
	_check(not game.marker.is_finite(),"取消标记")
	_tap(KEY_TAB)
	_click(Vector2(365,300))
	_check(game.destination == "pin" and not m.visible,"地图任意位置落标")
	_tap(KEY_TAB)
	_tap(KEY_DELETE)
	_check(not game.marker.is_finite(),"在地图内删除标记")
	var foot := game.party.leader.position
	_click(game.world.to_global(game.world.RIVER_SKIFF))
	_tick(20)
	_check(game.destination == "enter" and game.marker == Story.SPOTS.enter
		and game.party.leader.position == foot and not game.party.aboard,"远处点小船只标岸上的登船点")
	_click(game.world.to_global(Vector2(1950,1340)))
	_tick(3)
	_check(game.destination == "enter" and game.party.leader.position == foot,"点击水面保留标记")
	_check(not game.world.motion._waves.is_empty(),"水面涟漪")
	_tap(KEY_ESCAPE)
	_tap(KEY_TAB)
	_click(m._center("orchard"))
	_tick(16)
	_check(game.ui.bearing._at_edge and game.party.leader.position == foot,"远处地标只显示指向")
	await _shot("11-远处指引")
	_tap(KEY_ESCAPE)
	_tap(KEY_TAB)
	_tap(KEY_ESCAPE)
	_check(not m.visible,"Esc 关地图")
	_tap(KEY_B)
	_tap(KEY_TAB)
	_check(game.ui.folio.visible and not m.visible,"读手记时地图不抢键")
	_tap(KEY_ESCAPE)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TOUR))
	await _start()
	var w := game.world
	await _shot("01-新河岸")
	await _controls()
	_to("camp")
	_tap(KEY_E)
	_check(w.outfit.worn and w.sites.camp.active,"营地围巾和火光")
	_tap(KEY_E)
	_check(not w.outfit.worn,"收回围巾")
	_tap(KEY_E)
	w.magnify(1.47/w.zoom_goal)
	_tick(42)
	await create_timer(0.35).timeout
	await _shot("03-松林营地",true)
	_to("spring")
	_tap(KEY_E)
	_check(w.sites.spring.active,"泉水顺序发光")
	w.magnify(0.82/w.zoom_goal)
	_approach(Vector2(-1270,1076),"湖岸","",true)
	_tick(151)
	await _shot("12-湖边",true)
	var center := Vector2.ZERO
	for p in w.fish._fish:
		center += p/w.fish.COUNT
		_check(((p-w.fish.LAKE)/w.fish.RADII).length() <= 0.9,"鱼尾留在水里")
	_check(center.distance_to(game.party.leader.position) < 210,"安静站在岸边会引来小鱼")
	var before := w.fish._fish.duplicate()
	_click(w.to_global(center))
	_tick(11)
	var scattered := 0
	for i in w.fish.COUNT:
		if w.fish._fish[i].distance_to(center) > before[i].distance_to(center)+18: scattered += 1
	_check(scattered >= 5,"点击水面后鱼群游开")
	w.magnify(1.22/w.zoom_goal)
	_to("lookout")
	_tap(KEY_E)
	_check(w.sites.lookout.active,"七星连线")
	await _shot("04-湖畔观星",true)
	w.magnify(0.69/w.zoom_goal)
	_to("bakery","北桥")
	_click(w.to_global(w.sites.bakery.position+Vector2(30,-120)))
	_check(w.sites.bakery.active,"点击春饼铺可以烤饼")
	_to("chime")
	_tap(KEY_E)
	_tap(KEY_1)
	_tap(KEY_2)
	_tap(KEY_3)
	_check(not game.outing.solved,"敲错风铃能重试")
	_tap(KEY_E)
	_tap(KEY_2)
	_tap(KEY_3)
	_tap(KEY_1)
	_check(game.outing.solved and game._journal_log().contains("泉水"),"黄蓝红解开风铃")
	await _shot("05-三声风铃")
	_to("orchard")
	w.magnify(1.78/w.zoom_goal)
	_tick(39)
	_tap(KEY_E)
	_tick(26)
	await create_timer(0.66).timeout
	await _shot("06-苹果园",true)
	_check(w.sites.orchard.active and w.outfit._gift.visible,"摇落苹果并举起")
	_walk(KEY_DOWN,3)
	_check(not w.outfit._gift.visible,"走动后收起苹果")
	w.magnify(1.18/w.zoom_goal)
	_approach(Vector2(4240,2385),"花坡","",true)
	_tick(131)
	_check(w.flowers._resting,"停在花丛旁等候蝴蝶")
	await _shot("13-野花坡",true)
	_walk(KEY_S,4)
	_check(not w.flowers._resting,"走动惊起蝴蝶")
	w.magnify(1.45/w.zoom_goal)
	_to("press")
	_tap(KEY_E)
	_tick(31)
	await _shot("07-木刻摊",true)
	_check(w.sites.press.active,"拓纸")
	w.magnify(0.83/w.zoom_goal)
	_to("sluice","南桥")
	_tap(KEY_E)
	await create_timer(0.79).timeout
	await _shot("08-水闸",true)
	_check(w.sites.sluice.active,"开闸")
	_tick(27)
	_check(w.motion._flow > 0.9,"水闸增加局部流速")
	_tap(KEY_E)
	_tick(27)
	_check(w.motion._flow == 0,"落闸后水流回落")
	_to("net")
	_tap(KEY_E)
	_check(w.searching,"纸船要找三颗珠子")
	_tap(KEY_TAB)
	_check(game.ui.chart._buttons.size() == 19,"地图有三处浅滩")
	await _shot("09-浅滩地图")
	_tap(KEY_TAB)
	for id in ["rushes","bend","drift"]:
		_to(id)
		_tap(KEY_E)
		_check(w.inspected.has(id) and game._nearby() != id and not w.pearls[id].visible,"浅滩只拾取一次")
		_tap(KEY_TAB)
		_check(not game.ui.chart._buttons[id].visible,"拿过的珠子不再引路")
		_tap(KEY_TAB)
	_to("net")
	_tap(KEY_E)
	_check(game.outing.returned and not w.searching and w.sites.net.windows,"三颗珠子装回纸船")
	w.magnify(1.9/w.zoom_goal)
	_tick(38)
	await _shot("14-纸船的窗",true)
	w.magnify(0.8/w.zoom_goal)
	_to("enter")
	_check(game.ui._place.text == "浅滩渡口" and game.ui.minimap.is_visible_in_tree(),"抵达登船点仍在岸上")
	_cross("enter")
	_check(game.ui._place.text == "孩子的小船","登船后显示甲板地名")
	_ship_map()
	_cross("leave")
	_check(game.ui.minimap.is_visible_in_tree() and not game.ui.minimap.folded,"下船后恢复岸上的小地图")
	_go("enter")
	_tap(KEY_TAB)
	_click(game.ui.chart._center("orchard"))
	_tick(2)
	var target := game.marker
	var mini := game.ui.minimap
	_check(game.destination == "orchard" and mini._marker == target,"小地图跟随大图标记")
	_click(mini.toggle.get_global_rect().get_center())
	_click(w.to_global(w.RIVER_SKIFF))
	_tick(42)
	_check(game.party.aboard and not game.ui.bearing.visible,"近处点小船登船，收起远方指引")
	_go("leave")
	_click(w.cover.to_global(Vector2(-354,48)))
	_tick(42)
	_check(not game.party.aboard and mini.folded and mini.toggle.is_visible_in_tree(),"点短板上岸，保留小地图折叠状态")
	_click(mini.toggle.get_global_rect().get_center())
	_tick(2)
	_check(game.destination == "orchard" and mini._marker == target and game.ui.bearing.visible,"上岸后恢复原有标记和指引")
	_tap(KEY_ESCAPE)
	_cross("enter")
	_cross("door")
	_ship_map()
	_go("kid")
	_interact(Step.ORDER)
	_check(w.outfit.worn,"支线穿戴进入船舱保留")
	print("River map: %d checks, %d failed" % [checks,failed])
	quit(1 if failed else 0)
