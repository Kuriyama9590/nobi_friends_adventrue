extends SceneTree
## 在独立桌面的副本内运行。用户目录和工程都必须在 17-cross-ui 下。
const ENTRIES := ["play_menu","lab/lab","old_boat/story","old_boat/preview","nobi_study/friends","nobi_study/rehearsal","nobi_study/studio","mill_3d/study","mill_3d/street","mill_hills/hills"]
var failures:=0
var checks:=0
var scene

func _initialize()->void:
	var path:=ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
	var user:=OS.get_user_data_dir().replace("\\","/")
	if not path.ends_with("/.asset-local/tonight-0101/17-cross-ui/game") or not user.begins_with(path+"/builds/verify/") or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in OS.get_cmdline_user_args() or (DisplayServer.get_name()!="headless" and "--private-render" not in OS.get_cmdline_user_args()):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,key:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",key)

func shot(id:String)->void:
	for i in 4:await process_frame
	var screen:=root.get_visible_rect().grow(1.)
	for b:BaseButton in scene.find_children("*","BaseButton",true,false):
		if not b.is_visible_in_tree():continue
		var bounds:Rect2=b.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,b.size)
		var p:=b.get_parent()
		while p and not p is ScrollContainer:p=p.get_parent()
		if not p:check(screen.encloses(bounds),id+" "+str(b.get_path())+" "+str(bounds))
		if b is Button and not b.text.is_empty():
			var w:float=b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
			check(w<=bounds.size.x+1.,id+" "+b.text+" width="+str(w)+" "+str(bounds))
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://"+id+".png")==OK,id)
	print("VIEW ",id," checks=",checks," failures=",failures)

func map_spacing()->void:
	var map=scene.minimap
	var canvas:Vector2=map.size-Vector2(0,102)
	var ratio:=minf((canvas.x-16.)/scene.width,(canvas.y-16.)/scene.depth)
	var offset:=canvas*.5-Vector2(scene.width,scene.depth)*ratio*.5
	var area:=Rect2(12,12,map.size.x-24,map.size.y-126)
	var goals:Array=scene.STAMPS.keys()
	goals.append("")
	for target in goals:
		for player in map.STOPS:
			var pin:Vector2=map.to_screen(scene.sites[player].stop,offset,0.,ratio)
			var items:Dictionary=map.captions(offset,ratio,pin,target)
			check(items.size()==map.STOPS.size()+1,"地图地名及码头")
			check(items["05"][0]==scene.stop_name("05") and items["05"][0]==scene.sites["05"].name and items["05"][0]=="面包房","05 同名")
			var placed:Array[Rect2]=[]
			for k in items:
				var r:Rect2=items[k][2]
				var tag:=str([target,player,k])
				check(area.encloses(r) and not r.grow(16.).has_point(pin),"地名边界与脚点 "+tag)
				if k!="dock":
					check(map.to_map(items[k][1],offset,0.,ratio).distance_to(scene.sites[k].stop)<.001,"地名锚点 "+tag)
				for other in placed:check(not r.grow(8.).intersects(other),"地名间距 "+tag)
				placed.append(r)

func run()->void:
	var args:=OS.get_cmdline_user_args()
	for entry in ENTRIES:
		var id:String=entry.get_file()
		if "--subset" in args and not id in args:continue
		print("LOAD ",entry)
		var packed:=load("res://"+entry+".tscn") as PackedScene
		if not packed:quit(3);return
		scene=packed.instantiate()
		root.add_child(scene)
		current_scene=scene
		await shot(id)
		match id:
			"play_menu":
				check(scene.buttons.size()==12 and root.gui_get_focus_owner()==scene.buttons[0],"首选及数量")
				for b in scene.buttons:
					check(ResourceLoader.exists(b.get_meta("scene")) and not b.disabled and b.pressed.has_connections(),b.text)
			"lab":
				scene.picker.open()
				check(scene.picker.visible,"动作搜索")
				await shot("search")
				var picker=scene.picker
				picker._highlight(picker._available.size()-1)
				await shot("last-row")
				var last:Control=picker.rows[picker._available.back()]
				check(picker._scroll.scroll_vertical>0 and picker._scroll.get_global_rect().encloses(last.get_global_rect()),"末行可见")
				picker._highlight(0)
				check(picker._scroll.scroll_vertical==0,"回到首行")
				scene.picker.close()
				scene._switch_mode(true)
				check(scene.in_battle and scene.battle.visible,"战斗选项")
				await shot("battle")
			"story":
				scene._open_folio("journal")
				await create_timer(.4).timeout
				check(scene.ui.folio.visible,"手帐")
				await shot("journal")
				scene.ui.folio.close()
				scene._open_map()
				check(scene.ui.chart.visible,"河岸地图")
				await shot("river-map")
				scene.ui.chart.close()
				scene._child()
				scene._child()
				check(scene.ui.panel.visible and scene.ui.buttons[2].visible,"三项找零")
				await shot("choices")
			"street":
				scene.ui.show_help(true)
				await shot("town-help")
				scene._command("map")
				check(scene.ui.chart.visible,"整镇地图")
				await shot("town-map")
				scene._command("map")
				scene.open_place("03")
				scene._pan(2.)
				check(scene.active!=null and scene.location=="03","进入公会")
				await shot("guild")
				if scene.active:
					var room=scene.active
					room._guild("guild")
					await shot("counter")
					room.choose(0)
					room.choose(0)
					check(room.editor.visible,"队名输入")
					await shot("name")
					room.cancel()
					room._guild("requests")
					await shot("requests")
			"hills":
				scene.show_keys=true
				scene._refresh_ui(true)
				check(root.get_visible_rect().encloses(scene.guide.get_global_rect()),"巡游快捷键")
				await shot("hills-controls")
				scene.map_open=true
				scene._map_size()
				scene._refresh_ui(true)
				await shot("stamps")
				map_spacing()
				check(scene.destination()=="05" and scene.guide.text.contains(scene.stop_name("05")),"首枚指向面包房")
				for key in scene.STAMPS:
					scene.focus=key
					scene.stamp_notice=""
					scene._stamp()
				scene.focus=""
				scene._refresh_ui(true)
				check(scene.destination()=="05" and scene.guide.text.contains("回家") and scene.guide.text.contains("面包房") and not scene.homecoming,"集齐后仍要回面包房")
				await shot("homeward")
				scene.focus="05"
				scene.stamp_notice=""
				scene._stamp()
				scene.focus=""
				scene._refresh_ui(true)
				check(scene.homecoming and scene.destination()=="" and scene.guide.text.contains(scene.HOMECOMING_TEXT),"回家判据")
				await shot("home")
		current_scene=null
		scene.queue_free()
		await process_frame
		await process_frame
	print("CROSS_UI checks=",checks," failures=",failures)
	quit(int(failures>0))
