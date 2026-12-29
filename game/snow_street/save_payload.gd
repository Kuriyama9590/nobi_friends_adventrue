extends RefCounted
## 只读生活档写出器使用的数据语法。外来类型名不交给引擎解析或实例化。
## 整份文本通过后，再逐项对照 ConfigFile 的类型和值，防止两个解析器理解不同。

const MAX_DEPTH:=64
const MAX_NODES:=200000
const MAX_STRING:=65536
const ELEMENT_TYPES:={
	"int":TYPE_INT,"float":TYPE_FLOAT,"bool":TYPE_BOOL,"String":TYPE_STRING,
	"StringName":TYPE_STRING_NAME,"Vector2":TYPE_VECTOR2,"Vector2i":TYPE_VECTOR2I,
	"Dictionary":TYPE_DICTIONARY,"Array":TYPE_ARRAY,
}
const ESCAPES:={"\\":"\\","\"":"\"","n":"\n","r":"\r","t":"\t","b":"\b","f":"\f"}

var _text:String
var _at:=0
var _nodes:=0

func parse(text:String,allowed:Array)->Dictionary:
	_text=text.replace("\r\n","\n")
	_at=0
	_nodes=0
	for i in _text.length():
		var c:=_text.unicode_at(i)
		if (c<32 and c!=9 and c!=10) or c==127 or c==0xfeff:
			return {}
	_space()
	if not _eat("[life]") or not _line_end():
		return {}
	var values:={}
	while _at<_text.length():
		var key:=_word()
		if key not in allowed or values.has(key) or not _eat("="):
			return {}
		_space(false)
		var value:Variant=_value(0)
		if value==null or not _line_end():
			return {}
		values[key]=value
	return values

func _peek()->String:
	return _text[_at] if _at<_text.length() else ""

func _eat(token:String)->bool:
	if _text.substr(_at,token.length())!=token:
		return false
	_at+=token.length()
	return true

func _space(multiline:=true)->void:
	while _at<_text.length():
		var c:=_text.unicode_at(_at)
		if c!=32 and c!=9 and (not multiline or c!=10):
			break
		_at+=1

func _line_end()->bool:
	_space(false)
	if _at<_text.length() and not _eat("\n"):
		return false
	_space()
	return true

func _word()->String:
	var start:=_at
	while _at<_text.length() and _at-start<40:
		var c:=_text.unicode_at(_at)
		if not (c==95 or (c>=65 and c<=90) or (c>=97 and c<=122) or (c>=48 and c<=57)):
			break
		_at+=1
	return _text.substr(start,_at-start)

func _quoted()->Variant:
	if not _eat("\""):
		return null
	var start:=_at
	var mark:=start
	var pieces:=PackedStringArray()
	while _at<_text.length() and _at-start<=MAX_STRING:
		var c:=_text.unicode_at(_at)
		_at+=1
		if c==34 or c==92:
			pieces.append(_text.substr(mark,_at-1-mark))
			if c==34:
				return "".join(pieces)
			var escape:=_peek()
			if not ESCAPES.has(escape):
				return null
			pieces.append(ESCAPES[escape])
			_at+=1
			mark=_at
		elif c<32:
			return null
	return null

func _digit()->bool:
	if _at>=_text.length():
		return false
	var c:=_text.unicode_at(_at)
	return c>=48 and c<=57

func _number()->Variant:
	var start:=_at
	_eat("-")
	if not _digit():
		return null
	if not _eat("0"):
		while _digit():
			_at+=1
	var decimal:=_eat(".")
	if decimal:
		if not _digit():
			return null
		while _digit():
			_at+=1
	var mantissa_end:=_at
	if _eat("e") or _eat("E"):
		decimal=true
		if not _eat("-"):
			_eat("+")
		var exponent:=_at
		while _digit():
			_at+=1
		if _at==exponent or _at-exponent>3 or _text.substr(exponent,_at-exponent).to_int()>324:
			return null
	if _at-start>48:
		return null
	var token:=_text.substr(start,_at-start)
	if not decimal:
		# 全程按十进制 int64 读余额，不经浮点或 JSON。拒绝溢出后的饱和值。
		var digits:=token.trim_prefix("-")
		var limit:="9223372036854775808" if token.begins_with("-") else "9223372036854775807"
		if digits.length()>19 or (digits.length()==19 and digits>limit):
			return null
		return token.to_int()
	var value:=token.to_float()
	if not is_finite(value):
		return null
	if value==0.0:
		for i in range(start,mantissa_end):
			if _text.unicode_at(i)>=49 and _text.unicode_at(i)<=57:
				return null
	return value

func _value(depth:int)->Variant:
	_nodes+=1
	if depth>MAX_DEPTH or _nodes>MAX_NODES:
		return null
	match _peek():
		"\"":
			return _quoted()
		"&":
			_at+=1
			var name:Variant=_quoted()
			return StringName(name) if name is String else null
		"{":
			return _dictionary(depth)
		"[":
			return _array(depth)
	if _digit() or _peek()=="-":
		return _number()
	var word:=_word()
	match word:
		"true":return true
		"false":return false
		"Vector2","Vector2i","PackedVector2Array":
			return _vectors(word)
		"Array":
			if not _eat("["):
				return null
			var type_name:=_word()
			if not ELEMENT_TYPES.has(type_name) or not _eat("]("):
				return null
			var items:Variant=_array(depth,ELEMENT_TYPES[type_name])
			if items is Array and _eat(")"):
				return items
	return null

func _array(depth:int,element:int=TYPE_NIL)->Variant:
	if not _eat("["):
		return null
	var items:Array=[]
	if element!=TYPE_NIL:
		items=Array([],element,&"",null)
	_space()
	if _eat("]"):
		return items
	while true:
		var item:Variant=_value(depth+1)
		if item==null or (element!=TYPE_NIL and typeof(item)!=element):
			return null
		items.append(item)
		_space()
		if _eat("]"):
			return items
		if not _eat(","):
			return null
		_space()
	return null

func _dictionary(depth:int)->Variant:
	_at+=1
	var data:={}
	var seen:={}
	_space()
	if _eat("}"):
		return data
	while true:
		var key:Variant=_value(depth+1)
		if typeof(key) not in [TYPE_INT,TYPE_STRING,TYPE_STRING_NAME]:
			return null
		# String 和 StringName 在游戏按名称查找时等价，不能混写绕开重复键检查。
		var identity:Variant=String(key) if key is StringName else key
		if seen.has(identity):
			return null
		seen[identity]=true
		_space()
		if not _eat(":"):
			return null
		_space()
		var item:Variant=_value(depth+1)
		if item==null:
			return null
		data[key]=item
		_space()
		if _eat("}"):
			return data
		if not _eat(","):
			return null
		_space()
	return null

func _vectors(kind:String)->Variant:
	if not _eat("("):
		return null
	_space()
	var points:=PackedVector2Array()
	if kind=="PackedVector2Array" and _eat(")"):
		return points
	while true:
		_nodes+=2
		if _nodes>MAX_NODES:
			return null
		var x:Variant=_number()
		_space()
		if x==null or not _eat(","):
			return null
		_space()
		var y:Variant=_number()
		_space()
		if y==null:
			return null
		if kind=="Vector2i":
			if not x is int or not y is int or x< -2147483648 or x>2147483647 or y< -2147483648 or y>2147483647:
				return null
			return Vector2i(x,y) if _eat(")") else null
		var point:=Vector2(x,y)
		if not point.is_finite() or (point.x==0 and x!=0) or (point.y==0 and y!=0):
			return null
		if kind=="Vector2":
			return point if _eat(")") else null
		points.append(point)
		if _eat(")"):
			return points
		if not _eat(","):
			return null
		_space()
	return null

static func _same(a:Variant,b:Variant)->bool:
	if typeof(a)!=typeof(b):
		return false
	if a is Array:
		if a.size()!=b.size() or not a.is_same_typed(b):
			return false
		for i in a.size():
			if not _same(a[i],b[i]):
				return false
		return true
	if a is Dictionary:
		if a.size()!=b.size():
			return false
		var other_keys:Array=b.keys()
		var i:=0
		for key in a:
			if not _same(key,other_keys[i]) or not _same(a[key],b[other_keys[i]]):
				return false
			i+=1
		return true
	return a==b

static func matches_config(values:Dictionary,cfg:ConfigFile)->bool:
	if cfg.get_sections()!=PackedStringArray(["life"]) or cfg.get_section_keys("life").size()!=values.size():
		return false
	for key in values:
		if not cfg.has_section_key("life",key) or not _same(values[key],cfg.get_value("life",key)):
			return false
	return true
