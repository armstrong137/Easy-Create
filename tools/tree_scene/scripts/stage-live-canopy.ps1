$ErrorActionPreference='Stop'
$base='build/qa/fidelity-execution-baseline'
$old="$base/mobile-component-review-full-uv/project"
$out="$base/mobile-live-canopy/project"
$source='assets/source/magic_tree/fidelity_v1'
node tools/tree_scene/scripts/prepare-live-crowns.mjs
if($LASTEXITCODE){throw '树冠复核失败'}
foreach($folder in 'lib','tree','shaders'){
 New-Item -Type Directory -Force "$out/$folder"|Out-Null
}
foreach($platform in 'android','ios'){
 if(!(Test-Path "$out/$platform")){Copy-Item "$old/$platform" $out -Recurse -Exclude '.gradle','.kotlin','ephemeral','build'}
}
$android="$out/android/app/build.gradle.kts"
$ios="$out/ios/Runner.xcodeproj/project.pbxproj"
foreach($file in $android,$ios){
 $path=Resolve-Path $file
 [IO.File]::WriteAllText($path,[IO.File]::ReadAllText($path).Replace('com.easycreate.fidelity_g1candidate','com.easycreate.fidelity_live_canopy').Replace('com.easycreate.fidelityG1Candidate','com.easycreate.fidelityLiveCanopy'))
}
Copy-Item tools/tree_scene/fidelity_live_preview.dart "$out/lib/main.dart"
foreach($file in 'growth','bough','sapling','late','live_crown'){
 Copy-Item "lib/presentation/outline/tree_scene/fidelity/fidelity_$file.dart" "$out/lib"
}
Copy-Item shaders/fidelity_canopy.frag "$out/shaders"
foreach($file in 'current_age_ports','sapling_sections','late_sections'){
 Copy-Item "$source/$file.json" "$out/tree"
}
$ages=(Get-Content "$source/current_age_ports.json" -Encoding UTF8 -Raw|ConvertFrom-Json).ages
foreach($i in 0..2){
 $age=@('seed','middle','mature')[$i]
 $image="$source/"+$ages[$i].source
 if((Get-FileHash $image).Hash -ne $ages[$i].sha256){throw "源稿变更 $age"}
 Copy-Item $image "$out/tree/$age.png"
}
Copy-Item "$source/raw/young-low-right-bough-v1.png" "$out/tree/branch.png"
Copy-Item "$source/raw/mature-bare-candidate-v1.png" "$out/tree/bare.png"
foreach($i in 1,2){
 $atlas=@('','midAtlas','endAtlas')[$i]
 $dir=@('','middle-canopy-joint-audit-aligned','mature-canopy-joint-audit')[$i]
 if((Get-Content "$base/$dir/canopy.json" -Raw|ConvertFrom-Json).masterSha256 -ne $ages[$i].sha256){throw '图集母稿不匹配'}
 foreach($ext in 'json','png'){
  Copy-Item "$base/$dir/canopy.$ext" "$out/tree/$atlas.$ext"
 }
}
@'
name: novel_app
publish_to: none
environment:
  sdk: ^3.12.2
dependencies:
  flutter:
    sdk: flutter
flutter:
  uses-material-design: true
  assets:
    - tree/
  shaders:
    - shaders/fidelity_canopy.frag
'@ |Set-Content "$out/pubspec.yaml" -Encoding utf8
