import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { PNG } from 'pngjs';
import { ShapeUtils, Vector2 } from 'three';
import { auditFidelityArt } from './audit-fidelity-art.mjs';

const root = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
const layout = JSON.parse(readFileSync(new URL('art_layout.json', root)));
const [frame] = layout.plaques;
const bytes = readFileSync(new URL(frame.path, root));
const pixels = PNG.sync.read(bytes);
const hash = data => createHash('sha256').update(data).digest('hex');

function fixture() {
  const [w, h] = frame.sourceSize;
  const [l, t, r, b] = frame.textSafeRectInclusive;
  const outer = [[0, 0], [w, 0], [w, h], [0, h]];
  const inner = [[l, t], [r, t], [r, b], [l, b]];
  const vectors = points => points.map(([x, y]) => new Vector2(x, y));
  const triangles = ShapeUtils.triangulateShape(vectors(outer), [vectors(inner)]);
  const coords = [...outer, ...inner].flat();
  const page = { id: 'wood', path: 'frame.png', width: w, height: h, sha256: hash(bytes) };
  const patch = { id: 'frame', pageId: 'wood', youngPageId: null, materialAges: null,
    order: 0, parentPortId: null, restXY: coords, uvXY: [...coords], indices: triangles.flat(), birthAge: 0, matureAge: 1 };
  const bind = vertex => {
    const triangle = triangles.findIndex(corners => corners.includes(vertex));
    return { triangle, barycentric: triangles[triangle].map(index => index === vertex ? 1 : 0) };
  };
  const crossing = [4, 5, 6, 7].map(bind);
  const port = { id: 'joint', patchId: 'frame', ...bind(0), widthPx: 54 };
  return { schemaVersion: 1, canvas: [w, h], masterSha256: hash(bytes), ages: [0, .18, .42, .7, 1],
    pages: [page], patches: [patch], ports: [port],
    plaques: [{ id: 'chapter', side: 'left', framePatchId: 'frame', paperBindings: crossing,
      textBindings: crossing, supportPortId: 'joint' }] };
}

function check(change = () => {}) {
  const directory = mkdtempSync(join(tmpdir(), 'tree-art-audit-'));
  try {
    const asset = fixture();
    const file = join(directory, 'tree_art.json');
    writeFileSync(join(directory, 'frame.png'), bytes);
    change(asset, directory);
    writeFileSync(file, JSON.stringify(asset));
    return auditFidelityArt(file);
  } finally {
    rmSync(directory, { recursive: true });
  }
}

test('真实源框的环状资产通过', () => assert.equal(check().plaques, 1));
test('阅读高清页超出母稿坐标时拒绝导出', () => assert.throws(() => check(asset => {
  asset.readingDetail = [{ id: asset.pages[0].id, rect: [-1, 0, 1, 1], changed: 1 }];
}), /阅读高清页范围/));
test('源图哈希改变被拒绝', () => assert.throws(() => check((asset, directory) => {
  const altered = Buffer.concat([bytes, Buffer.from('校验负例')]);
  writeFileSync(join(directory, asset.pages[0].path), altered);
}), /哈希/));
test('UV 越出图集被拒绝', () => assert.throws(() => check(asset => {
  asset.patches[0].uvXY[0] = -1;
}), /UV越界/));
test('不存在的父端口被拒绝', () => assert.throws(() => check(asset => {
  asset.patches[0].parentPortId = 'missing';
}), /父端口/));
test('框和纸共同绑到错误的实体母端口时被拒绝', () => assert.throws(() => check(asset => {
  const [patch] = asset.patches;
  const [plaque] = asset.plaques;
  const triangle = patch.indices.slice(0, 3);
  const from = triangle[0] * 2;
  asset.ports.push({ id: 'other-joint', patchId: patch.id, triangle: 0,
    barycentric: [0, 1, 0], widthPx: 54 });
  asset.patches.push({ ...patch, id: 'paper', order: -1, parentPortId: 'other-joint' });
  patch.parentPortId = 'other-joint';
  plaque.paperPatchId = 'paper';
  plaque.supportPortId = 'other-joint';
  plaque.framePort = patch.restXY.slice(from, from + 2);
}), /枝牌实体接点/));
test('重复层序被拒绝', () => assert.throws(() => check(asset => {
  asset.patches.push({ ...asset.patches[0], id: 'duplicate-order' });
}), /层序/));
test('反向三角被拒绝', () => assert.throws(() => check(asset => {
  const patch = asset.patches[0];
  const [l, t, r, b] = frame.textSafeRectInclusive;
  patch.restXY.push(l, t, r, t, l, b);
  patch.uvXY.push(l, t, l, b, r, t);
  patch.indices.push(8, 9, 10);
}), /翻转/));
test('把真实不透明木纹映射到纸窗被拒绝', () => assert.throws(() => check(asset => {
  const patch = asset.patches[0];
  const [l, t, r, b] = frame.textSafeRectInclusive;
  const x = Math.round((l + r) / 2), y = Math.round((t + b) / 2);
  let wood = 0;
  while (wood < pixels.width * (pixels.height - 2) &&
     (pixels.data[wood * 4 + 3] < 240 || wood % pixels.width >= pixels.width - 2)) wood++;
  assert.ok(wood < pixels.width * (pixels.height - 2), '真实源图应有不透明木材');
  const u = wood % pixels.width, v = Math.floor(wood / pixels.width);
  patch.restXY.push(x, y, x + 6, y, x, y + 6);
  patch.uvXY.push(u, v, u + 1, v, u, v + 1);
  patch.indices.push(8, 9, 10);
}), /纸窗/));
