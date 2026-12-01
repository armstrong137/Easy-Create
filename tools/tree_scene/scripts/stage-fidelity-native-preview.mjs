import { copyFile, mkdir, readFile, writeFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { fidelityHash, stageFidelityCandidate } from './stage-fidelity-candidate.mjs';

const root = fileURLToPath(new URL('../../../', import.meta.url));
const output = resolve(root, 'build/qa/fidelity-execution-baseline');
const brightRoots = process.argv.includes('--bright-roots');
const reviewSet = process.argv.includes('--review-set');
const rootMaterial = reviewSet || process.argv.includes('--root-material');
const threeAges = reviewSet || process.argv.includes('--three-ages');
if (rootMaterial && brightRoots) throw Error('根部材质与双亮面候选须分别打包');
if (threeAges && !rootMaterial) throw Error('三龄预览需要根部材质候选');
const variant = rootMaterial ? '-master-material-hole-linear' : brightRoots ? '-dual-bright-root' : '';
const suffix = reviewSet ? '-review-set-material' : threeAges ? '-three-ages' : '';
const project = resolve(output, 'native-fidelity-preview' + variant + suffix);
const bundleName = 'tree_fidelity_candidate';
const fontName = 'LXGWWenKaiLite-Medium.ttf';
const fontSource = resolve(root, 'assets/fonts', fontName);
const sourceManifest = resolve(output, 'static-art-candidate' + (variant || '-registered'), 'tree_art.json');
const masterPath = resolve(root, 'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png');
const target = resolve(project, bundleName);
function runStage(script, ...args) {
  execFileSync(process.execPath, [resolve(root, 'tools/tree_scene/scripts', script), ...args], {
    cwd: root, stdio: 'inherit',
  });
}
if (reviewSet) {
  runStage('export-fidelity-root-material-candidate.mjs', '--root-grooves');
  const grooves = resolve(output, 'static-art-candidate' + variant + '-grooves', 'tree_art.json');
  runStage('stage-fidelity-ground-contact.mjs', grooves, masterPath, target);
  runStage('probe-fidelity-visible-layers.mjs', '--middle');
  runStage('export-fidelity-middle-rear-canopy-detail.mjs', '--root-collar');
} else {
  await stageFidelityCandidate(sourceManifest, target, masterPath);
}
const manifest = await readFile(resolve(target, 'tree_art.json'));
const asset = JSON.parse(manifest);
const manifestSha256 = fidelityHash(manifest);
await mkdir(resolve(project, 'lib'), { recursive: true });
await copyFile(resolve(root, 'tools/tree_scene/fidelity_candidate_preview.dart'), resolve(project, 'lib/main.dart'));
for (const file of ['fidelity_candidate_query_native.dart', 'fidelity_candidate_query_web.dart']) {
  await copyFile(resolve(root, 'tools/tree_scene', file), resolve(project, 'lib', file));
}
const ageBundles = threeAges ? ['tree_fidelity_seedling', 'tree_fidelity_middle'] : [];
if (threeAges) {
  runStage('stage-fidelity-age-previews.mjs', project, ...(reviewSet
    ? ['--middle-neutral-frames', '--middle-visible-layers', '--middle-root-detail']
    : []));
}
const scenePath = 'lib/presentation/outline/tree_scene';
await mkdir(resolve(project, scenePath), { recursive: true });
for (const file of ['illustrated_art_asset.dart', 'illustrated_art_tree.dart']) {
  await copyFile(resolve(root, scenePath, file), resolve(project, scenePath, file));
}
await copyFile(fontSource, resolve(project, fontName));
await writeFile(resolve(project, 'pubspec.yaml'), `name: novel_app
publish_to: none
environment:
  sdk: ^3.12.2
dependencies:
  flutter:
    sdk: flutter
flutter:
  uses-material-design: true
  assets:
    - tree_fidelity_candidate/
${ageBundles.map(bundle => '    - ' + bundle + '/\n').join('')}  fonts:
    - family: LXGWWenKai
      fonts:
        - asset: ${fontName}
`);

const expected = new Map([
  [bundleName + '/tree_art.json', manifestSha256],
  [fontName, fidelityHash(await readFile(fontSource))],
  ...asset.pages.map(page => [bundleName + '/' + page.path, page.sha256]),
]);
for (const bundle of ageBundles) {
  const manifest = await readFile(resolve(project, bundle, 'tree_art.json'));
  expected.set(bundle + '/tree_art.json', fidelityHash(manifest));
  for (const page of JSON.parse(manifest).pages) {
    expected.set(bundle + '/' + page.path, page.sha256);
  }
}
if (process.argv.includes('--verify')) {
  const bundle = resolve(project, 'build/flutter_assets');
  for (const [name, digest] of expected) {
    if (fidelityHash(await readFile(resolve(bundle, name))) !== digest) {
      throw Error('Flutter 打包资源哈希不符 ' + name);
    }
  }
  await readFile(resolve(bundle, 'AssetManifest.bin'));
  console.log('已核对 ' + expected.size + ' 个 Flutter 打包资源');
} else {
  console.log(project);
}
