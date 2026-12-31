extends "res://tests/snow_film_walk.gd"
## 保留 115 次点按、三段实走和所有原有断言。补测靠枕轮廓、原座与散场信号。
var closes:=0
var opened:=0
var nap_pose:Transform3D
var pillow_views:=0

func _prepare()->bool:
	if not await super._prepare():return false
	film.closed.connect(func():closes+=1)
	return true

func _open(spot:String)->bool:
	if not await super._open(spot):return false
	if spot==Film.PAGE:
		opened+=1
		check(closes==opened-1,"上一场只关闭一次")
	return true

func _cleared(tag:String)->bool:
	if not super._cleared(tag):return false
	var expected:=opened-int(film.step!=Film.Step.CLOSED)
	return check(game.lounge.film_menu.pillow==null and game.get_node_or_null("Rooms/Lounge/FilmPillow")==null
		and closes==expected,tag+" 靠枕撤走，电视仍打开时不归还，离场只归还一次",[opened,closes])

func _care(stage:int,capture:=false,tucked:=false)->bool:
	if not await super._care(stage,capture,tucked):return false
	var menu=game.lounge.film_menu
	var pillow:Node3D=menu.pillow
	var mate:Node3D=game.art.models[film.viewers[1]]
	var lead:Node3D=game.art.models[film.viewers[0]]
	var side:=signf(mate.position.x-lead.position.x)
	var cam:Camera3D=game.camera
	var area:=root.get_visible_rect()
	area.end.x=canvas_rect(ui.panel).position.x
	if not check(is_instance_valid(pillow) and pillow.is_visible_in_tree() and pillow.get_child_count()==11,
			"完整软枕在场"):return false
	var bounds:=Rect2(cam.unproject_position(pillow.global_position),Vector2.ZERO)
	var face:MeshInstance3D=pillow.get_node("Part03")
	for part:MeshInstance3D in pillow.get_children():
		for vertex in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			bounds=bounds.expand(cam.unproject_position(part.to_global(vertex)))
	var origin:=face.to_global(Vector3(0,0,.5))
	var hit:Dictionary=game.contact.pick(game,cam.unproject_position(origin))
	var arm:=cam.project_ray_origin(cam.unproject_position(origin))-origin
	var ink:Color=face.material_override.albedo_color
	print("PILLOW state=",stage," tucked=",tucked," pos=",pillow.global_position," bounds=",bounds," hit=",hit," ink=",ink)
	if not check(area.grow(-4.).encloses(bounds) and bounds.size.y>area.size.y*.10 and bounds.size.x>area.size.y*.15
			and bounds.size.y>bounds.size.x*.5 and ink.r>.9 and ink.g>.9 and ink.b>.85,"白枕边缘、厚度及留白",bounds):return false
	if not check((pillow.global_position.x-mate.global_position.x)*side>.2 and hit.get("depth",INF)>=arm.length()
			and game.boom.available(game.boom.grids.home1,origin,arm)>=arm.length()-.01,"外侧枕面无遮挡",hit):return false
	if stage==Film.Step.NAP:nap_pose=pillow.global_transform
	else:check(nap_pose.is_equal_approx(pillow.global_transform),"盖腿和醒来时软枕保持原位")
	pillow_views+=1
	return true

func _exercise()->bool:
	if not await super._exercise():return false
	print("FILM_OWNERSHIP opened=",opened," closed=",closes," pillow_views=",pillow_views)
	return check(opened==closes and pillow_views>=3,"所有入口各自归还，覆盖三态")
