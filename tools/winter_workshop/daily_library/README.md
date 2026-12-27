# 日常模型库

仅迁移现有网格。工作目录用各自的 .asset-local/agent-任务名，绝对路径，输出使用新文件。当前接口为 v1。已有模型在游戏里的加载只需预加载库资源与 winter_library.gd。

## 按名称导出

先到[日常模型库](../../../artwork/winter/library/README.md)找能沿用的集合。用 Blender 5.2 保存原件的工作副本，保留文件名。在仓库根目录运行[回导脚本](../build_daily.py)。例如刚改好树枝手和雪景球，只需要相应的两份文件。

```powershell
python -B -X utf8 tools/winter_workshop/build_daily.py front_yard hearth_globe --library .asset-local/我的冬日原件
```

省略 `--library` 时会读取 `artwork/winter/library`。一次重导全部 18 份普通原件、街坊衣帽和露台午餐时，把文件名换成 `--all`。用 `--godot` 与 `--blender` 可以指定程序路径。工具调用下方的 Blender 导出和 Godot 打包两步，不打开游戏，原来的母版和游戏资源保持原样。

每次单独建一个 `.asset-local/winter-daily-*` 目录。也可以用 `--work-root` 指定放置新目录的位置。

重复回导时，`pack.gd` 按原件顺序给网格、批次、分组和最外层资源设置固定编号。相同原件在同一工具链中重复回导，先比较两次候选 `.res` 的 SHA256。若有差异，先核对 Blender 导出的 `layout.json`、`layout.bin`，再核对 Godot 打包环境。旧成品在固定编号前导出，首轮比对还要看实际网格、挂点、材质和实例缓冲。不要仅为编号重写旧的游戏资源。

| 交付物 | 怎么用 |
| --- | --- |
| `library/*.res` | 全部选中的文件完成才出现。只在隔离副本里替换对应的同名资源，复查实际场景后再交回 |
| `library/terrace_lunch.scn` | 四盘露台午餐装成一个独立场景，游戏副本中放到 `snow_street`，无需带中间文件 `plates.res` |
| `manifest.json` | 各原件及其候选资源的 SHA-256、顶层集合名和网格数。便于确认交给下一台机器的是哪一版 |
| 原件名下的 `blender.log`、`pack.log` 和 `engine.log` | 某一步中断时从这里查找原因。`pending` 中可能只有部分产物 |

从 `garden` 到 `street_parts` 都可以这样导出。[河岸地形](../../../artwork/winter/library/river_terrain.md)、[树木和花坛](../../../artwork/winter/library/README.md#一次导出林木与石基)以及[静态街区](../README.md)仍各走原来的导出步骤。只改现成原件时，无需重做下面的提取。

导出 `street_parts` 时，[衣帽关联脚本](../link_wardrobe.gd)还会在隔离工程里读取现有的 `art/creatures/winter_looks.res` 和刚回导的街坊构件。它只替换有对应编号的方木、大小圆珠、锥头与圆柱，保留每件衣帽的原挂点和色彩。检查清单中这一项的 `wardrobe_sha256`，验收时连同 `wardrobe/winter_looks.res` 和 `library/street_parts.res` 一起核对。前者放在 `game/art/creatures`，后者放在 `game/snow_street/library`。街坊换班直接使用缓存的同一份批次。

## 露台午餐

[露台的四道菜](../../../artwork/winter/library/README.md#露台午餐)用同一份 Blender 原件维护。工作台上分开放的四组使用 Blender 集合偏移量作实例原点。保留集合上的 `winter_use_offset` 标记和根节点位置，在编辑模式处理菜和餐具本身。

```powershell
python -B -X utf8 tools/winter_workshop/build_daily.py terrace_lunch
```

[装配工具](../../pack_snow_lunch.gd)按角色端菜时使用的节点名组装。回导会核对原点、碗底、可收起的面汤、顶点色及材质用途。换入隔离副本后要单独复查开饭、递到手边、空碗放回和离席。

仅迁移旧成品时使用 [capture_lunch.gd](capture_lunch.gd)，参数依次为原场景、[读取工具](capture.gd)的绝对路径和未使用的新目录。然后用 [terrace_lunch.py](terrace_lunch.py) 在后台把所得目录存为新 `.blend`。不需要旧版造型脚本。

## 街坊衣帽

只改一顶帽子或一条围巾，先另存 [wardrobe.blend](../../../artwork/winter/library/wardrobe.blend)。打开原件后在大纲视图按号码、居民、摊主、店员或关节找人。三组分别有 29、11、22 套，编号 53 空着，栗香记内外沿用同一位街坊。

1. 选中人物集合，在局部视图里核对。锁定的身体只作试衣参考。头、袖子和手爪等空物体是绑定位置，请保留父级和编号。
2. 在物体模式移动、旋转或缩放衣帽零件。在「物体属性 → 视图显示 → 颜色」换色，保持不透明。原有的 56 件镜像零件按左右手装好。编辑时保留原来的方向。不要对挂点应用变换或给共用网格加修改器。
3. 若改动的是整条街共用的形状，在 `street_parts.blend` 改对应构件。衣帽用的是这些构件的参考副本。改共用构件后用两份原件一起回导，在游戏副本中检查实际轮廓。
4. 关闭正在保存的工作副本，保留原件名。在仓库根目录执行对应的命令。下例第一行只换衣帽，第二行连同街坊构件一起导出。

```powershell
python -B -X utf8 tools/winter_workshop/build_daily.py wardrobe --library .asset-local/我的冬日原件
python -B -X utf8 tools/winter_workshop/build_daily.py street_parts wardrobe --library .asset-local/我的冬日原件
```

[衣帽回导](wardrobe.py)按人物编号、原关节、批次和件号对齐 994 组的 3,084 件零件。未编辑的变换沿用原单精度记录，配色只存前三个分量。最后一个分量控制原有着色效果。共用网格、关节、件数或左右方向不符时停止导出。

在输出目录的 `manifest.json` 核对 `wardrobe` 一项。只把 `wardrobe/winter_looks.res` 放入验证副本的 `art/creatures/`，一同导出街坊构件时还要带上同批的 `library/street_parts.res`。核对进街、转头、走动、橱窗和交接班。人物身上的旧组件、营业排班和室内外共用的衣服要分别复查。

[转存入口](capture_wardrobe.gd)用于保留旧资料。[0.5 工艺](../../../game/snow_street/wardrobe_reference.gd)只供离线对照，不能用来重建已经调整过的日常衣帽。

## 1. 提取已有模型

在自己的只读提取脚本中加载 tools/winter_workshop/daily_library/capture.gd，调用静态方法。模型名是非空字符串，值是已存在的 Node3D 根。以根节点的局部坐标为准，根的外层摆位不入库。子节点名字、局部变换、显隐和空挂点保留。不要运行老建模脚本来补几何。

~~~gdscript
var Capture = load("E:/projects/nobi_friends_adventrue/tools/winter_workshop/daily_library/capture.gd")
var error: String = Capture.write({"chair": existing_chair, "lamp": existing_lamp}, work_dir + "/source", {surface: "town"})
~~~

返回空字符串表示成功。第三个参数是原 Material 对象到材质名的字典。没有材质时默认使用 base。若需要分开绑定同一模型中的多个材质，逐一传入并在运行时按同名绑定。工具只保存几何、材质名和原实例数据，材质资源由运行时提供。使用 town 名时识别街景着色器的圆角编码。输出 source/layout.json 与 layout.bin。

若 Dummy 无法读回实例缓冲，可以传第四个参数 `{原MultiMesh: 原始PackedFloat32Array}`，仅使用已有快照中的完整缓冲。每行依次为三行 3×4 变换、可选 RGBA、可选自定义 RGBA。自定义 A 保留原材质号和小数部分。不可读或长度不符时返回错误。支持静态三角网格和正行列式的局部变换。输入需有法线。骨骼、变形键、额外顶点通道及非三角面源数据不支持。切线、动画、碰撞、脚本、纹理和节点自定义元数据不入库。

## 2. 进入 Blender 和回导

在后台 Blender 5.2 运行以下两个命令。引号内替换成绝对路径，目录中不得已有同名输出。所有调用使用独立 APPDATA、LOCALAPPDATA 和 TEMP，隐藏低优先级进程。

~~~text
blender --background --factory-startup --disable-autoexec -noaudio --python-exit-code 1 --python library.py -- import SOURCE LIBRARY.blend
blender --background --factory-startup --disable-autoexec -noaudio --python-exit-code 1 --python library.py -- export LIBRARY.blend EXPORT
~~~

每个模型一份集合。各模型使用相同局部原点，单独显示所选集合即可编辑。空物体对应挂点，网格对象对应零件。编辑共用网格会影响所有链接对象，单件修改先复制网格数据。请保留对象自定义属性、父子关联和网格的 winter_ 属性。允许已有关联零件的链接副本。修改完成后应用修改器再导出。导出写 EXPORT/layout.json 与 layout.bin，供离线打包。

- 每个零件一个命名材质槽，材质的 `winter_role` 决定游戏绑定。对象 `winter_color` 和 `winter_data` 为实例通道，修改自定义 A 时保留精度。Blender 视口颜色仅作预览。
- `UVMap`、`UVMap2` 和面角 `VertexColor` 随网格回导。原法线与编辑预览分别保存，保持未改法线的精度。导出时将已有面转换为三角面，按完整面角属性去重。
- town 圆角按实例尺寸在 Blender 中展开供编辑。未改形状的预览回导为原始共享编码，按原挂点、网格和材质合批。修改过的圆角直接使用 Blender 的局部坐标，要求局部 X 绝对值不超过 1.5。不同图形或材质会拆批。非均匀缩放叠加旋转产生的剪切不适合 Blender 对象变换。

## 3. 离线打包与加载

~~~text
Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path GAME --script ABSOLUTE_PATH/pack.gd -- EXPORT OUTPUT.res
~~~

用显式 preload 使导出包包含库。运行时按模型名实例化一次，再按原挂点摆放。材料表按第一步的材质名绑定。未知模型或缺少必需材质返回 null。base 可省略。单表面保持原节点类型，多个表面或拆批时在原挂点下添加 Surface0 等子节点。

~~~gdscript
const Library = preload("res://snow_street/winter_library.gd")
const Assets = preload("res://snow_street/my_assets.res")
var model: Node3D = Library.make(Assets, "chair", {"town": game.surface})
if model != null:
    parent.add_child(model)
~~~

若要枚举，使用 Library.names(Assets)。打包不要求旧建模脚本或母版在游戏中存在。资源只读，共享网格和静态实例缓冲。按原挂点和材质保留各批次。不要在运行时改共享资源，若需改色先复制对应 MultiMesh。验证只用隔离的 headless Dummy 或上述 Blender 后台命令。

## 4. 复测

用同样的隔离 Godot 命令执行以下两种模式，中间依次运行 Blender 导入、回导和离线打包。测试只读取现有 rooms.scn 与 district.scn。SOURCE 是新目录，OUTPUT.res 是此次打包结果。

~~~text
Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path GAME --script ABSOLUTE_PATH/snow_winter_library.gd -- TOOL_DIR capture SOURCE
Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path GAME --script ABSOLUTE_PATH/snow_winter_library.gd -- TOOL_DIR verify OUTPUT.res
~~~

TOOL_DIR 为 daily_library 的绝对路径。测试使用 lounge、train、stone、quilt 和复用 lounge 原缓冲的 color_sample，检查挂点、材质、共享网格、面角属性、可见实例数和全部实例数据。若交换 lounge 前两个实例的变换与自定义 RGBA，改用 verify_edited 检查变更。

### 保留动画支点

与普通道具相同，`eve_props.blend` 从编辑后的原网格导出。围巾的 `Knot` 空物体必须与顶点组和第二套 UV 中的支点号对应。不要对支点应用缩放，局部 X 轴长度是原姿势中的布幅。

绘本翻页的 `Page` 节点有 `winter_flex` 属性，每条纸带的网格都保留 `winter_keep_order`。导出时保持顶点和纸带顺序，打包时把同一材质的纸带按原顺序放入可独立变形的网格。若改变 UV 缝或法线分界，需要在 Blender 内先分开控制点并同步动作绑定。发现未应用的物体变换或有游离顶点时会停止导出。

## 5. 重建资产架

[资产架工具](shelf.py)只登记二十四份既有 Blender 文件里的顶层集合。预览中使用的相机和照明在保存前移走。树木用原有透明叶片和 UV，其他物件按原件颜色与材质用途显示。原文件、网格和游戏资源都不会被改写。

在仓库根目录的 PowerShell 运行 `pwsh -NoProfile -NonInteractive -File tools/winter_workshop/build_shelf.ps1`。[启动脚本](../build_shelf.ps1)为 Blender 建立不可见桌面、关闭声音，使用独立配置和新的输出目录。无法隔离时直接报错退出。

街坊衣帽需要先把回导的新 `winter_looks.res` 放进对应的工程副本。使用 `-Game` 指向该工程的根目录，省略时读仓库下的 `game`。[穿戴取景](wardrobe_portraits.gd)在独立不可见桌面启动 Godot，使用静音驱动和临时用户目录。按角色编号取景，复用原有身体、穿戴批次和脸谱，不往游戏里添加相机。默认使用本机 Godot 4.8，可用 `-Godot` 指定主程序。

同一版衣帽及脸谱只需拍一次。只修改了别的模型时，可以用 `-WardrobePreviews` 指向上次生成的 `wardrobe` 文件夹。必须与当前 Blender 衣帽的编号一一对应。衣帽、身体、脸谱有变化时请重新拍摄。

成功后只把产物中的 `daily_shelf.blend` 和 `blender_assets.cats.txt` 一起放回 `artwork/winter/library/shelf/`。两者使用同一套稳定的分类编号。相对路径 `//../` 指向上一级原件目录，搬回后复开并在空场景里链接雪人、树木、家具、相册和成品。预览目录和索引清单只供本机参考。
