extends RefCounted
## 一次只写此刻能做的事。走到目的地、交谈和等玩家动手分别取文案。
const GOALS:={
	"paper":"和大家商量晚饭","menu":"一起写买菜单","scarf":"出门前系好围巾",
	"market":"在田野集挑胡萝卜","milk":"去便利店买牛奶","poster":"看看门口的海报",
	"kitchen":"帮 Yesbi 准备晚饭","cook":"给圣诞树挂星星","pot":"敲锅叫大家来吃饭",
	"meal":"一起喝胡萝卜浓汤","bowl":"和 Bobo 分一碗汤","star":"和 Bobo 分星星饼干",
	"coats":"试试新拿来的圣诞装","night":"到北口逛夜市","octopus":"一起尝尝章鱼烧",
	"sweet":"分一只热乎的烤红薯","fish":"趁热分一条鲷鱼烧","candy":"陪 Nobi 吃苹果糖",
	"frame":"回家准备拍合影","photo":"一起拍张平安夜合影","spring":"挤在一起泡温泉",
	"pages":"听 Bibi 接着读绘本","book":"陪 Yesbi 翻绘本","sewing":"悄悄准备圣诞礼物",
	"clock":"陪大家等钟响","midnight":"等钟响，一起抱一抱","quilt":"和大家钻进大被窝",
	"morning":"帮 Banban 找袜子","hearth":"去壁炉旁看看","parcels":"拆开朋友们送的礼物",
	"breakfast":"一起做星星吐司","stockings":"看看圣诞袜里装了什么","prints":"拼一拼昨天的照片",
	"parcel":"陪 Banban 拆最后一包","album":"把平安夜收进相册","mantel":"给相册挑个位置",
	"street":"去北口的路上读完绘本","answer":"听 Yesbi 敲鼓","encore":"把开饭的节奏敲给大家听",
	"walk":"到大排档找张五人桌","lunch":"围着一张桌子吃午饭",
}
const STEPS:={
	"paper:6":"凑近看看买菜单","menu:6":"点铅笔，在菜单上添一行","menu:12":"到门口系好围巾",
	"market:6":"接住滚下来的胡萝卜","market:8":"买两根胡萝卜","milk:7":"买一瓶牛奶",
	"poster:10":"提着菜回家煮汤","kitchen:6":"帮 Yesbi 摆好碗","meal:8":"这碗汤怎么分",
	"coats:4":"要穿圣诞装去夜市吗","night:4":"跟着 Nobi 去小吃街","sweet:3":"把红薯递给朋友捂手",
	"candy:6":"从夜市回小屋","sewing:1":"替 Nobi 挑块布","sewing:6":"帮 Bibi 折好最后一页",
	"quilt:6":"关灯，和大家说晚安","morning:3":"看看靴子里面","morning:9":"掀开窗帘看看",
	"morning:11":"拆开窗台上的礼物","morning:13":"试着转动小星星","morning:16":"打开最矮的小窗",
	"hearth:0":"帮 Yesbi 取出绿盒子","hearth:2":"拆开烟囱里掉下的礼物","hearth:4":"让雪景球下场雪",
	"parcels:0":"陪 Nobi 拆礼物","parcels:4":"帮 Bobo 解绳结","parcels:6":"拆开 Bibi 的礼物",
	"stockings:7":"托住沉甸甸的圣诞袜","prints:0":"看看照片背面","prints:3":"把两张照片拼在一起",
	"album:7":"把合影放进小相册","mantel:10":"出门去北口电玩节","encore:4":"下楼找大家吃午饭",
	"walk:11":"和大家入座点菜",
	"lunch:4":"看看碗底压着什么","lunch:14":"在买菜单上添一笔","lunch:17":"和大家一起把午饭吃完",
}
const NEAR:={
	"scarf":"和 Bobo 分一条围巾","star":"和 Bobo 分星星饼干","book":"陪 Yesbi 读绘本",
	"photo":"把五只都拍进来","midnight":"给大家一个拥抱",
}
const TOUCH:={
	"scarf/wait":"给 Bobo 留一圈","star/follow":"把饼干递给 Bobo","star/choose":"剩下的怎么分",
	"book/read":"帮 Bibi 托起耳朵","book/hold":"把耳尖放到书边","book/listen":"叫醒 Yesbi 吗",
	"photo/invite":"看看谁没入镜","photo/frame":"叫 Banban 过来","photo/pick":"给 Banban 腾个位置",
	"midnight/invite":"抱抱 Bobo","midnight/ready":"再抱一次","midnight/next":"把 Banban 也叫来",
}

static func objective(d)->String:
	var st=d.st
	if d.wait_for=="blocked":return "一起喝萝卜浓汤" if st.key=="meal" else "等大家到齐再出发"
	if d.wait_for=="rhythm":return "听 Yesbi 敲完这一段"
	if d.wait_for=="lunch":return "等大家坐好"
	if d.moving:
		var destination:Array=d.Routes.target(d.Book.spot(st))
		if destination.size()>2:return "一起去"+str(destination[2])
	if d.action!="" and d.wait_for=="":
		if d.action=="insert" and not d.has_print():return "把五只的画收进相册"
		if d.action=="beat":
			if d.beats.automatic or d.beats.count>=3:return "听完最后一下"
			return ("敲两下锅沿" if d.beats.count<2 else "最后敲一下锅盖") if st.key=="pot" else ("敲两下鼓面" if d.beats.count<2 else "最后敲一下鼓边")
		if STEPS.has(d.Book.stamp(st)):return STEPS[d.Book.stamp(st)]
	match st.key:
		"menu":
			if st.line>7:return "看看还缺哪些食材"
		"cook":
			if st.line>=2:return "等 Yesbi 喊开饭"
		"coats":
			if st.line>=4:return "准备出门逛夜市"
		"morning":
			if st.line>=11:return "看看圣诞老人送的礼物"
			if st.line>=9:return "看看窗台上的脚印"
		"hearth":
			if st.line>=2:return "一起看盒子里的礼物"
		"stockings":
			if st.line>=7:return "看看 Banban 洗的照片"
		"mantel":
			if st.line>=3:return "到玻璃前看看大家的倒影"
			if st.line>0 or d.sim.done.get("tale_cue","")=="mantel:0":return "看看摆好的小相册"
		"answer":
			if st.line>=3 and d.action=="":return "和大家一起应声"
		"walk":
			if st.line>=6:return "帮 Banban 记下要点的菜"
			if not d.moving:return "商量一下谁坐灶台边"
		"lunch":
			if st.line>=4:return "和大家画完买菜单"
	return GOALS.get(st.key,"")

static func badge(d)->String:
	if d.moving:return "在路上"
	if d.wait_for!="":return "等一等" if d.wait_for=="blocked" else ""
	if d.action=="" or d.talking:return "" if d.st.auto_read else "手动阅读"
	if d.action=="beat" and (d.beats.automatic or d.beats.count>=3):return ""
	if d.action in ["bowl","place","clothes","sew"]:return "选一个"
	return "轮到你啦"
