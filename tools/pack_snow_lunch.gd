extends SceneTree
## 细面、米粒、小花和砂锅在制作时合批，只在剧情吃饭时挂载。
## Godot --headless --audio-driver Dummy --path game --script ../tools/pack_snow_lunch.gd
const Food=preload("res://snow_street/soup_noodles.gd")
const Pot=preload("res://snow_street/stone_casserole.gd")

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	var table:=Node3D.new()
	table.name="Lunch"
	for key in ["noodles","fried_rice","noodle_cup","hotpot"]:
		var dish:=Node3D.new()
		dish.name=key
		table.add_child(dish)
		if key=="hotpot":Pot.build(self,dish)
		else:Food.build(self,dish,key)
		if dish.get_child_count()==0:
			printerr("Missing ",key)
			table.free()
			quit(1)
			return
		for part in dish.find_children("*","MeshInstance3D",true,false):
			print(key," ",part.name," ",part.get_aabb())
	for child in table.find_children("*","",true,false):
		child.owner=table
	var scene:=PackedScene.new()
	var err:=scene.pack(table)
	table.free()
	if err==OK:err=ResourceSaver.save(scene,"res://snow_street/terrace_lunch.scn",ResourceSaver.FLAG_COMPRESS)
	print("Lunch plates packed ",err)
	quit(0 if err==OK else 1)
