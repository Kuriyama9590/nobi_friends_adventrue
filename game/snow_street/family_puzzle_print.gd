extends "res://snow_street/daily_icons.gd"
## 家里的冬日小画和旅商明信片。每块只裁自己的窗口，不生成图像文件。
const Puzzle=preload("res://snow_street/family_puzzle.gd")
const Postcard=preload("res://snow_street/travel_print.gd")
const CraftArt=preload("res://snow_street/family_craft_art.gd")
const CARD:=Vector2(480,300)
var scene:=0
var picture:Texture2D
var portrait:Dictionary={}
var across:=1
var rows:=1
var piece:=0
var offset:=Vector2.ZERO
var unit:=Vector2.ONE

func install(parent:Control,index:int,texture:Texture2D,cols:=1,lines:=1,snow_card:Dictionary={})->void:
	portrait=snow_card
	name="PaperCut"
	scene=index
	picture=texture
	across=cols
	rows=lines
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func _stamp(x:float,y:float,width:float,what:String)->void:
	var k:=width/52.
	draw_set_transform(offset+Vector2(x,y)*unit,0.,unit*k)
	match what:
		"小屋":_home()
		"灯树":_pine()
		"雪人":_snow()
		"点心":_cake()
		"茶杯":_tea()
		"礼盒":_gift()
		"铃铛":_bell()
		"花束":_sprout()
		"游鱼":_fish()
		"便当":_picnic()
		"萝卜":_carrot()
		"电车":_train()
	draw_set_transform(offset,0.,unit)

func _ribbon(night:bool)->void:
	var points:=PackedVector2Array()
	for j in 49:
		var x:=j*10.
		points.append(Vector2(x,13.+31.*sin(PI*x/240.)))
	draw_polyline(points,Color("fff3c3") if night else Color("766050"),2.6,true)
	for j in range(1,48,4):
		var p:=points[j]
		var color:Color=[GOLD,ROSE,MINT,WHITE][(j/4)%4]
		if night:_dot(p.x,p.y+9,14.,Color(color,.18))
		_dot(p.x,p.y+6,5.,color,true)

func _river()->void:
	_shape([-4,181,86,173,140,192,232,222,304,219,412,192,484,199,484,305,-4,305],Color("86cacc"),1.,Color("569b9f"))
	for j in 15:
		var x:=float((j*79+51)%459)
		var y:=231.+float((j*37)%63)
		_stroke([x,y,x+8,y+2,x+18,y-1],WHITE,2.8)
	_shape([-4,258,75,275,123,294,141,304,-4,304],WHITE,1.,WHITE)

func _illustrate()->void:
	if scene>=Puzzle.BASE_COUNT:
		Postcard.illustrate(self,scene-Puzzle.BASE_COUNT)
		return
	var night:=scene==1
	var sky:Color=[Color("acddea"),Color("34466a"),Color("f9c2a3")][scene]
	draw_rect(Rect2(-2,-2,484,304),sky)
	var sun_x:float=[386.,67.,285.][scene]
	_dot(sun_x,78,46,Color("fff0af44"))
	_dot(sun_x,78,31,GOLD if not night else WHITE)
	if night:_dot(sun_x+11.,67,27,sky)
	for j in 26:
		var x:=float((j*83+19)%480)
		var y:=float((j*53+31)%166)
		if j%5==0:_spark(x,y,4.6,WHITE)
		else:_dot(x,y,1.9+j%2,WHITE)
	# 不同高度的雪脊、灯线和河岸横跨切缝，拼接方向能从图案本身看出来。
	_oval(100,198,220,100,Color("8099bc") if night else Color("d3edec"),false)
	_oval(413,194,194,85,Color("94a3cb") if night else Color("f8e5da"),false)
	_oval(207,345,489,205,Color("d7e4ef") if night else WHITE,false)
	if scene==2:
		_river()
		_stroke([-2,111,115,111,236,97,483,97],Color("8e6853"),5.)
		_stamp(119,36,81,"电车")
		_stamp(0,56,130,"灯树")
		_stamp(346,48,146,"小屋")
		_stamp(4,140,98,"便当")
		_stamp(87,141,65,"茶杯")
		_stamp(176,153,111,"游鱼")
		_stamp(299,222,86,"游鱼")
		_stamp(408,143,70,"花束")
		_spark(160,257,8.,WHITE)
		_spark(390,211,5.,WHITE)
	else:
		_ribbon(night)
		_stamp(57,87,108,"小屋" if night else "灯树")
		_stamp(155,31,174,"灯树" if night else "小屋")
		_stamp(346,91,92,"小屋" if night else "灯树")
		var cloth:Color=CORAL if night else Color("f3d4b2")
		_oval(259,255,253,36,cloth,false)
		_oval(200,287,154,29,WHITE,false)
		_stamp(0,154,125,"茶杯" if night else "雪人")
		_stamp(119,177,84,"礼盒" if night else "萝卜")
		_stamp(184,116,136,"点心" if night else "雪人")
		_stamp(299,197,78,"茶杯" if night else "礼盒")
		_stamp(372,144,109,"铃铛" if night else "点心")
		_heart(104,103,9,ROSE,false)
		_spark(383,74,7,WHITE)
		_spark(44,277,5,GOLD)
		_spark(455,238,8,GOLD)

# 只为单章明信片配一张拼图底纸。普通照片、手绘和多笔作品仍整幅裁切。
# 每块都从同一份原章画，屏幕大小和拼块位置不会改变帽子、笔色或方向。
static func snow_portrait(sim,id:int)->Dictionary:
	if id<0:return {}
	var original:Dictionary=sim.days.craft.entry(id)
	if original.is_empty():return {}
	var design:Dictionary=original.design
	if design.kind!=0 or design.photo!="" or design.marks.size()!=1:return {}
	if design.marks[0].motif!=CraftArt.Craft.SNOW:return {}
	var mark:Dictionary=design.marks[0].duplicate(true)
	mark.points=[Vector2i.ZERO]
	return {"mark":mark,"paper":design.paper,"frame":design.frame}

func _portrait()->void:
	var paper:=Color(CraftArt.Craft.PAPERS[portrait.paper])
	var dye:=Color(CraftArt.Craft.FRAMES[portrait.frame])
	var sky:=paper.lerp(Color("8cbfcd"),.48)
	var low:=Color("edf5ee").lerp(paper,.4)
	draw_rect(Rect2(-1,-1,482,302),paper)
	# 右上方错开的小月亮、屋檐和树梢在不同的切缝留下线索。
	_round(12,12,456,276,18,sky,dye,3)
	_dot(373,69,41.,Color("fff8cab0"))
	_dot(373,69,30.,Color("fffae1"))
	_dot(385,60,24.,sky)
	for j in 29:
		var x:=float(32+(j*81)%415)
		var y:=float(29+(j*43)%130)
		if j%4==0:_spark(x,y,5.,Color("fffcea"))
		else:_dot(x,y,1.6+j%3,WHITE)
	_oval(165,215,151,56,low,false)
	_oval(336,212,127,51,Color("fcfbef"),false)
	_stamp(34,76,100,"灯树")
	_stamp(352,111,93,"小屋")
	# 雪坡与小脚印越过下排各块，能分清两个白色角落。
	_oval(248,230,206,48,Color("fffcf4"),false)
	_oval(240,258,84,10,Color("cfdfdf"),false)
	for i in 5:
		var h:=.5*PI*i
		_oval(63.+19.*i,233.+sin(h)*5.+3.1*i,4.1,2.7,Color("c4d6db"),false)
	_heart(391,248,10.,ROSE,false)
	_spark(363,225,7.,GOLD)
	var mark:Dictionary=portrait.mark
	var k:=113./float(CraftArt.STAMP_RADIUS[mark.size])
	draw_set_transform(offset+Vector2(240,155)*unit,0.,Vector2.ONE*minf(unit.x,unit.y)*k)
	CraftArt._snow_stamp(self,mark,Color(CraftArt.Craft.INKS[mark.ink]),false)
	draw_set_transform(offset,0.,unit)

func _draw()->void:
	if size.x<1. or size.y<1.:return
	var drawn:=size*Vector2(across,rows)
	offset=-Vector2(piece%across,piece/across)*size
	if not portrait.is_empty():
		unit=drawn/CARD
		draw_set_transform(offset,0.,unit)
		_portrait()
	elif picture!=null:
		# 整张保留原比例。宽屏照片在上下露出纸边，避免裁掉同行伙伴。
		var photo:=picture.get_size()
		var ratio:=minf(drawn.x/photo.x,drawn.y/photo.y)
		var fitted:=photo*ratio
		draw_rect(Rect2(Vector2.ZERO,size),Color("f1dcbf"))
		draw_texture_rect(picture,Rect2(offset+(drawn-fitted)*.5,fitted),false)
	else:
		unit=drawn/CARD
		draw_set_transform(offset,0.,unit)
		_illustrate()
