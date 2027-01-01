extends Control
## 52 单位的矢量线稿。图形跟随按钮缩放，不占用独立点击区。
const LINE:=Color("5a3934")
const WHITE:=Color("fff8e5")
const CORAL:=Color("ff9280")
const RED:=Color("d95e50")
const ROSE:=Color("ffbcb1")
const MINT:=Color("96dbbc")
const PINE:=Color("488f79")
const GOLD:=Color("ffd16b")
const OCHRE:=Color("db8843")
const BLUE:=Color("a6d4ec")
const NAVY:=Color("609ab5")
const LILAC:=Color("c8b6ea")
const INK:=2.45
var kind:=""
var festive:=false

func attach(host:Control,symbol:String,radius:float,left:float,top_center:=.5,pop:=false)->void:
	kind=symbol
	festive=pop
	name="DailyIcon"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.add_child(self)
	anchor_top=top_center
	anchor_bottom=top_center
	position=Vector2(left,host.size.y*top_center-radius*.5)
	size=Vector2.ONE*radius
	pivot_offset=size*.5

func _stroke(a:Array,color:=LINE,width:=INK)->void:
	var points:=PackedVector2Array()
	for i in range(0,a.size(),2):points.append(Vector2(a[i],a[i+1]))
	draw_polyline(points,color,width,true)
	for p in [points[0],points[-1]]:draw_circle(p,width*.5,color,true,-1.,true)

func _shape(a:Array,color:Color,width:=INK,ink:=LINE)->void:
	var points:=PackedVector2Array()
	for i in range(0,a.size(),2):points.append(Vector2(a[i],a[i+1]))
	draw_colored_polygon(points,color)
	points.append(points[0])
	draw_polyline(points,ink,maxf(.88,width),true)

func _round(x:float,y:float,w:float,h:float,r:int,c:Color,edge:=LINE,thick:=2)->void:
	var s:=StyleBoxFlat.new()
	s.set_corner_radius_all(r)
	s.bg_color=c
	s.set_border_width_all(thick)
	s.border_color=edge
	s.corner_detail=8
	s.anti_aliasing=true
	s.anti_aliasing_size=.85
	draw_style_box(s,Rect2(x,y,w,h))

func _dot(x:float,y:float,r:float,c:Color,border:=false)->void:
	draw_circle(Vector2(x,y),r,c,true,-1.,true)
	if border:draw_circle(Vector2(x,y),r,LINE,false,INK,true)

func _oval(x:float,y:float,rx:float,ry:float,c:Color,border:=true)->void:
	var v:=PackedVector2Array()
	for i in 32:
		var a:=TAU*i/32.
		v.append(Vector2(x+rx*cos(a),y+ry*sin(a)))
	draw_colored_polygon(v,c)
	if border:
		v.append(v[0])
		draw_polyline(v,LINE,INK,true)

func _smile(x:float,y:float)->void:
	for s in [-1.,1.]:
		_dot(x+s*6.,y,1.62,LINE)
		_oval(x+s*9.,y+2.75,2.15,1.27,ROSE,false)
	_stroke([x-2,y+1,x-1,y+2.45,x+1,y+2.45,x+2,y+1],LINE,1.75)

func _spark(x:float,y:float,r:=4.,c:=GOLD)->void:
	_shape([x,y-r,x+.27*r,y-r*.26,x+r,y,x+.27*r,y+r*.26,x,y+r,x-.27*r,y+r*.26,x-r,y,x-.27*r,y-r*.26],c,.86,c)

func _heart(x:float,y:float,r:float,c:Color,border:=true)->void:
	var pts:=PackedVector2Array()
	for i in 32:
		var t:=TAU*i/32.
		pts.append(Vector2(x+r*pow(sin(t),3),y-(13.*cos(t)-5.*cos(2*t)-2.*cos(3*t)-cos(4*t))*r/16.))
	draw_colored_polygon(pts,c)
	pts.append(pts[0])
	draw_polyline(pts,LINE if border else c,1.95 if border else .9,true)

func _pot()->void:
	_stroke([17,13,15.8,11,15.9,9,18,6.1],NAVY,2.4)
	_heart(26,7.3,4.35,CORAL,false)
	_stroke([35,13,36.3,11,36.1,9,34,6.1],NAVY,2.4)
	_round(2,24,48,8,4,GOLD)
	_round(8.7,20,34.6,25.9,9,RED)
	_round(11,23,30,17.5,6,CORAL,CORAL,0)
	_stroke([14.5,27,14.5,31],WHITE,2.6)
	_round(21,12,10,7.8,4,GOLD)
	_oval(26,21,17,5.9,WHITE)
	_round(6,20,40,6.5,3,GOLD)
	_smile(26,33.4)

func _home()->void:
	_round(34,8,7,14,2,OCHRE)
	_round(9,19,34,26,6,GOLD)
	_round(11,20,30,19,4,WHITE,WHITE,0)
	_shape([4,23,22,7.5,25.8,6.1,29.5,7.2,48,23,47.5,26,44,28,26,13.4,8,28,4.5,26],CORAL)
	_round(15,27,12,18,5,MINT)
	_dot(23,37,1.35,LINE)
	_round(31,26,8.5,9,2,GOLD)
	_heart(26.2,21,3.4,RED,false)
	_round(7,43.5,38,3,1,PINE,LINE,1)
	_dot(39,4.6,1.7,NAVY)

func _friends()->void:
	_round(7,4,9.5,22,5,WHITE)
	_round(20,3,9.5,23,5,WHITE)
	_round(10,9,3.5,12,2,ROSE,ROSE,0)
	_round(23,8,3.5,12,2,ROSE,ROSE,0)
	_round(3,16,31,25,12,WHITE)
	_smile(17,27)
	_dot(29,29,5.5,GOLD,true)
	_dot(43,29,5.5,GOLD,true)
	_round(22,27,27,20.5,10,GOLD)
	_oval(35.6,39,4.7,3.4,WHITE,false)
	_smile(35.5,36.6)
	_heart(40,13,6.8,CORAL)

func _journal()->void:
	_round(9.5,6,33,39,5,RED)
	_round(10,35,33,10,5,WHITE)
	_round(9,5,34,34.5,5,CORAL)
	_round(16,8,23,28,3,ROSE,ROSE,0)
	_heart(27,21.5,7.8,WHITE)
	for y in [12,21.5,31]:
		_round(5,y,9,4.7,2,GOLD,LINE,2)
	_shape([29,36,36,36,36,48,32.5,45.4,29,48],MINT,2)
	_stroke([20,10.8,24,10.8],WHITE,2.1)

func _calendar()->void:
	_round(6,10,40,36,6,MINT)
	_round(6,8.5,40,34,6,WHITE)
	_round(6,9,40,12,5,CORAL)
	_round(7.9,16.4,36.2,3,0,CORAL,CORAL,0)
	_stroke([7,20,44,20],LINE,2.)
	for x in [14,32]:_round(x,4,5.8,11.1,3,GOLD)
	_shape([26,22.4,29.4,27.7,35.8,29.1,31.1,33.7,31.5,39.6,26,36.7,20.5,39.6,21,33.7,16.5,29.1,22.6,27.7],GOLD,1.8)
	for x in [12,40]:
		for y in [26,34]:_dot(x,y,1.5,MINT)

func _bowl()->void:
	_stroke([29,28,40,7],LINE,6.3)
	_stroke([29,28,40,7],GOLD,2.4)
	_oval(42,8,4.7,5.7,GOLD)
	_stroke([16,18,13.9,14.3,16,10.1,14,6],NAVY,2.4)
	_stroke([23,16,25.4,12.4,23.5,9.2],NAVY,2.4)
	_oval(26,26,20,6.4,GOLD)
	_round(17,40,18,6.2,3,MINT)
	_shape([6,26,46,26,44.5,33.5,40,39,33,42.3,19,42.3,12,39,7.5,33.5],MINT)
	_round(5,24,42,5.2,3,WHITE)
	_smile(26,34.3)

func _mail()->void:
	_round(5,12,42,31,5,WHITE)
	_shape([6.6,40,26,23,45.4,40,43,42,9,42],GOLD,2.)
	_shape([6,15,8,13,44,13,46,15,28,31,24,31],WHITE,2.)
	_heart(26,28,6.3,CORAL)
	_stroke([12,6,14,8],OCHRE)
	_stroke([26,2,26,6],OCHRE)
	_stroke([40,6,38,8],OCHRE)

func _pin()->void:
	_shape([4,20,17,15,33,20,46,15,49,41,34,46,18,41.7,4,46],MINT)
	_shape([18,16,32,20.3,33.5,44.8,18,40.7],WHITE,1.65)
	_stroke([10,39,12,36],PINE)
	_stroke([16,32,19,32],PINE)
	_stroke([30,35,33,36],OCHRE)
	_stroke([38,35,42,31],PINE)
	_shape([26,34,17,23,14,17,14.4,12,17,7,22,4.4,26,4,31.2,5,35,8,37.5,13,37.5,17.5,35.4,22.5],CORAL)
	_dot(25.8,15.4,5.3,WHITE,true)

func _carrot()->void:
	_shape([23,17,20,7,23,4.5,27,5,29.5,13,35,3,39,4,39,8,34,14,45,12.2,47,16,45,19,33,22.5],MINT)
	_shape([9,44,8.2,41,14,23,18,16,23,13.5,30,14,36,17.5,38.2,23.5,36.8,30.1,31.3,35.3,14,45],Color("ffab60"))
	_stroke([16.5,23,21.5,26],OCHRE,2.7)
	_stroke([28,34,31,36],OCHRE,2.9)
	_stroke([16,34,18,35],OCHRE)
	_stroke([24,18,27,17.8],WHITE,2.8)
	_spark(8,12,4.8)

func _clock()->void:
	_round(21,4,10,9,3,GOLD)
	_dot(26,27.5,19.1,MINT,true)
	_dot(26,27.5,14.5,WHITE,true)
	_stroke([26,17.8,26,27.5,32,31.2],LINE,2.7)
	_dot(26,27.5,2.2,RED)
	_spark(43,8,4.5)

func _song()->void:
	_stroke([17,36,17,14,40,8,40,30],LINE,4.)
	_shape([15,20,15,11,42,4,42,13],MINT)
	_oval(11.8,39,8.1,6.3,CORAL)
	_oval(34.9,32.4,8.1,6.3,GOLD)
	_spark(30,23,4.2)
	_spark(6,15,3.,GOLD)

func _speech()->void:
	_round(4,7,44,33,14,BLUE)
	_shape([12,36,10,46,23,37],BLUE)
	_stroke([12,36,23,37],BLUE,3)
	_smile(26,23)
	_spark(42,9,5)

func _jigsaw()->void:
	_shape([7,17,19,17,18,13,18,9,21,5,26,4,31,6,33,10,33,13,31,17,43,17,45,19,45,28,41,26,37,26,34,30,34,34,37,37,42,37,45,35,45,44,43,46,8,46,6,44,6,19],MINT)
	_heart(20,30,8,CORAL)
	_spark(42,8,5,GOLD)

func _game()->void:
	_round(4,13,44,28,11,LILAC)
	_round(7,15,38,21,8,WHITE,WHITE,0)
	_round(9,24,13,5,2,BLUE,LINE,2)
	_round(13,20,5,13,2,BLUE,LINE,2)
	_dot(31,28.5,3,CORAL,true)
	_dot(38,23,3,GOLD,true)
	_spark(20,6.5,4.5)

func _bag()->void:
	_round(18,4,16,11,5,GOLD)
	_round(4,27,44,16,4,RED)
	_round(8.5,10,35,37,11,CORAL)
	_round(13,28,26,14,4,GOLD)
	_stroke([14,33,38,33],LINE,1.9)
	_stroke([32,33,32,37],LINE,2.)
	_heart(26,19.5,5.05,WHITE)

func _basket()->void:
	_round(10,14,11,18,5,ROSE)
	_round(21,10,8,22,4,MINT)
	_oval(37,17,6,10,GOLD)
	_shape([6,22,46,22,42,43,39,45,13,45,10,43],GOLD)
	_round(3.5,19,45,7,3,CORAL)
	_stroke([15,21,23,7,28,7,37,21],LINE,4.1)
	_smile(26,33.8)

func _coat()->void:
	_shape([15,10,20,8,32,8,37,11,48,24,41,31,37,27,37,44,15,44,15,27,11,31,4,24],MINT)
	_round(17,6,18,10,5,WHITE)
	_stroke([26,17,26,42],PINE,2.5)
	for i in [22,29,36]:_dot(29.6,i,1.45,LINE)
	_heart(19.8,25,3.5,RED,false)

func _checklist()->void:
	_round(8,8,36,39,6,GOLD)
	_round(12,12,28,31,3,WHITE,LINE,1)
	_round(18,4,16,10,4,CORAL)
	for y in [21,29,37]:
		_stroke([16,y-1,18,y+1.3,21.5,y-2.4],PINE,2.)
		_stroke([25,y,35,y],OCHRE,1.9)

func _bell()->void:
	_dot(26,10,4,GOLD,true)
	_dot(26,40,5,CORAL,true)
	_shape([10,34,13,30,14,21,15.7,16,20,12.5,26,11.5,32,12.5,36.4,16,38,21,39,30,42,34],GOLD)
	_round(7,32,38,7.4,4,Color("ffac62"))
	_heart(26,22,4.7,CORAL,false)
	_stroke([8,14,5,19],OCHRE)
	_stroke([44,14,47,19],OCHRE)

func _fish()->void:
	_shape([33,26,45,17,48,19,46,28,48,37,45,39,32,31],MINT)
	_shape([15,19,18,11.5,29,14,31,20],GOLD)
	_oval(21,28,17,12.5,BLUE)
	_dot(13.8,26,2.,LINE)
	_stroke([24,23,26,27.5,26,31,24,35],NAVY,2.5)
	_oval(17,31.7,3.,1.6,ROSE,false)
	_dot(8,13.2,2.5,BLUE,true)
	_dot(13,6.,1.7,NAVY)

func _float()->void:
	_dot(26,25,19,WHITE,true)
	for i in 4:
		var angle:=.5*PI*i
		draw_arc(Vector2(26,25),13.5,angle-.37,angle+.37,10,CORAL,8.9,true)
	_dot(26,25,8.2,BLUE,true)
	_stroke([5,42,10,45,15.5,45,20,42,26.5,45,32,45,37,42,41,44,47,43],NAVY,3.)

func _tea()->void:
	_round(31,20,17,16,7,GOLD)
	_round(34,24,10,8,4,WHITE,LINE,1)
	_round(7,18,31,24,11,MINT)
	_oval(22.5,18.5,15.5,5.3,WHITE)
	_oval(22.5,20,11,2.2,OCHRE,false)
	_smile(22.5,30.7)
	_stroke([6,44,42,44],LINE)
	_stroke([18,10,16.5,7,19,3.5],NAVY)
	_heart(29,7,4.1,CORAL,false)

func _brush()->void:
	_shape([6,42,11,38,13,31,18,27,24,27,28,32,27,38,22,42,15,44,8,44],CORAL)
	_shape([17,26,36,6,40,4.6,44,7,45,11,43,15,27,34],GOLD)
	_shape([17,26,23,20,32,28,27,34],MINT,2)
	_stroke([33,14.5,38,9.5],WHITE,2.5)
	_spark(11,15,5,MINT)
	_spark(38,39,4.6)

func _album()->void:
	_round(7,6,34,36,5,GOLD)
	_round(11,11,34,36,4,WHITE)
	_round(15,15,26,23,3,BLUE,LINE,1)
	_shape([16,34,24,25,28,29,33,23,40,32,40,37,16,37],MINT,1.4)
	_dot(22,21,3.3,GOLD)
	_heart(39,39,6.4,CORAL)

func _gift()->void:
	_round(8,22,36,23,4,CORAL)
	_round(5,15,42,10,3,ROSE)
	_oval(20,11,7.5,5.5,MINT)
	_oval(32,11,7.5,5.5,MINT)
	_round(22,15,8,30,1,GOLD)
	_dot(26,14,4,GOLD,true)

func _ear_hat()->void:
	for x in [16,29]:
		_oval(x,15,5.4,11.3,WHITE)
		_oval(x,15,2.4,7.2,ROSE,false)
	_shape([7,37,9,27,12,21,19,17,28,16,36,18,41,23,45,31,38,29,39,37],RED)
	_stroke([39,29,36,25],LINE,2.)
	_round(4,32,38,13,6,WHITE)
	_dot(44,32,5.4,WHITE,true)
	_spark(19,25,4.3)
	_dot(27,28,1.5,WHITE)
	_smile(23,37)

func _pine()->void:
	_round(22,30,8,17,2,OCHRE)
	_shape([26,7,40,24,34,24,45,38,7,38,18,24,12,24],MINT)
	_dot(26,9,4.5,GOLD,true)
	_dot(23,21,2.2,RED)
	_dot(32,30,2.6,GOLD)
	_dot(18,33,2.,WHITE)
	_spark(40,12,3.2)

func _snow()->void:
	snow_ink(self,Vector2(26,26))

# 同一张小像用于题头、拼图与商店的水晶球。保留调用方的画布变换和裁剪。
static func snow_ink(page:CanvasItem,at:Vector2,k:=1.)->void:
	var branch:=Color("835037")
	var snow:=Color("fffff8")
	var width:=maxf(.94,INK*k)
	for limb:Array in [
		[-12,6,-19,1,-21,-6],[-19,1,-23.6,-1.8],
		[11,5,19,-2,20,-9],[19,-2,23.5,-5]]:
		var path:=PackedVector2Array()
		for j in range(0,limb.size(),2):
			path.append(at+Vector2(limb[j],limb[j+1])*k)
		page.draw_polyline(path,branch,1.21*width,true)
		page.draw_circle(path[-1],width*.60,branch,true,-1.,true)
	var body:=PackedVector2Array()
	for p:Vector2 in [Vector2(-9,0),Vector2(-14,4),Vector2(-15,11),Vector2(-13,16),
			Vector2(-9,19),Vector2(-2,20.5),Vector2(6,20),Vector2(12.5,17.5),
			Vector2(15,13),Vector2(14.5,7),Vector2(11,1),Vector2(6,-2)]:
		body.append(at+p*k)
	page.draw_colored_polygon(body,snow)
	body.append(body[0])
	page.draw_polyline(body,LINE,width,true)
	var head:=at+Vector2(-.9,-10.1)*k
	page.draw_circle(head,12.7*k,snow,true,-1.,true)
	page.draw_circle(head,12.7*k,LINE,false,width,true)
	for side:float in [-1.,1.]:
		page.draw_circle(head+Vector2(5.5*side,-.8)*k,1.68*k,LINE,true,-1.,true)
		page.draw_circle(head+Vector2(8.*side,2.5)*k,1.73*k,ROSE,true,-1.,true)
	page.draw_colored_polygon(PackedVector2Array([head+Vector2(-1.2,-.9)*k,
		head+Vector2(6,1.3)*k,head+Vector2(-1.1,2.7)*k]),Color("ee8029"))
	page.draw_arc(head+Vector2(0,1.8)*k,5.2*k,.71,PI-.71,9,LINE,width*.7,true)
	for color:Color in [LINE,RED]:
		var w:=width+5.2*k if color==LINE else 4.55*k
		page.draw_line(at+Vector2(6,2)*k,at+Vector2(9,12)*k,color,w,true)
		var wrap:=PackedVector2Array([at+Vector2(-11,.6)*k,at+Vector2(-1,2.1)*k,at+Vector2(10.5,1.)*k])
		page.draw_polyline(wrap,color,w,true)
		for v:Vector2 in [wrap[0],wrap[2]]:page.draw_circle(v,w*.5,color,true,-1.,true)
	page.draw_line(at+Vector2(6.,10.8)*k,at+Vector2(10.4,9.7)*k,WHITE,1.5*k,true)
	for p:Vector2 in [Vector2(-1.5,9),Vector2(-.7,14.8)]:
		page.draw_circle(at+p*k,1.75*k,LINE,true,-1.,true)

func _bed()->void:
	_round(5,12,42,31,5,GOLD)
	_round(9,16,15,10,4,WHITE)
	_round(28,16,15,10,4,WHITE)
	_round(4,23,44,20,5,LILAC)
	_round(4,23,44,7,3,WHITE)
	_heart(26,36,4.7,WHITE,false)
	_spark(35,6,4.)

func _sprout()->void:
	_stroke([26,35,26,15],PINE,3.)
	_oval(17,18,9,6,MINT)
	_oval(34,13,9,6,MINT)
	_round(12,27,28,18,6,CORAL)
	_round(9,25,34,6,3,GOLD)
	_smile(26,36.5)

func _train()->void:
	_round(9,5,34,37,9,MINT)
	_round(14,12,24,14,4,BLUE)
	_stroke([26,14,26,24],LINE,2.)
	for x in [17,35]:_dot(x,33,3.2,GOLD,true)
	_stroke([16,42,12,48],LINE,2.8)
	_stroke([36,42,40,48],LINE,2.8)
	_stroke([22,8.6,30,8.6],WHITE,2.)

func _drum()->void:
	_round(9,18,34,25,7,RED)
	_oval(26,20,17,7,WHITE)
	_stroke([12,30,17,39,23,30,29,39,35,30,40,39],GOLD,2.7)
	_stroke([5,7,20,20],LINE,4.8)
	_stroke([47,7,32,20],LINE,4.8)
	_dot(19,19,3.8,GOLD,true)
	_dot(33,19,3.8,GOLD,true)

func _picnic()->void:
	_round(5,12,42,33,7,RED)
	_round(5,9,42,31,6,ROSE)
	_round(9,13,18,23,6,WHITE)
	_dot(18,24,4.2,CORAL,true)
	_dot(36,19,4.8,MINT,true)
	_dot(34,30,4.8,GOLD,true)

func _clean()->void:
	_round(7,22,37,22,10,MINT)
	_round(10,26,30,12,5,WHITE,WHITE,0)
	_smile(25,32)
	_dot(17,15,6.,BLUE,true)
	_dot(32,10,4.7,BLUE,true)
	_spark(42,17,5)

func _cake()->void:
	_oval(26,42,21,5,BLUE)
	_round(8,23,36,19,7,GOLD)
	_round(10,29,32,6,2,ROSE,ROSE,0)
	_round(8,16,36,12,5,WHITE)
	for x in [14,26,38]:
		_oval(x,16,5,6,CORAL)
		_dot(x-1.6,15.,1.,WHITE)
		_stroke([x-3,10,x,11.5,x+3,10],PINE,2.5)
	_smile(26,32.2)

func _pages()->void:
	_round(3,13,46,32,5,PINE)
	_shape([26,14,21,11,14,9,7,9,7,38,15,38,22,40,26,43],WHITE)
	_shape([26,14,31,11,38,9,45,9,45,38,37,38,30,40,26,43],WHITE)
	_heart(16.5,24,5.7,CORAL,false)
	for y in [19,25,31]:
		_stroke([31,y+1,39,y],NAVY,2.1)
	_shape([32,10,38,8,38,17,35,15,32,18],GOLD,1.6)

func _quilt()->void:
	_round(6,28,39,15,7,PINE)
	_round(7,24,38,13,6,WHITE)
	_round(5,15,42,16,8,ROSE)
	_round(9,9,35,14,6,CORAL)
	_stroke([14,37,36,37],GOLD,2.6)
	_heart(26,16,5.,WHITE,false)

func _broom()->void:
	_stroke([39,5,22,27],LINE,7.2)
	_stroke([39,5,22,27],CORAL,3.1)
	_shape([20,21,31,29,26,46,14,43,6,38,4,34],GOLD)
	_stroke([11,40,17,34],OCHRE,2.)
	_stroke([19,43,22,36],OCHRE,2.)
	_shape([17,22,21,18,34,28,30,33],MINT)
	_spark(42,36,5.)
	_spark(10,13,4.,CORAL)

func _wash()->void:
	_oval(24,29,18,17,MINT)
	_oval(24,29,12,11,WHITE)
	_smile(24,31)
	_round(24,11,21,11,5,GOLD)
	_dot(31,11,5.,BLUE,true)
	_dot(42,9,3.7,WHITE,true)
	_spark(10,12,4.8)

func _onsen()->void:
	for x in [17,26,35]:
		_stroke([x,17,x+1.7,13,x-1.7,8,x,4],RED,2.8)
	_oval(26,34,22,11,OCHRE)
	_oval(26,31,22,10,GOLD)
	_oval(26,31,17,6.5,BLUE)
	_oval(27,31,7.8,4.5,CORAL)
	_dot(25,24,7.,GOLD,true)
	_dot(27,23,1.4,LINE)
	_round(30,24,6,4,2,CORAL,LINE,1)
	_stroke([13,31,17,31],WHITE,1.9)
	_stroke([33,34,38,33],WHITE,1.9)

func _fridge()->void:
	_round(13,4,26,44,7,Color("D9EAF4"),LINE,2.2)
	_round(15,7,22,16,5,Color("F5FBFF"),Color("9BBFD1"),1.4)
	_round(15,25,22,21,5,Color("EEF7FC"),Color("9BBFD1"),1.4)
	_stroke([34,11,34,19],Color("5A7D8C"),3.0)
	_stroke([34,29,34,38],Color("5A7D8C"),3.0)
	_dot(24,16,3.2,CORAL,true)
	_stroke([22,33,26,30,30,35],PINE,2.0)

func _back()->void:
	_stroke([19,13,7,25,19,37],PINE,4.4)
	_stroke([9,25,33,25,39,27,43,31,44,39],PINE,4.4)

func _draw()->void:
	var u:=minf(size.x,size.y)/52.
	draw_set_transform(size*.5-Vector2(26.,26.)*u,0.,Vector2.ONE*u)
	if festive:
		_spark(-5,11,3.2)
		_spark(54,36,2.6,WHITE)
		_dot(-.5,40,1.28,ROSE)
		_dot(51,16,1.3,GOLD)
		_spark(58,21,1.55)
	match kind:
		"家庭厨房":_pot()
		"生活","木屋":_home()
		"伙伴","编队":_friends()
		"日记","冬日手帐":_journal()
		"日历":_calendar()
		"来信":_mail()
		"出发":_pin()
		"菜园":_carrot()
		"时光":_clock()
		"音乐":_song()
		"说话":_speech()
		"游戏":_game()
		"拼图":_jigsaw()
		"背包":_bag()
		"买菜","采买":_basket()
		"衣橱":_coat()
		"待办":_checklist()
		"铃铛":_bell()
		"钓鱼":_fish()
		"游泳":_float()
		"喝茶":_tea()
		"手作":_brush()
		"绘本":_pages()
		"蛋糕":_cake()
		"照片":_album()
		"礼物":_gift()
		"兔耳帽":_ear_hat()
		"树灯":_pine()
		"雪人":_snow()
		"睡觉":_bed()
		"花草":_sprout()
		"列车":_train()
		"鼓":_drum()
		"便当":_picnic()
		"清洁":_clean()
		"被子":_quilt()
		"扫地":_broom()
		"洗碗":_wash()
		"温泉":_onsen()
		"冰箱":_fridge()
		"返回":_back()
		_:_bowl()
