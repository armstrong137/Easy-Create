import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { auditFidelityArt } from './audit-fidelity-art.mjs';

test('从仓库源稿重建两龄静态枝牌与实体端口', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-reference-export-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out,
  ]);
  for (const age of ['mature', 'middle']) {
    const file = join(out, age, 'tree_art.json');
    const audit = auditFidelityArt(file);
    assert.deepEqual(audit, { pages: 4, patches: 9, ports: 4, plaques: 4 });
    const manifest = JSON.parse(readFileSync(file));
    assert.equal(manifest.plaques.filter((p) =>
      p.readingPort.some((x, i) => x !== p.framePort[i])).length, 2);
    assert.equal(manifest.canvas[0], 1088);
  }
});
