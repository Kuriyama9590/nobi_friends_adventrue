# 圣诞场景的 Blender 交接

目前在本机制作。日常互动道具使用[日常模型库](daily_library/README.md)，林木与坡沿花坛使用[林木导出入口](build_grove.py)，各文件的用途和备份见[日常资产说明](../../artwork/winter/library/README.md)。旧服务器工作流只作历史记录。

先看[源文件与备份](../../artwork/winter/README.md)。61 份母版锁定同一份 `exchange/layout.json` 和 `layout.bin`。布局摘要为 `a57d4f3dc97a0558a44ce54296722ab227e95598fca5c92178a05a2e8a6185f3`。迁移只归档现有场景，先前的收银机、雪人等造型试验保持暂停。

- `rooms.scn` 和 `district.scn` 保留原有层级及 MultiMesh。迁移覆盖 209,094 个静态实例和 6 个独立网格。原有 1,397 个角色相关实例排除在母版之外。13,681 个分组中既有整件家具，也有按原调用或区域划分的零件组。13,174 个零件采用区域分组。
- [winter_sun.gd](../../game/snow_street/winter_sun.gd) 读取 [winter_layout.res](../../game/snow_street/winter_layout.res)，覆盖街区、主宅与 22 家店的 19,041 个后装零件。[分区装配](../../game/snow_street/winter_fittings.gd)在开场装好街道和主宅，商店只在第一次进门时挂载。柴架、雪铲沿用独立场景。修改摆位后先让[打包前检查](../prepare_winter_meshes.gd)核对全部分区和关节，旧的十一份建模脚本只留作历史对照。
- 修改现有街坊的衣帽、手持物或围裙时，从 [wardrobe.blend](../../artwork/winter/library/wardrobe.blend) 找原人物。按[街坊衣帽回导说明](daily_library/README.md#街坊衣帽)导出后，将配套候选放在隔离副本中逐个检查。
- `capture.gd`、`align_calls.py` 和 `assemble.py` 用于提取旧场景和建立索引。日常修改使用已交接的母版。重跑旧的建模、烘焙或提取脚本可能覆盖后续编辑。可用 `python -B -X utf8 tools/winter_workshop/catalog.py artwork/winter` 重建离线目录。

## 本机 Blender 环境

项目沿用 Blender 5.2.3 LTS。日常、林木和资产架导出入口都支持系统安装和当前用户安装。需要指定版本时，命令行的 `--blender`（PowerShell 用 `-Blender`）优先，其次是环境变量 `BLENDER_EXE`。当前用户安装位置为 `%LOCALAPPDATA%\Programs\Blender Foundation\Blender 5.2\blender.exe`。

12 月 29 日晚接手机已配置 MCP for Blender 2.7.0，随包插件 2.11，协议 23。Codex 的 `blender` 服务使用标准输入输出。Blender 在 3D 视图按 N，找到「MCP for Blender」，手动连接，用完断开。监听限 `127.0.0.1:9876`，不开自动监听、遥测和外部生成。空闲时端口关闭。使用中的 Codex 会话可能在下次启动后才显示新工具。命令行后台导入导出不依赖监听。

接手机的 Blender 资产浏览器已登记「诺比小兔 · 雪灯街坊」，指向 `artwork/winter/library` 并采用关联导入。换路径后核对偏好设置里的资产库目录。先用 `python -X utf8 tools/winter_sources.py status` 清点原件，缺件按[私有母版交接](../../docs/资产归档.md#圣诞篇-blender-私有母版)恢复。复开和回导都用工作副本，保留原件。

## 批量回写

在[服务器工作流](../winter_worker/README.md)的受限 CPU 集合内使用隔离副本。工作目录使用已部署的 `tools/env`、`tools/blender` 和 `tools/render`。令 `g` 为圣诞最小工程的基线副本，`t` 为本目录工具，`s` 为母版的 exchange 目录，`rooms` 为修改后文件所在目录，`job` 为空白工作目录。全部使用绝对路径。只将有变动的文件加入下列循环，同一个房间传一份，已改过的其他房间也要包含。所有变更一起对原始快照计算。

```bash
set -euo pipefail
patches=()
for key in house_bottom shop_18; do
  bash tools/blender --python-exit-code 1 --python "$t/edit_blender.py" -- patch "$s" "$rooms" \
    --only "$key" --patch-out "$job/$key.json"
  patches+=("--patch=$job/$key.json")
done
bash tools/render env LD_PRELOAD=/usr/lib64/libLLVM-17.so "$G" --display-driver x11 \
  --audio-driver Dummy --rendering-method mobile --rendering-driver vulkan --path "$g" \
  --script "$t/apply_edits.gd" -- "--snapshot=$s" "${patches[@]}" "--out=$job/export"
"$G" --headless --audio-driver Dummy --path "$g" --script "$t/pack_layout.gd" -- \
  "$s" "$job/export/winter_layout.res" "$job/export/decor_edits.json"
```

只把输出的场景及资源放入另一份隔离工程。用 `check_layout.gd` 做图形回读。在同一隔离渲染命令下指定该工程和检查脚本，传 `-- --free-life`，将 `XDG_DATA_HOME` 和 `APPDATA` 设到该工程的 `builds/verify/layout_test/appdata`，`SNOW_WORKSHOP` 指向快照，`SNOW_EDITS` 为以分号隔开的变更 JSON 绝对路径。核对日志无错误、基础批次与运行时批次均为零差异，再复核涉及的玩法。旧场景和新场景禁止混用。回写工具会拒绝重复房间、基线变化和已存在的输出目录。

## 12 月 26 日验收记录

服务器复开全部文件，最大变换分量误差小于 0.000008，几何误差小于 0.00000011 米，未检出非预期修改。先核对原版，再用 `check_move.py` 和 `check_store.py` 在副本修改沙发、主宅装饰及栗香记零件，合并 17 个基础实例和 2 个后装实例。游戏加载后 5,264 个基础批次与 591 个后装批次逐组通过，四张内嵌图集摘要一致。踏凳运行时拆分后另核对。后院、通行、室内外分层、商店、雪人愿望及楼梯共 8,344 项检查通过。重复房间和已更改基线均被拒绝。

早期版本只迁移了模型。12 月 27 日的本机 0.6.0 开发分支已登记 `winter_layout.res` 与读入脚本，街道、主宅和 22 家店都从同一份摆位装配。各次实际打包内容见[养成验证记录](../../docs/圣诞小屋/日常养成记录.md#每批怎么验收)。
