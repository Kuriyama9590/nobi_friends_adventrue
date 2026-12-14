extends RefCounted

## 单段预演。所有时刻都能直接按帧求出，不积累上一步的位移。
const Show = preload("res://actor/showcase.gd")
const Gait = preload("res://actor/gait.gd")
const TITLES := ["近战","举盾","念咒","近战"]
var hero: int
var key: String
var start: int
var travel := 0
var length: int
var clip_length: int
var beat := -1


func _init(index: int, clip: String, first: int) -> void:
	hero = index
	key = clip
	start = first
	clip_length = Show.CLIPS[clip].frames
	if key == "bump":
		travel = 18
		beat = 11
	elif key == "gesture":
		travel = [18,0,0,24][hero]
		beat = -1 if hero == 1 else 18
	length = clip_length + travel * 2


func marks() -> Array[int]:
	var points: Array[int] = []
	if travel > 0:
		for tick in [0,travel,travel+beat,travel+clip_length,length-1]:
			points.append(start + tick)
	else:
		for mark in Show.CLIPS[key].marks:
			points.append(start + ceili(mark[0]*clip_length))
	return points


func label(tick: int) -> String:
	if tick < travel:
		return "接近"
	if tick >= travel + clip_length:
		return "归位"
	if travel > 0 and tick - travel in [beat,beat+1,beat+2]:
		return "碰到练习偶"
	return TITLES[hero] if key == "gesture" else Show.CLIPS[key].title


func rebound(tick: int) -> float:
	var age := tick - travel - beat
	return (age+1)/24.0 if beat >= 0 and age >= 0 else 0.0


func _stop(scale: float, doll: Node2D, hat: bool) -> Vector2:
	# 取每个动画在接触帧的外轮廓。练习偶有三种尺寸，随拖动重新对齐脚底。
	var extent: float = [181,134,0,128][hero]
	var gap := extent * scale + 76 * doll.scale.x
	var x := doll.position.x - gap
	var top := (265 if key=="bump" else 232) + (28 if hat else 0)
	return Vector2(x,clampf(doll.position.y+7,top*scale,447))


func sample(player, home: Vector2, doll: Node2D, tick: int, outfits: Array) -> void:
	var local := tick - travel
	var u := float(local) / clip_length
	if travel == 0:
		player.position = home
		player.sample(key,u,hero,(hero+1)%4,outfits)
		return
	var stop := _stop(player.scale.x,doll,outfits[hero].hat)
	var gather := minf(25*player.scale.x,maxf(0,(stop.x-home.x)*0.2))
	var near := stop - Vector2(gather,0)
	if local < 0 or local >= clip_length:
		# 按实际走过的路程采样已定稿的跑步步幅。退回时面向仍保持朝右。
		var step := mini(tick,length-1-tick)
		var t := float(step) / travel
		var p := t * (0.75 + t * (0.75 - 0.5 * t))
		player.position = home.lerp(near,p)
		player.sample("hold",0,hero,(hero+1)%4,outfits)
		var delta: Vector2 = (player.position-home) / Vector2(1,0.72)
		var stride := Gait.length_per_cycle(Show.Actor.HEROES[hero],true) * float(player.scale.x)
		if step > 0 and delta.length() > 1.0:
			player.run_equipped(delta.length()/stride,outfits[hero])
		return
	var touch := smoothstep(beat-6,beat,local) * (1-smoothstep(beat+2,beat+12,local))
	player.position = near.lerp(stop,touch)
	player.sample(key,u,hero,(hero+1)%4,outfits,false,touch)
