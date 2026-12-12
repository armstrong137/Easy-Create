param(
  [string]$Root = (Join-Path $PSScriptRoot '../../../build/qa/fidelity-execution-baseline'),
  [string]$ApkSigner = 'C:/src/android-sdk/build-tools/36.0.0/apksigner.bat'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$base = (Resolve-Path -LiteralPath $Root).Path
$apkPrefix = 'assets/flutter_assets/'

function Get-ZipHashes($zip, [string]$prefix = '') {
  $hashes = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
  foreach ($entry in $zip.Entries) {
    if (!$entry.Name -or !$entry.FullName.StartsWith($prefix, [StringComparison]::Ordinal)) { continue }
    $name = $entry.FullName.Substring($prefix.Length)
    if ($name -match '^/|(^|/)\.\.(/|$)|\\') { throw "归档路径异常 $name" }
    $stream = $entry.Open()
    try { $hashes.Add($name, (Get-FileHash -InputStream $stream).Hash.ToLowerInvariant()) }
    finally { $stream.Dispose() }
  }
  return ,$hashes
}

$specs = @(
  @{ Id = 'G0'; Dir = 'android-g0-capture-controls'; Apk = 'G0-capture-controls.apk'; Zip = 'G0-capture-controls-source-utf8.zip'; Minimum = 110 },
  @{ Id = 'G1-original'; Dir = 'mobile-component-review-middle-layers'; Apk = 'G1-component-review.apk'; Zip = 'G1-middle-layers-source.zip'; Minimum = 28 },
  @{ Id = 'G1-root-color'; Dir = 'mobile-component-review-root-native-color'; Apk = 'G1-component-review.apk'; Zip = 'G1-root-native-color-source-utf8.zip'; Minimum = 28 },
  @{ Id = 'G1-middle-v3'; Dir = 'mobile-component-review-middle-v3-material'; Apk = 'G1-component-review.apk'; Zip = 'G1-middle-v3-material-source-utf8.zip'; Minimum = 33 },
  @{ Id = 'G1-middle-trunk'; Dir = 'mobile-component-review-middle-v3-trunk'; Apk = 'G1-component-review.apk'; Zip = 'G1-middle-v3-trunk-source-utf8.zip'; Minimum = 34 },
  @{ Id = 'G1-mature-side-roots'; Dir = 'mobile-component-review-mature-side-roots'; Apk = 'G1-component-review.apk'; Zip = 'G1-mature-side-roots-source-utf8.zip'; Minimum = 36 },
  @{ Id = 'G1-lower-wood'; Dir = 'mobile-component-review-lower-wood'; Apk = 'G1-component-review.apk'; Zip = 'G1-lower-wood-source-utf8.zip'; Minimum = 38 },
  @{ Id = 'G1-root-neck-half'; Dir = 'mobile-component-review-root-neck-half'; Apk = 'G1-component-review.apk'; Zip = 'G1-root-neck-half-source-utf8.zip'; Minimum = 38 },
  @{ Id = 'G1-short-landscape'; Dir = 'mobile-component-review-short-landscape'; Apk = 'G1-component-review.apk'; Zip = 'G1-short-landscape-source-utf8.zip'; Minimum = 38 }
)
$reports = @()
$resources = @{}
$shortLandscapeInputs = @{}
foreach ($spec in $specs) {
  $apkPath = Join-Path $base "$($spec.Dir)/$($spec.Apk)"
  $zipPath = Join-Path $base "$($spec.Dir)/$($spec.Zip)"
  $signing = & $ApkSigner verify --verbose $apkPath 2>&1
  if ($LASTEXITCODE -ne 0 -or !($signing -match 'Verified using v2 scheme.*true')) {
    throw "$($spec.Id) APK 签名校验失败"
  }
  $apk = [IO.Compression.ZipFile]::OpenRead($apkPath)
  $ios = [IO.Compression.ZipFile]::OpenRead($zipPath)
  try {
    foreach ($name in 'libapp.so', 'libflutter.so') {
      if (!$apk.GetEntry("lib/arm64-v8a/$name")) { throw "$($spec.Id) 缺 ARM64 $name" }
    }
    foreach ($name in 'pubspec.yaml', 'lib/main.dart', 'ios/Runner.xcodeproj/project.pbxproj') {
      if (!$ios.GetEntry($name)) { throw "$($spec.Id) 缺源码入口 $name" }
    }
    $apkAssets = Get-ZipHashes $apk $apkPrefix
    $source = Get-ZipHashes $ios
    if ($spec.Id -in @('G1-root-neck-half', 'G1-short-landscape')) {
      $arm64 = Get-ZipHashes $apk 'lib/arm64-v8a/'
      $shortLandscapeInputs[$spec.Id] = @{ Source = $source; App = $arm64['libapp.so'] }
    }
    $sourceCandidates = @($source.Keys | Where-Object {
      $_ -match '^tree_fidelity_[^/]+/|\.ttf$' -or ($_ -match '^assets/' -and $apkAssets.ContainsKey($_))
    })
    foreach ($name in $sourceCandidates) {
      if (!$apkAssets.ContainsKey($name) -or $apkAssets[$name] -ne $source[$name]) {
        throw "$($spec.Id) 双端资产不同或缺失 $name"
      }
    }
    if ($sourceCandidates.Count -lt $spec.Minimum) { throw "$($spec.Id) 双端素材不全" }
    $resources[$spec.Id] = $apkAssets
    $reports += [pscustomobject]@{
      id = $spec.Id
      androidSha256 = (Get-FileHash -LiteralPath $apkPath).Hash.ToLowerInvariant()
      iphoneSourceSha256 = (Get-FileHash -LiteralPath $zipPath).Hash.ToLowerInvariant()
      checkedSourceAssets = $sourceCandidates.Count
      apkFlutterAssets = $apkAssets.Count
    }
  } finally {
    $apk.Dispose()
    $ios.Dispose()
  }
}

$original = $resources['G1-original']
$candidate = $resources['G1-root-color']
$names = @($original.Keys) + @($candidate.Keys)
$changed = @($names | Sort-Object -Unique | Where-Object {
  !$original.ContainsKey($_) -or !$candidate.ContainsKey($_) -or $original[$_] -ne $candidate[$_]
})
$expected = @('tree_fidelity_candidate/root-neck-detail.png', 'tree_fidelity_candidate/tree_art.json')
if (Compare-Object $expected $changed) { throw "G1 对照包差异超出根颈页及清单：$changed" }

$middle = $resources['G1-middle-v3']
$middleChanged = @((@($candidate.Keys) + @($middle.Keys)) | Sort-Object -Unique | Where-Object {
  !$candidate.ContainsKey($_) -or !$middle.ContainsKey($_) -or $candidate[$_] -ne $middle[$_]
})
$middleExpected = @(
  'AssetManifest.bin', 'tree_fidelity_middle/tree_art.json', 'tree_fidelity_middle/lower-left.png',
  'tree_fidelity_middle/join-support.png', 'tree_fidelity_middle/join-native-detail.png'
)
if (Compare-Object $middleExpected $middleChanged) { throw "中龄复验包变更不符：$middleChanged" }
if ($middle['tree_fidelity_middle/tree_art.json'] -ne '914e58aa8f37ab9657bcbf99dffeab7ddd8bdccf6f329f6c198bec85cacdfcec') {
  throw '中龄复验包未使用三龄桌面联审清单'
}

$trunk = $resources['G1-middle-trunk']
$trunkChanged = @((@($middle.Keys) + @($trunk.Keys)) | Sort-Object -Unique | Where-Object {
  !$middle.ContainsKey($_) -or !$trunk.ContainsKey($_) -or $middle[$_] -ne $trunk[$_]
})
$trunkExpected = @('AssetManifest.bin', 'tree_fidelity_middle/tree_art.json', 'tree_fidelity_middle/middle-lower-trunk-detail.png')
if (Compare-Object $trunkExpected $trunkChanged) { throw "中龄主干复验包变更不符：$trunkChanged" }
if ($trunk['tree_fidelity_middle/tree_art.json'] -ne '8b49d1b96a3813d17eae3a373c850545afb8b59b99a059a252a79dd089811c19' -or
    $trunk['tree_fidelity_middle/middle-lower-trunk-detail.png'] -ne '68b2ca434a502872df5a63a421f0d73df165c87c81e4f6477dfc7e8572c9e4f9') {
  throw '主干复验包与已复拍候选不一致'
}

$roots = $resources['G1-mature-side-roots']
$rootHashes = @{
  'tree_fidelity_candidate/tree_art.json' = 'cd14d21c4a691bd7b37e909a9dc48b9ad8c980f171f6b32958115b68326d4327'
  'tree_fidelity_candidate/mature-left-root-current-detail.png' = 'd228833ce87128891c06f78e5d6c283102a7fc81cb09cc6a073190c34ab36454'
  'tree_fidelity_candidate/mature-right-root-current-detail.png' = '0de254519b03b27c7a8e72c91dc0307ea377573435e556017ddde5010af415db'
}
$rootsChanged = @((@($trunk.Keys) + @($roots.Keys)) | Sort-Object -Unique | Where-Object {
  !$trunk.ContainsKey($_) -or !$roots.ContainsKey($_) -or $trunk[$_] -ne $roots[$_]
})
if (Compare-Object (@('AssetManifest.bin') + @($rootHashes.Keys)) $rootsChanged) {
  throw "成熟侧根复验包变更不符：$rootsChanged"
}
foreach ($name in $rootHashes.Keys) {
  if ($roots[$name] -ne $rootHashes[$name]) { throw "成熟侧根复验资产哈希不符 $name" }
}

$lower = $resources['G1-lower-wood']
$lowerHashes = @{
  'tree_fidelity_middle/tree_art.json' = '219233e7713f872e6cc03b5f68376e92a62041292cd6a92cbaf9ba1366822de8'
  'tree_fidelity_middle/middle-current-root-plate-detail.png' = '06ddd4596a1a96f63c450b0ef7c12b0e62dd192c7f7b5a476c58d84d890f244b'
  'tree_fidelity_candidate/tree_art.json' = '777ee919f2f39da06bd9dc875e8801979faea29af60e1ddb37810ead80c8ee6a'
  'tree_fidelity_candidate/mature-lower-trunk-detail.png' = '159c81d7e3d8ebfc2bd0f21b13e06367176ffce04e4e9a2f2d791b159210312d'
}
$lowerChanged = @((@($roots.Keys) + @($lower.Keys)) | Sort-Object -Unique | Where-Object {
  !$roots.ContainsKey($_) -or !$lower.ContainsKey($_) -or $roots[$_] -ne $lower[$_]
})
if (Compare-Object (@('AssetManifest.bin') + @($lowerHashes.Keys)) $lowerChanged) {
  throw "两龄下部木纹复验包变更不符：$lowerChanged"
}
foreach ($name in $lowerHashes.Keys) {
  if ($lower[$name] -ne $lowerHashes[$name]) { throw "两龄下部木纹复验资产哈希不符 $name" }
}

$half = $resources['G1-root-neck-half']
$halfHashes = @{
  'tree_fidelity_candidate/tree_art.json' = '3cc12ac913fce179f571a640d7a65a866a1bbe11220455f975f9cded67e1adb8'
  'tree_fidelity_candidate/root-neck-detail.png' = 'f7edb3c995265aed432fd7003507b261d6b9db34dc87ecc576a3d527e3e9c32f'
}
$halfChanged = @((@($lower.Keys) + @($half.Keys)) | Sort-Object -Unique | Where-Object {
  !$lower.ContainsKey($_) -or !$half.ContainsKey($_) -or $lower[$_] -ne $half[$_]
})
if (Compare-Object @($halfHashes.Keys) $halfChanged) { throw "半强度根颈复验包变更不符：$halfChanged" }
foreach ($name in $halfHashes.Keys) {
  if ($half[$name] -ne $halfHashes[$name]) { throw "半强度根颈复验资产哈希不符 $name" }
}

$short = $resources['G1-short-landscape']
$shortChanged = @((@($half.Keys) + @($short.Keys)) | Sort-Object -Unique | Where-Object {
  !$half.ContainsKey($_) -or !$short.ContainsKey($_) -or $half[$_] -ne $short[$_]
})
if ($shortChanged.Count) { throw "短横屏复验包素材有变更：$shortChanged" }
$oldSource = $shortLandscapeInputs['G1-root-neck-half'].Source
$newSource = $shortLandscapeInputs['G1-short-landscape'].Source
$sourceChanged = @((@($oldSource.Keys) + @($newSource.Keys)) | Sort-Object -Unique | Where-Object {
  !$oldSource.ContainsKey($_) -or !$newSource.ContainsKey($_) -or $oldSource[$_] -ne $newSource[$_]
})
$shortComponent = 'lib/presentation/outline/tree_scene/illustrated_art_asset.dart'
if ((Compare-Object @('README.md', $shortComponent) $sourceChanged) -or
    $newSource[$shortComponent] -ne '701a9f7c46f033eb144ef8b6986fea2363f3bc5622d6be2a926c40b8aa65c50f' -or
    $shortLandscapeInputs['G1-short-landscape'].App -eq $shortLandscapeInputs['G1-root-neck-half'].App) {
  throw "短横屏复验源码或 Android 应用二进制不符：$sourceChanged"
}

$webDir = Join-Path $base 'latest-reference-comparison-web/root-native-color-full-review'
$rows = @(Get-Content -LiteralPath (Join-Path $webDir 'audit.json') -Raw | ConvertFrom-Json)
$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$requiredShots = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($size in '430-932', '932-430', '900-1280') {
  [void]$requiredShots.Add("$size-seedling-overview.png")
  foreach ($age in 'middle', 'mature') {
    foreach ($view in 'overview', 'reading', 'upper-chapter', 'upper-section') {
      [void]$requiredShots.Add("$size-$age-$view.png")
    }
  }
}
$webAssets = 0
foreach ($row in $rows) {
  if (!$seen.Add($row.png) -or $row.png -ne "$($row.w)-$($row.h)-$($row.age)-$($row.view).png") {
    throw "桌面截图索引异常 $($row.png)"
  }
  $actual = (Get-FileHash -LiteralPath (Join-Path $webDir $row.png)).Hash.ToLowerInvariant()
  if ($actual -ne $row.sha) { throw "桌面截图哈希不符 $($row.png)" }
  foreach ($asset in $row.assets.PSObject.Properties) {
    $name = $asset.Name -replace '^/assets/', ''
    if (!$candidate.ContainsKey($name) -or $candidate[$name] -ne $asset.Value) {
      throw "桌面截图所载资源与候选 APK 不同 $name"
    }
    $webAssets++
  }
}
if (!$seen.SetEquals($requiredShots) -or $webAssets -lt $requiredShots.Count) {
  throw '桌面截图或资源记录不全'
}
[pscustomobject]@{ packages = $reports; g1Changed = $changed; middleChanged = $middleChanged; trunkChanged = $trunkChanged; rootsChanged = $rootsChanged; lowerChanged = $lowerChanged; halfChanged = $halfChanged; shortChanged = $shortChanged; shortSourceChanged = $sourceChanged; desktopShots = $rows.Count; desktopAssetResponses = $webAssets } |
  ConvertTo-Json -Depth 4
