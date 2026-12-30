extends "res://tests/snow_eve_flow.gd"
## 用正式演员、房间、灯光和镜头拍摄关字样本。只供不可交互的隔离桌面。
const FPS:=24
const BRANCHES:=["hug","cheek","run"]
var target:=""
var frames:=0
var sheet:=0
var capture_clip:=false

func go()->void:
	var args:=OS.get_cmdline_user_args()
	if not film or "--isolated" not in args or "--touch-preview" not in args or "--free-life" not in args:
		quit(2)
		return
	target=OS.get_environment("APPDATA").replace("\\","/").trim_suffix("/")
	capture_clip="--review" in args
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	eve=app.eve
	app.user_save=slot
	app.ui.motion_off=false
	app.ui.render()
	eve.audio=false
	for i in 3:await process_frame
	for j in 3:
		await take(j)
		if bad>0:break
	check(sheet==16,"四组各四帧")
	check(not capture_clip or frames>=FPS*28,"连续镜头足够长")
	print("MIDNIGHT_VIEWS ",checks," checks, ",bad," failures, ",sheet," stills, ",frames," frames")
	app.queue_free()
	await process_frame
	quit(int(bad>0))

func take(branch:int)->void:
	check(eve.start("midnight"),"从生活进入第五幕")
	if not eve.active:return
	eve.hud_hidden=true
	eve.redraw()
	app.story_log.entry.hide()
	var story=eve.story
	check(not app.ui.visible and eve.spoken_line.is_empty(),"关字后再拍")
	story.choose("bobo")
	if branch==0:
		await sequence("first",[.19,.32,.52],0,true)
		await sequence("apart",[.88],0,true,3)
	else:seek("ready")
	seek("ready")
	for t in 5:app._process(.08)
	if branch==2:story.pull=1.
	story.choose(["bobo","cheek","nobi"][branch])
	check(story.result==BRANCHES[branch],"按实际选择进入分支")
	# 各自从起势到接住/停留，末帧不再拿后面的五人同框充当动作结果。
	# 助跑支线第三帧选靠垫抛至最高的一拍，第四帧选它扣住两人的一拍。
	# 再抱用拉近、仰头吸气、低头喷嚏和回稳。贴脸取两次交替轻蹭的低点。
	var marks:Array=[[.18,.69,.77,.93],[.16,.594,.77,.98],[.01,.192,.443,.71]][branch]
	await sequence("second",marks,branch+1,true)
	# next 等待下一位，选择 Banban 后才会分开。
	seek("next")
	for t in 5:
		app._process(.08)
		if capture_clip:await save_pose("")
	story.choose("banban")
	await sequence("group",[],branch+1,true)
	eve.leave()
	check(not eve.active and app.ui.visible,"归还原控制")
	await process_frame

func sequence(phase:String,marks:Array,group:int,clip:bool,offset:=0)->void:
	seek(phase)
	if eve.story.phase!=phase:return
	var nth:=0
	var n:=0
	while eve.active and eve.story.phase==phase and n<FPS*8:
		var keep:=""
		if nth<marks.size() and eve.story.u()>=marks[nth]:
			keep="sample-%s-%d.png"%["ABCD"[group],offset+nth+1]
			print("POSE ",keep," ",phase," ",eve.story.u()," ",eve.story.result)
			nth+=1
		if keep!="" or (capture_clip and clip):await save_pose(keep)
		n+=1
		app._process(1./FPS)
	check(nth==marks.size() and n<FPS*8,"按序完成 "+phase)

func save_pose(file:String)->void:
	check(eve.spoken_line.is_empty() and not app.ui.visible and not app.story_log.entry.visible,"静音关字取样")
	await RenderingServer.frame_post_draw
	var pic:Image=root.get_texture().get_image()
	if not file.is_empty():
		check(pic.save_png(target.path_join(file))==OK,"保存样本")
		sheet+=1
	if capture_clip:
		check(pic.save_jpg(target.path_join("clip-%05d.jpg"%frames),.95)==OK,"保存连续帧")
		frames+=1
