import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { chromium } from 'playwright';
import { PNG } from 'pngjs';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/flutter-scene/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const regions = layout.detailSourceDraft.regions;
const reading = process.argv.includes('--reading');
const asset = process.argv.includes('--asset');
const sampleAudit = process.argv.includes('--sample-audit');
const closeup = reading || sampleAudit;
const budget = regions.map(region => {
  const bytes = readFileSync(new URL(region.source, root));
  const native = [bytes.readUInt32BE(16), bytes.readUInt32BE(20)];
  const required = region.rect.slice(2).map((length, axis) =>
    Math.ceil(length * 5400 / layout.canvas[axis]));
  return {
    id: region.id, source: region.source, native, required,
    meets900: native.every((size, axis) => size >= required[axis]),
    sha256: createHash('sha256').update(bytes).digest('hex'),
  };
});
const browser = await chromium.launch({ channel: 'chrome' });
mkdirSync(output, { recursive: true });

try {
  const page = await browser.newPage();
  await page.route('https://fidelity-assets.invalid/**', route => {
    const file = new URL(route.request().url()).pathname.slice(1);
    return route.fulfill({
      body: readFileSync(new URL(file, root)), contentType: 'image/png',
      headers: { 'access-control-allow-origin': '*' },
    });
  });
  for (const [width, height] of sampleAudit ? [[900, 1280]]
    : asset ? [[860, 860]] : [[360, 800], [430, 932], [900, 1280]]) {
    const size = width * 3;
    const frameHeight = closeup ? height * 3 : size;
    const zoom = closeup ? 2 : 1;
    const origin = closeup
      ? [size / 2 - 587 * zoom * size / layout.canvas[0], frameHeight * 0.58 - 912 * zoom * size / layout.canvas[0]]
      : [0, 0];
    const suffix = reading ? '-阅读' : '';
    const { png, plain, ...stats } = await page.evaluate(async ({ size, frameHeight, origin, zoom, canvasSize, masterPath, regions, passingIds, sampleAudit }) => {
      const scale = zoom * size / canvasSize;
      const load = async path => {
        const image = new Image();
        image.crossOrigin = 'anonymous';
        image.src = 'https://fidelity-assets.invalid/' + path;
        await image.decode();
        return image;
      };
      function surface(width, height) {
        const canvas = document.createElement('canvas');
        canvas.width = width;
        canvas.height = height;
        const ctx = canvas.getContext('2d', { willReadFrequently: true });
        ctx.imageSmoothingQuality = 'high';
        return ctx;
      }
      const master = await load(masterPath);
      const scene = surface(size, frameHeight);
      scene.drawImage(master, ...origin, size * zoom, size * zoom);
      const plain = sampleAudit ? null : scene.canvas.toDataURL().split(',')[1];
      const rest = scene.getImageData(0, 0, size, frameHeight);
      const result = scene.createImageData(size, frameHeight);
      result.data.set(rest.data);
      const changes = new Float32Array(size * frameHeight * 3);
      const strongest = new Float32Array(size * frameHeight);
      const coverage = sampleAudit ? new Uint8Array(size * frameHeight) : null;
      const regionCounts = [];
      const smooth = value => {
        const t = Math.max(0, Math.min(1, value));
        return t * t * (3 - 2 * t);
      };
      for (const region of regions) {
        const [left, top, width, height] = region.rect;
        const [tx, ty] = [origin[0] + left * scale, origin[1] + top * scale];
        const [right, bottom] = [tx + width * scale, ty + height * scale];
        const x0 = Math.max(0, Math.floor(tx)), y0 = Math.max(0, Math.floor(ty));
        const x1 = Math.min(size, Math.ceil(right)), y1 = Math.min(frameHeight, Math.ceil(bottom));
        const w = x1 - x0, h = y1 - y0;
        if (w <= 0 || h <= 0) {
          regionCounts.push({ id: region.id, contributing: 0, outsideViewport: true });
          continue;
        }
        const texture = await load(region.source);
        const fine = surface(w, h), coarse = surface(w, h);
        const draw = ctx => ctx.drawImage(texture, tx - x0, ty - y0, width * scale, height * scale);
        draw(fine);
        coarse.filter = 'blur(' + Math.max(1.5, 3 * w / texture.width) + 'px)';
        draw(coarse);
        const high = fine.getImageData(0, 0, w, h).data;
        const low = coarse.getImageData(0, 0, w, h).data;
        let contributing = 0;
        for (let y = 9; y < h - 9; y++) for (let x = 9; x < w - 9; x++) {
          const source = (y * w + x) * 4;
          const pixel = (y0 + y) * size + x0 + x;
          const target = pixel * 4;
          if (high[source + 3] < 220 || low[source + 3] < 220) continue;
          if ([-2, 0, 2].some(dy => [-2, 0, 2].some(dx => rest.data[(pixel + dy * size + dx) * 4 + 3] < 240))) continue;
          let mismatch = 0;
          for (let c = 0; c < 3; c++) mismatch += Math.abs(rest.data[target + c] - low[source + c]) / 3;
          const edge = Math.min(x0 + x - tx, y0 + y - ty, right - x0 - x - 1, bottom - y0 - y - 1);
          const strength = 0.5 * smooth((edge - 8) / (0.12 * Math.min(width, height) * scale)) * Math.max(0, 1 - mismatch / 30);
          if (!strength) continue;
          contributing++;
          if (coverage) {
            const delta = Math.max(...[0, 1, 2].map(c => Math.abs(high[source + c] - low[source + c])));
            if (delta * strength >= 1) coverage[pixel] |= passingIds.includes(region.id) ? 1 : 2;
          }
          for (let c = 0; c < 3; c++) {
            const delta = strength * (high[source + c] - low[source + c]);
            changes[pixel * 3 + c] += delta;
            strongest[pixel] = Math.max(strongest[pixel], Math.abs(delta));
          }
        }
        regionCounts.push({ id: region.id, contributing });
      }
      let rgbChanged = 0, alphaChanged = 0;
      for (let pixel = 0; pixel < strongest.length; pixel++) {
        const i = pixel * 4, delta = pixel * 3;
        const max = Math.max(...changes.subarray(delta, delta + 3).map(Math.abs));
        if (max) {
          const limit = Math.min(1, strongest[pixel] / max);
          for (let c = 0; c < 3; c++) result.data[i + c] += limit * changes[delta + c];
        }
        if (rest.data[i + 3] !== result.data[i + 3]) alphaChanged++;
        if ([0, 1, 2].some(c => rest.data[i + c] !== result.data[i + c])) rgbChanged++;
      }
      scene.putImageData(result, 0, 0);
      const coverageCounts = coverage ? [0, 0, 0, 0] : null;
      const underBudgetBounds = [size, frameHeight, 0, 0];
      if (coverageCounts) for (let pixel = 0; pixel < coverage.length; pixel++) {
        const value = coverage[pixel];
        coverageCounts[value]++;
        if (value !== 2) continue;
        const x = pixel % size, y = Math.floor(pixel / size);
        underBudgetBounds[0] = Math.min(underBudgetBounds[0], x);
        underBudgetBounds[1] = Math.min(underBudgetBounds[1], y);
        underBudgetBounds[2] = Math.max(underBudgetBounds[2], x + 1);
        underBudgetBounds[3] = Math.max(underBudgetBounds[3], y + 1);
      }
      return { plain, size, frameHeight, origin, rgbChanged, alphaChanged, regionCounts, coverageCounts,
        underBudgetBounds: coverageCounts?.[2] ? underBudgetBounds : null,
        png: sampleAudit ? null : scene.canvas.toDataURL().split(',')[1] };
    }, { size, frameHeight, origin, zoom, canvasSize: layout.canvas[0], masterPath: layout.masterPath, regions,
      passingIds: budget.filter(row => row.meets900).map(row => row.id), sampleAudit });
    if (sampleAudit) {
      const [, passingOnly, underBudgetOnly, both] = stats.coverageCounts;
      const report = { viewport: [width, height], dpr: 3, zoom, origin, budget,
        coverage: { passingOnly, underBudgetOnly, both, underBudgetBounds: stats.underBudgetBounds },
        regionCounts: stats.regionCounts };
      writeFileSync(new URL('宽屏原生采样审计.json', output), JSON.stringify(report, null, 2) + '\n');
      console.log(JSON.stringify(report.coverage));
      continue;
    }
    if (stats.regionCounts.some(row => !row.contributing && !row.outsideViewport) || stats.alphaChanged || !stats.rgbChanged) {
      throw Error(JSON.stringify(stats));
    }
    if (asset) {
      const directory = new URL('../static-art-candidate/', output);
      mkdirSync(directory, { recursive: true });
      const original = PNG.sync.read(Buffer.from(plain, 'base64'));
      const detail = PNG.sync.read(Buffer.from(png, 'base64'));
      const pageSize = 516;
      const tiles = [];
      for (let y = 0; y < size; y += pageSize) for (let x = 0; x < size; x += pageSize) {
        const tile = new PNG({ width: pageSize, height: pageSize });
        let changed = 0;
        let left = pageSize, top = pageSize, right = 0, bottom = 0;
        for (let dy = 0; dy < pageSize; dy++) for (let dx = 0; dx < pageSize; dx++) {
          const from = ((y + dy) * size + x + dx) * 4;
          if (detail.data.readUInt32LE(from) === original.data.readUInt32LE(from)) continue;
          detail.data.copy(tile.data, (dy * pageSize + dx) * 4, from, from + 4);
          // 跨渲染器采样相位可能不同，限幅以免覆盖母稿的局部明暗。
          tile.data[(dy * pageSize + dx) * 4 + 3] = 64;
          left = Math.min(left, dx);
          top = Math.min(top, dy);
          right = Math.max(right, dx + 1);
          bottom = Math.max(bottom, dy + 1);
          changed++;
        }
        if (!changed) continue;
        const id = 'reading-detail-' + x + '-' + y;
        const width = right - left, height = bottom - top;
        const cropped = new PNG({ width, height });
        PNG.bitblt(tile, cropped, left, top, width, height, 0, 0);
        writeFileSync(new URL(id + '.png', directory), PNG.sync.write(cropped));
        tiles.push({ id, rect: [x + left, y + top, width, height].map(value => value * layout.canvas[0] / size), changed });
      }
      writeFileSync(new URL('reading-detail.json', directory), JSON.stringify({ size, tiles }));
      if (!tiles.length) throw Error('没有可打包的高清细节');
      continue;
    }
    writeFileSync(new URL('未补绘原位母稿-' + size + suffix + '.png', output), Buffer.from(plain, 'base64'));
    writeFileSync(new URL('十四区原位母稿-' + size + suffix + '.png', output), Buffer.from(png, 'base64'));
    writeFileSync(new URL('十四区原位母稿-' + size + suffix + '.json', output), JSON.stringify(stats, null, 2) + '\n');
    console.log(JSON.stringify(stats));
  }
} finally {
  await browser.close();
}
