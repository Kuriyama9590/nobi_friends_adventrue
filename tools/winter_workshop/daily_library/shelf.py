"""把现成的 Blender 集合登记到可携带的资产架。原件、网格和材质均只读。"""
import json
import shutil
import sys
import uuid
from pathlib import Path

import bpy
from mathutils import Vector

FOLDERS = {"craft": "室内/手工", "front_yard": "前院/雪人", "furniture": "室内/起居",
           "garden": "后院/种植", "market": "北口/集市", "outing": "河边/出游",
           "park": "河边/公园", "river_terrain": "河边/地形", "snow_spruce": "街景/树木",
           "winter_grove": "街景/树木", "tea_foundation": "街景/花坛",
           "hearth_globe": "室内/雪景球", "tableware": "室内/厨房", "fair_food": "北口/夜市",
           "handgifts": "室内/圣诞礼物", "notions": "室内/故事小物",
           "home_props": "室内/家与游戏厅", "tailor": "街景/裁缝铺",
           "sleigh_props": "室内/平安夜", "eve_props": "室内/平安夜",
           "room_details": "室内/冬日摆件", "street_parts": "街景/街坊构件",
           "wardrobe": "街景/街坊衣帽", "terrace_lunch": "街景/露台午餐"}
NAMES = {"FamilyCraftShelf": "手工作品展架", "Stall": "周末小摊", "WholeCake": "整只蛋糕",
         "Strawberry": "草莓", "Meal": "料理", "Craft": "手作", "Carrot": "胡萝卜",
         "CakeSlice": "蛋糕切片", "Tray": "小托盘", "Tea": "茶具", "FamilyPicnic": "家庭野餐垫",
         "RodAndFloat": "鱼竿与浮漂", "Bowls": "餐碗", "park": "河滨公园设施", "RiverTerrain": "西岸草坡与河床"}
SPRUCE = {"snowy-spruce": "挂雪云杉", "snowy-pine": "雪冠松", "young-spruce": "幼云杉",
          "pruned-garden-pine": "庭松", "rowan": "花楸"}
CATEGORIES = uuid.UUID("a37d9d83-d8cd-4d99-a823-64a715734cb0")
WOOD = {"ShelfWood": "946144", "EdgeWood": "6a4232", "SupportWood": "714a36"}
GROVE = {"branches": "734938", "trunk": "694430", "snow": "eaf5ff", "support": "b89569",
         "needles": "356954"}


def object_tint(obj, stem):
    # 工作台渲染无法运行 Godot 着色器。只给预览副本填入源文件中的物体色。
    if stem == "wardrobe":
        return tuple(obj.color)
    role = obj.get("winter_role", "")
    if role == "town":
        rgb = obj.get("winter_data", obj.color)[:3]
    else:
        if role.startswith("ink_"):
            ink = role[4:10]
        elif stem == "hearth_globe":
            ink = "ffd255" if "Trail" in obj.name else "f3fbff"
        elif stem in ("tableware", "fair_food", "handgifts", "notions", "home_props", "eve_props", "room_details", "street_parts"):
            ink = obj.active_material.get("preview_srgb", "f5e2c3")
        elif stem in ("winter_grove", "snow_spruce"):
            ink = GROVE.get(obj.get("part"), "789671")
        elif role in WOOD:
            ink = WOOD[role]
        elif role.startswith("Paper"):
            ink = "fff4da"
        elif role == "shadow":
            ink = "636880"
        elif stem == "tea_foundation":
            ink = obj.active_material.name.split(" · ")[1] if obj.active_material else "988279"
        elif stem == "river_terrain" and obj.active_material:
            ink = ""
            rgb = obj.active_material.get("town_custom", obj.active_material.diffuse_color)[:3]
        else:
            ink = "edf6ff"
        if ink:
            rgb = [v / 255. for v in bytes.fromhex(ink)]
    return tuple(pow(max(0.,min(1.,v)),1.72) for v in rgb) + (1.,)


def describe(stem, source):
    name = source.name
    section = FOLDERS[stem]
    title = NAMES.get(name, name)
    tags = [stem, name]
    if stem == "wardrobe":
        uid, family, kind = name.split(" · ")
        section += "/" + family
        tags = ["wardrobe", family, kind, uid, "衣帽", "试衣参考"]
    elif stem in {"winter_grove", "snow_spruce"}:
        species = source.get("species", "snowy-spruce")
        detail = int(source["detail"])
        grade = ["近景", "远景"][detail]
        title = SPRUCE[species] + " · " + grade
        section += "/" + grade
        tags += [species, "tevy", "CC0", f"LOD{detail}"]
    elif stem == "garden":
        parts = name.split("_")
        if len(parts) == 3:
            crop, number, water = parts
            stage = ["待养护", "养枝", "发芽", "开花", "收获"] if crop in {"茶花圃","苹果树"} else ["空箱","播种","发芽","开花","收获"]
            state = {"wet": "已浇水", "dry": "干土"}[water]
            title = f"{crop} · {number} {stage[int(number)]} · {state}"
            section += "/" + crop
            tags += [crop, state]
        elif name.startswith("道具_"):
            section = "后院/小道具"
            title = name[3:]
        else:
            section = "后院/暖箱"
    elif stem == "market" and name != "Stall":
        title = "摊位 · " + title
    elif stem == "front_yard" and name in ("飞雪", "雪球落影"):
        section = "前院/演出"
    elif stem == "hearth_globe":
        tags += ["壁炉", "圣诞早晨"]
        if name in ("星星尾迹", "扬雪"):
            section += "/飘雪和星光"
    elif stem == "tableware":
        section += "/杯碗" if " 的" in name else ("/随身餐具" if name.startswith("随身") else "/厨房用具")
        tags += ["合餐", "厨房", "做饭"]
    elif stem == "street_parts":
        if name.startswith("桥头"):
            section += "/桥头雪灯"
            tags += ["挂灯", "小桥", "灯笼"]
        elif "栗子" in name:
            section += "/栗香记"
        elif name.startswith(("屋檐", "半圆")):
            section += "/瓦和屋檐"
        else:
            section += "/通用"
        tags += ["街景", "原件"]
    elif stem == "room_details":
        if name.startswith("纪念挂件"):
            section += "/纪念挂件"
        elif name.endswith("车厢") or name == "木火车头":
            section += "/木火车"
        elif name.endswith("帘"):
            section += "/窗帘"
        else:
            section += "/客厅"
        tags += ["家居", "摆件"]
    elif stem == "eve_props":
        if name in ("客厅围巾夜", "沙发读绘本", "点心台烛光", "合影窗外灯", "零点床边灯"):
            section += "/客厅布景"
        elif name.startswith("合影"):
            section += "/合影"
        elif name.startswith("小熊绘本"):
            section += "/绘本"
        elif "星星饼" in name or name == "最后一小口":
            section += "/点心"
        else:
            section += "/围巾和枕头"
        tags += ["平安夜", "回忆"]
    elif stem == "sleigh_props":
        if name in ("窗台红礼盒", "雪屋八音盒", "清晨的窗台", "针织圆垫和炉雪", "深夜窗边"):
            section += "/屋内"
        elif name in ("雪橇与驾车人", "前侧拉车伙伴", "后侧拉车伙伴", "皮缰一节"):
            section += "/雪橇"
        else:
            section += "/屋顶"
        tags += ["雪橇", "平安夜"]
    elif stem == "tailor":
        if name in ("卧室试衣角", "五人通铺床架","家中试衣背景"):
            section += "/卧室"
        elif name in ("口袋裁缝铺门面","门窗街景"):
            section += "/门面"
        else:
            section += "/试衣"
        tags += ["口袋裁缝铺", "衣橱"]
    elif stem == "home_props":
        if name in ("分床床头架", "客厅矮柜", "游戏室展示板", "拼床陈列钉", "树上的三色灯"):
            section += "/屋内陈列"
        elif name in ("雪花纪念灯", "双鼓小槌", "冰球踏台", "冰球短柄", "半张饼干车票"):
            section += "/双人游戏"
        else:
            section += "/日常动作"
        tags += ["小家", "游戏厅"]
    elif stem == "notions":
        if name in ("针线盒红剪刀", "金眼银针", "红线轴", "蓝线轴", "粉色绒布", "蓝蜡笔", "一段红绣线", "一段蓝绣线", "合拢的绿折页"):
            section += "/针线盒"
        elif "鼓边" in name or "水珠" in name or name in ("扶着便签的小爪子", "提绳的压痕", "拍照闪光", "丸子签", "嘴角的糖渍") or "袖口" in name:
            section += "/街坊"
        else:
            section += "/家里"
        tags += ["平安夜", "小物件"]
    elif stem == "handgifts":
        if name.startswith(("相册", "挂绳", "相片")) or "相纸" in name or name == "手风琴相册":
            section += "/相册"
            tags += ["照片", "折页"]
        elif name in ("手工布包", "红线提手套", "蓝线提手套", "胡萝卜手套", "小熊夹", "红莓绣花手帕",
                      "圆头剪刀", "黄铜头铅笔", "积雪长椅"):
            section += "/手作"
        elif any(term in name for term in ("早餐", "吐司", "餐刀", "餐垫", "坐垫", "零钱", "木筷", "细面")):
            section += "/餐桌"
        else:
            section += "/拆礼物"
        tags += ["圣诞早晨", "小物件"]
    elif stem == "fair_food":
        if name in ("红豆鲷鱼烧", "六颗章鱼小丸子", "苹果糖", "糖果签", "烤蜜薯和纸袋"):
            section += "/小吃"
        elif name in ("玻璃瓶鲜奶", "纸盒牛奶", "帆布采购袋"):
            section += "/采购"
        else:
            section += "/随身物件"
        tags += ["手持", "街坊"]
    return title, "雪灯街坊/" + section, tags


def load_roots(file):
    with bpy.data.libraries.load(str(file), link=True) as (available, links):
        links.collections = sorted(available.collections)
    children = {part for col in links.collections for part in col.children}
    return [c for c in links.collections if c not in children]


def add_catalog(names, category):
    fields = category.split("/")
    for depth in range(1,len(fields)+1):
        key = "/".join(fields[:depth])
        names[key] = str(uuid.uuid5(CATEGORIES, key))
    return names[category]


def camera_setup():
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.render.resolution_percentage = 100
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.film_transparent = True
    scene.render.threads_mode = 'FIXED'
    scene.render.threads = 3
    scene.display.render_aa = '8'
    scene.view_settings.view_transform = 'Standard'
    shading = scene.display.shading
    shading.light = 'STUDIO'
    shading.color_type = 'VERTEX'
    shading.show_specular_highlight = False
    shading.show_object_outline = False
    shading.show_shadows = True
    shading.show_cavity = True
    shading.cavity_type = 'WORLD'
    camera_data = bpy.data.cameras.new("仅用于资产缩略图")
    camera_data.type = 'ORTHO'
    camera = bpy.data.objects.new(camera_data.name,camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    return scene


def render_preview(scene, tree):
    if not tree:
        scene.render.engine = 'BLENDER_WORKBENCH'
        bpy.ops.render.render(write_still=True)
        return
    # 树冠的外轮廓来自原件中打包的透明叶片，预览沿用材质和贴图。
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 16
    scene.cycles.max_bounces = 1
    scene.cycles.transparent_max_bounces = 24
    scene.cycles.use_denoising = False
    scene.view_settings.exposure = .53 if tree.startswith("snowy-") else 1.47
    original = scene.world
    sky = bpy.data.worlds.new("缩略图环境光")
    sky.color = (.9,.97,1.1)
    sun = bpy.data.lights.new("缩略图斜阳", 'SUN')
    sun.energy = 2.8
    sun.color = (1.,.95,.87)
    sun.angle = .39
    key = bpy.data.objects.new(sun.name, sun)
    key.rotation_euler = Vector((.48,.55,-1.)).to_track_quat('-Z','Y').to_euler()
    scene.collection.objects.link(key)
    scene.world = sky
    try:
        bpy.ops.render.render(write_still=True)
    finally:
        scene.world = original
        bpy.data.objects.remove(key,do_unlink=True)
        bpy.data.lights.remove(sun)
        bpy.data.worlds.remove(sky)


def preview(scene, source, file, stem):
    # 临时相机只看原件。实例沿用链接网格，预览对象不保存在资产架内。
    scene.collection.children.link(source)
    bpy.context.view_layer.update()
    eve_colors = stem == "eve_props" and any(ob.get("winter_role") in {"Solid","Icing"} for ob in source.all_objects)
    vertex_paint = (eve_colors or stem in {"front_yard","garden","hearth_globe","tailor","sleigh_props","room_details","terrace_lunch"} or source.name in ("玻璃瓶鲜奶", "红莓绣花手帕")) and any(
        ob.type == 'MESH' and ob.data.color_attributes.active_color for ob in source.all_objects)
    scene.display.shading.color_type = 'VERTEX' if vertex_paint else 'OBJECT'
    scene.view_settings.exposure = .65 if vertex_paint else (2.1 if stem == 'craft' else 1.08)
    display = []
    bounds = []
    def visit(col, first=False):
        if not first and col.hide_render:
            return
        for obj in col.objects:
            if obj.type != 'MESH' or obj.hide_render:
                continue
            world = obj.matrix_world.copy()
            proxy = obj.copy()
            proxy.parent = None
            proxy.matrix_world = world
            if not vertex_paint:
                proxy.color = object_tint(obj,stem)
            scene.collection.objects.link(proxy)
            display.append(proxy)
            bounds.extend(world @ Vector(v) for v in obj.bound_box)
        for group in col.children:
            visit(group)
    visit(source,True)
    scene.collection.children.unlink(source)
    if not bounds:
        raise ValueError("集合内没有可预览的原件 " + source.name)
    camera = scene.camera
    direction = Vector((.52,-1.,.48))
    if stem in {"river_terrain", "market", "outing", "park"} or "垫" in source.name or "地毯" in source.name:
        direction = Vector((.32,-1.,1.25))
    if stem == "wardrobe":
        direction = Vector((.28,-1.,.16))
    if stem == "front_yard":
        direction = Vector((-.25,-1.,.20))
    if stem == "hearth_globe":
        direction = Vector((.97,-.43,.42)) if source.name == "飞行雪橇" else Vector((.53,-1.,.49))
    if stem == "terrace_lunch":
        direction = Vector((.27,-1.,1.25))
    if stem == "tableware":
        direction = Vector((.42,-1.,.92))
    if stem == "fair_food":
        direction = Vector((.32,-1.,1.04)) if source.name == "六颗章鱼小丸子" else Vector((.25,-1.,.18))
    if stem == "street_parts":
        flat = source.name in ("半圆筒瓦", "客厅顶面", "温泉水面原片","黑胶圆盘")
        direction = Vector((.48,-1.,2.2)) if flat else Vector((.38,-1.,.36))
    if stem == "room_details":
        direction = Vector((-.76,-1.,.47)) if source.name.endswith("车厢") or source.name == "木火车头" else Vector((.22,-1.,.19))
        if source.name in ("冬青茶壶", "热可可与棉花糖"):
            direction = Vector((.31,-1.,1.))
    if stem == "eve_props":
        flat = source.name.startswith("小熊绘本") or source.name in ("合影坐垫投影", "合影绗缝地毯", "睡前小红书", "床前绿拖鞋")
        direction = Vector((.32,-1.,2.3)) if flat else Vector((.32,-1.,.45))
    if stem == "sleigh_props":
        direction = Vector((.47,-1.,.31))
        if source.name in ("针织圆垫和炉雪", "屋顶和烟囱", "雪橇滑痕", "屋顶蹄印", "伙伴的软影", "雪橇的软影", "清晨的窗台"):
            direction = Vector((.34,-1.,1.52))
    if stem == "tailor":
        direction = Vector((.47,-1.,.86)) if source.name in ("裁缝铺室内","五人通铺床架") else Vector((.37,-1.,.28))
        if source.name == "卧室试衣角":
            direction = Vector((-1.,-.47,.38))
        if source.name == "试衣台脚下软影":
            direction = Vector((.25,-1.,1.5))
    if stem == "home_props":
        flat = source.name in ("温泉水面", "脚下软影", "脚下光圈", "餐桌旁的碎屑")
        direction = Vector((.28,-1.,1.65)) if flat else Vector((.35,-1.,.32))
    if stem == "notions":
        flat = source.name in ("针线盒红剪刀", "金眼银针", "粉色绒布", "蓝蜡笔", "晚饭茶匙", "晚餐小松枝")
        direction = Vector((.35,-1.,1.95)) if flat else Vector((.34,-1.,.42))
    if stem == "handgifts":
        flat = source.name.startswith(("餐垫", "早餐托盘", "果酱餐刀", "吐司焦斑", "午饭零钱", "圆头剪刀", "床尾被角"))
        direction = Vector((.28,-1.,2.2)) if flat else Vector((.34,-1.,.48))
    if stem == "craft":
        direction = Vector((-.36,1.,.29))
    if stem in ("snow_spruce","winter_grove"):
        direction = Vector((.42,-1.,.17))
    direction.normalize()
    rot = (-direction).to_track_quat('-Z','Y')
    points = [rot.inverted() @ p for p in bounds]
    lo = Vector([min(p[i] for p in points) for i in range(3)])
    hi = Vector([max(p[i] for p in points) for i in range(3)])
    mid = rot @ ((lo+hi)*.5)
    span = max(hi.x-lo.x, hi.y-lo.y, .001)
    camera.data.ortho_scale = span * 1.12
    camera.data.clip_start = .0005
    camera.data.clip_end = max(10.,8. * (hi-lo).length)
    camera.location = mid + direction * (2. * (hi - lo).length + .2)
    camera.rotation_euler = rot.to_euler()
    scene.render.filepath = str(file)
    tree = source.get("species","snowy-spruce") if stem in ("snow_spruce","winter_grove") else ""
    render_preview(scene,tree)
    for proxy in display:
        bpy.data.objects.remove(proxy, do_unlink=True)


def build(root, out, portraits):
    out.mkdir(parents=True,exist_ok=False)
    previews = out / "preview"
    previews.mkdir()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = camera_setup()
    entries, catalog = [], {}
    for stem in FOLDERS:
        name = stem + ".blend"
        sources = load_roots(root / name)
        if stem == "wardrobe":
            registered = {source["winter_model"] for source in sources}
            if registered != {item.stem for item in portraits.glob("Look*.png")}:
                raise ValueError("街坊的穿戴缩略图与 Blender 衣帽名册不对应")
        for source in sources:
            title, section, tags = describe(stem, source)
            number = len(entries) + 1
            thumbnail = previews / f"{number:03}.png"
            if stem == "wardrobe":
                shutil.copyfile(portraits / (source["winter_model"] + ".png"), thumbnail)
            else:
                preview(scene, source, thumbnail, stem)
            asset = bpy.data.collections.new(title)
            asset.children.link(source)
            asset.instance_offset = source.instance_offset
            asset.asset_mark()
            asset.asset_data.catalog_id = add_catalog(catalog,section)
            asset.asset_data.description = f"{section} · {name} · {source.name}"
            asset.asset_data.author = "tevy" if stem in ("snow_spruce","winter_grove") else "雪灯街坊"
            for tag in dict.fromkeys(tags + section.split("/")[1:]):
                asset.asset_data.tags.new(tag)
            with bpy.context.temp_override(id=asset):
                bpy.ops.ed.lib_id_load_custom_preview(filepath=str(thumbnail))
            entries.append(dict(title=title,category=section,source=name,collection=source.name,
                                thumbnail=thumbnail.name, tags=tags))
            print(number, title, flush=True)
    camera = scene.camera
    data = camera.data
    scene.camera = None
    bpy.data.objects.remove(camera,do_unlink=True)
    bpy.data.cameras.remove(data)
    scene.name = "从资产浏览器选择 · 优先链接复用"
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.length_unit = 'METERS'
    # 浏览器仅登记 library/shelf，避免把原件上的工作集合和成品条目各列一遍。
    for library in bpy.data.libraries:
        library.filepath = "//../" + Path(library.filepath).name
    bpy.ops.wm.save_as_mainfile(filepath=str(out / "daily_shelf.blend"),relative_remap=False,compress=True)
    rows = ["# Blender Asset Catalog Definition","VERSION 1"]
    for key in sorted(catalog):
        rows.append(f"{catalog[key]}:{key}:{key.replace('/','-')}")
    (out / "blender_assets.cats.txt").write_text("\n".join(rows)+"\n",encoding="utf8")
    (out / "shelf.json").write_text(json.dumps(entries,ensure_ascii=False,indent=2),encoding="utf8")
    print("SHELF",len(entries),len(catalog),flush=True)


if __name__ == "__main__":
    import traceback
    base, target, portraits = sys.argv[sys.argv.index("--")+1:]
    with (Path(target).parent / "shelf.log").open("x",encoding="utf8") as log:
        from contextlib import redirect_stdout
        with redirect_stdout(log):
            try:
                build(Path(base).resolve(),Path(target).resolve(),Path(portraits).resolve())
            except Exception:
                traceback.print_exc(file=log)
                raise
