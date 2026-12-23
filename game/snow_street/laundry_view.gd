extends RefCounted
## 只有选中了实物才切近景。点空地、转镜头或离开机门，马上交还原来的步行画面。
const Shops=preload("res://snow_street/shop_plan.gd")
const Wash=preload("res://snow_street/laundry.gd")
const CYCLES:=["idle","wash","wet","dry","ready"]
var focus:=-1
var until:=-1.
var amount:=0.
var turn:=0.
var reach:=0.
var actor:=-1

static func front(i:int)->Vector2:
	return Vector2.DOWN if i<5 else Vector2.LEFT

static func point(i:int)->Vector2:
	return Shops.WASHERS[i]+front(i)*1.06

static func hint(sim,touch:=false)->String:
	if sim.actor().zone!=Shops.LAUNDRY:return ""
	var suggested:String=Wash.hint(sim,touch)
	return suggested if suggested!="" else ("洗涤用品" if touch else "看洗涤用品")

static func walk_text(sim)->String:
	return "去洗围巾" if Wash.slot(sim)<0 else "回到%d号机"%(Wash.slot(sim)+1)

static func approach(sim,target:=-1,append:=false)->void:
	if sim.actor().zone!=Shops.LAUNDRY:return
	if target<0:
		target=Wash.slot(sim)
		if target<0:target=0
	if target>=Shops.WASHERS.size():return
	sim.order(Shops.LAUNDRY,point(target),"去%d号机前"%(target+1),append)

func use(g)->bool:
	var sim=g.sim
	var slot:int=Wash.near(sim)
	if slot<0:return false
	var before:String=Wash.phase(sim)
	if Wash.slot(sim)>=0 and Wash.slot(sim)!=slot:
		approach(sim)
		return true
	if not Wash.use(sim):return false
	if before==Wash.phase(sim):return true
	sim.actor().face=PI if slot<5 else PI*.5
	actor=sim.selected
	focus=slot
	turn=g.yaw
	reach=g.distance
	until=sim.time+(1.49 if before=="ready" else 3.45)
	return true

func tap(g,screen:Vector2,queue:bool)->bool:
	var cam:Camera3D=g.camera
	var ray:=cam.project_ray_normal(screen)
	var eye:=cam.project_ray_origin(screen)
	var closest:=-1
	var depth:=INF
	for i in Shops.WASHERS.size():
		var v:=front(i)
		var n:=Vector3(v.x,0.,v.y)
		if ray.dot(n)>-.135:continue
		var p:Vector2=Shops.WASHERS[i]
		var d:float=(Vector3(p.x,0.,p.y)-eye).dot(n)/ray.dot(n)
		if d<=0. or d>=depth:continue
		var at:=eye+ray*d
		var side:=absf(at.x-p.x) if i<5 else absf(at.z-p.y)
		if side>.523 or at.y<.148 or at.y>(2.56 if i<5 else 1.376):continue
		closest=i
		depth=d
	if closest<0:return false
	if not queue and Wash.near(g.sim)==closest:return use(g)
	approach(g.sim,closest,queue)
	return true

func shot(g,dt:float,center:Vector3,eye:Vector3,allow:bool)->PackedVector3Array:
	var sim=g.sim
	if sim.actor().zone!=Shops.LAUNDRY:
		amount=0.
		focus=-1
		return [center,eye]
	var phase:=CYCLES.find(Wash.phase(sim))
	var near_id:int=Wash.near(sim)
	var seconds:float=Wash.elapsed(sim)
	if g.ui.motion_off:seconds=.64
	g.surface.set_shader_parameter("wash_cycle",Vector4(Wash.slot(sim)+1,phase,seconds,near_id+1))
	if focus<0:return [center,eye]
	if sim.time>=until or not allow or actor!=sim.selected or near_id!=focus or sim.actor().moving or absf(turn-g.yaw)>.008 or absf(g.distance-reach)>.01:
		until=-1.
	var live:bool=until>sim.time and allow and not g.ui.motion_off
	amount=move_toward(amount,1. if live else 0.,dt*3.05) if allow else 0.
	if not live and amount==0.:
		focus=-1
		return [center,eye]
	var d:=smoothstep(.0,1.,amount)
	var m:Vector2=Shops.WASHERS[focus]
	var side:=1. if focus!=4 else -1.
	var face:=front(focus)
	var forward:=Vector3(face.x,0.,face.y)
	var tangent:=Vector3(face.y,0.,-face.x)*side
	var aim:=Vector3(m.x,1.19 if focus<5 else .866,m.y)+forward*.49
	var lens:=aim+forward*2.84+tangent*2.34+Vector3.UP*1.35
	return [center.lerp(aim,d),eye.lerp(lens,d)]

func reset()->void:
	focus=-1
	actor=-1
	until=-1.
	amount=0.
