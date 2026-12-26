"""街景旧件装配；只匹配原生成代码能确定的构件。坐标为快照局部坐标。"""
import math
from collections import Counter

_KEYS = {'travel', 'signals', 'alley', 'evening', 'north', 'streetscape'}
_STATES = {'Stop': '停', 'Cross': '行', 'Go': '通行', 'Amber': '黄灯'}


def _near(a, b, eps=.012):
    return abs(a-b) < eps


def _cedars(rows):
    # snowCedar 的 frond/powder 各 84 片，树心坐标跨切片不变。
    centers = Counter((round(v[3], 3), round(v[11], 3))
                      for _, p, v in rows if p == 'Batch42')
    return sorted(c for c, n in centers.items() if n == 84)


def _tree_part(p, v, cx, cz, height):
    x, y, z = v[3], v[7], v[11]
    if p in ('Batch42', 'Batch43'):
        return _near(x, cx) and _near(z, cz)
    if p == 'Batch24' and _near(x, cx) and _near(z, cz):
        return _near(y, height*.46) and _near(abs(v[5]), height*.9)
    if p == 'Batch2' and _near(x, cx) and _near(z, cz):
        return _near(y, height*.955) and _near(abs(v[5]), height*.172)
    # 小灯只认原公式产生的中心和尺寸，不按邻近距离笼统收取。
    if p != 'Batch1' or not all(_near(abs(v[i]), t, .003) for i,t in ((0,.085),(5,.099),(10,.085))):
        return False
    if abs(x-cx)>height*.5 or abs(z-cz)>height*.5:
        return False
    for tier in range(8):
        n = 14-tier
        for i in range(n):
            if (tier*11+i)%6:
                continue
            a=i*math.tau/n+tier*1.257
            length=height*(.419-.046*tier)*(.93+.071*math.cos(i*2+tier))
            yy=height*(.34+.084*tier)+math.sin(a*3+tier)*.029*height-.171*length
            for turn in (1, -1):  # 巷道的 frame 有 0 和 180 度两种朝向
                if _near(x,cx+turn*.84*length*math.sin(a)) and _near(z,cz+turn*.84*length*math.cos(a)) and _near(y,yy):
                    return True
    return False


def plan(layout, key):
    if key not in _KEYS or key not in layout.buckets:
        return {}
    rows=[]
    for uid in layout.records(key):
        r=layout.rows[layout.at[uid]]
        if r['phase'] == 'native':
            continue
        rows.append((uid,r['path'],layout.record(uid)))
    result={}
    if key == 'travel':
        for uid,path,v in rows:
            parts=path.split('/')
            branch=parts[1]
            if branch.startswith('Car') and branch[3:].isdigit():
                label='汽车'+str(int(branch[3:])+1)
                # 尾灯状态仍由来源路径分层；同一父级可整体移动汽车。
                result[uid]=('车辆',label)
            elif branch == 'TramNorth':
                result[uid]=('车辆','北街电车')
            elif branch == 'Tram':
                result[uid]=('车辆','双节电车')
        return result
    if key == 'signals':
        for uid,path,v in rows:
            branch=path.split('/')[1]; x,y,z=v[3],v[7],v[11]
            if branch == 'Bell':
                result[uid]=('庭院','庭院铃')
            elif branch.startswith('LampNorth'):
                state=branch[len('LampNorth'):]
                if state in _STATES:
                    side=1 if abs(x-34)<abs(x-43) else 2
                    result[uid]=('北街信号'+_STATES[state], '北街信号灯'+str(side))
            elif branch in _STATES:
                for j,cross in enumerate((-49,-25,10,47),1):
                    if abs(x-(cross+2.58))<.15 and y>3.8:
                        result[uid]=('路口信号'+_STATES[branch], '路口'+str(j)+'车灯')
                        break
                    for side in (-1,1):
                        if abs(x-(cross+side*2.25))<.3 and abs(z-(26.8+side*2.064))<.2 and y<3.2:
                            result[uid]=('路口信号'+_STATES[branch], '路口'+str(j)+('北' if side<0 else '南')+'人灯')
                            break
                    if uid in result: break
        return result
    # 树心和主干的尺寸互相校验，再追溯同一棵雪松的枝、雪和小灯。
    if key in ('alley','north','streetscape'):
        compact=[(u,p.rsplit('/',1)[-1],v) for u,p,v in rows]
        for n,(cx,cz) in enumerate(_cedars(compact),1):
            trunks=[v for _,p,v in compact if p=='Batch24' and _near(v[3],cx) and _near(v[11],cz)
                    and _near(v[7]/.46,abs(v[5])/.9,.025) and v[7]>1]
            if len(trunks)!=1:
                continue
            height=trunks[0][7]/.46
            for uid,p,v in compact:
                if _tree_part(p,v,cx,cz,height):
                    result[uid]=({'alley':'巷道','north':'北街','streetscape':'街景'}[key], '雪松'+str(n))
    if key == 'streetscape':
        # streetLamp: 柱心、灯臂和灯头均使用原代码中的离散中心点。
        stems=[]
        for uid,path,v in rows:
            if path.endswith('/Batch24') and _near(abs(v[0]),.115,.003) and _near(abs(v[10]),.115,.003):
                h=abs(v[5])
                if _near(h,4.5,.003) or _near(h,3.56,.003):
                    stems.append((v[3],v[11],h))
        stems.sort()
        for n,(x,z,h) in enumerate(stems,1):
            side=(-1 if z>26.8 else 1) if _near(h,4.5,.003) else 1
            head=z+.61*side
            centers=[(x,h/2,z),(x,.35,z),*((x,y,z) for y in (.715,h-.44,h-.236)),
                     (x,h-.31,z+side*.31),(x,h-.46,head),(x,h-.83,head),
                     (x,h-1.15,head),(x,h-.432,head),(x,h-.387,head)]
            centers += [(x+i*.16,h-.83,head+k*.16) for i in (-1,1) for k in (-1,1)]
            for uid,path,v in rows:
                if uid not in result and any(_near(v[3],a) and _near(v[7],b) and _near(v[11],c) for a,b,c in centers):
                    result[uid]=('街灯','路灯'+str(n))
    if key == 'evening':
        # 九段住宅围栏灯串。边界和高度避开相邻的墙面与花饰。
        spans=[(start+j*w,start+(j+1)*w) for start,n,w in ((-2.9,6,2.58333),(15.46,3,2.471)) for j in range(n)]
        for uid,path,v in rows:
            x,y,z=v[3],v[7],v[11]
            if .1<y<.8 and 21.075<z<21.23:
                for n,(a,b) in enumerate(spans,1):
                    if a+.01<x<b-.01:
                        result[uid]=('住宅围栏','灯串'+str(n)); break
    # 调用索引由主会话提供；老版 Layout 没有 calls 时保留原规则。
    calls = getattr(layout, 'calls', None) or {}
    if key == 'north' and calls:
        # 高塔每扇窗的原框、窗格与玻璃尺寸来自 tower09。
        # 锚点来自窗框而非网格批次；玻璃与窗框分别可选。
        towers = {}
        for uid,path,v in rows:
            chain=calls.get(uid, ())
            tower=next((n for name,n in chain if name=='tower09'), None)
            if tower is None:
                continue
            dims=tuple(math.sqrt(sum(v[j]*v[j] for j in col)) for col in ((0,4,8),(1,5,9),(2,6,10)))
            towers.setdefault(tower, []).append((uid,v,dims))
        for tower,parts in towers.items():
            anchors=sorted((v[7],v[3],v[11],uid) for uid,v,d in parts
                           if all(_near(a,b,.004) for a,b in zip(d,(2.225,1.921,.107))))
            by_floor={}
            for number,(y,x,z,uid) in enumerate(anchors,1):
                by_floor.setdefault(round(y,2),[]).append((x,z,number))
                result[uid]=('北街塔楼'+str(tower), '窗框'+str(number))
            for uid,v,d in parts:
                glass=all(_near(a,b,.004) for a,b in zip(d,(2.036,1.664,.052)))
                trim=all(_near(a,b,.004) for a,b in zip(d,(.081,1.76,.079)))
                if glass or trim:
                    choices=by_floor.get(round(v[7],2),())
                    if choices:
                        x,z,n=min(choices,key=lambda a:(v[3]-a[0])**2+(v[11]-a[1])**2)
                        if (v[3]-x)**2+(v[11]-z)**2 < .5**2:
                            result[uid]=('北街塔楼'+str(tower), ('玻璃' if glass else '窗框')+str(n))
                # 唯一的高体量盒子是塔楼本体；其余细部保留待核。
                if d[0]>5 and d[2]>5 and d[1]>20 and _near(v[7]*2,d[1],.01):
                    result[uid]=('北街塔楼'+str(tower), '塔楼主体')
        # bridge09 沿曲线每三米一个截面；按原高度区分路面、轨道及结构。
        sections=[]
        for i in range(-32,38):
            t=(i+.5)*3; a=min(0,t/60)
            sections.append((i+33,21+(t if t>0 else 60*math.sin(a)),
                             -122+60*math.cos(a),math.cos(a),math.sin(a)))
        height_kinds={-.063:'路面',.009:'路面',-.057:'路肩',.056:'路肩',.008:'路肩',
                      7.982:'桥面',7.308:'桥梁',8.423:'桥栏',9.282:'桥栏',
                      8.157:'桥栏',8.547:'轨道',8.761:'轨道',8.653:'轨道',13.643:'架线'}
        for uid,path,v in rows:
            if not any(name=='bridge09' for name,n in calls.get(uid,())):
                continue
            label=next((kind for y,kind in height_kinds.items() if _near(v[7],y,.002)),None)
            if label is None:
                continue
            matches=[]
            for n,x,z,ca,sa in sections:
                dx=v[3]-x; dz=v[11]-z
                along=ca*dx-sa*dz; across=sa*dx+ca*dz
                if abs(along)<1.6 and abs(across)<5.4:
                    matches.append((abs(along),n))
            if matches:
                result[uid]=('北街桥梁',label+str(min(matches)[1]))
    # 先认外层完整物件，再认其下的小装饰，避免拆散整件。
    names = {
        'alley': {'swag07': '花饰', 'bunch07': '花束', 'cycle07': '自行车',
                  'lantern06': '挂灯', 'mascot07': '吉祥物',
                  'winterFlower': '冬花', 'leafSpray': '枝叶'},
        'evening': {'firRing08': '花环', 'illumination08': '灯树',
                    'silkLamp06': '彩灯', 'swag07': '花饰',
                    'ribbon08': '蝴蝶结', 'winterFlower': '冬花',
                    'leafSpray': '枝叶'},
        'north': {'garland09': '灯串', 'yardTree10': '庭树', 'shrub10': '灌木',
                  'stoneLantern09': '石灯', 'gardenRock09': '庭石',
                  'planterBed09': '花坛', 'gardenPostLamp09': '庭灯',
                  'lantern09': '提灯'},
        'streetscape': {'border10': '花箱', 'window10': '橱窗'},
    }.get(key, {})
    area = {'alley': '巷道', 'evening': '黄昏街景', 'north': '北街',
            'streetscape': '街景'}.get(key)
    for uid,path,v in rows:
        if uid in result:
            continue
        chain = calls.get(uid, ())
        if not chain:
            continue
        # 摊车与可拿取的餐食、商品分开；灯具属于摊车。
        cart = next((n for name,n in chain if name == 'cart09'), None)
        if key == 'north' and cart is not None:
            if any(name == 'dish09' for name,n in chain):
                dish = next(n for name,n in chain if name == 'dish09')
                result[uid] = ('北街摊车', '餐食'+str(dish))
            elif any(name == 'tin09' for name,n in chain) and v[7] > 1.0 and not any(name == 'lantern09' for name,n in chain):
                # 罐身与盖分别调用，留待更精确的商品识别。
                continue
            elif any(name == 'rod09' for name,n in chain) and not any(name == 'lantern09' for name,n in chain):
                continue  # 筷子与支撑细杆需按位置区分
            else:
                result[uid] = ('北街摊车', '摊车'+str(cart))
            continue
        for name,n in chain:
            if name in names:
                result[uid] = (area, names[name]+str(n))
                break
    return result
