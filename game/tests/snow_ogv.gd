extends SceneTree

## 《第五只袜子》雪灯街坊本地剧情短片 A / B —— game/snow_street/tale_movie.gd 独立无头回归。
## 脚本硬校验 --headless、Dummy 音频与隔离 APPDATA；不满足时打印原因并以退出码 2 结束，不创建任何文件。
## 运行（PowerShell，仓库根目录）：
##   $env:APPDATA = "$PWD\game\builds\verify\evening23\snow-ogvqa24\appdata"
##   godot_console --headless --audio-driver Dummy --path game --script res://tests/snow_ogv.gd `
##     -- --fixtures "$PWD\game\builds\verify\evening23\snow-ogvqa24\fixtures" --audio-driver Dummy
## fixtures 目录放两段 1–2 秒短片 A.ogv、B.ogv（本机 ffmpeg 生成的静音色卡，CRC 合法），
## 可选 audio_only.ogv（纯音频 ogg，用于验证拒绝纯音频）。
## 本测试只写隔离 user://（winter_movies 与 snow_ogv_sandbox），不联网、不开窗、不发声。
## 退出码：0=全过，1=有失败，2=环境不满足，3=被测文件在运行中被修改。
## 覆盖：缺文件、假 ogg、非法与目录穿越键、文件尺寸 / 页数 / 帧率边界（含 Ogg CRC32 重算）、
## 循环停止与重复 start、停止重入、超时（含 dt 截断与零负 dt）、自然结束、释放后的幂等。

const TaleMovie = preload("res://snow_street/tale_movie.gd")

const SANDBOX_DIR := "snow_ogv_sandbox"

var checks := 0
var failed := 0
var skipped := 0
var failures: PackedStringArray = []
var ended_count := 0
var player_finished_seen := false
var reentry_depth := 0
var max_reentry := 0
var target_md5 := ""
var _crc_table: PackedInt64Array = PackedInt64Array()


func _initialize() -> void:
	var problems := _env_problems()
	for p in problems:
		push_error("环境校验失败: " + p)
	target_md5 = FileAccess.get_md5("res://snow_street/tale_movie.gd")
	var target_file := FileAccess.open("res://snow_street/tale_movie.gd", FileAccess.READ)
	var target_size := int(target_file.get_length()) if target_file != null else -1
	if target_file != null:
		target_file.close()
	print("被测版本: game/snow_street/tale_movie.gd md5=%s size=%d mtime=%s" % [
		target_md5, target_size,
		Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time("res://snow_street/tale_movie.gd")),
	])
	print("环境: user:// = %s | editor=%s | headless=%s | dummy=%s" % [
		ProjectSettings.globalize_path("user://"),
		str(OS.has_feature("editor")),
		str(DisplayServer.get_name()),
		_dummy_ok(),
	])
	if not problems.is_empty():
		quit(2)
		return
	_run()


# ---------------------------------------------------------------- 总流程

func _run() -> void:
	# --script 模式下 _initialize 时根节点尚未入树，先等首帧使场景树可用，再创建播放器与跑各阶段。
	await process_frame
	print("== 数据: 首帧后 root_in_tree=%s" % str(root.is_inside_tree()))
	var user_movies := ProjectSettings.globalize_path("user://winter_movies")
	var sandbox := ProjectSettings.globalize_path("user://" + SANDBOX_DIR)
	print("== 准备: 清理并重建 %s 与 %s" % [user_movies, sandbox])
	_wipe_dir(user_movies)
	_wipe_dir(sandbox)
	_ensure_dir(sandbox)

	var fixtures := _fixtures_dir()
	var has_a := false
	var has_b := false
	var has_audio_only := false
	if fixtures == "":
		skip("未提供 --fixtures，A/B 有效短片相关阶段（含播放生命周期、超时、自然结束）整组跳过")
	elif not DirAccess.dir_exists_absolute(fixtures):
		check(false, "--fixtures 指向的目录不存在: %s" % fixtures)
		fixtures = ""
	else:
		has_a = FileAccess.file_exists(fixtures.path_join("A.ogv"))
		has_b = FileAccess.file_exists(fixtures.path_join("B.ogv"))
		has_audio_only = FileAccess.file_exists(fixtures.path_join("audio_only.ogv"))
		if not has_a or not has_b:
			check(false, "fixtures 目录缺少 A.ogv 或 B.ogv: %s" % fixtures)
	print("== fixtures: %s (A=%s B=%s audio_only=%s)" % [fixtures, has_a, has_b, has_audio_only])

	_phase_setup_null()
	var movie = _new_movie()
	var player := _new_player()
	movie.setup(player)
	_phase_missing_files(movie, player)
	_phase_fake_ogg(movie, player, user_movies)
	if has_a and has_b:
		_phase_copy_fixtures(movie, fixtures, user_movies)
		_phase_validator_bytes(movie, sandbox, fixtures, has_audio_only)
		_phase_bad_keys(movie, player, user_movies)
		_phase_lifecycle(movie, player)
		_phase_finished_and_reentry(movie, player)
		_phase_timeout(movie, player)
		await _phase_natural_finish(movie, player)
		_phase_released_player(user_movies)
	else:
		skip("缺 A/B 短片，跳过：复制与时长、字节级校验边界、非法键（有效文件前提）、生命周期、finished/重入、超时、自然结束、释放幂等")

	_wipe_dir(sandbox)
	_wipe_dir(user_movies)
	print("== 清理完成")
	var final_md5 := FileAccess.get_md5("res://snow_street/tale_movie.gd")
	for f in failures:
		print("FAIL: " + f)
	print("snow_ogv tale_movie: %d checks, %d failed, %d skipped" % [checks, failed, skipped])
	if final_md5 != target_md5:
		push_error("被测文件在运行中被修改（md5 %s -> %s），结果可能混合版本" % [target_md5, final_md5])
		quit(3)
		return
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------- 阶段

func _phase_setup_null() -> void:
	print("== 阶段B: setup(null) 契约")
	var m = _new_movie()
	var before := ended_count
	check(not m.available("A"), "setup(null) 时 available(A) 应为 false")
	check(not m.available("B"), "setup(null) 时 available(B) 应为 false")
	check(not m.start("A"), "setup(null) 时 start(A) 应安静返回 false")
	check(not m.active, "start 失败后 active 应为 false")
	m.tick(1.0)
	m.tick(-1.0)
	check(ended_count == before, "未启动时 tick 不应发出 ended")
	m.stop()
	m.stop()
	check(ended_count == before, "未启动时 stop 幂等且不发出 ended")


func _phase_missing_files(movie, player: VideoStreamPlayer) -> void:
	print("== 阶段C: 缺失文件（播放器已就绪）")
	var before := ended_count
	check(not movie.available("A"), "user://winter_movies 为空时 available(A) 应为 false")
	check(not movie.available("B"), "user://winter_movies 为空时 available(B) 应为 false")
	check(not movie.start("A"), "文件缺失时 start(A) 应返回 false")
	check(not movie.start("B"), "文件缺失时 start(B) 应返回 false")
	check(not movie.active, "文件缺失的 start 不得留下 active=true")
	check(player.stream == null, "文件缺失的 start 不得留下 stream")
	movie.stop()
	check(ended_count == before, "失败路径后 stop 不应补发 ended")


func _phase_fake_ogg(movie, player: VideoStreamPlayer, user_movies: String) -> void:
	print("== 阶段D: 假 ogg（端到端，占住固定文件名 A.ogv）")
	var before := ended_count
	_ensure_dir(user_movies)
	_write_bytes(user_movies.path_join("A.ogv"), "not a movie at all, just plain text bytes".to_utf8_buffer())
	check(not movie.available("A"), "纯文本冒充 .ogv 应被 available 拒绝")
	check(not movie.start("A"), "纯文本冒充 .ogv 应被 start 拒绝")
	check(not movie.active, "假 ogg 的 start 不得留下 active=true")
	var bogus := "OggS".to_ascii_buffer()
	bogus.append(0)
	bogus.append(0)
	for i in 21:
		bogus.append(0)
	_write_bytes(user_movies.path_join("A.ogv"), bogus)
	check(not movie.available("A"), "27 字节假 Ogg 头（CRC 全零、无视频流）应被拒绝")
	check(not movie.start("A"), "27 字节假 Ogg 头的 start 应返回 false")
	check(ended_count == before, "假 ogg 阶段不应发出任何 ended")
	DirAccess.remove_absolute(user_movies.path_join("A.ogv"))


func _phase_copy_fixtures(movie, fixtures: String, user_movies: String) -> void:
	print("== 阶段E: 复制 --fixtures 至隔离 user://winter_movies")
	_ensure_dir(user_movies)
	var a_src := fixtures.path_join("A.ogv")
	var b_src := fixtures.path_join("B.ogv")
	var a_dst := user_movies.path_join("A.ogv")
	var b_dst := user_movies.path_join("B.ogv")
	_write_bytes(a_dst, _read_bytes(a_src))
	_write_bytes(b_dst, _read_bytes(b_src))
	check(FileAccess.file_exists(a_dst), "A.ogv 应复制到隔离 user://winter_movies")
	check(FileAccess.file_exists(b_dst), "B.ogv 应复制到隔离 user://winter_movies")
	check(movie.available("A"), "复制后 available(A) 应为 true")
	check(movie.available("B"), "复制后 available(B) 应为 true")
	var len_a := _probe_stream_length(a_dst)
	var len_b := _probe_stream_length(b_dst)
	print("== 数据: A 时长 %.3fs, B 时长 %.3fs" % [len_a, len_b])
	check(len_a > 0.0, "A 应能解析出正时长（实测 %.3f）" % len_a)
	check(len_b > 0.0, "B 应能解析出正时长（实测 %.3f）" % len_b)
	check(len_a >= 0.9 and len_a <= 2.1, "A 时长应在 1–2 秒（实测 %.3f）" % len_a)
	check(len_b >= 0.9 and len_b <= 2.1, "B 时长应在 1–2 秒（实测 %.3f）" % len_b)


func _phase_validator_bytes(movie, sandbox: String, fixtures: String, has_audio_only: bool) -> void:
	print("== 阶段F: _valid_ogv 字节级边界（沙箱内直接调用，合成页带合法 CRC）")
	var a_bytes := _read_bytes(fixtures.path_join("A.ogv"))
	check(a_bytes.size() > 0, "A.ogv 原始字节应可读取")
	_diag_cross_check_crc(movie, a_bytes, "A.ogv")

	check(not movie._valid_ogv(""), "空路径应拒绝")
	check(not movie._valid_ogv(sandbox), "目录路径应拒绝")
	check(not movie._valid_ogv(sandbox.path_join("ghost.ogv")), "不存在的路径应拒绝")

	_write_bytes(sandbox.path_join("empty.ogv"), PackedByteArray())
	check(not movie._valid_ogv(sandbox.path_join("empty.ogv")), "0 字节应拒绝（<27）")
	var tiny := PackedByteArray()
	tiny.resize(26)
	_write_bytes(sandbox.path_join("tiny.ogv"), tiny)
	check(not movie._valid_ogv(sandbox.path_join("tiny.ogv")), "26 字节应拒绝（<27）")
	_write_bytes(sandbox.path_join("text.ogv"), "OggS is claimed here but nothing follows the magic".to_utf8_buffer())
	check(not movie._valid_ogv(sandbox.path_join("text.ogv")), "OggS 开头的纯文本应拒绝（无合法页）")
	var garbage := _ogg_page(9, 0, 0, 0, PackedByteArray())
	garbage.append_array(PackedByteArray([1, 2, 3, 4]))
	_write_bytes(sandbox.path_join("garbage.ogv"), garbage)
	check(not movie._valid_ogv(sandbox.path_join("garbage.ogv")), "合法页后接尾随垃圾应拒绝（pos != size）")

	var trunc := a_bytes.slice(0, int(a_bytes.size() * 0.6))
	_write_bytes(sandbox.path_join("truncated.ogv"), trunc)
	check(not movie._valid_ogv(sandbox.path_join("truncated.ogv")), "真实短片截断 60% 应拒绝（缺结束页/页越界）")
	var padded := PackedByteArray()
	padded.append_array(a_bytes)
	for i in 40:
		padded.append(0)
	_write_bytes(sandbox.path_join("padded.ogv"), padded)
	check(not movie._valid_ogv(sandbox.path_join("padded.ogv")), "真实短片后追加 40 字节垃圾应拒绝（pos != size）")
	_write_bytes(sandbox.path_join("wrong_ext.ogg"), a_bytes)
	check(not movie._valid_ogv(sandbox.path_join("wrong_ext.ogg")), "合法内容但扩展名非 .ogv 应拒绝")
	_write_bytes(sandbox.path_join("bad_crc.ogv"), _break_first_page_crc(a_bytes))
	check(not movie._valid_ogv(sandbox.path_join("bad_crc.ogv")), "首页 CRC 被破坏应拒绝")

	if has_audio_only:
		var audio_bytes := _read_bytes(fixtures.path_join("audio_only.ogv"))
		_write_bytes(sandbox.path_join("audio_only.ogv"), audio_bytes)
		check(not movie._valid_ogv(sandbox.path_join("audio_only.ogv")), "纯音频 ogg（无 Theora 识别头）应拒绝")
	else:
		skip("fixtures 缺 audio_only.ogv，跳过纯音频拒绝用例")

	check(movie._valid_ogv(fixtures.path_join("A.ogv")), "ffmpeg 静音色卡 A.ogv 应通过结构校验")
	check(movie._valid_ogv(fixtures.path_join("B.ogv")), "ffmpeg 静音色卡 B.ogv 应通过结构校验")

	var frames := [
		[0, 1, false, "帧率分子 0 应拒绝"],
		[30, 0, false, "帧率分母 0 应拒绝"],
		[241, 1, false, "帧率 241 > 240 应拒绝"],
		[1, 1, true, "帧率恰好 1.0 应接受"],
		[240, 1, true, "帧率恰好 240 应接受"],
	]
	for f in frames:
		_write_bytes(sandbox.path_join("fps.ogv"), _patch_fps(a_bytes, f[0], f[1]))
		check(movie._valid_ogv(sandbox.path_join("fps.ogv")) == f[2],
			"补丁帧率 FRN=%d FRD=%d: %s" % [f[0], f[1], f[3]])
	_write_bytes(sandbox.path_join("ver.ogv"), _patch_version(a_bytes))
	check(not movie._valid_ogv(sandbox.path_join("ver.ogv")), "Theora 识别头版本字节非 3 应拒绝（CRC 已重算）")

	var max_pages: int = movie.MAX_PAGES
	print("== 数据: 实现侧 MAX_PAGES=%d，构建合成流（约 5.4 MB，需要数十秒）…" % max_pages)
	var common := _paged_ogg_common(max_pages - 3)
	var ok_data := PackedByteArray()
	ok_data.append_array(common)
	ok_data.append_array(_ogg_page(1, max_pages - 1, 5, 0, PackedByteArray()))
	_write_bytes(sandbox.path_join("maxpages_ok.ogv"), ok_data)
	check(movie._valid_ogv(sandbox.path_join("maxpages_ok.ogv")),
		"恰好 %d 页（识别头+数据页+结束页，CRC 合法）应接受（MAX_PAGES 上界）" % max_pages)
	var over_data := PackedByteArray()
	over_data.append_array(common)
	over_data.append_array(_ogg_page(1, max_pages - 1, 1, 0, PackedByteArray()))
	over_data.append_array(_ogg_page(1, max_pages, 5, 0, PackedByteArray()))
	_write_bytes(sandbox.path_join("maxpages_over.ogv"), over_data)
	check(not movie._valid_ogv(sandbox.path_join("maxpages_over.ogv")),
		"%d 页超过 MAX_PAGES 上界应拒绝" % (max_pages + 1))


func _phase_bad_keys(movie, player: VideoStreamPlayer, user_movies: String) -> void:
	print("== 阶段G: 非法与目录穿越键（A.ogv 有效在场）")
	var before := ended_count
	var keys := [
		"", "a", "b", "A.ogv", "B.ogv", "AB", " A", "A ", "aA",
		"../A", "../B.ogv", "A/../B", "..\\A", "..\\..\\win.ogv",
		"/A", "\\A", "C:/A.ogv", "res" + "://A", "user://A",
		"..%2FA", "%41", "Ａ", "A/B", "A\\B", "A. ",
	]
	for k in keys:
		var label: String = "'" + k + "'"
		check(not movie.available(k), "available(%s) 应拒绝（仅认 A/B）" % label)
		check(not movie.start(k), "start(%s) 应安静拒绝" % label)
		check(not movie.active, "start(%s) 之后 active 应仍为 false" % label)
	check(ended_count == before, "非法键阶段不应发出任何 ended")
	check(player.stream == null, "非法键阶段不应改动播放器流")
	# 逐次解析都会重新核验：把 A 换成垃圾再换回
	_write_bytes(user_movies.path_join("A.ogv"), "junk".to_utf8_buffer())
	check(not movie.available("A"), "把 A.ogv 改成垃圾后 available 应立即变 false")
	_write_bytes(user_movies.path_join("A.ogv"), _read_bytes(_fixtures_dir().path_join("A.ogv")))
	check(movie.available("A"), "恢复 A.ogv 后 available 应立即变 true")


func _phase_lifecycle(movie, player: VideoStreamPlayer) -> void:
	print("== 阶段H: 启动 / 重复 start / 循环停止")
	# setup 时强制改写外部 loop/autoplay（契约在 setup，一次绑定）
	var p_fix := _new_player()
	p_fix.loop = true
	p_fix.autoplay = true
	var m_fix = _new_movie()
	m_fix.setup(p_fix)
	check(not p_fix.loop and not p_fix.autoplay, "setup 应把外部 loop/autoplay 强制为 false")
	p_fix.free()
	var before := ended_count
	print("== 数据: start 前置状态 root_in_tree=%s player_in_tree=%s player_valid=%s bound=%s active=%s emitting=%s" % [
		str(root.is_inside_tree()),
		str(player.is_inside_tree()),
		str(is_instance_valid(player)),
		str(movie._player == player),
		str(movie.active),
		str(movie._emitting),
	])
	check(movie.start("A"), "有效 A.ogv 时 start(A) 应成功")
	check(movie.active, "start 成功后 active 应为 true")
	check(player.is_playing(), "start 后播放器应在播放")
	check(player.get_stream_length() > 0.0, "start 后应能读到正时长（实测 %.3f）" % player.get_stream_length())
	check(not player.loop, "绑定后 loop 应保持 false")
	check(not player.autoplay, "绑定后 autoplay 应保持 false")
	check(not movie.start("A"), "播放中重复 start(A) 应返回 false")
	check(not movie.start("B"), "播放中 start(B) 应返回 false")
	check(movie.active and player.is_playing(), "重复 start 不得打断当前播放")
	movie.stop()
	check(ended_count == before + 1, "stop 应恰好发出一次 ended")
	check(not movie.active, "stop 后 active 应为 false")
	check(player.stream == null, "stop 后应清空播放器流")
	check(not player.is_playing(), "stop 后播放器应停住")
	movie.stop()
	check(ended_count == before + 1, "重复 stop 幂等，不再发 ended")
	check(movie.start("B"), "停止后再次 start(B) 应成功（重复 start 生命周期）")
	movie.stop()
	check(ended_count == before + 2, "第二段播放 stop 应再发一次 ended（共两次）")
	movie.stop()
	check(ended_count == before + 2, "第三连击 stop 仍幂等")


func _phase_finished_and_reentry(movie, player: VideoStreamPlayer) -> void:
	print("== 阶段I: finished 信号收尾与停止重入")
	var before := ended_count
	movie.setup(player)
	check(movie.start("A"), "重复 setup 同一播放器后 start 应仍成功")
	player.emit_signal("finished")
	check(ended_count == before + 1, "finished 应收尾并恰好发出一次 ended")
	check(not movie.active, "finished 收尾后 active 应为 false")
	check(player.stream == null, "finished 收尾后应清空流")
	movie.stop()
	check(ended_count == before + 1, "收尾后再 stop 不得补发 ended")

	var idle := ended_count
	player.emit_signal("finished")
	check(ended_count == idle, "未播放时 finished 不应发出 ended")

	var m2 = _new_movie()
	m2.ended.connect(_on_ended_reentry.bind(m2))
	m2.setup(player)
	reentry_depth = 0
	max_reentry = 0
	var r_before := ended_count
	check(m2.start("A"), "重入用例 start 应成功")
	player.emit_signal("finished")
	check(ended_count == r_before + 1, "重入用例仍只发一次 ended")
	check(max_reentry <= 2, "ended 处理器内 stop 重入应有界（实测深度 %d）" % max_reentry)
	check(not m2.active, "重入 stop 后 active 应为 false")
	m2.ended.disconnect(_on_ended_reentry.bind(m2))
	m2.stop()
	check(ended_count == r_before + 1, "重入后再 stop 幂等")

	var orphan := VideoStreamPlayer.new()
	var m3 = _new_movie()
	m3.setup(orphan)
	check(not m3.start("A"), "未入树的播放器 start 应拒绝")
	check(not m3.active, "未入树播放器 start 后 active 应为 false")
	orphan.free()
	m3.stop()


func _phase_timeout(movie, player: VideoStreamPlayer) -> void:
	print("== 阶段J: 超时边界与 dt 截断")
	var before := ended_count
	check(movie.start("B"), "超时用例 start(B) 应成功")
	var d: float = player.get_stream_length()
	var timeout := clampf(d * 1.35 + 1.0, 1.5, d + 30.0)
	print("== 数据: B 时长 %.3fs → 预期超时 %.3fs（下限 1.5，上限 %.3f）" % [d, timeout, d + 30.0])
	movie.tick(maxf(timeout - 0.05, 0.0))
	check(movie.active and ended_count == before, "超时前 0.05s 不应结束")
	movie.tick(0.06)
	check(ended_count == before + 1 and not movie.active, "累计超过超时应结束并只发一次 ended")
	movie.tick(10.0)
	check(ended_count == before + 1, "结束后 tick 不应再发 ended")

	var t2 := ended_count
	check(movie.start("A"), "dt 截断用例 start(A) 应成功")
	movie.tick(7200.0)
	check(ended_count == t2 + 1, "单帧 dt=7200（内部截为 3600）应直接超时收尾一次")
	movie.tick(3600.0)
	check(ended_count == t2 + 1, "收尾后再次大 dt 不应再发 ended")

	var t3 := ended_count
	check(movie.start("B"), "dt=0 用例 start(B) 应成功")
	movie.tick(0.0)
	check(movie.active and ended_count == t3, "dt=0 不应推进也不应误判超时")
	movie.tick(-5.0)
	check(movie.active and ended_count == t3, "负 dt 应按 0 处理")
	movie.stop()
	check(ended_count == t3 + 1, "dt=0/负 dt 用例以 stop 正常收尾一次")


func _phase_natural_finish(movie, player: VideoStreamPlayer) -> void:
	print("== 阶段K: 自然结束（headless 真实播放 1–2 秒色卡）")
	player_finished_seen = false
	var before := ended_count
	check(movie.start("A"), "自然结束用例 start(A) 应成功")
	var started_ms := Time.get_ticks_msec()
	var deadline := started_ms + 25000
	var frames := 0
	while not player_finished_seen and ended_count == before \
			and frames < 2000 and Time.get_ticks_msec() < deadline:
		await process_frame
		if not movie.active:
			break
		movie.tick(root.get_process_delta_time())
		frames += 1
	var wall_ms := Time.get_ticks_msec() - started_ms
	if player_finished_seen:
		check(ended_count == before + 1, "自然结束应恰好发出一次 ended（帧 %d，墙钟 %d ms）" % [frames, wall_ms])
		check(not movie.active, "自然结束后 active 应为 false")
		check(player.stream == null, "自然结束后应清空流")
		check(not player.is_playing(), "自然结束后播放器应停住")
		var b2 := ended_count
		movie.stop()
		check(ended_count == b2, "自然结束后再 stop 不得补发 ended")
		print("== 数据: 自然结束完成，等待 %d 帧 / %d ms" % [frames, wall_ms])
	else:
		check(false, "自然结束：等待 %d 帧 / %d ms 内未收到 player.finished（ended=%d，active=%s，is_playing=%s，length=%.3f）"
			% [frames, wall_ms, ended_count, str(movie.active), str(player.is_playing()), player.get_stream_length()])


func _phase_released_player(user_movies: String) -> void:
	print("== 阶段L: 释放后的幂等")
	var a_path := user_movies.path_join("A.ogv")
	_ensure_dir(user_movies)
	if not FileAccess.file_exists(a_path):
		_write_bytes(a_path, _read_bytes(_fixtures_dir().path_join("A.ogv")))

	var m1 = _new_movie()
	var p1 := _new_player()
	m1.setup(p1)
	var b1 := ended_count
	p1.free()
	m1.stop()
	check(ended_count == b1, "空闲时释放播放器后 stop 应安静且不补发 ended")
	check(m1.available("A"), "释放播放器后 available 应仍可核验文件（不依赖播放器）")
	check(not m1.start("A"), "释放播放器后 start 应安静失败")
	check(not m1.active, "释放后 start 失败不留下 active")
	m1.setup(null)
	m1.stop()
	check(ended_count == b1, "释放后 setup(null) 与 stop 保持幂等")

	var m2 = _new_movie()
	var p2 := _new_player()
	m2.setup(p2)
	check(m2.start("A"), "播放中释放用例 start 应成功")
	var b2 := ended_count
	p2.free()
	m2.tick(0.5)
	check(ended_count == b2 + 1, "播放中释放后 tick 应收尾并恰好发一次 ended")
	m2.tick(0.5)
	m2.stop()
	check(ended_count == b2 + 1, "释放收尾后再 tick/stop 不得重复发 ended")

	var m3 = _new_movie()
	var p3 := _new_player()
	m3.setup(p3)
	check(m3.start("A"), "播放中释放（stop 路径）用例 start 应成功")
	var b3 := ended_count
	p3.free()
	m3.stop()
	check(ended_count == b3 + 1, "播放中释放后 stop 应收尾且只发一次 ended")
	m3.stop()
	check(ended_count == b3 + 1, "释放后重复 stop 幂等")


# ---------------------------------------------------------------- 诊断

## 用本测试独立转录的逐页算法交叉核对被测实现的 CRC / 序号读取，逐页打印不一致项。
func _diag_cross_check_crc(movie, a_bytes: PackedByteArray, label: String) -> void:
	_ensure_crc_table()
	var size := a_bytes.size()
	var pos := 0
	var page := 0
	var mismatches := 0
	while pos + 27 <= size and page < 200:
		var hdr := a_bytes.slice(pos, pos + 27)
		var nseg: int = hdr[26] & 0xFF
		var segs := a_bytes.slice(pos + 27, pos + 27 + nseg)
		var body_len := 0
		for i in nseg:
			body_len += segs[i] & 0xFF
		var page_end := pos + 27 + nseg + body_len
		var expected: int = movie._read_u32_le(hdr, 22)
		var pc := a_bytes.slice(pos, page_end)
		pc[22] = 0
		pc[23] = 0
		pc[24] = 0
		pc[25] = 0
		var mine := _ogg_crc(pc)
		var theirs: int = movie._ogg_crc(pc)
		var serial_mine := _read_u32_le_local(hdr, 14)
		var serial_theirs: int = movie._read_u32_le(hdr, 14)
		var gran_mine := _read_i64_le_local(hdr, 6)
		var gran_theirs: int = movie._read_i64_le(hdr, 6)
		if mine != expected or theirs != expected or serial_mine != serial_theirs or gran_mine != gran_theirs:
			mismatches += 1
			print("  诊断不一致: page %d@%d crc mine=%d theirs=%d file=%d serial %d/%d gran %d/%d"
				% [page, pos, mine, theirs, expected, serial_mine, serial_theirs, gran_mine, gran_theirs])
		pos = page_end
		page += 1
	check(mismatches == 0 and pos == size,
		"诊断: %s 逐页交叉核对应一致（页数 %d，不一致 %d，end=%d/%d）" % [label, page, mismatches, pos, size])
	if mismatches == 0:
		print("== 数据: %s 共 %d 页，双方实现的 CRC / 序号 / granule 读取完全一致" % [label, page])


# ---------------------------------------------------------------- 环境

func _env_problems() -> PackedStringArray:
	var problems := PackedStringArray()
	if DisplayServer.get_name() != "headless":
		problems.append("DisplayServer=%s，必须 --headless 隔离运行" % DisplayServer.get_name())
	var drv := _dummy_ok()
	if drv == "":
		problems.append("无法确认 Dummy 音频驱动：AudioServer 无驱动名查询，且用户参数未带 --audio-driver Dummy 验证副本")
	elif drv != "dummy":
		print("NOTE: 引擎已消费 --audio-driver Dummy（进程内无驱动名查询），以用户参数验证副本与引擎对未知驱动名的拒绝为据")
	var appdata := OS.get_environment("APPDATA")
	if appdata.strip_edges() == "":
		problems.append("APPDATA 环境变量为空，无法隔离 user://")
	var user_abs := ProjectSettings.globalize_path("user://")
	var appdata_norm := appdata.replace("\\", "/").to_lower().rstrip("/")
	var user_norm := user_abs.replace("\\", "/").to_lower()
	if appdata_norm != "" and not user_norm.begins_with(appdata_norm + "/"):
		problems.append("user://（%s）不在设置的 APPDATA（%s）下" % [user_abs, appdata])
	var res_abs := ProjectSettings.globalize_path("res://").replace("\\", "/").rstrip("/")
	var verify_prefix := (res_abs.get_base_dir() + "/game/builds/verify/").to_lower()
	if not user_norm.begins_with(verify_prefix):
		problems.append("user://（%s）不在 %s 下，须使用验证目录内独立 APPDATA" % [user_abs, verify_prefix])
	return problems


func _dummy_ok() -> String:
	# 引擎在启动时消费 --audio-driver，OS.get_cmdline_args() 不再保留。
	# 优先进程内实查 AudioServer.get_driver_name()；不可用时退回验证副本（引擎会拒绝未知驱动名）。
	if ClassDB.class_has_method("AudioServer", "get_driver_name", true):
		return String(AudioServer.get_driver_name()).to_lower()
	var uargs := OS.get_cmdline_user_args()
	for i in uargs.size() - 1:
		if uargs[i] == "--audio-driver" and uargs[i + 1] == "Dummy":
			return "userargs-dummy"
	return ""


func _fixtures_dir() -> String:
	var uargs := OS.get_cmdline_user_args()
	for i in uargs.size():
		var a: String = uargs[i]
		if a == "--fixtures" and i + 1 < uargs.size():
			return uargs[i + 1]
		if a.begins_with("--fixtures="):
			return a.substr(len("--fixtures="))
	return ""


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		failures.append(message)
		push_error("FAIL: " + message)


func skip(message: String) -> void:
	skipped += 1
	print("SKIP: " + message)


func _new_movie():
	var m = TaleMovie.new()
	if not m.ended.is_connected(_on_ended):
		m.ended.connect(_on_ended)
	return m


func _new_player() -> VideoStreamPlayer:
	var p := VideoStreamPlayer.new()
	root.add_child(p)
	if not p.finished.is_connected(_on_player_finished_probe):
		p.finished.connect(_on_player_finished_probe)
	return p


func _on_ended() -> void:
	ended_count += 1


func _on_player_finished_probe() -> void:
	player_finished_seen = true


func _on_ended_reentry(m) -> void:
	# 只测重入深度与 stop 幂等；ended 计数由全局 _on_ended 负责，避免双计。
	reentry_depth += 1
	max_reentry = maxi(max_reentry, reentry_depth)
	m.stop()
	reentry_depth -= 1


func _probe_stream_length(path: String) -> float:
	# 用一次性播放器探测时长，只读不播；用完立即释放。
	var p := VideoStreamPlayer.new()
	root.add_child(p)
	var stream := VideoStreamTheora.new()
	stream.file = path
	p.stream = stream
	var secs := p.get_stream_length()
	p.stream = null
	p.free()
	return secs


# ---------------------------------------------------------------- 文件与目录

func _wipe_dir(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var da := DirAccess.open(abs_dir)
	if da != null:
		da.list_dir_begin()
		var name := da.get_next()
		while name != "":
			var child := abs_dir.path_join(name)
			if da.current_is_dir():
				_wipe_dir(child)
			else:
				DirAccess.remove_absolute(child)
			name = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _ensure_dir(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		var err := DirAccess.make_dir_recursive_absolute(abs_dir)
		if err != OK:
			push_error("无法创建目录 %s（错误 %d）" % [abs_dir, err])


func _write_bytes(path: String, data: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("无法写入 %s（错误 %d）" % [path, FileAccess.get_open_error()])
		return
	f.store_buffer(data)
	f.close()


func _read_bytes(path: String) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	var data := f.get_buffer(int(f.get_length()))
	f.close()
	return data


# ---------------------------------------------------------------- Ogg 构造与 CRC（独立转录）

func _ensure_crc_table() -> void:
	if _crc_table.size() == 256:
		return
	var table := PackedInt64Array()
	table.resize(256)
	for i in 256:
		var r: int = i << 24
		for _j in 8:
			if (r & 0x80000000) != 0:
				r = ((r << 1) & 0xFFFFFFFF) ^ 0x04C11DB7
			else:
				r = (r << 1) & 0xFFFFFFFF
		table[i] = r
	_crc_table = table


## Ogg CRC32：多项式 0x04C11DB7、初值 0、不反射、无最终异或（与被测实现同算法，独立转录）。
func _ogg_crc(data: PackedByteArray) -> int:
	_ensure_crc_table()
	var crc: int = 0
	var table := _crc_table
	for i in data.size():
		var idx: int = ((crc >> 24) & 0xFF) ^ (data[i] & 0xFF)
		crc = ((crc << 8) & 0xFFFFFFFF) ^ table[idx]
	return crc


## 构造整页并写入合法 CRC（页内 CRC 字段先按 0 计算）。
func _ogg_page(serial: int, seq: int, header_type: int, gran: int, body: PackedByteArray) -> PackedByteArray:
	var page := "OggS".to_ascii_buffer()
	page.append(0)
	page.append(header_type)
	for i in 8:
		page.append((int(gran) >> (8 * i)) & 0xFF)
	for i in 4:
		page.append((serial >> (8 * i)) & 0xFF)
	for i in 4:
		page.append((seq >> (8 * i)) & 0xFF)
	page.append(0)
	page.append(0)
	page.append(0)
	page.append(0)
	if body.is_empty():
		page.append(0)
	else:
		page.append(1)
		page.append(body.size())
	page.append_array(body)
	var crc := _ogg_crc(page)
	page[22] = crc & 0xFF
	page[23] = (crc >> 8) & 0xFF
	page[24] = (crc >> 16) & 0xFF
	page[25] = (crc >> 24) & 0xFF
	return page


## Theora 识别头包体：0x80 "theora" + 版本 3 + 尺寸偏移零 + FRN/FRD（大端），补齐 42 字节。
func _theora_id_body(frn: int, frd: int) -> PackedByteArray:
	var body := PackedByteArray()
	body.append(0x80)
	body.append_array("theora".to_ascii_buffer())
	body.append(3)
	for i in 14:
		body.append(0)
	for i in 4:
		body.append((frn >> (8 * (3 - i))) & 0xFF)
	for i in 4:
		body.append((frd >> (8 * (3 - i))) & 0xFF)
	while body.size() < 42:
		body.append(0)
	return body


## 识别头 + 一个带 granule 的数据页，之后 seq 连续的空体填充页（不含结束页）。
func _paged_ogg_common(filler_pages: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.append_array(_ogg_page(1, 0, 2, 0, _theora_id_body(30, 1)))
	var frame_body := PackedByteArray([0x55, 0xAA, 0x12, 0x34, 0x56, 0x78, 0x9A, 0xBC])
	data.append_array(_ogg_page(1, 1, 1, 1000, frame_body))
	var empty := PackedByteArray()
	for s in range(2, 2 + filler_pages):
		data.append_array(_ogg_page(1, s, 1, 0, empty))
	return data


## 把识别头页（首个视频页）的 FRN/FRD 改为给定值，并整文件重算每页 CRC。
func _patch_fps(data: PackedByteArray, frn: int, frd: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array(data)
	var at := _find_bytes_local(out, "theora".to_ascii_buffer(), 0)
	if at >= 0 and at + 29 <= out.size():
		for i in 4:
			out[at + 21 + i] = (frn >> (8 * (3 - i))) & 0xFF
		for i in 4:
			out[at + 25 + i] = (frd >> (8 * (3 - i))) & 0xFF
	return _recrc_all(out)


func _patch_version(data: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array(data)
	var at := _find_bytes_local(out, "theora".to_ascii_buffer(), 0)
	if at >= 0 and at + 7 <= out.size():
		out[at + 6] = 4
	return _recrc_all(out)


func _break_first_page_crc(data: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array(data)
	if out.size() >= 27:
		out[22] = (out[22] + 1) & 0xFF
	return out


## 按页重算并回写 CRC，使补丁后的合成文件在页结构层面仍然合法。
func _recrc_all(data: PackedByteArray) -> PackedByteArray:
	_ensure_crc_table()
	var out := PackedByteArray()
	out.append_array(data)
	var size := out.size()
	var pos := 0
	while pos + 27 <= size:
		var nseg: int = out[pos + 26] & 0xFF
		var body_len := 0
		var seg_ok := pos + 27 + nseg <= size
		if not seg_ok:
			break
		for i in nseg:
			body_len += out[pos + 27 + i] & 0xFF
		var page_end := pos + 27 + nseg + body_len
		if page_end > size:
			break
		out[pos + 22] = 0
		out[pos + 23] = 0
		out[pos + 24] = 0
		out[pos + 25] = 0
		var page := out.slice(pos, page_end)
		var crc := _ogg_crc(page)
		out[pos + 22] = crc & 0xFF
		out[pos + 23] = (crc >> 8) & 0xFF
		out[pos + 24] = (crc >> 16) & 0xFF
		out[pos + 25] = (crc >> 24) & 0xFF
		pos = page_end
	return out


func _find_bytes_local(data: PackedByteArray, needle: PackedByteArray, from: int) -> int:
	var n := needle.size()
	if n <= 0 or from < 0 or from + n > data.size():
		return -1
	for i in range(from, data.size() - n + 1):
		var same := true
		for j in n:
			if data[i + j] != needle[j]:
				same = false
				break
		if same:
			return i
	return -1


func _read_u32_le_local(data: PackedByteArray, at: int) -> int:
	if at < 0 or at + 4 > data.size():
		return 0
	return (data[at] & 0xFF) | ((data[at + 1] & 0xFF) << 8) | ((data[at + 2] & 0xFF) << 16) | ((data[at + 3] & 0xFF) << 24)


func _read_i64_le_local(data: PackedByteArray, at: int) -> int:
	if at < 0 or at + 8 > data.size():
		return 0
	var v: int = 0
	for i in 8:
		v |= (data[at + i] & 0xFF) << (8 * i)
	if v < 0:
		return 0
	return v
