extends "res://tests/snow_reindeer.gd"
## 通过雪橇回看入口检查缰绳的实际 MultiMesh 缓冲区。故事推进另由无头检查覆盖。
## 仅在专用 Linux 隔离显示环境运行。保留当前测试的独立数据目录和日志。

func evidence_dir()->String:
	var data:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")+"/"
	var base:=ProjectSettings.globalize_path("res://builds/verify/").simplify_path().trim_suffix("/")+"/"
	if not data.begins_with(base):return ""
	var path:=data.path_join("proof")
	if DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:return ""
	print("EVIDENCE ",path)
	return path+"/"

func go()->void:
	if not rendered or DisplayServer.get_name()!="X11":
		quit(2)
		return
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://test_mount.cfg"
	sleigh=g.tale.sleigh
	sleigh.play(true)
	sv=sleigh.sky
	deer=_collect_deer()
	check(deer.size()==2, "两只驯鹿")
	if deer.size()!=2:
		await _finish(1)
		return
	_cache_nodes()
	var folder:=evidence_dir()
	if folder=="":
		quit(2)
		return
	for soft in [false,true]:
		sleigh.game.ui.motion_off=soft
		sleigh.elapsed=12.02 if not soft else 18.6
		sleigh.draw_moment()
		await RenderingServer.frame_post_draw
		var fr:=root.get_texture().get_image()
		check(fr!=null and not fr.is_empty() and fr.save_png(folder+("regular" if not soft else "soft")+".png")==OK,"实景图写出")
	_tack_structure()
	print("TARGET harness_only snapshots=2 ",checks," failures=",faults," skipped=",skips)
	sleigh.stop()
	await _finish(0 if faults+skips==0 else 1)
