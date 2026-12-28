extends RefCounted

const Steps = preload("res://snow_street/kitchen_steps.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const LABELS := {"零食台":"吃零食", "饮料冰箱":"开冰箱", "电视机":"雪夜下山"}
const SNACKS := ["爆米花", "星星饼干", "小蛋糕", "水果"]
var hinge: Node3D
var seat: Node3D
var angle := 0.

# 只取 house_bottom.blend 已有零件。编号来自 exchange/layout.json 的一楼批次。
# 复制局部变换及材质数据，保留共享网格，不改厨房原件或街边机台。
func install(room:Node3D) -> void:
	var wood:MultiMeshInstance3D = room.get_node("Batch4")
	var trim:MultiMeshInstance3D = room.get_node("Batch1")
	var cloth:MultiMeshInstance3D = room.get_node("Batch39")
	var w := wood.multimesh.get_buffer()
	var t := trim.multimesh.get_buffer()
	var c := cloth.multimesh.get_buffer()
	if not (_at(c,15,Vector3(1.023,.592,10.597)) and _at(w,155,Vector3(19.18,1.68,2.82)) and _at(w,475,Vector3(5.29,1.548,12.852)) and _at(t,898,Vector3(4.999,1.409,12.346))):
		push_error("一楼批次已变化，请重新核对电视角原件")
		return
	# 187398 蜂蜜色软垫。凳腿顶高 1.09 m。
	seat = _copy(cloth,c,[15],"SnackCushion",Vector3(1.023,.592,10.597))
	room.add_child(seat)
	seat.position = Vector3(7.222,1.148,10.8175)
	seat.rotation.y = -.53
	# 保留原柜的两层饮品、底座和冬青。去除选购键、出货口和指示灯。
	var remove := {}
	for i in range(482,491): remove[i]=true
	for k in 3: w[475*16+12+k] = w[155*16+12+k]
	_replace(wood,Steps._rows_except(w,remove))
	_replace(trim,Steps._rows_except(t,{898:true,899:true,900:true,901:true,902:true,903:true,904:true,905:true,907:true,908:true,909:true,910:true,911:true}))
	# 厨房薄荷绿冰箱及原配两把手（185878 至 185880）作为可开合的前扇。
	hinge = Node3D.new()
	hinge.name = "CoolerHinge"
	room.add_child(hinge)
	hinge.position = Vector3(5.95,1.548,12.16)
	var door := _copy(wood,w,[155,156,157],"MintDoor",Vector3(19.18,1.68,2.82))
	hinge.add_child(door)
	door.rotation.y = -PI/2.
	door.scale = Vector3(.15,.78,.95)
	door.position = Vector3(-.66,0,-.09)

func _at(buf:PackedFloat32Array,i:int,p:Vector3)->bool:
	var k := i*16
	return k+15<buf.size() and Vector3(buf[k+3],buf[k+7],buf[k+11]).distance_to(p)<.003

func _copy(src:MultiMeshInstance3D,buf:PackedFloat32Array,ids:Array[int],label:String,pivot:Vector3)->MultiMeshInstance3D:
	var rows := Steps._rows_of(buf,ids)
	for i in ids.size():
		for j in 3: rows[i*16+3+j*4] -= pivot[j]
	return Steps._make_batch(src,rows,label)

func _replace(src:MultiMeshInstance3D,rows:PackedFloat32Array)->void:
	var copy := src.multimesh.duplicate() as MultiMesh
	copy.instance_count = rows.size()/16
	copy.set_buffer(rows)
	src.multimesh = copy

static func spot(a:Dictionary)->String:
	if a.zone!=1:return ""
	var p:Vector2 = a.p
	if p.y>=10.02 and p.y<11.91 and p.x>=4.53 and p.x<6.08:return "饮料冰箱"
	if p.y>=10.9 and p.y<11.91 and p.x>=.62 and p.x<4.53:return "电视机"
	if p.x>=6.08 and p.x<=10.74 and p.y>=9.58 and p.y<=10.76:return "零食台"
	if p.x>10.73 and p.x<11.55 and p.y>=10.84 and p.y<12.95:return "零食台"
	return ""

func sync(game,dt:float)->void:
	if not is_instance_valid(hinge):return
	var here := spot(game.sim.actor())
	if game.ui.page in ["饮料冰箱","零食台"] and game.ui.page!=here:game.ui.show_page("")
	var goal := -1.46 if game.ui.page=="饮料冰箱" else 0.
	angle = goal if game.ui.motion_off else move_toward(angle,goal,dt*5.)
	hinge.rotation.y = angle

func page(ui)->void:
	var drinks:bool = ui.page=="饮料冰箱"
	var sim = ui.sim
	var date := Diary.day(sim)
	var who:int = sim.selected
	ui.header("每种每天一瓶，放进随身包。" if drinks else "坐一会儿，挑一样喜欢的点心。")
	for item:String in (sim.bag.DRINKS if drinks else SNACKS):
		var empty:bool = drinks and sim.bag.taken.get(item,0)==date
		var b:Button = ui.button(ui.content,item+("  ·  已取" if empty else ""),_pick.bind(ui,ui.page,item,who,date),false,22)
		b.custom_minimum_size.y = 64
		b.disabled = empty
	ui.button(ui.content,"关上冰箱" if drinks else "吃好啦",ui.show_page.bind(""),true,20).custom_minimum_size.y=62

func _pick(ui,place:String,item:String,who:int,date:int)->void:
	var sim = ui.sim
	if ui.page!=place or spot(sim.actor())!=place or sim.selected!=who or Diary.day(sim)!=date:
		ui.rebuild()
		return
	var note := "在窗边吃了"+item+"。"
	if place=="饮料冰箱":
		if not sim.bag.take_drink(who,item,date):
			ui.rebuild()
			return
		note="从小冰箱拿了"+item+"，放进了随身包。"
	sim.days.diary.record(sim,place,[who],note)
	ui.show_page("")
	sim.note(sim.HEROES[who]+note)
