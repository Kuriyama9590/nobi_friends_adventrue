extends RefCounted
## 午饭后的自由生活。伙伴的行动占用正常待办，邀请本身只是一张可收起的小纸条。
const Choices=preload("res://snow_street/friend_habits_choices.gd")
const Moments=preload("res://snow_street/companion_choices.gd")
const Pose=preload("res://snow_street/companion_pose.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const Calendar=preload("res://snow_street/family_calendar.gd")
const Lost=preload("res://snow_street/family_lost.gd")
const Idle=preload("res://snow_street/friend_habits_idle.gd")
const MAX_EVENTS:=12
const MAX_OFFERS:=3
# 三次机会最早从早上六点半、午饭前、傍晚开始。自然过夜时保留白天的邀约。
const OFFER_FROM:=[390.,690.,990.]
const OFFER_TIME:=24.
const PAUSE_TIME:=80.
const HOLD_TIME:=240.
const FIELDS:=["version","memory","recent","day","count","next_offer","serial","invite","runs"]
const ITEM_FIELDS:=["lead","mate","index","id","day","start","elapsed","viewer"]
var memory:=[[],[],[],[],[]]
var recent:=[[],[],[],[],[]]
var day:=0
var count:=0
var next_offer:=0.
var serial:=0
var invite:={}
var runs:={}
var lost:=Lost.new()
var idle:=Idle.new()
# 四格兴趣轮换会被独处挤掉，单独保留今天和昨天明确婉拒、中止的组合。
var declined:=[]

static func enabled(sim)->bool:
	return sim.days.purse.unlocked and sim.days.tale.at_leisure()

static func _date(key:int)->int:
	var stamp:=Time.get_unix_time_from_datetime_dict({"year":key/10000,"month":key/100%100,"day":key%100})
	return stamp/86400

static func _open(sim)->bool:
	return enabled(sim) and not sim.meeting and sim.story<=0. and sim.days.night.active<0 and not sim.days.night.ending and not sim.is_bedtime() and not sim.days.games.active() and not (sim.days.using!="" and sim.days.until>sim.time)

static func _reserved(sim,i:int)->bool:
	var duet=sim.days.duet
	if i not in duet.PARTY:return false
	if duet.action!="" or duet.state=="invited":return true
	if duet.state not in ["waiting","later"] or not duet.at_home(sim):return false
	var today:=Diary.day(sim)
	return today>duet.day if duet.day>=10000 else today%10000!=duet.day

static func _free(sim,i:int)->bool:
	if i==sim.tracks_occupant:return false
	var person:Dictionary=sim.people[i]
	return person.auto and sim.team(i).size()==1 and Moments.free_to_play(person) and person.remaining<=0. and not person.bath_wait and not _reserved(sim,i)

## 整队停稳时的原地呼应只借用空档，不改变任何人的 auto、队伍或自由活动开关。
## 习惯邀约、在途邀约和窗边读画仍优先，避免两套演出争同一组角色。
func ambient_quiet(sim)->bool:
	if sim.manual or sim.meeting or sim.story>0. or sim.pace<=0. or sim.is_bedtime():
		return false
	if sim.days.night.active>=0 or sim.days.night.ending or sim.days.games.active():
		return false
	if sim.days.duet.action!="" or not sim.days.bonds.action.is_empty():
		return false
	if sim.days.furniture.reading.active() or sim.days.tale.active():
		return false
	if sim.days.using!="" and sim.days.until>sim.time:
		return false
	if _pair_running() or not invite.is_empty() or idle.speaking(sim):
		return false
	return true

func ambient_ok(sim,ids:Array)->bool:
	if not ambient_quiet(sim):
		return false
	for raw in ids:
		var i:int=int(raw)
		if i not in range(5) or i==sim.tracks_occupant:
			return false
		var person:Dictionary=sim.people[i]
		if person.zone!=sim.actor().zone or not Moments.free_to_play(person) or person.bath_wait:
			return false
		if _reserved(sim,i) or _listed(i):
			return false
		if i in sim.days.river.party or i==sim.days.river.fisher or i==sim.days.river.host:
			return false
	return true

func _roll_day(sim)->void:
	var today:=Diary.day(sim)
	if today==day:return
	day=today
	count=0
	next_offer=sim.time
	invite.clear()
	declined=declined.filter(func(row):return _date(today)-_date(row.day)==1)
	for i in 5:
		memory[i]=memory[i].filter(func(row):return _date(today)-_date(row.day) in range(7))
		recent[i]=recent[i].filter(func(row):return _date(today)-_date(row.day) in range(3))
	sim.days.wave+=1

## 只由日记去重后的通知调用。这里不回写日记，也不替旁观者记住别人的经历。
func remember(sim,kind:String,who:Array,detail:String)->void:
	if not enabled(sim) or kind.is_empty() or detail.is_empty() or not Diary._valid_people(who):return
	_roll_day(sim)
	for i in who:
		memory[i].append({"day":day,"kind":kind.left(24),"detail":detail.left(120)})
		if memory[i].size()>MAX_EVENTS:memory[i].pop_front()

func interests(sim,i:int)->Dictionary:
	var scores:={}
	var today:=_date(Diary.day(sim))
	for item in memory[i]:
		var age:=today-_date(item.day)
		if age<0 or age>=7:continue
		var kind:=Choices.interest(item.kind,item.detail)
		scores[kind]=int(scores.get(kind,0))+7-age
	return scores

func profile(sim,i:int)->Dictionary:
	var scores:=interests(sim,i)
	var favorite:=""
	var top:=0
	for kind in scores:
		if scores[kind]>=top:
			favorite=kind
			top=scores[kind]
	var sky:=Calendar.weather(sim)
	var mood:="想活动一下"
	if sky.night:mood="想安静一会儿"
	elif sky.heavy:mood="想看看雪"
	if favorite=="厨房":mood="惦记着下一顿"
	elif favorite=="合奏":mood="想跟着节拍动一动"
	elif favorite=="玩雪" and sky.heavy:mood="想再去接雪花"
	elif favorite=="阅读" and sky.night:mood="想在灯下读一页"
	var person:Dictionary=sim.people[i]
	var status:String=sim.current(i)
	if person.tasks.is_empty() and not person.moving and person.busy=="":
		status="有空" if person.auto else "自由活动已关"
		if person.auto and sim.team(i).size()>1:status="和队伍同行"
		if person.auto and i==sim.selected:status="正在跟你走"
	return {"mood":mood,"favorite":favorite,"status":status,"temper":Choices.TEMPER[i],"weather":sky.label}

func _recent_count(i:int,index:int,paired:bool)->int:
	var n:=0
	for item in recent[i]:
		if item.index==index and (item.mate>=0)==paired:n+=1
	return n

func _choose(sim,lead:int,mate:int)->int:
	var paired:=mate>=0
	var scores:=interests(sim,lead)
	var best:=-1
	var high:=-INF
	var person:Dictionary=sim.people[lead]
	var sky:=Calendar.weather(sim)
	# 只取场景风雪、暮色的目标值，调时后无需等待视觉过渡。
	var minute:float=sim.minutes
	var wind:=smoothstep(-.42,.42,-sin(minute*TAU/30.))
	var twilight:=1.-smoothstep(308.,402.,minute)+smoothstep(1070.,1170.,minute)
	for index in (Choices.EVENING_INDEX if paired else 3):
		if not Choices.available(sim,lead,index,paired):continue
		if paired and _already_asked(lead,mate,index):continue
		var spec:=Choices.activity(lead,index,paired)
		var zone:int=sim.Plan.PLACES[spec[0]][0]
		var weight:=3. if zone not in [0,3] else 0.
		if paired and index>=2 and int(scores.get(spec[3],0))<7:continue
		if zone==person.zone:weight+=2.-minf(1.5,person.p.distance_to(spec[1])*.12)
		if zone in [0,3]:
			weight+=3.*wind-2.*twilight
			if sky.heavy:weight+=3.
			if sky.night:weight-=2.
		elif sky.night and spec[3] in ["休息","阅读","家里"]:weight+=2.
		if spec[3]=="厨房" and not sim.bag.items(7).is_empty():weight+=1.
		if spec[3]=="家里" and sim.tree_on:weight+=1.
		if spec[3]=="玩雪" and sim.done.has("yard_snow"):weight+=1.
		if spec[0]=="圣诞树" and "lamps" in sim.days.placed:weight+=1.5
		if spec[0]=="客厅" and "globe" in sim.days.placed:weight+=wind
		if spec[0]=="餐桌" and "tea" in sim.days.placed:weight+=1.
		weight+=minf(9.,float(scores.get(spec[3],0))*.42)
		weight-=float(_recent_count(lead,index,paired))*5.
		if paired and not recent[lead].is_empty() and recent[lead].back().mate>=0 and index==recent[lead].back().index:weight-=3.
		if weight>high:
			high=weight
			best=index
	if paired and best<0 and _continue_day(sim,lead,mate):
		return Choices.EVENING_INDEX
	return best

func _continue_day(sim,lead:int,mate:int)->bool:
	if count!=MAX_OFFERS-1 or sim.minutes<OFFER_FROM[count]:return false
	if _already_asked(lead,mate,Choices.EVENING_INDEX):return false
	if not Choices.available(sim,lead,Choices.EVENING_INDEX,true):return false
	# 发过邀请不等于一起玩过。只有当日日记里实到的两只，才能接着白天的话题聊。
	var page:Dictionary=sim.days.diary.pages.get(day,{})
	for line in page.get("lines",[]):
		if line.kind=="生活邀约" and lead in line.who and mate in line.who:return true
	return false

func _already_asked(lead:int,mate:int,index:int)->bool:
	for row in declined:
		if row.lead==lead and row.mate==mate and row.index==index:return true
		# 厨房和合奏是共用提议。换个发起人也不能把刚婉拒的同一件事再问一遍。
		if row.lead==mate and row.mate==lead and row.index==index and index in [2,3]:return true
	# 当天不重发，换日后也别把上一封邀请原样再送一遍。
	var latest:=true
	for j in range(recent[lead].size()-1,-1,-1):
		var row:Dictionary=recent[lead][j]
		if row.mate<0:continue
		if row.day!=day and not latest:break
		if row.mate==mate and row.index==index:return true
		latest=false
	return false

func _last_lead(i:int)->int:
	for j in range(recent[i].size()-1,-1,-1):
		if recent[i][j].mate>=0:return recent[i][j].day
	return 0

func _mate(sim,lead:int)->int:
	var result:=-1
	var best:=-INF
	for i in 5:
		if i==lead or not _free(sim,i) or idle.speaking(sim,i):continue
		var score:=1. if i==Choices.FAVORITE[lead] else 0.
		var a:Dictionary=sim.people[lead]
		var b:Dictionary=sim.people[i]
		if a.zone==b.zone:score+=3.-minf(a.p.distance_to(b.p)*.17,2.)
		for row in recent[lead]:
			if row.mate==i:score-=2.
		for row in recent[i]:
			if row.mate==lead:score-=2.
		if score>best:
			best=score
			result=i
	return result

func _new(sim,lead:int,mate:int,index:int)->Dictionary:
	serial+=1
	return {"lead":lead,"mate":mate,"index":index,"id":serial,"day":day,"start":sim.time,"elapsed":0.,"viewer":sim.selected}

func _listed(i:int)->bool:
	if not invite.is_empty() and i in [invite.lead,invite.mate]:return true
	for row in runs.values():
		if i in [row.lead,row.mate]:return true
	return false

## 由原日常调度在轮次递增前调用。通关后即使暂时没空，也不回落到会改动家居的旧任务。
func schedule(sim,i:int)->bool:
	if not enabled(sim):return false
	_roll_day(sim)
	if not _open(sim) or sim.manual or i==sim.selected or not _free(sim,i) or _listed(i):return true
	# 自动调度先于回忆推进。留出开口、稍后和已接下的时间，别让独处或第三人的邀请打断这两只。
	var bonds=sim.days.bonds
	var reserved:bool=bonds.holds_pair(sim)
	if reserved and i in [bonds.invite.lead,bonds.invite.mate]:return true
	if not reserved and invite.is_empty() and count<MAX_OFFERS and sim.minutes>=OFFER_FROM[count] and sim.time>=next_offer and not _pair_running():
		var mate:=_mate(sim,i)
		if mate>=0:
			var lead:=i
			var last:=_last_lead(i)
			# 两位都自由时，优先让近几天较少发起的伙伴先开口。玩家控制的角色仍只作受邀方。
			if mate!=sim.selected and last!=day and last>_last_lead(mate):
				lead=mate
				mate=i
			var index:=_choose(sim,lead,mate)
			if index>=0 and not Choices.points(sim,lead,index,mate).is_empty():
				invite=_new(sim,lead,mate,index)
				# 发出就计入轮换，婉拒和中止也能让下一次邀约换个内容。
				_note_choice(lead,mate,index)
				count+=1
				next_offer=sim.time+PAUSE_TIME
				sim.days.wave+=1
				return true
	var alone:=_choose(sim,i,-1)
	if alone>=0:_start(sim,_new(sim,i,-1,alone))
	return true

func _pair_running()->bool:
	for row in runs.values():
		if row.mate>=0:return true
	return false

func _start(sim,row:Dictionary)->bool:
	var paired:bool=row.mate>=0
	var spec:=Choices.activity(row.lead,row.index,paired)
	var zone:int=sim.Plan.PLACES[spec[0]][0]
	var points:=Choices.points(sim,row.lead,row.index,row.mate)
	if points.is_empty():return false
	var ids:Array=[row.lead,row.mate] if paired else [row.lead]
	for n in ids.size():
		var i:int=ids[n]
		var label:String=spec[5].trim_suffix("。") if not paired else "和"+sim.HEROES[ids[1-n]]+"去"+spec[0]
		# 空 kind 不触发消费、物品、成就和任务完成副作用。等同伴到齐后才开始计时。
		sim.queue(i,zone,points[n],label,"","",HOLD_TIME)
		sim.people[i].tasks.back().habit_id=row.id
	row.start=sim.time
	row.viewer=sim.selected
	runs[row.lead]=row
	sim.days.wave+=1
	return true

func can_accept(sim)->bool:
	if invite.is_empty() or not _open(sim) or sim.manual or sim.pace<=0. or day!=Diary.day(sim):return false
	if sim.time<invite.start or sim.time>=invite.start+OFFER_TIME:return false
	return _free(sim,invite.lead) and _free(sim,invite.mate) and Choices.available(sim,invite.lead,invite.index,true)

func respond(sim,choice:String,id:=-1)->bool:
	if invite.is_empty() or (id>=0 and invite.id!=id) or choice not in ["accept","later","decline"]:return false
	if not enabled(sim) or day!=Diary.day(sim) or sim.time>=invite.start+OFFER_TIME:return false
	if choice=="accept" and (not can_accept(sim) or not _start(sim,invite)):return false
	if choice=="later":
		if not can_accept(sim):return false
		invite.start=sim.time+30.
		sim.days.wave+=1
		return true
	if choice=="decline":
		_remember_no(invite)
		next_offer=maxf(next_offer,sim.time+120.)
	invite={}
	sim.days.wave+=1
	return true

func _owns(a:Dictionary,row:Dictionary)->bool:
	return not a.tasks.is_empty() and a.tasks[0].get("habit_id",-1)==row.id and a.tasks[0].kind==""

func _release(sim,row:Dictionary)->void:
	for i in [row.lead,row.mate]:
		if i<0:continue
		var a:Dictionary=sim.people[i]
		if not _owns(a,row):
			# 玩家把自己的待办挪到前面时，只摘掉排在后面的旧邀约。
			a.tasks=a.tasks.filter(func(task):return task.get("habit_id",-1)!=row.id or task.kind!="")
			continue
		var rest:Array=a.tasks.slice(1)
		sim.clear(i)
		a.tasks=rest
		if rest.is_empty():a.next_idle=sim.time+26.+i*2.
	runs.erase(row.lead)
	sim.days.wave+=1

func _remember_no(row:Dictionary)->void:
	if row.mate<0 or row.day!=day or count==0:return
	for old in declined:
		if old.lead==row.lead and old.mate==row.mate and old.index==row.index:return
	declined.append({"day":day,"lead":row.lead,"mate":row.mate,"index":row.index})

func _interrupt(sim,row:Dictionary)->void:
	_remember_no(row)
	_release(sim,row)

func cancel(sim,id:int)->bool:
	for row in runs.values():
		if row.id==id:
			_interrupt(sim,row)
			return true
	return false

func _note_choice(i:int,mate:int,index:int)->void:
	recent[i].append({"day":day,"index":index,"mate":mate})
	if recent[i].size()<=4:return
	# 独处轮次比邀约频繁得多。四格旧档里给最近两次结伴和两次独处各留位置。
	var solo:=0
	for row in recent[i]:
		if row.mate<0:solo+=1
	for j in recent[i].size():
		if (recent[i][j].mate<0)==(solo>2):
			recent[i].remove_at(j)
			return

func _finish(sim,row:Dictionary)->void:
	var ids:Array=[row.lead,row.mate] if row.mate>=0 else [row.lead]
	var spec:=Choices.activity(row.lead,row.index,row.mate>=0)
	_release(sim,row)
	if row.mate>=0:
		# 活动编号按发起者分别定义，不能把别人的编号记成自己的提议。双方的兴趣都由日记记录。
		sim.days.diary.record(sim,"生活邀约",ids,spec[5])
	else:_note_choice(row.lead,-1,row.index)

func _step(sim,row:Dictionary,dt:float)->void:
	var ready:=true
	var ids:Array=[row.lead,row.mate] if row.mate>=0 else [row.lead]
	if not _open(sim) or sim.time-row.start>180. or row.day!=day or (sim.selected in ids and (sim.selected!=row.viewer or sim.manual)):
		_interrupt(sim,row)
		return
	for i in ids:
		var a:Dictionary=sim.people[i]
		if not _owns(a,row) or a.tasks.size()!=1 or not a.auto or a.bath_wait or sim.team(i).size()!=1 or _reserved(sim,i):
			_interrupt(sim,row)
			return
		var task:Dictionary=a.tasks[0]
		if a.zone!=task.z or a.p.distance_to(task.goal)>.15 or a.busy!=task.label or a.remaining<=0.:
			ready=false
	if not ready:return
	if row.mate>=0 and not Moments.near(sim,row.lead,row.mate,1.8):
		_interrupt(sim,row)
		return
	var spec:=Choices.activity(row.lead,row.index,row.mate>=0)
	row.elapsed+=dt
	if row.elapsed>=Moments.LENGTH[spec[2]]:_finish(sim,row)

func update(sim,dt:float)->void:
	if dt<=0. or sim.pace<=0. or not enabled(sim):return
	_roll_day(sim)
	# 点过稍后，等到约定时刻再检查空闲。期间可以先走两步、办件事，不会自动接下。
	if not invite.is_empty() and sim.time>=invite.start and (sim.time-invite.start>=OFFER_TIME or not _open(sim) or not _free(sim,invite.lead) or not _free(sim,invite.mate) or not Choices.available(sim,invite.lead,invite.index,true)):
		invite.clear()
		sim.days.wave+=1
	for row in runs.values():_step(sim,row,dt)

## 在原有生活动作没有占用角色时复用其姿态。只改显示关节，不接管镜头。
func pose(game,i:int)->Dictionary:
	var sim=game.sim
	if not enabled(sim) or sim.days.duet.action!="" or game.tale.guiding() or game.eve.active:return {}
	if not invite.is_empty() and i==invite.lead and sim.time>=invite.start and sim.time<invite.start+2.4 and _free(sim,i):
		var signal_pose:={"kind":"signal","length":2.4,"ids":[i],"lead":i,"friend":-1}
		return Pose.frame(signal_pose,sim.time-invite.start,i,sim,game.camera,Vector2.ZERO,game.ui.motion_off)
	for row in runs.values():
		if i not in [row.lead,row.mate] or row.elapsed<=0. or not _owns(sim.people[i],row):continue
		var spec:=Choices.activity(row.lead,row.index,row.mate>=0)
		var ids:Array=[row.lead,row.mate] if row.mate>=0 else [row.lead]
		var event:={"kind":spec[2],"length":Moments.LENGTH[spec[2]],"ids":ids,"lead":row.lead,"friend":row.mate}
		var frame:=Pose.frame(event,row.elapsed,i,sim,game.camera,Vector2.ZERO,game.ui.motion_off)
		if not frame.is_empty():frame["habit_elapsed"]=row.elapsed
		return frame
	return lost.pose(game,i)

func save()->Dictionary:
	if day==0:return {}
	var data:={"version":1,"memory":memory.duplicate(true),"recent":recent.duplicate(true),"day":day,"count":count,"next_offer":next_offer,"serial":serial,"invite":invite.duplicate(true),"runs":runs.duplicate(true)}
	if lost.step!=Lost.IDLE:data.lost=lost.save()
	if not declined.is_empty():data.declined=declined.duplicate(true)
	return data

static func _valid_item(row:Variant,limit:int)->bool:
	if not row is Dictionary or row.size()!=ITEM_FIELDS.size() or not row.has_all(ITEM_FIELDS):return false
	for key in ["lead","mate","index","id","day","viewer"]:
		if not row[key] is int:return false
	if row.lead not in range(5) or row.mate not in range(-1,5) or row.mate==row.lead or row.viewer not in range(5):return false
	if row.index not in range(3 if row.mate<0 else Choices.EVENING_INDEX+1) or row.id<1 or row.id>limit or not Diary._date_ok(row.day):return false
	for key in ["start","elapsed"]:
		if not row[key] is float or not is_finite(row[key]) or row[key]<0.:return false
	return row.elapsed<=9.

static func _valid_declined(rows:Variant,today:int,count_today:int)->bool:
	if not rows is Array or rows.is_empty() or rows.size()>MAX_OFFERS*2:return false
	var counts:=[0,0]
	var seen:=[]
	for row in rows:
		if not row is Dictionary or row.size()!=4 or not row.has_all(["day","lead","mate","index"]):return false
		if not Diary._date_ok(row.day) or not Diary._valid_people([row.lead,row.mate]):return false
		if not row.index is int or row.index not in range(Choices.EVENING_INDEX+1):return false
		var age:=_date(today)-_date(row.day)
		var key:=[row.lead,row.mate,row.index]
		if age not in [0,1] or key in seen:return false
		seen.append(key)
		counts[age]+=1
	return counts[0]<=count_today and counts[1]<=MAX_OFFERS

static func _valid(data:Dictionary)->bool:
	if data.size()!=FIELDS.size()+int(data.has("lost"))+int(data.has("declined")) or not data.has_all(FIELDS) or not data.version is int or data.version!=1:return false
	if not Diary._date_ok(data.day) or not data.count is int or data.count not in range(MAX_OFFERS+1):return false
	if data.has("declined") and not _valid_declined(data.declined,data.day,data.count):return false
	if not data.serial is int or data.serial<0 or data.serial>2147483647:return false
	if not data.next_offer is float or not is_finite(data.next_offer) or data.next_offer<0.:return false
	if not data.memory is Array or data.memory.size()!=5 or not data.recent is Array or data.recent.size()!=5:return false
	for i in 5:
		if not data.memory[i] is Array or data.memory[i].size()>MAX_EVENTS:return false
		for row in data.memory[i]:
			if not row is Dictionary or row.size()!=3 or not row.has_all(["day","kind","detail"]) or not Diary._date_ok(row.day):return false
			if not row.kind is String or row.kind.is_empty() or row.kind.length()>24 or not row.detail is String or row.detail.is_empty() or row.detail.length()>120:return false
		if not data.recent[i] is Array or data.recent[i].size()>4:return false
		for row in data.recent[i]:
			if not row is Dictionary or row.size()!=3 or not row.has_all(["day","mate","index"]) or not Diary._date_ok(row.day):return false
			if not row.mate is int or row.mate not in range(-1,5) or row.mate==i or not row.index is int or row.index not in range(3 if row.mate<0 else Choices.EVENING_INDEX+1):return false
	if not data.invite is Dictionary or not data.runs is Dictionary or data.runs.size()>5:return false
	var used:=[]
	var tokens:=[]
	var pair:=false
	if not data.invite.is_empty():
		if not _valid_item(data.invite,data.serial) or data.invite.mate<0 or data.invite.day!=data.day or data.invite.elapsed!=0.:return false
		used=[data.invite.lead,data.invite.mate]
		tokens.append(data.invite.id)
		pair=true
	for key in data.runs:
		var row:Variant=data.runs[key]
		if not key is int or not _valid_item(row,data.serial) or key!=row.lead or row.id in tokens or row.lead in used:return false
		tokens.append(row.id)
		used.append(row.lead)
		if row.mate>=0:
			if pair or row.mate in used:return false
			pair=true
			used.append(row.mate)
	return true

func restore(data:Variant)->bool:
	if not data is Dictionary or (not data.is_empty() and not _valid(data)):return false
	var restored:=Lost.new()
	if data.has("lost") and not restored.restore(data.lost):return false
	var copy:Dictionary=data.duplicate(true)
	idle=Idle.new()
	lost=restored
	declined=copy.get("declined",[])
	memory=copy.get("memory",[[],[],[],[],[]])
	recent=copy.get("recent",[[],[],[],[],[]])
	day=copy.get("day",0)
	count=copy.get("count",0)
	next_offer=copy.get("next_offer",0.)
	serial=copy.get("serial",0)
	invite=copy.get("invite",{})
	runs=copy.get("runs",{})
	return true
