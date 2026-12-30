extends "res://tests/snow_kitchen_late_box.gd"
## 只验节点、资源和真实账本的对应关系。场景接入和遮挡另验。
const View=preload("res://snow_street/kitchen_leave_view.gd")

func _run()->void:
	for place:String in Late.PLACES:_show_meal(place)
	for place:String in Late.PLACES:_ware(place)
	_multiple()
	_capacity()
	print("snow_leave_view ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _show_meal(place:String)->void:
	var sim:=_home()
	var view:=View.new()
	root.add_child(view)
	var k:=sim.days.kitchen
	var id:=_cook(sim,Soup)
	_at(sim,2,"后院菜园")
	check(k.pack_meal(sim,[{"id":id,"slot":1}],2,"留饭",place,1),"确认留饭")
	var before:=k.save()
	view.paint(sim,0)
	check(not view.visible and view.get_child_count()==0,"室外不创建")
	view.paint(sim,1)
	var cold:=place=="冰箱"
	var stored:Node3D=view.get_node("DoorNote" if cold else "Portion7")
	check(stored.is_visible_in_tree(),"未归时有实物提示")
	if cold:
		check(stored.position.x<18.59 and stored.position.z>2.72 and stored.position.z<3.15 and not view.has_node("Portion7"),"未归只有门签，避开把手与原有纸条")
	else:
		check(stored.position.z>6.46 and stored.get_node("Lid").visible and stored.get_node("Note").visible,"未归的餐桌上有盖有便签")
	for i in 60:view.paint(sim,1)
	check(view.get_child_count()==1 and view.get_child(0)==stored and k.save()==before,"重绘复用且不写账")
	for zone in [0,2,4,5]:
		view.paint(sim,zone)
		check(not stored.is_visible_in_tree(),"异区隐藏 "+str(zone))
	_midnight(sim,Diary.day(sim)+1)
	_reload(sim,"未归")
	k=sim.days.kitchen
	_at(sim,2,place)
	k.update(sim,5.)
	view.paint(sim,1)
	check(stored.is_visible_in_tree() and not k.open_leave(sim,k.packs[0]),"回家与送者点击不代开")
	if cold:check(not view.has_node("Portion7"),"送者不替本人从冰箱取出")
	sim.select(2)
	view.paint(sim,1)
	var node:Node3D=view.get_node("Portion7")
	var lid:Node3D=node.get_node("Lid")
	check(node.is_visible_in_tree() and lid.visible and node.get_node("Note").visible,"本人走近时有盖有便签")
	check(node.get_node("TravelBowl/Shell").mesh!=null and lid.get_node("Glaze").material_override.vertex_color_use_as_albedo,"沿用实物和釉色")
	if cold:check(absf(node.position.y-1.578)<.001 and node.position.x<18.59,"柜面高度与冰箱左侧")
	check(k.open_leave(sim,k.packs[0]),"本人开盖")
	view.paint(sim,1)
	check(not lid.visible and node.get_node("TravelBowl/Soup").is_visible_in_tree(),"盖消失，餐食保留")
	_reload(sim,"开盖")
	k=sim.days.kitchen
	view.clear_view()
	check(view.get_child_count()==0 and not view.visible,"清场")
	view.paint(sim,1)
	check(not view.get_node("Portion7/Lid").visible,"读档重建开盖")
	check(k.eat_pack(sim,0),"本人吃完")
	view.paint(sim,1)
	check(not view.visible and not view.get_child(0).visible and k.homecoming.cards.size()==1,"回信不生成残留实物")
	view.free()

func _bounds(portion:Node3D,part:MeshInstance3D)->AABB:
	return (portion.global_transform.affine_inverse()*part.global_transform)*part.get_aabb()

func _package(node:Node3D,ware:Node3D,dish:String)->void:
	var shell:=_bounds(node,ware.get_node("Shell"))
	var rim:=_bounds(node,ware.get_node("Rim"))
	var lid:=_bounds(node,node.get_node("Lid/Part02"))
	var note:Node3D=node.get_node("Note")
	check(absf(shell.position.y)<.0001 and ware.get_node("Shell").material_override.albedo_color.is_equal_approx(Color("306153")),dish+" 落台且沿用本人釉色")
	check(absf(node.get_node("Lid").position.y-rim.end.y)<.0002 and lid.end.z>=rim.end.z and lid.end.z<=.1453,dish+" 盖贴口沿且不超原宽")
	check(absf(node.get_node("Lid").position.y-.085)<.08 and note.is_visible_in_tree(),dish+" 封盖在原近景范围内，有纸签")
	if ware.name=="TravelBowl":
		check(ware.position.is_equal_approx(Vector3(0,.063,0)) and note.position.is_equal_approx(Vector3(0,.085,.148)),dish+" 保留汤碗与纸签原位")
		return
	for part:MeshInstance3D in note.find_children("*","MeshInstance3D",true,false):
		var box:=_bounds(node,part)
		check(box.position.y>=0. and box.position.z>lid.end.z,dish+" 纸签在盖与器皿前方 "+part.name)
	if ware.name=="TravelMug":
		check(_bounds(node,ware.get_node("Handle")).end.x<.1452,dish+" 杯柄不伸进邻格")

func _ware(place:String)->void:
	# 不清场就换同一人、同一格、同一制作编号的整本账，封盖与位置掩码始终相同。
	var view:=View.new()
	root.add_child(view)
	var foods:={Soup:"TravelBowl/Soup","草莓奶油蛋糕":"TravelSaucer/Pastry","草莓牛奶":"TravelMug/Drink","热可可":"TravelMug/Drink"}
	for dish:String in foods:
		var sim:=_home()
		var k:=sim.days.kitchen
		var id:=_cook(sim,dish)
		var choice:={"id":id,"slot":1}
		if dish=="草莓奶油蛋糕":
			check(k.cut(id),"先切蛋糕")
			choice.piece=4
		check(id==0 and k.rename(id,"草莓牛奶" if dish==Soup else Soup),"同编号取误导菜名 "+dish)
		_at(sim,2,"后院菜园")
		check(k.pack_meal(sim,[choice],2,"留饭",place,2),"实物留饭 "+place+dish)
		if choice.has("piece"):check(k.box_pieces(2,"留饭")=={1:4},"指定切片的归属")
		_at(sim,2,place)
		sim.select(2)
		var sealed:=k.save()
		view.paint(sim,1)
		var node:Node3D=view.get_node("Portion7")
		var food:MeshInstance3D=node.get_node_or_null(foods[dish])
		check(food!=null and node.get_child_count()==3 and node.get_node("Lid").is_visible_in_tree(),place+dish+" 独立餐具、盖、签，无旧菜")
		if not food:continue
		var ware:Node3D=food.get_parent()
		_package(node,ware,dish)
		if dish!=Soup:
			check(not node.has_node("TravelBowl") and not food.is_visible_in_tree(),dish+" 封盖不露馅也无汤")
		for i in 60:view.paint(sim,1)
		check(k.save()==sealed and view.get_node("Portion7")==node and node.get_node(foods[dish])==food,dish+" 连续重绘复用且账本不变")
		check(k.open_leave(sim,k.packs[0]),dish+" 本人开盖")
		view.paint(sim,1)
		check(food.is_visible_in_tree() and not node.get_node("Lid").visible and node.get_node("Note").visible,dish+" 只露出本格餐食，保留便签")
		if dish=="草莓奶油蛋糕":check(ware.get_node("Garnish").is_visible_in_tree(),"碟上有装饰")
		if dish in ["草莓牛奶","热可可"]:
			var color:=Color("ee7875" if dish=="草莓牛奶" else "935333")
			check(food.material_override.albedo_color.is_equal_approx(color),dish+" 杯中颜色跟随配方")
		_reload(sim,place+dish)
		view.paint(sim,1)
		check(view.get_node("Portion7")==node and node.get_node(foods[dish])==food and food.is_visible_in_tree() and not node.get_node("Lid").visible,dish+" 整档重读仍复用已开的原件")
		check(sim.days.kitchen.restore(sealed),dish+" 恢复封盖账本")
		view.paint(sim,1)
		check(node.get_node("Lid").visible and (dish==Soup or not food.visible),dish+" 重读封盖重新收起内容")
	view.free()

func _multiple()->void:
	var sim:=_home()
	var k:=sim.days.kitchen
	var view:=View.new()
	root.add_child(view)
	var id:=_cook(sim,"草莓奶油蛋糕")
	_away(sim,2)
	_away(sim,3)
	check(k.cut(id) and k.pack(sim,id,2,"留饭",0),"旧格")
	check(k.pack_meal(sim,[{"id":id,"slot":1},{"id":id,"slot":2}],2,"留饭","冰箱",2),"两格同处")
	check(k.pack_meal(sim,[{"id":id,"slot":1}],3,"留饭","餐桌",0),"同格位不同人")
	view.paint(sim,1)
	check(view.get_child_count()==2 and not view.has_node("Portion6") and view.has_node("DoorNote"),"忽略旧格，两份冷藏共用门签")
	_at(sim,2,"冰箱")
	sim.select(2)
	view.paint(sim,1)
	var left:Node3D=view.get_node("Portion7")
	var right:Node3D=view.get_node("Portion8")
	check(left.visible and right.visible and left.position.distance_to(right.position)>.3,"两格分开")
	sim.select(0)
	view.paint(sim,1)
	check(not left.visible and not right.visible and view.get_node("DoorNote").visible,"换人收回两格，门签仍在")
	check(k.reclaim(sim,1),"提前取回")
	sim.select(2)
	view.paint(sim,1)
	check(not left.visible and right.visible and view.get_node("Portion10").visible,"仅移除取回格")
	check(k.open_leave(sim,k.packs[1]),"移位后仍能开盖")
	view.paint(sim,1)
	check(not right.get_node("Lid").visible and view.get_node("Portion10/Lid").visible,"开盖独立")
	k.homecoming.forget(k.packs[1])
	view.paint(sim,1)
	check(not right.visible and not view.get_node("DoorNote").visible and view.get_node("Portion10").visible,"丢失归属不摆")
	view.free()

func _capacity()->void:
	var sim:=_home()
	var k:=sim.days.kitchen
	var view:=View.new()
	root.add_child(view)
	# 构造渲染边界，不用这些合成格测试存档或结算。
	for key in 15:
		var parcel:={"box":"留饭","id":key,"who":floori(key/3.),"slot":key%3,"sender":(floori(key/3.)+1)%5,"place":"餐桌"}
		k.packs.append(parcel)
		var row:=parcel.duplicate()
		row.unsealed=0
		k.homecoming.waiting.append(row)
	for place:String in Late.PLACES:
		for parcel in k.packs:parcel.place=place
		if place=="冰箱":
			for who in 5:
				_at(sim,who,place)
				sim.select(who)
				view.paint(sim,1)
				check(view.get_child_count()==16 and view._door_note.visible,"十五份冷藏只用一张门签")
				for i in 15:
					var tray:Node3D=view._portions[i]
					check(tray.visible==(i/3==who),"每人只取自己的三格 "+str(who)+"/"+str(i))
					if not tray.visible:continue
					check(tray.position.x>17.48 and tray.position.x<18.59 and absf(tray.position.y-1.578)<.001 and tray.position.z<1.30,"三格避开炉盘并落在柜台")
					for j in range(who*3,i):
						check(tray.position.distance_to(view._portions[j].position)>.2904*tray.scale.x,"柜面两盖无重叠")
				_at(sim,who,"餐桌")
				view.paint(sim,1)
				check(view._counter==0 and view._door_note.visible,"离开只收起台面")
			continue
		view.paint(sim,1)
		check(view.get_child_count()==15,"满格 "+place)
		check(k.entries.is_empty() and view.has_node("Portion14/TravelBowl/Shell") and view.has_node("Portion14/Lid"),"无对应制作条目时边界格沿用带盖旧碗")
		for i in 15:
			var a:Node3D=view.get_child(i)
			check(a.visible and a.position.x<9.,"餐桌实物位置")
			for j in i:
				var b:Node3D=view.get_child(j)
				check(a.position.distance_to(b.position)>.2904*a.scale.x,"两盖无重叠")
		k.entries.resize(15)
		k.entries[0]={"plan":R.recipe("草莓牛奶")}
		k.entries[1]={"plan":R.recipe("草莓奶油蛋糕")}
		k.entries[13]={"plan":"无效"}
		k.entries[14]={"plan":{"method":"搅打"}}
		view.paint(sim,1)
		check(view.has_node("Portion0/TravelMug") and view.has_node("Portion1/TravelSaucer"),"满格补入计划时只更换对应器皿")
		for key in [2,13,14]:
			check(view.has_node("Portion%d/TravelBowl"%key) and view._portions[key].get_node("Lid").visible,"空条目、非字典或不完整计划安全降级 "+str(key))
	view.free()
