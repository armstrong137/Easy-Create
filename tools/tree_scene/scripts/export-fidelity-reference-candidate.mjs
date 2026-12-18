import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';
import { ShapeUtils, Vector2 } from 'three';

import { auditFidelityArt } from './audit-fidelity-art.mjs';
import { matureGroundContact, matureRootDetail, readingTrunkDetail, splitReferenceLayers } from './export-fidelity-reference-layers.mjs';

const source = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const layered = process.argv.includes('--layered');
const groundContact = process.argv.includes('--ground-contact');
const upperJoinFade = process.argv.includes('--upper-join-fade');
const trunkDetail = process.argv.includes('--trunk-detail');
const rootNativeColor = process.argv.includes('--root-native-color');
const rootFraming = process.argv.includes('--reading-root-framing');
const middleLayers = process.argv.includes('--middle-layers');
const middleDetails = [
  ['--middle-crown-detail', 'middle-upper-crown-reading-donor-v1', [360, 210, 220, 220], 'upper-crown-detail'],
  ['--middle-left-detail', 'middle-left-shoulder-reading-donor-v1', [220, 590, 220, 220], 'middle-left-detail'],
].filter(([option]) => process.argv.includes(option));
const shoulderDetails = [
  ['left', [260, 390, 220, 220]],
  ['right', [640, 435, 220, 220]],
].filter(([side]) => process.argv.includes('--' + side + '-shoulder-detail'));
if ((groundContact || upperJoinFade || rootFraming || middleLayers || trunkDetail || rootNativeColor || middleDetails.length > 0 || shoulderDetails.length > 0) && !layered) throw Error('接地、承托与阅读细节试件须使用分层导出');
const output = resolve(process.argv.slice(2).find(arg => !arg.startsWith('--')) ??
  fileURLToPath(new URL('../../../build/qa/fidelity-reference-candidate/', import.meta.url)));
const rect = (w, h) => [[0, 0], [w, 0], [w, h], [0, h]];
const quad = [0, 1, 2, 0, 2, 3];
const vectors = points => points.map(([x, y]) => new Vector2(x, y));
const digest = bytes => createHash('sha256').update(bytes).digest('hex');
const { sources } = JSON.parse(readFileSync(new URL('manifest.json', source)));
function input(id) {
  const record = sources.find(item => item.id === id);
  if (!record) throw Error('未登记的候选源稿 ' + id);
  const bytes = readFileSync(new URL(record.path, source));
  if (digest(bytes) !== record.sha256) throw Error('候选源稿哈希不符 ' + id);
  return bytes;
}

function frameGeometry(bytes, [seedX, seedY], taper) {
  const {width, height, data} = PNG.sync.read(bytes);
  const alpha = i => data[4 * i + 3];
  const start = seedY * width + seedX;
  if (alpha(start) >= 8) throw Error('开孔种子落在木框上');
  const queue = new Int32Array(width * height);
  const seen = new Uint8Array(width * height);
  const rows = new Map();
  queue[0] = start;
  seen[start] = 1;
  for (let head = 0, tail = 1; head < tail; head++) {
    const i = queue[head], x = i % width, y = Math.floor(i / width);
    if (x === 0 || x === width - 1 || y === 0 || y === height - 1) {
      throw Error('内窗连到纹理外部');
    }
    const [left, right] = rows.get(y) ?? [x, x + 1];
    rows.set(y, [Math.min(left, x), Math.max(right, x + 1)]);
    for (const j of [i - 1, i + 1, i - width, i + width]) {
      if (seen[j] || alpha(j) >= 8) continue;
      seen[j] = 1;
      queue[tail++] = j;
    }
  }
  const left = [], right = [];
  for (const [y, [a, b]] of [...rows].sort((x, y) => x[0] - y[0])) {
    left.push([a, y], [a, y + 1]);
    right.unshift([b, y + 1], [b, y]);
  }
  const loop = [...left, ...right];
  const hole = loop.filter(([x, y], i) => {
    const [u, v] = loop[(i + 1) % loop.length];
    return x !== u || y !== v;
  });
  const ring = [...rect(width, height), ...hole];
  const pose = [...ring];
  // 首四点仍是图层边界。框身与托枝在 620 处共用三个顶点。
  const edge = ring.length;
  const contour = taper ? [0, edge, edge + 1, edge + 2, 3] : [0, 1, 2, 3];
  const ringIndices = [];
  if (taper) {
    // 沿木纹中心逐截面收窄，固定实体端口及纸窗，不缩放整幅章牌。
    let previous;
    for (const [x, center, thickness] of [
      [620, 1040, 1], [690, 1078, .78], [800, 1138, .64],
      [875, 1214, .62], [970, 1320, .65], [width, 1350, 1],
    ]) {
      const column = [0, center, height].map(y => {
        if (x === width && y !== center) return y === 0 ? 1 : 2;
        pose.push([x, center + (y - center) * thickness]);
        return ring.push([x, y]) - 1;
      });
      if (previous) {
        const [a, b, c] = previous, [d, e, f] = column;
        ringIndices.push(a, d, e, a, e, b, b, e, c, c, e, f);
      }
      previous = column;
    }
  }
  const face = ShapeUtils.triangulateShape(vectors(contour.map(i => ring[i])), [vectors(hole)]);
  for (const index of face.flat()) ringIndices.push(contour[index] ?? index - contour.length + 4);
  const paperIndices = ShapeUtils.triangulateShape(vectors(hole), []).flat();
  const holeXs = hole.map(p => p[0]), holeYs = hole.map(p => p[1]);
  const l = Math.min(...holeXs), r = Math.max(...holeXs) - 1;
  const t = Math.min(...holeYs), b = Math.max(...holeYs) - 1;
  const bounds = [width, height, 0, 0];
  let ringLeft = width, ringRight = 0;
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    if (alpha(y * width + x) < 128) continue;
    bounds[0] = Math.min(bounds[0], x);
    bounds[1] = Math.min(bounds[1], y);
    bounds[2] = Math.max(bounds[2], x + 1);
    bounds[3] = Math.max(bounds[3], y + 1);
    if (y >= Math.round(t + (b - t) * .25) && y < t + (b - t) * .65) {
      ringLeft = Math.min(ringLeft, x);
      ringRight = Math.max(ringRight, x + 1);
    }
  }
  const goals = [[(l + r) / 2, t], [r, (t + b) / 2], [(l + r) / 2, b], [l, (t + b) / 2]];
  const bindings = goals.map(([x, y]) => {
    let best = Infinity, index = -1;
    for (const [i, [a, b]] of hole.entries()) {
      const distance = Math.hypot(a - x, b - y);
      const hit = ringIndices.indexOf(i + 4);
      if (hit >= 0 && distance < best) {
        best = distance;
        index = hit;
      }
    }
    if (index < 0) throw Error('找不到实绘纸窗绑定');
    const barycentric = [0, 0, 0];
    barycentric[index % 3] = 1;
    return {triangle: Math.floor(index / 3), barycentric};
  });
  return {width, height, bounds, ringWidth: ringRight - ringLeft, hole, ring, pose, ringIndices, paperIndices, bindings};
}

const paired = process.argv.includes('--paired-support');
const phone = process.argv.includes('--phone-support');
const branches = process.argv.includes('--branch-view');
const wide = process.argv.includes('--wide-chapters');
if (wide && !branches) throw Error('高清章框需使用 --branch-view');
const framesFor = age => [
  wide ? {side: 'left', bytes: input('chapter-wide-lower-v1'), seed: [480, 600], join: [846, 1398]} :
  paired || branches || process.argv.includes('--long-support')
    ? {side: 'left', bytes: input('chapter-long-support-v1'), seed: [340, 507], join: [970, 1320]}
    : {side: 'left', bytes: input('chapter-compact-support-v1'), seed: [504, 687], join: [1022, 1040]},
  branches
    ? {side: 'right', page: 'bud-right', bytes: input('section-bud-support-v1'), seed: [850, 600], join: [235, 1125]}
    : {side: 'right', bytes: input('section-compact-support-v1'), seed: [698, 673], join: [153, 1016]},
  ...(paired ? [{side: 'left', page: 'lower-left', bytes: input('chapter-paired-support-v1'), seed: [450, 700], join: [815, 1430]}] : []),
  ...(phone ? [{side: 'left', page: 'oak-left', bytes: input(age === 'middle' ? 'chapter-middle-oak-v1' : 'chapter-oak-support-v1'), seed: [500, 600], join: [1158, 1130]}] : []),
  ...(wide ? [{side: 'left', page: 'slender-left', bytes: input('chapter-wide-upper-v1'), seed: [430, 600], join: [864, 1370]}] : branches ? [{side: 'left', page: 'slender-left', bytes: input('chapter-slender-support-v1'), seed: [300, 500], join: [910, 1420]}] : []),
  ...(branches ? [{side: 'right', page: 'flat-right', bytes: input('section-flat-support-v1'), seed: [900, 600], join: [320, 1100]}] : []),
].map((frame, i) => ({...frame, ...frameGeometry(frame.bytes, frame.seed, !wide && (paired || branches) && i === 0)}));
function fadeUpperSupport(frame) {
  const image = PNG.sync.read(frame.bytes);
  const [joinX, joinY] = frame.join;
  // 仅在实体端口外侧收淡托枝尖端，保留纸窗、框身和端口像素。
  for (let y = joinY - 50; y <= joinY + 30; y++) {
    for (let x = joinX + 1; x < image.width; x++) {
      const index = (y * image.width + x) * 4 + 3;
      const t = Math.min(1, (x - joinX) / 55);
      image.data[index] = Math.round(image.data[index] * (1 - t * t * (3 - 2 * t)));
    }
  }
  return PNG.sync.write(image);
}

const artLayout = JSON.parse(readFileSync(new URL('art_layout.json', source)));
const candidates = artLayout.currentReferencePlaques;
const plaqueIds = ['chapter-a', 'chapter-b', 'section-a', 'section-b'];
const matureSource = sources.find(item => item.id === candidates.find(candidate => candidate.age === 'mature').sourceId);
const referenceGround = [matureSource.width, matureSource.height, matureSource.alpha.boundsAtAlpha8[3]];
const paperBytes = input('parchment-source-v1');
const ages = [0, .18, .42, .7, 1];

{
  const id = 'seedling-short-root-candidate-v1';
  const seed = sources.find(item => item.id === id);
  const [l, t, r, b] = seed.alpha.boundsAtAlpha8;
  const scale = 810 / (b - t);
  const canvas = [1254, 1254];
  // 沿用移动复验包的幼苗画布和接地线。
  const origin = [canvas[0] / 2 - (l + r) * scale / 2, 1178 - b * scale];
  // 透明度阈值仅决定构图。完整保留边界外的薄叶和根须。
  const uvXY = [0, 0, seed.width, 0, seed.width, seed.height, 0, seed.height];
  const restXY = uvXY.map((value, i) => value * scale + origin[i % 2]);
  const dir = resolve(output, 'seedling');
  mkdirSync(dir, {recursive: true});
  writeFileSync(resolve(dir, 'age-base.png'), input(id));
  const manifest = resolve(dir, 'tree_art.json');
  writeFileSync(manifest, JSON.stringify({
    schemaVersion: 1, canvas, masterSha256: seed.sha256, ages,
    pages: [{id: 'age-base', path: 'age-base.png', width: seed.width, height: seed.height, sha256: seed.sha256}],
    patches: [{id: 'age-tree', pageId: 'age-base', order: 0, parentPortId: null, restXY, uvXY, indices: quad}],
    plaques: [], ports: [], readingDetail: [],
    ...(layered ? {overviewGround: [1178, ...referenceGround]} : {}),
  }));
  console.log('seedling', auditFidelityArt(manifest));
}

for (const {age, sourceId, ports: registeredPorts} of candidates) {
  const frames = framesFor(age);
  const dir = resolve(output, age);
  mkdirSync(dir, {recursive: true});
  const pages = [], patches = [], ports = [], plaques = [];
  function page(id, bytes) {
    const {width, height} = PNG.sync.read(bytes);
    const file = id + '.png';
    writeFileSync(resolve(dir, file), bytes);
    const record = {id, path: file, width, height, sha256: digest(bytes)};
    pages.push(record);
    return record;
  }
  function patch(id, pageId, rest, uv, indices, parentPortId = null) {
    patches.push({id, pageId, parentPortId, order: patches.length,
      restXY: rest.flat(), uvXY: uv.flat(), indices,
      youngPageId: null, materialAges: null, birthAge: 0, matureAge: 1});
  }
  const master = input(sourceId);
  const body = page('master', master), sheet = page('paper', paperBytes);
  const box = rect(body.width, body.height);
  patch('master', 'master', box, box, quad);
  for (const frame of frames) page(frame.page ?? frame.side, frame.bytes);
  const upperPage = upperJoinFade && age === 'mature'
    ? page('left-upper-fade', fadeUpperSupport(frames[0]))
    : null;

  for (const [i, id] of plaqueIds.entries()) {
    const alternate = branches ? i === 0 : (paired || phone) && i === 1;
    const frame = frames[branches && i === 3 ? 3 : alternate ? 2 : i < 2 ? 0 : 1];
    const [x, y] = registeredPorts[id].overview, [jx, jy] = frame.join;
    const port = id + '-mother-port', u = x / body.width, v = y / body.height;
    ports.push({id: port, patchId: 'master', widthPx: 13, triangle: u >= v ? 0 : 1,
      barycentric: u >= v ? [1 - u, u - v, v] : [1 - v, u, v - u]});
    const transform = ([a, b]) => [x + (a - jx) * .2, y + (b - jy) * .2];
    const [left, top, right, bottom] = frame.bounds;
    // 节牌接入母枝后，完全透明的枝尾不参与镜头包围盒。
    const endX = branches && i >= 2 ? jx - 70 : left;
    const [l, t] = transform([endX, top]), [r, b] = transform([right, bottom]);
    const paperId = id + '-paper';
    const paperUv = frame.hole.map(([a, b]) => [a / frame.width * sheet.width, b / frame.height * sheet.height]);
    patch(paperId, 'paper', frame.hole.map(transform), paperUv, frame.paperIndices, port);
    patch(id, i === 0 && upperPage ? upperPage.id : frame.page ?? frame.side,
      frame.pose.map(transform), frame.ring, frame.ringIndices, port);
    // 在源图坐标沿树皮走向收住托枝末端，纸窗和框身仍采样原图。
    if (branches) {
      // 逐张沿原生树皮裂隙标注，随框体使用同一变换。
      const veins = [
        [[678,1217],[727,1241],[750,1245],[786,1277],[810,1287],[838,1327],[850,1330],[877,1382],[910,1420]],
        [[666,1090],[733,1119],[770,1148],[789,1152],[827,1198],[853,1210],[881,1250],[899,1255],[927,1291],[970,1320]],
        [[235,1125],[289,1104],[322,1112],[373,1115],[413,1102],[460,1099],[495,1091]],
        [[320,1100],[376,1089],[400,1095],[439,1111],[487,1118],[507,1111],[549,1109],[587,1091]],
      ];
      if (wide && i === 0) veins[0] = [[630,1280],[687,1320],[755,1360],[815,1378],[864,1370]];
      if (wide && i === 1) veins[1] = [[616,1255],[682,1300],[730,1345],[790,1374],[846,1398]];
      patches.at(-1).supportVein = veins[i].map(transform);
    }
    if (wide && i < 2) {
      // 上章木轴在挂点处仍有 130 像素实木，越过挂点再收掉上翘的尾端。
      patches.at(-1).supportFade = (i === 0 ? [[jx + 3, jy], [jx + 46, jy]]
        : [[jx - 40, jy], [jx + 85, jy]]).map(transform);
    } else if (branches && i >= 2) {
      patches.at(-1).supportFade = [[jx + 70, jy], [endX, jy]].map(transform);
    } else if ((paired || branches) && i < 2) {
      patches.at(-1).supportFade = (!alternate
        ? [[913, 1263], [1019, 1369]]
        : branches ? [[855, 1360], [964, 1480]]
        : [[798, 1413], [837, 1452]]).map(transform);
    }
    plaques.push({id, ...(wide ? {branchStudy: true, wideChapter: i < 2} : {}), side: frame.side, framePatchId: id, paperPatchId: paperId, supportPortId: port,
      framePort: [x, y], readingPort: paired && age === 'mature' && i === 0
        ? [435, 565] : registeredPorts[id].reading,
      readingBounds: [l, t, r - l, b - t], readingRingWidth: frame.ringWidth * .2,
      textBindings: frame.bindings, paperBindings: frame.bindings});
  }
  const manifest = resolve(dir, 'tree_art.json');
  const optionalPages = {};
  if (layered) {
    const sourceGround = sources.find(item => item.id === sourceId).alpha.boundsAtAlpha8[3];
    optionalPages.overviewGround = [sourceGround, ...referenceGround];
    if (rootFraming) optionalPages.readingGroundY = sourceGround;
  }
  if (layered && (age === 'mature' || middleLayers)) {
    const image = PNG.sync.read(master);
    if (age === 'mature') {
      optionalPages.readingDetail = [matureRootDetail(
        image, PNG.sync.read(input('mature-root-neck-detail-v1')), page, rootNativeColor,
      )];
    }
    const layout = age === 'mature' ? artLayout.matureReferenceVisibleLayers : artLayout.middleReferenceVisibleLayers;
    if (layout.sourceId !== sourceId || layout.masterSha256 !== body.sha256 ||
        layout.canvas[0] !== body.width || layout.canvas[1] !== body.height) {
      throw Error('参考分层坐标与当前母稿不一致');
    }
    optionalPages.sourceLayers = splitReferenceLayers(image,
      plaqueIds.flatMap(id => [registeredPorts[id].overview, registeredPorts[id].reading]), layout, page);
    if (age === 'mature' && groundContact) {
      const {top, bottom, bytes} = matureGroundContact(image);
      if (rootFraming) optionalPages.readingGroundY = Math.max(bottom, optionalPages.readingGroundY);
      const shadow = page('ground-contact', bytes);
      const uv = rect(shadow.width, shadow.height);
      patch(shadow.id, shadow.id, uv.map(([x, y]) => [x, y + top]), uv, quad);
      patches.at(-1).order = -1;
    }
  }
  if (trunkDetail) {
    const [rect, minimumSize] = age === 'mature'
      ? [[450, 570, 200, 220], [993, 1092]]
      : [[440, 550, 170, 200], [844, 993]];
    const tile = readingTrunkDetail(PNG.sync.read(master),
      PNG.sync.read(input(age + '-reading-trunk-donor-v1')), rect, minimumSize, page);
    optionalPages.readingDetail = [...(optionalPages.readingDetail ?? []), tile];
  }
  if (age === 'mature' && shoulderDetails.length > 0) {
    const base = PNG.sync.read(master);
    for (const [side, rect] of shoulderDetails) {
      const donor = PNG.sync.read(input('mature-' + side + '-shoulder-reading-donor-v1'));
      optionalPages.readingDetail.push(readingTrunkDetail(
        base, donor, rect, [1092, 1092], page, side + '-shoulder-detail',
      ));
    }
  }
  if (age === 'middle' && middleDetails.length > 0) {
    const base = PNG.sync.read(master);
    optionalPages.readingDetail ??= [];
    for (const [, sourceId, rect, id] of middleDetails) {
      const donor = PNG.sync.read(input(sourceId));
      optionalPages.readingDetail.push(readingTrunkDetail(base, donor, rect, [1092, 1092], page, id));
    }
  }
  writeFileSync(manifest, JSON.stringify({schemaVersion: 1, canvas: [body.width, body.height],
    masterSha256: body.sha256, ages, pages, patches, ports, plaques, ...optionalPages}));
  console.log(age, auditFidelityArt(manifest));
}
