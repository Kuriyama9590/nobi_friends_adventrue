# Blender MCP 在复开的游戏分件上精修。所有新几何按父枢轴的局部毫米建造。
for sc in scene.collection.children:
    if "yard_key" in sc:
        sc.hide_viewport=False
bpy.context.view_layer.update()
s_groups={}
s_roots={}
for sc in scene.collection.children:
    if "yard_key" in sc:
        sk=sc.get("yard_key")
        s_groups[sk]=sc
        for so in sc.objects:
            if so.get("yard_variant")==sk:s_roots[sk]=so


def snow_link(ob,key,path,role="soft"):
    ob.parent=s_roots[key]
    ob["yard_path"]=path
    ob["yard_finish"]=role
    ob["yard_accent"]=True
    return ob


s_gold=mat("花扣 · 蜂蜜","FFBE4E",.38,.17)
s_cream=mat("花扣 · 绒线","FFEDBE",.55)
s_wine=mat("帽花 · 深莓红","A92639",.74)
s_pine=mat("橘子 · 叶脉","578E42",.86)
s_sage=mat("橘子 · 春芽","89BE54",.86)
s_wood=mat("橘子 · 果枝","78522F",.83)
s_scarlet=mat("鹿角帽 · 绒球结","C82941",.9)
s_berry=mat("鹿角帽 · 冬青果","E13843",.65)
s_leaf=mat("鹿角帽 · 冬青叶","35744E",.76)
group=s_groups["Hat2"]
s_path="Head/Hat2/Hat2_soft"
# Two leaf stems run from the real stalk into the thick part of each leaf.
snow_link(tube("橘子 · 左叶柄",s_pine,[(54,10,819),(44,-19,831),(14,-53,839),(-38,-75,828)],13.,False,[1.1,1.,.88,.53],2),"Hat2",s_path)
snow_link(tube("橘子 · 右叶柄",s_pine,[(56,11,821),(68,30,846),(101,54,853),(147,65,848)],13.,False,[1.12,1.,.85,.5],2),"Hat2",s_path)
snow_link(oval("橘子 · 蒂结",s_wood,(56,10,826),(23,22,29),N=14,L=7),"Hat2",s_path)
# The stitched hat star used to be nearly tangent to the viewing ray.
group=s_groups["Hat0"]
for so in group.objects:
    if so.get("yard_finish")=="gloss":
        so.rotation_euler=(radians(39.),radians(-5.),radians(-10.))
        so.location=(-.060,-.530,.508)
        so.scale=(1.19,1.19,1.19)
s_badge=(-60,-506,507)
s_rot=(radians(-7.0),radians(-5.0),radians(-12.0))
snow_link(oval("帽花 · 毛毡圆章",s_wine,s_badge,(84,24,84),s_rot,28,10),"Hat0","Head/Hat0/Hat0_soft")
s_edge=[]
s_axis=Matrix.Rotation(radians(-12.0),3,'Z')@Matrix.Rotation(radians(-7.0),3,'X')
for j in range(36):
    ang=2*pi*j/36.
    s_edge.append(Vector(s_badge)+s_axis@Vector((77*cos(ang),-8,77*sin(ang))))
snow_link(tube("帽花 · 绣金线",s_gold,s_edge,4.2,True,res=1),"Hat0","Head/Hat0/Hat0_gloss","gloss")
# A small cluster at the base of one antler keeps its attachment visible from the side.
group=s_groups["Hat1"]
s_path="Head/Hat1/Hat1_soft"
for j in range(2):
    ang=(.65,-.7)[j]
    snow_link(oval("冬青 · 枝叶",s_leaf,(-406+86*j,-85,450+j*18),(30,19,73),(0,ang,0),16,8),"Hat1",s_path)
for i,xyz in enumerate([(-390,-114,429),(-336,-132,442),(-365,-136,474)]):
    snow_link(oval("冬青 · 果实",s_berry if i!=1 else s_scarlet,xyz,(32,32,32),N=14,L=8),"Hat1",s_path)
# Put a small brass flower over each real scarf knot, not on the surface of the ball.
for i in range(4):
    sk="Scarf"+str(i)
    group=s_groups[sk]
    s_path="Belly/"+sk+"/"+sk+"_soft"
    top=-2.
    for so in group.objects:
        if so.type=="MESH":
            for vert in so.data.vertices:
                co=vert.co+so.location
                if abs(co.x-.227)<.021 and abs(co.z-.405)<.019:
                    top=max(top,-co.y)
    if top<.30:raise ValueError("missing scarf knot")
    wool=mat("围巾扣 · 原色毛线",["D93646","168075","427CC7","A35491"][i],.86)
    # Roll a fold from the front of the knot into the existing tail on the belly.
    snow_link(oval("垂巾 · 抽褶",wool,(246,-453,326),(96,35,76),(-.60,-.2,.48),N=20,L=11),sk,s_path)
    snow_link(oval("垂巾 · 系扣",wool,(234,-427,380),(79,33,61),(-.3,-.1,.43),N=20,L=10),sk,s_path)
    pos=Vector((236,-max(457.,top*1000.+7.),395))
    spin=Matrix.Rotation(.42,3,'Z')@Matrix.Rotation(-.15,3,'X')
    snow_link(oval("围巾扣 · 绳底",s_gold,pos,(48,13,48),(-.15,0,.42),16,8),sk,s_path)
    for j in range(6):
        a=pi*j/3.
        center=pos+spin@Vector((21*sin(a),-12,21*cos(a)))
        snow_link(oval("围巾扣 · 暖白绣瓣",s_cream,center,(6.4,5.,14.),(-.15,a,.42),10,5),sk,s_path)
    snow_link(oval("围巾扣 · 琥珀芯",s_wine,pos+spin@Vector((0,-14.,0)),(9.6,6.,9.6),(-.15,0,.42),12,6),sk,s_path)
scene["workshop_note"]="装饰随各自的衣装和雪球移动。身体、头部拆开与合拢时，均使用原游戏的枢轴。"
