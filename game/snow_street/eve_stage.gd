extends Node3D
## 近景使用小屋的原布景与演员。生活模拟保持在进场前那一刻，只有已经拍下的照片和演完的片段回到手帐。
const Sim=preload("res://snow_street/life_state.gd")
const Story=preload("res://snow_street/eve_story.gd")
const Shot=preload("res://snow_street/eve_camera.gd")
const Guide=preload("res://snow_street/tale_guide.gd")
const Ribbon=preload("res://snow_street/eve_ribbon.gd")
const Cast=preload("res://nobi_study/friend_models.gd")
const ROLES:={
	"scarf":preload("res://snow_street/eve_scarf.gd"),
	"star":preload("res://snow_street/eve_biscuit.gd"),
	"book":preload("res://snow_street/eve_reading.gd"),
	"photo":preload("res://snow_street/eve_picture.gd"),
	"midnight":preload("res://snow_street/eve_midnight.gd")
}
const HERE:={"沙发":"scarf","客厅":"book","餐桌":"star","圣诞树":"photo"}
const SOUNDS:={
	"scarf/unwrap":[[.17,"wool"]],"scarf/wrist":[[.28,"wool"]],"scarf/tuck":[[.38,"wool"]],
	"book/turn":[[.21,"page"]],"star/nibble":[[.41,"crunch"]],"star/big":[[.24,"crunch"],[.753,"crunch"]],
	"star/push":[[.26,"crunch"]],"midnight/first":[[.63,"clock"]],"midnight/group":[[.47,"wool"]],
	"photo/snap":[[.68,"snap"]]
}
signal episode_closed(key:String,done:bool)
var game
var active:=false
var paused:=false
var story:=Story.new()
var controls:=preload("res://snow_street/eve_controls.gd").new()
var invite:=preload("res://snow_street/eve_invite.gd").new()
var holiday:=preload("res://snow_street/eve_holiday.gd").new()
var sound:=preload("res://snow_street/eve_sound.gd").new()
var audio:=true
var spoken_line:=[]
var play_all:=false
var again:=false
var hot:={}
var scene
var dressing
var hud
var hud_hidden:=false
var saved:={}
var clock_start:=-1.
var cues:={}
var capturing:=false
var pending_save:=false
var photo_done:=false
var photo_note:=""
var note:=""
var note_until:=0.
var generation:=0

func _ready()->void:
	game=get_parent()
	add_child(sound)

func nearby()->String:
	if game.tale.guiding():return ""
	return invite.nearby(game)

func start(key:String)->bool:
	# 手帐和连播也会直接调用这里。空章节的自由试玩和故事通关后仍可回看。
	if game.sim.days.tale.key==game.sim.days.tale.DAILY:return false
	if key!="all" and not ROLES.has(key):return false
	if active or game.snapping or game.confirming_save() or game.album_viewing() or game.workshop.active or game.arcade.active:return false
	if game.ui.page not in ["","手帐"]:return false
	if game.sim.story>0. or game.sim.days.night.playing():
		game.ui.notice("这一段演完，就能从手帐重看啦")
		return false
	borrow_room()
	play_all=key=="all"
	hud=Ribbon.new()
	add_child(hud)
	begin("scarf" if play_all else key)
	# 桌面版的返回键在 Ribbon 初始化时就有尺寸，首帧也要避让。
	game.story_log.refresh_entry()
	return true

# 封面只借用一套布景和演员，不创建演出、不走剧情时钟，也不产生相片。
func borrow_room(cover:=false)->void:
	var ui=game.ui
	var art=game.art
	var cam:Camera3D=game.camera
	saved={"visible":ui.visible,"scroll":ui.content.get_parent().scroll_vertical,"meal":art.meal.visible,
		"bg":game.scenery.background_color,"mode":game.scenery.background_mode,"confined":game.confined,
		"outdoors":game.outdoors.visible,"tracked":game.tracked,"tail":game.tail,"h":cam.h_offset,"v":cam.v_offset,
		"tr":cam.transform,"proj":cam.projection,"size":cam.size,"fov":cam.fov,"changing":game.changing,
		"boom":game.boom.length_m,"preview":art.preview,"seat":art.hearth_seat,"plaza":art.plaza_pose}
	active=not cover
	paused=false
	hud_hidden=false
	capturing=false
	pending_save=false
	photo_done=false
	photo_note=""
	note=""
	generation+=1
	game.interrupt_moment()
	game.clear_gesture()
	game.held.clear()
	game.navigating=false
	ui.hide()
	if game.keepsake.cabinet:game.keepsake.cabinet.hide()
	# 只用替身状态布置一次客厅。没有暂停或清空任何真实队员的任务。
	var standin:=Sim.new([])
	var following:bool=game.tale.episode!=""
	standin.minutes=game.sim.minutes if following else 1439.
	standin.month=12
	standin.date=24
	standin.tree_on=game.sim.tree_on if following else true
	standin.dirt=false
	for i in 5:
		var who:Dictionary=standin.people[i]
		who.zone=1
		who.p=Sim.PARTY[i]
		who.look=game.sim.people[i].look
	game.confined=true
	game.outdoors.hide()
	game.scenery.background_mode=Environment.BG_COLOR
	game.scenery.background_color=Color("241e2d")
	game.glints.hide()
	game.snow.hide()
	game.ambience.set_shader_parameter("floor_id",1)
	var shade:float=clampf(game.dusk,0.,1.) if following else 1.
	game.set_twilight(shade)
	art.sim=standin
	art.preview=-1
	art.hearth_seat=-1
	art.plaza_pose=-1
	art.meal.hide()
	art.windows.lighting(shade)
	art.windows.drapes.set_open(1. if cover else 0.)
	art.paint(Vector3(5.,2.,7.),1)
	art.ring.hide()
	for list in [art.bags,art.icons,art.brooms,art.drops,art.dots]:
		for prop in list:prop.hide()

func begin(key:String)->void:
	if key=="midnight":holiday.watched()
	controls.reset(self)
	clear_scene()
	sound.stop_all()
	cues.clear()
	clock_start=-1.
	story.begin(key,again,play_all)
	dressing=preload("res://snow_street/eve_dressing.gd").new()
	add_child(dressing)
	dressing.setup(key,Shot.CENTERS[key])
	scene=ROLES[key].new()
	add_child(scene)
	for i in 5:
		var actor=game.art.models[i]
		actor.visible=(i in [2,4] if key=="book" else i in [0,1] if key in ["scarf","star"] else true)
		var look:int=game.sim.people[i].look
		game.art.wear(i,look)
		actor.animate({},"smile",0.,false)
		if i in [0,1] and key in ["scarf","midnight"]:
			# 围巾交给双手后，暂时收起套装自带的那条，离场仍按原衣服穿回。
			game.art.wardrobe.change(actor,3,0)
			game.art.clothes[i]=-1
	redraw()

func clear_scene()->void:
	if is_instance_valid(dressing):
		dressing.hide()
		dressing.queue_free()
		dressing=null
	if not is_instance_valid(scene):return
	scene.release(game.art.models)
	scene.hide()
	scene.queue_free()
	scene=null

func leave(done:=false)->void:
	if not active:return
	generation+=1
	active=false
	paused=false
	capturing=false
	controls.reset(self)
	sound.stop_all()
	clear_scene()
	hud.hide()
	spoken_line=[]
	hud.queue_free()
	hud=null
	hot.clear()
	return_room()
	if photo_note!="":game.ui.notice(photo_note)
	elif done and game.ui.page!="手帐" and game.tale.episode=="":game.ui.notice(Story.NOTES[story.result])
	play_all=false
	episode_closed.emit(story.scene,done)
	if pending_save:game.save_game()
	pending_save=false

func return_room()->void:
	var art=game.art
	var ui=game.ui
	art.sim=game.sim
	art.preview=saved.preview
	art.hearth_seat=saved.seat
	art.plaza_pose=saved.plaza
	art.meal.visible=saved.meal
	game.confined=saved.confined
	game.outdoors.visible=saved.outdoors
	game.scenery.background_color=saved.bg
	game.scenery.background_mode=saved.mode
	game.ambience.set_shader_parameter("floor_id",game.sim.actor().zone)
	ui.visible=saved.visible
	game.clear_gesture()
	game.held.clear()
	game.navigating=false
	game.pointing=false
	# last_zone 保持原值，以免触发出商店时才该发生的转镜与朝向恢复。
	game.changing=0.
	game._update_view()
	var cam:Camera3D=game.camera
	cam.projection=saved.proj
	cam.transform=saved.tr
	cam.size=saved.size
	cam.fov=saved.fov
	cam.h_offset=saved.h
	cam.v_offset=saved.v
	game.boom.length_m=saved.boom
	game.tracked=saved.tracked
	game.tail=saved.tail
	game.changing=saved.changing
	ui.rebuild()
	if ui.page=="手帐":ui.content.get_parent().set_deferred("scroll_vertical",saved.scroll)
	ui.render()

func freeze(value:bool)->void:
	if not active:return
	controls.pause(self,value)
	sound.pause_voice(value)

func step(dt:float)->void:
	if not active:return
	if paused or capturing:
		if paused:draw_hud()
		return
	var span:=minf(dt,.1)
	hud.tick_subtitle(span)
	controls.step(self,span)
	story.step(span)
	if story.finished:
		var d=game.sim.days
		if d.eve.remember(story.scene,story.result):d.wave+=1
		if story.scene=="star":again=true
		var n:=Story.ORDER.find(story.scene)+1
		if play_all and n<Story.ORDER.size():begin(Story.ORDER[n])
		else:leave(true)
		return
	redraw()

func signals_at_pose()->void:
	var id:String=story.scene+"/"+story.phase
	var notes:Array=SOUNDS.get(id,[])
	if id=="midnight/second" and story.result=="run":notes=[[.235,"puff"]]
	if id=="star/chew" and story.result=="push":notes=[[.13,"crunch"]]
	for cue in notes:
		var k:=id+str(cue[0])
		if cues.has(k) or story.u()<cue[0]:continue
		cues[k]=true
		if cue[1]=="clock":clock_start=story.clock
		if audio:sound.cue(cue[1])

func redraw()->void:
	if not active:return
	var models:Array=game.art.models
	var action:=story.phase
	var u:=story.u()
	match story.scene:
		"scarf":
			scene.shared=story.result=="shared"
			scene.reduced=game.ui.motion_off
			scene.held=story.holding
		"book":
			if action=="listen":
				action="cover"
				u=1.
		"star":
			scene.slide=story.slide
			scene.again=story.again
			scene.returned=story.result=="push"
		"midnight":
			scene.style=story.result if story.result!="" else "cheek"
			scene.joined=story.joined
			scene.pull=story.pull
		"photo":scene.ending=story.result if story.result!="" else "sit"
	var center:Vector3=Shot.CENTERS[story.scene]
	Shot.compose(game.camera,story,game.ui.motion_off)
	if story.scene=="star":scene.view=game.camera.global_basis.orthonormalized()
	scene.paint(models,center,action,u,story.clock)
	signals_at_pose()
	Shot.light(game,story,clock_start)
	dressing.paint(story.clock,story.clock-clock_start if clock_start>=0. else -1.,game.ui.motion_off)
	if story.scene=="midnight":
		scene.book.visible=story.phase in ["next","group","finish"]
	for i in 5:
		var m=models[i]
		if story.scene=="midnight" and i>=2:
			m.visible=story.phase in ["next","group","finish"] or (i==4 and story.phase=="second" and story.u()>.66)
		var feet:Vector3=m.global_position
		feet.y=center.y+.016
		var shadow=game.art.shadows[i]
		shadow.position=feet
		shadow.visible=m.visible and story.scene!="photo"
		game.contact_points[i]=Vector4(feet.x,feet.y,feet.z,Cast.RATIO[i]) if m.visible else Vector4.ZERO
	game.interior.set_shader_parameter("contact_points",game.contact_points)
	draw_hud()
	if story.scene=="photo" and story.phase=="snap" and u>=.68 and not photo_done:
		photo_done=true
		capture(true)

func draw_hud()->void:
	if story.scene=="scarf" and game.ui.phone:
		# 暂停时只刷新界面。换向后也要先按新画幅构图，再投影流苏和金星。
		if paused:Shot.compose(game.camera,story,game.ui.motion_off)
		# 随底部手势区上移，避免流苏摆进 Bobo 的按钮。
		var height:float=get_viewport().get_visible_rect().size.y
		game.camera.v_offset=-game.ui.touch.safe_bottom*game.camera.size/height
	var spots:Dictionary=scene.anchors()
	hot.clear()
	var options:=story.choices()
	for pair in options:
		var k:String=pair[0]
		var world:=_choice_world(k,spots)
		if is_finite(world.x):hot[k]=game.camera.unproject_position(world)
	if story.scene=="star" and story.phase=="choose" and spots.has("biscuit"):
		hot.biscuit=game.camera.unproject_position(spots.biscuit)
	var line:=story.line()
	if story.scene=="photo" and story.phase=="after" and photo_note!="" and not photo_note.begins_with("合影已"):line=["",photo_note]
	if note!="" and story.clock<note_until:line=["",note]
	var title:String=Guide.TOUCH.get(story.scene+"/"+story.phase,Guide.NEAR[story.scene])
	if story.scene=="midnight":title=("23:59" if clock_start<0. else "00:00")+"   "+title
	var clean:=story.phase=="snap" and story.u()>=.52 and not paused
	var shown:=not hud_hidden and not capturing and not clean
	spoken_line=line if shown else []
	var previous_exit:Rect2=hud.areas.get("return",Rect2())
	hud.present(shown)
	if shown:
		if line[0]!="":game.sim.remember_line(Story.TITLES[story.scene],line[0],line[1])
		# 快门前的对白和同一动作中途的接话都要在切镜前读得完。
		var remaining:float=Story.TIMES[story.scene][story.phase]-story.elapsed
		var span:=clampf(remaining*.53,.16,1.35)
		if story.phase=="snap":span=minf(span,.42)
		var safe:=Vector3.ZERO
		if game.ui.phone:
			var touch=game.ui.touch
			safe=Vector3(touch.pad,touch.safe_top,touch.safe_bottom)
		hud.paint({"subtitle_span":span,"title":title,"number":Story.ORDER.find(story.scene)+1,"speaker":line[0],"line":line[1],
			"choices":options,"anchors":hot,"phone":game.ui.phone,"safe":safe,"paused":paused,"reduced":game.ui.motion_off,
			"capture":game.ui.phone and not paused and story.phase!="snap",
			"remaining":1.-story.u(),"time":story.clock,"seq":play_all})
	# 进场、重显和安全区变化时立即更新相邻的总览，不能留在上一帧的返回按钮上。
	if previous_exit!=hud.areas.get("return",Rect2()):game.story_log.refresh_entry()

func _choice_world(key:String,spots:Dictionary)->Vector3:
	if spots.has(key):return spots[key]
	var models:Array=game.art.models
	match story.scene+"/"+story.phase:
		"scarf/wait":
			if key=="bobo":return models[1].parts.head.global_position
		"book/listen":
			if key=="bibi":return models[2].parts.head.global_position
		"photo/pick":
			if key=="banban":return models[3].parts.head.global_position
		"midnight/ready":
			if key=="cheek" and spots.has("nobi") and spots.has("bobo"):
				return ((spots["nobi"] as Vector3)+(spots["bobo"] as Vector3))*.5
	return Vector3.INF

func save_progress()->void:
	# 快门动画已开始但画面还没写下时，先记住存档请求。退场或拍完后落盘一次。
	if capturing or (story.scene=="photo" and story.phase=="snap" and not photo_done and DisplayServer.get_name()!="headless"):
		pending_save=true
		return
	if game.save_guard.needs_confirmation(game.user_save):
		leave()
		game.save_game()
		return
	game.save_game()
	note=game.ui.notice_text
	note_until=story.clock+2.

func capture(automatic:bool)->void:
	if capturing or not active or paused:return
	if not automatic and story.scene=="photo" and story.phase=="snap":return
	if DisplayServer.get_name()=="headless":return
	var serial:=generation
	var stamp:=int(Time.get_unix_time_from_system()*1000.)
	var album=game.sim.days
	capturing=true
	game.story_log.entry.hide()
	hud.present(false)
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or serial!=generation or not active:return
	var image:=get_viewport().get_texture().get_image()
	capturing=false
	var ok:=_save_capture(album,image,stamp,automatic)
	var msg:="合影已放进手帐的「相册」" if ok else "这张照片没能保存，稍后可以再拍一次"
	if automatic:photo_note=msg
	else:
		note="拍好啦，去相册看看吧" if ok else msg
		note_until=story.clock+1.5
	draw_hud()
	if pending_save:
		pending_save=false
		save_progress()

func _save_capture(album,image:Image,stamp:int,automatic:bool)->bool:
	if album!=game.sim.days or image==null or image.is_empty():return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://winter_album"))!=OK:return false
	var id:String=game.photo_library.save_print(game,album,image,stamp,"平安夜   ·   "+Story.TITLES[story.scene])
	if id=="":return false
	if automatic and story.scene=="photo" and game.tale.episode=="photo":
		game.sim.done.tale_print=id
	game.ui.photo_ix=0
	return true
