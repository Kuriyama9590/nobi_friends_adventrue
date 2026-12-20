extends SceneTree

## 可复现的试玩录像。交由 verify_render.ps1 在隔离桌面以 24 帧录制。
## 只操作独立演示档，任何一步不满足预期都停止录像。
const Home = preload("res://christmas/home.gd")
var game := Home.new()
var failed := false
var base := "user://eve-tour-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]

func _initialize() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for i in count: await process_frame

func require(ok: bool, label: String) -> bool:
	if not ok:
		failed = true
		push_error(label)
		quit(1)
	return ok

func locate(kind: int) -> int:
	for i in game.room.data.items.size():
		if game.room.data.items[i].kind==kind: return i
	return -1

func run() -> void:
	if not require(DisplayServer.get_name()!="headless","须由隔离渲染脚本运行"): return
	seed(122419)
	game.save_path = base+".cfg"
	game.photo_path = base+".png"
	root.add_child(game)
	game.house.wear = [[0,0,0,0],[5,5,3,3],[4,0,2,1],[7,0,5,3],[0,2,4,2]]
	game.house.dyes = [0,1,0,0,2]
	game.first_evening()
	await frames(40)
	game.move_in(2)
	await frames(30)
	var bear := locate(21)
	if not require(bear>=0,"没有小熊"): return
	var ed := game.editor
	ed.pick(bear)
	var start: Vector2 = ed.draft.items[bear].at
	for i in 26:
		ed.move(start.lerp(Vector2(2.5,4.35),smoothstep(0.,25.,float(i))))
		await frames(1)
	ed.repaint()
	await frames(11)
	if not require(ed.settle(),ed.invalid): return
	ed.finish("wall")
	await frames(20)
	ed.save()
	if not require(game.mode=="free","客厅未保存"): return
	await frames(28)
	game.toggle_follow()
	game.trail = game.nav.route(game.points[0],game.house.area().items[4].at,game.blocks,game.span)
	await frames(48)
	game.toggle_follow()
	await frames(21)
	game.start(2)
	await frames(24)
	game.set_id = 1
	game.outfit_set()
	await frames(22)
	game.select_slot(3)
	game.try_style(2)
	await frames(22)
	game.tint_part()
	game.favorite()
	await frames(24)
	game.confirm()
	await frames(19)
	game.leave()
	await frames(22)
	game.panel("rooms")
	await frames(19)
	game.change_room(1)
	await frames(12)
	ed.bundle()
	await frames(28)
	ed.save()
	if not require(game.mode=="free" and locate(9)>=0,"厨房未就绪"): return
	await frames(31)
	game.visit(locate(9))
	await frames(28)
	game.fun.show_orders()
	await frames(35)
	game.fun.order_for(1)
	await frames(17)
	game.fun.mix(2)
	await frames(19)
	game.fun.bake(2)
	await frames(65)
	game.fun.serve()
	await frames(32)
	game.fun.feed()
	await frames(36)
	game.leave()
	await frames(15)
	game.panel("rooms")
	game.change_room(0)
	await frames(25)
	game.visit(locate(14))
	await frames(23)
	game.fun.free_play()
	for key in [0,1,2,2,3,2,1,0]:
		game.fun.key(key)
		await frames(7)
	await frames(13)
	game.leave()
	game.hunt.begin()
	for kind in game.hunt.targets:
		await frames(20)
		game.hunt.hint()
		await frames(10)
		var at: Vector2 = game.room.data.items[locate(kind)].at
		game.hunt.find(game.camera.unproject_position(Vector3(at.x,.05,at.y)))
	if not require(game.house.stamps.has("hunt"),"本轮寻星没完成"): return
	await frames(34)
	game.hunt.take_photo()
	await frames(30)
	game.toggle(2)
	await frames(28)
	game.confirm()
	await frames(48)
	if not require(game.picture!=null and game.mode=="free","合影未保存"): return
	game.show_album()
	await frames(53)
	game.queue_free()
	for suffix in [".cfg",".png"]:
		if FileAccess.file_exists(base+suffix): DirAccess.remove_absolute(base+suffix)
	print("Christmas tour: OK")
	quit()
