# 核对实际选中的模板。显式传入目录、单文件或压缩包都走同一个版本检查。
function Assert-WinterEngineVersion([IO.Stream]$Stream, [string]$Name) {
    # 直接用 APK 的 versionName 会读到模板项目的 1.0。读取引擎自己的版本标记，
    # 不运行模板。保留上一块末尾，避免标记恰好横跨读取边界。
    $buffer = [byte[]]::new(65536)
    $tail = ''
    while (($count = $Stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
        $chunk = $tail + [Text.Encoding]::ASCII.GetString($buffer, 0, $count)
        if ($chunk -cmatch '(?<![0-9.])4\.8\.stable(?=[.\x00\s])') { return }
        $tail = $chunk.Substring([Math]::Max(0, $chunk.Length - 32))
    }
    throw "模板中没有找到 Godot 4.8.stable 版本标记，文件为 $Name"
}

function Assert-WinterTemplate([string]$Path, [switch]$Android) {
    if (!$Android) {
        $exe = Get-Item -LiteralPath $Path
        if ($exe.Extension -ine '.exe' -or $exe.VersionInfo.FileMajorPart -ne 4 -or $exe.VersionInfo.FileMinorPart -ne 8) {
            throw "Windows 模板版本不符，需要 Godot 4.8.stable，文件为 $Path"
        }
        $stream = $exe.OpenRead()
        try { Assert-WinterEngineVersion $stream $Path } finally { $stream.Dispose() }
        return
    }
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        foreach ($arch in @('arm64-v8a','x86_64')) {
            $entry = $zip.GetEntry("lib/$arch/libgodot_android.so")
            if (!$entry) { throw "Android 模板缺少 $arch 引擎" }
            $stream = $entry.Open()
            try { Assert-WinterEngineVersion $stream $entry.FullName } finally { $stream.Dispose() }
        }
    } finally { $zip.Dispose() }
}
