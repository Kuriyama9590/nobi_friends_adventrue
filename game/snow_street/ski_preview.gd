extends SubViewport
## 电视侧拍样片。只读比赛，单独摆动已有角色的头身、手脚；板线沿用原画面。
const Cast = preload("res://nobi_study/friend_models.gd")
const Run = preload("res://snow_street/sofa_ski_run.gd")
const Library = preload("res://snow_street/winter_library.gd")
const Yard = preload("res://snow_street/library/front_yard.res")
const CONTACT := Vector2(306, 497)
const PIVOT := 58.
const PIXELS := 100.
const SIDE := 352
const YAW := .72

var actor: Node3D
var powder: Node3D
var phase := ""
var center := Vector2.ZERO
var board_at := Vector2.ZERO
var angle := 0.
var _airborne := false
var _pressed_for := 1.


func setup(hero: int) -> void:
	transparent_bg = true
	own_world_3d = true
	gui_disable_input = true
	size = Vector2i(SIDE, SIDE)
	render_target_update_mode = UPDATE_DISABLED
	var lens := Camera3D.new()
	lens.set_orthogonal(SIDE / PIXELS, .1, 12.)
	lens.position.z = 5.
	add_child(lens)
	lens.current = true
	actor = Cast.make(hero)
	add_child(actor)
	# 沿用前院飞雪，独立实例只动已有碎屑，不碰院子里的网格和材质。
	powder = Node3D.new()
	add_child(powder)
	var snow := StandardMaterial3D.new()
	snow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	snow.albedo_color = Color("ecf6ff")
	var flake := Library.make(Yard, "飞雪", {"powder":snow})
	powder.add_child(flake)
	for i in 11:
		powder.add_child(flake.duplicate())


func restart(run: Run) -> void:
	_pressed_for = 1.
	_airborne = false
	sample(run, 0., false)


func sample(run: Run, dt: float, soft: bool) -> void:
	var in_air := not run._grounded
	if in_air or run.hit > 0. or run.state != "playing":
		_pressed_for = 1.
	elif _airborne:
		_pressed_for = 0.
	else:
		_pressed_for += dt
	_airborne = in_air
	var stumble := Run.HIT_TIME - run.hit
	var lost := run.state == "lost"
	var won := run.state == "won"
	phase = "glide"
	if won or lost:
		phase = run.state
	elif run.hit > 0.:
		phase = "fall" if stumble < .25 else "recover"
	elif in_air:
		phase = "push" if run._air < .14 else "flip" if .1 < run._spin and run._spin < TAU - .1 else "air"
	elif _pressed_for < .28:
		phase = "press"

	# 画面横向 20 像素/米、垂直 15 像素/米。板底贴坡，腾空绕腰翻，镜头不转。
	var slope := atan(.75 * tan(run.angle - run._spin))
	angle = slope + run._spin
	center = CONTACT + Vector2(0., -run.height * 20.) + Vector2(0., -PIVOT).rotated(slope)
	board_at = center + Vector2(0., PIVOT).rotated(angle)
	var push := 1. - smoothstep(.05, .21, run._air) if in_air else 0.
	var tuck := sin(run._spin * .5) if in_air else 0.
	var land := 1. - smoothstep(.055, .28, _pressed_for)
	var fall := smoothstep(0., .1, stumble) * (1. - smoothstep(.25, Run.HIT_TIME, stumble))
	if lost:fall = 1.
	var lift := float(won)
	var axis := Basis(Vector3.BACK, -angle)
	actor.position = axis * Vector3(0., (9. - PIVOT) / PIXELS, 0.)
	actor.basis = axis * Basis(Vector3.UP, YAW - .54 * lift) * .0063
	_pose(push, tuck, land, fall, lift)
	_spray(soft, slope, run, stumble)


func _pose(push: float, tuck: float, land: float, fall: float, lift: float) -> void:
	var dip := 15. * land + 12. * tuck + 7. * fall - 8. * push
	var lean := .14 + .19 * land + .26 * tuck - .22 * push - .21 * lift
	var body := Transform3D(Basis(Vector3.RIGHT, lean), Vector3(0., -dip * .72, 5.))
	var head := Transform3D(Basis(Vector3.RIGHT, lean - .09 - .18 * fall),
			Vector3(0., -dip, 48. * lean))
	var pose := {"body":body, "head":head, "tail":body}
	for side: float in [-1., 1.]:
		var key := "left_" if side < 0. else "right_"
		var spread := 15. * (land + push) - 36. * tuck
		var reach := -14. + 22. * push + 49. * tuck + 26. * land
		var hand := Vector3(side * spread, 22. * push - dip, reach)
		hand = hand.lerp(Vector3(4., -26., -24.) if side < 0. else Vector3(-8., 11., 34.), fall)
		pose[key + "hand"] = Transform3D(Basis(Vector3.BACK, side * (.48 * lift - .52 * tuck)), hand)
		var foot := Vector3(side * (6. * push - 7. * tuck), 0.,
				side * (13. + 7. * land - 9. * tuck) + 13. * fall)
		pose[key + "foot"] = Transform3D(Basis(Vector3.UP, side * .21), foot)
	var cel := "beam" if lift > 0. else "pout" if fall > .25 else "smile"
	actor.animate(pose, cel, 0., false)
	# 坐倒绕髋，板上的双脚不跟上身翻进雪里。撑地那只爪到板面就停。
	if fall > 0.:
		var hip := Vector3.UP * 42.
		var turn := Basis(Vector3.BACK.rotated(Vector3.UP, -YAW), 1.04 * fall)
		var pivot := Transform3D(turn, hip - turn * hip)
		for key in ["body", "tail", "head", "left_hand", "right_hand"]:
			var part: Node3D = actor.parts[key]
			part.transform = pivot * part.transform
		var paw: Node3D = actor.parts.left_hand
		paw.position.y = maxf(paw.position.y, 16.)
	elif lift > 0.:
		# 冲线后把两爪举到脸颊旁。常规滑行的手位会被限制在躯干两侧。
		actor.parts.left_hand.position = Vector3(-61., 76., 38.)
		actor.parts.right_hand.position = Vector3(61., 76., 38.)
	if DisplayServer.get_name() != "headless":
		render_target_update_mode = UPDATE_ONCE


func _spray(soft: bool, slope: float, run: Run, stumble: float) -> void:
	var crash := run.hit > 0.
	var age := stumble / .37 if crash else run._air / .16 if _airborne else _pressed_for / .29
	powder.visible = not soft and run.state == "playing" and age < 1.
	if not powder.visible:return
	# 雪屑从雪面抛出，不随空中的板转动。
	powder.basis = Basis(Vector3.BACK, -slope)
	powder.position = powder.basis * Vector3(0., -PIVOT / PIXELS, 0.) + Vector3.UP * run.height * .2
	for i in powder.get_child_count():
		var flake: Node3D = powder.get_child(i)
		var u := minf(1., age * (1. + .065 * (i % 5)))
		var h := (.24 if _airborne else .75 if crash else .46) * (.5 + .5 * sin(i * 2.4) ** 2)
		var x := -.34 - u * (.28 + .065 * i)
		if crash:x = .17 + u * (.64 if i % 2 else -.88)
		flake.position = Vector3(x, .03 + 4. * h * u * (1. - u), .38)
		flake.scale = Vector3.ONE * maxf(.001, (.04 + .012 * (i % 4)) * (1. - u * u))


func paint(board: Control, berry: Color) -> void:
	board.draw_set_transform(board_at, angle)
	board.draw_line(Vector2(-49, -4), Vector2(51, -4), berry, 10., true)
	board.draw_set_transform(Vector2.ZERO)
	if DisplayServer.get_name() != "headless":
		board.draw_texture(get_texture(), center - Vector2.ONE * (SIDE * .5))
