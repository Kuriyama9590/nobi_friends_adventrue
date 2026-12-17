extends "res://mill_3d/town/moments_stage.gd"

## 泉水与风铃用同一组三个音。静音时仍能跟着水珠亮起的顺序辨认旋律。
const BELLS := ["红铃","黄铃","蓝铃","返回"]
var notes: Array[int] = []
var played := 0
var last := -1
var hit := -8.0


func start() -> void:
	if id == "20":
		_listen()
	else:
		_again()


func _listen() -> void:
	played = 0
	show_line("listen","山泉 · Bibi","嘘……水珠要落下来了。看看它先碰到哪一颗石头。",["记下旋律","返回"])


func _again() -> void:
	notes.clear()
	var hint := "三声，照着西北边泉眼的曲子来。你敲，我听着。"
	if flags.get("chimed") or flags.get("returned"): hint = "黄、蓝、红。再给纸船演奏一次吧。"
	show_line("play","风铃架 · Bibi",hint,BELLS)


func take(index: int) -> void:
	match mode:
		"listen": _remember()
		"repeat": _listen()
		"retry","solved": _again()
		"play":
			_ring(index)
			notes.append(index)
			var names := PackedStringArray()
			for n in notes: names.append(BELLS[n])
			var tune := "、".join(names)
			if notes.size() < 3:
				show_line("play","风铃架 · Bibi",tune+"……还差 %d 声。"%(3-notes.size()),BELLS)
			elif notes == TUNE:
				flags.chimed = true
				show_line("solved","风铃架 · Bibi",tune+"！连最后一滴水落下来的声音都一样。",["再敲一遍","返回"])
			else:
				show_line("retry","风铃架 · Bibi",tune+"……有点不一样。要不要再试一次？",["再试一次","返回"])


func _remember() -> void:
	show_line("repeat","山泉 · Bibi","黄、蓝、红。去北桥东边，找那三只风铃试试吧。",["再听一遍","返回"])


func _ring(note: int) -> void:
	last = note
	hit = time
	sound.emit("bell"+str(note))


func animate(_delta: float) -> void:
	if mode == "listen":
		while played < 3 and age >= 0.55+played*0.74:
			_ring(TUNE[played])
			played += 1
		if age > 2.95: _remember()
