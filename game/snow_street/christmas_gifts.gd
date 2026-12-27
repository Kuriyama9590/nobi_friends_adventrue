extends RefCounted
## 可拆分的日常道具在 handgifts.blend。脚本用旧镜头里的简称取件，颜色沿用房间色板。
const Library = preload("res://snow_street/winter_library.gd")
const Props = preload("res://snow_street/library/handgifts.res")
const Kit = preload("res://snow_street/library/notions.res")
const NOTIONS := {
	"scissors": "针线盒红剪刀",
	"needle": "金眼银针",
	"spool_blue": "蓝线轴",
	"spool_red": "红线轴",
	"fleece": "粉色绒布",
	"crayon": "蓝蜡笔",
	"thread_blue": "一段蓝绣线",
	"thread_red": "一段红绣线",
	"fold_album": "合拢的绿折页",
	"teaspoon": "晚饭茶匙",
	"star_or": "树梢星饰",
	"twig": "晚餐小松枝",
	"garments": "叠好的节日装",
	"carrying": "松枝衣袋",
	"drum_stool_yes": "鼓边高木凳",
	"drum_block_ban": "鼓边矮木凳",
	"album_stand": "树下相册桌",
	"note_paw": "扶着便签的小爪子",
	"red_line": "提绳的压痕",
	"flash_glint": "拍照闪光",
	"fair_pick": "丸子签",
	"fair_sugar": "嘴角的糖渍",
	"fair_sleeve0": "浅蓝毛绒袖口",
	"fair_sleeve11": "金边藏青袖口",
	"ear_water": "耳边水珠",
	"ear_drop0": "溅开的水珠",
}
const NAMES := {
	"bundle": "手工布包",
	"handle_red": "红线提手套",
	"handle_blue": "蓝线提手套",
	"mitt": "胡萝卜手套",
	"bear_clip": "小熊夹",
	"toast": "星星孔吐司",
	"toast_star": "星星吐司芯",
	"parcel": "松绿包裹",
	"album": "手风琴相册",
	"stocking": "绒边圣诞袜",
	"soup": "早餐汤碗",
	"mp_peg0": "挂绳木夹",
	"mp_pc0": "挂绳相纸",
	"mp_boot_foot": "床边小靴",
	"mp_sock": "红白短袜",
	"mp_mug": "蓝边早餐杯",
	"mp_knife": "果酱餐刀",
	"mp_scissors": "圆头剪刀",
	"mp_seat_cushion": "暖色坐垫",
	"mp_stool": "早餐矮凳",
	"mp_tray": "早餐托盘",
	"mp_sock_line": "圣诞袜挂绳",
	"mp_scorch": "吐司焦斑",
	"mp_fifth": "第五只袜子的惊喜",
	"mp_quilt_tuck": "床尾被角",
	"mp_ear_bump": "被窝小鼓包",
	"mp_hook5": "第五只袜钩",
	"mp_inner_album": "相册红签",
	"mp_parcel_box": "旧绿纸礼盒",
	"mp_album_stage": "相册翻页底托",
	"mp_card0": "星星相片纸",
	"mp_pair0": "拼接相片纸",
	"wing": "相册折翼",
	"stitch": "相册金线和包角",
	"left": "相册左翼装饰",
	"right": "相册右翼装饰",
	"pencil": "黄铜头铅笔",
	"bench": "积雪长椅",
	"coin": "午饭零钱",
	"pad0": "餐垫小号",
	"pad2": "餐垫中号",
	"pad3": "餐垫大号",
	"pad4": "萝卜绿餐垫",
	"chop": "金边木筷",
	"thread": "挑起的细面",
	"whiskers": "嘴边的细面",
}


static func add_prop(art, root: Node3D, kind: String) -> void:
	if art == null or root == null or not NAMES.has(kind):
		return
	Library.mount(root, Props, NAMES[kind], art.mats)


## 针线与故事中的随身物件，交互结束后随场景道具缓存一同收起。
static func small(art, root: Node3D, key: String, special: Dictionary = {}) -> void:
	Library.mount(root, Kit, NOTIONS[key], art.mats, special)
