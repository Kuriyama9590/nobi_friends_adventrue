# 圣诞篇后台构建与验证

适用于 [0.5.0 试玩候选版](../../docs/圣诞小屋/0.5.0全量升级待办.md)。远端负责导入、烘焙、回归、Blender 离线制作、隔离渲染、Windows 和 Android 离线导出。工作站负责整理输入、回传复核、Windows Installer 封装、本机试玩签名和必要的平台验证。

## 范围

- 只传已核过的最小工程、测试依赖、引擎与标准模板。保持 `playtest.gd` 的服务地址为空。签名资料、真存档、用户设置、Git 历史、SSH 配置、原画母版和其他地图留在原处。服务器只返回未签名 APK。
- 工作包取自已验收的 StageOnly 清单和当前开发源。清单固定 1,324 个文件名，其中 1,310 项来自场景依赖。使用该清单的场景名、版本、图标、未签名预设和许可。场景及脚本读取当前开发源，避免把上轮已烘焙场景当作原始输入。每个版本都要在空目录重新烘焙。增加或删除依赖、切换版本、改变导出预设或图标时重新生成暂存，审阅名单差异后更新 [input_guard.py](input_guard.py)。
- [approved_tests.json](approved_tests.json) 固定本轮 138 个脚本及夹具的校验值，文本统一换行。测试工具本身、夹具及外部辅助脚本也在其中。修改测试时先核对差异、写入位置、网络和启动条件，再逐项更新摘要。不要用失败后的输出自动刷新名单。
- 工作站和私有构建机均为可信环境。通过已验证的 SSH 通道单独获取回执摘要。复核用于检测文件漂移、导出遗漏和传输错误。若构建机或导出工具本身失去信任，须在可信环境重建和比对。

## 在工作站准备

从仓库根目录运行 PowerShell 7，使用原有的成功暂存目录。仅在依赖范围已变化时重做 [StageOnly](../build_winter_demo.ps1)。下列操作只新建本地文件。

```powershell
$stage = (Get-Item -LiteralPath 'game/builds/winter-demo-050-rc/2026-12-26_113313').FullName
$work = [IO.Directory]::CreateDirectory("$PWD/game/builds/verify/worker-$([guid]::NewGuid().ToString('N'))").FullName
python -B -X utf8 tools/winter_source_bundle.py $stage "$work/base.zip" --tests "$work/tests.zip"
```

同一闭包内只传差量时，使用 `--previous "$work/base.json"`，输出另取新名。每个增量均相对同一份完整基础包。保留本机生成的 SHA-256 清单，复核通过前不要执行返回的程序。

## 在已部署的专用工作目录执行

服务器是双路 Xeon Gold 6242R，40 个物理核、80 个逻辑核。使用 [cpus](host/cpus) 创建单次命令的临时 cpuset。所有批次共用同一份允许列表，合计最多用 72 个逻辑核，给整机 95% 的上限留出余量。只在目标节点已有的 cgroup v1 拓扑上使用。若隔离、字体、CPU 限制或 Dummy 音频无法生效，保留失败记录并修复环境，不能回退至前台或无上限运行。

本次部署的 `tools/` 下有 [env](host/env)、[cpus](host/cpus)、[render](host/render)、[xview.sh](host/xview.sh)、[vis.sh](host/vis.sh) 与 [blender](host/blender)。`opt/` 下是私有的 Godot 4.8、Windows x86_64 和 Android 官方发行模板、JDK 21、Android SDK、Blender 5.2.3、FFmpeg、字体、Xvfb 与 Mesa 软件 Vulkan。宿主机无须替换系统图形库。X11 在临时挂载和网络空间中运行，关闭 TCP 监听，独立 Xauthority。渲染只用于验画面，不据此估算手机或桌面帧率。

准备私有 `dl/`、`runs/`、`private/` 和 `xdg/`，权限 0700。将工作包放入 `dl/`，将 [build.py](build.py)、[android.cfg](android.cfg)、[input_guard.py](input_guard.py)、[approved_tests.json](approved_tests.json) 和游戏 `snow_street/diary/` 下两份 OFL 文本一起放到 `tools/qa/`。从含有 `.worker` 标记的私有工作目录运行，各批次名必须唯一。

```bash
set -eu
umask 077
export W="$PWD" HOME="$PWD/private" XDG_RUNTIME_DIR="$PWD/xdg" TMPDIR="$PWD/xdg"
export XDG_DATA_HOME="$HOME/data" XDG_CONFIG_HOME="$HOME/config" XDG_CACHE_HOME="$HOME/cache"
export PATH="$W/opt/tools/bin:/usr/bin:/bin:/usr/sbin" LC_ALL=C.UTF-8 LANG=C.UTF-8
export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1
source tools/env
bash tools/cpus 2-19 python3 -B -u -X utf8 tools/qa/build.py build01 dl/base.zip
bash tools/cpus 22-39 python3 -B -u -X utf8 tools/qa/build.py suite01 dl/base.zip --tests dl/tests.zip --jobs 5
```

增量版本在两条命令中都加 `--delta dl/patch.zip`。回归在 `runs/suite01/game/builds/verify/suite050/` 生成逐项记录。出现未测、部分覆盖、缺失或失败时返回非零，逐项看 `report.md` 与 `report.json`。无头回归和真实渲染分开记。

隔离渲染时先执行 `use_run` 为核过的工程准备独立用户目录，并将 APPDATA 和 XDG_DATA_HOME 指向该批次 `game/builds/verify/` 内的测试目录。通过 `bash tools/cpus 22-39 bash tools/render env LD_PRELOAD=/usr/lib64/libLLVM-17.so "$G"` 启动，显式传入 `--display-driver x11 --audio-driver Dummy --rendering-method mobile --rendering-driver vulkan` 和相应的脚本、工程、分辨率和隔离参数。Blender 通过 `bash tools/cpus 2-19 bash tools/blender` 以工厂设置和无声后台模式执行。每次给出独立的输入与输出路径。保留日志，核对实际亲和性和退出状态。

## 回传与本机验证

从 `runs/build01/out/` 取回 `receipt.json` 和 `portable.zip`，从 `runs/build01_android/out/` 取回 `unsigned.apk`。保留构建命令最后打印的 SHA-256。独立导出的数据包在服务器留存。回执包含独立导出清单和原始输入摘要。本机 [verify.py](verify.py) 复读 EXE 内嵌 PCK、APK 文件与稀疏索引，核对跨平台编译脚本、贴图和模型映射、模板、许可与资源摘要。独立复核命令不运行游戏。

```powershell
# $receiptHash 用本批 SSH 日志中的回执摘要。$template 指向官方 4.8 android_release.apk。
python -B -X utf8 tools/winter_worker/verify.py $stage "$work/receipt.json" --receipt-sha256 $receiptHash --portable "$work/portable.zip" --unsigned "$work/unsigned.apk" --template $template
if ($LASTEXITCODE) { throw '复核失败' }
[IO.Compression.ZipFile]::ExtractToDirectory("$work/portable.zip", "$work/portable")
& ./tools/build_winter_msi.ps1 -GameDir "$work/portable" -Destination "$work/WinterDemo.msi"
& ./tools/build_winter_android.ps1 -ProjectDir "$stage/project" -Template $template -Destination "$work/WinterDemo.apk" -UnsignedApk "$work/unsigned.apk" -WorkerReceipt "$work/receipt.json" -ReceiptSha256 $receiptHash
```

本机沿用原试玩签名，远端回传模式不能新建密钥。对齐和签名都复核原始条目字节。单独检查上一版与本版签名一致、包名、版本、架构、备份与权限、图标及覆盖安装。产物保存在本机，交付时另列校验值、实体设备待测项与版本局限。

## 本机备用导出

[安卓打包脚本](../build_winter_android.ps1)不传远端回执时，改用本机导出。此路径需要当前代码生成的暂存工程，不能复用改过脚本的旧目录。独立导出一份 ZIP 后，逐项检查 1,324 项输入名单、实际安卓工程副本、211 份脚本及其映射、所有场景和资源、许可文本和导入后的 `PACK_CONTENT`。逐项复核完成，才会对齐和使用本机签名。如果导出器同时漏掉同一项，两份输出互相比对不能发现问题，还须按源码检查。

在仓库根目录运行 `python -B -X utf8 tools/winter_worker/test_guards.py -v` 可离线复测检查逻辑。测试仅写临时目录，不会启动 Godot 或接触密钥。12 月 26 日用服务器独立导出的未签名 APK 和 ZIP 复跑备用路径的 Python 校验，2,031 项通过。分别用错误资源摘要、改过的源码、两包同时缺失 `save_store.gdc` 与映射的样本复测，均被拦下。未在工作站重做整轮本机导出和签名。

## 合影动作复查

[合影几何专项](probes/picture_geometry.gd)只读取游戏模型和动作，单独放入工作目录的 `dl/` 下。复用已完成导入的回归副本，勿指向游戏主目录。例中沿用上文的环境和 `suite01`，另开隔离数据目录。

```bash
use_run suite01
g="$R/game"
d=$(mktemp -d "$g/builds/verify/pose.XXXXXXXX")
export APPDATA="$d" XDG_DATA_HOME="$d" XDG_CONFIG_HOME="$d/config" XDG_CACHE_HOME="$d/cache"
bash tools/cpus 2-19 "$G" --headless --audio-driver Dummy --path "$g" --script "$W/dl/picture_geometry.gd"
```

查看 `GEOM_CHECK`、三份各 336 次的采样计数，以及日志末尾输出目录的 `geometry_report.json`。关节位置、鞋脚与衣服表面的相交、掌心到星面的距离分别验算。另看真实画面。

## 隔离渲染专项

[雪橇回看](probes/sleigh_harness.gd)分别检查普通和少动效两套缰绳端点。[拍照时保存](probes/save_during_photo.gd)检查拍摄同帧请求保存、重复触发、重新读档和伙伴回应。默认在街口，可另开一轮传入 `--shop-closeup` 选取店内空地。两组都保留原场景的路人和道具。每轮日志和 `appdata` 子目录下的 `proof/` 单独归档。

将要运行的脚本单独放入私有 `dl/`，在工作目录沿用上文的环境。下例只在通过隔离检查的服务器运行。必须在新目录内另存日志，显示号从空闲项中选择。若 `tools/render` 失败就停止图形检查。

```bash
use_run suite01
g="$R/game"
d=$(mktemp -d "$g/builds/verify/probe.XXXXXXXX")
mkdir "$d"/{config,appdata,cache,evidence}
export APPDATA="$d/appdata" XDG_DATA_HOME="$d/appdata" XDG_CONFIG_HOME="$d/config" XDG_CACHE_HOME="$d/cache"
export LP_NUM_THREADS=12 SCREEN_INDEX=194
probe=save_during_photo
cp "$W/dl/$probe.gd" "$d/probe.gd"
bash tools/cpus 2-19 timeout 1500 bash tools/render env LD_PRELOAD=/usr/lib64/libLLVM-17.so \
  "$G" --display-driver x11 --audio-driver Dummy --rendering-method mobile --rendering-driver vulkan \
  --windowed --disable-vsync --resolution 960x600 --path "$g" --script "$d/probe.gd" \
  -- --isolated --evidence="$d/evidence" --free-life --shop-closeup >"$d/run.log" 2>&1
tail -n 15 "$d/run.log"
```

街口软件渲染较慢，可使用 448×280 或 384×240。雪橇用 `probe=sleigh_harness` 且去掉 `--shop-closeup`。先检查进程退出状态与脚本、着色器报错，再核对结果行。两项分别要求 `PHOTO_SAVE_REAL 16 checks 0 failures` 和 `REINDEER 16 checks 0 failures 0 skipped pending=0`。雪橇的定点回看没有覆盖整段开场播放，拍照保存也不代表所有路口的角色都无遮挡。

### 街口拍照的视线

[街口取样](probes/street_portrait.gd)复用拍照测试的队伍，定格在回应开始约 0.55 秒。选择 7 个能站脚的位置和 5 个朝向，以 0.2 秒为间隔推进东侧斑马线行人的完整 48 秒往返。脚本按实例缓冲重建第 2 号居民的实际三角面，包括顶点着色器对圆角方块的还原。每位回应角色取头部中心和上下左右 4 个邻点。如果至少一人有 3 条以上视线被该行人挡住，就记作这一时刻受遮挡。

先按合影几何脚本的方式无头运行，再在新目录用上面的隔离渲染方式运行，换成 `probe=street_portrait`，去掉 `--shop-closeup`，分辨率可选 480×300。两组的 `occlusion.json` 应逐项对照。图形端还导出原位和右移 2.5 米的两张图。结果 `SIGHT checks=8400 errors=0` 说明采样完整。遮挡次数看各行 `blocked`，不能据此排除队友、路灯、界面或其他物体的遮挡。无头环境中直接查实例矩阵可能返回默认值，需以资源缓冲为准，并和图形端复核。

### 栗香记柜台

[柜台预览](probes/counter_preview.gd)只在 `life.tscn` 内存副本试摆母版，不写入工程。沿用上例的隔离设置，换新目录，设 `probe=counter_preview`，去掉 `--shop-closeup`，分辨率改为 1280×800。启动前把经核对的 `chestnut_review.glb` 放在 `$d/`，与脚本同级。模型摘要、20 个网格、17 组表面和台面范围必须匹配。检查结果行 `COUNTER_REVIEW captures=6 parts=20 errors=0` 和 `$d/evidence/` 下六张图。预览专用材质会跟随店内光场，不改原始 GLB。软件渲染用时不能推算玩家帧率。

## 离线处理持续占用

读档后持续提示被占用时，先退出同一试玩版的所有进程，留存提示、时间和出现问题的档位，并备份整个独立包用户目录。开发工程测试必须继续使用隔离目录。不要在玩家使用中移动任何锁。

- 手动档和两份自动档沿用 `winter_life_1.cfg`、`winter_life_1.auto_a.cfg`、`winter_life_1.auto_b.cfg`。某个自动槽损坏时，先读另一槽，保留原件。
- 可确认写入进程已退出的锁由 [SaveStore](../../game/snow_street/save_store.gd) 处理。遇到空 `.lock` 目录、旧式单文件锁、标记内容不明或系统不允许查询状态，游戏会保守地拒绝抢锁。
- 由维护者在确认所有写入者彻底退出且备份可读后，检查对应槽位的 `.lock`。仅在确定是空目录或旧式遗留单文件锁时，将它移到带日期的独立备份目录，保留原件再复测。含 `owner.*` 的非空目录、来源不明的锁、`.snow_save_recovery` 及原档都应保留。Android 不要清除存储或卸载来解决占用。
