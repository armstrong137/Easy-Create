import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';
import { chromium } from 'playwright';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const source = readFileSync(new URL(layout.masterPath, root));
if (createHash('sha256').update(source).digest('hex') !== layout.masterSha256) throw Error('母稿哈希不符');
const master = PNG.sync.read(source);
const probe = fileURLToPath(new URL('probe-fidelity-drooping-tip.mjs', import.meta.url));
const tips = layout.visibleSource.reviewCandidates.map(({ id }) => {
  execFileSync(process.execPath, [probe, id], { stdio: 'inherit' });
  return { id, ...JSON.parse(readFileSync(new URL(id + '-poses.json', output))) };
});

const results = [];
const buffers = [];
for (const poseIndex of [0, 1, 2]) {
  const rendered = new PNG({ width: master.width, height: master.height });
  master.data.copy(rendered.data);
  const touched = new Set();
  const tipResults = [];
  for (const { id, crop: [left, top, width, height], posePatches } of tips) {
    const { angle, patch } = posePatches[poseIndex];
    let changed = 0;
    for (let i = 0; i < patch.length; i += 5) {
      const local = patch[i];
      if (local < 0 || local >= width * height) throw Error('裁片坐标越界');
      const x = left + local % width;
      const y = top + Math.floor(local / width);
      if (x < 0 || y < 0 || x >= master.width || y >= master.height) throw Error('母稿坐标越界');
      const pixel = y * master.width + x;
      if (touched.has(pixel)) throw Error('多支细梢重复覆盖母稿像素');
      touched.add(pixel);
      const offset = pixel * 4;
      for (let c = 0; c < 4; c++) rendered.data[offset + c] = patch[i + c + 1];
      if (rendered.data.readUInt32LE(offset) !== master.data.readUInt32LE(offset)) changed++;
    }
    if ((angle === 0) !== (changed === 0)) throw Error(id + ' 的位移结果异常');
    tipResults.push({ id, angle, changed });
  }
  if (poseIndex === 1 && !rendered.data.equals(master.data)) throw Error('整树原位与母稿不一致');
  const png = PNG.sync.write(rendered);
  buffers.push(png);
  writeFileSync(new URL('三支细梢整树-' + poseIndex + '.png', output), png);
  results.push({ poseIndex, rgbaChanged: tipResults.reduce((sum, tip) => sum + tip.changed, 0), tips: tipResults });
}

const browser = await chromium.launch({ channel: 'chrome' });
try {
  const height = 370 + tips.length * 210;
  const page = await browser.newPage({ viewport: { width: 1080, height } });
  await page.setContent('<body style="margin:0;background:#f5ead0"><canvas width="1080" height="' + height + '"></canvas>');
  await page.evaluate(async ({ images, crops }) => {
    const ctx = document.querySelector('canvas').getContext('2d');
    ctx.imageSmoothingQuality = 'high';
    for (const [index, src] of images.entries()) {
      const image = new Image();
      image.src = 'data:image/png;base64,' + src;
      await image.decode();
      ctx.drawImage(image, index * 360, 0, 360, 360);
      for (const [row, crop] of crops.entries()) {
        const [x, y, width, height] = crop;
        const scale = Math.min(270 / width, 200 / height);
        ctx.drawImage(image, x, y, width, height,
          index * 360 + (360 - width * scale) / 2, 365 + row * 210, width * scale, height * scale);
      }
    }
  }, {
    images: buffers.map(buffer => buffer.toString('base64')),
    crops: tips.map(tip => tip.crop),
  });
  await page.screenshot({ path: fileURLToPath(new URL('三支细梢整树联验.png', output)) });
} finally {
  await browser.close();
}
writeFileSync(new URL('三支细梢整树联验.json', output), JSON.stringify(results, null, 2) + '\n');
console.log(JSON.stringify(results));
