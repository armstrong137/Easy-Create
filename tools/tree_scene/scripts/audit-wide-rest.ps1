param([switch]$IsolateSampling)
$ErrorActionPreference='Stop'
$root='build/qa/wide-rest'
$out="$root/strict"
$failed=@()
# 先跑实际四牌镜头，防止误读上次失败前残留的图片。
$defines=@()
if($IsolateSampling){$defines+='--dart-define=TREE_ISOLATE_SAMPLING=true'}
flutter test --no-pub -r expanded @defines tools/tree_scene/fidelity_wide_rest_test.dart
if($LASTEXITCODE){throw '四牌静态采集失败'}
$cases=@('native')
foreach($w in 360,430,900){
  $cases+="$w-3x-overview","$w-3x-near"
}
foreach($key in $cases){
  $pairs=@(@{name='rest';a='master';b='layers'})
  if($key -ne 'native'){
    $pairs+=@{name='detail';a='base';b='scene'},@{name='alpha';a='transparent-base';b='transparent-scene'}
  }
  # 同源四牌单独比较，保留开关高清补绘的全部旧项。
  if($key -like '*-near'){
    $pairs+=@{name='same-source';a='direct';b='scene'},@{name='same-source-alpha';a='transparent-direct';b='transparent-scene'}
  }
  if($IsolateSampling -and $key -like '*-near'){
    foreach($prefix in '','transparent-'){
      $pairs+=@{name="${prefix}resampling";a="${prefix}base";b="${prefix}control"},
              @{name="${prefix}texture";a="${prefix}control";b="${prefix}scene"}
    }
  }
  foreach($pair in $pairs){
    $id="$key-$($pair.name)"
    $limits=@()
    if($pair.name -ne 'rest'){
      $limits=@('--foreground-mask',"$root/$key-transparent-base.png",'--interior-alpha',248,'--max-error',2,'--p99-error',1,'--max-contour-error',1)
    }
    $folder=if($pair.name -match 'resampling|texture'){"$root/isolation"}else{$out}
    $json=node tools/tree_scene/scripts/compare-fidelity-png.mjs "$root/$key-$($pair.a).png" "$root/$key-$($pair.b).png" --out "$folder/$id" @limits
    if(!$json){throw "无法比较 $id"}
    $result=$json|ConvertFrom-Json
    if(!$result.passed){$failed+=$id}
    Write-Output "$id 通过=$($result.passed) 最大=$($result.maxError) 内部P99=$($result.internalP99Error) 轮廓=$($result.contourError)"
  }
}
if($failed.Count){throw "静态对照未通过 $($failed -join ', ')"}
