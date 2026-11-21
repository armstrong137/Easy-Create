import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';
import { PNG } from 'pngjs';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
mkdirSync(output, { recursive: true });
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const detail = layout.motionDetailSourceDraft.find(item => item.id === 'root-right-outer-toe');
const motion = layout.visibleSource.reviewCandidates.find(item => item.id === detail.id);
const images = [layout.masterPath, detail.source].map(path =>
  'data:image/png;base64,' + readFileSync(new URL(path, root)).toString('base64'));
const overview = process.argv.includes('--overview');
const reading = process.argv.includes('--reading');
const exportTextures = process.argv.includes('--export-textures');
const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ viewport: { width: 1056, height: 704 } });
  const details = await page.evaluate(async ({ images, detail, motion, overview, exportTextures }) => {
    const [master, candidate] = await Promise.all(images.map(async src => {
      const image = new Image();
      image.src = src;
      await image.decode();
      return image;
    }));
    const [left, top, width, height] = detail.rect;
    const size = detail.minimumNative900Dpr3[0];
    const scale = size / width;
    function surface(w = size, h = size) {
      const canvas = document.createElement('canvas');
      canvas.width = w;
      canvas.height = h;
      const ctx = canvas.getContext('2d', { willReadFrequently: true });
      ctx.imageSmoothingQuality = 'high';
      return ctx;
    }
    const original = surface();
    original.drawImage(master, left, top, width, height, 0, 0, size, size);
    const source = original.getImageData(0, 0, size, size).data;
    const fine = surface(), coarse = surface();
    fine.drawImage(candidate, 0, 0, size, size);
    coarse.filter = 'blur(3px)';
    coarse.drawImage(candidate, 0, 0, size, size);
    const sharp = fine.getImageData(0, 0, size, size).data;
    const blurred = coarse.getImageData(0, 0, size, size).data;
    const contour = new Path2D('M' + motion.polygon.join('L') + 'Z');
    const owned = new Uint8Array(size * size);
    const residual = new Float32Array(size * size * 3);
    let sourcePixelsWithDetail = 0;
    for (let y = 2; y < size - 2; y++) for (let x = 2; x < size - 2; x++) {
      const pixel = y * size + x;
      const offset = pixel * 4;
      if (!original.isPointInPath(contour, left + (x + 0.5) / scale, top + (y + 0.5) / scale)) continue;
      owned[pixel] = 1;
      if (sharp[offset + 3] < 240 || blurred[offset + 3] < 240) continue;
      if ([-2, 0, 2].some(dy => [-2, 0, 2].some(dx => source[(pixel + dy * size + dx) * 4 + 3] < 240))) continue;
      let mismatch = 0;
      for (let c = 0; c < 3; c++) mismatch += Math.abs(source[offset + c] - blurred[offset + c]) / 3;
      const strength = 0.6 * Math.max(0, 1 - mismatch / 38);
      if (!strength) continue;
      sourcePixelsWithDetail++;
      for (let c = 0; c < 3; c++) residual[pixel * 3 + c] = strength * (sharp[offset + c] - blurred[offset + c]);
    }

    const { fixedRadius, fullAngleRadius, reviewAngles } = motion.fixedJointMotionDraft;
    const pivot = motion.anchor.map((value, axis) => (value + 0.5 - detail.rect[axis]) * scale - 0.5);
    const sheet = surface(1056, 704);
    sheet.fillStyle = '#f5ead0';
    sheet.fillRect(0, 0, 1056, 704);
    const results = [];
    const projectedDeltas = [];
    const textures = [];
    for (const [column, angle] of reviewAngles.entries()) {
      const base = original.createImageData(size, size), enriched = original.createImageData(size, size);
      let rgbChanged = 0, maxDelta = 0;
      for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
        const pixel = y * size + x;
        const offset = pixel * 4;
        const dx = x - pivot[0], dy = y - pivot[1];
        const radius = Math.hypot(dx, dy) / scale;
        const t = Math.max(0, Math.min(1, (radius - fixedRadius) / (fullAngleRadius - fixedRadius)));
        const radians = -angle * Math.PI / 180 * t ** 2 * (3 - 2 * t);
        const sx = pivot[0] + dx * Math.cos(radians) - dy * Math.sin(radians);
        const sy = pivot[1] + dx * Math.sin(radians) + dy * Math.cos(radians);
        const wood = [0, 0, 0], texture = [0, 0, 0];
        let alpha = 0;
        for (let yy = Math.floor(sy); yy <= Math.floor(sy) + 1; yy++) {
          for (let xx = Math.floor(sx); xx <= Math.floor(sx) + 1; xx++) {
            if (xx < 0 || xx >= size || yy < 0 || yy >= size) continue;
            const from = yy * size + xx;
            if (!owned[from]) continue;
            const weight = source[from * 4 + 3] * (1 - Math.abs(sx - xx)) * (1 - Math.abs(sy - yy));
            alpha += weight;
            for (let c = 0; c < 3; c++) {
              wood[c] += source[from * 4 + c] * weight;
              texture[c] += residual[from * 3 + c] * weight;
            }
          }
        }
        const backing = owned[pixel] ? 0 : source[offset + 3] * (1 - alpha / 255);
        const total = alpha + backing;
        base.data[offset + 3] = enriched.data[offset + 3] = total;
        let changed = false;
        if (total > 0) for (let c = 0; c < 3; c++) {
          const color = wood[c] + source[offset + c] * backing;
          base.data[offset + c] = color / total;
          enriched.data[offset + c] = (color + texture[c]) / total;
          const delta = Math.abs(base.data[offset + c] - enriched.data[offset + c]);
          maxDelta = Math.max(maxDelta, delta);
          changed ||= delta > 0;
        }
        if (changed) rgbChanged++;
      }
      let alphaChanged = 0;
      for (let i = 3; i < base.data.length; i += 4) if (base.data[i] !== enriched.data[i]) alphaChanged++;
      results.push({ angle, rgbChanged, maxDelta, alphaChanged });
      if (overview) {
        const pixels = [];
        for (let i = 0; i < base.data.length; i += 4) {
          const rgb = [0, 1, 2].map(c => enriched.data[i + c] - base.data[i + c]);
          if (rgb.some(Boolean)) pixels.push([i / 4, ...rgb]);
        }
        projectedDeltas.push(pixels);
      }
      for (const [row, frame] of [base, enriched].entries()) {
        const canvas = surface();
        canvas.putImageData(frame, 0, 0);
        if (exportTextures && angle === 0) textures.push(canvas.canvas.toDataURL('image/png').split(',')[1]);
        sheet.drawImage(canvas.canvas, column * 352, row * 352, 352, 352);
      }
    }
    document.body.style.margin = '0';
    document.body.append(sheet.canvas);
    return { size, sourceNative: candidate.width, sourcePixelsWithDetail, results, projectedDeltas, textures };
  }, { images, detail, motion, overview: overview || reading, exportTextures });
  if (!details.sourcePixelsWithDetail || details.results.some(({ rgbChanged, alphaChanged }) => !rgbChanged || alphaChanged)) {
    throw Error(JSON.stringify(details));
  }
  await page.screenshot({ path: fileURLToPath(new URL('右外根趾随动细纹.png', output)) });
  const { projectedDeltas, textures, ...localReport } = details;
  writeFileSync(new URL('右外根趾随动细纹.json', output), JSON.stringify(localReport, null, 2) + '\n');
  console.log(JSON.stringify(localReport));
  for (const [index, bytes] of textures.entries()) {
    writeFileSync(new URL('右外根趾UV试验纹理-' + index + '.png', output), Buffer.from(bytes, 'base64'));
  }
  if (overview || reading) composeScene(projectedDeltas, details.size);
} finally {
  await browser.close();
}

function composeScene(deltas, size) {
  const archive = new URL('../../../docs/Reports/Codex/二维保真执行/', import.meta.url);
  const [width, height] = reading ? [430, 932] : [900, 1280];
  const dpr = 3;
  const outputName = reading ? '右外根趾高清阅读' : '右外根趾高清全景';
  const anchors = reading
    ? JSON.parse(readFileSync(new URL('冠根阅读右移诊断对照.json', archive))).find(row => row.pose === 2).frames
    : [];
  const scale = (reading ? 2 : 1) * width * dpr / layout.canvas[0];
  const [left, top, patchWidth, patchHeight] = detail.rect;
  const ox = left * scale + (reading ? width * dpr / 2 - 860 * scale : 0);
  const oy = top * scale + (reading ? height * 0.58 * dpr - 912 * scale : (height - width) * dpr / 2);
  const indices = reading ? [2] : [0, 1, 2];
  const results = indices.map(index => {
    const corrections = deltas[index];
    const baselineFile = new URL((reading ? '冠根阅读右移诊断430-姿态' : '冠根枝牌高清共场900-姿态') + index + '.png', archive);
    const baseline = PNG.sync.read(readFileSync(baselineFile));
    if (baseline.width !== width * dpr || baseline.height !== height * dpr) throw Error('共场基线尺寸不符');
    const accumulated = new Map();
    const sampleWeight = reading ? (patchWidth * scale / size) * (patchHeight * scale / size) : 0.25;
    for (const [pixel, ...rgb] of corrections) {
      const x = Math.floor(ox + (pixel % size + 0.5) * patchWidth * scale / size);
      const y = Math.floor(oy + (Math.floor(pixel / size) + 0.5) * patchHeight * scale / size);
      if (x < 0 || x >= baseline.width || y < 0 || y >= baseline.height) continue;
      const target = y * baseline.width + x;
      const channels = accumulated.get(target) ?? [0, 0, 0];
      for (let c = 0; c < 3; c++) channels[c] += rgb[c] * sampleWeight;
      accumulated.set(target, channels);
    }
    let rgbChanged = 0, maxDelta = 0;
    for (const [pixel, rgb] of accumulated) {
      let changed = false;
      for (let c = 0; c < 3; c++) {
        const offset = pixel * 4 + c;
        const before = baseline.data[offset];
        baseline.data[offset] = Math.max(0, Math.min(255, Math.round(before + rgb[c])));
        const delta = Math.abs(baseline.data[offset] - before);
        maxDelta = Math.max(maxDelta, delta);
        changed ||= delta > 0;
      }
      if (changed) rgbChanged++;
    }
    if (!rgbChanged) throw Error('全景中未出现随动细纹');
    writeFileSync(new URL(outputName + '-姿态' + index + '.png', output), PNG.sync.write(baseline));
    const original = PNG.sync.read(readFileSync(baselineFile));
    let outsideChanged = 0, alphaChanged = 0, plaqueRectChanged = 0;
    for (let i = 0; i < baseline.data.length; i += 4) {
      if (baseline.data[i + 3] !== original.data[i + 3]) alphaChanged++;
      if (baseline.data.readUInt32LE(i) === original.data.readUInt32LE(i)) continue;
      const pixel = i / 4;
      const x = pixel % baseline.width;
      const y = Math.floor(pixel / baseline.width);
      if (anchors.some(({ fullImageRect: [l, t, w, h] }) =>
        x / dpr >= l && x / dpr < l + w && y / dpr >= t && y / dpr < t + h)) plaqueRectChanged++;
      if (x < Math.floor(ox) || x >= Math.ceil(ox + patchWidth * scale)
        || y < Math.floor(oy) || y >= Math.ceil(oy + patchHeight * scale)) outsideChanged++;
    }
    if (outsideChanged || alphaChanged || plaqueRectChanged) throw Error('全景细纹影响超出目标补绘范围');
    return { index, rgbChanged, maxDelta, outsideChanged, alphaChanged, plaqueRectChanged };
  });
  const report = { viewport: [width, height], dpr, patchPhysical: [ox, oy, patchWidth * scale, patchHeight * scale], results };
  writeFileSync(new URL(outputName + '.json', output), JSON.stringify(report, null, 2) + '\n');
  console.log(JSON.stringify(report));
}
