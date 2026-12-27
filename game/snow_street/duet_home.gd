extends RefCounted
## 在生活模型本帧的站姿上敲两下，第三拍空给搭档。下一帧由生活场景恢复，不占任务或镜头。
const Memory=preload("res://snow_street/duet_memory.gd")

static func in_view(game)->bool:
	for i in Memory.PARTY:
		if not game.camera.is_position_in_frustum(game.sim.at(i)+Vector3.UP*.62):return false
	return true

static func available(game)->bool:
	var moments=game.art.moments
	if moments.blocked(game) or not moments.current.is_empty() or not moments.pending.is_empty():return false
	if game.confirming_save() or game.pointing or game.contact.multiple or not game.ui.visible:return false
	if game.eve.active or game.workshop.active or game.fitting.active or game.outing.active or game.yard.active:return false
	return in_view(game)

static func paint(game,memory:Memory)->void:
	if memory.action=="" or not available(game) or not memory.at_home(game.sim):return
	var t:=memory.elapsed
	var blend:=smoothstep(0.,.35,t)*(1.-smoothstep(2.56,3.2,t))
	var reply:=memory.action!="invite"
	for i in Memory.PARTY:
		var model:Node3D=game.art.models[i]
		var delta:Vector3=game.sim.at(Memory.partner(i))-game.sim.at(i)
		var lead:bool=i==memory.lead
		var tap:=_tap(t,.55)+_tap(t,1.15) if lead else _tap(t,1.75) if reply else 0.
		var lift:=blend*(1. if lead or reply else .35)
		var nod:=_tap(t,2.33) if reply else 0.
		var pose:={}
		pose.head=Transform3D(Basis(Vector3.RIGHT,.17*tap+.13*nod-.08*blend),Vector3.UP*(2.*blend-5.*tap))
		for side in [-1,1]:
			var high:=lift*(35.-30.*tap+8.*nod)
			pose["left_hand" if side<0 else "right_hand"]=Transform3D(Basis.IDENTITY,Vector3(-side*15.*lift,high,36.*lift))
		if delta.length_squared()>.01:model.rotation.y=lerp_angle(model.rotation.y,atan2(delta.x,delta.z),blend)
		model.animate(pose,"beam" if reply and t>1.7 else "smile",game.sim.time,false)

static func _tap(t:float,at:float)->float:
	return smoothstep(at-.19,at,t)*(1.-smoothstep(at,at+.23,t))
