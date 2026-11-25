import { copyFile, mkdir, readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { fidelityHash, stageFidelityCandidate } from './stage-fidelity-candidate.mjs';

const root = fileURLToPath(new URL('../../../', import.meta.url));
const output = resolve(root, 'build/qa/fidelity-execution-baseline');
const brightRoots = process.argv.includes('--bright-roots');
const rootMaterial = process.argv.includes('--root-material');
if (rootMaterial && brightRoots) throw Error('根部材质与双亮面候选须分别打包');
const variant = rootMaterial ? '-master-material-hole-linear' : brightRoots ? '-dual-bright-root' : '';
const project = resolve(output, 'native-fidelity-preview' + variant);
const bundleName = 'tree_fidelity_candidate';
const fontName = 'LXGWWenKaiLite-Medium.ttf';
const fontSource = resolve(root, 'assets/fonts', fontName);
const { asset, manifestSha256 } = await stageFidelityCandidate(
  resolve(output, 'static-art-candidate' + (variant || '-registered'), 'tree_art.json'),
  resolve(project, bundleName),
  resolve(root, 'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png'),
);
await mkdir(resolve(project, 'lib'), { recursive: true });
await copyFile(resolve(root, 'tools/tree_scene/fidelity_candidate_preview.dart'), resolve(project, 'lib/main.dart'));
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
  fonts:
    - family: LXGWWenKai
      fonts:
        - asset: ${fontName}
`);

const expected = new Map([
  [bundleName + '/tree_art.json', manifestSha256],
  [fontName, fidelityHash(await readFile(fontSource))],
  ...asset.pages.map(page => [bundleName + '/' + page.path, page.sha256]),
]);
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
