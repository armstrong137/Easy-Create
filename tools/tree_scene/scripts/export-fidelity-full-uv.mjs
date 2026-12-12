import { execFileSync } from 'node:child_process';
import { cpSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { auditFidelityArt } from './audit-fidelity-art.mjs';

if (process.argv.length !== 3) throw Error('请指定三龄复验工程目录');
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
  for (const age of ['seedling', 'middle', 'candidate']) {
    const name = 'tree_fidelity_' + age;
    const dir = join(work, age === 'seedling' ? age : name);
    auditFidelityArt(join(dir, 'tree_art.json'));
    cpSync(dir, join(output, name), {recursive: true});
  }
} finally {
  rmSync(work, {recursive: true, force: true});
}
