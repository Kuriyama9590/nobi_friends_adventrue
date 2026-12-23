extends SceneTree

## 立体样角步态。检查左右脚镜像半步、支撑脚贴地、脚掌间距和 V 切背面/正面视角，再核对尾球固定 0.84。
const Studio=preload("res://nobi_study/studio.gd")
const CYCLE:=.8
const FRAMES:=48
const TOL:=.05
var studio:=Studio.new()
var mirror:=Basis(Vector3.LEFT,Vector3.UP,Vector3.BACK)
var checks:=0
var failed:=0

func _initialize() -> void: run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error(message)

func same(a:Transform3D,b:Transform3D) -> bool:
	if a.origin.distance_to(b.origin)>=TOL: return false
	for i in 3:
		if a.basis[i].distance_to(b.basis[i])>=TOL: return false
	return true

## 当前版本先在待机时量出地面、脚距和脚掌尺寸，再采一个步态周期。
func stride() -> Dictionary:
	var feet:Array=[studio.rabbit.parts.left_foot,studio.rabbit.parts.right_foot]
	var tail:Node3D=studio.rabbit.parts.tail
	var ball:=tail.get_child(0) as MeshInstance3D
	studio.motion="idle"
	studio.present()
	var rest:Array=[feet[0].position,feet[1].position]
	var spread:float=rest[1].x  # 半间距
	check(absf(rest[0].x+spread)<TOL and spread>0.,"待机两脚应左右对称")
	var radii:Vector3=feet[1].get_child(0).mesh.get_aabb().size*.5
	# 尾球缩放固定 0.84，尾巴低于身体关节 10；离地按包围盒最低角量，地面取待机时的脚底。
	var drop:=-10.
	studio.motion="walk"
	var frames:Array=[]
	var gap:=INF
	var clear:=INF
	var swing:=Vector2.ZERO
	for i in FRAMES:
		studio.clock=CYCLE*i/FRAMES
		studio.present()
		frames.append([feet[0].transform,feet[1].transform])
		var support:=false
		for side in 2:
			var at:Vector3=feet[side].position
			var lift:float=at.y-rest[side].y
			check(absf(absf(at.x)-spread)<TOL and lift>=-TOL,"第 %d 帧脚掌偏离站位或陷入地面"%i)
			support=support or absf(lift)<=TOL
			swing=swing.max(Vector2(lift,absf(at.z-rest[side].z)))
		check(support,"第 %d 帧没有支撑脚贴地"%i)
		# 脚掌按椭球近似。另一只脚心进入本脚两倍单位球即相交。
		gap=minf(gap,((feet[0].transform.affine_inverse()*feet[1].transform).origin/radii).length())
		check((tail.scale*ball.scale).distance_to(Vector3.ONE*.84)<.001,"第 %d 帧尾球缩放应为 0.84"%i)
		check(absf(tail.position.y-studio.rabbit.parts.body.position.y-drop)<TOL,"第 %d 帧尾巴相对身体高度应为 %d"%[i,drop])
		clear=minf(clear,tail.position.y-Vector3(absf(tail.basis.x.y),absf(tail.basis.y.y),absf(tail.basis.z.y)).dot(ball.mesh.get_aabb().size*.5*tail.scale*ball.scale)-rest[0].y+radii.y)
	check(swing.x>1. and swing.y>1.,"步态没有抬脚或前后迈步")
	check(gap>=2.,"步态中两脚掌相交")
	check(clear>TOL,"步态中尾巴触地")
	for i in FRAMES:
		# 左脚应与半步后的右脚关于中轴镜像。
		var mate:Transform3D=frames[(i+FRAMES/2)%FRAMES][1]
		check(same(frames[i][0],Transform3D(mirror*mate.basis*mirror,mirror*mate.origin)),"第 %d 帧左右脚不镜像半步"%i)
	return {"spread":spread,"gap":gap,"clear":clear,"frames":frames}

func press_v() -> void:
	var event:=InputEventKey.new()
	event.keycode=KEY_V
	event.pressed=true
	studio._unhandled_input(event)

## 视角切换不得影响步态：脚距与三轴脚位应逐帧一致。
func compare_strides(a:Dictionary,b:Dictionary,label:String) -> void:
	check(absf(a.spread-b.spread)<TOL,"%s脚距应一致"%label)
	for i in FRAMES:
		for side in 2:
			var p:Vector3=a.frames[i][side].origin
			var q:Vector3=b.frames[i][side].origin
			check(p.distance_to(q)<TOL,"%s第 %d 帧脚掌 %d 的位置改变"%[label,i,side])

func run() -> void:
	root.add_child(studio)
	studio.set_process(false)
	var front:=stride()
	press_v()
	check(absf(studio.yaw-PI)<.001,"V 应回到背面视角（PI），实际 %.4f"%studio.yaw)
	var back:=stride()
	press_v()
	check(absf(studio.yaw)<.001,"再按 V 应回到正面视角（0），实际 %.4f"%studio.yaw)
	var again:=stride()
	compare_strides(front,back,"切背面后")
	compare_strides(back,again,"切回正面后")
	print("Nobi stride: 正面/背面脚距 %.3f/%.3f（两脚心间距），最小脚掌间距 %.2f 倍脚掌半径（无量纲），尾球最低点离地最小 %.1f 原画像素，%d checks，%d failed"%[front.spread*2.,back.spread*2.,minf(minf(front.gap,back.gap),again.gap),minf(minf(front.clear,back.clear),again.clear),checks,failed])  # 间距为 spread*2，gap 以脚掌半径为单位
	quit(1 if failed else 0)
