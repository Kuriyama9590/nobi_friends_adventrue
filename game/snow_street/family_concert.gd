extends RefCounted
## 《木勺和锅盖》手帐合奏。只存上次节目单和场次，排练、倒数和未完的一局不入档。
const Drum = preload("res://snow_street/drum_song.gd")
const Audio = preload("res://snow_street/drum_audio.gd")
const Songs = preload("res://snow_street/drum_repertoire.gd")
const Choices = preload("res://snow_street/companion_choices.gd")
const PIECE := Songs.KITCHEN
const WINDOW := .22
const MAX_SHOWS := 1000000000

var program: Dictionary = {}
var player := -1
var leads: Array = []
var practice := false
var paused := false
var running := false
var clock := 0.
var cursor := 0
var hits := [0, 0, 0]
var missed := 0
var _recovering := false
var reply := ""
var applause := -1.
var _floor := -1
var _date: Array = []


static func valid_program(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 4 or not value.has_all(["shows", "player", "leads", "hits"]):
		return false
	if not value.shows is int or value.shows < 1 or value.shows > MAX_SHOWS:
		return false
	if not value.player is int or value.player not in range(5) or not _pair(value.leads, value.player):
		return false
	if not value.hits is Array or value.hits.size() != 3:
		return false
	for i in 3:
		if not value.hits[i] is int or value.hits[i] < (0 if i == 2 else 1) or value.hits[i] > [8, 8, 12][i]:
			return false
	return true


static func _pair(pair: Variant, who: int) -> bool:
	return pair is Array and pair.size() == 2 and pair[0] is int and pair[1] is int \
			and pair[0] in range(5) and pair[1] in range(5) and pair[0] != pair[1] and who not in pair


static func available(sim) -> String:
	var days = sim.days
	if days.games.active():
		return "还在躲猫猫，等大家找齐再开场吧。"
	if not days.games._quiet(sim) or days.furniture.reading.active() or sim.manual or sim.pace <= 0.:
		return "等午饭后，大家都闲下来再开场吧。"
	if sim.actor().zone not in [1, 2]:
		return "先回家，再请大家一起敲吧。"
	for i in 5:
		var friend: Dictionary = sim.people[i]
		if friend.zone != sim.actor().zone:
			return "等大家在家里同一层碰面吧。"
		if not Choices.free_to_play(friend) or friend.remaining > 0. or friend.bath_wait:
			return "等 %s 忙完再开场吧。" % sim.HEROES[i]
	return ""


func begin(sim, pair: Array, rehearsal: bool) -> bool:
	if running or sim.days.games.concert != self or not _pair(pair, sim.selected) or available(sim) != "":
		return false
	player = sim.selected
	_floor = sim.actor().zone
	_date = [sim.year, sim.month, sim.date]
	leads = pair.duplicate()
	practice = rehearsal
	running = true
	paused = false
	clock = 0.
	cursor = 0
	hits = [0, 0, 0]
	missed = 0
	_recovering = false
	applause = -1.
	reply = "听前奏，等拍条满了再敲。"
	return true


func current(sim) -> bool:
	return sim.days.games.concert == self and sim.selected == player and sim.actor().zone == _floor \
			and _date == [sim.year, sim.month, sim.date] and available(sim).is_empty()


func stop() -> void:
	running = false
	paused = false


# 各领四小节，最后六小节合奏。玩家每半小节跟一次，伙伴负责原谱中的连敲与切分。
func total() -> int:
	return 16 if practice else 28


func end_time() -> float:
	return Audio.TUTTI_START if practice else Audio.DURATION


func target() -> float:
	return Audio.INTRO_END + cursor * Audio.BAR * .5


func part() -> int:
	return 0 if cursor < 8 else (1 if cursor < 16 else 2)


func advance(sim, seconds: float) -> void:
	if not running or paused or not is_finite(seconds) or seconds < clock:
		return
	if not current(sim):
		stop()
		reply = "这次先收好鼓，等大家再聚。"
		return
	clock = minf(seconds, end_time())
	while cursor < total() and clock > target() + WINDOW:
		missed += 1
		_recovering = true
		cursor += 1
		reply = "伙伴替你接住了，下一拍再来。"
	if clock < end_time():
		return
	stop()
	if practice:
		reply = "排练结束，想再试一次也行。"
	elif hits[0] == 0 or hits[1] == 0:
		reply = "两位伙伴领奏时各跟上一拍，就能留下节目单。"
	else:
		program = {"shows": mini(MAX_SHOWS, program.get("shows", 0) + 1), "player": player,
				"leads": leads.duplicate(), "hits": hits.duplicate()}
		reply = "最后一个音落下，大家一起鼓掌！"


func tap(sim, seconds: float) -> bool:
	if not running or paused or not is_finite(seconds) or seconds < clock:
		return false
	advance(sim, seconds)
	if not running or cursor >= total() or absf(clock - target()) > WINDOW:
		return false
	hits[part()] += 1
	applause = clock
	cursor += 1
	reply = "接回来了！下一拍也一起。" if _recovering else "听到了，跟你一起拍！"
	_recovering = false
	return true
