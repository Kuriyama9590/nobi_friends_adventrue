# 在仓库根目录用 PowerShell 7 运行。从交接包恢复单图后可直接打包。重绘时先隔离运行 export_face_book.gd。
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$root=(Resolve-Path 'game/builds/五小只表情册').Path
function Add-FaceCaption($label,$x,$y,$fontSize,$tint) {
 $font=[Drawing.Font]::new('Microsoft YaHei UI',$fontSize,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
 $brush=[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($tint))
 $g.DrawString($label,$font,$brush,$x,$y)
 $font.Dispose()
 $brush.Dispose()
}
$groups='笑意','反应','脾气','紧张','日常'
$heroes='Nobi','Banban','Bibi','Bobo','Yesbi'
$items=@('表情数据.js','选表情.html')
$json=Get-Content -LiteralPath 'tools/face_book.json' -Encoding utf8 -Raw
$faces=ConvertFrom-Json -InputObject $json
if ($faces.Count -ne 30){throw '表情应为 30 种'}
foreach($who in $heroes){
 $items+="$who-30种表情.png"
 foreach ($face in $faces) {
  foreach ($view in '向左','正面','向右') {
   $file="$who/$($face.code)-$who-$($face.name)-$view.png"
   if (!(Test-Path -LiteralPath "$root/$file" -PathType Leaf)){throw "缺图 $file"}
   $items+=$file
  }
 }
 $pic=[Drawing.Bitmap]::new(1620,1670)
 $g=[Drawing.Graphics]::FromImage($pic)
 $g.Clear([Drawing.ColorTranslator]::FromHtml('#f1efe8'))
 $g.InterpolationMode='HighQualityBicubic'
 $g.TextRenderingHint='AntiAliasGridFit'
 Add-FaceCaption "$who    /    表情参考" 48 23 45 '#183937'
 Add-FaceCaption '五小只    ·    30 种表情    /    正面' 1120 45 26 '#39625C'
 $images=@(Get-ChildItem -LiteralPath "$root/$who" -Filter '*正面.png' | Sort-Object Name)
 if($images.Count -ne 30){throw '缺图'}
 for($i=0;$i -lt 30;$i++){
  $row=[math]::Floor($i/6)
  $x=102+($i%6)*249
  $y=121+$row*304
  if($i%6 -eq 0){
    $g.DrawLine([Drawing.Pens]::DarkGray,45,($y-12),1575,($y-12))
    Add-FaceCaption $groups[$row].Substring(0,1) 47 ($y+99) 24 '#386E65'
    Add-FaceCaption $groups[$row].Substring(1,1) 47 ($y+131) 24 '#386E65'
  }
  $im=[Drawing.Image]::FromFile($images[$i].FullName)
  $g.DrawImage($im,$x,$y,242,242)
  $im.Dispose()
  $fields=$images[$i].BaseName.Split('-')
  $label=$fields[2]
  $cx=$x+121-($label.Length*12+22)
  $tint=if($i -in 1,12,13){'#B7492B'}else{'#537F76'}
  Add-FaceCaption $fields[0] $cx ($y+245) 21 $tint
  Add-FaceCaption $label ($cx+39) ($y+241) 24 '#213431'
 }
 $pic.Save("$root/$who-30种表情.png",[Drawing.Imaging.ImageFormat]::Png)
 $g.Dispose()
 $pic.Dispose()
}
Set-Content -LiteralPath "$root/表情数据.js" -Value ("const faces = "+$json.TrimEnd()) -Encoding utf8NoBOM
Copy-Item -LiteralPath 'tools/face_book.html' -Destination "$root/选表情.html" -Force
$zip=[IO.Compression.ZipFile]::Open("$root.zip.tmp-$PID",'Create')
try {
 foreach($item in $items){
  [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,"$root/$item","五小只表情册/$item")
 }
} finally { $zip.Dispose() }
$check=[IO.Compression.ZipFile]::OpenRead("$root.zip.tmp-$PID")
try {
 if($check.Entries.Count -ne 457 -or @($check.Entries | Where-Object Length -eq 0).Count){throw '文件数量或大小异常'}
 Write-Output "压缩包含 $($check.Entries.Count) 个文件"
} finally { $check.Dispose() }
Move-Item -LiteralPath "$root.zip.tmp-$PID" -Destination "$root.zip" -Force
