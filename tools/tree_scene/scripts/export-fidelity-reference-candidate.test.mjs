import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';

import { sharedBridge, guideBridge, transferBridgeEdges, transferCanopy, maskGrainOverlaps, encodeGrain, rebaseRootDetail, alignReadingTrunk, readingTrunkDetail, sample } from './export-fidelity-reference-layers.mjs';
import { auditFidelityArt } from './audit-fidelity-art.mjs';

test('从仓库源稿重建三龄静态候选', (t) => {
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
  const seedlingPath = join(out, 'seedling', 'tree_art.json');
  assert.deepEqual(auditFidelityArt(seedlingPath), {pages: 1, patches: 1, ports: 0, plaques: 0});
  const seedling = JSON.parse(readFileSync(seedlingPath));
  assert.equal(seedling.masterSha256, 'fc430a289c9bb45e7b96706df34084adb5e19e267462b36520a59ca22d4ed810');
  assert.deepEqual(seedling.patches[0].uvXY, [0, 0, 1086, 0, 1086, 1448, 0, 1448]);
  const [x, y, right, , , bottom] = seedling.patches[0].restXY;
  assert.equal(y + 1316 * 810 / 1222, 1178);
  assert.equal(x + 523.5 * 810 / 1222, 627);
  assert.ok(Math.abs((right - x) / 1086 - (bottom - y) / 1448) < 1e-12);
});

test('分层选项复现移动复验包的成熟纹理', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-layered-export-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out, '--layered',
  ]);
  const file = join(out, 'mature', 'tree_art.json');
  assert.deepEqual(auditFidelityArt(file), {pages: 9, patches: 9, ports: 4, plaques: 4});
  const manifest = JSON.parse(readFileSync(file));
  assert.deepEqual(manifest.sourceLayers.layers,
    ['rear-crown', 'shared-wood-and-foliage', 'left-middle-crown', 'right-front-crown']);
  assert.deepEqual(manifest.readingDetail[0].rect, [435, 1025, 210, 210]);
  for (const [age, ground] of [['seedling', 1178], ['middle', 1336], ['mature', 1325]]) {
    const ageManifest = JSON.parse(readFileSync(join(out, age, 'tree_art.json')));
    assert.deepEqual(ageManifest.overviewGround, [ground, 1088, 1446, 1325]);
  }
  const expected = {
    'root-neck-detail': 'ff2ac784a8d9906204580946f8a9f167b5eca4dd4aa74543f0f0caf6593236d9',
    'rear-crown': 'dda482d753fc1fa255282c7802c11dfef4fc28314850e273b7df172a5c36d61d',
    'shared-wood-and-foliage': '57a39ec62fe2c5920e3ed9bf1b98b9fbe6b1f1d41276d889330a314bb5ac7349',
    'left-middle-crown': 'ed63381fac8cc07fa40f867ac7c8db933b048104fecf5c8cfa129374d1e9b615',
    'right-front-crown': '74d35ae6198d74cc52acefd9a15da72a490bc3b074013978d8cf24ac3bbf86bc',
  };
  for (const [id, hash] of Object.entries(expected)) {
    assert.equal(manifest.pages.find(page => page.id === id).sha256, hash);
  }
});

test('成熟接地试件独立导出已实绘的阴影页', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-ground-export-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out, '--layered', '--ground-contact',
  ]);
  const file = join(out, 'mature', 'tree_art.json');
  assert.deepEqual(auditFidelityArt(file), {pages: 10, patches: 10, ports: 4, plaques: 4});
  const manifest = JSON.parse(readFileSync(file));
  const shadow = manifest.pages.find(page => page.id === 'ground-contact');
  assert.equal(shadow.sha256, 'a38798e1c4a0b0e85052adc3411593c708970c570ca901a2bbed68e81a31590e');
  assert.equal(manifest.patches.find(patch => patch.id === shadow.id).order, -1);
});

test('上章承托渐隐只替换上章纹理页', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-upper-join-export-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out, '--layered', '--ground-contact', '--upper-join-fade',
  ]);
  const file = join(out, 'mature', 'tree_art.json');
  assert.deepEqual(auditFidelityArt(file), {pages: 11, patches: 10, ports: 4, plaques: 4});
  const manifest = JSON.parse(readFileSync(file));
  const altered = manifest.pages.find(page => page.id === 'left-upper-fade');
  assert.equal(altered.sha256, '2a924ab2764e39ef7fe96660dcec472306449d7c64e51ede9820c78bcbf5b597');
  assert.deepEqual(manifest.patches.filter(patch => patch.pageId === altered.id).map(patch => patch.id), ['chapter-a']);
  assert.equal(manifest.patches.find(patch => patch.id === 'chapter-b').pageId, 'left');
});

test('阅读木纹选项复现成熟及中龄高清页与中龄配色复验资源', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-reading-detail-export-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out, '--layered', '--ground-contact', '--upper-join-fade', '--trunk-detail', '--left-shoulder-detail', '--right-shoulder-detail', '--middle-crown-detail', '--middle-left-detail', '--reading-root-framing', '--middle-layers',
  ]);
  const variants = [
    ['mature', 14, [450, 570, 200, 220], '9fb4a782d2d42423eae07ee18f258554d0c7384dc933c175c1b7f16404e1eb4c'],
    ['middle', 11, [440, 550, 170, 200], 'be972436f794fb26b8eab65ab582741a137d436b4f9cc532e1cb5039802327a7'],
  ];
  for (const [age, pages, rect, hash] of variants) {
    const file = join(out, age, 'tree_art.json');
    assert.equal(auditFidelityArt(file).pages, pages);
    const data = JSON.parse(readFileSync(file));
    const tile = data.readingDetail.find(item => item.id === 'reading-trunk-detail');
    assert.deepEqual(tile.rect, rect);
    assert.equal(data.pages.find(page => page.id === tile.id).sha256, hash);
    assert.equal(data.readingGroundY, age === 'middle' ? 1336 : 1347);
    if (age === 'middle') {
      assert.deepEqual(data.sourceLayers.layers,
        ['rear-crown', 'shared-wood-and-foliage', 'left-middle-crown', 'right-front-crown']);
    }
    const middleLeft = data.readingDetail.find(item => item.id === 'middle-left-detail');
    if (age === 'middle') {
      assert.deepEqual(middleLeft.rect, [220, 590, 220, 220]);
      assert.equal(data.pages.find(page => page.id === middleLeft.id).sha256,
        '80ce040bd9470e10b99ae8816f1140b8d55dd7247c96f83614171cb6c6582c3a');
    } else {
      assert.equal(middleLeft, undefined);
    }
    const crown = data.readingDetail.find(item => item.id === 'upper-crown-detail');
    if (age === 'middle') {
      assert.deepEqual(crown.rect, [360, 210, 220, 220]);
      assert.equal(data.pages.find(page => page.id === crown.id).sha256,
        '7cbab8da9b5c4c49ad5f91368b7d5a184406ae2d6f021bc68bbff950e26d09b6');
    } else {
      assert.equal(crown, undefined);
    }
    const shoulder = data.readingDetail.find(item => item.id === 'left-shoulder-detail');
    const rightShoulder = data.readingDetail.find(item => item.id === 'right-shoulder-detail');
    if (age === 'mature') {
      assert.deepEqual(rightShoulder.rect, [640, 435, 220, 220]);
      assert.equal(data.pages.find(page => page.id === rightShoulder.id).sha256,
        '19500b7a8b8b63728a8611f90a7a6895fa45032948021ea5c4312562ba29de3a');
    } else {
      assert.equal(rightShoulder, undefined);
    }
    if (age === 'mature') {
      assert.deepEqual(shoulder.rect, [260, 390, 220, 220]);
      assert.equal(shoulder.contentRect.length, 4);
      assert.equal(data.pages.find(page => page.id === shoulder.id).sha256,
        '63b3aff3b4845a622f130557aa76732eb4914815a4a833953b177dbe586e980a');
    } else {
      assert.equal(shoulder, undefined);
    }
  }
  const middleV3 = join(out, 'middle-v3');
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-middle-v3.mjs', import.meta.url)),
    join(out, 'middle'), middleV3,
  ]);
  const packagedHashes = {
    'lower-left.png': 'cd80802a34b7e830733c4bee9b2f8e5457252ee30a05031295d3eb1769bfb9b6',
    'join-support.png': 'e1644a5ae7fc2a83d193513aad7b0522a9e7f13fe7e20c78997d5a0cf4deefc5',
    'join-native-detail.png': 'e2dcbd951a5ca4548b919d510336b90df36abe8fd2372ab33dedbd954d1817a0',
    'tree_art.json': '914e58aa8f37ab9657bcbf99dffeab7ddd8bdccf6f329f6c198bec85cacdfcec',
  };
  for (const [name, expected] of Object.entries(packagedHashes)) {
    assert.equal(createHash('sha256').update(readFileSync(join(middleV3, name))).digest('hex'), expected, name);
  }
  const masterPath = join(out, 'middle', 'master.png');
  const variant = join(middleV3, 'tree_art.json');
  const data = JSON.parse(readFileSync(variant));
  for (const page of data.pages) {
    if (page.id === data.sourceLayers.pageId || page.path in packagedHashes) continue;
    copyFileSync(join(out, 'middle', page.path), join(middleV3, page.path));
  }
  assert.deepEqual(auditFidelityArt(variant, { masterPath }), { pages: 14, patches: 10, ports: 4, plaques: 4 });
  const broken = structuredClone(data);
  broken.patches.find(patch => patch.id === 'join-support').supportFramePoint[0] += 1;
  writeFileSync(variant, JSON.stringify(broken));
  assert.throws(() => auditFidelityArt(variant, { masterPath }), /阅读承托的两端坐标不符/);
  const floating = structuredClone(data);
  floating.patches.find(patch => patch.id === 'join-support').supportAxis[0] = 0;
  writeFileSync(variant, JSON.stringify(floating));
  assert.throws(() => auditFidelityArt(variant, { masterPath }), /阅读承托母端不在实体木质上/);

  const trunkVariant = join(out, 'middle-v3-trunk');
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-middle-v3.mjs', import.meta.url)),
    join(out, 'middle'), trunkVariant, '--lower-trunk-detail',
  ]);
  const trunkManifest = JSON.parse(readFileSync(join(trunkVariant, 'tree_art.json')));
  const id = 'middle-lower-trunk-detail';
  const trunkPage = trunkManifest.pages.pop();
  assert.equal(trunkPage.id, id);
  assert.equal(trunkPage.sha256, '68b2ca434a502872df5a63a421f0d73df165c87c81e4f6477dfc7e8572c9e4f9');
  const trunkIndex = trunkManifest.readingDetail.findIndex(tile => tile.id === id);
  assert.equal(trunkManifest.readingDetail[trunkIndex + 1].id, 'join-native-detail');
  trunkManifest.readingDetail.splice(trunkIndex, 1);
  assert.deepEqual(trunkManifest, data);
});

test('完整颜色根颈页复现已复拍候选并保留成熟其他资源', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-root-color-export-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  const exporter = fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url));
  function exportVariant(name, ...flags) {
    const dir = join(out, name);
    execFileSync(process.execPath, [exporter, dir, '--layered', ...flags]);
    return ['seedling', 'middle', 'mature'].map(age =>
      JSON.parse(readFileSync(join(dir, age, 'tree_art.json'))));
  }

  const baseline = exportVariant('baseline');
  const candidate = exportVariant('candidate', '--root-native-color');
  const baselineRoot = baseline[2].pages.find(page => page.id === 'root-neck-detail');
  const candidateRoot = candidate[2].pages.find(page => page.id === 'root-neck-detail');
  assert.equal(baselineRoot.sha256, 'ff2ac784a8d9906204580946f8a9f167b5eca4dd4aa74543f0f0caf6593236d9');
  assert.equal(candidateRoot.sha256, '1657c1a52bbc3afb4547b7cc089c8de72d46ea575b05c2a5c7c12d47c563fcc1');
  candidateRoot.sha256 = baselineRoot.sha256;
  assert.deepEqual(candidate, baseline);
});

test('三龄复验工程仅用仓库输入复现全部纹理和冻结清单', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-full-uv-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-full-uv.mjs', import.meta.url)), out,
  ], {cwd: out});
  for (const [age, expected] of Object.entries({
    seedling: 'c622e98dafb4745a11e1dff548dea7547f6dbfdb56b0487e671e11c92a436b1c',
    middle: '219233e7713f872e6cc03b5f68376e92a62041292cd6a92cbaf9ba1366822de8',
    candidate: '3cc12ac913fce179f571a640d7a65a866a1bbe11220455f975f9cded67e1adb8',
  })) {
    const file = join(out, 'tree_fidelity_' + age, 'tree_art.json');
    assert.equal(createHash('sha256').update(readFileSync(file)).digest('hex'), expected, age);
    auditFidelityArt(file);
  }
});

test('长承托章框使用实像挂点和独立开孔网格', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-long-support-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out, '--layered', '--middle-layers', '--long-support',
  ]);
  for (const age of ['mature', 'middle']) {
    const file = join(out, age, 'tree_art.json');
    auditFidelityArt(file);
    const art = JSON.parse(readFileSync(file));
    assert.equal(art.pages.find(page => page.id === 'left').width, 1086);
    assert.ok(art.plaques[0].readingRingWidth / .2 >= 540);
  }
});

test('承托构图两章均保留长枝和足够的纸窗采样', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-branches-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out, '--branch-view',
  ]);
  for (const age of ['middle', 'mature']) {
    const art = JSON.parse(readFileSync(join(out, age, 'tree_art.json')));
    const sections = new Set();
    for (const plaque of art.plaques) {
      const frame = art.patches.find(p => p.id === plaque.id);
      const paper = art.patches.find(p => p.id === plaque.paperPatchId);
      const ys = paper.restXY.filter((_, i) => i % 2);
      const height = Math.max(...ys) - Math.min(...ys);
      assert.ok(height / .2 >= 122 * 3);
      const [left, , width] = plaque.readingBounds;
      const reach = plaque.side === 'left' ? plaque.framePort[0] - left : left + width - plaque.framePort[0];
      assert.ok((reach - plaque.readingRingWidth) * 122 / height > 50);
      if (plaque.side === 'right') {
        sections.add(frame.pageId);
        assert.ok(plaque.readingRingWidth * 122 / height < 80);
        const image = PNG.sync.read(readFileSync(join(out, age, frame.pageId + '.png')));
        const [x, y] = plaque.framePort.map((v, k) => Math.round((v - frame.restXY[k]) / .2));
        assert.ok(image.data[(y * image.width + x) * 4 + 3] >= 240);
      }
      assert.ok(frame.supportFade);
      assert.ok(frame.supportVein?.length >= 5);
      const bark = PNG.sync.read(readFileSync(join(out, age, frame.pageId + '.png')));
      for (const [i, point] of frame.supportVein.entries()) {
        const prev = frame.supportVein[i - 1] ?? point;
        for (let step = 0; step <= 32; step++) {
          const [x, y] = point.map((v, k) => Math.round((prev[k] + (v - prev[k]) * step / 32 - frame.restXY[k]) / .2));
          assert.ok(bark.data[(y * bark.width + x) * 4 + 3] >= 220, frame.pageId + ' ' + x + ',' + y);
        }
      }
    }
    assert.equal(sections.size, 2);
  }
});

test('手机下章使用独立橡木框，窄屏纸面足高且挂点落在木质内', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-oak-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out, '--phone-support',
  ]);
  for (const age of ['mature', 'middle']) {
    const file = join(out, age, 'tree_art.json');
    auditFidelityArt(file);
    const art = JSON.parse(readFileSync(file));
    const chapter = art.plaques.find(p => p.id === 'chapter-b');
    const paper = art.patches.find(p => p.id === chapter.paperPatchId);
    const ys = paper.restXY.filter((_, i) => i % 2);
    assert.ok((Math.max(...ys) - Math.min(...ys)) * 151.2 / chapter.readingRingWidth >= 120);
    const frame = art.patches.find(p => p.id === chapter.framePatchId);
    assert.equal(frame.pageId, 'oak-left');
    const bytes = readFileSync(join(out, age, 'oak-left.png'));
    const name = age === 'middle' ? 'chapter-middle-oak-v1' : 'chapter-oak-support-v1';
    assert.ok(bytes.equals(readFileSync(new URL('../../../assets/source/magic_tree/fidelity_v1/raw/' + name + '.png', import.meta.url))));
    const image = PNG.sync.read(bytes);
    const [x, y] = chapter.framePort.map((v, k) => Math.round((v - frame.restXY[k]) / .2));
    assert.ok(image.data[(y * image.width + x) * 4 + 3] >= 240);
    assert.ok(chapter.readingRingWidth / .2 >= 540);
  }
});

test('双牌按席位分配长短承托，保留两块原生高清框和纸窗', (t) => {
  const out = mkdtempSync(join(tmpdir(), 'tree-paired-'));
  t.after(() => rmSync(out, {recursive: true, force: true}));
  execFileSync(process.execPath, [
    fileURLToPath(new URL('export-fidelity-reference-candidate.mjs', import.meta.url)),
    out, '--layered', '--middle-layers', '--paired-support',
  ]);
  for (const age of ['mature', 'middle']) {
    const file = join(out, age, 'tree_art.json');
    auditFidelityArt(file);
    const art = JSON.parse(readFileSync(file));
    for (const [id, page] of [['chapter-a', 'left'], ['chapter-b', 'lower-left']]) {
      const plaque = art.plaques.find(p => p.id === id);
      const patch = art.patches.find(p => p.id === plaque.framePatchId);
      assert.equal(patch.pageId, page);
      if (id === 'chapter-a') {
        const vertices = new Map();
        for (let j = 0; j < patch.uvXY.length; j += 2) {
          const uv = patch.uvXY.slice(j, j + 2);
          vertices.set(uv.join(), patch.restXY.slice(j, j + 2));
          if (uv[0] <= 620) {
            assert.deepEqual(vertices.get(uv.join()), uv.map((v, k) =>
              plaque.framePort[k] + (v - [970, 1320][k]) * .2));
          }
        }
        assert.deepEqual(vertices.get('970,1320'), plaque.framePort);
        const span = vertices.get('800,1448')[1] - vertices.get('800,0')[1];
        assert.ok(span > 1448 * .2 * .55 && span < 1448 * .2 * .75);
      }
      const [start, end] = patch.supportFade;
      for (const axis of [0, 1]) {
        assert.ok(start[axis] < plaque.framePort[axis]);
        assert.ok(end[axis] > plaque.framePort[axis]);
      }
      if (age === 'mature' && id === 'chapter-a') {
        assert.deepEqual(plaque.framePort, [398, 555]);
        assert.ok(plaque.readingPort[0] > 420);
      }
      assert.ok(plaque.readingRingWidth / .2 >= 540);
    }
  }
});

test('高清木纹只进入倾斜木缘内部并在边界渐入', () => {
  const base = new PNG({width: 96, height: 96});
  const donor = new PNG({width: 96, height: 96});
  for (let i = 0; i < 96 * 96; i++) {
    base.data.set([80, 80, 80, 255], i * 4);
    const value = i % 2 ? 200 : 40;
    donor.data.set([value, value, value, 255], i * 4);
  }
  let tile;
  readingTrunkDetail(base, donor, [0, 0, 96, 96], [96, 96],
    (_, bytes) => { tile = PNG.sync.read(bytes); }, 'grain', [[0, 15, 55], [96, 39, 79]]);
  const alpha = (x, y) => tile.data[(y * 96 + x) * 4 + 3];
  for (let x = 0; x < 96; x++) {
    for (let y = 0; y < 96; y++) {
      const v = y + .5 - (x + .5) / 4;
      if (v <= 15 || v >= 55) assert.equal(alpha(x, y), 0);
    }
  }
  assert.ok(alpha(48, 30) > 0 && alpha(48, 30) < 255);
  assert.equal(alpha(48, 48), 255);
  assert.equal(tile.data[(48 * 96 + 48) * 4], 64);
});

test('根木页换底保留原有明暗纹、半透明覆盖率和透明孔', () => {
  const base = new PNG({width: 7, height: 7});
  const tile = new PNG({width: 5, height: 5});
  for (let i = 3; i < base.data.length; i += 4) base.data[i] = 255;
  base.data.set([180, 90, 45, 255], 24 * 4);
  tile.data.set([188, 98, 53, 128], 12 * 4);
  tile.data.set([0, 0, 0, 0], 11 * 4);
  tile.data.set([5, 5, 5, 31], 13 * 4);
  rebaseRootDetail(base, tile, [1, 1, 5, 5]);
  assert.deepEqual([...tile.data.subarray(12 * 4, 13 * 4)], [150, 79, 44, 128]);
  assert.deepEqual([...tile.data.subarray(11 * 4, 12 * 4)], [0, 0, 0, 0]);
  assert.deepEqual([...tile.data.subarray(13 * 4, 14 * 4)], [14, 9, 7, 31]);
  tile.data.set([172, 82, 37, 255], 12 * 4);
  rebaseRootDetail(base, tile, [1, 1, 5, 5]);
  assert.deepEqual([...tile.data.subarray(12 * 4, 13 * 4)], [134, 63, 28, 255]);
  // 亮边旁双三次核会下冲到负值，不能让该下冲抵消底色为黑处的亮纹。
  const enlarged = new PNG({width: 10, height: 10});
  enlarged.data.set([8, 8, 8, 128], 42 * 4);
  rebaseRootDetail(base, enlarged, [1, 1, 5, 5]);
  assert.deepEqual([...enlarged.data.subarray(42 * 4, 43 * 4)], [8, 8, 8, 128]);
});

test('高清页底色与高质量母稿使用相同的双三次采样，透明邻域不串色', () => {
  const base = new PNG({width: 64, height: 64});
  const donor = new PNG({width: 64, height: 64});
  donor.data.fill(255);
  for (let i = 3; i < base.data.length; i += 4) base.data[i] = 255;
  const center = (32 * 64 + 32) * 4;
  base.data[center] = 255;
  function render() {
    let tile;
    readingTrunkDetail(base, donor, [0, 0, 64, 64], [64, 64],
      (_, bytes) => { tile = PNG.sync.read(bytes); }, 'reading-trunk-detail', null, true);
    return tile.data.subarray(center, center + 4);
  }
  assert.deepEqual([...render()], [Math.round(255 * (8 / 9) ** 2), 0, 0, 255]);
  base.data[center + 7] = 0;
  const dark = render();
  base.data[center + 5] = 255;
  assert.deepEqual(render(), dark);
  assert.equal(dark[3], 255);
});

test('高清木纹保留叶色、金纹和深阴影，树皮仍有新亮纹', () => {
  const base = new PNG({width: 96, height: 96});
  const donor = new PNG({width: 96, height: 96});
  for (let i = 0; i < 96 * 96; i++) {
    const v = Math.abs(i % 96 - 48) <= 3 ? 180 : 100;
    donor.data.set([v, v, v, 255], i * 4);
  }
  for (const [rgb, step] of [
    [[158, 148, 41], 0], [[241, 180, 42], 0], [[12, 8, 4], 0], [[153, 129, 87], 16],
  ]) {
    base.data.fill(Buffer.from([...rgb, 255]));
    let tile;
    readingTrunkDetail(base, donor, [0, 0, 96, 96], [96, 96],
      (_, bytes) => { tile = PNG.sync.read(bytes); }, 'reading-trunk-detail', null, true);
    const k = (48 * 96 + 48) * 4;
    assert.deepEqual([...tile.data.subarray(k, k + 4)], [...rgb.map(v => v + step), 255]);
  }
});

test('光脉边缘保留母稿采样，远端树皮仍增加亮纹，透明金色不遮挡', () => {
  const base = new PNG({width: 96, height: 96});
  base.data.fill(Buffer.from([153, 129, 87, 255]));
  for (let y = 0; y < 96; y++) {
    base.data.set([241, 180, 42, 255], (y * 96 + 47) * 4);
    base.data.set([241, 180, 42, 0], (y * 96 + 69) * 4);
  }
  function render(peak) {
    const donor = new PNG({width: 96, height: 96});
    for (let i = 0; i < 96 * 96; i++) {
      const v = [48, 70].some(x => Math.abs(i % 96 - x) <= 3) ? peak : 100;
      donor.data.set([v, v, v, 255], i * 4);
    }
    let tile;
    readingTrunkDetail(base, donor, [0, 0, 96, 96], [96, 96],
      (_, bytes) => { tile = PNG.sync.read(bytes); }, 'reading-trunk-detail', null, true);
    return x => tile.data[(48 * 96 + x) * 4];
  }
  const flat = render(100), grain = render(180);
  assert.equal(grain(47), flat(47));
  assert.equal(grain(48), flat(48));
  assert.equal(grain(70), flat(70) + 16);
});

test('高清木纹只补足同方向缺少的起伏，保留平坦处的新脊线', () => {
  const base = new PNG({width: 96, height: 96});
  const donor = new PNG({width: 96, height: 96});
  // 各列中心依次为同强度亮脊、反向沟槽、新亮脊、加深的暗沟。
  for (let y = 0; y < 96; y++) for (let x = 0; x < 96; x++) {
    const band = [20, 39, 58, 77].findIndex(center => Math.abs(x - center) <= 3);
    const a = [160, 160, 100, 70][band] ?? 100;
    const b = [160, 40, 160, 60][band] ?? 100;
    base.data.set([a, a, a, 255], (y * 96 + x) * 4);
    donor.data.set([b, b, b, 255], (y * 96 + x) * 4);
  }
  let tile;
  readingTrunkDetail(base, donor, [0, 0, 96, 96], [96, 96],
    (_, bytes) => { tile = PNG.sync.read(bytes); }, 'reading-trunk-detail', null, true);
  const red = x => tile.data[(48 * 96 + x) * 4];
  assert.equal(red(20), 160);
  assert.equal(red(39), 160);
  assert.equal(red(58), 116);
  assert.equal(red(77), 63);
});

test('高清主干不把亮带内的暗沟补成亮脊，也不反向压暗细亮脊', () => {
  const base = new PNG({width:96, height:96});
  const donor = new PNG({width:96, height:96});
  for (let i=0; i<96*96; i++) {
    const x = i%96, distance = Math.min(Math.abs(x-30), Math.abs(x-66));
    const g = 120 + (x<48 ? 1 : -1) * (distance<=1 ? 30 : distance<=6 ? 60 : 0);
    base.data.set([120,120,120,255],4*i);
    donor.data.set([g,g,g,255],4*i);
  }
  let tile;
  readingTrunkDetail(base,donor,[0,0,96,96],[96,96],
    (_,bytes) => { tile = PNG.sync.read(bytes); }, 'reading-trunk-detail',null,true);
  for (const x of [30,66]) assert.equal(tile.data[4*(48*96+x)],120);
});

test('高清主干不把供体单侧明暗分界复制成亮边或黑边', () => {
  const base = new PNG({width: 96, height: 96});
  const donor = new PNG({width: 96, height: 96});
  for (let i = 0; i < 96 * 96; i++) {
    base.data.set([80, 80, 80, 255], i * 4);
    const v = i % 96 < 48 ? 50 : 180;
    donor.data.set([v, v, v, 255], i * 4);
  }
  let tile;
  readingTrunkDetail(base, donor, [0, 0, 96, 96], [96, 96],
    (_, bytes) => { tile = PNG.sync.read(bytes); }, 'reading-trunk-detail', null, true);
  for (let x = 36; x < 60; x++) {
    const k = (48 * 96 + x) * 4;
    assert.deepEqual([...tile.data.subarray(k, k + 4)], [80, 80, 80, 255]);
  }
});

test('高清主干排除交替颗粒并保留连续木纹与原遮罩', () => {
  const base = new PNG({width: 96, height: 96});
  const donor = new PNG({width: 96, height: 96});
  for (let i = 0; i < 96 * 96; i++) {
    base.data.set([80, 80, 80, 255], i * 4);
    const value = (i % 2 ? 160 : 80) + (Math.abs(i % 96 - 60) < 4 ? 50 : 0);
    donor.data.set([value, value, value, 255], i * 4);
  }
  function render(coherent) {
    let result;
    readingTrunkDetail(base, donor, [0, 0, 96, 96], [96, 96],
      (_, bytes) => { result = PNG.sync.read(bytes).data; }, 'reading-trunk-detail', null, coherent);
    return result;
  }
  const original = render(false), filtered = render(true);
  const index = x => (48 * 96 + x) * 4;
  assert.notEqual(original[index(32)], original[index(33)]);
  assert.equal(filtered[index(32)], 80);
  assert.equal(filtered[index(33)], 80);
  assert.ok(filtered[index(60)] > 90);
  // 相邻透明像素不在九点覆盖检测位置，其隐藏颜色不能渗入可见木纹。
  donor.data.set([0, 0, 0, 0], index(33));
  const dark = render(true);
  donor.data.set([255, 255, 255, 0], index(33));
  const light = render(true);
  assert.equal(dark[index(32) + 3], 255);
  assert.deepEqual(dark, light);
  for (let i = 3; i < original.length; i += 4) assert.equal(filtered[i], original[i]);
});

test('双线性取样在非方形页边缘不串行', () => {
  const image = {width: 3, height: 2, data: [1, 2, 3, 4, 5, 6].flatMap(v => [v, 0, 0, 255])};
  assert.equal(sample(image, .5, .5, 0), 3);
  assert.equal(sample(image, 2.9, .5, 0), 4.5);
  assert.equal(sample(image, -.5, -.5, 0), 1);
  assert.equal(sample(image, 1.5, 1.5, 0), 5.5);
});

test('主干沟槽配准保留透明孔并按母稿坐标反查供体', () => {
  const donor = new PNG({width: 400, height: 440});
  donor.data.fill(255);
  for (let k = 3; k < donor.data.length; k += 4) donor.data[k] = 251;
  const i = (330 * 400 + 300) * 4;
  donor.data[i] = 0;
  donor.data[i + 400 * 4 * 2 + 4] = 0;
  const aligned = alignReadingTrunk(donor);
  assert.equal(aligned.data[i], 145);
  donor.data[i + 400 * 4 * 2 + 7] = 0;
  const hole = alignReadingTrunk(donor);
  assert.equal(hole.data[i], 0);
  assert.equal(hole.data[i + 400 * 4 * 2 + 7], 0);
});

test('真实主干供体配准提高与母稿横纵沟槽的一致性', () => {
  const read = name => PNG.sync.read(readFileSync(new URL(
    '../../../assets/source/magic_tree/fidelity_v1/raw/' + name + '.png', import.meta.url)));
  const base = read('mature-reference-cutout-v1'), donor = read('mature-reading-trunk-donor-v1');
  const aligned = alignReadingTrunk(donor);
  for (let k = 3; k < donor.data.length; k += 4) assert.equal(aligned.data[k], donor.data[k]);
  const green = (img, x, y) => img === base ? sample(base, x + 450, y + 570, 1)
    : sample(img, (x + .5) * img.width / 200 - .5, (y + .5) * img.height / 220 - .5, 1);
  for (const [dx, dy] of [[2, 0], [0, 2]]) {
    let aa = 0, ab = 0, ac = 0, bb = 0, cc = 0;
    for (let y = 6; y < 215; y += 3) for (let x = 5; x < 195; x += 3) {
      if (sample(base, x + 450, y + 570, 3) < 248) continue;
      const grad = img => green(img, x + dx, y + dy) - green(img, x - dx, y - dy);
      const a = grad(base), b = grad(donor), c = grad(aligned);
      aa += a * a; ab += a * b; ac += a * c; bb += b * b; cc += c * c;
    }
    assert.ok(ac / Math.sqrt(aa * cc) > ab / Math.sqrt(aa * bb));
  }
});

test('根木补纹保护明脊与暗槽，保留同向和平地纹理', () => {
  const base = new PNG({width: 64, height: 64});
  const tile = new PNG({width: 64, height: 64});
  for (let i = 0; i < 4096; i++) {
    const x = i % 64;
    const v = Math.abs(x - 16) <= 1 ? 200 : Math.abs(x - 32) <= 1 ? 40 : 120;
    base.data.set([v, v, v, 255], 4 * i);
    const value = v + (i < 2048 ? -8 : 8);
    tile.data.set([value, value, value, 128], 4 * i);
  }
  rebaseRootDetail(base, tile, [0, 0, 64, 64]);
  for (const [x, y, v] of [[16, 16, 200], [32, 48, 40], [16, 48, 208],
    [32, 16, 32], [48, 16, 112], [48, 48, 128]]) {
    const i = (y * 64 + x) * 4;
    assert.deepEqual([...tile.data.subarray(i, i + 4)], [v, v, v, 128]);
  }
});

test('横向供体暗槽不切断母稿竖向亮脊，平地仍保留暗槽', () => {
  const base = new PNG({width: 96, height: 96});
  const donor = new PNG({width: 96, height: 96});
  for (let y = 0; y < 96; y++) for (let x = 0; x < 96; x++) {
    const a = Math.abs(x - 48) <= 3 ? 160 : 100;
    const b = Math.abs(y - 48) <= 3 ? 40 : 100;
    base.data.set([a, a, a, 255], (y * 96 + x) * 4);
    donor.data.set([b, b, b, 255], (y * 96 + x) * 4);
  }
  let tile;
  readingTrunkDetail(base, donor, [0, 0, 96, 96], [96, 96],
    (_, bytes) => { tile = PNG.sync.read(bytes); }, 'trunk-bridge', null, true);
  assert.equal(tile.data[(48 * 96 + 48) * 4], 160);
  assert.equal(tile.data[(48 * 96 + 28) * 4], 84);
});

test('缩小前让窄高光直接透出母稿，避免暗邻色污染', () => {
  const base = new PNG({width: 96, height: 96});
  const donor = new PNG({width: 96, height: 96});
  donor.data.fill(Buffer.from([100, 80, 60, 255]));
  function coverage(alpha) {
    base.data.fill(Buffer.from([38, 28, 18, 255]));
    for (let y = 0; y < 96; y++) {
      base.data.set([230, 214, 180, alpha], (y * 96 + 48) * 4);
    }
    let tile;
    readingTrunkDetail(base, donor, [0, 0, 96, 96], [96, 96],
      (_, bytes) => { tile = PNG.sync.read(bytes); }, 'reading-trunk-detail', null, true);
    return x => tile.data[(48 * 96 + x) * 4 + 3];
  }
  const solid = coverage(255);
  assert.equal(solid(48), 0);
  assert.equal(solid(49), 0);
  assert.equal(solid(51), 255);
  assert.equal(coverage(0)(49), 255);
});

test('木纹增量直接编码亮暗、饱和与半透明覆盖', () => {
  for (const rgb of [[0, 40, 255], [21, 64, 90], [250, 240, 200]]) {
    for (const delta of [[0,0,0], [12,12,12], [-14,-14,-14], [-3,5,1]]) {
      for (const q of [0, 31, 128, 255]) {
        const data = Buffer.alloc(4);
        encodeGrain(data, 0, rgb, delta, q);
        if (q === 0 || delta.every(x => !x)) assert.equal(data[3], 0);
        for (let i = 0; i < 3; i++) {
          const expected = Math.min(255, Math.max(0, rgb[i] + delta[i]));
          const actual = (data[i] - rgb[i]) * data[3] / 255;
          assert.ok(Math.abs(actual - (expected - rgb[i]) * q / 255) <= 1);
        }
      }
    }
  }
});
test('三页木纹按原图透过率遮挡，非重叠像素不动', () => {
  function layer(x, width, alpha, cover) {
    const grain = new PNG({width, height: 1}), original = new PNG({width, height: 1});
    for (let i = 3; i < width * 4; i += 4) {
      grain.data[i] = alpha;
      original.data[i] = cover;
    }
    return {rect: [x,0,width,1], grain, original};
  }
  const layers = [layer(0,4,100,255), layer(1,3,55,155), layer(2,2,5,130)];
  layers[2].original.data[7] = 255;
  maskGrainOverlaps(layers);
  assert.deepEqual([3,7,11,15].map(i => layers[0].grain.data[i]), [100,50,22,0]);
  assert.deepEqual([3,7,11].map(i => layers[1].grain.data[i]), [55,28,0]);
});
test('冠层保留半透明母稿底色与供体覆盖，只引入局部明暗', () => {
  const base = new PNG({width: 8, height: 8});
  const leaf = new PNG({width: 40, height: 40});
  for (let i = 0; i < base.data.length; i += 4) base.data.set([70,90,40,128], i);
  for (let i = 0; i < leaf.data.length; i += 4) leaf.data.set([190,160,10,250], i);
  const k = (20 * 40 + 20) * 4;
  leaf.data[k+1] = 240;
  transferCanopy(base, leaf, [0,0,8,8]);
  assert.deepEqual([...leaf.data.subarray(0,4)], [70,90,40,250]);
  assert.equal(leaf.data[k+3], 250);
  assert.ok(leaf.data[k+1] > 90 && leaf.data[k+1] <= 106);
  assert.equal(leaf.data[k]-70, leaf.data[k+1]-90);
});
test('冠层母稿明暗交界增强且限制过冲', () => {
  const base = new PNG({width: 8, height: 8});
  const leaf = new PNG({width: 40, height: 40});
  for (let i = 0; i < 64; i++) {
    const g = i % 8 < 4 ? 80 : 160;
    base.data.set([g,g,g,255], 4*i);
  }
  leaf.data.fill(255);
  transferCanopy(base, leaf, [0,0,8,8]);
  const row = Array.from({length:40}, (_, x) => leaf.data[4*(800+x)]);
  assert.ok(row[17] < 80 && row[22] > 160);
  assert.ok(Math.min(...row) >= 60 && Math.max(...row) <= 180);
  assert.ok(leaf.data.every((a,i) => i%4 !== 3 || a === 255));
});
test('冠层局部配准同时修正左右相反的偏移', async () => {
  const {alignCanopy} = await import('./export-fidelity-reference-layers.mjs');
  const base = new PNG({width:56,height:56});
  const leaf = new PNG({width:56,height:56});
  for (let i=0; i<56*56; i++) {
    const x = i%56;
    base.data.set([0, x===14 || x===42 ? 210 : 30,0,255],4*i);
    leaf.data.set([0, x===16 || x===40 ? 210 : 30,0,255],4*i);
  }
  alignCanopy(base,leaf,[0,0,56,56]);
  for (const x of [14,42]) assert.equal(leaf.data[4*(28*56+x)+1],210);
  assert.ok(leaf.data.every((v,i) => i%4!==3 || v===255));
});
test('冠层三次采样保留斜坡与平台峰值', async () => {
  const {canopyCubic} = await import('./export-fidelity-reference-layers.mjs');
  assert.equal(canopyCubic(0,10,20,30,.25),12.5);
  assert.equal(canopyCubic(0,80,80,0,.5),90);
  assert.equal(canopyCubic(5,22,60,11,0),22);
  assert.equal(canopyCubic(5,22,60,11,1),60);
});
test('实心叶片覆盖率252使用三次采样，保留原透明度', async () => {
  const {alignCanopy} = await import('./export-fidelity-reference-layers.mjs');
  const base = new PNG({width:56,height:56});
  const leaf = new PNG({width:56,height:56});
  for (let i=0; i<56*56; i++) {
    const x = i%56;
    base.data.set([0,x===14 ? 210 : 30,0,255],4*i);
    leaf.data.set([0,x===16 ? 210 : 30,0,252],4*i);
  }
  alignCanopy(base,leaf,[0,0,56,56]);
  const k = 4*(28*56+16);
  assert.equal(leaf.data[k+1], Math.round(30 - 90*(5/7)*(2/7)**2));
  assert.ok(leaf.data.every((v,i) => i%4!==3 || v===252));
});
test('冠层深色叶隙之间的细亮脉不被粗尺度限幅抹平', () => {
  const base = new PNG({width:8,height:8});
  const leaf = new PNG({width:40,height:40});
  for (let i=0; i<64; i++) base.data.set([100,100,100,255],4*i);
  for (let i=0; i<1600; i++) {
    const x = i%40;
    const g = x===20 ? 161 : Math.abs(x-20)<=2 ? 160 : 20;
    leaf.data.set([g,g,g,255],4*i);
  }
  transferCanopy(base,leaf,[0,0,8,8]);
  const k = 4*(20*40+20)+1;
  assert.ok(leaf.data[k]>leaf.data[k-4] && leaf.data[k]>leaf.data[k+4]);
});
test('冠层局部底色校正保留成对亮暗叶脉', () => {
  const base = new PNG({width:8,height:8});
  const leaf = new PNG({width:40,height:40});
  for (let i=0; i<64; i++) base.data.set([100,100,100,255],4*i);
  for (let i=0; i<1600; i++) {
    const g = i%40===19 ? 184 : i%40===20 ? 136 : 160;
    leaf.data.set([g,g,g,255],4*i);
  }
  transferCanopy(base,leaf,[0,0,8,8]);
  const k = 4*(20*40+19)+1;
  assert.ok(leaf.data[k]-leaf.data[k+4]>=38);
  assert.equal(leaf.data[k]+leaf.data[k+4],200);
});
test('冠层宽叶内部不借用叶隙明暗改变底色', () => {
  const base = new PNG({width:8,height:8});
  const leaf = new PNG({width:40,height:40});
  for (let i=0; i<64; i++) base.data.set([100,100,100,255],4*i);
  for (let i=0; i<1600; i++) {
    const g = Math.abs(i%40-20)<=5 ? 160 : 20;
    leaf.data.set([g,g,g,255],4*i);
  }
  transferCanopy(base,leaf,[0,0,8,8]);
  const center = 4*(20*leaf.width+20);
  assert.deepEqual([...leaf.data.subarray(center,center+4)], [100,100,100,255]);
});
function wideLeafEdge(dark, vertical = false) {
  const base = new PNG({width:8,height:8});
  const leaf = new PNG({width:40,height:40});
  for (let i=0; i<64; i++) {
    const g = (vertical ? Math.floor(i/8) : i%8) < 4 ? dark : 200;
    base.data.set([g,g,g,255],4*i);
  }
  for (let i=0; i<1600; i++) {
    const pos = vertical ? Math.floor(i/40) : i%40;
    const g = Math.abs(pos-20)<=5 ? 160 : 20;
    leaf.data.set([g,g,g,255],4*i);
  }
  transferCanopy(base,leaf,[0,0,8,8]);
  const k = 4*(20*leaf.width+20)+1;
  return [0,1,40,41].map(i=>leaf.data[k+4*i]);
}
test('宽叶底色修正保留母稿强边缘两端的原有亮度', () => {
  assert.deepEqual(wideLeafEdge(60).slice(0,2), [166,194]);
});
test('冠层半幅采样不从相邻叶面带入强边缘偏色', () => {
  assert.deepEqual(wideLeafEdge(120), [188,205,188,205]);
  assert.deepEqual(wideLeafEdge(120,true), [188,188,205,205]);
});

test('跨页木纹只引入局部明暗，保留透明度并排除供图透明孔', () => {
  const donor = new PNG({width: 32, height: 32});
  const tile = new PNG({width: 32, height: 32});
  for (let i = 0; i < 1024; i++) {
    donor.data.set([130,130,130,255], i*4);
    tile.data.set([170,140,90,192], i*4);
  }
  const base = PNG.sync.read(PNG.sync.write(tile));
  const p = 4*(16*32+16);
  transferBridgeEdges(tile, donor, base, [0,0,32,32]);
  assert.deepEqual([...tile.data.slice(p,p+4)], [170,140,90,192]);
  donor.data.set([245,245,245,255], p);
  donor.data.set([50,50,50,255], p+4);
  donor.data.set([255,255,255,0], p-4);
  transferBridgeEdges(tile, donor, base, [0,0,32,32]);
  assert.ok(tile.data[p+1] > 140 && tile.data[p+5] < 140);
  assert.deepEqual([...tile.data.slice(p-4,p)], [170,140,90,192]);
  assert.equal(tile.data[p+3], 192);
  assert.equal(tile.data[p+7], 192);
});

test('配准木纹在母稿明暗交界处保护原来的方向', () => {
  const donor = new PNG({width: 32, height: 32});
  const tile = new PNG({width: 32, height: 32});
  for (let i=0; i<1024; i++) {
    const value = i%32<16 ? 110 : 130;
    donor.data.set([128,128,128,255],i*4);
    tile.data.set([value,value,value,255],i*4);
  }
  const p = 4*(16*32+16);
  donor.data.set([255,255,255,255],p-4);
  donor.data.set([0,0,0,255],p);
  const base = PNG.sync.read(PNG.sync.write(tile));
  transferBridgeEdges(tile,donor,base,[0,0,32,32]);
  assert.ok(tile.data[p-3] < tile.data[p+1]);
});

test('跨页局部回归只采用同向结构，反向沟槽和透明孔保留原图', () => {
  const master = new PNG({width:16, height:16});
  const donor = new PNG({width:128, height:128});
  const tile = new PNG({width:128, height:128});
  for (let i=0; i<256; i++) {
    const g = i%16 < 8 ? 70 : 170;
    master.data.set([g,g,g,255],4*i);
  }
  for (let i=0; i<128*128; i++) {
    const g = i%128 < 64 ? 70 : 170;
    donor.data.set([g,g,g,255],4*i);
    tile.data.set([120,120,120,192],4*i);
  }
  const p = 4*(64*128+64);
  tile.data[p+3] = 0;
  const copy = PNG.sync.read(PNG.sync.write(tile));
  guideBridge(master,donor,tile,[0,0,16,16]);
  assert.ok(tile.data[p-3] < 120 && tile.data[p+5] > 120);
  assert.equal(tile.data[p+7],192);
  assert.deepEqual([...tile.data.slice(p,p+4)],[120,120,120,0]);
  for (let i=1;i<donor.data.length;i+=4) donor.data[i]=240-donor.data[i];
  guideBridge(master,donor,copy,[0,0,16,16]);
  assert.equal(copy.data[p+5],120);
});

test('跨页回归不能把供图已有的苔藓亮点外推成更亮的白斑', () => {
  const base = new PNG({width:16,height:16});
  const donor = new PNG({width:128,height:128});
  const tile = new PNG({width:128,height:128});
  const fill = (image,i,g) => image.data.set([g,g,g,255],i*4);
  for (let i=0; i<256; i++) fill(base,i,i%16<8 ? 60 : 180);
  for (let i=0; i<128*128; i++) {
    fill(donor,i,i%128<64 ? 90 : 150);
    fill(tile,i,i%128<64 ? 60 : 180);
  }
  const p=64*128+62;
  fill(donor,p,170);
  guideBridge(base,donor,tile,[0,0,16,16]);
  assert.ok(tile.data[4*p+1]<=170, '发生亮度外推 '+tile.data[4*p+1]);
});

test('跨页双稿只采用共同明暗，单稿木节和反向光晕保留现用页', () => {
  const make = values => ({data:Buffer.from(values.flatMap(g=>[g+10,g,g-10,192]))});
  const tile=make([100,100,100,100]);
  sharedBridge(tile,make([130,40,150,90]),make([110,80,70,100]));
  assert.deepEqual(tile.data,make([110,80,100,100]).data);
});
