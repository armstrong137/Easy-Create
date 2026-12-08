import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { matureRootDetail } from './export-fidelity-reference-layers.mjs';

const [input, output, ...extra] = process.argv.slice(2);
if (!input || !output || extra.length || resolve(input) === resolve(output)) {
  throw Error('用法：node export-fidelity-root-neck-residual.mjs <原成熟资产目录> <新覆盖文件目录>');
}
const hash = bytes => createHash('sha256').update(bytes).digest('hex');
const baseline = readFileSync(resolve(input, 'tree_art.json'));
if (hash(baseline) !== '777ee919f2f39da06bd9dc875e8801979faea29af60e1ddb37810ead80c8ee6a') {
  throw Error('输入须为两龄高清根木移动包的成熟清单');
}
const manifest = JSON.parse(baseline);
const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const { sources } = JSON.parse(readFileSync(new URL('manifest.json', root)));
function readSource(id) {
  const source = sources.find(item => item.id === id);
  const bytes = readFileSync(new URL(source.path, root));
  if (hash(bytes) !== source.sha256) throw Error('源稿哈希不符：' + id);
  return PNG.sync.read(bytes);
}
const master = readSource('mature-reference-cutout-v1');
const donor = readSource('mature-root-neck-detail-v1');
let page;
const tile = matureRootDetail(master, donor, (_, bytes) => { page = bytes; }, false, 0.5);
const record = manifest.pages.find(item => item.id === tile.id);
const previous = readFileSync(resolve(input, record.path));
if (hash(previous) !== record.sha256) throw Error('原包根颈页哈希不符');
const priorImage = PNG.sync.read(previous);
const nextImage = PNG.sync.read(page);
const expected = 'f7edb3c995265aed432fd7003507b261d6b9db34dc87ecc576a3d527e3e9c32f';
if (hash(page) !== expected ||
    priorImage.width !== nextImage.width || priorImage.height !== nextImage.height) {
  throw Error('根颈页与已复拍产物不一致');
}
for (let i = 3; i < nextImage.data.length; i += 4) {
  if (priorImage.data[i] !== nextImage.data[i]) throw Error('根颈页透明覆盖发生变化');
}
record.sha256 = expected;
mkdirSync(output, { recursive: true });
writeFileSync(resolve(output, record.path), page, { flag: 'wx' });
writeFileSync(resolve(output, 'tree_art.json'), JSON.stringify(manifest, null, 2) + '\n', { flag: 'wx' });
