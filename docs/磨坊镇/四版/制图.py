"""生成第四版地图、街区详图、量尺和看图页。依赖见 README。"""
from 镇图 import *
import json, resvg_py, contourpy
from math import sin,cos,pi,atan2,dist
from random import Random
from shapely import prepare
from scipy.interpolate import LinearNDInterpolator
from scipy.ndimage import gaussian_filter
import numpy as np

ink,green,cream,gold,red,sea='#163f3c','#30604c','#fff9e8','#e7ab49','#aa422c','#125867'
def fmt(x):return f'{x:.2f}'.rstrip('0').rstrip('.')
def attr(f,c,w):return f'fill="{f}"'+(f' stroke="{c}" stroke-width="{fmt(w)}"' if c else '')
def rect(x,y,w,h,f,c='',b=.1,r=0):
    return f'<rect x="{fmt(x)}" y="{fmt(y)}" width="{fmt(w)}" height="{fmt(h)}" rx="{fmt(r)}" {attr(f,c,b)}/>'
def dot(x,y,r,f,c='',w=.1,h=None):
    return f'<ellipse cx="{fmt(x)}" cy="{fmt(y)}" rx="{fmt(r)}" ry="{fmt(h or r)}" {attr(f,c,w)}/>'
def path(d,f='none',c='',w=.1,att=''):
    return f'<path d="{d}" {attr(f,c,w)} {att}/>'
def xy(ps):return ' '.join(fmt(x)+','+fmt(y) for x,y in ps)
def line(ps,c,w=.1,dash=''):
    return path('M'+xy(ps),'none',c,w,f'stroke-dasharray="{dash}"' if dash else '')
def poly(ps,f,c='',w=.1):
    return path('M'+xy(ps)+'Z',f,c,w)
def fillgeo(g,f,c='',w=.1):
    if g.is_empty:return ''
    if hasattr(g,'geoms'):return ''.join(fillgeo(z,f,c,w) for z in g.geoms)
    return path(''.join('M'+xy(z.coords)+'Z' for z in [g.exterior,*g.interiors]),f,c,w,'fill-rule="evenodd"')
def label(x,y,t,size,c=ink,a='middle',bold=700,halo='',b=.35):
    edge=f' stroke="{halo}" stroke-width="{b}" paint-order="stroke"' if halo else ''
    return f'<text x="{fmt(x)}" y="{fmt(y)}" font-size="{fmt(size)}" text-anchor="{a}" font-weight="{bold}" fill="{c}"{edge}>{t}</text>'
def g(s,x=0,y=0,z=1,rot=0):
    return f'<g transform="translate({fmt(x)} {fmt(y)}) rotate({fmt(rot)}) scale({fmt(z)})">{s}</g>'
def use(k,x,y,z,rot=0):
    return f'<use xlink:href="#{k}" transform="translate({fmt(x)} {fmt(y)}) rotate({fmt(rot)}) scale({fmt(z)})"/>'
def tag(x,y,t,size=2.15,f=ink,c=cream):
    w=sum(.59 if ord(z)<128 else 1 for z in t)*size+size*1.1
    return rect(x-w/2,y-size*.76,w,size*1.52,f,cream,.12,size*.4)+label(x,y+size*.34,t,size,c)
def defs():
    s=''
    for i,(dark,mid,hi) in enumerate([('#255340','#387154','#6a9964'),('#47673a','#76a14e','#b5c75d'),('#4b783f','#82b25a','#c6d877'),('#815545','#c9675c','#ffad82'),('#a76243','#d68b48','#f7c361'),('#334c3c','#507551','#7fa35e')]):
        t=dot(.22,.4,1.06,'#4e7145',h=.86)
        for j,color in enumerate([dark,mid,hi]):
            pts=[]
            for n in range(32):
                a=n*pi/16
                r=(1-j*.24)*(1-.28*(n%2) if i in (0,5) else 1+.08*sin(a*7)+.04*cos(a*3))
                pts.append((r*cos(a)-.09*j,.92*r*sin(a)-.12*j))
            t+=poly(pts,color)
        if i not in (0,5):
            for x,y in [(-.35,.45),(.32,.09),(.4,-.27),(-.45,-.45)]:
                t+=dot(x,y,.085,'#ffdd98' if i>2 else '#e4e697')
        s+=f'<g id="t{i}">{t}</g>'
    for n,fill,stroke,angle,pitch in [('farm','#efc168','#bf8536',18,1.1),('tile','none','#ffdd9b',90,.65),('board','#b77546','#e2a16a',0,.57)]:
        s+=f'<pattern id="{n}" width="{pitch}" height="2" patternUnits="userSpaceOnUse" patternTransform="rotate({angle})">'+rect(0,0,pitch,2,fill)+line([(0,0),(0,2)],stroke,.17)+'</pattern>'
    return s

def base():
    rng=Random(811)
    pts=[(-8,-8,14),(70,-5,12),(130,-8,11),(167,-4,7),(190,-5,0),(270,-8,6),
         (277,65,5),(276,144,4),(280,208,4),(205,208,1.5),(145,208,2),(80,208,4),
         (-6,208,6),(-6,106,7),(16,6,13),(126,64,6.5),(175,81,3),(161,24,9)]
    for w,l,ps in roads.values():pts.extend(ps)
    for y in range(0,210,12):pts.append((184,y,0))
    grid=np.array(pts)
    y,x=np.mgrid[0:H+.2:1,0:W+.2:1]
    z=gaussian_filter(LinearNDInterpolator(grid[:,:2],grid[:,2])(x,y),3)
    z+=.075*np.sin(x*.23+y*.21)+.06*np.cos(y*.38-x*.16)
    levels=contourpy.contour_generator(x,y,z,fill_type="OuterOffset")
    s=rect(0,0,W,H,'#97bf88')
    for i,f in enumerate(['#aed08a','#c1d986','#cddd93','#dbe59e','#c9dc88','#bbd482','#b7cf79','#c8d484','#dadd91','#eddc9b','#e8c68c','#c5ae7a','#ad9468'],1):
        ps,ix=levels.filled(i,20)
        for p,idx in zip(ps,ix):
            s+=path(''.join('M'+xy(LineString(p[a:b]).simplify(.24).coords)+'Z' for a,b in zip(idx,idx[1:])),f,'',att='fill-rule="evenodd"')
        for h in [i,i+.5]:
            for p in levels.lines(h):
                s+='<g opacity=".35">'+line(LineString(p).simplify(.22).coords,'#758a48',.16 if h==i else .075)+'</g>'
    gardens=[[(0,99),(11,104),(9,115),(2,116)],[(1,131),(15,131),(20,144),(1,148)],[(2,163),(19,161),(27,174),(20,188),(1,183)],[(5,189),(22,191),(23,205),(3,205)],[(91,182),(108,178),(113,191),(99,201),(86,198)]]
    for p in gardens:s+=poly(p,'url(#farm)','#fbe196',.65)
    for i in range(3300):
        X,Y=rng.uniform(0,W),rng.uniform(0,H)
        s+=dot(X,Y,rng.uniform(.08,.25),rng.choice(['#99b460','#ebefb6','#e0cf74']),h=.1)
    # 溪岸和水纹
    for t,c in [(1.2,'#779d68'),(.75,'#f4d28c'),(.15,'#fff2c4'),(0,'#72c9bc'),(-.5,'#4db3b0'),(-2,'#389eaa'),(-4,'#288698')]:
        s+=fillgeo(wet.buffer(t).simplify(.14),c)
    for area in [lake,water['主河'],water['驿汊']]:
        x1,y1,x2,y2=area.bounds
        for _ in range(270):
            X,Y=rng.uniform(x1,x2),rng.uniform(y1,y2)
            if area.contains(Point(X,Y).buffer(1)):
                s+=line([(X-.6,Y),(X+rng.random()*1.3,Y)],rng.choice(['#94ded0','#60bbbd','#c3e8d2']),.08)
    # 镇心、磨坊院、冰市与面包房小院
    for X,Y,w,h in [(115,105,27,18),(20,61,33,7),(210,131,30,5),(110,29,17,5.1),(201,24,20,4),(22,42,14,5)]:
        s+=rect(X,Y,w,h,'#e2ba81','#ae865e',.22,1)
        for i in range(1,int(h)):s+=line([(X+.6,Y+i),(X+w-.6,Y+i)],'#edce96',.12)
    # 门前支路
    for k,l in {**entries,**extra}.items():
        if k in ['07','船家东廊','08','湖亭栈道']:continue
        s+=fillgeo(strip(k,l),'#f5ddb1','#ba996b',.12)
    for d,c in [(.6,'#9a8657'),(.33,'#ffefc3'),(0,'#e8c88b')]:
        for r,(w,l,ps) in roads.items():s+=line(l.coords,c,w+d)
    for r,(w,l,ps) in roads.items():
        if w>=3.6:s+=line(l.coords,'#f8dda7',w*.78)
        if '阶' in r:
            for j in range(2,int(l.length*2)-1):
                p=l.interpolate(j/2)
                q=l.interpolate(j/2+.01)
                a=atan2(q.y-p.y,q.x-p.x)*180/pi
                s+=g(line([(0,-w*.44),(0,w*.44)],'#af8157',.13),p.x,p.y,1,a)
    for k,r,p,q in bridges:
        w=roads[r][0]
        d=dist(p,q)
        a=atan2(q[1]-p[1],q[0]-p[0])*180/pi
        plank=rect(0,-w/2-.18,d,w+.36,'url(#board)','#674b34',.22,.12)
        for side in [-1,1]:
            yp=side*(w/2+.12)
            plank+=line([(0,yp),(d,yp)],'#704931',.32)
            for i in range(0,int(d)+1,3):plank+=dot(i,yp,.32,'#f6cd8e','#785040',.15)
        s+=g(plank,*p,1,a)
    for k,l in [('07',entries['07']),('船家东廊',extra['船家东廊']),('08',entries['08']),('湖亭栈道',extra['湖亭栈道'])]:
        s+=fillgeo(strip(k,l),'url(#board)','#834c37',.17)
    # 林带、河谷与果园
    preserve=[street,wet,*[box(x-w/2,y-h/2,x+w/2,y+h/2) for n,x,y,w,h in objects.values()],*[outline(k) for k in blocks],*[strip(k,l) for k,l in {**entries,**extra}.items()],*[Polygon(p) for p in gardens],
              box(99,39,158,85),box(109,28,128,35),box(114,105,142,123),box(151,21,156,30),box(226,142,245,153),box(210,128,242,137),box(219,22,225,27)]
    available=union_all(preserve)
    clear=[available.buffer(v+.14) for v in [1.1,1.6,2.2,2.9]]
    for sh in clear:prepare(sh)
    trees=[]
    for i in range(6200):
        X,Y=rng.uniform(-1,W+1),rng.uniform(-1,H+1)
        forest=min(X,W-X,Y,H-Y)<9 or X<16 and Y<60 or X<76 and Y>178 or 160<X<180 and Y<82 or X>247 and Y<40 or 16<X<58 and Y<22
        if not forest and rng.random()>.32:continue
        t=rng.choice([1,2,2,3] if forest else [0,0,1,2])
        rad=[1.1,1.6,2.2,2.9][t]
        if clear[t].contains(Point(X,Y)):continue
        if any(abs(Y-b)<rad and abs(X-a)<rad for a,b,_,_ in trees):continue
        kind=rng.choice([0,0,5,5,1,2] if forest else [1,1,2,2,3,4])
        trees.append((X,Y,kind,rad))
    for X,Y,k,r in sorted(trees,key=lambda v:v[1]):s+=use('t'+str(k),X,Y,r)
    for X in range(240,271,5):
        for Y in range(181,205,5):
            if not clear[1].contains(Point(X,Y)):s+=use('t4',X,Y,1.6)
    return s

def roof(k,detail=False):
    title,x,y,w,h,r,n,kind=blocks[k]
    if kind=='景':return ''
    palette={'入':('#185763','#27848a','#62a8a1'),'近':('#8e3927','#c65332','#ef9653'),'门':('#794532','#b96743','#dd9562'),'摊':('#923e28','#da5838','#ffca64')}
    if kind=='船':
        return g(path('M0 .5 Q5 -1 8 1.75Q5 4.5 0 3Z','#b67647','#603e2b',.25)+rect(1,.48,4,2.55,'#ffe7ad','#78452c',.14,.3)+label(3,2.38,'08',1.65),x,y)
    dk,m,li=palette[kind]
    if k=='05':dk,m,li='#8b2c26','#c5442d','#f38845'
    if kind=='门' and int(k[1:])%3==0:dk,m,li='#704236','#a4503a','#d48053'
    s=rect(.54,.8,w,h,'#6b774e',r=.4)+rect(0,0,w,h,m,dk,.28,.25)
    a=min(w*.23,h*.46)
    s+=poly([(0,0),(w,0),(w-a,h/2),(a,h/2)],li)
    s+=poly([(0,0),(a,h/2),(0,h)],dk)+poly([(w,0),(w-a,h/2),(w,h)],dk)
    s+=rect(.08,.08,w-.16,h-.16,'url(#tile)')+line([(a,h/2),(w-a,h/2)],dk,.36)
    if kind=='摊':
        for j in range(0,int(w),2):s+=rect(j,0,.84,h,'#ffdd94')
    if n==2:s+=rect(w-2.1,.65,1.2,1.24,'#ffe9bb','#6f4236',.24)+rect(w-1.88,.85,.74,.8,'#664037')
    s+=rect(w/2-1.05,h-.16,2.1,.54,cream,ink,.1)+poly([(w/2-.55,h+1.12),(w/2+.55,h+1.12),(w/2,h+.52)],ink)
    sz=min(w*.235,2.12)
    if detail:
        sz=min(1.65,(w-.5)/len(title))
        s+=tag(w/2,h/2-.9,title,sz,dk)
        s+=label(w/2,h/2+1.7,f'{w}×{h} · {n}层',1.15,cream,halo=dk,b=.32)
    else:
        s+=tag(w/2,h/2,k,sz,dk)
    return g(s,x,y)

def gardens():
    # 每块小院从可用地中裁出，避开入户径和完整街宽。
    reserve=union_all([street.buffer(.48),wet.buffer(.75),*[outline(k).buffer(.35) for k in blocks],
                       *[strip(k,l).buffer(.28) for k,l in {**extra,**entries}.items()],box(98.5,37,160,86),
                       box(114,104,142,123),box(209,129,241,138),box(224,141,244,153),box(110,29,129,34.4)])
    s=''
    for j,(k,(t,x,y,w,h,r,n,c)) in enumerate(blocks.items()):
        if c not in ('近','入','门') or k in ('07','17'):continue
        side=box(x-.6,y-.8,x+w+.6,y+h+3.6).difference(reserve)
        for p in getattr(side,'geoms',[side]):
            if p.area<2 or p.geom_type!='Polygon':continue
            s+=fillgeo(p,'#d6c579' if c=='门' else '#edd098','#b89a5b',.12)
            a,b,u,v=p.bounds
            if v-b>1.9 and u-a>2.5:
                for row in range(int((u-a)/.7)):
                    X=a+row*.7+.45
                    seg=LineString([(X,b+.35),(X,v-.35)])
                    if p.contains(seg):
                        s+=line(seg.coords,'#98ae53' if c=='门' else '#f6dba2',.33)
    for x,y,w,h in [(76,24.7,12,5),(80,30.4,8,2),(110,10,16,5.5),(146,9,13,6),(25,9,8,5),(252,30,12,4),(94,76,6,4),(34,37,4,9),(4,47,4,16),(232,160,10,6),(23,166,7,4),(152,182,3,4)]:
        yard=box(x,y,x+w,y+h).difference(reserve)
        if yard.area<w*h*.75:continue
        s+=fillgeo(yard,'#bdad55','#71914e',.25)
        for j in range(int(h)):
            seg=LineString([(x+.4,y+.5+j),(x+w-.4,y+.5+j)])
            if yard.contains(seg):
                s+=line(seg.coords,'#7b9844',.69)
                for i in range(1,int(w)):
                    s+=dot(x+i,y+.48+j,.25,['#cfdb71','#aacf73','#f6c264'][(i+j)%3])
    for x,y in [(120,109),(120,117),(136,109),(136,117)]:
        s+=rect(x-1.7,y-.47,3.4,.94,'url(#board)','#724937',.16)
    for x,y in [(116,106),(139,106),(117,121),(140,121)]:
        s+=flowers(x,y,1.9,.85,17)
    return s

def wheel(x,y,r):
    s=dot(0,0,1,'#9b512d','#603921',.09)+dot(0,0,.76,'#66b4b1','#f7c279',.1)
    for i in range(10):s+=g(rect(-.065,-1.06,.13,1,'#ecb66c','#784731',.03),rot=i*36)
    return g(s+dot(0,0,.21,'#6c4233','#ffdd93',.08),x,y,r)
def flowers(x,y,rx,ry,n):
    rng=Random(round(x*y))
    s=dot(x,y,rx,'#7aab54','#497745',.13,ry)
    for i in range(n):
        a=rng.random()*2*pi
        rad=rng.random()**.5*.88
        X=x+cos(a)*rx*rad
        Y=y+sin(a)*ry*rad
        s+=dot(X,Y,.3,rng.choice(['#fffed7','#ffcca3','#ff8c66','#b77ba1','#ffe273','#ed5662']))+dot(X,Y,.095,'#ffce47')
    return s

def park():
    s=rect(111,47,4,4,'#e8c88b',r=.18)
    for x,y,r,h in [(107,43,5,1.9),(132,40,6.1,1.8),(144,43,4,1.5),(101.8,54,2,2.25),(120,49.8,3,.85),(138,50.6,4,1.15),(149,69,1.55,2.6),(121,78,3,1.5),(135,77,3,1.7),(115,86,3,1.4),(150,80,2,1.1),(106,32,1.95,1.35),(134,24,1.7,.95),(89,21,2,.94),(107,25,1.4,2),(130,21,1.3,3),(143,18,1.3,3)]:
        s+=flowers(x,y,r,h,round(r*h*9))
    for x,y,k,r in [(107,48,3,2),(102,47,2,2.4),(102.2,65,1,1.45),(112,72,3,1.75),(114,75,2,1.7),(157,71,4,1.85),(147,46,3,1.7),(152,46,1,2.1),(157,41,0,2),(147,74,1,1.5),(123,88,3,1.6),(136,87,2,2.1),(105,82,4,1.7),(113,39.8,3,1.5),(126,40.8,1,1.65)]:
        s+=use('t'+str(k),x,y,r)
    # 带顶游廊与亭，沿水边留观景开口。
    ps=[(113,49),(127,46),(141,47),(150,52)]
    for w,c in [(3.5,'#623a34'),(3.13,'#994d43'),(2.6,'#b95b47'),(.28,'#f7cd83')]:
        s+=line(ps,c,w)
    for a,b in zip(ps,ps[1:]):
        l=LineString([a,b])
        for i in range(0,int(l.length*2),2):
            p=l.interpolate(i/2)
            s+=g(line([(0,-1.4),(0,1.4)],'#db9065',.095),p.x,p.y,1,atan2(b[1]-a[1],b[0]-a[0])*180/pi)
    for x,y in ps:s+=dot(x,y,.46,cream,red,.18)
    # 亭子横跨岸线，栈板止于亭心。
    for i in range(8):
        a=i*pi/4
        s+=poly([(127,52),(127+3.6*cos(a),52+3.6*sin(a)),(127+3.6*cos(a+pi/4),52+3.6*sin(a+pi/4))],['#aa4c33','#d37046','#ef9f62','#dd7341','#c65435','#af402e','#a03c29','#8d392c'][i],'#84432c',.14)
    s+=dot(127,52,.6,'#ffd777','#7a422b',.17)
    # 五块踏板和喷水口
    for r,c in [(4,'#b58057'),(3.7,'#ffe7bb'),(3.15,'#67cfcd'),(2.7,'#2d9ba5')]:s+=dot(142,76,r,c)
    for i in range(5):
        a=(i*72+18)*pi/180
        s+=dot(142+3.45*cos(a),76+3.45*sin(a),.54,'#f7bc52',red,.14)
        s+=path(f'M142 76 q {cos(a)*2:.2f} {sin(a)*2-1:.2f} {cos(a)*2.5:.2f} {sin(a)*2.5:.2f}','none','#d2fffb',.25)
    s+=wheel(142,76,1)
    # 秋千、廊外坐凳与花架
    for x,y,a in [(108,79,12),(121.8,43.1,-12),(140,43,6),(151,64,85),(116,73,18)]:
        t=rect(-1.75,-.6,3.5,1.2,'url(#board)','#693e2d',.16)
        for side in (-1,1):t+=line([(side*1.55,-.7),(side*1.55,.7)],'#65412f',.28)
        s+=g(t,x,y,1.3 if x==108 else 1,a)
    s+=line([(105,80),(106,77.5),(110,77.5),(111,80)],'#6d473b',.26)
    for i in range(6):
        s+=line([(102+i*.77,49.3),(102+i*.77,52.25)],'#986748',.21)
        s+=dot(102+i*.77,49.45,.5,'#9e78a5')
    s+=line([(101.7,52),(106.1,52)],'#a66840',.2)+line([(101.7,49.2),(106.1,49.2)],'#a66840',.2)
    # 水面留白与睡莲
    rng=Random(13)
    for x,y in [(116,62),(140,58),(134,70)]:
        for j in range(12):
            X=x+rng.uniform(-1.8,1.8)
            Y=y+rng.uniform(-1.2,1.2)
            s+=dot(X,Y,.42,'#519257','#9ed687',.09)
            if j%3==1:s+=dot(X,Y,.23,'#ffd5c8')
    # 烤炉窗外花箱、排队处与日常用地
    s+=rect(111,29.35,4.6,3.5,'#e2a872','#b07542',.12,.25)
    for X,Y,c in [(112.5,30.7,red),(114,31.2,red),(124.4,30.8,green),(126,31.5,green)]:
        s+=dot(X,Y,.4,c,cream,.14)
    for j in range(5):s+=dot(117.8+j*.92,32.7,.4,sea,cream,.12)
    for x,y in [(132.5,32.9),(101,39),(121,41),(134,94),(144,50),(160,87)]:
        s+=dot(x,y,.54,'#fff4a7','#854623',.22)
    return s

def places():
    s=wheel(60,55,2.05)+use('t2',128,113,5.3)+dot(128,113,5.6,'none','#ba8852',.36)
    s+=dot(21,16,3,'#61bfc2',cream,.22,2)+dot(21,16,1,'none',cream,.19)
    s+=use('t1',146.5,178.5,3.5)+rect(174,109,4,4,'url(#board)',ink,.2)
    s+=rect(91,151,5,4,'url(#board)',ink,.2)+''
    s+=rect(241,53,6,4,'#de9d54','#6c4733',.2)
    for j in range(3):s+=dot(242+j*2,55,.67,cream)
    s+=rect(45,190,10,8,'#ffebc0',red,.23,1)
    for i in range(1,8,2):s+=line([(45,190+i),(55,190+i)],'#e78d69',.5)
    for k in ['19','20','21','22','23','13']:
        t,x,y,w,h,*_=blocks[k]
        s+=tag(x+w/2,y+h/2,k,1.62,green)
    for x,y in [(223,24),(228,146)]:
        s+=dot(x,y,1.55,'#9a472c',cream,.2)+label(x,y+.55,'铃',1.57,cream)
    for i in range(2):s+=rect(232+i*5,146,3.6,1.3,'url(#board)',red,.1)
    s+=use('t4',230,183,2.3)+rect(121.45,109.6,1.1,.8,red)+rect(229.25,150.4,1.5,1.2,'url(#board)')
    for k,(name,x,y,w,h) in objects.items():
        if k in ('F3','F4','F5','F6'):s+=rect(x-w/2,y-h/2,w,h,green if k=='F3' else '#a5673f',cream,.15,.13)
    # 风车、指北以外的街角细节
    for i in range(4):
        s+=g(rect(-.43,-5.5,.86,5.5,'#ffefc0','#784635',.12),9.5,122.5,1,30+90*i)
    return s

def banners():
    s=''
    for x,y,t in [(37,6,'钟楼山'),(32,43.5,'卸粮院'),(115,6.5,'花湖坡'),(130,63.5,'花 湖'),(45,107,'公会街'),(128,120,'老树广场'),(217,6,'河谷驿站'),(229,135,'冰 市'),(34,183,'松荫野餐地'),(246,198,'东果园'),(22,172,'麦 田'),(133,196,'柳树湾')]:
        s+=tag(x,y,t,2.6,ink)
    for x,y,t in [(119,32,'面包房'),(49,63,'水磨坊'),(41,24,'双钟楼'),(38,101.5,'公会'),(216,153,'管事房'),(133,157.8,'船娘家'),(212,114,'木刻坊'),(185,142,'旧船'),(187,98,'北桥 5 m'),(185,171,'南桥 3.8 m'),(254,131,'高地路 4 m →'),(212,97,'春饼铺'),(142,82,'喷泉'),(85,60,'磨坊街 4 m'),(16,94,'西邮路'),(71,10,'↑ 山谷'),(237,8,'↑ 驿道'),(103,199,'南山口 ↓'),(198,199,'旧港 ↓')]:
        s+=label(x,y,t,2.35,ink,halo=cream,b=.62)
    return s

def detail_labels():
    s=''
    for x,y,t in [(119,11.2,'面包房门前  +9.20'),(118,37,'花巷  3.2 m'),(84,49.65,'织工巷  2.5 m'),(109,57,'花架'),(129,47.6,'临湖游廊  3.2 m'),(127,53,'湖亭'),(108,83,'长椅秋千'),(145,84.7,'五人水轮喷泉'),(131,94,'正门阶  3.6 m'),(128,102,'老街  5 m'),(111,44,'侧门'),(100,71,'面粉坡'),(159,53,'花溪桥')]:
        s+=label(x,y,t,1.55,ink,halo=cream,b=.42)
    s+=tag(128,63,'花  湖',2.9,sea)+label(128,67,'常水 +6.00',1.55,cream)
    return s

def svg(w,h,body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{w}" height="{h}" viewBox="0 0 {w} {h}" font-family="Microsoft YaHei, sans-serif" stroke-linecap="round" stroke-linejoin="round">'+body+'</svg>'
def compass(x,y):
    return g(dot(0,0,35,cream,green,2)+label(0,-15,'北',16)+poly([(0,-11),(11,19),(0,14),(-11,19)],green)+poly([(0,-11),(0,14),(-11,19)],red),x,y)
def scale_bar(x,y,n,z):
    s=rect(x-12,y-28,n*z+24,40,cream,r=5)
    for i in range(4):s+=rect(x+i*z*n/4,y,n*z/4,5,ink if i%2==0 else '#d9b87e')
    return s+label(x,y-6,'0',16,ink,'start')+label(x+z*n,y-6,str(n)+' m',16,ink,'end')
def mapdoc(scene,close=False):
    left,top,w,h,z=(71,2,98,104,16) if close else (0,0,W,H,9)
    width,height=w*z+72,h*z+206
    name='花湖坡与五户街坊' if close else '磨坊镇  /  山谷里的家'
    key='02   /   花巷与环湖步道' if close else '01   /   镇心与两岸'
    s=rect(0,0,width,height,'#fff9e9')+rect(0,0,width,10,ink)
    s+=label(36,72,name,45,ink,'start')+label(40,111,key+'      ·      第四版平面提案',22,red,'start')
    s+=label(width-38,63,f'{w} × {h} 米',31,ink,'end')+label(width-38,105,'旧址未改    /    北桥常水 ±0.00    /    单位 m',20,green,'end',500)
    s+='<defs>'+defs()+'<clipPath id="paper">'+rect(36,136,w*z,h*z,'white')+'</clipPath></defs>'
    s+='<g clip-path="url(#paper)">'+g(scene,36-left*z,136-top*z,z)+'</g>'
    s+=rect(36,136,w*z,h*z,'none',ink,2)+compass(width-87,188)+scale_bar(65,height-95,10 if close else 20,z)
    if close:
        s+=label(38,height-26,'门前圆点：蓝色为五人，红色为等饼客，绿色为街坊。图上 + 值为地面标高。',21,ink,'start',500)
    else:
        for x,c,t in [(40,sea,'可进入 · 面包房为红顶'),(410,red,'近景互动'),(635,'#94573a','住宅 · 门前互动'),(944,green,'露天停靠'),(1180,ink,'编号与逐栋尺寸见查图页')]:
            s+=dot(x+11,height-33,10,c)+label(x+32,height-25,t,23,ink,'start')
        s+=label(width-40,height-25,'67 栋建筑     /     8 栋可进     /     另有甲板与船舱',24,ink,'end')
    return svg(width,height,s)

def render(name,doc,zoom=1):
    (folder/(name+'.png')).write_bytes(resvg_py.svg_to_bytes(svg_string=doc,zoom=zoom))
def draw():
    common=base()+gardens()+park()+places()
    streetview=common+''.join(roof(k) for k in blocks)
    town=mapdoc(streetview+banners())
    neighborhood=mapdoc(common+''.join(roof(k,True) for k in blocks)+detail_labels(),True)
    render('山谷总图',town,1.32)
    render('花湖坡',neighborhood,1.35)
    render('全镇预览',town,.59)
    render('街区预览',neighborhood,.65)
    return streetview
if __name__=='__main__':draw()
