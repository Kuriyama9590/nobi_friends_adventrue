extends SceneTree
## 在实际 _draw 中记录眼口路径，和原版图形核对。两只兔子只共用头型和口型。
const Cast=preload("res://nobi_study/friend_models.gd")
const Speaking=preload("res://snow_street/speaking_ink.gd")
const Art=preload("res://actor/art.gd")
const BASIC:=["smile","grin","joy","go","laugh","beam","blink","sleep","wow",
	"inhale","yawn","chew","munch","kiss","bite","puzzled","squeeze","brace",
	"ouch","doubt","taunt","huffy"]
const BLACK:=Color("110f11")
const GOLD:=Color("ffe39b")
const WHITE_ARC:=[-18,-3,-18,-12,-8,-18,0,-18,10,-18,18,-11,18,-3,18,2,-18,1,-18,-3]
const LASH:=[0,-18,0,-23,0,-27,0,-31]
const CENTERS:=[Vector2(-39,5),Vector2(39,5)]
# Godot 4.8 Windows。已核对 ink.gd、speaking_ink.gd、actor/art.gd 与改脸前逐文件一致。
# 以下为这份原稿 40 种表情的实际路径摘要，每行依次是 Nobi、Bobo。运行时只读取。
const ORIGINAL:=[
	["fdeff774a1b1e6de88d6bbc400525673f7110415660ae33c6d2cbfcd2563d2e3",
	"7d45c8b1a301ff6ff5ebd73c5698b3a35889179334480b0df5a38b9c7d856b7d"],
	["63a16ee5fd87a73e2daaa3a38bd3ca8f4b4ec9b5e80d5a34d803f4423baa867f",
	"ad79312c1c8c34ac298fbea0629e9ac690003ea93a8b92ea495032a7db38f090"],
	["1367329e6ea9f1da04172caa449217e8c1e0069696004791cfc93bf1bff2b4de",
	"39a7fbfa1ad09494da11360cb0949b0464d88213e5bc900fe4b2b48dacea0ba3"]]
var checks:=0
var failed:=0

class Trace extends Speaking:
	var strokes:Array=[]
	func _open_eye(pos:Vector2)->void:
		strokes.append(["open",pos])
		super._open_eye(pos)
	func _draw_marks(marks:Array)->void:
		strokes.append_array(marks)
		super._draw_marks(marks)
	func _paint(path:PackedVector2Array,fill:Color,width:=4.6)->void:
		strokes.append(["paint",path.duplicate(),fill,width])
		super._paint(path,fill,width)
	func _stroke(path:PackedVector2Array,shade:Color,width:float)->void:
		strokes.append(["stroke",path.duplicate(),shade,width])
		super._stroke(path,shade,width)

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

# 原稿以每模型单位四个纹素绘制。视线变化时外圈和睫毛固定，只有下半部暖黄眼底移动。
func normal_eyes(gaze:Vector2,blink:bool)->Array:
	var result:=[]
	for c:Vector2 in CENTERS:
		if blink:
			result.append(["stroke",Art._curve([-10,2,-4,4,4,4,10,2],c),BLACK,4.1])
			continue
		# 移动视线时 Speaking 直接调用父类的 _open_eye，不经过 Trace 的入口。
		if gaze==Vector2.ZERO:result.append(["open",c])
		result.append(["stroke",Art._curve(LASH,c),BLACK,4.1])
		result.append(["paint",Art._oval(c.x,c.y,23.7,22.3),BLACK,0.])
		result.append(["paint",Art._curve(WHITE_ARC,c),Color.WHITE,0.])
		result.append(["paint",Art._oval(c.x,c.y+10,11.7,7.1),GOLD,0.])
		if gaze!=Vector2.ZERO:
			result.append(["paint",Art._oval(c.x,c.y+10,12.3,7.65),BLACK,0.])
			result.append(["paint",Art._oval(c.x+gaze.x*.72,c.y+10+gaze.y*.47,11.7,7.1),GOLD,0.])
	return result

func check_open(steps:Array,other:Array,face:String,mode:Array)->void:
	var blink:bool=mode[2]=="blink"
	var expected:=normal_eyes(mode[1],blink)
	check(steps.slice(0,expected.size())==expected,"原画眼白、睫毛、外圈和眼底 "+face+str(mode))
	var bobo:=[["open",CENTERS[0]+mode[1]],["open",CENTERS[1]+mode[1]]]
	check(other.slice(0,2)==(expected if blink else bobo),"Bobo 眼位 "+face)
	check(steps.slice(expected.size())==other.slice(2),"只比较嘴、眉和额缝 "+face)
	if face=="smile" and steps.size()>expected.size():
		var mouth:Array=steps[expected.size()]
		if mode[3]:
			check(mouth[0]=="paint" and mouth[2]==Art.MOUTH,"说话时张嘴")
		else:
			check(mouth[0]=="stroke" and mouth[1][0]==Vector2(-13,24) and mouth[1][-1]==Vector2(13,24),"原笑嘴位置")

func run()->void:
	var pair:=[Cast.make(0),Cast.make(1)]
	for m in pair:
		m.ink.free()
		m.ink=Trace.new()
		root.add_child(m)
	var expressions:Array=BASIC+Speaking.REACTIONS+Speaking.EXTRA_CELS
	var modes:=[[Vector2.ZERO,Vector2.ZERO,"",false],[Vector2(.8,.6),Vector2(4,-2),"",true],
		[Vector2(.4,.2),Vector2(-3,2),"blink",true],[Vector2.ZERO,Vector2.ZERO,"",false]]
	var original:={}
	for k in modes.size():
		var mode:Array=modes[k]
		var records:=[[],[]]
		for face in expressions:
			for m in pair:
				m.ink.strokes.clear()
				m.animate({},face,.3,false)
				m.ink.perform(mode[0],mode[1],mode[2],mode[3])
				m.ink.queue_redraw()
			await process_frame
			var steps:Array=pair[0].ink.strokes
			var other:Array=pair[1].ink.strokes
			var label:="%s %s"%[face,mode]
			check(not steps.is_empty() and not other.is_empty(),label)
			check(pair[0].ink.cel==face and pair[1].ink.cel==face,"恢复表情 "+label)
			if face in ["smile","grin","joy"]:check_open(steps,other,face,mode)
			if k==0:original[face]=steps.duplicate(true)
			if k==3:check(steps==original[face],"对白后恢复 "+face)
			for i in 2:
				records[i].append([face,pair[i].ink.strokes.duplicate(true)])
		for i in 2:
			var actual:=str(records[i]).sha256_text()
			check(actual==ORIGINAL[k%3][i],"%s 第 %d 组原版笔触 %s"%[pair[i].hero,k,actual])
	for m in pair:m.free()
	print("INK expressions=",expressions.size()," modes=",modes.size()," checks=",checks," failed=",failed)
	quit(1 if failed else 0)
