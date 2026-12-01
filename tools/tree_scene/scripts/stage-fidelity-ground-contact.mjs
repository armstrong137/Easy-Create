import {readFile, writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {PNG} from 'pngjs';
import {auditFidelityArt} from './audit-fidelity-art.mjs';
import {fidelityHash, stageFidelityCandidate} from './stage-fidelity-candidate.mjs';

const [input, masterPath, output, ...options] = process.argv.slice(2);
const concentrated = options.includes('--concentrated');
if (!input || !masterPath || !output) throw Error('请提供候选清单、母稿和独立输出目录');

const master = PNG.sync.read(await readFile(masterPath));
if (master.width !== 1254 || master.height !== 1254) throw Error('根趾坐标按成熟母稿 1254 方形画布登记');
if (resolve(input) === resolve(output, 'tree_art.json')) throw Error('接地阴影必须导出到独立目录');
const {asset} = await stageFidelityCandidate(input, output, masterPath);
const left = 102;
const top = 1090;
const width = 1050;
const height = 152;
const shadow = new PNG({width, height});
const contacts = [];
for (let x = left + 30; x < left + width - 30; x += 14) {
  let y = 1178;
  while (y >= 1115 && master.data[(y * master.width + x) * 4 + 3] < 224) y--;
  if (y >= 1115) contacts.push([x, y]);
}
if (!contacts.length) throw Error('母稿底部没有可用的根趾');

function falloff(dx, dy, rx, ry) {
  const t = Math.max(0, 1 - (dx / rx) ** 2 - (dy / ry) ** 2);
  return t * t;
}

for (let y = 0; y < height; y++) {
  for (let x = 0; x < width; x++) {
    const xx = x + left, yy = y + top;
    const diffuse = .15 * falloff(xx - 638, yy - 1161, 506, 58);
    let contact = 0;
    for (const [rootX, rootY] of contacts) {
      contact = Math.max(contact, .36 * falloff(xx - rootX - 7, yy - rootY - 4, 31, 15));
    }
    const i = (y * width + x) * 4;
    const baseAlpha = Math.round((1 - (1 - diffuse) * (1 - contact)) * 255);
    // 只加深根盘下方的贴地暗面，避开已登记的根孔。
    const ground = concentrated && yy > 1152
      ? .23 * falloff(xx - 625, yy - 1179, 409, 28)
      : 0;
    const alpha = Math.round(baseAlpha + (255 - baseAlpha) * ground);
    shadow.data.set([71, 54, 38, alpha], i);
  }
}

const id = 'ground-contact';
const path = id + '.png';
const bytes = PNG.sync.write(shadow);
await writeFile(resolve(output, path), bytes);
asset.pages.push({id, path, width, height, sha256: fidelityHash(bytes)});
asset.patches.unshift({
  id, pageId: id, parentPortId: null,
  order: Math.min(...asset.patches.map(patch => patch.order)) - 1,
  restXY: [left, top, left + width, top, left + width, top + height, left, top + height],
  uvXY: [0, 0, width, 0, width, height, 0, height], indices: [0, 1, 2, 0, 2, 3],
});
const manifest = resolve(output, 'tree_art.json');
await writeFile(manifest, JSON.stringify(asset));
console.log(JSON.stringify({contacts: contacts.length, ...auditFidelityArt(manifest, {masterPath})}));
