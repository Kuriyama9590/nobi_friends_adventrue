extends SceneTree
## 只测生活场景的取景和冲印账本。无头模式不执行截图，也不把测试编号当成 PNG。
const Album=preload("res://snow_street/album_view.gd")
const SLOT:="user://snow_photo_presence.cfg"
const PLACES:=["圣诞树","听雪亭","雪灯桥","游戏室","灯笼广场","温泉","静雪花园","客厅"]
var game
var sim
var checks:=0
var failures:=0
var serial:=10000

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var folder:=OS.get_environment("APPDATA").replace("\\","/").simplify_path().to_lower()+"/"
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in OS.get_cmdline_user_args() or not folder.begins_with(base) or not user.begins_with(folder):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",what)

func stand(place:String,who:Array)->void:
	sim.choose_preset(0)
	sim.select(who[0])
	var point:Array=sim.Plan.PLACES[place]
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.auto=false
		a.zone=point[0] if i in who else (1 if point[0]!=1 else 2)
		a.p=Vector2(point[1],point[2])+Vector2.RIGHT*who.find(i)*1.12 if i in who else Vector2(5,5)
	game.yaw=0.
	game._update_view()

func record_photo(label:String,mask:int)->Dictionary:
	serial+=1
	var days=sim.days
	var card:int=days.earned_card(sim.minutes,mask if game.snow.visible else 0)
	days.add_print(str(serial),label,Album.photo_hit(sim,mask),card)
	days.diary.add_photo(sim,str(serial),mask)
	days.bonds.photo(sim,str(serial),mask)
	return days.photos.front()

func trail()->void:
	var places:={}
	var subjects:={}
	for step in 40:
		var i:=step%5
		var place:String=PLACES[step%8]
		stand(place,[i])
		var title:String=sim.HEROES[i]+"  ·  "+place
		check(sim.days.postcard(sim)==title and sim.days.in_frame(sim),title+" 轮次和站位")
		if place=="温泉":
			# 原互动点紧贴矮篱。向池心转时原片只剩帽子或完全空镜，向长凳转才能看见本人。
			var blocked:int=game.photo_subjects()
			check(blocked==0 and not Album.photo_hit(sim,blocked),title+" 正面遮挡")
			game.yaw=1.
			game._update_view()
			blocked=game.photo_subjects()
			check(blocked==0 and not Album.photo_hit(sim,blocked),title+" 不能透过池边矮篱")
			game.yaw=-1.57
			game._update_view()
			check(game.photo_subjects()==1<<i,title+" 原站位转到空地一侧")
		if place in sim.days.PHOTO_SPOTS:
			sim.actor().p=sim.days.PHOTO_SPOTS[place]
			game.yaw=0.
			game._update_view()
			check(sim.nav.allows(sim.actor().zone,sim.actor().p) and sim.days.in_frame(sim),title+" 手帐落脚点")
		var mask:int=game.photo_subjects()
		check(mask==1<<i and Album.photo_hit(sim,mask),title+" 跟随镜头 "+str(mask))
		check(not Album.photo_hit(sim,31^(1<<i)),title+" 画面里只有其他伙伴")
		game.art.models[i].hide()
		var empty:int=game.photo_subjects()
		check(empty==0 and not Album.photo_hit(sim,empty),title+" 站位正确但空镜")
		game.art.models[i].show()
		if place=="静雪花园":
			var mate:=(i+1)%5
			stand(place,[i,mate])
			game.arcade.enter(place)
			game.art.models[i].hide()
			var alone:int=game.photo_subjects()
			check(alone==(1<<mate) and not Album.photo_hit(sim,alone),title+" 仅伙伴入镜")
			game.art.models[i].show()
			mask=game.photo_subjects()
			check(game.arcade.active and mask==((1<<i)|(1<<mate)) and Album.photo_hit(sim,mask),title+" 双人摆拍命中目标")
		sim.days.tracking=true
		var pic:=record_photo(title,mask)
		check(pic.label=="★  "+title and sim.days.stamps==step+1 and not sim.days.tracking,title+" 冲印")
		check(not Album.photo_hit(sim,mask),title+" 原地重拍不重复记星")
		if pic.label.begins_with("★"):
			places[place]=int(places.get(place,0))+1
			subjects[title]=true
		print("TRAIL ",step+1," ",title," zone=",sim.actor().zone," p=",sim.actor().p," eye=",game.camera.position," mask=",mask," id=",pic.id," stamps=",sim.days.stamps)
		if place=="静雪花园":game.arcade.leave()
	check(subjects.size()==40 and places.size()==8,"40 组互异")
	for place in PLACES:check(places.get(place,0)==5,place+" 五位各一次")
	print("PLACES ",places)

func stations()->void:
	var expected:={"观景窗":0,"静雪花园":31,"合影亭":31,"街角歇脚处":31,"抓娃娃":0,"兑换台":0,"双鼓舞台":31,"练习鼓":31,"选曲台":31,"气垫球":3}
	for place in expected:
		stand(place,[0,1,2,3,4])
		game.arcade.enter(place)
		check(game.arcade.active and game.arcade.station==place,place+" 机位")
		var mask:int=game.photo_subjects()
		check(mask==expected[place],place+" 摆拍 "+str(mask))
		var before:int=sim.days.bonds.events.size()
		var pic:=record_photo(place,mask)
		check(not pic.label.begins_with("★") and sim.days.stamps==40,place+" 不是本轮目标")
		if mask==0:
			check(not pic.has("snow") and before==sim.days.bonds.events.size(),place+" 空镜照常入册但无雪卡和合照回忆")
		else:
			check(sim.days.bonds.events.back().photo==pic.id,place+" 合照关联")
		print("STATION ",place," mask=",mask," id=",pic.id," snow=",pic.get("snow",-1))
		game.arcade.leave()
	stand("气垫球",[0])
	game.arcade.enter("气垫球")
	check(game.photo_subjects()==1,"借来的对手不会变成同行伙伴")
	game.arcade.leave()

func invitations()->void:
	var night=sim.days.night
	for index in [6,2,8]:
		night.cursor=index
		var pair:Array=night.pair()
		var place:String=night.card()[2]
		stand(place,pair)
		check(night.join(sim),place+" 接受邀约")
		for tick in 180:
			sim.update(.1,Vector2.ZERO,false)
			if night.playing():break
		check(night.playing(),place+" 双人到场")
		game._update_view()
		var mask:int=game.photo_subjects()
		check(mask==((1<<pair[0])|(1<<pair[1])),place+" 邀约同框 "+str(mask))
		var pic:=record_photo(place,mask)
		var event:Dictionary=sim.days.bonds.events.back()
		check(event.photo==pic.id and event.who==pair,place+" 双人合影")
		check(not sim.days.bonds.photo(sim,pic.id,mask),place+" 同一编号不重复记忆")
		check(night.counts[index]==0,place+" 拍照不提前结算邀约")
		night.respond(sim)
		for tick in 90:
			sim.update(.1,Vector2.ZERO,false)
			if not night.playing():break
		check(night.counts[index]==1,place+" 演完才收回忆")
		print("INVITE ",place," who=",pair," mask=",mask," id=",pic.id," visits=",night.counts[index])

func put_face(i:int,at:Vector3)->void:
	var m:Node3D=game.art.models[i]
	m.global_position+=at-m.parts.head.to_global(Vector3(0,-6,0))

func boundaries()->void:
	# 只移动既有角色和相机。把边界样本移到净空处，保留圣诞树的任务站位。
	stand("圣诞树",[0,1])
	var camera:Camera3D=game.camera
	var eye:=Vector3(0,30,0)
	camera.global_transform=Transform3D(Basis.IDENTITY,eye)
	var viewport:=camera.get_viewport().get_visible_rect()
	var center:=viewport.get_center()
	game.art.models[1].hide()
	for distance in [15.99,16.,16.01,-3.]:
		put_face(0,eye+Vector3.FORWARD*distance)
		var mask:int=game.photo_subjects()
		check(mask==(1 if distance>0. and distance<=16. else 0),"距离 "+str(distance)+" 得到 "+str(mask))
		print("RANGE ",distance," mask=",mask)
	for axis in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		for inside in [true,false]:
			var edge:Vector2=center+axis*viewport.size*.5+axis*(-1. if inside else 1.)
			put_face(0,camera.project_position(edge,4.))
			var mask:int=game.photo_subjects()
			check(mask==int(inside) and Album.photo_hit(sim,mask)==inside,"脸中心距边缘一像素 "+str(edge))
			print("EDGE ",edge," mask=",mask)
	put_face(0,eye+Vector3.FORWARD*5.)
	put_face(1,eye+Vector3.FORWARD*3.)
	game.art.models[1].show()
	for projection in [Camera3D.PROJECTION_PERSPECTIVE,Camera3D.PROJECTION_ORTHOGONAL]:
		camera.projection=projection
		var mask:int=game.photo_subjects()
		check(mask==2 and not Album.photo_hit(sim,mask),"前排挡住目标 "+str(projection))
		print("OCCLUDED projection=",projection," mask=",mask)
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	game.art.models[1].hide()
	game.ui.page="衣橱"
	check(game.photo_subjects()==0,"衣橱不算主题照")
	game.ui.page=""
	game.art.hide()
	check(game.photo_subjects()==0,"父节点隐藏")
	game.art.show()
	sim.people[1].zone=2
	game.art.models[1].show()
	check(game.photo_subjects()==1,"不同楼层不混入")
	sim.actor().stair=0.
	check(not Album.photo_hit(sim,1),"楼梯上不能得星")
	sim.actor().stair=-1.
	sim.actor().p+=Vector2.RIGHT*2.61
	check(not Album.photo_hit(sim,1),"拍到本人但超出地点范围")
	stand("圣诞树",[0])
	camera.look_at(camera.position+camera.global_basis.z)
	var empty:int=game.photo_subjects()
	sim.days.tracking=true
	var pic:=record_photo("空镜",empty)
	check(empty==0 and pic.label=="空镜" and sim.days.tracking and sim.days.stamps==40,"背对目标留风景，保留追踪")
	sim.days.tracking=false

func snow_cards()->void:
	var groups:=[[0,1],[0,2,3],[2,4],[0,1,2,3,4]]
	for card in 4:
		sim.minutes=[1087.,1102.,1147.,1162.][card]
		stand("静雪花园",groups[card])
		game.arcade.enter("静雪花园")
		var mask:int=game.photo_subjects()
		check(mask==[3,13,20,31][card],"雪卡同框 "+str(card))
		var pic:=record_photo("雪景",mask)
		check(pic.get("snow",-1)==card,"雪卡时段 "+str(card))
		var repeat:=record_photo("重拍",mask)
		check(repeat.id!=pic.id and repeat.get("snow",-1)==card and sim.days.stamps==40,"重拍独立入册")
		game.art.models[groups[card].back()].hide()
		var fewer:int=game.photo_subjects()
		check(sim.days.earned_card(sim.minutes,fewer)==-1,"少一位不记雪卡 "+str(card))
		print("SNOW ",card," mask=",mask," missing=",fewer," ids=",[pic.id,repeat.id])
		game.arcade.leave()
	check(sim.days.snow_collection().size()==4,"重复拍摄仍为四种雪景")

func reload_album()->void:
	var days=sim.days
	var photos:Array=days.photos.duplicate(true)
	var events:Array=days.bonds.events.duplicate(true)
	var visits:Array=days.night.counts.duplicate()
	check(sim.save_at(SLOT),"隔离存档")
	for n in 3:
		check(sim.read_at(SLOT),"读档 "+str(n))
		check(sim.days.photos==photos and sim.days.stamps==40,"原编号、顺序、星标和雪卡")
		check(sim.days.bonds.events==events and sim.days.night.counts==visits,"重读不重复合照或邀约")
		check(sim.days.postcard(sim)=="Nobi  ·  圣诞树","40 组后继续原轮转")
		check(sim.days.snow_collection().size()==4,"重读四种雪景")
		var last:Dictionary=sim.days.bonds.events.back()
		check(not sim.days.bonds.photo(sim,last.photo,31),"重读后同一编号不重记")
	var legacy:Dictionary=sim.days.save()
	legacy.erase("stamps")
	legacy.erase("tracking")
	var old=sim.Days.new()
	check(old.restore(legacy) and old.stamps==0 and not old.tracking and old.photos==photos,"旧版无星标字段仍能回读")
	print("RELOAD photos=",photos.size()," stamps=",sim.days.stamps," events=",events.size()," visits=",visits)

func run()->void:
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.user_save=SLOT
	game.ui.motion_off=true
	sim=game.sim
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.date=25
	sim.minutes=760.
	trail()
	boundaries()
	stations()
	invitations()
	snow_cards()
	reload_album()
	print("PHOTO_PRESENCE ",checks," checks ",failures," failures")
	quit(int(failures>0))
