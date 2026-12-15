extends "res://old_boat/ink.gd"

## 钓台只占用画面底部。按压与松开直接由镇上的输入处理，松开时不要求指针仍在条上。
const Water=preload("res://mill_town/moments_water.gd")
const PAPER:=Color("fff3d2")
const GOLD:=Color("ffd581")
const FOAM:=Color("8ee5bd")
const WELL:=Color("102f36")
var font: Font
var action: Water


func sync(state: Water,phase: float) -> void:
	visible=phase>.77 and state.mode in ["cast","bite","reel"]
	action=state if visible else null
	modulate.a=smoothstep(.77,1.,phase)
	if visible: queue_redraw()


func _text(s: String,x: float,y: float,w: float,px: int,tint: Color,align:=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font,Vector2(x,y),s,align,w,px,tint)


func _draw() -> void:
	if not action: return
	var bite:=action.mode=="bite"
	var playing:=action.mode=="reel"
	var inside:=playing and action.in_zone()
	var accent:=FOAM if inside else GOLD
	if not playing:
		var label:="按住 E 或鼠标左键提竿" if bite else "等咬钩后按住 E 或鼠标左键"
		box(Rect2(461,716,358,58),Color("14383ce3"),27,1,Color("edd193"))
		_text(label,461,750,358,19,GOLD if bite else PAPER,HORIZONTAL_ALIGNMENT_CENTER)
		if bite:
			var span:=clampf(1.-action.age/2.7,0,1)
			box(Rect2(490,760,maxf(5.,300.*span),5),GOLD,3)
		return
	box(Rect2(254,652,772,126),Color("153b40ed"),27,1,Color("edca83"))
	_text("按住提竿，松开卸力，让指针留在绿区",278,682,722,18,PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	const X:=278.
	const W:=722.
	box(Rect2(X-2,697,W+4,29),WELL,14,1,Color("426563"))
	for i in range(1,20):
		var x: float=X+W*i/20
		draw_line(Vector2(x,701),Vector2(x,708 if i%5 else 715),Color("dfdfbe63"),1.5,true)
	var start:=X+(action.target-Water.HALF_ZONE)*W
	var width:=2*Water.HALF_ZONE*W
	box(Rect2(start,699,width,25),Color("50bf88") if inside else Color("37835f"),9,2,FOAM)
	for s in [-1,1]:
		var x: float=start+(width-18 if s==1 else 18)
		poly([x+s*4,706,x-s*3,712,x+s*4,718],PAPER,0)
	var pointer:=X+W*action.force
	box(Rect2(pointer-5,691,10,40),PAPER,5,2,WELL)
	oval(pointer,711,9,9,GOLD,2,WELL)
	_text("收线  %d%%"%floori(action.progress*100),X,759,126,18,accent)
	box(Rect2(398,746,477,10),WELL,5)
	if action.progress>.005: box(Rect2(398,746,477*action.progress,10),accent,5)
	var left:=Water.LIMIT-action.age
	_text("剩余 %.1f 秒"%left,872,759,129,18,Color("ff997b") if left<3 else PAPER,HORIZONTAL_ALIGNMENT_RIGHT)
