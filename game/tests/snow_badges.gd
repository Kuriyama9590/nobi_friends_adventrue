extends SceneTree
## 用定稿角色直接渲染头像图集。只在隔离桌面用 -Badges 烘焙。
const Art=preload("res://snow_street/life_art.gd")
func _initialize():run.call_deferred()
func run():
	var v:=SubViewport.new()
	v.transparent_bg=true
	v.size=Vector2i(960,192)
	v.own_world_3d=true
	v.msaa_3d=Viewport.MSAA_4X
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=1.26
	camera.position=Vector3(0,.61,4.)
	v.add_child(camera)
	var art:=Art.new()
	var outfits:=Image.create(960,192*Art.OUTFITS.size(),false,Image.FORMAT_RGBA8)
	for i in 5:
		var m=Art.Rabbit.new() if i!=4 else Art.Carrot.new()
		m.hero=Art.Sim.HEROES[i]
		v.add_child(m)
		m.scale=Vector3.ONE*(1.06/211.)
		m.position.x=(i-2)*camera.size
		m.rotation.y=.18 if i%2==0 else -.12
		art.models.append(m)
		m.animate({},["beam","smile","smile","laugh","smile"][i],1.,false)
	for f in 6:await process_frame
	await RenderingServer.frame_post_draw
	var im:=v.get_texture().get_image()
	im.save_png("res://builds/verify/north-window/life-badges.png")
	im.generate_mipmaps()
	var err:=ResourceSaver.save(ImageTexture.create_from_image(im),"res://snow_street/badges.res",ResourceSaver.FLAG_COMPRESS)
	if err==OK:
		camera.size=1.52
		camera.position.y=.64
		for j in Art.OUTFITS.size():
			for i in 5:
				art.models[i].position.x=(i-2)*camera.size
				art.wear(i,j)
				art.models[i].animate({},"smile",1.,false)
			for f in 3:await process_frame
			await RenderingServer.frame_post_draw
			var row:=v.get_texture().get_image()
			row.convert(Image.FORMAT_RGBA8)
			outfits.blit_rect(row,Rect2i(0,0,960,192),Vector2i(0,j*192))
		outfits.generate_mipmaps()
		err=ResourceSaver.save(ImageTexture.create_from_image(outfits),"res://snow_street/lookbook.res",ResourceSaver.FLAG_COMPRESS)
	art.free()
	if err==OK:print("Five badges saved")
	quit(err)
