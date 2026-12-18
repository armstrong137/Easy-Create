const fs = require('node:fs');
const {PNG} = require('../../../../../tools/tree_scene/node_modules/pngjs');
const [prev, out] = process.argv.slice(2);
const report = JSON.parse(fs.readFileSync(prev + '/report.json'));
const results = {};

const patches = JSON.parse(fs.readFileSync(prev + '/tree_soil.json')).readingDetail
  .filter(p => ['trunk-bridge', 'low-right-grain'].includes(p.id))
  .map(({id, rect: [x, y, w, h]}) => {
    const tile = PNG.sync.read(fs.readFileSync(prev + '/' + id + '.png'));
    return (u, v) => {
      const col = Math.floor((u-x)*tile.width/w), row = Math.floor((v-y)*tile.height/h);
      return col >= 0 && col < tile.width && row >= 0 && row < tile.height &&
        tile.data[(row*tile.width+col)*4+3] >= 128;
    };
  });
if (patches.length !== 2) throw Error('缺少接头页');

function luma(a, i) {
  return .2126 * a[4*i] + .7152 * a[4*i+1] + .0722 * a[4*i+2];
}

for (const width of [360, 430, 900]) {
  const key = width + '-3x-near';
  const read = (dir, id) => PNG.sync.read(fs.readFileSync(dir + '/' + key + '-' + id + '.png')).data;
  const base = read(prev, 'master');
  const {matrix: m, size: [w, h]} = report[key];
  const d = Math.round(m[0] * 1.5);
  const steps = [d, d*w, d*(w-1), d*(w+1)];
  results[width] = [prev, out].map(dir => {
    const image = read(dir, 'source-detail');
    let inverse = 0, same = 0, flat = 0;
    for (let y = d; y < h-d; y++) for (let x = d; x < w-d; x++) {
      const u = (x+.5-m[12])/m[0], v = (y+.5-m[13])/m[5];
      if (v < 720 || v > 860 || u < 420 || u > 815) continue;
      const i = y*w+x;
      if (process.argv[4] === 'overlap' && !patches.every(covers => covers(u, v))) continue;
      if (base[i*4+3] < 250) continue;
      const z = luma(base, i), delta = luma(image, i)-z;
      if (Math.abs(delta) < 4) continue;
      let peak = 0;
      for (const j of steps) {
        const p = z-luma(base, i-j), q = z-luma(base, i+j);
        const amplitude = Math.min(Math.abs(p), Math.abs(q));
        if (p*q > 0 && amplitude > Math.abs(peak)) peak = Math.sign(p)*amplitude;
      }
      if (Math.abs(peak) > 25) {
        if (peak*delta < 0) inverse++;
        else same++;
      } else if (Math.abs(peak) < 4) flat++;
    }
    return {inverse, same, flat};
  });
}
console.log(JSON.stringify(results, null, 2));
