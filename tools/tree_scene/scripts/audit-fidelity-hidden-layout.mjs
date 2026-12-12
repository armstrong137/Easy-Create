import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';

const dir = resolve(process.argv[2] ?? 'assets/source/magic_tree/fidelity_v1');
const read = path => readFileSync(resolve(dir, path));
const { sources } = JSON.parse(read('manifest.json'));
const layout = JSON.parse(read('art_layout.json'));

function source(id) {
  const entry = sources.find(asset => asset.id === id);
  if (!entry) throw Error(`源稿未登记 ${id}`);
  const bytes = read(entry.path);
  if (createHash('sha256').update(bytes).digest('hex') !== entry.sha256) {
    throw Error(`源稿哈希不符 ${id}`);
  }
  return {entry, bytes};
}

const reports = [];
for (const age of ['mature', 'middle']) {
  const draft = layout[age + 'ReferenceHiddenExtensionsDraft'];
  const visible = layout[age + 'ReferenceVisibleLayers'];
  const master = source(draft.sourceId);
  const {width, height, data} = PNG.sync.read(master.bytes);
  if (draft.sourceId !== visible.sourceId || draft.masterSha256 !== visible.masterSha256 ||
      draft.masterSha256 !== master.entry.sha256 ||
      draft.canvas[0] !== width || draft.canvas[1] !== height || draft.restOpacity !== 0 ||
      !visible.layerOrder.includes(draft.fixedParent)) {
    throw Error('隐藏延伸草稿与当前可见母稿或固定层不一致');
  }
  const inBounds = ([x, y]) =>
    Number.isInteger(x) && Number.isInteger(y) && x >= 0 && x < width && y >= 0 && y < height;
  const ids = new Set(draft.regions.map(region => region.id));
  const alignment = draft.donorAlignment;
  if (!Number.isInteger(alignment.radiusPx) || alignment.radiusPx <= 0 ||
      !alignment.regions.length || !alignment.regions.every(id => ids.has(id))) {
    throw Error('供体采样半径或目标冠层无效');
  }
  if (age === 'middle') source(draft.rearSupplement);
  if (ids.size !== draft.regions.length ||
      ids.size !== Object.keys(visible.visibleSource).length) throw Error('冠层草稿缺失或重复');
  for (const region of draft.regions) {
    const [x, y] = region.pivot;
    if (!Object.hasOwn(visible.visibleSource, region.id) || !inBounds(region.pivot) ||
        data[(y * width + x) * 4 + 3] < 248 ||
        region.activityOutline.length < 3 || !region.activityOutline.every(inBounds) ||
        (region.lowerEdge && !region.lowerEdge.y.every((y, i) => inBounds([region.lowerEdge.startX + i, y])))) {
      throw Error(`冠层草稿坐标不符 ${region.id}`);
    }
    if (!region.donors.length) throw Error(`冠层草稿缺供体 ${region.id}`);
    for (const donor of region.donors) {
      source(donor.sourceId);
      const [x, y, w, h] = donor.referenceRect;
      const [dx, dy] = donor.offset;
      if (!Number.isInteger(w) || !Number.isInteger(h) || w <= 0 || h <= 0 ||
          !inBounds([x + dx, y + dy]) || !inBounds([x + dx + w - 1, y + dy + h - 1])) {
        throw Error(`供体配准越界 ${donor.sourceId}`);
      }
    }
  }
  reports.push({age, masterSha256: draft.masterSha256, regions: draft.regions.length});
}
console.log(JSON.stringify(reports));
