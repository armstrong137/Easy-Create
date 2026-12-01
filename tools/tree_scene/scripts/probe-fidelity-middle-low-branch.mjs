import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
import { fidelityHash } from './stage-fidelity-candidate.mjs';

const root = resolve('assets/source/magic_tree/fidelity_v1');
const output = resolve('build/qa/fidelity-execution-baseline');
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
for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
  const xx = left+x+.5, yy = top+y+.5;
  let inside = false;
  for (let i = 0, j = branch.length-1; i < branch.length; j = i++) {
    const [ax, ay] = branch[i], [bx, by] = branch[j];
    if ((ay > yy) !== (by > yy) && xx < ax + (bx-ax)*(yy-ay)/(by-ay)) inside = !inside;
  }
  owner[y*width+x] = Number(inside);
}
const report = [];
const sheet = new PNG({width:width*3,height:height*3});
for (const [row, span] of [0,4,8].entries()) {
  const moved = new PNG({width,height});
  for (let y = 0; y < height; y++) {
    // 低处接合固定，仅施加受控的横向露底压力。
    const shift = Math.round(span * Math.max(0, Math.min(1, (910-top-y)/84)));
    for (let x = 0; x < width; x++) {
      const i = y*width+x, from = x >= shift ? i-shift : -1;
      if (from >= 0 && owner[from] && master.data[from*4+3]) {
        master.data.copy(moved.data,i*4,from*4,from*4+4);
      } else if (!owner[i]) master.data.copy(moved.data,i*4,i*4,i*4+4);
    }
  }
  const patched = new PNG({width,height});
  moved.data.copy(patched.data);
  let uncovered = 0, insideWindow = 0, filled = 0, originalOpenings = 0;
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const i = (y*width+x)*4;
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
  if (originalOpenings || (!span && !patched.data.equals(master.data))) throw Error('补绘破坏原位或孔洞');
  for (const [column, frame] of [master,moved,patched].entries()) {
    PNG.bitblt(frame,sheet,0,0,width,height,column*width,row*height);
  }
  report.push({span,uncovered,insideWindow,filled,originalOpenings});
}
writeFileSync(resolve(output,'G1中龄低右枝-隐藏母干试接.png'),PNG.sync.write(sheet));
writeFileSync(resolve(output,'G1中龄低右枝-隐藏母干试接.json'),JSON.stringify(report,null,2));
console.log(JSON.stringify(report));
