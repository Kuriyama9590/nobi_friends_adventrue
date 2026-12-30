extends "res://tests/family_touch_driver.gd"
## A20。独立副本加 --free-life --isolated --touch-preview。无头只验触点、机位和拒拍。
## 初始编队、街口站位、邀约游标和时钟为夹具。出发、赴约、摆拍、快门、翻页均走视口。
const SLOT:="user://photo-groups.cfg"
const TIMES:=[1087.,1102.,1147.,1162.]
const GROUPS:=[[0,1],[0,2,3],[2,4],[0,1,2,3,4]]
const SHORT:=[[0],[0,1],[2,3],[0,1,2,3]]
const GARDEN:="静雪花园"
const WINDOW:="观景窗"
const BOOTH:="合影亭"
var walks:=0
var attempts:=0
var negatives:=0
var originals:={}
var cards:=[]

func _press(c:Control,label:String)->bool:
	if not await click_control(c,label):return false
	taps+=1
	return true

func _journal(tab:String,section:String)->bool:
	if not await _press(ui.compact,"菜单"):return false
	if not await _press(locate("冬日手帐"),"冬日手帐"):return false
	if not check(ui.page=="手帐","打开手帐"):return false
	if not await _press(locate(tab),tab):return false
	return check(ui.section_name==section,"切到 "+tab,ui.section_name)

func _fixture(group:Array,outside:bool)->void:
	var first:=Vector2(38.,-37.5) if outside else Vector2(-49.,-37.5)
	sim.teams=[group.duplicate()]
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		if i in group:
			a.zone=0
			a.p=sim.position_for(0,first,group.find(i))
		else:
			sim.teams.append([i])
			a.zone=1
			a.p=sim.PARTY[i]
		a.auto=false
	sim.minutes=1020.
	game.set_hero(group[0])
	await stage_view()

func _walk(place:String,group:Array,invite:=false)->bool:
	if invite:
		sim.days.night.cursor=6
		if not await _journal("伙伴邀约","相约"):return false
		if not await tap_exact("一起去"):return false
		if not check(sim.days.night.active==6 and sim.days.night.pair()==group,"观景窗约定已接"):return false
	else:
		if not await _press(ui.compact,"菜单"):return false
		if not await _press(locate("出发"),"出发"):return false
		if not await tap_exact("街坊" if place==GARDEN else "游乐"):return false
		if not await tap_exact(place):return false
	if not check(ui.page=="" and sim.selected==group[0] and sim.team(sim.selected)==group,"原队出发 "+place):return false
	var moved:={}
	for i in 5:
		var jobs:Array=sim.people[i].tasks
		if not check(jobs.size()==int(i in group),"只安排同行者 "+str(i),jobs):return false
	for step in 2400:
		game.tick(.1)
		sim.update(.1,Vector2.ZERO,game.state.walk)
		var ready:=true
		for i in group:
			var a:Dictionary=sim.people[i]
			if a.moving:moved[i]=true
			if a.moving or not a.tasks.is_empty():ready=false
		if (sim.days.night.playing() if invite else ready):break
	await stage_view()
	var dest:Array=sim.Plan.PLACES[place]
	print("WALK ",place," group=",group," moved=",moved.keys()," near=",game.near_name," p=",sim.actor().p)
	if not check(moved.size()==group.size() and game.near_name==place,"全队实走 "+place):return false
	for i in group:
		var a:Dictionary=sim.people[i]
		if not check(a.zone==dest[0] and a.stair<0. and a.p.distance_to(Vector2(dest[1],dest[2]))<3. and
			(a.busy==sim.days.night.WAIT if invite else a.tasks.is_empty()),"同行到位 "+str(i),[a.p,a.tasks]):return false
	walks+=1
	return true

func _weather(index:int)->void:
	sim.minutes=TIMES[index]
	# 只校时，雪量和昼夜交给正式镜头过渡。
	for j in 25:game._update_view(.1)
	await stage_view()
	check(game.night==(index>=2) and is_equal_approx(game.flurries,float(index%2)) and
		sim.days.snow_card(sim.minutes)==index,"昼夜和实际雪量 "+str(index),[game.night,game.flurries])

func _machine(key:int,burst:=false)->bool:
	var m=game.arcade
	for rect:Rect2 in m.buttons:
		if m.buttons[rect]!=key:continue
		var point:Vector2=m.get_global_transform_with_canvas()*rect.get_center()
		if not check(m.active and m.visible and root.get_visible_rect().has_point(point),"机台触点可达",point):return false
		send_pointer(point,true,3)
		if burst:
			check(game.snapping==rendered,"冲印期间第二指按下前的忙状态")
			send_pointer(point,true,4)
			send_pointer(point,false,4)
			taps+=1
		await settle(2)
		send_pointer(point,false,3)
		taps+=1
		await settle(4)
		return true
	return check(false,"缺少机台触点",[m.station,key,m.buttons])

func _print_check(tag:String,mask:int,card:int,who:Array,prior:Array)->bool:
	var d=sim.days
	var n:=originals.size()
	if not check(d.photos.size()==n+1,"一次快门只入册一张 "+tag,d.photos.size()):return false
	var pic:Dictionary=d.photos.front()
	var id:String=pic.id
	var path:String=game.photo_path(id)
	if not check(not originals.has(id) and FileAccess.file_exists(path),"独立成片 "+tag,id):return false
	var img:=Image.load_from_file(path)
	if not check(img!=null and not img.is_empty() and img.get_size()==DisplayServer.window_get_size(),"原片解码和分辨率 "+tag):return false
	var copy:=output.path_join(tag+".png")
	originals[id]=FileAccess.get_sha256(path)
	check(DirAccess.copy_absolute(ProjectSettings.globalize_path(path),copy)==OK and FileAccess.get_sha256(copy)==originals[id],"原片逐字节归档 "+tag)
	check(not pic.label.begins_with("★") and game.near_name in pic.label,"题注与地点 "+tag,pic.label)
	check(pic.has("snow")==(card>=0) and pic.get("snow",-1)==card,"成片雪卡 "+tag,pic)
	if card>=0 and card not in cards:cards.push_front(card)
	check(d.snow_collection()==cards,"重拍不重复收卡 "+tag,d.snow_collection())
	var page:Dictionary=d.diary.pages.get(Diary.day(sim),{})
	check(page.get("photos",[]).count(id)==1 and page.get("framed",{}).get(id,-1)==mask,"成片日记 "+tag,page.get("framed",{}))
	var events:Array=d.bonds.events
	if who.size()<2:
		check(events==prior,"空镜或单人不新增合影回忆 "+tag)
	else:
		if not check(events.size()==prior.size()+1 and events.slice(0,-1)==prior,"合影只新增一次 "+tag):return false
		var event:Dictionary=events.back()
		check(event.kind=="合影" and event.photo==id and event.who==who and event.date==Diary.day(sim),"回忆关联准确 "+tag,event)
		check(page.get("lines",[]).any(func(line):return line.kind=="合影" and line.who==who and line.detail==event.detail),"日记与合影回忆一致 "+tag)
		for i in 5:
			for j in range(i+1,5):
				var entries:Array=d.bonds.history(i,j).filter(func(row):return row.photo==id)
				check(entries.size()==int(i in who and j in who),"双人回忆 %s %d/%d"%[tag,i,j])
	print("PRINT ",tag," id=",id," mask=",mask," card=",pic.get("snow",-1)," sha256=",originals[id])
	return true

func _capture(tag:String,who:Array,card:=-1)->bool:
	var d=sim.days
	var mask:=0
	for i in who:mask|=1<<i
	var actual:int=game.photo_subjects()
	var snowy:bool=sim.actor().zone==0
	var eligible:int=d.earned_card(sim.minutes,game.snow_subjects())
	print("FRAME ",tag," cast=",who," mask=",actual," snow=",game.snow.visible," minutes=",sim.minutes," card=",eligible," eye=",game.camera.position)
	check(actual==mask and game.snow.visible==snowy and game.snow_subjects()==(mask if snowy else 0),"实际入镜名单 "+tag,actual)
	check(eligible==card and not d.in_frame(sim),"快门前独立核雪卡与地点 "+tag,eligible)
	if card<0:negatives+=1
	var prior:Array=d.bonds.events.duplicate(true)
	var diary:Dictionary=d.diary.save()
	var notice:float=ui.notice_until
	var visits:Array=d.night.counts.duplicate()
	var machine:bool=game.arcade.active
	if machine:
		if not await _machine(KEY_SPACE,tag=="booth-pair"):return false
	else:
		if not await _press(ui.compact,"菜单"):return false
		if not await _press(ui.drawer.photo_button,"拍照"):return false
		check(not ui.expanded and ui.page=="","拍照自动收起菜单")
	for j in 10:
		if not game.snapping:break
		await settle(1)
	attempts+=1
	check(not game.snapping and d.stamps==0 and d.night.counts==visits,"拍照不送星或提前结算邀约 "+tag)
	check((game.arcade.active and game.arcade.visible and not ui.visible) if machine else ui.visible,"快门后恢复当前界面 "+tag)
	if rendered:return _print_check(tag,mask,card,who,prior)
	check(ui.notice_until>notice and ui.notice_text=="请在图形试玩中拍照","收到本次拒拍提示 "+tag,ui.notice_text)
	return check(d.photos.is_empty() and d.snow_collection().is_empty() and d.diary.save()==diary and d.bonds.events==prior,"拒拍零写入 "+tag)

func _station(place:String,group:Array,tag:String,weather:int,card:=-1)->bool:
	await _weather(weather)
	if not await _press(ui.touch.first,place):return false
	var m=game.arcade
	if not check(m.active and m.station==place and m.cast==group,"实际机台组队 "+place,[m.station,m.cast]):return false
	var who:=[] if place==WINDOW else group
	for i in group:
		check(game.art.models[i].is_visible_in_tree()==(i in who),"摆拍显隐 "+tag+str(i))
	await shot("preview-"+tag)
	if not await _capture(tag,who,card):return false
	if card>=0 and not await _capture(tag+"-again",who,card):return false
	if not await _machine(KEY_ESCAPE):return false
	await stage_view()
	return check(not m.active and ui.visible and sim.team(sim.selected)==group,"离开机台保留队伍 "+tag)

func _drag(index:int,from:Vector2,delta:Vector2)->void:
	send_pointer(from,true,index)
	await settle(1)
	for step in 8:
		var motion:=InputEventScreenDrag.new()
		motion.index=index
		motion.relative=delta/8.
		motion.position=from+motion.relative*(step+1)
		root.push_input(motion,true)
	send_pointer(from+delta,false,index)

func _long_shot(pair:bool)->bool:
	var size:=root.get_visible_rect().size
	var anchor:=size*Vector2(.38,.36)
	var start:=size*Vector2(.68,.36)
	var home:Vector2=sim.actor().p
	var angle:float=game.yaw
	send_pointer(anchor,true,5)
	await _drag(6,start,Vector2(-size.x*.18,0.))
	send_pointer(anchor,false,5)
	await stage_view()
	check(game.distance>13. and is_equal_approx(game.yaw,angle),"双指拉到远景且不转镜",game.distance)
	await _drag(5,start,Vector2(-216.,0.))
	await stage_view()
	var reach:float=game.camera.position.distance_to(sim.at(sim.selected))
	print("ORBIT yaw=",game.yaw," distance=",game.distance," eye_to_actor=",reach)
	check(absf(game.yaw-angle)>1.3 and reach>10. and sim.actor().p==home and sim.actor().tasks.is_empty(),"远景拖镜不误走",[reach,game.yaw])
	if pair:
		var rear:Node3D=game.art.models[1].parts.head
		var face:=rear.to_global(Vector3(0.,-6.,0.))
		var pixel:Vector2=game.camera.unproject_position(face)
		var hit:Dictionary=game.contact.pick(game,pixel)
		var distance:float=game.camera.position.distance_to(face)
		print("REAR Bobo face=",pixel," range=",distance," nearest=",hit.get("id",-1))
		check(sim.team(0)==[0,1] and game.art.models[1].is_visible_in_tree() and game.camera.is_position_in_frustum(face) and
			(distance>16. or hit.get("id",-1)==0),"同行者仍在视锥内但超距或被前排挡住")
	if not await _capture("far-pair" if pair else "far-solo",[0]):return false
	send_pointer(anchor,true,5)
	await _drag(6,start-Vector2(size.x*.18,0.),Vector2(size.x*.18,0.))
	send_pointer(anchor,false,5)
	await _drag(5,start-Vector2(216.,0.),Vector2(216.,0.))
	await stage_view()
	check(is_equal_approx(game.yaw,angle) and sim.actor().tasks.is_empty(),"拖回原朝向",game.yaw)
	if pair:check(game.photo_subjects()==3 and game.snow_subjects()==3,"回到原角度两位重新入镜")
	return check(game.distance<7. and sim.actor().p==home and game.contact.fingers.is_empty(),"双指收回远景并释放触点",game.distance)

func _invite()->bool:
	var pair:=[1,4]
	await _fixture(pair,false)
	if not await _walk(WINDOW,pair,true):return false
	var night=sim.days.night
	if not check(night.playing() and not game.arcade.active,"赴约进入双人镜头"):return false
	await shot("preview-window-invite")
	if not await _capture("window-invite",pair):return false
	if not await _press(ui.touch.first,"回应邀约"):return false
	check(night.answer and night.counts[6]==0,"触屏回应未提前发纪念品")
	for step in 90:
		game.tick(.1)
		sim.update(.1,Vector2.ZERO,game.state.walk)
		if not night.playing():break
	await stage_view()
	return check(night.active<0 and night.counts[6]==1,"观景窗演完结算一次")

func _album()->bool:
	var d=sim.days
	var photos:Array=d.photos.duplicate(true)
	var pages:Dictionary=d.diary.save()
	var events:Array=d.bonds.events.duplicate(true)
	if not check(sim.save_at(SLOT) and sim.read_at(SLOT),"整档存取"):return false
	game.resume_loaded()
	await stage_view()
	d=sim.days
	check(d.photos==photos and d.diary.save()==pages and d.bonds.events==events and d.stamps==0 and d.night.counts[6]==1,"重读原编号、日记、回忆及邀约")
	check(d.snow_collection()==cards and cards.size()==(4 if rendered else 0),"完整雪景收藏重读",cards)
	if not await _journal("相册","留影"):return false
	var thumb:=ui.content.find_child("PhotoThumbButton",true,false) as Button
	if not rendered:
		return check(thumb==null and d.photos.is_empty() and not ui.album_view_open(),"拒拍后手帐无伪缩略图")
	if not await tap(thumb,"相册原片"):return false
	var viewer=ui.album_viewer
	for i in photos.size():
		var pic:Dictionary=photos[i]
		var path:String=game.photo_path(pic.id)
		if not check(ui.album_view_open() and ui.photo_ix==i and viewer.current_index()==i and viewer.picture.texture!=null,"相册逐页原片 "+str(i)):return false
		check(viewer.caption_label.text==pic.label and viewer.counter_label.text=="第 %d / %d 张"%[i+1,photos.size()],"标题和页码 "+str(i))
		var footer:String=viewer.footer_label.text
		check((d.SNOW_CARDS[pic.snow] in footer) if pic.has("snow") else ("雪景" not in footer),"本页雪卡 "+str(i),footer)
		check(FileAccess.get_sha256(path)==originals.get(pic.id,"") and viewer.picture.texture==ui.AlbumView.cached_photo_texture(path),"重读原件与当前纹理一致 "+pic.id)
		if i==0:await shot("album-front")
		if not await _press(viewer.next_btn,"下一张"):return false
	check(viewer.current_index()==0,"末张回到首张")
	if not await _press(viewer.prev_btn,"上一张"):return false
	check(viewer.current_index()==photos.size()-1,"反翻至末张")
	if not await _press(viewer.back_btn,"返回手帐"):return false
	check(not ui.album_view_open() and ui.photo_ix==photos.size()-1,"返回保留选图")
	if not await tap_exact("下一张"):return false
	return check(ui.photo_ix==0 and d.photos==photos and d.bonds.events==events and d.diary.save()==pages,"缩略图翻回首张且重看不重复结算")

func _verify()->bool:
	if not await start_home():return false
	if not check(sim.days.photos.is_empty() and sim.days.stamps==0,"空白隔离档"):return false
	for group in [GROUPS[0],GROUPS[3]]:
		await _fixture(group,false)
		if not await _walk(BOOTH,group):return false
		if not await _station(BOOTH,group,"booth-pair" if group.size()==2 else "booth-all",0):return false
	if not await _walk(WINDOW,GROUPS[3]):return false
	if not await _station(WINDOW,GROUPS[3],"window-empty",3):return false
	if not await _invite():return false
	for i in 4:
		await _fixture(SHORT[i],true)
		if not await _walk(GARDEN,SHORT[i]):return false
		if not await _station(GARDEN,SHORT[i],"short-"+str(i),i):return false
		if i==0 and not await _long_shot(false):return false
		await _fixture(GROUPS[i],true)
		if not await _walk(GARDEN,GROUPS[i]):return false
		if not await _station(GARDEN,GROUPS[i],"card-"+str(i),i,i):return false
		if i==0 and not await _long_shot(true):return false
	return await _album()

func run()->void:
	check(await _verify(),"完整走完机台与四种雪景")
	await end_home()
	check(walks==12 and attempts==18 and negatives==10 and originals.size()==(18 if rendered else 0),"路线与成片数量",[walks,attempts,negatives,originals.size()])
	print("PHOTO_GROUPS ",checks," checks, ",failed," failures, ",walks," walks, ",attempts," shutters, ",negatives," non-card, ",originals.size()," PNG, ",taps," taps, ",swipes," swipes")
	quit(int(failed>0))
