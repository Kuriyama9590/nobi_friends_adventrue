extends RefCounted
## 第二轮沿街建筑木作与职业细部（纯模型，只经 winter_joinery 合批，不建碰撞、灯光或文字）。
## 接入位置：winter_sun.install_street 在 snow_architecture、toy_shopfront 之后调用 build(j)。
## j 已由调用方 begin(game.district, game.surface, true)，本文件只做 use/place，不 begin/finish。
## 节点与坐标依据：
##   - TailorStreetShop（fitting.gd 在 winter_sun.install 之前挂到 district，SHELL=(-64.1,0,42.92)、yaw=+PI/2）：
##     使用节点自身局部坐标（place(0,0,0)），局部 +Z 朝街，世界映射 (-64.1+z, y, 42.92-x)。
##     源几何见 fitting_room.gd:849-1185（前墙 z=1.98，门净洞 x[-0.13,1.37]、高至 2.30，窗洞 y[0.62,2.42]）。
##   - Shop（雪灯便利店，雪灯商店街.js:146-200 konbini）与 Store3/4/5（同文件 shopFront 的 i=3/4/5）：
##     节点本身零位姿，j.place(世界x, 世界z, PI) 后局部 (u,y,v) 对应世界 (x-u, y, z-v)，+v 朝街。
##   - Store2 咔嗒玩具屋已由 toy_shopfront.gd 与 winter_stalls.gd 做满门头小火车，本文件不碰 Store2。
## 通行与避让：所有墙脚、门框线脚均不侵入原门净洞与门槛步行带；低矮线脚外沿不越过原窗台/竖梃前平面多少；
##   落雪与冰凌只放在外露檐口或门斗正上方（底沿高于 2.33m），不碰海报、灯笼、松枝花环、橱窗陈列与门扇内开轨迹。
## 色码：六位 RRGGBB 或 TAG 前缀+六位十六进制（不带 #）。

const DARK_WOOD:="w4f2c24"
const WALNUT:="w63362b"
const OAK:="wc88a55"
const CEDAR:="wb87a4a"
const BRASS:="mc99a58"
const BRASS_HI:="me5b664"
const COPPER:="mc47a56"
const IRON:="m323b44"
const ZINC:="m8b969e"
const SNOW_BALL:="sf3f8ff"
const ICE:="gdcf3ff"
const GLASS_MILK:="gfff3d6"


static func build(j)->void:
	# 裁缝铺：独立外景节点由 fitting.setup 建立；离线窗景烘焙未建该节点时安全跳过。
	if _enter(j,"TailorStreetShop"):
		j.place(0.0,0.0,0.0)
		_tailor(j)
	# 雪灯便利店：district/Shop（konbini 外景），不是室内 Shops/Room24。
	if _enter(j,"Shop"):
		j.place(-51.0,35.0,PI)
		_konbini(j)
	# 南街其余三间商业门面：Store3 拾光写真、Store4 白鲸洗衣、Store5 鹿角奶茶。
	# 公共门框、窗楣与墙脚按比例参数深化，职业陈列与配色各自独立。
	var south:=[
		[3,-34.0,36.0,14.0,4.52,"p5b3b4e","9a8b80","8d7e74"],
		[4,48.0,53.0,12.0,4.52,"p24747c","879199","77828a"],
		[5,47.0,35.6,10.0,4.2,"p7c4328","a48a74","937c67"]]
	for row in south:
		var path:="Store%d"%int(row[0])
		if _enter(j,path):
			j.place(float(row[1]),float(row[2]),PI)
			_south_common(j,int(row[0]),float(row[3]),float(row[4]),String(row[5]),String(row[6]),String(row[7]))
	j.use("")


static func _enter(j,path:String)->bool:
	if j.root==null or not is_instance_valid(j.root) or not j.root.has_node(path):
		return false
	j.use(path)
	return true


static func _cyl_x(j,p:Vector3,d:float,l:float,col:String)->void:
	j.cyl(p,Vector3(d,l,d),col,Basis(Vector3.FORWARD,PI*.5))


static func _cyl_z(j,p:Vector3,d:float,l:float,col:String)->void:
	j.cyl(p,Vector3(d,l,d),col,Basis(Vector3.RIGHT,PI*.5))


# 尖朝下的檐口冰凌：顶端嵌入母材底沿，根部一小团圆雪收口，不悬空。
static func _icicle(j,x:float,top_y:float,z:float,length:float,dia:float)->void:
	j.cone(Vector3(x,top_y-length*.5,z),Vector3(dia,length,dia),ICE,Basis(Vector3.BACK,PI))
	j.ball(Vector3(x,top_y-.005,z),Vector3(dia*1.4,.028,dia*1.4),SNOW_BALL)


static func _spool(j,p:Vector3,s:float,thread:String)->void:
	j.cyl(p+Vector3(0.,.006*s,0.),Vector3(.07*s,.012*s,.07*s),OAK)
	j.cyl(p+Vector3(0.,.042*s,0.),Vector3(.05*s,.062*s,.05*s),thread)
	j.cyl(p+Vector3(0.,.078*s,0.),Vector3(.07*s,.012*s,.07*s),OAK)
	j.cyl(p+Vector3(0.,.085*s,0.),Vector3(.018*s,.005*s,.018*s),"6e4328")


static func _wall_bracket(j,x:float,y:float,z_wall:float,reach:float)->void:
	j.box(Vector3(x,y,z_wall+.008),Vector3(.056,.14,.024),BRASS)
	j.cyl(Vector3(x,y+.042,z_wall+.022),Vector3(.018,.008,.018),BRASS_HI,Basis(Vector3.RIGHT,PI*.5))
	j.rod(Vector3(x,y+.03,z_wall+.012),Vector3(x,y+.03,z_wall+reach),.009,BRASS)
	j.rod(Vector3(x,y-.075,z_wall+.012),Vector3(x,y+.03,z_wall+reach*.8),.0075,COPPER)


# ---------------------------------------------------------------------------
# 口袋裁缝铺（TailorStreetShop 局部，墙前 z=1.98，地面约 y=0.036..0.05）
# ---------------------------------------------------------------------------
static func _tailor(j)->void:
	# 1. 门洞两侧阶梯线脚：压在原门套外半条上，不碰净洞 x[-0.13,1.37]、两侧壁灯(x±.325/1.565 板宽.09)。
	#    左线脚 x[-.25,-.18] 与壁灯牌右沿 -.28 留 3cm；右线脚 x[1.42,1.49] 与右壁灯牌左沿 1.52 留 3cm。
	for side in [-1.0,1.0]:
		var cx:float=0.62+side*0.835 # -.215 / 1.455
		j.box(Vector3(cx,1.33,2.02),Vector3(.07,2.18,.085),WALNUT) # y[.24,2.42] z[1.9775,2.0625]
		j.box(Vector3(cx,1.34,2.063),Vector3(.024,2.04,.008),OAK) # 正面细木嵌线
		# 门柱石脚墩落在门廊台顶 y=.05 上（底 .04 嵌入台板），外沿 z≤2.085 远在门槛步行带内沿 x=-61.46 之后。
		j.box(Vector3(cx,.14,2.022),Vector3(.15,.20,.125),"8f7f73") # y[.04,.24]
		j.box(Vector3(cx,.055,2.024),Vector3(.158,.03,.13),"6e6058")
		j.box(Vector3(cx,.238,2.026),Vector3(.17,.024,.135),COPPER) # 铜压顶泛水

	# 2. 门上楣架与小雨棚（原门套楣顶 y=2.41、招牌底 y=2.53；冬青最高约 2.41）。
	#    楣架顶 2.516 与招牌底留缝；积雪只落在前挑台外沿 z∈[2.08,2.25]，避开 z=2.066 的招牌字和缝线脚。
	j.box(Vector3(.62,2.45,2.018),Vector3(1.81,.08,.106),WALNUT) # y[2.41,2.49] x[-.285,1.525]
	j.box(Vector3(.62,2.455,2.073),Vector3(1.70,.032,.006),"d9b36c") # 楣架嵌铜细条
	j.box(Vector3(.62,2.503,2.065),Vector3(1.93,.026,.20),DARK_WOOD) # 盖板 y[2.49,2.516] z[1.965,2.165]
	j.box(Vector3(.62,2.488,2.162),Vector3(1.90,.016,.026),COPPER) # 前下沿滴水铜唇
	for k in 4:
		var sx:float=-.22+k*.56
		var w:float=.50+.05*sin(k*2.7)
		j.snow(Vector3(sx,2.545,2.165),Vector3(w,.14,.17),k%3)
	# 三枚短冰凌挂在门雨棚滴水唇下，最低 y≥2.34，高于门洞净高 2.30，且不在门扇上。
	for spec in [[-.12,.11],[.64,.145],[1.36,.095]]:
		_icicle(j,float(spec[0]),2.492,2.168,float(spec[1]),.032)

	# 3. 两扇橱窗的窗套加深、窗台裙板与滴水托（玻璃在 z=1.93，木套前 z=2.025，窗台原前沿 z=2.10）。
	for win in [[-2.82,-.52],[1.76,2.90]]:
		var x0:float=float(win[0])
		var x1:float=float(win[1])
		var mid:float=(x0+x1)*.5
		var w:float=x1-x0
		# 窗套外半条上的凸起线脚（不越过 x0-.105..x0-.015 的原套范围太多，正面 z=2.044 错开原面）。
		for xx in [x0-.085,x1+.085]:
			j.box(Vector3(xx,1.52,2.022),Vector3(.026,1.82,.044),WALNUT)
			for yy in [.78,2.24]:
				j.cyl(Vector3(xx,yy,2.047),Vector3(.02,.01,.02),BRASS_HI,Basis(Vector3.RIGHT,PI*.5))
		# 窗台裙板（y[.52,.57] 接原窗台底 .57）与下沿铜滴水条，前方 z=2.13 仅出挑 3cm。
		j.box(Vector3(mid,.545,2.045),Vector3(w+.28,.05,.17),OAK) # z[1.96,2.13]
		j.box(Vector3(mid,.521,2.122),Vector3(w+.24,.012,.018),COPPER)
		# 窗台底两只小托脚贴墙外挑（落在护墙板 y.38..52 上，不碰橱窗内部展台）。
		for bx in [x0+w*.18,x1-w*.18]:
			j.box(Vector3(bx,.455,1.998),Vector3(.055,.11,.045),WALNUT)
			j.rod(Vector3(bx,.405,1.99),Vector3(bx,.52,2.055),.014,WALNUT)

	# 4. 墙脚材质分界：护墙板下沿做薄石踢脚块与防潮压顶（正面 z≤1.997，退在台阶两盏矮灯柱 z≥2.00 之后）。
	for seg in [[-3.25,-.25],[1.49,3.25]]:
		var a:float=float(seg[0])
		var b:float=float(seg[1])
		var n:=maxi(2,roundi((b-a)/.52))
		var step:=(b-a)/n
		for i in n:
			var cx:float=a+(i+.5)*step
			j.soft(Vector3(cx,.17,1.986),Vector3(step-.016,.20,.022),["8d7f74","96877b","83776e"][i%3])
		j.box(Vector3((a+b)*.5,.278,1.986),Vector3(b-a,.024,.022),COPPER)
		j.box(Vector3((a+b)*.5,.066,1.986),Vector3(b-a,.016,.02),"5f514a")

	# 5. 裁缝职业小物一：招牌右侧墙（x∈[2.06,2.98]、y∈[2.55,3.50] 空白墙）铜横杆搭软垂缝线布。
	#    布最下 y≈2.875，远在右窗顶线 y=2.53 之上；最左 x≈2.19，离招牌右沿 1.95 有 24cm。
	var rx:float=2.38
	_wall_bracket(j,rx,3.21,1.98,.19)
	_cyl_x(j,Vector3(rx,3.24,2.15),.022,.52,BRASS)
	j.ball(Vector3(rx-.27,3.24,2.15),Vector3(.036,.036,.036),BRASS_HI)
	j.ball(Vector3(rx+.27,3.24,2.15),Vector3(.036,.036,.036),BRASS_HI)
	# 包杆布袢与后折片（后短前长形成翻折厚度）。
	j.box(Vector3(rx,3.248,2.15),Vector3(.38,.034,.046),"fb6455f")
	j.box(Vector3(rx,3.1125,2.134),Vector3(.34,.245,.018),"e59a53")
	# 前三道竖褶：深浅交错的莓果羊毛与两截长短，底摆错位不死板。
	var pleats:=[[2.256,.33,2.158,"f9c4050"],[2.38,.36,2.166,"fb6455f"],[2.504,.325,2.158,"f9c4050"]]
	for pl in pleats:
		var px:float=float(pl[0])
		var ph:float=float(pl[1])
		var pz:float=float(pl[2])
		var pcol:String=String(pl[3])
		var ptop:float=3.245
		var pbot:float=ptop-ph
		j.soft(Vector3(px,(ptop+pbot)*.5,pz),Vector3(.126,ph,.018),pcol)
		var zf:float=pz+.009
		j.box(Vector3(px,pbot+.025,zf),Vector3(.116,.034,.008),"f2a645f")
		# 缝线与色丁滚边上的手针脚（每褶四针，嵌进滚边前表面）。
		for st in 4:
			j.box(Vector3(px+(st-1.5)*.025,pbot+.025,zf+.0045),Vector3(.014,.007,.005),BRASS_HI)

	# 6. 裁缝职业小物二：招牌左侧空白墙铜支架小搁板，上置四枚木法兰线轴（与右侧布匹不对称成对）。
	for bx in [-2.58,-2.20]:
		_wall_bracket(j,bx,2.96,1.98,.19)
	j.box(Vector3(-2.39,3.01,2.095),Vector3(.52,.028,.18),OAK) # 板顶 y=3.024
	j.box(Vector3(-2.39,3.01,2.186),Vector3(.50,.02,.008),BRASS)
	var spool_x:=[-2.56,-2.45,-2.33,-2.21]
	var spool_s:=[.95,.82,1.05,.88]
	var spool_c:=["fc44246","ff1ead0","f4f7ca0","f2a6d77"]
	for i in 4:
		_spool(j,Vector3(spool_x[i],3.024,2.09),spool_s[i],spool_c[i])


# ---------------------------------------------------------------------------
# 雪灯便利店（Shop 层，place(-51,35,PI)，局部 u 向 -u 为世界 +X，v 向街外）
# 原前墙/竖梃前 v=.14，窗台顶 y=.50，门槛净洞 u∈[-.94,.94]、顶 y=2.452。
# 海报 board20 在 u∈[-4.415,-3.205]、board21 在 u∈[3.175,4.565]（前 v≈.29、背 v≈.155）；
# 小灯箱侧牌 24H 在 u∈[4.1865,5.4315]，主招牌外框 u∈[-2.378,2.378]（前 v≈.914、背 v≈.7745）。
# ---------------------------------------------------------------------------
static func _konbini(j)->void:
	# 1. 门洞深框：压在原深蓝门套与 u=±1.10 竖梃之间的墙垛上，内沿 u=±.9725 严格在净洞 .94 之外。
	for side in [-1.0,1.0]:
		var u:float=side*1.015
		j.box(Vector3(u,1.385,.098),Vector3(.085,2.33,.124),"p213349") # y[.22,2.55] v[.036,.16]
		j.box(Vector3(side*.99,1.38,.163),Vector3(.014,2.10,.012),BRASS) # 门套正面铜细嵌线
		j.box(Vector3(u,.265,.11),Vector3(.11,.09,.15),"m3a4b52") # 门套下脚金属护套 y[.22,.31]
	j.box(Vector3(0.,2.59,.07),Vector3(2.24,.055,.21),"p213349") # 门斗上楣 y[2.5625,2.6175] v[-.035,.175]
	j.box(Vector3(0.,2.562,.168),Vector3(2.18,.012,.016),BRASS) # 楣下铜滴水压线

	# 2. 橱窗竖梃金属护条与窗台滴水鼻（全在竖梃正面或窗台立面内，避开玻璃后的海报板背 v≈.155）。
	for side in [-1.0,1.0]:
		for mu in [1.10,3.10,5.3605]:
			var u:float=side*mu
			j.box(Vector3(u,1.45,.143),Vector3(.024,1.88,.018),"p128075") # 品牌绿护条 v[.134,.152]
			for yy in [.52,2.38]:
				j.box(Vector3(u,yy,.144),Vector3(.044,.026,.02),BRASS) # 护条卡箍前 v=.154<海报背
		for bay in [[1.14,3.06],[3.14,5.3205]]:
			var um:float=side*(float(bay[0])+float(bay[1]))*.5
			var uw:float=float(bay[1])-float(bay[0])
			j.box(Vector3(um,.462,.149),Vector3(uw,.03,.038),"p324455") # 窗台外滴鼻前 v=.168
			j.box(Vector3(um,.479,.158),Vector3(uw-.04,.008,.016),ZINC) # 窗台金属泛水压边
			j.box(Vector3(um,2.398,.145),Vector3(uw,.022,.03),"p213349") # 上横档下沿收口前 v=.16
			for k in 4:
				var wu:float=um+(k-1.5)*(uw*.22)
				j.box(Vector3(wu,.46,.169),Vector3(.026,.01,.008),IRON) # 窗台泄水孔

	# 3. 檐口落雪与滴水收边：屋顶霜雪前沿 v≈.74、灯箱顶 y=4.0555、前沿 v=.7515；雪枕坐顶且高于全部招牌。
	for k in 6:
		var uc:float=(k-2.5)*2.02
		j.snow(Vector3(uc,4.12,.62),Vector3(1.98,.28,.30),k%3)
	j.box(Vector3(0.,4.058,.753),Vector3(12.22,.022,.024),ZINC) # 灯箱顶通长滴水金属边
	# 灯箱正面避开招牌板的净段：左段长（无 24H 牌）、右段被 24H 牌断开，按真实板位收边。
	for seg in [[-6.10,-2.44],[2.44,4.14],[5.48,6.10]]:
		var a:float=float(seg[0])
		var b:float=float(seg[1])
		var mid:float=(a+b)*.5
		var seg_l:float=b-a
		j.box(Vector3(mid,2.844,.752),Vector3(seg_l,.022,.022),ZINC) # 灯箱底前沿滴水压条
		# 净段下沿稀疏冰凌（顶嵌灯箱底，底部 y≥2.62，且低于招牌底 2.873）。
		var count:=maxi(2,roundi(seg_l/1.15))
		for i in count:
			var iu:float=clampf(a+seg_l*(i+.5)/float(count)+.14*sin(i*3.7+mid),a+.08,b-.08)
			var il:float=.11+.10*(.5+.5*sin(i*5.13+mid*2.1))
			_icicle(j,iu,2.844,.752,il,.03)
	for cu in [-6.08,-2.45,2.45,6.08]:
		j.box(Vector3(cu,3.447,.755),Vector3(.028,1.16,.016),BRASS) # 灯箱立边铜包角（避开主招牌外框 ±2.378）

	# 4. 灯下压条：10 根原暖光灯带 (u=±1..5, y=2.803, v=.355, 长.795 深.134)。
	#    加贴顶灯槽、两侧金属护唇与端头堵头，灯带发光底面完整露出，不重复灯体。
	for side in [-1.0,1.0]:
		for k in 5:
			var lu:float=side*(k+1)
			j.box(Vector3(lu,2.832,.355),Vector3(.83,.018,.158),ZINC) # 灯槽顶嵌灯箱底、下包灯带顶
			j.box(Vector3(lu,2.802,.28),Vector3(.81,.042,.012),ZINC) # 两侧压条，内沿 .286/.424 让开灯带 .288..422
			j.box(Vector3(lu,2.802,.43),Vector3(.81,.042,.012),ZINC)
			for e in [-1.0,1.0]:
				j.box(Vector3(lu+e*.409,2.805,.355),Vector3(.018,.05,.158),ZINC)

	# 5. 墙脚：原基座前脸 v=.06 凹在窗台立面 v=.13 之后 7cm。石踢脚面贴到 v=.075（仍在原地脚凹龛内），
	#    门洞踏步段 u∈[-1.02,1.02] 完全留空；右段从售货机背后通长掠过，不碰机柜（机背 v≈.65）。
	for side in [-1.0,1.0]:
		var a:float=side*1.05
		var b:float=side*5.72
		var x0:float=minf(a,b)
		var x1:float=maxf(a,b)
		var n:=roundi((x1-x0)/.56)
		var step:=(x1-x0)/n
		for i in n:
			var uc:float=x0+(i+.5)*step
			j.soft(Vector3(uc,.109,.066),Vector3(step-.016,.134,.022),["8b9498","7f8a90","96a0a3"][posmod(i+int(side),3)])
		j.box(Vector3((x0+x1)*.5,.182,.069),Vector3(x1-x0,.014,.016),"2f3d49")
		j.box(Vector3((x0+x1)*.5,.046,.068),Vector3(x1-x0,.018,.02),"4b565d")

	# 6. 便利店职业小物：放在无海报窗湾的窗台顶（y=.50），全部收在竖梃前平面 v≤.14 以内，不挡窗景。
	#    左内湾 u∈[-3.06,-1.14]（海报在更左的 u≈-3.81 湾）：小木格箱与四瓶暖玻璃鲜奶。
	var cu:float=-2.35
	j.box(Vector3(cu,.514,.035),Vector3(.42,.032,.15),WALNUT) # 底 y=.498 嵌窗台，前沿 v=.11
	for sx in [-.195,.195]:
		for sz in [-.062,.062]:
			j.box(Vector3(cu+sx,.58,.035+sz),Vector3(.022,.13,.022),CEDAR)
	for yy in [.565,.625]:
		j.box(Vector3(cu,yy,.108),Vector3(.42,.022,.014),CEDAR)
		j.box(Vector3(cu,yy,-.038),Vector3(.42,.022,.014),CEDAR)
	for k in 4:
		var bu:float=cu+(k-1.5)*.09
		j.cyl(Vector3(bu,.625,.035),Vector3(.072,.19,.072),GLASS_MILK)
		j.cyl(Vector3(bu,.742,.035),Vector3(.04,.045,.04),GLASS_MILK)
		j.cyl(Vector3(bu,.77,.035),Vector3(.044,.016,.044),COPPER if k%2==0 else BRASS)
	# 右内湾 u∈[1.14,3.06]（上方饭团陈列在 y=1.80）：窗台两包十字绳捆的牛皮纸购物袋/纸包，高≤.63。
	j.box(Vector3(1.85,.527,.035),Vector3(.36,.055,.17),"d9c8a8")
	j.box(Vector3(1.87,.58,.03),Vector3(.33,.05,.16),"cbb893",Basis(Vector3.UP,.14))
	j.box(Vector3(1.87,.607,.03),Vector3(.33,.008,.012),WALNUT,Basis(Vector3.UP,.14))
	j.box(Vector3(1.87,.608,.03),Vector3(.012,.008,.16),WALNUT,Basis(Vector3.UP,.14))


# ---------------------------------------------------------------------------
# 南街商业楼公共部分（Store3/4/5：shopFront i=3/4/5，place(x,z,PI)）
# 门净洞 u∈[-.86,.86]、墙洞边 u=±.97、门套楣 y[2.42,2.54] 前 v=-.055、墙前 v=-.24、墙裙前 v=.092。
# 橱窗发光底前 v=.178、木竖梃前 v=.265（顶 y=2.8175）、横档 y=.746/2.307/2.761（前 v=.2575）。
# winter_stalls 已做屋顶与雨棚两道 Wood.eave 及柜式窗台：本段不重复檐口和柜门，只加
# 门洞石脚与楣架、窗楣盖板、竖梃铜护条与把手、外露雨棚/屋檐冰凌。
# ---------------------------------------------------------------------------
static func _south_common(j,i:int,w:float,h:float,trim:String,stone:String,stone_dark:String)->void:
	var half:float=w*.5
	var win_w:float=half-1.917 # shopFront 的 W=a-1.917

	# 1. 门柱石脚墩（u∈[.995,1.275]）落在墙裙前，不碰门洞边 .97 与陈列柜左沿 u≈1.276（且柜前 v≥.45）。
	for side in [-1.0,1.0]:
		var u:float=side*1.135
		j.box(Vector3(u,.13,.143),Vector3(.28,.22,.124),stone) # y[.02,.24] v[.081,.205]
		j.box(Vector3(u,.052,.146),Vector3(.286,.06,.128),stone_dark)
		j.box(Vector3(u,.243,.148),Vector3(.29,.018,.13),ZINC if i==4 else COPPER)
		# 漆木门框梃叠在石脚墩上，正面铜嵌线。右/左内沿 u=±1.07 距净洞 .86 有 21cm。
		j.box(Vector3(u,1.385,.12),Vector3(.13,2.29,.10),trim) # y[.24,2.53] v[.07,.17]
		j.box(Vector3(side*1.085,1.38,.172),Vector3(.016,2.12,.012),BRASS)
		# 上端小铜托帽（顶接楣架底 2.53）。
		j.box(Vector3(u,2.515,.128),Vector3(.16,.03,.12),trim)

	# 2. 门楣架与阶梯盖板（背面嵌入墙前 v=-.24，前沿 v=.195 远在两侧灯笼背沿 v≈.444 之后）。
	j.box(Vector3(0.,2.575,-.047),Vector3(2.42,.09,.406),trim) # y[2.53,2.62] v[-.25,.156]
	j.box(Vector3(0.,2.64,-.0275),Vector3(2.54,.04,.445),DARK_WOOD) # y[2.62,2.66] v[-.25,.195]
	j.box(Vector3(0.,2.618,.192),Vector3(2.48,.014,.018),COPPER) # 盖板下滴水铜线
	for pu in [-.78,0.,.78]:
		_cyl_z(j,Vector3(pu,2.575,.162),.026,.012,BRASS_HI) # 楣架圆铜铆钉

	# 3. 窗楣盖板（底 2.795 直接搭原上横档顶 2.796 并内嵌竖梃顶 2.8175）与正面铜压线，雨棚下不堆雪。
	for side in [-1.0,1.0]:
		var wc:float=side*(half*.5+.48) # 与 shopFront 窗心一致 (a/2+.48)*s
		var ww:float=win_w+.10
		j.box(Vector3(wc,2.820,.22),Vector3(ww,.05,.12),trim) # y[2.795,2.845] v[.16,.28]
		j.box(Vector3(wc,2.825,.282),Vector3(ww-.03,.016,.014),BRASS)
		# 竖梃细铜护条与下横档拉手（都在原横档/竖梃表面，不伸进橱窗陈列深度）。
		for k in 6:
			var mu:float=side*(1.442+win_w*k/5.)
			j.box(Vector3(mu,1.53,.267),Vector3(.016,1.44,.012),BRASS) # y[.81,2.25] 避开上下横档
		for k in 5:
			var hu:float=side*(1.442+win_w*(k+.5)/5.)
			j.box(Vector3(hu,.772,.259),Vector3(.068,.022,.016),BRASS_HI) # 嵌在下横档顶

	# 4. 外露雨棚前唇的冰凌：接 winter_stalls Wood.eave(at=(0,3.016,1.106)) 木封檐底 y=2.7995、前 v=1.11。
	#    冰凌底 y≥2.54 高于人耳；灯笼在 v≤.83，远在冰凌内侧后方。
	var aw_n:=int(w*.85)
	for k in aw_n:
		var au:float=-(half-.5)+(w-1.)*(k+.5)/aw_n+.13*sin(k*4.3+i*1.7)
		var al:float=.10+.14*(.5+.5*sin(k*2.91+i*3.3))
		_icicle(j,au,2.802,1.112,al,.03)
	# 5. 屋顶封檐前唇冰凌（Wood.eave(at=(0,h+.079,.243)) 封檐底 y=h-.1375、前 v=.247）：
	#    只放 |u|>2.38 避开主招牌板（板背 v≈.325），底 y≥h-.34 远在雨棚之上。
	var roof_top:float=h-.135
	var spans:=[-half+.45,-2.38,2.38,half-.45]
	for seg in 2:
		var a:float=float(spans[seg*2])
		var b:float=float(spans[seg*2+1])
		var span_len:float=b-a
		var cnt:=maxi(3,roundi(span_len/1.25))
		for k in cnt:
			var ru:float=a+span_len*(k+.5)/cnt+.11*cos(k*5.1+i)
			var rl:float=.11+.13*(.5+.5*cos(k*3.77+i*2.2))
			_icicle(j,ru,roof_top,.25,rl,.03)

	# 6. 各店职业小物：分别进窗、互不通用。
	match i:
		3:
			_photo_window(j)
		4:
			_laundry_window(j)
		5:
			_milktea_window(j)


# Store3 拾光写真：左橱窗原有大相机(u=-3.4,v=.45..96)不动；右橱窗（u>0）木窗台顶 y=.7765 空着，
# 摆三幅不同尺寸的黄铜相框与一座小铜三脚架。全部站在木窗台顶面（v∈[.09,.78]）内，远低于横档 y=2.307。
static func _photo_window(j)->void:
	var box_top:float=.7765
	var specs:=[[1.96,.34,.44,"8b6f56","4d4a48"],[2.97,.46,.56,"a58b6e","5d5349"],[5.02,.32,.40,"6d5c52","c9b79a"]]
	for sp in specs:
		var u:float=float(sp[0])
		var w:float=float(sp[1])
		var h:float=float(sp[2])
		var yc:float=box_top+h*.5
		var v:float=.43
		# 后撑支腿斜立抵在相框背，保证立框有支撑不悬空。
		j.rod(Vector3(u,box_top+.004,v-.11),Vector3(u,box_top+h*.62,v-.014),.01,WALNUT)
		j.box(Vector3(u,yc,v),Vector3(w,h,.026),BRASS) # 框底精确落在 box_top
		j.box(Vector3(u,yc,v+.016),Vector3(w-.055,h-.055,.008),"efe4cf")
		j.box(Vector3(u,yc,v+.022),Vector3(w-.12,h-.13,.008),String(sp[3]))
		j.box(Vector3(u,yc-h*.1,v+.0285),Vector3(w-.14,(h-.13)*.36,.006),String(sp[4]),Basis(Vector3.BACK,.12))
		j.ball(Vector3(u+w*.12,yc+h*.14,v+.031),Vector3(.036,.036,.012),"f6ead0")
	# 小铜三脚架放在相框之间的空档（u=3.98 处原窗竖梃在 ±3.475/4.492，前排陈列不与框重叠）。
	var tu:float=3.98
	var tv:float=.47
	for leg in 3:
		var a:float=leg*TAU/3.+.4
		var foot:=Vector3(tu+cos(a)*.11,box_top+.004,tv+sin(a)*.08)
		j.rod(foot,Vector3(tu,box_top+.28,tv),.008,BRASS)
	j.cyl(Vector3(tu,box_top+.285,tv),Vector3(.07,.025,.07),BRASS) # 云台底盘
	j.box(Vector3(tu,box_top+.335,tv),Vector3(.14,.09,.08),WALNUT) # 小相机机身
	_cyl_z(j,Vector3(tu,box_top+.335,tv+.048),.065,.035,BRASS) # 小镜头铜圈
	_cyl_z(j,Vector3(tu,box_top+.335,tv+.068),.048,.012,"g35526d") # 镜头玻璃面


# Store4 白鲸洗衣：原六台滚筒机顶面 y=2.1445，上方横档底 y=2.272。机顶叠放薄毛巾包（总高≤.10），
# 位置对齐竖梃之间的净档并落在机壳顶宽内，最低叠层嵌进机壳顶 2mm；另配一小瓶洗涤剂。
static func _laundry_window(j)->void:
	var top:float=2.1425 # 比原机壳顶 2.1445 低 2mm 嵌入
	# 正侧：u=1.85 与 u=3.44 两组叠巾 + u=3.67 小瓶；负侧：u=-2.60 与 u=-4.30 两组叠巾 + u=-1.86 小瓶。
	_fold_stack(j,Vector3(1.85,top,.36),.25,["ff4ecd4","fcfe4ea"])
	_fold_stack(j,Vector3(3.44,top,.36),.24,["fe6dcc8","ff4ecd4"])
	_detergent(j,Vector3(3.68,top,.36))
	_fold_stack(j,Vector3(-2.60,top,.36),.24,["fcfe4ea","ff4ecd4"])
	_fold_stack(j,Vector3(-4.30,top,.36),.26,["ff4ecd4","fe6dcc8"])
	_detergent(j,Vector3(-1.86,top,.36))


static func _fold_stack(j,p:Vector3,w:float,cols:Array)->void:
	j.soft(p+Vector3(0.,.024,0.),Vector3(w,.048,.16),String(cols[0]))
	j.soft(p+Vector3(.012,.071,0.),Vector3(w-.02,.046,.155),String(cols[1]),Basis(Vector3.UP,.06))
	j.box(p+Vector3(0.,.024,.081),Vector3(w*.72,.012,.005),String(cols[1])) # 下层折口色线


static func _detergent(j,p:Vector3)->void:
	j.cyl(p+Vector3(0.,.048,0.),Vector3(.075,.096,.06),"g8fcfc0")
	j.cyl(p+Vector3(0.,.105,0.),Vector3(.042,.024,.042),"pc44b52")
	j.cyl(p+Vector3(0.,.121,0.),Vector3(.046,.01,.046),BRASS)


# Store5 鹿角奶茶：右侧原六杯陈列(u=1.83..4.14)不动；左侧橱窗木窗台顶 y=.7765 空着，
# 在竖梃间隙放两只黄铜盖茶罐与一盘叠放的奶白瓷杯，站在窗台顶面内。
static func _milktea_window(j)->void:
	var box_top:float=.7765
	# 茶罐一（u=-1.75 位于竖梃 -1.442 与 -2.0586 之间）。
	j.cyl(Vector3(-1.75,box_top+.15,.38),Vector3(.21,.30,.21),"p2e6f58")
	j.cyl(Vector3(-1.75,box_top+.312,.38),Vector3(.22,.028,.22),BRASS)
	j.cyl(Vector3(-1.75,box_top+.332,.38),Vector3(.07,.02,.07),BRASS_HI)
	j.box(Vector3(-1.75,box_top+.15,.487),Vector3(.11,.13,.008),"f4ead2")
	# 茶罐二（u=-2.36 位于 -2.0586 与 -2.6752 之间，稍矮偏暖红）。
	j.cyl(Vector3(-2.36,box_top+.115,.40),Vector3(.18,.23,.18),"pc4503e")
	j.cyl(Vector3(-2.36,box_top+.24,.40),Vector3(.19,.026,.19),BRASS)
	j.box(Vector3(-2.36,box_top+.115,.492),Vector3(.09,.10,.008),"f4ead2")
	# 小木托盘（u=-3.60 位于竖梃 -3.2918 与 -3.9084 之间）与两组叠杯。
	j.box(Vector3(-3.60,box_top+.014,.40),Vector3(.36,.028,.22),OAK)
	for cu in [-3.69,-3.51]:
		for k in 2:
			j.cyl(Vector3(cu,box_top+.028+.042+k*.068,.40),Vector3(.082,.08,.082),"gfff4dc")
