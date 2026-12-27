extends SceneTree
## 单独验收平安夜两段近景。--shots 仅供隔离桌面复核画面。
const Art=preload("res://snow_street/life_art.gd")
const Scarf=preload("res://snow_street/eve_scarf.gd")
const Hugs=preload("res://snow_street/eve_midnight.gd")
var models:=[]
var center:=Vector3(1.3,.25,-2.4)
var failed:=false
var camera:Camera3D

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,reason:String)->void:
	if not ok:
		failed=true
		push_error(reason)

## GLM 独立跑器用 --shot-dir 指定新目录；缺省仍写共享目录。
func out_dir()->String:
	var args:=OS.get_cmdline_user_args()
	for i in args.size():
		if args[i]=="--shot-dir" and i+1<args.size():
			return args[i+1]+"/"
	return "res://builds/verify/eve-hugs/"

func run()->void:
	var shots:bool="--shots" in OS.get_cmdline_user_args()
	for i in 5:
		var m=Art.Cast.make(i)
		root.add_child(m)
		m.scale=Vector3.ONE*Art.Cast.HOME_UNIT*Art.RATIO[i]
		models.append(m)
	var scarf:=Scarf.new()
	var hugs:=Hugs.new()
	root.add_child(scarf)
	root.add_child(hugs)
	hugs.hide()
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir()))
		camera=Camera3D.new()
		root.add_child(camera)
		camera.projection=Camera3D.PROJECTION_ORTHOGONAL
		RenderingServer.set_default_clear_color(Color("8f736a"))
	for key in ["wrist","unwrap","cheek","hug","run"]:
		var solo:bool=key in ["wrist","unwrap"]
		var actor=scarf if solo else hugs
		scarf.shared=key=="unwrap"
		hugs.style=key
		hugs.joined=key=="run"
		hugs.pull=1. if key=="run" else 0.
		for i in range(2,5):models[i].visible=not solo
		var phases:=["give","wait",key,"rest"] if solo else ["invite","first","apart","ready","second","next","group","finish"]
		if key=="unwrap":phases.insert(3,"tuck")
		var clock:=0.
		var prev:=[]
		for phase in phases:
			for k in 41:
				var u:=k/40.
				if phase=="ready" and key=="run":hugs.pull=u
				actor.paint(models,center,phase,u,clock)
				clock+=.07
				var dist:float=models[0].position.distance_to(models[1].position)
				if phase=="ready":check(dist>1.15,"退开距离不足")
				if phase in ["first","second"] and k==18:check(dist<.95,"贴脸或拥抱未接触")
				for point in actor.anchors().values():check(point.is_finite(),"热点异常")
				for i in (2 if solo else 5):
					var m:Node3D=models[i]
					check(is_equal_approx(m.scale.x,1.06/211.*Art.RATIO[i]),"身高比偏移")
					if prev.size()<=i:prev.append(m.position)
					if k==0:check(prev[i].distance_to(m.position)<.005,"%s/%s %d 切段跳位"%[key,phase,i])
					prev[i]=m.position
				if shots and ((solo and k==30) or (not solo and phase=="second" and k in [8,18,27,29]) or (key=="run" and phase!="second" and k==34)):
					var aim:=center+Vector3.UP*(.45 if solo else .6)
					camera.position=aim+Vector3(0,.71,4.)
					camera.look_at(aim)
					camera.size=1.55 if solo else 2.42
					await process_frame
					await process_frame
					await RenderingServer.frame_post_draw
					var img:=root.get_texture().get_image()
					img.save_png(out_dir()+"%s_%s%d.png"%[key,phase,k])
		actor.release(models)
		for i in 2:check(models[i].surface.get_shader_parameter("cheek_plane")==Vector4.ZERO,"压痕未清除")
		print("EVE ",key," sampled ",phases.size()*41)
	quit(1 if failed else 0)
