"""同一街网的朝向比选。角度为从正南门开始的图面顺时针旋转。"""
from 合图 import *
from shapely.affinity import rotate
from shapely.geometry import Polygon
from shapely.ops import nearest_points
from contextlib import contextmanager
import 合图

# 主街保留少数连续门面。坡巷、院口、河岸按实际走向取角度。
trial={'H08':27,'H09':-24,'H07':20,'H02':6,'02':-16,'09':-19,'06':11,'10':-8,
 'N01':22,'H01':-25,'N03':-10,'H05':19,'H06':12,'N42':-2,'H03':14,
 'N06':21,'L09':27,'C01':-9,'N08':10,'N07':-8,'L06':-12,
 'N05':-11,'N09':-26,'N11':-18,'L07':8,'N23':24,'N18':8,'N19':-8,
 'N25':-12,'L08':-10,'C03':9,'C02':-8,'L03':10,'N27':6,'N26':6,
 'N30':-17,'N31':7,'N32':-14,'11':9,'N33':-8,'L10':10,'H12':18,
 'N40':-17,'N38':-12,'N39':-5,'N29':-7,'N37':-6}
def turn(k,a):
    name,x,y,w,h,r,n,c=blocks[k]
    X,Y=x+w/2,y+h/2
    def rot(b):return rotate(b,a,origin=(X,Y))
    door=rot(Point(X,y+h));stop=rot(Point(X,y+h+1.65))
    b=rot(outline(k))
    pad=rot(box(X-1.5,y+h+.65,X+1.5,y+h+2.65))
    if not a:link=entries[k]
    else:
        q=nearest_points(stop,roads[r][1])[1]
        link=LineString([stop,q])
    return b,door,stop,pad,link
def issues(angles):
    rs={k:turn(k,angles.get(k,0)) for k in sorted(selected)}
    walls={**solid,**{k:v[0] for k,v in rs.items()}}
    paths={**extra,**entries,**{k:v[4] for k,v in rs.items()}}
    out=[]
    others=[box(x-w/2,y-h/2,x+w/2,y+h/2) for t,x,y,w,h in objects.values()]
    fixtures=union_all([*others,box(76,79.8,91.2,84.2),box(9,195,43,209),box(105.6,77.6,110.4,80.4),Point(142,76).buffer(4),Point(127,52).buffer(3.6),box(115,105,142,123)])
    for k,(b,d,p,plat,l) in rs.items():
        if b.intersects(street) or plat.intersects(street):out.append((k,'街'))
        if b.intersects(wet) or plat.intersects(wet) and k!='07':out.append((k,'水'))
        if not box(0,0,W,H).contains(b):out.append((k,'界'))
        if b.intersects(fixtures) or plat.intersects(fixtures):out.append((k,'设施'))
        if k in angles and strip(k,l).intersects(wet):out.append((k,'支路涉水'))
        for j,g in walls.items():
            if k!=j and b.distance(g)<.55:out.append((k,'距离',j))
            if k!=j and plat.intersects(g):out.append((k,'门坪',j))
            if strip(k,l).intersects(g):out.append((k,'门路',j))
        if k in angles:
            for j,m in paths.items():
                if j not in rs and b.intersects(strip(j,m)):out.append((k,'配套',j))
    return out

def build(angles):
    assert not issues(angles),issues(angles)
    rec=[]
    for k in sorted(selected):
        name,x,y,w,h,r,n,c=blocks[k]
        angle=angles.get(k,0)
        b,door,stop,pad,link=turn(k,angle)
        def pt(a):return [round(i,4) for i in a]
        rec.append(dict(id=k,name=name,center=[x+w/2,y+h/2],w=w,h=h,angle=angle,
                        corners=[pt(v) for v in list(b.exterior.coords)[:-1]],door=pt(door.coords[0]),
                        stop=pt(stop.coords[0]),link=[pt(v) for v in link.coords],road=r,
                        floors=n,z=round(height(r,Point(link.coords[-1])),2)))
    (out/'朝向.json').write_text(json.dumps(rec,ensure_ascii=False,indent=1),encoding='utf-8')
    md=['# 顺街转向试排 · 门线与停靠','','[转向总图](顺街.png)　·　[对照图](花巷对照.png)　·　[逐栋矩形四角和接街折点](朝向.json)　·　[基础版量尺](量尺表.md)','',
        '北向上，西北角为原点，东、南为正。外廓宽深和楼层沿用基础图。以原本朝南的门为 0°，正数顺时针，负数逆时针。占地、门线、门外 3 × 2 米平台同步转动。未转的房子保留原支路。室内图依旧按各自正门向下阅读。接街点标高代表门前拟用高度。','',
        '|编号|楼名|宽 × 深|层数|楼心|转角|门中心|停靠|接街|标高|','|---|---|---|---|---|---|---|---|---|---|']
    for a in rec:
        md.append('|{id}|{name}|{w} × {h}|{floors}|'.format(**a)+coord(a['center'])+f"|{a['angle']:+}°|"+coord(a['door'])+'|'+coord(a['stop'])+f"|{a['road']}|+{a['z']}|")
    (out/'顺街量尺.md').write_text('\n'.join(md)+'\n',encoding='utf-8')
    return rec

@contextmanager
def angled(angles):
    original=合图.house
    def house(k):
        name,x,y,w,h,*_=blocks[k]
        s=original(k)
        if k not in angles:return s
        return f'<g transform="rotate({angles[k]} {x+w/2} {y+h/2})">{s}</g>'
    def footprint(k):return turn(k,angles[k])[0] if k in angles else outline(k)
    links={**entries,**{k:turn(k,a)[4] for k,a in angles.items()}}
    try:
        合图.house,合图.outline,合图.entries=house,footprint,links
        yield
    finally:
        合图.house,合图.outline,合图.entries=original,outline,entries

def compare(before,after):
    # 固定比例和观察范围，避免给朝向变化混入缩放差异。
    w,h=1830,1580
    s=rect(0,0,w,h,cream)+rect(0,0,w,10,ink)
    s+=label(52,78,'花巷   /   同一段路，两种朝向',44,ink,'start')+label(w-54,73,'第五版   ·   局部比选',25,red,'end')
    s+='<defs>'+defs()+'</defs>'
    for j,(maplayer,txt) in enumerate([(before,'A     门面统一朝南'),(after,'B     面包房留在原位，街坊顺着花巷转向')]):
        x=55;y=170+j*692
        ident=f'cut{j}'
        s+=label(55,y-25,txt,27,red if j else ink,'start')
        s+=f'<clipPath id="{ident}">'+rect(x,y,1720,598,'white')+'</clipPath>'
        s+=f'<g clip-path="url(#{ident})">'+g(maplayer,x-55*13.75,y-2.3*13.75,13.75)+'</g>'
        s+=rect(x,y,1720,598,'none',ink,2)
        s+=scale_bar(x+1530,y+578,10,13.75)
    s+=label(55,1524,'五户楼心、占地尺寸和街道不变。沿门面量出 1.8 米入口，门外留 3 × 2 米停靠区。',25,ink,'start')
    return svg(w,h,s)
if __name__=='__main__':
    links=build(trial)
    before=scene()
    with angled(trial):
        after=scene()
    sheet=page(after).replace('沿街去玩','顺街转向试排').replace('新增 4 座公共建筑与 10 处冒险和休闲场所',f'{len(trial)} 栋调整朝向，保留原楼心与尺寸')
    render('顺街',sheet,1.15)
    render('顺街预览',sheet,.61)
    render('花巷对照',compare(before,after))
    print(len(links),'栋，转向',len(trial),'栋')
