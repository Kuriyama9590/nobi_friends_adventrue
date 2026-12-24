extends RefCounted
## 6～28（不含 19）共 22 间小店的木作收边、铜件、窗台层板与店主私物。
## 纯模型拼装，所有坐标均为 Room 米制局部坐标；墙饰挂对应墙节点以配合剖切。

const CX_LIST:=[9.55,2.59,8.95,3.1,2.6,9.41,2.85,9.09,2.95,8.36,9.58,2.55,3.27,0.0,8.89,2.57,9.4,3.58,9.52,2.73,9.27,2.57,9.55]
# 每店四色：柜体木、漆面主色、漆面压边、织物色。全部带材质前缀且不带 #。
const PAL:={
	6:["wa97154","p46705b","p4e6350","fe8b7ad"],
	7:["w62442d","p32594a","p454338","fd6b26a"],
	8:["w925747","p903d63","p773949","ff2c9d2"],
	9:["w86623e","p345367","p304851","fe5c58b"],
	10:["wa35f39","p81402f","p793727","fefe2c8"],
	11:["w614032","p344944","p362820","fc8a37a"],
	12:["w846551","p2e526d","p263f57","fd9eef2"],
	13:["w82432f","p883b32","p672c24","fead6b8"],
	14:["w9f774f","p47665a","p524a36","ff5f0e4"],
	15:["w8d5431","pa66f36","p604526","fdfc491"],
	16:["w946441","p45644c","p365043","fa9c47c"],
	17:["wa56741","pa64237","p81412b","ff6d48b"],
	18:["w66382c","p734333","p492c26","fd8a656"],
	20:["w85372b","pab322b","p73352b","ff5d98b"],
	21:["w5b4436","p385345","p314b40","fc7d3bf"],
	22:["w8a5d43","p395378","p2c3956","ff1d79b"],
	23:["w80684a","p537a66","p325344","fdbe4c9"],
	24:["wc48f5b","p1d715c","p1f765b","fe8f5d6"],
	25:["wb47443","p295661","p483737","fe3b45b"],
	26:["w503a38","p483d52","p403546","fb7c2cc"],
	27:["wd7a478","p438898","p395b7c","feef5f3"],
	28:["w986345","paf6545","p653630","ff3e2c2"],
}
const SILL_STYLE:=[0,1,2,3,5,6,7,8,9,3,10,10,11,0,2,1,12,0,4,14,13,15,6]

const WOOD_DARK:="w5f3b27"
const WOOD_MID:="w8b603e"
const WOOD_PALE:="wd8a264"
const WOOD_HONEY:="wc9925c"
const BRASS:="mc99a58"
const BRASS_DARK:="m8e6b47"
const IRON:="m3d3b40"
const STEEL:="mbcc6ce"
const STEEL_DARK:="m69767e"
const PAPER:="f4efe4"
const CREAM_PAINT:="pefe6d4"
const CERAMIC:="gf5f0e6"
const GLASS_WARM:="gffe2a6"
const GLASS_TEAL:="g7fa9b8"
const TEA_DARK:="5a3825"
const COFFEE_DARK:="3b261d"
const CLAY:="gc77b5b"
const BURLAP:="fc9a97e"
const LEAF:="p4e7852"
const TOY_RED:="pc4413c"
const TOY_GREEN:="p3f7a58"
const TOY_CREAM:="pf3d9a0"
const TOY_BLUE:="p3d6ea8"
const TOY_YELLOW:="pe6b63c"

static func build(b,zone:int)->void:
	if zone<6 or zone>28 or zone==19:
		return
	var cx:float=CX_LIST[zone-6]
	var pal:Array=PAL[zone]
	var wood:String=pal[0]
	var acc:String=pal[1]
	var trim:String=pal[2]
	var fab:String=pal[3]
	var gdir:float=-1.0 if cx>6.0 else 1.0
	var gx:float=5.17 if zone==27 else cx+gdir*2.725

	# ---- 基础器物小件（位置均为承托面底心，+z 为朝向观众的一面）----
	var tin:=func(base:Vector3,d:float,h:float,body:String,lid:String,label:String,r:Basis)->void:
		b.cyl(base+r*Vector3(0,h*.5,0),Vector3(d,h,d),body,r)
		b.cyl(base+r*Vector3(0,h+.016,0),Vector3(d*1.06,.032,d*1.06),lid,r)
		b.box(base+r*Vector3(0,h*.5,d*.5+.002),Vector3(d*.56,h*.34,.006),label,r)

	var jar:=func(base:Vector3,d:float,h:float,body:String,lid:String,r:Basis)->void:
		b.cyl(base+r*Vector3(0,h*.35,0),Vector3(d,h*.7,d),body,r)
		b.cyl(base+r*Vector3(0,h*.79,0),Vector3(d*.46,h*.22,d*.46),body,r)
		b.cyl(base+r*Vector3(0,h*.94,0),Vector3(d*.55,h*.1,d*.55),lid,r)

	var mug:=func(base:Vector3,d:float,h:float,body:String,brew:String,r:Basis)->void:
		b.cyl(base+r*Vector3(0,h*.5,0),Vector3(d,h,d),body,r)
		b.cyl(base+r*Vector3(0,h+.002,0),Vector3(d*.82,.008,d*.82),brew,r)
		b.rod(base+r*Vector3(d*.44,h*.74,0),base+r*Vector3(d*.78,h*.52,0),.011,body)
		b.rod(base+r*Vector3(d*.78,h*.52,0),base+r*Vector3(d*.44,h*.25,0),.011,body)

	var books:=func(base:Vector3,w:float,d:float,c0:String,c1:String,c2:String,r:Basis)->void:
		var r0:Basis=r*Basis(Vector3.UP,-.08)
		var r1:Basis=r*Basis(Vector3.UP,.05)
		var r2:Basis=r*Basis(Vector3.UP,-.03)
		b.soft(base+Vector3(0,.022,0),Vector3(w,.044,d),c0,r0)
		b.box(base+r0*Vector3(0,.022,d*.5+.001),Vector3(w*.86,.024,.008),PAPER,r0)
		b.soft(base+Vector3(.006,.065,-.004),Vector3(w*.94,.044,d*.96),c1,r1)
		b.box(base+r1*Vector3(0,.065,d*.48+.001),Vector3(w*.8,.024,.008),PAPER,r1)
		b.soft(base+Vector3(-.004,.108,.003),Vector3(w*.88,.044,d*.92),c2,r2)
		b.box(base+r2*Vector3(0,.108,d*.46+.001),Vector3(w*.74,.024,.008),PAPER,r2)

	var folded:=func(base:Vector3,w:float,d:float,h:float,c1:String,c2:String,r:Basis)->void:
		var h3:float=h/3.0
		b.soft(base+r*Vector3(0,h3*.5,0),Vector3(w,h3,d),c1,r)
		b.soft(base+r*Vector3(.006,h3*1.5,0),Vector3(w*.97,h3,d*.97),c2,r*Basis(Vector3.UP,.05))
		b.soft(base+r*Vector3(-.004,h3*2.5,0),Vector3(w*.94,h3,d*.95),c1,r*Basis(Vector3.UP,-.04))
		b.box(base+r*Vector3(0,h*.5,d*.5+.003),Vector3(w*.86,.013,.006),c2,r)

	var slabs:=func(base:Vector3,w:float,h:float,d:float,c0:String,c1:String,c2:String,r:Basis)->void:
		var h3:float=h/3.0
		b.box(base+r*Vector3(0,h3*.5,0),Vector3(w,h3,d),c0,r*Basis(Vector3.UP,-.04))
		b.box(base+r*Vector3(.005,h3*1.5,0),Vector3(w*.97,h3,d*.98),c1,r*Basis(Vector3.UP,.05))
		b.box(base+r*Vector3(-.004,h3*2.5,0),Vector3(w*.93,h3,d*.95),c2,r*Basis(Vector3.UP,-.02))

	var sack:=func(base:Vector3,w:float,h:float,d:float,col:String,tie:String,r:Basis)->void:
		b.soft(base+r*Vector3(0,h*.5,0),Vector3(w,h,d),col,r)
		b.cyl(base+r*Vector3(0,h+h*.06,0),Vector3(w*.42,h*.18,d*.42),tie,r)

	var parcel:=func(base:Vector3,w:float,h:float,d:float,paper:String,band:String,r:Basis)->void:
		b.box(base+r*Vector3(0,h*.5,0),Vector3(w,h,d),paper,r)
		b.box(base+r*Vector3(0,h*.5,0),Vector3(.014,h+.008,d+.008),band,r)
		b.box(base+r*Vector3(0,h*.5,0),Vector3(w+.008,h+.008,.014),band,r)

	var loaf:=func(base:Vector3,w:float,h:float,d:float,col:String,score:String,r:Basis)->void:
		b.soft(base+r*Vector3(0,h*.5,0),Vector3(w,h,d),col,r)
		b.box(base+r*Vector3(0,h+.001,0),Vector3(w*.14,.008,d*.78),score,r*Basis(Vector3.UP,.25))

	var pot_plant:=func(base:Vector3,d:float,h:float,pot:String,leaf:String,r:Basis)->void:
		b.cyl(base+r*Vector3(0,h*.31,0),Vector3(d,h*.62,d),pot,r)
		b.cyl(base+r*Vector3(0,h*.62,0),Vector3(d*1.12,.024,d*1.12),pot,r)
		b.cone(base+r*Vector3(0,h*.84,0),Vector3(d*.62,h*.6,d*.4),leaf,r)
		b.cone(base+r*Vector3(-d*.2,h*.74,d*.06),Vector3(d*.52,h*.52,d*.36),leaf,r*Basis(Vector3(0,0,1),-.28))
		b.cone(base+r*Vector3(d*.2,h*.76,-d*.06),Vector3(d*.52,h*.54,d*.36),leaf,r*Basis(Vector3(1,0,0),.26))

	var kettle:=func(base:Vector3,w:float,col:String,lid:String,r:Basis)->void:
		var top:float=w*.68
		b.soft(base+r*Vector3(0,w*.34,0),Vector3(w,top,w),col,r)
		b.cyl(base+r*Vector3(0,top+.013,0),Vector3(w*.78,.026,w*.78),lid,r)
		b.cyl(base+r*Vector3(0,top+.042,0),Vector3(w*.22,.032,w*.22),lid,r)
		b.rod(base+r*Vector3(w*.4,w*.22,0),base+r*Vector3(w*.72,w*.48,0),w*.13,col)
		b.rod(base+r*Vector3(w*.7,w*.46,0),base+r*Vector3(w*.84,w*.58,0),w*.1,col)
		b.rod(base+r*Vector3(0,w*.62,-w*.4),base+r*Vector3(0,w*.96,-w*.24),w*.075,lid)
		b.rod(base+r*Vector3(0,w*.96,-w*.24),base+r*Vector3(0,w*.96,w*.24),w*.075,lid)
		b.rod(base+r*Vector3(0,w*.96,w*.24),base+r*Vector3(0,w*.62,w*.4),w*.075,lid)

	var lantern:=func(base:Vector3,w:float,frame_c:String,r:Basis)->void:
		b.cyl(base+r*Vector3(0,.02,0),Vector3(w,.04,w),frame_c,r)
		b.cyl(base+r*Vector3(0,.115,0),Vector3(w*.68,.15,w*.68),GLASS_WARM,r)
		b.cone(base+r*Vector3(0,.245,0),Vector3(w*.96,.11,w*.96),frame_c,r)
		b.rod(base+r*Vector3(-w*.4,.25,0),base+r*Vector3(0,.365,0),w*.055,frame_c)
		b.rod(base+r*Vector3(0,.365,0),base+r*Vector3(w*.4,.25,0),w*.055,frame_c)

	var crate:=func(base:Vector3,w:float,h:float,d:float,col:String,r:Basis)->void:
		var t:float=.024
		b.box(base+r*Vector3(0,.015,0),Vector3(w,.03,d),col,r)
		b.box(base+r*Vector3(0,h*.5,d*.5-t*.5),Vector3(w,h,t),col,r)
		b.box(base+r*Vector3(0,h*.5,-d*.5+t*.5),Vector3(w,h,t),col,r)
		b.box(base+r*Vector3(-w*.5+t*.5,h*.5,0),Vector3(t,h-.02,d-t*2),col,r)
		b.box(base+r*Vector3(w*.5-t*.5,h*.5,0),Vector3(t,h-.02,d-t*2),col,r)

	var plaque:=func(center:Vector3,w:float,h:float,frame_c:String,bg:String,motif:String,style:int,r:Basis)->void:
		var s1:=Vector3(w*.3,h*.24,.012)
		var s2:=Vector3(w*.52,.016,.012)
		var s3:=Vector3(w*.36,.016,.012)
		var p1:=Vector3(0,h*.13,.044)
		var p2:=Vector3(0,-h*.13,.044)
		var p3:=Vector3(0,-h*.28,.044)
		var r1:=Basis.IDENTITY
		match style%5:
			1:
				s1=Vector3(w*.24,h*.24,.012)
				s2=Vector3(w*.18,.016,.012)
				s3=s2
				p1=Vector3(0,h*.14,.044)
				p2=Vector3(-w*.2,-h*.14,.044)
				p3=Vector3(w*.2,-h*.14,.044)
			2:
				s1=Vector3(.026,h*.34,.012)
				s2=Vector3(.026,h*.24,.012)
				s3=Vector3(.026,h*.4,.012)
				p1=Vector3(-w*.18,h*.08,.044)
				p2=Vector3(0,h*.03,.044)
				p3=Vector3(w*.18,h*.1,.044)
			3:
				s1=Vector3(w*.2,w*.2,.012)
				s2=Vector3(w*.46,.016,.012)
				s3=Vector3(w*.3,.016,.012)
				p1=Vector3(0,h*.12,.044)
				r1=Basis(Vector3(0,0,1),PI*.25)
				p2=Vector3(0,-h*.12,.044)
				p3=Vector3(0,-h*.27,.044)
			4:
				s1=Vector3(w*.42,.02,.012)
				s2=Vector3(w*.36,.02,.012)
				s3=Vector3(w*.26,.02,.012)
				p1=Vector3(0,h*.2,.044)
				r1=Basis(Vector3(0,0,1),.45)
				p2=Vector3(0,h*.05,.044)
				p3=Vector3(0,-h*.1,.044)
		b.box(center,Vector3(w,h,.06),frame_c,r)
		b.box(center+r*Vector3(0,0,.03),Vector3(w-.055,h-.055,.02),bg,r)
		b.box(center+r*p1,s1,motif,r*r1)
		b.box(center+r*p2,s2,motif,r)
		b.box(center+r*p3,s3,motif,r)

	var clock_face:=func(center:Vector3,d:float,rim:String,r:Basis)->void:
		var rz:Basis=r*Basis(Vector3.RIGHT,PI*.5)
		b.cyl(center,Vector3(d,.05,d),rim,rz)
		b.cyl(center+r*Vector3(0,0,.006),Vector3(d*.82,.048,d*.82),PAPER,rz)
		b.rod(center+r*Vector3(0,0,.036),center+r*Vector3(-d*.16,d*.14,.036),d*.032,IRON)
		b.rod(center+r*Vector3(0,0,.038),center+r*Vector3(d*.22,d*.2,.038),d*.026,IRON)

	# ---- 厚层板 + 压边鼻线 + 背条 + 斜撑铜栓 ----
	var shelf_unit:=func(o:Vector3,r:Basis,w:float,y_top:float,col:String,dark:String)->void:
		var lx:float=w*.5-.11
		b.soft(o+r*Vector3(0,y_top-.025,.22),Vector3(w,.05,.3),col,r)
		b.box(o+r*Vector3(0,y_top-.026,.368),Vector3(w+.012,.052,.02),dark,r)
		b.box(o+r*Vector3(0,y_top-.055,.04),Vector3(w-.08,.055,.05),dark,r)
		b.box(o+r*Vector3(-lx,y_top-.13,.085),Vector3(.036,.17,.04),dark,r)
		b.box(o+r*Vector3(lx,y_top-.13,.085),Vector3(.036,.17,.04),dark,r)
		b.rod(o+r*Vector3(-lx,y_top-.2,.1),o+r*Vector3(-lx,y_top-.035,.3),.018,col)
		b.rod(o+r*Vector3(lx,y_top-.2,.1),o+r*Vector3(lx,y_top-.035,.3),.018,col)
		b.cyl(o+r*Vector3(-lx,y_top-.14,.112),Vector3(.026,.02,.026),BRASS,r*Basis(Vector3.RIGHT,PI*.5))
		b.cyl(o+r*Vector3(lx,y_top-.14,.112),Vector3(.026,.02,.026),BRASS,r*Basis(Vector3.RIGHT,PI*.5))

	var peg_rail:=func(o:Vector3,r:Basis,w:float,y:float,col:String)->void:
		b.box(o+r*Vector3(0,y,.065),Vector3(w,.06,.09),col,r)
		b.cyl(o+r*Vector3(-w*.3,y,.15),Vector3(.026,.1,.026),WOOD_HONEY,r*Basis(Vector3.RIGHT,PI*.5))
		b.cyl(o+r*Vector3(0,y,.15),Vector3(.026,.1,.026),WOOD_HONEY,r*Basis(Vector3.RIGHT,PI*.5))
		b.cyl(o+r*Vector3(w*.3,y,.15),Vector3(.026,.1,.026),WOOD_HONEY,r*Basis(Vector3.RIGHT,PI*.5))

	# 挂在 peg 前端的织物/半围裙（top 为 peg 外端悬点）
	var peg_cloth:=func(top:Vector3,w:float,drop:float,cloth:String,band:String,r:Basis)->void:
		b.rod(top+r*Vector3(-w*.3,.01,0),top+r*Vector3(-w*.28,-.06,0),.008,band)
		b.rod(top+r*Vector3(w*.3,.01,0),top+r*Vector3(w*.28,-.06,0),.008,band)
		b.soft(top+r*Vector3(0,-.06-(drop-.06)*.5,.004),Vector3(w,drop-.06,.026),cloth,r)
		b.box(top+r*Vector3(0,-drop+.014,.006),Vector3(w*.9,.014,.03),band,r)

	# 挂在 peg 上的长柄工具：绳套、木柄与方形/宽头
	var peg_tool:=func(top:Vector3,hw:float,hh:float,hd:float,col:String,head:String,r:Basis)->void:
		b.rod(top,top+r*Vector3(0,-.05,0),.006,col)
		b.box(top+r*Vector3(0,-.115,0),Vector3(.024,.15,.024),col,r)
		b.box(top+r*Vector3(0,-.2,0),Vector3(hw,hh,hd),head,r)

	# 25 号咔嗒玩具屋专用：木枕直轨（返回精确轨顶高，轨距半宽 .036）与轮底贴轨顶的精版小火车。
	var m_track:=func(p0:Vector3,r:Basis,length:float)->float:
		var n:int=maxi(4,roundi(length/.17))
		for i in range(n):
			var lx:float=(i+.5)*(length/n)-length*.5
			b.box(p0+r*Vector3(lx,.01,0),Vector3(.03,.02,.12),WOOD_MID,r)
		for sz in [-1.0,1.0]:
			b.box(p0+r*Vector3(0,.028,sz*.036),Vector3(length,.016,.012),IRON,r)
		return p0.y+.036

	# 局部 +X 为车头前进方向，pos 为轨顶中心点；轮心 z=±.036 正压钢轨，轮底 y=0 贴轨顶。
	var m_loco:=func(pos:Vector3,s:float,body:String,cab_c:String,roof_c:String,r:Basis,fine:bool)->void:
		var wr:float=.024*s
		var wz:float=.036
		var wb:float=.058*s
		var rz:Basis=r*Basis(Vector3.RIGHT,PI*.5)
		var rx:Basis=r*Basis(Vector3(0,0,1),PI*.5)
		for sx in [-1.0,1.0]:
			for sz in [-1.0,1.0]:
				b.cyl(pos+r*Vector3(sx*wb,wr,sz*wz),Vector3(wr*2.,.016,wr*2.),IRON,rz)
		var ct:float=wr+.021
		b.box(pos+r*Vector3(0,wr+.012,0),Vector3(.19*s,.018,.056),WOOD_DARK,r)
		b.box(pos+r*Vector3(.095*s,wr+.012,0),Vector3(.014,.024,.058),TOY_CREAM,r)
		var bd:float=.072*s
		b.cyl(pos+r*Vector3(.032*s,ct+bd*.5,0),Vector3(bd,.105*s,bd),body,rx)
		b.cyl(pos+r*Vector3(.03*s,ct+bd*.5,0),Vector3(bd+.007,.012,bd+.007),BRASS,rx)
		b.cyl(pos+r*Vector3(.066*s,ct+bd+.012*s,0),Vector3(bd*.42,.05*s,bd*.42),IRON,r)
		b.cyl(pos+r*Vector3(.066*s,ct+bd+.041*s,0),Vector3(bd*.58,.012,bd*.58),BRASS,r)
		b.box(pos+r*Vector3(-.062*s,ct+.036*s,0),Vector3(.07*s,.072*s,.058),cab_c,r)
		b.box(pos+r*Vector3(-.062*s,ct+.0785*s,0),Vector3(.09*s,.013,.072),roof_c,r)
		for sz in [-1.0,1.0]:
			b.box(pos+r*Vector3(-.062*s,ct+.04*s,sz*.0295),Vector3(.04*s,.034*s,.006),GLASS_WARM,r)
		if fine:
			for sx in [-1.0,1.0]:
				for sz in [-1.0,1.0]:
					b.cyl(pos+r*Vector3(sx*wb,wr,sz*.042),Vector3(.018,.022,.018),BRASS,rz)
			b.cyl(pos+r*Vector3(.058*s,ct+bd*.5,0),Vector3(bd+.007,.012,bd+.007),BRASS,rx)
			b.rod(pos+r*Vector3(0,ct+.025,-.028),pos+r*Vector3(0,ct+.025,-.075),.005,BRASS)
			b.box(pos+r*Vector3(0,ct+.025,-.078),Vector3(.03,.02,.008),BRASS,r)

	# 敞斗小车厢（mode 0 彩积木+锥顶，1 圆木，2 两块积木），轮底贴 pos.y 轨顶。
	var m_wagon:=func(pos:Vector3,len_x:float,wh:float,col:String,c1:String,c2:String,r:Basis,mode:int)->void:
		var wr:float=.02
		var wz:float=.036
		var wb:float=maxf(.02,len_x*.5-.028)
		var rz:Basis=r*Basis(Vector3.RIGHT,PI*.5)
		for sx in [-1.0,1.0]:
			for sz in [-1.0,1.0]:
				b.cyl(pos+r*Vector3(sx*wb,wr,sz*wz),Vector3(.04,.014,.04),IRON,rz)
		var ft:float=.042
		b.box(pos+r*Vector3(0,.03,0),Vector3(len_x,.024,.056),WOOD_DARK,r)
		for sx in [-1.0,1.0]:
			b.box(pos+r*Vector3(sx*(len_x*.5-.006),ft+wh*.5,0),Vector3(.012,wh,.058),col,r)
		for sz in [-1.0,1.0]:
			b.box(pos+r*Vector3(0,ft+wh*.5,sz*.024),Vector3(len_x-.024,wh,.01),col,r)
		var iw:float=len_x-.024
		if mode==0:
			var bw:float=minf(.034,iw*.23)
			for sx in [-1.0,0.0,1.0]:
				b.box(pos+r*Vector3(sx*iw*.27,ft+.014,0),Vector3(bw,.028,.03),c1 if sx<0.0 else (c2 if sx>0.0 else TOY_YELLOW),r)
			b.cone(pos+r*Vector3(0,ft+.042,0),Vector3(bw*1.25,.028,.03),TOY_RED,r)
		elif mode==1:
			for sx in [-1.0,1.0]:
				b.cyl(pos+r*Vector3(sx*iw*.2,ft+.013,0),Vector3(.026,.034,.026),WOOD_HONEY,r*Basis(Vector3.RIGHT,PI*.5))
		else:
			b.box(pos+r*Vector3(-iw*.2,ft+.015,0),Vector3(iw*.28,.03,.03),c1,r)
			b.box(pos+r*Vector3(iw*.2,ft+.015,0),Vector3(iw*.28,.03,.03),c2,r)

	# 老式相机（5 件）
	var camera_box:=func(base:Vector3,body:String,metal:String,r:Basis)->void:
		var rz:Basis=r*Basis(Vector3.RIGHT,PI*.5)
		b.box(base+r*Vector3(0,.065,0),Vector3(.22,.13,.11),body,r)
		b.cyl(base+r*Vector3(0,.068,.085),Vector3(.095,.07,.095),metal,rz)
		b.cyl(base+r*Vector3(0,.068,.122),Vector3(.07,.012,.07),GLASS_TEAL,rz)
		b.box(base+r*Vector3(-.03,.15,-.01),Vector3(.1,.04,.06),body,r)
		b.box(base+r*Vector3(0,.132,.056),Vector3(.2,.012,.008),BRASS,r)

	# 积木城堡：底板、双塔圆锥红顶、双柱真门洞与吊起的栅杆、雉堞、小旗与前院散件。
	var m_castle:=func(base:Vector3,w:float,d:float,tower_h:float,r:Basis,big:bool)->void:
		var bt:float=.02
		b.box(base+r*Vector3(0,.01,0),Vector3(w,bt,d),WOOD_PALE,r)
		var tx:float=w*.5-.055 if big else w*.5-.048
		var td:float=.09 if big else .078
		for sx in [-1.0,1.0]:
			b.cyl(base+r*Vector3(sx*tx,bt+tower_h*.5,0),Vector3(td,tower_h,td),CREAM_PAINT,r)
			if big:
				b.cyl(base+r*Vector3(sx*tx,bt+tower_h+.009,0),Vector3(td+.012,.018,td+.012),WOOD_PALE,r)
			var roof_y:float=bt+tower_h+(.018 if big else 0.0)
			b.cone(base+r*Vector3(sx*tx,roof_y+.0325 if big else roof_y+.0275,0),Vector3(td+.02,.065 if big else .055,td+.02),TOY_RED,r)
		var jw:float=.024
		var jx:float=.036 if not big else .036
		var jh:float=.12 if big else .068
		for sx in [-1.0,1.0]:
			b.box(base+r*Vector3(sx*jx,bt+jh*.5,0),Vector3(jw,jh,.075 if big else .06),CREAM_PAINT,r)
		var lw:float=.10 if big else .15
		b.box(base+r*Vector3(0,bt+jh+.016,0),Vector3(lw,.032 if big else .028,.075 if big else .06),WOOD_HONEY,r)
		for ox in [-.014,0.0,.014]:
			b.rod(base+r*Vector3(ox,bt+.042,0),base+r*Vector3(ox,bt+jh,0),.0045,IRON)
		if big:
			var cw:float=tx-td*.5-jx-jw*.5
			for sx in [-1.0,1.0]:
				var cx0:float=sx*(jx+jw*.5+cw*.5)
				b.box(base+r*Vector3(cx0,bt+.0425,0),Vector3(cw,.085,.06),CREAM_PAINT,r)
				for mx in [-.25,.25]:
					b.box(base+r*Vector3(cx0+mx*cw,bt+.095,0),Vector3(.022,.02,.05),CREAM_PAINT,r)
			# 双坡门楼屋顶：底面精确落在门楼压顶，屋脊在 z=0 相接。
			var ys:float=bt+jh+.032
			var ze:float=.036
			var rise:float=.052
			var slen:float=sqrt(rise*rise+ze*ze)
			var y_ridge:float=ys+rise
			for sx in [-1.0,1.0]:
				var th:float=atan2(rise,sx*ze)
				var nup:Vector3=r*(Basis(Vector3(1,0,0),th)*Vector3(0,.007,0))
				var mid:Vector3=base+r*Vector3(0,(y_ridge+ys)*.5,sx*ze*.5)+nup
				b.box(mid,Vector3(.13,.014,slen+.006),TOY_RED,r*Basis(Vector3(1,0,0),th))
			# 门洞半开木门板，贴一侧门梃留出另一半通道。
			b.box(base+r*Vector3(-.02,bt+.034,.012),Vector3(.008,.068,.03),WOOD_MID,r*Basis(Vector3.UP,.35))
			# 主脊三面小旗（旗杆底插进屋脊，红旗无字）。
			for fx in [-.04,0.0,.04]:
				b.rod(base+r*Vector3(fx,y_ridge-.006,0),base+r*Vector3(fx,y_ridge+.036,0),.004,WOOD_DARK)
				b.box(base+r*Vector3(fx+.013,y_ridge+.026,0),Vector3(.028,.018,.004),TOY_RED,r)
			# 前院散积木与小积木树（都在底板前沿内）。
			b.box(base+r*Vector3(-.085,bt+.012,.07),Vector3(.024,.024,.024),TOY_BLUE,r*Basis(Vector3.UP,.2))
			b.box(base+r*Vector3(-.05,bt+.01,.074),Vector3(.02,.02,.02),TOY_YELLOW,r*Basis(Vector3.UP,-.3))
			b.cyl(base+r*Vector3(.07,bt+.015,.068),Vector3(.02,.03,.02),WOOD_DARK,r)
			b.cone(base+r*Vector3(.07,bt+.062,.068),Vector3(.055,.064,.055),TOY_GREEN,r)
		else:
			for mx in [-.05,0.0,.05]:
				b.box(base+r*Vector3(mx,bt+jh+.04,0),Vector3(.026,.024,.056),CREAM_PAINT,r)
			b.box(base+r*Vector3(0,bt+.012,d*.32),Vector3(.026,.024,.026),TOY_BLUE,r*Basis(Vector3.UP,.25))

	# 窗台小景：压低高度、收薄进深，留出木窗台吃光面。
	var sill_prop:=func(style:int,variant:int,base:Vector3,r:Basis)->void:
		var jx:float=(variant%3-1)*.025
		var yaw:float=(variant%5-2)*.09
		var bp:Vector3=base+r*Vector3(jx,0,0)
		var rr:Basis=r*Basis(Vector3.UP,yaw)
		match style:
			0:
				pot_plant.call(bp,.11,.2,CLAY if zone%2==0 else CERAMIC,LEAF,rr)
			1:
				tin.call(bp+r*Vector3(-.055,0,0),.095,.15,acc,BRASS,PAPER,rr)
				b.cyl(bp+r*Vector3(.075,0,0)+Vector3(0,.045,0),Vector3(.08,.09,.08),CERAMIC,rr)
			2:
				b.box(bp+r*Vector3(0,.012,0),Vector3(.25,.024,.11),WOOD_PALE,rr)
				b.soft(bp+r*Vector3(-.07,.048,0),Vector3(.06,.048,.075),fab,rr)
				b.cyl(bp+r*Vector3(0,.045,0),Vector3(.055,.045,.055),CERAMIC,rr)
				b.soft(bp+r*Vector3(.07,.048,0),Vector3(.06,.048,.075),acc,rr)
			3:
				parcel.call(bp+r*Vector3(-.065,0,0),.14,.1,.1,PAPER,trim,rr)
				jar.call(bp+r*Vector3(.11,0,0),.085,.17,GLASS_TEAL,WOOD_DARK,rr)
			4:
				slabs.call(bp+r*Vector3(-.03,0,0),.2,.11,.11,PAPER,acc,CREAM_PAINT,rr)
				b.cyl(bp+r*Vector3(.13,.045,0),Vector3(.075,.09,.075),CERAMIC,rr)
			5:
				b.box(bp+r*Vector3(0,.012,0),Vector3(.26,.024,.11),WOOD_HONEY,rr)
				loaf.call(bp+r*Vector3(-.06,.024,0),.11,.065,.085,WOOD_HONEY,PAPER,rr)
				loaf.call(bp+r*Vector3(.065,.024,0),.1,.058,.08,WOOD_MID,PAPER,rr)
			6:
				jar.call(bp+r*Vector3(-.06,0,0),.095,.18,CERAMIC,BRASS,rr)
				b.cyl(bp+r*Vector3(.08,.05,0),Vector3(.08,.1,.08),CERAMIC,rr)
			7:
				b.box(bp+r*Vector3(0,.012,0),Vector3(.25,.024,.11),CERAMIC,rr)
				b.soft(bp+r*Vector3(0,.018,.012),Vector3(.21,.022,.085),GLASS_TEAL,rr)
				b.soft(bp+r*Vector3(-.01,.054,0),Vector3(.14,.05,.05),STEEL_DARK,rr)
				b.cone(bp+r*Vector3(.085,.055,0),Vector3(.06,.055,.018),STEEL_DARK,rr*Basis(Vector3(0,0,1),-PI*.5))
			8:
				b.box(bp+r*Vector3(0,.01,0),Vector3(.26,.02,.11),WOOD_DARK,rr)
				parcel.call(bp+r*Vector3(.02,.02,0),.16,.085,.095,PAPER,BRASS_DARK,rr)
			9:
				slabs.call(bp+r*Vector3(0,0,0),.18,.08,.105,CERAMIC,PAPER,CERAMIC,rr)
				b.box(bp+r*Vector3(0,.088,0),Vector3(.2,.016,.11),WOOD_PALE,rr)
			10:
				b.cyl(bp+r*Vector3(0,.03,0),Vector3(.11,.06,.11),WOOD_HONEY,rr)
				b.cyl(bp+r*Vector3(0,.062,0),Vector3(.118,.014,.118),WOOD_DARK,rr)
				b.cyl(bp+r*Vector3(-.022,.082,.01),Vector3(.052,.04,.052),acc,rr)
				b.cone(bp+r*Vector3(.026,.095,-.012),Vector3(.05,.06,.05),CLAY,rr)
			11:
				sack.call(bp+r*Vector3(-.04,0,0),.12,.13,.1,BURLAP,trim,rr)
				b.box(bp+r*Vector3(.085,.018,.015),Vector3(.07,.036,.06),WOOD_HONEY,rr)
				b.rod(bp+r*Vector3(.085,.03,.015),bp+r*Vector3(.13,.11,-.01),.008,WOOD_DARK)
			12:
				b.box(bp+r*Vector3(-.04,.014,0),Vector3(.17,.028,.11),PAPER,rr*Basis(Vector3.UP,.05))
				b.box(bp+r*Vector3(-.035,.04,0),Vector3(.16,.024,.105),fab,rr*Basis(Vector3.UP,-.04))
				b.cyl(bp+r*Vector3(.105,.05,0),Vector3(.065,.1,.065),CERAMIC,rr)
				b.rod(bp+r*Vector3(.095,.07,0),bp+r*Vector3(.085,.19,.01),.007,WOOD_DARK)
				b.rod(bp+r*Vector3(.11,.07,0),bp+r*Vector3(.125,.18,-.01),.007,WOOD_MID)
			13:
				b.box(bp+r*Vector3(-.055,.095,0),Vector3(.13,.19,.022),WOOD_DARK,rr*Basis(Vector3(1,0,0),-.14))
				b.box(bp+r*Vector3(-.055,.095,.01),Vector3(.095,.15,.024),GLASS_TEAL,rr*Basis(Vector3(1,0,0),-.14))
				b.cyl(bp+r*Vector3(.095,.03,0),Vector3(.07,.06,.07),IRON,rr)
				b.cyl(bp+r*Vector3(.095,.065,0),Vector3(.074,.012,.074),BRASS,rr)
			14:
				# 25 号窗台微缩三款轮换：统一底 y=1.215、高 ≤.18、local x∈[-.14,.14]、local z∈[-.068,.068]。
				var v14:int=(variant+int(variant/11.0))%3
				if v14==0:
					b.box(base+r*Vector3(0,.008,0),Vector3(.24,.016,.11),WOOD_MID,r)
					for sz in [-1.0,1.0]:
						b.box(base+r*Vector3(0,.022,sz*.036),Vector3(.24,.012,.012),IRON,r)
					m_loco.call(base+r*Vector3(0,.028,0),.68,TOY_RED,TOY_GREEN,TOY_CREAM,r,false)
				elif v14==1:
					m_wagon.call(base+r*Vector3(-.048,0,0),.11,.05,TOY_RED,TOY_BLUE,TOY_YELLOW,r,2)
					b.cone(base+r*Vector3(.095,.025,-.012),Vector3(.052,.05,.052),WOOD_HONEY,r)
					b.cyl(base+r*Vector3(.095,.058,-.012),Vector3(.016,.028,.016),TOY_RED,r)
					b.box(base+r*Vector3(.095,.014,.044),Vector3(.028,.028,.028),TOY_BLUE,r)
				else:
					b.box(base+r*Vector3(0,.008,0),Vector3(.25,.016,.11),WOOD_MID,r)
					for sz in [-1.0,1.0]:
						b.box(base+r*Vector3(0,.022,sz*.036),Vector3(.25,.012,.012),IRON,r)
					m_loco.call(base+r*Vector3(-.048,.028,0),.56,TOY_CREAM,TOY_RED,TOY_GREEN,r,false)
					var rcz:Basis=r*Basis(Vector3.RIGHT,PI*.5)
					for ox in [.054,.11]:
						for sz in [-1.0,1.0]:
							b.cyl(base+r*Vector3(ox,.045,sz*.036),Vector3(.034,.012,.034),IRON,rcz)
					b.box(base+r*Vector3(.082,.056,0),Vector3(.11,.034,.058),TOY_GREEN,r)
					b.box(base+r*Vector3(.06,.084,0),Vector3(.024,.022,.03),TOY_RED,r)
					b.box(base+r*Vector3(.1,.084,0),Vector3(.024,.022,.03),TOY_CREAM,r)
					b.rod(base+r*Vector3(0,.048,0),base+r*Vector3(.035,.048,0),.005,IRON)
			_:
				# 洗衣房专属：折叠方巾或洗涤剂瓶，绝无饮食杂物。
				if variant%2==0:
					folded.call(bp,.17,.105,.1,fab,acc,rr)
				else:
					jar.call(bp,.095,.19,fab if variant%4==1 else acc,STEEL,rr)

	# ==================== Shop：柜台收边与顶部储物 ====================
	b.use("Shop")
	if zone==27:
		b.box(Vector3(cx,.134,1.958),Vector3(3.38,.03,.012),STEEL)
		for ox in [-1.45,-.95,.95,1.45]:
			b.box(Vector3(cx+ox,.134,1.96),Vector3(.026,.058,.016),STEEL_DARK)
		for sx in [-1.0,1.0]:
			b.box(Vector3(cx+sx*1.792,.2,1.76),Vector3(.016,.12,.11),STEEL)
	else:
		# 踢脚铜护条、护条卡扣、侧板铜角件与端板框线（均在柜台碰撞体内，贴实侧板）。
		b.box(Vector3(cx-.005,.088,2.014),Vector3(3.78,.034,.012),BRASS)
		for ox in [-1.72,-.86,0.0,.86,1.72]:
			b.box(Vector3(cx-.005+ox,.088,2.021),Vector3(.026,.058,.014),BRASS_DARK)
		for sx in [-1.0,1.0]:
			var bx:float=cx-.005+sx*2.031
			b.box(Vector3(bx,.77,1.965),Vector3(.016,.13,.06),BRASS_DARK)
			b.box(Vector3(bx,.16,1.965),Vector3(.016,.13,.06),BRASS_DARK)
			var px:float=cx-.005+sx*2.03
			b.box(Vector3(px,.46,1.6),Vector3(.016,.54,.034),WOOD_PALE if zone==24 else wood)
			b.box(Vector3(px,.46,1.88),Vector3(.016,.54,.034),WOOD_PALE if zone==24 else wood)
			b.box(Vector3(px,.2,1.74),Vector3(.016,.034,.28),WOOD_PALE if zone==24 else wood)
			b.box(Vector3(px,.72,1.74),Vector3(.016,.034,.28),WOOD_PALE if zone==24 else wood)

	if zone!=27:
		# 后架顶板（顶面 y=2.53，深 z .09～.39）上的店主储物组。
		match zone:
			6:
				crate.call(Vector3(cx-1.32,2.53,.24),.36,.14,.22,WOOD_MID,Basis.IDENTITY)
				folded.call(Vector3(cx-1.32,2.56,.24),.28,.17,.14,fab,PAPER,Basis.IDENTITY)
				jar.call(Vector3(cx+1.12,2.53,.24),.15,.24,CLAY,CERAMIC,Basis.IDENTITY)
				jar.call(Vector3(cx+1.38,2.53,.24),.13,.2,CERAMIC,WOOD_DARK,Basis.IDENTITY)
			7:
				tin.call(Vector3(cx-1.4,2.53,.24),.2,.26,acc,BRASS,PAPER,Basis.IDENTITY)
				tin.call(Vector3(cx-1.1,2.53,.24),.17,.2,trim,BRASS,PAPER,Basis.IDENTITY)
				kettle.call(Vector3(cx+1.24,2.53,.24),.19,CERAMIC,BRASS,Basis.IDENTITY)
			8:
				folded.call(Vector3(cx-1.3,2.53,.24),.3,.21,.14,fab,CERAMIC,Basis.IDENTITY)
				crate.call(Vector3(cx+1.22,2.53,.24),.34,.13,.22,WOOD_HONEY,Basis.IDENTITY)
				b.box(Vector3(cx+1.22,2.62,.24),Vector3(.26,.12,.14),WOOD_MID,Basis.IDENTITY)
				b.cyl(Vector3(cx+1.13,2.7,.24),Vector3(.07,.04,.07),fab,Basis.IDENTITY)
				b.cyl(Vector3(cx+1.28,2.7,.24),Vector3(.07,.04,.07),CERAMIC,Basis.IDENTITY)
			9:
				crate.call(Vector3(cx-1.28,2.53,.24),.38,.16,.23,WOOD_MID,Basis.IDENTITY)
				parcel.call(Vector3(cx-1.28,2.56,.24),.22,.15,.15,PAPER,acc,Basis.IDENTITY)
				jar.call(Vector3(cx+1.16,2.53,.24),.15,.23,GLASS_TEAL,WOOD_DARK,Basis.IDENTITY)
				tin.call(Vector3(cx+1.42,2.53,.24),.12,.17,BRASS,IRON,PAPER,Basis.IDENTITY)
			10:
				crate.call(Vector3(cx-1.3,2.53,.24),.38,.15,.23,WOOD_HONEY,Basis.IDENTITY)
				b.box(Vector3(cx-1.3,2.6,.24),Vector3(.3,.08,.15),WOOD_MID,Basis.IDENTITY)
				loaf.call(Vector3(cx-1.3,2.64,.24),.16,.09,.15,WOOD_HONEY,PAPER,Basis.IDENTITY)
				sack.call(Vector3(cx+1.1,2.53,.24),.18,.2,.16,PAPER,WOOD_HONEY,Basis.IDENTITY)
				sack.call(Vector3(cx+1.36,2.53,.24),.15,.17,.14,PAPER,WOOD_HONEY,Basis.IDENTITY)
			11:
				tin.call(Vector3(cx-1.4,2.53,.24),.2,.25,trim,BRASS,PAPER,Basis.IDENTITY)
				tin.call(Vector3(cx-1.1,2.53,.24),.17,.19,acc,BRASS,PAPER,Basis.IDENTITY)
				kettle.call(Vector3(cx+1.25,2.53,.24),.2,BRASS,IRON,Basis.IDENTITY)
			12:
				crate.call(Vector3(cx-1.3,2.53,.24),.38,.15,.23,acc,Basis.IDENTITY)
				b.soft(Vector3(cx-1.3,2.64,.24),Vector3(.3,.16,.17),GLASS_TEAL,Basis.IDENTITY)
				b.soft(Vector3(cx-1.3,2.74,.24),Vector3(.16,.04,.06),STEEL_DARK,Basis.IDENTITY)
				lantern.call(Vector3(cx+1.12,2.53,.24),.14,STEEL_DARK,Basis.IDENTITY)
				jar.call(Vector3(cx+1.38,2.53,.24),.14,.21,GLASS_TEAL,STEEL,Basis.IDENTITY)
			13:
				crate.call(Vector3(cx-1.3,2.53,.24),.36,.14,.22,WOOD_MID,Basis.IDENTITY)
				parcel.call(Vector3(cx-1.3,2.56,.24),.24,.15,.16,PAPER,BRASS_DARK,Basis.IDENTITY)
				tin.call(Vector3(cx+1.12,2.53,.24),.15,.2,trim,BRASS,PAPER,Basis.IDENTITY)
				jar.call(Vector3(cx+1.38,2.53,.24),.13,.22,CERAMIC,WOOD_DARK,Basis.IDENTITY)
			14:
				crate.call(Vector3(cx-1.3,2.53,.24),.36,.14,.22,WOOD_MID,Basis.IDENTITY)
				b.soft(Vector3(cx-1.3,2.63,.24),Vector3(.26,.14,.15),CERAMIC,Basis.IDENTITY)
				jar.call(Vector3(cx+1.1,2.53,.24),.15,.25,CERAMIC,WOOD_DARK,Basis.IDENTITY)
				jar.call(Vector3(cx+1.37,2.53,.24),.13,.21,CERAMIC,WOOD_DARK,Basis.IDENTITY)
			15:
				sack.call(Vector3(cx-1.38,2.53,.24),.18,.21,.16,BURLAP,WOOD_DARK,Basis.IDENTITY)
				sack.call(Vector3(cx-1.1,2.53,.24),.16,.18,.14,BURLAP,WOOD_DARK,Basis.IDENTITY)
				crate.call(Vector3(cx+1.24,2.53,.24),.34,.16,.22,WOOD_MID,Basis.IDENTITY)
			16:
				crate.call(Vector3(cx-1.3,2.53,.24),.36,.14,.22,WOOD_MID,Basis.IDENTITY)
				for ox in [-.08,0.0,.08]:
					b.cone(Vector3(cx-1.3+ox,2.635,.24),Vector3(.05,.15,.05),CLAY,Basis(Vector3(0,0,1),PI))
				jar.call(Vector3(cx+1.18,2.53,.24),.15,.22,GLASS_TEAL,WOOD_DARK,Basis.IDENTITY)
			17:
				crate.call(Vector3(cx-1.3,2.53,.24),.36,.14,.22,WOOD_HONEY,Basis.IDENTITY)
				for ox in [-.09,0.0,.09]:
					b.cyl(Vector3(cx-1.3+ox,2.625,.24),Vector3(.095,.13,.095),acc,Basis.IDENTITY)
				jar.call(Vector3(cx+1.16,2.53,.24),.15,.24,GLASS_WARM,BRASS,Basis.IDENTITY)
				jar.call(Vector3(cx+1.4,2.53,.24),.12,.18,CERAMIC,WOOD_DARK,Basis.IDENTITY)
			18:
				sack.call(Vector3(cx-1.38,2.53,.24),.19,.21,.16,BURLAP,WOOD_DARK,Basis.IDENTITY)
				sack.call(Vector3(cx-1.12,2.53,.24),.16,.18,.14,BURLAP,WOOD_DARK,Basis.IDENTITY)
				crate.call(Vector3(cx+1.24,2.53,.24),.34,.15,.22,WOOD_DARK,Basis.IDENTITY)
			20:
				jar.call(Vector3(cx-1.42,2.53,.24),.15,.24,GLASS_WARM,BRASS,Basis.IDENTITY)
				jar.call(Vector3(cx-1.15,2.53,.24),.14,.2,GLASS_WARM,BRASS,Basis.IDENTITY)
				kettle.call(Vector3(cx+1.24,2.53,.24),.21,BRASS,IRON,Basis.IDENTITY)
			21:
				folded.call(Vector3(cx-1.3,2.53,.24),.28,.2,.12,fab,acc,Basis.IDENTITY)
				tin.call(Vector3(cx-1.06,2.53,.24),.14,.2,trim,WOOD_DARK,PAPER,Basis.IDENTITY)
				kettle.call(Vector3(cx+1.24,2.53,.24),.2,IRON,BRASS,Basis.IDENTITY)
			22:
				crate.call(Vector3(cx-1.3,2.53,.24),.34,.15,.23,WOOD_MID,Basis.IDENTITY)
				for ox in [-.08,0.0,.08]:
					b.cyl(Vector3(cx-1.3+ox,2.68,.24),Vector3(.07,.24,.07),PAPER,Basis.IDENTITY)
				crate.call(Vector3(cx+1.24,2.53,.24),.34,.16,.22,WOOD_MID,Basis.IDENTITY)
			23:
				crate.call(Vector3(cx-1.3,2.53,.24),.36,.14,.22,WOOD_MID,Basis.IDENTITY)
				b.cyl(Vector3(cx-1.37,2.64,.24),Vector3(.11,.16,.11),CLAY,Basis.IDENTITY)
				b.cyl(Vector3(cx-1.21,2.625,.24),Vector3(.1,.13,.1),CLAY,Basis.IDENTITY)
				jar.call(Vector3(cx+1.14,2.53,.24),.14,.23,BRASS,WOOD_DARK,Basis.IDENTITY)
				tin.call(Vector3(cx+1.4,2.53,.24),.12,.17,acc,BRASS,PAPER,Basis.IDENTITY)
			24:
				slabs.call(Vector3(cx-1.3,2.53,.24),.3,.15,.2,PAPER,acc,CERAMIC,Basis.IDENTITY)
				jar.call(Vector3(cx+1.1,2.53,.24),.14,.26,STEEL,acc,Basis.IDENTITY)
				jar.call(Vector3(cx+1.36,2.53,.24),.13,.22,CERAMIC,acc,Basis.IDENTITY)
			25:
				# 顶架左段木轨三连列（红精版车头+绿积木车+奶黄圆木车），右段积木水塔与图案道口叉牌。
				var tr_h:float=m_track.call(Vector3(cx-0.65,2.53,.24),Basis.IDENTITY,1.3)
				m_loco.call(Vector3(cx-.33,tr_h,.24),1.1,TOY_RED,TOY_GREEN,TOY_CREAM,Basis.IDENTITY,true)
				m_wagon.call(Vector3(cx-.69,tr_h,.24),.28,.07,TOY_GREEN,TOY_RED,TOY_BLUE,Basis.IDENTITY,0)
				m_wagon.call(Vector3(cx-1.03,tr_h,.24),.25,.065,TOY_CREAM,TOY_RED,TOY_GREEN,Basis.IDENTITY,1)
				b.rod(Vector3(cx-.92,tr_h+.035,.24),Vector3(cx-.81,tr_h+.035,.24),.007,IRON)
				b.rod(Vector3(cx-.56,tr_h+.035,.24),Vector3(cx-.44,tr_h+.035,.24),.007,IRON)
				var tx0:float=cx+1.04
				for ox in [-.065,0.065]:
					for oz in [-.05,0.05]:
						b.box(Vector3(tx0+ox,2.6,.24+oz),Vector3(.024,.14,.024),WOOD_MID,Basis.IDENTITY)
				for zb in [.178,.302]:
					b.rod(Vector3(tx0-.065,2.535,zb),Vector3(tx0+.065,2.665,zb),.006,WOOD_DARK)
				b.box(Vector3(tx0,2.68,.24),Vector3(.2,.02,.16),WOOD_DARK,Basis.IDENTITY)
				b.cyl(Vector3(tx0,2.74,.24),Vector3(.15,.1,.15),WOOD_HONEY,Basis.IDENTITY)
				for yb in [2.715,2.765]:
					b.cyl(Vector3(tx0,yb,.24),Vector3(.156,.014,.156),BRASS,Basis.IDENTITY)
				b.cone(Vector3(tx0,2.8125,.24),Vector3(.17,.045,.17),TOY_RED,Basis.IDENTITY)
				var sg_x:float=cx+1.47
				b.box(Vector3(sg_x,2.54,.24),Vector3(.08,.02,.08),WOOD_DARK,Basis.IDENTITY)
				b.box(Vector3(sg_x,2.66,.24),Vector3(.024,.24,.024),WOOD_HONEY,Basis.IDENTITY)
				b.box(Vector3(sg_x,2.76,.24),Vector3(.19,.028,.018),TOY_RED,Basis(Vector3(0,0,1),.65))
				b.box(Vector3(sg_x,2.76,.24),Vector3(.19,.028,.018),TOY_CREAM,Basis(Vector3(0,0,1),-.65))
				b.cyl(Vector3(sg_x,2.76,.252),Vector3(.028,.012,.028),BRASS,Basis(Vector3.RIGHT,PI*.5))
			26:
				camera_box.call(Vector3(cx-1.3,2.53,.24),trim,BRASS_DARK,Basis.IDENTITY)
				books.call(Vector3(cx+1.22,2.53,.24),.28,.21,trim,WOOD_DARK,acc,Basis.IDENTITY)
			28:
				for i in range(3):
					b.cyl(Vector3(cx-1.34,2.5675+i*.073,.24),Vector3(.11-i*.004,.075,.11-i*.004),CREAM_PAINT,Basis.IDENTITY)
				b.cyl(Vector3(cx-1.34,2.758,.24),Vector3(.115,.018,.115),acc,Basis.IDENTITY)
				tin.call(Vector3(cx+1.12,2.53,.24),.16,.23,acc,BRASS,PAPER,Basis.IDENTITY)
				jar.call(Vector3(cx+1.38,2.53,.24),.13,.2,GLASS_WARM,WOOD_DARK,Basis.IDENTITY)

	if zone==25:
		# 主台面左中双孔木拱桥组（避左木轨圈 ≤1.55 与 Work 包络 ≥2.45），右窄位积木压路机（避油漆罐 ≥3.52）。
		for px in [1.68,1.90,2.12]:
			b.box(Vector3(px,.985,1.75),Vector3(.04,.13,.3),WOOD_MID,Basis.IDENTITY)
		for sc in [1.79,2.01]:
			for side in [-1.0,1.0]:
				b.box(Vector3(sc+side*.068,1.0325,1.75),Vector3(.06,.035,.28),WOOD_HONEY,Basis.IDENTITY)
		b.box(Vector3(1.90,1.065,1.75),Vector3(.48,.03,.32),WOOD_PALE,Basis.IDENTITY)
		for zp in [1.60,1.90]:
			b.box(Vector3(1.90,1.094,zp),Vector3(.48,.028,.018),TOY_RED,Basis.IDENTITY)
		var br_t:float=m_track.call(Vector3(1.90,1.08,1.75),Basis.IDENTITY,.44)
		m_loco.call(Vector3(1.80,br_t,1.75),.6,TOY_RED,TOY_GREEN,TOY_CREAM,Basis.IDENTITY,false)
		m_wagon.call(Vector3(2.02,br_t,1.75),.11,.04,TOY_GREEN,TOY_CREAM,TOY_RED,Basis.IDENTITY,2)
		b.rod(Vector3(1.85,br_t+.028,1.75),Vector3(1.98,br_t+.028,1.75),.006,IRON)
		b.box(Vector3(2.26,.965,1.66),Vector3(.12,.09,.12),TOY_CREAM,Basis.IDENTITY)
		b.box(Vector3(2.26,1.045,1.66),Vector3(.09,.07,.09),TOY_BLUE,Basis.IDENTITY)
		b.cone(Vector3(2.26,1.11,1.66),Vector3(.12,.06,.12),TOY_RED,Basis.IDENTITY)
		b.cyl(Vector3(2.26,.94,1.85),Vector3(.026,.04,.026),WOOD_DARK,Basis.IDENTITY)
		b.cone(Vector3(2.26,.99,1.85),Vector3(.1,.07,.1),TOY_GREEN,Basis.IDENTITY)
		b.cone(Vector3(2.26,1.0425,1.85),Vector3(.075,.065,.075),LEAF,Basis.IDENTITY)
		# 圆滚轮压路机：滚筒在左，两侧外伸叉臂接轮毂，机箱与后轮在滚筒后方，几何互不穿插。
		var rrz:Basis=Basis(Vector3.RIGHT,PI*.5)
		b.cyl(Vector3(3.15,1.03,1.72),Vector3(.22,.14,.22),TOY_YELLOW,rrz)
		for zh in [1.642,1.798]:
			b.cyl(Vector3(3.15,1.03,zh),Vector3(.06,.022,.06),BRASS,rrz)
		for zf in [1.625,1.815]:
			b.box(Vector3(3.225,1.02,zf),Vector3(.15,.024,.012),TOY_GREEN,Basis.IDENTITY)
		b.rod(Vector3(3.27,1.018,1.625),Vector3(3.27,1.018,1.815),.007,TOY_GREEN)
		b.cyl(Vector3(3.33,.965,1.645),Vector3(.09,.02,.09),IRON,rrz)
		b.cyl(Vector3(3.33,.965,1.795),Vector3(.09,.02,.09),IRON,rrz)
		b.rod(Vector3(3.33,.965,1.645),Vector3(3.33,.965,1.795),.006,IRON)
		b.box(Vector3(3.33,.98,1.72),Vector3(.03,.03,.04),TOY_GREEN,Basis.IDENTITY)
		b.box(Vector3(3.325,1.0175,1.72),Vector3(.06,.045,.13),TOY_GREEN,Basis.IDENTITY)
		b.box(Vector3(3.325,1.08,1.72),Vector3(.07,.08,.12),TOY_CREAM,Basis.IDENTITY)
		b.cyl(Vector3(3.325,1.13,1.70),Vector3(.02,.02,.02),BRASS,Basis.IDENTITY)
		b.box(Vector3(3.10,.935,1.885),Vector3(.03,.03,.03),TOY_RED,Basis(Vector3.UP,.2))
		b.box(Vector3(3.155,.935,1.885),Vector3(.03,.03,.03),TOY_GREEN,Basis(Vector3.UP,-.25))

	# ==================== Back：过道侧裸墙层板 + 挂杆 ====================
	b.use("Back")
	var o_b:=Vector3(gx,0.0,.075)
	var r_b:=Basis.IDENTITY
	var yt_b:float=1.66
	shelf_unit.call(o_b,r_b,.84,yt_b,wood,WOOD_DARK if zone!=27 else trim)
	peg_rail.call(o_b,r_b,.84,2.3,wood)
	var pk_l:Vector3=o_b+r_b*Vector3(-.252,2.3,.165)
	var pk_r:Vector3=o_b+r_b*Vector3(.252,2.3,.165)
	match zone:
		6:
			jar.call(o_b+r_b*Vector3(-.22,yt_b,.245),.11,.17,CLAY,CERAMIC,r_b)
			folded.call(o_b+r_b*Vector3(.18,yt_b,.245),.24,.15,.13,fab,PAPER,r_b)
			peg_cloth.call(pk_l,.23,.24,fab,CREAM_PAINT,r_b)
			peg_tool.call(pk_r,.07,.06,.03,WOOD_DARK,STEEL,r_b)
		7:
			books.call(o_b+r_b*Vector3(-.18,yt_b,.245),.22,.14,WOOD_DARK,acc,WOOD_HONEY,r_b)
			mug.call(o_b+r_b*Vector3(.24,yt_b,.245),.085,.11,CERAMIC,TEA_DARK,r_b)
			peg_cloth.call(pk_l,.22,.23,CERAMIC,acc,r_b)
			peg_tool.call(pk_r,.05,.12,.02,WOOD_HONEY,WOOD_PALE,r_b)
		8:
			slabs.call(o_b+r_b*Vector3(-.2,yt_b,.245),.24,.12,.17,WOOD_HONEY,fab,CERAMIC,r_b)
			tin.call(o_b+r_b*Vector3(.22,yt_b,.245),.12,.16,acc,BRASS,PAPER,r_b)
			peg_cloth.call(pk_l,.23,.24,fab,CERAMIC,r_b)
			peg_tool.call(pk_r,.1,.05,.025,WOOD_MID,WOOD_HONEY,r_b)
		9:
			books.call(o_b+r_b*Vector3(-.18,yt_b,.245),.23,.15,trim,acc,WOOD_DARK,r_b)
			mug.call(o_b+r_b*Vector3(.23,yt_b,.245),.09,.11,CREAM_PAINT,COFFEE_DARK,r_b)
			peg_cloth.call(pk_l,.24,.25,fab,trim,r_b)
			peg_tool.call(pk_r,.08,.07,.02,IRON,STEEL,r_b)
		10:
			tin.call(o_b+r_b*Vector3(-.24,yt_b,.245),.13,.17,CREAM_PAINT,WOOD_DARK,PAPER,r_b)
			b.box(o_b+r_b*Vector3(.06,yt_b+.012,.245),Vector3(.24,.024,.17),WOOD_HONEY,r_b)
			mug.call(o_b+r_b*Vector3(.27,yt_b,.245),.08,.1,CERAMIC,COFFEE_DARK,r_b)
			peg_cloth.call(pk_l,.24,.25,PAPER,acc,r_b)
			peg_tool.call(pk_r,.11,.06,.022,WOOD_HONEY,WOOD_PALE,r_b)
		11:
			tin.call(o_b+r_b*Vector3(-.24,yt_b,.245),.13,.18,trim,BRASS,PAPER,r_b)
			mug.call(o_b+r_b*Vector3(.14,yt_b,.245),.09,.12,CERAMIC,COFFEE_DARK,r_b)
			jar.call(o_b+r_b*Vector3(.31,yt_b,.245),.08,.16,BRASS,WOOD_DARK,r_b)
			peg_cloth.call(pk_l,.23,.24,fab,trim,r_b)
			peg_tool.call(pk_r,.07,.06,.04,WOOD_DARK,STEEL,r_b)
		12:
			b.cyl(o_b+r_b*Vector3(-.18,yt_b+.035,.245),Vector3(.25,.07,.25),CERAMIC,r_b)
			b.cyl(o_b+r_b*Vector3(-.18,yt_b+.071,.245),Vector3(.21,.008,.21),GLASS_TEAL,r_b)
			mug.call(o_b+r_b*Vector3(.22,yt_b,.245),.085,.11,acc,PAPER,r_b)
			peg_cloth.call(pk_l,.24,.24,acc,PAPER,r_b)
			peg_tool.call(pk_r,.06,.13,.018,WOOD_DARK,STEEL,r_b)
		13:
			b.box(o_b+r_b*Vector3(-.18,yt_b+.014,.245),Vector3(.25,.028,.18),WOOD_HONEY,r_b)
			tin.call(o_b+r_b*Vector3(.21,yt_b,.245),.12,.16,acc,BRASS,PAPER,r_b)
			parcel.call(o_b+r_b*Vector3(.08,yt_b+.028,.245),.1,.07,.12,PAPER,BRASS_DARK,r_b)
			peg_cloth.call(pk_l,.24,.25,PAPER,acc,r_b)
			peg_tool.call(pk_r,.025,.16,.025,WOOD_DARK,STEEL,r_b)
		14:
			b.box(o_b+r_b*Vector3(-.16,yt_b+.012,.245),Vector3(.3,.024,.19),WOOD_PALE,r_b)
			mug.call(o_b+r_b*Vector3(.23,yt_b,.245),.09,.12,CERAMIC,PAPER,r_b)
			tin.call(o_b+r_b*Vector3(.02,yt_b,.245),.1,.14,CERAMIC,WOOD_DARK,PAPER,r_b)
			peg_cloth.call(pk_l,.23,.24,acc,CREAM_PAINT,r_b)
			peg_tool.call(pk_r,.12,.05,.025,WOOD_DARK,WOOD_MID,r_b)
		15:
			tin.call(o_b+r_b*Vector3(-.24,yt_b,.245),.13,.17,WOOD_MID,BRASS,PAPER,r_b)
			jar.call(o_b+r_b*Vector3(0.0,yt_b,.245),.11,.19,CLAY,WOOD_DARK,r_b)
			folded.call(o_b+r_b*Vector3(.25,yt_b,.245),.2,.15,.11,PAPER,trim,r_b)
			peg_cloth.call(pk_l,.23,.24,fab,WOOD_DARK,r_b)
			peg_tool.call(pk_r,.09,.06,.04,WOOD_HONEY,WOOD_MID,r_b)
		16:
			crate.call(o_b+r_b*Vector3(-.2,yt_b,.245),.28,.12,.18,WOOD_MID,r_b)
			b.cone(o_b+r_b*Vector3(-.23,yt_b+.105,.245),Vector3(.05,.15,.05),CLAY,r_b*Basis(Vector3(0,0,1),PI-.25))
			b.cone(o_b+r_b*Vector3(-.16,yt_b+.105,.245),Vector3(.05,.15,.05),CLAY,r_b*Basis(Vector3(0,0,1),PI+.2))
			tin.call(o_b+r_b*Vector3(.23,yt_b,.245),.11,.15,acc,BRASS,PAPER,r_b)
			peg_cloth.call(pk_l,.24,.25,fab,acc,r_b)
			peg_tool.call(pk_r,.05,.12,.02,WOOD_DARK,STEEL,r_b)
		17:
			crate.call(o_b+r_b*Vector3(-.18,yt_b,.245),.28,.12,.18,WOOD_HONEY,r_b)
			b.cyl(o_b+r_b*Vector3(-.22,yt_b+.085,.245),Vector3(.075,.11,.075),acc,r_b)
			b.cyl(o_b+r_b*Vector3(-.13,yt_b+.08,.245),Vector3(.07,.1,.07),CLAY,r_b)
			folded.call(o_b+r_b*Vector3(.23,yt_b,.245),.2,.15,.11,PAPER,fab,r_b)
			peg_cloth.call(pk_l,.24,.25,fab,acc,r_b)
			peg_tool.call(pk_r,.06,.09,.025,WOOD_HONEY,STEEL,r_b)
		18:
			crate.call(o_b+r_b*Vector3(-.18,yt_b,.245),.3,.12,.19,WOOD_DARK,r_b)
			b.soft(o_b+r_b*Vector3(-.18,yt_b+.08,.245),Vector3(.22,.1,.13),CLAY,r_b)
			lantern.call(o_b+r_b*Vector3(.23,yt_b,.245),.12,BRASS_DARK,r_b)
			peg_cloth.call(pk_l,.23,.24,BURLAP,WOOD_DARK,r_b)
			peg_tool.call(pk_r,.1,.05,.03,WOOD_DARK,IRON,r_b)
		20:
			b.box(o_b+r_b*Vector3(-.18,yt_b+.014,.245),Vector3(.27,.028,.17),CERAMIC,r_b)
			for ox in [-.08,0.0,.08]:
				b.cyl(o_b+r_b*Vector3(-.18+ox,yt_b+.05,.245),Vector3(.05,.05,.05),acc if ox!=0.0 else fab,r_b)
			tin.call(o_b+r_b*Vector3(.23,yt_b,.245),.11,.16,PAPER,BRASS,acc,r_b)
			peg_cloth.call(pk_l,.23,.24,fab,acc,r_b)
			peg_tool.call(pk_r,.09,.07,.018,IRON,STEEL,r_b)
		21:
			b.cyl(o_b+r_b*Vector3(-.22,yt_b+.04,.245),Vector3(.13,.08,.13),CERAMIC,r_b)
			b.cyl(o_b+r_b*Vector3(-.06,yt_b+.035,.245),Vector3(.12,.07,.12),CERAMIC,r_b)
			tin.call(o_b+r_b*Vector3(.21,yt_b,.245),.12,.17,trim,WOOD_DARK,PAPER,r_b)
			peg_cloth.call(pk_l,.22,.23,acc,CREAM_PAINT,r_b)
			peg_tool.call(pk_r,.08,.07,.04,WOOD_HONEY,BURLAP,r_b)
		22:
			b.box(o_b+r_b*Vector3(-.22,yt_b+.018,.245),Vector3(.18,.036,.13),IRON,r_b)
			b.box(o_b+r_b*Vector3(-.22,yt_b+.042,.245),Vector3(.12,.014,.06),TEA_DARK,r_b)
			b.cyl(o_b+r_b*Vector3(.02,yt_b+.06,.245),Vector3(.07,.12,.07),acc,r_b)
			b.rod(o_b+r_b*Vector3(.0,yt_b+.1,.245),o_b+r_b*Vector3(-.02,yt_b+.23,.245),.007,WOOD_DARK)
			b.rod(o_b+r_b*Vector3(.03,yt_b+.1,.245),o_b+r_b*Vector3(.045,yt_b+.22,.245),.007,WOOD_HONEY)
			folded.call(o_b+r_b*Vector3(.26,yt_b,.245),.18,.14,.12,PAPER,fab,r_b)
			peg_cloth.call(pk_l,.23,.24,acc,PAPER,r_b)
			peg_tool.call(pk_r,.03,.15,.016,WOOD_DARK,STEEL,r_b)
		23:
			b.box(o_b+r_b*Vector3(-.2,yt_b+.06,.245),Vector3(.22,.12,.05),PAPER,r_b*Basis(Vector3(1,0,0),-.25))
			tin.call(o_b+r_b*Vector3(.06,yt_b,.245),.12,.15,acc,BRASS,PAPER,r_b)
			jar.call(o_b+r_b*Vector3(.27,yt_b,.245),.1,.18,BRASS,WOOD_DARK,r_b)
			peg_cloth.call(pk_l,.24,.25,fab,acc,r_b)
			peg_tool.call(pk_r,.06,.11,.025,WOOD_DARK,STEEL,r_b)
		24:
			b.box(o_b+r_b*Vector3(-.2,yt_b+.05,.245),Vector3(.22,.1,.15),CERAMIC,r_b)
			b.cyl(o_b+r_b*Vector3(-.2,yt_b+.145,.245),Vector3(.09,.08,.09),PAPER,r_b*Basis(Vector3.RIGHT,PI*.5))
			mug.call(o_b+r_b*Vector3(.2,yt_b,.245),.09,.11,CERAMIC,TEA_DARK,r_b)
			peg_cloth.call(pk_l,.23,.24,acc,PAPER,r_b)
			peg_tool.call(pk_r,.08,.08,.04,IRON,acc,r_b)
		25:
			# 左双塔小城堡，右精版奶黄红车头+两圆木；三 peg 分别挂木鼓、三色木环串、玩具木锤。
			m_castle.call(o_b+r_b*Vector3(-.20,yt_b,.25),.30,.17,.10,r_b,false)
			m_loco.call(o_b+r_b*Vector3(.18,yt_b,.25),.8,TOY_CREAM,TOY_RED,TOY_GREEN,r_b,true)
			for lz0 in [.192,.29]:
				b.cyl(o_b+r_b*Vector3(.32,yt_b+.019,lz0),Vector3(.038,.085,.038),WOOD_HONEY,r_b*Basis(Vector3.RIGHT,PI*.5))
			var dx0:float=gx-.252
			b.cyl(Vector3(dx0,2.125,.245),Vector3(.13,.13,.13),TOY_RED,Basis.IDENTITY)
			b.cyl(Vector3(dx0,2.185,.245),Vector3(.14,.018,.14),TOY_CREAM,Basis.IDENTITY)
			b.cyl(Vector3(dx0,2.065,.245),Vector3(.14,.018,.14),TOY_CREAM,Basis.IDENTITY)
			b.rod(Vector3(dx0-.03,2.305,.245),Vector3(dx0-.03,2.19,.245),.005,PAPER)
			b.rod(Vector3(dx0+.03,2.305,.245),Vector3(dx0+.03,2.19,.245),.005,PAPER)
			b.rod(Vector3(dx0+.06,2.1,.245),Vector3(dx0+.08,2.24,.258),.006,WOOD_HONEY)
			for k in range(3):
				var ry:float=[2.20,2.15,2.10][k]
				var rz:float=[.232,.248,.264][k]
				var rc:String=[TOY_RED,TOY_CREAM,TOY_GREEN][k]
				b.rod(Vector3(gx,2.305,.245),Vector3(gx,ry+.05,rz),.005,PAPER)
				for s in range(6):
					var a0:float=TAU*s/6.0
					var a1:float=TAU*(s+1)/6.0
					b.rod(Vector3(gx+cos(a0)*.05,ry+sin(a0)*.05,rz),Vector3(gx+cos(a1)*.05,ry+sin(a1)*.05,rz),.01,rc)
			var mx0:float=gx+.252
			b.rod(Vector3(mx0,2.305,.245),Vector3(mx0,2.25,.245),.006,PAPER)
			b.box(Vector3(mx0,2.165,.245),Vector3(.028,.19,.028),WOOD_HONEY,Basis.IDENTITY)
			b.box(Vector3(mx0,2.075,.245),Vector3(.15,.06,.06),TOY_RED,Basis.IDENTITY)
			for ex in [-.072,.072]:
				b.box(Vector3(mx0+ex,2.075,.245),Vector3(.012,.064,.064),TOY_CREAM,Basis.IDENTITY)
		26:
			b.box(o_b+r_b*Vector3(-.2,yt_b+.012,.245),Vector3(.24,.024,.18),IRON,r_b)
			b.box(o_b+r_b*Vector3(-.2,yt_b+.026,.245),Vector3(.16,.006,.12),PAPER,r_b)
			tin.call(o_b+r_b*Vector3(.18,yt_b,.245),.1,.11,IRON,STEEL,acc,r_b)
			jar.call(o_b+r_b*Vector3(.31,yt_b,.245),.08,.17,trim,BRASS_DARK,r_b)
			peg_cloth.call(pk_l,.25,.26,trim,IRON,r_b)
			peg_tool.call(pk_r,.05,.08,.04,WOOD_DARK,STEEL,r_b)
		27:
			# 洗衣房：衣刷、皂罐、叠方巾与帆布袋。
			folded.call(o_b+r_b*Vector3(-.2,yt_b,.245),.24,.16,.13,fab,acc,r_b)
			tin.call(o_b+r_b*Vector3(.22,yt_b,.245),.13,.16,CERAMIC,acc,PAPER,r_b)
			peg_cloth.call(pk_l,.24,.25,fab,acc,r_b)
			peg_tool.call(pk_r,.11,.055,.05,WOOD_HONEY,PAPER,r_b)
		28:
			mug.call(o_b+r_b*Vector3(-.22,yt_b,.245),.095,.12,CREAM_PAINT,TEA_DARK,r_b)
			tin.call(o_b+r_b*Vector3(.04,yt_b,.245),.11,.16,acc,BRASS,PAPER,r_b)
			jar.call(o_b+r_b*Vector3(.26,yt_b,.245),.1,.18,GLASS_WARM,WOOD_DARK,r_b)
			peg_cloth.call(pk_l,.23,.24,fab,acc,r_b)
			peg_tool.call(pk_r,.07,.09,.025,STEEL,STEEL_DARK,r_b)

	if zone==27:
		# 熨烫背柜上方的高处晾巾杆：避开 y≤2.405 的灯板，只挂浅色毛巾。
		b.rod(Vector3(1.25,2.78,.22),Vector3(3.85,2.78,.22),.016,STEEL)
		for bx in [1.32,3.78]:
			b.box(Vector3(bx,2.78,.13),Vector3(.04,.09,.11),STEEL_DARK)
			b.rod(Vector3(bx,2.78,.14),Vector3(bx,2.78,.24),.012,STEEL)
		for i in range(3):
			var tx:float=1.95+i*.6
			b.soft(Vector3(tx,2.655,.225),Vector3(.38,.23,.026),[fab,acc,CERAMIC][i],Basis.IDENTITY)
			b.box(Vector3(tx,2.575,.24),Vector3(.31,.014,.008),acc if i!=1 else PAPER,Basis.IDENTITY)

	# ==================== West：壁柱层板、挂画、梁托与窗台 ====================
	b.use("West")
	var o_w:=Vector3(.075,0.0,3.70)
	var r_w:=Basis(Vector3.UP,PI*.5)
	var yt_w:float=1.64
	shelf_unit.call(o_w,r_w,.8,yt_w,wood,WOOD_DARK)
	if zone in [11,25,26]:
		clock_face.call(o_w+r_w*Vector3(0,2.28,.132),.25,BRASS_DARK if zone!=26 else STEEL,r_w)
	else:
		plaque.call(o_w+r_w*Vector3(0,2.28,.132),.34,.3,wood,acc,CREAM_PAINT,zone%5,r_w)
	match zone:
		6:
			kettle.call(o_w+r_w*Vector3(-.17,yt_w,.245),.16,BRASS,BRASS_DARK,r_w)
			pot_plant.call(o_w+r_w*Vector3(.22,yt_w,.245),.11,.19,CERAMIC,LEAF,r_w)
		7:
			kettle.call(o_w+r_w*Vector3(-.15,yt_w,.245),.15,CERAMIC,BRASS,r_w)
			tin.call(o_w+r_w*Vector3(.22,yt_w,.245),.11,.17,acc,BRASS,PAPER,r_w)
		8:
			crate.call(o_w+r_w*Vector3(-.18,yt_w,.245),.28,.13,.2,WOOD_HONEY,r_w)
			b.box(o_w+r_w*Vector3(-.18,yt_w+.075,.245),Vector3(.22,.09,.14),WOOD_MID,r_w)
			b.cyl(o_w+r_w*Vector3(-.18,yt_w+.1425,.245),Vector3(.07,.045,.07),fab,r_w)
			folded.call(o_w+r_w*Vector3(.22,yt_w,.245),.2,.15,.11,fab,CERAMIC,r_w)
		9:
			folded.call(o_w+r_w*Vector3(-.2,yt_w,.245),.24,.17,.12,BURLAP,trim,r_w)
			crate.call(o_w+r_w*Vector3(.2,yt_w,.245),.26,.13,.19,WOOD_MID,r_w)
		10:
			kettle.call(o_w+r_w*Vector3(-.2,yt_w,.245),.16,BRASS,IRON,r_w)
			b.cyl(o_w+r_w*Vector3(.18,yt_w+.033,.245),Vector3(.065,.36,.065),WOOD_HONEY,r_w*Basis(Vector3.BACK,PI*.5))
		11:
			kettle.call(o_w+r_w*Vector3(-.16,yt_w,.245),.17,BRASS,IRON,r_w)
			mug.call(o_w+r_w*Vector3(.23,yt_w,.245),.085,.11,CERAMIC,COFFEE_DARK,r_w)
		12:
			jar.call(o_w+r_w*Vector3(-.21,yt_w,.245),.14,.22,GLASS_TEAL,STEEL,r_w)
			crate.call(o_w+r_w*Vector3(.18,yt_w,.245),.26,.13,.19,acc,r_w)
		13:
			crate.call(o_w+r_w*Vector3(-.17,yt_w,.245),.29,.14,.2,WOOD_MID,r_w)
			parcel.call(o_w+r_w*Vector3(.23,yt_w,.245),.16,.1,.14,PAPER,BRASS_DARK,r_w)
		14:
			jar.call(o_w+r_w*Vector3(-.22,yt_w,.245),.13,.24,CERAMIC,WOOD_DARK,r_w)
			kettle.call(o_w+r_w*Vector3(.16,yt_w,.245),.16,STEEL,WOOD_DARK,r_w)
		15:
			crate.call(o_w+r_w*Vector3(-.17,yt_w,.245),.29,.14,.2,WOOD_HONEY,r_w)
			b.box(o_w+r_w*Vector3(-.17,yt_w+.075,.245),Vector3(.22,.09,.14),WOOD_MID,r_w)
			for ox in [-.07,0.0,.07]:
				b.cyl(o_w+r_w*Vector3(-.17+ox,yt_w+.14,.245),Vector3(.06,.04,.06),trim,r_w)
			tin.call(o_w+r_w*Vector3(.23,yt_w,.245),.12,.17,trim,BRASS,PAPER,r_w)
		16:
			kettle.call(o_w+r_w*Vector3(-.17,yt_w,.245),.17,BRASS,acc,r_w)
			jar.call(o_w+r_w*Vector3(.22,yt_w,.245),.11,.18,GLASS_TEAL,WOOD_DARK,r_w)
		17:
			jar.call(o_w+r_w*Vector3(-.2,yt_w,.245),.14,.24,GLASS_WARM,WOOD_DARK,r_w)
			mug.call(o_w+r_w*Vector3(.16,yt_w,.245),.09,.11,CERAMIC,TEA_DARK,r_w)
			tin.call(o_w+r_w*Vector3(.31,yt_w,.245),.08,.14,acc,BRASS,PAPER,r_w)
		18:
			lantern.call(o_w+r_w*Vector3(-.2,yt_w,.245),.14,BRASS_DARK,r_w)
			jar.call(o_w+r_w*Vector3(.18,yt_w,.245),.13,.21,CLAY,WOOD_DARK,r_w)
		20:
			crate.call(o_w+r_w*Vector3(-.17,yt_w,.245),.28,.13,.19,WOOD_MID,r_w)
			jar.call(o_w+r_w*Vector3(.22,yt_w,.245),.12,.2,GLASS_WARM,BRASS,r_w)
		21:
			kettle.call(o_w+r_w*Vector3(-.16,yt_w,.245),.17,IRON,BRASS,r_w)
			b.cyl(o_w+r_w*Vector3(.2,yt_w+.035,.245),Vector3(.13,.07,.13),CERAMIC,r_w)
			b.cyl(o_w+r_w*Vector3(.2,yt_w+.071,.245),Vector3(.11,.006,.11),TEA_DARK,r_w)
		22:
			books.call(o_w+r_w*Vector3(-.16,yt_w,.245),.22,.15,fab,acc,WOOD_DARK,r_w)
			b.cyl(o_w+r_w*Vector3(.22,yt_w+.045,.245),Vector3(.09,.3,.09),PAPER,r_w*Basis(Vector3.BACK,PI*.5))
		23:
			kettle.call(o_w+r_w*Vector3(-.17,yt_w,.245),.16,BRASS,BRASS_DARK,r_w)
			b.cyl(o_w+r_w*Vector3(.2,yt_w+.05,.245),Vector3(.11,.1,.11),CLAY,r_w)
		24:
			kettle.call(o_w+r_w*Vector3(-.15,yt_w,.245),.16,CERAMIC,acc,r_w)
			tin.call(o_w+r_w*Vector3(.21,yt_w,.245),.11,.17,acc,CERAMIC,PAPER,r_w)
		25:
			# 主展示大积木城堡（双锥红顶塔楼+雉堞+三小红旗+城门+前院散件与小树），右侧短轨小火车。
			m_castle.call(o_w+r_w*Vector3(-.17,yt_w,.245),.38,.20,.22,r_w,true)
			var wtr:float=m_track.call(o_w+r_w*Vector3(.235,yt_w,.245),r_w,.26)
			m_loco.call(o_w+r_w*Vector3(.235,wtr,.245),.75,TOY_RED,TOY_GREEN,TOY_CREAM,r_w,false)
		26:
			tin.call(o_w+r_w*Vector3(-.24,yt_w,.245),.11,.12,IRON,STEEL,PAPER,r_w)
			tin.call(o_w+r_w*Vector3(-.05,yt_w,.245),.1,.1,STEEL_DARK,BRASS,PAPER,r_w)
			var fr:Basis=r_w*Basis(Vector3(1,0,0),-.14)
			var fc:Vector3=o_w+r_w*Vector3(.2,yt_w+.11,.132)
			b.box(fc,Vector3(.16,.22,.024),WOOD_DARK,fr)
			b.box(fc+fr*Vector3(0,0,.012),Vector3(.12,.18,.024),GLASS_TEAL,fr)
		27:
			folded.call(o_w+r_w*Vector3(-.17,yt_w,.245),.24,.18,.13,fab,acc,r_w)
			folded.call(o_w+r_w*Vector3(.18,yt_w,.245),.2,.16,.11,CERAMIC,fab,r_w)
		28:
			for i in range(3):
				b.cyl(o_w+r_w*Vector3(-.2,yt_w+.035+i*.068,.245),Vector3(.11-i*.004,.07,.11-i*.004),CREAM_PAINT,r_w)
			jar.call(o_w+r_w*Vector3(.18,yt_w,.245),.12,.2,GLASS_WARM,BRASS,r_w)

	# 侧墙外露木柱与顶梁的斜托木和铁件（角柱只向室内一侧出托）。
	for pz in [0.12,3.70,7.28]:
		b.box(Vector3(.183,3.1,pz),Vector3(.016,.11,.075),IRON)
		for dz in [-1.0,1.0]:
			if (pz<0.5 and dz<0.0) or (pz>7.0 and dz>0.0):
				continue
			b.rod(Vector3(.19,3.05,pz+dz*.05),Vector3(.19,3.245,pz+dz*.32),.024,wood)
			b.box(Vector3(.19,3.242,pz+dz*.29),Vector3(.06,.03,.11),WOOD_DARK)

	# 西侧两窗：前唇浅色压边 + 每组一簇小物。洗衣房错开等候坐垫上方。
	for zc in [1.912,5.488]:
		b.box(Vector3(.534,1.195,zc),Vector3(.022,.04,2.76),WOOD_PALE)
		var sz:float=zc+(1.10 if zc<3.7 else -1.10)
		if zone==27:
			sz=2.10 if zc<3.7 else 5.80
		sill_prop.call(SILL_STYLE[zone-6],int(round(zc*10.0)),Vector3(.455,1.215,sz),r_w)

	# ==================== East：壁柱层板、挂画、梁托与窗台 ====================
	b.use("East")
	var o_e:=Vector3(11.925,0.0,3.70)
	var r_e:=Basis(Vector3.UP,-PI*.5)
	var yt_e:float=2.08 if zone==27 else 1.70
	var sw_e:float=.64 if zone==27 else .8
	shelf_unit.call(o_e,r_e,sw_e,yt_e,wood,WOOD_DARK if zone!=27 else trim)
	if zone==27:
		plaque.call(o_e+r_e*Vector3(0,2.72,.132),.32,.28,trim,acc,fab,0,r_e)
	elif zone in [11,25,26]:
		clock_face.call(o_e+r_e*Vector3(0,2.32,.132),.24,BRASS_DARK,r_e)
	else:
		plaque.call(o_e+r_e*Vector3(0,2.32,.132),.32,.28,trim,CREAM_PAINT,acc,(zone+2)%5,r_e)
	match zone:
		6:
			folded.call(o_e+r_e*Vector3(-.18,yt_e,.245),.23,.16,.12,fab,PAPER,r_e)
			tin.call(o_e+r_e*Vector3(.21,yt_e,.245),.11,.16,acc,BRASS,PAPER,r_e)
		7:
			tin.call(o_e+r_e*Vector3(-.23,yt_e,.245),.11,.19,trim,BRASS,PAPER,r_e)
			jar.call(o_e+r_e*Vector3(.06,yt_e,.245),.1,.16,CERAMIC,WOOD_DARK,r_e)
		8:
			tin.call(o_e+r_e*Vector3(-.2,yt_e,.245),.11,.16,fab,BRASS,PAPER,r_e)
			jar.call(o_e+r_e*Vector3(.16,yt_e,.245),.11,.19,CERAMIC,WOOD_HONEY,r_e)
		9:
			jar.call(o_e+r_e*Vector3(-.18,yt_e,.245),.12,.2,GLASS_TEAL,BRASS,r_e)
			folded.call(o_e+r_e*Vector3(.19,yt_e,.245),.2,.15,.11,PAPER,trim,r_e)
		10:
			folded.call(o_e+r_e*Vector3(-.19,yt_e,.245),.22,.17,.11,PAPER,WOOD_HONEY,r_e)
			tin.call(o_e+r_e*Vector3(.21,yt_e,.245),.11,.16,CREAM_PAINT,WOOD_DARK,PAPER,r_e)
		11:
			tin.call(o_e+r_e*Vector3(-.23,yt_e,.245),.11,.19,acc,BRASS,PAPER,r_e)
			tin.call(o_e+r_e*Vector3(.02,yt_e,.245),.1,.15,trim,BRASS,PAPER,r_e)
			mug.call(o_e+r_e*Vector3(.25,yt_e,.245),.08,.1,CERAMIC,COFFEE_DARK,r_e)
		12:
			folded.call(o_e+r_e*Vector3(-.2,yt_e,.245),.22,.17,.11,fab,acc,r_e)
			jar.call(o_e+r_e*Vector3(.2,yt_e,.245),.12,.21,GLASS_TEAL,STEEL,r_e)
		13:
			folded.call(o_e+r_e*Vector3(-.19,yt_e,.245),.22,.17,.12,PAPER,trim,r_e)
			tin.call(o_e+r_e*Vector3(.2,yt_e,.245),.11,.16,acc,BRASS,PAPER,r_e)
		14:
			slabs.call(o_e+r_e*Vector3(-.18,yt_e,.245),.24,.12,.16,CERAMIC,PAPER,CERAMIC,r_e)
			jar.call(o_e+r_e*Vector3(.22,yt_e,.245),.1,.19,CERAMIC,WOOD_DARK,r_e)
		15:
			jar.call(o_e+r_e*Vector3(-.19,yt_e,.245),.12,.21,CLAY,WOOD_DARK,r_e)
			tin.call(o_e+r_e*Vector3(.16,yt_e,.245),.11,.16,WOOD_MID,BRASS,PAPER,r_e)
		16:
			crate.call(o_e+r_e*Vector3(-.16,yt_e,.245),.27,.13,.19,WOOD_MID,r_e)
			jar.call(o_e+r_e*Vector3(.22,yt_e,.245),.11,.19,GLASS_TEAL,WOOD_DARK,r_e)
		17:
			folded.call(o_e+r_e*Vector3(-.18,yt_e,.245),.22,.16,.12,fab,PAPER,r_e)
			tin.call(o_e+r_e*Vector3(.2,yt_e,.245),.11,.16,acc,BRASS,PAPER,r_e)
		18:
			folded.call(o_e+r_e*Vector3(-.18,yt_e,.245),.22,.16,.11,BURLAP,WOOD_DARK,r_e)
			tin.call(o_e+r_e*Vector3(.2,yt_e,.245),.11,.16,trim,BRASS,PAPER,r_e)
		20:
			jar.call(o_e+r_e*Vector3(-.2,yt_e,.245),.12,.2,GLASS_WARM,BRASS,r_e)
			tin.call(o_e+r_e*Vector3(.16,yt_e,.245),.1,.15,acc,BRASS,PAPER,r_e)
		21:
			tin.call(o_e+r_e*Vector3(-.19,yt_e,.245),.11,.18,acc,WOOD_DARK,PAPER,r_e)
			jar.call(o_e+r_e*Vector3(.18,yt_e,.245),.12,.22,GLASS_TEAL,CERAMIC,r_e)
		22:
			folded.call(o_e+r_e*Vector3(-.18,yt_e,.245),.22,.16,.11,PAPER,fab,r_e)
			b.cyl(o_e+r_e*Vector3(.2,yt_e+.055,.245),Vector3(.065,.11,.065),acc,r_e)
			b.rod(o_e+r_e*Vector3(.19,yt_e+.1,.245),o_e+r_e*Vector3(.17,yt_e+.24,.245),.007,WOOD_DARK)
		23:
			for ox in [-.06,0.0,.06]:
				b.cyl(o_e+r_e*Vector3(-.2+ox,yt_e+.04,.245),Vector3(.055,.08,.055),CLAY,r_e)
			tin.call(o_e+r_e*Vector3(.2,yt_e,.245),.11,.16,WOOD_HONEY,BRASS,PAPER,r_e)
		24:
			slabs.call(o_e+r_e*Vector3(-.16,yt_e,.245),.22,.12,.17,PAPER,acc,CERAMIC,r_e)
			tin.call(o_e+r_e*Vector3(.21,yt_e,.245),.1,.16,acc,CERAMIC,PAPER,r_e)
		25:
			# 椭圆木轨环岛：弦向定向双轨闭合拼接、按切向摆小三节车，内环积木小山与红绿圆片信号牌。
			var ex_r:float=.24
			var ez_r:float=.062
			var ec_z:float=.24
			for i in range(12):
				var ts:float=TAU*(i+.5)/12.0
				var t0:float=TAU*i/12.0
				var t1:float=TAU*(i+1)/12.0
				var stx:float=-ex_r*sin(ts)
				var stz:float=ez_r*cos(ts)
				var syaw:float=atan2(-stz,stx)
				b.box(o_e+r_e*Vector3(ex_r*cos(ts),yt_e+.01,ec_z+ez_r*sin(ts)),Vector3(.024,.02,.094),WOOD_MID,r_e*Basis(Vector3.UP,syaw))
				for ro in [-1.0,1.0]:
					var rxr:float=ex_r+ro*.036
					var rzr:float=ez_r+ro*.036
					var pa:Vector3=Vector3(rxr*cos(t0),yt_e+.028,ec_z+rzr*sin(t0))
					var pb:Vector3=Vector3(rxr*cos(t1),yt_e+.028,ec_z+rzr*sin(t1))
					var dl:Vector3=pb-pa
					var lyaw:float=atan2(-dl.z,dl.x)
					b.box(o_e+r_e*((pa+pb)*.5),Vector3(dl.length()+.004,.016,.012),IRON,r_e*Basis(Vector3.UP,lyaw))
			var er_t:float=yt_e+.036
			var e_r1:Basis=r_e*Basis(Vector3.UP,atan2(-ez_r*cos(2.12),-ex_r*sin(2.12)))
			var e_r2:Basis=r_e*Basis(Vector3.UP,atan2(-ez_r*cos(1.57),-ex_r*sin(1.57)))
			var e_r3:Basis=r_e*Basis(Vector3.UP,atan2(-ez_r*cos(1.02),-ex_r*sin(1.02)))
			var ep1:Vector3=o_e+r_e*Vector3(ex_r*cos(2.12),er_t,ec_z+ez_r*sin(2.12))
			var ep2:Vector3=o_e+r_e*Vector3(ex_r*cos(1.57),er_t,ec_z+ez_r*sin(1.57))
			var ep3:Vector3=o_e+r_e*Vector3(ex_r*cos(1.02),er_t,ec_z+ez_r*sin(1.02))
			m_loco.call(ep1,.56,TOY_RED,TOY_GREEN,TOY_CREAM,e_r1,false)
			m_wagon.call(ep2,.095,.038,WOOD_HONEY,TOY_YELLOW,TOY_CREAM,e_r2,1)
			m_wagon.call(ep3,.095,.04,TOY_GREEN,TOY_RED,TOY_BLUE,e_r3,0)
			b.rod(ep1+Vector3(0,.028,0),ep2+Vector3(0,.028,0),.005,IRON)
			b.rod(ep2+Vector3(0,.028,0),ep3+Vector3(0,.028,0),.005,IRON)
			var eby:float=yt_e+.03
			b.box(o_e+r_e*Vector3(0,yt_e+.025,ec_z),Vector3(.14,.01,.026),WOOD_PALE,r_e)
			b.box(o_e+r_e*Vector3(-.035,eby+.016,ec_z),Vector3(.06,.032,.022),WOOD_HONEY,r_e)
			b.box(o_e+r_e*Vector3(-.035,eby+.045,ec_z),Vector3(.04,.026,.02),TOY_GREEN,r_e)
			b.cone(o_e+r_e*Vector3(-.035,eby+.07,ec_z),Vector3(.032,.024,.022),TOY_CREAM,r_e)
			b.box(o_e+r_e*Vector3(.042,eby+.03,ec_z),Vector3(.01,.06,.01),WOOD_DARK,r_e)
			b.cyl(o_e+r_e*Vector3(.042,eby+.045,ec_z+.008),Vector3(.022,.01,.022),TOY_RED,r_e*Basis(Vector3.RIGHT,PI*.5))
			b.cyl(o_e+r_e*Vector3(.042,eby+.018,ec_z+.008),Vector3(.022,.01,.022),TOY_GREEN,r_e*Basis(Vector3.RIGHT,PI*.5))
		26:
			slabs.call(o_e+r_e*Vector3(-.16,yt_e,.245),.22,.12,.17,trim,IRON,WOOD_DARK,r_e)
			jar.call(o_e+r_e*Vector3(.2,yt_e,.245),.1,.2,trim,BRASS_DARK,r_e)
		27:
			folded.call(o_e+r_e*Vector3(0,yt_e,.245),.26,.18,.11,fab,acc,r_e)
			b.cyl(o_e+r_e*Vector3(.2,yt_e+.035,.245),Vector3(.1,.07,.1),CERAMIC,r_e)
		28:
			kettle.call(o_e+r_e*Vector3(0,yt_e,.245),.17,STEEL,IRON,r_e)

	for pz in [0.12,3.70,7.28]:
		b.box(Vector3(11.817,3.1,pz),Vector3(.016,.11,.075),IRON)
		for dz in [-1.0,1.0]:
			if (pz<0.5 and dz<0.0) or (pz>7.0 and dz>0.0):
				continue
			b.rod(Vector3(11.81,3.05,pz+dz*.05),Vector3(11.81,3.245,pz+dz*.32),.024,wood)
			b.box(Vector3(11.81,3.242,pz+dz*.29),Vector3(.06,.03,.11),WOOD_DARK)

	for zc in [1.912,5.488]:
		if zone==27 and zc>3.0:
			continue # 东侧第二窗窗台整体在侧排矮洗衣机后，不摆也不加压条。
		if zone==27:
			b.box(Vector3(11.466,1.195,1.58),Vector3(.022,.04,2.24),WOOD_PALE)
			sill_prop.call(SILL_STYLE[zone-6],1,Vector3(11.545,1.215,1.05),r_e)
			continue
		b.box(Vector3(11.466,1.195,zc),Vector3(.022,.04,2.76),WOOD_PALE)
		var sz:float=zc+(1.10 if zc<3.7 else -1.10)
		sill_prop.call(SILL_STYLE[zone-6],int(round(zc*10.0))+1,Vector3(11.545,1.215,sz),r_e)

	# ==================== Front：三扇前窗窗台 ====================
	b.use("Front")
	var r_f:=Basis(Vector3.UP,PI)
	var fi:int=0
	for fx in [4.2,7.2,10.2]:
		b.box(Vector3(fx,1.195,6.893),Vector3(2.3,.04,.022),WOOD_PALE)
		var sx:float=fx+(-.95 if fi%2==0 else .95)
		sill_prop.call(SILL_STYLE[zone-6],fi+2,Vector3(sx,1.215,7.0),r_f)
		fi+=1
