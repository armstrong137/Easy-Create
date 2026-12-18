param(
 [Parameter(Mandatory)][string]$Apk,
 [string]$BuildTools='C:/src/android-sdk/build-tools/36.0.0'
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$apkPath=(Resolve-Path -LiteralPath $Apk).Path
$project=Join-Path (Split-Path $apkPath) 'project'
$bundle='tree_fidelity_candidate'
$prefix="assets/flutter_assets/$bundle/"
$signature=& "$BuildTools/apksigner.bat" verify --verbose --print-certs $apkPath
if($LASTEXITCODE -or !($signature -match '^Verified using v2 scheme .*: true$')){throw 'APK v2 签名验证失败'}
$package=& "$BuildTools/aapt.exe" dump badging $apkPath
if($LASTEXITCODE -or !($package -match "^package: name='com\.easycreate\.fidelity_live'")){throw '复验应用标识不符'}
$pages=(Get-Content "$project/$bundle/tree_soil.json" -Raw -Encoding utf8|ConvertFrom-Json).pages
$expected=@($pages.path)+@(
 'mature-open-lefttoe-v1.png','mature-open-righttoe-v1.png',
 'mature-open-west-v1.png','mature-open-east-v1.png','mature-open-neck-v1.png','mature-open-front-v1.png',
 'mature-open-high-v1.png','mature-open-low-v1.png','mature-open-core-v1.png','mature-open-trunk-v1.png','mature-open-upper-v1.png','mature-left-airy-v1.png','mature-right-sprays-v1.png','mature-right-fringe-v1.png',
 'tree_soil.json','art_layout.json','plaque-support-sheet-v1.png',
 'current_age_ports.json','sapling_sections.json','late_sections.json',
 'seed.png','middle.png','branch.png','canopy.png','canopy.json','bare.png'
)
$zip=[IO.Compression.ZipFile]::OpenRead($apkPath)
try{
 $actual=@(foreach($entry in $zip.Entries){
  if($entry.FullName.StartsWith($prefix,[StringComparison]::Ordinal)){$entry.FullName.Substring($prefix.Length)}
 })
 $diff=Compare-Object $expected $actual -CaseSensitive
 if($diff){throw "复验资源清单不符 $($diff.InputObject -join ', ')"}
 $hashes=[ordered]@{}
 foreach($name in $expected+'LXGWWenKaiLite-Medium.ttf'){
  $file=if($name.EndsWith('.ttf')){$name}else{"$bundle/$name"}
  $stream=$zip.GetEntry("assets/flutter_assets/$file").Open()
  try{$hash=(Get-FileHash -InputStream $stream -Algorithm SHA256).Hash.ToLowerInvariant()}
  finally{$stream.Dispose()}
  if($hash -ne (Get-FileHash -LiteralPath "$project/$file").Hash){throw "与复验工程不一致 $file"}
  $hashes[$name]=$hash
 }
 foreach($page in $pages){
  if($hashes[$page.path] -ne $page.sha256){throw "与纹理清单不一致 $($page.path)"}
 }
 foreach($file in 'assets/flutter_assets/shaders/fidelity_canopy.frag','lib/arm64-v8a/libapp.so'){
  if(!$zip.GetEntry($file).Length){throw "缺少编译产物 $file"}
 }
 [ordered]@{
  apk=(Split-Path $apkPath -Leaf)
  sha256=(Get-FileHash $apkPath).Hash
  package=($package -match '^package:')[0]
  signature=($signature -match '^Verified using v2 scheme|^Signer #1 certificate SHA-256 digest:')
  files=$hashes
 }|ConvertTo-Json -Depth 4
}finally{$zip.Dispose()}
