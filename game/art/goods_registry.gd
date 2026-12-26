class_name GoodsRegistry
extends RefCounted
## 雪灯街坊营业商品 → 批产 .glb 资产（待办 3.2）的静态只读映射与安全加载层。
## 数据来源（均为只读依据）：
##   - game/snow_street/shop_catalog.gd　全量营业商品（夜市小车、贩卖机、旧采买点、22 间实体店）
##   - game/builds/art-work/menu_items/index.json　菜单图集 100 张单品切图索引（menu_item_000..099）
##   - game/snow_street/menu_art.gd　商品图索引与复用图映射（EXTRA）
##   - docs/圣诞小屋/建模素材库.md、docs/圣诞小屋/0.5.0全量升级待办.md 3.2
## 映射口径：目录去重后 97 种商品，93 种正名各独占一块切图（menu_item_000..092 逐块对齐），
## 另 4 种沿用 menu_art.EXTRA 既定复用图，经 ALIASES 显式登记（见下）。
## 目标高度为图生 3D 批产与 normalize_glb.py 的米制缩放基准（模型底面落地、正面朝 +Z）。
## 加载统一走 res://art/asset_loader.gd：缺失时返回 null、绝不报错、不中断试玩。

const Loader := preload("res://art/asset_loader.gd")

## .glb 落盘目录与批产后的文件名模式：menu_item_XXX.glb（XXX 与切图索引三位编号一致）。
const GLB_DIR := "res://art/props/goods"

## 正名商品 → [货号 id, 目标高度（米）, 图集插画名]。
## 货号按 index.json 切图顺序连续对齐；插画名用于与索引逐条核对，勿手改。
const GOODS := {
	"花束": ["menu_item_000", 0.35, "一束杂色鲜花"],
	"椿花束": ["menu_item_001", 0.35, "红山茶花束"],
	"案头花环": ["menu_item_002", 0.20, "小圆花环"],
	"干花书签": ["menu_item_003", 0.15, "压花书签"],
	"茶叶": ["menu_item_004", 0.22, "一罐绿茶叶"],
	"青岚龙井": ["menu_item_005", 0.10, "龙井茶碗"],
	"桂花乌龙": ["menu_item_006", 0.14, "桂花乌龙茶"],
	"陈皮白茶": ["menu_item_007", 0.22, "陈皮白茶"],
	"竹制茶则": ["menu_item_008", 0.12, "竹茶勺"],
	"鸡蛋": ["menu_item_009", 0.16, "一篮白鸡蛋"],
	"月兔团子": ["menu_item_010", 0.18, "三色团子串"],
	"草莓大福": ["menu_item_011", 0.08, "草莓大福剖面"],
	"抹茶羊羹": ["menu_item_012", 0.08, "抹茶羊羹"],
	"七宝风铃": ["menu_item_013", 0.30, "日式玻璃风铃"],
	"棉布手帕": ["menu_item_014", 0.08, "折叠格纹手帕"],
	"雪灯明信片": ["menu_item_015", 0.10, "雪景明信片"],
	"木柄雨伞": ["menu_item_016", 0.40, "一把黄雨伞"],
	"面粉": ["menu_item_017", 0.24, "一袋白面粉"],
	"牛奶": ["menu_item_018", 0.24, "牛奶玻璃瓶"],
	"麦穗吐司": ["menu_item_019", 0.22, "一条方吐司"],
	"肉桂卷": ["menu_item_020", 0.10, "肉桂卷"],
	"牛角包": ["menu_item_021", 0.10, "牛角包"],
	"热可可": ["menu_item_022", 0.16, "热可可配棉花糖"],
	"半刻美式": ["menu_item_023", 0.14, "白瓷杯黑咖啡"],
	"焦糖拿铁": ["menu_item_024", 0.14, "焦糖拿铁拉花"],
	"手冲雪顶": ["menu_item_025", 0.24, "手冲咖啡滤杯壶"],
	"鲜鱼": ["menu_item_026", 0.12, "一条鲜鱼"],
	"海鸥鱼丸": ["menu_item_027", 0.12, "一碗白鱼丸"],
	"烟熏鱼干": ["menu_item_028", 0.10, "干鱼"],
	"福满家香肠": ["menu_item_029", 0.12, "三根烤香肠"],
	"蜜汁叉烧": ["menu_item_030", 0.10, "蜜汁叉烧片"],
	"手打肉丸": ["menu_item_031", 0.10, "肉丸"],
	"石磨豆浆": ["menu_item_032", 0.16, "玻璃杯豆浆"],
	"嫩豆腐": ["menu_item_033", 0.08, "一块嫩豆腐"],
	"油豆腐": ["menu_item_034", 0.08, "油豆腐块"],
	"豆腐丸子": ["menu_item_035", 0.10, "豆腐丸子"],
	"松子": ["menu_item_036", 0.08, "一小碟松子仁"],
	"核桃仁": ["menu_item_037", 0.08, "核桃"],
	"红枣干": ["menu_item_038", 0.08, "红枣"],
	"桂圆干": ["menu_item_039", 0.08, "桂圆干"],
	"胡萝卜": ["menu_item_040", 0.18, "胡萝卜"],
	"白菜": ["menu_item_041", 0.24, "大白菜"],
	"香菇": ["menu_item_042", 0.08, "香菇"],
	"土豆": ["menu_item_043", 0.09, "土豆"],
	"草莓": ["menu_item_044", 0.08, "鲜草莓"],
	"苹果": ["menu_item_045", 0.10, "红苹果"],
	"蜜橘": ["menu_item_046", 0.10, "蜜橘"],
	"红提": ["menu_item_047", 0.12, "红葡萄"],
	"糖炒栗子": ["menu_item_048", 0.22, "纸袋炒栗子"],
	"栗子糕": ["menu_item_049", 0.12, "栗子蛋糕"],
	"栗子酱": ["menu_item_050", 0.16, "一罐栗子果酱"],
	"大排档炒饭": ["menu_item_051", 0.12, "蛋炒饭"],
	"热汤面": ["menu_item_052", 0.12, "热汤面"],
	"灯下砂锅": ["menu_item_053", 0.18, "陶砂锅炖菜"],
	"烤年糕": ["menu_item_054", 0.10, "烤年糕"],
	"糖画": ["menu_item_055", 0.12, "金黄蝴蝶糖画"],
	"糖葫芦": ["menu_item_056", 0.20, "糖葫芦串"],
	"龙须糖": ["menu_item_057", 0.10, "龙须糖"],
	"糖花": ["menu_item_058", 0.10, "糖果花"],
	"松风煎茶": ["menu_item_059", 0.18, "日式煎茶壶"],
	"松风热茶": ["menu_item_060", 0.14, "一杯热茶"],
	"松风茶点": ["menu_item_061", 0.10, "盘装茶点"],
	"手作信纸": ["menu_item_062", 0.08, "复古信笺"],
	"千羽折纸": ["menu_item_063", 0.12, "千纸鹤"],
	"花纸灯笼": ["menu_item_064", 0.36, "花纹纸灯笼"],
	"毛笔": ["menu_item_065", 0.26, "书法毛笔"],
	"小盆栽": ["menu_item_066", 0.14, "盆栽多肉"],
	"琉璃花插": ["menu_item_067", 0.30, "蓝色玻璃花瓶插花"],
	"香草盆栽": ["menu_item_068", 0.24, "香草盆栽"],
	"饭团": ["menu_item_069", 0.10, "三角海苔饭团"],
	"雪灯关东煮": ["menu_item_070", 0.14, "碗装关东煮串"],
	"橘子汽水": ["menu_item_071", 0.22, "橘子汽水瓶"],
	"三明治": ["menu_item_072", 0.09, "三角三明治"],
	"木质小火车": ["menu_item_073", 0.18, "玩具蒸汽火车"],
	"拼装轨道": ["menu_item_074", 0.10, "木制玩具铁轨"],
	"积木套装": ["menu_item_075", 0.16, "积木"],
	"雪灯相框": ["menu_item_076", 0.24, "木制雪景相框"],
	"明信片套装": ["menu_item_077", 0.10, "一沓明信片"],
	"胶卷": ["menu_item_078", 0.10, "相机胶卷"],
	"洗衣液": ["menu_item_079", 0.32, "洗衣液桶"],
	"香氛皂": ["menu_item_080", 0.10, "香氛皂"],
	"衣物柔顺剂": ["menu_item_081", 0.28, "蓝色柔顺剂瓶"],
	"洗衣篮": ["menu_item_082", 0.34, "藤编洗衣篮"],
	"鹿角奶茶": ["menu_item_083", 0.20, "鹿角装饰的奶茶杯"],
	"珍珠奶茶": ["menu_item_084", 0.20, "珍珠奶茶杯"],
	"草莓奶昔": ["menu_item_085", 0.20, "草莓奶昔"],
	"炭火串烧": ["menu_item_086", 0.18, "烤串"],
	"章鱼烧": ["menu_item_087", 0.10, "章鱼烧"],
	"烤红薯": ["menu_item_088", 0.12, "烤红薯"],
	"鲷鱼烧": ["menu_item_089", 0.10, "鲷鱼烧"],
	"酱油拉面": ["menu_item_090", 0.12, "酱油拉面"],
	"锅贴": ["menu_item_091", 0.10, "煎饺"],
	"热柚子茶": ["menu_item_092", 0.16, "热柚子茶"],
}

## 复用别名 → 正名。沿用 menu_art.EXTRA 既定的复用图映射：
## 夜市小车的关东煮/三色团子/苹果糖分别复用碗装关东煮串、三色团子串、糖葫芦串；
## 草莓夹心蛋糕走独立贴图（menu_cake.res）无图集格位，暂复用栗子糕的蛋糕切图，
## 待 3.2 批产出独立蛋糕模型后改登记为正名。
const ALIASES := {
	"关东煮": "雪灯关东煮",
	"三色团子": "月兔团子",
	"苹果糖": "糖葫芦",
	"草莓夹心蛋糕": "栗子糕",
}

# 反向索引（货号 id → 正名）懒构建缓存；GOODS 为只读常量，缓存内容不对外修改。
static var _by_id: Dictionary = {}


## 解析查询键：正名、别名或货号 id（menu_item_XXX）均可；未知返回空串。
static func resolve_key(key: String) -> String:
	if GOODS.has(key):
		return key
	if ALIASES.has(key):
		return str(ALIASES[key])
	if _by_id.is_empty():
		for canonical in GOODS:
			_by_id[str(GOODS[canonical][0])] = canonical
	return str(_by_id.get(key, ""))


## 商品名/别名/货号 → 批产 .glb 的 res:// 路径；未知键返回空串。
static func asset_path(key: String) -> String:
	var canonical := resolve_key(key)
	if canonical.is_empty():
		return ""
	return "%s/%s.glb" % [GLB_DIR, GOODS[canonical][0]]


## 商品名/别名/货号 → 批产目标高度（米）；未知键返回 0.0。
static func target_height(key: String) -> float:
	var canonical := resolve_key(key)
	if canonical.is_empty():
		return 0.0
	return float(GOODS[canonical][1])


## 商品名/别名/货号 → 货号 id（menu_item_XXX）；未知键返回空串。
static func item_id(key: String) -> String:
	var canonical := resolve_key(key)
	if canonical.is_empty():
		return ""
	return str(GOODS[canonical][0])


## 该商品对应的 .glb 是否已批产入库（ResourceLoader 检测，未生成返回 false）。
static func has_glb(key: String) -> bool:
	var path := asset_path(key)
	return not path.is_empty() and ResourceLoader.exists(path)


## 通过 AssetLoader 安全实例化并挂到 parent 的 xform 处；缺失或加载失败返回 null 不报错。
## 成功实例上带 goods_target_height 元数据，供展台摆放与比例复核使用。
static func spawn_or_null(key: String, parent: Node3D, xform: Transform3D) -> Node3D:
	var path := asset_path(key)
	if path.is_empty() or parent == null or not has_glb(key):
		return null
	var node := Loader.swap_at(parent, path, [], xform, item_id(key))
	if node != null:
		node.set_meta(&"goods_target_height", target_height(key))
	return node


## 批产覆盖统计：mapped 已映射商品数、on_disk 已落盘 GLB 数、missing 缺失商品名列表。
static func coverage_stats() -> Dictionary:
	var keys := all_keys()
	var missing: Array[String] = []
	var on_disk := 0
	for key in keys:
		if has_glb(key):
			on_disk += 1
		else:
			missing.append(key)
	return {
		"mapped": keys.size(),
		"on_disk": on_disk,
		"missing": missing,
	}


## 全部可查商品键（正名 + 复用别名），按目录口径无遗漏。
static func all_keys() -> Array:
	return GOODS.keys() + ALIASES.keys()
