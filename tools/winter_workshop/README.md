# 圣诞场景的 Blender 交接

先看[源文件与备份](../../artwork/winter/README.md)。61 份母版锁定同一份 `exchange/layout.json` 和 `layout.bin`。布局摘要为 `a57d4f3dc97a0558a44ce54296722ab227e95598fca5c92178a05a2e8a6185f3`。迁移只归档现有场景，先前的收银机、雪人等造型试验保持暂停。

- `rooms.scn` 和 `district.scn` 保留原有层级及 MultiMesh。迁移覆盖 209,094 个静态实例和 6 个独立网格。原有 1,397 个角色相关实例排除在母版之外。13,681 个分组中既有整件家具，也有按原调用或区域划分的零件组。13,174 个零件采用区域分组。
- [winter_sun.gd](../../game/snow_street/winter_sun.gd) 读取 [winter_layout.res](../../game/snow_street/winter_layout.res)，覆盖街区、主宅与 22 家店的 19,041 个后装零件。商店仍首次到店才挂载，旧脚本保留为缺件回退。原有柴架、雪铲仍独立挂载。
- `capture.gd`、`align_calls.py` 和 `assemble.py` 用于提取旧场景和建立索引。日常修改使用已交接的母版。重跑旧的建模、烘焙或提取脚本可能覆盖后续编辑。可用 `python -B -X utf8 tools/winter_workshop/catalog.py artwork/winter` 重建离线目录。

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

本轮没有重新发行安装包，旧候选包不含本次迁移。下次打包先更新服务器最小工程的依赖清单，包含 `winter_layout.res`，不要用旧模板重建场景。没有重做角色或动态玩法。
