extends RefCounted
## 只读当地时钟。是否参加由玩家决定，跨年、读档和临时改时钟都不回拨生活进度。
const Choices=preload("res://snow_street/companion_choices.gd")
var inviting:=false
var pulse:=-1.
var _wait:=0.
var _year:=-1
var _watched:=-1
var _offered:=-1
var _leaned:=-1
var _greeted:=-1
var _daily_greeted:=-1
var _pending:=-1

func watched()->void:
	if _year>0:_watched=maxi(_watched,_year)
	inviting=false

func idle_at_home(game)->bool:
	return game.eve.invite.available(game) and game.sim.pace>0. and not game.stop_motion and not game.navigating

func pair_near(game)->bool:
	var sim=game.sim
	var team:Array=sim.team(sim.selected)
	var here:Vector2=sim.actor().p
	if not Rect2(1.4,2.,9.6,6.6).has_point(here):return false
	for i in 2:
		if i not in team or not Choices.free_to_play(sim.people[i]) or not Choices.near(sim,sim.selected,i):return false
	return Choices.near(sim,0,1,1.87)

func can_join(game)->bool:
	return inviting and idle_at_home(game) and pair_near(game) and not game.contact.multiple

func tick(game,delta:float,local:Dictionary={})->void:
	var daily:bool=game.sim.days.tale.key==game.sim.days.tale.DAILY
	if daily:
		inviting=false
		pulse=-1.
		_pending=-1
	if pulse>=0.:
		pulse+=delta
		if pulse>2.9:pulse=-1.
	_wait-=delta
	if _wait>0. and local.is_empty():return
	_wait=1.
	# 查日期的频率与游戏倍速无关。测试注入本地日期，不操作设备时间。
	if local.is_empty():local=Time.get_datetime_dict_from_system()
	# 日常只在零点空闲时留一句祝福。错过不补，不占用故事的邀请和祝福次数。
	if daily:
		if local.month==12 and local.day==25 and local.hour==0 and local.minute==0 and local.second<6:
			if _daily_greeted<local.year and can_greet(game):
				_daily_greeted=local.year
				game.ui.notice("圣诞快乐！")
		return
	inviting=false
	if local.month!=12 or local.day not in [24,25]:
		_pending=-1
		return
	_year=local.year
	var seconds:int=local.hour*3600+local.minute*60+local.second
	var moments=game.art.moments
	if local.day==24:
		if seconds<86385 or _year<=maxi(_watched,_greeted):return
		if not idle_at_home(game) or not pair_near(game):return
		if not moments.pending.is_empty() or moments.petting:return
		if not moments.current.is_empty() and moments.current.kind!="lean":return
		if _offered<_year and Time.get_ticks_msec()*.001<game.sim.flash_until:return
		inviting=true
		if game.pointing or game.contact.multiple:return
		if _offered<_year:
			_offered=_year
			game.ui.notice("Nobi 在等 Bobo 呢。点它们一起过零点吧")
		# 没有人接手时，两只原地靠一下。沿用自由生活的打断条件，不排队、不换人。
		if seconds>=86395 and _leaned<_year:
			_leaned=_year
			if moments.current.is_empty():
				var options:=[]
				Choices.add(options,"lean",0,1,[0,1],1.)
				moments.start(game,options[0])
		return
	if _greeted>=_year or seconds>=120:
		_pending=-1
		return
	if seconds<6:_pending=_year
	if _pending!=_year or not can_greet(game):return
	_pending=-1
	_greeted=_year
	game.ui.notice("圣诞快乐！")
	if seconds<6 and idle_at_home(game):
		pulse=0.
		if game.eve.audio:game.eve.sound.cue("clock")

# 不能拿祝福盖住保存确认、合影结果或台词。
func can_greet(game)->bool:
	if game.eve.active or game.workshop.active or game.arcade.active or game.confirming_save() or game.snapping:return false
	if game.sim.story>0. or game.sim.meeting or game.sim.days.night.playing() or game.sim.pace<=0.:return false
	if game.sim.actor().busy!="" or (game.sim.days.using!="" and game.sim.time<game.sim.days.until):return false
	var moments=game.art.moments
	if moments.petting or game.contact.rubbing or not moments.pending.is_empty():return false
	if not game.ui.visible or game.ui.page!="" or game.ui.expanded or game.pointing or game.contact.multiple:return false
	return Time.get_ticks_msec()*.001>=game.sim.flash_until
