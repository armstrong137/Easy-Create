import test from 'node:test';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync, existsSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { PNG } from 'pngjs';
const dir = mkdtempSync(join(tmpdir(), 'fidelity-'));
function png(name, width, x) {
  const p = new PNG({ width, height: 4 });
  p.data.fill(0);
  for (let y = 1; y < 3; y++) { const i = (y * width + x) * 4; p.data[i] = 200; p.data[i + 3] = 255; }
  const path = join(dir, name); writeFileSync(path, PNG.sync.write(p)); return path;
}
const a = png('a.png', 4, 1), b = png('b.png', 4, 2), c = png('c.png', 5, 1);
function run(expected, actual, args = []) {
  const out = join(dir, String(Math.random()));
  const r = spawnSync(process.execPath, [fileURLToPath(new URL('./compare-fidelity-png.mjs', import.meta.url)), expected, actual, '--out', out, ...args], { encoding: 'utf8' });
  return { ...r, out };
}
test('恒等图通过并写出热图和报告', () => { const r = run(a, a); assert.equal(r.status, 0, r.stderr); assert.ok(existsSync(join(r.out, 'heatmap.png'))); assert.equal(JSON.parse(readFileSync(join(r.out, 'result.json'))).maxError, 0); });
test('偏移像素与alpha轮廓必须失败', () => { const r = run(a, b); assert.equal(r.status, 1); const j = JSON.parse(readFileSync(join(r.out, 'result.json'))); assert.equal(j.maxError, 255); assert.equal(j.contourError, 1); assert.ok(j.changedPixelRatio > 0); });
test('三个阈值同时满足才通过', () => { assert.equal(run(a, b, ['--max-error', '255', '--p99-error', '255', '--max-contour-error', '1']).status, 0); assert.equal(run(a, b, ['--max-error', '255', '--p99-error', '255']).status, 1); });
test('尺寸不同失败且不缩放', () => { const r = run(a, c); assert.equal(r.status, 1); assert.equal(JSON.parse(readFileSync(join(r.out, 'result.json'))).reason, 'size_mismatch'); });


test('前景mask只检查不透明内部，同时保留全图误差', () => {
  const mask = new PNG({width:5,height:5}); mask.data.fill(255);
  const base = new PNG({width:5,height:5}); base.data.fill(255);
  const edge = PNG.sync.read(PNG.sync.write(base)); edge.data[0]=0;
  const inner = PNG.sync.read(PNG.sync.write(base)); inner.data[(2*5+2)*4]=0;
  const paths=[mask,base,edge,inner].map((p,i)=>{const f=join(dir,`maskcase${i}.png`);writeFileSync(f,PNG.sync.write(p));return f;});
  const r=run(paths[1],paths[2],['--foreground-mask',paths[0]]);
  assert.equal(r.status,0,r.stderr);
  const j=JSON.parse(readFileSync(join(r.out,'result.json')));
  assert.equal(j.internalPixelCount,9);assert.equal(j.internalMaxError,0);assert.equal(j.maxError,255);assert.equal(j.contourScope,'unavailable_opaque_inputs');assert.equal(j.contourError,null);
  assert.equal(run(paths[1],paths[3],['--foreground-mask',paths[0]]).status,1);
});
test('mask尺寸错误和空内部均失败',()=>{
  assert.equal(run(a,a,['--foreground-mask',c]).status,1);
  const r=run(a,a,['--foreground-mask',a]);assert.equal(r.status,1);
  assert.equal(JSON.parse(readFileSync(join(r.out,'result.json'))).reason,'empty_mask_interior');
});
test('一档alpha量化不隐瞒原始轮廓且不冒充真实位移',()=>{
  const p=new PNG({width:8,height:5});p.data.fill(0);p.data[(2*8+1)*4+3]=255;p.data[(2*8+6)*4+3]=128;
  const q=PNG.sync.read(PNG.sync.write(p));q.data[(2*8+6)*4+3]=127;
  const paths=[p,q].map((v,i)=>{const f=join(dir,`quant${i}.png`);writeFileSync(f,PNG.sync.write(v));return f;});
  const r=run(...paths,['--max-error','1','--p99-error','1']);assert.equal(r.status,0,r.stderr);
  const j=JSON.parse(readFileSync(join(r.out,'result.json')));assert.equal(j.rawContourError,5);assert.equal(j.contourError,0);assert.equal(j.quantizationTolerance,1);
});
test('内部alpha阈值可显式指定且真实两像素位移仍被测量',()=>{
  const p=new PNG({width:5,height:5});p.data.fill(252);const f=join(dir,'alpha252.png');writeFileSync(f,PNG.sync.write(p));
  assert.equal(run(f,f,['--foreground-mask',f]).status,1);
  assert.equal(run(f,f,['--foreground-mask',f,'--interior-alpha','240']).status,0);
  const shifted=png('shift2.png',4,3);const r=run(a,shifted,['--max-error','255','--p99-error','255','--max-contour-error','1']);assert.equal(r.status,1);assert.equal(JSON.parse(readFileSync(join(r.out,'result.json'))).contourError,2);
});
