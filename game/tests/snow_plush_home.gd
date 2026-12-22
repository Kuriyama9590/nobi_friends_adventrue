extends SceneTree
## 房间陈列的库存、移动、换位与序列化回归。测试数据仅在内存中。
## godot --headless --audio-driver Dummy --path game -s res://tests/snow_plush_home.gd
const IMPL_PATH:="res://snow_street/plush_home.gd"
const SLOT_MAX:=17
const ID_MAX:=12
const ROOM_MAX:=6
const STYLE_MAX:=3

var P:GDScript=null
var _pass:=0
var _fail:=0

func _initialize() -> void:
	# 看门狗：实现内 assert/类型错误会中断本脚本，兜底退出避免 headless 挂起
	create_timer(20.0).timeout.connect(_watchdog)
	print("== plush_home 生命周期测试 ==")
	if not _load_impl():
		quit(2)
		return
	_test_basics()
	_test_replace_and_move()
	_test_old_save()
	_test_save_load()
	_test_lifecycle()
	_test_bounds_and_invalid()
	var a:=_mk_arcade({1:1,2:1})
	_put(a,0,1)
	_put(a,1,2)
	_ck(_put(a,1,1) and _at(a,0)==2 and _at(a,1)==1,"两格都占用时原位交换")
	P.set_item(a,0,2)
	_ck(_at(a,0)==-1 and _free(a,2)==1 and P.item(a,0)==2,"台灯替换玩偶并返还库存")
	_ck(_put(a,0,2) and P.item(a,0)==-1 and _free(a,2)==0,"玩偶替换台灯")
	P.set_item(a,0,0)
	_ck(_put(a,0,-1) and P.item(a,0)==-1,"清空花盆")
	print("")
	print("== 结果：通过 %d，失败 %d ==" % [_pass,_fail])
	quit(1 if _fail>0 else 0)

func _watchdog() -> void:
	printerr("[看门狗] 测试异常中止（多半是实现内 assert/类型错误），强制退出，以上输出可能不完整")
	quit(3)

func _load_impl() -> bool:
	if not ResourceLoader.exists(IMPL_PATH):
		print("[缺实现] 找不到 %s" % IMPL_PATH)
		print("按单交付：本脚本即验收用例；实现就绪后用文件头命令直接运行（退出码 2）")
		return false
	P=load(IMPL_PATH)
	if P==null:
		print("[缺实现] %s 加载失败（脚本存在解析错误）" % IMPL_PATH)
		return false
	var missing:=0
	for m in ["put","at","free_count","style","set_style"]:
		if not P.has_method(m):missing+=1
	if missing>0:
		print("[提示] has_method 探测缺 %d 个方法（静态方法可能探测不到，仅作参考，以运行报错为准）" % missing)
	return true

# ---------- 小工具 ----------

func _put(a:Dictionary,s:int,id:int) -> bool: return P.put(a,s,id)
func _at(a:Dictionary,s:int) -> int: return P.at(a,s)
func _free(a:Dictionary,id:int) -> int: return P.free_count(a,id)
func _style(a:Dictionary,room:int) -> int: return P.style(a,room)
func _set_style(a:Dictionary,room:int,v:int) -> void: P.set_style(a,room,v)

func _ck(ok:bool,label:String) -> void:
	if ok:
		_pass+=1
		print("  ok   "+label)
	else:
		_fail+=1
		print("  FAIL "+label)

func _sec(title:String) -> void:
	print("")
	print("-- "+title)

func _mk_arcade(earned:Dictionary={}) -> Dictionary:
	var d:={}
	for i in ID_MAX+1:
		d["plush_%d" % i]=int(earned.get(i,0))
	return d

func _earned(a:Dictionary,id:int) -> int:
	return int(a.get("plush_%d" % id,0))

func _placed(a:Dictionary,id:int) -> int:
	var n:=0
	for s in SLOT_MAX+1:
		if _at(a,s)==id:n+=1
	return n

# ---------- 用例 ----------

func _test_basics() -> void:
	_sec("1. 新档基础：放置/收回/计数/容量")
	var a:=_mk_arcade({3:2,5:1})
	_ck(_free(a,3)==2,"未摆放 free_count(3)=实得2")
	_ck(_free(a,5)==1,"未摆放 free_count(5)=实得1")
	_ck(_free(a,9)==0,"实得0 时 free_count(9)=0")
	_ck(_at(a,0)==-1,"空槽 at(0)=-1")
	_ck(_at(a,SLOT_MAX)==-1,"空槽 at(17)=-1")
	_ck(_put(a,0,3),"有库存放置 slot0=3")
	_ck(_at(a,0)==3,"放置后 at(0)=3")
	_ck(_free(a,3)==1,"放置后 free_count(3)=1")
	_ck(_put(a,1,3),"再放一只 slot1=3")
	_ck(_free(a,3)==0,"库存耗尽 free_count(3)=0")
	_ck(_put(a,2,3),"无余量时仅移动一只")
	_ck(_at(a,2)==3 and [_at(a,0),_at(a,1)].count(3)==1 and _free(a,3)==0,"调换未复制")
	_ck(_put(a,0,3) and _put(a,1,3) and _put(a,2,-1),"恢复两只的原位")
	_ck(_put(a,2,5),"另一 id 有库存可放 slot2=5")
	_ck(_put(a,0,-1),"收回 slot0")
	_ck(_at(a,0)==-1,"收回后 slot0 空")
	_ck(_free(a,3)==1,"收回后 free_count(3) 回 1")
	_ck(_put(a,1,-1) and _put(a,2,-1),"收回 slot1/slot2")
	_ck(_free(a,5)==1 and _free(a,3)==2,"全部收回计数还原")
	var lots:=_mk_arcade({2:30})
	var n:=0
	for s in SLOT_MAX+1:
		if _put(lots,s,2):n+=1
	_ck(n==SLOT_MAX+1,"容量：30 只摆满 18 槽")
	_ck(_free(lots,2)==12,"容量：摆满后余 12")

func _test_replace_and_move() -> void:
	_sec("2. 更换与调换")
	var a:=_mk_arcade({4:1,7:2})
	_put(a,0,7)
	_ck(_put(a,0,4),"有库存：槽0 的 7 换成 4")
	_ck(_at(a,0)==4,"更换后 at(0)=4")
	_ck(_free(a,7)==2,"换下的 7 归还库存")
	_ck(_free(a,4)==0,"换上的 4 消耗库存")
	var b:=_mk_arcade({6:1})
	_put(b,0,6)
	_ck(_free(b,6)==0,"前置：6 库存 0、槽0 已摆")
	_ck(_put(b,5,6),"无库存：从槽0 调换到槽5")
	_ck(_at(b,0)==-1,"调换后原槽0 空")
	_ck(_at(b,5)==6,"调换后槽5=6")
	_ck(_free(b,6)==0,"调换不改变计数")
	var c:=_mk_arcade({8:2})
	_put(c,0,8)
	_ck(_put(c,5,8),"库存优先：库存1 已摆1，新槽位取库存")
	_ck(_at(c,0)==8,"优先库存：槽0 不被挪动")
	_ck(_free(c,8)==0,"库存清零")
	var d:=_mk_arcade({9:0})
	_ck(not _put(d,3,9),"库存 0 且未摆放：拒绝")
	_ck(_at(d,3)==-1,"拒绝后槽位仍空")
	var e:=_mk_arcade({2:1})
	_put(e,4,2)
	var r:bool=_put(e,4,2)
	_ck(_at(e,4)==2 and _free(e,2)==0,"同槽同 id 重复放置状态不变（返回值 %s，合约未定）" % str(r))

func _test_old_save() -> void:
	_sec("3. 新旧档兼容")
	var old:=_mk_arcade({1:1,12:30})
	var empty_n:=0
	for s in SLOT_MAX+1:
		if _at(old,s)==-1:empty_n+=1
	_ck(empty_n==SLOT_MAX+1,"旧档（只有 plush_0..12）：18 槽默认空")
	var zero_n:=0
	for r in ROOM_MAX+1:
		if _style(old,r)==0:zero_n+=1
	_ck(zero_n==ROOM_MAX+1,"旧档：7 房间风格默认 0（假定缺省=0）")
	_ck(_free(old,12)==30,"旧档 free_count(12)=实得 30")
	_ck(_put(old,17,12),"旧档可直接放置")
	_ck(_free(old,12)==29,"放置后计数联动")
	var older:={"plush_0":1.0,"coin":500,"skin_flag":"abc"}
	_ck(_free(older,0)==1,"float 实得数按 1 计")
	_ck(_free(older,3)==0,"缺失 plush 键按 0")
	_ck(_put(older,0,0),"float 库存可放置")
	_ck(_free(older,0)==0,"float 放置后为 0")
	_ck(not _put(older,1,3),"缺失键库存 0：拒绝")
	_ck(int(older.get("coin",0))==500 and older.get("skin_flag","")=="abc","不破坏档内无关字段")
	_ck(_free(older,99)==0,"范围外 id 计数=0")
	_ck(not _put(older,2,99),"范围外 id 放置拒绝")
	var dirty:=_mk_arcade({2:-3})
	_ck(_free(dirty,2)==0,"负数脏数据计数不为负")
	_ck(not _put(dirty,0,2),"负数脏数据不可放置")

func _test_save_load() -> void:
	_sec("4. 保存读取（序列化往返）")
	var a:=_mk_arcade({1:3,4:2,11:5})
	_put(a,0,1)
	_put(a,3,1)
	_put(a,5,4)
	_put(a,17,11)
	_set_style(a,0,2)
	_set_style(a,6,1)
	var slots:={}
	for s in SLOT_MAX+1:slots[s]=_at(a,s)
	var free_map:={}
	for i in ID_MAX+1:free_map[i]=_free(a,i)
	var rooms:={}
	for r in ROOM_MAX+1:rooms[r]=_style(a,r)
	var back:Variant=str_to_var(var_to_str(a))
	_ck(back is Dictionary,"var_to_str/str_to_var 往返得到字典（ConfigFile 同构）")
	if back is Dictionary:
		var s_ok:=true
		for s in SLOT_MAX+1:
			if _at(back,s)!=slots[s]:s_ok=false
		_ck(s_ok,"往返后 18 槽摆放一致")
		var f_ok:=true
		for i in ID_MAX+1:
			if int(_free(back,i))!=free_map[i]:f_ok=false
		_ck(f_ok,"往返后 free_count 一致")
		var r_ok:=true
		for r in ROOM_MAX+1:
			if int(_style(back,r))!=rooms[r]:r_ok=false
		_ck(r_ok,"往返后风格一致")
		_ck(_put(back,1,11),"读档后可继续放置")
		_ck(_put(back,0,-1),"读档后可收回")
		_ck(_at(back,0)==-1,"收回生效")
		_ck(int(_free(back,1))==free_map[1]+1,"收回后计数联动")
	var back_j:Variant=JSON.parse_string(JSON.stringify(a))
	if back_j is Dictionary:
		var j_ok:=true
		for s in SLOT_MAX+1:
			if int(_at(back_j,s))!=slots[s]:j_ok=false
		for i in ID_MAX+1:
			if int(_free(back_j,i))!=free_map[i]:j_ok=false
		for r in ROOM_MAX+1:
			if int(_style(back_j,r))!=rooms[r]:j_ok=false
		if j_ok:
			_pass+=1
			print("  ok   附加：JSON 往返同样一致")
		else:
			print("  提示  JSON 往返不一致：现网存档走 ConfigFile（保留键类型），暂不计失败；日后若改 JSON 存档需先修复")
	else:
		print("  提示  JSON 往返不可用（实现含 JSON 无法表达的类型），同上不计失败")

func _test_lifecycle() -> void:
	_sec("5. 生命周期串测：获得→布置→换装→存读→整理")
	var a:=_mk_arcade({0:2,2:1,5:4,7:1})
	var placed:=0
	for s in 4:
		if _put(a,s,5):placed+=1
	_ck(placed==4,"布置 4 只 5 号")
	_ck(_free(a,5)==0,"5 号库存清零")
	_set_style(a,1,3)
	_set_style(a,2,0)
	_set_style(a,1,1)
	_ck(_style(a,1)==1,"更换房间 1 风格")
	_ck(_put(a,2,2),"slot2 换成 2 号（有库存）")
	_ck(_at(a,2)==2,"slot2=2")
	_ck(_free(a,5)==1,"换下的 5 归还库存")
	_ck(_free(a,2)==0,"2 号库存清零")
	var b:Variant=str_to_var(var_to_str(a))
	_ck(b is Dictionary,"存档往返")
	if b is Dictionary:
		var recalled:=0
		for s in SLOT_MAX+1:
			if _at(b,s)==5 and _put(b,s,-1):recalled+=1
		_ck(recalled==3,"读档后收回全部已摆 5 号（3 只）")
		_ck(_free(b,5)==4,"收回后 5 号回到 4")
		var consistent:=true
		for i in ID_MAX+1:
			if _free(b,i)+_placed(b,i)!=_earned(b,i):
				consistent=false
				print("       id%d: free=%d 已摆=%d 实得=%d" % [i,_free(b,i),_placed(b,i),_earned(b,i)])
		_ck(consistent,"一致性：free_count+摆放数=实得数")
		var all_clear:=true
		for s in SLOT_MAX+1:
			if _at(b,s)!=-1 and not _put(b,s,-1):all_clear=false
		_ck(all_clear,"全部收回成功")
		var empty_n:=0
		for s in SLOT_MAX+1:
			if _at(b,s)==-1:empty_n+=1
		_ck(empty_n==SLOT_MAX+1,"清空后所有槽位为空")
		_ck(_free(b,0)==2 and _free(b,2)==1 and _free(b,5)==4 and _free(b,7)==1,"清空后库存=全部实得")

func _test_bounds_and_invalid() -> void:
	# 故意排在最后：无效值探测若触发实现内 assert 中断，前面的用例已全部跑完
	_sec("6. 边界与无效值（合法边界在前，无效探测在后）")
	var a:=_mk_arcade({0:2,ID_MAX:1})
	_ck(_put(a,SLOT_MAX,ID_MAX),"边界：slot17 放 id12")
	_ck(_at(a,SLOT_MAX)==ID_MAX,"边界：at(17)=12")
	_ck(_put(a,0,0),"边界：slot0 放 id0")
	_set_style(a,0,0)
	_set_style(a,ROOM_MAX,STYLE_MAX)
	_ck(_style(a,ROOM_MAX)==STYLE_MAX,"边界：room6 值 3")
	_ck(_style(a,0)==0,"边界：room0 值 0")
	var snap:int=a.hash()
	_ck(not _put(a,SLOT_MAX+1,0),"无效：slot18 拒绝")
	_ck(not _put(a,-1,0),"无效：slot-1 拒绝")
	_ck(not _put(a,5,ID_MAX+1),"无效：id13 拒绝")
	_ck(not _put(a,5,-2),"无效：id-2 拒绝")
	_ck(a.hash()==snap,"无效 put 均未改动字典")
	_ck(_at(a,SLOT_MAX+1)==-1,"越界 at(18)=-1（越界视同空）")
	var s_snap:int=a.hash()
	_set_style(a,ROOM_MAX+1,1)
	_set_style(a,-1,1)
	_set_style(a,0,STYLE_MAX+1)
	_set_style(a,0,-1)
	_ck(a.hash()==s_snap,"无效 set_style 均未改动字典")
	_ck(_style(a,0)==0,"无效值被忽略：room0 仍为 0")
	_ck(_style(a,ROOM_MAX)==STYLE_MAX,"无效 set_style 不影响已设值")
	# 探测性调用（合约未定，仅要求不崩溃；若中断由看门狗兜底退出码 3）
	print("       探测：style(非法 room7) 返回 %s（不设断言）" % str(_style(a,ROOM_MAX+1)))
