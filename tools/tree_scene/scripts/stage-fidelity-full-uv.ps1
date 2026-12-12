$ErrorActionPreference='Stop'
# 从冻结复验包继承两龄分层、补绘与平台壳，幼苗和组件使用当前工作树。
$base='build/qa/fidelity-execution-baseline'
$source="$base/mobile-component-review-short-landscape/project"
$target="$base/mobile-component-review-full-uv/project"
$scene='lib/presentation/outline/tree_scene'
$art='assets/source/magic_tree/fidelity_v1'
New-Item -Type Directory -Force "$target/$scene"|Out-Null
foreach($item in 'android','ios','assets','tree_fidelity_candidate','tree_fidelity_middle','LXGWWenKaiLite-Medium.ttf','pubspec.yaml','pubspec.lock'){
 if($item -in 'ios','android' -and (Test-Path "$target/$item")){continue}
 Copy-Item "$source/$item" $target -Recurse -Force -Exclude '.gradle','.kotlin','ephemeral','build'
}
Copy-Item tools/tree_scene/fidelity_candidate_preview.dart "$target/lib/main.dart"
Copy-Item tools/tree_scene/fidelity_candidate_query_*.dart "$target/lib"
Copy-Item "$scene/illustrated_art_*.dart" "$target/$scene"
node tools/tree_scene/scripts/export-fidelity-reference-candidate.mjs "$base/full-uv-export" --layered
if ($LASTEXITCODE) {throw '导出失败'}
New-Item -Type Directory -Force "$target/tree_fidelity_seedling"|Out-Null
Copy-Item "$base/full-uv-export/seedling/*" "$target/tree_fidelity_seedling"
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
