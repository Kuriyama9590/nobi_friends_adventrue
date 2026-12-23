extends SceneTree
## 在隔离渲染桌面用 -Cake 从餐桌母件生成商品小图，不改手绘图集的原有格序。
func _initialize()->void:
	bake.call_deferred()

func bake()->void:
	var v:=SubViewport.new()
	v.transparent_bg=true
	v.size=Vector2i(576,576)
	v.own_world_3d=true
	v.msaa_3d=Viewport.MSAA_4X
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var model:Node3D=load("res://snow_street/rooms.scn").instantiate()
	var plate:Node3D=model.get_node("Tableware/Strawberry").duplicate()
	model.free()
	# 商品小图只用柔光和纸面色。房间的灯位与窗光在这里没有对应的世界坐标。
	var mat:=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
varying flat vec3 dye;
void vertex(){
    dye=INSTANCE_CUSTOM.rgb;
    if(abs(VERTEX.x)>1.5){
        vec3 s=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
        float r=min(.135,min(s.x,min(s.y,s.z))*.31);
        VERTEX=(sign(VERTEX)*(.5*s-r)+NORMAL*r)/s;
        NORMAL=normalize(NORMAL*s);
    }
}
void fragment(){
    vec3 n=normalize(NORMAL);
    if(n.z<0.)n=-n;
    vec3 sun=normalize(vec3(-.7,1.,.55));
    float soft=.73+.29*dot(n,sun);
    vec3 tint=mix(vec3(.93,.92,1.),vec3(1.,.986,.923),smoothstep(-.53,.92,n.y));
    vec3 col=dye*tint*soft+.036*pow(max(0.,dot(n,normalize(sun+vec3(0.,0.,1.)))),22.);
    ALBEDO=pow(clamp(col,vec3(.0),vec3(.997)),vec3(2.2));
}"""
	for mesh in plate.find_children("*","MultiMeshInstance3D",true,false):mesh.material_override=mat
	v.add_child(plate)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=.92
	camera.position=Vector3(1.6,1.73,2.85)
	v.add_child(camera)
	camera.look_at(Vector3(0,.194,0))
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var image:=v.get_texture().get_image()
	var bounds:=image.get_used_rect()
	if bounds.size.x<300 or bounds.size.y<240 or not Rect2i(3,3,570,570).encloses(bounds):
		push_error("蛋糕投影越界或缺失 "+str(bounds))
		quit(1)
		return
	image.convert(Image.FORMAT_RGBA8)
	image.fix_alpha_edges()
	image.resize(256,256,Image.INTERPOLATE_LANCZOS)
	image.save_png("res://builds/verify/north-window/strawberry.png")
	image.generate_mipmaps()
	var err:=ResourceSaver.save(ImageTexture.create_from_image(image),"res://snow_street/menu_cake.res",ResourceSaver.FLAG_COMPRESS)
	if err==OK:print("Strawberry cake saved ",bounds)
	quit(err)
