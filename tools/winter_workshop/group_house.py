"""主宅装配索引，依据 worker26 快照及原始建模代码逐件核对。

UID 仅对该快照稳定；其他快照不套用，避免误绑。未列出的部件留给后续复核。
"""

_SNAPSHOT = "a57d4f3dc97a0558a44ce54296722ab227e95598fca5c92178a05a2e8a6185f3"
_KEYS = {"house_bottom", "house_top", "house_bits", "house_linen"}


def _span(first, last):
    return range(first, last + 1)


def plan(layout, key):
    """返回此快照中已核实的 uid 到（区域，独立物件）的映射。"""
    if key not in _KEYS or layout.digest != _SNAPSHOT:
        return {}
    available = set(layout.records(key))
    result = {}

    def put(area, name, *parts):
        for part in parts:
            for uid in part:
                if uid in available:
                    if uid in result:
                        raise ValueError("主宅分组重复: %s" % uid)
                    result[uid] = (area, name)

    if key == "house_bottom":
        # livingRoom() 第一块楼板和 36 排木地板，同一总控下仍可单选木条。
        put("一楼结构", "一楼木地板与底板", _span(184362, 184590))
        # 窗边游戏角：沙发的软垫与纽扣分散在三种形状批次。
        put("电视区", "小红沙发", _span(186086, 186093),
            _span(186947, 186950), _span(187394, 187397))
        put("玄关", "玄关柜", _span(185963, 185967))
        put("玄关", "玄关盆栽", _span(184594, 184596), (185510, 186230, 186233),
            _span(186280, 186295), _span(186362, 186364),
            _span(186375, 186377), _span(186412, 186429))
        # 一户建 sofa()：可取走的装饰靠枕和毛毯不并入沙发。
        put("客厅", "绿沙发", _span(185740, 185747),
            _span(186430, 186435), _span(187383, 187388))
        put("客厅", "沙发毯", _span(184597, 184619), (187401,))
        for i in range(3):
            put("客厅", "绿沙发靠枕%d" % (i + 1),
                (187389 + i,), _span(186436 + i * 3, 186438 + i * 3))
        put("客厅", "沙发圆几", _span(185657, 185662))
        # 电视、柜体、主机与十盒卡带分别处理。
        put("电视区", "电视柜", _span(186137, 186166), (187263, 187264))
        put("电视区", "电视机", (185493,), _span(186181, 186196),
            _span(187266, 187270))
        put("电视区", "游戏主机", _span(186177, 186180), (187265,))
        for i in range(10):
            put("电视区", "卡带%d" % (i + 1), (185483 + i, 186167 + i))
        # 冰箱门缝、踢脚与把手底垫为原手工补件；便签本身另留。
        put("厨房", "冰箱", _span(185878, 185880), _span(209637, 209653))
        # 柜体逐格分组；跨整排的长线脚和台面另待复核。
        for i in range(6):
            put("厨房", "厨房地柜%d" % (i + 1),
                (185851 + 2 * i, 185887 + 4 * i, 185888 + 4 * i),
                _span(185574 + 3 * i, 185576 + 3 * i))
            put("厨房", "厨房吊柜%d" % (i + 1),
                (185852 + 2 * i, 185086 + i, 185885 + 4 * i, 185886 + 4 * i),
                _span(185215 + 3 * i, 185217 + 3 * i),
                _span(185606 + 3 * i, 185608 + 3 * i))
        # kitchenFinish() 中三个踏凳；支腿和踏板跨 box/soft 批次。
        for i in range(3):
            put("厨房", "厨房踏凳%d" % (i + 1),
                _span(185240 + 4 * i, 185243 + 4 * i),
                _span(185934 + 7 * i, 185940 + 7 * i))
        put("厨房", "灶台后挡板", _span(185110, 185214))
        put("楼梯", "折返楼梯", _span(185431, 185468))
        put("楼梯", "一楼楼梯栏杆", _span(185469, 185482), (186136,))
    elif key == "house_top":
        # washroom()：地砖、浴池、花洒与洗浴凳分别保持可移动。
        put("卫浴", "卫浴地砖", _span(188989, 189128))
        put("卫浴", "木浴池", _span(189129, 189201), _span(189710, 189751))
        put("卫浴", "浴池出水口", _span(189752, 189756))
        put("卫浴", "花洒", (189202, 189771, 189772, 189988, 189989),
            _span(190007, 190025))
        put("卫浴", "花洒龙头", _span(189773, 189775), _span(189990, 189993))
        put("卫浴", "洗浴凳", _span(189776, 189786))
        put("卫浴", "洗浴木桶", _span(189787, 189834), (189994, 190026, 190027, 190028, 190229))
        put("卫浴", "洗浴踏板", _span(189835, 189843))
        put("卫浴", "毛巾柜", (189844, 189845))
        put("卫浴", "毛巾架", (189846,))
        put("卫浴", "浴池木托", (189849,))
        put("游戏室", "游戏桌", (189890, 189891))
        put("走廊", "走廊矮柜", (189882,))
        put("走廊", "茶桌", (189886, 189887))
        put("二楼", "卧室楼板", (188938,))
        put("二楼", "卫浴楼板", (188939,))
        put("二楼", "西侧外沿", (188940,))
        put("二楼", "北侧外沿", (188941,))
        put("二楼", "走廊木地板", _span(188942, 188957))
        for i in range(5):
            put("卧室", "卧室地垫%d" % (i + 1),
                _span(188958 + i * 3, 188960 + i * 3))
        put("二楼", "卧室隔墙", (188973,))
        put("二楼", "卫浴隔墙", (188974,))
        put("卫浴", "卫浴矮墙", (188975,))
        put("二楼", "楼梯栏杆", _span(188976, 188988), (189709,))
    elif key == "house_bits":
        # 这些分支各自由原入口一次构建一个独立物件。
        names = {"Flowers": "盆栽", "Storybook": "故事书", "Camera": "相机",
                 "Lamp": "小台灯", "Satchel0": "背包一", "Satchel1": "背包二",
                 "Satchel2": "背包三", "Satchel3": "背包四", "Satchel4": "背包五"}
        for uid in available:
            path = layout.rows[layout.at[uid]]["path"].split("/")
            if len(path) >= 4 and path[1] == "Tableware" and path[2] in names:
                result[uid] = ("随身小物", names[path[2]])
    else:
        names = {"Quilts": "各自盖被", "Folded": "叠被", "Together": "并排被褥",
                 "Bundle": "合拢被褥", "Sleeping": "睡眠床品"}
        for uid in available:
            branch = layout.rows[layout.at[uid]]["path"].split("/")[1]
            if branch in names:
                result[uid] = ("卧室床品", names[branch])
    # 手工画框事件已带独立装配编号；保留整事件，不把其他挂饰猜成画框。
    if key in ("house_bottom", "house_top"):
        for uid in available:
            _, topic, event = layout.tags(uid)
            if topic == "art_frame" and event and uid not in result:
                result[uid] = ("一楼墙饰" if key == "house_bottom" else "二楼墙饰",
                               "挂画%d" % event)
    return result
