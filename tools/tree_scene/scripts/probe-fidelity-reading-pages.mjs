import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { PNG } from 'pngjs';

const sourceDir = new URL('../../../build/qa/fidelity-execution-baseline/flutter-scene/', import.meta.url);
const pageSize = 256;
for (const width of [1080, 1290, 2700]) {
  const directory = new URL('阅读分页-' + width + '/', sourceDir);
  mkdirSync(directory, { recursive: true });
  const bytes = readFileSync(new URL('十四区原位母稿-' + width + '-阅读.png', sourceDir));
  const source = PNG.sync.read(bytes);
  const pages = [];
  for (let y = 0; y < source.height; y += pageSize) {
    for (let x = 0; x < source.width; x += pageSize) {
      const maxX = Math.min(source.width, x + pageSize);
      const maxY = Math.min(source.height, y + pageSize);
      let left = maxX, top = maxY, right = x, bottom = y;
      for (let yy = y; yy < maxY; yy++) {
        for (let xx = x; xx < maxX; xx++) {
          if (!source.data[(yy * source.width + xx) * 4 + 3]) continue;
          left = Math.min(left, xx);
          top = Math.min(top, yy);
          right = Math.max(right, xx + 1);
          bottom = Math.max(bottom, yy + 1);
        }
      }
      if (left >= right || top >= bottom) continue;
      const page = new PNG({ width: right - left, height: bottom - top });
      for (let row = 0; row < page.height; row++) {
        const offset = ((row + top) * source.width + left) * 4;
        source.data.copy(page.data, row * page.width * 4, offset, offset + page.width * 4);
      }
      const file = x + '-' + y + '.png';
      const png = PNG.sync.write(page);
      writeFileSync(new URL(file, directory), png);
      pages.push({ file, rect: [left, top, page.width, page.height], bytes: png.length });
    }
  }
  const decodedBytes = pages.reduce((sum, { rect: [, , w, h] }) => sum + w * h * 4, 0);
  const report = { sourceSha256: createHash('sha256').update(bytes).digest('hex'),
    size: [source.width, source.height], pageSize, decodedBytes,
    originalBytes: source.width * source.height * 4, pages };
  writeFileSync(new URL('pages.json', directory), JSON.stringify(report, null, 2) + '\n');
  console.log(JSON.stringify({ width, pages: pages.length, decodedBytes, originalBytes: report.originalBytes }));
}

if (process.argv.includes('--verify')) {
  const result = [360, 430, 900].map(width => {
    const images = ['detail', 'pages'].map(mode => PNG.sync.read(readFileSync(
      new URL('两席阅读-' + width + '-' + mode + '.png', sourceDir),
    )));
    const [plain, paged] = images;
    if (plain.width !== paged.width || plain.height !== paged.height) throw Error('分页与整图尺寸不同');
    let changed = 0;
    for (let i = 0; i < plain.data.length; i += 4) {
      if (plain.data.readUInt32LE(i) !== paged.data.readUInt32LE(i)) changed++;
    }
    const { pages, decodedBytes, originalBytes } = JSON.parse(readFileSync(
      new URL('阅读分页-' + width * 3 + '/pages.json', sourceDir),
    ));
    return { width, pages: pages.length, decodedBytes, originalBytes, changed };
  });
  if (result.some(row => row.changed)) throw Error(JSON.stringify(result));
  writeFileSync(new URL('Flutter阅读分页对照.json', sourceDir), JSON.stringify(result, null, 2) + '\n');
  console.log(JSON.stringify(result));
}
