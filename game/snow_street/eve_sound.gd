extends Node
## 平安夜的近景拟音。每种音色只合成一次，不改动全局总线或存档。
const Drum=preload("res://snow_street/drum_audio.gd")
const PEAK:={"clock":.145,"crunch":.164,"page":.102,"snap":.184,"puff":.145,"wool":.081}
const SPAN:={"clock":2.76,"crunch":.185,"page":.416,"snap":.244,"puff":2.22,"wool":.535}
static var _cache:Dictionary[String,AudioStreamWAV]={}
var _voices:Dictionary[String,AudioStreamPlayer]={}
var _paused:=false

func cue(key:String)->void:
	if _paused or not SPAN.has(key) or not is_inside_tree():return
	if not _voices.has(key):
		var voice:=AudioStreamPlayer.new()
		voice.bus=&"Master"
		voice.stream=sample(key)
		add_child(voice)
		_voices[key]=voice
	# 同声部重新触发只保留最后一次，钟声不会被其他动作截断。
	_voices[key].play()

func pause_voice(value:bool)->void:
	_paused=value
	for voice:AudioStreamPlayer in _voices.values():
		voice.stream_paused=value

func stop_all()->void:
	for voice:AudioStreamPlayer in _voices.values():voice.stop()
	pause_voice(false)

static func sample(key:String)->AudioStreamWAV:
	if not SPAN.has(key):return null
	if _cache.has(key):return _cache[key]
	var mix:=PackedFloat32Array()
	var rate:=Drum.RATE
	if key=="clock":rate=8000
	mix.resize(roundi(SPAN[key]*rate))
	match key:
		"clock":
			# 远钟只保留低阶分音。两个略微错开的主音带出余振，高音先消退。
			for i in mix.size():
				var t:=float(i)/rate
				var a:=TAU*293.665*t
				var hum:=.42*sin(.501*a)*exp(-1.02*t)
				var main:=(sin(a)+.26*sin(a+TAU*1.18*t))*exp(-1.48*t)
				var chime:=(.34*sin(1.193*a)+.29*sin(2.008*a))*exp(-2.94*t)
				var tap:=.16*sin(2.719*a)*exp(-8.7*t)
				mix[i]=(hum+main+chime+tap)*smoothstep(0.,.029,t)*smoothstep(0.,.32,float(SPAN.clock)-t)
		"crunch":
			# 咬开后有两点碎屑落下，短促但不带高频尖峰。
			Drum._place(mix,0.,Drum._fx_crunch(),.91)
			Drum._place(mix,.013,Drum._noise_sample(.052,.013,.82,293),.68)
			Drum._place(mix,.055,Drum._noise_sample(.056,.02,.68,395),.49)
			Drum._place(mix,.107,Drum._noise_sample(.068,.017,.49,614),.27)
		"page":
			Drum._place(mix,0.,Drum._noise_sample(.185,.094,.39,151,.038,.066),.62)
			Drum._place(mix,.076,Drum._noise_sample(.255,.16,.64,352,.115,.091),.8)
			Drum._place(mix,.262,Drum._noise_sample(.154,.047,.18,231,.009,.06),.89)
		"snap":
			# 快门帘开、合两声，中间留一点弹簧摩擦声。
			Drum._place(mix,.002,Drum._fx_snap(),.92)
			Drum._place(mix,.018,Drum._noise_sample(.134,.08,.26,724,.019,.04),.33)
			Drum._place(mix,.099,Drum._fx_clack(),.62)
			Drum._place(mix,.102,Drum._noise_sample(.142,.032,.14,495),.44)
		"puff":
			# 助跑第二抱的 .235 到 .634 之间，靠垫在空中约 1.93 秒。
			Drum._place(mix,0.,Drum._drum_sample(107.,.68,.077,.31,.12,836),.53)
			Drum._place(mix,0.,Drum._noise_sample(.363,.178,.133,444,.044,.115),.85)
			Drum._place(mix,1.812,Drum._noise_sample(.339,.174,.102,557,.114,.091),.56)
			Drum._place(mix,1.935,Drum._drum_sample(85.,.4,.062,.27,.084,358),.36)
		"wool":
			Drum._place(mix,0.,Drum._noise_sample(.349,.234,.082,657,.089,.151),.86)
			Drum._place(mix,.195,Drum._noise_sample(.34,.183,.146,789,.091,.156),.56)
	var stream:=Drum._encode(mix,PEAK[key],.0015,.019)
	stream.mix_rate=rate
	_cache[key]=stream
	return stream
