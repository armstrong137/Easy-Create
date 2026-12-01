import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { chromium } from 'playwright';
import { fidelityHash } from './stage-fidelity-candidate.mjs';

const root = resolve('assets/source/magic_tree/fidelity_v1');
const output = resolve('build/qa/fidelity-execution-baseline');
const registry = JSON.parse(readFileSync(resolve(root, 'manifest.json'), 'utf8'));
const layout = JSON.parse(readFileSync(resolve(root, 'art_layout.json'), 'utf8'));
const { ages, labels, rightLowerBranch } = layout.staticAgeLandmarks;
const specimens = ages.map(({ id, source, points }) => {
  const entry = registry.sources.find(record => record.path === source);
  const bytes = readFileSync(resolve(root, source));
  if (!entry || fidelityHash(bytes) !== entry.sha256 || points.length !== labels.length) {
    throw Error(id + ' 观察点源图未登记或哈希不符');
  }
  const image = PNG.sync.read(bytes);
  const axis = rightLowerBranch.axes[id] ?? [];
  let axisAlphaMin = 255;
  let axisSamples = 0;
  for (let i = 1; i < axis.length; i++) {
    const [ax, ay] = axis[i - 1], [bx, by] = axis[i];
    const steps = Math.ceil(2 * Math.hypot(bx - ax, by - ay));
    for (let j = 0; j <= steps; j++) {
      const x = Math.round(ax + (bx - ax) * j / steps);
      const y = Math.round(ay + (by - ay) * j / steps);
      if (x < 0 || y < 0 || x >= image.width || y >= image.height) throw Error(id + ' 低右枝轴越界');
      axisAlphaMin = Math.min(axisAlphaMin, image.data[(y * image.width + x) * 4 + 3]);
      axisSamples++;
    }
  }
  if (axisAlphaMin < 224) throw Error(id + ' 低右枝轴经透明区域');
  const measured = points.map(([x, y], i) => {
    if (![x, y].every(Number.isInteger) || x < 1 || y < 1 ||
        x + 1 >= image.width || y + 1 >= image.height) throw Error(id + ' 观察点越界');
    let alphaMin = 255;
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
      alphaMin = Math.min(alphaMin, image.data[((y + dy) * image.width + x + dx) * 4 + 3]);
    }
    if (alphaMin < 224) throw Error(id + ' ' + labels[i] + ' 脱离实体像素');
    return { label: labels[i], point: [x, y], alphaMin };
  });
  return { id, sha256: entry.sha256, source, bounds: entry.alpha.boundsAtAlpha8, measured, axis,
    axisSamples, axisAlphaMin: axisSamples ? axisAlphaMin : null,
    uri: 'data:image/png;base64,' + bytes.toString('base64') };
});

const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ viewport: {width: 1200, height: 750} });
  await page.evaluate(async ({ specimens, labels }) => {
    const canvas = document.createElement('canvas');
    canvas.width = 1200;
    canvas.height = 730;
    document.body.style.margin = '0';
    document.body.append(canvas);
    const draw = canvas.getContext('2d');
    draw.fillStyle = '#f5ead0';
    draw.fillRect(0, 0, canvas.width, canvas.height);
    for (const [index, item] of specimens.entries()) {
      const image = new Image();
      image.src = item.uri;
      await image.decode();
      const [l,t,r,b] = item.bounds;
      const scale = Math.min(365 / (r - l), 620 / (b - t));
      const x = 400 * index + (400 - (r - l) * scale) / 2;
      const y = 681 - (b - t) * scale;
      draw.drawImage(image, l,t,r-l,b-t,x,y,(r-l)*scale,(b-t)*scale);
      if (item.axis.length) {
        draw.strokeStyle = '#f4d363';
        draw.lineWidth = 2;
        draw.beginPath();
        for (const [xx, yy] of item.axis) draw.lineTo(x + (xx-l)*scale, y + (yy-t)*scale);
        draw.stroke();
      }
      draw.fillStyle = '#342c1f';
      draw.font = '20px Microsoft YaHei';
      draw.fillText(['幼苗','中龄','成熟'][index], index * 400 + 18, 31);
      for (const [i, {point:[xx, yy]}] of item.measured.entries()) {
        const px = x + (xx-l)*scale, py = y + (yy-t)*scale;
        draw.fillStyle = '#123f35';
        draw.beginPath();
        draw.arc(px, py, 9, 0, Math.PI * 2);
        draw.fill();
        draw.fillStyle = '#fff6db';
        draw.font = '12px sans-serif';
        draw.fillText(String(i + 1), px - 3.5, py + 4);
      }
    }
    draw.font = '17px Microsoft YaHei';
    draw.fillStyle = '#342c1f';
    draw.fillText(labels.map((label, i) => (i + 1) + ' ' + label).join('   ·   ') + '   ·   黄线 低右枝可见段', 24, 715);
  }, { specimens, labels });
  await page.locator('canvas').screenshot({path: resolve(output, 'G1三龄实体观察点.png')});
} finally {
  await browser.close();
}
const report = specimens.map(({ uri, ...specimen }) => specimen);
writeFileSync(resolve(output, 'G1三龄实体观察点.json'), JSON.stringify(report, null, 2));
console.log(JSON.stringify(report));
