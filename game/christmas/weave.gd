extends RefCounted

## 短边与长边共用一个针距，中央给合影留出净色。四款地毯仅在首次使用时生成。
const YARN = [
	["b03e40","862f3b","ffe6bb","f2af53"],
	["247067","184c4f","ffe6c2","f4ba70"],
	["384a81","29385f","e6edf5","97ceef"],
	["c78237","954929","ffedcc","8d4034"]]
static var cloth := {}

static func rug(which: int) -> ImageTexture:
	if cloth.has(which): return cloth[which]
	var c: Array = YARN[which]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="608" height="400" viewBox="0 0 608 400">'
	svg += '<rect width="608" height="400" fill="#%s"/>' % c[1]
	svg += '<rect x="8" y="8" width="592" height="384" fill="#%s" stroke="#%s" stroke-width="3"/>' % [c[0],c[3]]
	svg += '<rect x="17" y="17" width="574" height="366" fill="none" stroke="#%s" stroke-width="4" stroke-dasharray="8 5"/>' % c[2]
	svg += '<rect x="29" y="29" width="550" height="342" rx="12" fill="none" stroke="#%s" stroke-width="2"/>' % c[1]
	for side in 2:
		var y := 54+side*292
		for col in range(1,12):
			var x := 64+col*40
			if col%2==0:
				svg += '<path d="M%d %dl5 -5 5 5 -5 5Z" fill="#%s"/>' % [x-5,y,c[3]]
			else:
				svg += stitch(which,x,y,.69,c[2],c[3])
		for j in 5:
			var x := 55+side*498
			svg += stitch(which,x,104+j*48,.55,c[2],c[3])
		for x in [55,553]:
			svg += '<path d="M%d %dl25 -25 25 25 -25 25Z" fill="#%s" stroke="#%s" stroke-width="2"/>' % [x-25,y,c[1],c[3]]
			svg += stitch(which,x,y,1.,c[2],c[3])
	for row in 5:
		for col in 10:
			var x := 99+col*43+21*(row%2)
			var y := 112+row*44
			svg += '<path d="M%d %dl3 3 3 -3" stroke="#%s" stroke-width="2" opacity=".15" fill="none"/>' % [x,y,c[2]]
	for i in 99:
		svg += '<path d="M0 %dh608" stroke="#fff2bf" opacity=".038"/>' % [i*4+2]
	var img := Image.new()
	if img.load_svg_from_string(svg+"</svg>",2.)!=OK: return null
	img.resize(608,400,Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	# 留在内存中，换房、预览、撤销共用纹理。
	cloth[which] = ImageTexture.create_from_image(img)
	return cloth[which]

static func stitch(kind: int,x: int,y: int,k: float,thread: String,trim: String) -> String:
	var out := '<g transform="translate(%d %d) scale(%f)" fill="#%s">' % [x,y,k,thread]
	match kind:
		0:
			for a in range(0,360,45):
				out += '<path transform="rotate(%d)" d="M-2 0V-6L-6 -10L-4 -12L-2 -10V-16H2V-10L4 -12L6 -10L2 -6V0Z"/>' % a
		1:
			out += '<path d="M0 -18L10 -7H5L13 3H7L16 12H-16L-7 3H-13L-5 -7H-10Z"/>'
			out += '<path d="M-3 12H3V17H-3Z" fill="#%s"/>' % trim
		2:
			out += '<path d="M0 -17L5 -6L17 0L5 6L0 17L-5 6L-17 0L-5 -6Z"/>'
			out += '<path d="M-11 -11L0 -6L11 -11L6 0L11 11L0 6L-11 11L-6 0Z" fill="#%s"/>' % trim
		3:
			out += '<path d="M-15 -8L-9 -14H-5L0 -9L5 -14H9L15 -8V0L0 15L-15 0Z"/>'
			out += '<path d="M-8 -5L-5 -7L0 -3L5 -7L8 -5V-1L0 7L-8 -1Z" fill="#%s"/>' % trim
	return out+"</g>"
