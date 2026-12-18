import { execFileSync } from 'node:child_process';
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { auditFidelityArt } from './audit-fidelity-art.mjs';

const paired = process.argv[3] === '--paired-support';
if (process.argv.length !== (paired ? 4 : 3)) throw Error('请指定三龄复验工程目录');
const output = resolve(process.argv[2]);
const work = mkdtempSync(join(tmpdir(), 'tree-rebuild-'));
function run(name, ...args) {
  const file = fileURLToPath(new URL('export-fidelity-' + name + '.mjs', import.meta.url));
  execFileSync(process.execPath, [file, ...args], {stdio: 'inherit'});
}

try {
  run('reference-candidate', work, '--layered', '--ground-contact', '--upper-join-fade',
    '--trunk-detail', '--left-shoulder-detail', '--right-shoulder-detail', '--middle-crown-detail',
    '--middle-left-detail', '--reading-root-framing', '--middle-layers', '--root-native-color');
  // 各导出器只写新增页和更新后的清单，按冻结顺序叠加到同一份底稿。
  const middle = join(work, 'tree_fidelity_middle');
  const mature = join(work, 'tree_fidelity_candidate');
  cpSync(join(work, 'middle'), middle, {recursive: true});
  cpSync(join(work, 'mature'), mature, {recursive: true});
  run('middle-v3', middle, join(work, 'join'), '--lower-trunk-detail');
  run('mature-side-roots', mature, join(work, 'roots'));
  cpSync(join(work, 'join'), middle, {recursive: true});
  cpSync(join(work, 'roots'), mature, {recursive: true});
  run('lower-wood-detail', work, join(work, 'wood'));
  for (const age of ['middle', 'candidate']) {
    const name = 'tree_fidelity_' + age;
    cpSync(join(work, 'wood', name), join(work, name), {recursive: true});
  }
  run('root-neck-residual', mature, join(work, 'neck'));
  cpSync(join(work, 'neck'), mature, {recursive: true});
  if (paired) {
    // 只继承同母稿的高清树体细节，旧中龄框专用的接头补绘不随新框加载。
    const pair = join(work, 'pair');
    run('reference-candidate', pair, '--layered', '--ground-contact', '--middle-layers',
      '--reading-root-framing', '--paired-support');
    for (const [age, source] of [['middle', middle], ['mature', mature]]) {
      const dir = join(pair, age);
      const file = join(dir, 'tree_art.json');
      const art = JSON.parse(readFileSync(file));
      const full = JSON.parse(readFileSync(join(source, 'tree_art.json')));
      if (art.masterSha256 !== full.masterSha256) throw Error('补绘与母稿不一致');
      art.readingDetail = full.readingDetail.filter(tile => tile.id !== 'join-native-detail');
      for (const tile of art.readingDetail) {
        const page = full.pages.find(p => p.id === tile.id);
        art.pages = art.pages.filter(p => p.id !== tile.id);
        art.pages.push(page);
        cpSync(join(source, page.path), join(dir, page.path));
      }
      writeFileSync(file, JSON.stringify(art));
    }
  }
  for (const age of ['seedling', 'middle', 'candidate']) {
    const name = 'tree_fidelity_' + age;
    const dir = paired ? join(work, 'pair', age === 'candidate' ? 'mature' : age)
      : join(work, age === 'seedling' ? age : name);
    auditFidelityArt(join(dir, 'tree_art.json'));
    cpSync(dir, join(output, name), {recursive: true});
  }
} finally {
  rmSync(work, {recursive: true, force: true});
}
