import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { PNG } from 'pngjs';

const source = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const anchored = process.argv.includes('--anchored');
const underpaint = process.argv.includes('--underpaint');
const subpixel = process.argv.includes('--subpixel');
const feather = process.argv.includes('--feather');
const interior = process.argv.includes('--interior');
const contour = process.argv.includes('--contour');
const protectGround = process.argv.includes('--protect-ground');
const isolatedToe = process.argv.includes('--isolated-toe');
const toeDonor = process.argv.includes('--toe-donor');
if (toeDonor && !isolatedToe) throw Error('根趾供体试接需要独立根趾');
if (isolatedToe && !protectGround) throw Error('单根趾试验需要固定背层');
if (protectGround && !contour) throw Error('固定背层保护只用于轮廓试验');
if (contour && (anchored || underpaint || interior)) throw Error('根趾轮廓试件需要单独采集');
if (interior && (!anchored || underpaint)) throw Error('固定边界试件需要单独启用 --anchored');
if (feather && !subpixel) throw Error('覆盖率补绘需要亚像素采样');
if (subpixel && !underpaint) throw Error('亚像素对照需要启用暗木试接');
if (underpaint && !anchored) throw Error('暗木试接需要固定根肩和根尖');
const output = new URL('../../../build/qa/fidelity-execution-baseline/current-root-partition-'
  + (toeDonor ? 'toe-donor/' : isolatedToe ? 'isolated-toe/' : protectGround ? 'contour-protected/' : contour ? 'contour/' : interior ? 'interior/' : feather ? 'feather/' : subpixel ? 'subpixel/' : underpaint ? 'underpaint/' : anchored ? 'anchored/' : 'rigid/'), import.meta.url);
const manifest = JSON.parse(readFileSync(new URL('manifest.json', source)));
const drafts = [
  {
    id: 'mature', name: 'mature-reference-cutout-v1.png', crop: [355, 1170, 330, 166], fixedRows: [1224, 1310], toe: [408, 1309, 23],
    roots: [
      [[468,1182],[477,1198],[468,1226],[450,1251],[436,1284],[430,1307],
        [416,1320],[398,1321],[390,1308],[399,1289],[402,1264],[419,1237],[444,1211]],
      [[574,1178],[590,1184],[603,1204],[612,1229],[625,1260],[631,1287],
        [635,1305],[649,1317],[624,1320],[611,1308],[603,1287],[595,1258],[586,1226],[570,1200]],
    ],
    core: [[[446,1223],[424,1258],[409,1297]], [[596,1216],[610,1257],[622,1296]]],
    dark: [[483,1255],[552,1241],[740,1204]], clear: [[920,1270],[450,1330],[35,1190]],
  },
  {
    id: 'middle', name: 'middle-reference-bridge-v1.png', crop: [388, 1180, 280, 168], fixedRows: [1238, 1307], toe: [471, 1324, 22],
    roots: [
      [[512,1194],[524,1213],[515,1240],[503,1267],[497,1284],[498,1304],
        [511,1321],[525,1333],[511,1337],[494,1328],[480,1337],[461,1337],[463,1327],
        [474,1312],[469,1294],[450,1307],[439,1323],[423,1334],[410,1333],
        [429,1314],[441,1292],[461,1273],[473,1245],[492,1216]],
      [[542,1193],[558,1208],[569,1234],[587,1261],[604,1290],[619,1308],
        [628,1325],[644,1329],[627,1334],[608,1332],[594,1317],[585,1300],
        [573,1288],[559,1266],[550,1251],[537,1231],[533,1207]],
    ],
    core: [[[490,1236],[472,1283],[480,1311]], [[558,1238],[580,1271],[608,1315]]],
    dark: [[526,1285],[389,1307]], clear: [[740,1300],[490,1350],[300,1280]],
  },
];

function inside(x, y, polygon) {
  let result = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const [ax, ay] = polygon[i], [bx, by] = polygon[j];
    if ((ay > y) !== (by > y) && x < ax + (bx - ax) * (y - ay) / (by - ay)) result = !result;
  }
  return result;
}

mkdirSync(output, { recursive: true });
for (const item of drafts.filter(draft => !isolatedToe || draft.id === 'middle')) {
  const path = 'raw/' + item.name;
  const bytes = readFileSync(new URL(path, source));
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  const record = manifest.sources.find(entry => entry.path === path);
  const master = PNG.sync.read(bytes);
  const { width, height } = master;
  if (record?.sha256 !== sha256 || record.width !== width || record.height !== height) {
    throw Error(item.id + ' 母稿来源不符');
  }
  const index = (x, y) => y * width + x;
  const owners = new Uint8Array(width * height);
  const [left, top, w, h] = item.crop;
  const layers = [0, 1, 2].map(() => Buffer.alloc(master.data.length));
  const owned = [0, 0, 0];
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const pixel = index(x, y), at = pixel * 4;
    const hit = master.data[at + 3] && x >= left && x < left + w && y >= top && y < top + h
      ? item.roots.map(polygon => inside(x + .5, y + .5, polygon)) : [false, false];
    if (hit.every(Boolean)) throw Error(item.id + ' 前根分区重叠');
    const owner = hit[0] ? 1 : hit[1] ? 2 : 0;
    owners[pixel] = owner;
    if (master.data[at + 3]) owned[owner]++;
    master.data.copy(layers[owner], at, at, at + 4);
  }
  for (const [root, points] of item.core.entries()) {
    if (points.some(([x, y]) => owners[index(x, y)] !== root + 1 ||
      master.data[index(x, y) * 4 + 3] < 240)) throw Error(item.id + ' 前根标记未保留');
  }
  for (const [x, y] of item.dark) {
    if (owners[index(x, y)] || master.data[index(x, y) * 4 + 3] < 240) {
      throw Error(item.id + ' 固定暗木未保留');
    }
  }
  for (const [x, y] of item.clear) {
    if (master.data[index(x, y) * 4 + 3]) throw Error(item.id + ' 透明标记失效');
  }

  function compose(rowShift = () => 0, deleteDark = false) {
    const result = Buffer.alloc(master.data.length);
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const at = index(x, y) * 4;
      const shifted = x - rowShift(y);
      if (!Number.isInteger(shifted)) {
        const lx = Math.floor(shifted);
        const weight = shifted - lx;
        const a = lx >= 0 && lx < width ? index(lx, y) * 4 : -4;
        const b = lx + 1 >= 0 && lx + 1 < width ? index(lx + 1, y) * 4 : -4;
        const aa = (layers[1][a + 3] ?? 0) * (1 - weight);
        const ab = (layers[1][b + 3] ?? 0) * weight;
        const front = aa + ab;
        const base = owners[at / 4] === 2 ? layers[2] : layers[0];
        const back = base[at + 3] * (1 - front / 255);
        const alpha = front + back;
        result[at + 3] = Math.round(alpha);
        if (result[at + 3]) for (let c = 0; c < 3; c++) {
          result[at + c] = Math.round(((layers[1][a + c] ?? 0) * aa +
            (layers[1][b + c] ?? 0) * ab + base[at + c] * back) / alpha);
        }
        continue;
      }
      const from = shifted >= 0 && shifted < width ? index(shifted, y) * 4 : -1;
      const dark = deleteDark && item.dark.some(([dx, dy]) => x === dx && y === dy);
      if (dark) continue;
      if (from >= 0 && layers[1][from + 3]) layers[1].copy(result, at, from, from + 4);
      else (owners[at / 4] === 2 ? layers[2] : layers[0]).copy(result, at, at, at + 4);
    }
    return result;
  }

  const rest = compose();
  if (!rest.equals(master.data) || compose(() => 1).equals(master.data) || compose(undefined, true).equals(master.data)) {
    throw Error(item.id + ' 原位重建或反例检查失败');
  }
  const [shoulder, tip] = item.fixedRows;
  function rowShift(y) {
    if (!anchored) return -8;
    if (y <= shoulder || y >= tip) return 0;
    const shift = 8 * Math.sin(Math.PI * (y - shoulder) / (tip - shoulder)) ** 2;
    return subpixel || interior ? -shift : -Math.round(shift);
  }
  function sampleInterior() {
    const result = Buffer.from(rest);
    const eligible = (x, y) => {
      const pixel = index(x, y);
      return owners[pixel] === 1 && master.data[pixel * 4 + 3] >= 240;
    };
    let changed = 0, maximum = 0, minimumStep = 1;
    for (let y = shoulder + 1; y < tip; y++) {
      let x = left;
      while (x < left + w) {
        if (!eligible(x, y)) {
          x++;
          continue;
        }
        const start = x;
        while (x < left + w && eligible(x, y)) x++;
        const lo = start + 3, hi = x - 4;
        if (hi - lo < 4) continue;
        const amplitude = Math.min(-rowShift(y), (hi - lo) / 4);
        let previous = lo - 1;
        for (let dest = lo; dest <= hi; dest++) {
          const shift = amplitude * Math.sin(Math.PI * (dest - lo) / (hi - lo)) ** 2;
          const sourceX = dest + shift;
          if (sourceX < lo || sourceX > hi || sourceX <= previous) throw Error('根内 UV 越界或折叠');
          minimumStep = Math.min(minimumStep, sourceX - previous);
          previous = sourceX;
          maximum = Math.max(maximum, shift);
          const a = Math.floor(sourceX), b = Math.ceil(sourceX);
          const fraction = sourceX - a;
          const at = index(dest, y) * 4;
          for (let c = 0; c < 3; c++) {
            result[at + c] = Math.round(master.data[index(a, y) * 4 + c] * (1 - fraction) +
              master.data[index(b, y) * 4 + c] * fraction);
          }
          if (result.readUInt32LE(at) !== rest.readUInt32LE(at)) changed++;
        }
      }
    }
    if (!changed) throw Error('根内纹理未移动');
    for (let at = 0; at < result.length; at += 4) {
      if (result[at + 3] !== rest[at + 3]) throw Error('根内纹理改变透明度');
      if (result.readUInt32LE(at) === rest.readUInt32LE(at)) continue;
      const x = at / 4 % width, y = Math.floor(at / 4 / width);
      if (y <= shoulder || y >= tip || ![-3,-2,-1,0,1,2,3].every(dx => eligible(x + dx, y))) {
        throw Error('根缘固定带发生变化');
      }
    }
    return { result, changed, maximum, minimumStep };
  }
  const interiorTrial = interior ? sampleInterior() : null;
  function sampleToe() {
    const result = Buffer.from(rest);
    const [cx, cy, radius] = isolatedToe ? [413, 1329, 22] : item.toe;
    const toeOutline = [[431,1302],[445,1307],[440,1318],[435,1326],
      [426,1331],[416,1334],[402,1334],[402,1330],[410,1324],[416,1318],[422,1309]];
    const belongsToToe = isolatedToe
      ? (x, y) => inside(x + .5, y + .5, toeOutline)
      : (x, y) => owners[index(x, y)] === 1;
    const stats = { rgba: 0, fixedWood: 0, gained: 0, lost: 0, minDerivative: 1 - 12 / radius };
    const amplitude = protectGround ? 4 : 6;
    const fade = 10;
    const distanceByRow = new Map();
    const isFixed = (x, y) => !belongsToToe(x, y) && rest[index(x, y) * 4 + 3] > 0;
    if (protectGround) {
      // 用距离场固定邻根和地面，并把位移平滑收敛到固定像素。
      stats.minDerivative = 1 - 2 * amplitude / radius - 1.5 * amplitude / fade;
      for (let y = cy - radius; y <= cy + radius; y++) {
        const fixed = [];
        for (let by = y - fade; by <= y + fade; by++) {
          for (let bx = cx - radius - fade; bx <= cx + radius + fade; bx++) {
            if (isFixed(bx, by)) fixed.push([bx, by - y]);
          }
        }
        distanceByRow.set(y, fixed);
      }
    }
    function sourceToDestination(x, y) {
      const distance = Math.hypot(x - cx, y - cy) / radius;
      if (distance >= 1) return x;
      let envelope = (1 - distance ** 2) ** 2;
      if (protectGround) {
        let squared = fade ** 2;
        for (const [px, dy] of distanceByRow.get(y)) squared = Math.min(squared, (x - px) ** 2 + dy ** 2);
        const weight = Math.sqrt(squared) / fade;
        envelope *= weight ** 2 * (3 - 2 * weight);
      }
      return x - amplitude * envelope;
    }
    for (let y = cy - radius; y <= cy + radius; y++) {
      for (let x = cx - radius; x <= cx + radius; x++) {
        if (Math.hypot(x - cx, y - cy) >= radius || (protectGround && isFixed(x, y))) continue;
        let lo = x, hi = x + amplitude;
        for (let step = 0; step < 18; step++) {
          const middle = (lo + hi) / 2;
          if (sourceToDestination(middle, y) < x) lo = middle;
          else hi = middle;
        }
        const u = (lo + hi) / 2;
        const a = index(Math.floor(u), y) * 4, b = a + 4;
        const fraction = u % 1;
        const aa = rest[a + 3] * (1 - fraction), ab = rest[b + 3] * fraction;
        const alpha = aa + ab, at = index(x, y) * 4;
        result[at + 3] = Math.round(alpha);
        if (result[at + 3]) for (let c = 0; c < 3; c++) {
          result[at + c] = Math.round((rest[a + c] * aa + rest[b + c] * ab) / alpha);
        }
        if (result.readUInt32LE(at) === rest.readUInt32LE(at)) continue;
        stats.rgba++;
        if (!belongsToToe(x, y) && rest[at + 3] >= 128 && result[at + 3] >= 128) stats.fixedWood++;
        if (rest[at + 3] < 128 && result[at + 3] >= 128) stats.gained++;
        if (rest[at + 3] >= 128 && result[at + 3] < 128) stats.lost++;
      }
    }
    const occupiedRows = image => Array.from({ length: height }, (_, y) => {
      for (let x = 0; x < width; x++) if (image[index(x, y) * 4 + 3] >= 128) return true;
      return false;
    });
    const referenceRows = occupiedRows(rest);
    if (occupiedRows(result).some((occupied, y) => occupied !== referenceRows[y])) {
      throw Error('水平轮廓位移改变接地高度');
    }
    if (protectGround) {
      for (let y = cy - radius; y <= cy + radius; y++) {
        for (let x = cx - radius; x <= cx + radius; x++) {
          if (!isFixed(x,y)) continue;
          const at = index(x,y) * 4;
          if (result.readUInt32LE(at) !== rest.readUInt32LE(at)) throw Error('固定邻根或地面像素变化');
        }
      }
    }
    if (!protectGround && (!stats.gained || !stats.lost)) throw Error('根趾不透明轮廓未移动');
    if (isolatedToe) {
      stats.toeOutline = toeOutline;
      stats.center = [cx, cy, radius];
      const region = new PNG({ width: w, height: h });
      let visible = 0;
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        if (!belongsToToe(x + left, y + top)) continue;
        const at = index(x + left, y + top) * 4;
        rest.copy(region.data, (y * w + x) * 4, at, at + 4);
        if (rest[at + 3]) visible++;
      }
      stats.toePixels = visible;
      writeFileSync(new URL('middle-toe-layer.png', output), PNG.sync.write(region));
    }
    if (!stats.rgba || stats.minDerivative <= 0) throw Error('根趾位移为空或无法证明单调');
    return { result, stats, belongsToToe };
  }
  const toeTrial = contour ? sampleToe() : null;
  const moved = toeTrial?.result ?? interiorTrial?.result ?? compose(rowShift);
  const gaps = [];
  const deficits = [];
  for (let y = top; y < top + h; y++) for (let x = left; x < left + w; x++) {
    const pixel = index(x, y);
    const originalAlpha = master.data[pixel * 4 + 3];
    const movedAlpha = moved[pixel * 4 + 3];
    if (owners[pixel] === 1 && originalAlpha > movedAlpha) deficits.push([x, y]);
    if (owners[pixel] === 1 && originalAlpha >= 128 &&
      moved[pixel * 4 + 3] < 128) gaps.push([x, y]);
  }
  function donorAt(x, y, dx, dy) {
    const target = index(x + dx, y + dy);
    const at = target * 4;
    if (owners[target] || master.data[at + 3] < 240) return -1;
    const [r, g, b] = master.data.subarray(at, at + 3);
    return (54 * r + 183 * g + 19 * b) / 256 <= 120 ? at : -1;
  }
  const filled = Buffer.from(moved);
  let toeDonorAudit;
  if (toeDonor) {
    const donorRecord = manifest.sources.find(entry => entry.id === 'middle-outer-toe-underpaint-source-v1');
    const bytes = readFileSync(new URL(donorRecord.path, source));
    if (donorRecord.runtimeReady || donorRecord.referenceSource !== path ||
      createHash('sha256').update(bytes).digest('hex') !== donorRecord.sha256) {
      throw Error('根趾供体的来源或用途不符');
    }
    const donorImage = PNG.sync.read(bytes);
    const [dx, dy, dw, dh] = donorRecord.referenceRect;
    toeDonorAudit = { sha256: donorRecord.sha256, eligible: 0, changed: 0, transparentDonor: 0 };
    const exposure = { edge: [], rounding: [], interior: [] };
    const exposureMap = new PNG({ width: dw, height: dh });
    const color = { edge: [61,176,221,255], rounding: [220,192,91,255], interior: [233,67,110,255] };
    for (let y = top; y < top + h; y++) for (let x = left; x < left + w; x++) {
      if (!toeTrial.belongsToToe(x, y)) continue;
      const at = index(x, y) * 4;
      const target = rest[at + 3], front = moved[at + 3];
      if (front >= target) continue;
      toeDonorAudit.eligible++;
      if (x < dx || y < dy || x >= dx + dw || y >= dy + dh) throw Error('露底超出供体参考裁片');
      // 原轮廓两像素内的覆盖变化保留为轮廓，实体内部再按量化差区分。
      const nearEdge = target < 128 || [[-2,0],[-1,0],[1,0],[2,0],[0,-2],[0,-1],[0,1],[0,2],
        [-1,-1],[-1,1],[1,-1],[1,1]].some(([ox,oy]) => rest[index(x + ox, y + oy) * 4 + 3] < 128);
      const category = nearEdge ? 'edge' : target - front === 1 ? 'rounding' : 'interior';
      exposure[category].push({ x, y, originalAlpha: target, movedAlpha: front });
      exposureMap.data.set(color[category], ((y - dy) * dw + x - dx) * 4);
      const sx = Math.floor((x - dx + .5) * donorImage.width / dw);
      const sy = Math.floor((y - dy + .5) * donorImage.height / dh);
      const from = (sy * donorImage.width + sx) * 4;
      if (donorImage.data[from + 3] < 128) {
        toeDonorAudit.transparentDonor++;
        continue;
      }
      const back = (target - front) * donorImage.data[from + 3] / 255;
      const alpha = front + back;
      if (Math.round(alpha) === front) continue;
      for (let c = 0; c < 3; c++) {
        filled[at + c] = Math.round((moved[at + c] * front + donorImage.data[from + c] * back) / alpha);
      }
      filled[at + 3] = Math.round(alpha);
      toeDonorAudit.changed++;
    }
    let audited = 0;
    for (let at = 0; at < filled.length; at += 4) {
      if (filled.readUInt32LE(at) === moved.readUInt32LE(at)) continue;
      const pixel = at / 4;
      if (!toeTrial.belongsToToe(pixel % width, Math.floor(pixel / width)) ||
        filled[at + 3] <= moved[at + 3] || filled[at + 3] > rest[at + 3]) {
        throw Error('根趾供体越出暴露域或改变固定层');
      }
      audited++;
    }
    if (!audited || audited !== toeDonorAudit.changed) throw Error('根趾供体试接无有效像素');
    toeDonorAudit.classes = Object.fromEntries(Object.entries(exposure).map(([key, points]) => [key, points.length]));
    if (Object.values(toeDonorAudit.classes).reduce((sum, count) => sum + count, 0) !== toeDonorAudit.eligible) {
      throw Error('暴露像素分类数量不符');
    }
    writeFileSync(new URL('middle-exposure-map.png', output), PNG.sync.write(exposureMap));
    writeFileSync(new URL('middle-exposure-points.json', output), JSON.stringify({
      referenceRect: donorRecord.referenceRect, ...exposure,
    }, null, 2) + '\n');
  }
  const donorTrials = [];
  let fallback = 0, corrected = 0;
  if (underpaint) {
    for (const dy of [0, -4, 4, -8, 8]) for (let dx = 8; dx <= 32; dx++) {
      const count = gaps.filter(([x, y]) => donorAt(x, y, dx, dy) >= 0).length;
      donorTrials.push({ dx, dy, count });
    }
    donorTrials.sort((a, b) => b.count - a.count || Math.hypot(a.dx, a.dy) - Math.hypot(b.dx, b.dy));
    const { dx, dy, count } = donorTrials[0];
    const allowed = new Set();
    const nearbyOffsets = [[0,-1],[0,1],[1,0],[-1,0],[0,-2],[0,2],[2,0],[-2,0],
      [0,-3],[0,3],[3,0],[-3,0],[0,-4],[0,4],[4,0],[-4,0]];
    for (const [x, y] of feather ? deficits : gaps) {
      let at = donorAt(x, y, dx, dy);
      if (feather && at < 0) {
        for (const [ox, oy] of nearbyOffsets) {
          at = donorAt(x, y, dx + ox, dy + oy);
          if (at >= 0) {
            fallback++;
            break;
          }
        }
      }
      if (at < 0) continue;
      const pixel = index(x, y);
      allowed.add(pixel);
      const destination = pixel * 4;
      if (!subpixel) {
        master.data.copy(filled, destination, at, at + 4);
        continue;
      }
      const front = moved[destination + 3];
      const back = feather ? master.data[destination + 3] - front
        : master.data[at + 3] * (1 - front / 255);
      const alpha = front + back;
      for (let c = 0; c < 3; c++) {
        filled[destination + c] = Math.round((moved[destination + c] * front +
          master.data[at + c] * back) / alpha);
      }
      filled[destination + 3] = Math.round(alpha);
    }
    let changed = 0;
    for (let at = 0; at < filled.length; at += 4) {
      if (filled.readUInt32LE(at) === moved.readUInt32LE(at)) continue;
      if (!allowed.has(at / 4) || master.data[at + 3] < (feather ? 1 : 128)) {
        throw Error('补绘越出露底遮罩');
      }
      if (feather && filled[at + 3] !== master.data[at + 3]) throw Error('补绘后透明度偏离母稿');
      changed++;
    }
    corrected = changed;
    if (changed !== (feather ? allowed.size : count)) throw Error('补绘数量与实际像素不一致');
  }
  if (anchored) {
    const rowSize = width * 4;
    for (let y = 0; y < height; y++) {
      if (y > shoulder && y < tip) continue;
      const start = y * rowSize;
      const end = start + rowSize;
      if (!moved.subarray(start, end).equals(master.data.subarray(start, end))) {
        throw Error(item.id + ' 固定根肩或根尖行发生改动');
      }
    }
  }
  const review = new PNG({ width: w * 2, height: h * 2 });
  const gapMask = new PNG({ width: w, height: h });
  let exposed = 0, protectedOutside = 0, darkChanged = 0, addedOutside = 0;
  for (const [x, y] of item.dark) {
    const at = index(x, y) * 4;
    if (!moved.subarray(at, at + 4).equals(master.data.subarray(at, at + 4))) darkChanged++;
  }
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const at = index(x + left, y + top) * 4;
    const gap = owners[at / 4] === 1 && master.data[at + 3] >= 128 && moved[at + 3] < 128;
    const outside = master.data[at + 3] === 0;
    if (gap) {
      exposed++;
      gapMask.data.fill(255, (y * w + x) * 4, (y * w + x + 1) * 4);
    }
    if (outside && moved[at + 3] === 0) protectedOutside++;
    if (outside && moved[at + 3] > 0) addedOutside++;
    for (const [panel, input] of (underpaint || toeDonor ? [rest, moved, filled, filled] : [rest, moved, moved, rest]).entries()) {
      const dest = ((y + (panel >= 2 ? h : 0)) * review.width + x + (panel % 2) * w) * 4;
      const a = input[at + 3] / 255;
      const emphasis = panel === 2 && gap && (!(underpaint || toeDonor) || filled[at + 3] < 128) ? [235, 55, 105]
        : panel === 3 && outside ? [79, 171, 200] : null;
      for (const [c, base] of [238, 224, 192].entries()) {
        review.data[dest + c] = emphasis?.[c] ?? Math.round(input[at + c] * a + base * (1 - a));
      }
      review.data[dest + 3] = 255;
    }
  }
  const result = { ...item, sha256, canvas: [width, height], owned, restRgbaDifference: 0,
    mode: toeDonor ? 'toe-donor' : isolatedToe ? 'isolated-toe' : contour ? 'contour' : interior ? 'interior' : feather ? 'feather' : subpixel ? 'subpixel' : anchored ? 'anchored' : 'rigid', peakLeftShift: protectGround ? -4 : contour ? -6 : -8, exposed, protectedOutside, addedOutside, darkChanged, donor: donorTrials[0], corrected, fallback, remaining: gaps.filter(([x, y]) => filled[index(x, y) * 4 + 3] < 128).length };
  if (contour) {
    result.contour = toeTrial.stats;
    if (toeDonor) result.toeDonor = toeDonorAudit;
  } else if (interior) {
    const { changed, maximum, minimumStep } = interiorTrial;
    result.interior = { changed, maximum, minimumStep };
    if (exposed || addedOutside || darkChanged) throw Error('根内固定边界检查失败');
  } else if (!exposed) throw Error(item.id + ' 诊断偏移未产生可测露底');
  writeFileSync(new URL(item.id + '.png', output), PNG.sync.write(review));
  writeFileSync(new URL(item.id + '-gap.png', output), PNG.sync.write(gapMask));
  if (feather || interior || contour) {
    const candidate = new PNG({ width, height });
    candidate.data = filled;
    writeFileSync(new URL(item.id + '-diagnostic-page.png', output), PNG.sync.write(candidate));
  }
  writeFileSync(new URL(item.id + '.json', output), JSON.stringify(result, null, 2) + '\n');
  console.log(item.id, { owned, exposed, protectedOutside, addedOutside, darkChanged, donor: result.donor, corrected, fallback, remaining: result.remaining, interior: result.interior, contour: result.contour, toeDonor: toeDonorAudit });
}
