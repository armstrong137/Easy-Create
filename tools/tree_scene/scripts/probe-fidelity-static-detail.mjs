import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { chromium } from 'playwright';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/flutter-scene/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const regions = layout.detailSourceDraft.regions;
const reading = process.argv.includes('--reading');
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
  for (const [width, height] of [[360, 800], [430, 932], [900, 1280]]) {
    const size = width * 3;
    const frameHeight = reading ? height * 3 : size;
    const zoom = reading ? 2 : 1;
    const origin = reading
      ? [size / 2 - 587 * zoom * size / layout.canvas[0], frameHeight * 0.58 - 912 * zoom * size / layout.canvas[0]]
      : [0, 0];
    const suffix = reading ? '-阅读' : '';
    const { png, plain, ...stats } = await page.evaluate(async ({ size, frameHeight, origin, zoom, canvasSize, masterPath, regions }) => {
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
      const plain = scene.canvas.toDataURL().split(',')[1];
      const rest = scene.getImageData(0, 0, size, frameHeight);
      const result = scene.createImageData(size, frameHeight);
      result.data.set(rest.data);
      const changes = new Float32Array(size * frameHeight * 3);
      const strongest = new Float32Array(size * frameHeight);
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
      return { plain, size, frameHeight, origin, rgbChanged, alphaChanged, regionCounts, png: scene.canvas.toDataURL().split(',')[1] };
    }, { size, frameHeight, origin, zoom, canvasSize: layout.canvas[0], masterPath: layout.masterPath, regions });
    if (stats.regionCounts.some(row => !row.contributing && !row.outsideViewport) || stats.alphaChanged || !stats.rgbChanged) {
      throw Error(JSON.stringify(stats));
    }
    writeFileSync(new URL('未补绘原位母稿-' + size + suffix + '.png', output), Buffer.from(plain, 'base64'));
    writeFileSync(new URL('十四区原位母稿-' + size + suffix + '.png', output), Buffer.from(png, 'base64'));
   writeFileSync(new URL('十四区原位母稿-' + size + suffix + '.json', output), JSON.stringify(stats, null, 2) + '\n');
    console.log(JSON.stringify(stats));
  }
} finally {
  await browser.close();
}
