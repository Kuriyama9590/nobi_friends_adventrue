extends RefCounted
## 幕和镜头分开。几段对白可以发生在同一张桌子旁，只有要换地方时才出发。
const Lines=preload("res://snow_street/tale_lines.gd")
const Pages=Lines.PAGES
const CLOCK:={
	"paper":620,"menu":622,"scarf":643,"market":678,"milk":701,"poster":703,
	"kitchen":1013,"cook":1048,"pot":1086,"meal":1090,"bowl":1103,"star":1121,"coats":1148,
	"night":1188,"octopus":1195,"sweet":1201,"fish":1206,"candy":1228,
	"frame":1260,"photo":1264,"spring":1303,"pages":1364,"book":1367,"sewing":1384,
	"clock":1438,"midnight":1439,"quilt":8,"morning":498,"hearth":503,"parcels":506,"breakfast":516,"stockings":548,
	"prints":554,"parcel":563,"album":568,"mantel":584,"street":631,"answer":690,
	"encore":694,"walk":718,"lunch":726,"end":751,
}
const CHAPTERS:=[
	["paper","12 月 24 日   ·   家里的买菜单"],
	["market","12 月 24 日   ·   一起去买菜"],
	["kitchen","12 月 24 日   ·   再来一碗"],
	["night","12 月 24 日   ·   绕一圈就回来"],
	["frame","12 月 24 日   ·   五个都得在"],
	["quilt","12 月 25 日   ·   关灯了"],
	["morning","12 月 25 日   ·   窗沿上有谁来过"],
	["hearth","12 月 25 日   ·   烟囱里掉下来的"],
	["parcels","12 月 25 日   ·   先别告诉我是谁"],
	["breakfast","12 月 25 日   ·   星星吐司"],
	["stockings","12 月 25 日   ·   袜子里的礼物"],
	["street","12 月 25 日   ·   一起去北口"],
	["walk","12 月 25 日   ·   灯下大排档"],
]
# 这些动作在对应行之前发生。到末行后还能停下来，把手头的事做完。
const CUES:={
	"paper:0":["hello",2,"Nobi，晚饭你那份也归我啦？","抬头答应一声"],
	"paper:6":["go",2,"给，你想吃的就写在这里。","凑近看买菜单"],
	"menu:6":["write",-1,"Bibi 把铅笔递给你，菜单底下还空着一行。","写上「再来一碗」"],
	"menu:12":["go",1,"来，先把围巾系上，外头风大。","一起去玄关"],
	"scarf:0":["scene",0,"Bobo，过来一点嘛，我的围巾还能分你一圈呢。","把围巾分给它"],
	"market:1":["pick",4,"你先挑一根，我来撑着袋子。","挑这根胖的"],
	"market:6":["catch",2,"哎，快帮我扶一下！","接住滚下来的"],
	"market:8":["buy",4,"来，放到秤上吧。","买好胡萝卜"],
	"milk:7":["buy",3,"牛奶在这边，我帮你拎。","拿一瓶牛奶"],
	"poster:10":["go",0,"我来提这一头。咱们回去煮汤吧。","提着菜回家"],
	"kitchen:6":["cook",4,"我来煮汤，你们谁帮我把碗摆好呀？","一起准备晚饭"],
	"pot:0":["beat",4,"敲两下锅沿，再敲一下锅盖。等我敲完呀。","敲锅沿","让 Yesbi 敲"],
	"meal:8":["bowl",1,"那你呢？你这只碗怎么空了？","把碗推给 Bobo","一人一半"],
	"star:0":["scene",1,"我就咬一个角，剩下的给你。","分最后一块饼干"],
	"coats:4":["clothes",2,"我把五套都拿出来啦。要不要穿着去逛夜市？","一起换上","先收进衣橱"],
	"night:4":["go",0,"我就过去闻一下，你们先走。","跟着香味走"],
	"octopus:0":["snack",1,"刚出锅的，还冒着气呢。谁要尝一个？","分盒章鱼烧"],
	"sweet:0":["snack",4,"要那个最大的！能多包一层纸吗？","掰开烤红薯"],
	"sweet:3":["paper",3,"拍好啦！说好一到鱼摊就换我捂手的。","递过去给它捂捂"],
	"fish:2":["snack",0,"掰的时候慢一点，别把馅挤出来了。","分一条鲷鱼烧"],
	"candy:0":["snack",3,"举高一点，Nobi。看，糖上头也有盏小灯笼！","举起苹果糖"],
	"candy:6":["go",4,"谁跟我比比，看谁先到家？","一起回小屋"],
	"photo:0":["scene",2,"来，看看窗户上还能照见谁。","把五只都拍进去"],
	"spring:0":["bath",4,"我试过啦，水正好。","一起泡温泉"],
	"book:0":["scene",4,"Bibi，还能往你那边挤挤吗？","掀个被角"],
	"sewing:1":["sew",0,"你说挑哪块好？蓝的耐脏，红的好找。","缝蓝色的","缝红色的"],
	"sewing:6":["fold",2,"这页留给 Banban。帮我沿着中间这条线折一下，好吗？","把最后一页折好"],
	"midnight:0":["scene",0,"等一下，先别去关灯。","陪她等到零点"],
	"quilt:0":["sleep",1,"好了，脚都收进去，我来掖被角。","一起钻进被窝"],
	"quilt:6":["morning",2,"嘘，睡着啦。","关灯，明早见"],
	"morning:3":["sock",-1,"Banban 提着靴子晃了晃，里面好像有东西。","把靴子倒过来"],
	"morning:9":["sill",4,"哎，窗帘后头有东西。Bobo，帮我抬一下。","拉开窗帘"],
	"morning:11":["unbox",3,"我那双靴子才没这么小。咱们拆开看看？","解开金色的结"],
	"morning:13":["wind",0,"星星好像能转。让我来，我轻轻转一下。","拧半圈星星"],
	"morning:16":["little",4,"这扇归我啦，你们先别动。","推开最矮的小窗"],
	"hearth:0":["retrieve",4,"壁炉里有个绿盒子，谁帮我够一下呀？","取出绿盒子"],
	"hearth:2":["unwrap",1,"结在底下，你帮我托一下，我来解。","拆开绿盒子"],
	"hearth:4":["swirl",0,"我轻轻晃一下，看看里头会不会下雪。","摇一摇雪景球"],
	"breakfast:9":["toast",3,"举高一点，对着窗户看。","举起星星吐司"],
	"parcels:0":["mitt",0,"这包软绵绵的，还长了两只耳朵。","拆开 Nobi 的小包"],
	"parcels:4":["handle",1,"Nobi，帮我拿一下，我得腾出手来拆。","抽掉 Bobo 的绳结"],
	"parcels:6":["clip",2,"这只小脚丫怎么看着这么眼熟呀？","拉出小熊书签"],
	"stockings:7":["stocking",4,"袜子这么沉！谁帮我托一下，别让它掉地上啦。","抖抖圣诞袜"],
	"prints:0":["print",0,"让我看看背面，别用力拽啊。","翻开第一张照片"],
	"prints:3":["match",2,"你们俩先别收起来，把你俩的挨在一起试试。","拼一拼这两张"],
	"parcel:4":["gift",3,"你帮我捏着这边，别把纸撕坏了。","解开蝴蝶结"],
	"album:0":["unfold",2,"我帮你拿着这头，你慢慢拉。","展开小相册"],
	"album:7":["insert",4,"这张放在哪里好呢？你来放吧。","把合影放在中间"],
	"mantel:0":["place",3,"放在哪里好呢？我想一抬头就能看见咱们五个。","餐桌边的矮柜","圣诞树旁边"],
	"mantel:10":["go",1,"书放我包里啦。围巾都系好了没？","一起去北口"],
	"street:3":["turn",2,"Nobi，爪子借我用一下。风一吹，这页又翻回去啦。","翻到最后一页"],
	"answer:3":["wait",3,"来，我听着呢。","等它敲完"],
	"encore:0":["beat",4,"昨天是我叫你们，今天换我在底下等啦。","敲鼓面","让 Banban 敲"],
	"encore:4":["go",2,"楼下还有没有空桌子呀？","下楼吃大排档"],
	"walk:11":["order",3,"一份砂锅，一碗面，一盘炒饭。还得多要个小空碗。","入座点菜"],
	"lunch:4":["note",4,"先把碗端稳啦，再慢慢看。","抽出那张买菜单"],
	"lunch:14":["draw",-1,"海星旁边多了一只嘴上挂着面条的小猫。","在旁边添只碗"],
	"lunch:17":["end",1,"老板，麻烦再给我们添一碗！","吃好啦"],
}
const CAST:={"paper":0,"market":0,"kitchen":4,"cook":4,"pot":4,"meal":0,"coats":1,"sewing":0,"parcels":2,"spring":2,"quilt":1,"morning":3,"hearth":4,"breakfast":0,"stockings":2,"prints":0,"parcel":3,"street":4,"answer":3,"walk":2}
const STALL:={"octopus":1,"sweet":2,"fish":3,"candy":9}
const EPISODES:=["scarf","star","photo","book","midnight"]
const DISHES:=["灯下砂锅","热汤面","大排档炒饭"]
# 开场已经围桌坐好，拿到纸笔时只切近景。
const STEPS:=["scarf","milk","octopus","sweet","fish","pages","quilt","spring","hearth","breakfast","parcels"]
const LOCATION:={"paper":"menu","coats":"frame","sewing":"meal","parcels":"frame","breakfast":"menu","stockings":"frame","prints":"frame","parcel":"frame","album":"frame","mantel":"frame"}
static func spot(st)->String:
	return LOCATION.get(st.key,st.key)

static func chapter(st)->String:
	var label:=""
	for span in CHAPTERS:
		if st.ORDER.find(st.key)<st.ORDER.find(span[0]):break
		label=span[1]
	return label

static func stamp(st)->String:
	return st.key+":"+str(st.line)

static func content(st)->Array:
	var lines:Array=Pages[st.key].lines
	if st.line>=lines.size():return []
	return lines[st.line]



static func duration(words:String)->float:
	# 英文名字读起来跟两个汉字差不多。标点也有停顿，短的答话单独留出反应。
	var units:=0
	var name_run:=false
	for i in words.length():
		var c:=words.unicode_at(i)
		if c==32:continue
		if (c>=65 and c<=90) or (c>=97 and c<=122):
			if not name_run:units+=2
			name_run=true
		else:
			name_run=false
			units+=1
	return maxf(2.15,.84+float(units)/6.85)
