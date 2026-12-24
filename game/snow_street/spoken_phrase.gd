extends RefCounted
## 一句话只拼一次。重音、换气和口型共用采样位置，关掉声音也照常表演。
const BANK=preload("res://snow_street/chatter.res")
const RATE:=32000
# 与 prepare_snow_audio.py 的离线伸缩一致。连读和换气也一起放慢。
const TEMPO:=.85
const FEEL:="闲笑问惊困急恼柔"
const KEYS:=[0,8,1,9,2,10,7,11]
const TONE:=[.973,1.,.968,.99,.978]
# 与 FEEL 同序。句内的小停顿和逗号后的换气各有长短，不用升降音调充当快慢。
const LINK_MS:=[52,33,67,51,124,18,36,92]
const REST_MS:=[145,116,204,163,266,83,122,217]
const RHYTHM:=[.11,.103,.115,.106,.135,.093,.101,.124]
const STOP:="，。！？…、；,.!?~～—"
const SOFT:="，、,"

var stream:=AudioStreamWAV.new()
var cuts:Array[Vector4i]=[]
var pitch:=1.
var mood:=""
var role:=-1
var who_text:=""
var lead:=-1
var span:=0.
var _line:=PackedByteArray()
var _seed:=0
# 低十二位是起音，高十二位是尾音。长句转折前后共用，不会把同一个音节念两遍。
var used_parts:=0
var _quiet:=false

# 以字数估算说多久。单词算两拍，叠写的省略号停一次。
static func clauses(words:String)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	var size:=0
	var name_run:=false
	for i in words.length():
		var c:=words[i]
		if c in STOP:
			var pause:int=290 if c in "…—" else (145 if c in SOFT else 213)
			if size>0:
				result.append(Vector2i(size,pause))
				size=0
			elif not result.is_empty():
				result[-1].y=maxi(result[-1].y,pause)
			name_run=false
		elif c!=" ":
			var ascii:=words.unicode_at(i)
			if (ascii>=65 and ascii<=90) or (ascii>=97 and ascii<=122):
				if not name_run:size+=2
				name_run=true
			else:
				size+=1
				name_run=false
	if size>0:result.append(Vector2i(size,0))
	return result

func _append(index:int,end:bool,wait_ms:int)->void:
	var bit:=12 if end else 0
	if used_parts&(1<<(bit+index)):
		index=_connect(index+cuts.size(),end)
		if index<0:return
	used_parts|=1<<(bit+index)
	var key:=role*12+index
	var wav:AudioStreamWAV=BANK.get_list_stream(key)
	var pivot:int=wav.get_meta("hinge")
	var data:=wav.data
	var start:=pivot if end else 0
	var count:=data.size()/2-pivot if end else pivot
	if wait_ms>0:
		var gap:=PackedByteArray()
		gap.resize(2*roundi(wait_ms*pitch*RATE*.001/TEMPO))
		gap.fill(0)
		_line.append_array(gap)
	var at:=_line.size()/2
	_line.append_array(data.slice(start*2,(start+count)*2))
	cuts.append(Vector4i(at,at+count,key,start))

# 先保留起句的个性和最后的语气。短应答只取半句，长句间穿插同一只的别的连读。
func build(who:int,words:String,feel:String,soft:bool,tail:bool,turn:float,previous:=0)->void:
	used_parts=previous
	cuts.clear()
	_quiet=soft
	role=who
	who_text=words
	mood=feel
	_seed=words.hash()+who*271
	var voice:=FEEL.find(feel)
	assert(voice>=0)
	lead=voice
	if voice==0 and _seed%2==1:lead=8
	if voice==2 and _seed%3==1:lead=10
	if voice==7 and _seed%3==2:lead=11
	if voice==1 and tail:lead=9
	if used_parts&(1<<lead):lead=_connect(1)
	pitch=TONE[who]*(.966 if soft else 1.)*(.976+.008*float(_seed%7))
	if feel=="困":pitch*=.907
	if feel=="急":pitch*=1.032
	var pieces:=clauses(words)
	var units:=0
	for piece in pieces:units+=piece.x
	var duration:=clampf((.16+units*RHYTHM[voice])/TEMPO,.34,4.13)
	if soft:duration=minf(4.29,duration*1.08)
	if turn>0. and not tail:duration=clampf(turn-.34,.29,3.7)
	if tail:duration=clampf(duration-turn+.21,.32,1.64)
	if tail or turn>0.:
		var boundary:=maxi(1,roundi(turn*8.4))
		if tail:boundary=maxi(1,units-boundary)
		pieces=[Vector2i(boundary,0)]
		units=boundary
	# 让开头的一两个字独立成声，比如“啊？”和“咦”。
	var used:=0
	var wait:=0
	var salt:=1 if tail else 0
	for j in pieces.size():
		var piece:=pieces[j]
		used+=piece.x
		var target:=duration*used/maxi(units,1)
		var end:=j==pieces.size()-1
		var first:=cuts.is_empty()
		var ix:=lead if first else _connect(salt)
		if ix<0:break
		var now:=_line.size()/(RATE*2.*pitch)
		if not first and now>target-.12:continue
		if first and piece.x<=2 and feel=="问":_append(lead,true,0)
		else:_append(ix,false,wait)
		now=_line.size()/(RATE*2.*pitch)
		while target-now>.24 and cuts.size()<9:
			if _line.size()/(RATE*2.*pitch)>duration-.19:break
			var finish:=target-now<.7
			var close:=end and finish
			if close and voice in [1,2,4,6,7]:ix=lead
			_append(ix,true,_breath(voice,salt,false))
			now=_line.size()/(RATE*2.*pitch)
			if finish or target-now<.25:break
			salt+=1
			ix=_connect(salt)
			if ix<0:break
			_append(ix,false,_breath(voice,salt,true))
			now=_line.size()/(RATE*2.*pitch)
		wait=piece.y+REST_MS[voice]-145
		if j==0 and mood=="惊":wait=maxi(wait,277)
		salt+=1
		if now>duration-.14 or cuts.size()>=9:break
	stream.mix_rate=RATE
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.stereo=false
	stream.loop_mode=AudioStreamWAV.LOOP_DISABLED
	stream.data=_line
	span=float(_line.size())/(RATE*2.*pitch)
	_line=PackedByteArray()

func _breath(voice:int,n:int,new_word:bool)->int:
	if mood=="惊" and cuts.size()==1:return 193
	var time:int=LINK_MS[voice]
	if new_word:time+=25
	if _quiet:time+=17
	return time+(_seed+n*17)%29

func _connect(n:int,end:=false)->int:
	var soft:bool=_quiet or mood in "困柔"
	var order:Array=[7,11,0,8,2,10] if soft else KEYS
	var last:=-1 if cuts.is_empty() else cuts[-1].z%12
	var shift:=12 if end else 0
	var start:=(_seed/7+n*3)%(4 if soft else order.size())
	# 尾音已经用过的起句留作次选，优先保留原来一呼一应的连读。
	for group in [order,KEYS]:
		var best:=-1
		var rank:=999
		for offset in group.size():
			var k:int=group[(start+offset)%group.size()]
			if used_parts&(1<<(k+shift)):continue
			var score:int=offset
			if k==lead or k==last:score+=20
			if used_parts&(1<<(k+12-shift)):score+=10
			if soft and k in [2,10]:score+=8
			if score<rank:
				best=k
				rank=score
		if best>=0:return best
	return -1

func lips(t:float)->Vector2:
	if t<0. or t>=span:return Vector2.ZERO
	var sample:=int(t*RATE*pitch)
	for cut in cuts:
		if sample<cut.x:break
		if sample>=cut.y:continue
		var phase:=cut.w+sample-cut.x
		var meter:PackedByteArray=BANK.get_list_stream(cut.z).get_meta("lips")
		var index:=mini(meter.size()/2-1,roundi(phase*40./RATE))*2
		var aperture:=meter[index]/255.
		if aperture<.055:return Vector2.ZERO
		var rounded:=meter[index+1]/255.
		if mood=="问" or mood=="惊":rounded=minf(1.,rounded+.29)
		if mood=="笑":rounded*=.38
		return Vector2(aperture,rounded)
	return Vector2.ZERO
