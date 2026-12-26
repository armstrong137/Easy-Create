# 在 Windows 上用 Android 构建工具核对同一版本的三个交付包。
param(
  [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{7,40}$')][string]$Id,
  [string]$Directory=(Join-Path $PSScriptRoot '../build/qa/delivery'),
  [string]$BuildTools=(Join-Path $env:ANDROID_HOME 'build-tools/36.0.0')
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $Directory).Path
$bt=(Resolve-Path -LiteralPath $BuildTools).Path
$apk=Join-Path $root "Easy-Create-$Id.apk"
$web=Join-Path $root "Easy-Create-Web-$Id.zip"
$src=Join-Path $root "Easy-Create-Source-$Id.zip"
function Read-ZipSha($archive,[string]$name) {
  $item=$archive.GetEntry($name)
  if(!$item -or $item.Length -lt 1){throw "缺少 $name"}
  $stream=$item.Open()
  try { (Get-FileHash -Algorithm SHA256 -InputStream $stream).Hash } finally { $stream.Dispose() }
}
$a=[System.IO.Compression.ZipFile]::OpenRead($apk)
$w=[System.IO.Compression.ZipFile]::OpenRead($web)
$s=[System.IO.Compression.ZipFile]::OpenRead($src)
try {
  $images=@($s.Entries |Where-Object { $_.FullName.StartsWith('assets/tree_scene/fidelity/') -and $_.Length -gt 0 })
  if($images.Count -ne 37){throw '高清素材数量异常'}
  $files=@($images.FullName)+@('assets/fonts/LXGWWenKaiLite-Medium.ttf','assets/fonts/CormorantGaramond-SemiBoldItalic.ttf','assets/planet_scene/index.html','assets/textures/scroll_carpet/scroll_collapsed.png','assets/textures/scroll_carpet/scroll_full.png','assets/textures/scroll_carpet/scroll_parchment.png')
  foreach($name in $files) {
    $expected=Read-ZipSha $s $name
    if((Read-ZipSha $a "assets/flutter_assets/$name") -ne $expected -or (Read-ZipSha $w "assets/$name") -ne $expected){throw "资源哈希不同 $name"}
  }
  foreach($name in 'fidelity_canopy','planet','nebula') {
    $null=Read-ZipSha $a "assets/flutter_assets/shaders/$name.frag"
    $null=Read-ZipSha $w "assets/shaders/$name.frag"
  }
  foreach($name in 'drift_worker.js','sqlite3.wasm','index.html','flutter_bootstrap.js','main.dart.js','canvaskit/canvaskit.wasm') { $null=Read-ZipSha $w $name }
  foreach($name in 'lib/main.dart','pubspec.yaml','pubspec.lock','ios/Runner/Info.plist','ios/Runner.xcodeproj/project.pbxproj','ios/Runner.xcworkspace/contents.xcworkspacedata','lib/data/database/app_database.g.dart') {$null=Read-ZipSha $s $name}
  foreach($name in 'icons/easy-create-192.png','icons/easy-create-512.png','easy-create.png') {
    if((Read-ZipSha $s "web/$name") -ne (Read-ZipSha $w $name)){throw "Web 图标不同 $name"}
  }
  $null=Read-ZipSha $s 'ios/Runner/Assets.xcassets/EasyCreate.appiconset/Icon-App-1024x1024@1x.png'
  $null=Read-ZipSha $s 'assets/source/branding/easy-create-open-book.png'
  "同源一致 $($files.Count) 项，含 37 份高清文件、两款字体、星球入口和三张卷轴。三种着色器、SQLite、Worker、CanvasKit 和 iOS 主工程已查。"
} finally { $a.Dispose();$w.Dispose();$s.Dispose() }
$cert=& "$bt/apksigner.bat" verify --verbose --print-certs $apk
if($LASTEXITCODE -or !($cert -match 'v2 scheme .*true')) {throw 'APK 签名核验失败'}
$cert|Select-String 'v2 scheme|certificate DN'|ForEach-Object Line
# Windows 版 aapt 无法直接读取含中文的绝对路径，只传交付包文件名。
Push-Location -LiteralPath $root
try {
  $badging=& "$bt/aapt.exe" dump badging ([IO.Path]::GetFileName($apk))
  if($LASTEXITCODE){throw '未能读取 APK 清单'}
} finally { Pop-Location }
if(!($badging -match "^package: name='com\.easycreate\.novel_app'") -or !($badging -match "^application-label:'Easy Create'")){throw '入口名称或包名异常'}
foreach($abi in 'arm64-v8a','armeabi-v7a','x86_64'){
  if(!($badging -match "^native-code:.*'$abi'")){throw "未找到目标架构 $abi"}
}
foreach($permission in 'INTERNET','RECORD_AUDIO') {
  if(!($badging -match "uses-permission: name='android.permission.$permission'")){throw "缺少 $permission"}
}
$badging|Select-String '^package:|^application-label:|^uses-permission:.*INTERNET|^uses-permission:.*RECORD_AUDIO|^native-code:|^application-icon-' |ForEach-Object Line
Get-FileHash -Algorithm SHA256 -LiteralPath $apk,$web,$src|ForEach-Object {"$($_.Hash)  $([IO.Path]::GetFileName($_.Path))"}|Tee-Object -FilePath "$root/SHA256-$Id.txt"
