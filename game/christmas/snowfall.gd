extends MeshInstance3D

## 远处的山坡与灯火。始终在正交房间背后，不参与拾取或灯光计算。
const NIGHT = """<svg xmlns="http://www.w3.org/2000/svg" width="1536" height="960" viewBox="0 0 1280 800">
<defs>
<linearGradient id="sky" x2="0" y2="1"><stop stop-color="#102439"/><stop offset=".54" stop-color="#325970"/><stop offset=".84" stop-color="#70a0a3"/><stop offset="1" stop-color="#b3c6bf"/></linearGradient>
<radialGradient id="light"><stop stop-color="#ffdb87" stop-opacity=".65"/><stop offset="1" stop-color="#ffd281" stop-opacity="0"/></radialGradient>
<linearGradient id="ice" x2="0" y2="1"><stop stop-color="#487382"/><stop offset="1" stop-color="#1c394d"/></linearGradient>
</defs>
<rect width="1280" height="800" fill="url(#sky)"/>
<circle cx="101" cy="159" r="69" fill="url(#light)" opacity=".3"/>
<circle cx="101" cy="159" r="24" fill="#fff1c3"/>
<circle cx="91" cy="151" r="23" fill="#233e55"/>
<path d="M0 524Q92 449 184 498T406 461T700 450T1010 435T1280 490V800H0Z" fill="#385973"/>
<path d="M0 550L80 526L188 539L270 483L710 525L980 492L1100 560L1280 511V800H0Z" fill="#284860"/>"""
const SNOW = """<path d="M0 637Q169 606 382 667T809 648T1280 614V800H0Z" fill="url(#ice)"/>
<path d="M0 673Q150 621 326 682L865 716Q1151 645 1280 680V800H0Z" fill="#264859"/>
<path d="M0 674Q150 621 326 682M971 698Q1151 645 1280 680" fill="none" stroke="#668d97" stroke-width="3"/>"""
var tex: ImageTexture

func pine(x: int, y: int, h: int, dark: bool) -> String:
	var shape := ""
	var color := "#112e3c" if dark else "#214152"
	for i in 4:
		var width := h*(.107+.036*i)
		var top := y-h+i*.196*h
		var hem := top+h*.405
		shape += '<path d="M%.2f %.2fL%.2f %.2fQ%d %.2f %.2f %.2fZ" fill="%s"/>' % [x,top,x-width,hem,x,hem+12,x+width,hem,color]
		if dark: shape += '<path d="M%.2f %.2fL%d %.2fL%.2f %.2fL%d %.2fZ" fill="#62858b"/>' % [x-width,hem,x,top,x+.38*width,top+h*.204,x,top+h*.112]
	return shape

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 241224
	var scene := NIGHT
	for i in 190:
		var x := rng.randi_range(0,1279)
		var y := rng.randi_range(1,462)
		if x>245 and x<1026 and y>84: continue
		if i%6==0:
			scene += '<path transform="translate(%d %d)" d="M0 -5L1 -1L4 0L1 1L0 5L-1 1L-4 0L-1 -1Z" fill="#ffdf9d"/>' % [x,y]
		else: scene += '<circle cx="%d" cy="%d" r="%.2f" fill="#b7d7e2" opacity=".7"/>' % [x,y,rng.randf_range(.55,1.61)]
	for i in 37:
		var x := i*36
		if x>230 and x<1026: continue
		scene += pine(x,639,rng.randi_range(73,162),false)
	for x in [52,149,1098,1202]:
		scene += '<g transform="translate(%d 605)"><rect x="-31" y="-37" width="62" height="81" fill="#1c3346"/><path d="M-39 -31L0 -65L39 -31" fill="#233849" stroke="#95b4bb" stroke-width="6"/><rect x="-20" y="-21" width="14" height="18" fill="#ffcb72"/><rect x="8" y="-21" width="12" height="18" fill="#ffd990"/><circle cx="0" cy="-16" r="55" fill="url(#light)"/></g>'%x
	scene += SNOW
	for item in [[6,681,251],[83,724,103],[138,699,162],[1214,708,192],[1274,687,265]]:
		scene += pine(item[0],item[1],item[2],true)
	scene += '<path d="M0 717Q130 681 282 743T677 730T998 730T1280 704V800H0Z" fill="#183748"/>'
	for i in 190:
		var x := rng.randi_range(0,1279)
		if x>224 and x<1050: continue
		scene += '<circle cx="%d" cy="%d" r="%.2f" fill="#d8e7e4" opacity="%.2f"/>' % [x,rng.randi_range(165,797),rng.randf_range(.75,2.27),rng.randf_range(.28,.78)]
	var image := Image.new()
	if image.load_svg_from_string(scene+"</svg>")!=OK: return
	tex = ImageTexture.create_from_image(image)
	mesh = QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = Vector3(0,0,-48)
	update_size()

func update_size() -> void:
	var width: float = get_parent().size
	var viewport_size := get_viewport().get_visible_rect().size
	width *= maxf(1.,1.6*viewport_size.y/viewport_size.x)
	scale = Vector3(width*1.002,width*.626,1.)
