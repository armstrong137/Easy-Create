import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const sourceDir = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', sourceDir)));
const candidateId = process.argv[2] ?? 'crown-front-right-drooping-tip';
const visible = [layout.visibleSource, layout.middleVisibleSource]
  .find(item => item.reviewCandidates.some(region => region.id === candidateId));
const candidate = visible?.reviewCandidates.find(region => region.id === candidateId);
if (!candidate) throw Error('未登记的细梢 ' + candidateId);
const crop = candidate.reviewCrop ?? [955, 728, 165, 120];
const outputPrefix = candidate.reviewCrop ? candidate.id + '-' : '';
const source = 'data:image/png;base64,' + readFileSync(new URL(visible.sourcePath, sourceDir)).toString('base64');
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
mkdirSync(output, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ viewport: { width: crop[2] * 6, height: crop[3] * 6 } });
  const evidence = await page.evaluate(async ({ source, candidate, crop }) => {
    const image = new Image();
    image.src = source;
    await image.decode();
    const [left, top, width, height] = crop;
    const [px, py] = candidate.anchor.map((value, axis) => value + 0.5 - [left, top][axis]);
    function surface(w, h) {
      const canvas = document.createElement('canvas');
      canvas.width = w;
      canvas.height = h;
      return canvas.getContext('2d', { willReadFrequently: true });
    }
    const reference = surface(width, height);
    reference.drawImage(image, -left, -top);
    const original = reference.getImageData(0, 0, width, height);
    const parent = reference.createImageData(width, height);
    const tip = reference.createImageData(width, height);
    const polygon = new Path2D('M' + candidate.polygon.join('L') + 'Z');
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        const offset = (y * width + x) * 4;
        const layer = reference.isPointInPath(polygon, left + x + 0.5, top + y + 0.5) ? tip : parent;
        layer.data.set(original.data.subarray(offset, offset + 4), offset);
      }
    }

    const { fixedRadius, fullAngleRadius, reviewAngles } = candidate.fixedJointMotionDraft;
    // 固定接合附近的原像素，远端沿同一半径逐渐取得完整转角。
    function sampleTip(x, y, angle) {
      const dx = x + 0.5 - px;
      const dy = y + 0.5 - py;
      const progress = Math.max(0, Math.min(1, (Math.hypot(dx, dy) - fixedRadius) / (fullAngleRadius - fixedRadius)));
      const radians = -angle * Math.PI / 180 * progress ** 2 * (3 - 2 * progress);
      const sx = px + dx * Math.cos(radians) - dy * Math.sin(radians) - 0.5;
      const sy = py + dx * Math.sin(radians) + dy * Math.cos(radians) - 0.5;
      const x0 = Math.floor(sx);
      const y0 = Math.floor(sy);
      const color = [0, 0, 0, 0];
      for (let yy = y0; yy <= y0 + 1; yy++) {
        for (let xx = x0; xx <= x0 + 1; xx++) {
          if (xx < 0 || xx >= width || yy < 0 || yy >= height) continue;
          const offset = (yy * width + xx) * 4;
          const a = tip.data[offset + 3] * (1 - Math.abs(xx - sx)) * (1 - Math.abs(yy - sy));
          for (let c = 0; c < 3; c++) color[c] += tip.data[offset + c] * a;
          color[3] += a;
        }
      }
      return color;
    }

    const sheet = surface(width * 6, height * 6);
    const results = [];
    const posePatches = [];
    const swept = {
      negative: { exposed: new Set(), overlap: new Set() },
      positive: { exposed: new Set(), overlap: new Set() },
    };
    const [x0, y0, x1, y1] = candidate.hiddenExtensionRequest.region;
    const firstAngle = Math.min(...reviewAngles);
    const lastAngle = Math.max(...reviewAngles);
    for (let angle = firstAngle; angle <= lastAngle; angle += 0.5) {
      const rendered = surface(width, height);
      const pixels = rendered.createImageData(width, height);
      const sweep = angle < 0 ? swept.negative : swept.positive;
      const patch = reviewAngles.includes(angle) ? [] : null;
      let changed = 0;
      let jointChanges = 0;
      let fixedAreaChanges = 0;
      let changedAtCropEdge = 0;
      let newParentOverlaps = 0;
      let newlyTransparentSourcePixels = 0;
      let jointHoles = 0;
      let jointOpeningsFilled = 0;
      for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
          const offset = (y * width + x) * 4;
          const [r, g, b, alpha] = sampleTip(x, y, angle);
          const backingAlpha = parent.data[offset + 3] * (1 - alpha / 255);
          const totalAlpha = alpha + backingAlpha;
          if (totalAlpha > 0) {
            for (const [c, premultiplied] of [r, g, b].entries()) {
              pixels.data[offset + c] = (premultiplied + parent.data[offset + c] * backingAlpha) / totalAlpha;
            }
            pixels.data[offset + 3] = totalAlpha;
          }
          const different = pixels.data.subarray(offset, offset + 4).some((value, c) => value !== original.data[offset + c]);
          if (different) {
            changed++;
            if (patch) patch.push(offset / 4, ...pixels.data.subarray(offset, offset + 4));
            if (Math.hypot(x + 0.5 - px, y + 0.5 - py) <= fixedRadius) fixedAreaChanges++;
            if (x === 0 || y === 0 || x === width - 1 || y === height - 1) changedAtCropEdge++;
          }
          if (alpha >= 128 && parent.data[offset + 3] >= 128) {
            newParentOverlaps++;
            sweep.overlap.add(offset / 4);
          }
          if (tip.data[offset + 3] >= 128 && pixels.data[offset + 3] < 8) {
            newlyTransparentSourcePixels++;
            sweep.exposed.add(offset / 4);
          }
          if (left + x < x0 || left + x >= x1 || top + y < y0 || top + y >= y1) continue;
          if (different) jointChanges++;
          const fromAlpha = original.data[offset + 3];
          const toAlpha = pixels.data[offset + 3];
          if (fromAlpha >= 128 && toAlpha < 8) jointHoles++;
          if (fromAlpha < 8 && toAlpha >= 128) jointOpeningsFilled++;
        }
      }
      results.push({
        angle, changed, jointChanges, jointHoles, jointOpeningsFilled,
        fixedAreaChanges, changedAtCropEdge, newParentOverlaps, newlyTransparentSourcePixels,
      });
      const column = reviewAngles.indexOf(angle);
      if (column < 0) continue;
      posePatches.push({ angle, patch });
      rendered.putImageData(pixels, 0, 0);
      for (const [row, color] of ['#101010', '#fff', '#f5ead0'].entries()) {
        sheet.fillStyle = color;
        sheet.fillRect(column * width * 2, row * height * 2, width * 2, height * 2);
        sheet.imageSmoothingQuality = 'high';
        sheet.drawImage(rendered.canvas, column * width * 2, row * height * 2, width * 2, height * 2);
      }
    }
    const overlay = surface(width * 6, height * 3);
    const summaries = [];
    for (const [column, [direction, { exposed, overlap }]] of Object.entries(swept).entries()) {
      const start = column * width * 3;
      overlay.fillStyle = '#f5ead0';
      overlay.fillRect(start, 0, width * 3, height * 3);
      overlay.drawImage(reference.canvas, start, 0, width * 3, height * 3);
      for (const [points, color] of [[exposed, '#ffd400ad'], [overlap, '#ff22b2d9']]) {
        overlay.fillStyle = color;
        for (const point of points) overlay.fillRect(start + (point % width) * 3, Math.floor(point / width) * 3, 3, 3);
      }
      overlay.strokeStyle = '#00bce9';
      overlay.strokeRect(start + (x0 - left) * 3, (y0 - top) * 3, (x1 - x0) * 3, (y1 - y0) * 3);
      const toSource = point => [left + point % width, top + Math.floor(point / width)];
      summaries.push({ direction, exposed: [...exposed].map(toSource), overlap: [...overlap].map(toSource) });
    }
    overlay.canvas.id = 'sweep';
    sheet.canvas.id = 'poses';
    document.body.append(overlay.canvas);
    document.body.style.margin = '0';
    document.body.append(sheet.canvas);
    return { crop: [left, top, width, height], pivot: candidate.anchor, joint: candidate.hiddenExtensionRequest.region, results, swept: summaries, posePatches };
  }, { source, candidate, crop });

  if (evidence.results.some(({ angle, changed, jointChanges, fixedAreaChanges, changedAtCropEdge }) =>
    (angle === 0 ? changed !== 0 : changed === 0) || jointChanges !== 0 || fixedAreaChanges !== 0 || changedAtCropEdge !== 0)) {
    throw Error(JSON.stringify(evidence));
  }
  const { posePatches, ...scan } = evidence;
  writeFileSync(new URL(outputPrefix + '细梢独立层转角扫描.json', output), JSON.stringify(scan, null, 2) + '\n');
  writeFileSync(new URL(candidateId + '-poses.json', output), JSON.stringify({ crop, posePatches }));
  await page.locator('#poses').screenshot({ path: fileURLToPath(new URL(outputPrefix + '细梢独立层转角扫描.png', output)) });
  await page.locator('#sweep').screenshot({ path: fileURLToPath(new URL(outputPrefix + '细梢扫过区域母稿定位.png', output)) });
  const sweepReport = evidence.swept.map(({ direction, exposed, overlap }) => ({
    direction, exposedCount: exposed.length, overlapCount: overlap.length, exposed, overlap,
  }));
  writeFileSync(new URL(outputPrefix + '细梢扫过区域母稿坐标.json', output), JSON.stringify(sweepReport) + '\n');
  const peak = key => Math.max(...evidence.results.map(row => row[key]));
  console.log(JSON.stringify({
    frames: evidence.results.length,
    peakNewParentOverlaps: peak('newParentOverlaps'),
    peakNewlyTransparentSourcePixels: peak('newlyTransparentSourcePixels'),
  }));
} finally {
  await browser.close();
}
