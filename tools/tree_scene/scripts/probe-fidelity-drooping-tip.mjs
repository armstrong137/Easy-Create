import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const sourceDir = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', sourceDir)));
const candidate = layout.visibleSource.reviewCandidates[0];
const source = 'data:image/png;base64,' + readFileSync(new URL(layout.masterPath, sourceDir)).toString('base64');
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
mkdirSync(output, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ viewport: { width: 990, height: 720 } });
  const evidence = await page.evaluate(async ({ source, candidate }) => {
    const image = new Image();
    image.src = source;
    await image.decode();
    const [left, top, width, height] = [955, 728, 165, 120];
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
    const [x0, y0, x1, y1] = candidate.hiddenExtensionRequest.region;
    const firstAngle = Math.min(...reviewAngles);
    const lastAngle = Math.max(...reviewAngles);
    for (let angle = firstAngle; angle <= lastAngle; angle += 0.5) {
      const rendered = surface(width, height);
      const pixels = rendered.createImageData(width, height);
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
            if (Math.hypot(x + 0.5 - px, y + 0.5 - py) <= fixedRadius) fixedAreaChanges++;
            if (x === 0 || y === 0 || x === width - 1 || y === height - 1) changedAtCropEdge++;
          }
          if (alpha >= 128 && parent.data[offset + 3] >= 128) newParentOverlaps++;
          if (tip.data[offset + 3] >= 128 && pixels.data[offset + 3] < 8) newlyTransparentSourcePixels++;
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
      rendered.putImageData(pixels, 0, 0);
      for (const [row, color] of ['#101010', '#fff', '#f5ead0'].entries()) {
        sheet.fillStyle = color;
        sheet.fillRect(column * width * 2, row * height * 2, width * 2, height * 2);
        sheet.imageSmoothingQuality = 'high';
        sheet.drawImage(rendered.canvas, column * width * 2, row * height * 2, width * 2, height * 2);
      }
    }
    document.body.style.margin = '0';
    document.body.append(sheet.canvas);
    return { crop: [left, top, width, height], pivot: candidate.anchor, joint: candidate.hiddenExtensionRequest.region, results };
  }, { source, candidate });

  if (evidence.results.some(({ angle, changed, jointChanges, fixedAreaChanges, changedAtCropEdge }) =>
    (angle === 0 ? changed !== 0 : changed === 0) || jointChanges !== 0 || fixedAreaChanges !== 0 || changedAtCropEdge !== 0)) {
    throw Error(JSON.stringify(evidence));
  }
  writeFileSync(new URL('细梢独立层转角扫描.json', output), JSON.stringify(evidence, null, 2) + '\n');
  await page.locator('canvas').screenshot({ path: fileURLToPath(new URL('细梢独立层转角扫描.png', output)) });
  const peak = key => Math.max(...evidence.results.map(row => row[key]));
  console.log(JSON.stringify({
    frames: evidence.results.length,
    peakNewParentOverlaps: peak('newParentOverlaps'),
    peakNewlyTransparentSourcePixels: peak('newlyTransparentSourcePixels'),
  }));
} finally {
  await browser.close();
}
