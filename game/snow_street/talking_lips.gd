extends RefCounted
## 说话用笑嘴的上唇曲线，开口只到原来大笑的一半。音节结束时两边嘴角落回原位。
const REST:=[-13,0,-12,5,-4,6,0,1,3,6,11,6,13,0]
const SMILE:=[-15,-4,-14,5,-5,7,0,0,4,5,12,5,15,0]

static func paint(ink,hero:String,_cel:String,center:Vector2,opening:float,roundness:float)->void:
	var size:=.68 if hero=="Yesbi" else .76 if hero=="Banban" else 1.
	var amount:=smoothstep(0.,.94,opening)
	var weight:=maxf(3.5,lerpf(4.6,4.3,amount)*size)
	var color:Color=ink._mcol(hero)
	var line:=[]
	for i in REST.size():
		line.append(lerpf(REST[i],SMILE[i],amount*.64))
	if amount>.1:
		# 上沿藏进唇线，元音只影响开口宽度。和定稿笑嘴一样只用一个颜色。
		var width:=lerpf(.68,.91,amount)*(1.-.14*clampf(roundness,0.,1.))
		var depth:=lerpf(3.2,11.,amount)
		var inside:=ink._curve([-8,3,-4,3,-2,1,0,1,3,3,7,4,9,3,
			9,lerpf(3.,depth,.6),8,depth,1,depth,-8,depth,-8,lerpf(3.,depth,.6),-8,3]) as PackedVector2Array
		for i in inside.size():inside[i].x*=width
		ink._paint(ink._scaled(inside,center,size),color,0.)
	ink._stroke(ink._scaled(ink._curve(line),center,size),color,weight)
