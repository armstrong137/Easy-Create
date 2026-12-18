param([string]$target,[switch]$PairedSupport)
if(!$target){
 $name=if($PairedSupport){"paired-review"}else{"mobile-component-review-full-uv"}
 $target="build/qa/fidelity-execution-baseline/$name/project"
}
$ErrorActionPreference='Stop'
$scene='lib/presentation/outline/tree_scene'
$art='assets/source/magic_tree/fidelity_v1'
# 仅在空白平台目录生成 Flutter 外壳，复验包与正式应用使用不同的标识。
if(!(Test-Path "$target/android") -and !(Test-Path "$target/ios")){
 flutter create --no-pub --project-name novel_app --platforms android,ios $target
 if($LASTEXITCODE){throw '平台工程生成失败'}
}
$android=Resolve-Path "$target/android/app/build.gradle.kts"
$ios=Resolve-Path "$target/ios/Runner.xcodeproj/project.pbxproj"
$gradle=[IO.File]::ReadAllText($android).Replace('applicationId = "com.example.novel_app"','applicationId = "com.easycreate.fidelity_g1candidate"')
$xcode=[IO.File]::ReadAllText($ios).Replace('com.example.novelApp','com.easycreate.fidelityG1Candidate')
if(!$gradle.Contains('applicationId = "com.easycreate.fidelity_g1candidate"') -or !$xcode.Contains('PRODUCT_BUNDLE_IDENTIFIER = com.easycreate.fidelityG1Candidate;')){throw '复验包标识不匹配'}
[IO.File]::WriteAllText($android,$gradle)
[IO.File]::WriteAllText($ios,$xcode)
New-Item -Type Directory -Force "$target/$scene"|Out-Null
Copy-Item "$PSScriptRoot/fidelity-full-uv.pubspec.yaml" "$target/pubspec.yaml"
Copy-Item assets/fonts/LXGWWenKaiLite-Medium.ttf $target
foreach($file in 'assets/source/magic_tree/references/树形正视图.png',"$art/raw/mature-master-v2.png","$art/raw/seedling-source-v2.png"){
 New-Item -Type Directory -Force (Split-Path "$target/$file")|Out-Null
 Copy-Item $file "$target/$file"
}
Copy-Item tools/tree_scene/fidelity_candidate_preview.dart "$target/lib/main.dart"
Copy-Item tools/tree_scene/fidelity_candidate_query_*.dart "$target/lib"
Copy-Item "$scene/illustrated_art_*.dart" "$target/$scene"
$options = @(if($PairedSupport){"--paired-support"})
node tools/tree_scene/scripts/export-fidelity-full-uv.mjs $target @options
if ($LASTEXITCODE){throw "导出失败"}
$ages=(Get-Content "$art/current_age_ports.json" -Encoding utf8 -Raw|ConvertFrom-Json).ages
foreach($i in 0..2){
 $bundle=@('seedling','middle','candidate')[$i]
 $dir="$target/tree_fidelity_$bundle"
 $m=Get-Content "$dir/tree_art.json" -Raw|ConvertFrom-Json
 $raw="$art/"+$ages[$i].source
 if((Get-FileHash $raw).Hash -ne $m.masterSha256){throw "母稿不一致 $bundle"}
 if($i -gt 0){Copy-Item $raw "$dir/master.png"}
 foreach($page in $m.pages){
 if((Get-FileHash "$dir/$($page.path)").Hash -ne $page.sha256){throw "纹理错误 $($page.id)"}
 }
}
