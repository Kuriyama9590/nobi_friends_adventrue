extends SceneTree
## 预览命令仅供 verify_render.ps1 隔离桌面，默认只做无头几何检查。
const SetArt=preload("res://snow_street/eve_dressing.gd")
const Shot=preload("res://snow_street/eve_camera.gd")
const DIR:="res://builds/verify/eve-dressing/"

## GLM 独立跑器用 --shot-dir 指定新目录；缺省仍写共享目录。
func out_dir()->String:
	var args:=OS.get_cmdline_user_args()
	for i in args.size():
		if args[i]=="--shot-dir" and i+1<args.size():
			return args[i+1]+"/"
	return DIR
const FRAMES:={
	"scarf":[["wait",.38],["tuck",.8,"shared"]],
	"star":[["choose",.42],["big",.80,"big"]],
	"book":[["read",.75],["listen",.30]],
	"photo":[["invite",.03],["frame",.4],["snap",.7,"catch"]],
	"midnight":[["first",.59],["ready",.38],["second",.44,"run"],["next",.85,"run"],["finish",.6,"run"]]
}

func _initialize():go.call_deferred()

func go():
	var render:=DisplayServer.get_name()!="headless"
	var app
	if render:
		if not "--isolated" in OS.get_cmdline_user_args():
			quit(3)
			return
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir()))
		app=load("res://snow_street/life.tscn").instantiate()
		root.add_child(app)
		app.set_process(false)
		app.sim.pace=0.
		app.eve.audio=false
		app.ui.motion_off=false
		for x in 3:await process_frame
	for key in FRAMES:
		if render and not app.eve.start(key):
			quit(4)
			return
		var set_art:SetArt=app.eve.dressing if render else SetArt.new()
		if not render:root.add_child(set_art)
		var begin:=Time.get_ticks_usec()
		if not render:set_art.setup(key,Shot.CENTERS[key])
		var duration:=Time.get_ticks_usec()-begin
		var vertices:=0
		for item in set_art.get_children():
			vertices+=item.mesh.surface_get_array_len(0)
			if not item.get_aabb().end.is_finite() or item.get_aabb().end.z>=0:
				push_error("set bounds "+key)
				quit(5)
				return
		begin=Time.get_ticks_usec()
		for j in 300:set_art.paint(j*.02,j*.02-1.,j>200)
		print(key," vertices=",vertices," setup_ms=","stage" if render else duration*.001," paint_us=",(Time.get_ticks_usec()-begin)/300.)
		if render:
			app.eve.hud_hidden=true
			for row in FRAMES[key]:
				var s=app.eve.story
				s.change(row[0])
				s.result=row[2] if row.size()>2 else ""
				if s.scene=="midnight" and s.result=="run":s.pull=.83
				s.elapsed=row[1]*s.TIMES[s.scene][s.phase]
				s.clock=3.+s.elapsed
				app.eve.photo_done=false
				if key=="midnight":
					app.eve.clock_start=-1. if s.phase=="first" else s.clock-(.62 if s.phase=="ready" else 2.)
				app.eve.redraw()
				for f in 4:await RenderingServer.frame_post_draw
				var im=root.get_texture().get_image()
				if im.save_png(out_dir()+key+"-"+row[0]+s.result+".png")!=OK:
					quit(6)
					return
			app.eve.leave()
		if not render:set_art.queue_free()
		await process_frame
	if render:app.queue_free()
	await process_frame
	await process_frame
	quit(0)
