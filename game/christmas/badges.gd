extends RefCounted

## 原创的珐琅按钮图标。仅首次出现时光栅化。
const SHAPES = {
	"寻星":'<path d="M16 2L20 11L30 12L22 19L25 29L16 24L7 29L10 19L2 12L12 11Z" fill="#ffca47"/>',
	"跟随":'<circle cx="13" cy="13" r="10" fill="#79bec0"/><path d="M20 20L28 28" stroke-width="5"/><path d="M8 13H18M13 8V18" stroke="#fff6d6" stroke-width="3"/>',
	"全景":'<rect x="3" y="5" width="26" height="22" rx="4" fill="#78bec0"/><path d="M4 25L11 14L17 20L21 16L28 25" fill="#568961"/><circle cx="21" cy="11" r="3" fill="#ffdd7c"/>',
	"房间":'<path d="M6 15L16 6L26 15V27H6Z" fill="#e9a35b"/><path d="M2 16L16 4L30 16" stroke="#8f313c" stroke-width="4"/><path d="M13 27V19H19V27" fill="#fff5cd"/>',
	"布置":'<path d="M7 21L18 10L23 15L12 26L5 28Z" fill="#ffd268"/><path d="M15 6L22 3L30 11L24 17Z" fill="#e68e49"/><path d="M12 5L8 1M8 10H3" stroke="#fff1bb" stroke-width="2"/>',
	"扩建":'<rect x="4" y="4" width="24" height="24" rx="5" fill="#7eae9c"/><path d="M11 11L23 23M17 23H23V17M11 17V11H17" stroke="#fff6d6" stroke-width="3"/>',
	"手帐":'<rect x="6" y="4" width="21" height="24" rx="3" fill="#c94a44"/><path d="M11 5V27M5 11H8M5 20H8" stroke="#ffe8a2"/><path d="M19 9L21 13L25 14L22 17L23 21L19 19L15 21L16 17L13 14L17 13Z" fill="#ffe99d" stroke="none"/>',
	"设置":'<path d="M14 3H18L20 7L26 8L29 13L26 17L28 22L23 27L18 25L14 29L9 27L8 22L3 20V14L7 11L7 7L12 7Z" fill="#75989c"/><circle cx="16" cy="16" r="5" fill="#fff4cf"/>',
	"换装":'<path d="M8 9L24 11L28 22L5 18Z" fill="#4d8b77"/><path d="M8 11Q10 1 23 7L29 14L19 14L25 20L7 17Z" fill="#cf4348"/><circle cx="27" cy="14" r="4" fill="#fff6db"/><rect x="3" y="17" width="24" height="7" rx="3" transform="rotate(9 11 16)" fill="#fff5db"/>',
	"合影":'<rect x="10" y="5" width="12" height="7" rx="2" fill="#65968d"/><rect x="2" y="9" width="28" height="18" rx="5" fill="#58988d"/><circle cx="16" cy="18" r="7" fill="#fae9bf"/><circle cx="16" cy="18" r="4" fill="#41556a"/><circle cx="25" cy="13" r="1.7" fill="#ffd476" stroke="none"/>',
	"点心":'<path d="M4 13Q5 5 16 8Q27 5 28 13Q26 23 16 29Q6 23 4 13" fill="#db4846"/><path d="M16 7L24 4L22 9L26 11L18 12L16 16L12 11L6 11L10 7L9 4Z" fill="#5b9a62"/><path d="M10 15V16M21 15V16M16 20V21" stroke="#fff0a6"/>',
	"赴约":'<rect x="3" y="7" width="26" height="19" rx="4" fill="#fff5c7"/><path d="M4 9L16 19L28 9" stroke="#c18c55"/><circle cx="16" cy="18" r="4" fill="#db5341"/>',
	"找伙伴":'<path d="M16 27Q-3 15 5 7Q10 2 16 10Q22 2 27 7Q35 15 16 27Z" fill="#e76466"/><path d="M8 12L10 10" stroke="#fff1ca"/>',
	"相册":'<rect x="3" y="5" width="26" height="22" rx="3" fill="#fff6cb"/><path d="M6 22L13 13L20 20L23 17L26 22Z" fill="#66a28d"/><circle cx="21" cy="11" r="3" fill="#ffb65c" stroke="none"/>'
}
var cache := {}

func get_icon(label: String) -> Texture2D:
	if label=="拍小屋": label = "合影"
	if not label in SHAPES: return null
	if not label in cache:
		var img := Image.new()
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 32 32"><g fill="none" stroke="#63393b" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'+str(SHAPES[label])+'</g></svg>'
		if img.load_svg_from_string(svg)!=OK: return null
		cache[label] = ImageTexture.create_from_image(img)
	return cache[label]
