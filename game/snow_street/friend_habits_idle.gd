extends RefCounted
## 空闲姿态和字幕只在场景内有效，读档或切换接管对象时重新判断。
const Pose = preload("res://snow_street/companion_pose.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const Games = preload("res://snow_street/home_games.gd")
const Furniture = preload("res://snow_street/family_furniture_art.gd")
const Lines = {
	[0, 1]: ["你看这张这么专心，在看我吧？", "嗯，看你一眼，比吃糖还提神。"],
	[3, 0]: ["站这看旧照发呆，不会看饿了吧？", "才刚有点感动，被你一说真饿了。"],
	[4, 3]: ["下回再合影，镜头放低才稳当。", "行，下回蹲着拍，绝不让你踮脚。"],
	[0, 2]: ["你也不夸夸咱俩，光站着看。", "心里夸着呢，没你嘴快罢了。"],
	[4, 0]: ["下回再聚，全听我安排。", "行呀，先紧着好吃的来！"],
	[3, 1]: ["咱俩站墙边，倒像在值班。", "那你先歇着，这边我替你看着。"],
	[1, 4]: ["我是不是挡着你看了？", "才没有，我早找好角度了。"],
	[2, 3]: ["你手又痒了，想抓拍谁呢？", "哪敢乱拍，肯定先问过你。"],
	[1, 2]: ["跟你站一块，不用找话聊。", "那你现在不也在找话？"],
	[2, 4]: ["里头有我，我总不敢细看。", "先看我，看惯了再挪过去。"]
}
const PHOTO_TIME := 6.8
const ANSWER_END := 5.2
const WINDOW_TIME := 4.5
const INTERVAL := 42.
var scene := {}
var elapsed := 0.
var next_at := 0.
var _viewer := -1
var _day := 0
var _daily := false
var _last_time := 0.
var _started := 0.
var _first_shown := false
var _quiet := false
var _reply_started := false
var _reply_shift := 0.
var _last_photo := ""
var _peek := false

func _available(game, zone:int, dressing:bool) -> bool:
	var sim = game.sim
	var days = sim.days
	var habits = days.habits
	var moments = game.art.moments
	if zone != 1 or dressing or not habits._open(sim) or sim.manual or sim.actor().stair >= 0.:
		return false
	# 西墙裁切时 observe().busy 也为真。北窗独处仍须遵守所有实际占用和中断。
	if not game.ui.visible or game.photo_wall.interrupted or game.ui.concert_menu.active() \
			or game.after.echo.active or game.tale.sleigh.active or game.skiing.visible or days.tale.away:
		return false
	if game.tale.guiding() or game.eve.active or game.title.active or game.welcome.active or game.routes.visible \
			or game.fitting.active or game.outing.active or game.yard.active or game.workshop.active \
			or game.story_log.opened or game.confirming_save() or game.managing_saves() or game.album_viewing():
		return false
	# 玩家单独做的动作不占用墙前两位。触碰、合照和其他演出仍优先。
	var solo:bool = moments.current.get("kind") in ["stretch","breath"] and moments.current.ids == [sim.selected]
	if moments.blocked(game) or (not moments.current.is_empty() and not solo) or not moments.pending.is_empty() \
			or game.pointing or game.contact.captured or game.contact.multiple or game.ui.motion_off:
		return false
	return not days.games.active() and not days.games.concert.running and not days.furniture.reading.active() \
			and days.duet.action == "" and days.duet.state != "invited" and days.bonds.action.is_empty() \
			and days.portrait.is_empty() and not habits.lost.active()

static func _free(game, i:int) -> bool:
	var sim = game.sim
	var habits = sim.days.habits
	if i not in range(5) or i == sim.selected or sim.people[i].zone != 1 or game.art.hearth_seat == i:
		return false
	if not habits._free(sim,i) or habits._listed(i) or i in sim.days.river.party:
		return false
	var bonds = sim.days.bonds
	return not bonds.holds_pair(sim) or i not in [bonds.invite.lead, bonds.invite.mate]

func _photo(game, view:Dictionary) -> Dictionary:
	if not view.visible or view.busy or view.photos.is_empty():
		return {}
	var sim = game.sim
	var ids := []
	for group in view.occupants:
		for i in group:
			if i not in ids:
				ids.append(i)
	if ids.size() != 2 or not _free(game,ids[0]) or not _free(game,ids[1]):
		return {}
	var a:Vector2 = sim.people[ids[0]].p
	var b:Vector2 = sim.people[ids[1]].p
	if a.distance_to(b) < .84 or a.distance_to(b) > 2.65 or not sim.nav.clear(1,a,b):
		return {}
	if not Lines.has(ids):
		ids.reverse()
	var selected := {}
	for photo in view.photos:
		if not photo.known or not Diary._valid_people(photo.who) or not ids.all(func(i):return i in photo.who):
			continue
		var paper:Sprite3D = game.photo_wall.paper[photo.slot]
		# 开口前筛掉被第三人邀约遮住的相格。已经在读的同一格仍检查出画及原有遮挡。
		var reading:bool = _first_shown and scene.get("id") == photo.id
		if not paper.is_visible_in_tree() or not _enough_in_view(game,paper,reading):
			continue
		if scene.get("id") == photo.id:
			selected = photo
			break
		if selected.is_empty() or selected.id == _last_photo:
			selected = photo
	if selected.is_empty():
		return {}
	var slot:int = selected.slot
	for i in ids:
		if not game.camera.is_position_in_frustum(sim.at(i) + Vector3.UP):
			return {}
	return {"ids":ids, "id":selected.id, "slot":slot, "target":game.photo_wall.paper[slot].global_position}

static func _paper_bounds(camera:Camera3D,paper:Sprite3D) -> Rect2:
	# Sprite3D 更新网格前 AABB 可能为空，直接按相纸实际像素尺寸投影。
	var half:Vector2 = paper.texture.get_size() * paper.pixel_size * .5
	var rect := Rect2(camera.unproject_position(paper.global_position),Vector2.ZERO)
	for x in [-half.x,half.x]:
		for y in [-half.y,half.y]:
			var point := paper.to_global(Vector3(x,y,0.))
			if camera.is_position_behind(point):
				return Rect2()
			rect = rect.expand(camera.unproject_position(point))
	return rect

static func _enough_in_view(game,paper:Sprite3D,reading:=false) -> bool:
	var rect := _paper_bounds(game.camera,paper)
	var screen:Rect2 = game.get_viewport().get_visible_rect()
	if rect.size.x < 42. or rect.size.y < 34.:
		return false
	# 窄屏时照片虽在视锥内，菜单和邀约卡仍会盖住相纸。
	var inside := screen.intersection(rect)
	var area := inside.get_area()
	for block in _hud_bounds(game,reading):
		area -= inside.intersection(block).get_area()
	return area >= rect.get_area()*.7

static func _hud_bounds(game,reading:=false) -> Array[Rect2]:
	var ui = game.ui
	var controls := [ui.compact,ui.tray,ui.prompt,ui.invite_button,ui.notice_label,ui.current,game.art.moments.bubble]
	if not reading:
		controls.append(ui.habits_menu.shortcut)
	if ui.phone:
		controls.append_array([ui.touch.first,ui.touch.door,ui.touch.sit])
	var result:Array[Rect2] = []
	for button in controls:
		if is_instance_valid(button) and button.is_visible_in_tree():
			result.append(button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,button.size))
	return result

func _window(game) -> Dictionary:
	var sim = game.sim
	var spot:Vector2 = Games.SPOTS[2][1]
	if not game.art.rooms.get_node("Wall1N").visible:
		return {}
	for i in 5:
		if not _free(game,i) or not sim.nav.clear(1,sim.people[i].p,spot):
			continue
		if sim.people[i].p.distance_to(spot) <= 1.32 and game.camera.is_position_in_frustum(sim.at(i) + Vector3.UP):
			return {"ids":[i], "target":Vector3(spot.x,2.,.2)}
	return {}

func _same_view(sim) -> bool:
	return sim.selected == _viewer and (not scene.has("id") or (Diary.day(sim) == _day and sim.days.daily_home() == _daily))

# 只有实际显示过首句才暂缓新的空闲选择。调度在绘制前分步推进，不能用上一帧的 elapsed。
func speaking(sim, i:=-1) -> bool:
	if _quiet or not _first_shown or not scene.has("id") or (i >= 0 and i not in scene.ids) or sim.time < _last_time or sim.time - _started >= ANSWER_END:
		return false
	var habits = sim.days.habits
	if not _same_view(sim) or sim.manual or sim.actor().zone != 1 or not habits._open(sim):
		return false
	for member in scene.ids:
		if sim.people[member].zone != 1 or not habits._free(sim,member) or habits._listed(member):
			return false
	return true

func prepare(game, zone:int, dressing:bool) -> void:
	var sim = game.sim
	if sim.time < _last_time:
		next_at = 0.
		scene.clear()
	_last_time = sim.time
	if not _available(game,zone,dressing) or (not scene.is_empty() and not _same_view(sim)):
		scene.clear()
		return
	if scene.is_empty() and sim.time < next_at:
		return
	var view:Dictionary = game.photo_wall.observe(game)
	var current := _photo(game,view)
	if current.is_empty() and (not view.busy or not game.art.rooms.get_node("Wall1W").visible):
		current = _window(game)
	if not scene.is_empty():
		elapsed = sim.time - _started
		var length := PHOTO_TIME if scene.has("id") else WINDOW_TIME
		if current != scene or elapsed >= length:
			# 转镜掠过相纸的一瞬，卡片可能刚好换宽。首句前又被遮住时，
			# 只撤掉这次预备动作，避免把还没发生的接话计入冷却。
			if scene.has("id") and not _first_shown and view.visible and not view.busy:
				var paper:Sprite3D = game.photo_wall.paper[scene.slot]
				if paper.is_visible_in_tree() and not _enough_in_view(game,paper):
					next_at = sim.time
			scene.clear()
		return
	if current.is_empty():
		return
	scene = current
	elapsed = 0.
	_viewer = sim.selected
	_first_shown = false
	_quiet = false
	_reply_started = false
	_reply_shift = 0.
	_started = sim.time
	next_at = sim.time + INTERVAL
	_peek = false
	if scene.has("id"):
		_day = Diary.day(sim)
		_daily = sim.days.daily_home()
		_last_photo = scene.id
		_peek = _cup_in_front(game,scene.ids[0])

func _cup_in_front(game,i:int) -> bool:
	# 沙发圆几与原杯共用挂点。只在开场检查兔子眼前的视线，避免转镜时反复切姿态。
	if i >= 3:
		return false
	var table:Vector3 = Furniture.ANCHORS[2][1]
	var feet:Vector3 = game.sim.at(i)
	if feet.distance_to(table) > 1.25:
		return false
	var delta:Vector3 = scene.target - feet
	var facing := atan2(delta.x,delta.z)
	var face := feet + Vector3.UP*.75 + Vector3.BACK.rotated(Vector3.UP,facing)*.37
	var cup := table + Vector3.UP*.21
	return Geometry3D.get_closest_point_to_segment(cup,game.camera.global_position,face).distance_to(cup) < .22

func pose(game,i:int) -> Dictionary:
	if scene.is_empty() or i not in scene.ids:
		return {}
	var sim = game.sim
	var paired:bool = scene.has("id")
	var lead:int = scene.ids[0]
	var mate:int = scene.ids[1] if paired else -1
	var length := PHOTO_TIME if paired else WINDOW_TIME
	var event := {"kind":"look","length":length,"ids":scene.ids,"lead":lead,"friend":mate}
	var frame := Pose.frame(event,elapsed,i,sim,game.camera,Vector2.ZERO,false)
	if frame.is_empty():
		return {}
	var delta:Vector3 = scene.target - sim.at(i)
	var facing := atan2(delta.x,delta.z)
	var amount := Pose.band(elapsed,0.,.54,length-.65,length)
	var cue := elapsed if i == lead else elapsed - 2.05
	var gesture := Pose.band(cue,.45,1.,1.65,2.28)
	var turn := 0.
	if paired:
		var other:int = mate if i == lead else lead
		var offset:Vector2 = sim.people[other].p - sim.people[i].p
		turn = clampf(angle_difference(facing,atan2(offset.x,offset.y)),-1.,1.)
	var glance := Pose.band(elapsed,1.6,2.24,2.78,3.64) if paired else 0.
	var nod := .16 * Pose.band(cue,.82,1.13,1.28,1.58) if i == mate else 0.
	var peek := gesture if paired and i == lead and _peek else 0.
	var lift:float = [.8,.35,.48,1.,.92][i] * gesture
	var hand := "left_hand" if turn < 0. else "right_hand"
	frame.pose[hand] = Transform3D(Basis.IDENTITY,Vector3(0.,lift*32.,lift*39.))
	frame.pose.head = Transform3D(Basis(Vector3.UP,turn*(glance*.64+peek*.42)) * Basis(Vector3.RIGHT,nod-.18*amount-.12*peek) \
			* Basis(Vector3.BACK,turn*.12*gesture),Vector3.ZERO)
	frame.rot.y = lerp_angle(sim.people[i].face,facing + turn*glance*.28,amount)
	frame.cel = "beam" if i in [0,3,4] and gesture > .45 else "smile"
	return frame

# 保留原投影和描边，取并集覆盖 CanvasLayer 局部取整后真正落字的边缘。
static func _bounds(game,anchor:Vector2,size:Vector2) -> Rect2:
	var canvas:Transform2D = game.ui.transform
	var local := (canvas.affine_inverse() * anchor - size*.5).round()
	return Rect2(anchor-size*.5,size).merge(canvas * Rect2(local,size)).grow(5.)

static func _clear(game,bounds:Rect2) -> bool:
	var screen:Vector2 = game.get_viewport().get_visible_rect().size
	if not Rect2(12.,72.,screen.x-24.,screen.y-174.).encloses(bounds):
		return false
	for paper in game.photo_wall.paper:
		if not paper.is_visible_in_tree():
			continue
		var rect := _paper_bounds(game.camera,paper)
		if not rect.has_area() or bounds.intersects(rect.grow(8.)):
			return false
	for rect in _hud_bounds(game):
		if rect.intersects(bounds):
			return false
	return true

static func _anchor(game,i:int) -> Vector2:
	return game.camera.unproject_position(game.art.icons[i].position + Vector3.UP*.16)

# 只预判已经出现、到接话时仍在展示期内的主动邀约。短提示或即将撤下的卡片
# 不据此否决整段。测的是答者自己的投影与答句排版，不借用首句的宽度和图标。
func _plan_reply(game,label:Label) -> void:
	var card:Button = game.ui.invite_button
	var night = game.sim.days.night
	if not card.is_visible_in_tree() or not night.suggest(game.sim):
		return
	if not night.in_offer_window(_started+2.5):
		return
	var anchor := _anchor(game,scene.ids[1])
	label.text = Lines[scene.ids][1]
	label.size = Vector2.ZERO
	var bounds := _bounds(game,anchor,label.size)
	var rect := card.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,card.size)
	if not rect.intersects(bounds):
		return
	# 仅允许在答者正上方竖直借位，留一像素余量，不追随变化的卡片跳动。
	var dy := ceilf(rect.end.y-bounds.position.y)+1.
	if dy <= 6. and anchor.distance_to(_anchor(game,scene.ids[0])) > bounds.size.y \
			and _clear(game,_bounds(game,anchor+Vector2.DOWN*dy,label.size)):
		_reply_shift = dy
	else:
		_quiet = true

# 人物在 HUD 之前绘制。新弹出的控件若压住当前句，当帧让位且不再续播。
func check_hud(game) -> void:
	var label:Label = game.art.idle_caption
	if not label.is_visible_in_tree():
		return
	var actual := label.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,label.size)
	for rect in _hud_bounds(game):
		if rect.intersects(actual.grow(5.)):
			label.hide()
			_quiet = true
			return

## 空闲文字与任务标签分开。只在整个句子能放进镜头、避开相纸和界面时显示。
func caption(game,label:Label) -> void:
	if _quiet or not scene.has("id") or not game.ui.visible or game.snapping or game.ui.speaker.visible:
		return
	var index := 0 if elapsed >= .45 and elapsed < 2.35 else 1 if elapsed >= 2.5 and elapsed < ANSWER_END else -1
	if index < 0 or (index == 1 and not _first_shown):
		return
	var i:int = scene.ids[index]
	var art = game.art
	if not art.models[i].visible or not art.icons[i].text.is_empty() or not art.models[scene.ids[1-index]].visible:
		_quiet = _first_shown
		return
	var anchor := _anchor(game,i)
	label.text = Lines[scene.ids][index]
	label.size = Vector2.ZERO
	if index == 1 and _reply_shift > 0.:
		if not _reply_started and _clear(game,_bounds(game,anchor,label.size)):
			_reply_shift = 0.
		anchor.y += _reply_shift
	if not _clear(game,_bounds(game,anchor,label.size)):
		_quiet = _first_shown
		return
	if not _first_shown:
		_plan_reply(game,label)
		if _quiet:
			return
		label.text = Lines[scene.ids][0]
		label.size = Vector2.ZERO
	# 横屏触控布局会居中整个 CanvasLayer。投影和避让在视口内算，落字时再转回局部。
	label.position = (game.ui.transform.affine_inverse() * anchor - label.size*.5).round()
	label.show()
	_first_shown = true
	_reply_started = index == 1
