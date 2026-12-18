param([switch]$WideChapters)
$ErrorActionPreference='Stop'
$base='build/qa/fidelity-execution-baseline'
$review=if($WideChapters){"$base/wide-rest-review"}else{"$base/live-review"}
$target="$review/project"
$mode=if($WideChapters){'--wide-chapters'}else{'--paired-support'}
$bundle='tree_fidelity_candidate'
$art='assets/source/magic_tree/fidelity_v1'
if(!(Test-Path "$target/android")){
 flutter create --no-pub --project-name novel_app --platforms android,ios $target
 if($LASTEXITCODE){throw '复验工程生成失败'}
}
# 独立标识，不覆盖正式应用及静态包。
$android=Resolve-Path "$target/android/app/build.gradle.kts"
$ios=Resolve-Path "$target/ios/Runner.xcodeproj/project.pbxproj"
$gradle=[IO.File]::ReadAllText($android).Replace('applicationId = "com.example.novel_app"','applicationId = "com.easycreate.fidelity_live"')
$xcode=[IO.File]::ReadAllText($ios).Replace('com.example.novelApp','com.easycreate.fidelityLive')
if(!$gradle.Contains('applicationId = "com.easycreate.fidelity_live"') -or !$xcode.Contains('PRODUCT_BUNDLE_IDENTIFIER = com.easycreate.fidelityLive;')){throw '复验包标识不匹配'}
[IO.File]::WriteAllText($android,$gradle)
[IO.File]::WriteAllText($ios,$xcode)
$xml=Resolve-Path "$target/android/app/src/main/AndroidManifest.xml"
[IO.File]::WriteAllText($xml,[IO.File]::ReadAllText($xml).Replace('android:label="novel_app"','android:label="魔树阅读复验"'))
Copy-Item lib/* "$target/lib" -Recurse -Force
foreach($name in 'canopy','growth','sapling','late','bough','book_growth','live_crown','twigs','open_trunk','reading_probe','outline_reading','live_outline'){
 Copy-Item "tools/tree_scene/fidelity_$name.dart" "$target/lib"
}
Copy-Item pubspec.lock,assets/fonts/LXGWWenKaiLite-Medium.ttf $target
$spec=(Get-Content pubspec.yaml -Raw -Encoding utf8).Split("  assets:")[0]
$spec+="  shaders:`n    - shaders/fidelity_canopy.frag`n"
New-Item -ItemType Directory -Force "$target/shaders"|Out-Null
Copy-Item shaders/fidelity_canopy.frag "$target/shaders"
$spec+="  assets:`n    - tree_fidelity_candidate/`n  fonts:`n    - family: LXGWWenKai`n      fonts:`n        - asset: LXGWWenKaiLite-Medium.ttf"
node tools/tree_scene/scripts/export-fidelity-full-uv.mjs "$review/export" $mode
if($LASTEXITCODE){throw '导出失败'}
$source="$review/export/$bundle"
New-Item -ItemType Directory -Force "$target/$bundle"|Out-Null
# 高清阅读沿用母稿轮廓，保留七块木纹。疏冠和碎土单独留在导出目录作对照。
$manifest=if($WideChapters){'tree_branches.json'}else{'tree_soil.json'}
Copy-Item "$source/$manifest" "$target/$bundle/tree_soil.json"
$scene=Get-Content "$source/$manifest" -Raw -Encoding utf8|ConvertFrom-Json
foreach($page in $scene.pages){
 $file="$source/$($page.path)"
 if($page.path -eq 'master.png'){$file="$art/raw/mature-reference-cutout-v1.png"}
 if((Get-FileHash $file).Hash -ne $page.sha256){throw "纹理错误 $file"}
 Copy-Item $file "$target/$bundle/$($page.path)"
}
Copy-Item "$art/art_layout.json","$art/raw/plaque-support-sheet-v1.png" "$target/$bundle"
foreach($file in 'current_age_ports','sapling_sections','late_sections'){
 Copy-Item "$art/$file.json" "$target/$bundle"
}
$ages=(Get-Content "$art/current_age_ports.json" -Raw -Encoding utf8|ConvertFrom-Json).ages
foreach($i in 0,1){
 $name=@('seed','middle')[$i]
 $file="$art/"+$ages[$i].source
 if((Get-FileHash $file).Hash -ne $ages[$i].sha256){throw "生长源稿不符 $name"}
 Copy-Item $file "$target/$bundle/$name.png"
}
Copy-Item "$art/raw/young-low-right-bough-v1.png" "$target/$bundle/branch.png"
node tools/tree_scene/scripts/prepare-live-crowns.mjs
if($LASTEXITCODE){throw '冠层图集复核失败'}
Copy-Item "$base/mature-canopy-joint-audit/canopy.png","$base/mature-canopy-joint-audit/canopy.json" "$target/$bundle"
Copy-Item "$art/raw/mature-bare-candidate-v1.png" "$target/$bundle/bare.png"
Copy-Item tools/tree_scene/fidelity_review_app.dart "$target/lib/main.dart"
if($WideChapters){
 # 增量复验目录可能保留旧主干页，只让当前清单与生长入口的依赖进入安装包。
 $records=(Get-Content "$art/manifest.json" -Raw -Encoding utf8|ConvertFrom-Json).sources
 $openFiles=foreach($id in 'mature-open-lefttoe-v1','mature-open-righttoe-v1',
 'mature-open-west-v1','mature-open-east-v1','mature-open-neck-v1','mature-open-front-v1',
 'mature-open-high-v1','mature-open-low-v1','mature-open-core-v1','mature-open-trunk-v1','mature-open-upper-v1','mature-left-airy-v1','mature-right-sprays-v1','mature-right-fringe-v1'){
  $entry=$records|Where-Object id -eq $id
  $file="$art/$($entry.path)"
  if((Get-FileHash $file).Hash -ne $entry.sha256){throw "木干对照原画不符 $id"}
  Copy-Item $file "$target/$bundle/$id.png"
  "$id.png"
 }
 $files=@($scene.pages.path)+$openFiles+@(
  'tree_soil.json','art_layout.json','plaque-support-sheet-v1.png',
  'current_age_ports.json','sapling_sections.json','late_sections.json',
  'seed.png','middle.png','branch.png','canopy.png','canopy.json','bare.png'
 )
 $entries=($files|ForEach-Object {"    - $bundle/$_"}) -join "`n"
 $spec=$spec.Replace("    - $bundle/",$entries)
}
Set-Content "$target/pubspec.yaml" $spec -Encoding utf8
Push-Location $target
try{
 flutter pub get --offline
 if($LASTEXITCODE){throw '依赖准备失败'}
}finally{Pop-Location}
