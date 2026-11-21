import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
mkdirSync(output, { recursive: true });
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const detail = layout.motionDetailSourceDraft.find(item => item.id === 'root-right-outer-toe');
const motion = layout.visibleSource.reviewCandidates.find(item => item.id === detail.id);
const images = [layout.masterPath, detail.source].map(path =>
  'data:image/png;base64,' + readFileSync(new URL(path, root)).toString('base64'));
const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ viewport: { width: 1056, height: 704 } });
  const details = await page.evaluate(async ({ images, detail, motion }) => {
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
      for (const [row, frame] of [base, enriched].entries()) {
        const canvas = surface();
        canvas.putImageData(frame, 0, 0);
        sheet.drawImage(canvas.canvas, column * 352, row * 352, 352, 352);
      }
    }
    document.body.style.margin = '0';
    document.body.append(sheet.canvas);
    return { size, sourceNative: candidate.width, sourcePixelsWithDetail, results };
  }, { images, detail, motion });
  if (!details.sourcePixelsWithDetail || details.results.some(({ rgbChanged, alphaChanged }) => !rgbChanged || alphaChanged)) {
    throw Error(JSON.stringify(details));
  }
  await page.screenshot({ path: fileURLToPath(new URL('右外根趾随动细纹.png', output)) });
  writeFileSync(new URL('右外根趾随动细纹.json', output), JSON.stringify(details, null, 2) + '\n');
  console.log(JSON.stringify(details));
} finally {
  await browser.close();
}
