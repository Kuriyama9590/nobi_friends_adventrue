"""以正立面展开对照沿街尺度，局部投影和高度仅为意向。"""
from 画街巷 import *
wall='#f3daaa'
chalk='#fff2ca'
oak='#754530'
charcoal='#3e3430'
mist='#a1cfc7'
def beam(p,q,w=.13,c=oak):
    return line([p,q],charcoal,w+.041)+line([p,q],c,w)
def masonry(x,w,h,coat):
    s=rect(x,-h,w,h,coat,oak,.05)+rect(x,-.64,w,.64,'url(#patch)',oak,.04)
    rng=Random(int(w*100))
    for j in range(13):
        X=x+rng.uniform(.25,w-.56)
        Y=rng.uniform(-h+.32,-.76)
        s+=rect(X,Y,rng.uniform(.15,.38),.09,'#dbad7c',r=.018)
    for X in (x+.09,x+w-.09):s+=beam((X,-h),(X,-.12),.155)
    # 墙脚的旧砖、返修灰泥和苔痕。
    for u in [x+.24,x+w-1.12]:
        for j in range(3):
            s+=rect(u+j*.13,-.65-j*.145,.39,.12,'#bd7a56','#995e41',.013,.014)
        for j in range(7):
            s+=dot(u+j*.115,-.07,.085,'#88924f',h=.045*(1+j%3))
    return s+beam((x,-h+.09),(x+w,-h+.09),.2)
def glass(x,y,w,h,cols,c,flower=False):
    s=rect(x-.075,y-.085,w+.15,h+.18,oak,charcoal,.036)+rect(x,y,w,h,'#527374')
    for i in range(cols):
        xx=x+i*w/cols
        s+=rect(xx+.04,y+.05,w/cols-.08,h-.1,'#ffde90')
        s+=poly([(xx+.04,y+.06),(xx+w/cols-.04,y+.06),(xx+.04,y+h*.68)],'#fff1ba')
        s+=rect(xx+.04,y+h*.78,w/cols-.08,h*.19,'#dda35d')
    s+=line([(x,y+h*.39),(x+w,y+h*.39)],oak,.06)
    s+=rect(x-.17,y+h,w+.34,.15,c,oak,.034)
    if flower:
        s+=rect(x-.06,y+h-.04,w+.12,.29,oak)
        for i in range(round(w/.17)):
            X=x+i*.17
            s+=dot(X,y+h-.045,.147,pine)+dot(X+.045,y+h-.168,.087,[chalk,'#f08b62','#f4bd46'][i%3])
    return s
def entrydoor(x,h,c):
    y=-h
    s=rect(x-.99,y-.08,1.98,h+.08,oak,charcoal,.06)
    for i in range(8):
        s+=rect(x-.9+i*.225,y,.206,h,c)
    s+=rect(x-.85,y+.1,1.7,.45,'#fada94',oak,.06)
    for i in range(1,6):s+=line([(x-.85+i*.28,y+.1),(x-.85+i*.28,y+.55)],oak,.05)
    s+=rect(x-.042,y+.56,.084,h-.56,oak)
    for d in (-1,1):
        s+=dot(x+d*.18,-1.03,.069,gold,oak,.022)
        for f in [-.48,y+.87]:s+=line([(x+d*.85,f),(x+d*.59,f)],charcoal,.057)
    return s+rect(x-1.08,-.075,2.16,.11,'#ccab81',oak,.028)
def sign(x,y,t,col,w):
    return rect(x-w/2,y-.36,w,.72,col,charcoal,.061,.075)+rect(x-w/2+.065,y-.29,w-.13,.58,'none',gold,.02,.055)+label(x,y+.13,t,.395,paper)
def canvas(x,y,w,c):
    s=''
    n=2*int(w/.6)+1
    for i in range(n):
        X=x+w*i/n
        f=chalk if i%2 else c
        s+=rect(X,y,w/n,.52,f)+dot(X+w/(2*n),y+.51,w/(2*n),f,h=.17)
    return s+line([(x,y),(x+w,y)],oak,.055)+line([(x,y+.5),(x+w,y+.5)],oak,.035)
def tile(x,w,y,h,c):
    return poly([(x+.46,y-h),(x+w-.46,y-h),(x+w,y),(x,y)],'url(#'+c+')',charcoal,.064)+beam((x-.06,y),(x+w+.06,y),.16)+beam((x+.41,y-h),(x+w-.41,y-h),.093)
def gable(x,w,y,h,f):
    s=poly([(x,y),(x+w/2,y-h),(x+w,y)],f,oak,.06)
    for i in (-1,1):
        s+=beam((x+w/2,y-h),(x+w/2+i*(w/2+.1),y+.05),.19)
        s+=beam((x+w/2,y-.16),(x+w/2+i*w*.22,y-h*.51),.126)
    return s+beam((x+w/2,y-h),(x+w/2,y),.13)+beam((x,y),(x+w,y),.15)
def paving(y):
    s=rect(.65,0,27.7,y,'url(#stone)','#aa8a6b',.025,.07)
    for x in [2,3,7.5,8.5,9,16.3,16.8,17.3,24,25]:
        s+=rect(x,.27,.48,.21,'#b3b09e','#a5977f',.018,.02)
    return s
def guildfront():
    # 从南向北展开。后院脚手架靠后表示，不是新增楼层。
    s=paving(.72)
    for x in (1,27.9):
        s+=rect(x-.09,-3.3,.19,3.3,oak)+use('t1',x,-3.35,1.05)
    s+='<g opacity=".74">'
    s+=rect(20,-5.24,6.6,1.3,'#ddc69b')
    for x in [20,21.08,22.16,23.24,24.32,25.4,26.48]:
        s+=beam((x,-6.8),(x,-3.3),.105,'#b47543')
        s+=beam((x,-6.8),(x+.7,-4.95),.12,'#b47543')
    for y in [-5.55,-6.65]:s+=beam((19.92,y),(26.53,y),.11,'#b47543')
    s+=poly([(23.65,-6.74),(26.51,-6.74),(26.78,-5.85),(24.4,-5.85),(24.4,-6.1),(23.95,-6.1)],'url(#rust)',oak,.04)+'</g>'
    s+=masonry(1.7,15,4.52,wall)+tile(1.39,15.46,-4.49,2.28,'jade')
    for x in (2.24,5.04,11.68,14.22):
        s+=glass(x,-2.8,2.04,1.72,3,blue,True)
    for x in (4.65,7.36,11.3,13.98):
        s+=beam((x,-4.42),(x,-.55),.14)
    s+=gable(6.7,5,-4.4,3.49,chalk)
    s+=dot(9.2,-5.62,.62,blue,oak,.074)+poly([(9.2,-6.09),(9.33,-5.73),(9.7,-5.62),(9.33,-5.5),(9.2,-5.12),(9.08,-5.5),(8.7,-5.62),(9.08,-5.73)],gold)
    s+=entrydoor(9.2,2.88,blue)+sign(9.2,-3.58,'冒险者公会',blue,3.95)
    s+=masonry(19.3,8,3.63,'#e7c89d')+tile(19.18,8.4,-3.6,1.51,'rust')
    s+=glass(19.83,-2.63,2.01,1.55,3,brick)+canvas(19.59,-2.97,2.52,brick)
    s+=glass(24.77,-2.51,1.97,1.29,2,brick,True)
    s+=entrydoor(23.3,2.33,brick)+sign(23.3,-2.96,'失物接待处',oak,2.85)
    s+=rect(16.7,-3.42,2.6,3.42,'#ab9e75')
    for j in range(7):
        w=2.38-j*.25
        s+=rect(18-w/2,-.18*j-.12,w,.15,'#d7c6a9',oak,.018)
    s+=path('M16.7 -2.35 Q18 -4.05 19.3 -2.35 V-3.68 H16.7Z','url(#patch)',oak,.065)
    s+=path('M16.7 -2.35 Q18 -4.05 19.3 -2.35','none','#845133',.1)
    s+=rect(16.58,-3.82,2.84,.27,'url(#rust)',oak,.043)
    s+=label(18,-1.66,'过巷',.46,ink,halo=paper,b=.14)
    return s
def storefront():
    s=paving(.72)
    s+=masonry(2,9,4.04,'#f4d284')+tile(1.8,9.2,-4.01,2.12,'blue')
    s+=masonry(11,9,3.58,'#ffe0b1')+tile(11,9.08,-3.59,1.55,'pink')
    s+=gable(2.44,3.32,-3.26,1.56,'#cc8e44')
    s+=entrydoor(6.5,2.55,blue)+entrydoor(15.5,2.4,brick)
    s+=glass(2.72,-2.72,2.62,1.95,3,blue)+glass(7.85,-2.55,2.65,1.63,3,blue)+canvas(7.53,-3.04,3.22,blue)
    s+=sign(6.5,-3.28,'玩具店',blue,2.32)
    for x in (3.04,3.65,4.23,4.77):
        s+=rect(x,-1.18,.46,.29,brick,oak,.022)
        for t in (x+.09,x+.37):s+=dot(t,-.91,.068,ink)
    s+=glass(11.42,-2.45,2.46,1.55,3,brick,True)+canvas(11.2,-2.93,2.92,brick)
    s+=sign(15.5,-2.98,'甜品店','#993949',2.45)
    s+=poly([(16.92,-2.66),(17.36,-2.96),(19.25,-2.96),(19.6,-2.66),(19.6,-.65),(19.22,-.43),(17.36,-.43),(16.92,-.65)],'#f1ba6d',oak,.08)
    s+=glass(17.37,-2.63,1.79,1.91,2,brick)
    for y in (-1.36,-1.98):
        for x in (17.59,18.48):
            s+=rect(x,y,.44,.3,'#fff7e2',oak,.017)+dot(x+.22,y-.06,.083,brick)
        s+=line([(17.41,y+.3),(19.09,y+.3)],oak,.056)
    s+=rect(20,-.44,2.4,.42,'url(#patch)')
    for j in range(5):s+=rect(20+.19*j,-.4-.14*j,2.4-.38*j,.14,'#dbc19b',oak,.025)
    s+=use('t1',23.91,-3.18,1.52)+use('t3',26.27,-2.8,1.36)
    s+=rect(22.5,-1.67,5.35,1.67,'url(#stone)',oak,.06)
    s+=flowers(22.52,-1.9,5.29)
    for x in (23.3,26.5):s+=rect(x,-.65,.17,.65,oak)
    for i in range(4):s+=rect(23.1,-.97+i*.167,3.8,.14,'#ad6a3a',oak,.026)
    return s
def sheet():
    s=rect(0,0,1800,1560,paper)+rect(0,0,1800,11,ink)+patterns()
    s+=label(63,80,'从老街望过去',50,ink,'start')+label(1735,76,'磨坊镇    /    街巷立面试稿',25,brick,'end')
    for j,(head,txt,view) in enumerate([('01    拱门巷','公会的高山墙与接待处的低檐之间，空出一条上坡路。后院正在搭屋架。',guildfront),('02    糖窗巷','两家店共用一面墙。看发条小火车的方窗与陈列蛋糕的折角窗，隔着两扇店门。',storefront)]):
        y=[105,812][j];H=[680,630][j]
        s+=rect(53,y,1694,H,'#f4ebd3',r=20)
        s+=label(86,y+54,head,31,brick,'start')+label(86,y+98,txt,23,ink,'start',500)
        s+=g(view(),78,y+H-73,56)
    s+=label(63,1512,'正面展开示意   /   沿街进深错位见平面图。檐高、招牌、材料与屋架露出程度待白模确认。',23,ink,'start',500)
    doc=svg(1800,1560,s)
    for name,z in [('沿街立面',1.25),('立面预览',.64)]:
        (here/(name+'.png')).write_bytes(resvg_py.svg_to_bytes(svg_string=doc,zoom=z))
if __name__=='__main__':sheet()
