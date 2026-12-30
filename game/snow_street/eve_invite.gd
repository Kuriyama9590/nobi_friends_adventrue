extends RefCounted
## 平安夜的邀请只贴在玩家身边的一件小物上。纸签本身不消费鼠标或触摸事件。
const Pin=preload("res://snow_street/eve_pin.gd")
const Choices=preload("res://snow_street/companion_choices.gd")
# 对应沙发盖毯、餐盘、脚凳上的绘本、树枝与壁炉袜。坐标随烘焙家具，保留原来的地点快捷键。
const OBJECT:={
	"scarf":Vector3(2.10,1.39,5.54),"star":Vector3(7.72,1.11,6.46),
	"book":Vector3(3.794,1.23,7.179),"photo":Vector3(10.03,1.94,2.64),
	"midnight":Vector3(10.70,2.03,7.39)
}
const TEXT:={"scarf":"分围巾","star":"分饼干","book":"一起看书","photo":"拍张合影","midnight":"等到零点"}
var pin:=Pin.new()
var screen:=Rect2()
var target:=Vector2.ZERO
var reach:=0.
var shown:=""
var pressed:=""

func install(ui:CanvasLayer)->void:
	pin.hide()
	ui.add_child(pin)

func available(game)->bool:
	var sim=game.sim
	if sim.days.tale.key==sim.days.tale.DAILY:return false
	if sim.actor().zone!=1 or not game.ui.visible or game.ui.page!="" or game.ui.expanded:return false
	if game.art.moments.petting or game.contact.rubbing:return false
	if game.eve.active or game.snapping or game.confirming_save() or game.arcade.active or game.workshop.active:return false
	if sim.story>0. or sim.meeting or sim.days.night.playing() or (sim.days.using!="" and sim.time<sim.days.until):return false
	return Choices.free_to_play(sim.actor())

func nearby(game)->String:
	if not available(game):return ""
	if game.eve.holiday.can_join(game):return "midnight"
	var pos:Vector2=game.sim.actor().p
	var place:String=game.near_name
	if game.eve.HERE.has(place):
		var at:Array=game.sim.Plan.PLACES[place]
		if pos.distance_to(Vector2(at[1],at[2]))<1.38:return game.eve.HERE[place]
	# 灯旁的袜子也在吸附半径内。已经贴近可开关的灯时，优先让玩家开灯。
	if game.arcade.near_lamp():return ""
	var pick:=""
	var best:=2.12
	for id in OBJECT:
		var obj:Vector3=OBJECT[id]
		var d:=pos.distance_to(Vector2(obj.x,obj.z))
		if d<best:
			best=d
			pick=id
	return pick

func unobstructed(game,id:String)->bool:
	var cam:Camera3D=game.camera
	var world:Vector3=OBJECT[id]
	if id=="midnight" and game.eve.holiday.can_join(game):
		world=(game.sim.at(0)+game.sim.at(1))*.5+Vector3.UP*1.52
	if not cam.is_position_in_frustum(world):return false
	target=cam.unproject_position(world)
	var arm:=cam.project_ray_origin(target)-world
	if game.boom.available(game.boom.grids.home1,world,arm)+.18<arm.length():return false
	var ui=game.ui
	var size:=Vector2(184,64) if ui.phone else Vector2(156,50)
	var view:=cam.get_viewport().get_visible_rect()
	screen=Rect2((target-Vector2(size.x*.5,size.y+5.)).round(),size)
	if not view.grow(-8.).encloses(screen):return false
	var local:=Rect2(screen.position-ui.offset,size)
	for ctrl in [ui.compact,ui.invite_button,ui.prompt,ui.speaker,ui.bottom,ui.badge,ui.notice_label]:
		if ctrl.is_visible_in_tree() and ctrl.get_global_rect().grow(6.).intersects(local):return false
	if ui.phone and ui.touch.actions.is_visible_in_tree() and ui.touch.actions.get_global_rect().grow(6.).intersects(local):return false
	# 盖在头顶的纸签会与摸耳朵的手势打架。遮住了就保留底部互动提示。
	for p in [screen.get_center(),target]:
		if not game.contact.pick(game,p).is_empty():return false
	reach=clampf(target.distance_to(cam.unproject_position(world+cam.global_basis.x*.28)),26.,58.)
	pin.size=size
	pin.position=local.position
	return true

func refresh(game,id:String)->void:
	if id.is_empty() or game.navigating or game.orbit_left or game.dragged or not unobstructed(game,id):
		if pin.visible:pin.hide()
		shown=""
		return
	shown=id
	pin.style(TEXT[id],game.sim.days.eve.last(id)!="",game.ui.phone,game.ui.motion_off)
	pin.show()

func hit(point:Vector2)->bool:
	return shown!="" and pin.is_visible_in_tree() and (screen.has_point(point) or point.distance_to(target)<=reach)

func begin(game,point:Vector2)->void:
	pressed=shown if not game.queued and game.contact.target.is_empty() and hit(point) else ""

func finish(game,point:Vector2)->bool:
	var id:=pressed
	pressed=""
	if id=="" or game.queued or game.dragged or game.contact.multiple:return false
	if game.press_point.distance_to(point)>(16. if game.touch_drag else game.CLICK_RADIUS):return false
	if id==shown and hit(point) and id==nearby(game):game.eve.start(id)
	# 按住时提示消失，也不能把这一下转成走向地面的指令。
	return true
