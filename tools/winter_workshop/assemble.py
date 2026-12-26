"""Turn source-call runs and verified hand annotations into an editor hierarchy.
Run once before dispatch. Blender workers load exactly the same signed plan.
"""
from collections import Counter, defaultdict
from pathlib import Path
import argparse, json, math, re
from layout import Layout, OBJECTS, short_layer, write_json

NAMES={
    'house':'住宅主体','roof':'屋顶','yard':'前院','entry':'入户门','pane':'窗框','paneX':'侧窗',
    'garden':'花园','clump':'花丛','bicycle':'自行车','cat':'猫','yardTree10':'庭院树',
    'gardenLamp24':'院灯','wood':'柴架','hedgeRun10':'绿篱','shrub10':'灌木','border10':'花边',
    'snowCedar':'雪松','ridgeFir24':'山杉','smallFir':'小杉树','hillFir06':'山杉','bench06':'长椅',
    'row':'远宅','gardenBell06':'庭院铃','buildMountain':'山体','railTunnelHills06':'山坡',
    'liner':'隧道内壁','tunnelPortal06':'隧道口','riverBridge06':'河桥','mountainTunnel06':'隧道',
    'riverHouse06':'河畔小屋','hollySpray24':'冬青枝','bankSlope':'护坡','riverValley06':'河谷',
    'railwayLine06':'轨道','coping24':'墙帽','snowBoundary06':'雪墙','outskirts06':'远山',
    'streetLamp':'街灯','cart09':'手推车','star07':'星灯','festival07':'节庆灯饰',
    'swag07':'挂彩','plum06':'梅树','plush07':'布偶','lantern06':'提灯','silkLamp06':'灯笼',
    'snowPavilion06':'庭院亭','shopFront':'店面','shop09':'北街店面','crane07':'娃娃机',
    'bridge09':'天桥','tower09':'钟楼','shopSeal23':'门窗包边','shopWall23':'店墙',
    'shopFloor23':'地板','shopCeiling23':'顶棚','shopLamps23':'店灯','shopGlazing23':'橱窗',
    'stock23':'货架','fivePlace23':'餐桌','cabinet23':'柜体','workCounters10':'工作台',
    'workWall23':'后厨墙','shopIsland23':'中岛','tradeTableTrim10':'台边','window10':'窗',
    'doorLeaf10':'门扇','doorFrame10':'门框','hanging23':'吊饰','workEquip10':'后厨设备',
    'timberCabinet':'木柜','counterFrontTrim10':'台面饰条','curatedShelf10':'陈列架',
    'supperTable':'餐桌','walls':'墙板','openDoor':'门扇','veranda':'回廊','lowPartitions':'矮隔墙',
    'spruceTree':'圣诞树','kitchenFinish':'厨房细部','kitchen':'厨房柜台','dressBurners':'灶台',
    'tvCorner':'电视角','nookCabinet':'隔断柜','livingHearth':'壁炉','snackTray':'点心盘',
    'pictureBook':'绘本','woodyPlant':'盆栽','plant':'绿植','drapery':'窗帘','winterFlower':'冬花',
    'garland':'节日挂饰','frontWreath':'门花','winterBough':'冬枝','rug':'地毯','sofa':'沙发',
    'tvFurniture':'电视机柜','vendingMachine':'自动售货机','washroom':'浴室','toyCar':'发条车',
    'gramophone':'留声机','snackBench':'矮柜','nookCurtains':'窗帘','dish09':'碟子',
    'leafTin23':'茶罐','roastedChestnut':'炒栗子','chestnutCake':'栗子糕','chestnutJamJar':'栗子酱',
    'tin09':'储物罐','sweetBamboo23':'竹筐','woodTray':'木托','tagStand':'标牌',
    'nurseryPot23':'花盆','herbPot':'草本盆栽','roundHarvest23':'果蔬','nutPyramid':'坚果堆',
    'shortcake':'蛋糕','pearls':'奶茶','produce':'果蔬','soupPot':'汤锅','ginger':'姜饼',
    'coffeeCup':'咖啡杯','bunnyDango':'团子','daifuku':'大福','senbeiCracker':'煎饼',
    'croissant':'牛角包','strawberry':'草莓','milkGlassBottle':'牛奶瓶','cinnamonRoll':'肉桂卷',
    'snowTopCoffee':'雪顶咖啡','teaCaddy':'茶叶罐','teaCup':'茶杯','teaCupSmall':'小茶杯',
    'shortcakeSlice':'切片蛋糕','burlapBeanBag':'豆袋','leafSpray':'枝叶','teaScoop':'茶匙',
    'fishSide':'鱼排','fishBalls':'鱼丸','meatBallsBowl':'肉丸碗','sausageLink':'香肠',
    'windChime':'风铃','camellia':'山茶花','postcardBundle':'明信片','filmCanister':'胶卷',
    'track23':'轨道','loco23':'车头','wagon23':'车厢','laundryBasket':'洗衣篮','towelRoll':'毛巾卷',
    'detergentJug':'洗衣液','umbrellaClosed':'折伞','umbrellaLying':'横放雨伞','snowLampFrame':'雪灯',
    'floweringBox':'花箱','gardenCluster':'花圃','hotpot12':'火锅','fishTailUp':'鲜鱼',
    'mushroom':'蘑菇','grapeCluster':'葡萄','potato':'土豆','apple':'苹果','cabbage':'卷心菜',
    'carrot':'胡萝卜','tangerine':'柑橘','tanghuluLying':'糖葫芦','orangeSoda':'橘子汽水',
    'plaza09':'广场','stall07':'摊位','teaSideScape09':'茶铺','districtGround':'道路',
    'fenceRun':'围栏','moonGate06':'月门','rabbitSignalSilhouette09':'信号灯',
    'strip':'饰条','streetTable':'街边餐桌','bridge_handmade':'桥体细部',
    'river_handmade':'河岸细部','snow_architecture':'外墙细部','winter_stalls':'摊位陈列',
    'winter_shopfronts':'店面装潢','toy_shopfront':'玩具屋门脸','shop_handmade':'货架陈设',
    'home_handmade':'室内细部','arcade_gallery':'画廊','listening_booth':'唱片廊',
    'backyard_handmade':'后院设施','yard_stage':'起始雪堆',
}
# Prefer a complete prop to a primitive embedded in it.
WHOLE=set("""yardTree10 snowCedar ridgeFir24 hedgeRun10 shrub10 hollySpray24 bicycle wood pane paneX
   winterFlower coping24 entry roof gardenLamp24 toyCar nurseryPot23 foldedCoffee23 timberCabinet
   spruceTree pictureBook drapery woodyPlant cabinet23 vendingMachine streetLamp silkLamp06
   crane07 shopFloor23 shopCeiling23 roundHarvest23 sweetBamboo23 roastedChestnut chestnutCake
   chestnutJamJar flowerBox woodTray shortcake pearls supperForFive hedgerow snowPavilion06
   floweringBox winterScreen23 tagStand handBouquet umbrellaClosed loco23 wagon23 track23""".split())
LARGE=set("""outskirts06 riverValley06 snowBoundary06 railwayLine06 railTunnelHills06 surroundings06
  buildNeighbors arcade07 home06 north09 hall07 shopRooms10 livingRoom upperRooms districtGround
  winterStreet08 evening08 laneways07 promenade08 infill10 shop09 tower09 bridge09 market06""".split())
DIRECTIONS={"Wall1E":"一楼东墙","Wall1N":"一楼北墙","Wall1S":"一楼南墙","Wall1W":"一楼西墙",
            "Wall2E":"二楼东墙","Wall2N":"二楼北墙","Wall2S":"二楼南墙","Wall2W":"二楼西墙"}


def source_group(layout,key,uid):
    row=layout.rows[layout.at[uid]]
    path=row["path"]
    layer=short_layer(path)
    v=layout.record(uid)
    grid=(math.floor(v[3]/12),math.floor(v[11]/12))
    tile=' %d,%d'%grid
    src,topic,event=layout.tags(uid)
    chain=layout.calls.get(uid,())
    by_name=dict(chain)
    branch=path.split('/')[1]
    if event:return ("手作小件",OBJECTS.get(topic,"陈设")+" %03d"%event,"event")
    if row["phase"]=='native':
        return ("原生网格",layer,"native")
    if src:
        stem,func,_=src.split("/")
        title=NAMES.get(stem,stem)
        desc={"_pipe":"落水管","_gable":"山墙","_stone":"石基","_neighbors":"邻宅","_shutters":"窗扇",
              "corbel":"牛腿","eave":"檐口","_revetment":"护岸","_bridge":"桥面","_rivet":"铆钉",
              "_north":"北街","_market":"集市","_window":"陈列窗","_knit_cushion":"座垫","_frame":"框架",
              "_swag":"挂彩"}.get(func,("饰件" if func=="build" else func.lstrip('_')[:12]))
        return (title,desc+tile,"source")
    if key.startswith("buildings_"):
        area=("街坊住宅 %02d"%by_name["house"] if 'house' in by_name else "邻里街景")
    elif key.startswith("background_"):
        area=next((NAMES[k] for k,_ in chain[1:] if k in NAMES), "雪镇远景")
    else:
        area=DIRECTIONS.get(branch,layer or layout.names[key])
    if branch in DIRECTIONS and not any(name in by_name for name in ('garland','pane','paneX','winterFlower','openDoor')):
        return ("墙面",DIRECTIONS[branch],"wall")
    candidate=next((q for q in chain if q[0] in WHOLE),None)
    if not candidate:
        candidate=next((q for q in reversed(chain) if q[0] in NAMES and q[0] not in LARGE),None)
    if not candidate:
        candidate=next((q for q in chain if not re.match(r'(?:w\d+_|stock\d+_|stock23|wares23|delicacies23|[a-zA-Z]+\d*B$)',q[0]) and q[0] not in LARGE),None)
    if candidate:
        name,num=candidate
        return (area,NAMES.get(name,name[:12])+" %03d"%num,"call")
    if chain:
        name,num=chain[-1]
        return (area,NAMES.get(name,name[:12])+(" %03d"%num)+tile,"region")
    return (area,("静态构件"+tile),"region")


def make_plan(layout,archive,partial=False):
    assert layout.digest==archive['layout']
    defs=archive["definitions"]
    layout.calls={int(k):tuple(tuple(defs[i]) for i in v) for k,v in archive['calls'].items()}
    modules={}
    from importlib import import_module
    for region in ('house','shops','exterior','market','street'):
        try:modules[region]=import_module("group_"+region)
        except ModuleNotFoundError:
            if not partial:raise
    result={"layout":layout.digest,"files":{},"regions":sorted(modules),"matched":len(layout.calls),
            "call_drift":archive["max_drift_m"]}
    totals=Counter()
    for key in sorted(layout.buckets):
        uids=set(layout.records(key))
        manual={}
        for role,module in modules.items():
            additions=module.plan(layout,key)
            if set(additions)-uids or set(additions)&set(manual):raise ValueError((role,key,"overlap"))
            manual.update(additions)
        events=defaultdict(list)
        for u in sorted(uids):
            assembly=layout.tags(u)[2]
            if assembly:events[assembly].append(u)
        for event,ids in events.items():
            labels=set(manual[u] for u in ids if u in manual)
            if len(labels)>1:raise ValueError((key,event,labels))
            if labels:
                value=labels.pop()
                for u in ids:manual[u]=value
        names=defaultdict(list)
        types=defaultdict(set)
        calls={}
        for uid in sorted(uids):
            if uid in manual:
                region,unit=manual[uid]
                kind="named"
            else:
                region,unit,kind=source_group(layout,key,uid)
            if not region or not unit or not isinstance(unit,str) or not isinstance(region,str):
                raise ValueError((uid,region,unit))
            names[region,unit].append(uid)
            types[region,unit].add(kind)
            totals[kind]+=1
            chain=layout.calls.get(uid)
            if chain:
                calls[uid]='/'.join(k+'#'+str(j) for k,j in chain)
        groups=[]
        for i,((region,name),ids) in enumerate(sorted(names.items())):
            groups.append([region,name,ids,sorted(types[region,name])])
        result["files"][key]={"groups":groups,"source":calls}
        print(key,len(uids),len(manual),len(groups))
    print("coverage",totals,"units",sum(len(f['groups'])for f in result['files'].values()))
    result["coverage"]=dict(totals)
    if sum(totals.values())!=layout.scenery_count+len(layout.src['standalone']):
        raise RuntimeError("incomplete mapping")
    return result


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument("snapshot",type=Path)
    p.add_argument("trace",type=Path)
    p.add_argument("out",type=Path)
    p.add_argument("--partial",action="store_true")
    opt=p.parse_args()
    res=make_plan(Layout(opt.snapshot),json.loads(opt.trace.read_text(encoding='utf8')),opt.partial)
    with opt.out.open("x",encoding="utf8") as out:
        json.dump(res,out,ensure_ascii=False,separators=(',',':'))
