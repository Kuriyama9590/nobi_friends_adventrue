"""圣诞街 22 间店的保守装配映射；坐标取自旧烘焙局部坐标。

未有足够依据的组件刻意留空。事件号仅在输入快照内有效，不能跨快照保存。
"""
import math

_SHOPS = {"shop_%02d" % n for n in range(6, 29) if n != 19}
# shop_plan.gd: 工作台 x 与五人桌 x。
_LAYOUT = {
    6:(9.55,0), 7:(2.59,0), 8:(8.95,8.78), 9:(3.1,0),
    10:(2.6,9.33), 11:(9.41,4.45), 12:(2.85,0), 13:(9.09,0),
    14:(2.95,8.74), 15:(8.36,0), 16:(9.58,0), 17:(2.55,0),
    18:(3.27,9.2), 20:(8.89,0), 21:(2.57,4.24), 22:(9.4,0),
    23:(3.58,0), 24:(9.52,9.23), 25:(2.73,0), 26:(9.27,0),
    27:(2.57,0), 28:(9.55,4.28),
}
# 仅列 shopIsland23，洗衣店由另一套专用布局生产。
_ISLANDS = {
 6:((3.37,4.03,1.65,1.65,'bouquet'),(8.79,4.93,3.06,1.02,'wrap')),
 7:((4.31,4.59,3.05,1.04,'leaf'),(9.87,4.18,1.48,1.82,'tea')),
 8:((3.72,3.93,2.82,1.02,'wagashi'),),
 9:((3.73,4.22,1.32,1.88,'goods'),(7.88,4.74,1.98,1.08,'gifts'),(10.67,3.86,1.12,1.23,'goods')),
 10:((4.6,3.97,3.96,1.1,'display'),), 11:((9.45,4.18,2.88,1.03,'brew'),),
 12:((4.55,4.15,3.54,1.38,'ice'),(9.44,4.46,1.92,1.32,'scale')),
 13:((3.83,3.89,3.17,1.12,'deli'),(8.56,4.65,2.12,1.15,'deli')),
 14:((3.86,4.28,1.8,1.8,'mill'),),
 15:((3.38,4.1,1.45,1.83,'bins'),(6.69,4.1,1.44,1.83,'bins'),(10.04,4.1,1.44,1.83,'bins')),
 16:((3.82,4.25,2.86,1.59,'produce'),(8.64,4.55,2.51,1.17,'scale')),
 17:((3.4,4.65,1.72,1.45,'fruit'),(6.87,3.97,1.55,1.21,'fruit'),(10.13,4.88,1.52,1.32,'gifts')),
 18:((4.08,4.16,2.12,1.46,'roast'),),
 20:((4.18,4.22,3.36,1.3,'candy'),(9.52,4.92,2.3,1.15,'sugar')),
 21:((9.32,4.47,2.15,1.36,'tea'),),
 22:((4.76,4.26,4.17,1.38,'paper'),(9.89,4.41,1.32,1.27,'lantern')),
 23:((3.46,4.45,1.79,1.61,'garden'),(8.63,4.22,3.59,1.53,'plants')),
 24:((2.98,4.24,1.21,1.98,'aisle'),(5.82,4.24,1.21,1.98,'aisle')),
 25:((5.63,4.31,5.44,1.66,'train'),(10.51,4.38,1.31,1.29,'toys')),
 26:((4.43,4.31,1.32,1.1,'lens'),(9.4,4.8,2.91,1.04,'albums')),
 28:((8.9,4.06,3.09,1.1,'pearls'),),
}
_ROUND = {'mill','bouquet','garden','fruit'}
_SLATTED = {'produce','fruit','bins','bouquet','garden','gifts','roast','leaf','mill','plants'}
_SEATS = ((.63,-1.03),(-.63,-1.03),(-1.2,1.03),(1.2,1.03),(0,1.03))
# 每个 event 对应一次具名手工组件调用；不把商品并入承托它的搁板。
_HAND = {"shelf_unit":"搁板", "peg_rail":"挂钩排", "peg_cloth":"挂布",
         "peg_tool":"挂具", "tin":"茶叶罐", "jar":"储物瓶", "mug":"杯子",
         "books":"书本", "folded":"叠布", "slabs":"托盘", "sack":"束口袋",
         "parcel":"礼盒", "loaf":"面包", "pot_plant":"盆栽", "kettle":"茶壶",
         "lantern":"提灯", "crate":"木箱", "plaque":"装饰牌", "clock_face":"挂钟",
         "art_frame":"挂画", "camera_box":"相机", "m_track":"铁轨",
         "m_loco":"火车头", "m_wagon":"车厢", "m_castle":"玩具城堡"}
_WALL = {"Back":"后墙", "West":"西墙", "East":"东墙", "Front":"前墙"}

def _near(a, b, eps=.003):
    return abs(a-b) < eps

def _scale(v):
    return tuple(math.sqrt(sum(v[i+j]**2 for i in (0,4,8))) for j in range(3))

def plan(layout, key):
    """返回本房间内可确认的 uid -> (区域, 独立物件)；不改写布局。"""
    if key not in _SHOPS or key not in layout.buckets:
        return {}
    number = int(key[-2:])
    cx, desk = _LAYOUT[number]
    result = {}
    for uid in layout.records(key):
        row = layout.rows[layout.at[uid]]
        path = row['path'].split('/')
        if len(path) < 5 or path[:3] != ['District','Shops','Room%d' % number]:
            continue
        part = path[3]
        v = layout.record(uid)
        x,y,z = v[3],v[7],v[11]
        sx,sy,sz = _scale(v)
        source, topic, event = layout.tags(uid)
        # 明确记录的组件按事件合拢：不同实例即使位置相近也不合并。
        if event and topic in _HAND:
            area = _WALL.get(part, '店内')
            result[uid] = (area, _HAND[topic] + str(event))
            continue
        if row['phase'] != 'base':
            continue
        if part == 'Pendants' and len(path) >= 6 and path[4].startswith('Lamp'):
            suffix = path[4][4:]
            if suffix.isdigit():
                result[uid] = ('照明', '吊灯' + str(int(suffix)+1))
        elif part == 'Ceiling':
            result[uid] = ('房屋', '天花板')
        elif part in _WALL:
            # 仅完整墙板；窗框、玻璃、门扇、饰物各自留待核对。
            if part == 'Back' and _near(x,6) and _near(y,1.7765) and _near(z,0) and _near(sy,3.553):
                result[uid] = ('房屋','后墙板')
            elif part in ('West','East') and _near(x,0 if part=='West' else 12) and _near(y,1.7765) and _near(z,3.7) and _near(sy,3.553):
                result[uid] = ('房屋',_WALL[part]+'板')
        elif part == 'Shop':
            if (_near(y,-.128) and _near(x,6) and _near(z,3.7)) or (_near(y,.023) and _near(sy,.064)):
                result[uid] = ('房屋','地板')
                continue
            # 地垫独立于地板；只取原代码规定的位置与高度。
            if 0.20 < x < 2.44 and 6.19 < z < 7.25 and any(_near(y,h) for h in (.062,.071,.072,.075)):
                result[uid] = ('入口','门垫')
                continue
            # 各展柜的五块中心主体；抽屉、柜面饰条和可拿取商品不包括在内。
            for i,(ix,iz,w,d,kind) in enumerate(_ISLANDS.get(number,()),1):
                dx,dz = x-ix,z-iz
                if kind in _ROUND:
                    size=min(w,d)
                    middle = _near(dx,0) and _near(dz,0)
                    core = middle and any(_near(y,h) and _near(sy,t) for h,t in ((.107,.104),(.467,.641),(.827,.116)))
                    bands = middle and (any(_near(y,h) for h in (.248,.685))) and _near(sy,.04)
                    staves = abs(dx)<size*.42 and abs(dz)<size*.42 and _near(y,.459) and _near(sy,.622)
                    if core or bands or staves:
                        result[uid] = ('陈列区','圆展台%d' % i)
                elif kind != 'lens':
                    middle = _near(dx,0) and _near(dz,0)
                    pieces=((.145,.18),(.464,.553),(.768,.072),(.804,.023),(.851,.068))
                    core = middle and any(_near(y,h) and _near(sy,t) for h,t in pieces) and sx > w-.3 and sz > d-.3
                    # 竖栅柜正反面的栅条是固定装饰，不能和柜身脱开。
                    slats = kind in _SLATTED and abs(dx)<w*.5 and _near(abs(dz),d*.5-.058) and _near(y,.464) and _near(sy,.493)
                    if core or slats:
                        result[uid] = ('陈列区','展柜%d' % i)
                if uid in result:
                    break
            if uid in result:
                continue
            # 中间台阶属于后厨固定踏台，三块分别可移动。
            if _near(z,1.02) and _near(y,.43) and _near(x,cx) and _near(sy,.75):
                result[uid] = ('后厨','中央踏台')
                continue
            q = -1 if cx > 6 else 1
            for step in (1,2):
                if _near(x,cx+q*(.445+.30*step)) and _near(z,1.02) and _near(y,.055+(.75-.25*step)/2):
                    result[uid] = ('后厨','踏步%d' % step)
                    break
            if uid in result:
                continue
            if number != 27:
                shift = cx-9.58
                # 固定柜体的底座与台面；抽屉和门板留空以保持开合。
                if _near(x,9.575+shift) and _near(y,.4575) and _near(z,1.76) and _near(sy,.805):
                    result[uid] = ('后厨','前柜主体')
                elif _near(x,9.575+shift) and _near(y,.89) and _near(z,1.76) and _near(sy,.06):
                    result[uid] = ('后厨','前柜主体')
                elif _near(x,9.575+shift) and _near(y,.4575) and _near(z,.38) and _near(sy,.805):
                    result[uid] = ('后厨','后柜主体')
                elif _near(x,9.575+shift) and _near(y,.89) and _near(z,.38) and _near(sy,.06):
                    result[uid] = ('后厨','后柜主体')
            if uid in result:
                continue
            if desk:
                # 凳子不包括桌上的杯盘；fivePlace23 以 .055 为地面偏移。
                for i,(dx,dz) in enumerate(_SEATS,1):
                    if abs(x-(desk+dx)) < .27 and abs(z-(4.62+dz)) < .27 and .055 < y < .47:
                        result[uid] = ('用餐区','座凳%d' % i)
                        break
                if uid in result:
                    continue
                # 桌腿和桌板；桌旗、餐垫、餐具均保持独立。
                if abs(x-desk)<1.5 and abs(z-4.62)<.51:
                    table_y = (.642,.648,.69,.733,.212,.337,.067,.205,.032,.365,.13,.553)
                    if any(_near(y,.055+h) for h in table_y):
                        result[uid] = ('用餐区','五人桌')
            if uid in result:
                continue
            # 两间重点店的后厨明确专用设备，排除可单独取走的栗子和纸袋。
            bx = x-(cx-9.58)
            if number == 11 and 7.81 < bx < 8.60 and 1.48 < z < 2.12 and .93 < y < 1.6:
                result[uid] = ('后厨','咖啡机')
            elif number == 18 and _near(bx,8.05) and _near(z,1.74) and _near(y,.99):
                result[uid] = ('后厨','炒栗灶')
            elif number == 18 and _near(bx,8.05) and _near(z,1.985) and _near(y,1.01):
                result[uid] = ('后厨','炒栗灶')
            elif number == 18 and _near(bx,8.05) and _near(z,1.74) and _near(y,1.11):
                result[uid] = ('后厨','炒栗锅')
    return result

# 增量：只选能够代表一件物品的旧调用，优先采用调用链中最外层的
# 命中项，把它内部的盘、把手、花瓣等一并带走。聚合器（stock23、
# workEquip10 等）和含多个商品的柜台函数不能用作独立物件。
_CALL_OBJECTS = {
    'doorLeaf10':'门扇', 'machine10':'咖啡机', 'copperMill':'咖啡磨',
    'vineWindow':'花架', 'pineScreen':'松风屏风', 'bakerHearth':'烤炉',
    'sweetWheel':'糖果轮', 'moonPine':'松月屏风',
    'marketScale':'台秤', 'miniStoneMill':'石磨', 'nurseryPot':'盆栽',
    'winterCarrots':'胡萝卜篮', 'winterCabbage':'卷心菜篮',
    'winterMushroom':'蘑菇篮', 'winterFruit':'水果篮',
    'bambooLid':'竹蒸笼', 'wagashiSteamer':'点心蒸笼',
    'shortcake':'蛋糕', 'chestnutCake':'栗子糕', 'chestnutJamJar':'栗子酱罐',
    'roastedChestnut':'炒栗子', 'coffeeFold':'咖啡袋', 'coffeeCup':'咖啡杯',
    'snowTopCoffee':'奶顶咖啡', 'pourOverServer':'手冲壶',
    'burlapBeanBag':'咖啡豆袋', 'milkGlassBottle':'牛奶瓶',
    'milkPitcher':'奶缸', 'wheatCoffeeScoop':'咖啡勺',
    'leafTin':'茶叶罐', 'burlapSack':'麻袋', 'woodTray':'木托盘',
    'handBouquet':'手捧花', 'bouquet23':'花束', 'wreathStand':'花环架',
    'herbPot':'香草盆栽', 'glassFlower':'玻璃花', 'camellia':'山茶花',
    'milkLoaf':'吐司', 'sourBasket':'酸面包篮', 'croissant':'可颂',
    'cinnamonRoll':'肉桂卷', 'daifuku':'大福', 'bunnyDango':'兔子团子',
    'senbeiCracker':'仙贝', 'yokanSlice':'羊羹', 'mochiSkewer':'麻薯串',
    'sugarLollipop':'棒棒糖', 'tanghuluLying':'糖葫芦', 'dragonBeardCocoon':'龙须糖',
    'chestnutCake':'栗子糕', 'shortcakeSlice':'蛋糕片',
    'storageJar':'储物罐', 'teaCaddy':'茶罐', 'teaKettle':'茶壶',
    'teaCupSmall':'茶杯', 'yunomiCup':'茶杯', 'senchaKyusu':'煎茶壶',
    'looseTeaDish':'茶叶碟', 'teaScoop':'茶勺', 'kraftTeaPack':'茶包',
    'fishSide':'鱼', 'smokedFishHanging':'熏鱼', 'porkBellyHang':'挂肉',
    'sausagePair':'香肠', 'fishBalls':'鱼丸', 'soyBottle':'酱油瓶',
    'filmCanister':'胶卷', 'postcardBundle':'明信片束', 'letterBundle':'信件束',
    'origamiStack':'折纸叠', 'hangingBrush':'毛笔', 'lanternCore':'灯笼',
    'umbrellaClosed':'雨伞', 'umbrellaLying':'雨伞',
    'loco23':'玩具车头', 'wagon23':'玩具车厢', 'handTrain':'玩具火车',
    'basket27':'洗衣篮', 'towel':'毛巾', 'parcel27':'衣物包',
    'bottle10':'瓶子', 'crate10':'木箱', 'pearlMilkTea':'珍珠奶茶',
    'hotCocoaCup':'热可可', 'cocoaMug':'可可杯', 'strawberryShake':'草莓奶昔',
    'onigiri':'饭团', 'milkCarton':'牛奶盒', 'orangeSoda':'汽水',
}

_legacy_plan = plan

def plan(layout, key):
    """有 calls 时按旧函数组装；无调用资料时维持原有结果。"""
    result = _legacy_plan(layout, key)
    calls = getattr(layout, 'calls', None)
    if key not in _SHOPS or key not in layout.buckets or not calls:
        return result
    from collections import defaultdict
    selected = defaultdict(list)
    for uid in layout.records(key):
        # 原本已记录的手工事件沿用其独立控制点。
        if layout.tags(uid)[2]:
            continue
        for name, serial in calls.get(uid, ()):
            if name in _CALL_OBJECTS:
                selected[(name, serial)].append(uid)
                break
    for (name, serial), members in selected.items():
        prior = {result[u] for u in members if u in result}
        # 与既有多个装配相交时不猜测，也不拆散原来的组。
        if len(prior) > 1:
            continue
        group = next(iter(prior)) if prior else ('店内陈设', _CALL_OBJECTS[name] + str(serial))
        for uid in members:
            result[uid] = group
    return result

_call_plan = plan

def plan(layout, key):
    """补全展柜固定部件，并按正反面、开间与高低拆出抽屉。"""
    result = _call_plan(layout, key)
    calls = getattr(layout, 'calls', None)
    if key not in _SHOPS or key not in layout.buckets or not calls:
        return result
    from collections import defaultdict
    cabinets = defaultdict(list)
    for uid in layout.records(key):
        if layout.tags(uid)[2]:
            continue
        for name, serial in calls.get(uid, ()):
            if name == 'cabinet23':
                cabinets[serial].append(uid)
                break
    number = int(key[-2:])
    islands = _ISLANDS.get(number, ())
    for members in cabinets.values():
        # 只有旧规则已命中唯一柜体的调用才补全。
        known = {result[u] for u in members if u in result}
        if len(known) != 1:
            continue
        group = next(iter(known))
        name = group[1]
        if group[0] != '陈列区' or not name.startswith('展柜') or not name[2:].isdigit():
            continue
        index = int(name[2:])-1
        if not 0 <= index < len(islands):
            continue
        ix, iz, w, d, kind = islands[index]
        count = max(1, int((w-.18)/.84+.5))
        span = (w-.18)/count
        for uid in members:
            v = layout.record(uid)
            x,y,z = v[3],v[7],v[11]
            if kind not in _SLATTED and ( _near(y,.361) or _near(y,.574) ):
                # cabinet23 每只抽屉的面板、把手及圆钮共四件。
                side = 1 if z > iz else -1
                centers = [ix+span*(j-(count-1)*.5) for j in range(count)]
                column = min(range(count), key=lambda j: abs(x-centers[j]))
                if abs(x-centers[column]) < span*.49 and abs(abs(z-iz)-d*.5) < .045:
                    direction = '前' if side > 0 else '后'
                    level = '下' if _near(y,.361) else '上'
                    result[uid] = ('陈列区', '柜%d%s%s抽屉%d' % (index+1,direction,level,column+1))
                    continue
            result[uid] = group
    return result

# 不同函数的调用号独立计数，名称必须区分，避免不同物品撞名。
_CALL_OBJECTS.update({'teaCupSmall':'小茶杯', 'yunomiCup':'直筒茶杯',
                      'umbrellaClosed':'收拢伞', 'umbrellaLying':'横放伞'})
