import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { auditFidelityArt } from './audit-fidelity-art.mjs';

export const fidelityHash = bytes => createHash('sha256').update(bytes).digest('hex');

export async function stageFidelityCandidate(source, target, masterPath) {
  auditFidelityArt(source, { masterPath });
  const asset = JSON.parse(await readFile(source, 'utf8'));
  await mkdir(target, { recursive: true });
  for (const page of asset.pages) {
    if (!/^[a-z0-9-]+$/.test(page.id)) throw Error('资源页 ID 不适合打包');
    const bytes = await readFile(resolve(dirname(source), page.path));
    page.path = page.id + '.png';
    await writeFile(resolve(target, page.path), bytes);
  }
  const manifest = JSON.stringify(asset);
  await writeFile(resolve(target, 'tree_art.json'), manifest);
  auditFidelityArt(resolve(target, 'tree_art.json'), { masterPath });
  return { asset, manifestSha256: fidelityHash(manifest) };
}
