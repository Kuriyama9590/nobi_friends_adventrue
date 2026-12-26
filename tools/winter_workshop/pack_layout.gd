extends SceneTree
## 将已经在 Blender 逐件核过的后装构件写成原生资源。结果始终另存。
var failed:=false

func _initialize()->void:
	var names:=OS.get_cmdline_user_args()
	if names.size()<2 or names.size()>3 or not names[0].is_absolute_path() or not names[1].is_absolute_path() \
			or FileAccess.file_exists(names[1]) or names[1].get_extension()!="res":
		printerr("FAIL need absolute snapshot, fresh .res and optional verified decor_edits.json")
		quit(2)
		return
	if not _pack(names[0],names[1],names[2] if names.size()==3 else ""):
		printerr("FAIL changed source or invalid records")
		quit(1)
		return
	quit()

func _pack(folder:String,dest:String,patch:String)->bool:
	var origin:=folder.path_join("layout.json")
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(origin))
	var bank:=folder.path_join("layout.bin")
	if data.schema!=1 or not data.errors.is_empty() or FileAccess.get_sha256(bank)!=data.sha256:return false
	var bytes:=FileAccess.open(bank,FileAccess.READ)
	var edits:={}
	if not patch.is_empty():
		var changed:Array=JSON.parse_string(FileAccess.get_file_as_string(patch))
		for edit in changed:
			if edit.phase!="decor" or edits.has(int(edit.id)):return false
			edits[int(edit.id)]=edit
	var zones:={}
	var pieces:=0
	var batches:=0
	var start:=0
	for row in data.rows:
		var off:=start
		start+=int(row.count)
		if row.phase!="decor":continue
		var parts:=String(row.path).split("/")
		var zone:=0
		var first:=1
		if parts[0]=="Rooms":
			zone=1
		elif parts[1]=="Shops":
			zone=int(parts[2].trim_prefix("Room"))
			first=3
		var parent:="/".join(parts.slice(first,-1))
		var ident:=parts[-1].trim_prefix("Joinery").split("_")
		if ident.size()!=3 or parent.is_empty() or parent.contains("..") or row.stride!=16:return false
		var n:=int(row.count)
		bytes.seek(int(row.buf[0]))
		var a:=bytes.get_buffer(int(row.buf[1])).to_float32_array()
		if a.size()!=n*16:return false
		if not edits.is_empty():
			for i in n:
				var uid:=off+i
				if not edits.has(uid):continue
				var edit:Dictionary=edits[uid]
				if edit.path!=row.path or int(edit.slot)!=i:return false
				var before:=PackedFloat32Array(edit.before)
				var after:=PackedFloat32Array(edit.after)
				if before!=a.slice(i*16,i*16+16) or after.size()!=16 or before[15]!=after[15]:return false
				for j in 16:
					if not is_finite(after[j]):return false
					a[i*16+j]=after[j]
				edits.erase(uid)
		if not zones.has(zone):zones[zone]=[]
		zones[zone].append([NodePath(parent),int(ident[0]),Vector2i(int(ident[1]),int(ident[2])),a])
		pieces+=n
		batches+=1
	bytes.close()
	if not edits.is_empty() or zones.size()!=24 or pieces==0:return false
	var asset:=Resource.new()
	asset.resource_name="圣诞小屋 · 场景分件"
	asset.set_meta("format",1)
	asset.set_meta("origin",FileAccess.get_sha256(origin))
	asset.set_meta("pieces",pieces)
	asset.set_meta("layers",zones)
	if ResourceSaver.save(asset,dest,ResourceSaver.FLAG_COMPRESS)!=OK:return false
	var saved:=ResourceLoader.load(dest,"Resource",ResourceLoader.CACHE_MODE_IGNORE)
	if saved==null or saved.get_meta("layers")!=zones:return false
	print("LAYOUT_PACK_OK ",zones.size()," layers ",batches," batches ",pieces," parts ",FileAccess.get_sha256(dest))
	return true
