# 雪灯街坊西岸地形

可编辑母版为 [river_terrain.blend](river_terrain.blend)，运行资源为 [river_terrain.res](../../../game/snow_street/river_terrain.res)。原版四组网格按物件导入，母版采用米制，坐标从 Godot 的 X、Y、Z 转为 Blender 的 X、−Z、Y。四件共用原点 (68, 17, −1.6) 和缩放 (30, 76, 4)，保留街坊着色器使用的局部坐标。原始顶点没有颜色层，四个材质的 `town_custom` 属性保存原实例颜色和材质编号。

| 集合 | 物件 | 顶点 | 三角面 |
| --- | --- | ---: | ---: |
| WestBank | Ground | 54,595 | 108,224 |
| PorchFootings | Coping | 208 | 104 |
| PorchFootings | Stone | 416 | 208 |
| PorchFootings | Foundation | 4,184 | 2,092 |

Ground 的 `ShoreAndPath` UV 保存水线和步道中心的世界 X 坐标。编辑时保留三角面、单材质、统一顶点 UV 和物件层级。法线由 Blender 的自定义角法线显示。`GodotNormal` 保存逐点浮点法线，`GodotNormalBits` 与 `GodotTangentBits` 保存 Godot 已压缩的原始数据。调整法线时需要同步这三项属性。导出器检查角法线与浮点法线的差异，打包器再检查压缩数据解码后的法线。

## 离线导出

从仓库根目录执行。每次使用新的隔离目录。导出工具只读母版，打包工具只写隔离目录中的候选资源。按需要指定对照资源，逐项校验后再将候选资源复制到运行目录。

```powershell
$root = (Resolve-Path .).Path
$job = "$root/game/builds/verify/agent-terrain-export"
$blender = "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
$godot = "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe"
$tools = "$root/tools/winter_workshop"
$master = "$root/artwork/winter/library/river_terrain.blend"
$source = "$root/game/snow_street/river_terrain.res"

function Invoke-Quiet([string]$name, [string]$program, [string[]]$options) {
    $env:APPDATA = "$job/appdata-$name"
    $env:LOCALAPPDATA = "$job/localappdata-$name"
    $env:TEMP = "$job/temp-$name"
    $env:TMP = $env:TEMP
    foreach ($dir in @($env:APPDATA, $env:LOCALAPPDATA, $env:TEMP)) {
        [IO.Directory]::CreateDirectory($dir) | Out-Null
    }
    $process = Start-Process $program -ArgumentList $options -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput "$job/$name.out" -RedirectStandardError "$job/$name.err"
    $process.PriorityClass = "BelowNormal"
    $process.WaitForExit()
    if ($process.ExitCode -ne 0 -or (Get-Item "$job/$name.err").Length -gt 0) {
        throw "请检查 $job/$name.err"
    }
}

Invoke-Quiet "export" $blender @(
    "--background", "--factory-startup", "--disable-autoexec", "-noaudio", "--threads", "1",
    "--python-exit-code", "1", ('"' + $master + '"'), "--python", ('"' + "$tools/terrain_export.py" + '"'),
    "--", "--out", ('"' + "$job/terrain.json" + '"')
)
$common = @("--headless", "--audio-driver", "Dummy", "--path", ('"' + "$root/game" + '"'))
Invoke-Quiet "pack" $godot ($common + @("--log-file", ('"' + "$job/pack.log" + '"'),
    "--script", ('"' + "$tools/terrain_bake.gd" + '"'), "--",
    ('"' + "$job/terrain.json" + '"'), ('"' + "$job/terrain.res" + '"')))
Invoke-Quiet "check" $godot ($common + @("--log-file", ('"' + "$job/check.log" + '"'),
    "--script", ('"' + "$tools/terrain_verify.gd" + '"'), "--",
    ('"' + $source + '"'), ('"' + "$job/terrain.res" + '"')))
Invoke-Quiet "terrain" $godot ($common + @("--log-file", ('"' + "$job/terrain.log" + '"'),
    "--script", "res://tests/snow_river_terrain.gd", "--", ('"' + "$job/terrain.res" + '"')))
```

## 迁移复核

Blender 5.2.3 LTS 两次独立复开，导出的 JSON 摘要相同。Godot 4.8 两次打包的资源标识不同，四个网格的完整面缓冲、顶点、索引、法线、切线、UV 和实例数据逐组一致。对照原版及重导资源均通过 70 项检查。候选与正式入口各通过 404,763 项地形检查，覆盖 38 处接缝、28 个墙脚支撑点和 11,896 个通行面采样点。最大高程误差 0.0062948 米。实际图形显示待隔离复核。

原资源的本地副本保存在 `game/builds/verify/agent-terrain-migration/source.res`。原始 SHA-256 为 `1D3FE8C91EDD094C47C8583D69065A41E92287B2DE7C0F7DE4D55D8E3CA21144`。母版 SHA-256 为 `60BBC9392D2E77A6830EF34DC56BEFA6CF3EEB89B9952CCBAB425AA834A5BFF9`。运行资源 SHA-256 为 `0B0AB317FB8026D361530BC40F69D5DFB806AA9163B235F8FB8E55D58D7F387D`。
