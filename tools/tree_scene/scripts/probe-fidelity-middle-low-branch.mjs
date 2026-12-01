import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { fidelityHash } from './stage-fidelity-candidate.mjs';

const root = resolve('assets/source/magic_tree/fidelity_v1');
const output = resolve('build/qa/fidelity-execution-baseline');
const fixedSeam = process.argv.includes('--fixed-seam');
const registry = JSON.parse(readFileSync(resolve(root, 'manifest.json'), 'utf8'));
function read(id) {
  const record = registry.sources.find(item => item.id === id);
  const bytes = readFileSync(resolve(root, record.path));
  if (fidelityHash(bytes) !== record.sha256) throw Error(id + ' 源稿哈希不符');
  return PNG.sync.read(bytes);
}
const tree = read('middle-shoulder-rear-canopy-composite-candidate-v2');
const donor = read('middle-right-low-branch-hidden-trunk-v1');
const [left, top, width, height] = [431, 715, 244, 248];
const master = new PNG({width, height});
PNG.bitblt(tree, master, left, top, width, height, 0, 0);
const branch = [[470,963],[489,920],[519,867],[548,827],[586,790],
  [624,759],[674,721],[675,782],[647,815],[612,859],[582,911],[572,963]];
const owner = new Uint8Array(width * height);
const seam = new Int32Array(height).fill(width);
for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
  const xx = left+x+.5, yy = top+y+.5;
  let inside = false;
  for (let i = 0, j = branch.length-1; i < branch.length; j = i++) {
    const [ax, ay] = branch[i], [bx, by] = branch[j];
    if ((ay > yy) !== (by > yy) && xx < ax + (bx-ax)*(yy-ay)/(by-ay)) inside = !inside;
  }
  owner[y*width+x] = Number(inside);
  if (inside) seam[y] = Math.min(seam[y], x);
}
const smooth = value => {
  const t = Math.max(0, Math.min(1, value));
  return t*t*(3-2*t);
};

function sourceX(x, shift, edge) {
  if (!fixedSeam) return x - Math.round(shift);
  if (!shift || x <= edge + 3) return x;
  let low = x - shift, high = x;
  for (let step = 0; step < 12; step++) {
    const u = (low + high)/2;
    if (u + shift*smooth((u-edge-3)/30) < x) low = u;
    else high = u;
  }
  return Math.round((low+high)/2);
}
const report = [];
const sheet = new PNG({width:width*3,height:height*3});
const illustratedSpans = [0,4,8];
const reviewedSpans = fixedSeam ? Array.from({length:17}, (_, i) => i/2) : illustratedSpans;
for (const span of reviewedSpans) {
  const moved = new PNG({width,height});
  for (let y = 0; y < height; y++) {
    // 低处接合固定，仅施加受控的横向露底压力。
    const shift = span * Math.max(0, Math.min(1, (910-top-y)/84));
    for (let x = 0; x < width; x++) {
      const i = y*width+x, sx = sourceX(x, shift, seam[y]);
      const from = sx < 0 ? -1 : y*width+sx;
      if (from >= 0 && owner[from] && master.data[from*4+3]) {
        master.data.copy(moved.data,i*4,from*4,from*4+4);
      } else if (!owner[i]) master.data.copy(moved.data,i*4,i*4,i*4+4);
    }
  }
  const patched = new PNG({width,height});
  moved.data.copy(patched.data);
  let uncovered = 0, insideWindow = 0, filled = 0, originalOpenings = 0, seamChanged = 0, movedPixels = 0;
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const i = (y*width+x)*4;
    if (master.data.readUInt32LE(i) !== moved.data.readUInt32LE(i)) {
      movedPixels++;
      if (x >= seam[y] && x <= seam[y]+3) seamChanged++;
    }
    if (master.data[i+3]>=128 && moved.data[i+3]<8) {
      uncovered++;
      if (left+x<524||left+x>=592||top+y<810||top+y>=906) continue;
      insideWindow++;
      const u = Math.floor((x+.5)*donor.width/width), v = Math.floor((y+.5)*donor.height/height);
      const d = (v*donor.width+u)*4;
      if (donor.data[d+3]<240) continue;
      donor.data.copy(patched.data,i,d,d+4);
      filled++;
    }
  }
  for(let i=3;i<master.data.length;i+=4) {
    if(master.data[i]<8&&patched.data[i]!==moved.data[i])originalOpenings++;
  }
  if (originalOpenings || (!span && !patched.data.equals(master.data))
      || (fixedSeam && seamChanged) || (span >= 1 && !movedPixels)) throw Error('位移破坏固定边、原位或孔洞');
  const row = illustratedSpans.indexOf(span);
  if (row >= 0) {
    for (const [column, frame] of [master,moved,patched].entries()) {
      PNG.bitblt(frame,sheet,0,0,width,height,column*width,row*height);
    }
  }
  report.push({span,uncovered,insideWindow,filled,originalOpenings,seamChanged,movedPixels});
}
const evidence = fixedSeam ? 'G1中龄低右枝-固定枝肩' : 'G1中龄低右枝-隐藏母干试接';
writeFileSync(resolve(output,evidence+'.png'),PNG.sync.write(sheet));
writeFileSync(resolve(output,evidence+'.json'),JSON.stringify(report,null,2));
console.log(JSON.stringify(report));
