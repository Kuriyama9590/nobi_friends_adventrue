#requires -Version 7.2
<#
在独立目录导出试玩包。仅在本机保存签名，不读取开发者的编辑器设置。
预先在 BuildHome/Godot/export_templates/4.8.stable 安装匹配的 Godot 官方模板。
#>
[CmdletBinding()]
param(
    [ValidateSet('Both','Windows','Android')][string]$Platform='Both',
    [string]$Godot="$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe",
    [string]$BuildHome="$env:LOCALAPPDATA\Godot\NobiDemoBuild\4.8",
    [string]$AndroidSdk=$env:ANDROID_HOME,
    [string]$JavaHome=$env:JAVA_HOME,
    [ValidateRange(1,2100000000)][int]$Revision=1,
    [string]$Version='0.1.0'
)
$ErrorActionPreference='Stop'
if ($Version -notmatch '^\d+\.\d+\.\d+$') {throw '版本应为三段数字'}
$game=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$work=Join-Path $game ('builds\christmas\' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$null=New-Item -ItemType Directory -Path $work
$stage=Join-Path $work 'project'
$null=New-Item -ItemType Directory -Path $stage
$null=New-Item -ItemType Directory -Force -Path "$BuildHome\Godot"
$android=$Platform -ne 'Windows'
$utf8=[Text.UTF8Encoding]::new($false)
function Write-DemoFile([string]$Path,[string]$Text) {
    [IO.File]::WriteAllText($Path,$Text,$utf8)
}
function Invoke-DemoEngine([string]$Step,[string[]]$Options) {
    $log=Join-Path $work "$Step.log"
    & $Godot --headless --audio-driver Dummy --path $stage @Options *> $log
    $rc=$LASTEXITCODE
    if ($rc -ne 0 -or (Select-String -LiteralPath $log -Pattern '(SCRIPT ERROR|SHADER ERROR|^ERROR:|^ERROR )' -Quiet)) {
        throw "Godot $Step 导出检查失败 ($rc)，查看 $log"
    }
}
function Invoke-PackageTool([string]$Tool, [string[]]$Options) {
    & $Tool @Options
    if($LASTEXITCODE -ne 0){throw "构建工具退出码 $LASTEXITCODE ($Tool)"}
}
$previous=@{}
foreach($key in 'APPDATA','JAVA_HOME','ANDROID_HOME','ANDROID_SDK_ROOT','NOBI_DEMO_STORE_PASS','JAVA_TOOL_OPTIONS'){
    $previous[$key]=[Environment]::GetEnvironmentVariable($key)
}
try {
    $env:APPDATA=$BuildHome
    $env:JAVA_TOOL_OPTIONS='-Djava.awt.headless=true'
    if($android){
        if(!$AndroidSdk -or !$JavaHome){throw '请指定 AndroidSdk 和 JavaHome'}
        $AndroidSdk=(Resolve-Path $AndroidSdk).Path
        $JavaHome=(Resolve-Path $JavaHome).Path
        $env:JAVA_HOME=$JavaHome
        $env:ANDROID_SDK_ROOT=$AndroidSdk
        $env:ANDROID_HOME=$AndroidSdk
        $tools=Get-ChildItem -Directory "$AndroidSdk/build-tools" | Where-Object {Test-Path "$($_.FullName)/lib/apksigner.jar"} | Sort-Object {[version]$_.Name} -Descending | Select-Object -First 1
        if(!$tools){throw '缺少 Android Build Tools'}
        $settings=@"
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$($JavaHome.Replace('\','/'))"
export/android/android_sdk_path = "$($AndroidSdk.Replace('\','/'))"
"@
        Write-DemoFile "$BuildHome\Godot\editor_settings-4.8.tres" $settings
    }
    Invoke-PackageTool python @("$PSScriptRoot\christmas_assets.py",'--stage',$stage)
    $project=@"
config_version=5

[application]
config/name="今晚，挤一挤"
config/version="$Version"
config/use_custom_user_dir=true
config/custom_user_dir_name="NobiFriends/ChristmasEve"
config/features=PackedStringArray("4.8", "Mobile")
run/main_scene="res://christmas/home.tscn"
config/quit_on_go_back=false
boot_splash/bg_color=Color(0.06,0.16,0.17,1)
boot_splash/show_image=true
boot_splash/image="res://christmas/welcome.png"
boot_splash/fullsize=false
config/icon="res://christmas/eve.svg"

[display]
window/size/viewport_width=1280
window/size/viewport_height=800
window/size/window_width_override=1152
window/size/window_height_override=720
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"
window/handheld/orientation=0

[rendering]
limits/opengl/max_renderable_lights=6
limits/opengl/max_lights_per_object=3
renderer/rendering_method="mobile"
renderer/rendering_method.mobile="mobile"
environment/defaults/default_clear_color=Color(0.06,0.16,0.17,1)
textures/vram_compression/import_etc2_astc=true
"@
    Write-DemoFile "$stage\project.godot" $project
    $presets=@"
[preset.0]
name="Windows"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path="../Windows/NobiEve.exe"
script_export_mode=2

[preset.0.options]
binary_format/architecture="x86_64"
binary_format/embed_pck=true
debug/export_console_wrapper=0
application/modify_resources=true
application/file_version="$Version.0"
application/product_version="$Version.0"
application/product_name="今晚，挤一挤"
application/file_description="Nobi Christmas Eve"

[preset.1]
name="Android"
platform="Android"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path="../unsigned.apk"
script_export_mode=2

[preset.1.options]
gradle_build/use_gradle_build=false
architectures/armeabi-v7a=true
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=true
version/code=$Revision
version/name="$Version"
package/unique_name="org.nobifriends.demo.christmaseve"
package/name="今晚，挤一挤"
package/signed=false
launcher_icons/adaptive_foreground_432x432="res://christmas/launcher_home.svg"
launcher_icons/adaptive_background_432x432="res://christmas/launcher_sky.svg"
launcher_icons/adaptive_monochrome_432x432="res://christmas/launcher_mono.svg"
screen/immersive_mode=true
screen/support_small=true
screen/support_normal=true
screen/support_large=true
screen/support_xlarge=true
permissions/internet=false
permissions/read_external_storage=false
permissions/write_external_storage=false
"@
    Write-DemoFile "$stage\export_presets.cfg" $presets
    Invoke-DemoEngine 'import' @('--editor','--import')
    Invoke-DemoEngine 'main_scene' @('--quit-after','4')
    if($Platform -ne 'Android'){
        $null=New-Item -ItemType Directory -Path "$work\Windows"
        Invoke-DemoEngine 'windows' @('--export-release','Windows',"$work\Windows\NobiEve.exe")
        if((Get-Item "$work\Windows\NobiEve.exe").Length -lt 1000000){throw 'Windows 产物不完整'}
        Compress-Archive -LiteralPath "$work\Windows\NobiEve.exe" -DestinationPath "$work\NobiEve-Windows-$Version.zip"
    }
    if($android){
        Invoke-DemoEngine 'android' @('--export-release','Android',"$work\unsigned.apk")
        $signer=Join-Path $tools.FullName 'lib/apksigner.jar'
        $keys=Join-Path $BuildHome 'signing'
        $keystore=Join-Path $keys 'eve.p12'
        $pass=Join-Path $keys 'eve.xml'
        if(!(Test-Path $keys)){$null=New-Item -ItemType Directory -Path $keys}
        if(!(Test-Path $keystore)){
            if(Test-Path $pass){throw '签名文件缺失，请恢复匹配的签名文件再继续'}
            $env:NOBI_DEMO_STORE_PASS=[Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
            (ConvertTo-SecureString $env:NOBI_DEMO_STORE_PASS -AsPlainText -Force) | Export-Clixml -LiteralPath $pass
            Invoke-PackageTool "$JavaHome\bin\keytool.exe" @('-genkeypair','-keystore',$keystore,'-storepass:env','NOBI_DEMO_STORE_PASS','-alias','eve','-storetype','PKCS12','-keyalg','RSA','-keysize','3072','-validity','10000','-dname','CN=Nobi Eve Demo')
        }else{
            $env:NOBI_DEMO_STORE_PASS=[Net.NetworkCredential]::new('',(Import-Clixml -LiteralPath $pass)).Password
        }
        $apk="$work\NobiEve-Android-$Version.apk"
        Invoke-PackageTool "$($tools.FullName)\zipalign.exe" @('-P','16','4',"$work\unsigned.apk","$work\aligned.apk")
        Invoke-PackageTool "$JavaHome\bin\java.exe" @('-jar',$signer,'sign','--ks',$keystore,'--ks-pass','env:NOBI_DEMO_STORE_PASS','--ks-key-alias','eve','--out',$apk,"$work\aligned.apk")
        Invoke-PackageTool "$JavaHome\bin\java.exe" @('-jar',$signer,'verify','--verbose',$apk)
        Invoke-PackageTool "$($tools.FullName)\zipalign.exe" @('-c','-P','16','4',$apk)
        & "$($tools.FullName)\aapt2.exe" dump badging $apk > "$work\manifest.txt"
        if($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath "$work\manifest.txt" -Pattern "package: name='org.nobifriends.demo.christmaseve'" -Quiet)){throw 'Android 包名不符'}
    }
    Get-ChildItem "$work\NobiEve-*" -File|Where-Object Extension -in '.apk','.zip'|Get-FileHash -Algorithm SHA256|ForEach-Object {"$($_.Hash)  $([IO.Path]::GetFileName($_.Path))"}|Set-Content "$work\SHA256.txt" -Encoding ascii
    "READY $work"
} finally {
    foreach($entry in $previous.GetEnumerator()){[Environment]::SetEnvironmentVariable($entry.Key,$entry.Value)}
}
