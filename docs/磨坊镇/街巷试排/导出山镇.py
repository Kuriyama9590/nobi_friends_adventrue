"""把五版顺街方案与街巷试样烘成白模数据。仅离线运行。"""
from pathlib import Path
import sys, base64, zlib, json
from unittest.mock import patch
import numpy as np
from scipy.interpolate import LinearNDInterpolator
from scipy.ndimage import gaussian_filter
from shapely import contains_xy, union_all
from shapely.geometry import Point, LineString, box
from 画街巷 import (shapes,doors,lanes,obstacles,entry,streetpoint,
                  blocks,entries,roads,bridges,street,wet,water,trial,turn,height,
                  W,H,extra,strip,old)
from 合图 import selected, art, scene
from 沿街 import angled

def plan_trees(clear):
    """复用顺街制图的林带、花树和果园，三棵具名树由场景单独建模。"""
    trees=[]
    def collect(key,x,y,r,rot=0):
        if (x,y) in ((128,113),(146.5,178.5),(230,183)):
            return ''
        if not (0<x<W and 0<y<H) or clear.contains(Point(x,y)):
            return ''
        kind=int(key[1:])
        trees.append([round(x,2),round(y,2),round(r*(2.3 if kind in (0,5) else 1.86),2),kind])
        return ''
    with angled(trial), patch.object(art,'use',collect):
        scene()
    return trees


def vec(p):
    return [round(x,4) for x in p]
def ring(shape):
    return [vec(p) for p in list(shape.exterior.coords)[:-1]]
def polyset(g):
    return [ring(t.simplify(.035)) for t in getattr(g,'geoms',[g])]
def samples(ps):
    for a,b in zip(ps,ps[1:]):
        for p in np.linspace(a,b,max(2,int(np.linalg.norm(np.subtract(a[:2],b[:2]))*2))):
            yield p
def pack(data):
    return base64.b64encode(zlib.compress(data.tobytes(),9)).decode('ascii')

def export():
    houses=[]
    points=[]
    solids=[]
    paths=[]
    for k in sorted(selected):
        name,x,y,w,h,r,n,kind=blocks[k]
        ang=trial.get(k,0)
        b,d,p,_,l=turn(k,ang)
        if k in shapes:
            b=shapes[k]
            d=Point(doors[k])
            l=entry(k)
            p=Point(l.coords[0])
            ang=0
        z=height(r,Point(l.coords[-1]))
        houses.append(dict(id=k,name=name,outline=ring(b),stop=vec(p.coords[0]),door=vec(d.coords[0]),
                           floors=n,angle=ang,size=[w,h],kind=kind,z=round(z,3)))
        solids.append(b)
        paths.append(strip(k,l))
        paths.append(LineString([d,p]).buffer(1.03))
        for xx,yy in [*b.exterior.coords,*l.coords]:
            points.append((xx,yy,z))
    for k,(w,l,ps) in roads.items():points.extend(samples(ps))
    for name,w,ps in lanes:
        paths.append(LineString(ps).buffer(w/2))
        z0=height('邮路',Point(ps[0]))
        z1=height('公会后巷' if name=='拱门巷' else '环湖径',Point(ps[-1]))
        if name=='拱门巷':
            knots=[(*ps[0],z0),(48.6,92,z0),(48.6,86.9,z1),(*ps[-1],z1)]
        else:
            knots=[(*ps[0],z0),(120.4,94,z0),(120.4,91,(z0+z1)/2),(122.6,87.3,(z0+z1)/2),(122.6,84.8,z1),(*ps[-1],z1)]
        for u,v,z in samples(knots):
            for dx in (-1,0,1):points.append((u+dx,v,z))
    for k in ['14','15','16','19','20','21','22','23','13','08']:paths.append(strip(k,entries[k]))
    paths.extend(strip(k,l) for k,l in extra.items())
    paths.extend([box(115,105,142,123),box(110,28.8,127,34.8),box(100,93,120.5,98.6),box(32,96.6,58,101.1),box(210,131,240,135.5),box(122.1,89,128,95)])
    paths.append(street)
    paving=union_all(paths)
    deck=[]
    for k,r,a,b in bridges:
        deck.append([r,vec(a),vec(b),roads[r][0]])
    deck.extend([['湖亭栈道',[127,46],[127,52],2.4],['船板',[167,137],[177,136.75],1.8],['南廊',[122,156.65],[144,156.65],2.4]])
    planks=union_all([LineString([a,b]).buffer(w/2,cap_style='flat') for _,a,b,w in deck]+[Point(127,52).buffer(3.35)])
    # 河面高度和道路高度分开。桥上沿用路床，水面边缘降低，桥头与路面齐平。
    points.extend([(0,0,13),(0,H,5),(W,0,6),(W,H,3),(0,145,5),(60,0,12),(175,0,5),(184,0,1.4),
                   (188,H,1),(155,H,2),(96,H,5),(98,8,11),(165,90,4)])
    for xx,yy in water['花湖'].exterior.coords[::4]:points.append((xx,yy,6.25))
    points.extend([(130,62,6.1),(125,61,6.1)])
    samples3=np.array(points)
    y,x=np.mgrid[0:H+1,0:W+1]
    z=LinearNDInterpolator(samples3[:,:2],samples3[:,2])(x,y)
    assert np.isfinite(z).all()
    z=gaussian_filter(z,.8)
    # 路径与门前优先，远离镇心的坡面平滑过渡。
    for name,w,ps in lanes:
        south=height('邮路',Point(ps[0]))
        north=height('公会后巷' if name=='拱门巷' else '环湖径',Point(ps[-1]))
        if name=='拱门巷':
            target=np.interp(y,[86,92],[north,south])
        else:
            mid=(south+north)*.5
            target=np.interp(y,[84,87,91,94],[north,mid,mid,south])
        hit=contains_xy(LineString(ps).buffer(w/2+.55,cap_style='flat'),x,y)
        z[hit]=target[hit]
    for item in houses:
        px,py=item['stop']
        near=(x-px)**2+(y-py)**2<2.9
        z[near]=item['z']
    z=np.rint(z*1000).astype('<i2')
    # 地形分区图每米 12 个采样，作为贴图和水边碰撞的共同依据。
    res=12
    xs=(np.arange(W*res)+.5)/res
    ys=(np.arange(H*res)[:,None]+.5)/res
    mask=np.zeros((H*res,W*res),np.uint8)
    for geo,code in [(paving,50),(wet.buffer(.48),100),(wet,150),(planks,200)]:
        mask[contains_xy(geo,xs,ys)]=code
    fixed={k:b for k,b in obstacles.items() if k not in [blocks[v][0] for v in shapes]}
    for k in ['14','15','16']:
        _,u,v,w,h,*_=blocks[k]
        fixed[k]=box(u,v,u+w,v+h)
    fixed['喷泉']=Point(142,76).buffer(3.9,quad_segs=6)
    fixed['秋千']=box(105.6,77.6,110.4,80.4)
    fixed['树']=Point(128,113).buffer(.87)
    # 街巷调整后的通道、实际占地和场地优先于底图树丛。
    clear=union_all([paving,planks,wet,*solids,*fixed.values(),box(9,195,43,209),
                     box(45,190,55,198),box(76,79.8,91.2,84.2),box(20,120,36,123),
                     box(241,53,247,57),box(167,75,174,79)]).buffer(1.05)
    trees=plan_trees(clear)
    data=dict(width=W,depth=H,houses=houses,mask=pack(mask),res=res,heights=pack(z),trees=trees,
              roads=[dict(name=k,width=w,xy=[vec(p) for p in l.coords]) for k,(w,l,t) in roads.items()]+
                    [dict(name=k,width=w,xy=p) for k,w,p in lanes],bridges=deck,
              fixed={k:ring(v) for k,v in fixed.items()},water=polyset(wet))
    path=Path(__file__).resolve().parents[3]/'game/mill_hills/layout.json'
    path.write_text(json.dumps(data,ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf-8')
    print(path.name,len(houses),len(trees),path.stat().st_size)

if __name__=='__main__':export()
