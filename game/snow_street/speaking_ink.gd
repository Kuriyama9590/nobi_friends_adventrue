extends "res://nobi_study/ink.gd"
## 只有圣诞小屋里的五位演员叠加对白笔触。退出对白就回到立体样角原有的表情。
const Lips=preload("res://snow_street/talking_lips.gd")

var vowel:=Vector2.ZERO
var glance:=Vector2.ZERO
var eyelid:=""
var speaking:=false

func perform(opening:Vector2,gaze:Vector2,lid:String,saying:bool)->void:
	var jaw:=Vector2(roundf(opening.x*6.)/6.,roundf(opening.y*4.)/4.)
	if jaw.x==0.:jaw.y=0.
	gaze=gaze.round()
	if jaw==vowel and glance==gaze and eyelid==lid and speaking==saying:return
	vowel=jaw
	glance=gaze
	eyelid=lid
	speaking=saying
	queue_redraw()
	(get_parent() as SubViewport).render_target_update_mode=SubViewport.UPDATE_ONCE

func _draw()->void:
	if eyelid=="" and glance==Vector2.ZERO:
		super._draw()
		return
	var expression:=cel
	# 闭眼只替换眼睛，笑嘴、眉毛和红脸都不用跟着跳一帧。
	if cel in ["smile","grin","beam","wow","puzzled","laugh","blink","joy"] and eyelid!="":
		cel=eyelid
	if hero=="Yesbi" and cel in ["smile","huffy","grin","taunt"]:
		draw_set_transform(Vector2(0,-9))
		for side in [-1,1]:draw_circle(Vector2(26*side,10.)+glance*.75,6.5,INK)
		cel=expression
		_mouth()
		draw_set_transform(Vector2.ZERO)
	elif hero=="Bibi" and cel in ["smile","grin","beam","wow","puzzled","laugh","blink","joy"]:
		# Bibi 的左右眼互为镜像，睫毛要和眼睛一起移动。
		for side in [-1,1]:
			draw_set_transform(Vector2(41*side,7)+glance,0.,Vector2(-side,1))
			super._eye(Vector2.ZERO,-1)
			if cel in ["smile","grin"]:_stroke(_curve([-16,9,-19,11,-21,13,-24,14]),INK,3.8)
		draw_set_transform(Vector2.ZERO)
		cel=expression
		_mouth()
	else:
		_saved=expression
		super._draw()
		_saved=""
	cel=expression

var _saved:=""

func _eye(pos:Vector2,side:int)->void:
	# 心形眼罩固定在原位。
	if hero=="Nobi" and glance!=Vector2.ZERO and cel in ["smile","grin","joy"]:
		# 眼线和黑色外圈留在原位，只让里面的亮色跟着视线走。
		super._open_eye(pos)
		_paint(_oval(pos.x,pos.y+10,12.3,7.65),INK,0)
		_paint(_oval(pos.x+glance.x*.72,pos.y+10+glance.y*.47,11.7,7.1),IRIS.Nobi,0)
		return
	if hero not in ["Bibi","Nobi"] and cel not in ["blink","sleep","chew","kiss","squeeze"]:
		pos+=glance
	super._eye(pos,side)

func _mouth()->void:
	var showing:=cel
	if _saved!="":cel=_saved
	if speaking:
		if cel=="huffy":
			_stroke(_curve([-17,-32,-15,-28,-13,-27,-10,-26]),INK,4.2)
			if hero!="Banban":_stroke(_curve([5,-27,9,-22,14,-23,19,-28]),INK,4.2)
		Lips.paint(self,hero,cel,Vector2(0,29 if hero=="Yesbi" else 24),vowel.x,vowel.y)
	else:super._mouth()
	cel=showing

func _reaction_mouth(p:Vector2,k:float)->void:
	if speaking:Lips.paint(self,hero,cel,p,vowel.x,vowel.y)
	else:super._reaction_mouth(p,k)

func _draw_marks(marks:Array)->void:
	if not speaking or cel not in EXTRA_CELS and cel!="sparkle":
		super._draw_marks(marks)
		return
	# 单眼眨、脸红、眼泪都留在原位，只更换原绘制里的嘴。
	super._draw_marks(marks.filter(func(mark):return not mark.role.begins_with("mouth")))
	if cel in EXTRA_CELS:
		Lips.paint(self,hero,cel,Vector2(0,20 if hero=="Yesbi" else 24),vowel.x,vowel.y)
