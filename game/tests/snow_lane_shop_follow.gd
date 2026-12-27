extends SceneTree

const DT := 0.05

var app: Node
var sim
var last_move: Array = []


func _initialize() -> void:
	_run.call_deferred()


func reset_common(leader: int) -> void:
	app.held.clear()
	if app.ui.page != "":
		app.ui.show_page("")
	app.ui.page = ""
	app.ui.panel.hide()
	app.north.active = ""
	app.yaw = 0.0
	app.bird = false
	app.oblique = false
	app.height_m = app.OPEN_HEIGHT
	app.distance = app.OPEN_REACH
	sim.pace = 1.0
	sim.story = 0.0
	sim.meeting = false
	sim.minutes = 720.0
	sim.selected = leader
	sim.history.clear()
	sim.manual = false
	sim.flash_until = 0.0
	for i in 5:
		sim.people[i].auto = false


func place_all(center: Vector2, leader: int) -> void:
	reset_common(leader)
	sim.teams = [[0, 1, 2, 3, 4]]
	var follower_slots: Array = []
	for rank in range(1, 5):
		follower_slots.append(sim.position_for(0, center, rank))
	var slot_index := 0
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = 0
		sim.people[i].p = center if i == leader else follower_slots[slot_index]
		if i != leader:
			slot_index += 1
		sim.people[i].moving = false
		sim.people[i].waiting = false
	sim.selected = leader
	app._update_view(0.0)


func state_text() -> String:
	var values := PackedStringArray()
	for i in 5:
		var person: Dictionary = sim.people[i]
		values.append("%d=(%s,%s)" % [i, String.num(person.p.x, 3), String.num(person.p.y, 3)])
	return " ".join(values)


func idle() -> bool:
	for i in 5:
		var person: Dictionary = sim.people[i]
		if not person.tasks.is_empty() or float(person.remaining) > 0.001 or float(person.stair) >= 0.0 or float(last_move[i]) > 0.003:
			return false
	return true


func step(label: String, trace := false) -> void:
	var previous: Array = []
	for i in 5:
		previous.append(sim.people[i].p)
	var before_text := state_text()
	var time_before: float = sim.time
	app._process(DT)
	for i in 5:
		last_move[i] = previous[i].distance_to(sim.people[i].p)
	if trace:
		print("%s frame before=%s after=%s" % [label, before_text, state_text()])
		for i in 5:
			if i == sim.selected or last_move[i] <= 0.0001:
				continue
			print("%s chord i=%d clear=%s from=(%s,%s) to=(%s,%s)" % [
				label, i, sim.nav.clear(0, previous[i], sim.people[i].p),
				String.num(previous[i].x, 3), String.num(previous[i].y, 3),
				String.num((sim.people[i].p as Vector2).x, 3), String.num((sim.people[i].p as Vector2).y, 3),
			])
	print("%s sim_dt=%.5f" % [label, sim.time - time_before])


func settle(label: String) -> void:
	app.held.clear()
	var stable := 0
	for frame in 200:
		step("%s settle %d" % [label, frame])
		stable = stable + 1 if idle() else 0
		if stable >= 8:
			break
	for frame in 12:
		step("%s settle tail %d" % [label, frame])
	print("%s settled idle=%s %s" % [label, idle(), state_text()])


func _run() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	print("== snow_lane_shop_follow ==")
	app = load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	app.user_save = "user://snow_lane_shop_follow_should_never_save.cfg"
	app.ui.motion_off = true
	sim = app.sim
	last_move = [0.0, 0.0, 0.0, 0.0, 0.0]
	var center := Vector2(-62.9, -1.3)
	var leader := 4
	place_all(center, leader)
	print("INIT leader=%d title=%s welcome=%s %s" % [leader, app.title.active, app.welcome.active, state_text()])
	app.held[KEY_D] = true
	for frame in 40:
		step("push-east %d" % frame)
	app.held.clear()
	settle("after-push")
	app.held[KEY_UP] = true
	var reproduced := false
	for direction in [["north", KEY_UP], ["south", KEY_DOWN], ["west", KEY_LEFT]]:
		app.held.clear()
		app.held[direction[1]] = true
		for frame in 12:
			var previous: Array = []
			for i in 5:
				previous.append(sim.people[i].p)
			step("turn-%s %d" % [direction[0], frame], true)
			for i in 5:
				if i == sim.selected or previous[i].distance_to(sim.people[i].p) <= 0.0001:
					continue
				var clear: bool = sim.nav.clear(0, previous[i], sim.people[i].p)
				if not clear:
					reproduced = true
					print("REPRO follower=%d frame=%d from=%s to=%s clear=false" % [
						i, frame, previous[i], sim.people[i].p,
					])
	app.held.clear()
	print("REPRO_RESULT ", reproduced, " final=", state_text())
	app.queue_free()
	await process_frame
	await process_frame
	quit()
