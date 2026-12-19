import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { PNG } from 'pngjs';
import { alignCanopy, guideBridge, sharedBridge } from './export-fidelity-reference-layers.mjs';

const root = 'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate/';
const raw = 'assets/source/magic_tree/fidelity_v1/';
const out = 'build/qa/bridge-study/';
const record = JSON.parse(readFileSync(raw+'manifest.json')).sources.find(s => s.id === 'mature-trunk-bridge-v1');
const base = PNG.sync.read(readFileSync(root+'master.png'));
const tile = PNG.sync.read(readFileSync(root+'trunk-bridge.png'));
const rect = JSON.parse(readFileSync(root+'tree_soil.json')).readingDetail.find(t => t.id === 'trunk-bridge').rect;
mkdirSync(out,{recursive:true});

// 两版均直接使用供图木片及金线，沿用原页透明度，只写到独立复验目录。
function emit(mode, path, sha256) {
  const bytes = readFileSync(raw+path);
  if (createHash('sha256').update(bytes).digest('hex') !== sha256) throw Error(path+' 哈希不符');
  const source = PNG.sync.read(bytes);
  if (source.width !== tile.width || source.height !== tile.height) throw Error('原图和覆盖页尺寸不符');
  alignCanopy(base, source, rect);
  const guided = PNG.sync.read(readFileSync(root+'trunk-bridge.png'));
  guideBridge(base,source,guided,rect);
  for (let i=0; i<source.data.length; i+=4) {
    if (tile.data[i+3] && source.data[i+3]<248) throw Error('木体存在透明孔');
    source.data[i+3] = tile.data[i+3];
  }
  writeFileSync(out+mode+'.png',PNG.sync.write(source));
  return guided;
}
const first = emit('registered',record.path,record.sha256);
const second = emit('redrawn','review-inputs/mature-trunk-bridge-v2.png',
  '377f4e7b1b9f32a9d1b55180bec275ad330199b99b40e022bab7fd5fe6e21f1a');
writeFileSync(out+'guided.png',PNG.sync.write(second));
sharedBridge(tile,first,second);
writeFileSync(out+'shared.png',PNG.sync.write(tile));
