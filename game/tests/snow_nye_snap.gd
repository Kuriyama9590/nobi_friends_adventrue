extends "res://tests/snow_nye_integrity.gd"
## --headless --audio-driver Dummy -- --free-life --isolated
## 只在全新隔离目录冲印合成小图。固定快门候选值，不替换系统时间。
const Wall = State.Days.Wall
const STORY := "user://legacy38.cfg"
const BASE := 1800000000000
var image := Image.create(16, 12, false, Image.FORMAT_RGB8)
var slots := [SLOT] + Array(Transfer.auto_paths(SLOT)) + [STORY] + Array(Transfer.auto_paths(STORY))

func seed_slots() -> bool:
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://winter_album")): return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://winter_album")) != OK: return false
	image.fill(Color.SKY_BLUE)
	if not check(image.save_png(game.photo_path(str(BASE))) == OK, "仅有原片，未登记"): return false
	var size := 0
	for i in slots.size():
		if i > 0 and FileAccess.file_exists(slots[i]): return false
		var state := State.new(transfer.world_paths)
		state.days.tale.key = "daily" if i < 3 else "end"
		state.days.purse.unlock()
		var sha := FileAccess.get_sha256(game.photo_path(str(BASE)))
		for n in 40:
			state.days.add_print(str(BASE + 1000 + 100*i + n), "旧照", false)
			state.days.photos.front().image_sha256 = sha
			var id: String = state.days.photos.front().id
			state.days.diary.add_photo(state, id, 3)
			state.days.bonds.photo(state, id, 3)
		state.days.add_print(str(BASE + 1 + i), "旧照", false)
		if i >= 3: state.done.tale_print = str(BASE + 7 + i - 3)
		if not check(state.save_at(slots[i]) and State.new(transfer.world_paths).read_at(slots[i]), "六槽独有缺图号 " + str(i)): return false
		size += FileAccess.get_file_as_bytes(slots[i]).size()
	print("SLOTS count=6 photos_each=41 bytes=",size)
	return true

func timings(label: String, values: Array) -> void:
	var first: int = values.pop_front()
	values.sort()
	print("TIMING ", label, " us first=", first, " p50=", values[47], " p95=", values[91], " max=", values.back())

func burst() -> bool:
	var lib = game.photo_library
	var d := sim.days
	var pinned := str(BASE + 10)
	var hash_value := FileAccess.get_sha256(game.photo_path(str(BASE)))
	d.add_print(pinned, "旧照", false)
	d.diary.add_photo(sim, pinned)
	if not check(d.wall.set_frame(sim, 0, {"id":pinned, "sha256":hash_value, "family":"daily"}), "已贴旧照仅剩索引"): return false
	var before := d.wall.save()
	var old: Dictionary = d.photos.front().duplicate(true)
	var fingerprints := transfer.fingerprints(SLOT)
	var other := transfer.fingerprints(STORY)
	image.fill(Color.CORAL)
	var expected: String = lib.digest(image.save_png_to_buffer())
	d.add_print(str(BASE+11), "旧照", false)
	var picks := []
	var saves := []
	for i in 97:
		var start := Time.get_ticks_usec()
		var candidate: String = lib._next_id(game, BASE + 200 + i)
		picks.append(Time.get_ticks_usec() - start)
		if candidate != str(BASE + 200 + i): return false
	for i in 97:
		var start := Time.get_ticks_usec()
		var id: String = lib.save_print(game, d, image, BASE + 200 + i, "合影")
		if id != str(BASE + 200 + i): return false
		d.diary.add_photo(sim, id, 3)
		d.bonds.photo(sim, id, 3)
		saves.append(Time.get_ticks_usec() - start)
		if lib.read(game, id).get("sha256","") != expected: return false
	var reads := []
	for i in 97:
		var start := Time.get_ticks_usec()
		for path in slots:
			if not FileAccess.file_exists(path) or not Wall.valid_hash(lib.digest(FileAccess.get_file_as_bytes(path))): return false
		reads.append(Time.get_ticks_usec() - start)
	timings("read_hash", reads)
	timings("pick", picks)
	timings("save_diary", saves)
	if not check(d.photos.size()==99 and d.wall.save()==before and Wall.unique(d.photos,pinned)==old \
			and not Wall.subjects(d,pinned).known and lib.read(game,pinned).is_empty(), "97 张轮换，保留已贴旧照，不推测同行人"): return false
	var a: String = lib.save_print(game, d, image, BASE, "合影", true, 0)
	var b: String = lib.save_print(game, d, image, BASE, "合影")
	if not check(a==str(BASE+12) and b==str(BASE+13) and d.photos[1].snow==0 and d.stamps==1, "同毫秒连拍避开原片、六槽、主线单照、内存旧照和已贴照，星标与雪卡只记一次"): return false
	if not check(transfer.fingerprints(SLOT)==fingerprints and transfer.fingerprints(STORY)==other \
			and FileAccess.get_sha256(game.photo_path(str(BASE)))==hash_value, "两户所有槽及原片未改写"): return false
	var last := str(BASE+296)
	if not check(sim.save_at(SLOT) and sim.read_at(SLOT) and sim.days.wall.save()==before and Wall.unique(sim.days.photos,pinned)==old \
			and sim.days.diary.pages[TODAY].framed[last]==3 and Wall.subjects(sim.days,last).who==[0,1] \
			and lib.read(game,last).get("sha256")==expected, "重读墙位、日记、入镜人及原片"): return false
	return check(lib.save_print(game,d,image,BASE+300,"合影")=="" and not FileAccess.file_exists(game.photo_path(str(BASE+300))), "重读前的回帧失效")

func changed_slots() -> bool:
	var lib = game.photo_library
	var saved := State.new(transfer.world_paths)
	for i in [1, 5]:
		var path: String = slots[i]
		var n: int = BASE + 400 + i
		var original := ConfigFile.new()
		if not check(original.load(path)==OK and saved.read_at(path) and lib._next_id(game,n)==str(n), "更换前空号 " + str(i)): return false
		var size := FileAccess.get_file_as_bytes(path).size()
		saved.days.photos.front().id = str(n)
		if not check(saved.save_at(path) and FileAccess.get_file_as_bytes(path).size()==size \
				and lib._next_id(game,n)==str(n+1), "相同长度的更新槽避号 " + str(i)): return false
		if not check(original.save(path)==OK and lib._next_id(game,n)==str(n) \
				and lib._next_id(game,BASE+1+i)!=str(BASE+1+i), "恢复原槽重新认旧号 " + str(i)): return false
	return true

func story_prints() -> bool:
	var lib = game.photo_library
	var eve = game.eve
	var daily := sim.days
	game.snapping = true
	game.save_game()
	game.load_game(true)
	game.snapping = false
	if not check(game.save_after_photo and sim.days==daily, "日常回帧前存档排队，拒绝重读"): return false
	game.save_after_photo = false
	game.user_save = STORY
	game.autosave.bind(STORY, false)
	if not check(sim.read_at(STORY) and not sim.days.daily_home() and sim.done.tale_print==str(BASE+7), "换户读回只有编号的旧主线照"): return false
	var d := sim.days
	var old := d.save().duplicate(true)
	eve.story.scene = "photo"
	game.tale.episode = "photo"
	eve.capturing = true
	eve.save_progress()
	eve.capturing = false
	if not check(eve.pending_save and not eve._save_capture(d,Image.new(),BASE+7,true) \
			and not eve._save_capture(daily,image,BASE+7,true) and d.save()==old and sim.done.tale_print==str(BASE+7) \
			and not FileAccess.file_exists(game.photo_path(str(BASE+7))), "平安夜延后保存，空帧、旧户回帧均无新增"): return false
	eve.pending_save = false
	var n := BASE + 500
	sim.done.tale_print = str(n)
	if not check(eve._save_capture(d,image,n,false) and sim.done.tale_print==str(n) and d.photos[0].id==str(n+1) \
			and not FileAccess.file_exists(game.photo_path(str(n))) and d.photos[0].image_sha256==FileAccess.get_sha256(game.photo_path(str(n+1))), "平安夜手拍避开内存单照号，不认领主线"): return false
	if not check(image.save_png(game.photo_path(str(n)))==OK and lib.read(game,str(n)).is_empty() \
			and not lib.read(game,str(n),true).is_empty() and Wall.unique(d.photos,str(n)).is_empty(), "旧主线原片可读，不补写相册"): return false
	game.tale.episode = ""
	if not check(eve._save_capture(d,image,n,true) and sim.done.tale_print==str(n) and d.photos[0].id==str(n+2), "重演自动合影保留原引用"): return false
	if not check(sim.read_at(STORY) and sim.done.tale_print==str(BASE+7), "重读恢复原档，未保存的新增只留原片"): return false
	game.tale.episode = "photo"
	var id := str(n+3)
	if not check(eve._save_capture(sim.days,image,n,true) and sim.done.tale_print==id and sim.days.photos[0].id==id \
			and sim.days.photos[0].image_sha256==FileAccess.get_sha256(game.photo_path(id)), "主线自动合影仅在成片后绑定，保留先前原片"): return false
	return check(sim.save_at(STORY) and sim.read_at(STORY) and game.keepsake.photo_id()==id \
			and not lib.read(game,id,true).is_empty() and sim.days.photos.size()==42, "主线合影重读一张，原引用可用")

func legacy_single_collision() -> bool:
	# 剧情自动槽独有的单照号，手动剧情档已换成新合影。
	var story := State.new(transfer.world_paths)
	if not story.read_at(slots[4]) or story.days.daily_home(): return false
	var id := str(BASE + 8)
	if story.done.tale_print != id or story.days.photos.any(func(p): return p.id == id): return false
	game.user_save = SLOT
	game.autosave.bind(SLOT, true)
	if not sim.read_at(SLOT) or not sim.days.daily_home(): return false
	sim.days.add_print(id, "旧照", false)
	if not sim.save_at(SLOT) or not sim.read_at(SLOT): return false
	var pic := Wall.unique(sim.days.photos, id)
	if pic.is_empty() or pic.has("image_sha256") or sim.days.wall.position(id) >= 0: return false
	var path: String = game.photo_path(id)
	if FileAccess.file_exists(path) or image.save_png(path) != OK: return false
	var png := FileAccess.get_file_as_bytes(path)
	if Image.new().load_png_from_buffer(png) != OK: return false
	var daily := sim.days.save().duplicate(true)
	var before := []
	for slot in slots:
		before.append(FileAccess.get_file_as_bytes(slot))
		if before.back().is_empty(): return false
	var rejected: bool = game.photo_library.read(game, id).is_empty()
	var unchanged := FileAccess.get_file_as_bytes(path) == png and sim.days.save() == daily
	for i in slots.size():
		unchanged = unchanged and FileAccess.get_file_as_bytes(slots[i]) == before[i]
	return check(rejected and unchanged, "旧主线单照与日常无摘要照同号，拒读且原片和六槽不变")

## 单独的损坏槽反例 --bad-slot，保留 ConfigFile 的解析诊断，不并入正常组。
func bad_slots() -> bool:
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://winter_album")): return false
	for path in slots.slice(1):
		if FileAccess.file_exists(path): return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://winter_album")) != OK: return false
	var samples := ["", "  \n", "[life]\ndays={"]
	for i in samples.size():
		var file := FileAccess.open(slots[i+1],FileAccess.WRITE)
		if not file: return false
		file.store_string(samples[i])
		file.close()
	for i in 2:
		var state := State.new(transfer.world_paths)
		state.days.tale.key = "end"
		state.days.purse.unlock()
		if i==0: state.days.add_print(str(BASE), "旧照", false)
		else: state.done.tale_print = str(BASE+1)
		if not check(state.save_at(slots[4+i]) and State.new(transfer.world_paths).read_at(slots[4+i]), "可读槽 " + str(i)): return false
	var daily := transfer.fingerprints(SLOT)
	var story := transfer.fingerprints(STORY)
	var id: String = game.photo_library.save_print(game,sim.days,image,BASE,"合影")
	return check(id==str(BASE+2) and sim.days.photos.size()==1 and not game.photo_library.read(game,id).is_empty() \
			and daily==transfer.fingerprints(SLOT) and story==transfer.fingerprints(STORY), "空文件、空白和损坏槽保留，可读相册和主线号未撞号")

func run() -> void:
	var bad := "--bad-slot" in OS.get_cmdline_user_args()
	var ok := prepare() and (bad_slots() if bad else seed_slots() and burst() and changed_slots() and story_prints() and legacy_single_collision())
	game.free()
	await process_frame
	print("SNOW_NYE_SNAP_BAD checks=" if bad else "SNOW_NYE_SNAP checks=",checks," failures=",failures," complete=",ok)
	quit(int(not ok or failures>0))
