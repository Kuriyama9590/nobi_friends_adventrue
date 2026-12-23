extends RefCounted
## 柜台上的一次试做。仅保存这一页的选择，结果交给原订单，不能直接改库存或钱包。
const Catalog=preload("res://snow_street/shop_catalog.gd")
const STATIONS:={
	"田野集":["scale","配一篮暖汤菜",["胡萝卜","白菜","香菇"],[90,160,50]],
	"红果篮":["scale","配一篮冬果",["草莓","苹果","蜜橘"],[40,130,70]],
	"麦穗巷":["cake","一人一角",["草莓夹心蛋糕"]],
	"松风茶屋":["tea","沏一盏松风",["松风煎茶","松风热茶"]],
	"青岚茶行":["tea","试试新茶",["青岚龙井","桂花乌龙","陈皮白茶"]]
}
const TOPPINGS:=["草莓","蓝莓","薄荷"]
const NAMES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const MIXES:=[[1,1,1],[1,2,0],[2,1,1],[1,0,3],[0,1,2],[1,1,2],[2,2,1],[0,2,3]]
const TEA_WINDOW:=.032
var shop:=""
var title:=""
var kind:=""
var s:={}
var weights:Array=[]
var moves:Array=[]
var pick:=0
var wants:Array=[]
var steep:=0
var target_mix:Array=[]

func begin(name:String,seed_index:int)->void:
	shop=name
	var station:Array=STATIONS[name]
	kind=station[0]
	title=station[1]
	pick=0
	moves.clear()
	wants.clear()
	s={"items":station[2].duplicate()}
	match kind:
		"scale":
			weights=station[3]
			target_mix=MIXES[posmod(seed_index,MIXES.size())]
			s.counts=[0,0,0]
			s.total=0
			s.target=0
			for i in 3:s.target+=int(weights[i])*int(target_mix[i])
		"cake":
			s.spots=[]
			s.toppings=[-1,-1,-1,-1,-1]
			s.cursor=0
			for i in 5:
				var a:=i*TAU/5.
				s.spots.append(Vector2(300.+174.*sin(a),161.-95.*cos(a)))
				wants.append(-1)
			# 两个小小的点名要求，另外三角留给玩家自己装饰。
			var first:=posmod(seed_index,5)
			wants[first]=posmod(seed_index,3)
			wants[(first+2)%5]=posmod(seed_index+1,3)
		"tea":
			steep=posmod(seed_index,s.items.size())
			s.dark=steep==1
			s.pouring=false
			s.amount=0.
			s.target=[.55,.65,.75,.8][posmod(seed_index+steep*2,4)]

func filled()->int:
	if kind=="cake":return 5-s.toppings.count(-1)
	if kind=="scale":return int(s.counts[0])+int(s.counts[1])+int(s.counts[2])
	return roundi(s.amount*100.)

func ready()->bool:
	match kind:
		"scale":return s.total==s.target and filled()<=6
		"cake":
			for i in 5:
				if s.toppings[i]<0 or (wants[i]>=0 and s.toppings[i]!=wants[i]):return false
			return true
		"tea":return not s.pouring and absf(s.amount-s.target)<=TEA_WINDOW
	return false

func add(i:int)->void:
	if kind!="scale" or i<0 or i>=3 or filled()>=6:return
	s.counts[i]+=1
	s.total+=weights[i]
	moves.append(i)

func top(i:int)->void:
	if kind!="cake" or i<0 or i>=5:return
	if s.toppings[i]!=pick:moves.append([i,s.toppings[i]])
	s.toppings[i]=pick
	for step in range(1,6):
		var next:=(i+step)%5
		if s.toppings[next]<0 or (wants[next]>=0 and s.toppings[next]!=wants[next]):
			s.cursor=next
			return
	s.cursor=i

func undo()->void:
	if moves.is_empty():return
	var last:Variant=moves.pop_back()
	match kind:
		"scale":
			s.counts[last]-=1
			s.total-=weights[last]
		"cake":
			s.cursor=last[0]
			s.toppings[last[0]]=last[1]

func pour(amount:float)->void:
	if kind=="tea":s.amount=clampf(float(s.amount)+amount,0.,1.)

func bundle()->Dictionary:
	var offer:={}
	if not ready():return offer
	match kind:
		"scale":
			for i in 3:
				if s.counts[i]>0:offer[s.items[i]]=s.counts[i]
		"cake":offer[s.items[0]]=1
		"tea":offer[s.items[steep]]=1
	return offer

func addition()->int:
	var offer:=bundle()
	var cost:=0
	for item in offer:cost+=Catalog.price(shop,item)*int(offer[item])
	return cost

func progress_text()->String:
	if kind=="scale":return "%d / %d 克   ·   %d / 6 份"%[s.total,s.target,filled()]
	if kind=="cake":
		if ready():return "五角都装饰好了"
		var i:int=s.cursor
		return NAMES[i]+(" 想要"+TOPPINGS[wants[i]] if wants[i]>=0 else " 这角随你搭配")
	return "%s    %d%% / %d%%"%[s.items[steep],filled(),roundi(s.target*100.)]

func tip()->String:
	if ready():
		if kind=="scale":return "两边一样重了，可以装进篮子啦"
		if kind=="tea":return "刚好停在金线旁，留一点空吹凉"
		return "准备切开之前，看看每个人的那一角"
	if kind=="cake":
		var likes:PackedStringArray=[]
		for j in 5:
			if wants[j]>=0:likes.append(NAMES[j]+" 要"+TOPPINGS[wants[j]])
		return "，".join(likes)+"，其余随意"
	if kind=="scale":
		if s.total>s.target:return "重了 %d 克，撤下最后一份试试"%(s.total-s.target)
		if filled()==6:return "篮子满了，换一种搭配吧"
		return "还差 %d 克，点右边的食材上秤"%(s.target-s.total)
	if s.amount>s.target+TEA_WINDOW:return "多了一点，舀出一小勺吧"
	return "按住注水，松手停。也可以逐勺加水"
