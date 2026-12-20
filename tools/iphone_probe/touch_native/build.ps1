param([switch]$TestOnly, [switch]$Web, [switch]$Library, [string]$TargetPlatforms = 'android-arm64',
    [ValidateSet('profile','release')][string]$Mode = 'release')
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$folder = if ($Library) { 'library_six' } else { 'linked_six' }
$project = if ($Library) { 'tree_library' } else { 'tree_touch' }
$entry = if ($Library) { 'lib/probe/library.dart' } else { 'lib/probe/main.dart' }
$out = Join-Path $root "build/qa/iphone-rebuild/$folder"
$art = Join-Path $root 'tools/iphone_probe/touch'
if (!$env:ANDROID_HOME -and (Test-Path "$root/android/local.properties")) {
    $sdk = Select-String -LiteralPath "$root/android/local.properties" -Pattern '^sdk.dir=(.+)$'
    if ($sdk) { $env:ANDROID_HOME = $sdk.Matches[0].Groups[1].Value.Replace('\\','\') }
}
function Invoke-Flutter {
    & flutter @args
    if ($LASTEXITCODE) { throw "Flutter 执行失败：$args" }
}
if (!(Test-Path "$out/android")) {
    Invoke-Flutter create --no-pub '--platforms=android,ios,web' --org org.easycreate.review --project-name $project $out
}
Push-Location $out
try {
    # 复制原应用源码，保留启动、数据库、弹窗、速记和魔毯。单独的包名隔离试用数据。
    New-Item -ItemType Directory -Force lib/probe,assets/textures,assets/fonts,test | Out-Null
    Copy-Item "$root/lib/*" lib -Recurse -Force
    Copy-Item "$root/web/*" web -Recurse -Force
    Copy-Item "$root/pubspec.lock" . -Force
    # 原版钢笔长按会调用语音速记，沿用正式工程的权限声明和用途说明。
    $manifest = 'android/app/src/main/AndroidManifest.xml'
    $android = Get-Content $manifest -Raw
    if (!$android.Contains('android.permission.RECORD_AUDIO')) {
        $android = $android.Replace('<application', '<uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <application').Replace('<queries>', '<queries>
        <intent><action android:name="android.speech.RecognitionService"/></intent>')
        Set-Content $manifest $android -Encoding utf8 -NoNewline
    }
    $info = 'ios/Runner/Info.plist'
    $plist = Get-Content $info -Raw
    if (!$plist.Contains('NSMicrophoneUsageDescription')) {
        $usage = [regex]::Match((Get-Content "$root/$info" -Raw),
            '(?s)<key>NSMicrophoneUsageDescription</key>.*?<key>NSSpeechRecognitionUsageDescription</key>\s*<string>.*?</string>')
        if (!$usage.Success) { throw '未找到正式工程的语音权限说明' }
        Set-Content $info ($plist.Replace('<key>CFBundleDevelopmentRegion</key>', ($usage.Value + "`n`t<key>CFBundleDevelopmentRegion</key>"))) -Encoding utf8 -NoNewline
    }
    Copy-Item "$PSScriptRoot/source/*.dart" lib/probe -Force
    Copy-Item "$root/assets/textures/scroll_carpet" assets/textures -Recurse -Force
    Copy-Item "$root/assets/textures/starfield_4.jpg" assets/textures -Force
    if ($Library) {
        # 星球主界面的贴图、着色器与本机回环访问沿用原工程。包名仍由独立工程生成。
        Copy-Item "$root/assets/planet_scene","$root/assets/textures" assets -Recurse -Force
        Copy-Item "$root/shaders" . -Recurse -Force
        Copy-Item "$root/android/app/src/main/res/xml" android/app/src/main/res -Recurse -Force
        $manifestText = Get-Content "$root/$manifest" -Raw
        $manifestText.Replace('@mipmap/easy_create','@mipmap/ic_launcher').Replace('android:label="Easy Create"','android:label="永夜书库复验"') |
            Set-Content $manifest -Encoding utf8 -NoNewline
        (Get-Content "$root/$info" -Raw).Replace('<string>Easy Create</string>', '<string>永夜书库复验</string>') |
            Set-Content $info -Encoding utf8 -NoNewline
    }
    Copy-Item "$root/assets/fonts/EasyCreateChapter-*","$root/assets/fonts/CormorantGaramond-*" assets/fonts -Force
    foreach ($piece in 'six-base','six','sapling','soil') {
        Copy-Item "$root/assets/source/magic_tree/approved_mobile/$piece.png" assets -Force
    }
    Copy-Item "$root/assets/source/magic_tree/approved_mobile/branches" assets -Recurse -Force
    Copy-Item "$art/fonts/chapter.ttf","$art/fonts/chapter-han.ttf","$art/fonts/OFL.txt" assets -Force
    foreach ($name in 'window','probe','carpet_reuse','library') {
        $target = if ($name -eq 'probe') { 'widget' } else { $name }
        $test = Get-Content -Raw -LiteralPath "$PSScriptRoot/test/${name}_test.dart"
        $test.Replace('../source/', 'package:novel_app/probe/') |
            Set-Content -Encoding utf8 -NoNewline "test/${target}_test.dart"
    }
    # 复用根工程的包名、依赖版本和中英字体。试验只装载当前树图和原卷轴资源。
    $spec = Get-Content "$root/pubspec.yaml" -Raw
    $assets = $spec.IndexOf('  assets:')
    $fonts = $spec.IndexOf('  fonts:', $assets)
    if ($assets -lt 0 -or $fonts -le $assets) { throw '无法定位应用素材和字体清单' }
    $scene = @'
  assets:
    - assets/six-base.png
    - assets/six.png
    - assets/branches/
    - assets/sapling.png
    - assets/soil.png
    - assets/OFL.txt
    - assets/textures/scroll_carpet/
    - assets/textures/starfield_4.jpg
    - assets/fonts/EasyCreateChapter-OFL.txt
    - assets/fonts/CormorantGaramond-OFL.txt
  fonts:
    - family: ChapterSong
      fonts:
        - asset: assets/chapter.ttf
          weight: 600
    - family: ChapterSongHan
      fonts:
        - asset: assets/chapter-han.ttf
          weight: 600
'@
    if ($Library) {
        $scene = $scene.Replace('    - assets/textures/starfield_4.jpg', @'
    - assets/textures/
    - assets/planet_scene/
    - assets/planet_scene/textures/
    - assets/planet_scene/standins/
'@).Replace('    - assets/fonts/CormorantGaramond-OFL.txt', @'
    - assets/fonts/CormorantGaramond-OFL.txt
  shaders:
    - shaders/planet.frag
    - shaders/nebula.frag
'@)
    }
    ($spec.Substring(0, $assets) + $scene + $spec.Substring($fonts + '  fonts:'.Length)) |
        Set-Content -Encoding utf8 -NoNewline pubspec.yaml
    Invoke-Flutter pub get --offline
    if ($Web) {
        Invoke-Flutter build web --release --no-pub --no-web-resources-cdn --pwa-strategy=none "--target=$entry" "--output=$out/build/review-web"
        New-Item -ItemType Directory -Force build/web | Out-Null
        Copy-Item 'build/review-web/*' build/web -Recurse -Force
    } else {
        Invoke-Flutter test --no-pub -r expanded
        if (!$TestOnly) { Invoke-Flutter build apk "--$Mode" --no-pub "--target=$entry" "--target-platform=$TargetPlatforms" }
    }
} finally { Pop-Location }
