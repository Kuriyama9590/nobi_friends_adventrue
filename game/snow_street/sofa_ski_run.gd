extends RefCounted

const LENGTH := 900.0
const BASE_SPEED := 12.0
const MAX_SPEED := 24.0
const WAVE_SPEED := 10.0
const START_GAP := 28.0
const MAX_GAP := 32.0
const JUMP_TIME := 1.06
const JUMP_HEIGHT := 3.38
const SPIN_SPEED := TAU / 0.8
const RECOVER_SPEED := 12.0
const STEP := 1.0 / 120.0
const AUTO_SPIN_ANGLE := PI * 1.18
const HIT_TIME := 0.45
const HIT_GAP_LOSS := 7.0
const MIN_RETRY_SPEED := 4.5
const HAZARD_XS := [
	78.0, 119.0, 163.0, 201.0, 242.0, 283.0, 321.0, 352.0,
	389.0, 424.0, 454.0, 493.0, 529.0, 561.0, 597.0, 626.0,
	659.0, 696.0, 725.0, 757.0, 786.0, 817.0, 845.0, 875.0,
]

var distance: float = 0.0
var height: float = 0.0
var angle: float = 0.0
var obstacles: Array = []
var danger: float = 0.0
var state: String = "playing"
var flips: int = 0
var hit: float = 0.0

var _speed: float = BASE_SPEED
var _grounded: bool = true
var _air: float = 0.0
var _spin: float = 0.0
var _world_y: float = 0.0
var _gap: float = START_GAP
var _held: bool = false
var _obstacle_hit: PackedByteArray = PackedByteArray()


func _init() -> void:
	reset()


func reset() -> void:
	distance = 0.0
	height = 0.0
	angle = _ground_angle(0.0)
	obstacles.clear()
	for index in HAZARD_XS.size():
		var kind: String = "log" if index % 3 == 2 or index == 15 else "rock"
		obstacles.append({"x": float(HAZARD_XS[index]), "kind": kind})
	_obstacle_hit.resize(obstacles.size())
	_obstacle_hit.fill(0)
	_speed = BASE_SPEED
	_grounded = true
	_air = 0.0
	_spin = 0.0
	_world_y = _snow_height(0.0)
	_gap = START_GAP
	_held = false
	state = "playing"
	flips = 0
	hit = 0.0
	danger = _danger_from_gap()


func press() -> bool:
	if state != "playing" or _held:
		return false
	_held = true
	if not _grounded or hit > 0.0:
		return false
	_grounded = false
	_air = 0.0
	_spin = 0.0
	return true


func release() -> void:
	_held = false


func step(dt: float, held: bool) -> void:
	if state != "playing":
		return
	if not is_finite(dt) or dt <= 0.0:
		return
	_held = held
	var remaining := dt
	while remaining > 1e-12 and state == "playing":
		var slice := minf(remaining, STEP)
		_advance(slice, held)
		remaining -= slice


func _advance(slice: float, held: bool) -> void:
	var moved := 0.0
	if hit > 0.0:
		hit = maxf(0.0, hit - slice)
		if hit < 1e-9:
			hit = 0.0
	else:
		if _grounded:
			var acceleration := 9.8 * _slope(distance) - 0.004 * _speed * _speed
			if _speed < BASE_SPEED:
				_speed = minf(BASE_SPEED, _speed + 4.5 * slice)
			else:
				_speed = maxf(BASE_SPEED, minf(MAX_SPEED, _speed + acceleration * slice))
		moved = _speed * slice
		distance += moved

	var chase := maxf(WAVE_SPEED, minf(_speed - 1.8, 11.0 + distance * 0.012))
	_gap = minf(MAX_GAP, _gap + moved - chase * slice)
	if _gap <= 0.0:
		_gap = 0.0
		state = "lost"
		danger = 1.0
		_held = false
		if _grounded:
			_world_y = _snow_height(distance)
			height = 0.0
			angle = _ground_angle(distance)
		else:
			height = maxf(0.0, _snow_height(distance) - _world_y)
		return

	if not _grounded:
		_air += slice
		if held or _spin > AUTO_SPIN_ANGLE:
			_spin = minf(TAU, _spin + SPIN_SPEED * slice)
		else:
			var completed: float = floorf(_spin / TAU + 1e-6)
			var target: float = completed * TAU
			var delta: float = target - _spin
			if absf(delta) <= RECOVER_SPEED * slice:
				_spin = target
			else:
				_spin += signf(delta) * RECOVER_SPEED * slice
		if _air + 1e-9 >= JUMP_TIME:
			var landed_flips := int(floorf(_spin / TAU + 1e-6))
			if landed_flips > 0:
				flips += landed_flips
				_speed = minf(MAX_SPEED, _speed + 1.5 * landed_flips)
			_grounded = true
			_air = 0.0
			_spin = 0.0

	if _grounded:
		_world_y = _snow_height(distance)
		height = 0.0
		angle = _ground_angle(distance)
	else:
		var progress := _air / JUMP_TIME
		var arc_height := 4.0 * JUMP_HEIGHT * progress * (1.0 - progress)
		var from_x := distance - _air * _speed
		var to_x := from_x + JUMP_TIME * _speed
		var arc_y := (
			_snow_height(from_x) * (1.0 - progress)
			+ _snow_height(to_x) * progress
			- arc_height
		)
		_world_y = minf(arc_y, _snow_height(distance) - arc_height * 0.76)
		height = maxf(0.0, _snow_height(distance) - _world_y)
		angle = (
			_ground_angle(from_x) * (1.0 - progress)
			+ _ground_angle(to_x) * progress
			+ _spin
		)

	for index in obstacles.size():
		if _obstacle_hit[index] != 0:
			continue
		var obstacle: Dictionary = obstacles[index]
		var offset := float(obstacle["x"]) - distance
		if offset > 1.2 or offset < -1.2:
			continue
		var kind: String = obstacle["kind"]
		var radius := 0.85 if kind == "log" else 0.6
		var obstacle_height := 0.58 if kind == "log" else 0.5
		if absf(offset) < radius and _world_y > _snow_height(distance) - obstacle_height - 0.15:
			_obstacle_hit[index] = 1
			_grounded = true
			_air = 0.0
			_spin = 0.0
			_world_y = _snow_height(distance)
			height = 0.0
			angle = _ground_angle(distance)
			hit = HIT_TIME
			_speed = maxf(MIN_RETRY_SPEED, _speed * 0.42)
			_gap = maxf(0.0, _gap - HIT_GAP_LOSS)
			if _gap <= 0.0:
				state = "lost"
				danger = 1.0
				_held = false
				return
			danger = _danger_from_gap()

	danger = _danger_from_gap()
	if distance >= LENGTH:
		distance = LENGTH
		_grounded = true
		_air = 0.0
		_spin = 0.0
		hit = 0.0
		_world_y = _snow_height(LENGTH)
		height = 0.0
		angle = _ground_angle(LENGTH)
		state = "won"
		_held = false
		danger = _danger_from_gap()


func _danger_from_gap() -> float:
	return clampf(1.0 - _gap / MAX_GAP, 0.0, 1.0)


func _snow_height(meters: float) -> float:
	return (
		0.16 * meters
		+ 2.6 * sin(0.06 * meters)
		+ 1.2 * (sin(0.13 * meters + 1.1) - sin(1.1))
		+ 0.31 * (sin(0.235 * meters + 2.2) - sin(2.2))
	)


func _slope(meters: float) -> float:
	return (
		0.16
		+ 2.6 * 0.06 * cos(0.06 * meters)
		+ 1.2 * 0.13 * cos(0.13 * meters + 1.1)
		+ 0.31 * 0.235 * cos(0.235 * meters + 2.2)
	)


func _ground_angle(meters: float) -> float:
	return atan(_slope(meters))
