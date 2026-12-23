extends RefCounted
## 货架、窗和吊灯来自本店的烘焙结果。内存只保留当前房间和上一间。
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const HEIGHT_LAYERS:=40
const SLICE:=Vector2i(128,80)
var volumes:={}
var room_id:=-1
var lamps:=1.
var hours:=Vector2(0.,1440.)

func light_grid(room:Node3D,zone:int)->ImageTexture3D:
	if volumes.has(zone):return volumes[zone]
	var image:=Image.new()
	if not room.has_meta("room_light"):return null
	var code:=image.load_png_from_buffer(room.get_meta("room_light"))
	if code!=OK or image.get_size()!=Vector2i(SLICE.x,SLICE.y*HEIGHT_LAYERS):
		push_error("无法读取店内光照 "+str(zone))
		return null
	var layers:Array[Image]=[]
	for i in HEIGHT_LAYERS:layers.append(image.get_region(Rect2i(Vector2i(0,i*SLICE.y),SLICE)))
	var grid:=ImageTexture3D.new()
	if grid.create(image.get_format(),SLICE.x,SLICE.y,HEIGHT_LAYERS,false,layers)!=OK:
		push_error("无法创建室内光照纹理 "+str(zone))
		return null
	if volumes.size()>=2:
		for z in volumes.keys():
			if z!=room_id:volumes.erase(z)
	volumes[zone]=grid
	return grid

func update(art,material:ShaderMaterial,zone:int,minutes:float)->void:
	if room_id!=zone:
		var inside:=Shops.interior(zone)
		material.set_shader_parameter("shop_room",inside)
		if inside:
			var grid:=light_grid(art.stores.get_node("Room%d"%zone),zone)
			material.set_shader_parameter("shop_grid",grid)
			material.set_shader_parameter("baked_shop",grid!=null)
			var layout:Array=Shops.LAYOUT[zone-Shops.FIRST]
			var stands:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
			for index in range(3,layout.size()):
				var rect:Array=layout[index]
				stands[index-3]=Vector4(rect[0],rect[1],rect[2]*.5,rect[3]*.5)
			material.set_shader_parameter("merchandise",stands)
			var white:=.87 if zone in [12,24,27] else .62 if zone in [6,9,16,17,22,23,26] else .25 if zone in [8,10,11,18,21,28] else .42
			material.set_shader_parameter("merchant",Vector4(layout[1],layout[2],white,zone))
			var bounds:=Catalog.hours(Shops.cashier(zone))
			hours=Vector2(bounds[0]*60.,bounds[1]*60.)
			lamps=-1.
		room_id=zone
	if not Shops.interior(zone):return
	# 离柜后仍留门灯。晨起反向点亮工作区，全天店不参加熄灯。
	var amount:=1. if zone==24 else smoothstep(hours.x-8.,hours.x,minutes)*(1.-smoothstep(hours.y+2.,hours.y+11.,minutes))
	if not is_equal_approx(amount,lamps):
		material.set_shader_parameter("work_lights",amount)
		lamps=amount
