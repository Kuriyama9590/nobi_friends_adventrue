extends "res://old_boat/ink.gd"

## 钓台只占用画面底部。按压与松开直接由镇上的输入处理，松开时不要求指针仍在条上。
const Water=preload("res://mill_3d/town/moments_water.gd")
const Etch=preload("res://mill_3d/town/etching.gd")
const PAPER:=Color("fff3d2")
const Warm=preload("res://snow_street/ui/warm_ui.gd")
const GOLD:=Warm.GOLD_SOFT
const FOAM:=Color("8ee5bd")
const WELL:=Color("102f36")
var font: Font
var action: Water


func _ready() -> void:
	texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED


func sync(state: Water,phase: float) -> void:
	visible=phase>.77 and state.mode in ["cast","bite","reel"]
	action=state if visible else null
	modulate.a=smoothstep(.77,1.,phase)
	if visible: queue_redraw()


func _text(s: String,x: float,y: float,w: float,px: int,tint: Color,align:=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(Warm.ROUND,Vector2(x,y),s,align,w,px+1,tint)


func _draw() -> void:
	# 等鱼时只看浮子与角色气泡。咬钩的短窗口才亮出按键和倒计时。
	if not action or action.mode=="cast": return
	if action.mode=="bite":
		draw_style_box(Warm.button_style("pine","hover",26),Rect2(526,718,228,53))
		_text("按住 E 或鼠标左键",526,748,228,19,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
		var span:=clampf(1.-action.age/2.7,0,1)
		box(Rect2(546,756,maxf(5.,188.*span),4),GOLD,2)
		return
	var inside:=action.in_zone()
	var accent:=FOAM if inside else GOLD
	draw_style_box(Warm.make_box(Warm.PINE_DEEP,Warm.MINT_EDGE,26,2,0,0,.1),Rect2(254,677,772,100))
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
	oval(pointer,711,10,10,GOLD,2,WELL)
	oval(pointer,711,7,7,Color("13434c"))
	Etch.glint(self,Vector2(pointer,711),6.,accent)
	_text("收线  %d%%"%floori(action.progress*100),X,759,126,18,accent)
	box(Rect2(398,746,477,10),WELL,5)
	if action.progress>.005: box(Rect2(398,746,477*action.progress,10),accent,5)
	var left:=Water.LIMIT-action.age
	_text("剩余 %.1f 秒"%left,872,759,129,18,Color("ff997b") if left<3 else PAPER,HORIZONTAL_ALIGNMENT_RIGHT)
