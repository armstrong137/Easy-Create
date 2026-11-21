import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { ShapeUtils, Vector2 } from 'three';

const input = new URL('../../../assets/source/magic_tree/fidelity_v1/art_layout.json', import.meta.url);
const output = new URL('../../../build/qa/fidelity-execution-baseline/', import.meta.url);
const { plaques } = JSON.parse(readFileSync(input));
const meshes = plaques.map(({ id, path, sourceSize, aperture }) => {
  const [width, height] = sourceSize;
  const vectors = points => points.map(([x, y]) => new Vector2(x, y));
  const outer = vectors([[0, 0], [width, 0], [width, height], [0, height]]);
  // 小环是开孔里的残留像素。整块内窗作为孔，残留木质不进入网格。
  const [window] = aperture.loops;
  const hole = vectors(window);
  const triangles = ShapeUtils.triangulateShape(outer, [hole]);
  const vertices = [...outer, ...hole];
  const expectedArea = width * height - Math.abs(ShapeUtils.area(hole));
  const area = triangles.reduce((sum, triangle) =>
    sum + Math.abs(ShapeUtils.area(triangle.map(index => vertices[index]))), 0);
  if (area !== expectedArea) throw Error(id + ' 的环面面积与实际开孔不符');
  return { id, path, sourceSize, vertices: vertices.map(({ x, y }) => [x, y]), indices: triangles.flat(), holeStart: 4, area };
});
mkdirSync(output, { recursive: true });
writeFileSync(new URL('枝牌开孔环网格.json', output), JSON.stringify(meshes) + '\n');
console.log(JSON.stringify(meshes.map(({ id, indices, area }) => ({ id, triangles: indices.length / 3, area }))));
