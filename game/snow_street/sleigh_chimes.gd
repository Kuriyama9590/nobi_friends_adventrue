extends Node
## 雪橇经过时的五个音。拧发条只响前四个，最后一个音留给 Yesbi。
const D=preload("res://snow_street/drum_audio.gd")
const Flight=preload("res://snow_street/sleigh_flight.gd")
const PITCHES:=[79,83,86,81,79]
const CUES:=[
	[2.85,"gust"],[Flight.NOTES[0],0],[Flight.NOTES[1],1],[Flight.NOTES[2],2],[Flight.NOTES[3],3],[Flight.NOTES[4],4],
	[6.8,"trail"],[7.78,"ice"],[8.2,"chink"],[9.16,"ice"],[9.84,"chink"],
	[10.66,"breath"],[11.48,"ice"],[12.82,"trail"],[13.22,"chink"],
	[14.2,"first"],[16.17,"fifth"],[17.68,"gust"],[Flight.FEET,"hoof"],[Flight.FEET+Flight.PAIR_DELAY,"hoof"],
	[18.56,"ice"],[Flight.RUNNERS,"skid"],[19.32,"soft"],[20.86,"hush"],[22.7,"chink"],[23.51,"hush"],
	[24.59,"soft"],[25.83,"hush"],[27.2,"first"],[28.88,"fifth"],
	[29.83,"hush"],[30.28,"chink"],[30.69,"soft"],[31.63,"trail"],
	[32.56,"ice"],[33.13,"chink"]
]
var samples:={}
var voices:Array[AudioStreamPlayer]=[]
var cursor:=0

func _ready()->void:
	for i in 6:
		var v:=AudioStreamPlayer.new()
		add_child(v)
		voices.append(v)

func sound(start:float,now:float,on:bool)->void:
	if not on:return
	for row in CUES:
		if start<row[0] and now>=row[0]:play(row[1])

func play(key:Variant)->void:
	if not is_inside_tree():return
	var v:=voices[cursor]
	cursor=(cursor+1)%voices.size()
	if not samples.has(key):samples[key]=_make(key)
	v.stream=samples[key]
	v.volume_db=-3. if key is int else 0.
	v.play()

func stop()->void:
	for v in voices:
		v.stop()
		v.stream_paused=false

func freeze(on:bool)->void:
	for v in voices:v.stream_paused=on

func _make(key:Variant)->AudioStreamWAV:
	var mix:=PackedFloat32Array()
	var span:=1.46
	if key in ["first","trail","fifth","gust"]:span=2.63
	var level:=.098
	mix.resize(ceili(D.RATE*span))
	match key:
		"first":
			for i in 4:
				D._place(mix,.17+.38*i,D._chime(PITCHES[i]),1.-i*.052)
				D._place(mix,.167+.38*i,D._noise_sample(.056,.014,.51,907+i),.14)
			D._place(mix,.01,D._fx_clack(),.16)
			D._place(mix,.182,D._chime(67),.26)
		"fifth":
			D._place(mix,.203,D._fx_clack(),.13)
			D._place(mix,.221,D._bell(67),.35)
			D._place(mix,.221,D._chime(PITCHES[4]),.84)
			for j in 4:D._place(mix,.43+j*.165,D._chime([83,86,91,98][j]),.31-j*.055)
		"trail":
			for i in 11:
				var onset:=.132*i
				D._place(mix,onset,D._chime([79,86,88,91,93,95,98,95,93,91,88][i]),.25+.62*sin(PI*i/10.))
			level=.047
		"gust","breath":
			var rng:=RandomNumberGenerator.new()
			rng.seed=31093
			var u:=0.
			var v:=0.
			for i in mix.size():
				var r:=float(i)/mix.size()
				u+=.083*(rng.randf_range(-1.,1.)-u)
				v+=.024*(u-v)
				var gust:=pow(sin(PI*r),2.5)
				var hum:=sin(TAU*span*r*(121.-29.*r))
				mix[i]=(u-v+.42*v+.039*hum)*gust
			level=.048 if key=="gust" else .033
		"ice","chink":
			var p:=81 if key=="ice" else 88
			for i in 3:
				D._place(mix,.067*i,D._chime(p+[3,8,13][i]),.67-i*.13)
				D._place(mix,.064*i,D._noise_sample(.076,.024,.64,502+i),.2)
			level=.053 if key=="ice" else .037
		"hoof","skid":
			if key=="hoof":
				# 每一声部是一只鹿的四蹄，节奏与扬雪共用同一组时间。
				for j in 4:
					var foot:=Flight.contact(0,j)-Flight.FEET
					D._place(mix,foot,D._noise_sample(.113,.042,.087,913,.017,.046),.38)
					D._place(mix,foot,D._drum_sample(106.,.185,.016,.082,.052,171),.48)
			else:
				D._place(mix,0.,D._noise_sample(.682,.112,.056,633,.053,.086),.82)
				D._place(mix,.019,D._drum_sample(69.,.37,.042,.109,.068,347),.41)
			level=.043
		"soft","hush":
			D._place(mix,0.,D._noise_sample(.424,.18,.044,311,.034,.082),.6)
			if key=="soft":D._place(mix,.097,D._drum_sample(85.,.58,.052,.15,.078,155),.73)
			level=.061
		_:
			var pitch:int=PITCHES[key]
			D._place(mix,.002,D._chime(pitch),.78)
			D._place(mix,.02,D._chime(pitch-12),.51)
	return D._encode(mix,level,.001,.047)
