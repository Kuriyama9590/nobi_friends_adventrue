# 诺比小兔和朋友们的冒险

[项目总览与当前进度](项目总览.md) · [资产检索、归档与恢复](docs/资产归档.md)

**两台电脑接力**　首次按[双机交接](docs/资产归档.md#双机交接)接入开发分支。之后告诉 Codex「收工」即可自动保存上传，在另一台电脑开工时 Codex 会先拉取最新进度。需要手动操作时可用[保存并上传](保存并上传.cmd)和[拉取并接手](拉取并接手.cmd)。

**[12 月 19 日 · 第十轮山镇开发快照](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/tag/mill-hills-2026-12-19)**　[工程和音乐完整版](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/download/mill-hills-2026-12-19/nobi-friends-2026-12-19.zip)含 Godot 工程、图纸、剧情、音乐和本轮实机素材。只看画面可下载[山镇素材包](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/download/mill-hills-2026-12-19/nobi-mill-assets-2026-12-19.zip)，内有 72 张实机图和 [22 秒巡游短片](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/download/mill-hills-2026-12-19/mill-friends.mp4)。进入山镇按 **J** 从小羊出发，详见[十站试玩](docs/磨坊镇/山镇散步.md#五版第十轮-b-至-e-统一试玩)。

直接克隆仓库时，从完整版解出 `music/` 下的 MP3 和 WAV 即可恢复试听。旧版见[12 月 18 日冻结包](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/tag/freeze-2026-12-18)和[冻结清单](docs/冻结-2026-12-18.md)。

五个好朋友一起走进魔法世界。两次冒险之后，他们还能回到亮着灯的公寓，明天再去看望七条龙。

## 开始试玩

用 Godot 4.8 打开 [game/project.godot](game/project.godot)。运行所需的脚本和星河底画都在仓库里，离线相册和演示包可以按需下载。Windows 用户双击 [game/开始试玩.cmd](game/开始试玩.cmd)，在弹出的菜单里点下表按钮（按「圣诞街坊、小镇、冒险、角色」四组排列），详见[引擎路径](docs/训练场.md#在-windows-上打开)。

| 想体验什么 | 统一入口按钮（双击 [开始试玩.cmd](game/开始试玩.cmd) 后在菜单点选） | 在 Godot 编辑器里运行 |
|---|---|---|
| [今晚，挤一挤 · 圣诞家园](docs/圣诞小屋/README.md) · Windows / 安卓 | 试玩圣诞小屋 | 打开 [home.tscn](game/christmas/home.tscn) 按 `F6` |
| [五小只过圣诞 · 分队生活试玩](docs/圣诞小屋/生活系统.md) · Windows | 五小只过圣诞 | 打开 [life.tscn](game/snow_street/life.tscn) 按 `F6` |
| [雪灯街坊 · 07 北口电玩城与外景漫步](docs/圣诞小屋/README.md#雪灯街坊) · Windows | 漫步雪灯街坊 | 打开 [street.tscn](game/snow_street/street.tscn) 按 `F6` |
| 北口电玩城直达鼓台 · [07 记录](docs/圣诞小屋/街区外景/07雪灯电玩城.md) | 雪灯电玩城 | 打开 [play_menu.tscn](game/play_menu.tscn) 按 `F6` 后选「雪灯电玩城」 |
| [磨坊镇山城散步](docs/磨坊镇/山镇散步.md) · 默认街头透视，**C** 切视角，**7** 看喷泉，**T** 切昼夜，**F3** 看外景（第九站码头、第十站冰市），**F4** 看麦田和羊，**B** 看树，**N** 看花草，**J** 动植物巡游十站，**Page Down** 看住宅 | 试玩山镇 | 打开 [hills.tscn](game/mill_hills/hills.tscn) 按 `F6` |
| [3D 磨坊镇 · 第二版](docs/磨坊镇/试玩.md) · 整镇、居民与野餐 | 试玩磨坊镇 | 打开 [street.tscn](game/mill_3d/street.tscn) 按 `F6` |
| [立体小镇试样](docs/磨坊镇/立体外景试样.md) · 水磨坊与织工家 | 试玩立体小镇 | 打开 [study.tscn](game/mill_3d/study.tscn) 按 `F6` |
| 五小只的动作和战斗预演 | 启动训练场 | 按 `F5` |
| 《旧船的灯》河岸试玩 | 试玩旧船的灯 | 打开 [story.tscn](game/old_boat/story.tscn) 按 `F6` |
| 旧船八页素材对照 | 预览旧船素材 | 打开 [preview.tscn](game/old_boat/preview.tscn) 按 `F6` |
| [五小只立体样角](docs/圣诞小屋/README.md) · 全员同框与互动试稿 | 预览五小只 | 打开 [friends.tscn](game/nobi_study/friends.tscn) 按 `F6` |
| [动作排练](docs/圣诞小屋/动作排练.md) · 单人、双人和五人各四段，可连播 | 动作排练 | 打开 [rehearsal.tscn](game/nobi_study/rehearsal.tscn) 按 `F6` |
| 诺比样角单人对照 · 10、11 版侧脸与尾球 | 预览诺比样角 | 打开 [studio.tscn](game/nobi_study/studio.tscn) 按 `F6` |

## 试玩磨坊镇

早上九点，从面包房前出发。按住鼠标右键拖动可转动视角，滚轮缩放，按 V 鸟瞰全镇，Home 复位。按 `Tab` 打开镇图，选 **19 松荫野餐地**，按 `E` 标记。沿指引自己走到西南的松林，在餐布旁按 `E` 围坐吃春饼。也能先去果园，采一颗苹果带给春饼铺。详见[试玩路线与操作](docs/磨坊镇/试玩.md)和[逐栋平面图](docs/磨坊镇/平面设计.md)。

[下载磨坊镇与河岸素材包](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/download/mill-3d-2026-12-18/nobi-mill-assets-2026-12-18.zip) · [发布说明与校验值](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/tag/mill-3d-2026-12-18)。包里有整镇和河岸实机画面、水磨坊与织工家试样、短片、图集和图纸。想查看规划中的坡道与街巷，请打开[第三版图纸](docs/磨坊镇/三版/README.md)。游戏仍使用第二版布局。

## 开发工具

- [镇心导览](docs/磨坊镇/镇心生活图.svg)依据[坐标导出](game/tests/mill_survey.gd)和[绘制脚本](docs/磨坊镇/绘制导览.mjs)生成。[量尺](docs/磨坊镇/三版/量尺.py)与[制图](docs/磨坊镇/三版/制图.py)用于检查新图纸。开发自测遵守[后台验证规范](SPEC.md#后台验证)。

## 试玩旧船的灯

磨坊镇的孩子明天第一次看摊，想请五小只当一回客人。往右走到浅滩的短木板旁，按 `E` 登船。看到完整甲板后，在帆布门前再按 `E` 进舱，找窗边矮桌旁的孩子说话。也可以先去松林、逛果园，天黑了再回来。

- **自己走**　按 `W A S D` 或方向键带队，同时按两个方向键可斜走，按住 `Shift` 跑步，滚轮缩放。右上角的小地图显示附近的道路、桥和地标。点击小地图或按 `Tab` 打开[河岸图](docs/旧船的灯-素材试稿.md#怎样看河岸图)。选点只显示方位和直线步数，过桥、绕路和停步都由你决定。走近后按 `E` 或点实物互动。
- **看时间**　地点旁显示时钟，现实游玩 24 分钟过一天。开地图、读手记、对话和合影时暂停。旧船委托全天都能做。
- **沿河闲逛**　[双桥与湖畔](docs/旧船的灯-素材试稿.md#双桥与湖畔)新增九处地标。试试在松林营地围上风巾、在泉眼听曲子，或过桥去东岸敲风铃。按 `M` 开声音，按 `F2` 隐藏界面。站在湖边等一会儿，看看水里有什么。

- **找下一步**　按 `B` 打开「启示之书」。有新信时会直接翻到姐姐的回信，读完按 `E` 收好。详见[从看摊到点灯的路线](docs/旧船的灯-素材试稿.md#这一晚用到哪些地方)。
- **看合影和卡片**　按 `C` 打开「回忆收藏册」。左页放六人合影，右页是独立的动态羁绊卡。放大卡片后用左右方向键翻面，按 `Esc` 继续走。另有[八页固定镜头](docs/旧船的灯-素材试稿.md#先看六个人)供对照动作和构图。
- **退出前留意**　同一次游玩中可以离船再回来。重开后保留最近一次成功保存的合影，可以回看羁绊卡，委托和手记会从头开始。

### 下载试玩素材

[《旧船的灯》河岸试玩素材包（ZIP，约 56 MiB）](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/download/old-boat-2026-12-15/nobi-old-boat-2026-12-15.zip) · [发布说明与校验值](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/tag/old-boat-2026-12-15)

这是**扩建前**的发布包，无需安装引擎就能看短片和截图。解压后先看 `河岸试玩/12-收藏册.png` 和 `羁绊卡/旧船的灯-动态羁绊卡.mp4`。包里有 81 张 PNG、4 段自制 WAV 和 1 段无声短片。要看新地图、光影和风巾，请运行[源码工程](#开始试玩)。

## 运行训练场

选一位伙伴，按 `Ctrl + K` 打开[动作菜单](docs/训练场.md#搜索和收藏动作)，搜「睡」看看不同的睡姿。按 `F3` 切到[战斗预演](docs/训练场.md#战斗预演)，按 `4` 轮流演示，按空格暂停后可用左右方向键逐帧查看。收藏和最近使用的动作保存在本机。

[下载训练场演示包（ZIP，约 181 MiB）](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/download/references-2026-12-15/nobi-training-2026-12-15.zip)。单独解压后，用浏览器打开 `训练场演示/动作预览/看动作.html`，无需安装 Godot。包内有 344 张图片、18 段视频和短片原创配乐《草地上的小脚印》。早期方案与试稿的取舍见[训练场说明](docs/训练场.md#定稿与试稿)。

## 从哪里读起

- **五小只**　从[性格与对白](docs/五小只的性格与对白.md)认识五位主角（个人故事与个人牌待主线定稿后重起）。
- **两次冒险的主线初稿**　[《启示之书》](docs/主线讨论稿-启示之书.md)从一封寄给自己的信写到刻龙终战，沿途留出支线和日常。[《回响之书》](docs/主线讨论稿-回响之书.md)写二周目怎样看见过去的自己、亲手改写遗憾，最后回到[最初的草地](docs/主线讨论稿-回响之书.md#最初的草地)。两篇都含结局剧透。
- **玩法与日常**　从[冒险玩法与通关后的日常](docs/冒险玩法与通关后的日常.md)了解五小只、回忆牌和通关后的生活。末节「两次冒险和刻龙之战」包含结局剧透。
- **美术与开发**　[训练场](docs/训练场.md)记录五小只的造型、动作和调试方法。[《旧船的灯》](docs/开发提案-旧船的灯.md)是首个剧情原型。可查[场景和卡面用到的素材](docs/旧船的灯-素材试稿.md#资源分工)、[自动检查结果](docs/旧船的灯-素材试稿.md#开发复查)和[独立验收计划](docs/开发提案-旧船的灯.md#开发和测试如何交接)。
- **世界与故事**　先读[七龙与诸国](docs/世界观讨论稿-七龙与诸国.md)和[明天，还能见到你吗？](docs/世界观讨论稿-明天还能见到你吗.md)，再看[送春的河谷](docs/世界观讨论稿-送春的河谷.md)与[刻龙的钟与四玫瑰](docs/世界观讨论稿-刻龙的钟与四玫瑰.md)。后两篇包含主线剧透。
- **原作资料**　[诺比小兔资料笔记](docs/诺比小兔资料笔记.md)整理角色称呼与出处，另有[2023–2025 年官微选录](docs/官微早期记录.md)和[2026 年官微索引](docs/官微2026记录.md)。

## 参考图片

[下载完整图片包（ZIP，约 55 MiB）](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/download/references-2026-12-15/nobi-references-2026-12-15.zip) · [发布说明与校验值](https://github.com/Kuriyama9590/nobi_friends_adventrue/releases/tag/references-2026-12-15)

1. 克隆或下载本仓库。将图片包解压到仓库根目录，让 `参考资料/` 和 `docs/` 并列。
2. 用浏览器打开下表中的离线相册，或在本地预览 Markdown 查看配图。GitHub 网页上的 `../参考资料/` 链接需在解压后从本地打开。

| 想看什么 | 解压后打开 |
|---|---|
| 微信表情专辑和官微日常 | `参考资料/诺比表情与相册.html` |
| 按角色查找 261 张散图，其中 9 张待核 | `参考资料/五小只认图索引.html` |
| 按角色、动作和视角查看 252 组朋友圈配图 | `参考资料/微信朋友圈/看图索引.html` |

图片包共 912 个图片文件，含上一版的 357 张、554 张朋友圈配图和一张新增的 Nobi 正面全身参考。同一画面在不同日期或来源中可能重复出现。图像仅作角色研究和创作参考，出处与核验范围见[资料笔记](docs/诺比小兔资料笔记.md)、包内的 `官微来源.json` 和 `微信朋友圈/图片标签.csv`。
