extends SceneTree

const Home = preload("res://christmas/home.gd")
const OUT = "res://builds/verify/"
var stage := Home.new()
var checks := 0
var failures := 0
var render := false

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(reason)

func tick(seconds := 1.) -> void:
	for n in int(seconds*60.): stage._process(1./60.)

func snap(file: String) -> void:
	if not render: return
	for i in 3: await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	expect(image.save_png(OUT+file+".png")==OK,file)

func run() -> void:
	render = DisplayServer.get_name()!="headless"
	var base := "user://christmas-test-%d" % OS.get_process_id()
	stage.save_path = base+".cfg"
	stage.photo_path = base+".png"
	root.add_child(stage)
	stage.set_process(false)
	tick(.8)
	await snap("home")
	for i in 5:
		stage.select_friend(i)
		var before := stage.poses.duplicate()
		stage.invite()
		tick()
		expect(stage.station==Home.SUGGEST[i],"邀请落点")
		stage.leave()
		tick()
		expect(stage.poses[i].is_equal_approx(before[i]),"邀请还原")
		expect(stage.memory.outfit(i)==0 and stage.memory.last_food(i)==-1 and stage.light,"取消无副作用")
	for i in 5:
		for j in 2:
			stage.select_friend(i)
			stage.start(3)
			stage.toggle(j)
			tick()
			stage.confirm()
			stage.confirm()
			tick(1.3)
			expect(stage.partner==(i+1+j)%5 and stage.memory.last_food(i)==j,"分食配对")
			if i==4 and j==1: await snap("berry")
			stage.leave()
			tick()
	stage.select_friend(4)
	stage.start(2)
	stage.toggle(1)
	stage.toggle(2)
	tick()
	await snap("coat")
	stage.confirm()
	stage.leave()
	tick()
	expect(stage.memory.knows(4) and stage.memory.outfit(4)==3,"穿戴")
	stage.start(1)
	stage.toggle(0)
	tick()
	await snap("lights")
	stage.confirm()
	stage.leave()
	tick()
	expect(not stage.memory.lit,"熄灯存储")
	stage.start(1)
	stage.toggle(0)
	stage.confirm()
	stage.leave()
	tick()
	stage.start(0)
	stage.confirm()
	tick()
	await snap("sofa")
	stage.leave()
	tick()
	stage.start(4)
	tick()
	await snap("pose")
	stage.confirm()
	tick(1.2)
	if render:
		expect(not stage.hud.visible,"快门隐藏界面")
		for j in 4: await RenderingServer.frame_post_draw
		expect(stage.picture!=null and FileAccess.file_exists(stage.photo_path),"合影落盘")
		if stage.picture: stage.picture.get_image().save_png(OUT+"photo.png")
	tick()
	expect(stage.mode=="free","快门后恢复")
	for spot in Home.SPOTS: expect(stage._clear(spot),"交互点可站立")
	for i in 100:
		stage.move_friend(4,Vector2(.04,0))
	expect(stage.points[4].x<7. or stage.points[4].y>5.49,"餐台不可穿行")
	stage.start(5)
	stage.confirm()
	expect(stage.mode=="title","门外")
	stage.come_home()
	expect(stage.points[4]==Vector2(4,5.5),"回家")
	var again := Home.new()
	again.save_path = stage.save_path
	again.photo_path = stage.photo_path
	stage.queue_free()
	await process_frame
	root.add_child(again)
	expect(again.memory.knows(4) and again.memory.outfit(4)==3 and again.memory.lit,"重开记忆")
	if render: expect(again.picture!=null,"重开照片")
	for path in [again.save_path,again.photo_path]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	again.queue_free()
	await process_frame
	# Dummy 音频线程在节点释放后还需一轮混音来归还最后的采样。
	await create_timer(.15).timeout
	print("Christmas 3D: %d checks, %d failed" % [checks,failures])
	quit(1 if failures else 0)
