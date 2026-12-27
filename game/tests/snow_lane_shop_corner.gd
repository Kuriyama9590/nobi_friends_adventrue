extends SceneTree

const Walk := preload("res://snow_street/walk.gd")

var walk: Walk


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var district: Node = load("res://snow_street/district.scn").instantiate()
	var paths: Array = district.get_meta("paths") if district.has_meta("paths") else []
	district.free()
	walk = Walk.new(paths)
	print("CORNER_RECTS_BEGIN")
	for r: Array in paths:
		if float(r[0]) <= -57.0 and float(r[2]) >= -65.0 and float(r[1]) <= 3.0 and float(r[3]) >= -5.0:
			print("RECT=", r)
	print("CORNER_GRID x=-66..-60 step=.1 z=-3.5..3 step=.1; #=blocked")
	for zi in 66:
		var z := -3.5 + 0.1 * float(zi)
		var line := ""
		for xi in 61:
			var x := -66.0 + 0.1 * float(xi)
			line += "#" if walk.allows(Vector2(x, z)) else "."
		print("z%5.1f %s" % [z, line])
	print("CORNER_POINTS")
	for p: Vector2 in [
		Vector2(-63.379, -0.709), Vector2(-63.325, -0.867),
		Vector2(-63.0, -0.5), Vector2(-62.5, -0.5), Vector2(-62.0, -0.5),
	]:
		print("P=", p, " allows=", walk.allows(p), " edge=", walk.at_edge(p), " display=", walk.at_display(p), " seat=", walk.at_seat(p))
	print("FAILED_CHORD clear=", walk.clear(Vector2(-63.379, -0.709), Vector2(-63.325, -0.867)))
	quit()
