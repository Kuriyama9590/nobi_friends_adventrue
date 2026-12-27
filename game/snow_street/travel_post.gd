extends RefCounted
## 旅行商人周三到玄关。六次换物各用一格随身便当，收件沿用原信袋，邮戳跟着已拆的包裹。
const Diary=preload("res://snow_street/family_diary.gd")
const Calendar=preload("res://snow_street/family_calendar.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const TITLES:=["山坡暖灯","莓果钟楼","海边的早班车","雪松小径","橘色茶山","晨雾风车"]
const SYMBOLS:=["木屋","蛋糕","列车","树灯","喝茶","花草"]
const LINES:=[
	"从山坡往下看，小小的窗一扇一扇亮起来。给你捎了煮一锅浓汤的材料。",
	"钟声响了六下，面包店刚刚开门。把顶上那颗最红的草莓留给谁？",
	"早班车沿着海岸开。站台卖的饭团还热着，海苔另装一小袋，吃的时候才包上。",
	"松针抖下一蓬雪，刚好落在篮子边。一路背回来的南瓜，烤着吃最香。",
	"山路拐了两道弯，风里全是苹果的香气。泡一壶茶，把窗边的好位置留给朋友。",
	"天刚蒙蒙亮，风车就把屋顶的薄雾拨开了。给你留了做草莓牛奶的那一份。"
]

static func wednesday(key:int)->bool:
	return Diary._date_ok(key) and Calendar.weekday(key)==2 and Calendar.next_day(key)!=0

static func next_visit(key:int)->int:
	for step in 7:
		if wednesday(key):return key
		if key<=0:break
		key=Calendar.next_day(key)
	return 0

static func letter(mail,index:int)->Dictionary:
	for row in mail.letters:
		if row.type=="travel" and row.sender==index:return row
	return {}

static func collected(mail,index:int)->bool:
	return letter(mail,index).get("opened",false)

static func stamped(mail)->int:
	var count:=0
	for row in mail.letters:
		if row.type=="travel" and row.opened:count+=1
	return count

static func sent(mail,key:int)->bool:
	for row in mail.letters:
		if row.type=="travel" and row.date==key:return true
	return false

static func available(mail,key:int)->bool:
	return wednesday(key) and not sent(mail,key) and stamped(mail)<TITLES.size()

static func valid_letter(row:Dictionary,seen:Array,dates:Array)->bool:
	if not row.sender is int or row.sender not in range(TITLES.size()) or row.sender in seen:return false
	if not wednesday(row.date) or row.date in dates or row.reply!=-1:return false
	if not row.detail.is_valid_int() or row.detail.to_int()<0 or str(row.detail.to_int())!=row.detail:return false
	seen.append(row.sender)
	dates.append(row.date)
	return true

static func valid_receipts(mail,book,active:bool)->bool:
	# 一道完整蛋糕切片后可以在不同周寄出，寄走的总数不能超过账本实际分出的份数。
	var sent_count:={}
	for row in mail.letters:
		if row.type!="travel":continue
		var id:int=row.detail.to_int()
		if not active or id<0 or id>=book.entries.size():return false
		var entry:Dictionary=book.entries[id]
		var result:=Recipes.resolve(entry.plan)
		if result.is_empty() or not Recipes.table_food(result.dish) or (result.portions>1 and not entry.cut):return false
		sent_count[id]=int(sent_count.get(id,0))+1
		if sent_count[id]>entry.used:return false
	return true

static func send(sim,mail,index:int,parcel:Dictionary,today:int)->bool:
	if not is_same(sim.days.mail,mail) or not mail.near(sim):return mail._fail("到玄关信袋前交便当吧。")
	if today!=Diary.day(sim) or not wednesday(today):return mail._fail("商人每周三来，便当还在你身边。")
	if index not in range(TITLES.size()) or not letter(mail,index).is_empty():
		return mail._fail("这趟已经换过啦，挑另一张小画吧。")
	if sent(mail,today):return mail._fail("这一趟的饭盒已经带走了，下周三再见。")
	if mail.serial>=2147483647:return mail._fail("信袋编号已满，便当留在身边。")
	var book=sim.days.kitchen
	var at:int=book.packs.find_custom(func(item):return is_same(item,parcel))
	if at<0 or parcel.who!=sim.selected or parcel.box=="留饭":return mail._fail("只用自己随身便当里的一格。")
	var id:int=parcel.id
	if id<0 or id>=book.entries.size():return mail._fail("换一格便当吧。")
	var entry:Dictionary=book.entries[id]
	var result:=Recipes.resolve(entry.plan)
	if result.is_empty() or not Recipes.table_food(result.dish) or entry.used>=result.portions or (result.portions>1 and not entry.cut):
		return mail._fail("这份便当不能带上路。")
	# 全部核对后才将预留改为实扣。商人带走的菜不登记为家里人的试吃或偏爱。
	book.take_parcel(at,true)
	mail._add(sim,"travel",index,sim.selected,str(id))
	var line:String=sim.HEROES[sim.selected]+" 把一份"+result.dish+"交给了旅行商人，等一张《"+TITLES[index]+"》。"
	sim.days.diary.record(sim,"信箱",[sim.selected],line)
	return mail._mark(sim,"换好啦。明天到信袋里收明信片和食材吧。")
