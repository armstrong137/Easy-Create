import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { PNG } from 'pngjs';

function requireValid(condition, message) {
  if (!condition) throw Error(message);
}

function byId(rows, name) {
  const result = new Map();
  for (const row of rows) {
    requireValid(typeof row.id === 'string' && row.id && !result.has(row.id), name + ' ID 无效或重复');
    result.set(row.id, row);
  }
  return result;
}

function pairs(values, name) {
  requireValid(Array.isArray(values) && values.length >= 6 && values.length % 2 === 0
    && values.every(Number.isFinite), name + ' 坐标无效');
  return Array.from({ length: values.length / 2 }, (_, i) => values.slice(i * 2, i * 2 + 2));
}

function cross([ax, ay], [bx, by], [px, py]) {
  return (bx - ax) * (py - ay) - (by - ay) * (px - ax);
}

function bindingPoint(patch, binding, name) {
  const { triangle, barycentric } = binding;
  requireValid(Number.isInteger(triangle) && triangle >= 0 && triangle < patch.triangles.length
    && Array.isArray(barycentric) && barycentric.length === 3
    && barycentric.every(weight => Number.isFinite(weight) && weight >= 0 && weight <= 1)
    && Math.abs(barycentric.reduce((sum, weight) => sum + weight, 0) - 1) <= 1e-6,
  name + ' 绑定三角或重心坐标无效');
  return [0, 1].map(axis => patch.triangles[triangle].reduce(
    (sum, vertex, i) => sum + patch.rest[vertex][axis] * barycentric[i], 0,
  ));
}

function auditPaperWindow(patch, window, id) {
  const edges = window.map((point, i) => [point, window[(i + 1) % window.length]]);
  const winding = Math.sign(cross(window[0], window[1], window[2]));
  requireValid(winding !== 0 && edges.every(([a, b], i) => winding * cross(a, b, window[(i + 2) % 4]) > 0),
    id + ' 纸窗须为有序凸四边形');
  // 逐边裁切到纸窗的两像素内缩区，避免逐个像素扫全部纹理三角。
  function insetIntersection(polygon) {
    for (const [a, b] of edges) {
      const offset = 2 * Math.hypot(b[0] - a[0], b[1] - a[1]);
      const distance = point => winding * cross(a, b, point) - offset;
      const next = [];
      for (const [i, end] of polygon.entries()) {
        const start = polygon[(i + polygon.length - 1) % polygon.length];
        const first = distance(start), last = distance(end);
        if ((first >= 0) !== (last >= 0)) {
          const t = first / (first - last);
          next.push(start.map((value, axis) => value + t * (end[axis] - value)));
        }
        if (last >= 0) next.push(end);
      }
      polygon = next;
    }
    return polygon;
  }
  const area = points => Math.abs(points.slice(2).reduce(
    (sum, point, i) => sum + cross(points[0], points[i + 1], point), 0,
  )) / 2;
  requireValid(area(insetIntersection(window)) > 0, id + ' 纸窗无有效内区');
  for (const indices of patch.triangles) {
    const triangle = indices.map(index => patch.rest[index]);
    requireValid(area(insetIntersection(triangle)) <= 1e-8, id + ' 纸窗内有纹理三角');
  }
}

export function auditFidelityArt(input, { masterPath } = {}) {
  const asset = JSON.parse(readFileSync(input, 'utf8'));
  requireValid(asset.schemaVersion === 1, '资产版本须为 1');
  requireValid(asset.canvas?.length === 2 && asset.canvas.every(value => Number.isInteger(value) && value > 0), '画布尺寸无效');
  requireValid(/^[0-9a-f]{64}$/.test(asset.masterSha256), '母稿哈希无效');
  requireValid(JSON.stringify(asset.ages) === '[0,0.18,0.42,0.7,1]', '年龄档无效');
  if (masterPath) {
    const masterHash = createHash('sha256').update(readFileSync(masterPath)).digest('hex');
    requireValid(masterHash === asset.masterSha256, '母稿哈希不符');
  }
  const pages = byId(asset.pages, '纹理页');
  for (const page of pages.values()) {
    const bytes = readFileSync(
      masterPath && page.id === asset.sourceLayers?.pageId
        ? masterPath : resolve(dirname(input), page.path),
    );
    requireValid(createHash('sha256').update(bytes).digest('hex') === page.sha256, page.id + ' 纹理页哈希不符');
    page.image = PNG.sync.read(bytes);
    requireValid(page.image.width === page.width && page.image.height === page.height, page.id + ' 解码尺寸不符');
  }

  const patches = byId(asset.patches, '网格');
  const detail = byId([...(asset.readingDetail ?? []), ...(asset.readingDetailWide ?? [])], '阅读高清页');
  for (const tile of detail.values()) {
    const page = pages.get(tile.id);
    const [x, y, width, height] = tile.rect ?? [];
    const sampleCount = tile.changed ?? tile.covered;
    requireValid(page && tile.rect?.length === 4 && tile.rect.every(Number.isFinite) &&
      x >= 0 && y >= 0 && width > 0 && height > 0 &&
      x + width <= asset.canvas[0] && y + height <= asset.canvas[1] &&
      Number.isInteger(sampleCount) && sampleCount > 0 && sampleCount <= page.width * page.height,
    tile.id + ' 阅读高清页范围无效');
    if (tile.contentRect != null) {
      let left = page.width, top = page.height, right = 0, bottom = 0;
      for (let row = 0; row < page.height; row++) {
        for (let column = 0; column < page.width; column++) {
          if (!page.image.data[(row * page.width + column) * 4 + 3]) continue;
          left = Math.min(left, column);
          top = Math.min(top, row);
          right = Math.max(right, column + 1);
          bottom = Math.max(bottom, row + 1);
        }
      }
      const expected = [x + left * width / page.width, y + top * height / page.height,
        (right - left) * width / page.width, (bottom - top) * height / page.height];
      requireValid(right > left && bottom > top && tile.contentRect.length === 4 &&
        expected.every((value, index) => Math.abs(value - tile.contentRect[index]) < 1e-8),
      tile.id + ' 高清页内容范围与实际透明边界不符');
    }
  }
  const ports = byId(asset.ports, '端口');
  const orders = new Set();
  for (const patch of patches.values()) {
    requireValid(Number.isInteger(patch.order) && !orders.has(patch.order), patch.id + ' 层序无效或重复');
    orders.add(patch.order);
    const page = pages.get(patch.pageId);
    requireValid(!detail.has(patch.pageId), patch.id + ' 基础网格不能引用阅读高清页');
    requireValid(page, patch.id + ' 缺少纹理页');
    patch.rest = pairs(patch.restXY, patch.id + ' 原位');
    const uv = pairs(patch.uvXY, patch.id + ' UV');
    requireValid(uv.length === patch.rest.length && uv.every(([x, y]) => x >= 0 && x <= page.width
      && y >= 0 && y <= page.height), patch.id + ' UV越界或数量不符');
    const { indices } = patch;
    requireValid(Array.isArray(indices) && indices.length > 0 && indices.length % 3 === 0
      && indices.every(index => Number.isInteger(index) && index >= 0 && index < uv.length), patch.id + ' 三角索引无效');
    patch.triangles = Array.from({ length: indices.length / 3 }, (_, i) => indices.slice(i * 3, i * 3 + 3));
    for (const triangle of patch.triangles) {
      requireValid(cross(...triangle.map(i => patch.rest[i])) * cross(...triangle.map(i => uv[i])) > 0,
        patch.id + ' 三角翻转或退化');
    }
    requireValid(patch.parentPortId === null || ports.has(patch.parentPortId), patch.id + ' 父端口不存在');
    if (patch.youngPageId != null) {
      const young = pages.get(patch.youngPageId);
      requireValid(young && young.width === page.width && young.height === page.height, patch.id + ' 两年龄纹理页尺寸不符');
      for (let i = 3; i < page.image.data.length; i += 4) {
        requireValid(young.image.data[i] === page.image.data[i], patch.id + ' 两年龄纹理页 alpha 不符');
      }
    }
  }
  for (const port of ports.values()) {
    const patch = patches.get(port.patchId);
    requireValid(patch && Number.isFinite(port.widthPx) && port.widthPx > 0, port.id + ' 端口归属或宽度无效');
    port.point = bindingPoint(patch, port, port.id);
  }
  const plaques = byId(asset.plaques, '枝牌');
  const readingSupports = new Set();
  for (const plaque of plaques.values()) {
    const patch = patches.get(plaque.framePatchId);
    requireValid(patch && ports.has(plaque.supportPortId) && ['left', 'right'].includes(plaque.side), plaque.id + ' 框或承托绑定无效');
    requireValid(plaque.paperBindings?.length === 4 && plaque.textBindings?.length === 4, plaque.id + ' 枝牌绑定数量无效');
    const window = plaque.paperBindings.map(binding => bindingPoint(patch, binding, plaque.id + ' 纸窗'));
    plaque.textBindings.forEach(binding => bindingPoint(patch, binding, plaque.id + ' 文字'));
    auditPaperWindow(patch, window, plaque.id);
    if (patch.frameClip != null) {
      const { outline, origin, scale } = patch.frameClip;
      requireValid(typeof outline === 'string' && outline.startsWith('M')
        && Array.isArray(origin) && origin.length === 2 && origin.every(Number.isFinite)
        && Number.isFinite(scale) && scale > 0, plaque.id + ' 框角裁切无效');
    }
    const hasReadingSupport = plaque.readingFramePageId != null || plaque.readingSupportPatchId != null;
    requireValid(!hasReadingSupport || plaque.paperPatchId != null, plaque.id + ' 阅读承托缺少纸面裁切');
    if (plaque.paperPatchId != null) {
      const paper = patches.get(plaque.paperPatchId);
      requireValid(paper && paper.order < patch.order
        && paper.parentPortId === plaque.supportPortId
        && patch.parentPortId === plaque.supportPortId, plaque.id + ' 纸面层或共同端口无效');
      const mother = ports.get(plaque.supportPortId).point;
      const at = (a, b) => Array.isArray(a) && a.length === 2
        && a.every((value, axis) => Number.isFinite(value) && Math.abs(value - b[axis]) <= 1e-6);
      if (plaque.supportPatchId != null) {
        const support = patches.get(plaque.supportPatchId);
        requireValid(support && support.order < paper.order && support.outsidePaperPatchId === paper.id
          && support.parentPortId === plaque.supportPortId, plaque.id + ' 承托裁切或层序无效');
        requireValid(support.supportAxis?.length === 4
          && at(support.supportAxis.slice(0, 2), mother)
          && at(plaque.framePort, support.supportAxis.slice(2)), plaque.id + ' 枝牌实体接点不符');
      } else {
        requireValid(at(plaque.framePort, mother), plaque.id + ' 枝牌实体接点不符');
      }
      if (hasReadingSupport) {
        const readingFrame = pages.get(plaque.readingFramePageId);
        const baseFrame = pages.get(patch.pageId);
        const support = patches.get(plaque.readingSupportPatchId);
        requireValid(readingFrame && !detail.has(readingFrame.id) &&
          readingFrame.width === baseFrame.width && readingFrame.height === baseFrame.height,
        plaque.id + ' 阅读木框纹理尺寸或用途不符');
        requireValid(support && support.order < paper.order && support.outsidePaperPatchId === paper.id &&
          support.parentPortId === plaque.supportPortId && !readingSupports.has(support.id),
        plaque.id + ' 阅读承托归属、裁切或层序无效');
        readingSupports.add(support.id);
        const [x, y, endX, endY] = support.supportAxis ?? [];
        requireValid(support.supportAxis?.length === 4 && support.supportAxis.every(Number.isFinite) &&
          Math.hypot(endX - x, endY - y) > 1e-6 && at(support.supportFramePoint, [endX, endY]),
        plaque.id + ' 阅读承托的两端坐标不符');
        const rootPage = pages.get(asset.sourceLayers?.pageId);
        requireValid(rootPage && x >= 0 && y >= 0 && x < rootPage.width && y < rootPage.height &&
          rootPage.image.data[(Math.floor(y) * rootPage.width + Math.floor(x)) * 4 + 3] >= 128,
        plaque.id + ' 阅读承托母端不在实体木质上');
      }
    }
  }
  return { pages: pages.size, patches: patches.size, ports: ports.size, plaques: plaques.size };
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  if (!process.argv[2]) throw Error('请提供 tree_art.json');
  console.log(JSON.stringify(auditFidelityArt(process.argv[2], { masterPath: process.argv[3] })));
}
