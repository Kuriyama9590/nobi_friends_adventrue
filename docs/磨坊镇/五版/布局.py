"""在四版坐标上增补第五版。脚本只读四版，所有输出写在五版。"""
from pathlib import Path
import sys
from math import dist
from shapely import union_all
from shapely.geometry import Point, LineString, box
from shapely.ops import nearest_points
out = Path(__file__).resolve().parent
sys.path.insert(0,str(out.parent/'四版'))
import 镇图 as old
import 制图 as art

W,H=272,214
blocks=old.blocks.copy()
roads=old.roads.copy()
extra=old.extra.copy()
water=old.water.copy()
bridges=[(k,r,p,(167-17/26,164) if k=='堤桥' else q) for k,r,p,q in old.bridges]
objects=old.objects.copy()
def road(r,w,*pts):
    roads[r]=(w,LineString([a[:2] for a in pts]),pts)
def move(k,x,y,r):
    name,_,_,w,h,_,n,kind=blocks[k]
    blocks[k]=(name,x,y,w,h,r,n,kind)
# 保留花巷、三条入园路和老树广场，把学校、诊所、图书馆放在日常会走的街上。
new={
'C01':('小学校',76,66,16,11,'面粉坡',2,'放学前做小水轮，放学后和孩子去公园试水'),
'C02':('公共浴场',88,133.4,14,10,'广场西街',1,'泡脚、换洗衣物，在休息间听街坊聊天'),
'C03':('诊所',98,107,11,9,'集会街',1,'把药材配成回复药，交给 Yesbi 放进背包'),
'C04':('图书馆',149,107,14,10,'集会街',2,'借阅童话，登楼对照旧地图和旅行笔记'),
'L01':('甜品店',111,87,9,7,'邮路',1,'五人轮流挑配料，合做一份水果圣代'),
'L02':('玩具店',100,86,9,7,'邮路',1,'铺一段弯轨，让发条小车绕过木头小镇'),
'L03':('照相馆',154,129,9,8,'旧渠巷',1,'选布景、换站位、冲洗五人合照'),
'L04':('音乐屋',237.75,74,10,8,'邮路',1,'挑一件乐器，接上伙伴演奏的旋律'),
'L05':('小剧场',255,100,15,11,'东门街',1,'看木偶戏，去幕后试拉一段提线'),
'L06':('魔法道具店',79,86,10,8,'邮路',1,'和 Yesbi 试用桌上会认路的小物件'),
'L07':('冒险者训练场',20,106,16,11,'集会街',1,'演练四人牌组，Yesbi 在场边管理道具'),
'L08':('牧场',22,177,13,9,'牧场路',1,'从畜舍领饲料到围栏边，帮走散的羊回群'),
'L09':('玻璃花房',161,64,12,8,'石匠阶',1,'和花农挑幼苗，给花盆挂牌，隔日回来看看'),
'L10':('桌游屋',238,103,10,8,'木刻街',1,'选同桌伙伴，和收摊的街坊玩一局棋')}
for k,(name,x,y,w,h,r,n,act) in new.items():blocks[k]=(name,x,y,w,h,r,n,'入')
# 移动的老屋保留编号、用途、尺寸、层数
move('03',32.3,85.2,'邮路')
move('18',235,180.7,'果园路')
move('N42',79,51.2,'磨坊街')
move('N03',29.6,70,'公会后巷')
move('N02',44,68.6,'公会后巷')
move('N39',252,178.94,'果园路')
move('H05',44,32,'钟楼阶')
move('H06',83,154,'麦田街')
move('N04',69.7,148.5,'麦田街')
move('N05',2,101,'麦田街')
move('N06',162.3,42,'东坡径')
move('N10',5,169,'牧场路')
move('N14',76,107,'集会街')
move('N13',48,109,'集会街')
move('N11',2,132,'麦田街')
move('N15',116.7,131.55,'旧渠巷')
move('N16',127,130.3,'旧渠巷')
move('N20',221,104,'木刻街')
move('N21',240,196,'果市巷')
move('N22',210,159,'麦田街')
move('N33',257,71,'邮路')
move('N34',228,195,'果市巷')
move('H10',235.75,159,'麦田街')
move('N35',201.8,66.8,'驿道')
move('N36',251,197,'果市巷')
move('N38',210,198,'果市巷')
mill_points=list(roads['磨坊街'][2])
mill_points[5]=(67,66,8.3)
road('磨坊街',4,*mill_points)
bridges=[(k,r,p,(67,66) if k=='轮下桥' else q) for k,r,p,q in bridges]
road('牧场路',3.2,(22,146,4.6),(19,165,4.3),(17,183,4.1),(24,192,4),(37,191,4),(45,179,4))
road('果市巷',3,(225,191,1.7),(225,202,1.8),(221,211,2),(243,210,2.1),(264,209,2.5),(264,187,2.3))

road('南山口',3.6,*roads['南山口'][2],(107,214,4.1))
road('柳堤',4,*roads['柳堤'][2],(167,214,1.5))
water['主河']=water['主河'].union(LineString([(193,208),(194,219)]).buffer(9))
wet=union_all(list(water.values()))
street=union_all([l.buffer(w/2) for w,l,t in roads.values()]+[box(111,47,115,51)])
def outline(k):
    a,x,y,w,h,*_=blocks[k]
    return box(x,y,x+w,y+h)
solid={k:outline(k) for k,b in blocks.items() if b[-1]!='景'}
entries=old.entries.copy()
via={'C02':[(104,145)],'H05':[(44,42)],'N06':[(161,53)],'N10':[(14,181)]}
for k,(a,x,y,w,h,r,n,kind) in blocks.items():
    if old.blocks.get(k)==blocks[k]:continue
    p=Point(x+w/2,y+h+1.65)
    ps=[p,*via.get(k,[])]
    q=nearest_points(Point(ps[-1]),roads[r][1])[1]
    entries[k]=LineString([*ps,q])
def strip(k,l):
    return l.buffer(1.2 if k in ['07','船家东廊','湖亭栈道'] or k in new else .9)
def height(r,p):
    w,l,pts=roads[r]
    t=l.project(p)
    for a,b in zip(pts,pts[1:]):
        d=dist(a[:2],b[:2])
        if t<=d+.0001:return a[2]+(b[2]-a[2])*t/d
        t-=d
    return pts[-1][2]
def check():
    issues=[]
    for k,b in solid.items():
        for j,c in solid.items():
            if j>k and c.distance(b)<.6:issues.append(('楼间距',k,j))
        for r,(w,l,_) in roads.items():
            if b.distance(l)<w/2:issues.append(('压路',k,r))
        if k!='08' and b.intersects(wet):issues.append(('压水',k))
    for k,l in {**entries,**extra}.items():
        if not street.intersects(l):issues.append(('断线',k))
        if k in blocks:
            p=Point(l.coords[0])
            if k in solid and k!='08' and box(p.x-1.5,p.y-1,p.x+1.5,p.y+1).intersection(street).area>.0001:issues.append(('门坪占街',k))
            if p.distance(street)<.4:issues.append(('站路',k))
        for j,b in solid.items():
            if b.intersection(strip(k,l)).area>.001:issues.append(('穿房',k,j))
        if k not in ('07','08','22','船家东廊') and strip(k,l).intersects(wet):issues.append(('过水',k))
    for k,(n,x,y,w,h) in objects.items():
        a=box(x-w/2,y-h/2,x+w/2,y+h/2)
        if a.intersects(street):issues.append(('物件压街',k))
        for j,b in solid.items():
            if a.intersects(b):issues.append(('物件压房',k,j))
    return issues
if __name__=='__main__':print(check())
