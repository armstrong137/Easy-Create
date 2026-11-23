import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { chromium } from 'playwright';
import { PNG } from 'pngjs';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/flutter-scene/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const regions = [...layout.detailSourceDraft.regions];
const reading = process.argv.includes('--reading');
const asset = process.argv.includes('--asset');
const wideAsset = process.argv.includes('--wide-asset');
const sampleAudit = process.argv.includes('--sample-audit');
const sceneProof = process.argv.includes('--scene-proof');
const closeup = reading || sampleAudit;
if (sceneProof && !sampleAudit) throw Error('整树图仅用于采样审计');
const registrationFlag = process.argv.indexOf('--registration');
const candidateFiles = new Map();
if (registrationFlag !== -1) {
  if (!sampleAudit && !asset && !wideAsset) throw Error('局部配准仅用于采样审计或独立候选导出');
  const report = JSON.parse(readFileSync(process.argv[registrationFlag + 1], 'utf8'));
  const [left, top, collarWidth, collarHeight] = regions.find(region => region.id === 'root-collar').rect;
  for (const source of report) {
    const name = 'registered-' + source.id + '.png';
    const bytes = readFileSync(source.file);
    if (createHash('sha256').update(bytes).digest('hex') !== source.sha256) {
      throw Error('根颈候选哈希不一致');
    }
    candidateFiles.set(name, bytes);
    for (const [i, patch] of source.patches.entries()) {
      const [u, v, w, h] = patch.bounds;
      if (patch.maskIoU < .97 || patch.rgb > 30 || patch.native.some((n, axis) => n < patch.required[axis]) ||
        u < 0 || v < 0 || u + w > 1 || v + h > 1) continue;
      const [x, y, width, height] = patch.target;
      regions.push({
        id: 'registered-' + source.id + '-' + i,
        source: name,
        woodBand: source.woodBand === true,
        sourceCrop: [u * source.size[0], v * source.size[1], w * source.size[0], h * source.size[1]],
        rect: [left + x * collarWidth, top + y * collarHeight, width * collarWidth, height * collarHeight],
      });
    }
  }
}
const budget = regions.map(region => {
  const bytes = candidateFiles.get(region.source) ?? readFileSync(new URL(region.source, root));
  const native = region.sourceCrop?.slice(2).map(Math.floor) ??
    [bytes.readUInt32BE(16), bytes.readUInt32BE(20)];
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
      body: candidateFiles.get(file) ?? readFileSync(new URL(file, root)), contentType: 'image/png',
      headers: { 'access-control-allow-origin': '*' },
    });
  });
  const wideTiles = [];
  for (const [width, height, tileLeft = 0, tileTop = 0] of sampleAudit ? [[900, 1280]]
    : wideAsset ? [[900, 900], [900, 900, 2700, 0], [900, 900, 0, 2700], [900, 900, 2700, 2700]]
    : asset ? [[860, 860]] : [[360, 800], [430, 932], [900, 1280]]) {
    const tileExtent = width * 3;
    const halo = wideAsset ? 16 : 0;
    const size = tileExtent + halo * 2;
    const frameHeight = closeup ? height * 3 : size;
    const zoom = closeup ? 2 : 1;
    const rasterWidth = wideAsset ? 5400 : tileExtent * zoom;
    const origin = closeup
      ? [size / 2 - 587 * zoom * size / layout.canvas[0], frameHeight * 0.58 - 912 * zoom * size / layout.canvas[0]]
      : [halo - tileLeft, halo - tileTop];
    const suffix = reading ? '-阅读' : '';
    const { png, plain, ...stats } = await page.evaluate(async ({ size, frameHeight, origin, rasterWidth, canvasSize, masterPath, regions, passingIds, sampleAudit, sceneProof, wideAsset }) => {
      const scale = rasterWidth / canvasSize;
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
      scene.drawImage(master, ...origin, rasterWidth, rasterWidth);
      const plain = sampleAudit && !sceneProof ? null : scene.canvas.toDataURL().split(',')[1];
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
        const draw = ctx => ctx.drawImage(texture,
          ...(region.sourceCrop ?? [0, 0, texture.width, texture.height]),
          tx - x0, ty - y0, width * scale, height * scale);
        draw(fine);
        const bandScale = rasterWidth / 5400;
        const coarseRadius = region.woodBand ? 4 * bandScale
          : Math.max(1.5, 3 * (wideAsset ? width * scale : w) / texture.width);
        coarse.filter = 'blur(' + coarseRadius + 'px)';
        draw(coarse);
        const high = fine.getImageData(0, 0, w, h).data;
        const low = coarse.getImageData(0, 0, w, h).data;
        let middle;
        if (region.woodBand) {
          // 保留已配准的木纹中频，滤去供体的细颗粒和低频明暗。
          const band = surface(w, h);
          band.filter = 'blur(' + 1.2 * bandScale + 'px)';
          draw(band);
          middle = band.getImageData(0, 0, w, h).data;
        }
        let bias = [0, 0, 0];
        let localBias;
        const interpolateBias = (grid, x, y, channel) => {
          const u = Math.max(0, Math.min(1, 2 * x - .5));
          const v = Math.max(0, Math.min(1, 2 * y - .5));
          const a = grid[0][channel] * (1 - u) + grid[1][channel] * u;
          const b = grid[2][channel] * (1 - u) + grid[3][channel] * u;
          return a * (1 - v) + b * v;
        };
        if (region.id.startsWith('registered-')) {
          // 用完整配准片区估计，宽屏分块和镜头裁剪必须得到相同校正。
          const fitSize = 96;
          const fitMaster = surface(fitSize, fitSize);
          const fitTexture = surface(fitSize, fitSize);
          fitMaster.drawImage(master, left, top, width, height, 0, 0, fitSize, fitSize);
          fitTexture.filter = 'blur(1px)';
          fitTexture.drawImage(texture, ...region.sourceCrop, 0, 0, fitSize, fitSize);
          const masterColors = fitMaster.getImageData(0, 0, fitSize, fitSize).data;
          const sourceColors = fitTexture.getImageData(0, 0, fitSize, fitSize).data;
          const samples = (offset) => {
            const values = [];
            for (let y = 5 + offset; y < fitSize - 5; y += 5) for (let x = 5 + offset; x < fitSize - 5; x += 5) {
              const i = (y * fitSize + x) * 4;
              if (sourceColors[i + 3] < 248 || masterColors[i + 3] < 248) continue;
              values.push({ x: (x + .5) / fitSize, y: (y + .5) / fitSize,
                channels: [0, 1, 2].map(c => masterColors[i + c] - sourceColors[i + c]) });
            }
            return values;
          };
          const training = samples(0);
          const holdout = samples(2);
          if (training.length >= 30 && holdout.length >= 30) {
            const median = points => bias.map((_, c) => {
              const values = points.map(value => value.channels[c]).sort((a, b) => a - b);
              return Math.max(-12, Math.min(12, values[Math.floor(values.length / 2)]));
            });
            const proposed = median(training);
            const error = offset => holdout.reduce((sum, value) =>
              sum + value.channels.reduce((total, channel, c) => total + Math.abs(channel - offset(value, c)), 0), 0);
            if (error((_, c) => bias[c]) - error((_, c) => proposed[c]) >= 3 * holdout.length) bias = proposed;
            const grid = Array.from({ length: 4 }, (_, i) => {
              const quadrant = training.filter(p => Number(p.x >= .5) + 2 * Number(p.y >= .5) === i);
              return quadrant.length >= 20 ? median(quadrant) : bias;
            });
            if (error((_, c) => bias[c]) - error((p, c) => interpolateBias(grid, p.x, p.y, c)) >= 3 * holdout.length) {
              localBias = grid;
            }
          }
        }
        let contributing = 0;
        const inspectNative = coverage && passingIds.includes(region.id);
        for (let y = 9; y < h - 9; y++) for (let x = 9; x < w - 9; x++) {
          const source = (y * w + x) * 4;
          const pixel = (y0 + y) * size + x0 + x;
          const target = pixel * 4;
          if (high[source + 3] < 220 || low[source + 3] < 220) continue;
          if ([-2, 0, 2].some(dy => [-2, 0, 2].some(dx => rest.data[(pixel + dy * size + dx) * 4 + 3] < 240))) continue;
          let mismatch = 0;
          const u = (x0 + x + .5 - tx) / (width * scale);
          const v = (y0 + y + .5 - ty) / (height * scale);
          for (let c = 0; c < 3; c++) {
            const correction = localBias ? interpolateBias(localBias, u, v, c) : bias[c];
            mismatch += Math.abs(rest.data[target + c] - low[source + c] - correction) / 3;
          }
          const edge = Math.min(x0 + x - tx, y0 + y - ty, right - x0 - x - 1, bottom - y0 - y - 1);
          const match = Math.max(0, 1 - mismatch / 30);
          const strength = (middle ? 1.6 : 0.5) * smooth((edge - 8) / (0.12 * Math.min(width, height) * scale)) * match;
          const woodDelta = middle
            ? Math.max(-19, Math.min(19, .2126 * (middle[source] - low[source]) +
              .7152 * (middle[source + 1] - low[source + 1]) +
              .0722 * (middle[source + 2] - low[source + 2])))
            : 0;
          let amplitude = 0;
          if (coverage) {
            for (let c = 0; c < 3; c++) {
              amplitude = Math.max(amplitude, Math.abs(middle ? woodDelta : high[source + c] - low[source + c]));
            }
            if (inspectNative) {
              coverage[pixel] |= 4;
              if (amplitude * .5 >= 1) coverage[pixel] |= 8;
              if (amplitude * .5 * match >= 1) coverage[pixel] |= 16;
            }
          }
          if (!strength) continue;
          contributing++;
          if (coverage) {
            if (amplitude * strength >= 1) coverage[pixel] |= inspectNative ? 1 : 2;
          }
          for (let c = 0; c < 3; c++) {
            const delta = strength * (middle ? woodDelta : high[source + c] - low[source + c]);
            changes[pixel * 3 + c] += delta;
            strongest[pixel] = Math.max(strongest[pixel], Math.abs(delta));
          }
        }
        regionCounts.push({ id: region.id, contributing, ...(region.id.startsWith('registered-') ? { bias, localBias } : {}) });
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
      const collar = regions.find(region => region.id === 'root-collar').rect;
      const grid = coverageCounts ? Array.from({ length: 12 }, (_, index) => ({
        rect: [collar[0] + index % 4 * collar[2] / 4, collar[1] + Math.floor(index / 4) * collar[3] / 3,
          collar[2] / 4, collar[3] / 3],
        pixels: 0,
      })) : null;
      const gapCauses = { noOpaqueSample: 0, lowSignal: 0, colorMismatch: 0, feather: 0 };
      const seamGaps = [0, 0, 0];
      if (coverageCounts) for (let pixel = 0; pixel < coverage.length; pixel++) {
        const flags = coverage[pixel];
        const value = flags & 3;
        coverageCounts[value]++;
        if (value !== 2) continue;
        if (flags & 16) gapCauses.feather++;
        else if (flags & 8) gapCauses.colorMismatch++;
        else if (flags & 4) gapCauses.lowSignal++;
        else gapCauses.noOpaqueSample++;
        const x = pixel % size, y = Math.floor(pixel / size);
        const sceneX = (x + .5 - origin[0]) / scale;
        for (let i = 0; i < seamGaps.length; i++) {
          const seamX = collar[0] + (i + 1) * collar[2] / 4;
          if (Math.abs(sceneX - seamX) <= 12) seamGaps[i]++;
        }
        const column = Math.floor(((x + .5 - origin[0]) / scale - collar[0]) / (collar[2] / 4));
        const row = Math.floor(((y + .5 - origin[1]) / scale - collar[1]) / (collar[3] / 3));
        if (column >= 0 && column < 4 && row >= 0 && row < 3) grid[row * 4 + column].pixels++;
        underBudgetBounds[0] = Math.min(underBudgetBounds[0], x);
        underBudgetBounds[1] = Math.min(underBudgetBounds[1], y);
        underBudgetBounds[2] = Math.max(underBudgetBounds[2], x + 1);
        underBudgetBounds[3] = Math.max(underBudgetBounds[3], y + 1);
      }
      let gapMap = null;
      if (coverageCounts?.[2]) {
        const [x, y, right, bottom] = underBudgetBounds;
        const w = right - x, h = bottom - y;
        const map = surface(w, h);
        const frame = map.createImageData(w, h);
        for (let dy = 0; dy < h; dy++) for (let dx = 0; dx < w; dx++) {
          const from = ((y + dy) * size + x + dx) * 4;
          const to = (dy * w + dx) * 4;
          frame.data.set(rest.data.subarray(from, from + 4), to);
          if ((coverage[from / 4] & 3) !== 2) continue;
          frame.data[to] = 246;
          frame.data[to + 1] = 25;
          frame.data[to + 2] = 129;
          frame.data[to + 3] = 255;
        }
        map.putImageData(frame, 0, 0);
        gapMap = map.canvas.toDataURL().split(',')[1];
      }
      return { plain, size, frameHeight, origin, rgbChanged, alphaChanged, regionCounts, coverageCounts,
        underBudgetBounds: coverageCounts?.[2] ? underBudgetBounds : null, gapMap, grid, gapCauses, seamGaps,
        png: sampleAudit && !sceneProof ? null : scene.canvas.toDataURL().split(',')[1] };
    }, { size, frameHeight, origin, rasterWidth, canvasSize: layout.canvas[0], masterPath: layout.masterPath, regions,
      passingIds: budget.filter(row => row.meets900).map(row => row.id), sampleAudit, sceneProof, wideAsset });
    if (sampleAudit) {
      const [, passingOnly, underBudgetOnly, both] = stats.coverageCounts;
      if (stats.grid.reduce((sum, cell) => sum + cell.pixels, 0) !== underBudgetOnly ||
        Object.values(stats.gapCauses).reduce((sum, count) => sum + count, 0) !== underBudgetOnly) {
        throw Error('缺口网格计数与像素掩码不一致');
      }
      if (stats.alphaChanged) throw Error('宽屏补绘改变了树体透明度');
      const report = { viewport: [width, height], dpr: 3, zoom, origin, budget,
        coverage: { passingOnly, underBudgetOnly, both, underBudgetBounds: stats.underBudgetBounds },
        regionCounts: stats.regionCounts, gapGrid: stats.grid, gapCauses: stats.gapCauses, seamGaps: stats.seamGaps };
      const suffix = regions.some(region => region.id.startsWith('registered-seam-'))
        ? '-根颈试接-跨缝' : regions.some(region => /^registered-strip-[0-2]-/.test(region.id))
        ? '-根颈试接-多窄带' : regions.some(region => region.id.startsWith('registered-right-strip-'))
          ? '-根颈试接-右带' : candidateFiles.size ? '-根颈试接' : '';
      const name = '宽屏原生采样审计' + suffix + '.json';
      writeFileSync(new URL(name, output), JSON.stringify(report, null, 2) + '\n');
      if (stats.gapMap) {
        writeFileSync(new URL(name.replace('.json', '-缺口.png'), output), Buffer.from(stats.gapMap, 'base64'));
      }
      if (sceneProof) {
        writeFileSync(new URL(name.replace('.json', '-母稿.png'), output), Buffer.from(plain, 'base64'));
        writeFileSync(new URL(name.replace('.json', '-整树.png'), output), Buffer.from(png, 'base64'));
      }
      console.log(JSON.stringify(report.coverage));
      continue;
    }
    delete stats.gapMap;
    delete stats.grid;
    delete stats.gapCauses;
    delete stats.seamGaps;
    if ((!wideAsset && stats.regionCounts.some(row => !row.contributing && !row.outsideViewport)) || stats.alphaChanged || !stats.rgbChanged) {
      throw Error(JSON.stringify(stats));
    }
    if (asset || wideAsset) {
      const directory = new URL(candidateFiles.size ? '../static-art-candidate-registered/' : '../static-art-candidate/', output);
      mkdirSync(directory, { recursive: true });
      const original = PNG.sync.read(Buffer.from(plain, 'base64'));
      const detail = PNG.sync.read(Buffer.from(png, 'base64'));
      const lumaDelta = offset =>
        .2126 * (detail.data[offset] - original.data[offset]) +
        .7152 * (detail.data[offset + 1] - original.data[offset + 1]) +
        .0722 * (detail.data[offset + 2] - original.data[offset + 2]);
      const stride = size * 4;
      const pageSize = wideAsset ? 540 : 516;
      const tiles = [];
      for (let y = 0; y < tileExtent; y += pageSize) for (let x = 0; x < tileExtent; x += pageSize) {
        const tile = new PNG({ width: pageSize, height: pageSize });
        let changed = 0;
        let left = pageSize, top = pageSize, right = 0, bottom = 0;
        for (let dy = 0; dy < pageSize; dy++) for (let dx = 0; dx < pageSize; dx++) {
          const from = ((y + dy + halo) * size + x + dx + halo) * 4;
          if (detail.data.readUInt32LE(from) === original.data.readUInt32LE(from)) continue;
          const to = (dy * pageSize + dx) * 4;
          if (wideAsset) {
            // 计算区带有余量，可在裁掉余量前读取分块边缘的邻像素。
            const center = lumaDelta(from);
            const sign = Math.sign(center);
            const support = Math.max(0, sign * lumaDelta(from - 4), sign * lumaDelta(from + 4),
              sign * lumaDelta(from - stride), sign * lumaDelta(from + stride));
            const delta = sign * Math.min(Math.abs(center), 1.3 * support + 1, 28);
            for (let channel = 0; channel < 3; channel++) {
              tile.data[to + channel] = Math.round(Math.max(0, Math.min(255, original.data[from + channel] + delta)));
            }
            tile.data[to + 3] = 128;
          } else {
            detail.data.copy(tile.data, to, from, from + 4);
            tile.data[to + 3] = 64;
          }
          left = Math.min(left, dx);
          top = Math.min(top, dy);
          right = Math.max(right, dx + 1);
          bottom = Math.max(bottom, dy + 1);
          changed++;
        }
        if (!changed) continue;
        const id = 'reading-detail-' + (wideAsset ? 'wide-' : '') +
          (x + tileLeft) + '-' + (y + tileTop);
        const width = right - left, height = bottom - top;
        const cropped = new PNG({ width, height });
        PNG.bitblt(tile, cropped, left, top, width, height, 0, 0);
        writeFileSync(new URL(id + '.png', directory), PNG.sync.write(cropped));
        tiles.push({ id, rect: [
          x + left + tileLeft, y + top + tileTop, width, height,
        ].map(value => value * layout.canvas[0] / rasterWidth), changed });
      }
      if (!tiles.length) throw Error('没有可打包的高清细节');
      if (wideAsset) wideTiles.push(...tiles);
      else writeFileSync(new URL('reading-detail.json', directory), JSON.stringify({ size, tiles }));
      continue;
    }
    writeFileSync(new URL('未补绘原位母稿-' + size + suffix + '.png', output), Buffer.from(plain, 'base64'));
    writeFileSync(new URL('十四区原位母稿-' + size + suffix + '.png', output), Buffer.from(png, 'base64'));
    writeFileSync(new URL('十四区原位母稿-' + size + suffix + '.json', output), JSON.stringify(stats, null, 2) + '\n');
    console.log(JSON.stringify(stats));
  }
  if (wideAsset) {
    const directory = candidateFiles.size ? '../static-art-candidate-registered/' : '../static-art-candidate/';
    writeFileSync(new URL(directory + 'reading-detail-wide.json', output),
      JSON.stringify({ size: 5400, tiles: wideTiles }));
  }
} finally {
  await browser.close();
}
