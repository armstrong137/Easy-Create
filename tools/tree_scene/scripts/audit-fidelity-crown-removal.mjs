import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {PNG} from 'pngjs';

// 逐区移走活动叶，检查剩余三层能否遮住原有实体。只测试原生纹素中心。
const src = 'assets/source/magic_tree/fidelity_v1';
const layout = JSON.parse(readFileSync(src + '/art_layout.json'));
const base = 'build/qa/fidelity-execution-baseline';
const output = 'build/qa/crown-removal';
mkdirSync(output, {recursive:true});
const results = [];
for (const age of ['middle', 'mature']) {
  const dir = base + '/' + age + '-canopy-joint-audit' + (age === 'middle' ? '-aligned' : '');
  const {tile, slots, masterSha256} = JSON.parse(readFileSync(dir + '/canopy.json'));
  const draft = layout[age + 'ReferenceHiddenExtensionsDraft'];
  const bytes = readFileSync(src + '/raw/' + draft.sourceId + '.png');
  assert.equal(createHash('sha256').update(bytes).digest('hex'), masterSha256);
  const master = PNG.sync.read(bytes);
  const atlas = PNG.sync.read(readFileSync(dir + '/canopy.png'));
  assert.deepEqual(slots.map(s=>s.id), draft.regions.map(r=>r.id));
  assert.equal(atlas.width, tile * 4);
  assert.equal(atlas.height, tile * slots.length);
  const sheet = new PNG({width:atlas.width, height:atlas.height});
  const alpha = (x,y) => master.data[(y * master.width + x) * 4 + 3];
  for (const [row, {id, origin:[ox,oy], pivot}] of slots.entries()) {
    let exposed = 0, missing = 0, internal = 0, nearest = Infinity;
    const bounds = [Infinity,Infinity,0,0];
    for (let y=0;y<tile;y++) for (let x=0;x<tile;x++) {
      const u = x+ox, v = y+oy;
      const i = ((row*tile+y)*atlas.width+x)*4;
      const j = (v*master.width+u)*4;
      const back = i+tile*4, front = i+tile*8, donor = i+tile*12;
      const a = atlas.data[front+3]/255, b = atlas.data[back+3]/255;
      const fixed = a+(1-a)*b, rest = alpha(u,v)/255;
      const fill = rest*255 >= 8 ? Math.max(0,rest-fixed)*atlas.data[donor+3]/255 : 0;
      const patched = fixed+fill;
      const gap = rest*255 >= 248 && fixed*255 < 128;
      const hole = gap && patched*255 < 128;
      if (gap) exposed++;
      if (hole) {
        missing++;
        let edge = false;
        for (let dy=-2;dy<=2;dy++) for (let dx=-2;dx<=2;dx++) {
          if (alpha(u+dx,v+dy)<128) edge=true;
        }
        if (!edge) {
          internal++;
          nearest = Math.min(nearest,Math.hypot(u-pivot[0],v-pivot[1]));
          bounds[0]=Math.min(bounds[0],u); bounds[1]=Math.min(bounds[1],v);
          bounds[2]=Math.max(bounds[2],u); bounds[3]=Math.max(bounds[3],v);
        }
      }
      // 从左到右为母稿、移叶、补绘、残缺标记。
      for (let c=0;c<3;c++) {
        const wood = a*atlas.data[front+c]+(1-a)*b*atlas.data[back+c];
        const paper = [245,234,208][c];
        sheet.data[i+c]=Math.round(rest*master.data[j+c]+(1-rest)*paper);
        sheet.data[back+c]=Math.round(wood+(1-fixed)*paper);
        sheet.data[front+c]=Math.round(wood+fill*atlas.data[donor+c]+(1-patched)*paper);
        sheet.data[donor+c]=hole ? [255,38,0][c] : Math.round(rest*master.data[j+c]*.5);
      }
      for (const k of [i,back,front,donor]) sheet.data[k+3]=255;
    }
    assert.ok(exposed>0, id+' 未检测到可移除冠层');
    results.push({age,id,exposed,missing,internal,nearest:internal?nearest:null,bounds:internal?bounds:null});
  }
  writeFileSync(output+'/'+age+'.png',PNG.sync.write(sheet));
}
writeFileSync(output+'/report.json',JSON.stringify(results,null,2)+'\n');
console.table(results);
if (results.some(r=>r.internal || r.missing>3)) process.exitCode=1;
