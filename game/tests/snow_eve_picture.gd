extends SceneTree
## 常规无头自测。仅在隔离桌面附加 -- --preview 生成独立合影预览。
const Cast=preload("res://nobi_study/friend_models.gd")
const Wardrobe=preload("res://nobi_study/wardrobe.gd")
const Shot=preload("res://snow_street/eve_picture.gd")
const Story=preload("res://snow_street/eve_story.gd")
const DIR:="res://builds/verify/eve-picture/"
const ORIGIN:=Vector3(4.,.38,-1.)
var models:=[]
var stage:=Shot.new()
var cam:=Camera3D.new()
var clothes:=Wardrobe.new()
var fails:=0

func _initialize()->void:
	call_deferred("_test")

func verify(ok:bool,label:String)->void:
	if not ok:
		fails+=1
		printerr("FAIL ",label)

## GLM 独立跑器用 --shot-dir 指定新目录；缺省仍写共享目录。
func out_dir()->String:
	var args:=OS.get_cmdline_user_args()
	for i in args.size():
		if args[i]=="--shot-dir" and i+1<args.size():
			return args[i+1]+"/"
	return DIR

func _aim(step:int,u:float)->void:
	var offset:=Vector3(-.32,.61,.12)
	var size:=2.95
	if step==0:
		offset=Vector3(-.24,.58,.16)
		size=3.10
	elif step==1:
		offset=Vector3(.52,.67,-.1)
		size=2.63
	elif step>=4:
		var zoom:=smoothstep(.16,.81,u) if step==4 else 1.
		offset=offset.lerp(Vector3(0,.68,.04),zoom)
		size=lerpf(size,2.16,zoom)
	cam.size=size
	cam.position=ORIGIN+offset+Vector3(0,1.,4.)
	cam.look_at(ORIGIN+offset)

func _test()->void:
	var preview:="--preview" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir()))
	root.msaa_2d=Viewport.MSAA_DISABLED
	root.add_child(stage)
	root.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	for i in 5:
		var actor=Cast.make(i)
		root.add_child(actor)
		actor.position=Vector3(i,-.1,-1.)
		actor.scale=Vector3.ONE*Cast.HOME_UNIT*Cast.RATIO[i]
		models.append(actor)
	var saved:=[]
	for m in models:saved.append(m.transform)
	for dress in [false,true]:
		if dress:
			for i in 5:
				var set_pieces=Cast.outfit(i,Cast.HOLIDAY[i])
				for j in 5:clothes.change(models[i],j+1,set_pieces[j])
		var name:="holiday" if dress else "plain"
		var sheet:=Image.create(1440,1200,false,Image.FORMAT_RGB8) if preview else null
		var k:=0
		for result in ["center","catch","sit"]:
			stage.ending=result
			var time:=0.
			for step in Shot.STEPS.size():
				var phase:String=Shot.STEPS[step]
				# cover 是标题画面，固定取 u=1 让时钟走两秒。合影七段用故事实际时长。
				var seconds:float=2. if phase=="cover" else Story.TIMES.photo[phase]
				var still:=[]
				var start_tail:=Vector3.ZERO
				for u in [0.,.274,.5,.51,.68,.84,1.]:
					stage.paint(models,ORIGIN,phase,1. if phase=="cover" else u,time+seconds*u)
					var points:=stage.anchors()
					verify(points.size()==4 and points.gap.is_equal_approx(ORIGIN+Shot.STAR),"热点")
					verify(stage.mirror.render_target_update_mode==(SubViewport.UPDATE_ALWAYS if stage.pane.visible else SubViewport.UPDATE_DISABLED),"窗户")
					for i in 5:
						var actor=models[i]
						verify(actor.visible and actor.global_position.is_finite() and actor.scale.is_equal_approx(Vector3.ONE*Cast.HOME_UNIT*Cast.RATIO[i]),"原比例 "+str(i))
						if phase=="snap" and u>=.68:
							var joint:Node3D=actor.root_joint if i==4 else actor.parts.head
							if u==.68:still.append(joint.global_transform)
							else:verify(joint.global_transform.is_equal_approx(still[i]),"快门定格 "+str(i))
					if phase=="turn" and u in [.274,.51] and result=="center":
						for hand in ["left_hand","right_hand"]:
							var hand_pos:Vector3=models[4].parts[hand].global_position-ORIGIN
							verify(hand_pos.y<.072 and hand_pos.y>.05 and hand_pos.distance_to(Shot.STAR)<.31,"掌心落毯 "+hand)
					if phase=="frame":verify(not stage.copies.is_empty(),"窗中倒影")
					if phase=="snap":verify(not stage.device.visible and not stage.pane.visible,"合影无倒影或相机")
					if phase=="turn" and u==.84 and result=="center":
						var key_distance:=stage.timer_key.global_position.distance_to(models[3].parts.left_hand.global_position)
						print(name," 自拍按钮和爪心距离 ",key_distance)
						verify(key_distance<.061 and stage.indicator.visible,"按下自拍键")
					if phase=="invite" and u==1. and result=="center":
						for hand in ["left_hand","right_hand"]:
							var local:=stage.device.to_local(models[3].parts[hand].global_position)
							verify(absf(local.x)<.145 and absf(local.z+.061)<.052,"双手持机")
					if phase=="snap" and u==0.:
						start_tail=models[3].cat_tail.to_global(Vector3(107,37,21))
					if phase=="snap" and u==.68:
						var cat=models[3]
						var carrot=models[4]
						match result:
							"center":
								verify(cat.ink.cel=="huffy" and absf(cat.global_position.x-ORIGIN.x)<.05,"正中鼓腮")
							"sit":
								var tip:Vector3=cat.cat_tail.to_global(Vector3(107,37,21))
								verify(tip.x-start_tail.x>.17 and tip.x-cat.global_position.x>.37,"尾巴进框")
							"catch":
								var d:float=cat.parts.right_hand.global_position.distance_to(carrot.parts.left_hand.global_position)
								print(name," 接住时两爪心距离 ",d)
								verify(d>.05 and d<.084,"接住")
					var save:bool=phase=="snap" and u==.68 or phase=="rush" and u==.84
					if result=="center":save=save or (phase=="invite" and u==1.) or (phase=="frame" and u==.68) or (phase=="turn" and u in [.274,.84]) or (phase=="pick" and u==.5) or (phase=="rush" and u==.5)
					if preview and save:
						_aim(step,u)
						for _frame in 3:await RenderingServer.frame_post_draw
						var image:=root.get_texture().get_image()
						var file:=name+"_"+str(result)+"_"+phase+str(roundi(100*u))
						verify(image.save_png(out_dir()+file+".png")==OK,file)
						image.convert(Image.FORMAT_RGB8)
						image.resize(480,300,Image.INTERPOLATE_LANCZOS)
						sheet.blit_rect(image,Rect2i(0,0,480,300),Vector2i(k%3*480,k/3*300))
						k+=1
				time+=seconds
			stage.release(models)
			verify(stage.anchors().is_empty() and not stage.visible and stage.copies.is_empty(),"清理")
			for i in 5:verify(models[i].transform==saved[i],"恢复原位")
			await process_frame
		for phase in Shot.STEPS:
			stage.paint(models,ORIGIN,phase,.4,2.)
			stage.release(models)
			verify(stage.anchors().is_empty() and not stage.visible,"打断 "+phase)
			await process_frame
		if preview:verify(sheet.save_png(out_dir()+name+".png")==OK,"预览")
	print("合影失败 ",fails)
	quit(1 if fails else 0)
