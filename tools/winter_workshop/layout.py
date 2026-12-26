"""Index the live Christmas scenes by room, opaque layer and furniture group.

No Godot or Blender dependency. Internal IDs are stable only within one captured layout.
"""
import hashlib
import json
import math
import struct
import sys
from collections import Counter, defaultdict
from pathlib import Path

NATIVE_SHOPS = {i for i in range(6, 29) if i != 19}
PLACES = {
    "house_bottom": "主宅一楼", "house_top": "主宅二楼", "house_bits": "餐桌与随身小物",
    "house_linen": "被褥的五种状态", "facade": "主宅外墙与台阶",
    "garden": "后院", "arcade_floor": "电玩城一楼", "arcade_music": "电玩城二楼",
    "arcade_shell": "电玩城外墙与楼梯", "street_shops": "街边店面",
    "signals": "交通灯与路口", "travel": "车辆与有轨电车", "square": "广场与摊位",
    "dining": "用餐小景", "streetscape": "路面及庭院", "background": "河岸及远景",
    "buildings": "街坊建筑", "evening": "黄昏街市", "alley": "巷道",
    "north": "北街", "market": "市集", "arcade_other": "街边设施",
}
TITLES = {
    "Pendants": "吊灯", "Front": "门廊墙", "West": "西墙", "East": "东墙", "Back": "后墙",
    "Shop":"店内", "Seal":"门窗封边", "Ceiling": "天花", "Lounge":"起居室", "Upper":"楼上",
    "Served":"上菜后", "Table":"空餐桌", "Train":"轨道玩具", "Tableware":"餐具与包",
    "Work":"柜台活动件", "House":"屋外", "Garden":"庭院", "Hotpot":"火锅", "Tea":"茶具",
    "Pot":"汤锅", "Berry":"浆果", "Strawberry":"草莓", "Hall":"游戏厅", "Music":"唱片廊",
    "Quilts":"各自盖被", "Folded":"叠被", "Together":"并排被褥","Bundle":"合拢被褥","Sleeping":"睡眠",
    "Room":"房间","Roof":"屋顶","Shell":"外壳","Stairs":"楼梯","HallLid":"一楼顶板",
    "LowerFront":"下层玻璃","UpperFront":"上层玻璃","MusicLid":"二楼顶板",
    "Neighbors":"邻里立面","Horizon":"河岸及远景","Ground":"地面","Laneways":"巷道",
    "North":"北街","Market":"市场","Evening":"夜街","Square":"广场",
    **{f"Wall{level}{key}": f"{level}楼{direction}墙" for level in [1,2] for key,direction in zip("NSEW","北南东西")},
}
OBJECTS = dict(tin="茶叶罐", jar="储物瓶", mug="热饮杯", books="书本", folded="叠布", slabs="托盘",
    sack="束口袋", parcel="礼物盒", loaf="面包", pot_plant="盆栽", kettle="茶壶", lantern="提灯",
    crate="板条箱", plaque="装饰牌", clock_face="挂钟", shelf_unit="搁板", peg_rail="挂钩排",
    peg_cloth="挂布", peg_tool="挂具", m_track="铁轨", m_loco="小火车", m_wagon="车厢",
    camera_box="相机", m_castle="玩具城堡", sill_prop="窗台陈设", art_frame="挂画", rod_ring="挂环",
    wainscot_z="护墙板", note_stroke="音符")
BASE_GROUP = {
    "House":"facade","Garden":"garden","Hall":"arcade_floor","Music":"arcade_music",
    **dict.fromkeys(["HallLid","MusicLid","Roof","Shell","Stairs","LowerFront","UpperFront"],"arcade_shell"),
    "Bell":"signals","Ground":"streetscape","Horizon":"background","Neighbors":"buildings","Evening":"evening",
    "Laneways":"alley","North":"north","Market":"market","Square":"square",
    "Rest":"dining","StreetSupper":"dining","Shop":"street_shops",
}
TILED = {"background","buildings"}


def classify(path):
    root, branch, *nodes = path.split("/")
    if root == "Rooms":
        if branch in ("Tableware","Table","Served"):
            return "house_bits"
        if branch in ("Folded","Together","Bundle","Quilts","Sleeping"):
            return "house_linen"
        if branch in ("Lounge",) or branch.startswith("Wall1"):
            return "house_bottom"
        return "house_top"
    if branch.startswith("Friend") or "Clerk" in nodes or "Dining" in nodes:
        return "actors"
    if branch == "Shops":
        return "shop_%02d" % int(nodes[0][4:])
    if branch.startswith("Store"):
        return "street_shops"
    if branch.startswith(("Tram","Car")):
        return "travel"
    if branch.startswith("LampNorth") or branch in ("Stop","Cross","Amber","Go"):
        return "signals"
    return BASE_GROUP.get(branch, "arcade_other")


def short_layer(path):
    parts = path.split("/")
    subs = parts[3:-1] if parts[1] == "Shops" else parts[1:-1]
    return " · ".join(TITLES.get(k,k) for k in subs if not (k.startswith("C") and k[1:2] in "0123456789-"))


def write_json(p, data):
    p = Path(p)
    with p.open("x",encoding="utf8",newline="\n") as out:
        json.dump(data,out,ensure_ascii=False,indent=2,allow_nan=False)
        out.write("\n")


class Layout:
    def __init__(self, folder):
        p = Path(folder)
        raw = (p/"layout.json").read_bytes()
        self.digest = hashlib.sha256(raw).hexdigest()
        self.src = doc = json.loads(raw)
        self.bank = (p/"layout.bin").read_bytes()
        if doc["schema"] != 1 or doc["errors"] or hashlib.sha256(self.bank).hexdigest() != doc["sha256"]:
            raise ValueError("source layout failed integrity check")
        self.rows = []
        self.by_layer = defaultdict(list)
        self.buckets = defaultdict(list)
        self.names = {}
        self.start = {}
        self.actor_parts = 0
        self.actor_batches = 0
        self.actor_paths = []
        self.at = []
        self.kinds = {}
        self.indices = {}
        offset = 0
        for i,r in enumerate(doc["rows"]):
            if not (r["count"] > 0 and r["stride"] == 16 and r["custom"] and not r["colors"]):
                raise ValueError("unknown buffer "+r["path"])
            self.start[i]=offset
            self.rows.append(r)
            path=r["path"]
            if path in self.indices:
                raise ValueError("duplicate node "+path)
            self.indices[path]=i
            node=path.rsplit("/",1)[-1]
            sid=r["shape"]
            if node.startswith("Joinery"):
                self.kinds[sid]="J"+node.split("_")[0].removeprefix("Joinery")
            elif node.startswith("Batch"):
                self.kinds[sid]=node.removeprefix("Batch")
            self.by_layer[path.split("/")[1]].append(i)
            self.at.extend([i]*r["count"])
            offset += r["count"]
            if classify(path)=="actors":
                self.actor_batches += 1
                self.actor_parts += r["count"]
                self.actor_paths.append(path)
        if offset!=doc["count"]:
            raise ValueError("record count")
        self.scenery_count=offset-self.actor_parts
        for i,extra in enumerate(doc["standalone"]):
            if len(extra)!=4 or extra[1]!="mesh":
                raise ValueError(f"unknown standalone {extra!r}")
            path,_,shape,mat=extra
            self.kinds[shape]="Stones" if path.endswith("/Stones") else "Linen"
            self.start[len(self.rows)]=offset
            self.at.append(len(self.rows))
            self.rows.append({"path":path,"shape":shape,"transform":mat,"count":1,"phase":"native"})
            offset+=1
        for i,r in enumerate(self.rows):
            k=classify(r["path"])
            if k=="actors":
                continue
            if k.startswith("shop_"):
                room=int(k[-2:])
                assert room in NATIVE_SHOPS
                label=doc["rooms"][room-6]
            else:
                label=PLACES[k]
            if k in TILED:
                first=self.record(self.start[i])
                ix,iz=math.floor(first[3]/80), math.floor(first[11]/80)
                k+=f"_{ix:+03d}_{iz:+03d}".replace("+","p").replace("-","m")
                label+=f" {ix:+d} / {iz:+d}"
            self.names[k]=label
            self.buckets[k].append(i)
        if not all(f"shop_{id:02d}" in self.buckets for id in NATIVE_SHOPS):
            raise ValueError("missing store")

    def record(self, uid):
        i=self.at[uid]
        r=self.rows[i]
        if r["phase"]=="native":
            return (1,0,0,0,0,1,0,0,0,0,1,0,.75,.53,.42,0)
        return struct.unpack_from("<16f",self.bank,r["buf"][0]+(uid-self.start[i])*64)

    def tags(self, uid):
        i=self.at[uid]
        r=self.rows[i]
        if "trace" not in r:
            return "","",0
        k,j=struct.unpack_from("<2i",self.bank,r["trace"][0]+(uid-self.start[i])*8)
        src=self.src["labels"][k]
        return src,(self.src["events"][j-1][0].split("/")[-1] if j else ""),j

    def records(self, key):
        for i in self.buckets[key]:
            for uid in range(self.start[i],self.start[i]+self.rows[i]["count"]):
                yield uid

    def inventory(self):
        ids=Counter()
        out={}
        for key,indices in sorted(self.buckets.items()):
            count=sum(self.rows[i]["count"] for i in indices)
            ids[key]=count
            out[key]={"title":self.names[key],"parts":count,"batches":len(indices)}
        if sum(ids.values())!=self.scenery_count+len(self.src["standalone"]):
            raise ValueError("partition mismatch")
        return {"layout":self.digest, "instances":self.src["count"],"scenery":self.scenery_count,
                "actor_instances":self.actor_parts,"actor_batches":self.actor_batches,
                "native_meshes":len(self.src["standalone"]), "files":out,
                "sources":self.src["sources"],
                "events":dict(Counter(e[0].split("/")[-1] for e in self.src["events"]))}


if __name__=="__main__":
    layout=Layout(sys.argv[1])
    result=layout.inventory()
    write_json(sys.argv[2],result)
    print("LAYOUT",result["layout"],len(layout.buckets),layout.scenery_count,layout.actor_parts)
    print("LARGEST",sorted(((e["parts"],k) for k,e in result["files"].items()),reverse=True)[:8])
