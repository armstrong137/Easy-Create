import assert from 'node:assert/strict';
import {execFile} from 'node:child_process';
import {createHash} from 'node:crypto';
import {existsSync, readFileSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {promisify} from 'node:util';
import {fileURLToPath} from 'node:url';

// 开发迭代复用输入输出均未变的图集；正式复核传 --fresh 强制重跑四组。
const run = promisify(execFile);
const script = fileURLToPath(new URL('audit-fidelity-middle-canopy-joints.mjs', import.meta.url));
const dir = 'assets/source/magic_tree/fidelity_v1';
const base = 'build/qa/fidelity-execution-baseline';
const read = file => JSON.parse(readFileSync(file));
const hash = file => createHash('sha256').update(readFileSync(file)).digest('hex');
const layout = read(join(dir,'art_layout.json'));
const sources = read(join(dir,'manifest.json')).sources;
const chrome = join(process.env.ProgramFiles ?? '', 'Google/Chrome/Application/chrome.exe');
const tools = [script, import.meta.url, './export-fidelity-reference-layers.mjs', '../package-lock.json']
  .map((name,i) => hash(i === 0 ? name : new URL(name,import.meta.url)));
const fresh = process.argv.includes('--fresh') || !existsSync(chrome);
if (existsSync(chrome)) tools.push(hash(chrome));
const files = ['audit.json','canopy.json','canopy.png','8_-8_4.png','-8_8_-8.png'];
const start = performance.now();
await Promise.all([['middle',''],['middle','-aligned'],['mature','-original'],['mature','']].map(async ([age,suffix]) => {
  const folder = join(base, age+'-canopy-joint-audit'+suffix);
  const receipt = join(folder,'verified.json');
  const draft = layout[age+'ReferenceHiddenExtensionsDraft'];
  const ids = [draft.sourceId, ...draft.regions.flatMap(r => r.donors.map(d => d.sourceId))];
  if (draft.rearSupplement) ids.push(draft.rearSupplement);
  const inputs = ids.map(id => {
    const entry = sources.find(s => s.id === id);
    assert.equal(hash(join(dir, entry.path)), entry.sha256, id);
    return entry.sha256;
  });
  const key = JSON.stringify([age,suffix,tools,process.version,draft,layout[age+'ReferenceVisibleLayers'],inputs]);
  const known = !fresh && existsSync(receipt) && read(receipt);
  const cached = known && known.key === key && files.every(file =>
    existsSync(join(folder,file)) && known.files[file] === hash(join(folder,file)));
  const negative = suffix === '-original';
  if (!cached) {
    const args = [script, ...(age === 'mature' ? ['--mature'] : []), ...(suffix ? ['-'+suffix] : [])];
    try {
      await run(process.execPath,args);
      assert.ok(!negative,'未校准反例意外通过');
    } catch (error) {
      if (!negative || !error.stderr?.includes('冠层压力复核仍有内部缺口')) throw error;
    }
  }
  const audit = read(join(folder,'audit.json'));
  assert.equal(audit.masterSha256,inputs[0]);
  assert.equal(new Set(audit.rows.map(r=>r.angles.join())).size,125);
  assert.ok(audit.rows.every(r=>!r.filled && !r.restDiff));
  assert.equal(audit.rows.some(r=>r.internal || r.remaining>3),negative);
  if (!cached) writeFileSync(receipt,JSON.stringify({key,files:Object.fromEntries(
    files.map(file=>[file,hash(join(folder,file))]))}));
  console.log(age+suffix, cached ? '核对并复用' : '重新绘制', audit.rows.length, negative ? '负例已拒绝' : '通过');
}));
// 小角度摆动不会露出所有枝颈，复用缓存时也要检查活动叶完全移出的情形。
await import('./audit-fidelity-crown-removal.mjs');
console.log('四组准备耗时（毫秒）', Math.round(performance.now()-start));
