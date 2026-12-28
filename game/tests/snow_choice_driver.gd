extends RefCounted
## 旧的长流程验收在五处近景等倒计时收尾。现在等到这一拍读完，再从可见选项选回原路线。
const ROUTE:={
	"scarf":[KEY_2,"wrist"],
	"star":[KEY_1,"big"],
	"book":[KEY_2,"turn"],
	"photo":[KEY_3,"sit"],
	"midnight":[KEY_3,"cheek"]
}

static func answer(eve)->void:
	if not eve.active or eve.paused or eve.capturing:return
	var st=eve.story
	if not st.waiting_for_choice() or st.u()<1.:return
	var choice:Array=ROUTE[st.scene]
	var e:=InputEventKey.new()
	e.keycode=choice[0]
	e.pressed=true
	eve.controls.command(eve,e)
	if st.result!=choice[1]:push_error("近景选择没有抵达原验收分支 "+st.scene+" "+choice[1])
