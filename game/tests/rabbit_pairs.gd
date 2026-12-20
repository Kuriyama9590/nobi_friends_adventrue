extends SceneTree

## 兔兔双人互动 pair_action 无头回归。不渲染图形、不打开窗口、不发声、不读写任何存档或文件。
## 契约：friends.tscn 根节点 pair_index 默认 -1、pair_a=0、pair_b=1（Nobi/Bobo/Bibi 三只小兔），
## pair_action(0..3) 启动 贴贴/拥抱/举高高/叠高高，cycle_pair() 在六种先后顺序间轮换，leave_pair() 恢复。
## 覆盖：越界输入、动作与搭档切换、底栏按钮与按键接线、空格暂停与进度条、拖拽旋转、
## 进出恢复（转台、缩放、俯仰、自转、暂停、时钟、版本标记、对照/小屋、衣橱原搭配、全员/单人）、
## 六种顺序有限循环、互动临时原造型、旧单人动作与衣橱组合不受影响。
## 头身连接（用户反馈重点）：三只小兔在全部六种顺序×四种动作×多相位下，
## 头心与身体的水平距离、垂直高度差须贴近各自待机基准，头身关节水平距不得超限。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/rabbit_pairs.gd
## 前置：主实现 res://nobi_study/friends.gd 已含双人互动接口；缺失时报错并以 1 退出。

const TARGET:="res://nobi_study/friends.gd"
const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const RABBITS:=["Nobi","Bobo","Bibi"]
const NAMES:=["贴贴","拥抱","举高高","叠高高"]
const PHASES:=[0.0,.45,1.05,1.27,1.9,2.38,3.06,3.7,4.35,4.85]
const SHORT:=[1.27,2.38,3.06,4.35]
# 姿态带来的头心偏移上限（拥抱转脸约 0.5 弧度、蹭脸下倾等），关节水平距上限抓真正的脱落。
const H_TOL:=24.0
const V_TOL:=16.0
const JOINT_H_MAX:=16.0
var checks:=0
var failed:=0
var scan_dh:=0.
var scan_dv:=0.
var scan_jh:=0.
var scan_note:="未采样"

func _initialize() -> void: run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error(message)

func usable(group:Node3D) -> Array:
	var models:Variant=group.get("models")
	if models is Array and models.size()==5:
		for m in models:
			if not (m is Node3D):return []
		return models
	return []

## 契约：接口齐全、默认搭档、四个动作名、PAIRS 列出六种互不重复的顺序。不符时返回 false 以便跳过后续。
func contract(group:Node3D,script:GDScript) -> bool:
	var ok:=true
	for m in ["pair_action","cycle_pair","leave_pair"]:
		check(group.has_method(m),"缺少 %s"%m)
		ok=ok and group.has_method(m)
	var defaults_ok:=true
	for pair in [["pair_index",-1],["pair_a",0],["pair_b",1]]:
		var v:Variant=group.get(pair[0])
		var good:bool=v is int and int(v)==int(pair[1])
		check(good,"%s 默认应为 %d，实际 %s"%[pair[0],pair[1],str(v)])
		defaults_ok=defaults_ok and good
	var cmap:Dictionary=script.get_script_constant_map()
	var names:Variant=cmap.get("PAIR_NAMES")
	check(names is Array and names.size()==4,"PAIR_NAMES 应为四个双人动作名，实际 %s"%str(names))
	if names is Array:
		for i in mini(names.size(),NAMES.size()):
			check(str(names[i])==NAMES[i],"双人动作 %d 应为「%s」，实际 %s"%[i,NAMES[i],str(names[i])])
	var pairs:Variant=cmap.get("PAIRS")
	check(pairs is Array and pairs.size()==6,"PAIRS 应列出六种先后顺序，实际 %s"%str(pairs))
	if pairs is Array:
		var seen:={}
		for p in pairs:
			if not (p is Vector2i):
				check(false,"PAIRS 项应为 Vector2i，实际 %s"%str(p))
				continue
			check(p.x in [0,1,2] and p.y in [0,1,2] and p.x!=p.y,"PAIRS 顺序 %s 应是三只小兔中两只不同个体"%str(p))
			seen[p]=true
		check(seen.size()==pairs.size(),"PAIRS 存在重复顺序")
	return ok and defaults_ok and not usable(group).is_empty()

## 头心：头关节下可见网格包围盒中心折算到角色局部；身体同理。隐藏的衣物不参与。
func center_of(model:Node3D,joint:Node3D) -> Variant:
	var box:=AABB()
	var first:=true
	var to_model:Transform3D=model.global_transform.affine_inverse()
	for node in joint.find_children("*","MeshInstance3D",true,false):
		var mi:=node as MeshInstance3D
		if mi==null or mi.mesh==null or not mi.is_visible_in_tree():continue
		var part:=to_model*mi.global_transform*mi.mesh.get_aabb()
		box=part if first else box.merge(part)
		first=false
	if first:return null
	return box.get_center()

## 头身关系：头心对身体的水平距离 h、垂直差 v，以及头/身关节原点的水平距 joint_h、垂直差 joint_v。
func gap(model:Node3D) -> Variant:
	var parts_v:Variant=model.get("parts")
	if not (parts_v is Dictionary):return null
	var head_j:Node3D=parts_v.get("head")
	var body_j:Node3D=parts_v.get("body")
	if head_j==null or body_j==null:return null
	var hc:Variant=center_of(model,head_j)
	var bc:Variant=center_of(model,body_j)
	if hc==null or bc==null:return null
	var head_c:Vector3=hc
	var body_c:Vector3=bc
	var delta:Vector3=head_c-body_c
	return {h=Vector2(delta.x,delta.z).length(),v=delta.y,
		joint_h=Vector2(head_j.position.x-body_j.position.x,head_j.position.z-body_j.position.z).length(),
		joint_v=head_j.position.y-body_j.position.y}

## 待机基准：全员、待机、clock=0 下三只小兔的头身关系。
func baselines(group:Node3D,models:Array) -> Array:
	group.set("selected",-1)
	group.set("motion","idle")
	group.set("clock",0.0)
	group.set("paused",false)
	group.call("present")
	var base:=[]
	for i in 3:
		var m:Variant=gap(models[i])
		if m==null:
			check(false,"%s 待机头/身网格不可测"%RABBITS[i])
			base.append({h=0.0,v=70.0,joint_h=0.0,joint_v=70.0})
			continue
		base.append(m)
		var joint_v:float=m.joint_v
		check(joint_v>20.0 and joint_v<140.0,"%s 待机头身关节垂直差应在 20～140，实际 %.2f"%[RABBITS[i],joint_v])
	return base

## 单帧头身连接检查：只有搭档可见；头心水平距、垂直差与关节间隙都贴近该兔待机基准。
func measure(group:Node3D,models:Array,base:Array,label:String) -> void:
	var a:int=group.pair_a
	var b:int=group.pair_b
	for j in models.size():
		var want:bool=j==a or j==b
		check(models[j].visible==want,"%s：%s 应%s"%[label,HEROES[j],"可见" if want else "隐藏"])
	for idx in [a,b]:
		var m:Variant=gap(models[idx])
		if m==null:
			check(false,"%s：%s 头/身网格不可测"%[label,RABBITS[idx]])
			continue
		for key_v in ["h","v","joint_h","joint_v"]:
			check(is_finite(float(m[key_v])),"%s：%s %s 应有限，实际 %s"%[label,RABBITS[idx],key_v,str(m[key_v])])
		var ref:Dictionary=base[idx]
		var dh:float=float(m.h)-float(ref.h)
		var dv:float=float(m.v)-float(ref.v)
		var djv:float=float(m.joint_v)-float(ref.joint_v)
		scan_dh=maxf(scan_dh,absf(dh))
		scan_dv=maxf(scan_dv,absf(dv))
		scan_jh=maxf(scan_jh,float(m.joint_h))
		check(absf(dh)<=H_TOL,"%s：%s 头心水平距应贴近待机 %.2f（±%.0f），实际 %.2f，偏移 %.2f"%[label,RABBITS[idx],float(ref.h),H_TOL,float(m.h),dh])
		check(absf(dv)<=V_TOL,"%s：%s 头心垂直差应贴近待机 %.2f（±%.0f），实际 %.2f，偏移 %.2f"%[label,RABBITS[idx],float(ref.v),V_TOL,float(m.v),dv])
		check(float(m.v)>20.0,"%s：%s 头心应明显高于身体，垂直差 %.2f"%[label,RABBITS[idx],float(m.v)])
		check(float(m.joint_h)<=JOINT_H_MAX,"%s：%s 头身关节水平距应 ≤%.0f，实际 %.2f"%[label,RABBITS[idx],JOINT_H_MAX,float(m.joint_h)])
		check(absf(djv)<=V_TOL,"%s：%s 头身关节垂直差应贴近待机 %.2f，实际 %.2f"%[label,RABBITS[idx],float(ref.joint_v),float(m.joint_v)])

func key(group:Node3D,keycode:int) -> void:
	var e:=InputEventKey.new()
	e.keycode=keycode
	e.pressed=true
	group._unhandled_input(e)

func turn(group:Node3D,dx:float) -> void:
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	press.position=Vector2(400,300)
	group._unhandled_input(press)
	var move:=InputEventMouseMotion.new()
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	move.relative=Vector2(dx,0)
	group._unhandled_input(move)
	var release:=InputEventMouseButton.new()
	release.button_index=MOUSE_BUTTON_LEFT
	release.pressed=false
	group._unhandled_input(release)

## 越界输入与同场切换：越界忽略、未进入时轮换/退出忽略、切换动作归零时钟且不动搭档与转台。
func basics(group:Node3D,models:Array) -> void:
	var a:int=group.pair_a
	var b:int=group.pair_b
	for bad in [-1,4,9]:
		group.call("pair_action",bad)
		check(int(group.pair_index)==-1,"pair_action(%d) 越界应忽略，pair_index 实际 %d"%[bad,group.pair_index])
	check(int(group.pair_a)==a and int(group.pair_b)==b,"越界 pair_action 不应改动搭档")
	group.call("cycle_pair")
	check(int(group.pair_a)==a and int(group.pair_b)==b,"未进入互动时 cycle_pair 应忽略")
	group.call("leave_pair")
	check(int(group.pair_index)==-1,"未进入互动时 leave_pair 应保持 -1")
	group.call("pair_action",0)
	check(int(group.pair_index)==0,"pair_action(0) 后 pair_index 应为 0，实际 %d"%group.pair_index)
	check(not bool(group.paused) and is_equal_approx(float(group.clock),0.0),"进入互动应从头播放：clock=%.2f paused=%s"%[group.clock,str(group.paused)])
	for j in models.size():
		var want:bool=j==a or j==b
		check(models[j].visible==want,"互动中 %s 应%s"%[HEROES[j],"可见" if want else "隐藏"])
	turn(group,80.0)
	var yaw_now:float=group.yaw
	check(yaw_now>0.5,"互动中拖动应能旋转，实际 yaw=%.2f"%yaw_now)
	group.call("pair_action",3)
	check(int(group.pair_index)==3,"切换动作后 pair_index 应为 3，实际 %d"%group.pair_index)
	check(is_equal_approx(float(group.clock),0.0),"切换动作应把 clock 归零，实际 %.2f"%group.clock)
	check(int(group.pair_a)==a and int(group.pair_b)==b,"同场切换动作不应更换搭档")
	check(is_equal_approx(float(group.yaw),yaw_now),"同场切换动作不应重置转台角度")
	group.call("leave_pair")
	check(int(group.pair_index)==-1,"leave_pair 后 pair_index 应为 -1")
	for j in models.size():
		check(models[j].visible,"leave_pair 后 %s 应回到全员可见"%HEROES[j])

## 进出恢复：进入回正，退出还原转台、缩放、俯仰、自转、暂停、时钟、版本标记与对照/小屋开关。
func views_restore(group:Node3D,lift_view:float) -> void:
	group.set("yaw",.6)
	group.set("zoom",1.24)
	group.set("elevation",.21)
	group.set("auto_spin",true)
	group.set("paused",true)
	group.set("clock",1.7)
	group.rabbit.previous=true
	group.call("pair_action",2)
	check(is_equal_approx(float(group.yaw),lift_view) and is_equal_approx(float(group.zoom),1.0),"进入举高高应取默认斜前方视角（yaw=%.3f）并回正缩放"%group.yaw)
	check(is_equal_approx(float(group.elevation),.08),"进入互动应回到互动俯仰角 0.08，实际 %.3f"%group.elevation)
	check(not bool(group.auto_spin) and not bool(group.paused),"进入互动应停止自转并从头播放")
	check(not bool(group.rabbit.previous),"进入互动应收起版本对照")
	group.call("leave_pair")
	check(is_equal_approx(float(group.yaw),.6) and is_equal_approx(float(group.zoom),1.24),"退出互动应还原转台与缩放")
	check(is_equal_approx(float(group.elevation),.21),"退出互动应还原俯仰角")
	check(bool(group.auto_spin) and bool(group.paused) and is_equal_approx(float(group.clock),1.7),"退出互动应还原自转、暂停与时钟")
	check(bool(group.rabbit.previous),"退出互动应还原版本标记")
	group.set("compare",true)
	group.set("indoors",true)
	group.call("pair_action",0)
	check(not bool(group.compare) and not bool(group.indoors),"进入互动应离开画稿对照与小屋视图")
	group.call("leave_pair")
	check(bool(group.compare) and bool(group.indoors),"退出互动应还原对照与小屋开关")
	group.set("compare",false)
	group.set("indoors",false)
	group.set("auto_spin",false)
	group.call("present")

## 互动临时原造型：收起哪些节点、退出是否原样穿回、衣橱数据是否分毫未动、同场切换不重复收起。
func clothes_restore(group:Node3D,models:Array,cmap:Dictionary) -> void:
	var places:=["Coat","Hat","Scarf","Bottom","HatRight"]
	var wardrobe_script:Variant=cmap.get("Wardrobe")
	if wardrobe_script is GDScript:places=wardrobe_script.PLACE
	check(not places.is_empty(),"读不到衣橱部件名单")
	group.set("selected",-1)
	group.call("dress",0,6)
	# 节日合照是每只不同套装 [1,4,3,2,5]，_current 返回首个匹配套装号。
	for i in 3:
		check(int(group._current(i,0))==[1,4,3,2,5][i],"dress(0,6) 后 %s 应是节日合照套装 %d，实际 %d"%[RABBITS[i],[1,4,3,2,5][i],group._current(i,0)])
	var snapshot:=[]
	for i in 3:
		var row:=[]
		for slot in 6:row.append(int(group._current(i,slot)))
		snapshot.append(row)
	group.call("pair_action",0)
	var hidden:Array=group.hidden_clothes
	check(hidden.size()>=9,"进入互动应收起小兔身上的搭配，实际 %d 件"%hidden.size())
	for obj in hidden:
		check(not (obj as Node3D).visible,"互动中 %s 应收起"%obj.name)
	for i in 3:
		var parts_v:Dictionary=models[i].get("parts")
		for joint_name in ["head","body"]:
			var joint:Node3D=parts_v.get(joint_name)
			for child in joint.get_children():
				if child.name in places and child.visible:
					check(false,"互动中 %s %s 下的 %s 仍可见"%[RABBITS[i],joint_name,child.name])
	var during:=[]
	for i in 3:
		var row:=[]
		for slot in 6:row.append(int(group._current(i,slot)))
		during.append(row)
	check(during==snapshot,"互动期间衣橱数据不应被改写")
	group.call("pair_action",3)
	check(group.hidden_clothes.size()==hidden.size(),"同场切换动作不应重复收起或穿回搭配")
	group.call("leave_pair")
	check(group.hidden_clothes.is_empty(),"退出互动应清空收起记录")
	for obj in hidden:
		check((obj as Node3D).visible,"退出互动应穿回 %s"%obj.name)
	for i in 3:
		for slot in 6:
			check(int(group._current(i,slot))==snapshot[i][slot],"退出互动 %s 槽位 %d 应还原为 %d，实际 %d"%[RABBITS[i],slot,snapshot[i][slot],group._current(i,slot)])

## 六种先后顺序有限循环，且每种顺序下贴贴高潮相位的头身连接都成立。
func cycle_orders(group:Node3D,models:Array,base:Array) -> void:
	group.call("pair_action",0)
	var seen:={}
	var order:=[]
	for k in 7:
		order.append(Vector2i(group.pair_a,group.pair_b))
		seen[Vector2i(group.pair_a,group.pair_b)]=true
		group.call("cycle_pair")
	check(order[0]==Vector2i(0,1),"轮换应从默认搭档 (0,1) 开始，实际 %s"%str(order[0]))
	check(seen.size()==6,"六次轮换应踏遍六种顺序，实际 %d 种：%s"%[seen.size(),str(order.slice(0,6))])
	check(order[6]==order[0],"第七次轮换应回到起点，循环应有限")
	for p in seen:
		check(p.x in [0,1,2] and p.y in [0,1,2] and p.x!=p.y,"顺序 %s 应是三只小兔中两只不同个体"%str(p))
	for k in 6:
		group.set("clock",2.38)
		group.call("present")
		measure(group,models,base,"贴贴顺序%s"%str(order[k]))
		var text:String=group.rail_hint.text
		check(text.contains(HEROES[int(group.pair_a)]) and text.contains(HEROES[int(group.pair_b)]),"换搭档后提示应含双方名字，实际「%s」"%text)
		group.call("cycle_pair")
	var before_swap:Vector2i=Vector2i(group.pair_a,group.pair_b)
	group.call("_swap_pair")
	check(Vector2i(group.pair_b,group.pair_a)==before_swap,"换位置应对调先后")
	check(int(group.pair_index)>=0,"换位置不应退出互动")
	group.call("leave_pair")
	check(int(group.pair_index)==-1,"退出后 pair_index 应为 -1")

## 四种动作×十相位默认顺序全扫，其余五种顺序×四动作×四相位抽扫，全部比对头身连接。
func sweeps(group:Node3D,models:Array,base:Array) -> void:
	var frames:=0
	group.call("pair_action",0)
	for action_index in 4:
		group.call("pair_action",action_index)
		for phase in PHASES:
			group.set("clock",phase)
			group.call("present")
			measure(group,models,base,"%s %.2f 秒"%[NAMES[action_index],phase])
			frames+=1
	for extra in 5:
		group.call("cycle_pair")
		for action_index in 4:
			group.call("pair_action",action_index)
			for phase in SHORT:
				group.set("clock",phase)
				group.call("present")
				measure(group,models,base,"%s 顺序%s %.2f 秒"%[NAMES[action_index],str(Vector2i(group.pair_a,group.pair_b)),phase])
				frames+=1
	group.call("leave_pair")
	scan_note="%d 帧：头心水平距最大偏移 %.2f，垂直差最大偏移 %.2f，关节水平距最大 %.2f（角色局部长度）"%[frames,scan_dh,scan_dv,scan_jh]

## 空格暂停停时钟、再按继续；进度条拖动停在指定秒并暂停，退出后收起。
func pause_and_seek(group:Node3D) -> void:
	group.call("pair_action",0)
	group.set("clock",1.0)
	key(group,KEY_SPACE)
	check(bool(group.paused),"空格应暂停互动")
	var frozen:float=group.clock
	for i in 6:group._process(1./30.)
	check(absf(float(group.clock)-frozen)<1e-6,"暂停期间时钟不应前进，实际 %.3f→%.3f"%[frozen,group.clock])
	key(group,KEY_SPACE)
	check(not bool(group.paused),"再按空格应继续")
	for i in 3:group._process(1./30.)
	check(float(group.clock)>frozen+.05,"继续后时钟应前进，实际 %.3f→%.3f"%[frozen,group.clock])
	check(bool(group.timeline.visible),"互动中应显示进度条")
	check(is_equal_approx(float(group.timeline.max_value),5.0),"进度条应覆盖 5 秒循环")
	group.call("_seek_pair",2.5)
	check(is_equal_approx(float(group.clock),2.5) and bool(group.paused),"拖动进度条应停在 2.5 秒并暂停")
	group.call("leave_pair")
	check(not bool(group.timeline.visible),"退出互动应收起进度条")

## 全员/单人返回：单看进互动以当前小兔为先，F2/Esc 退出，单人互不串扰。
func entry_exits(group:Node3D,models:Array) -> void:
	group.call("select_hero",2)
	group.call("pair_action",1)
	check(int(group.pair_index)==1 and int(group.pair_a)==2 and int(group.pair_b) in [0,1] and int(group.pair_b)!=int(group.pair_a),"单看 Bibi 进互动应她为先且搭档不同：(a=%d,b=%d)"%[group.pair_a,group.pair_b])
	key(group,KEY_F2)
	check(int(group.pair_index)==-1,"按键单看应先退出互动")
	check(int(group.selected)==0,"F2 应单看 Nobi，实际 selected=%d"%group.selected)
	for j in models.size():
		check(models[j].visible==(j==0),"单看 Nobi 时只有 Nobi 可见")
	group.call("pair_action",0)
	key(group,KEY_ESCAPE)
	check(int(group.pair_index)==-1,"Esc 应退出互动")
	check(int(group.selected)==0,"Esc 退出互动不应改变单人选择")
	group.call("select_hero",-1)
	for j in models.size():
		check(models[j].visible,"回全员后 %s 应可见"%HEROES[j])

## 底栏接线：「互动」入口进入，换搭档/换位置/返回按钮各自生效，退出后恢复底栏布局。
func wiring(group:Node3D) -> void:
	group.call("select_hero",-1)
	group.set("pair_a",0)
	group.set("pair_b",1)
	check(group.pair_entry!=null and str(group.pair_entry.text)=="互动","底栏应有「互动」入口")
	check(bool(group.pair_entry.visible),"全员画面应显示互动入口")
	group.pair_entry.pressed.emit()
	check(int(group.pair_index)==0,"点「互动」应进入贴贴")
	for i in 4:
		check(str(group.pair_tools[i].text)==NAMES[i],"互动按钮 %d 应为「%s」，实际 %s"%[i,NAMES[i],group.pair_tools[i].text])
	check(str(group.pair_tools[4].text)=="换搭档" and str(group.pair_tools[5].text)=="换位置" and str(group.pair_tools[6].text).contains("返回"),"底栏应提供换搭档/换位置/返回")
	for b in group.pair_tools:
		check(b.visible,"互动中底栏工具应显示")
	group.pair_tools[4].pressed.emit()
	check(Vector2i(group.pair_a,group.pair_b)==Vector2i(0,2),"点「换搭档」应轮换到下一顺序")
	group.pair_tools[5].pressed.emit()
	check(Vector2i(group.pair_a,group.pair_b)==Vector2i(2,0),"点「换位置」应对调先后")
	group.pair_tools[6].pressed.emit()
	check(int(group.pair_index)==-1,"点「返回」应退出互动")
	for b in group.pair_tools:
		check(not b.visible,"退出互动后底栏工具应收起")
	check(bool(group.pair_entry.visible),"退出互动后应重新显示「互动」入口")
	check(not bool(group.timeline.visible),"退出互动后进度条应收起")

## 旧单人动作与衣橱组合不受双人互动影响：动作、表情、单看换围巾，进出互动后原样保留。
func legacy(group:Node3D) -> void:
	group.call("select_hero",-1)
	group.call("action",3)
	check(str(group.motion)=="hop","旧单人动作应仍可选蹦跳，实际 %s"%str(group.motion))
	group.call("action",2)
	check(str(group.motion)=="wave","旧单人动作应仍可选招手")
	group.call("select_hero",1)
	group.call("dress",3,2)
	check(int(group._current(1,3))==2,"单看时换围巾应只改 Bobo，实际 %d"%group._current(1,3))
	check(int(group._current(0,3))==0,"单看时换围巾不应动 Nobi，实际 %d"%group._current(0,3))
	group.call("expression",7)
	check(int(group.face_index)==7,"表情应仍可单选害羞，实际 %d"%group.face_index)
	group.call("pair_action",3)
	group.call("leave_pair")
	check(int(group._current(1,3))==2,"进出互动后 Bobo 的围巾应保留，实际 %d"%group._current(1,3))
	check(int(group.face_index)==7,"互动不应重置表情")
	check(str(group.motion)=="wave","互动不应重置单人动作")
	group.call("select_hero",-1)

func run() -> void:
	if not ResourceLoader.exists(TARGET,"Script"):
		push_error("主实现 %s 不存在，无法回归"%TARGET)
		quit(1)
		return
	var script:=load(TARGET) as GDScript
	if script==null or not script.can_instantiate():
		push_error("主实现 %s 无法作为可实例化脚本加载"%TARGET)
		quit(1)
		return
	var built:Object=script.new()
	check(built is Node3D,"主实现应 extends Node3D，实际 %s"%built.get_class())
	var group:=built as Node3D
	if group==null:
		quit(1)
		return
	root.add_child(group)
	group.set_process(false)
	await process_frame
	if not contract(group,script):
		print("Rabbit pairs: 接口契约不符已逐项上报，跳过互动检查，%d checks，%d failed"%[checks,failed])
		group.free()
		quit(1)
		return
	var models:=usable(group)
	var base:=baselines(group,models)
	var lift_view:float=script.get_script_constant_map().get("LIFT_VIEW",.36)
	var note:=""
	for i in 3:
		var b:Dictionary=base[i]
		note+="%s 水平距 %.2f 垂直差 %.2f 关节垂差 %.2f；"%[RABBITS[i],b.h,b.v,b.joint_v]
	print("Rabbit pairs: 待机基准 %s"%note)
	basics(group,models)
	views_restore(group,lift_view)
	clothes_restore(group,models,script.get_script_constant_map())
	cycle_orders(group,models,base)
	sweeps(group,models,base)
	pause_and_seek(group)
	entry_exits(group,models)
	wiring(group)
	legacy(group)
	print("Rabbit pairs: 头身连接扫描 %s"%scan_note)
	print("Rabbit pairs: %d checks，%d failed"%[checks,failed])
	group.free()
	quit(1 if failed else 0)
